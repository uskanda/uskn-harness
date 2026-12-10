
# Fact sheet: sandboxing, permission tiers, and strictness profiles in other agents

Retrieved 2026-12-11. Claude Code CLI on this machine: `2.1.332 (Claude Code)` (verified with `claude --version`). Most code.claude.com pages carry no publication date; the version markers quoted below are the only dates the docs give. "Docs" = code.claude.com unless stated. Where the docs and the CLI disagree, it is marked.

## A. Sandbox settings (Bash sandbox)

Sources: https://code.claude.com/docs/en/sandboxing.md ; https://code.claude.com/docs/en/settings-reference.md (partly truncated in retrieval; per-key defaults were mostly not visible) ; https://code.claude.com/docs/en/sandbox-environments.md

**Enablement and default.** "The sandbox is off by default." Turn on with `/sandbox` or `sandbox.enabled: true` in a settings file. Platforms: macOS uses the built-in Seatbelt framework; Linux and WSL2 use `bubblewrap` and `socat` (seccomp filter optional, from `@anthropic-ai/sandbox-runtime`); WSL1 is unsupported; "On native Windows, Claude Code runs commands unsandboxed."

**Keys listed in the docs** (type/default where the docs state it):
- `sandbox.enabled`: default false (docs: "off by default").
- `sandbox.failIfUnavailable`: when true, Claude Code refuses to start if the sandbox cannot run (default implied false; not stated explicitly). Also refuses each sandboxed command when the sandbox fails mid-session (`Sandbox is required...` messages).
- `sandbox.autoAllowBashIfSandboxed`: "Run sandboxed commands without a permission prompt." Default NOT stated (UNCONFIRMED). Appears in the admin section and `/sandbox` panel as the auto-allow mode switch.
- `sandbox.allowUnsandboxedCommands`: "Let Claude retry a blocked command outside the sandbox, or forbid it." When false, Claude Code ignores `dangerouslyDisableSandbox`. Default implied true (exact default UNCONFIRMED).
- `sandbox.excludedCommands`: array; see matching rules below.
- `sandbox.ignoreViolations`: map of command pattern to paths whose violations are silenced.
- `sandbox.enableWeakerNestedSandbox`, `sandbox.enableWeakerNetworkIsolation`, `sandbox.allowNestedUserNamespaces` (v2.1.305; user or managed), `sandbox.allowAppleEvents` (user or managed; user/managed/CLI only, project cannot enable), `sandbox.bwrapPath`, `sandbox.socatPath`, `sandbox.ripgrep` (managed or user).
- Filesystem: `sandbox.filesystem.allowWrite`, `denyWrite` (denyWrite wins inside allowed paths), `allowRead` (re-opens inside denied regions; the sandboxing page says a `denyRead` entry does not stop the Read tool), `denyRead`, `disabled` (default false; turns off filesystem isolation but keeps network isolation; user or managed), `allowManagedReadPathsOnly` (managed only).
- Network: `sandbox.network.allowedDomains` (starts empty), `deniedDomains` (wins even inside an allowed wildcard), `allowUnixSockets` (macOS list), `allowAllUnixSockets`, `allowLocalBinding` (macOS; Linux has no effect), `allowMachLookup`, `httpProxyPort`, `socksProxyPort`, `tlsTerminate` (experimental, user or managed), `strictAllowlist` (v2.1.219; deny instead of prompt; user, managed, or `--settings`), `allowManagedDomainsOnly` (managed only; non-allowed domains blocked automatically).
- Credentials (v2.1.341+): `sandbox.credentials.preset` ("standard" or "none"; default standard), `files` and `envVars` entries with `mode: "deny"` or `"mask"`, `awsPairs`, `sigv4`, `allowPlaintextInject`. Default hidden locations for sandboxed commands: `~/.ssh` (except known_hosts, allowed_signers, up to 100 `*.pub`), `~/.aws`, `~/.config/gcloud`, `~/.azure`, `~/.okta`, `~/.vault-token`, `~/.terraform.d/credentials.tfrc.json` and `~/.terraformrc`, `~/.gnupg`, Claude Code sign-in token files. "The list applies only to sandboxed commands. Claude's Read tool, unsandboxed retries, and other things that run outside the sandbox can still read these locations."
- Docs default access table (sandbox-environments/sandboxing): writes allowed in working directory, a per-user temp dir, and added directories; reads allowed "Most of the machine, except common credential locations"; network "No direct route out" and allowed domains "start empty"; environment "Inherited from Claude Code, including any secrets."

**Merging across scopes.**
- Filesystem arrays: "combining the paths rather than replacing one scope's array with another's" (concatenate).
- Credentials `deny` entries: merged from every scope; "no scope can remove one that another scope added."
- Boolean keys (`enabled`, `failIfUnavailable`): "When managed settings set a Boolean key ... Claude Code uses the managed value." A `false` in user settings, `--settings`, or managed holds even when a project sets `true`. Before v2.1.285 a project `true` overrode a user `false`.
- Managed-settings file merge: `managed-settings.json` first, then `managed-settings.d/*.json` alphabetically; nested blocks such as `sandbox` merge key by key (managed-settings page). Exact scalar-conflict rule was truncated in retrieval (UNCONFIRMED).

**Admin-required sandbox.** Sandbox becomes admin-required when managed settings set `allowUnsandboxedCommands: false`, or `--settings` sets it unless managed sets it true, or managed sets `allowManagedDomainsOnly: true`. While admin-required, repository files (`.claude/settings.json`, `.claude/settings.local.json`) are ignored for: all `excludedCommands`, `ignoreViolations`, `network.allowedDomains`, `allowUnixSockets`, `allowMachLookup`, proxy ports; `filesystem.allowWrite`, `Edit(...)` allow rules and `additionalDirectories` for sandboxed write access; `WebFetch(domain:...)` allow hosts; `enableWeakerNestedSandbox`, `enableWeakerNetworkIsolation`, `allowAllUnixSockets`, `allowLocalBinding` (true ignored, false still applies); `enabled`/`failIfUnavailable` set false when user settings set true; `filesystem.allowRead` entries under paths denied elsewhere. Requires v2.1.285+ (earlier: v2.1.282 to 2.1.284 ignored repo `excludedCommands`).

