#!/bin/sh
# The improvement loops (README「改善のループ」). A person's scheduler starts `loop.sh run` once a day, in the
# clone the loops work on. This script is the start command: it alone pushes and writes to GitHub, with the
# person's credentials; the agents it starts have none (scripts/loop-agent.sh).
# INV-12: nothing here applies a change. A change goes out as a draft pull request with its eval results, a report
# without a change as an issue, and the one reference moved is `stable`, to a commit that passed the evals. The one
# change merged without a person is the pins of the external skills and plugins (scripts/loop-pins.sh). The one kind
# of pull request closed without a person is the loop's own for the assumptions, when a newer one replaces it.
# Usage: loop.sh run                     one daily run of every loop
#        loop.sh push COMMIT REF         push COMMIT to REF; only refs/heads/loop/* and refs/heads/stable
#        loop.sh advance COMMIT          move stable to COMMIT; only with the record of a pass
#        loop.sh stale [VERSIONS]        print the entries of the version list checked more than 90 days ago
#        loop.sh old-assumptions VERSION [FILE]   print the assumptions checked on an older Claude Code
#        loop.sh recheck VERSION COMMIT  check the assumptions of COMMIT that are older than VERSION, and report
#        loop.sh remeasure COMMIT        print the results of leaving each part out, and the retirement proposals
#        loop.sh audits COMMIT           print the results of the two audits on COMMIT
#   USKN_LOOP_GH     the GitHub CLI (default: gh)
#   USKN_LOOP_FINDER a stand-in for scripts/find-versions.js (for tests)
#   USKN_LOOP_PROBE  a stand-in for scripts/probe-assumptions.js run (for tests)
#   USKN_LOOP_REPO   owner/name on GitHub (default: read from the remote origin)
#   USKN_EVAL_REPO   where the eval tasks are cloned from (default: origin's address with -evals added)
#   USKN_EVAL_TASKS  a checkout of the eval tasks to use as it is
#   USKN_LOOP_TODAY  today's date, YYYY-MM-DD (default: the clock's)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/loop-lib.sh
. "$here/loop-lib.sh"
# The loops run on the Claude subscription: no API key is in the environment of anything started from here.
unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDE_API_KEY
# The loops judge the commit's parts alone: a plugin added for an eval asked by hand stays out (eval.sh).
unset USKN_EVAL_WITH
gh=${USKN_LOOP_GH:-gh}
today=${USKN_LOOP_TODAY:-$(date -u +%Y-%m-%d)}

usage() {
  sed -n '/^# Usage:/,/ audits COMMIT /p' "$0" | sed 's/^# //' >&2
  exit 2
}

say() {
  echo "loop: $*" >&2
}

# push COMMIT REF: the only push in the loops.
push() {
  case $2 in
    refs/heads/stable | refs/heads/loop/?*) ;;
    *) say "refusing to push to $2: only refs/heads/loop/* and refs/heads/stable"; return 1 ;;
  esac
  git check-ref-format "$2" || { say "refusing to push to $2: not a reference name"; return 1; }
  commit=$(git -C "$root" rev-parse --verify --quiet "$1^{commit}") || { say "$1 is not a commit"; return 1; }
  # The pre-push hook verifies the working tree, which is not what is pushed here.
  git -C "$root" -c core.hooksPath=/dev/null push -q origin "$commit:$2"
}

advance() {
  commit=$(git -C "$root" rev-parse --verify --quiet "$1^{commit}") || { say "$1 is not a commit"; return 1; }
  if ! sh "$here/eval.sh" passed "$commit"; then
    say "refusing to move stable to $commit: no record that it passed the evals"
    return 1
  fi
  push "$commit" refs/heads/stable
  say "stable is now $commit"
}

# issue TITLE BODY-FILE: a report without a change.
issue() {
  "$gh" issue create --repo "$(repo_slug)" --title "$1" --body-file "$2" >&2
}

