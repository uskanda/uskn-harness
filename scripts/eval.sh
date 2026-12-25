#!/bin/sh
# The evals (README「評価」): run every task three times on the parts of a commit, and compare with a base.
# Usage: eval.sh score COMMIT SET [WITHOUT]   print `task passes` for one set of runs; kept, so asked once
#        eval.sh compare COMMIT BASE          print the report; record pass or fail; exit 1 on fail, 4 unmeasured
#        eval.sh passed COMMIT                succeed when COMMIT has the record of a pass
#        eval.sh report COMMIT                print the report compare wrote for COMMIT
#        eval.sh costs CANDIDATE BASE [WITHOUT]  print the cost and time of CANDIDATE's set 1 (WITHOUT left out)
#                                             against BASE's sets 1 and 2, per task and in total, tab-separated
# USKN_EVAL_TASKS is a checkout of the tasks: tasks/<name>/prompt.md and tasks/<name>/grade.sh, and optionally
#   tasks/<name>/repo/ (the files the agent starts with) and tasks/<name>/setup.sh.
#   `sh setup.sh DIR SRC` prepares the working folder DIR from SRC, the commit's files; `sh grade.sh DIR` exits 0
#   for a pass. Both run without the person's credentials, as the agent does.
# USKN_EVAL_KEY names what ran the tasks (the Claude Code version and the model); results are kept per key.
# USKN_LOOP_MODEL names the agent's model (scripts/loop-agent.sh); name it in USKN_EVAL_KEY too.
# USKN_LOOP_EFFORT names the agent's effort (scripts/loop-agent.sh; default: medium). An effort other than medium
#   adds `-effort-<effort>` to the key; a key without it is a key of medium, as are the records kept before the
#   effort was named. The pass or fail of COMMIT at such an effort is kept apart too, as COMMIT-effort-<effort>.
# WITHOUT is a path in the commit; the runs leave it out of the parts (README「改善のループ」).
# USKN_EVAL_WITH is a plugin folder (it has .claude-plugin/plugin.json) that joins the commit's parts, such as a
#   third party's plugin on trial. Its runs are kept under the key with `-with-<the plugin's name>` added, apart
#   from the runs of the commit's parts alone. The daily run of the loops never sets it.
# Every agent start adds a line to the cost log, evals/costs.tsv in the records' folder, tab-separated:
#   time (UTC), set of runs (the name of its file under evals/runs), task, run, US dollars, milliseconds, models.
#   A value the start's output does not hold is `-`.
# A failed run is kept under evals/failed/<set of runs>/<task>-<run>/: the working folder (work), what the agent
#   start printed (agent.out), and what the grading printed (grade.out). Nothing removes them.
#   The report counts apart the failed runs whose start stopped at its cost limit (USKN_LOOP_BUDGET).
# A start that ended with the API's error (its output holds an api_error_status, as at the usage limit) measured
#   nothing: it is not graded, the set of runs is not kept, and the eval stops with exit status 4, so no pass or
#   fail is recorded and a later eval runs that set again.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/loop-lib.sh
. "$here/loop-lib.sh"
RUNS=3
key=${USKN_EVAL_KEY:-default}
key="$key$(effort_suffix)"
with=
if [ -n "${USKN_EVAL_WITH:-}" ]; then
  [ -f "$USKN_EVAL_WITH/.claude-plugin/plugin.json" ] ||
    { echo "eval: USKN_EVAL_WITH=$USKN_EVAL_WITH is not a plugin folder (no .claude-plugin/plugin.json)" >&2; exit 2; }
  with=$(cd "$USKN_EVAL_WITH" && pwd)
  # The first "name" in the manifest is the plugin's: an author's name comes later.
  with_name=$(LC_ALL=C awk 'match($0, /"name" *: *"[^"]*"/) {
    v = substr($0, RSTART, RLENGTH); sub(/^[^:]*: *"/, "", v); sub(/"$/, "", v); print v; exit }' \
    "$with/.claude-plugin/plugin.json")
  key="$key-with-${with_name:-$(basename "$with")}"
fi
key=$(printf '%s' "$key" | tr -c 'A-Za-z0-9.-' '_')

usage() {
  sed -n '3,8p' "$0" | sed 's/^# //' >&2
  exit 2
}

commit_of() {
  git -C "$root" rev-parse --verify --quiet "$1^{commit}" || { echo "eval: $1 is not a commit" >&2; exit 2; }
}

