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
# Env knobs: HELM_LINT_EXTRA_ARGS, HELM_TEMPLATE_EXTRA_ARGS, KUBECONFORM_EXTRA_ARGS.

scan_dir="${1:-.}"

if [ ! -d "${scan_dir}" ]; then
  echo "[platform-ci-toolkit] ${scan_dir} not found; skipping helm-lint"
  exit 0
fi

# Resolve to an absolute path so chart/CRD paths found below stay valid after
# the CRD schema generation step below `cd`s into a scratch directory.
scan_dir="$(cd "${scan_dir}" && pwd)"

declare -a chart_dirs
# -L: the scan directory may be a symlink to the real checkout (as /tmp/lint
# is in the linter image). BusyBox find (used in the linter image) does not
# follow a symlinked starting path without -L, so without it this would
# silently find zero charts whenever the starting path is a symlink.
mapfile -t chart_dirs < <(find -L "${scan_dir}" -name Chart.yaml -exec dirname {} \; | sort)

if [ ${#chart_dirs[@]} -eq 0 ]; then
  echo "[platform-ci-toolkit] No Helm charts (Chart.yaml) found under ${scan_dir}; skipping helm-lint"
  exit 0
fi

echo "[platform-ci-toolkit] Found ${#chart_dirs[@]} Helm chart(s):"
printf '  %s\n' "${chart_dirs[@]}"

rc=0
chart_dir=""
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
