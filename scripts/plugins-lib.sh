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
# line below its own. A byte order mark before the first value is passed over.
json_flat() {
  LC_ALL=C awk '
    BEGIN { RS = "\001" }
    function child(   p) {
      if (kind[d] == "o") { p = path[d] "/" key; havekey = 0 }
      else if (kind[d] == "a") { p = path[d] "/" idx[d]; idx[d]++ }
      else p = ""
      return p
    }
    {
      s = $0; sub(/^\357\273\277/, "", s)
      n = length(s); i = 1; d = 0; kind[0] = ""; path[0] = ""; havekey = 0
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
# (an object, or the path of a file), and `modules` when it ships a mod. A path that leads out of the plugin is not
# followed.
plugin_hooks() {
  _files="$1/hooks/hooks.json"
  if [ -f "$1/.claude-plugin/plugin.json" ]; then
    _files="$_files $1/.claude-plugin/plugin.json"
    for _p in $(json_flat "$1/.claude-plugin/plugin.json" |
      sed -n '/\.\./d; s|^/hooks\(/[0-9][0-9]*\)\{0,1\}	string:||p'); do
      _files="$_files $1/$_p"
    done
  fi
  for _f in $_files; do
    [ -f "$_f" ] || continue
    json_flat "$_f" | sed -n 's|^/hooks/\([0-9][0-9]*/\)\{0,1\}\([^/0-9][^/]*\)	array$|\2|p; s|^/modules/0	.*|modules|p'
  done | sort -u
}

# entry_field FILE NAME FIELD: print the values below FIELD of the marketplace's entry NAME, one line each as
# json_flat does, with the path from FIELD.
entry_field() {
  json_flat "$1" | awk -F '\t' -v name="$2" -v field="$3" '
    { line[NR] = $0 }
    $2 == "string:" name && $1 ~ /^\/plugins\/[0-9]+\/name$/ { split($1, p, "/"); at = "/plugins/" p[3] "/" field "/" }
    END { for (i = 1; i <= NR; i++) if (at != "" && index(line[i], at) == 1) print substr(line[i], length(at) + 1) }
  '
}

# entry_emptied FILE NAME: print the hook events that the marketplace's entry NAME sets to an empty list.
entry_emptied() {
  entry_field "$1" "$2" hooks | awk -F '\t' '
    $1 !~ /\// { if ($2 == "array") empty[$1] = 1; next }
    { split($1, p, "/"); delete empty[p[1]] }
    END { for (e in empty) print e }
  ' | sort -u
}

# self_run DIR: print, one line each, what the skill or plugin in DIR runs, or lets run, with nobody asked at that
# moment. A pin does not move by itself to a commit that adds a line (update-plugins.sh).
#   run hook EVENT, run mod, run monitor, run mcp, run lsp   code that Claude Code starts itself, outside the sandbox
#   command FILE: LINE    a line of a command that a skill runs while it loads
#   allow FILE: LINE      a line of a front matter that lets tools run unasked, or declares hooks
#   program FILE          a file of `bin` with the name of a command, which the agent's shell can take for another one
#   packages FILE         a lock file whose npm packages Claude Code installs beside the plugin
#   manifest PATH VALUE, settings PATH VALUE, hooks-file KEY, front FILE: LINE   a field not known as plain data
# and, tab-separated, what it keeps from running, which must not go:
#   limit FILE FIELD      a field of a front matter that names the tools, or keeps a skill for a person to start
# A field is known by the list of the ones that only describe or name a file of the plugin, so one spelled in another
# way, and one that a later Claude Code reads, are printed too. `front` looks at the files that Claude Code reads as
# skills, commands, agents, or output styles; another Markdown file can hold a front matter of any kind.
self_run() (
  cd "$1" || exit
  {
    plugin_hooks . | awk '{ print ($0 == "modules") ? "run mod" : "run hook " $0 }'
    [ ! -e .mcp.json ] || echo "run mcp"
    [ ! -e .lsp.json ] || echo "run lsp"
    [ ! -e monitors ] || echo "run monitor"
    for _f in bun.lock npm-shrinkwrap.json package-lock.json; do
      [ ! -e "$_f" ] || echo "packages $_f"
    done
    for _f in bin/*; do
      case ${_f#bin/} in
        *.*) ;;
        *) [ ! -f "$_f" ] || echo "program $_f" ;;
      esac
    done
    if [ -f .claude-plugin/plugin.json ]; then
      json_flat .claude-plugin/plugin.json | LC_ALL=C awk -F '\t' '
        BEGIN {
          n = split("$schema name displayName version description author homepage repository license keywords " \
            "metadata icon documentationUrl supportUrl privacyPolicyUrl termsOfServiceUrl engines network " \
            "defaultEnabled skills types", known, " ")
          for (i = 1; i <= n; i++) plain[known[i]] = 1
        }
        { split($1, p, "/") }
        p[2] == "" || p[2] in plain { next }
        # Agents and output styles are known by the folder that they are in, below.
        p[2] == "agents" && $2 ~ /^string:(\.\/)?agents(\/|$)/ && $2 !~ /\.\./ { next }
        p[2] == "outputStyles" && $2 ~ /^string:(\.\/)?output-styles(\/|$)/ && $2 !~ /\.\./ { next }
        p[2] == "mcpServers" || p[2] == "channels" { print "run mcp" }
        p[2] == "lspServers" { print "run lsp" }
        p[2] == "monitors" || p[3] == "monitors" { print "run monitor" }
        $2 !~ /^(object|array)$/ { print "manifest", $1, $2 }
      '
    fi
    if [ -f hooks/hooks.json ]; then
      json_flat hooks/hooks.json | LC_ALL=C awk -F '\t' '
        { split($1, p, "/") }
        p[2] != "" && p[2] !~ /^(hooks|modules|description|\$schema)$/ { print "hooks-file", p[2] }
      '
    fi
    if [ -f settings.json ]; then
      json_flat settings.json | awk -F '\t' '$2 !~ /^(object|array)$/ { print "settings", $1, $2 }'
    fi
    LC_ALL=C find . -name .git -prune -o -type f -iname '*.md' -exec awk '
      BEGIN {
        n = split("name description when_to_use version license author authors metadata compatibility " \
          "argument-hint arguments tags keywords category title homepage repository icon color model effort " \
          "context agent background paths tools disallowed-tools disallowedTools disable-model-invocation " \
          "user-invocable skills maxTurns", known, " ")
        for (i = 1; i <= n; i++) plain[known[i]] = 1
        n = split("tools disallowed-tools disallowedTools disable-model-invocation", known, " ")
        for (i = 1; i <= n; i++) limits[known[i]] = 1
      }
      function tidy(s) {
        gsub(/[ \t\r]+/, " ", s); sub(/^ /, "", s); sub(/ $/, "", s)
        return s
      }
      function show(kind, s) {
        s = tidy(s)
        if (s != "") print kind, file ": " s
      }
      function end_field() {
        if (limit != "") print "limit\t" file "\t" limit
        limit = ""
      }
      FNR == 1 {
        end_field()
        key = ""; open = 0
        file = FILENAME; sub(/^\.\//, "", file)
        loaded = ("/" tolower(file) ~ /\/(skill\.md$|(commands|agents|output-styles)\/)/)
        sub(/^\357\273\277/, "")
        front = ($0 ~ /^---[ \t\r]*$/)
        if (front) next
      }
      front && /^---[ \t\r]*$/ { front = 0; next }
      # YAML ends a line at a carriage return too, so one inside a line can hide a field.
      front && ($0 ~ /\r./ || $0 !~ /^[ \t]*(#.*)?\r?$/) {
        if ($0 ~ /^[A-Za-z_][A-Za-z0-9_-]*:/) { end_field(); key = $0; sub(/:.*/, "", key) }
        else if ($0 !~ /^([ \t]|- )/) { end_field(); key = "" }
        if (key ~ /^(allowed-tools|hooks)$/ || (key !~ /^dis/ && tolower($0) ~ /(allowed.?tools|hooks)["\047]?[ \t]*:/))
          show("allow", $0)
        else if (loaded && (!(key in plain) || $0 ~ /\r./)) show("front", $0)
        if (key in limits) limit = tidy(limit " " $0)
      }
      # A command stands between !` and the next backtick, or in a fence that ```! opens. The mark counts at the start
      # of a line or after white space, not after a letter, as in `include!`. The whole lines are printed, so a command
      # that Claude Code reads in another way than this does is seen too.
      open {
        show("command", $0)
        s = tidy($0)
        if (open == 1 ? index(s, "`") : match(s, /^`+/) && RLENGTH >= open) open = 0
        next
      }
      match($0, /```+!/) { open = RLENGTH - 1; show("command", $0); next }
      match($0, /(^|[^!-~])!`/) {
        show("command", $0)
        s = " " $0
        while (match(s, /[^!-~]!`/)) {
          s = substr(s, RSTART + RLENGTH)
          i = index(s, "`")
          if (!i) { open = 1; break }
          s = substr(s, i + 1)
        }
      }
      END { end_field() }
    ' {} +
  } | LC_ALL=C sort -u
)