# log_cost SET TASK RUN OUTPUT: add the line of one agent start to the cost log, from what the start printed.
# The result is one line of JSON; the error stream is in OUTPUT too, so the last line that holds a cost is read.
log_cost() {
  LC_ALL=C awk -v now="$(date -u +%Y-%m-%dT%H:%M:%SZ)" -v set="$1" -v task="$2" -v run="$3" '
    # number(KEY): the number after "KEY": in the line, or `-`.
    function number(k,   v) {
      if (!match($0, "\"" k "\" *: *[0-9][0-9.]*")) return "-"
      v = substr($0, RSTART, RLENGTH)
      sub(/^.*: */, "", v)
      return v
    }
    # models(): the keys of the modelUsage object, joined with commas, or `-`.
    function models(   s, i, c, depth, instr, key, out) {
      if (!match($0, /"modelUsage" *: *[{]/)) return "-"
      s = substr($0, RSTART + RLENGTH)
      depth = 1; instr = 0; out = ""
      for (i = 1; i <= length(s) && depth > 0; i++) {
        c = substr(s, i, 1)
        if (instr) {
          if (c == "\\") { i++; continue }
          if (c != "\"") { key = key c; continue }
          instr = 0
          # Directly inside the object, a string is a key: every value there is an object.
          if (depth == 1) out = out (out == "" ? "" : ",") key
          continue
        }
        if (c == "\"") { instr = 1; key = "" }
        if (c == "{" || c == "[") depth++
        if (c == "}" || c == "]") depth--
      }
      gsub(/[^A-Za-z0-9._,:@-]/, "_", out)
      return out == "" ? "-" : out
    }
    /"total_cost_usd"/ { cost = number("total_cost_usd"); ms = number("duration_ms"); used = models() }
    END {
      if (cost == "") { cost = "-"; ms = "-"; used = "-" }
      printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n", now, set, task, run, cost, ms, used
    }
  ' "$4" >>"$state/evals/costs.tsv"
}

# cost_line SET...: print the report's line of the cost and the time of these sets of runs, from the cost log.
cost_line() {
  [ -f "$state/evals/costs.tsv" ] || return 0
  LC_ALL=C awk -F '\t' -v sets="$*" '
    BEGIN { n = split(sets, a, " "); for (i = 1; i <= n; i++) asked[a[i]] = 1 }
    !($2 in asked) { next }
    $5 == "-" { unread++; next }
    { starts++; cost += $5; if ($6 != "-") ms += $6 }
    END {
      if (!starts && !unread) exit
      s = int(ms / 1000 + 0.5)
      printf "- 費用：%.2fドル、時間：%d分%d秒（この報告が使った実行のうち、記録のある起動%d回の合計", cost, s / 60, s % 60, starts
      if (unread) printf "。費用を読めなかった起動が%d回ある", unread
      print "）"
    }
  ' "$state/evals/costs.tsv"
}

# cost_table BASE1 BASE2 CANDIDATE: from the cost log, print per task and then in total (合計), tab-separated:
#   task, the cost of each set (base 1, base 2, candidate), its verdict, the time of each set, its verdict.
# A value is the sum of the set's starts for the task; a start logged twice (a set run again after the API's
# error) counts once, by its last line. The noise is the difference of the two base sets, as for the passes; a
# difference beyond it is 増 or 減, and 差なし otherwise. A group with a start whose value is `-`, or a set with no
# line, is 比べない, and its values print as `-`.
cost_table() {
  [ -f "$state/evals/costs.tsv" ] || return 0
  LC_ALL=C awk -F '\t' -v s1="$1" -v s2="$2" -v s3="$3" '
    BEGIN { idx[s1] = 1; idx[s2] = 2; idx[s3] = 3 }
    !($2 in idx) { next }
    {
      k = idx[$2] SUBSEP $3 SUBSEP $4
      if (!(k in seen)) { seen[k] = 1; n[idx[$2], $3]++ }
      cost[k] = $5; ms[k] = $6
      if (!($3 in known)) { known[$3] = 1; order[++tasks] = $3 }
    }
    # sum(SET, TASK, WHAT): the sum over the starts, in cents or seconds, or -1 when one is unread or none is there.
    function sum(s, t, what,   k, total, v, parts) {
      if (!n[s, t]) return -1
      total = 0
      for (k in seen) {
        split(k, parts, SUBSEP)
        if (parts[1] != s || parts[2] != t) continue
        v = what == "cost" ? cost[k] : ms[k]
        if (v == "-") return -1
        total += what == "cost" ? v * 100 : v / 1000
      }
      return int(total + 0.5)
    }
    function verdict(a, b, c,   noise, d) {
      if (a < 0 || b < 0 || c < 0) return "比べない"
      noise = a - b; if (noise < 0) noise = -noise
      d = c - a
      if (d > noise) return "増"
      if (d < -noise) return "減"
      return "差なし"
    }
    function dollars(v) { return v < 0 ? "-" : sprintf("%.2f", v / 100) }
    function clock(v) { return v < 0 ? "-" : sprintf("%d分%d秒", int(v / 60), v % 60) }
    function row(t, c1, c2, c3, t1, t2, t3) {
      printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", t, dollars(c1), dollars(c2), dollars(c3), verdict(c1, c2, c3),
        clock(t1), clock(t2), clock(t3), verdict(t1, t2, t3)
    }
    END {
      if (!tasks) exit
      for (s = 1; s <= 3; s++) { tc[s] = 0; tt[s] = 0 }
      for (i = 1; i <= tasks; i++) {
        t = order[i]
        for (s = 1; s <= 3; s++) {
          c[s] = sum(s, t, "cost"); d[s] = sum(s, t, "ms")
          if (c[s] < 0 || tc[s] < 0) tc[s] = -1; else tc[s] += c[s]
          if (d[s] < 0 || tt[s] < 0) tt[s] = -1; else tt[s] += d[s]
        }
        row(t, c[1], c[2], c[3], d[1], d[2], d[3])
      }
      row("合計", tc[1], tc[2], tc[3], tt[1], tt[2], tt[3])
    }
  ' "$state/evals/costs.tsv"
}

# cost_report BASE1 BASE2 CANDIDATE: print the report's table of the cost and the time.
cost_report() {
  cost_table "$@" >"$tmp/costs"
  [ -s "$tmp/costs" ] || return 0
  echo
  echo "費用（ドル）と時間は、課題ごとの${RUNS}回の合計で、基準／基準の2回目／対象の順に並べる。"
  echo "基準の2回の差を超えたときだけ「増」「減」と書く。合否は変えない。"
  echo
  echo "| 課題 | 費用 | 費用の判定 | 時間 | 時間の判定 |"
  echo "|---|---|---|---|---|"
  LC_ALL=C awk -F '\t' '{ printf "| %s | %s / %s / %s | %s | %s / %s / %s | %s |\n", $1, $2, $3, $4, $5, $6, $7, $8, $9 }' \
    "$tmp/costs"
}

# failed_line SET...: print the report's line that names the sets of runs with a failed run kept.
failed_line() {
  kept_sets=
  for _set in "$@"; do
    if [ -d "$state/evals/failed/$_set" ]; then kept_sets="$kept_sets${kept_sets:+、}\`$_set\`"; fi
  done
  [ -z "$kept_sets" ] || echo "- 不合格の回の作業フォルダー：記録の置き場の \`evals/failed/\` の下の${kept_sets}"
  # A start stopped at its cost limit is graded as it is, so its fail is told apart here: it says the agent ran
  # out of money, not that it did the task wrong.
  budget_stops=
  for _set in "$@"; do
    _n=0
    for _out in "$state/evals/failed/$_set"/*/agent.out; do
      [ -f "$_out" ] || continue
      if [ "$(stop_reason "$_out")" = budget ]; then _n=$((_n + 1)); fi
    done
    if [ "$_n" -gt 0 ]; then budget_stops="$budget_stops${budget_stops:+、}\`$_set\` ${_n}回"; fi
  done
  [ -z "$budget_stops" ] ||
    echo "- 不合格のうち、費用の上限（1起動 ${USKN_LOOP_BUDGET:-5}ドル）で止まった起動：${budget_stops}。課題を誤ったのでなく、上限までに終わらなかった"
}

# run_set COMMIT WITHOUT OUT: run every task RUNS times on the parts of COMMIT, and write `task passes` to OUT.
run_set() {
  tasks=${USKN_EVAL_TASKS:?eval: USKN_EVAL_TASKS must name a checkout of the eval tasks}
  out=$3
  work=$(mktemp -d "${TMPDIR:-/tmp}/uskn-eval.XXXXXX")
  mkdir "$work/src"
  # The name as pwd prints it: --add-dir and the deny rule of loop-agent.sh name the same folder.
  src=$(cd "$work/src" && pwd)
  git -C "$root" archive "$1" | tar -xf - -C "$src"
  if [ -n "$2" ]; then
    [ -e "$src/$2" ] || { echo "eval: $2 is not a path in $1" >&2; rm -rf "$work"; exit 3; }
    rm -rf "${src:?}/$2"
  fi
  : >"$work/out"
  for t in "$tasks"/tasks/*/; do
    t=${t%/}
    [ -f "$t/prompt.md" ] && [ -f "$t/grade.sh" ] || continue
    name=$(basename "$t")
    pass=0
    i=0
    while [ "$i" -lt "$RUNS" ]; do
      i=$((i + 1))
      dir=$work/$name-$i
      mkdir "$dir"
      if [ -d "$t/repo" ]; then cp -R "$t/repo/." "$dir"; fi
      if [ -f "$t/setup.sh" ]; then scrubbed sh "$t/setup.sh" "$dir" "$src" >/dev/null 2>&1 || true; fi
      # The agent works with the commit's parts: its plugin, and its dev settings in the user layer's place.
      # The block on reads outside the working folder hides what a person's session reads: the plugins' files,
      # such as a skill's textlintrc.json, and the tools the user layer installed, such as textlint. They are
      # added as working folders, and loop-agent.sh keeps them closed to writes.
      set --
      if [ -d "$src/plugin" ]; then set -- "$@" --plugin-dir "$src/plugin" --add-dir "$src/plugin"; fi
      if [ -f "$src/tiers/dev/settings.json" ]; then set -- "$@" --settings "$src/tiers/dev/settings.json"; fi
      if [ -n "$with" ]; then set -- "$@" --plugin-dir "$with" --add-dir "$with"; fi
      if [ -d "${HOME:-}/.claude/uskn-harness/tools" ]; then
        set -- "$@" --add-dir "$(cd "$HOME/.claude/uskn-harness/tools" && pwd)"
      fi
      sh "$here/loop-agent.sh" "$dir" "$t/prompt.md" "$@" >"$dir.out" 2>&1 || true
      log_cost "$(basename "$out")" "$name" "$i" "$dir.out"
      api_error=$(api_error "$dir.out")
      if [ -n "$api_error" ]; then
        echo "eval: the agent start of $name, run $i, ended with the API's error ($api_error);" \
          "the set $(basename "$out") is not kept" >&2
        rm -rf "$work"
        exit 4
      fi
      if (cd "$dir" && scrubbed sh "$t/grade.sh" "$dir") >"$dir.grade" 2>&1; then
        pass=$((pass + 1))
      else
        # A failed run is kept, so its cause can be read later.
        kept=$state/evals/failed/$(basename "$out")/$name-$i
        rm -rf "$kept"
        mkdir -p "$kept"
        mv "$dir" "$kept/work"
        mv "$dir.out" "$kept/agent.out"
        mv "$dir.grade" "$kept/grade.out"
      fi
    done
    printf '%s %s\n' "$name" "$pass" >>"$work/out"
  done
  [ -s "$work/out" ] || { echo "eval: no tasks under $tasks/tasks" >&2; rm -rf "$work"; exit 3; }
  mv "$work/out" "$out"
  rm -rf "$work"
}

# set_name COMMIT SET [WITHOUT]: print the name of a set of runs, its file's under evals/runs and in the cost log.
set_name() {
  _slug=$(printf '%s' "${3:-}" | tr -c 'A-Za-z0-9.-' '_')
  echo "$1${_slug:+-without-$_slug}.$key.$2"
}

score() {
  scored=$(commit_of "$1")
  file=$state/evals/runs/$(set_name "$scored" "$2" "${3:-}")
  if [ ! -f "$file" ]; then
    state_dir
    mkdir -p "$state/evals/runs"
    run_set "$scored" "${3:-}" "$file"
  fi
  cat "$file"
}

# missing_tasks COMMIT: print the eval tasks the commit's ledger names that the tasks checkout does not have.
# A row with the owner's mark is left out: the owner keeps that part, measured or not.
missing_tasks() {
  git -C "$root" show "$1:docs/parts.md" 2>/dev/null |
    LC_ALL=C awk -F '|' '
      function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
      /^\|/ && NF == 7 && trim($6) == "" { print $4 }
    ' | grep -o 'eval: [a-z0-9-]*' | sed 's/^eval: //' | sort -u |
    while read -r name; do
      [ -f "$USKN_EVAL_TASKS/tasks/$name/prompt.md" ] || echo "$name"
    done
}

# result_name COMMIT: the name of COMMIT's pass or fail and report under evals/, apart for an effort but medium.
result_name() {
  echo "$1$(effort_suffix)"
}

compare() {
  commit=$(commit_of "$1")
  base=$(commit_of "$2")
  result=$state/evals/$(result_name "$commit")
  if [ ! -f "$result.result" ]; then
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-compare.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    score "$commit" 1 >"$tmp/c"
    score "$base" 1 >"$tmp/b1"
    score "$base" 2 >"$tmp/b2"
    {
      echo "## 評価の結果"
      echo
      echo "- 対象：\`$commit\`"
      echo "- 基準：\`$base\`（変更の無い2回の実行の差が、ぶれの幅である）"
      echo "- 実行：${key}、課題ごとに${RUNS}回"
      cost_line "$commit.$key.1" "$base.$key.1" "$base.$key.2"
      failed_line "$commit.$key.1" "$base.$key.1" "$base.$key.2"
      echo
      echo "| 課題 | 基準 | 基準の2回目 | 対象 | ぶれの幅 | 判定 |"
      echo "|---|---|---|---|---|---|"
      table "$tmp/b1" "$tmp/b2" "$tmp/c" | awk -v runs="$RUNS" '
        { printf "| %s | %s/%d | %s/%d | %s/%d | %d | %s |\n", $1, $2, runs, $3, runs, $4, runs, $5, $6 }'
      cost_report "$base.$key.1" "$base.$key.2" "$commit.$key.1"
      missing_tasks "$commit" >"$tmp/missing"
      if [ -s "$tmp/missing" ]; then
        echo
        echo "台帳のセンサーが指す課題のうち、課題のリポジトリに無いもの：$(tr '\n' ' ' <"$tmp/missing")"
      fi
      echo
      if table "$tmp/b1" "$tmp/b2" "$tmp/c" | grep -q ' 悪化$'; then
        echo "結果：不合格（ぶれの幅を超える悪化がある）"
        echo fail >"$tmp/result"
      else
        echo "結果：合格（どの課題にも、ぶれの幅を超える悪化が無い）"
        echo pass >"$tmp/result"
      fi
    } >"$tmp/report"
    mv "$tmp/report" "$result.report"
    mv "$tmp/result" "$result.result"
    rm -rf "$tmp"
  fi
  cat "$result.report"
  [ "$(cat "$result.result")" = pass ]
}

# table BASE1 BASE2 CANDIDATE: print `task base1 base2 candidate noise verdict` per task of BASE1.
# The noise is the difference of the two base sets; a difference within it is none.
table() {
  LC_ALL=C awk '
    FILENAME == ARGV[1] { b1[$1] = $2; order[++n] = $1; next }
    FILENAME == ARGV[2] { b2[$1] = $2; next }
    { c[$1] = $2 }
    END {
      for (i = 1; i <= n; i++) {
        t = order[i]
        if (!(t in b2) || !(t in c)) continue
        noise = b1[t] - b2[t]; if (noise < 0) noise = -noise
        d = c[t] - b1[t]
        verdict = "差なし"
        if (d < -noise) verdict = "悪化"
        if (d > noise) verdict = "改善"
        print t, b1[t], b2[t], c[t], noise, verdict
      }
    }
  ' "$1" "$2" "$3"
}

[ $# -ge 2 ] || usage
cmd=$1
shift
case $cmd in
  score) [ $# -ge 2 ] || usage; score "$@" ;;
  compare) [ $# -eq 2 ] || usage; compare "$@" ;;
  table) [ $# -eq 3 ] || usage; table "$@" ;;
  costs)
    [ $# -ge 2 ] || usage
    cost_table "$(set_name "$(commit_of "$2")" 1)" "$(set_name "$(commit_of "$2")" 2)" \
      "$(set_name "$(commit_of "$1")" 1 "${3:-}")"
    ;;
  passed) [ "$(cat "$state/evals/$(result_name "$(commit_of "$1")").result" 2>/dev/null)" = pass ] ;;
  report) cat "$state/evals/$(result_name "$(commit_of "$1")").report" ;;
  *) usage ;;
esac
