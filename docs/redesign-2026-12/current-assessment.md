# uskn-harness現状評価（2026-12-10）

対象はブランチ `explore/harness-redesign`（HEADは `1728c20`）である。リポジトリのファイルは変更していない。
読んだものは次のとおり。

- 入口と決定：`AGENTS.md`、`README.md`、`docs/adr/` の15本
- 調査の記録：`docs/proposal-2026-09.md`、`docs/loop-engineering-2026-09.md`
- スキルとhook：`skills/` の31個の `SKILL.md`、`plugins/uskn-harness/`
- 配布：`bin/uskn-harness`、`templates/`、`schemas/uskn/`、`deps.json`、`Makefile`
- 履歴：`openspec/changes/` の46個の変更（`grilling.md` を中心に読んだ）

各判定には「事実」と「見解」を分けて書く。事実はファイルと数値で示す。見解は、2026年12月時点のモデルとClaude Codeを前提にした評価者の判断である。
Claude Codeのネイティブ機能は、このセッションの環境で観測したものと、リポジトリの記録にあるものを使った。確かめていない点は「未確認」と書く。

## 1. 現状の要約

- 層の構成：正本は中立形式（`SKILL.md`、`AGENTS.md`、Google DESIGN.md）で、Claude Code向けの配線を薄く重ねる方針である。動作を保証するのはClaude Codeだけである。他ツール向けのアダプタは1つも無い。出典は `docs/adr/0001-harness-architecture.md` の§1と§2、`plugins/uskn-harness/README.md` である。
- 配布：`bin/uskn-harness`（1,487行）の `sync` が、参照点 `~/.local/share/uskn-harness` を経由するsymlinkを張る。スキルは1つずつ `~/.claude/skills/<name>` に張り、hookはskills-dirプラグイン `plugins/uskn-harness/` として張る。端末間はchezmoiの `templates/chezmoi/run_after_uskn-harness.sh.tmpl` が `sync` を呼ぶ（ADR-0002、ADR-0006）。
- ユーザー層の設定：`sync` が設定断片を合成し、`~/.claude/settings.json` へマージする。設定断片は、共通の `templates/user/settings.json`、環境別、OS別の3種である。その上に端末別設定を重ねる（ADR-0006、ADR-0015）。
- 指針とセンサー：指針（スキル、`AGENTS.md`）ごとにセンサー（hook、lint、テスト）を対にする。hookは5イベント、13登録、9スクリプトである（`plugins/uskn-harness/hooks/hooks.json`）。テストはbatsで575件ある。
- 仕様の流れ：`/spec` がgrillingを進め、`grilling.md`、proposal、specs、design、tasksを作る。`/opsx:apply` で実装し、`/archive-push` でarchiveする。schema `uskn` と `grilling-guard.sh` が順序を強制する。省略は `/no-grilling`、承諾は `/ok` である。実体は `skills/spec/`、`skills/no-grilling/`、`skills/ok/`、`skills/archive-push/`、`schemas/uskn/schema.yaml` にある。
- verify gate：Stop hookの `verify-gate.sh` が、セッションで作業ツリーが変わったときに検証規約を実行する。検証規約は `make verify-fast`、`make verify`、`pnpm run verify`、`npm run verify` の順に探す。失敗の間は1ターンに3回まで終了を止める。CIは `make verify VERIFY_STRICT=1` を実行する（`.github/workflows/verify.yml`）。
- 境界とsandbox：`write-guard.sh` と `bash-guard.sh`（578行）が、ルートの外への書き込みと別リポジトリへのgit操作を拒否する。Claude Codeのsandboxを全端末で有効にし、11個の道具を `excludedCommands` で外に出す。閉じた環境では、hookがリポジトリのコードを `lib/confined.sb` の規則の中で実行する（ADR-0009からADR-0013、ADR-0015）。
- 文章と用語：日本語は `skills/ja-writing/` が扱う。センサーはtextlintの3プリセット、`prh.yml`、比喩の動詞12パターンである。英語は `skills/en-writing/`（agent-styleとhumanizer）が扱う。用語は `openspec/glossary.yml`（216行）と `terms-check.sh`（289行）で検査する。どちらもPostToolUse hookと `make verify` の両方で実行する。
- git運用とUI：gitのスキルは9個と旧名のエイリアス5個である（`skills/git/`）。SessionStart hookの `session-start.sh` が、ホストとブランチモデルを `<repo-context>` として注入する。UIは `skills/ui-guidelines/` が `DESIGN.md`、`PRODUCT.md`、`frontend-design`、Impeccableをつなぐ。
- 依存と記録：外部のCLI 5個、スキル8個、fork 2個を `deps.json` でピンする。決定は `grilling.md`、`design.md`、ADR、コミットに残す。セッションjournalは廃止した（ADR-0004）。

