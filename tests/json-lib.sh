# shellcheck shell=sh
# Read JSON settings files without tools the systems do not ship.

# json_paths FILE: print one line per scalar value, `path=value`. Keys join with `.`, an array element adds `[]`.
# Strings print unescaped (`\"` and `\\` only); true, false, null, and numbers print as written.
json_paths() {
  awk '
    BEGIN { RS = "\001" }
    {
      s = $0; n = length(s); i = 1; depth = 0
      while (i <= n) {
        c = substr(s, i, 1)
        if (c == "{") { depth++; kind[depth] = "o"; key[depth] = ""; expect[depth] = "key"; i++; continue }
        if (c == "[") { depth++; kind[depth] = "a"; key[depth] = "[]"; i++; continue }
        if (c == "}" || c == "]") { depth--; i++; continue }
        if (c == ",") { if (kind[depth] == "o") expect[depth] = "key"; i++; continue }
        if (c == ":") { expect[depth] = "value"; i++; continue }
        if (c ~ /[ \t\r\n]/) { i++; continue }
        if (c == "\"") {
          v = ""; i++
          while (i <= n) {
            c = substr(s, i, 1)
            if (c == "\\") { v = v substr(s, i + 1, 1); i += 2; continue }
            if (c == "\"") { i++; break }
            v = v c; i++
          }
          if (kind[depth] == "o" && expect[depth] == "key") { key[depth] = v; continue }
          emit(v); continue
        }
        v = ""
        while (i <= n) {
          c = substr(s, i, 1)
          if (c ~ /[,}\] \t\r\n]/) break
          v = v c; i++
        }
        emit(v)
      }
    }
    function emit(v,   p, d) {
      p = ""
      for (d = 1; d <= depth; d++) {
        if (kind[d] == "a") p = p "[]"
        else p = p (p == "" ? "" : ".") key[d]
      }
      print p "=" v
    }
  ' "$1"
}

# json_values FILE PATH: print the values at PATH, one per line.
json_values() {
  json_paths "$1" | awk -v p="$2=" 'index($0, p) == 1 { print substr($0, length(p) + 1) }'
}

# json_has FILE PATH VALUE: PATH holds VALUE.
json_has() {
  json_values "$1" "$2" | grep -qxF -- "$3"
}
