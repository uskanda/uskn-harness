
# Fact sheet: evaluation, measurement, scheduling, headless behaviour (Claude Code, build 2.1.332)

Sources were fetched 2026-12-11. The docs pages are undated; version numbers in them are the only dates. CLI facts come from `claude --help` and `claude plugin eval --help` run on the same build. Quoted text is from the official docs unless marked "embedded reference" (the offline plugin-eval reference supplied with the task).

## A. claude plugin eval

Sources: https://code.claude.com/docs/en/plugin-evals.md ; https://code.claude.com/docs/en/plugins/cli-reference.md (section "plugin eval") ; `claude plugin eval --help` (2.1.332).

- What it evaluates: a plugin. Targets (docs table "Choose what to evaluate"): `.` or a plugin root path (every case under its eval dir, that plugin loaded); a single `prompt.md` or `case.yaml` file (that case, with its enclosing plugin); an installed plugin `name` or `name@marketplace` (results go under `./evals/results/` in the current directory); `name@skills-dir` for a skills-directory plugin.
- Requirement: the target directory needs `plugin.json` or `.claude-plugin/plugin.json`, or it must be a skills-directory plugin. The docs have no single-skill target. A folder with only `SKILL.md` and no plugin manifest is not a plugin. Embedded reference (not public docs): a case can set `plugins: ["../.."]` to point at a plugin folder it owns; `--eval-dir` and the manifest key `"experimental": {"evals": "<dir>"}` move the suite.
- Suite location: `<plugin>/evals/` by default. `--eval-dir <dir>` (plain relative names only; absolute or `..` rejected) or the manifest key.
- Case format (docs "Eval suite reference"): one directory per case, holding `prompt.md` and/or `case.yaml`, plus `graders/<name>.md`. A case needs at least one grader or it fails to load (`invalid case.yaml` error naming `graders`).
  - `prompt.md` frontmatter: `name`, `description`, `tags`, `plugins`, `runs` (default 3, 1 to 50), `expected_outcome`, `model`, `max_turns` (default 10, up to 200), `timeout_seconds` (default 300, up to 3600), `allowed_tools`, `disallowed_tools`, `append_system_prompt`, `env` (keys must match `EVAL_[A-Z0-9_]*`). An unknown key is an error. Body = the prompt; `@path` mentions are not expanded.
  - `case.yaml` (needs `schema_version: "1.1"` and `name`): `context.scaffold_script` (runs only with `--scaffold`, 120 s limit), `context.history_file` (a .jsonl transcript; the prompt becomes the next turn), `context.add_dirs` (read-only); `execution.*` holds model, max_turns, timeout_seconds, allowed_tools, disallowed_tools, append_system_prompt, env.
  - Grader file frontmatter: `type` (required), `weight` (default 1), `arm` (`with-only` or `both`).
- Grader types (docs "Grader types" and "What a grader can look at"):
  - Computed, no model call (free): `regex` (`pattern`, `flags`, `match`: `contains` | `not_contains` | `count:N`, `target`; JavaScript syntax, use `flags: i`); `tool_used` (`tool`, `input_match`, `min` default 1, `max`; never-called = `min: 0, max: 0`); `tool_order` (`before`, `after`); `file_exists` (`path`, `exists`; sees only files Claude created in the run).
  - Model-called (cost): `llm` (`criteria`, `focus`; judge votes, PASS needs at least 2 of 3 votes); `baseline` (`baseline_file` = .jsonl in the case dir, `criteria`).
  - Targets/focus: `last_message` (default), `trace` (JSON per line; llm judge sees first 12 and last 12 messages), `files` (paths only), `{source: file, path}` (file contents; PNG/JPEG/GIF/WebP shown to the judge as images, other binaries refused), `mock_calls`. No custom-code graders.
  - Judge model: `--judge-model`. CONFLICT: `claude plugin eval --help` says "Override LLM-grader model (default: haiku)"; the docs say "By default, the judge ... is the model Claude Code uses for background tasks."
- Baselines and comparison:
  - Two arms: WITH (plugin loaded) and W/OUT (no plugin). `Δ = WITH − W/OUT`. Default `--ablation with-without` whenever a plugin resolves; `--ablation none` runs one arm.
  - Under two arms, graders are excluded from the score and shown only as indicators: every `tool_used` with `tool: Skill`; `regex`/`llm` on `mock_calls` when the plugin declares those servers; any grader marked `arm: with-only`. `arm: both` scores one in both arms.
  - Version or commit comparison: the docs define only with/without. No built-in version-vs-version comparison is documented. Two versions can be run by pointing at two checkouts (path targets) and comparing each `aggregate-result.json`; this is an inference, not a documented feature.
- Trials and variance: `runs` per arm per case (default 3; `--runs` overrides). Run score = fraction of graders passed (weighted). Case score = mean over runs. A case passes when its WITH score is at least `--threshold` (default 1.0). Docs: "One run of a non-deterministic agent tells you little". The docs report per-run verdicts, the mean, and in the HTML report "Perfect runs" (share of WITH runs where every grader passed). No standard deviation or confidence interval is documented.
- Isolation (docs "How runs are isolated" and "What a run can access"):
  - Each run is a fresh `claude -p` child in a temporary home, config dir, and workspace, with only the target plugin loaded.
  - Not loaded: user settings file, personal hooks, CLAUDE.md files, personal and project MCP servers (.mcp.json), other installed plugins, memory, personal and project skills, any `.claude/` from above or inside the workspace, the eval directory itself (the agent cannot read the case definitions).
  - Loaded: the target plugin's own skills, agents, hooks, and MCP servers (mocked by default).
  - Managed policy (managed settings) still applies inside runs.
  - Shell environment mostly withheld: only an allowlist plus `EVAL_*`.
  - Built-in tools not granted are removed from the session. Pre-approved read-only set: `Read`, `Glob`, `Grep`, `Skill`, `Agent`, `TodoWrite`, `TaskCreate`, `TaskGet`, `TaskList`, `TaskUpdate`, `TaskStop`.
  - `--allow-tools` needed for `Bash`, `Write`, `Edit`, `WebFetch`, `WebSearch`, and `mcp__*`. A `Bash` grant runs under the OS sandbox; a `WebFetch(domain:…)` grant opens that domain.
  - Artifact tool is unavailable in runs (docs). Plugin hooks and real MCP servers run outside the agent's sandbox (docs: "Hooks and servers run outside the agent's sandbox").
  - Mocks: `<eval dir>/mocks/<server>/<tool>.md` (or per case). `--mocks record` (default) answers from mocks and does not start unmocked servers; `--mocks off` starts real servers; `--allow-real-servers` starts real servers for unmocked ones.
  - Not an OS sandbox for the plugin's own code; "a suite that passes says nothing about whether the plugin is safe" (docs).
