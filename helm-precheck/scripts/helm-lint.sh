#!/bin/bash
set -euo pipefail

# helm-lint.sh discovers every Helm chart under the given directory (default
# "."; any directory containing Chart.yaml), runs `helm lint` on it, then
# renders it with `helm template` and validates the rendered manifests with
# kubeconform.
#
# Dependency charts vendored by `helm dependency update` (a Chart.yaml nested
# inside another chart's own charts/ directory) are skipped, since they are
# already linted as part of their parent chart.
#
# kubeconform's default schema catalog does not know about a consumer's own
# CRDs. For every chart that ships its CRDs under <chart>/crds/, this
# generates a JSON schema per CRD with openapi2jsonschema and adds that
# chart's scratch directory as an extra -schema-location, so instances of
# the chart's own CRDs get structurally validated instead of just skipped.
# -ignore-missing-schemas stays on as a fallback for any other kind
# kubeconform still doesn't know
#
# Every rendered profile, including its subcharts, is also checked for a
# Role or ClusterRole with * in apiGroups, resources or verbs (see
# rbac_wildcards_yq); any such rule fails the precheck.
#
# Env knobs: HELM_LINT_EXTRA_ARGS, HELM_TEMPLATE_EXTRA_ARGS, KUBECONFORM_EXTRA_ARGS.

scan_dir="${1:-.}"

# Prints one line per * item in apiGroups, resources or verbs of a Role or
# ClusterRole in `helm template` output: the template it was rendered from
# (helm's "# Source:" comment, which yq attaches to the document or to its
# first key), the kind, the name, and the rule index and field. yq parses
# the YAML itself, so any list style and anchors (explode) are handled.
# An empty document (a template skipped by an if) still leaves its own
# "# Source:" line; yq runs with --header-preprocess=false so it does not
# merge such lines at the top of the file into the next document's comment.
# * is matched with test(), not ==: yq treats * in an == string as a glob,
# so `. == "*"` would match every value. The !!seq check and any_c stay in
# separate selects: joined with `and`, yq still runs any_c on maps and errors.
# shellcheck disable=SC2016
rbac_wildcards_yq='
explode(.)
| select(.kind == "Role" or .kind == "ClusterRole")
| ([head_comment, (.[] | key | head_comment)]
   | map(select(test("^Source: ")))
   | .[0] // "<unknown>"
   | sub("^Source: ", "")) as $source