## 2. 要素ごとの判定

判定は「維持」「簡素化」「置換」「廃止」の4つである。

| 要素 | 現状 | 判定 | 根拠 | 代替アプローチ |
|---|---|---|---|---|
| OpenSpecとgrillingの流れ | すべての変更に5つの成果物を求める。`grilling-guard.sh` が順序を強制する | 簡素化 | 事実：46個の変更で `openspec/` は約21,000行になった。スクリプトと `SKILL.md` の合計は約5,600行である。7個の変更がgrillingを省略し、直近8個では4個が省略した。省略しても残り4つの成果物は作る。見解：価値があるのは、ユーザーに決定を尋ねる面談と、その決定の表である。proposal、tasks、EARSのspecは、今のモデルなら決定の表とコードから導ける | 面談は残す。記録は変更ごとに1ファイル（決定の表と退けた案）にする。振る舞いのspecは、テストで確かめられる製品の能力に限り、製品リポジトリの任意の規約にする。tasksはセッションのタスク一覧に任せる |
| `grilling-guard.sh` | grilling.mdの無い変更への書き込みを拒否する | 廃止 | 事実：スキルの本文とschemaの `requires` が同じ順序をすでに指示している。見解：指示に従うモデルに対して、同じ規則を3か所で強制している | 流れを簡素化すれば不要になる |
| `archive-push` と統合前のarchive | 統合の前にarchiveを強制する。`archive-check.sh`、bash-guardの拒否、CIの `verify-archive`、`.archive-later` がある | 廃止（specを持つリポジトリでは簡素化） | 事実：PR #16と#18がarchive無しでマージされ、対策として4つの仕組みを足した（ADR-0014）。mainにブランチ保護が無いので、CIの失敗はマージを止めない。現在も `openspec/specs/` の4能力（`loop-run` など）は、消したコードを記述している | 記録を1ファイルにすればarchiveの移動が要らない。specの同期が要るリポジトリでは、PRの必須チェック1つにする |
| `/ok` | 直前の提案を承諾し、名指しされた次の入力を実行する（53行） | 廃止 | 見解：「ok、Q2はB」と普通に返信すれば同じ結果になる。事実：ユーザー層の常時ロードに1行（約200バイト）を使っている | 平文の返信と `AskUserQuestion` の推奨の選択肢 |
| verify gateと検証規約 | Stop hookが `make verify-fast` を実行し、3回まで止める | 維持（周辺を簡素化） | 事実：検証規約はhook、CI、スキル、外側のループの共通の接点である（ADR-0016の決定3）。一方で、状態ファイルの保護、仮ファイルの判定、閉じた環境の規則が周辺に積み上がった。見解：完了の主張を計算で確かめる最後の線として価値が高い。エージェントが状態ファイルを書き換える前提の守りは、協力的なモデルには過剰である | `make verify` の規約とStop hookは残す。状態ファイルの保護と閉じた環境の分岐は外す。強制力は、ブランチ保護とCIの必須チェックに持たせる |
| `verify` スキル、`uskn-diff-check`、`audit` | ユーザー層の `verify` がネイティブの `/verify` を置き換えている。差分の検査と、別文脈の監査がある | 簡素化・置換 | 事実：ネイティブの `/verify` はアプリを動かして確かめるスキルで、ハーネスの同名スキルがそれを隠している（変更 `verify-before-commit` のgrilling）。Claude Codeはcommitの直前に `/verify` を呼ぶ。見解：`uskn-diff-check`（テストの削除とskipの追加の検出）は安くて価値が高い | スキルの名前を変え、ネイティブの `/verify` を戻す。`uskn-diff-check` はCIに置く。`audit` はネイティブの `/code-review` に任せ、specのシナリオの照合が要るときだけ使う |
| 指針にセンサーを付ける原則 | 重要な指針のすべてにセンサーを付ける | 維持（適用を絞る） | 事実：スキル向けのテスト59件は、`SKILL.md` に特定の文字列があるかを調べる（例：`bin/tests/ok-skill.bats`）。スキルの振る舞いは確かめていない。見解：原則は正しい。文面の検査は、振る舞いのセンサーにならない | センサーを足す条件を「実際に2回以上起きた失敗」「決定的で安い」「リポジトリの `verify` に置ける」に絞る。スキルの振る舞いは `claude plugin eval` で測る（未確認：評価の書式） |
| 用語集と `terms-check.sh` | カタカナ語と「」の語を用語集と一般語リストに照合する。バッククォートの名前の実在も調べる | 簡素化 | 事実：普通のカタカナ語190語の許可リスト（`skills/ja-writing/common-words.txt`）と `openspec/known-names.txt` を保守している。変更 `adapt-for-trellis-host` は、hookの誤検知を範囲に含めた。見解：用語集は指針として価値がある。未知のカタカナ語の検出は、保守の費用に見合わない | 用語集は残す。別名の検出は `prh.yml` の1つにまとめる。カタカナ語の検査とhookは廃止する。名前の実在の検査は、残すなら `verify` の1段にする |
| `ja-writing` とtextlint | スキル158行、3プリセット、比喩の動詞12パターン。Markdownを書くたびにhookが実行する | 維持（hookは廃止） | 見解：ネイティブに代わりが無く、所有者の基準が具体的に書かれている。表記の統一は `textlint --fix` のほうが確実である。事実：`commit` と `pr` は、文面を仮のMarkdownに書いてlintする手順を持つ | textlintは `verify` とcommitの直前だけにする。スキルは、文体の表、平叙の規則、読み返しの問いに絞る |
| `en-writing` | agent-styleのCLIで監査し、humanizerで仕上げ、もう一度監査する | 簡素化 | 事実：成果物の言語は日本語が既定で、エージェント向けの英語は対象外である。3段の道具が2つの外部依存を要する | 規則を10行ほどの1スキルにし、CLIの依存を外す |
| `AGENTS.md` だけの指示ファイル | 各リポジトリは `AGENTS.md` だけを持つ（ADR-0003） | 維持 | 事実：Claude Codeが2.1.277から直接読む。このセッションでも読み込まれた。保守の費用が無い | そのまま |
| ユーザー層の `CLAUDE.md` | 13行、1,977バイト。上限2,000バイトをテストで確かめる | 維持 | 事実：常時ロードの上限をテストで守っている。見解：仕組みが減れば行も減る | そのまま。内容は仕組みに合わせて減らす |
| 配布（skills-dirプラグイン、インストーラ、chezmoi） | 1,487行のインストーラと約2,600行のテスト | 置換 | 事実：ADR-0002はmarketplaceを当日に退けた。その後、相対symlink、設定のマージ、ピン、共有の置き場の変更が続いた。スキルは `bin/` のコマンドやforkの指定など、Claude Codeだけの機能に依存している（ADR-0005）。見解：中立形式の別配布は、費用だけが残っている | スキル、hook、`bin/`、agentを1つのClaude Codeプラグインにまとめ、このリポジトリをmarketplaceにする。開発機はローカルのパスから読み込む。インストーラは `doctor` 相当の小さなスクリプトにする |
| `settings.json` の合成マージ | 設定断片4種と端末別設定をマージし、適用記録で削除を扱う | 簡素化 | 事実：chezmoiが丸ごと描画すると、端末で変えたeffortが全端末に広がった（ADR-0006）。マージはこの問題を解決した。見解：断片の種類が、閉じた環境とOS別で増えすぎた | 断片は共通の1つと端末別設定の2層にする。未確認：`managed-settings.d` の差し込みで代替できるか |
| `deps.json` のピンとfork | CLI 5個、スキル8個、fork 2個 | 簡素化 | 事実：`updated` は2026-09-25のままである。Impeccableは、入れるたびに4つのagentを消し、書いた `DESIGN.md` を戻す手順が要る（`skills/ui-guidelines/SKILL.md`）。forkの2個は上流と分岐し、再取り込みしない。見解：SHAでピンする方針は正しい。依存の数が多い | ピンの方針は残す。依存はtextlint、OpenSpec（使う場合）、designmd（UIの製品だけ）に減らす。grillingは自前の短いスキルにする |
| sandboxの設定 | 全端末で有効。書ける場所と外に出す道具を設定断片で配る | 維持 | 事実：このセッションでも、書ける場所の設定がそのまま働いている。設定だけで済み、コードが要らない | そのまま。`excludedCommands` は減らせるか試す |
| `write-guard.sh` と `bash-guard.sh` | ルート外への書き込みと別リポジトリへのgitを拒否する。sandboxの中で失敗する形を事前に拒否する | write-guardは維持、bash-guardは廃止 | 事実：6日間で、sandboxの中のBashが4,887回、sandboxを外す呼び出しが846回あった（ADR-0012）。bash-guardは578行で、awkでシェルを字句に分ける。その注意書きは、Claude Codeのシステムプロンプトにあるsandboxの案内と重なる。見解：`excludedCommands` の仕様の穴を、hookで埋め続けている | 別リポジトリへの操作は、sandboxとauto modeのclassifierに任せる。どうしても止めたい形（`chezmoi apply` など）は `permissions.deny` に書く |
| 閉じた環境 | 環境の印、専用の設定断片、hook用のSeatbeltの規則、`install-shared` | 廃止（端末の土台へ移す） | 事実：変更 `adapt-for-trellis-host` は最大の変更で、tasksは132行、specは1,223行である。対象はmacOSだけで、`sandbox-exec` は非推奨である。uskn-loopとswitchboardは動かない（ADR-0015）。最低線を決めるのは端末の土台だと、ADR自身が書いている | 最低線は端末の土台の `--settings` が持つ。閉じた環境では、hookがリポジトリのコードを実行しない。検証は外側のループとCIが行う |
| `<repo-context>` のSessionStart hook | ホストとブランチモデルを毎セッション注入する（236行） | 廃止 | 見解：必要なときに `git remote -v` を1回実行すれば分かる。develop、qa、releaseの汎用化は、移管元の1つのプロジェクトに由来する（`docs/proposal-2026-09.md` のQ15とQ23）。事実：このリポジトリは `main` だけである | `main` だけでないリポジトリは、`AGENTS.md` の `## Branch model` に書く。モデルはそれを直接読む |
| ADR | 15本。本文に差し替えの注記を足していく | 維持（記録の置き場を1つに） | 事実：退けた案と理由の表は、このリポジトリで最も情報の多い文書である。一方で、同じ決定がgrilling.md、design.md、ADR、specに重なる。ADR-0001には10か所を超える注記がある。ADR-0004は、journalを「決定の写し」として廃止した | 決定の記録をADRの形の1か所にまとめる。差し替えは新しいADRで行い、現在の構成は短い1文書に保つ |
| gitとPRのスキル | 9個とエイリアス5個。GitHubとGitLab、release、qaに対応する | 置換（GitHub）と簡素化 | 事実：Claude Codeは `/ship`、`/steward`、`/code-review` を持つ。既定ブランチでは先にブランチを切る指示も持つ。`pr` は、CIを待たずに自動マージされる事故を防ぐ手順を持つ。未確認：`/ship` と `/steward` がGitLabで動くか | GitHubはネイティブに任せる。エイリアス、`switch-base`、`sync-base`、`cleanup-merged`、`rebase` は廃止する。GitLab、qa、release、自動マージの方針は、1つの薄いスキルか `AGENTS.md` に残す |
| TDDとsystematic-debugging | ユーザー層の1行と、forkした2スキル（203行と161行） | 簡素化と廃止 | 事実：変更 `opus55-prompt-diet` が、絶対規則と言い訳の表を消した。残ったのは一般的な手順である。テストを先に書いたかを確かめるセンサーは無い。見解：今のモデルは、この2つの方法を指示なしで知っている | 「新しい振る舞いは失敗するテストから始める」の1行は残す。forkは廃止する。リポジトリに固有のテストの書き方だけを `AGENTS.md` に書く |
| UIの指針 | `DESIGN.md`、`PRODUCT.md`、`frontend-design`、Impeccable、Expoのスキル | 簡素化 | 事実：`frontend-design` は9月には予備で、11月に最初の手順になった。Impeccableの書いたものを戻す手順が20行ある。見解：`designmd lint` は良い計算的センサーである。画面を実際に動かして見る検査が流れに無い | `DESIGN.md`、`PRODUCT.md`、`designmd lint` は残す。Impeccableは外すか、製品ごとの任意にする。ネイティブの `/verify` と `/run` で、画面を動かして確かめる |
| `uskn-notify`、`cleanup`、`set-workspace-theme` | 読み上げ通知（1,046行）と端末の道具 | 分離 | 見解：エージェントの作法ではなく、端末の構成である。ADR-0006でdotfilesから移した | 別のプラグインかdotfilesに置く |
| `onboard-harness`、`onboard-check`、`doctor` | 製品リポジトリへの導入と、状態の検査 | 簡素化 | 見解：リポジトリに求めるものが `AGENTS.md` と `verify` だけになれば、導入はテンプレートの写しで済む | テンプレートと短い `doctor` |