- Model selection: agent model = `--model` > case `model` > `ANTHROPIC_MODEL` > Claude Code default (docs, command options table). CONFLICT: embedded reference says `ANTHROPIC_MODEL` is not inherited by the child; pin `--model` explicitly. Docs advice: pin `--model` in CI so a model rollout is not read as a plugin regression.
- Output:
  - stdout summary table with columns CASE, WITH, W/OUT, Δ, RUNS, COST, NOTES (a single-arm run shows SCORE and PASS%). Stderr progress.
  - `<eval dir>/results/<timestamp>/aggregate-result.json` and `report.html` (self-contained, no external requests). `--output-dir` and `--report <path>` change locations.
  - `--json [path]` prints the same document to stdout (quiet run) or writes a file ending in `.json`.
  - Result document: `schemaVersion: 1`, camelCase, additive-only. Fields: `partial`, `partialReason` (`cost_ceiling`, `interrupted`, `auth_failed`), `aggregates.{overallScore, casesPassed, casesTotal, meanDelta}`, `cases[].{name, aggregates.{score, delta}, arms.with[] / arms.without[]}`, with per-run `error`, `aborted` (`{server, tool, reason}`), `skippedPaidGraders`, and per-grader results with explanations and evidence; `costUsd`, `durationSeconds`, `claudeVersion`.
  - Publishing: if the account can publish artifacts, the report is published privately and `Published: <url>` is printed. `--no-publish` keeps it local; `--publish-report` forces it for runs a session started. Embedded reference: never on Bedrock/Vertex/Foundry or API-key auth.