| .kind as $kind
| (.metadata.name // "<unknown>") as $name
| (.rules // []) | to_entries | .[]
| .key as $rule
| .value | to_entries | .[]
| select(.key == "apiGroups" or .key == "resources" or .key == "verbs")
| select(.value | type == "!!seq")
| select(.value | any_c(to_string | test("^[*]$")))
| $source + ": kind=" + $kind + " name=" + $name + " field=rules[" + ($rule | to_string) + "]." + .key
'

if [ ! -d "${scan_dir}" ]; then
  echo "[platform-ci-toolkit] ${scan_dir} not found; skipping helm-lint"
  exit 0
fi

# Resolve to an absolute path so chart/CRD paths found below stay valid after
# the CRD schema generation step below `cd`s into a scratch directory.
scan_dir="$(cd "${scan_dir}" && pwd)"

declare -a chart_dirs
# -L: the scan directory may be a symlink to the real checkout.
mapfile -t chart_dirs < <(find -L "${scan_dir}" -name Chart.yaml -exec dirname {} \; | sort)

if [ ${#chart_dirs[@]} -eq 0 ]; then
  echo "[platform-ci-toolkit] No Helm charts (Chart.yaml) found under ${scan_dir}; skipping helm-lint"
  exit 0
fi

echo "[platform-ci-toolkit] Found ${#chart_dirs[@]} Helm chart(s):"
printf '  %s\n' "${chart_dirs[@]}"

rc=0
chart_dir=""
rbac_findings=""
parent_dir=""
grandparent_dir=""
rendered_file=""
err_file=""
crd_dir=""
crd_file=""
schema_dir=""
declare -a schema_location_args

for chart_dir in "${chart_dirs[@]}"; do
  parent_dir="$(dirname "${chart_dir}")"
  grandparent_dir="$(dirname "${parent_dir}")"

  if [ "$(basename "${parent_dir}")" = "charts" ] && [ -f "${grandparent_dir}/Chart.yaml" ]; then
    echo "[platform-ci-toolkit] Skipping ${chart_dir} (vendored dependency of ${grandparent_dir})"
    continue
  fi

  echo ""
  echo "[platform-ci-toolkit] === helm lint: ${chart_dir} ==="
  # shellcheck disable=SC2086
  if ! helm lint ${HELM_LINT_EXTRA_ARGS:-} "${chart_dir}"; then
    rc=1
  fi

  # Generate a JSON schema for each CRD this chart ships under crds/.
  # openapi2jsonschema always writes to the current directory using a
  # fixed {kind}_{version}.json naming scheme, so it has to run from
  # inside a scratch directory, one per chart.
  schema_dir=""
  crd_dir="${chart_dir}/crds"
  if [ -d "${crd_dir}" ]; then
    schema_dir="$(mktemp -d)"
    while IFS= read -r crd_file; do
      if ! ( cd "${schema_dir}" && openapi2jsonschema "${crd_file}" >/dev/null ); then
        echo "[platform-ci-toolkit] WARNING: failed to generate a JSON schema from ${crd_file}"
      fi
    done < <(find -L "${crd_dir}" -maxdepth 1 -type f \( -name '*.yaml' -o -name '*.yml' \))
  fi

  # value-profiles/ is the standard location for a chart's deployment
  # value profiles (one values file per profile, e.g. per cloud provider).
  # When present, every profile is rendered and validated separately,
  # When absent, fall back to a single run with default values.
  declare -a value_profiles
  mapfile -t value_profiles < <(find -L "${chart_dir}/value-profiles" -maxdepth 1 -type f \( -name '*.yaml' -o -name '*.yml' \) 2>/dev/null | sort)
  if [ ${#value_profiles[@]} -eq 0 ]; then
    value_profiles=("")
  fi

  profile_file=""
  profile_label=""
  declare -a profile_args
  for profile_file in "${value_profiles[@]}"; do
    if [ -n "${profile_file}" ]; then
      profile_label="value-profiles/$(basename "${profile_file}")"
      profile_args=(-f "${profile_file}")
    else
      profile_label="default values"
      profile_args=()
    fi

    echo ""
    echo "[platform-ci-toolkit] === helm template + kubeconform: ${chart_dir} (${profile_label}) ==="
    # kubeconform filters input files by extension; a plain mktemp file has
    # none, which makes it silently report "0 resource found in 0 file".
    rendered_file="$(mktemp --suffix=.yaml)"
    err_file="$(mktemp)"

    # shellcheck disable=SC2086
    if ! helm template "${chart_dir}" "${profile_args[@]}" ${HELM_TEMPLATE_EXTRA_ARGS:-} >"${rendered_file}" 2>"${err_file}"; then
      echo "[platform-ci-toolkit] helm template failed for ${chart_dir} (${profile_label}):"
      cat "${err_file}" >&2
      rm -f "${rendered_file}" "${err_file}"
      rc=1
      continue
    fi

    # Scans the rendered manifests, so a * coming from values, include or a
    # helper is caught and the failing profile is named.
    echo ""
    echo "[platform-ci-toolkit] === RBAC wildcard check: ${chart_dir} (${profile_label}) ==="
    if ! rbac_findings="$(yq e --header-preprocess=false "${rbac_wildcards_yq}" "${rendered_file}")"; then
      echo "[platform-ci-toolkit] RBAC wildcard check failed to run for ${chart_dir} (${profile_label})"
      rc=1
    elif [ -n "${rbac_findings}" ]; then
      echo "[platform-ci-toolkit] ${profile_label}: Role/ClusterRole rules with * in apiGroups, resources or verbs; list the exact values instead:"
      printf '%s\n' "${rbac_findings}" | sed 's/^/  /'
      rc=1
    else
      echo "[platform-ci-toolkit] No wildcards in Roles/ClusterRoles"
    fi

    # Vendored locally instead of kubeconform's `-schema-location default`
    # (an alias for fetching each schema over HTTPS from
    # raw.githubusercontent.com/yannh/kubernetes-json-schema): networks that
    # only allowlist specific registries silently drop that traffic, making
    # kubeconform hang instead of failing fast. See
    # /usr/share/kubernetes-json-schema in the image build.
    schema_location_args=(-schema-location '/usr/share/kubernetes-json-schema/{{ .NormalizedKubernetesVersion }}-standalone{{ .StrictSuffix }}/{{ .ResourceKind }}{{ .KindSuffix }}.json')
    if [ -n "${schema_dir}" ]; then
      schema_location_args+=(-schema-location "${schema_dir}/{{ .ResourceKind }}_{{ .ResourceAPIVersion }}.json")
    fi

    # shellcheck disable=SC2086
    if ! kubeconform -strict -summary "${schema_location_args[@]}" -ignore-missing-schemas ${KUBECONFORM_EXTRA_ARGS:-} "${rendered_file}"; then
      rc=1
    fi

    rm -f "${rendered_file}" "${err_file}"
  done

  [ -n "${schema_dir}" ] && rm -rf "${schema_dir}"
done

exit "${rc}"