**`excludedCommands` matching (verbatim rules from docs).**
- "entries use the same syntax as a `Bash(...)` permission rule, where a pattern with no wildcard is an exact match. `docker` matches only `docker` with no arguments. `docker *` matches `docker` with or without arguments."
- "Every command in the call has to match: `npm ci && docker compose build` stays sandboxed unless another entry covers `npm ci`."
- "Claude Code matches the text of the call: a script or `make` target that calls `docker` internally doesn't match, and neither does `/usr/local/bin/docker`."
- Per sandbox-environments/sandboxing: a call that adds a redirect to a file, a `cd`, `git -C`, or a command substitution `$(...)` stays sandboxed.
- An excluded command "runs with your full access" and has no filesystem or network proxy limits. Excluded commands still obey `allowWrite` paths outside the working directory via the normal permission flow.

**What the sandbox does not cover** (sandboxing page, "What runs outside the sandbox"):
- Built-in Read, Edit, Write, WebFetch, WebSearch: "follow [permission rules] instead. A `denyRead` entry doesn't stop the Read tool, and `allowedDomains` doesn't limit WebFetch."
- Hooks: "command hooks, local MCP servers, plugin monitors, LSP servers, and helper commands such as your status line command and `apiKeyHelper` run with your full access."
- Mods: file access, network, and `$.process` programs are not sandboxed.
- `!` shell-mode commands typed by the user: "run unsandboxed in most sessions."
- Excluded commands and unsandboxed retries.
- Plugin `bin/`: the components page says bin/ is on the PATH of the Bash tool's shell; a PowerShell command outside the sandbox finds them, "and a sandboxed PowerShell command doesn't." Whether a Bash-run bin command is sandboxed is implied by it being a Bash-tool command but not stated (UNCONFIRMED as an explicit statement).
- Subagents share the parent's sandbox config; background sessions are sandboxed per their own settings (sandboxing page, Scope section).
- Computer use and Mods run on the real desktop.

**Network path.** Commands reach a proxy on the host via `HTTP_PROXY`/`HTTPS_PROXY`/`ALL_PROXY`; the proxy checks hostnames only and does not inspect TLS by default. Tools that ignore proxy variables (plain ssh, most DB drivers) fail. UDP, QUIC, ICMP cannot leave. Hosts outside the allowlist: permission mode decides (bypass: allowed without prompt; manual: prompt; auto: refuses unless a per-command list approved; dontAsk: refused). Per-command allowed domains (v2.1.271+, auto mode): a command can carry hosts; "A per-command list widens only what the sandbox denies by default. `deniedDomains` entries still block."

## B. Sandbox and permissions together

Sources: https://code.claude.com/docs/en/permission-modes.md ; https://code.claude.com/docs/en/permissions.md ; https://code.claude.com/docs/en/auto-mode-config.md ; https://code.claude.com/docs/en/sandboxing.md ; https://code.claude.com/docs/en/devcontainer.md (classifier wording)

**Sandbox modes** (sandboxing page): "In both, the sandbox enforces the same filesystem and network restrictions; the difference is only in whether sandboxed commands are auto-approved." Auto-allow mode: "Claude Code approves a command automatically, with no prompt, when the command runs inside the sandbox." Regular permissions mode: "All Bash commands go through the regular permission flow, even when sandboxed."

**Permission modes** (permission-modes page, verbatim table descriptions):
- `default`: "File reads inside your working directories and other actions that need no approval, such as starting a subagent." Bash outside the built-in read-only set prompts. Best for "Sensitive work, unfamiliar code."
- `acceptEdits`: "Reads, file edits, and common filesystem commands (`mkdir`, `touch`, `mv`, `cp`, etc.)." Auto-approves mkdir, touch, rm, rmdir, mv, cp, sed on in-scope paths; other Bash still prompts.
- `plan`: "Reads, plus classifier-approved commands when auto mode is available." With `useAutoModeDuringPlan` (default on) the classifier reviews shell commands other than critical-path removals instead of prompting.
- `auto`: "Everything, with background safety checks." Sandboxed commands get no network by default; hosts are named per command and the classifier reviews them.
- `dontAsk`: "anything that would prompt is denied, though a mod you installed can still approve some of those calls." Best for "Locked-down CI and scripts."
- `bypassPermissions`: "Everything, with a few exceptions." Best for "Isolated containers and VMs only." Deny rules still block; allow rules have no effect.
- CLI alias: `manual` = `default`. Docs say `--permission-mode` "Accepts `default`, ... or `manual` as an alias for `default`" (CLI reference), but the CLI `--help` lists choices `acceptEdits, auto, bypassPermissions, manual, dontAsk, plan` and omits `default`. Docs and CLI disagree on the listed value; the alias works per docs (v2.1.200+).
- Settings key `permissions.defaultMode` accepts the same values. `auto` and `bypassPermissions` set in project or local settings do not take effect (v2.1.257 changed from "bypassPermissions took effect from any file").
- Cloud sessions ignore `defaultMode: "dontAsk"` and `bypassPermissions` from settings files; bypass is not available in cloud sessions.
- Default starting mode: permission-modes page says from v2.1.283, "auto mode is the built-in starting permission mode for interactive terminal and VS Code sessions." For `claude -p` and the Agent SDK with no mode set, runs "start in Manual mode" from v2.1.302. This contradicts the common assumption that `default` is the start mode; treat as docs-stated, not verified on this machine.
- Bypass refuses root/sudo on Linux and macOS unless inside a recognized sandbox (permission-modes page).

**Unsandboxed retry gating** (sandboxing page, "The unsandboxed retry"): bypassPermissions: runs without prompt; manual and acceptEdits: prompt titled "unsandboxed"; auto: "a separate classifier model evaluates the underlying command"; dontAsk: denied; plan: see plan rules. A matching allow rule such as `Bash(curl *)` also approves the retry. An ask rule `Bash(dangerouslyDisableSandbox:true)` forces a prompt and "takes precedence over a matching allow rule." While the sandbox is refusing commands with `Sandbox is required`, the retry is ignored. `allowUnsandboxedCommands: false` removes the parameter entirely.