- Exit codes (docs "Run evals in CI"): 0 all cases at or above threshold; 1 case below threshold, case load failure, no cases, run could not start, invalid option, untrusted directory without `--trust-plugin` (or no terminal), `--json` write failure, or a run that ended on an API error (scored 0, exit non-zero whatever the scores); 2 partial (`--max-cost-usd` hit, or credential rejected at first run; `results.json` still written with `partial: true`); 130 interrupted; 143 terminated. Delta never changes the exit code.
- CI usage (docs example): `claude plugin eval . --trust-plugin --json results.json --threshold 0.8 --model claude-sonnet-5 --judge-model claude-haiku-4-5 --no-publish --max-cost-usd 20`. The CI runner needs a Claude Code install and credentials in the environment. Use `claude plugin eval init --bare <name>` in CI (init's interview needs a terminal). Git 2.31 or later is required; older git stops the suite (docs troubleshooting). Granting Bash needs a sandbox backend: Linux needs `bubblewrap` and `socat`; native Windows needs WSL2; otherwise each run is refused.
- Trust: first run in an untrusted plugin directory asks `Trust this plugin directory? [y/N]`; under `--json` or without a terminal it is refused (exit 1) unless `--trust-plugin`. Installed `name@marketplace` and skills-dir targets skip the prompt. `--trust-plugin` does not imply `--scaffold`, `--allow-tools`, or `--mocks off`.
- Cost controls: list-price estimate per run including judge calls. `--max-cost-usd` is checked before each run starts; in-flight runs finish, so overrun is bounded by `--concurrency`. A breaching run has its paid graders skipped (`skippedPaidGraders: true`). `--runs`, `--ablation none` (halves cost), `--case`, `--tag`, `--concurrency` 1 to 8 (shares one rate limit). Free graders cost nothing; `llm`/`baseline` cost 3 short judge calls per run.
- Flags (CLI help, 2.1.332): `--ablation <none|with-without>`, `--allow-real-servers`, `--allow-tools <tools...>`, `--case <glob>`, `-j|--concurrency <n>`, `--disallow-tools <tools...>`, `--eval-dir <dir>`, `--json [path]`, `--judge-model <model>`, `--keep-temp`, `--max-cost-usd <usd>`, `--mocks <record|off>`, `--model <model>`, `--no-publish`, `--no-scaffold`, `--output-dir <dir>`, `--publish-report`, `--report <path>`, `--runs <n>`, `--scaffold`, `--tag <tag...>`, `--threshold <0..1>`, `--trust-plugin`, `--verbose`. Subcommand `init [name]` with `--bare`.
- Version: public docs require Claude Code v2.1.269 or later; `--disallow-tools` requires v2.1.299; a run ended on API error is scored 0 from v2.1.299. CONFLICT: embedded reference says the command and `init` exist from 2.1.198 and stable `--json` v1 from 2.1.210. The build here (2.1.332) is above every stated minimum.
- Known limitations (docs): mock agent answers use the judge model (variable; replayable after adoption, see ADOPT.txt); mock call budget is 4 × max_turns per run; `files` grader gives paths not contents; `file_exists` sees only created files; `--scaffold` runs author bash outside the sandbox; `Skill` graders are indicators under two arms; no version-to-version arm; the trust prompt blocks unattended runs without `--trust-plugin`.

## B. /skill-doctor, /doctor, /insights

Sources: https://code.claude.com/docs/en/skills.md (section "Find unused skills") ; https://code.claude.com/docs/en/commands.md ; `/skill-doctor` 7-day detail: embedded reference only.

- `/skill-doctor` (requires Claude Code v2.1.252 or later; needs feature-flag fetching; not available on a Remote Control connection):
  - Reports, for each skill in the session other than bundled and enterprise skills: what it costs in the skill listing (context cost) and how often it is used; flags listed skills never invoked, and says where to turn them off (highest context cost first); lists plugins not used recently.
  - Embedded reference: per-skill listing cost, 7-day tokens and uses, never-invoked warnings, unused plugins.
  - Output: interactively, the plugin manager's Stats tab (same as `/plugin stats`); with `-p`, Remote Control, or background sessions, plain text.
  - It is not a linter: `claude plugin validate <path>` checks structure; `claude plugin eval` checks behaviour. It does not report triggering accuracy or conflicts between skills (the docs describe no conflict detection).
  - Turn off via `skillOverrides` (`"off"`, `"name-only"`, `"user-invocable-only"`, `"on"`). Plugin skills are not affected by `skillOverrides`.
- `/doctor` (bundled skill; alias `/checkup`): a setup checkup that "diagnoses issues and can fix them. Claude reports its findings first and asks for confirmation". Covers installation health, extensions, CLAUDE.md files, permissions, usage.
  - `/doctor prompt-audit [path]` (requires v2.1.283 or later): audits CLAUDE.md, CLAUDE.local.md, and AGENTS.md, plus rules, skills, commands, subagents, and output styles under `.claude/` and `~/.claude/`. Proposes fixes applied after confirmation.
  - `claude doctor` (CLI): read-only diagnostics; reads settings files in the current directory without a trust prompt.
  - Note: the user's configured skill list has a custom `/doctor` description (health check and fix). Which definition wins on a name collision is UNCONFIRMED.
  - No prompt-audit flag appears in the CLI reference; it is a slash-command subcommand.
- `/insights`: commands page: "Generate an HTML report analyzing your recent sessions on this machine: which projects you work in, how you use Claude Code, where things go wrong, and features to try. Not available in cloud sessions." Report location, retention, and cost are on costs.md#analyze-your-usage-patterns (not fetched). Headless behaviour and output format beyond "HTML report" are UNCONFIRMED.
- Commands that do not run under `-p` (commands page and headless page): built-in commands that only run in the terminal UI (e.g. `/login`) are unavailable; `/model`, `/effort`, `/fast`, `/color`, `/rename` accept arguments; `/config key=value` works; user-invoked skills work when the prompt starts with `/skill-name`.

## C. skill-creator (Anthropic plugin)

Sources: https://code.claude.com/docs/en/skills.md (section "Run evals with skill-creator", fetched 2026-12-11); eval-format reference at agentskills.io/skill-creation/evaluating-skills (not fetched).

- Install: `/plugin install skill-creator@claude-plugins-official` (from the official marketplace).
- Eval loop (docs wording): test cases stored in `evals/evals.json` inside the skill directory (prompts, input files, expected behaviour). Each case runs in an isolated subagent (clean context), recording token count and duration. Grading writes pass/fail with evidence to `grading.json`.
- Benchmark: aggregates pass rate, time, and tokens for with-skill vs without-skill into `benchmark.json`.
- Version comparison: blind A/B between two versions of a skill.
- Description tuning: generates should-trigger and should-not-trigger prompts, measures the hit rate, and proposes description edits when the skill fires on the wrong requests.
- Review viewer: an HTML report to inspect outputs and record qualitative feedback.
- Variance analysis: the docs do not describe run counts or a variance or statistical measure; the claim of variance analysis is UNCONFIRMED. The benchmark is documented as aggregates only.
- Relation to `claude plugin eval`: different formats, not interchangeable ("neither tool reads the other's case files"; docs say so on both pages). skill-creator is for iterating in a session; `claude plugin eval` is for plugin authors and CI gates. For a plugin-shipped skill the docs direct you to `claude plugin eval` for the baseline, because `skillOverrides` does not apply to plugin skills. Docs' baseline method: "run each one in a fresh session with the skill available and again with it turned off ... A fresh session matters because leftover context from authoring the skill will mask gaps".
- Triggering frontmatter (docs): `description` and `when_to_use` are combined and truncated at 1,536 characters in the skill listing (`skillListingMaxDescChars` changes the cap); `disable-model-invocation: true` removes a skill from Claude's context; `user-invocable: false` hides it from `/`; `context: fork` with `agent:`; `allowed-tools`; `paths` (glob). Listing budget: 1% of context window; `skillListingBudgetFraction` and `SLASH_COMMAND_TOOL_CHAR_BUDGET` change it.
- Skill discovery: `~/.claude/skills/`, `.claude/skills/` (project; parent directories up to repo root), nested `<subdir>/.claude/skills/` (loaded on first touch), `--add-dir` directories, plugin `skills/`, managed.

## D. Hooks for measurement and enforcement

Sources: https://code.claude.com/docs/en/hooks.md (reference, fetched through the first 100,000 characters only) ; https://code.claude.com/docs/en/hooks-guide.md ; https://code.claude.com/docs/en/headless.md.

- Events, and whether they can block (per the hooks reference table):
  - Can block with exit 2 or JSON: `UserPromptSubmit` (exit 2 blocks the prompt; top-level `decision: "block"`), `UserPromptExpansion`, `PreSkillShellCommand` (exit 2 blocks; skill loads without output), `PreToolUse` (exit 2 blocks; `hookSpecificOutput.permissionDecision` `"deny"`/`"allow"`), `PostToolBatch` (exit 2 stops the loop before the next model call), `SubagentStop` (exit 2 keeps subagent running), `TaskCreated` (exit 2 rolls back), `TaskCompleted` (exit 2 or `decision: "block"` prevents completion), `Stop` (exit 2 continues the conversation; `continue: false` ends the turn), `TeammateIdle`, `ConfigChange` (blocks reload except `policy_settings`), `WorktreeCreate` (any non-zero exit fails), `WorktreeRemove`, `PreCompact` (exit 2 blocks), `PreModelSwitch` (exit 2 blocks), `Elicitation` (exit 2 declines), `ElicitationResult`.
  - Decision only via JSON (exit 2 not read as a block): `PermissionRequest` (deny via `decision` object); `PostToolUse` and `PostToolUseFailure` (exit 2 shows stderr to Claude; the tool already ran; top-level `decision` listed).
  - Cannot block: `SessionStart` (exit 2 shows stderr to user only; stdout added as context), `Setup` (fires with `--init` or `--maintenance` in `-p`), `PermissionDenied` (can set `hookSpecificOutput.retry: true`), `Notification`, `MessageDisplay`, `SubagentStart`, `StopFailure`, `InstructionsLoaded`, `CwdChanged`, `DirectoryAdded`, `FileChanged`, `PostCompact`, `PostModelSwitch`, `SessionEnd`.
- Stdin JSON, common fields: `session_id`, `prompt_id`, `transcript_path`, `cwd`, `scratchpad_dir`, `permission_mode`, `effort`, `hook_event_name`. Inside a subagent or with `--agent`: also `agent_id` and `agent_type`.
  - Tool events add `tool_name`, `tool_input`, `tool_use_id`. Example `PreToolUse` payload shown in docs.
  - Event-specific examples in docs: `SessionStart` has `source` (e.g. `"resume"`, `"fork"`); `PreModelSwitch`/`PostModelSwitch` have `from_model`, `to_model`; `Stop`/`SubagentStop` have `last_assistant_message`; `Notification` has `message`.
  - UNCONFIRMED: `tool_response` for PostToolUse, and the full per-event schemas (the fetched excerpt stopped before them).
- Output limits and universal fields: `continue`, `stopReason`, `suppressOutput`, `systemMessage`, `terminalSequence`; `hookSpecificOutput.additionalContext`; output strings capped at 10,000 characters.
- Handler types (docs, hooks reference section 3):
  - `command`: `command`, `args` (exec form, no shell), `async`, `asyncRewake`, `shell` (`bash` or `powershell`), `onFailure` (`continue` or `block`).
  - `http`: `url`, `headers` (variable interpolation only for names in `allowedEnvVars`), `allowedEnvVars`, `onFailure`. Body is the JSON input, POSTed.
  - `mcp_tool` (not in the user's list): `server` (plugin servers as `plugin:<plugin>:<server>`), `tool`, `input` (with `${tool_input.file_path}`-style substitution), `onFailure`.
  - `prompt`: `prompt` (`$ARGUMENTS` = input JSON), `model`.
  - `agent` (experimental): same keys as prompt; the subagent can use Read, Grep, Glob.
  - Common keys: `type`, `if`, `timeout`, `statusMessage`, `once` (skill frontmatter only).
  - Default timeouts: 600 s for command, http, mcp_tool; 30 s for prompt; 60 s for agent; 30 s for UserPromptSubmit, PreModelSwitch, PostModelSwitch; 10 s for MessageDisplay.
- `if` field: exactly one permission rule in `permissions` syntax, e.g. `"Bash(git *)"`, `"Edit(*.ts)"`, `"PowerShell(Remove-Item *)"`, `"Monitor(tail *)"`. Supported events ONLY: `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `PermissionRequest`, `PermissionDenied`, `PreSkillShellCommand`; on other events the hook never runs. No `&&`, `||`, or list syntax. Bash: `VAR=value` prefixes stripped, each subcommand checked. "The filter is best-effort, so use permissions for hard enforcement." `"Edit(src/**)"` matches only under the working directory's `src`; `"Edit(**/src/**)"` matches at any depth.
- Plugin hooks vs settings hooks: a plugin's `hooks/hooks.json` (optional top-level `description`) merges with user and project hooks while the plugin is enabled. A handler defined identically in several settings files runs once; a plugin's or skill's copy runs separately. Exec-form plugin hooks can use `${user_config.*}`; shell-form ones read `$CLAUDE_PLUGIN_OPTION_<KEY>`. If two enabled plugins share a manifest name, one plugin's hooks are left out (docs: plugin loading reference).
- Subagents and workflows:
  - Hooks from settings, managed policy, and plugins run inside subagents. Tool events fire there with `agent_id` and `agent_type`. Subagent frontmatter hooks run only while that subagent runs; `Stop` is converted to `SubagentStop`.
  - Matchers for `SubagentStart`/`SubagentStop` are the agent type (e.g. `Explore`, or `^my-plugin:reviewer$`).
  - Workflow agents: the workflows page describes them as subagents spawned by `agent()`, but no page explicitly states that workflow-spawned agents fire hooks. UNCONFIRMED for workflow agents specifically.
  - Agent-team teammates: `TeammateIdle` covers them.
- `-p` and `--bare`:
  - Under `-p` without `--bare`, hooks in `.claude/settings.json` run even in a folder never trusted (headless docs warning: "you see no workspace trust dialog and no per-server approval prompt").
  - `--bare` skips hooks defined in settings and by installed plugins. Hooks passed with `--settings`, hooks in `hooks/hooks.json` of a plugin loaded with a flag (`--plugin-dir`), and Agent SDK callback hooks do not run under `--bare`.
  - Project-skill frontmatter hooks follow the same trust rule as settings hooks.
- Hook events for measurement in OpenTelemetry: only as a `claude_code.hook` span under beta detailed tracing (see H). No hook event is in the logs.

## E. Headless and unattended runs (`claude -p`)

Sources: https://code.claude.com/docs/en/headless.md ; https://code.claude.com/docs/en/permissions.md (section "What runs before you trust a folder") ; https://code.claude.com/docs/en/memory.md (section AGENTS.md) ; https://code.claude.com/docs/en/plugins/loading.md ; `claude --help` (2.1.332).

- Default load (no `--bare`): `claude -p` "discovers and loads them as an interactive session would, including anything configured in the working directory or `~/.claude`": settings from user, project, and local; installed and enabled plugins; skills; hooks; CLAUDE.md files; MCP servers from `.mcp.json` (connected without approval). Workspace trust dialog is skipped in `-p` (CLI help). Settings files that fail validation are silently ignored in `-p` (CLI help).
- What `-p` does in a never-trusted folder (permissions docs table):
  - Hooks in settings files: USED.
  - `env` block and `apiKeyHelper`: USED.
  - `permissions.allow` rules and `additionalDirectories` in `.claude/settings.json`: NOT used; warning on stderr.
  - Project subagent frontmatter hooks, project `@skills-dir` plugins, and `extraKnownMarketplaces` entries: NOT used.
  - `.mcp.json` servers: connected without asking.
  - `headersHelper`: not run.
- `--bare` (CLI help and headless docs): skips hooks (settings and installed plugins), LSP, plugin sync, attribution, auto-memory, background prefetch, keychain reads, and CLAUDE.md auto-discovery; sets `CLAUDE_CODE_SIMPLE=1`; Anthropic auth strictly `ANTHROPIC_API_KEY` or `apiKeyHelper` via `--settings` (OAuth and keychain never read). Skills still resolve via `/skill-name`. Context must be passed explicitly: `--system-prompt[-file]`, `--append-system-prompt[-file]`, `--add-dir` (CLAUDE.md dirs), `--mcp-config`, `--settings`, `--agents`, `--plugin-dir`. Docs: "`--bare` ... will become the default for `-p` in a future release."
- Flags that change load (CLI help):
  - `--setting-sources <user,project,local>`: all three on by default in the CLI.
  - `--settings <file-or-json>` (the "flag" source in plugin precedence, above user/project/local and below managed).
  - `--plugin-dir <path>` (directory or .zip; session only; repeatable).
  - `--plugin-url <url>`.
  - `--permission-mode` (`acceptEdits`, `auto`, `bypassPermissions`, `manual`, `dontAsk`, `plan`). Docs: since v2.1.302, `-p` starts in Manual mode when nothing sets a mode, so a call needing approval is denied unless approved.
  - `--allowedTools` / `--disallowedTools` (permission-rule syntax, e.g. `"Bash(git diff *)"`).
  - `--permission-prompts host|none` (`none`: anything that would prompt is denied; requires v2.1.259 or later). Setting `permissions.denyInsteadOfPrompting` makes this durable.
  - `--max-budget-usd`, `--json-schema`, `--output-format text|json|stream-json`, `--include-hook-events`, `--no-session-persistence`, `--tools`, `--strict-mcp-config`, `--agents`, `--append-system-prompt`.
- Does a project-level setting auto-enable a marketplace plugin on headless runs? Answer from docs: no.
  - Plugin loading reference: "Claude Code fetches a plugin with an external source only when one of these sources sets the plugin to `true`: your user settings; a `.claude/settings.local.json` that git doesn't track; the `--settings` flag; managed settings." A `true` in the committed project `.claude/settings.json` alone does not fetch or install it. Result: `/plugin` Errors shows "isn't installed here".
  - Teammates must run `claude plugin install <name>@<marketplace> --scope project` once per clone (install docs).
  - Declared marketplaces (`extraKnownMarketplaces`) are cloned in the background after session start, but the untrusted `-p` column above says they are not used. Cloud sessions do not add repo-declared marketplaces.
  - Repository-level plugins under `.claude/skills/` load only after the trust check; `-p` does not count (plugin loading reference).
- `-p` and background work (headless docs): by default the run waits for background commands, background subagents, Monitor watches, and pending self-paced `/loop` wakeups, up to a 10-minute idle cap (`CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS`, 0 = no cap; pending `/loop` wakeups wait past the cap). `SIGTERM` exits 143 and drops the in-progress turn; SIGINT ends the turn. `--max-budget-usd` stops remaining background work.
- Exit code: 0 on success, non-zero on failure. Invalid flag errors go to stderr before the run; an in-run failure is printed as the result on stdout.
- Plugins in `-p`: `/plugin` is unavailable ("`/plugin isn't available in this environment`"); installed plugins still load; install from the shell with `claude plugin install`.
- AGENTS.md (memory docs): Claude reads `AGENTS.md` instead of CLAUDE.md only when there is no `CLAUDE.md`, `.claude/CLAUDE.md`, or `CLAUDE.local.md` in the working directory or above. `~/.claude/CLAUDE.md`, managed CLAUDE.md, and `.claude/rules/` do not count. Requires v2.1.277 or later; some sessions (Bedrock, telemetry disabled) could not load AGENTS.md before v2.1.281. Setting `claudeMdExcludes`/`instructionFiles` options (`claude-md-and-agents-md`) loads both. Under `-p`, whether AGENTS.md loads follows these same rules (inference; not stated for `-p` specifically).

## F. Scheduling and background execution

Sources: https://code.claude.com/docs/en/scheduled-tasks.md ; https://code.claude.com/docs/en/routines.md (cloud scheduled tasks, formerly routines; research preview) ; https://code.claude.com/docs/en/github-actions.md ; https://code.claude.com/docs/en/headless.md.

- Three options, from the docs comparison table:
  - Cloud scheduled tasks (`/schedule`, alias `/routines`, claude.ai/code/routines): run on Anthropic-managed cloud (or a self-hosted environment); do not need your machine; minimum interval 1 hour; "Auto mode by default" for permission prompts.
  - Desktop scheduled tasks: run on your machine; machine must be on; minimum 1 minute when Claude sets it, 1 hour in the forms.
  - `/loop` and cron tools: run in an open session on your machine; session must stay open; minimum 1 minute.
- Cloud scheduled tasks (routines.md):
  - A saved configuration: prompt, one or more repositories (each cloned fresh per run; Claude pushes to `claude/`-prefixed branches), connectors (all connected by default; remove unneeded), an environment (network access, env vars, setup script, cached), model and effort.
  - Triggers: Schedule (hourly, nightly, weekly, one-off), API (HTTP POST to `/fire` with bearer token; optional `text` wrapped as untrusted `<routine-fire-payload>`), GitHub events (pull_request, release, issue; filters on author, title, body, base/head branch, labels, draft, merged; `matches regex` matches whole value).
  - Cron: 5-field; expressions running more often than once per hour are rejected; cron without `CRON_TZ=` is UTC.
  - Runs are full Claude Code cloud sessions: shell, skills (including ones committed to the repo), connectors. Auto mode by default; a run pauses only on ask rules or repeated classifier blocks.
  - Limits (routines.md "Usage and limits"): scheduled runs 100 per hour per account (waits); "Run now", API fires, and one-off re-runs 30 per hour per task (shared count); API fires 100 per hour per account; GitHub events have per-task and per-account hourly caps (dropped beyond). No overage on the hourly limits. Runs draw subscription usage like interactive sessions.
  - Availability: Pro, Max, Ultra, Team, Enterprise; `/schedule` requires a claude.ai subscription login; Console API keys, profiles, and cloud-provider auth are refused. Team/Enterprise owners can disable it (Organization settings > Capabilities > Remote sessions).
  - GitHub connection: a missing connection skips runs for up to 72 hours, then the task turns off.
  - Scheduled tasks belong to the individual account; actions run as that user (commits carry the user's GitHub identity).
  - Cost: subscription usage; no per-run dollar figure in the docs.
- Local `/loop` and cron (scheduled-tasks.md):
  - `/loop [interval] [prompt]`: fixed interval converts to cron (seconds rounded up to minutes); omitted interval = self-paced (1 minute to 1 hour delays); omitted prompt = built-in maintenance prompt or `loop.md` (`.claude/loop.md` takes precedence over `~/.claude/loop.md`; content over 25,000 bytes truncated). Alias `/proactive`.
  - Cron tools: `CronCreate` (5-field cron, recurring or one-shot), `CronList`, `CronDelete`. Up to 50 tasks per session. 8-character IDs.
  - Recurring tasks expire 30 days after creation (v2.1.330 or later; 7 days before v2.1.330); the final run fires, then deletes.
  - Session-scoped: tasks fire only while Claude Code is running and idle; no catch-up for missed fires; restored on `--resume`/`--continue` except expired ones; with feature-flag fetching off, kept tasks are stored in `.claude/scheduled_tasks.json`.
  - Jitter: recurring tasks run up to half the gap (max 30 minutes) late, except `*/5 * * * *`; one-shots on :00/:30 may run up to 90 seconds early.
  - Disable: `CLAUDE_CODE_DISABLE_CRON=1`.
  - Stopping: Esc on empty prompt for self-paced; fixed-interval loops must be cancelled by asking Claude.
- GitHub Actions (github-actions.md):
  - Action: `anthropics/claude-code-action@v1`. Inputs: `prompt`, `claude_args` (any CLI arg, e.g. `--model`, `--max-turns`, `--allowedTools`), `anthropic_api_key` or `claude_code_oauth_token`, `github_token`, `plugin_marketplaces` and `plugins` (install plugins before the run; `plugin@marketplace`), `settings` (JSON or path), `trigger_phrase` (default `@claude`), `use_bedrock`, `use_vertex`, `use_foundry`. Workload identity federation inputs exist.
  - Mode: no `prompt` = interactive (waits for `@claude`); with `prompt` = automation (runs on any event, including `schedule`).
  - Scheduled runs: `schedule` workflows run only from the default branch; in public repos GitHub disables the schedule after 60 days without repository activity; the scheduled run is attributed to a repository user, and bots must be listed in `allowed_bots`.
  - Without a `prompt` tool grant, Claude has no shell or GitHub API access; grant tools via `--allowedTools` in `claude_args` or `permissions.allow` in `settings`. A skill prompt (`/plugin:skill`) uses the skill's `allowed-tools`.
  - Plugin example: `plugin_marketplaces: "https://github.com/anthropics/claude-plugins-official.git"`, `plugins: "code-review@claude-plugins-official"`, `prompt: "/code-review:code-review --comment ..."`.
  - Running `claude plugin eval` in CI is not described on the Actions page; the plugin-eval page covers CI with a plain install and credentials.
  - Cost: Actions minutes plus API tokens or subscription (OAuth token).
- Background tasks in `-p` (headless): see E.

## G. Plugin distribution (for versioned experiments and ablation)

Sources: https://code.claude.com/docs/en/plugins/install.md ; https://code.claude.com/docs/en/plugins/loading.md ; https://code.claude.com/docs/en/plugins/marketplace-reference.md ; https://code.claude.com/docs/en/plugins/cli-reference.md.

- Marketplaces: `/plugin marketplace add` or `claude plugin marketplace add` with: GitHub `owner/repo`; `owner/repo#ref` (branch or tag); git URL (`https://`, `git@`); local path (`./` or `../`); hosted `marketplace.json` URL. From the shell, `claude plugin marketplace list|update|remove`. Official `claude-plugins-official` is added automatically on first interactive start.
- Marketplace source `github`/`git` fields: `repo`, `url`, `ref` (branch, tag, or full 40-character lowercase commit SHA; SHA needs v2.1.324 or later), `path`, `sparsePaths`. The marketplace reference says: "To keep refreshes and auto-updates from moving a `github` or `git` marketplace off a commit you've reviewed, set `ref` to that commit's full SHA."
- Plugin entry sources (`marketplace.json` `plugins[].source`):
  - `github`: `repo`, `ref`, `sha` (full 40-character SHA; Claude checks out `sha` when both are set).
  - `url`: `url`, `ref`, `sha`.
  - `git-subdir`: `url`, `path`, `ref`, `sha`.
  - `npm`: `package`, `version`, `registry` (no install scripts run).
  - `archive`: `url` (HTTPS), `sha256`.
  - `command`: `command`, `timeout`, `mode` (`copy` default, or `link`); re-run once per session.
  - Relative path string `./plugins/x` (resolves from marketplace root; `..` rejected).
- Version resolution (loading reference, "How Claude Code computes the version"): (1) manifest `version` in `plugin.json` (wins); (2) `version` in the marketplace entry; (3) otherwise by source type: github/url/git-subdir = commit SHA shortened to 12 characters; archive = sha256 shortened to 12; relative path in a git marketplace = commit SHA of the directory; local directory with no git = `unknown`; npm = `unknown`. A pinned manifest `version` means new commits do not change the version, so users stay on the cached copy until the string changes. Leaving `version` out tracks commits.
- Plugin dependencies: entry `dependencies` array (`"name"`, `"name@marketplace"`, or object). Install and enable pull in declared dependencies at the same scope; disable refuses when another enabled plugin needs it; `claude plugin prune` removes auto-installed orphans. Version constraint syntax for dependencies: UNCONFIRMED (dependencies page not fetched). Entry `engines: {"claude-code": "<semver range>"}` requires v2.1.323 or later.
- Scope and settings written (install docs, "Choose an install scope"):
  - user: `~/.claude/settings.json` `enabledPlugins`.
  - project: `.claude/settings.json` (committed; enables for collaborators but does not download; see E).
  - local: `.claude/settings.local.json`.
  - Format: `"enabledPlugins": {"<name>@<marketplace>": true | false}`; `<name>@inline` for `--plugin-dir`; `<name>@skills-dir`; `<name>@synced`.
  - Precedence (loading reference table, low to high): `--add-dir` settings; user; project; local; flag (`--settings`); managed (true forces on, false blocks, no override).
  - Per-invocation disable: `--settings '{"enabledPlugins": {"x@m": false}}'` uses the flag source, which overrides user/project/local. Inferred from the precedence table; not shown by an explicit example.
  - Plugin-level `defaultEnabled: false` (manifest or entry) starts the plugin off until enabled.
- Shell commands: `claude plugin install <p>@<m> [--scope user|project|local] [--marketplace src] [--yes]`, `enable`, `disable`, `uninstall [--prune] [--scope]`, `update`, `list`, `details <name>` (shows always-on token cost), `validate`, `tag`, `test`, `eval`, `marketplace add|list|update|remove`. enable/disable act on the most specific scope that already lists the plugin; install/uninstall default to user scope.
- Local variants: `--plugin-dir <path>` (or `.zip`) loads a plugin for one session in place (no copy). Name conflicts (loading reference): an enabled `--plugin-dir`/`--plugin-url` plugin silently replaces an installed marketplace plugin of the same manifest name; a skills-dir copy gets a `Not loaded` error row. A `--plugin-dir` copy is ignored when managed settings lock that name. Two enabled plugins with the same manifest name: one plugin's hooks are left out. To keep a session-only plugin from shadowing, set its id to `false`.
- Updates: marketplaces with auto-update on refresh after first message (random delay up to 10 minutes). Auto-update on by default for official marketplaces (except knowledge-work-plugins and first-party-plugins), claude.ai-added marketplaces; off for others. `DISABLE_AUTOUPDATER=1`, `DISABLE_UPDATES=1`, `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` turn it off. Installed copies live under `~/.claude/plugins/cache/<marketplace>/<plugin>/<version>/`; orphaned directories removed after 14 days.
- Plugin paths: `${CLAUDE_PLUGIN_ROOT}` = version directory; `${CLAUDE_PLUGIN_DATA}` = persistent per-plugin data, kept across updates, deleted on last uninstall unless kept.
- Plugins reachable by a cloud session: user- and local-scope installs are not available in cloud sessions; claude.ai account plugins are.

## H. Transcripts and telemetry

Sources: https://code.claude.com/docs/en/sessions.md (fetched 2026-12-11) ; https://code.claude.com/docs/en/monitoring-usage.md ; https://code.claude.com/docs/en/settings-reference.md (cleanupPeriodDays entry located via index only).

- Transcript location: `~/.claude/projects/<project>/<session-id>.jsonl`, where `<project>` is the working directory path with non-alphanumeric characters replaced by `-`. Names over 200 characters are truncated with a hash appended. `CLAUDE_CONFIG_DIR` moves the root; `CLAUDE_CODE_PROJECT_DIR_NAME` names the project directory (requires `CLAUDE_CONFIG_DIR` too).
- Format: JSONL, one entry per line: a message, a tool use or result, a record of a request sent to the model, or a metadata entry. Docs: "The entry format is internal to Claude Code and changes between versions, so scripts that parse these files directly can break on any release." Recommended interfaces: `/export`, `--output-format json|stream-json`, `claude -p --resume <id>`, the `transcript_path` field that hooks and status line commands receive, and the Agent SDK.
- Subagent transcripts, tool results, and file-history locations: not documented on this page (UNCONFIRMED).
- Retention: `cleanupPeriodDays` (settings key, "Choose how many days Claude Code keeps transcripts before deleting them"). Sessions page: "Change the 30-day retention" (default 30 days). Whether 0 is allowed: UNCONFIRMED. `desktopSessionCleanupPeriodDays` sets the limit for Claude Desktop and Cowork transcripts. `CLAUDE_CODE_TRANSCRIPT_LOCAL_GC` limits growth of `-p` and SDK transcript files. `CLAUDE_CODE_SKIP_PROMPT_HISTORY` suppresses transcript writes in all modes. `--no-session-persistence` suppresses writes for one `-p` run (such a run cannot be resumed).
- `-p` and SDK sessions are saved, but they are left out of the session picker and `claude --continue`; `claude -p --continue` includes them. Resume with `claude --resume <session-id>`.
- Delete: `claude purge [path]` removes a project's transcripts, tasks, file history, and `~/.claude.json` entry.
- OpenTelemetry (monitoring-usage.md; undated page):
  - Enable: `CLAUDE_CODE_ENABLE_TELEMETRY=1`; `OTEL_METRICS_EXPORTER` (otlp, prometheus, console, none); `OTEL_LOGS_EXPORTER` (otlp, console, none); `OTEL_EXPORTER_OTLP_PROTOCOL`, `OTEL_EXPORTER_OTLP_ENDPOINT`, `OTEL_EXPORTER_OTLP_HEADERS`; `OTEL_METRIC_EXPORT_INTERVAL` (default 60000 ms); `OTEL_LOGS_EXPORT_INTERVAL` (default 5000 ms). Repository `.claude/settings.json` cannot set OTEL exporter variables (use managed settings, the shell, or `~/.claude/settings.json`).
  - Metrics: `claude_code.session.count` (`start_type`: fresh, resume, continue, agents_view); `claude_code.lines_of_code.count` (`type` added/removed); `claude_code.pull_request.count`; `claude_code.commit.count`; `claude_code.cost.usage` (USD; attributes model, query_source, speed, effort, agent.name, skill.name, plugin.name, marketplace.name, mcp_server.name, mcp_tool.name); `claude_code.token.usage` (tokens; `type` input/output/cacheRead/cacheCreation, same attribution attributes); `claude_code.code_edit_tool.decision` (tool_name, decision accept/reject, source, language); `claude_code.active_time.total` (seconds; user/cli).
  - Events (logs): `claude_code.user_prompt` (prompt_length, prompt when enabled, command_name, command_source); `claude_code.assistant_response`; `claude_code.tool_result` (tool_name, tool_use_id, success, duration_ms, error_type, decision_source, tool_input_size_bytes, tool_result_size_bytes, mcp_server_scope, tool_parameters and tool_input when gated); `claude_code.api_request` (model, cost_usd, duration_ms, ttft_ms, input/output/cache tokens, query_source, effort); `claude_code.api_error`; `claude_code.api_refusal`; `claude_code.api_request_body` / `api_response_body` (only with `OTEL_LOG_RAW_API_BODIES`). Referenced without detail: `managed_settings_resolved`, `plugin_loaded`, `mcp_server_connection`, `subagent_completed`, `safety_event`, `tool_decision`. Each event has `event.timestamp`, `event.sequence`, `prompt.id`.
  - Redaction: `OTEL_LOG_USER_PROMPTS` (default off, shows `<REDACTED>`), `OTEL_LOG_ASSISTANT_RESPONSES`, `OTEL_LOG_TOOL_DETAILS` (adds tool parameters, Bash commands, MCP server and tool names, skill names, file_path, full error messages, and real plugin/agent/skill names on cost and token metrics; without it, custom plugin names are redacted to "custom"), `OTEL_LOG_TOOL_CONTENT` (traces only), `OTEL_LOG_RAW_API_BODIES` (implies the three above), `OTEL_RESOURCE_INCLUDE_HOST` (v2.1.326 or later).
  - Skill invocations: no dedicated skill event. Visible as `skill.name` on cost, token, and api_* records; as `skill_name` in `tool_parameters` on `tool_result` for the Skill tool (needs `OTEL_LOG_TOOL_DETAILS=1`); as the `skill_name` span attribute on `claude_code.tool` spans (also needs it).
  - Hook outcomes: no hook event in logs. Only on the `claude_code.hook` span, which needs detailed beta tracing (`ENABLE_BETA_TRACING_DETAILED=1` and `BETA_TRACING_ENDPOINT`). Attributes: `hook_event`, `hook_name`, `num_hooks`, `duration_ms`, `num_success`, `num_blocking`, `num_non_blocking_error`, `num_cancelled`, `hook_definitions` (gated).
  - Verify: `claude_code.session.count` for metrics; `claude_code.user_prompt` for logs.
- Plugin-eval runs and telemetry: embedded reference says the child process is pinned to essential traffic only (no telemetry); not in the public eval docs.

## Surprises (facts a designer would likely get wrong)

- `claude plugin eval` default is two arms: a plugin that resolves doubles the number of runs and cost. Default `--threshold` is 1.0, so any imperfect case exits 1.
- Judge model default conflicts between the CLI help (haiku) and the docs (background-task model). `ANTHROPIC_MODEL` is documented as used, but the embedded reference says it is not inherited. Pin `--model` and `--judge-model` in any gate.
- The public eval page's minimum version (2.1.269) conflicts with the embedded reference's versions. Build 2.1.332 satisfies both.
- `claude -p` in a never-trusted folder still runs the repo's `.claude/settings.json` hooks and connects `.mcp.json` servers without asking. Under `-p`, repo `permissions.allow` rules and `extraKnownMarketplaces` are NOT used. `--bare` turns off hooks from settings and plugins, and also hooks in `--settings` and in `--plugin-dir` plugins.
- Settings files that fail validation are silently ignored under `-p` (CLI help).
- A plugin enabled only in the repo's `.claude/settings.json` is NOT fetched by headless or teammate runs; it must be installed (`claude plugin install ... --scope project`) on each machine.
- `-p` with `--permission-mode` unset starts in Manual mode (v2.1.302 or later), so tool calls that need approval are denied unless approved by a rule, a PermissionRequest hook, or `--permission-prompt-tool`.
- Workflow tool calls under `-p` go through permission evaluation; a run needs `Workflow` or `Workflow(<name>)` in allow rules, auto mode, bypass, a PreToolUse allow hook (not in plan mode), or a host approver.
- A plugin manifest that pins `version` keeps users on the cached copy until the string changes, even when commits land. Without a `version`, the commit SHA is the version.
- A `--plugin-dir` plugin with the same manifest name silently replaces the installed marketplace copy (session only). Useful for variants; also a trap.
- Hook `if` works only on tool events and PreSkillShellCommand; `PreToolUse` `if` is best-effort, not enforcement.
- Hook handler types include `mcp_tool` in addition to command, prompt, agent, http.
- Local `/loop` and cron jobs die with the session; recurring ones expire after 30 days (v2.1.330+). Cloud scheduled tasks have a 1-hour minimum interval and reject more frequent cron.
- `/schedule` requires a claude.ai subscription login; API-key auth is refused. Cloud scheduled tasks run in auto mode by default.
- A `claude -p` run waits up to 10 minutes idle for background work and pending `/loop` wakeups by default; SIGTERM drops the in-progress turn (exit 143).
- GitHub scheduled workflows run only from the default branch; public repos disable schedules after 60 days of inactivity.
- Telemetry has no skill-invocation event and no hook event in logs; skill names appear only with `OTEL_LOG_TOOL_DETAILS=1`.
- Transcript JSONL format is internal and changes between versions; `-p` transcripts are saved but hidden from the picker.
- AGENTS.md is read only when no CLAUDE.md (including `.claude/CLAUDE.md` and `CLAUDE.local.md`) exists in the working directory or above; `~/.claude/CLAUDE.md` does not block it.
- `--bare` is documented as a future default for `-p`.
- Eval: `file_exists` ignores files the scaffold made or Claude only edited; `files` grader gives paths not contents.


## Unconfirmed

- Judge model default for `claude plugin eval`: CLI help says haiku, docs say the background-task model. Which one applies on 2.1.332 was not verified.
- Whether `ANTHROPIC_MODEL` is inherited by eval child runs: docs say yes, embedded reference says no.
- Minimum Claude Code version for `claude plugin eval`: docs say 2.1.269; embedded reference says the command exists from 2.1.198 and stable --json v1 from 2.1.210. Not reconciled.
- Any built-in version-vs-version or commit-vs-commit comparison in `claude plugin eval`: none documented; only with/without arms.
- Variance statistics (standard deviation, confidence interval) in plugin eval or skill-creator benchmark: not documented. skill-creator documents aggregates (pass rate, time, tokens), not run counts.
- skill-creator run counts and any statistical variance analysis; the user's brief mentions variance analysis, the docs do not confirm it.
- skill-creator eval file format details beyond evals/evals.json, grading.json, benchmark.json: agentskills.io page not fetched.
- /insights: whether it runs under `-p`, its output path, retention, and cost (costs.md#analyze-your-usage-patterns not fetched).
- /doctor name collision: the user's configured custom /doctor skill vs the bundled /doctor. Which one a session uses was not verified.
- Hook full per-event stdin schemas, including whether PostToolUse receives `tool_response`: fetched excerpt stopped before them.
- Whether hooks fire for dynamic workflow agents (workflows page says they are spawned as subagents; no explicit statement about hooks).
- Plugin dependency version constraint syntax (dependencies.md not fetched).
- Exact syntax of enabledPlugins and extraKnownMarketplaces in settings-reference (fetched index only; the detailed anchors beyond char 100000 were not read). Format `"name@marketplace": true|false` is from loading.md.
- cleanupPeriodDays: default 30 days per sessions.md; whether 0 is accepted and exact deletion rules (claude-directory.md#cleaned-up-automatically not fetched).
- Subagent transcript location and tool-results storage: not documented on the sessions page.
- Desktop scheduled tasks details (desktop-scheduled-tasks.md not fetched beyond the comparison table).
- Per-invocation disable of an installed plugin via `--settings '{"enabledPlugins":{"x@m":false}}'`: inferred from the precedence table, not shown by an example.
- Whether AGENTS.md is loaded under `claude -p` on 2.1.332 specifically (memory docs state the rules without a -p note).
- Scheduled-task cost in dollars: docs give only subscription usage and hourly run limits.
- OpenTelemetry `tool_decision`, `plugin_loaded`, `subagent_completed`, `safety_event` attributes: named but not described on the fetched page.
- Whether `claude plugin eval` runs of a path target load the target's own `.claude/` settings: docs say no `.claude/` loads from above or inside the workspace; the plugin's own hooks do load.
- Hooks in `claude -p` with `--bare`: fetched text says `--bare` skips settings and plugin hooks; full bare-mode SDK hook behaviour not fully read.
- Skill-doctor's 7-day window and per-skill token figures are from the embedded reference only, not the public docs.

## Surprises

- Plugin eval runs two arms by default when a plugin resolves, so cost and run count double. Default `--threshold` is 1.0, so any case below perfect makes the command exit 1.
- The judge model default conflicts: CLI help says haiku, docs say the background-task model. Pin `--judge-model` in any gate.
- `ANTHROPIC_MODEL` is documented as used by eval runs but the embedded reference says it is not inherited. Pin `--model`.
- Under `claude -p` in a never-trusted folder, the repo's `.claude/settings.json` hooks still run and `.mcp.json` servers connect without asking; repo `permissions.allow` rules and `extraKnownMarketplaces` are not used.
- `--bare` turns off settings and plugin hooks, including hooks passed via `--settings` and plugins loaded with `--plugin-dir`. The docs say `--bare` will become the default for `-p` in a future release.
- Settings files that fail validation are silently ignored under `-p`.
- A plugin enabled only in the repo's `.claude/settings.json` is not fetched on headless or teammate runs; it must be installed on each machine.
- Under `-p` with no permission mode set, runs start in Manual mode (v2.1.302+): calls needing approval are denied unless a rule, PermissionRequest hook, or permission-prompt tool approves them.
- Workflow tool calls under `-p` go through normal permission evaluation and need a `Workflow` allow rule (or auto mode, bypass, an allow hook outside plan mode, or a host approver).
- A manifest `version` field pins the plugin version: pushing commits does not update users until the string changes. Without it, the commit SHA is the version.
- A `--plugin-dir` plugin with the same manifest name silently replaces the installed marketplace copy for the session.
- Hook `if` conditions work only on tool events and PreSkillShellCommand, with a single permission-rule pattern and no combinators. The docs call the matching best-effort.
- Hook handler types include `mcp_tool` as well as command, prompt, agent, and http.
- Local `/loop` and cron tasks live only while the session runs; recurring ones expire after 30 days (v2.1.330+). Cloud scheduled tasks have a 1-hour minimum interval and reject cron expressions more frequent than hourly.
- `/schedule` requires a claude.ai subscription login; Console API-key auth is refused. Cloud scheduled tasks run in auto mode by default.
- A `claude -p` run waits up to 10 minutes idle for background commands, subagents, Monitor, and pending `/loop` wakeups by default; SIGTERM exits 143 and drops the in-progress turn.
- GitHub scheduled workflows run only from the default branch and, in public repos, are disabled after 60 days without repository activity.
- Telemetry has no skill-invocation event and no hook event in logs. Skill names appear only with `OTEL_LOG_TOOL_DETAILS=1`, and hook outcomes only in beta detailed tracing.
- Transcript JSONL format is internal and may change between versions. `-p` sessions are saved but hidden from the session picker and from `--continue`.
- AGENTS.md is read only when no CLAUDE.md, `.claude/CLAUDE.md`, or `CLAUDE.local.md` exists in the working directory or above; `~/.claude/CLAUDE.md` does not block it.
- `file_exists` grader ignores files the scaffold created or Claude only edited; the `files` grader gives paths, not contents.
