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
# Every chart's templates, including its subcharts, are also checked for a Role or ClusterRole with * in apiGroups, resources or
# verbs (see scan_rbac_wildcards); any such rule fails the precheck.
#
# Env knobs: HELM_LINT_EXTRA_ARGS, HELM_TEMPLATE_EXTRA_ARGS, KUBECONFORM_EXTRA_ARGS.

scan_dir="${1:-.}"

# Prints one line per * item in apiGroups/resources/verbs of a Role or
# ClusterRole in a single template file (passed as `path` for the report).
# Templates are read as text, before rendering, so a finding points at the
# template line itself and the name is shown as written, e.g.
# {{ .Values.SERVICE_NAME }}. Helm directive and comment lines are skipped;
# block (- "*") and flow (["*"]) lists are both handled.
# Kept to POSIX awk: the image runs BusyBox awk.
# shellcheck disable=SC2016
rbac_wildcard_awk='
# Strips leading and trailing spaces.
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
# Strips matching single or double quotes around a value.
function unquote(s,    c) {
  s = trim(s)
  c = substr(s, 1, 1)
  if (length(s) >= 2 && (c == "\"" || c == q) && substr(s, length(s), 1) == c)
    s = substr(s, 2, length(s) - 2)
  return s
}
# True if a flow list such as ["get", "*"] has a * item.
function flow_has_wildcard(s,    parts, n, i) {
  sub(/[ \t]+#.*$/, "", s)
  if (s !~ /^\[.*\]$/) return 0
  n = split(substr(s, 2, length(s) - 2), parts, ",")
  for (i = 1; i <= n; i++) if (unquote(parts[i]) == "*") return 1
  return 0
}
# Remembers a finding of the current document.
function add(field, line) {
  found++
  f_line[found] = FNR; f_field[found] = field; f_content[found] = trim(line)
}
# End of a document: prints its findings if it is a Role or ClusterRole,
# then resets the state for the next document.
function flush(    i) {
  if (kind == "Role" || kind == "ClusterRole")
    for (i = 1; i <= found; i++)
      printf "%s:%d: kind=%s name=%s field=%s line: %s\n", path, f_line[i], kind, (name == "" ? "<unknown>" : name), f_field[i], f_content[i]
  found = 0; kind = ""; name = ""; in_meta = 0; meta_indent = -1; field = ""
}
BEGIN { q = sprintf("%c", 39); flush() }
# Windows line endings.
{ sub(/\r$/, "") }
# A new YAML document starts.
/^---/ { flush(); next }
# Blank, comment and Helm directive ({{ ... }}) lines do not change the state.
/^[ \t]*$/ || /^[ \t]*#/ || /^[ \t]*[{][{]/ { next }
# A top-level key ends metadata.
{ indent = match($0, /[^ ]/) - 1; if (indent == 0) in_meta = 0 }
/^kind:/ { v = $0; sub(/^kind:/, "", v); sub(/[ \t]+#.*$/, "", v); kind = unquote(v); next }
# Inside metadata, only its own name is taken (for the report).
/^metadata:[ \t]*$/ { in_meta = 1; meta_indent = -1; next }
in_meta {
  if (meta_indent < 0) meta_indent = indent
  if (indent == meta_indent && name == "" && $0 ~ /^[ \t]*name:/) {
    v = $0; sub(/^[ \t]*name:/, "", v); name = unquote(v)
  }
  next
}
# apiGroups/resources/verbs: a flow list on the same line is checked here;
# otherwise the field is remembered and its block items follow.
/^[ \t]*(-[ \t]+)?(apiGroups|resources|verbs):/ {
  v = $0; sub(/^[ \t]*(-[ \t]+)?/, "", v)
  field = v; sub(/:.*/, "", field)
  sub(/^[^:]*:/, "", v); v = trim(v)
  if (v != "") { if (flow_has_wildcard(v)) add(field, $0); field = "" }
  next
}
# A block item (- "*") of the remembered field.
field != "" && /^[ \t]*-([ \t]|$)/ {
  v = $0; sub(/^[ \t]*-/, "", v); sub(/[ \t]+#.*$/, "", v)
  if (unquote(v) == "*") add(field, $0)
  next
}
# Any other key ends the list.
/^[ \t]*(-[ \t]+)?[^ \t:]+:/ { field = "" }
END { flush() }
'

# scan_rbac_wildcards <dir> <display-prefix> runs the check above on every
# template under <dir>: the chart's own templates/ and those of its subcharts
# under charts/. Findings are printed with <display-prefix> in front of the
# path relative to <dir>.
scan_rbac_wildcards() {
  local dir="$1" prefix="$2" file rel
  # Every .yaml/.yml/.tpl file under <dir>; only those inside a templates/
  # directory are checked.
  while IFS= read -r file; do
    rel="${file#"${dir}"/}"
    case "/${rel}" in
      */templates/*) awk -v path="${prefix}${rel}" "${rbac_wildcard_awk}" "${file}" ;;
    esac
  done < <(find -L "${dir}" -type f \( -name '*.yaml' -o -name '*.yml' -o -name '*.tpl' \) | sort)
}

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
chart_prefix=""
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

  echo ""
  echo "[platform-ci-toolkit] === RBAC wildcard check: ${chart_dir} ==="
  # Findings show paths relative to the scanned directory, e.g.
  # redis-operator/charts/helm/redis-operator/templates/role.yaml.
  chart_prefix="${chart_dir#"${scan_dir}"}"
  chart_prefix="${chart_prefix#/}"
  rbac_findings="$(scan_rbac_wildcards "${chart_dir}" "${chart_prefix:+${chart_prefix}/}")"
  # Any finding fails the precheck.
  if [ -n "${rbac_findings}" ]; then
    echo "[platform-ci-toolkit] Role/ClusterRole rules with * in apiGroups, resources or verbs; list the exact values instead:"
    printf '%s\n' "${rbac_findings}" | sed 's/^/  /'
    rc=1
  else
    echo "[platform-ci-toolkit] No wildcards in Roles/ClusterRoles"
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