**Auto-mode classifier** (permission-modes page):
- "A separate classifier model reviews actions before they run and blocks the ones it judges risky. It looks for actions that go beyond your request, target unrecognized infrastructure, or follow hostile content Claude read."
- Reviews actions that reach step 3 of its decision order; allow-rule matches resolve first (except protected-path writes and network-path reads); read-only actions and in-working-dir file edits auto-approved.
- Reads: "user messages, your CLAUDE.md content, and tool calls other than some read-only lookups such as file reads." Files that load on demand (subdirectory CLAUDE.md, path-scoped rules) are not added to the classifier's content.
- Default classifier model: "Claude Sonnet 5", overridable by `CLAUDE_CODE_AUTO_MODE_MODEL` (v2.1.302+).
- Limits: "Auto mode reduces permission prompts but does not guarantee safety." Isolation column: "None; a sandbox or container adds defense in depth." Devcontainer page: "The classifier is a per-action control, not an isolation boundary."
- Fallbacks: 3 blocks in a row or 20 total pauses auto mode and resumes prompting (not configurable). No server verdict: denied. `-p` without `--permission-prompt-tool`: action does not run, run continues.
- Availability: all plans; Team/Enterprise on by default but admins can set `permissions.disableAutoMode: "disable"` in managed settings; models: Opus 4.6+, Sonnet 4.6+, Haiku 5.5, Fable on Anthropic API; Sonnet 5+, Opus 4.7+, Haiku 5.5, Fable on Bedrock, Agent Platform, Foundry, gateway sessions.

**`autoMode` settings block** (auto-mode-config page):
- Keys: `autoMode.environment` (prose entries: org, source control, cloud providers, trusted buckets, trusted internal domains, key internal services, sensitive data locations, sensitive remote targets, protected IaC scopes, etc.), `autoMode.allow`, `autoMode.soft_deny`, `autoMode.hard_deny` (arrays of prose; `"$defaults"` splices the built-in list), `autoMode.classifyAllShell` (bool; suspends narrow Bash allow rules in auto mode and in plan mode with classifier review).
- Read from: `~/.claude/settings.json`, managed settings, and `--settings`/Agent SDK inline JSON. "The classifier doesn't read `autoMode` from project settings in `.claude/settings.json` or `.claude/settings.local.json`."
- Merge: entries from each scope are combined; "A developer can extend ... but can't remove entries that managed settings provide." Precedence inside the classifier: hard_deny first; soft_deny next; allow exceptions; explicit user intent overrides remaining soft blocks.
- `classifyAllShell` is honored from user or `--settings` even when managed sets false.
- CLI: `claude auto-mode defaults`, `config`, `critique`, `reset` (with `--yes`). Slash: `/auto-mode-setup` (v2.1.228+; not in cloud sessions), `/permissions` Auto mode tab (v2.1.246+).

**Permission rule syntax** (permissions page):
- Forms: `Tool` or `Tool(content)`; `Bash(*)` equals `Bash`. `Bash(npm run build)` exact; `Bash(npm run *)` matches `npm run build` but not `npm install`; `Bash(ls *)` matches `ls` and `ls -la` but not `lsof` (space is part of the rule); `Bash(ls*)` matches `lsof`; `:*` suffix equivalent to ` *` at end only.
- Compound commands split on `&&`, `||`, `;`, `|`, `|&`, `&`, newlines; every subcommand must be allowed for auto-approval. Deny and ask apply to any subcommand, including in subshells and `$(...)`.
- Wrappers stripped before matching: `timeout`, `time`, `nice`, `nohup`, `stdbuf`, `command`, `builtin`, zsh `noglob`. Not stripped: `direnv exec`, `devbox run`, `mise exec`, `npx`, `docker exec`.
- Rule matches command text, not the program. `Bash(curl *)` does not match `/usr/bin/curl ...` or `sh -c 'curl ...'`. Docs: "a deny or ask rule covers the invocation Claude usually produces and isn't a security boundary around the program."
- `Bash(command:rm *)`-style argument-field matches are ignored with a warning.
- Read/Edit: gitignore syntax. `/path` anchors at the settings source directory (`/src/**` in project settings = `<primary working dir>/src/**`); `//path` absolute; `~/` home; `Read(.env)` matches at any depth; `Read(//**/.env)` anywhere on disk.
- WebFetch: `WebFetch(domain:example.com)` exact host; `domain:*.example.com` subdomains at any depth; `domain:*` all hosts; bare `WebFetch` removes the tool; only the `domain:` form adds the host to the sandbox allowlist.
- MCP: `mcp__<server>__<tool>`; allow globs only after a literal `mcp__<server>__` prefix.
- Evaluation: "Rules are evaluated in order: deny, then ask, then allow. The first match in that order determines the outcome." Deny from any scope beats allow from any scope. PreToolUse hook `allow` does not bypass deny or ask rules; hook exit 2 blocks even when allow matches.
- Read-only built-in Bash set runs without prompt in every mode except as `blockReadsOutsideWorkingDirectories` changes it.
- `permissions.denyInsteadOfPrompting` (v2.1.319; true from user or `--settings`) turns prompts into denials.

**Directories.** `--add-dir` and `/add-dir` grant file access; `permissions.additionalDirectories` in settings grants file access only and loads no configuration (CLI and permissions docs). Project-level `additionalDirectories` and `allow` rules wait for the workspace trust dialog. `permissions.blockReadsOutsideWorkingDirectories` (v2.1.257+) and `permissions.blockWritesOutsideWorkingDirectories` (v2.1.314+) are locks: `true` from any scope is honored even when managed sets `false`.

**Hooks and permissions.** `PreToolUse` hooks cannot override deny or ask rules (permissions page, Extend permissions with hooks).

## C. Ways to select a different configuration per use case

Sources: https://code.claude.com/docs/en/settings.md ; https://code.claude.com/docs/en/cli-reference.md ; https://code.claude.com/docs/en/managed-settings.md ; https://code.claude.com/docs/en/headless.md ; https://code.claude.com/docs/en/plugins/components.md ; https://code.claude.com/docs/en/plugins/manifest-reference.md ; `claude --help` output on this machine.

**Scopes and precedence** (settings page, highest first): managed settings; command line (`--settings`); project local (`.claude/settings.local.json`); shared project (`.claude/settings.json`); user (`~/.claude/settings.json`). "A key set at a higher level overrides the same key set lower down." Environment variables are not a level; each variable/key pair is decided per pair. Managed sources: `managed-settings.json` and `managed-settings.d/`, MDM, server-managed (claude.ai console), SDK `managedSettings` from a host. Default delivery per OS: macOS `/Library/Application Support/ClaudeCode/managed-settings.json`; Linux and WSL `/etc/claude-code/managed-settings.json`; Windows `C:\Program Files\ClaudeCode\managed-settings.json`.