## 3. 構造的な問題

### 3.1 自己保守の比率

- 事実：97日間で236コミット、46個の変更があった。月ごとのコミットは123、61、40、12である。
- 事実：初期構築の15個を除く31個の内訳は、下の表のとおりである。
- 事実：ワークフローの機能7個のうち4個（`archive-push`、`no-grilling`、`ok`、`archive-on-integrate`）は、仕様の流れ自体の手間を減らすためのものである。
- 事実：READMEによると、製品への導入はmonolithがマージ済みで、uskn75-kbはPRが開いたままである。
- 見解：31個のうち24個（77%）が、ハーネス自身の維持に使われた。製品の価値に結びつく変更は少ない。

| 初期構築より後の変更の分類 | 個数 |
|---|---|
| 境界とsandbox | 7 |
| 後に廃止した仕組み（journal、spec-pr、uskn-loop） | 6 |
| Claude Codeとモデルへの追従 | 6 |
| 配布と設定 | 4 |
| 不具合修正 | 1 |
| ワークフローの機能 | 7 |

### 3.2 足して外した仕組み

- セッションjournal：追加は2026-09-05、廃止は09-25である。hook 3本とスキル2つを消した（ADR-0004）。
- `nessun-dorma`、`using-git-worktrees`、`verification-before-completion`、`pre-merge`：追加は09-05、廃止は09-25である。ネイティブの `/goal` とworktreeが代わった。
- リポジトリごとの `CLAUDE.md`：廃止は09-25である。Claude Codeが `AGENTS.md` を読むようになった（ADR-0003）。
- `/allow-repo` スキル：廃止は10-24である。ネイティブの `/add-dir` へ統合した（ADR-0010）。
- `spec-pr` と `uskn-loop`（約1,400行）：追加は10-01、廃止は11-26である。段階1のまま使われなかった（変更 `retire-uskn-loop` のproposal）。
- 見解：Claude Codeの進む方向と重なる自作の仕組みは、3週から8週で不要になっている。再設計では、四半期以内のネイティブ化が見込まれるものを作らない。

