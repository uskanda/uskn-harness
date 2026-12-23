# shellcheck shell=sh
# The external plugins of the marketplace (.claude-plugin/marketplace.json), for check-versions.sh and
# update-plugins.sh. Shell and awk only (ADR-0007).

# market_plugins FILE: print `name sha` for each plugin entry whose source is an object (a plugin fetched from
# elsewhere); sha is `-` when the entry pins none. An entry with a path for its source is this repository's own.
market_plugins() {
  awk '
    BEGIN { RS = "\001" }
    {
      s = $0; n = length(s); i = 1; depth = 0; key = ""; inplugins = 0
      while (i <= n) {
        c = substr(s, i, 1)
        if (c == "{" || c == "[") {
          depth++
          if (c == "{" && inplugins && depth == 3) { name = ""; sha = ""; external = 0 }
          if (c == "{" && inplugins && depth == 4 && key == "source") external = 1
          if (depth == 2 && key == "plugins") inplugins = 1
          key = ""; i++; continue
        }
        if (c == "}" || c == "]") {
          if (c == "}" && inplugins && depth == 3 && external) print name, (sha == "" ? "-" : sha)
          if (depth == 2) inplugins = 0
          depth--; key = ""; i++; continue
        }
        if (c == "\"") {
          v = ""; i++
          while (i <= n) {
            c = substr(s, i, 1)
            if (c == "\\") { v = v substr(s, i + 1, 1); i += 2; continue }
            if (c == "\"") { i++; break }
            v = v c; i++
          }
          # A string followed by a colon is a key; otherwise it is the value of the last key.
          rest = substr(s, i); sub(/^[ \t\r\n]*/, "", rest)
          if (substr(rest, 1, 1) == ":") { key = v; continue }
          if (inplugins && depth == 3 && key == "name") name = v
          if (inplugins && depth == 4 && key == "sha") sha = v
          continue
        }
        i++
      }
    }
  ' "$1"
}

# json_flat FILE: print one line for each value of a JSON file, `PATH<TAB>TYPE`. PATH names the value from the top,
# as `/plugins/0/name`; TYPE is `object`, `array`, `string:<text>`, or `literal:<text>`. An empty array has no
# line below its own.
json_flat() {
  awk '
    BEGIN { RS = "\001" }
    function child(   p) {
      if (kind[d] == "o") { p = path[d] "/" key; havekey = 0 }
      else if (kind[d] == "a") { p = path[d] "/" idx[d]; idx[d]++ }
      else p = ""
      return p
    }
    {
      s = $0; n = length(s); i = 1; d = 0; kind[0] = ""; path[0] = ""; havekey = 0
      while (i <= n) {
        c = substr(s, i, 1)
        if (c ~ /[ \t\r\n,:]/) { i++; continue }
        if (c == "}" || c == "]") { d--; havekey = 0; i++; continue }
        if (c == "{" || c == "[") {
          p = child()
          printf "%s\t%s\n", p, (c == "{" ? "object" : "array")
          d++; kind[d] = (c == "{" ? "o" : "a"); path[d] = p; idx[d] = 0; havekey = 0
          i++; continue
        }
        if (c == "\"") {
          v = ""; i++
          while (i <= n) {
            c = substr(s, i, 1)
            if (c == "\\") { v = v substr(s, i + 1, 1); i += 2; continue }
            if (c == "\"") { i++; break }
            v = v c; i++
          }
          if (kind[d] == "o" && !havekey) { key = v; havekey = 1; continue }
          printf "%s\tstring:%s\n", child(), v
          continue
        }
        v = ""
        while (i <= n && substr(s, i, 1) !~ /[ \t\r\n,:}\]]/) { v = v substr(s, i, 1); i++ }
        printf "%s\tliteral:%s\n", child(), v
      }
    }
  ' "$1"
}

# plugin_hooks DIR: print the hook events the plugin in DIR declares, from hooks/hooks.json and from its manifest
# (an object, or the path of a file), and `modules` when it ships a mod.
plugin_hooks() {
  _files="$1/hooks/hooks.json"
  if [ -f "$1/.claude-plugin/plugin.json" ]; then
    _files="$_files $1/.claude-plugin/plugin.json"
    for _p in $(json_flat "$1/.claude-plugin/plugin.json" | sed -n 's|^/hooks\(/[0-9][0-9]*\)\{0,1\}	string:||p'); do
      _files="$_files $1/$_p"
    done
  fi
  for _f in $_files; do
    [ -f "$_f" ] || continue
    json_flat "$_f" | sed -n 's|^/hooks/\([^/0-9][^/]*\)	array$|\1|p; s|^/modules/0	.*|modules|p'
  done | sort -u
}

# entry_emptied FILE NAME: print the hook events that the marketplace's entry NAME sets to an empty list.
entry_emptied() {
  json_flat "$1" | awk -F '\t' -v name="$2" '
    $2 == "string:" name && $1 ~ /^\/plugins\/[0-9]+\/name$/ { split($1, p, "/"); at = "/plugins/" p[3] "/hooks/" }
    { line[NR] = $1; type[NR] = $2 }
    END {
      if (at == "") exit
      for (j = 1; j <= NR; j++) {
        if (index(line[j], at) != 1 || type[j] != "array") continue
        ev = substr(line[j], length(at) + 1)
        if (ev ~ /\//) continue
        filled = 0
        for (k = 1; k <= NR; k++) if (line[k] == at ev "/0") filled = 1
        if (!filled) print ev
      }
    }
  ' | sort -u
}
