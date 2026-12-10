# pstack調査：上流の全容、Claude Code向けの入手先、ハーネスとの衝突、試行計画（2026-12-11）

対象はpstack（Lauren Tan、ハンドル名poteto）のスキル集である。
ハーネスのリポジトリは読むだけにした。pstackとその移植版はインストールしておらず、スクリプトも実行していない。
各節では「事実」と「見解」を分ける。事実にはファイルの場所、URL、取得日を付ける。確かめていない点は「未確認」と書く。

## 0. 結論

- 推奨：試行には、上流の `cursor/plugins` が配るClaude Code版 `pstack@cursor-plugins` を使う。第三者の移植版は使わない。
- 事実：Claude Codeは上流を直接入れられる。上流のREADMEは `/plugin marketplace add cursor/plugins` と `/plugin install pstack@cursor-plugins` を案内している。
- 事実：このClaude Code版は、作者自身のPR [cursor/plugins#637](https://github.com/cursor/plugins/pull/637)（2026-10-16にマージ）が加えた生成物である。CIが上流との差を毎回検査する。
- 事実：60スキルのうち59が `disable-model-invocation: true` である。常時ロードされるのは `setup-pstack` の説明と2つのagentの説明で、合計約0.9KBである。
- 事実：上流のClaude Code版はhook、コマンド、設定の書き換えを持たない。名前は `/pstack:<name>` で名前空間に入るので、ハーネスのスキル名と衝突しない。
- 事実：marketplaceの `ref` に40桁のコミットSHAを書けば、版を固定できる。Claude Code 2.1.324以降が必要で、導入済みは2.1.332である。
- 見解：スキル名の衝突は無い。主な衝突は作法の4点にある。PRとcommitの書式と言語、TDDの扱い、利用者に尋ねる場面、無人でのmergeである。
- 見解：機械的な衝突もある。`setup-pstack`、`reflect`、`automate-me` は `~/.claude/` 以下に書く。write-guardとsandboxがその書き込みを拒否する。
- 見解：方針の衝突は1つある。`deps.json` はmarketplaceのpluginのピンを表す形を持たない。
- 見解：合意済みの方向と根本で矛盾する点は見つからなかった。緊張関係は3つある（4.7節）。
- 推奨する試行は2段である。段階1は `claude plugin eval` による隔離した比較、段階2は製品リポジトリ1つでの2週間の対の比較である。
- 見解：pstackが強い部品は、bug-fixのplaybookと原則群、`interrogate`、TLA+の `statechart` である。自己改善の手順（`correct`、`no-prose`、evalのplaybook）も強い。
- 見解：ハーネスにしか無い部品は、日本語の文章規則とtextlint、verify gateなどの計算的センサー、ピンの方針、`/ok` の承諾、GitLabとブランチモデルへの対応である。

## 1. 調べ方と出典の扱い

- 上流：`cursor/plugins` を読み取り専用でcloneした。置き場は `scratchpad/vendor/cursor-plugins-full/`、HEADは `d618077`（2026-12-10T11:31Z）である。GitHub APIでこのHEADが `main` の最新だと確かめた（2026-12-11）。
- 移植版：`backnotprop/pstack`、`michael-denyer/pstack-claude`、`mdsmithaustin/pstack` をcloneして読んだ。置き場は `scratchpad/vendor/pstack-*` である。他の5つは、GitHub APIのメタデータと最上位の一覧だけを見た（2026-12-11）。
- Claude Codeの事実：公式文書とCLIのhelpに限った。`skills`、`plugins/marketplace-reference`、`plugins/loading` は自分で取得した（2026-12-11、一次）。
- その他の公式文書は、同じセッションの別エージェントが2026-12-11に取得した写し `scratchpad/vendor/claude-docs/` を読んだ。自分で取得した3ページは、この報告が引用した箇所について写しと一致した。
- CLI：`claude --version` は `2.1.332`。`claude plugin --help`、`install --help`、`marketplace add --help`、`eval --help`、`details --help` を読んだ。
- ハーネス：`AGENTS.md`、ADR、スキル、hook、テンプレート、インストーラ、テストを読んだ。ファイルの一覧は付録Bにある。
- 先行の調査：`scratchpad/current-assessment.md` と `scratchpad/trend-research.md` を前提にした。
- 数値：バイト数と件数は、clone上で `wc` と `awk` を使って自分で数えた。トークン数は測っていない。

## 2. 上流の正体と全容

### 2.1 置き場、版、ライセンス

| 項目 | 事実 |
|---|---|
| 正本 | `github.com/cursor/plugins` の `pstack/`。Cursorはここを直接使う |
| Claude Code版 | 同じリポジトリの `harness/pstack/claude-code/`。`pstack/` から生成する |
| Claude向けmarketplace | `.claude-plugin/marketplace.json`。項目は `origin-apps` と `pstack`（source `./harness/pstack/claude-code`）の2つ |
| 版 | `plugin.json` の `version` は `0.15.51` |
| pstackの最後の変更 | `aa9d1dfec8a1e0a24e6cd71fb4f85d8ce66e75cb`（2026-12-04、`/no-prose` の追加） |
| リポジトリのHEAD | `d618077ddf2fa8e8f35e0616b18c8692677a4efb`（2026-12-10） |
| Claude Code版の木のハッシュ | `345e9e6a7408d5ef3c5467b141ca678be1854231`。上の2つのコミットで同じ値 |
| ライセンス | `pstack/LICENSE` はMIT（Copyright (c) 2026 Lauren Tan）。リポジトリ全体のライセンスはGitHub API上で未設定 |
| 規模 | Claude Code版は629ファイル、約7.7MB。うち `statechart` が4.5MB（試験用の443ファイルを含む）、ガイドの画像が2.2MB |
| 直近の変更の頻度 | 2026-11-15から12-04までにpstackへのコミットが10件。版は0.15.36から0.15.51へ進んだ |

出典（2026-12-11）は次のとおり。

- clone `scratchpad/vendor/cursor-plugins-full/`
- `gh api repos/cursor/plugins/commits?path=pstack`
- `gh api repos/cursor/plugins/contents/harness/pstack?ref=<sha>`

### 2.2 Claude Code版の作り方

- 事実：`scripts/generate-pstack-harness-trees.mjs`（188行）が生成する。CIの `.github/workflows/validate-plugins.yml` は `--check` を付けて実行し、生成物が古いと失敗する。
- 事実：生成は2つの変更だけを加える。Cursorの名前を使う23個の `SKILL.md` に、アダプタを読む指示の1行を足す。生成物に含めないファイルへの相対リンクを、GitHubの `main` へのURLに書き換える。
- 事実：アダプタ `docs/harness/claude-code.md`（6,020バイト）が、Cursorの名前をClaude Codeの名前に対応させる。対応の例は次のとおり。
  - `Task` は `Agent` に対応する。
  - `AskQuestion` は `AskUserQuestion` に対応する。
  - `readonly: true` は `subagent_type: "Explore"` に対応する。
  - `environment: "cloud"` は `isolation: "worktree"` に対応する。
- 事実：モデル名の対応も同じ表にある。`claude-opus-5-5-xhigh` は `model: "opus"` と `effort: "xhigh"` になる。`gemini-*` は `model` を省き、セッションのモデルで動かす。
- 事実：Cursorにしか無い機能（Automations、Bugbot、cloud agent）の手順は、`Skipped in Claude Code: <step>.` の1行を書いて飛ばす。
- 事実：他のpstackスキルは `Skill` ツールでは呼べない。アダプタは、`<pstack>/skills/<name>/SKILL.md` を `Read` で読むよう指示する。
- 事実：PR #637の検証は、Claude Code 2.1.301でのinstallとスキルの読み込みである。モデルの呼び出しはLiteLLMを経由したOpenAIのgpt-5.5だった。以前のheadではClaude Sonnet 5.5で読み込みを確かめたと書いている。どちらも作者の自己申告である。
- 見解：ハーネスのテスト `bin/tests/skill-invocation.bats` は、利用者だけが起動するスキルを `Skill` ツールで呼ぶことを禁じている。pstackの `Read` で読む方式は、この規則と両立する。

### 2.3 ワークフローのスキル（36個）

起動の列の「利用者」は `disable-model-invocation: true` を指す。モデルは自分では起動できず、説明文も文脈に入らない（公式文書 `skills` の表、2026-12-11取得）。
Claude Codeでは `/pstack:<name>` と打って起動する。

| スキル | 起動 | 要旨 | バイト |
|---|---|---|---|
| `poteto-mode` | 利用者 | 入口。依頼に合うplaybookを選び、他のスキルと原則を呼ぶ | 11,426 |
| `poteto-help` | 利用者 | 使い方と、課題に合うスキルの案内 | 16,148 |
| `setup-pstack` | モデルも可 | 役割ごとのモデルと推論量を決め、規則ファイルを書く | 8,939 |
| `architect` | 利用者 | 型、シグネチャ、モジュールの形をコードより先に決める | 910 |
| `arena` | 利用者 | N個の並列候補を作り、土台を選んで他の候補の良い部分を移植する | 4,789 |
| `swarm` | 利用者 | N個の並列ワーカーの結果を1つの報告にまとめる | 2,906 |
| `interrogate` | 利用者 | 異なるモデルの敵対役が差分を崩しにかかり、実行で示せた指摘だけを残す | 2,502 |
| `blast-radius` | 利用者 | 小さな変更の影響範囲を探し、安全の根拠を実行で示す | 3,819 |
| `how` | 利用者 | サブシステムの仕組みと配置の説明 | 1,395 |
| `why` | 利用者 | コミットとPRの記録から、作りの理由を引用付きで答える | 551 |
| `teach` | 利用者 | `how` と `why` を使い、変更やサブシステムを理解させる説明 | 5,558 |
| `recall` | 利用者 | 自分の会話履歴と共有の記録から、作業の現状を再構成する | 5,364 |
| `ketchup` | 利用者 | 前回の発言以降の変化と、利用者の判断待ちの一覧 | 6,426 |
| `ketchup-video` | 利用者 | `ketchup` の内容を字幕付きの短い動画にする | 3,887 |
| `bro` | 利用者 | 直前の発言を平易な言葉で言い直す | 267 |
| `in-your-own-words` | 利用者 | 利用者の目的と問題を言い直す | 315 |
| `sharpen` | 利用者 | 依頼文を深くして書き直す | 816 |
| `reframe` | 利用者 | 作るものの専門用語を示し、説明を書き直す | 1,330 |
| `figure-it-out` | 利用者 | 合うplaybookが無い大きな作業向けに、監査できる手順を設計する | 4,272 |
| `show-me-your-work` | 利用者 | 長い作業の判断を、1行1判断のTSVに記録する | 6,710 |
| `benchmark-checklist` | 利用者 | 測った性能値を、律速、誤差、再現性の観点で報告前に検める | 4,967 |
| `tdd` | 利用者 | 安いテスト経路があるバグ修正で、失敗するテストを先に書く。依頼が無ければ省く | 3,143 |
| `typescript-best-practices` | 利用者（`paths` は `**/*.ts` と `**/*.tsx`） | TypeScriptの型の規律 | 2,765 |
| `unslop` | 利用者 | 英文からAIらしい癖を除く | 2,380 |
| `technical-writing` | 利用者 | Diátaxis、Google開発者スタイル、STE、Global Englishによる文書規則 | 4,625 |
| `no-comments` | 利用者 | agent `comment-sicko` にコメントを調べさせ、受け入れた指摘を直す | 2,856 |
| `no-prose` | 利用者 | エージェント向けの文章を検査とコードへ置き換え、残りを盲検のアブレーションで削る | 4,520 |
| `correct` | 利用者 | 繰り返す誤りを構造、型、lint、テストで起こせなくし、規則と強制手段の表を保つ | 2,478 |
| `reflect` | 利用者 | 会話から長く使える学びを抜き出し、既存スキルの編集として提案する | 1,584 |
| `automate-me` | 利用者 | 過去のトランスクリプトから利用者専用の `<handle>-mode` スキルを作る | 7,458 |
| `create-verification-skill` | 利用者 | アプリを利用者と同じ操作で動かすproject skill `verify-<app>` を作る | 6,721 |
| `maintain-verification-skill` | 利用者 | 上のスキルの機能一覧を実物と照合し、修正を1つのPRにまとめる | 5,110 |
| `create-formal-verification-skill` | 利用者 | 最も危険な性質を形式検証し、再検査用のproject skillを作る | 5,814 |
| `maintain-formal-verification-skill` | 利用者 | コードの変更に合わせて形式検証のモデルと性質を直す | 7,200 |
| `statechart` | 利用者 | TLA+のモデルをTLCで、Lean 4の証明をLeanで検査し、Mermaidで描く | 13,297 |
| `make-bot-ui` | 利用者 | Grok Botをwebhookで起こすページを作る | 4,837 |

- 事実：`SKILL.md` は60個で、合計189,969バイト、2,139行である。原則を除く36個は168,085バイトである。
- 事実：`references/` の文書は合計43,472バイト、ガイド `docs/guide/` は82,817バイトである。どちらも必要なときに読む。

### 2.4 原則（24個）

- 事実：原則は1つずつ独立したスキル `principle-<title>` である。24個すべてが `disable-model-invocation: true` である。
- 事実：合計21,884バイト、339行である。1個は395から1,408バイトである。
- 事実：`poteto-mode` の本文が全原則の索引を持つ。原則を使う場面では、その原則の `SKILL.md` を読む規則である。回答では、決定を変えた原則を名指しする規則もある。
- 見解：常時ロードには入らない。`poteto-mode` を起動したセッションで、必要な分だけ読まれる。

| 群 | 原則 | バイト計 |
|---|---|---|
| core（10） | laziness-protocol、foundational-thinking、redesign-from-first-principles、attack-the-premise、subtract-before-you-add、minimize-reader-load、outcome-oriented-execution、experience-first、exhaust-the-design-space、build-the-lever | 8,772 |
| architecture（6） | model-the-domain、boundary-discipline、type-system-discipline、make-operations-idempotent、migrate-callers-then-delete-legacy-apis、separate-before-serializing-shared-state | 5,806 |
| verification（5） | prove-it-works、fix-root-causes、sequence-verifiable-units、test-behavior-not-implementation、explain-the-number | 5,319 |
| delegation（2） | guard-the-context-window、never-block-on-the-human | 1,429 |
| meta（1） | encode-lessons-in-structure | 558 |

### 2.5 playbook（22個）

- 事実：置き場は `skills/poteto-mode/playbooks/` で、合計50,899バイト、320行である。
- 事実：`poteto-mode` は依頼に合うplaybookを1つ選び、その手順をtodoリストに写してから進める。
- 事実：`opening-a-pr.md` は、自分以外のすべてのplaybookの最後に実行されると書いている。bug-fixとfeatureの手順の最後も「Opening a PRを実行する」である。

| playbook | 用途 | バイト |
|---|---|---|
| investigation | 読み取りだけの質問に答える | 920 |
| bug-fix | 再現、原因の特定、実行の証拠を伴う修正 | 2,347 |
| perf-issue | 測った遅さを基準値と比べて改善する | 1,539 |
| hillclimb | 1つの指標を仮説と測定の繰り返しで改善する | 4,466 |
| runtime-forensics | 動いている症状を計装から診断する | 1,287 |
| trace-forensics | 取得済みのプロファイルを診断する | 1,840 |
| feature | 名前を付けたデータ形から、新しい振る舞いを作る | 2,800 |
| refactoring | 振る舞いを変えない構造の変更 | 3,243 |
| prototype | 判断のための使い捨ての試作 | 2,161 |
| visual-parity | 2つの実装の画面を画素単位でそろえる | 1,197 |
| authoring-a-skill | `SKILL.md` を書く、直す | 831 |
| eval | スキルやプロンプトの変更の効果を盲検で測る | 4,185 |
| babysit | PRを、衝突、レビュー、CIの順に片付ける。mergeはしない | 1,798 |
| shipping | 検証済みのPRの列を下から順にmergeする | 4,428 |
| autonomous-run | 完了条件まで止まらずに進める | 1,977 |
| autopilot-full | PRごとに担当agentを置き、検証の後にmergeまで進める | 6,832 |
| autopilot-stack | autopilot-fullからmergeを除いたもの | 854 |
| session-pickup | 別のagentの作業を引き継ぐ | 1,755 |
| pause-safely | 作業を中断し、再開用のメモを `/tmp/<slug>-resume.md` に書く | 1,135 |
| multi-phase-plan | 複数の段階や重ねたPRにまたがる作業 | 1,539 |
| worktree-cleanup | merge済みのworktreeとiOSシミュレータを、確認の後に消す | 2,920 |
| opening-a-pr | worktreeで小さなcommitにまとめ、PRを開く | 845 |

### 2.6 subagent（2個）

| agent | 定義 | Claude Codeでの扱い |
|---|---|---|
| `poteto-agent` | `model: claude-opus-5-5-xhigh-fast`（Cursorのモデル名）、`is_background: true`。最初に `poteto-mode` の `SKILL.md` を全部読む | `pstack:poteto-agent`。アダプタは、起動のたびに `model` と `effort` を渡すよう指示する |
| `comment-sicko` | `model` なし。コメントを報告するだけ、と本文で指示する。`tools` の制限は無い | `pstack:comment-sicko`。読み取り専用はツールの制限ではなく指示である |

- 事実：既定のモデルは、コード、文章、判断がOpus 5.5のxhighである。検証と単純な編集はOpus 5.5のhighである。審査の席はFable 5.2のhigh、Opus 5.5のhigh、Gemini 4 Neonのxhighの3つである（`poteto-mode/SKILL.md` のSubagents節）。
- 事実：Fable 5.2を審査の席の外で使うのは、利用者が名指ししたときか、Opus 5.5が同じ依頼で2回失敗したときだけである。xhighより上は使わない。
- 事実：公式文書 `sub-agents` によると、Agentツールに渡す `model` は定義の `model` より優先する。定義の `model` に書けるのは別名（`sonnet`、`opus`、`haiku`、`fable`）、完全なモデルID、`inherit` である。
- 未確認：`model` を渡し忘れたとき、Cursorのモデル名がAPIに届いてどう失敗するか。
- 事実：独自のsubagentとgeneral-purposeは、`~/.claude/CLAUDE.md` と `AGENTS.md` を読む。ExploreとPlanは読まない（公式文書 `sub-agents` の「What loads at startup」）。
- 見解：`poteto-agent` には、利用者層の `CLAUDE.md` の日本語の規則とpstackの `worker.md` の英語のPR規則が同時に届く。`readonly: true` を写したExploreには、利用者の規則が届かない。

### 2.7 スクリプトと補助プログラム

| ファイル | 言語と実行環境 | 外部への取得 |
|---|---|---|
| `poteto-mode/scripts/watch-pr/` | TypeScript。起動スクリプトは `#!/usr/bin/env bun` で、Bunが要る | 初回に `bun install --frozen-lockfile` を実行する。`commander` 14.0.0と、開発用のTypeScript 7.0.2などを、npmのregistryからplugin内の `node_modules` に入れる。版とsha512は `bun.lock` が固定する |
| `poteto-mode/scripts/worktree-audit.sh` | bash。読み取りだけの監査。GNUとBSDの `stat` の両方に対応する | なし |
| `show-me-your-work/scripts/log.sh` | bash。TSVに1行を追記する | なし |
| `statechart/scripts/` | TypeScript（81ファイルの大半）とLean。Node 22.18から22.x、Node 23.6以上、Bun 1.1.5以上、Deno 2.0以上のどれか | 初回のTLA+実行で、miseがTLC 1.7.4（sha256固定）とJava `temurin-25` を入れる。Lean 4は `v4.34.1`（sha256固定）をmiseで入れる |

- 事実：pluginの最上位に `package.json` が無い。そのため、Claude Codeがinstall時に依存を入れる処理は走らない（公式文書 `plugins/loading`）。依存の取得は、上の表のとおり実行時に起きる。
- 事実：上流のCIは `node --test pstack/skills/*/scripts/test/*.test.ts` を実行する。

### 2.8 hook、automation、設定、書き込む場所

- 事実：Claude Code版はhook、コマンド、MCP server、output style、設定ファイルを持たない。中身は `skills/`、`agents/`、`docs/`、`README.md`、`LICENSE`、`plugin.json`、`.claude-plugin/plugin.json` である。
- 事実：automationの `benny` はCursor Automations専用で、Claude Code版には入っていない。Slackの報告を仕分けて、確認できたバグを直す。
- 事実：導入の直後に設定は変わらない。`/pstack:setup-pstack` を実行すると、`~/.claude/rules/pstack-models.md` を書く。公式文書 `memory` によると、`~/.claude/rules/` の規則はすべてのプロジェクトで毎回ロードされる。
- 事実：規則ファイルが無いときは、各スキルが既定のモデルを使う（上流のREADMEの「make it yours」）。

利用者のホームに書くもの（Claude Codeの名前に読み替えた後の場所）。

- `~/.claude/rules/pstack-models.md`：`setup-pstack`
- `~/.claude/skills/<skill>/` への写しの編集：`reflect`。plugin cacheの編集は禁じている
- `~/.claude/skills/<handle>-mode/`：`automate-me` で個人用を選んだとき
- plugin cache内の `node_modules` とBunのcache：`watch-pr`
- `~/.local/share/mise/` 以下のTLC、Java、Lean：`statechart`
- `/tmp/<slug>-resume.md`：`pause-safely`。`/tmp/arena-<slug>/candidate-<n>/`：`arena`

リポジトリに書くもの。

- `.claude/skills/verify-<app>/`（`features/` を含む）：`create-verification-skill`
- 形式検証のproject skillとモデルのファイル：`create-formal-verification-skill`
- `.claude/skills/<handle>-mode/`：`automate-me`。`.claude/skills/<skill>/`：`reflect`
- `decisions.tsv` または `.audit/<task-slug>.tsv`：`show-me-your-work`。既定ではcommitしない。`decision.tsv`：hillclimb
- `AGENTS.md` の規則と強制手段の表、新しいlintとテスト：`correct`。`AGENTS.md` の削減：`no-prose`
- worktree、branch、PR、merge：各playbook。mergeはshippingとautopilot-fullだけが行う

### 2.9 効果の主張と独立した測定

- 事実：上流のREADMEは「作者がCursorで毎日使うスキル」と述べる。効果を測った数値は載せていない。
- 事実：`mdsmithaustin/pstack` の `evals/port-value/results/2026-10-19.md` は、3つの腕を3つの課題で比べた。腕は素の状態、上流、移植版で、実行環境はCodexとgpt-6.1-solである。
- 事実：36の段階は、すべての腕で合格した。著者は「差は出ず、因果の主張はできない」と書いている。自己申告である。
- 事実：同じ測定で、移植版の入力トークンは約429万で、素の状態の約164万の約2.6倍だった。上流は素の状態の約0.94倍だった。この比較では `poteto-mode` を明示して起動していない。
- 見解：Claude Codeで `poteto-mode` を明示して使ったときの効果は、誰も測っていない。試行の目的は、この空白を自分の課題で埋めることになる。

## 3. Claude Code向けの入手先

### 3.1 比較

| 候補 | 形と入れ方 | 上流との差 | hook、agent、設定 | 同期と活動（2026-12-11） | ピン |
|---|---|---|---|---|---|
| 上流 `pstack@cursor-plugins` | Claude Codeのplugin。`/plugin marketplace add cursor/plugins` と `/plugin install pstack@cursor-plugins` | 生成物。上流との差は、案内の1行と一部のリンクの書き換えだけ | hookなし、agent 2、設定の書き込みなし | 作者が保守し、CIが差を検査する | marketplaceの `ref` に40桁SHA。木のハッシュで中身を照合できる |
| `backnotprop/pstack` | skills CLIで `npx skills add backnotprop/pstack` | 鏡像。READMEを含む27ファイルを書き換え、各ハーネスの対応表を `poteto-mode` の本文に入れた。Codex用の `agents/openai.yaml` を追加。agentは入らない | hookなし、agentなし、設定なし | 毎日の同期記録 `SYNC-LOG.md`。0.15.51に2026-12-03に同期。6,677スター | skills CLIの `#<sha>`。ハーネスの `deps.json` と同じ方式 |
| `michael-denyer/pstack-claude` | pluginの `pstack@pstack-claude`、またはnpmとHomebrewの `open-pstack` | `tools/forks.json` に方針のforkが55件。cursor-team-kitとthermosの一部を同梱。69スキルすべてをモデル起動可にした。版は独自の0.9.185 | SessionStart hookが983バイトの指示を毎回入れる。agentは4つ | 1日に複数回release。上流のピンは `b87eb865`（2026-12-07）。5,455スター | marketplaceの `ref` にSHAを書ける |
| `mdsmithaustin/pstack` | skills CLI | CLIに依存しない書き直し（`PORTING.md` は191KB）。`tdd` を `poteto-tdd` に改名し、独自スキルを7つ追加。`disable-model-invocation` を外した | `setup-pstack` が `~/.claude/settings.json` に `skillOverrides` を書き、`~/.claude/agents` にagentを登録する。python3が要る | 2026-12-08まで活発。9スター。evalの仕組みを持つ | skills CLIの `#<sha>` |
| その他5つ | `PickleBoxer/pstack`、`painhardcore/pstack`、`ahmedbenaw/pstack`、`brainfucknow/pstack-harness`、`KaterinaLupacheva/skills` | 下の3.2節 | 下の3.2節 | 停止またはarchive | 評価しない |

出典：各リポジトリのclone、`gh api repos/<owner>/<repo>`、`gh api repos/<owner>/<repo>/commits`（2026-12-11）。

### 3.2 各候補の評価

#### 上流（`cursor/plugins`）

- 事実：README（`harness/pstack/claude-code/README.md`）がClaude Codeでの導入手順を書いている。サードパーティのmarketplaceは自動更新が既定で無効で、入れた版に留まる。
- 事実：Claude Codeは名前に `pstack:` を付ける。`/poteto-mode` は `/pstack:poteto-mode` になる。
- 事実：名前の対応は実行時にアダプタで行う。モデルは `poteto-mode` を使うたびに6,020バイトのアダプタを読む。
- 事実：`poteto-mode` は、commitの前に `cursor-team-kit` の `/deslop` を使うよう指示する。UIとCLIの確認には、同じpluginの `control-ui` と `control-cli` を使うよう指示する。
- 事実：Claude向けのmarketplace（`.claude-plugin/marketplace.json`）に `cursor-team-kit` は無い。
- 見解：利点は、作者の意図どおりのpstackを測れることである。欠点は、名前の対応をモデルが正しく適用するかに依存することである。試行では、対応の誤りを数える。
- 見解：Claude Codeでは `/deslop` の段階が欠ける。画面とCLIの確認は、ネイティブの `/run` と `/verify` で代えられる。

#### `backnotprop/pstack`

- 事実：`upstream` ブランチに上流をそのまま置き、`main` に書き換えを重ねる。同期の手順は `MIRROR.md` にある。持ち込むのは不具合の修正だけで、指示の変更は上流に回す方針である。
- 事実：skills CLIはスキルだけを入れる。`poteto-agent` と `comment-sicko` は登録されない。`poteto-mode` は一般のsubagentに `SKILL.md` を読ませる代替を指示する。
- 事実：上流から外れた修正を2件持つ。`no-comments` の扱い（同リポジトリのissue #14）と、`watch-pr` がforkのPRを監視対象から外す修正（cursor/plugins#1194）である。
- 見解：`~/.claude/skills/` に接頭辞なしの名前で入る。ハーネスの `sync` が持つ場所と同じ階層で、将来の名前の衝突に弱い（4.1節）。上流を入れられない事情があるときの次善の候補である。

#### `michael-denyer/pstack-claude`

- 事実：READMEは「上流は実行時に名前を翻訳するのでトークンが増え、正しい適用もモデル任せになる」と書き、導入前に翻訳する方式を採る。
- 事実：SessionStart hookが、`<EXTREMELY_IMPORTANT>` で始まる指示を毎回入れる。中身は `plugins/pstack/hooks/session-start-context.md` にある。
- 事実：その指示は、複数ファイルの変更、設計の判断、原因不明のバグで `pstack:poteto-mode` を起動するよう求める。
- 事実：`create-verification-skill` は生成するproject skillの名前を `verify` にする。ネイティブの `/verify` を置き換える目的だと `tools/forks.json` が書いている。
- 見解：ADR-0001の「検討した代替案」は、superpowersを丸ごと採らなかった理由に、SessionStartで独自の流れを注入して計画が二重になることを挙げた。この移植版は同じ形をとる。
- 見解：55件の方針forkと全スキルの自動起動を含む。試行で測れるのは移植者の方針で、pstackそのものではなくなる。試行の候補から外す。

#### `mdsmithaustin/pstack`

- 事実：`setup-pstack` を実行するまで、66スキルの説明文（約18.6KB）がすべて常時ロードされる。実行後は `skillOverrides` の `name-only` で名前だけになる。
- 事実：設定、agent、モデルの規則を `~/.claude/` と `~/.agents/` に書く。
- 見解：ハーネスの設定のマージとsandboxの書き込み保護に最も多く当たる。上流からの距離も最も大きい。試行の候補から外す。ただし評価の仕組み（`evals/`）は、自分のevalを作るときの参考になる。

#### その他の移植版

- 事実：`PickleBoxer/pstack` は33スターで、最後のpushは2026-10-08である。TypeScriptのhookを持つ。
- 事実：`painhardcore/pstack` は30スターで、最後のpushは2026-11-13である。上流のピンは `ae5650fe`（2026-11-01）である。
- 事実：`ahmedbenaw/pstack` は124スターで、最後のpushは2026-09-16である。MCP serverとhookifyを同梱する。
- 事実：`brainfucknow/pstack-harness` はarchive済みである。`KaterinaLupacheva/skills` は0スターで、他のスキル集との混成である。
- 見解：いずれも上流の0.15.51から遅れているか、範囲が違う。評価の対象にしない。
- 事実：Flavio Copesの解説（flaviocopes.com/pstack、更新2026-09-29、読んだ）は「Claude Code向けの公式の導入方法は無い」と書く。上流がClaude Code版を加えたのは2026-10-16なので、この記述は古い。

### 3.3 推奨

- 推奨：上流の `pstack@cursor-plugins` を、`cursor/plugins` の1つのコミットに固定して試す。コミットは `d618077ddf2fa8e8f35e0616b18c8692677a4efb` である。
- 事実：`harness/pstack/claude-code` の木のハッシュは、このコミットとpstackを最後に変えた `aa9d1dfe` で同じ値である。値は `345e9e6a7408d5ef3c5467b141ca678be1854231` である。
- 理由1：作者が作り、CIが差を検査する。測る対象が作者の意図したpstackになる。
- 理由2：59スキルが利用者だけの起動で、常時ロードは約0.9KBで済む。ハーネスのスキルと自動で取り合わない。
- 理由3：pluginなので名前空間に入り、local scopeで1つのリポジトリだけに有効化でき、アンインストールで消える。
- 理由4：hookと設定の書き込みが無い。ハーネスのhookとの順序の問題が起きない。
- 次善：pluginを使えない事情があれば `backnotprop/pstack` をskills CLIの `#<sha>` で固定する。そのときはagentが無いことを測定の条件に書く。

## 4. 衝突の地図

前提：3.3節の上流のpluginを入れた場合を書く。移植版に固有の衝突は、各表の「移植版」の行に書く。

### 4.1 名前の衝突 `(a)`

| pstack側 | ハーネス側 | 事実 | 見解と重大さ |
|---|---|---|---|
| 全スキルとagent（`/pstack:*`、`pstack:poteto-agent`） | `skills/` の31スキル、`deps.json` の外部スキル | pluginのスキルは `/plugin-name:skill-name` で、同名でも両方ロードされる（公式文書 `skills`）。ハーネスにはagentが無い | 衝突なし |
| `pstack:tdd` | `skills/test-driven-development/` | 名前は違うが同じ概念 | 発火の重なりと指示の矛盾として4.2節と4.3節で扱う |
| `pstack:recall` | ADR-0004で廃止した `recall` | 現在のハーネスには無い | 衝突なし。過去の決定を読むときに名前が紛らわしい |
| skills CLI版（`backnotprop`、`mdsmithaustin`）の接頭辞なしの名前 | `bin/uskn-harness` の `sync` の手順4と6 | `sync` は `~/.claude/skills/<name>` が実ディレクトリだと `conflict-real` と報告し、触らない（`link_status`、`ensure_link`）。重複の検査 `check_duplicates` はハーネス内の名前だけを見る | 今は名前の重なりが無い。将来ハーネスに `tdd` や `recall` を足すと、そのスキルは入らない。中 |
| 移植版 `michael-denyer` の `pstack:fix-ci` | `skills/git/fix-ci/` | どちらもモデルが起動できる | 同じ依頼で両方が候補になる。中 |
| 移植版 `michael-denyer` が生成するproject skill `verify` | `skills/verify/`（個人のスキル） | 個人のスキルはprojectの同名スキルより優先する（公式文書 `skills` の「Resolve skills that share a name」） | pstackのplaybookが呼ぶ `verify` は、生成物ではなくハーネスの `verify` になる。高 |
| `create-verification-skill` の `verify-<app>` | ネイティブの `/verify`、`/run-skill-generator` | ネイティブの `/run-skill-generator` は `.claude/skills/run-<name>/` に手順を残す。ネイティブの `/verify` も `.claude/skills/verify/SKILL.md` に手順を残せる（公式文書 `skills` の「Run and verify your app」） | 名前は衝突しない。同じ目的の仕組みが3つ（ハーネスの `verify`、ネイティブ、pstack）になる。中 |

### 4.2 発火の重なり `(b)`

事実：上流のpstackは、利用者が `/pstack:poteto-mode` などを打ったときだけ動く。重なりは、そのセッションの中でハーネスの自動起動のスキルも動くときに起きる。

| 領域 | pstack側 | ハーネス側（自動起動の可否） | 見解 |
|---|---|---|---|
| デバッグ | bug-fix、runtime-forensics、trace-forensics、原則のfix-root-causesとattack-the-premise | `systematic-debugging`（可。説明は「原因を説明できないバグ」） | 2つの手順が同じセッションに入る。高 |
| TDD | `tdd`（利用者のみ）、bug-fixの手順5、featureには先にテストを書く手順が無い | `test-driven-development`（可。「あらゆる機能とバグ修正の実装前」）、利用者層 `CLAUDE.md` のTestsの行 | 規則の向きが逆である（4.3節）。高 |
| 検証 | 原則prove-it-works、各playbookの「同じ面で確かめる」、shippingの独立した検証役 | `verify`（可）、Stop hookの `verify-gate.sh`、ネイティブの `/verify` | verify gateは計算で動くので両立する。`worker.md` の「依頼に無い検査を足すな」とは、検査を足すかの判断で食い違う。中 |
| 計画 | `architect`、`figure-it-out`、multi-phase-plan。READMEは「計画のスキルは持たない。最良の仕様はコード」と書く | `spec`（可。「変更を計画するとき」）、`no-grilling`（可）、外部の `grilling`、schema `uskn` | 機能の依頼で `spec` が起動し、OpenSpecの成果物を作り始める恐れがある。中 |
| レビュー | `interrogate`、`blast-radius`、`no-comments` | `audit`（可、fork、opus）、ネイティブの `/code-review` | PRの前に監査が2系統走る。中 |
| commitとPR | 全playbookの最後の `opening-a-pr`、`worker.md` のPR規則 | `commit`（可、fork、sonnet）、`push`（可）、`pr`（可。「PRを開く依頼すべて」）、ネイティブの `/ship` | PRを開く手順で両方が動く。高 |
| CIとレビュー対応 | babysit（`watch-pr` を使う。mergeはしない） | `fix-ci`（可） | 中 |
| 文章 | `unslop`（返信を含む全文章）、`technical-writing`（文書、PR、commit） | `ja-writing`（可）、`en-writing`（可）、外部の `humanizer` | 日本語の返信に英文用の規則が重なる。中 |
| 長時間の作業 | autonomous-run、autopilot-full、autopilot-stack、hillclimbと `/loop` | ハーネスは持たない（ADR-0016）。ネイティブの `/goal` | 4.7節で扱う |
| 引き継ぎ | pause-safely、session-pickup、`recall` | 外部の `handoff`（引き継ぎ文書） | 低 |
| スキルの作成 | authoring-a-skill、`reflect`、`no-prose` | 外部の `writing-for-agents` | 低 |
| UI | 原則experience-first、visual-parity | `ui-guidelines`（可） | 低 |

### 4.3 矛盾する指示 `(c)`

| 論点 | pstackの指示（ファイル） | ハーネスの指示（ファイル） | 見解 |
|---|---|---|---|
| 言語 | `technical-writing` はGlobal Englishの規則を、文書、PR、commitに適用する。`worker.md` のPRの見出しは英語 | `templates/user/CLAUDE.md`：チャットは日本語、commit、PR、ADR、OpenSpecの成果物も日本語 | `poteto-agent` には両方が届く（2.6節）。どちらに従うかはモデル次第で、試行で測る |
| commitとPRの書式 | `opening-a-pr.md` と `worker.md`：タイトルは `type(scope): subject`、本文は40行以内で見出しは `Why`、`What changed`、`Scope`、`Tradeoffs`、`Blast Radius`、`Verification`。PRはdraftにしない | `skills/git/commit/SKILL.md`：要約1行、空行、詳細2から5行、`#<issue>` の接頭辞、Co-Authored-By。`skills/git/pr/SKILL.md`：本文は10行以内の箇条書き | 正面から矛盾する |
| 利用者に尋ねる場面 | `poteto-mode` のAutonomy：元に戻せる作業と外部への操作は尋ねずに進める。原則never-block-on-the-human。`worker.md`：利用者に質問するツールを呼ばない | `templates/user/CLAUDE.md`：提案の最後に次の入力を名指しし、利用者が `/ok` で承諾する。grillingは利用者に決定を求める | 作法が逆向きである。`/ok` を残す決定とは、pstackを使うセッションの中で衝突する |
| TDD | `tdd`：利用者が頼んだとき、または安いテスト経路があるときだけ。悪いテストより無いほうがよいとする | `templates/user/CLAUDE.md`：新しい振る舞いは失敗するテストから始める。`skills/test-driven-development/` | 「TDDを残す」決定と矛盾する |
| subagentとモデル | 役割ごとに明示のモデルを渡す。既定はOpus xhigh。毎回新しいsubagentを作り、背景で動かす | `templates/user/settings.json`：`model` は `opus[1m]`、`effortLevel` は `xhigh`。`commit` はsonnet、`audit` はopusを指定する | 規則の矛盾は無い。pstackは費用の大きいモデルを多く使う。試行で費用を測る |
| 計画と記録の置き場 | `show-me-your-work`：`decisions.tsv` か `.audit/`。pause-safely：`/tmp`。`correct`：指示ファイルの表 | `templates/user/CLAUDE.md`：決定は `openspec/changes/archive/`、`docs/adr/`、commitに残す | 記録の置き場が増える。製品リポジトリの方針とも当たる（4.6節） |
| ブランチ | `opening-a-pr`：trunkから切ったworktreeで作業し、trunkに向けて重ねる | `session-start.sh` が注入する `<repo-context>` と `pr` スキル：統合ブランチ（develop、qaなど）を検出して使う | 統合ブランチがmainでないリポジトリでは、PRの向き先を誤る。中 |
| merge | shippingとautopilot-full：検証済みのPRを `gh pr merge --squash` でmergeし、`--auto` も使う | `pr`：CIが登録されるまで自動mergeを有効にしない | mainにブランチ保護を求めない決定の下では、agentのmergeがそのままmainに入る。高 |

### 4.4 常時ロードの重さ `(d)`

| 構成 | 常時ロードに加わるもの | 大きさ（自分で数えたバイト数） |
|---|---|---|
| 上流のplugin | `setup-pstack` の名前と説明、2つのagentの名前と説明 | 308＋482＋109＝約0.9KB |
| 上流＋`setup-pstack` の実行 | 上に加えて `~/.claude/rules/pstack-models.md` | 約0.9KB（上流の雛形から見積もり）。全プロジェクトに加わる |
| `backnotprop` | `setup-pstack` の名前と説明 | 308 |
| `michael-denyer` | 69スキルの名前と説明、SessionStartの注入、agent 4つ | 16,864＋983＋agent分 |
| `mdsmithaustin`（設定前） | 66スキルの名前と説明 | 18,597 |
| 参考：ハーネスの現状 | 利用者層の `CLAUDE.md`、自動起動の自作スキル17個の説明 | 1,977と2,862（`current-assessment.md` の§3.8） |

- 事実：`poteto-mode` を起動すると、本文の約11.4KBとアダプタの約6.0KBを読む。playbookは1つ0.8から6.8KB、原則は1つ0.4から1.4KBである。
- 事実：`poteto-agent` も起動のたびに本文とアダプタを読む。agentへの最初の指示が読ませる `worker.md` は約1.4KBである。
- 事実：ハーネスの予算の検査は2つある。`bin/tests/uskn-harness.bats` の418から422行目は、利用者層の `CLAUDE.md` を60行以内かつ2,000バイト以内に保つ。`bin/tests/skill-invocation.bats` は、自動起動のスキルの説明を200文字以内に保つ（`MAX_DESCRIPTION=200`）。
- 事実：どちらの検査も、外部のpluginとスキルを対象にしない。`setup-pstack` の説明は275文字で、ハーネスの規則なら超過になる。
- 見解：上流のpluginの常時ロードは小さく、問題にならない。予算のセンサーを外部のpluginへ広げるなら、`claude plugin details` が示す推定トークン数を使える（CLIのhelpに「projected token cost」とある）。

### 4.5 機械的な衝突 `(e)`

| 何が | 何に当たるか | 事実 | 見解と重大さ |
|---|---|---|---|
| `setup-pstack` の `~/.claude/rules/pstack-models.md` | `write-guard.sh` | Writeツールでの書き込みは、ルートの外として拒否される。許可されるのは `/tmp`、`$TMPDIR`、状態ディレクトリ、`~/.claude/projects/*/memory`、`/add-dir` で足した場所だけ（`plugins/uskn-harness/hooks/scripts/lib/common.sh` の241から255行目） | 規則ファイルなしでも既定値で動くので、使わなければ当たらない。中 |
| 同上（Bash経由） | Claude Codeのsandbox | このセッションのsandboxは `~/.claude/rules`、`~/.claude/skills`、`~/.claude/plugins`、`~/.claude/settings.json`、リポジトリの `.claude/skills` への書き込みを拒否している（観測） | 同上 |
| `reflect`、`automate-me` の `~/.claude/skills/` と `.claude/skills/` | write-guard、sandbox、`sync` が持つ場所 | 利用者の場所はwrite-guardが拒否する。リポジトリの `.claude/skills` はBashからは書けない | 試行では使わない。中 |
| `watch-pr` の初回の `bun install` | sandbox、`deps.json` の実行環境 | このセッションのsandboxは、plugin cache（`~/.claude/plugins/` 以下）への書き込みを拒否している。`~/.bun` も書き込み許可に無い。Bunは `deps.json` の `runtimes`（mise、Node 24、jq）に無い | sandboxの中では初回の実行が失敗する見込みが高い（未検証）。babysitの監視に使う。sandboxの外で実行するか、Bunを入れる判断が要る。中 |
| `statechart` のTLC、Java、Lean | mise、sandboxの通信 | `~/.local/share/mise` は書き込み許可にある。取得先はGitHubのrelease。`deps.json` はmise 2026.9.1を固定する | miseの `http:` 方式とchecksumの指定がこの版で動くかは未確認。低 |
| pstackの手順でモデルが打つgitとghの複合コマンド | `bash-guard.sh` | sandboxの中で失敗すると分かっているgitのサブコマンドは、複合コマンドの中や `-C` の後に置くと拒否される（スクリプト冒頭の注記、ADR-0012）。この調査でも `git -C <dir> branch` が拒否された | 失敗と再実行が増える。回数を数えて方向4の判断材料にする。中 |
| `arena` の `/tmp/arena-<slug>/candidate-<n>/` でのgitの書き込み | `bash-guard.sh` | ルートの外のリポジトリへのgitの書き込みを拒否する。ルートに含まれるのは、セッションのcwdのcheckoutだけ（スクリプト冒頭の注記） | 拒否される見込みが高い（未検証）。Claude Codeのworktreeはルートの中に作るので当たらない。中 |
| shippingの `gh pr merge` | `bash-guard.sh` のADR-0014の規則 | 未archiveのOpenSpecの変更を含む統合を拒否する | OpenSpecを使うリポジトリでだけ当たる。低 |
| install時の設定 | `sync` の設定のマージ | local scopeなら `.claude/settings.local.json` に `enabledPlugins` が入り、Claude Codeが保存時にgitignoreへ加える（公式文書 `claude-directory`）。`sync` のマージは他の鍵を残す（`bin/uskn-harness` の `ensure_user_settings`） | 当たらない |
| hookの順序 | ハーネスのSessionStart、PreToolUse、Stop | 上流のpstackはhookを持たない | 当たらない。移植版 `michael-denyer` はSessionStartで別の指示を入れる |
| bash 3.2 | `log.sh`、`worktree-audit.sh` | `#!/usr/bin/env bash` で、macOSではPATH次第で3.2になる。`worktree-audit.sh` はBSDの `stat` に対応している | 3.2での動作は未検証。低 |
| 他のセッションのプロセス | `skills/cleanup/` | 2時間より前に起動したClaude Codeのプロセスを止める | 長時間のpstackの作業を別の端末で動かしているときに止める恐れがある。低 |

### 4.6 方針の衝突 `(f)`

| ハーネスの方針（場所） | pstack側 | 見解 |
|---|---|---|
| 外部のスキルは参照し、`deps.json` でピンする（`AGENTS.md` のHard constraints） | marketplaceのplugin | `deps.json` の `mode` は `reference`、`vendored`、`cli` で、pluginを表す形が無い。試行はハーネスが配らないので規則の外に置ける。採用するなら、marketplaceのSHAと木のハッシュを記録する形を足す |
| 製品リポジトリには規約が求めるファイルだけを置く（同上） | project scopeのinstallは `.claude/settings.json` をcommitする。`create-verification-skill`、`automate-me`、`reflect` は `.claude/skills/` に書く。`show-me-your-work` は `.audit/` を作る | local scopeなら追跡されるファイルは増えない。生成系のスキルは試行で使わない |
| 指示ファイルは `AGENTS.md` だけ（ADR-0003） | アダプタは、常時適用の規則を `CLAUDE.md`、それが無ければ `AGENTS.md` に置く。`setup-pstack` は `~/.claude/rules/` に書く | 製品リポジトリでは `AGENTS.md` に書くので両立する。利用者層には、ハーネスが管理しない常時ロードのファイルが増える |
| 1つの概念に1つの用語（`AGENTS.md`、`openspec/glossary.yml`） | operator、verdict、lane、watcher、decision trail、playbook、principleなど | 用語集の「ウォッチャー」「監査役」「完了基準」「引き継ぎ文書」と意味が重なる。pstackの語をハーネスの文書に持ち込むなら、先に用語集に入れる |
| 重要な指針にはセンサーを付ける（同上） | pstackの規則の多くは指示だけで、hookやlintを持たない。`correct` と `no-prose` は規則を検査に置き換える手順を持つ | 指針としては合う。pstack自体の規則にはセンサーが無いので、evalで測るしかない |

### 4.7 合意済みの方向との関係

- 事実：根本で矛盾する点は見つからなかった。
- 緊張1：ADR-0016は、無人の繰り返しを外側のループの製品に置いた。pstackのautonomous-runとautopilot系は、セッションの中で無人の作業を進める。ブランチ保護を求めない決定と組み合わさると、agentのmergeがmainに入る。
- 緊張2：pstackを利用者層やlocal scopeに入れても、`claude -p` で動く外側のループには届かない。ADR-0016によると、外側のループの製品はユーザー層の設定を読まない。project scopeとlocal scopeの設定を読むかは未確認である。
- 緊張3：`/ok` を残す決定とTDDを残す決定は、pstackの「尋ねない」「TDDは任意」と逆向きである。
- 見解：pstackは対話のセッションで使う道具として扱い、merge系のplaybookは外すのが合意済みの方向に合う。

## 5. pstackが強い所、ハーネスにしか無い所

### 5.1 置き換えの候補

| ハーネスの部品 | pstackの部品 | 根拠（事実） | 見解 |
|---|---|---|---|
| fork `systematic-debugging`（161行） | bug-fix、runtime-forensics、trace-forensics、原則fix-root-causes、attack-the-premise、explain-the-number、`benchmark-checklist` | `current-assessment.md` はforkの廃止を勧めている。pstackは再現、二分探索、実行の証拠、性能値の検め方まで手順を持つ | forkを廃止し、必要な場面でpstackを呼ぶ形が候補になる。段階1のevalで差を確かめてから決める |
| `audit`（OpenSpecの変更をspecsと照合する） | `interrogate`、`blast-radius` | OpenSpecは大きな変更だけに絞る方向である。`interrogate` は実行で示せた指摘だけを残す | Claude Codeでは異なる会社のモデルの席が使えず、arenaの審査役の段階は飛ばされる（`arena/SKILL.md` のPhase C）。ネイティブの `/code-review` とも重なる。置き換えるならネイティブを主にする |
| 自己改善の手順（今は原則だけで手順が無い） | `correct`、`no-prose`、evalのplaybook、`reflect` | `correct` は、誤りが2回起きたら構造で防ぎ、規則と強制手段の表を指示ファイルに保つ。`no-prose` は盲検のアブレーションで文章を削る。evalのplaybookは事前登録と盲検を求める | 部品台帳とアブレーションの方向に一致する。自己改善の設計は別の調査が扱うので、ここでは重なりの指摘にとどめる |
| 大きな変更の計画（OpenSpecとgrilling） | `architect`、`figure-it-out`、multi-phase-plan | pstackは計画を既定にせず、コードと型で形を決める | 「仕様の流れを軽くする」方向に合う。OpenSpecを残す大きな変更でも、`architect` は前段として使える |
| 外側のループが無い端末での長い作業（ADR-0016が「手段が無い」と書いた） | autonomous-run、`show-me-your-work`、ネイティブの `/loop` と `/goal` | autonomous-runは完了条件を述語で書き、反復ごとに判断をTSVに残す | mergeを除けば使える。ADR-0016の「引き受けるコスト」を埋める候補である |
| TLA+（使えるようにし、強制しない） | `statechart`、`create-formal-verification-skill`、`maintain-formal-verification-skill` | TLC 1.7.4とLean `v4.34.1` をsha256付きでmiseから入れる。すべて利用者だけが起動する | 重なりの指摘にとどめる。TLA+の扱いは別の調査が扱う |

### 5.2 ハーネスにしか無いもの

- 日本語の文章の基準と、そのセンサー（`skills/ja-writing/`、textlint、`prh.yml`、用語集と `terms-check.sh`）。pstackの文章規則は英語だけである。
- 計算的なセンサー：Stop hookのverify gate、検証規約、CIの `VERIFY_STRICT=1`、テストの削除とskipを差分から見つける `uskn-diff-check`。pstackの検証は指示とagentの検証役による。
- リポジトリの規約と配布：`AGENTS.md` の雛形、導入、`doctor`、`deps.json` のピンの方針。
- 承諾と面談：`/ok` とgrilling。オーナーは `/ok` を残すと決めた。
- 境界の規則：write-guard、別リポジトリへの変更はスクラッチパッドの別cloneからPRで渡す規則。
- GitLabとブランチモデル（develop、qa、release）、自動mergeの安全規則。pstackはGitHub（`gh`）とOriginだけで、trunkを前提にする。
- 長く残る決定の記録（ADR、`grilling.md`）。pstackの決定記録は1回の作業ごとである。
- 既定でのTDD。pstackのTDDは任意である。
- 費用の段階づけ（`commit` はsonnet）。pstackは既定でOpusのxhighと複数モデルの審査を使う。

## 6. 試行計画

### 6.1 Claude Codeが対応する隔離の方式

| 方式 | 事実（出典） | 向き不向き |
|---|---|---|
| local scopeのinstall | `.claude/settings.local.json` に記録し、そのリポジトリのその利用者だけで有効になる。優先順位はlocal、project、userの順（公式文書 `plugins/install`、`plugins/loading`） | 段階2に向く。追跡されるファイルが増えない |
| project scopeのinstall | `.claude/settings.json` に記録し、commitする | 製品リポジトリの方針に反する。使わない |
| `--plugin-dir` | そのセッションだけ `pstack@inline` として読み込む。設定を書かない（公式文書 `plugins/cli-reference`） | 最も戻しやすい。起動のたびにフラグが要る |
| 別の `CLAUDE_CONFIG_DIR` | 設定、履歴、pluginをその下に置く。シェルか利用者の設定で指定する（公式文書 `env-vars`） | 「何も無い」腕と「pstackだけ」の腕を作れる。新しい場所でログインが要るかは未確認 |
| `claude plugin eval` | 各実行は隔離され、対象のpluginだけを読み込む。利用者の設定、hook、`CLAUDE.md`、他のpluginは無い。既定でpluginなしの基準の腕も走らせる（CLIのhelp、公式文書 `plugin-evals`） | 段階1に向く。モデルの更新のたびに同じ組で再実行できる |
| `skillOverrides` | 個人とprojectのスキルを `user-invocable-only` などにできる。pluginのスキルには適用されない（公式文書 `settings-reference`） | ハーネスのスキルをリポジトリ単位で止めるのに使う |
| `enabledPlugins` の `"<name>@skills-dir": false` | skills-dirのpluginを設定ファイルで止められる（公式文書 `plugins/loading`） | ハーネスのhook（`uskn-harness@skills-dir`）を1つのリポジトリで止めるのに使う |

### 6.2 推奨する組み立て

- 段階0（半日）：ピン、課題、指標、判定基準を決めて書き残す。`claude plugin details` で推定トークン数を記録する。
- 段階1（約1週間）：`claude plugin eval` で、pstackあり、ハーネスあり、どちらも無しを比べる。
- 段階2（2週間、または対の課題10件）：製品リポジトリ1つで、同じ課題をハーネスだけの腕とハーネス＋pstackの腕で実行する。
- 見解：段階1は効果の大きさを、段階2は共存の摩擦を測る。段階1でpstackに差が出なければ、段階2は短くするか取りやめる。

### 6.3 ピンの手順（オーナーが端末で実行する）

```bash
# 段階2：試行用のworktreeの中で実行する。SHAの指定はClaude Code 2.1.324以降
claude plugin marketplace add cursor/plugins@d618077ddf2fa8e8f35e0616b18c8692677a4efb --scope local --sparse .claude-plugin harness/pstack
claude plugin install pstack@cursor-plugins --scope local
claude plugin list        # 版が0.15.51、scopeがlocalであることを確かめる
claude plugin details pstack@cursor-plugins   # 構成と推定トークン数を記録する
```

- 事実：`ref` に40桁のSHAを書けば、更新と自動更新がそのコミットから動かない（公式文書 `plugins/marketplace-reference`、2026-12-11取得）。
- 事実：pluginの版は `plugin.json` の `version` で決まる（公式文書 `plugins/loading`）。中身の照合には木のハッシュ `345e9e6a…` を使う。
- 未確認：`--sparse` とSHAの `ref` を同時に使えるか。使えなければ `--sparse` を外す。cloneは約40MBである。
- 代わりの方法：試行用のcloneをSHAで取り出し、`claude --plugin-dir <clone>/harness/pstack/claude-code` で起動する。設定は何も変わらない。

### 6.4 試行中に止めるハーネスの部品

段階1では、evalの隔離によってハーネスは自動で外れる。段階2では、pstackの腕のworktreeにだけ次の設定を置く。

```json
{
  "skillOverrides": {
    "systematic-debugging": "user-invocable-only",
    "test-driven-development": "user-invocable-only",
    "spec": "user-invocable-only",
    "no-grilling": "user-invocable-only",
    "audit": "user-invocable-only",
    "verify": "user-invocable-only",
    "commit": "user-invocable-only",
    "push": "user-invocable-only",
    "pr": "user-invocable-only",
    "fix-ci": "user-invocable-only"
  }
}
```

- 見解：TDDの規則は、両方の腕で試行用リポジトリの `AGENTS.md` の1行と、利用者層の `CLAUDE.md` の行に残す。止めるのはスキルだけである。pstackの腕がこの規則を守るかが、4.3節の矛盾の測定になる。
- 見解：`verify` を止めると、ネイティブの `/verify` が戻る。verify gate（Stop hook）は両方の腕で残す。
- 見解：ハーネスのhookは両方の腕で有効のままにする。bash-guardの拒否の回数を記録し、方向4の判断材料にする。摩擦が大きすぎるときは、pstackの腕で `"uskn-harness@skills-dir": false` を設定する。その場合は条件の違いを記録に書く。
- 見解：利用者層の `CLAUDE.md` の `/spec` と `/ok` の行は、リポジトリ単位では止められない。共存の実態としてそのまま残し、衝突の回数を数える。
- 未確認：local scopeのinstallと `skillOverrides` が、同じリポジトリの別のworktreeごとに別々に適用されるか。適用されなければ、腕ごとに別のcloneを使う。

### 6.5 使う部分と使わない部分

- 使う：`poteto-mode` とplaybookのinvestigation、bug-fix、feature、refactoring、prototype、perf-issue。スキルの `how`、`why`、`teach`、`architect`、`interrogate`、`blast-radius`、`benchmark-checklist`、`show-me-your-work`。
- 段階2の終わりに1回だけ使う：`correct` と `no-prose`。変更はPRで受け取り、mergeするかはオーナーが決める。
- 使わない：shipping、autopilot-full、autopilot-stack。いずれもmergeまで進める。
- 使わない：worktree-cleanup（worktreeを消す）、`make-bot-ui`、`ketchup-video`。
- 使わない：`setup-pstack`、`reflect`、`automate-me`。いずれも `~/.claude/` 以下に書く。
- 使わない：`create-verification-skill`、`maintain-verification-skill`。ネイティブの `/run-skill-generator` と目的が重なる。
- 別枠：`statechart` と形式検証の2スキルは、TLA+の検討の中で扱う。

### 6.6 課題

- 段階1：オーナーの過去の作業を元に、evalのケースを6件以上10件以下作る。内訳の例は次のとおり。
  - 正解の修正が履歴にあるバグ修正を3件。
  - 受け入れテストのある小さな機能を2件。
  - 振る舞いを変えないリファクタリングを1件。
  - 答えの分かっている調査を1件。
  - 性能の測定を1件。
- 段階1のプロンプト：pstackの腕は `/pstack:poteto-mode <依頼>` で始める。公式文書 `headless` は、利用者が起動するスキルは `-p` でも先頭の `/skill-name` で動くと書いている。
- 段階1のハーネスの腕：ハーネスのスキルとhookを1つのplugin用ディレクトリにコピーして対象にする。外へ向くsymlinkは拒否されるので、コピーが要る（公式文書 `plugins/loading`）。この作業は配布を1つのpluginにする方向5の予行にもなる。
- 段階2：試行用リポジトリのbacklogから、バグ修正、機能、リファクタリング、調査を混ぜて10件を選ぶ。各課題を同じbaseコミットの2つのworktreeで、腕ごとに1回ずつ実行する。順番は交互にする。

### 6.7 測る項目と部品台帳への記録

| 指標 | 段階 | 取り方 |
|---|---|---|
| 受け入れ（テストと `make verify` の合格、CIの合格、PRをそのまま採ったか、直してから採ったか、捨てたか） | 1、2 | evalのgrader、CI、オーナーの判定 |
| オーナーの修正の回数、質問された回数 | 2 | トランスクリプト（`~/.claude/projects/<slug>/*.jsonl`）の利用者発言を数える |
| トークンと費用、所要時間、subagentの数 | 1、2 | evalの結果JSON（`--json`）、トランスクリプトのusage、`/cost` |
| TDDの順守（失敗するテストが修正より先にあるか） | 1、2 | トランスクリプトの順序、gitの履歴 |
| 言語と書式の順守（日本語のcommitとPR） | 2 | PRとcommitを目で確かめる |
| 二重の発火（同じ段階でハーネスとpstackが両方動いた回数） | 2 | トランスクリプトのSkillとReadの呼び出し |
| hookとsandboxの拒否の回数 | 2 | トランスクリプトの拒否の文言、`~/.local/state/uskn-harness/sessions/` |
| アダプタの対応の誤り（`Task` やCursorのモデル名を使おうとした回数） | 1、2 | トランスクリプト |
| 常時ロードの量 | 0 | `claude plugin details`、`/context`、`/skill-doctor` |
| 14日以内の追加の修正 | 2 | gitの履歴 |

- 見解：部品台帳には `pstack@cursor-plugins@d618077` を1つの部品として登録する。主要なplaybookは子の部品にする。各行にモデルの版、腕、指標を書く。台帳の形は別の調査が決める。
- 見解：段階1のevalの組は、モデルを更新するたびにそのまま再実行する。これが部品ごとのアブレーションになる。

### 6.8 期間、費用、打ち切り

- 期間：段階0が半日、段階1が約1週間、段階2が2週間か対の課題10件の早いほうである。合計で約3週間になる。
- 費用：`claude plugin eval` は既定で1ケース3回、腕2つである。`--max-cost-usd` で上限を置く。pstackは既定でOpusのxhighと複数のsubagentを使うので、上限は先に決める。
- 打ち切り：望まないmerge、push、ルート外への書き込みが1回でも起きたら止める。
- 判定基準の例（オーナーが決める）：受け入れが同等以上、オーナーの修正が対の60％以上で減る、トークンがハーネスだけの1.5倍以下、の3つを満たせば採用する。
- 採用するときの形の例：ハーネスのmarketplaceにpstackを任意のpluginとして載せる。項目のsourceは `git-subdir` 型にする（公式文書 `plugins/marketplace-reference`）。
- 同じ例の続き：`url` は `cursor/plugins`、`path` は `harness/pstack/claude-code`、`sha` は固定したコミットにする。
- 採用しないとき：決定を変えた原則だけを、`AGENTS.md` の1行かlintとして取り込む。これはpstackの原則encode-lessons-in-structureと同じ考え方である。

### 6.9 元に戻す手順

```bash
claude plugin uninstall pstack@cursor-plugins --scope local
claude plugin marketplace remove cursor-plugins
```

- 試行用worktreeの `.claude/settings.local.json` から `skillOverrides` を消す。worktree自体を消してもよい。
- `setup-pstack` を例外的に使った場合は `~/.claude/rules/pstack-models.md` を消す。
- `decisions.tsv`、`.audit/`、`/tmp/*-resume.md`、`/tmp/arena-*` を消す。
- `correct` と `no-prose` の変更はPRで受け取るので、mergeしなければ残らない。
- 事実：アンインストールした版のcacheは、14日後の後片付けで消える（公式文書 `plugins/loading`）。

## 7. オーナーが決めること

1. 入手先：上流の `pstack@cursor-plugins`（推奨）、`backnotprop/pstack`、`michael-denyer/pstack-claude` のどれにするか。
2. 隔離の方式：worktreeごとのlocal scope（推奨）、`CLAUDE_CONFIG_DIR` を分ける方式、`--plugin-dir` のどれにするか。
3. 試行に使う製品リポジトリ、課題の数、evalと実作業の費用の上限。
4. 試行中のcommitとPRの書式：pstackの `type(scope): subject` と英語の見出しを許すか、日本語の書式を `AGENTS.md` で求めるか。
5. TDD：両方の腕でTDDを守らせ、pstackの「依頼が無ければ省く」を採らないことでよいか。
6. 利用者に尋ねる作法：pstackの腕で「尋ねずに進める」を許すか、`/ok` の流れを優先させるか。
7. `setup-pstack` を使うか。使うと全プロジェクトに常時ロードのファイルができ、write-guardの例外が要る。
8. merge系のplaybook（shipping、autopilot-full）を外すか（推奨：外す）。ブランチ保護を求めない決定と組み合わさるためである。
9. 試行中もbash-guardを有効にしておくか。
10. 成功の基準と、採用、一部の取り込み、見送りのどれにするかの決め方。
11. 採用する場合に、`deps.json` にpluginのピンの形を足すか、ハーネスのmarketplaceの項目を正本にするか。

## 8. 未確認の事項

- `poteto-agent` を `model` なしで起動したとき、定義のCursorのモデル名がどう扱われるか。
- `claude plugin marketplace add` で `--sparse` とSHAの `ref` を同時に使えるか。
- 外側のループの製品の `claude -p` が、project scopeとlocal scopeの設定を読むか。読むなら、local scopeのpstackが無人の実行にも入る。
- 新しい `CLAUDE_CONFIG_DIR` でログインし直す必要があるか（macOSの資格情報の置き場による）。
- local scopeのinstallと `skillOverrides` が、同じリポジトリの別worktreeで独立に適用されるか。
- evalのケースのプロンプトが `/pstack:poteto-mode` で始まるとき、pluginの無い基準の腕で何が起きるか。
- skills CLI 1.7.0が、1つのリポジトリの全スキルをSHAの指定で一度に入れられるか（`backnotprop` を使う場合）。
- `arena` の `/tmp` のworktreeでのgitの書き込みを、bash-guardが実際に拒否するか。
- `log.sh` と `worktree-audit.sh` が `/bin/bash` 3.2で動くか。
- `typescript-best-practices` の `paths` と `disable-model-invocation: true` が同時にあるときの振る舞い。
- Claude Codeでpstackを明示して使ったときの効果の大きさ。独立した測定は見つからなかった。
- 上流のClaude Code版の実行時の対応表を、Claude Opus 5.5が正しく適用する割合。PR #637の検証は主にgpt-5.5で行われた。

## 付録A：主な数値と出典

| 数値 | 値 | 出典 |
|---|---|---|
| スキル数 | 60（ワークフロー36、原則24） | clone `harness/pstack/claude-code/skills/` |
| 自動起動できないスキル | 59（`setup-pstack` だけが可） | 各 `SKILL.md` のfrontmatter |
| playbook | 22、50,899バイト | `skills/poteto-mode/playbooks/` |
| 原則 | 24、21,884バイト、339行 | `skills/principle-*/SKILL.md` |
| agent | 2 | `agents/` |
| 常時ロードの増分 | 約0.9KB | frontmatterの `name` と `description` の行を数えた |
| 移植版のスター数 | `backnotprop` 6,677、`michael-denyer` 5,455、`ahmedbenaw` 124、`PickleBoxer` 33、`painhardcore` 30、`mdsmithaustin` 9 | GitHub API（2026-12-11） |
| `cursor/plugins` のスター数 | 22,987（リポジトリ全体） | GitHub API（2026-12-11） |
| Claude Code | 2.1.332 | `claude --version` |

## 付録B：参照したファイル

上流（`scratchpad/vendor/cursor-plugins-full/` の中）

| ファイル |
|---|
| `pstack/` |
| `harness/pstack/claude-code/` |
| `scripts/generate-pstack-harness-trees.mjs` |
| `.claude-plugin/marketplace.json` |
| `.github/workflows/validate-plugins.yml` |

移植版（`scratchpad/vendor/` の中）

| ファイル |
|---|
| `pstack-backnotprop/MIRROR.md`、`pstack-backnotprop/SYNC-LOG.md` |
| `pstack-michael-denyer/tools/forks.json`、`pstack-michael-denyer/tools/upstream.json` |
| `pstack-michael-denyer/plugins/pstack/hooks/` |
| `pstack-mdsmithaustin/evals/port-value/`、`pstack-mdsmithaustin/skills/setup-pstack/` |

ハーネス（`/Users/uskn/Repos/uskn-harness/` の中）

| ファイル |
|---|
| `AGENTS.md`、`deps.json` |
| `docs/adr/0001-harness-architecture.md`、`docs/adr/0016-loop-outside-harness.md` |
| `skills/*/SKILL.md` |
| `plugins/uskn-harness/hooks/hooks.json` |
| `plugins/uskn-harness/hooks/scripts/write-guard.sh`、`bash-guard.sh`、`lib/common.sh` |
| `templates/user/CLAUDE.md`、`templates/user/settings.json` |
| `bin/uskn-harness`、`bin/tests/skill-invocation.bats`、`bin/tests/uskn-harness.bats` |

公式文書（`code.claude.com/docs/en/` の中、2026-12-11取得）

| ページ |
|---|
| `skills`、`commands`、`headless`、`memory` |
| `plugins/marketplace-reference`、`plugins/loading`、`plugins/install` |
| `plugin-evals`、`sub-agents`、`settings-reference`、`env-vars`、`claude-directory` |
