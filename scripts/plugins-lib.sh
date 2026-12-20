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