**Lists merge**; `fallbackModel`, `modelPicker`, `availableModels` (managed one replaces), `modelSettings` are exceptions. "Lists merge instead of overriding" applies to `permissions.allow`.

**Locks ("exceptions to managed precedence")** honored from any scope even when managed says otherwise: `disableClaudeAiConnectors`, `disableRemoteControl`, `enableArtifact`, `isolatePeerMachines`, `permissions.blockReadsOutsideWorkingDirectories`, `permissions.blockWritesOutsideWorkingDirectories`, `permissions.denyInsteadOfPrompting` (user or `--settings`), `autoMode.classifyAllShell` (user or `--settings`), `remoteControlAtStartup` (project false), `useAutoModeDuringPlan` (false from managed, `--settings`, user, local), `maxEffortLevel` (lowest cap wins), others.

**Managed-only locks** (managed docs): `allowManagedPermissionRulesOnly`, `allowManagedHooksOnly`, `allowManagedMcpServersOnly`, `permissions.disableBypassPermissionsMode` (`"disable"`), `permissions.disableAutoMode`, `sandbox.allowManagedDomainsOnly`, `sandbox.filesystem.allowManagedReadPathsOnly`, `managedSourcesBehavior` (`first-wins` default, or `merge`). Under `first-wins`, the highest-ranked admin source supplies the policy and lower sources are ignored.

**Managed-settings.d**: `managed-settings.json` merged first, then every `*.json` in `managed-settings.d/` alphabetically; numeric prefixes control order (`10-telemetry.json`); hidden and non-`.json` files ignored. Invalid JSON in any managed file stops startup.

**`--settings <file-or-json>`**: applies above user, project, local; below managed. Cannot set `Managed` or `Global config` keys. Must be a regular file of at most 2 MiB. Flags exist for some keys (`--model`, `--effort`).

**`--setting-sources <sources>`**: "Comma-separated list of setting sources to load (user, project, local)." Managed is not in the list (whether managed can be excluded: UNCONFIRMED). Version: `settingSources` filtering v2.1.246 (sandboxing page).

**`CLAUDE_CONFIG_DIR`**: relocates `~/.claude` (settings, session history, plugins) per settings page; in containers, `~/.claude.json` goes inside it too (devcontainer page). Exact list of relocated paths beyond these: UNCONFIRMED.

**`--permission-mode`**: see B. Also `--dangerously-skip-permissions` (= bypassPermissions), `--allow-dangerously-skip-permissions` (adds to Shift+Tab cycle without starting in it), `--restricted` (CLI help: "removes the built-in tools that run commands or code (Bash, PowerShell and the other code-running tools) and WebFetch unless --tools names them, and ignores user, project and local settings files (managed settings and --settings still apply ...). ... confines the file tools to the working directories (--add-dir included), refuses bypassPermissions"). The CLI reference doc gives a shorter description of --restricted; the settings-ignoring detail appears only in `--help` (docs/CLI difference). Requires v2.1.248+.

**`--tools`**: "" none, "default", or names such as `"Bash,Edit,Read"`. **`--allowedTools` / `--disallowedTools`**: space or comma lists, e.g. `"Bash(git *) Edit"`.

**`/sandbox` in session.** Opens the sandbox panel (Mode tab marks regular vs auto-allow). Saves choices to `.claude/settings.local.json`. The change "takes effect in your running session at the next shell command Claude runs." It cannot change `sandbox.enabled`, `sandbox.autoAllowBashIfSandboxed`, or `sandbox.allowUnsandboxedCommands` when a higher level (managed or `--settings`) sets them: it prints "Sandbox settings can't be changed here." So a session can switch sandbox mode without restart, but only for keys not pinned above local.

**Live reload.** Claude Code watches settings files and applies most edits to the running session without restart, including `permissions`, `hooks`, `apiKeyHelper` (settings page, "When edits take effect"). Managed settings from MDM or console reach a running session on a schedule. Removing `blockReadsOutsideWorkingDirectories` mid-session needs restart to lift.

**Project settings and worktrees.** `.claude/settings.local.json` is auto-added to global git excludes on first write. Its allow rules apply without the trust step; committed project `allow` rules wait for trust. `deny` and `ask` apply immediately (settings page, "A committed key doesn't reach teammates").

