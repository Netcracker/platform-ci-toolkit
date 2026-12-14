# rbac-wildcards.awk prints one line per * item in apiGroups, resources or
# verbs of a Role or ClusterRole in `helm template` output.
#
# It reads the rendered manifests, not the raw templates, so a * that comes
# from values, include or a helper is caught too. Each finding names the
# template it was rendered from (helm's "# Source:" comment), the kind, the
# rendered name, the rule index and field, and the line itself. Block
# (- "*") and flow (["*"]) lists are both handled.
#
# Kept to POSIX awk: the image runs BusyBox awk.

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
  f_field[found] = (rule >= 0 ? "rules[" rule "]." : "") field
  f_content[found] = trim(line)
}
# End of a document: prints its findings if it is a Role or ClusterRole,
# then resets the state for the next document.
function flush(    i) {
  if (kind == "Role" || kind == "ClusterRole")
    for (i = 1; i <= found; i++)
      printf "%s: kind=%s name=%s field=%s line: %s\n", (source == "" ? "<unknown>" : source), kind, (name == "" ? "<unknown>" : name), f_field[i], f_content[i]
  found = 0; kind = ""; name = ""; source = ""
  in_meta = 0; meta_indent = -1; in_rules = 0; rule_indent = -1; rule = -1; field = ""
}
BEGIN { q = sprintf("%c", 39); flush() }
# Windows line endings.
{ sub(/\r$/, "") }
# A new YAML document starts.
/^---/ { flush(); next }
# helm template puts the source template path in front of each document.
/^# Source: / { source = $0; sub(/^# Source: /, "", source); next }
# Blank and comment lines do not change the state.
/^[ \t]*$/ || /^[ \t]*#/ { next }
# A top-level key ends metadata and rules (a top-level - is a rules item).
{ indent = match($0, /[^ ]/) - 1; if (indent == 0 && $0 !~ /^-/) { in_meta = 0; in_rules = 0 } }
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
/^rules:/ { in_rules = 1; rule_indent = -1; next }
# A list item at the indent of the first one starts the next rule.
in_rules && /^[ \t]*-([ \t]|$)/ {
  if (rule_indent < 0) rule_indent = indent
  if (indent == rule_indent) { rule++; field = "" }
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
