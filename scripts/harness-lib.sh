# shellcheck shell=sh disable=SC2154
# Shared helpers for the checks that look at a change: reading the settings file and finding the base commit.
# Source it after setting `root` to the repository's top directory.

HARNESS_CONF=harness.conf

# conf KEY DEFAULT: print the value of KEY in the settings file, or DEFAULT when the file or the key is missing.
conf() {
  _value=
  if [ -f "$root/$HARNESS_CONF" ]; then
    _value=$(awk -v k="$1" '
      /^[ \t]*(#|$)/ { next }
      {
        line = $0
        i = index(line, "=")
        if (i == 0) next
        key = substr(line, 1, i - 1); val = substr(line, i + 1)
        gsub(/^[ \t]+|[ \t]+$/, "", key); gsub(/^[ \t]+|[ \t]+$/, "", val)
        if (key == k) { print val; exit }
      }
    ' "$root/$HARNESS_CONF")
  fi
  if [ -n "$_value" ]; then printf '%s\n' "$_value"; else printf '%s\n' "$2"; fi
}

# matches PATH PATTERNS: succeed when PATH matches one of the space-separated glob patterns (`*` crosses `/`).
matches() {
  _path=$1
  set -f
  # shellcheck disable=SC2086
  set -- $2
  set +f
  for _pat in "$@"; do
    # shellcheck disable=SC2254
    case $_path in $_pat) return 0 ;; esac
  done
  return 1
}

# base_commit: print the commit the change starts from, or nothing when there is no integration branch to compare.
# On the integration branch itself, the remote tip is the base; elsewhere, the fork point with the integration branch.
base_commit() {
  _branch=$(conf base_branch main)
  _current=$(git -C "$root" symbolic-ref --quiet --short HEAD 2>/dev/null || true)
  if [ "$_current" = "$_branch" ]; then
    git -C "$root" rev-parse --verify --quiet "refs/remotes/origin/$_branch^{commit}" || true
    return 0
  fi
  for _ref in "refs/remotes/origin/$_branch" "refs/heads/$_branch"; do
    if git -C "$root" rev-parse --verify --quiet "$_ref^{commit}" >/dev/null; then
      git -C "$root" merge-base "$_ref" HEAD || true
      return 0
    fi
  done
}

# trailers RANGE KEY: print the values of the trailer KEY in the non-merge commits of RANGE, one per line.
trailers() {
  git -C "$root" log --no-merges --format='%(trailers:key='"$2"',valueonly,separator=%x0a)' "$1" | sed '/^$/d'
}
