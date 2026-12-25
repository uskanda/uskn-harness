#!/bin/sh
# The names an external skill's text tells the agent to fetch: npm and PyPI packages, and web domains. A name that
# does not exist can be registered by anyone, and the agent would then install what they put there (README
# 「固定の更新」). scripts/update-plugins.sh runs this on every pinned external skill and plugin; it reaches the
# network, so `make verify` does not.
# Only the Markdown files are read: the text the agent follows. A domain is checked at its registrable name.
# Usage: check-names.sh --list DIR...   print `npm NAME`, `pypi NAME`, and `domain HOST`, one per line, sorted
#        check-names.sh DIR...          look each one up; print `missing KIND NAME` for one that does not exist and
#                                       `unchecked KIND NAME` for one the lookup could not answer; exit 1 on a missing
#   USKN_NAMES_NPM   the npm registry (default: https://registry.npmjs.org); a package is <registry>/<name>
#   USKN_NAMES_PYPI  the PyPI JSON API (default: https://pypi.org/pypi); a package is <api>/<name>/json
#   USKN_NAMES_WEB   what goes before a domain to reach it (default: https://)
set -eu
list=no
if [ "${1:-}" = --list ]; then
  list=yes
  shift
fi
[ $# -ge 1 ] || { echo "usage: check-names.sh [--list] DIR..." >&2; exit 2; }

names() {
  find "$@" -type f -iname '*.md' -exec cat {} + 2>/dev/null | LC_ALL=C awk '
    function npm_name(t) {
      if (t ~ /^@/) { sub(/^@/, "", t); sub(/@.*/, "", t); t = "@" t } else sub(/@.*/, "", t)
      if (t ~ /^(@[a-z0-9._~-]+\/)?[a-z0-9._~-]+$/ && t !~ /^[._]/ && t !~ /\.(js|mjs|cjs|json|tgz)$/) return t
      return ""
    }
    function pypi_name(t) {
      sub(/\[.*/, "", t); sub(/[=<>!~;@].*/, "", t)
      if (t ~ /^[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?$/ && t !~ /\.(txt|whl|gz|zip|toml|py)$/) return t
      return ""
    }
    # take KIND START ALL: print the names among the words from START; ALL is 0 when only the first one is a
    # package (the rest are arguments of the program it runs).
    function take(kind, start, all,   j, t, v) {
      for (j = start; j <= nw; j++) {
        t = w[j]
        if (t == "\001") return
        if (t ~ /^(--from|--package|-p|--with)$/) {
          j++
          v = (kind == "npm") ? npm_name(w[j]) : pypi_name(w[j])
          if (v != "") print kind, v
          # With the package named, the next word is the command it runs.
          if (!all) return
          continue
        }
        if (t ~ /^--(from|package|with)=/) {
          sub(/^--[a-z]+=/, "", t)
          v = (kind == "npm") ? npm_name(t) : pypi_name(t)
          if (v != "") print kind, v
          if (!all) return
          continue
        }
        if (t ~ /^(-r|-e|-c|--requirement|--editable|--constraint|--prefix|-C|--dir|--registry|--index-url|-i|--python)$/) { j++; continue }
        if (t ~ /^-/) continue
        if (t ~ /[<>$%{}*:\\]/ || (t ~ /\// && t !~ /^@[^\/]+\/[^\/]+$/)) { if (!all) return; continue }
        v = (kind == "npm") ? npm_name(t) : pypi_name(t)
        if (v != "") print kind, v
        if (!all) return
      }
    }
    # A fenced block is code throughout; elsewhere, only the code spans are, so prose such as "after npm install
    # completes" names nothing.
    /^[ \t]*(```|~~~)/ { fence = !fence; next }
    {
      if (fence) line = $0
      else {
        line = ""; k = split($0, seg, "`")
        for (j = 2; j <= k; j += 2) line = line " \001 " seg[j]
      }
      # Quotes go; the marks that end a command become a word of their own.
      gsub(/["\047]/, "", line)
      gsub(/[;|&(),]/, " \001 ", line)
      nw = split(line, w, /[ \t]+/)
      for (i = 1; i <= nw; i++) {
        a = w[i]; b = (i + 1 <= nw) ? w[i + 1] : ""; c = (i + 2 <= nw) ? w[i + 2] : ""
        if (a == "npm" && (b == "install" || b == "i" || b == "add")) take("npm", i + 2, 1)
        else if (a == "npm" && b == "exec") take("npm", i + 2, 0)
        else if (a == "npx" || a == "bunx" || a == "pnpx") take("npm", i + 1, 0)
        else if ((a == "pnpm" || a == "yarn") && b == "dlx") take("npm", i + 2, 0)
        else if ((a == "pnpm" || a == "yarn" || a == "bun") && b == "add") take("npm", i + 2, 1)
        else if ((a == "pip" || a == "pip3") && b == "install") take("pypi", i + 2, 1)
        else if (a == "-m" && b == "pip" && c == "install") take("pypi", i + 3, 1)
        else if (a == "uv" && b == "pip" && c == "install") take("pypi", i + 3, 1)
        else if (a == "uv" && b == "tool" && c == "install") take("pypi", i + 3, 1)
        else if (a == "uv" && b == "tool" && c == "run") take("pypi", i + 3, 0)
        else if (a == "uv" && b == "add") take("pypi", i + 2, 1)
        else if (a == "pipx" && b == "install") take("pypi", i + 2, 1)
        else if (a == "pipx" && b == "run") take("pypi", i + 2, 0)
        else if (a == "uvx") take("pypi", i + 1, 0)
      }
      s = $0
      while (match(s, /https?:\/\/[A-Za-z0-9.-]+/)) {
        h = tolower(substr(s, RSTART, RLENGTH)); s = substr(s, RSTART + RLENGTH)
        sub(/^https?:\/\//, "", h); sub(/\.+$/, "", h)
        if (h !~ /\./ || h ~ /^[0-9.]+$/) continue
        if (h ~ /(^|\.)(localhost|example|invalid|test|local|internal|lan|corp|home|arpa)$/) continue
        if (h ~ /(^|\.)example\.(com|net|org)$/) continue
        # The registrable domain: a name below it that does not exist can be taken by no one.
        k = split(h, part, ".")
        n2 = (k >= 3 && part[k] ~ /^[a-z][a-z]$/ && part[k - 1] ~ /^(co|com|ac|or|ne|go|net|org|gov|edu)$/) ? 3 : 2
        h = part[k - n2 + 1]
        for (m = k - n2 + 2; m <= k; m++) h = h "." part[m]
        print "domain", h
      }
    }
  ' | sort -u
}

if [ "$list" = yes ]; then
  names "$@"
  exit 0
fi

npm=${USKN_NAMES_NPM:-https://registry.npmjs.org}
pypi=${USKN_NAMES_PYPI:-https://pypi.org/pypi}
web=${USKN_NAMES_WEB:-https://}
status=0
names "$@" >"${TMPDIR:-/tmp}/uskn-names.$$"
while read -r kind name; do
  case $kind in
    npm) url="$npm/$name" ;;
    pypi) url="$pypi/$name/json" ;;
    domain) url="$web$name" ;;
  esac
  # A registry's 404, or a file a test's registry lacks, means the package does not exist; anything else, such as a
  # rate limit or a server error, is unchecked. A domain exists when its host answers at all, or when it has name
  # servers (its top name may have no address, as githubusercontent.com); it does not when its name cannot be
  # looked up and it has no name servers. A dig that fails, as one that times out, says neither, though it prints
  # why. Only the first byte is asked for, so a large page does not time out.
  verdict=unchecked
  for try in 1 2; do
    code=0
    http=$(curl -sS -o /dev/null -r 0-0 -w '%{http_code}' --max-time 20 "$url" 2>/dev/null) || code=$?
    if [ "$kind" = domain ]; then
      case $code:$http in
        0:* | *:[1-5]??) verdict=exists ;;
        *)
          if command -v dig >/dev/null 2>&1; then
            if ! servers=$(dig +short NS "$name" 2>/dev/null); then
              :
            elif [ -n "$servers" ]; then
              verdict=exists
            elif [ "$code" = 6 ] || [ "$code" = 37 ]; then
              verdict=missing
            fi
          elif [ "$code" = 6 ] || [ "$code" = 37 ]; then
            verdict=missing
            [ "$try" = 1 ] && { sleep 2; continue; }
          fi
          ;;
      esac
      break
    fi
    case $code:$http in
      0:000 | 0:2??) verdict=exists ;;
      0:404 | 37:*) verdict=missing ;;
      *) verdict=unchecked ;;
    esac
    break
  done
  case $verdict in
    missing) echo "missing $kind $name"; status=1 ;;
    unchecked) echo "unchecked $kind $name" ;;
  esac
done <"${TMPDIR:-/tmp}/uskn-names.$$"
rm -f "${TMPDIR:-/tmp}/uskn-names.$$"
exit "$status"