# stale [VERSIONS]: print `name ref checked` for each entry checked more than STALE_DAYS days before today. The external
# skills and plugins are left out: update-plugins.sh reads their upstreams every week.
stale() {
  LC_ALL=C awk -v today="$today" -v limit="$STALE_DAYS" '
    # Days since a fixed day, for a date of the proleptic Gregorian calendar.
    function days(s,   y, m, d) {
      y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
      if (m <= 2) { y--; m += 12 }
      return 365 * y + int(y / 4) - int(y / 100) + int(y / 400) + int((153 * (m - 3) + 2) / 5) + d
    }
    /^[ \t]*(#|$)/ { next }
    $1 ~ /^(skill|plugin|optional|trial)$/ { next }
    NF == 7 && days(today) - days($5) > limit { print $2, $3, $5 }
  ' "${1:-$root/versions.txt}"
}

# old_assumptions VERSION [FILE]: print a list item for each assumption checked on a version older than VERSION.
old_assumptions() {
  LC_ALL=C awk -F '|' -v now="$1" '
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    function rank(v,   p) { split(v, p, "."); return p[1] * 100000000 + p[2] * 10000 + p[3] }
    /^\|/ {
      rows++
      if (rows <= 2) next
      v = trim($3)
      if (v ~ /^[0-9]+\.[0-9]+\.[0-9]+$/ && rank(v) < rank(now)) printf "- %s（確かめた版 %s）\n", trim($2), v
    }
  ' "${2:-$root/docs/assumptions.md}"
}

# ledger COMMIT: print `part<TAB>sensor<TAB>owner-mark` for each row of the commit's parts ledger.
ledger() {
  git -C "$root" show "$1:docs/parts.md" | LC_ALL=C awk -F '|' '
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    /^\| *`/ { part = trim($2); gsub(/`/, "", part); sensor = trim($4); gsub(/`/, "", sensor)
      printf "%s\t%s\t%s\n", part, sensor, trim($6) }
  '
}

# left_out COMMIT PART: print the results of leaving PART out against the base sets in $tmp, as
# `detail<TAB>verdict<TAB>cost`, for a row of the re-measurement's tables.
left_out() {
  sh "$here/eval.sh" score "$1" 1 "$2" >"$tmp/c"
  sh "$here/eval.sh" table "$tmp/b1" "$tmp/b2" "$tmp/c" >"$tmp/table"
  detail=$(awk '{ printf "%s%s %s/3→%s/3", sep, $1, $2, $4; sep = "、" }' "$tmp/table")
  verdict=差なし
  if grep -q ' 改善$' "$tmp/table"; then verdict=改善; fi
  if grep -q ' 悪化$' "$tmp/table"; then verdict=悪化; fi
  cost=$(sh "$here/eval.sh" costs "$1" "$1" "$2" | LC_ALL=C awk -F '\t' '$1 == "合計" { printf "費用 %s、時間 %s", $5, $9 }')
  printf '%s\t%s\t%s\n' "$detail" "$verdict" "${cost:-費用の記録が無い}"
}

# remeasure COMMIT: leave out, one at a time, each part an eval task touches (its sensor is `eval:`), and the
# whole plugin once as the control. A part sensed by a test only is listed apart and not run: leaving it out
# could show no difference, which says nothing of whether it is needed.
remeasure() {
  commit=$(git -C "$root" rev-parse --verify --quiet "$1^{commit}") || { say "$1 is not a commit"; return 1; }
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-remeasure.XXXXXX")
  sh "$here/eval.sh" score "$commit" 1 >"$tmp/b1"
  sh "$here/eval.sh" score "$commit" 2 >"$tmp/b2"
  : >"$tmp/proposals"
  : >"$tmp/unmeasurable"
  tab=$(printf '\t')
  echo "## 部品の測り直し"
  echo
  echo "- 対象：\`$commit\`"
  echo "- 評価の課題が触れる部品（センサーが \`eval:\` の部品）を1つずつ外し、課題ごとに3回実行した。外さない2回の実行の差が、ぶれの幅である。"
  echo "- 費用と時間は、外さない2回との比べである。判定は合否を変えない。"
  echo
  echo "| 部品 | 外した結果（外す前→外した後） | 判定 | 費用と時間 | 所有者の指定 |"
  echo "|---|---|---|---|---|"
  ledger "$commit" >"$tmp/ledger"
  while IFS=$tab read -r part sensor kept; do
    case $sensor in
      *eval:*) ;;
      *)
        echo "- \`$part\`：$sensor" >>"$tmp/unmeasurable"
        continue
        ;;
    esac
    # A part that is not a path of the commit, such as a command, cannot be left out.
    if ! git -C "$root" cat-file -e "$commit:$part" 2>/dev/null; then
      echo "| \`$part\` | 外せない | 対象外 | - | $kept |"
      continue
    fi
    # Its own command, so a set that measured nothing (eval.sh exits 4) stops the re-measurement.
    left_out "$commit" "$part" >"$tmp/row"
    IFS=$tab read -r detail verdict cost <"$tmp/row"
    echo "| \`$part\` | $detail | $verdict | $cost | $kept |"
    # The owner's mark keeps a part out of the proposals; it is measured all the same.
    if [ "$verdict" != 悪化 ] && [ -z "$kept" ]; then
      echo "- \`$part\`：外しても、どの課題にもぶれの幅を超える悪化が無い" >>"$tmp/proposals"
    fi
  done <"$tmp/ledger"
  if git -C "$root" cat-file -e "$commit:plugin" 2>/dev/null; then
    left_out "$commit" plugin >"$tmp/row"
    IFS=$tab read -r detail verdict cost <"$tmp/row"
    echo
    echo "## 対照"
    echo
    echo "プラグインを丸ごと外した組である。部品の差を読む目安で、退役の提案には出さない。"
    echo
    echo "| 組 | 外した結果（外す前→外した後） | 判定 | 費用と時間 |"
    echo "|---|---|---|---|"
    echo "| プラグインなし（\`plugin\`） | $detail | $verdict | $cost |"
  fi
  echo
  echo "## 測れない部品（テストで確かめる物）"
  echo
  echo "センサーがテストだけで、評価の課題が触れない部品である。外して測らず、退役の提案にも出さない。"
  echo
  if [ -s "$tmp/unmeasurable" ]; then cat "$tmp/unmeasurable"; else echo "無い。"; fi
  echo
  echo "## 退役の提案"
  echo
  if [ -s "$tmp/proposals" ]; then cat "$tmp/proposals"; else echo "提案は無い。"; fi
  rm -rf "$tmp"
}

# probe_model: ask the agent for one word, and print the model that answered. What the start printed is kept in
# $state/loop/probe.out, so a run that learns no model can say why (probe_failure).
probe_model() {
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-probe.XXXXXX")
  mkdir "$tmp/work"
  echo 'Reply with the word ok.' >"$tmp/prompt"
  sh "$here/loop-agent.sh" "$tmp/work" "$tmp/prompt" >"$state/loop/probe.out" 2>&1 || true
  sed -n 's/.*"modelUsage":{"\([^"]*\)".*/\1/p' "$state/loop/probe.out" | sed -n 1p
  rm -rf "$tmp"
}

# probe_failure: print why the probe learned no model, from what its start printed.
probe_failure() {
  out=$state/loop/probe.out
  err=$(api_error "$out")
  said=$(json_result "$out" | tr '\n' ' ' | cut -c 1-200)
  if [ -n "$err" ]; then
    echo "the agent's start ended with the API's error ($err${said:+: $said}); at the usage limit, the next run measures again"
  elif [ -n "$said" ]; then
    echo "the agent answered without naming its model: $said"
  elif [ -s "$out" ]; then
    echo "the agent printed no result; its last line: $(tail -n 1 "$out" | cut -c 1-200)"
  else
    echo "the agent printed nothing; is Claude Code signed in?"
  fi
}

# json_result FILE: print the `result` string of the last line of JSON an agent start printed, unescaped.
json_result() {
  grep '^{' "$1" | tail -n 1 | LC_ALL=C awk '
    {
      if (!match($0, /"result" *: *"/)) exit
      s = substr($0, RSTART + RLENGTH); out = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c == "\"") break
        if (c == "\\") {
          i++; c = substr(s, i, 1)
          if (c == "n") c = "\n"; else if (c == "t") c = "\t"; else if (c == "r") c = ""
          else if (c == "u") { c = "\\u"; }
        }
        out = out c
      }
      printf "%s\n", out
    }
  '
}

# stop_text REASON: put a reason of stop_reason (scripts/loop-lib.sh) in the reports' words.
stop_text() {
  case $1 in
    budget) echo "費用の上限（${USKN_LOOP_BUDGET:-5}ドル）" ;;
    *) echo "誤り（${1}）" ;;
  esac
}

# audits STABLE: run the two audits of Claude Code on a working tree of STABLE, and print the report's section.
# They propose changes and apply none (INV-12): their starts have no tool that writes (no edits, no Bash), and the
# working tree is thrown away.
# The issue is public, so the starts read no auto memory, the reads outside the working tree stay blocked
# (scripts/loop-agent.sh), and a result that names the person's home folder is left out. Claude Code tells its agent
# the account's mail address, so every mail address in a result is masked.
audits() {
  atmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-audits.XXXXXX")
  wt=$atmp/tree
  echo
  echo "## 2つの監査"
  echo
  if ! git -C "$root" worktree add -q --detach "$wt" "$1" 2>"$atmp/err"; then
    echo "\`stable\` の作業ツリーを作れず、監査は動かなかった：$(tail -n 1 "$atmp/err")"
    rm -rf "$atmp"
    return 0
  fi
  wt_abs=$(cd "$wt" && pwd)
  echo '{ "autoMemoryEnabled": false }' >"$atmp/settings.json"
  echo "モデルが変わった夜だけ動く。直す差分は当てず、提案として載せる。"
  for audit in "/doctor prompt-audit ." "/claude-api harness-audit scripts"; do
    echo "$audit" >"$atmp/prompt"
    sh "$here/loop-agent.sh" "$wt" "$atmp/prompt" --disallowedTools Edit,Write,NotebookEdit,Bash \
      --settings "$atmp/settings.json" >"$atmp/out" 2>&1 || true
    json_result "$atmp/out" | sed "s|$wt_abs|.|g; s|$wt|.|g" >"$atmp/said"
    # In the C locale: in a UTF-8 one, the letters around an address, such as Japanese, count as part of it.
    LC_ALL=C sed 's/[A-Za-z0-9._%+-]\{1,\}@[A-Za-z0-9-][A-Za-z0-9.-]*\.[A-Za-z]\{2,\}/（メールアドレス）/g' "$atmp/said" \
      >"$atmp/full"
    head -c 20000 "$atmp/full" >"$atmp/result"
    echo
    echo "### \`$audit\`"
    echo
    if grep -q '"api_error_status" *: *[0-9]' "$atmp/out"; then
      echo "APIの誤りで終わり、測れなかった。"
    elif stopped=$(stop_reason "$atmp/out") && [ -n "$stopped" ] && [ "$stopped" != "no result" ]; then
      echo "$(stop_text "$stopped")で途中で止まり、結果を出さなかった。"
    elif [ ! -s "$atmp/result" ]; then
      echo "結果が無かった。"
    # The home folder is looked for before the masking, which can change its name.
    elif { [ -n "${HOME:-}" ] && grep -qF "$HOME" "$atmp/said"; } || grep -q -e '/Users/' -e '[~]/' "$atmp/said"; then
      echo "結果が個人のフォルダーを指すので、本文を載せない（$(wc -l <"$atmp/said" | tr -d ' ')行）。手で打って読む。"
    else
      cat "$atmp/result"
      if [ "$(wc -c <"$atmp/full")" -gt 20000 ]; then
        echo
        echo "（issueに収まるように、ここから以下を切った。結果は全部で$(wc -c <"$atmp/full" | tr -d ' ')バイトで、載せたのは最初の20,000バイトである。全文は \`sh scripts/loop.sh audits\` を手で回して読む）"
      fi
    fi
  done
  git -C "$root" worktree remove --force "$wt"
  rm -rf "$atmp"
}

# trigger_section STABLE: the report's section of whether the skills are started (scripts/skill-trigger.sh).
trigger_section() {
  echo
  echo "## スキルが呼ばれるかの試験"
  echo
  echo "依頼ごとに1回、会話の記録にスキルの呼び出しがあるかだけを見た。"
  echo
  sh "$here/skill-trigger.sh" "$1" || true
}

# descriptions COMMIT: print a checksum of the descriptions of the commit's skills.
descriptions() {
  git -C "$root" grep -h '^description:' "$1" -- 'plugin/skills/*/SKILL.md' 2>/dev/null | cksum
}

# follow STABLE OLD-KEY [audit]: the report for a new Claude Code version or model; with `audit`, the audits too.
follow() {
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-follow.XXXXXX")
  sh "$here/eval.sh" score "$1" 1 >"$tmp/c"
  # The previous version's runs at the same effort, under the key eval.sh gave them.
  old=$(printf '%s' "$2$(effort_suffix)" | tr -c 'A-Za-z0-9.-' '_')
  {
    echo "Claude Codeの版かモデルが、前回の実行と違う。前回：$2　今回：$USKN_EVAL_KEY"
    echo
    echo "## 評価の結果"
    echo
    echo "- 対象：\`$1\`（今の \`stable\`）、課題ごとに3回"
    echo
    if [ -f "$state/evals/runs/$1.$old.1" ] && [ -f "$state/evals/runs/$1.$old.2" ]; then
      echo "| 課題 | 前回 | 前回の2回目 | 今回 | ぶれの幅 | 判定 |"
      echo "|---|---|---|---|---|---|"
      sh "$here/eval.sh" table "$state/evals/runs/$1.$old.1" "$state/evals/runs/$1.$old.2" "$tmp/c" |
        awk '{ printf "| %s | %s/3 | %s/3 | %s/3 | %d | %s |\n", $1, $2, $3, $4, $5, $6 }'
    else
      echo "前回の版とモデルでの記録が無いので、今回の結果だけを示す。"
      echo
      echo "| 課題 | 今回 |"
      echo "|---|---|"
      awk '{ printf "| %s | %s/3 |\n", $1, $2 }' "$tmp/c"
    fi
    echo
    echo "## 確かめた版が今の版より古い前提"
    echo
    git -C "$root" show "$1:docs/assumptions.md" >"$tmp/assumptions"
    old_assumptions "$version" "$tmp/assumptions" >"$tmp/old"
    if [ -s "$tmp/old" ]; then cat "$tmp/old"; else echo "無い。"; fi
    if [ "${3:-}" = audit ]; then audits "$1"; fi
  } >"$tmp/body"
  issue "追随：Claude Code ${version}、モデル $model" "$tmp/body"
  rm -rf "$tmp"
}

# finder ARGS...: run scripts/find-versions.js without the person's credentials, with the node and the npm that
# install put in the user layer when they are there.
finder() {
  if [ -n "${USKN_LOOP_FINDER:-}" ]; then
    "$USKN_LOOP_FINDER" "$@"
  else
    (PATH="${HOME:-}/.claude/uskn-harness/tools/bin:$PATH" && export PATH && scrubbed node "$here/find-versions.js" "$@")
  fi
}

# PINNED: what only finder writes in the version loop's change: the pins, and what CI runs.
PINNED="versions.txt tools .github"

# versions_agent: let an agent adapt the working tree $wt to the pins that finder moved. Fail when it did not run to the end, with the working tree removed.
versions_agent() {
  cat >"$tmp/prompt" <<EOF
The pins of versions.txt in this repository were moved to newer releases. Read AGENTS.md first.
A script did that, outside your sandbox, which reaches no upstream. It took the newest release that has been
out for $WAIT_DAYS days, checked each download, and wrote the lock files with \`npm install --package-lock-only --before=$(days_before "$today" "$WAIT_DAYS")\`.
What it found:

$(cat "$tmp/found.md")

Find what else in the repository depends on a release that moved, such as a setting, a
script, a test, or a document that names the old one or relies on what the new one changed, and adapt it. Change
nothing when nothing needs it. Leave versions.txt, tools/, and .github/ as they are: your edits there are dropped.
Edit files only; do not commit or push.
End with an answer that names what you adapted, and what you could not check and what stopped you.
EOF
  had_local=no
  [ -e "$wt/.claude/settings.local.json" ] && had_local=yes
  sh "$here/loop-agent.sh" "$wt" "$tmp/prompt" >"$tmp/agent.out" 2>&1 || true
  # A start that ended with the API's error, or printed no result, did not do the work: nothing is reported, and
  # the entries are not marked as reported, so the next run tries again.
  failed=$(api_error "$tmp/agent.out")
  if [ -z "$failed" ] && [ "$(stop_reason "$tmp/agent.out")" = "no result" ]; then failed="no result"; fi
  if [ -n "$failed" ]; then
    say "the agent of the version list did not run to the end ($failed); nothing reported this run"
    git -C "$root" worktree remove --force "$wt"
    rm -rf "$tmp"
    return 1
  fi
  stopped=$(stop_reason "$tmp/agent.out")
  if [ -n "$stopped" ]; then
    {
      echo
      echo "エージェントは$(stop_text "$stopped")で途中で止まった。新しい版に合わせる変更は、終わっていないかもしれない。"
    } >>"$tmp/body"
  fi
  # The answer can hold text from outside pages and the reports are public, so they only say where it is.
  mkdir -p "$state/loop"
  cp "$tmp/agent.out" "$state/loop/versions.out"
  {
    echo
    echo "エージェントが合わせた所と、確かめられなかった所は、エージェントの返事にある。返事は、ループの端末の \`.harness/loop/versions.out\` に残した。"
  } >>"$tmp/body"
  if [ "$had_local" = no ]; then
    rm -f "$wt/.claude/settings.local.json"
    rmdir "$wt/.claude" 2>/dev/null || true
  fi
}

# versions MAIN STABLE: when the version list has stale entries, a script finds their newest releases and moves the
# pins in a working tree of its own (scripts/find-versions.js): the agent's sandbox reaches no upstream, and stays
# so. The agent then adapts the rest of the repository. The change goes out as a draft pull request with the eval
# results; no change, as an issue.
versions() {
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-versions-loop.XXXXXX")
  git -C "$root" show "$1:versions.txt" >"$tmp/versions.txt"
  # Every night, so that a release has its days behind it by the time its entry is due.
  finder seen "$tmp/versions.txt" "$state/loop/versions-seen" "$today" ||
    say "some upstream of the version list did not answer; its tags are looked at again the next night"
  stale "$tmp/versions.txt" >"$tmp/stale"
  # What went out already waits for a person. What could not be looked for is tried again every night.
  cat "$state/loop/versions-reported" >"$tmp/before" 2>/dev/null || true
  : >"$tmp/reported"
  : >"$tmp/due"
  awk -v out="$tmp" 'FILENAME == ARGV[1] { before[$0] = 1; next } { print >(out "/" ($0 in before ? "reported" : "due")) }' \
    "$tmp/before" "$tmp/stale"
  if [ ! -s "$tmp/due" ]; then
    rm -rf "$tmp"
    return 0
  fi
  {
    echo "\`versions.txt\` の次の項目は、確かめた日付が${STALE_DAYS}日より古い（名前、参照、確かめた日付）。"
    echo
    sed 's/^/- /' "$tmp/due"
  } >"$tmp/body"
  wt=$tmp/tree
  git -C "$root" worktree add -q --detach "$wt" "$1"
  finder move "$wt" "$tmp/due" "$state/loop/versions-seen" "$today" "$(days_before "$today" "$WAIT_DAYS")" >"$tmp/found" || {
    say "the newest releases could not be looked for; nothing reported this run"
    git -C "$root" worktree remove --force "$wt"
    rm -rf "$tmp"
    return 1
  }
  grep '^stuck' "$tmp/found" >"$tmp/stuck" || true
  if ! grep -qv '^stuck' "$tmp/found" && cmp -s "$tmp/stuck" "$state/loop/versions-stuck"; then
    # Nothing but what the last issue says already.
    git -C "$root" worktree remove --force "$wt"
    rm -rf "$tmp"
    return 0
  fi
  awk -F '\t' '
    $1 == "moved" { printf "- `%s`：%s から %s へ上げた（%s に出たか、ループが初めて見た版）\n", $2, $3, $4, $5 }
    $1 == "same" { printf "- `%s`：%s が、待つ日数のたった最新の版である。確かめた日付だけを進めた\n", $2, $3 }
    $1 == "stuck" { printf "- `%s`：調べられなかった。%s\n", $2, $3 }
  ' "$tmp/found" >"$tmp/found.md"
  {
    echo
    echo "エージェントの外で、出て${WAIT_DAYS}日たった最新の版を調べた。"
    echo
    cat "$tmp/found.md"
  } >>"$tmp/body"
  git -C "$wt" add -A
  if grep -q '^moved' "$tmp/found"; then
    pins=$(git -C "$wt" write-tree)
    versions_agent || return 1
    # What the agent did to the pins, or to what CI runs, is dropped. Here and not in the function above, where a
    # failure would go on: a shell ignores `set -e` in a command before `||`.
    git -C "$wt" add -A
    for p in $PINNED; do
      if [ -n "$(git -C "$wt" ls-tree "$pins" -- "$p")$(git -C "$wt" ls-files -- "$p")" ]; then
        git -C "$wt" restore --source="$pins" --staged --worktree -- "$p"
      fi
    done
  fi
  if git -C "$wt" diff --cached --quiet; then
    {
      echo
      echo "変更は無い。"
    } >>"$tmp/body"
    issue "版の更新：確かめた日付が${STALE_DAYS}日より古い項目" "$tmp/body"
  else
    git -C "$wt" commit -q --no-verify -m "版の一覧の、確かめた日付が${STALE_DAYS}日より古い項目を更新する

版の更新のループが作った変更である。評価の結果はPRの本文にある。

Test-Exempt: config: 版の一覧の値だけを変える"
    commit=$(git -C "$wt" rev-parse HEAD)
    measured=0
    sh "$here/eval.sh" compare "$commit" "$2" >"$tmp/report" || measured=$?
    if [ "$measured" = 4 ]; then
      # Measured nothing: no pull request, and not marked as reported, so the next run tries again.
      say "the evals of the version change measured nothing; no pull request this run"
      git -C "$root" worktree remove --force "$wt"
      rm -rf "$tmp"
      return 1
    fi
    {
      echo
      cat "$tmp/report"
    } >>"$tmp/body"
    branch=loop/versions-$today
    push "$commit" "refs/heads/$branch"
    "$gh" pr create --draft --repo "$(repo_slug)" --base main --head "$branch" \
      --title "版の更新：確かめた日付が${STALE_DAYS}日より古い項目" --body-file "$tmp/body" >&2
  fi
  git -C "$root" worktree remove --force "$wt"
  mkdir -p "$state/loop"
  cp "$tmp/stuck" "$state/loop/versions-stuck"
  awk 'NR == FNR { split($0, f, "\t"); if (f[1] != "stuck") out[f[2]] = 1; next } $1 in out' "$tmp/found" "$tmp/due" >>"$tmp/reported"
  cp "$tmp/reported" "$state/loop/versions-reported"
  rm -rf "$tmp"
}

# prober ARGS...: run scripts/probe-assumptions.js, with the node that install put in the user layer when it is there.
# Its starts have fixed prompts and see the person's setup on purpose: that setup is what they check.
prober() {
  if [ "$1" = run ] && [ -n "${USKN_LOOP_PROBE:-}" ]; then
    "$USKN_LOOP_PROBE" "$@"
  else
    (PATH="${HOME:-}/.claude/uskn-harness/tools/bin:$PATH" && export PATH && export USKN_LOOP_ROOT="$root" USKN_LOOP_CLAUDE="$claude" &&
      node "$here/probe-assumptions.js" "$@")
  fi
}

# recheck VERSION COMMIT: check the facts of COMMIT's assumptions table that were checked on an older Claude Code
# than VERSION. The rows that still hold move to VERSION in a draft pull request; when none does, the report is an
# issue. Once for each version; a night on which the API refused a start, or GitHub did, does not count.
recheck() {
  if [ "$(cat "$state/loop/assumptions-checked" 2>/dev/null || true)" = "$1" ]; then return 0; fi
  # A night pushed the branch and could not open the pull request: that is tried once more, with that night's report.
  if [ -f "$state/loop/assumptions-branch" ]; then
    recheck_pr || say "no pull request for the branch $(cat "$state/loop/assumptions-branch"); a person can open it"
    recheck_done
    if [ "$(cat "$state/loop/assumptions-checked")" = "$1" ]; then return 0; fi
  fi
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-recheck.XXXXXX")
  _done=0
  recheck_in "$tmp" "$1" "$2" || _done=$?
  if [ -d "$tmp/tree" ]; then git -C "$root" worktree remove --force "$tmp/tree"; fi
  rm -rf "$tmp"
  return "$_done"
}

# recheck_pr: open the draft pull request of the branch that assumptions-branch names (`<branch> <version>`), and close
# the loop's open ones for other versions, which it replaces.
recheck_pr() {
  read -r branch _version <"$state/loop/assumptions-branch"
  "$gh" pr create --draft --repo "$(repo_slug)" --base main --head "$branch" \
    --title "前提の確かめ直し：Claude Code $_version" --body-file "$state/loop/assumptions-body" >&2 || return 1
  # A fork can name a branch the same way: only this repository's own are the loop's.
  "$gh" pr list --repo "$(repo_slug)" --state open --limit 100 --json number,headRefName,isCrossRepository \
    --jq '.[] | select(.isCrossRepository | not) | "\(.number) \(.headRefName)"' >"$state/loop/assumptions-open" ||
    say "the open pull requests could not be listed; an older one of the assumptions may stay open"
  awk -v new="$branch" 'index($2, "loop/assumptions-") == 1 && $2 != new { print $1 }' "$state/loop/assumptions-open" |
    while read -r number; do
      "$gh" pr close "$number" --repo "$(repo_slug)" --comment "Claude Code $_version での確かめ直しのPRに置き換えた。" >&2 </dev/null ||
        say "pull request $number could not be closed"
    done
  rm -f "$state/loop/assumptions-open"
}

# recheck_done: that branch's version is dealt with.
recheck_done() {
  awk '{ print $2 }' "$state/loop/assumptions-branch" >"$state/loop/assumptions-checked"
  rm -f "$state/loop/assumptions-branch" "$state/loop/assumptions-body"
}

# recheck_in FOLDER VERSION COMMIT: the work of recheck. Each step that can fail returns: a shell ignores `set -e`
# in a command before `||`.
recheck_in() {
  git -C "$root" show "$3:docs/assumptions.md" >"$1/table" || return 1
  prober wanted "$1/table" "$2" >"$1/wanted" || return 1
  if [ ! -s "$1/wanted" ]; then return 0; fi
  mkdir -p "$state/loop"
  rm -rf "$state/loop/assumptions"
  # shellcheck disable=SC2046
  USKN_PROBE_VERSION=$2 prober run "$3" "$state/loop/assumptions" $(cat "$1/wanted") >"$1/results" || {
    say "the checks of the assumptions did not run to the end; nothing reported this run"
    return 1
  }
  git -C "$root" worktree add -q --detach "$1/tree" "$3" || return 1
  prober record "$1/tree/docs/assumptions.md" "$1/results" "$2" "$today" >"$1/report" || return 1
  {
    echo "Claude Code $2 で、確かめた版がそれより古い前提を確かめた（\`scripts/probe-assumptions.js\`）。起動の記録は、ループの端末の \`.harness/loop/assumptions/\` にある。"
    echo
    cat "$1/report"
  } >"$1/body"
  if git -C "$1/tree" diff --quiet; then
    issue "前提の確かめ直し：Claude Code $2" "$1/body" || return 1
  else
    if [ -n "${USKN_EVAL_KEY:-}" ]; then
      sh "$here/eval.sh" score "$3" 1 >"$1/score" || return 1
      {
        echo
        echo "## 評価の結果"
        echo
        echo "変更は文書だけなので、元のコミット \`$3\` の、この版での結果を示す。"
        echo
        echo "| 課題 | 結果 |"
        echo "|---|---|"
        awk '{ printf "| %s | %s/3 |\n", $1, $2 }' "$1/score"
      } >>"$1/body"
    fi
    git -C "$1/tree" commit -q --no-verify -am "前提の一覧を Claude Code $2 で確かめ直す

前提の確かめ直しのループが作った変更である。確認の結果はPRの本文にある。" || return 1
    branch=loop/assumptions-$2
    # A branch of that name is left from a night that was cut off.
    if [ -n "$(git -C "$root" ls-remote origin "refs/heads/$branch")" ]; then branch=$branch-$today; fi
    push "$(git -C "$1/tree" rev-parse HEAD)" "refs/heads/$branch" || return 1
    cp "$1/body" "$state/loop/assumptions-body"
    echo "$branch $2" >"$state/loop/assumptions-branch"
    recheck_pr || return 1
    recheck_done
    return 0
  fi
  echo "$2" >"$state/loop/assumptions-checked"
}

# started PID: print when the process started, or nothing when it is gone or `ps` cannot be run.
started() {
  LC_ALL=C TZ=UTC ps -o lstart= -p "$1" 2>/dev/null || true
}

# seconds TIME: print the time that `started` gave as seconds since 1970, with the date of GNU or of macOS; nothing
# for no time, which GNU's date reads as today.
seconds() {
  [ -n "$1" ] || return 0
  LC_ALL=C TZ=UTC date -d "$1" +%s 2>/dev/null || LC_ALL=C TZ=UTC date -j -f '%a %b %e %T %Y' "$1" +%s 2>/dev/null || true
}

# day_old PATH: succeed when PATH was made a day ago or earlier.
day_old() {
  [ -n "$(find "$1" -prune -mtime +0 2>/dev/null)" ]
}

# lock_left LOCK: succeed when the run that made LOCK is gone, as after a kill or a power loss.
lock_left() {
  _pid=$(cat "$1/pid" 2>/dev/null || true)
  # A lock without a number was made just now, or by an older version.
  if [ -z "$_pid" ]; then day_old "$1"; return; fi
  if ! kill -0 "$_pid" 2>/dev/null; then
    # The run's shell is gone, but what it started may go on: its process group is asked too, for a day at most,
    # since another process can have the group's number later.
    _group=$(cat "$1/group" 2>/dev/null || true)
    [ -z "$_group" ] || ! kill -0 "-$_group" 2>/dev/null || day_old "$1"
    return
  fi
  # Another process can have the number, as after a restart: it started at another time. The time that `ps` gives
  # can move with a correction of the clock, so a small difference is the same process.
  _then=$(seconds "$(cat "$1/started" 2>/dev/null || true)")
  _now=$(seconds "$(started "$_pid")")
  [ -n "$_then" ] && [ -n "$_now" ] || return 1
  _apart=$((_now - _then))
  [ "${_apart#-}" -gt 600 ]
}

# take_lock LOCK: make LOCK, taking it over when it was left. The second folder lets one run at a time do that, so
# a run cannot remove the lock that another has just made.
take_lock() {
  if [ -d "$1" ] && lock_left "$1"; then
    if [ -d "$1.over" ] && day_old "$1.over"; then rmdir "$1.over" 2>/dev/null || true; fi
    mkdir "$1.over" 2>/dev/null || return 1
    if lock_left "$1"; then
      say "the run that made $1 is gone; its lock is taken over"
      rm -rf "$1"
    fi
    _made=0
    mkdir "$1" 2>/dev/null || _made=1
    rmdir "$1.over"
    return "$_made"
  fi
  mkdir "$1" 2>/dev/null
}

run() {
  state_dir
  mkdir -p "$state/loop"
  lock=$state/loop/lock
  if ! take_lock "$lock"; then
    say "another run holds $lock"
    return 1
  fi
  cleanup=$lock
  trap 'rm -rf $cleanup' EXIT INT TERM
  started $$ >"$lock/started"
  { ps -o pgid= -p $$ 2>/dev/null || true; } | tr -d ' ' >"$lock/group"
  echo $$ >"$lock/pid"
  # The user layer's inventory, by kind and count alone, as an issue when a kind grew (README「ユーザー層の棚卸し」).
  sh "$here/loop-inventory.sh" "$state/loop" "$gh" issue create --repo "$(repo_slug)" || true

  git -C "$root" fetch -q origin main stable
  sh "$here/loop-pins.sh" || say "the step of the external skills and plugins did not get to its end; the next night tries again"
  if [ -z "${USKN_EVAL_TASKS:-}" ]; then
    tasks_repo=${USKN_EVAL_REPO:-$(git -C "$root" remote get-url origin | sed 's|\.git$||')-evals}
    USKN_EVAL_TASKS=$(mktemp -d "${TMPDIR:-/tmp}/uskn-eval-tasks.XXXXXX")
    cleanup="$cleanup $USKN_EVAL_TASKS"
    git clone -q --depth 1 "$tasks_repo" "$USKN_EVAL_TASKS"
  fi
  export USKN_EVAL_TASKS

  version=$("$claude" --version | awk '{ print $1 }')
  model=$(probe_model)
  [ -n "$model" ] || { say "the model is unknown: $(probe_failure) (all it printed: $state/loop/probe.out)"; return 1; }
  USKN_EVAL_KEY="$version-$model"
  export USKN_EVAL_KEY
  prev_version=$(cat "$state/loop/claude-version" 2>/dev/null || true)
  prev_model=$(cat "$state/loop/model" 2>/dev/null || true)

  main=$(git -C "$root" rev-parse refs/remotes/origin/main)
  stable=$(git -C "$root" rev-parse refs/remotes/origin/stable)

  # A new commit on main is evaluated; stable moves to it when it passes.
  # A start that ended with the API's error measured nothing (eval.sh exits 4): the run stops there, so the other
  # loops do not meet the same limit, and the next run measures again.
  if [ "$main" != "$stable" ]; then
    measured=0
    sh "$here/eval.sh" compare "$main" "$stable" >/dev/null 2>"$state/loop/eval.err" || measured=$?
    cat "$state/loop/eval.err" >&2
    reason=$(sed -n 's/^eval: //p' "$state/loop/eval.err" | sed -n 1p)
    rm -f "$state/loop/eval.err"
    case $measured in
      0)
        advance "$main"
        stable=$main
        ;;
      4)
        say "the evals of main ($main) measured nothing: $reason"
        say "stable stays at $stable; the next run measures again"
        return 1
        ;;
      *) say "main ($main) did not pass the evals; stable stays at $stable" ;;
    esac
  fi

  # The version and the model are written at the end of the run, so a run that stops after an issue meets the
  # same change again; what was reported is written down as soon as the issue is open, and not reported twice.
  if [ -n "$prev_version" ] && { [ "$version" != "$prev_version" ] || [ "$model" != "$prev_model" ]; } &&
    [ "$(cat "$state/loop/followed" 2>/dev/null || true)" != "$USKN_EVAL_KEY" ]; then
    if [ "$model" != "$prev_model" ]; then
      follow "$stable" "$prev_version-$prev_model" audit
    else
      follow "$stable" "$prev_version-$prev_model"
    fi
    echo "$USKN_EVAL_KEY" >"$state/loop/followed"
  fi

  recheck "$version" "$main" || say "the assumptions are checked again the next night"

  # The skill-trigger cases run on the night of a new model, and when the skills' descriptions on stable changed.
  has_cases=no
  if git -C "$root" cat-file -e "$stable:plugin/evals" 2>/dev/null; then has_cases=yes; fi
  described=$(descriptions "$stable")
  prev_described=$(cat "$state/loop/skill-descriptions" 2>/dev/null || true)
  body=$(mktemp "${TMPDIR:-/tmp}/uskn-loop-body.XXXXXX")
  cleanup="$cleanup $body"
  if [ -n "$prev_model" ] && [ "$model" != "$prev_model" ]; then
    if [ "$(cat "$state/loop/remeasured" 2>/dev/null || true)" != "$model" ]; then
      {
        remeasure "$stable"
        if [ "$has_cases" = yes ]; then trigger_section "$stable"; fi
      } >"$body"
      issue "部品の測り直し：モデル $model" "$body"
      echo "$model" >"$state/loop/remeasured"
    fi
  elif [ "$has_cases" = yes ] && [ -n "$prev_described" ] && [ "$described" != "$prev_described" ]; then
    {
      echo "\`stable\`（\`$stable\`）のスキルの説明文が、前回の実行と違う。"
      trigger_section "$stable"
    } >"$body"
    issue "スキルが呼ばれるかの試験：説明文が変わった" "$body"
  fi
  echo "$described" >"$state/loop/skill-descriptions"

  versions "$main" "$stable"
  sh "$here/trials.sh" notify "$main" || say "could not report the trials past their deadline"

  echo "$version" >"$state/loop/claude-version"
  echo "$model" >"$state/loop/model"
}

[ $# -ge 1 ] || usage
cmd=$1
shift
case $cmd in
  run) run ;;
  push) [ $# -eq 2 ] || usage; push "$@" ;;
  advance) [ $# -eq 1 ] || usage; advance "$@" ;;
  stale) stale "$@" ;;
  old-assumptions) [ $# -ge 1 ] || usage; old_assumptions "$@" ;;
  recheck) [ $# -eq 2 ] || usage; recheck "$@" ;;
  remeasure) [ $# -eq 1 ] || usage; remeasure "$@" ;;
  audits) [ $# -eq 1 ] || usage; audits "$@" ;;
  *) usage ;;
esac