### 3.3 ネイティブ機能との重複と衝突

- 事実：ユーザー層の `verify` スキルが、ネイティブの `/verify` を置き換えている。
- 事実：bash-guardの注意書きは、システムプロンプトのsandboxの案内と同じ内容を足している。このセッションの最初のBashでも両方が届いた。
- 事実：`commit` のCo-Authored-By、既定ブランチでのブランチ作成、worktree、`/goal`、auto memoryは、ネイティブが持つ。
- 見解：`audit` と `/code-review`、`push`・`pr` と `/ship`・`/steward`、インストーラとプラグインのmarketplaceは、役割が重なる。

### 3.4 文書の量と記録の重複

- 事実：追跡ファイル655個のうち483個（74%）が `openspec/` にある。
- 事実：main specsは47能力、376要件、709シナリオ、5,137行である。対象のコードは、hookとインストーラで約3,400行である。
- 事実：1つの警告を無視するだけの変更 `ignore-plugin-bin-warning` も、grilling、proposal、spec、tasksを作った。
- 事実：1つの決定が、grilling.mdの表、design.md、ADR、specの最大4か所に書かれる。
- 見解：specの多くはスキル（プロンプト）の振る舞いを書いている。そのシナリオはテストで確かめられない。

### 3.5 sandboxと境界の複雑さ