**Plugins shipping settings.** UNCONFIRMED as a general statement, but the plugin manifest reference (https://code.claude.com/docs/en/plugins/manifest-reference.md) lists top-level keys that include `name`, `version`, `userConfig`, `channels`, `skills`, `commands`, `agents`, `hooks`, `mcpServers`, `lspServers`, `outputStyles`, `workflows`, `experimental.themes`, `experimental.monitors`, `experimental.evals`, and `network`. No `settings`, `sandbox`, or `permissions` key appears. Plugin `hooks/hooks.json` and `.mcp.json`, `monitors`, and `bin/` cannot set sandbox or permission defaults. The `network` key "doesn't allow or block any host" (v2.1.328+; hint only). Plugin hooks, MCP servers, and monitors run outside the sandbox (components page).

**Headless `claude -p`** (headless page, CLI reference):
- Without `--bare`, `-p` "discovers and loads them as an interactive session would": settings files, hooks in project `.claude/settings.json`, MCP in `.mcp.json`, CLAUDE.md. "If you omit `--bare`, `claude -p` runs the hooks in a project's `.claude/settings.json` and connects the MCP servers in its `.mcp.json`, even in a folder you've never trusted."
- `--bare`: "skip hooks (those defined in settings and by installed plugins ...), LSP, plugin sync, attribution, auto-memory, background prefetches, keychain reads, and CLAUDE.md auto-discovery. Sets CLAUDE_CODE_SIMPLE=1." It still reads settings files and their permission rules. Hooks passed with `--settings` do not run in bare mode. Provide context with `--settings`, `--mcp-config`, `--agents`, `--plugin-dir`, `--add-dir`.
- Workspace trust dialog is skipped with `-p`; "Settings files that fail validation are silently ignored in this mode."
- Default mode: Manual when nothing sets one (v2.1.302+). In Manual `-p`, a call needing approval is denied unless a `PermissionRequest` hook or `--permission-prompt-tool` approves it.
- `--permission-prompts none` (v2.1.259+; CLI choices `host` default, `none`): anything that would prompt is denied; permission mode still decides everything else.
- Outer runner controls: `--settings` JSON, `--allowedTools`, `--disallowedTools`, `--tools`, `--permission-mode`, `--add-dir`, `--max-budget-usd`, `--restricted`, `--strict-mcp-config`, and the Agent SDK `managedSettings` host option (managed-settings page, "Control policy from an embedding host"; `parentSettingsBehavior` controls merging). The SDK `settingSources` option was not verified (UNCONFIRMED).
- Stopping a run with SIGTERM exits 143 and kills the Bash process tree.

## D. Stronger isolation Anthropic documents

Sources: https://code.claude.com/docs/en/sandbox-environments.md ; https://code.claude.com/docs/en/devcontainer.md ; https://code.claude.com/docs/en/claude-code-on-the-web.md ; https://code.claude.com/docs/en/cloud-environments.md ; https://github.com/anthropics/sandbox-runtime (README via fetch; page truncated at 100k of 184k chars)

**Comparison table** (sandbox-environments): built-in sandboxed Bash (Bash, PowerShell, Monitor commands only; no Docker; minimal setup on macOS); sandbox runtime (whole Claude Code process including file tools, MCP servers, hooks; no Docker; low setup); dev container (full environment; Docker); custom container (Docker/OCI); virtual machine (full OS; high effort); cloud sessions (Anthropic-managed VM by default).

**Sandbox runtime `srt` / `@anthropic-ai/sandbox-runtime`** (sandbox-environments; GitHub README):
- Status: "Beta Research Preview ... APIs and configuration formats may evolve." License Apache-2.0.
- Install: `npm install -g @anthropic-ai/sandbox-runtime`; run Claude Code inside with `srt claude`; also wraps standalone MCP servers or helper processes.
- Config file: `~/.srt-settings.json` by default, or `srt --settings <file>`. No file means built-in defaults: "no network access, no writes outside the default write paths, and unrestricted reads." Empty, unreadable, or invalid file refuses to start.
- Keys (README): `network.allowedDomains` (empty = no network), `network.deniedDomains` (takes precedence), `network.deniedDomainReasons`, `network.allowLocalBinding` (default false), `network.allowUnixSockets` (macOS list; Linux ignored), `network.allowAllUnixSockets`, `network.deniedResolvedAddresses`, `network.tlsTerminate` (experimental; `excludeDomains`, `extraCaCertPaths`, `maxTunnels` 256, `handshakeTimeoutMs` 10000), `network.strictAllowlist`, `filesystem.denyRead` (empty = full read), `filesystem.allowRead` (takes precedence over denyRead), `filesystem.allowWrite` (empty = no write), `filesystem.denyWrite` (takes precedence over allowWrite), `ignoreViolations`, `enableWeakerNestedSandbox` (false), `allowNestedUserNamespaces` (false), `enableWeakerNetworkIsolation` (false), `allowPty` (macOS, false), `allowAppleEvents` (false), `bwrapPath`, `socatPath`, `ripgrep` (`{ "command": "rg" }`), `git.safeDirectories`, `credentials` (`envVars`, `files` with `mode` deny or mask). Also `filesystem.allowGitConfig` is referenced in the docs page (not in README excerpt).
- Built-in deny list on launch: `.git/hooks`, `.git/config` (unless allowGitConfig), `.mcp.json`, `.claude/commands`, `.claude/agents`, shell startup files at the project root. On Linux the list is built once at launch and does not cover files created later.
- Required write grants for Claude Code: `~/.claude`, `~/.claude.json`, and the runtime temp dir (`/tmp` on Linux; `/private/tmp` on macOS unless `CLAUDE_CODE_TMPDIR`). Network: `api.anthropic.com` or the provider endpoint (keep api.anthropic.com for WebFetch preflight unless `skipWebFetchPreflight: true`), and `claude.ai` plus `platform.claude.com` for OAuth.
- Platforms: macOS uses `sandbox-exec` (no extra packages). Linux and WSL2 use bubblewrap, socat, ripgrep. Windows: Alpha, `srt-win.exe` runs the process as a dedicated `srt-sandbox` local user with a WFP egress fence (README).
- Docs warning: "Your write grants still include other paths Claude Code loads configuration from, so deny those with `denyWrite`. A sandboxed session that can write them can persist hooks, permission rules, or MCP servers that run unsandboxed the next time you launch Claude Code."

**Dev containers** (devcontainer page):
- Install via `ghcr.io/anthropics/devcontainer-features/claude-code:1.0` feature; auto-updates unless `DISABLE_AUTOUPDATER=1`.
- Reference container includes `init-firewall.sh` default-deny allowlist; needs `NET_ADMIN` and `NET_RAW` via `runArgs`; "not required for Claude Code itself."
- Managed policy: copy `managed-settings.json` into `/etc/claude-code/` in the Dockerfile (a repo file, so bypassable by anyone with write access; prefer server-managed or MDM).
- Permissions: "Because the container runs Claude Code as a non-root user and confines command execution to the container, you can pass `--dangerously-skip-permissions`." CLI rejects the flag as root. `permissions.disableBypassPermissionsMode: "disable"` blocks it.
- Warning: "When executed with `--dangerously-skip-permissions`, dev containers do not prevent a malicious project from exfiltrating anything accessible inside the container, including the Claude Code credentials stored in `~/.claude`."

**Cloud sessions** (claude-code-on-the-web; cloud-environments):
- Default: "isolated, Anthropic-managed virtual machine"; network proxy enforces an allowlist; a separate proxy holds the GitHub token outside the sandbox.
- Network access per environment: **None**, **Limited** (default allowlist of package registries, GitHub, cloud SDKs while "Allow package managers" is checked; plus listed domains; a new environment starts Limited with Allow package managers checked), **Full** (any domain). Bare `*` in custom list = Full. Shared-environment and server-managed settings cannot add domains to the environment allowlist.
- Permission modes offered: Accept edits, Plan, Auto (bypass not available; dontAsk and bypass in settings ignored).
- Local settings: "User and project local settings (`~/.claude/settings.json` and `.claude/settings.local.json`) ... aren't read in the cloud environment." Shared `.claude/settings.json` is read in a single-repo session but its permission rules, hooks and env are not applied in project threads or multi-repo Anthropic-hosted sessions (only enabledPlugins and extraKnownMarketplaces). Device `managed-settings.json` or MDM does not reach cloud; server-managed settings do.
- Self-hosted environments: isolation and egress are the deployer's responsibility.

**Other isolation.** Virtual machine: Docker Sandboxes (Docker's microVM product, not Docker Desktop) is named as an option. Running as another OS user: no Anthropic doc found describing that pattern (UNCONFIRMED); the only statements are "On Linux and macOS, Claude Code refuses to start with this flag when running as root, so run the container, VM, or sandbox runtime as a non-root user." and the devcontainer non-root remoteUser requirement.

**Security statement, sandbox-environments**: "Sandbox isolation reduces the impact of a breach, but it does not eliminate risk. Any approach that allows network egress can still leak data the agent can read, and any approach that mounts your project directory writable can still modify that code."

## E. How other coding agents expose tiers (design precedents)

Dates are the page's own markers where given. Several vendor docs redirected to other hosts; those redirects were not followed.

**OpenAI Codex CLI.** Source: https://learn.chatgpt.com/docs/agent-approvals-security (the developers.openai.com/codex URLs now 308-redirect here; no date shown).
- Sandbox modes: `read-only`; `workspace-write` (default for the "Auto" preset); `danger-full-access` ("No sandbox; no approvals (not recommended)").
- Approval policies: `on-request` (used by Auto preset); `never`; `granular` (sub-keys `sandbox_approval`, `rules`, `mcp_elicitations`, `request_permissions`, `skill_approval`); `untrusted` "retired" (use `trust_level = "untrusted"` under a `[projects]` entry). `approvals_reviewer`: `user` (default) or `auto_review`.
- Presets as combinations: Auto = `--sandbox workspace-write --ask-for-approval on-request`; Safe browsing = `read-only` + `on-request`; CI = `read-only` + `never`; full access = `--dangerously-bypass-approvals-and-sandbox` (alias `--yolo`).
- Launch default: version-controlled folders get Auto; non-version-controlled get read-only; may start read-only until the directory is trusted.
- Platform: macOS Seatbelt via `sandbox-exec`; Linux `bwrap` plus `seccomp` (moved in 0.115; WSL1 unsupported from 0.115); Windows MXC with elevated and unelevated legacy fallbacks.
- workspace-write network: off by default; `[sandbox_workspace_write] network_access = true`. Protected even inside writable roots: `<root>/.git`, `.codex`, `.agents`, `.aws` (recursive).
- Profiles (https://learn.chatgpt.com/docs/config-file/config-advanced): "Profiles let you save named configuration layers and switch between them from the CLI." From Codex 0.134.0, a profile is a separate file `~/.codex/<name>.config.toml` loaded with `--profile <name>`, overlaid on `~/.codex/config.toml`, below project and CLI config. `[profiles.<name>]` tables and top-level `profile = "..."` no longer supported from 0.134.0. Project `.codex/config.toml` cannot select profiles. Example keys: `model`, `model_reasoning_effort`, `approval_policy`, `model_catalog_json`. Full list of profile-eligible keys not confirmed (UNCONFIRMED for `sandbox_mode` inside a profile).

**Gemini CLI.** Source: https://geminicli.com/docs/cli/sandbox/ (page says last updated Dec 8, 2026; a banner says "Gemini CLI was replaced by Antigravity CLI on June 18th, 2026" — not verified).
- macOS Seatbelt profiles, selected by env `SEATBELT_PROFILE`; default `permissive-open`. The six listed: `permissive-open`, `permissive-proxied`, `restrictive-open`, `restrictive-proxied`, `strict-open`, `strict-proxied`. The brief's name `restrictive-closed` is NOT on the page; the nearest is `strict-open` / `strict-proxied` (design precedent names differ from the brief).
- Enablement precedence: `-s` / `--sandbox` flag > `GEMINI_SANDBOX` env (`true`, `docker`, `podman`, `sandbox-exec`, `runsc`, `lxc`) > settings `tools.sandbox` (`"sandbox": true` or `"docker"`).
- Container: docker or podman, image `ghcr.io/google/gemini-cli:latest` by default (override via `GEMINI_SANDBOX_IMAGE` or settings); CWD mounted at the same absolute path.
- Other platforms: Windows native sandbox uses `icacls` "Low Mandatory Level" and changes persist after the session; gVisor `runsc` Linux-only and explicit; LXC/LXD experimental.
- Whether settings can select a Seatbelt profile: not stated (only the env var).

**Cursor.** Official docs https://cursor.com/docs/agent/terminal and /docs/reference/sandbox redirected to a third-party host (docs.grok.com); not followed. Facts from search snippets only (https://cursor.com/docs/agent/security/run-modes and forum posts surfaced by search, not fetched):
- Terminal allowlist: listed commands "skip sandbox restrictions and run immediately"; other commands require approval; network restricted by default; per-user `~/.cursor/sandbox.json` and per-repo `<workspace>/.cursor/sandbox.json`; allowlists for terminal commands and MCP tools live in settings UI or `~/.cursor/permissions.json`; Cursor's security page says the allowlist "is not a security guarantee."
- Conflicting reports: a staff reply says the terminal allowlist page was removed and dynamic approval replaced it; another says allowlist still exists for "Auto-run in Sandbox"; a bug report says the allowlist is ignored in Auto-Run in Sandbox. Treat Cursor's current behavior as UNCONFIRMED.

**OpenCode.** Source: https://opencode.ai/docs/permissions/ (V2 schema; no date shown).
- Permission keys: `read`, `edit`, `glob`, `grep`, `shell` (renamed from `bash` in V2), `subagent` (from `task`), `skill`, `question`, `webfetch`, `websearch`, `generate_image`, `external_directory`, `execute`, MCP `<server>_<tool>`.
- Effects: `allow`, `deny`, `ask`. Last matching rule wins (global then agent). For multi-resource operations any `deny` denies, else any `ask` asks, else allow. No match = `ask`.
- Base defaults: all actions `*` allowed; `*.env` and `*.env.*` reads ask; `*.env.example` allowed; no default `external_directory` rule (outside-project access proceeds unless ruled).
- Shipped agent policies: `build`, `plan` (edits denied except `~/.opencode/plan`), `general`, `explore` (only shell, reads, globs, grep, web, external dirs; asks for .env).
- No sandbox: "`shell` runs with the host user's filesystem, process, and network authority." Closest concept: `policies` that hard-deny after rules; global and console-managed policies override project config.

**GitHub Copilot CLI.** Source: https://docs.github.com/en/copilot/how-tos/use-copilot-agents/use-copilot-cli (no version or date markers).
- Broad: `--allow-all` or `--yolo` (also `/permissions allow-all`, `/yolo`); "can allow destructive commands to run without individual approval." Deny rules and enterprise restrictions still apply.
- Assisted: `/permissions assisted` (a model reviews eligible requests).
- Trust prompt on first launch of a folder: session-only or persistent; accessing files outside asks for that directory; `/add-dir`, `/cwd`, `/cd`.
- `/sandbox enable` restricts "the commands and tools that Copilot CLI runs" for filesystem, network, system; "does not sandbox the CLI process itself." `copilot --cloud` runs the whole session in a cloud sandbox.
- The page does not name `--allow-tool` / `--deny-tool` (UNCONFIRMED; the brief's flag names not verified).

**Amp, Cline, Aider**: not fetched (UNCONFIRMED).

## F. Published guidance for choosing strictness

- **Anthropic, sandboxing engineering post** (https://www.anthropic.com/engineering/claude-code-sandboxing; "Oct 20, 2025"). Claims: "sandboxing safely reduces permission prompts by 84%" (internal usage). "effective sandboxing requires _both_ filesystem and network isolation." Without network isolation a compromised agent could exfiltrate SSH keys; without filesystem isolation it could escape and gain network access. Overclaim to note: "Sandboxing ensures that even a successful prompt injection is fully isolated" and the post lists no limitations. The current docs (sandboxing page, Limitations) say the sandbox "is not a complete isolation boundary."
- **Classifier not an isolation boundary**: permission-modes page ("Auto mode reduces permission prompts but does not guarantee safety"; isolation "None; a sandbox or container adds defense in depth"); devcontainer page; sandbox-environments page ("The classifier is a per-action control, not an isolation boundary, so an isolation boundary still adds defense in depth for unattended runs").
- **Simon Willison, "lethal trifecta"** (https://simonwillison.net/2025/Jun/16/the-lethal-trifecta/; dated 16 June 2025). Three capabilities: "Access to your private data"; "Exposure to untrusted content"; "The ability to externally communicate" in a way that could steal data. Advice: "avoid that lethal trifecta combination entirely."
- **Meta, Agents Rule of Two** (https://ai.meta.com/blog/practical-ai-agent-security/; dated October 31, 2025). "until robustness research allows us to reliably detect and refuse prompt injection, agents must satisfy no more than two" of: [A] "An agent can process untrustworthy inputs"; [B] "An agent can have access to sensitive systems or private data"; [C] "An agent can change state or communicate externally", "within a session". An agent with all three "should not be permitted to operate autonomously and at a minimum requires supervision"; a fresh context window per session avoids the all-three case; human-in-the-loop satisfies the requirement.
- **2026 incidents**:
  - Pillar Security (TheNextWeb article, dated July 21, 2026, https://thenextweb.com/news/ai-coding-agents-sandbox-escapes-pillar): sandboxes of Cursor, OpenAI Codex, Gemini CLI and Antigravity crossed "without breaking them": the agent writes a file that a trusted component outside the sandbox later runs. "If an agent gets to write the future inputs of systems, it was never sandboxed in the first place." Cursor: workspace hook config that ran unsandboxed commands, CVE-2026-48124, fixed in 3.0.0. OpenAI: a "safe" Git command was not safe; bounty paid. Google: Antigravity findings downgraded as hard to exploit and not patched.
  - Cursor CVE-2026-22708 (disclosed Jan 14, 2026 per search summary, not verified here): approved harmless-looking command ran arbitrary code after an earlier injected change altered it.
  - Cymulate (April 2026, per search summary; details UNCONFIRMED): "Configuration-Based Sandbox Escape" across Claude Code, Gemini CLI and Codex CLI: a file written inside the sandbox runs on the host at next launch.
  - Cloud Security Alliance research note, July 22, 2026 (https://labs.cloudsecurityalliance.org/research/csa-research-note-ai-coding-agent-sandbox-escapes-20260722-c/): not fetched; cited only by search result title.
  - Docker "Horror Stories" blog series (vendor with commercial interest in sandboxing; counts "at least ten documented incidents across six major AI coding tools as of February 2026" per search summary).
- **Which restriction mattered (from the docs themselves)**: the Claude Code sandboxing page's warning "When you widen the defaults, check that an `allowWrite` path, a broad `allowedDomains` entry, or an `excludedCommands` exception does not undo a restriction on the other side." Also the sandboxing page's list of dangerous write targets: "directories containing executables in `$PATH`, system configuration directories, or user shell configuration files such as `.bashrc` or `.zshrc`." The srt README/docs deny `.git/hooks`, `.mcp.json`, `.claude/commands`, `.claude/agents` and shell startup files by default for the same reason.

## Points the later design must respect (cross-cutting, from docs)

- Sandbox is opt-in (`sandbox.enabled` default false) and Bash-only; Read/Edit/WebFetch/hooks/MCP are governed by permission rules, not the sandbox.
- Allow rules do not carve exceptions out of deny rules; deny from any scope wins.
- Auto mode is not a boundary; `autoMode` settings are read only from user, managed, or `--settings` (not repo files).
- Repo files cannot loosen the sandbox while it is admin-required (managed `allowUnsandboxedCommands: false` or `allowManagedDomainsOnly: true`).
- Profiles built only from settings can be pinned by managed settings; `--settings` is the per-invocation layer and sits below managed.
- No Anthropic-documented "profile" object exists; the closest documented per-use-case tools are `--settings` JSON, `--permission-mode`, `--tools`, `--restricted`, `--permission-prompts`, `denyInsteadOfPrompting`, and `CLAUDE_CONFIG_DIR`.


## Unconfirmed

- Default values of sandbox.autoAllowBashIfSandboxed, sandbox.allowUnsandboxedCommands (implied true), and sandbox.failIfUnavailable (implied false): not stated on any page retrieved; the settings-reference page was truncated before most sandbox keys.
- Plugin bin/ commands under the Bash sandbox: implied by the components page (PATH of the Bash tool's shell) but not stated explicitly.
- Whether plugins can ship any settings file or sandbox/permission defaults: the manifest reference lists no such key; no page states it negatively in those words.
- Whether managed settings can be excluded with --setting-sources (the flag lists user, project, local only).
- Exact managed-settings.d merge rule for scalar (non-list, non-nested) keys: the retrieved text was truncated.
- SDK settingSources option (Agent SDK) not verified.
- Whether CLAUDE_CONFIG_DIR relocates only settings, sessions and plugins, or additional files beyond those named in the docs.
- Run-as-separate-OS-user pattern: no Anthropic doc found; only the non-root requirement for bypass mode is documented.
- The permission-modes page says auto is the built-in starting mode for interactive sessions from v2.1.283; not verified on this machine (no settings were read or changed).
- Cursor: official docs redirected to docs.grok.com, which this fact sheet did not follow; Cursor facts come from search snippets and forum posts that conflict.
- Gemini CLI banner stating Gemini CLI was replaced by Antigravity CLI on June 18, 2026: not verified.
- Codex sandbox_mode as a profile key: not confirmed (profile page example lists model, model_reasoning_effort, approval_policy, model_catalog_json).
- Copilot CLI --allow-tool / --deny-tool / --add-dir flags: not named on the docs page fetched.
- OpenCode version/date: no date on the page; V2 schema only.
- Amp, Cline, Aider: not researched.
- Cymulate April 2026 research details and CVE-2026-22708 date: from search summaries only.
- Cloud Security Alliance note (July 22, 2026): cited by title only; not fetched.
- Pillar/Cursor CVE-2026-48124 and fix version 3.0.0: from TheNextWeb article, not checked against a Cursor advisory.
- Full sandbox.credentials schema and sandbox.filesystem.disabled interplay with managed settings: partly truncated.
- Whether the docs-stated `manual` permission-mode alias (v2.1.200+) is accepted by the CLI: the CLI help lists manual as a choice, so accepted per help; `default` is missing from the help choices list (documented as accepted).

## Surprises

- The Bash sandbox is off by default (sandbox.enabled false). Turning it on does not by itself remove prompts; auto-allow requires sandbox.autoAllowBashIfSandboxed (default not confirmed), otherwise regular permissions mode still prompts for every Bash command.
- The sandbox does not govern Read, Edit, Write, WebFetch or WebSearch: a denyRead entry does not stop the Read tool and allowedDomains does not limit WebFetch. Hooks, local MCP servers, plugin monitors, LSP servers, statusLine and apiKeyHelper run with full access.
- excludedCommands matches the literal call text, requires every subcommand to match, and is defeated by a script or make target that calls the tool; a call with cd, git -C, a redirect or $(...) stays sandboxed. An excluded command gets no proxy and no filesystem restriction.
- Allow rules never carve exceptions from deny rules, and a deny in any scope (including user) blocks a project allow. A PreToolUse hook returning allow does not override deny or ask.
- Bash rules match command text, not the program: Bash(curl *) does not match /usr/bin/curl or sh -c 'curl ...'. The docs say a deny or ask rule is not a security boundary around the program.
- An allow rule such as Bash(curl *) also approves the unsandboxed retry; only an ask rule for Bash(dangerouslyDisableSandbox:true) forces a prompt.
- The auto-mode classifier is explicitly not an isolation boundary, and autoMode settings in project or local settings files are ignored by the classifier. Repo-level allow rules cannot loosen it.
- Auto mode is documented as the built-in starting permission mode for interactive terminal and VS Code sessions from v2.1.283, and claude -p starts in Manual from v2.1.302 when nothing sets a mode.
- Docs and CLI disagree on --permission-mode: the CLI reference says default is accepted (manual as alias), but claude --help lists acceptEdits, auto, bypassPermissions, manual, dontAsk, plan and omits default.
- --restricted is described in more detail in claude --help (it ignores user, project and local settings files) than in the CLI reference page retrieved.
- Within a repo, a project true does not override a user false for enabled/failIfUnavailable since v2.1.285 (before that it did).
- The admin-required sandbox ignores repo-level excludedCommands, allowWrite, allowedDomains, WebFetch host rules and allowLocalBinding, so a repo cannot take its own commands out of the sandbox once an admin locks it.
- claude -p without --bare runs project hooks from .claude/settings.json and connects .mcp.json servers even in an untrusted folder, with no trust dialog.
- Plugins cannot ship sandbox, permission or settings defaults through the manifest; their hooks, MCP servers and monitors run outside the sandbox.
- Cloud sessions ignore local ~/.claude/settings.json and .claude/settings.local.json, ignore defaultMode dontAsk and bypassPermissions from settings files, and do not offer bypass permissions.
- Gemini CLI's documented Seatbelt profiles are permissive-open (default), permissive-proxied, restrictive-open, restrictive-proxied, strict-open, strict-proxied. The name restrictive-closed used in the brief does not appear, and the profile is chosen by the SEATBELT_PROFILE env var, not a settings key.
- Codex CLI moved named profiles in 0.134.0 from [profiles.<name>] tables in config.toml to separate ~/.codex/<name>.config.toml files selected with --profile; project .codex/config.toml cannot select profiles.
- Codex's untrusted approval policy is retired; the stricter behavior is set by trust_level under [projects].
- Cursor's official docs redirect to a third-party domain (docs.grok.com), and its terminal allowlist is reported both as removed and as still present depending on source; treat current Cursor behavior as unverified.
- Pillar Security (July 21, 2026) reports sandbox escapes in Cursor, Codex, Gemini CLI and Antigravity without breaking the sandbox: the agent writes a file that a trusted host component later runs. Google did not patch the Antigravity reports.
- The Anthropic sandboxing post (Oct 20, 2025) says sandboxing 'ensures that even a successful prompt injection is fully isolated' and lists no limitations, while the current docs say the sandbox is not a complete isolation boundary; use the docs wording.
- The sandbox runtime (srt) default with no settings file is no network, no writes outside built-in runtime paths, and unrestricted reads: a clean start is not evidence that the intended settings loaded.
