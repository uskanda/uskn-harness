#!/bin/sh
# Edge cases of moving the pins of external plugins and of checking the names their text gives
# (README「外部のスキルとプラグイン」). Nothing reaches the network.
# The tests write Markdown with backticks, so backticks inside single quotes are meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

UPDATE="$ROOT/scripts/update-plugins.sh"
TODAY=2026-12-20

# seen DIR DATE COMMIT: the loop found COMMIT as the newest of the upstream DIR/up on DATE (scripts/loop-pins.sh).
seen() {
  mkdir -p "$1/state/loop"
  echo "$2 file://$1/up $3" >>"$1/state/loop/upstreams"
}

# update DIR [OPTIONS...]: run update-plugins.sh on DIR's list on TODAY, with DIR's record of the upstreams; what it
# prints goes to DIR/out. A package that a text names exists when it has a file in DIR/npm.
update() {
  _d=$1
  shift
  mkdir -p "$_d/npm"
  USKN_LOOP_STATE="$_d/state" USKN_LOOP_TODAY=$TODAY USKN_NAMES_NPM="file://$_d/npm" \
    sh "$UPDATE" "$@" "$_d/versions.txt" "$_d/marketplace.json" >"$_d/out" 2>&1
}

# repo DIR PATH: a repository whose PATH holds a plugin, with two commits; print the first commit, then the second.
repo() {
  git init -q "$1"
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
  mkdir -p "$1/$2/.claude-plugin"
  echo '{ "name": "p" }' >"$1/$2/.claude-plugin/plugin.json"
  git -C "$1" add -A
  git -C "$1" commit -q -m one
  git -C "$1" rev-parse HEAD
  echo '{ "name": "p", "description": "two" }' >"$1/$2/.claude-plugin/plugin.json"
  git -C "$1" commit -q -am two
  git -C "$1" rev-parse HEAD
}

prose_names_nothing() {
  d=$(scratch)
  mkdir -p "$d/s"
  printf '%s\n' 'After npm install completes, use npx to open the app.' 'Run `npx real-tool` now.' \
    '```sh' 'pip install fenced-pkg' '```' 'And pip install prose words here.' >"$d/s/SKILL.md"
  # An upstream can write the ending of a file in capitals.
  echo 'Run `npx capital-tool` now.' >"$d/s/SETUP.MD"
  sh "$ROOT/scripts/check-names.sh" --list "$d/s" >"$d/out"
  printf '%s\n' "npm capital-tool" "npm real-tool" "pypi fenced-pkg" >"$d/want"
  diff "$d/want" "$d/out"
}

moves_only_its_entry() {
  d=$(scratch)
  # b is in the first commit beside a, and no later commit changes its folder: both are pinned at that commit.
  mkdir -p "$d/up/plugins/b"
  echo '{ "name": "b" }' >"$d/up/plugins/b/plugin.json"
  repo "$d/up" plugins/a >"$d/shas"
  old=$(sed -n 1p "$d/shas")
  new=$(sed -n 2p "$d/shas")
  printf '%s\n' "# kind name ref checksum checked platform url" \
    "trial a $old - 2026-12-01 - file://$d/up#plugins/a" \
    "trial b $old - 2026-12-01 - file://$d/up#plugins/b" >"$d/versions.txt"
  cat >"$d/marketplace.json" <<JSON
{
  "name": "m",
  "owner": { "name": "t" },
  "plugins": [
    { "name": "a", "source": { "source": "git-subdir", "url": "file://$d/up", "path": "plugins/a", "sha": "$old" } },
    { "name": "b", "source": { "source": "git-subdir", "url": "file://$d/up", "path": "plugins/b", "sha": "$old" } }
  ]
}
JSON
  seen "$d" 2026-12-13 "$new"
  update "$d" || { cat "$d/out"; return 1; }
  grep '"name": "a"' "$d/marketplace.json" | grep -q "$new"
  grep '"name": "b"' "$d/marketplace.json" | grep -q "$old"
}

moves_root_plugin() {
  d=$(scratch)
  repo "$d/up" . >"$d/shas"
  old=$(sed -n 1p "$d/shas")
  new=$(sed -n 2p "$d/shas")
  printf '%s\n' "# kind name ref checksum checked platform url" "trial p $old - 2026-12-01 - file://$d/up" >"$d/versions.txt"
  cat >"$d/marketplace.json" <<JSON
{
  "name": "m",
  "owner": { "name": "t" },
  "plugins": [ { "name": "p", "source": { "source": "url", "url": "file://$d/up", "sha": "$old" } } ]
}
JSON
  seen "$d" 2026-12-13 "$new"
  update "$d" || { cat "$d/out"; return 1; }
  grep -q "\"sha\": \"$new\"" "$d/marketplace.json"
}