- 事実：ADR 15本のうち6本（0009から0013、0015）がsandboxと境界を扱う。5週間で6本を書いた。ADR-0009の決定は、1日後（決定7）と3日後（決定3と4）に差し替えた。
- 事実：bash-guardのテストは46件、名前に閉じた環境を含むテストは50件ある。インストーラには、閉じた環境に関わる行が112行ある。
- 事実：ADR-0012は、sandboxを外す呼び出しが6日間で846回（17%）あったと記録している。
- 事実：守りは「別リポジトリを誤って書き換えない」から始まった。その後、「エージェントが許可ファイルやverify gateの状態を書き換えない」「rootの持ち物の印で環境を決める」まで広がった。一方で、mainにはブランチ保護が無い。
- 見解：脅威の想定が、協力的なモデルの誤操作から、敵対的なエージェントへ移った。安くて強い守り（ブランチ保護、CIの必須チェック）より先に、高価な守りを作っている。

### 3.6 主な開発の経路でハーネスが働かない

- 事実：ADR-0016は、多くの開発がswitchboardで進むと書く。switchboardの `claude -p` はユーザー層の設定を読まないので、ハーネスのhookとスキルは働かない。
- 事実：同じADRの決定4は、無人の実行でも守らせたい決まりをリポジトリの規約に置くと決めた。
- 見解：長く残る接点は、リポジトリの規約（`AGENTS.md`、`make verify`、CI）である。ユーザー層の仕組みを厚くする投資は、主な経路に届かない。「製品リポジトリを軽く保つ」原則と、この決定4は方向が逆である。再設計で、どちらを優先するかを決める必要がある。

