#!/bin/sh
# PreToolUse hook for Bash, for a product repository whose main branch has no branch protection.
# In a cloud session it blocks the agent's `git push` that would update main. Elsewhere it allows everything.
# It reads the hook input as JSON on stdin; exit 2 blocks the call and shows stderr to the agent.
# This file and the settings beside it replace templates/product/.claude/settings.json when init places them.
[ "${CLAUDE_CODE_REMOTE:-}" = true ] || exit 0

MAIN=main
branch=$(git -C "${CLAUDE_PROJECT_DIR:-.}" symbolic-ref --short -q HEAD 2>/dev/null || true)

verdict=$(awk -v main="$MAIN" -v branch="$branch" '
  BEGIN { RS = "\001" }
  {
    # The string value of the first "command" key, unescaped.
    s = $0
    p = match(s, /"command"[ \t\r\n]*:[ \t\r\n]*"/)
    if (!p) { print "allow"; exit }
    i = RSTART + RLENGTH; n = length(s); cmd = ""
    while (i <= n) {
      c = substr(s, i, 1)
      if (c == "\\") {
        e = substr(s, i + 1, 1)
        if (e == "n") cmd = cmd "\n"; else if (e == "t") cmd = cmd " "; else cmd = cmd e
        i += 2; continue
      }
      if (c == "\"") break
      cmd = cmd c; i++
    }
    # Split into simple commands at ; & | and newlines, then into words without quotes.
    gsub(/[;&|()\n]/, "\n", cmd)
    nseg = split(cmd, seg, "\n")
    for (k = 1; k <= nseg; k++) if (blocks(seg[k])) { print "block"; exit }
    print "allow"
  }
  # The branch a refspec updates: the part after the last colon, HEAD standing for the current branch.
  function dest(ref,   d) {
    sub(/^\+/, "", ref)
    d = ref
    sub(/^.*:/, "", d)
    if (d == "HEAD") d = branch
    sub(/^refs\/heads\//, "", d)
    return d
  }
  function blocks(line,   w, nw, j, npos) {
    gsub(/["\047]/, "", line)
    nw = split(line, w, /[ \t]+/)
    for (j = 1; j <= nw; j++) if (w[j] == "git" || w[j] ~ /\/git$/) break
    if (j > nw) return 0
    # Options before the subcommand; -C and -c take a value.
    for (j++; j <= nw; j++) {
      if (w[j] == "") continue
      if (w[j] == "-C" || w[j] == "-c") { j++; continue }
      if (w[j] ~ /^-/) continue
      break
    }
    if (j > nw || w[j] != "push") return 0
    npos = 0
    for (j++; j <= nw; j++) {
      if (w[j] == "") continue
      if (w[j] == "--all" || w[j] == "--mirror" || w[j] == "--branches") return 1
      if (w[j] == "-o" || w[j] == "--push-option" || w[j] == "--repo" || w[j] == "--receive-pack" || w[j] == "--exec") { j++; continue }
      if (w[j] ~ /^-/) continue
      npos++
      if (npos == 1) continue
      if (dest(w[j]) == main) return 1
    }
    # No refspec: git pushes the current branch.
    if (npos <= 1 && branch == main) return 1
    return 0
  }
')

if [ "$verdict" = block ]; then
  echo "Blocked: this repository's $MAIN has no branch protection, so a cloud session does not push to $MAIN. Push a branch and open a pull request." >&2
  exit 2
fi
exit 0