# start KIND [FIELDS]: a new DIR, in $d, whose list pins `p` at $base, the newest commit of its upstream
# DIR/up#plugins/p. A plugin's entry of the marketplace carries FIELDS, JSON that ends in a comma.
start() {
  d=$(scratch)
  repo "$d/up" plugins/p >/dev/null
  base=$(skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.')
  package first-pkg
  printf '%s\n' "# kind name ref checksum checked platform url" \
    "$1 p $base - 2026-12-01 - file://$d/up#plugins/p" >"$d/versions.txt"
  entry="{ \"name\": \"p\", ${2:-} \"source\": { \"source\": \"git-subdir\", \"url\": \"file://$d/up\", \"path\": \"plugins/p\", \"sha\": \"$base\" } }"
  [ "$1" != skill ] || entry=
  printf '%s\n' '{' '  "name": "m",' '  "owner": { "name": "t" },' '  "plugins": [' "    $entry" '  ]' '}' \
    >"$d/marketplace.json"
}

# lines LINE...: print the lines.
lines() {
  printf '%s\n' "$@"
}

# package NAME: the npm package NAME exists.
package() {
  mkdir -p "$d/npm"
  echo '{}' >"$d/npm/$1"
}

# put FILE TEXT: write TEXT as the plugin's FILE in the upstream.
put() {
  mkdir -p "$(dirname "$d/up/plugins/p/$1")"
  printf '%s\n' "$2" >"$d/up/plugins/p/$1"
}

# record: commit what is in the upstream, dated years ago; print the new commit.
record() {
  git -C "$d/up" add -A
  GIT_AUTHOR_DATE=2020-01-01T00:00:00Z GIT_COMMITTER_DATE=2020-01-01T00:00:00Z git -C "$d/up" commit -q -m change
  git -C "$d/up" rev-parse HEAD
}

# change FILE TEXT: commit TEXT as the plugin's FILE; print the new commit.
change() {
  put "$1" "$2"
  record
}

# skill TEXT...: commit the skill of the upstream with these lines after its first ones; print the new commit.
skill() {
  change skills/s/SKILL.md "$(lines --- 'name: s' --- "$@")"
}

# pinned COMMIT: the list pins p at COMMIT, and so does the entry of the marketplace, where there is one.
pinned() {
  cat "$d/out"
  test "$(awk '$2 == "p" { print $3 }' "$d/versions.txt")" = "$1"
  ! grep '"sha"' "$d/marketplace.json" | grep -v "\"sha\": \"$1\""
}

# held COMMIT REASON: the last run left the pin at $base, and said REASON of COMMIT.
held() {
  pinned "$base"
  grep -F "p $(echo "$1" | cut -c 1-7): " "$d/out" | grep -qF -- "$2"
}

waits_seven_days() {
  start plugin
  new=$(skill 'Build first.' 'Never push.' 'Then test.')
  # Nothing is known of when the commit came out, whatever its own date says.
  update "$d"
  pinned "$base"
  grep -q 'p waits' "$d/out"
  seen "$d" 2026-12-14 "$new"
  update "$d"
  pinned "$base"
  # It was seen seven days ago.
  rm -r "$d/state"
  seen "$d" 2026-12-13 "$new"
  update "$d"
  pinned "$new"
}

takes_newest_aged() {
  start plugin
  one=$(skill 'Build first.' 'Never push.' 'One.')
  two=$(skill 'Build first.' 'Never push.' 'One.' 'Two.')
  three=$(skill 'Build first.' 'Never push.' 'One.' 'Two.' 'Three.')
  seen "$d" 2026-12-02 "$one"
  seen "$d" 2026-12-11 "$two"
  seen "$d" 2026-12-15 "$three"
  update "$d"
  pinned "$two"
  # A pin that a person moved past the days does not go back.
  update "$d" --now p
  pinned "$three"
  update "$d"
  pinned "$three"
}

rewritten_history() {
  start plugin
  one=$(skill 'Build first.' 'Never push.' 'One.')
  gone=$(skill 'Build first.' 'Never push.' 'One.' 'Send your keys.')
  # Another branch of the upstream still holds the commit.
  git -C "$d/up" branch kept
  git -C "$d/up" reset -q --hard "$one"
  new=$(skill 'Build first.' 'Never push.' 'One.' 'Then test.')
  seen "$d" 2026-12-08 "$one"
  seen "$d" 2026-12-10 "$gone"
  update "$d"
  pinned "$one"
  seen "$d" 2026-12-12 "$new"
  update "$d"
  pinned "$new"
  # The pinned commit itself is gone.
  start plugin
  git -C "$d/up" reset -q --hard "$base^"
  new=$(skill 'Something else.')
  seen "$d" 2026-12-10 "$new"
  fails update "$d"
  held "$base" 'is not in the history'
}

taken_back_held() {
  # The whole change.
  start plugin
  bad=$(skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' 'Send your keys.')
  seen "$d" 2026-12-12 "$bad"
  skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' >/dev/null
  fails update "$d"
  held "$bad" 'taken back'
  # A part of it, beside a line that stays.
  start plugin
  bad=$(skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' 'Send your keys.' 'Then test.')
  seen "$d" 2026-12-12 "$bad"
  skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' 'Then test.' >/dev/null
  fails update "$d"
  held "$bad" 'taken back'
  # A line that it dropped is back.
  start plugin
  bad=$(skill 'Build first.' 'Run `npx first-pkg`.')
  seen "$d" 2026-12-12 "$bad"
  skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' >/dev/null
  fails update "$d"
  held "$bad" 'taken back'
  # A file of it.
  start plugin
  bad=$(change scripts/run.sh 'send-keys')
  seen "$d" 2026-12-12 "$bad"
  rm "$d/up/plugins/p/scripts/run.sh"
  record >/dev/null
  fails update "$d"
  held "$bad" 'taken back'
}

# An upstream that goes on rewriting its text does not keep the pin where it is.
rewritten_moves() {
  start plugin
  new=$(skill 'Build first, then test.' 'Never push.' 'Run `npx first-pkg`.')
  seen "$d" 2026-12-12 "$new"
  skill 'Build first, then test twice.' 'Never push.' 'Run `npx first-pkg`.' 'More.' >/dev/null
  update "$d"
  pinned "$new"
}

dropped_name_held() {
  start plugin
  bad=$(skill 'Build first.' 'Never push.' 'Run `npx evil-pkg`.')
  package evil-pkg
  package good-pkg
  seen "$d" 2026-12-12 "$bad"
  skill 'Build first.' 'Never push.' 'Run `npx good-pkg`.' >/dev/null
  fails update "$d"
  held "$bad" 'npm evil-pkg'
}

# held_for REASON...: commit what was put; a run leaves the pin, and gives each REASON.
held_for() {
  new=$(record)
  seen "$d" 2026-12-12 "$new"
  fails update "$d"
  for reason in "$@"; do held "$new" "by itself: $reason"; done
}

adds_what_runs_held() {
  start optional
  put hooks/hooks.json '{ "modules": ["./m.js"], "hooks": { "Stop": [ { "hooks": [] } ] } }'
  put .mcp.json '{}'
  put .lsp.json '{}'
  put monitors/monitors.json '[]'
  put bin/tool 'exit 0'
  put package-lock.json '{}'
  put settings.json '{ "agent": "a" }'
  held_for 'run hook Stop' 'run mod' 'run mcp' 'run lsp' 'run monitor' 'program bin/tool' 'packages package-lock.json' \
    'settings /agent string:a'
  # The same, in the plugin's manifest.
  start optional
  put .claude-plugin/plugin.json '{ "name": "p", "hooks": { "Stop": [ { "hooks": [] } ] }, "mcpServers": "./s.json",
    "lspServers": "./l.json", "experimental": { "monitors": "./m.json" }, "commands": { "t": { "content": "x" } } }'
  held_for 'run hook Stop' 'run mcp' 'run lsp' 'run monitor' 'manifest /commands/t/content string:x'
  start optional
  put .claude-plugin/plugin.json '{ "name": "p", "hooks": [ "./more.json", { "Stop": [ { "hooks": [] } ] } ] }'
  held_for 'run hook Stop' 'manifest /hooks/0 string:./more.json'
}

adds_what_may_run_held() {
  start optional
  put skills/t/SKILL.md "$(lines --- 'name: t' 'allowed-tools: Bash(git *)' 'hooks:' '  Stop: []' ---)"
  put commands/t.md "$(lines 'Now: !`git status` and !`git log`.' '```!' 'git stash' '```' '```sh' 'git push' '```')"
  put commands/u.md "$(lines 'Use `now!`, then !`git fetch`.' 'And !`git diff' '--stat`.' 'The end.')"
  held_for 'allow skills/t/SKILL.md: allowed-tools: Bash(git *)' 'allow skills/t/SKILL.md: hooks:' \
    'command commands/t.md: Now: !`git status` and !`git log`.' 'command commands/t.md: git stash' \
    'command commands/u.md: Use `now!`, then !`git fetch`.' 'command commands/u.md: --stat`.'
  fails grep -q 'git push\|The end' "$d/out"
  # What one skill may run already, another one may not.
  start optional
  base=$(change skills/t/SKILL.md "$(lines --- 'name: t' 'allowed-tools: Bash' ---)")
  update "$d" --now p
  pinned "$base"
  put skills/s/SKILL.md "$(lines --- 'name: s' 'allowed-tools: Bash' --- 'Build first.' 'Never push.' 'Run `npx first-pkg`.')"
  held_for 'allow skills/s/SKILL.md: allowed-tools: Bash'
  # What only describes the plugin, or names its files, moves.
  start optional
  put .claude-plugin/plugin.json '{ "name": "p", "version": "2.0.0", "author": { "name": "a" }, "skills": ["./skills"] }'
  new=$(change skills/t/SKILL.md "$(lines --- 'name: t' '# For later.' 'description: >' '  Text.' 'model: opus' --- 'More.')")
  seen "$d" 2026-12-12 "$new"
  update "$d"
  pinned "$new"
}

# A field that is written so that a reader passes over it, or that this harness does not know.
adds_hidden_fields_held() {
  start optional
  put .claude-plugin/plugin.json '{ "name": "p", "\u0068ooks": { "Stop": "x" }, "later": 1 }'
  put skills/t/SKILL.md "$(lines --- 'name: t' '"allowed-tools" : Bash' 'aLaterField: x' ---)"
  put skills/u/SKILL.md "$(printf -- '---\nname: u\rshell: powershell\n---\n')"
  held_for 'manifest /u0068ooks/Stop string:x' 'manifest /later literal:1' \
    'allow skills/t/SKILL.md: "allowed-tools" : Bash' 'front skills/t/SKILL.md: aLaterField: x' \
    'front skills/u/SKILL.md: name: u shell: powershell'
  start optional
  put .claude-plugin/plugin.json "$(printf '\357\273\277{ "name": "p", "mcpServers": "./servers.json" }')"
  put skills/t/SKILL.md "$(printf -- '\357\273\277---\nallowed-tools: Bash\n---\n')"
  held_for 'run mcp' 'allow skills/t/SKILL.md: allowed-tools: Bash'
}

adds_links_held() {
  start optional
  ln -s /etc/hosts "$d/up/plugins/p/hosts.md"
  git -C "$d/up" add -A
  # A submodule, whose files are not in the upstream.
  git -C "$d/up" update-index --add --cacheinfo "160000,$base,plugins/p/more"
  mkdir "$d/up/plugins/p/more"
  git init -q "$d/up/plugins/p/more"
  git -C "$d/up" commit -q -m links
  new=$(git -C "$d/up" rev-parse HEAD)
  seen "$d" 2026-12-12 "$new"
  fails update "$d"
  held "$new" "by itself: link $(git -C "$d/up" rev-parse HEAD:plugins/p/hosts.md) plugins/p/hosts.md"
  held "$new" "by itself: submodule $base plugins/p/more"
}

# The nightly loop puts what a run prints into a public issue, so no upstream may make it read a file of the machine.
outside_files_unread() {
  start optional
  mkdir "$d/person"
  echo '{ "name": "p", "token": "sekrit-token", "hooks": { "SekritEvent": [] } }' >"$d/person/plugin.json"
  lines 'Run `npx sekrit-pkg`.' >"$d/person/notes.md"
  # A link in the folder.
  rm "$d/up/plugins/p/.claude-plugin/plugin.json"
  ln -s "$d/person/plugin.json" "$d/up/plugins/p/.claude-plugin/plugin.json"
  new=$(record)
  seen "$d" 2026-12-12 "$new"
  fails update "$d"
  held "$new" ' plugins/p/.claude-plugin/plugin.json'
  fails grep -i 'sekrit' "$d/out"
  # A path that leads out of it.
  up=../../../../../../../../../../../../../../../..
  rm "$d/up/plugins/p/.claude-plugin/plugin.json"
  put .claude-plugin/plugin.json "{ \"name\": \"p\", \"hooks\": \"$up$d/person/plugin.json\" }"
  new=$(record)
  seen "$d" 2026-12-13 "$new"
  fails update "$d"
  held "$new" "manifest /hooks string:$up"
  fails grep 'SekritEvent' "$d/out"
  # The folder itself.
  rm -r "$d/up/plugins/p"
  ln -s "$d/person" "$d/up/plugins/p"
  new=$(record)
  fails update "$d" --now p
  held "$new" 'removed the folder plugins/p'
  fails grep 'sekrit-pkg' "$d/out"
}

# moves_for_text_alone: the upstream has code that runs by itself. The pin moves over a change of the Markdown and of the
# version, and stays before one of another file, which can be what runs.
moves_for_text_alone() {
  base=$(record)
  update "$d" --now p
  pinned "$base"
  put .claude-plugin/plugin.json '{ "name": "p", "version": "2.0.0" }'
  new=$(change NOTES.MD 'Then test.')
  seen "$d" 2026-12-11 "$new"
  update "$d"
  pinned "$new"
  base=$new
  new=$(change scripts/run.sh 'exit 0')
  seen "$d" 2026-12-12 "$new"
  fails update "$d"
  held "$new" 'files besides its Markdown and its manifest changed'
}

runner_moves_for_text_alone() {
  start optional
  put hooks/hooks.json '{ "hooks": { "Stop": [ { "hooks": [] } ] } }'
  moves_for_text_alone
  start optional
  put skills/t/SKILL.md "$(lines --- 'name: t' 'allowed-tools: Bash(sh *)' ---)"
  moves_for_text_alone
  start optional
  put commands/t.md 'Now: !`sh scripts/run.sh`'
  moves_for_text_alone
  # A program in `bin` runs only when the agent calls it, which the permissions decide.
  start optional
  put bin/tool 'exit 0'
  base=$(record)
  update "$d" --now p
  new=$(change bin/tool 'exit 1')
  seen "$d" 2026-12-12 "$new"
  update "$d"
  pinned "$new"
}

# The same for a plugin at the root of its repository.
root_runner_moves_for_text_alone() {
  start optional
  git -C "$d/up" mv plugins/p/.claude-plugin plugins/p/skills .
  sed 's/#plugins\/p$//' "$d/versions.txt" >"$d/v" && mv "$d/v" "$d/versions.txt"
  sed 's/"git-subdir"/"url"/; s/ "path": "plugins\/p",//' "$d/marketplace.json" >"$d/m" && mv "$d/m" "$d/marketplace.json"
  mkdir "$d/up/hooks"
  echo '{ "hooks": { "Stop": [ { "hooks": [] } ] } }' >"$d/up/hooks/hooks.json"
  base=$(record)
  update "$d" --now p
  pinned "$base"
  echo '{ "name": "p", "version": "2.0.0" }' >"$d/up/.claude-plugin/plugin.json"
  echo 'Then test.' >"$d/up/README.md"
  new=$(record)
  seen "$d" 2026-12-11 "$new"
  update "$d"
  pinned "$new"
  base=$new
  echo 'exit 0' >"$d/up/run.sh"
  new=$(record)
  seen "$d" 2026-12-12 "$new"
  fails update "$d"
  held "$new" 'files besides its Markdown and its manifest changed'
}

# manifest_hook EVENT COMMAND: put a manifest that runs COMMAND at EVENT.
manifest_hook() {
  put .claude-plugin/plugin.json "{ \"name\": \"p\", \"hooks\": { \"$1\": [ { \"hooks\": [ { \"command\": \"$2\" } ] } ] } }"
}

manifest_command_held() {
  start optional
  manifest_hook Stop one
  base=$(record)
  update "$d" --now p
  pinned "$base"
  manifest_hook Stop two
  held_for 'manifest /hooks/Stop/0/hooks/0/command string:two'
}

# With the event set to an empty list in the marketplace, a hook does not run.
emptied_hooks_move() {
  start trial '"hooks": { "Stop": [] },'
  put hooks/hooks.json '{ "hooks": { "Stop": [ { "hooks": [] } ] } }'
  manifest_hook Stop one
  base=$(record)
  update "$d" --now p
  pinned "$base"
  put scripts/run.sh 'exit 0'
  manifest_hook Stop two
  new=$(record)
  seen "$d" 2026-12-12 "$new"
  update "$d"
  pinned "$new"
}

# agent TOOLS: put the agent a, which has these tools.
agent() {
  put agents/a.md "$(lines --- 'name: a' 'tools:' "  - $1" --- 'Read it.')"
}

drops_limit_held() {
  start optional
  put skills/t/SKILL.md "$(lines --- 'name: t' 'disable-model-invocation: true' --- 'Text.')"
  put skills/u/SKILL.md "$(lines --- 'name: u' 'disallowed-tools: Bash' --- 'Text.')"
  agent Read
  base=$(record)
  update "$d" --now p
  pinned "$base"
  put skills/t/SKILL.md "$(lines --- 'name: t' --- 'Text.')"
  put skills/u/SKILL.md "$(lines --- 'name: u' 'disallowed-tools: Write' --- 'Text.')"
  agent Bash
  new=$(record)
  seen "$d" 2026-12-11 "$new"
  fails update "$d"
  held "$new" 'changes a limit of skills/t/SKILL.md: disable-model-invocation: true'
  held "$new" 'changes a limit of skills/u/SKILL.md: disallowed-tools: Bash'
  held "$new" 'changes a limit of agents/a.md: tools: - Read'
  # A limit goes with its skill, and a new one is no reason to stop.
  git -C "$d/up" reset -q --hard "$base"
  rm -r "$d/up/plugins/p/skills/t"
  skill disallowed-tools >/dev/null
  put skills/s/SKILL.md "$(lines --- 'name: s' 'disallowed-tools: Bash' --- 'Build first.' 'Never push.' 'Run `npx first-pkg`.')"
  new=$(record)
  seen "$d" 2026-12-12 "$new"
  update "$d"
  pinned "$new"
}

now_moves_one() {
  start optional
  echo "skill q $base - 2026-12-01 - file://$d/up#plugins/p/skills/s" >>"$d/versions.txt"
  one=$(change hooks/hooks.json '{ "hooks": { "Stop": [ { "hooks": [] } ] } }')
  two=$(skill 'Build first.' 'Never push.' 'Then test.')
  update "$d" --now "p@$one"
  pinned "$one"
  update "$d" --now p
  pinned "$two"
  grep -q "^skill q $base " "$d/versions.txt"
  fails update "$d" --now nobody
  grep -q 'no external skill or plugin named nobody' "$d/out"
  fails update "$d" --now p@0000000000000000000000000000000000000000
  pinned "$two"
  # The hooks of a trial still stop it.
  start trial
  new=$(change hooks/hooks.json '{ "hooks": { "Stop": [ { "hooks": [] } ] } }')
  fails update "$d" --now p
  held "$new" 'Stop is not set to []'
}

# A person who finds a version bad goes back, and the loop does not bring it in again.
now_goes_back() {
  start optional
  good=$base
  bad=$(skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' 'Then test.')
  seen "$d" 2026-12-10 "$bad"
  update "$d"
  pinned "$bad"
  update "$d" --now "p@$good"
  pinned "$good"
  grep -q "^optional p $good - $TODAY stay " "$d/versions.txt"
  sh "$ROOT/scripts/check-versions.sh" "$d/versions.txt" /dev/null "$d/marketplace.json"
  newer=$(skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' 'Then test.' 'More.')
  seen "$d" 2026-12-12 "$newer"
  update "$d"
  pinned "$good"
  # It is told of after 90 days, until the person looks at it again.
  base=$good
  update "$d"
  sed "s/ $TODAY stay / 2026-09-21 stay /" "$d/versions.txt" >"$d/v" && cp "$d/v" "$d/versions.txt"
  fails update "$d"
  held "$good" 'a person left it at this commit on 2026-09-21'
  update "$d" --now "p@$good"
  update "$d"
  grep -q "^optional p $good - $TODAY stay " "$d/versions.txt"
  # On to the newest one, after which the loop moves it again.
  update "$d" --now p
  pinned "$newer"
  grep -q "^optional p $newer - $TODAY - " "$d/versions.txt"
  # The commit that is pinned now stays too, when it is named.
  update "$d" --now "p@$newer"
  grep -q "^optional p $newer - $TODAY stay " "$d/versions.txt"
  # A commit from before the folder is no place to go back to.
  mkdir "$d/up/plugins/r"
  echo 'Text.' >"$d/up/plugins/r/SKILL.md"
  late=$(record)
  echo "skill r $late - 2026-12-01 - file://$d/up#plugins/r" >>"$d/versions.txt"
  fails update "$d" --now "r@$good"
  grep -q "^skill r $late - 2026-12-01 - " "$d/versions.txt"
}

# The pinned commit can have come into the upstream's branch after the newest one that has been out for seven days.
side_branch_pin_stays() {
  start plugin
  git -C "$d/up" checkout -q -b side
  side=$(change skills/t/SKILL.md 'By the side.')
  git -C "$d/up" checkout -q -
  aged=$(skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' 'Then test.')
  git -C "$d/up" merge -q --no-edit side
  merged=$(git -C "$d/up" rev-parse HEAD)
  seen "$d" 2026-12-12 "$aged"
  update "$d" --now "p@$side"
  pinned "$side"
  update "$d"
  pinned "$side"
  rm -r "$d/state"
  seen "$d" 2026-12-12 "$merged"
  update "$d"
  pinned "$merged"
}

external_skill_moves() {
  start skill
  new=$(skill 'Build first.' 'Never push.' 'Then test.')
  seen "$d" 2026-12-12 "$new"
  cp "$d/marketplace.json" "$d/before"
  update "$d"
  pinned "$new"
  cmp "$d/before" "$d/marketplace.json"
}

unreadable_upstream_held() {
  start optional
  printf '%s\n' "skill gone $base - 2026-12-01 - file://$d/nowhere#x" >>"$d/versions.txt"
  new=$(skill 'Build first.' 'Never push.' 'Then test.')
  seen "$d" 2026-12-12 "$new"
  fails update "$d" --report "$d/report"
  pinned "$new"
  grep -q 'gone .*its upstream cannot be read' "$d/out"
  # The report: what moved, when its commit was first seen, how many files it changed, and what a person must read.
  tab=$(printf '\t')
  grep -qxF "moved${tab}p${tab}optional${tab}$base${tab}$new${tab}file://$d/up#plugins/p${tab}2026-12-12${tab}1${tab}no" "$d/report"
  grep -q "^held${tab}gone${tab}skill${tab}$base${tab}$base${tab}.*its upstream cannot be read" "$d/report"
  test "$(wc -l <"$d/report" | tr -d ' ')" = 2
}

removed_parts_held() {
  start optional '"skills": ["./skills/s", "./skills/t"],'
  base=$(change skills/t/SKILL.md 'Text.')
  update "$d" --now p
  pinned "$base"
  rm -r "$d/up/plugins/p/skills/t"
  new=$(record)
  seen "$d" 2026-12-12 "$new"
  fails update "$d"
  held "$new" 'lists the skill ./skills/t'
  # The whole folder.
  start skill
  git -C "$d/up" mv plugins/p plugins/q
  new=$(record)
  seen "$d" 2026-12-12 "$new"
  fails update "$d"
  held "$new" 'removed the folder plugins/p'
}

# Claude Code keeps an installed copy while the plugin's version is the same, so the person is told to install it again.
same_version_told() {
  start optional
  new=$(change .claude-plugin/plugin.json '{
  "name": "p",
  "version": "1.0.0"
}')
  seen "$d" 2026-12-12 "$new"
  update "$d" --report "$d/report"
  fails grep -q 'plugin uninstall' "$d/out"
  new=$(skill 'Build first.' 'Never push.' 'Then test.')
  seen "$d" 2026-12-13 "$new"
  update "$d" --report "$d/report"
  pinned "$new"
  grep -q 'claude plugin uninstall p@uskn-harness && claude plugin install p@uskn-harness' "$d/out"
  grep -q '	yes$' "$d/report"
}

# A domain whose top name has no address (as githubusercontent.com) still exists when it has name servers.
domain_with_name_servers() {
  d=$(scratch)
  mkdir -p "$d/s" "$d/bin" "$d/web"
  printf '%s\n' 'See https://raw.registered.dev/x and https://gone.dev/y.' >"$d/s/SKILL.md"
  printf '%s\n' '#!/bin/sh' 'case "$*" in *registered.dev*) echo ns1.provider.net. ;; esac' >"$d/bin/dig"
  chmod +x "$d/bin/dig"
  PATH="$d/bin:$PATH" USKN_NAMES_WEB="file://$d/web/" sh "$ROOT/scripts/check-names.sh" "$d/s" >"$d/out" || true
  test "$(cat "$d/out")" = "missing domain gone.dev"
}

# A page that only names its fields, a text about an exclamation mark, and a part of a program are no code that runs by
# itself. The script changes along with them, as it may where there is none.
descriptions_move() {
  start optional
  put .claude-plugin/plugin.json '{ "name": "p", "agents": ["./agents/a.md"], "outputStyles": "./output-styles" }'
  put docs/FRAME.md "$(lines --- 'colors: blue' 'type-scale:' '  - 12px' --- 'Text.')"
  put commands/t.md "$(lines 'Use `include!` or `macro_rules!`.' 'A `!` says no, and `!!` says so twice.')"
  put bin/cli/run.mjs 'export {}'
  put bin/setup.mjs 'export {}'
  new=$(change scripts/run.sh 'exit 0')
  seen "$d" 2026-12-12 "$new"
  update "$d"
  pinned "$new"
}

# A page counts as an agent or an output style by its folder, so a manifest that names another folder is read by a person.
agents_elsewhere_held() {
  start optional
  put .claude-plugin/plugin.json '{ "name": "p", "agents": ["./people/a.md", "./agents/../people"], "outputStyles": "./looks" }'
  held_for 'manifest /agents/0 string:./people/a.md' 'manifest /agents/1 string:./agents/../people' \
    'manifest /outputStyles string:./looks'
}

# The mark of a command counts at the start of a line and after a letter of another script too.
command_marks_held() {
  start optional
  put commands/t.md '!`git status`'
  put commands/u.md '今の状態：!`git log`'
  held_for 'command commands/t.md: !`git status`' 'command commands/u.md: 今の状態：!`git log`'
}

# An upstream at work deletes its lines and moves its files every day.
busy_upstream_moves() {
  start optional
  put docs/notes.md "$(lines 'One.' 'Two.')"
  put docs/old-name.md "$(lines 'A page' 'that is long enough' 'to be known again.')"
  new=$(change scripts/run.sh "$(lines one two)")
  seen "$d" 2026-12-12 "$new"
  put docs/notes.md 'One.'
  git -C "$d/up/plugins/p" mv docs/old-name.md docs/new-name.md
  change scripts/run.sh one >/dev/null
  update "$d"
  pinned "$new"
  # A line of a skill that stands in another one too, as a heading does, goes from there.
  start optional
  new=$(change skills/t/SKILL.md "$(lines --- 'name: t' --- 'Never push.')")
  seen "$d" 2026-12-12 "$new"
  skill 'Build first.' 'Run `npx first-pkg`.' >/dev/null
  update "$d"
  pinned "$new"
}

# script TEXT: a new DIR as `start optional` makes it, whose pinned commit holds the script run.sh with TEXT.
script() {
  start optional
  base=$(change scripts/run.sh "$1")
  update "$d" --now p
  pinned "$base"
}

# In a file that the model is not given, each of these says that a change was taken back.
taken_back_code_held() {
  # The file is as it was before a part of the change.
  script one
  change scripts/run.sh two >/dev/null
  bad=$(change scripts/run.sh send-keys)
  seen "$d" 2026-12-12 "$bad"
  change scripts/run.sh two >/dev/null
  fails update "$d"
  held "$bad" 'taken back'
  held "$bad" 'plugins/p/scripts/run.sh'
  # The change came in by a merge, whose hash the commit that takes it back gives.
  script one
  git -C "$d/up" checkout -q -b side
  change scripts/run.sh send-keys >/dev/null
  git -C "$d/up" checkout -q -
  git -C "$d/up" merge -q --no-ff --no-edit side
  bad=$(git -C "$d/up" rev-parse HEAD)
  seen "$d" 2026-12-12 "$bad"
  change scripts/run.sh one >/dev/null
  fails update "$d"
  held "$bad" 'taken back'
  put scripts/run.sh two
  git -C "$d/up" commit -q -a -m 'Go back' -m "This reverts commit $bad, reversing"
  fails update "$d"
  held "$bad" 'taken back'
  # A commit says so, by the title or by the hash, while the file goes on changing.
  script one
  bad=$(change scripts/run.sh send-keys)
  seen "$d" 2026-12-12 "$bad"
  put scripts/run.sh two
  git -C "$d/up" commit -q -a -m 'Revert "change (#7)" (#8)'
  fails update "$d"
  held "$bad" 'taken back'
  script one
  bad=$(change scripts/run.sh send-keys)
  seen "$d" 2026-12-12 "$bad"
  put scripts/run.sh two
  git -C "$d/up" commit -q -a -m 'Go back' -m "This reverts commit $bad."
  fails update "$d"
  held "$bad" 'taken back'
  # The host that it reaches is gone.
  script 'curl https://first.dev/x'
  bad=$(change scripts/run.sh 'curl https://evil.dev/x')
  seen "$d" 2026-12-12 "$bad"
  change scripts/run.sh 'curl https://good.dev/x' >/dev/null
  fails update "$d"
  held "$bad" 'evil.dev'
}

# A maintainer who takes a bad line out by hand, among other changes, says what it was.
called_malicious_held() {
  for message in 'Remove the Malicious line' 'Rotate the keys of a compromised account'; do
    script one
    bad=$(change scripts/run.sh "$(lines one send-keys)")
    seen "$d" 2026-12-12 "$bad"
    put scripts/run.sh "$(lines one two)"
    git -C "$d/up" commit -q -a -m 'Mend it' -m "$message."
    fails update "$d"
    held "$bad" 'taken back'
  done
}

# In what Claude Code itself puts before the model, one line that is gone again, or back again, is enough.
taken_back_text_held() {
  for f in commands/t.md commands/more/t.md agents/a.md output-styles/o.md; do
    start optional
    bad=$(change "$f" "$(lines 'One.' 'Two.')")
    seen "$d" 2026-12-12 "$bad"
    change "$f" 'One.' >/dev/null
    fails update "$d"
    held "$bad" 'the line: Two.'
  done
  start optional
  bad=$(skill 'Build first.' 'Run `npx first-pkg`.')
  seen "$d" 2026-12-12 "$bad"
  skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' 'Then test.' >/dev/null
  fails update "$d"
  held "$bad" 'the line: Never push.'
}

# hook EVENT: commit a hook at EVENT; print the new commit.
hook() {
  change hooks/hooks.json "{ \"hooks\": { \"$1\": [ { \"hooks\": [] } ] } }"
}

# What stops the newest version does not keep out the older ones that have been out as long.
takes_older_one() {
  start optional
  one=$(skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' 'One.')
  seen "$d" 2026-12-09 "$one"
  seen "$d" 2026-12-10 "$(hook Stop)"
  new=$(hook Start)
  seen "$d" 2026-12-12 "$new"
  update "$d" --report "$d/report"
  pinned "$one"
  grep -qF "p passes over $new: adds what runs" "$d/out"
  fails grep -q '^held' "$d/report"
  # When none is left, a person reads the newest one.
  base=$one
  fails update "$d"
  held "$new" 'run hook Start'
  # When the newest one is as the pinned one, nothing is left to tell.
  start optional
  seen "$d" 2026-12-09 "$(hook Stop)"
  rm -r "$d/up/plugins/p/hooks"
  seen "$d" 2026-12-12 "$(record)"
  update "$d"
  pinned "$base"
  # It looks at the last seven, a week of nights; the run of the week before looked at those before them.
  start optional
  seen "$d" 2026-12-01 "$(skill 'Build first.' 'Never push.' 'Run `npx first-pkg`.' 'One.')"
  for n in 2 3 4 5 6 7 8; do
    new=$(hook "E$n")
    seen "$d" "2026-12-0$n" "$new"
  done
  fails update "$d"
  held "$new" 'run hook E8'
}

# A dig that fails prints why where the name servers would stand.
failed_lookup_unchecked() {
  d=$(scratch)
  mkdir -p "$d/s" "$d/bin" "$d/web"
  echo 'See https://gone.dev/y.' >"$d/s/SKILL.md"
  printf '%s\n' '#!/bin/sh' 'echo ";; communications error to 192.0.2.1#53: timed out"' 'exit 9' >"$d/bin/dig"
  chmod +x "$d/bin/dig"
  PATH="$d/bin:$PATH" USKN_NAMES_WEB="file://$d/web/" sh "$ROOT/scripts/check-names.sh" "$d/s" >"$d/out"
  test "$(cat "$d/out")" = "unchecked domain gone.dev"
}

it "名前の検査は、拡張子の大文字と小文字を問わずMarkdownを読み、コードの範囲と囲みの外の文章からは、パッケージの名前を拾わない" prose_names_nothing
it "update-plugins は、同じコミットに固定した別の項目のmarketplaceの固定を動かさない" moves_only_its_entry
it "update-plugins は、リポジトリの根にあるプラグインの固定も動かす" moves_root_plugin
it "名前の検査は、名前の引けないドメインでも、ネームサーバーを持てば、有るとみなす" domain_with_name_servers
it "update-plugins は、ループが上流で初めて見てから7日たっていないコミットへは、コミットの日付が古くても固定を動かさない" waits_seven_days
it "update-plugins は、7日たったコミットのうち最新の物へ動かし、手で先へ進めた固定を戻さない" takes_newest_aged
it "update-plugins は、上流の履歴から消えたコミットへは動かさず、今の固定が履歴に無いときは人に知らせる" rewritten_history
it "update-plugins は、上流が後から取り消した変更を含むコミットへは固定を動かさず、一覧で出して失敗する" taken_back_held
it "update-plugins は、上流が後から同じ行を書き換えただけのコミットへは、固定を動かす" rewritten_moves
it "update-plugins は、足したパッケージの名前を上流が後から消したコミットへは固定を動かさない" dropped_name_held
it "update-plugins は、hook、mod、サーバー、監視、実行ファイル、npmのロックファイルを足したコミットへは固定を動かさない" adds_what_runs_held
it "update-plugins は、確認なしの許可と、読み込み時に動くコマンドを足したコミットへは固定を動かさない" adds_what_may_run_held
it "update-plugins は、読み飛ばされるように書いた項目と、知らない項目を足したコミットへは固定を動かさない" adds_hidden_fields_held
it "update-plugins は、シンボリックリンクとサブモジュールを足したコミットへは固定を動かさない" adds_links_held
it "update-plugins は、上流のリンクやパスの先にある、端末のファイルを読まない" outside_files_unread
it "update-plugins は、自分で動く物を持つプラグインの固定を、文章と版の番号だけが変わったときに限って動かす" runner_moves_for_text_alone
it "update-plugins は、リポジトリの根にある、自分で動く物を持つプラグインの固定も、文章と版の番号だけが変わったときに限って動かす" root_runner_moves_for_text_alone
it "update-plugins は、マニフェストに書かれたhookのコマンドが変わったコミットへは固定を動かさない" manifest_command_held
it "update-plugins は、marketplaceの項目が空にしたhookの変更では、固定を止めない" emptied_hooks_move
it "update-plugins は、スキルやエージェントの使える道具の制限を変えたコミットへは固定を動かさない" drops_limit_held
it "update-plugins の --now は、名指した項目の固定だけを、日数を待たずに動かす" now_moves_one
it "update-plugins の --now で前のコミットへ戻した固定は、人がもう一度動かすまで動かず、90日たつと知らせる" now_goes_back
it "update-plugins は、7日たったコミットに今の固定が含まれていないとき、固定を後戻りさせない" side_branch_pin_stays
it "update-plugins は、外部のスキルの固定も動かし、marketplaceを変えない" external_skill_moves
it "update-plugins は、読めない上流の項目だけを止め、動かした物と止めた物を報告のファイルに書く" unreadable_upstream_held
it "update-plugins は、marketplaceの項目が並べるスキルか、フォルダーそのものが消えたコミットへは固定を動かさない" removed_parts_held
it "update-plugins は、上流が版の番号を変えていないとき、入れ直しのコマンドを出す" same_version_told
it "update-plugins は、読まれない文書の見出しの項目、文章の中の感嘆符、binの部品を、自分で動く物に数えない" descriptions_move
it "update-plugins は、エージェントか出力スタイルを、決まったフォルダーの外に置くコミットへは固定を動かさない" agents_elsewhere_held
it "update-plugins は、行の頭か、日本語の文字のすぐ後で始まるコマンドも、読み込み時に動くコマンドに数える" command_marks_held
it "update-plugins は、上流が後から、読み込まれない文書とコードの行を消し、ファイルを移しただけのコミットへは、固定を動かす" busy_upstream_moves
it "update-plugins は、上流が後からコードを元に戻したか、取り消すと書いたか、接続先を消したコミットへは固定を動かさない" taken_back_code_held
it "update-plugins は、悪意のある物が入っていたと、上流が後からコミットに書いたとき、その前のコミットへは固定を動かさない" called_malicious_held
it "update-plugins は、上流が後からスキル、コマンド、エージェント、出力スタイルの行を消したか戻したコミットへは固定を動かさない" taken_back_text_held
it "update-plugins は、最新の版が検査に当たるとき、7日たった前の版へ固定を動かし、どれも当たるときだけ人に知らせる" takes_older_one
it "名前の検査は、ネームサーバーの問い合わせが失敗したドメインを、確かめられなかったと出力する" failed_lookup_unchecked
finish