### 3.7 移植性の原則が実現していない

- 事実：他ツール向けのアダプタは作られていない。スキルは `context: fork`、`model`、`disable-model-invocation`、プラグインの `bin/` に依存する。
- 事実：hookはbash 3.2とBSDの道具に対応し、jqが無いときの代替を15か所に持つ。
- 見解：中立形式の利点は `AGENTS.md`、`SKILL.md` の形式、`make verify` で得られている。それ以上の中立性は費用だけを生んでいる。

### 3.8 セッションごとの負荷（問題は小さい）

- 事実：常時ロードは、ユーザー層の `CLAUDE.md` が1,977バイト、モデルが起動できる自作スキル17個の説明文が合計2,862バイトである。`<repo-context>` は約15行である。外部スキル7個とOpenSpecのコマンド6個の説明文が加わる。
- 事実：hookの所要時間は、bash-guardが約0.27秒、write-guardが約0.25秒、terms-checkが約0.35秒だった（このセッションのsandboxの中での参考値）。
- 見解：変更 `opus55-prompt-diet` の後、プロンプトの量は問題ではない。負荷は、1つの変更が通るスキルの数にある。`/spec`、grilling、`/opsx:apply`、verify、`/archive-push`、`opsx:archive`、`commit`、`push`、`pr` の9段である。

## 4. 強み

- 検証規約：`make verify` を、hook、CI、スキル、外側のループの共通の接点にしている。CIの `VERIFY_STRICT=1` は、道具が無いときに検査が通ってしまう事故を防ぐ。
- 計算的センサーを優先する考え方：hookの契約（常に終了コード0、見逃しを誤検知より優先、環境変数で一時的に飛ばせる）が一貫している。
- 決定の規律：ADRが退けた案と理由を残している。費用の実測（`commit` の中央値0.91ドル）、sandboxの失敗の集計、実機での確認が、決定の根拠になっている。
- 廃止する習慣：journal、uskn-loop、不要なスキルを、理由を残して消している。
- grillingの面談：事実はエージェントが調べ、決定はユーザーが行う。記録には、ユーザーが推奨と違う案を選んだ例が残っている（変更 `retire-uskn-loop` のQ1、Q2、Q4）。
- プロンプトの衛生：常時ロードの上限をテストで守る。説明文は200字以内にし、ユーザーだけが起動するスキルは一覧から外す。指示は肯定形で書く。
- 日本語の文章の基準：textlintと、具体的な書き換えの規則と、読み返しの問いがある。ネイティブに代わりが無い。
- 境界の規則：別リポジトリへの変更は、スクラッチパッドの別クローンからのPRで渡す。許可の入口はユーザーの `/add-dir` の1つである。
- `uskn-diff-check`：テストの削除とskipの追加を、差分から決定的に検出する。
- 外部のプロンプトをSHAとsha256でピンする姿勢。
- ADR-0016の境界：ハーネスと外側のループの接点を、リポジトリの規約だけにした。

## 付録：Claude Codeのネイティブ機能との重なり

| ネイティブ機能 | 重なるハーネスの要素 | 確度 |
|---|---|---|
| `AGENTS.md` の読み込み | ADR-0003で採用済み | 確認済み（このセッション） |
| sandbox、コマンドごとの接続先の許可、設定とスキルの書き込み保護 | sandboxの設定、bash-guardの注意書き | 確認済み（このセッション） |
| auto modeのclassifier | 別リポジトリへの操作の判断 | 確認済み。判断の精度は未確認 |
| `/verify`（アプリを動かして確かめる）、commitの直前の呼び出し | `verify` スキル | 確認済み（Bashツールの説明と変更の記録） |
| `/code-review`、`/simplify`、`/security-review` | `audit` | 確認済み（スキル一覧） |
| `/ship`、`/steward` | `commit`、`push`、`pr`、`fix-ci` | 存在は確認済み。GitLabでの動作は未確認 |
| subagentのモデルとeffortの指定、worktreeの隔離 | `context: fork` のスキル、廃止済みのworktreeスキル | 確認済み（Agentツール） |
| Workflowツール、`/loop`、スケジュール実行 | 廃止済みのuskn-loop | 存在は確認済み。エージェントでユーザーのhookが動くかは未確認（ADR-0007の追記） |
| `/goal` | 廃止済みの `nessun-dorma` | リポジトリの記録による |
| auto memory | 廃止済みのjournal | リポジトリの記録による |
| プラグイン（スキル、hook、`bin/`、agent）とmarketplace | インストーラのsymlink | 存在は確認済み。設定断片を配れるかは未確認 |
| `claude plugin eval`、`/skill-doctor` | スキルの文面を調べるbats | 存在は確認済み。書式は未確認 |
| プッシュ通知の設定 | `uskn-notify` | 設定キーの存在だけ確認 |
| hookの `if`、`DirectoryAdded` | 採用済み | 確認済み |

## 付録：数値の出所

- 行数とファイル数：`git ls-files` と `wc -l`（2026-12-10、HEAD `1728c20`）。
- テストの件数：`plugins/uskn-harness/hooks/tests/` と `bin/tests/` の `@test` の行。
- 変更の分類：`openspec/changes/archive/` の45個と `openspec/changes/retire-uskn-loop/` を、proposalのWhyで評価者が分類した。分類は見解を含む。
- sandboxの回数：`docs/adr/0012-sandbox-rules-revisit.md` の文脈の節。
- hookの所要時間：各スクリプトに見本の入力を5回渡した平均。sandboxの中での値なので、実際より遅い可能性がある。
