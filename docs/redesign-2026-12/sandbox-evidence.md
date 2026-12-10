# sandboxの制約の証拠（2026-12-11）

対象はブランチ `explore/harness-redesign`（HEADは `1728c20`）である。リポジトリのファイルは変更していない。
所有者の発言は「sandboxは制約がデフォルトではまだ強くて困るケースが多い。ユースケースに応じて制約の強さを規定したい」である。
この文書は、用途ごとの制約の強さを設計する後続のエージェントに、リポジトリの中の証拠を渡す。
用途ごとに選ぶsandboxと権限の組を、この文書では「段階」と呼ぶ。用語集 `openspec/glossary.yml` には無い語である。
段階そのものは設計しない。

## 読み方

- 「事実」は、リポジトリのファイル、記録、公式文書、実行したコマンドの出力で裏付けた内容である。「見解」は筆者の判断である。
- 公式文書は、`code.claude.com/docs` の原文を2026-12-11に取得して読んだ（一次）。文書は2.1.341（2026-12-09）までの版を記述する。
- この端末のClaude Codeは2.1.332（2026-11-25）である（`claude --version` の出力）。文書の記述のうち2.1.333以降のものは、この端末には当てはまらない。
- 「未確認」は確かめられなかったことを示す。推測で埋めていない。
- 設定の合成は、インストーラの関数 `settings_compose`（`bin/uskn-harness` 379〜402行）を、端末別設定なしで実行して得た。
- 合成の写しと、hookの試験の入力は、scratchpadの `sandbox-evidence-work/` にある。

## 0. 要点

1. 事実：記録に残る実害は、2026-09-05の1件だけである。作業ディレクトリの外のプロジェクトを直接編集した件で、詳細は記録に無い。出典は `openspec/changes/archive/2026-09-05-cross-repo-guard/proposal.md` である。
2. 事実：許可ファイルとverify gateの状態の保護は、監査が見つけた穴への備えである（変更 `fix-hook-bugs`、`hook-native-features`）。閉じた環境の仕組みは、設計の議論で想定した脅威への備えである（ADR-0015）。どれも実際の事象から生まれていない。
3. 事実：摩擦の記録は多い。2026-10-26から10-31に、sandboxの中のBashが4,887回、sandboxを外す指定が846回あった（ADR-0012）。原因が分かる失敗は計107回である。記録は、一度失敗した後に中で動くコマンドまで外で実行し続けたことも原因に挙げる。
4. 事実：bash-guardの「複合コマンドはsandboxの中で動く」という前提は、2.1.332では一部が誤りである。すべてが `git` から成る複合コマンドは、sandboxの外で動いた（1.3の実験）。それでもbash-guardは、この形の `git fetch` と `git checkout` を拒否する。
5. 事実：bash-guardは、`dangerouslyDisableSandbox: true` の付いた `git -C <クローン> push` も拒否する。サブエージェントは呼び出しごとに作業ディレクトリが戻るため、scratchpadのクローンからpushする通常の形が無い（2.2のB8）。
6. 事実：管理者の環境の既定は、製品の開発に要る操作の一部を拒否する。macOSでは、開発サーバーのポートを開けない（`allowLocalBinding` が未設定）。iOS SimulatorとPlaywrightに要るXPCのサービスも通らない（`allowMachLookup` が未設定）。この2つは記録に無く、公式文書からの予測である。
7. 事実：Claude Codeのsandboxの意味は、ハーネスが採用した後の7週間で何度も変わった（1.6）。2.1.325（2026-11-13）は、sandboxの中のコマンドの自動承認を既定で無効にした。ハーネスはこのキー `sandbox.autoAllowBashIfSandboxed` を持たない。
8. 見解：段階の軸は「信頼できない内容があるか」「人が見ているか」「何を失いうるか」の3つで足りる。全段に残す不変条件として証拠が支えるのは3つである。別リポジトリへ直接書かない、エージェントが自分の制限を緩めない、緩めるのは人の操作に限る。

## 1. 実効の既定値

### 1.1 層の構成

設定は次の順に重なる。後の層の値が前の層を上書きする。

| 順 | 層 | 置き場 | 管理者の環境 | 閉じた環境 |
|---|---|---|---|---|
| 1 | Claude Codeの既定 | 版による | 適用 | 適用 |
| 2 | 共通の設定断片 | `templates/user/settings.json` | 適用 | 適用 |
| 3 | 環境の種類別の設定断片 | `settings-admin.json` / `settings-confined.json` | admin | confined |
| 4 | OS別の設定断片 | `settings-linux.json` / `settings-darwin.json`（空） | 適用 | 適用 |
| 5 | 端末別設定 | `~/.config/uskn-harness/settings.json` | そのまま重ねる | sandboxを緩めるキーを外してから重ねる |
| 6 | 端末の土台の最低線 | `--settings`（このリポジトリの外） | 無し | 有り（中身は未確認） |
| 7 | hook | `plugins/uskn-harness/hooks/hooks.json` | 適用 | 規則が一部違う |

- 事実：集合として扱う配列は7つある（`bin/uskn-harness` 305〜307行）。`permissions` の `allow`、`deny`、`ask`、`additionalDirectories` の4つと、sandboxの3つである。
- 事実：sandboxの3つは、`excludedCommands`、`filesystem.allowWrite`、`network.allowedDomains` である。後の層は要素を足せるが、消せない（`docs/setup-new-machine.md` 78行）。
- 事実：閉じた環境の合成は、端末別設定からsandboxを緩めるキーを外してから重ねる（`bin/uskn-harness` 353〜362行）。外すキーは次のとおり。
    - `sandbox.excludedCommands` と `sandbox.allowUnsandboxedCommands` を外す。
    - `sandbox.network.allowedDomains` と `sandbox.network.allowAllUnixSockets` を外す。
    - `sandbox.filesystem.allowWrite` と `permissions.defaultMode` を外す。
    - 値が `false` の `sandbox.failIfUnavailable` と `sandbox.enabled` を外す。
    - `permissions.allow` の要素のうち、`WebFetch` だけのものと、`*` を含む `WebFetch(domain:...)` を外す。
- 事実：この端末には端末別設定が無い。環境の印 `.uskn-environment` も無いので、管理者の環境である。

### 1.2 項目ごとの値

閉じた環境は、macOSだけが対象である（ADR-0015）。Linuxの閉じた環境の合成も作れるが、hookはリポジトリのコードを動かさず、doctorは `fail` を出す。

| 項目 | 管理者の環境（macOS） | 管理者の環境（Linux） | 閉じた環境 |
|---|---|---|---|
| `sandbox.enabled` | `true` | `true`（`bwrap` と `socat` が要る） | `true` |
| `failIfUnavailable` | `false`。起動できなければ、1回知らせた後にsandbox無しで動く（2.1.328以降） | 同じ。doctorも `warn` を出す | `true`。起動しない |
| `allowUnsandboxedCommands` | `true`。外す再実行はclassifierが判定する | `true` | `false`。外す指定を無視する |
| `autoAllowBashIfSandboxed` | 未設定。2.1.325以降の既定は `false` | 同じ | 同じ |
| 書ける場所 | 作業ディレクトリ、一時ディレクトリ、追加ディレクトリ（`/tmp`、`/add-dir`）、`~/.cache`、`~/.npm`、`~/.local/state`、`~/.local/share/mise`、`~/.local/share/pnpm` | 同じ | miseとpnpmの置き場を除いた同じ一覧 |
| 書けない場所 | `~/.local/state/uskn-harness` と、Claude Codeの保護パス | 同じ | 同じ |
| 読めない場所 | ハーネスは設定しない。このセッションで見えた拒否は、Claude Code自身の内部ファイルなどだけ | 同じ | 同じ。印の `secrets` はhookの規則だけが使う |
| 接続先 | `WebFetch(domain:*)` で全ホスト。端末自身のアドレスに解決される名前は拒否 | 同じ | 許可なし。最低線が決める（未確認） |
| Unixソケット | `allowAllUnixSockets: true` | 同じ | 許可なし |
| ポートを開く | 不可（`allowLocalBinding` 未設定） | コマンドごとに専用のlocalhost。ホストのサーバーへは届かない | 不可 |
| 外に出す道具 | 10個 | 10個 | 0個 |
| `permissions.allow` | 30個 | 36個 | 29個（`Edit` と `Write` を含む） |
| `ask` と `deny` | 無し | 無し | 無し |
| 権限モード | `auto` | `auto` | 未設定。`CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` のある `-p` ではdefaultに戻った（2026-11-25の観測） |
| `remoteControlAtStartup` | `true` | `true` | 無し |

外に出す10個は、`templates/user/settings-admin.json` の `excludedCommands` にある。
gitとホスティングの道具は `git`、`gh`、`glab` で、ハーネスの道具は `uskn-harness` と `chezmoi` である。
残りは `docker`、`mise`、`claude`、`ssh`、`scp` である。

各項目の根拠は次のとおり。

- 事実：書ける場所の既定は、作業ディレクトリ、ユーザーごとの一時ディレクトリ、追加ディレクトリである（公式文書sandboxingの「What the sandbox restricts」）。
- 事実：このセッションの一時ディレクトリは `/tmp/claude-501` だった。`permissions.additionalDirectories` の `/tmp` は共通の設定断片が足す。
- 事実：保護パスは、Claude Codeが設定とコードを読み込むファイルである（sandboxingの「Protected paths」）。`.claude` の設定ファイルと、`skills`、`agents`、`commands`、`hooks` を含む。
- 事実：作業ディレクトリの `.bashrc`、`.zshrc`、`.gitconfig`、`.git/config`、`.git/hooks` と、`.mcp.json` も保護パスである。`~/.claude` の大半も含む。`allowWrite` で覆っても保護は残る。
- 事実：認証情報の置き場（`~/.ssh`、`~/.aws`、`~/.gnupg` など）を既定で隠す機能は、2.1.341からである。出典はsandboxingの「Credentials hidden by default」とchangelogである。
- 事実：この端末の2.1.332では、sandboxの中のコマンドが上の置き場を読める。
- 事実：`WebFetch(domain:*)` の素の `*` は、sandboxの接続先にも全ホストの許可として加わる（sandboxingの「Network isolation」。2.1.186以降）。ハーネスは2026-10-24に、Bashから全ホストへ接続できることを実機で確かめた（変更 `adopt-bash-sandbox` のdesign.md）。
- 事実：プロキシの環境変数を読まない道具（素の `ssh`、多くのDBのドライバ）は、許可したホストにも接続できない（sandboxingの「Network isolation」）。
- 事実：macOSでは、`allowLocalBinding` が `false` のとき、sandboxの中のコマンドはポートを開けない。localhostのサーバーへも直接接続できない。既定は `false` である（settings-referenceの `sandbox.network.allowLocalBinding`）。
- 事実：LinuxとWSL2では、コマンドごとに専用のloopbackを持つ。ホストで動くサーバーには届かず、`allowLocalBinding` は意味を持たない（同じ項）。
- 事実：`autoAllowBashIfSandboxed` が `false` のとき、sandboxの中のコマンドも通常の権限の流れを通る。auto modeでは、読み取り専用とallowルールに当たるもの以外をclassifierが判定する（settings-referenceの同キー、permission-modesの判定順）。

この端末で観測した値は次のとおり。

- 事実：liveの `~/.claude/settings.json` の `excludedCommands` は11個で、廃止した `uskn-loop *` が残っていた。設定断片は10個である。
- 見解：2026-11-26に `uskn-loop *` を外した後、この端末でsyncを実行していない。
- 事実：sandboxの中のコマンドでは、環境変数 `SANDBOX_RUNTIME` が `1` だった。
- 事実：sandboxの中のコマンドの実行中に、リポジトリの直下に0バイトの仮ファイルは無かった（macOS）。公式文書は、仮ファイルをLinuxとWSL2の動作として書く（sandboxingの「0-byte read-only files appear in your project」）。

### 1.3 「外に出す」の実際

公式文書の記述（settings-referenceの `sandbox.excludedCommands`、sandboxingの同名の節）は次のとおり。

- 事実：外に出したコマンドは、ファイルの制限とプロキシを受けずに、利用者の全権限で動く。文書は、外に出すことを利便のための機能と呼び、セキュリティの境界ではないと書く。
- 事実：呼び出しの中のすべてのコマンドがパターンに当たるときだけ、その呼び出しが外に出る。2.1.314（2026-10-30）が、設定の説明をこの意味に直した。
- 事実：パターンに当たっても中に残る形がある。`cd`、`pushd`、`popd`、リダイレクト、コマンド置換、サブシェル、`if` などの制御の構文を含む呼び出しである。先頭の `sudo`、`eval`、`xargs` と、変数から来るコマンド名も中に残る。
- 事実：絶対パス、`~` で始まるパス、`..` を含むパスを指す `git clone`、`git init`、`git worktree add` も中に残る。`git -C` を付けた呼び出しも中に残る（sandboxingの「git over SSH fails」）。
- 事実：照合は呼び出しの文字列に対して行う。スクリプトや `make` の中で起動した `docker` は当たらない。
- 事実：外に出したコマンドも権限の流れを通る。読み取り専用のコマンドとallowルールに当たるコマンドは、確認なしで動く。auto modeでは、それ以外をclassifierが判定する。
- 事実：最低線が `--settings` で `allowUnsandboxedCommands: false` を固定すると、sandboxは管理者必須の状態になる。この状態では、リポジトリの `.claude/settings*.json` の `excludedCommands` は無視される。ユーザー層の `~/.claude/settings.json` の値は残る。出典はsandboxingの「Repository settings under an admin-required sandbox」である。ハーネスはこれを2026-11-25に実機で確かめた（ADR-0015）。

このセッションで、`SANDBOX_RUNTIME` を出力するgitの呼び出しを4つ実行した（macOS、2.1.332）。

| 呼び出しの形 | 結果 | 判定 |
|---|---|---|
| `git log -1 --format=...`（単独） | `SANDBOX_RUNTIME` が空。`TMPDIR` は利用者の一時ディレクトリ | 外 |
| `git log ... && git log ...`（すべて `git`） | 同じ | 外 |
| `git log ... \| cat` | `SANDBOX_RUNTIME=1` | 中 |
| `git -C <リポジトリ> log ...` | `SANDBOX_RUNTIME=1`、`TMPDIR=/tmp/claude-501` | 中 |

- 事実：すべてが `git` から成る複合コマンドは外で動いた。bash-guardの前提「1つの単純なコマンドだけが外に出る」（`bash-guard.sh` 551行の拒否の文）と食い違う。
- 事実：共通の設定断片のallowには、`Bash(git *)`、`Bash(gh repo *)`、`Bash(glab api *)`、`Bash(glab variable *)` がある。
- 事実：auto modeでは、allowルールに当たる呼び出しは、classifierを通らずに決まる。出典はpermission-modesの「How the classifier evaluates actions」である。
- 事実：auto modeが一時的に止めるallowルールは、任意のコードを実行しうるものである。文書の例は `Bash(*)` とインタープリタの接頭辞である（settings-referenceの `autoMode.classifyAllShell`）。
- 未確認：`Bash(git *)` がこの止められるルールに含まれるか。
- 見解：ADR-0011は「外に出した道具の安全は、bash-guardとclassifierが受け持つ」と書く。上の4つのallowルールが有効なら、これらの呼び出しはclassifierを通らない。

### 1.4 hookが足すもの

bash-guard（`plugins/uskn-harness/hooks/scripts/bash-guard.sh`、578行、テスト46件）の規則は次の9つである。

| 番号 | 規則 | 種類 | 導入 | 由来 |
|---|---|---|---|---|
| 1 | `chezmoi apply`、`add`、`update`、`edit`、`re-add`、`merge` を拒否する。chezmoiのsourceが `/add-dir` されていれば通す | 拒否 | 2026-09-05、09-25 | 利用者の要件 |
| 2 | ルートの外のリポジトリへのgitの書き込みを拒否する。`-C`、`--git-dir`、`--work-tree`、`GIT_DIR`、`cd`、`pushd` を追う | 拒否 | 2026-09-05 | 利用者の要件 |
| 3 | セッションの許可ファイルを名指すコマンドと書くコマンドを拒否する。読み取りも拒否する | 拒否 | 2026-09-25 | 監査 |
| 4 | verify gateの状態を名指す、書く、消すコマンドを拒否する | 拒否 | 2026-09-25 | 監査 |
| 5 | 外に出すはずの道具が中に残る形で、中で失敗すると分かっているものを拒否する | 拒否 | 2026-11-01（ADR-0012） | 摩擦 |
| 6 | 未archiveの変更を持つ統合の操作を拒否する | 拒否 | 2026-11-03（ADR-0014） | 事象（PR #16、#18） |
| 7 | 閉じた環境で `git push`、`gh pr create`、`glab mr create` を拒否する | 拒否 | 2026-11-25（ADR-0015） | 設計（Q20） |
| 8 | 外に出すはずの道具が中に残る形を知らせる。1セッションに1回だけ | 知らせ | 2026-10-26（ADR-0011） | 摩擦 |
| 9 | `dangerouslyDisableSandbox: true` の呼び出しのたびに、外すのは制限で失敗したときだけだと知らせる | 知らせ | 2026-11-01（ADR-0012） | 摩擦（習慣） |

規則5の対象は、gitの10の下位コマンドと5つの道具である（47〜48行）。
下位コマンドは `push`、`fetch`、`pull`、`clone`、`switch`、`checkout`、`branch`、`config`、`remote`、`submodule` である。
道具は `glab`、`docker`、`ssh`、`scp`、`claude` である。
場所を動かす選択肢の付いたgitは、呼び出しの先頭にあっても、sandboxの中で動くものとして扱う（51行）。
その選択肢は `-C`、`-c`、`--git-dir`、`--work-tree`、`--config-env`、`--exec-path` である。
複合かどうかは、演算子が1つでもあるかで判定する（549行）。

ほかのhookが足すものは次のとおり。

- 事実：write-guard（24行、テスト14件）は、Write、Edit、NotebookEditのルートの外への書き込みを拒否する。ルートは `CLAUDE_PROJECT_DIR` と、cwdの同じリポジトリのcheckoutである（`lib/common.sh` 182〜195行）。
- 事実：write-guardが固定で許す場所は、`/tmp`、`$TMPDIR`、ハーネスの状態ディレクトリである（`lib/common.sh` 241〜255行）。ほかに `CLAUDE_PLUGIN_DATA` と `~/.claude/projects/*/memory` を許す。
- 事実：許可ファイルとverify gateの状態は、どの許可があっても拒否する。
- 事実：DirectoryAdded hook（`directory-added.sh`、17行）は、`/add-dir` で足したディレクトリを `allow-repo.sh` でセッションの許可ファイルに書く。起動時の `--add-dir` と、`/permissions` のWorkspaceのタブで足したものは書かない（ADR-0010）。
- 事実：管理者の環境のverify gateは、検証規約（`make verify-fast` など）をsandboxの外で実行する。根拠は `verify-gate.sh` 68行で、管理者の環境では `run_prefix` が空である。
- 事実：textlint-checkは、リポジトリの `.textlintrc*` を読み、textlintをsandboxの外で実行する。
- 事実：閉じた環境では、この3種類（検証規約、textlint、hookが実行するgit）を `sandbox-exec` の規則 `lib/confined.sb` の中で実行する。
- 事実：規則が許す書き込み先は、リポジトリのルート、共有の `.git`、一時ディレクトリ、`~/.cache`、`~/.npm`、`~/Library/Caches`、`/dev/null` などである。規則は、印の `secrets` の下の読み書きと、`localhost` 以外への接続を禁じる（`confined.sb` 1〜32行）。
- 事実：閉じた環境のhookのPATHは、共有の置き場の `bin/` だけを先頭に足す。管理者の環境は、miseのshimsと `~/.local/bin` を先頭に足す（`lib/common.sh` 123〜127行）。

### 1.5 sandboxの外で動くもの

- 事実：組み込みのファイルとWebのツール（Read、Edit、Write、WebFetch、WebSearch）は、権限ルールに従う。sandboxの対象ではない（sandboxingの「What runs outside the sandbox」）。
- 事実：command hook、ローカルのMCPサーバー、プラグインのmonitor、LSPサーバー、status lineのコマンドは、利用者の全権限で動く（同じ節）。
- 事実：このハーネスのhookは5イベントに9本ある（`hooks.json`）。管理者の環境では、そのうちverify gateとtextlint-checkが、リポジトリの中のコード（Makefile、textlintの設定）を実行する。
- 事実：外に出す10個の道具と、`dangerouslyDisableSandbox` による再実行は、sandboxの外で動く。
- 事実：利用者が `!` で打つコマンドも、多くのセッションでsandboxの外で動く（sandboxingの同じ節）。
- 事実：ハーネスの設定断片はMCPサーバーを設定しない。

### 1.6 採用の後のClaude Codeの変更

ハーネスがsandboxを採用したのは2026-10-23で、確認した版は2.1.296である（ADR-0009）。
その後のchangelogのうち、この文書の論点に関わる変更は次のとおり。2.1.333以降は、この端末の2.1.332に入っていない。

| 版と日付 | 変更 | ハーネスへの関わり |
|---|---|---|
| 2.1.309（10-22） | sandboxを起動できないとき、外に出したコマンドが書ける一覧の場所へ書く前に確認する | `failIfUnavailable: false` の端末の動作が変わった |
| 2.1.314（10-30） | `excludedCommands` の説明を「呼び出しのすべてのコマンドが当たる必要がある」に直した | bash-guardの規則5の前提と食い違う |
| 2.1.319（11-06） | sandboxが有効なとき、起動した場所より下の `.claude/skills` は、そこで起動するか `/cd` したときだけ読み込む | 入れ子のリポジトリのスキルの読み込み |
| 2.1.323（11-12） | `git worktree add`、`move`、`remove` はsandboxの中で書き込みに失敗する。`excludedCommands` が名指していないコマンドを外に出す不具合を直した | worktreeの作業、規則5 |
| 2.1.325（11-13） | sandboxの中のBashも通常の権限の流れを通るのを既定にした。追加ディレクトリの `.claude` の設定とスキルなどへの書き込みも拒否する | 自動承認の既定、`/add-dir` した別リポジトリの `.claude` |
| 2.1.326（11-16） | ホームの一部の機密のフォルダーに既定で書けなくした。Linuxで仮ファイルが残る不具合を直した | `allowWrite` の一覧、仮ファイルの扱い |
| 2.1.327（11-17） | 外に出すはずのコマンドが中に残ったとき、Claudeがそれを知る | bash-guardの規則8と同じ役割 |
| 2.1.328（11-19） | `failIfUnavailable` が無いとき、sandboxを起動できなければ、次のsandboxの中のコマンドを拒否して知らせる | A14の種類の事象が見えるようになった |
| 2.1.341（12-09） | sandboxの中のコマンドは、保存されたSSHやクラウドのログイン情報を既定で読めない | 2.4のD8 |

- 見解：採用から7週間で、ハーネスの前提に関わる変更が少なくとも9回あった。sandboxの規則を写したコードは、版ごとに見直しが要る。

## 2. 摩擦の目録

### 2.1 sandbox自体が止めた作業

| 番号 | 日付と端末 | 止まった作業 | 原因 | 根拠 | 足した回避策 |
|---|---|---|---|---|---|
| A1 | 2026-10-24、Ubuntu 24.04、2.1.296 | sandboxの中のBashのすべて | AppArmorが `bwrap` のユーザー名前空間を拒否した | `adopt-bash-sandbox` のdesign.md | 自作のAppArmorのプロファイル。rootが要る |
| A2 | 2026-10-24 | `npx` | `~/.npm` に書けない | 同じ | `allowWrite` に `~/.npm` |
| A3 | 2026-10-24 | 同じ端末で動かすGitLabへの接続 | 端末自身のアドレスに解決される名前をプロキシが拒否した。2.1.296では `allowedDomains` に足しても通らず、11-01の確認では通った | 同じ、ADR-0009、ADR-0012 | 当初は外での再実行。11-01から `/sandbox-allow-host` |
| A4 | 2026-10-24 | `git switch -c`、`git push -u`、`git branch --set-upstream-to` | 作業ディレクトリの `.git/config` は保護パス | 同じ | gitの6つの下位コマンドを外へ。10-26から `git *` |
| A5 | 2026-10-24 | `cd <dir> && uskn-harness sync` | 呼び出しの全体が当たらないと外に出ない | 同じ | 単独で実行する。bash-guardの規則5と8 |
| A6 | 2026-10-24 | 入れ子の `claude -p` | 外側のsandboxに閉じ込められる | 同じ、ADR-0011 | `claude *` を外へ |
| A7 | 2026-10-24、Linux | `git add -A` | 仮ファイル（`.bashrc` など）を足そうとして失敗した | 同じ | `git add <paths>`（commitスキル） |
| A8 | 2026-10-25 | `gh run view --log-failed` | `~/.cache/gh` に書けない | コミット `3d12ef7` | `allowWrite`。後に `~/.cache` |
| A9 | 2026-10-25 | 手元のterms-checkが通り、CIで失敗した | 仮ファイルを実在の名前と数えた | 同じ、ADR-0011決定7 | 通常のファイルとディレクトリだけを数える |
| A10 | 2026-10-26〜31 | 846回の外す指定 | Unixソケット39回、仮ファイルの読み取り28回、ルートの外への書き込み20回、`.git/config` 12回、端末自身のホスト8回 | ADR-0012、`sandbox-rules-revisit` のgrilling.md | `allowAllUnixSockets`、`/sandbox-allow-host`、bash-guardの規則5と9、仮ファイルの除外 |
| A11 | 2026-10-26〜31 | 中で動く `sed -i` や `python3 -` まで外で実行した。要約の後も続いた | 一度失敗した後の習慣 | 同じ | bash-guardの規則9。効果は測っていない |
| A12 | 2026-11-01 | verify gateとverify-fastが、仮ファイルを変更と数えた | 仮ファイル | コミット `980fe77` | 形で見分ける関数 `is_placeholder` |
| A13 | 2026-11-01 | `git -C <dir> push -u` | `-C` があると外に出ない | コミット `d9a1a35` | 場所を動かす選択肢の扱い（規則5） |
| A14 | 2026-11-02、Ubuntu 26.04 | sandboxの中のBashのすべて。doctorは `ok` を返した | `bwrap-userns-restrict` が入れ子の名前空間を拒否した | ADR-0013、issue #17 | `bwrap-userns-restrict` を外す（root）。doctorが入れ子を試す |
| A15 | 2026-11-01の後回し | 製品リポジトリの検証が仮ファイル（`.bash_profile`）を開いて失敗した | 仮ファイル | `sandbox-rules-revisit` のgrilling.md | 製品の側で直す。対応の記録は無い |

A10の数値の扱いは次のとおり。

- 事実：846回のうち546回は、switchboardの1つのセッションに集中していた（grilling.md）。
- 事実：原因が分かる失敗の合計は107回である。外す指定846回の13%にあたる。
- 事実：外す指定846回は、sandboxの中の4,887回の17%、両者の和5,733回の15%にあたる。
- 見解：失敗の種類（D-Busの `systemctl --user`、`journalctl`、`secret-tool`）はLinuxのものである。集計の大半はLinuxの端末と見られる。記録は端末を書いていない。

### 2.2 ハーネス自身のガードが止めた作業

| 番号 | 日付 | 止まった作業 | 原因 | 根拠 | 回避策と現状 |
|---|---|---|---|---|---|
| B1 | 2026-09-25 | worktreeに入ったセッションの、自分の作業場所への書き込み | ルートが `CLAUDE_PROJECT_DIR` だけだった | `hook-native-features` のproposal.md | ルートにcwdの同じリポジトリのcheckoutを足した |
| B2 | 2026-09-25 | sedの式などをパスと誤認した拒否 | 正規表現での判定 | `fix-hook-bugs`、コミット `dca3338` | awkの字句解析に書き直した |
| B3 | 2026-10-24 | 利用者が `/allow-repo` と `/add-dir` の2つを打つ手間 | write-guardとsandboxの許可の入口が別 | ADR-0010 | DirectoryAdded hookで1つにした |
| B4 | ADR-0010の結果 | `/add-dir` の直後の書き込みが、記録の前に拒否されうる | Claude Codeはhookの終わりを待たない | ADR-0010 | 受け入れた。`/permissions` で足したディレクトリは今も記録されない |
| B5 | 2026-11-25 | 同じ知らせが何度も文脈に入る | 規則8 | `adapt-for-trellis-host` のQ7 | 1セッションに1回にした |
| B6 | 2026-12-11 | `git checkout` と `claude --version` を含む複合コマンド | 規則5 | 課題文の観測。下のプローブで再現 | 単独で実行し直す |
| B7 | 2026-12-11 | `git fetch && git status`、`git status && git checkout -b topic` | 規則5の前提（複合は中）が、すべて `git` の複合には当てはまらない | 下のプローブと1.3の実験 | 無し |
| B8 | 2026-12-11 | `dangerouslyDisableSandbox: true` の `git -C <クローン> push` と `cd <クローン> && git push` | 規則5は外す指定を見ない | 下のプローブ | 無し |
| B9 | 2026-12-11 | write-guardが `~/.claude/plans/<name>.md` への書き込みを拒否する | 固定の許可に無い | 下のプローブ。公式文書はplan modeのプランファイルを `~/.claude/plans/` に置く | 無し。plan modeで実際に当たるかは未確認 |
| B10 | 2026-10-26 | エージェントが `uskn-harness sandbox-exclude` を実行しようとした | classifierが、自分の制限を緩める操作として拒否した | コミット `b69215d` | 利用者の確認で完了とみなした |

プローブは、hookのスクリプトに作った入力を渡して出力を見た。状態ディレクトリはscratchpadに向けた（`USKN_STATE_DIR`）。

| 入力のコマンド | `dangerouslyDisableSandbox` | bash-guardの出力 |
|---|---|---|
| `git fetch && git status` | 無し | 拒否 |
| `git status && git checkout -b topic` | 無し | 拒否 |
| `git add -A && git commit -m x` | 無し | 「sandboxの中で動く」の知らせ |
| `cd /tmp && claude --version` | 無し | 拒否 |
| `claude --version \| head -1` | 無し | 拒否 |
| `npm ci && docker compose build` | 無し | 拒否 |
| `git -C <scratchpadのクローン> push -u origin topic` | `false` | 拒否 |
| `git -C <scratchpadのクローン> push -u origin topic` | `true` | 拒否 |
| `cd <scratchpadのクローン> && git push` | `true` | 拒否 |

- 事実：上の表の `git add -A && git commit` の知らせは「中で動く」と書く。1.3の実験では、この形は外で動いた。
- 事実：`claude` を規則5に入れた理由は、入れ子の `claude -p` が外側のsandboxに閉じ込められることである（ADR-0011の文脈）。`claude --version` がsandboxの中で失敗するかは未確認である。
- 事実：サブエージェントのBashは、呼び出しごとに作業ディレクトリが戻る（このセッションのツールの説明）。`cd <クローン>` を単独で実行しても、次の呼び出しに残らない。
- 見解：B8の結果、サブエージェントがscratchpadのクローンからpushする通常の形は無い。利用者の規約「別リポジトリへはscratchpadのクローンからPR」（`templates/user/CLAUDE.md` 7行）と衝突する。
- 事実：write-guardのプローブは、次の4つへの書き込みを拒否した。`~/.claude/settings.json`、`~/.config/uskn-harness/settings.json`、`~/.claude/skills/...`、別のリポジトリである。
- 事実：同じプローブで通したのは、`/private/tmp`、`~/.claude/projects/*/memory`、ルートの下のworktreeである。

### 2.3 閉じた環境の摩擦

| 番号 | 内容 | 根拠 |
|---|---|---|
| C1 | uskn-loopとswitchboardは閉じた環境で動かない。`CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` があると、`-p` の権限モードがdefaultに戻るため | ADR-0015 |
| C2 | 無人の実行は、`/add-dir` を前提にした拒否で止まる。ハーネスは別の手段を用意しない | ADR-0015、`docs/setup-new-machine.md` 240行 |
| C3 | セッションはローカルのcommitまで。pushとPRは外側が行う | ADR-0015、bash-guardの規則7 |
| C4 | Linuxでは、hookがリポジトリのコードを動かさず、検証されない | ADR-0015 |
| C5 | hookの規則の外（`~/.gradle` など）へ書く検証規約は失敗する | `tighten-confined-hook-writes` のdesign.md |
| C6 | 実機の確認の13.4（閉じた環境のsyncとdoctor）と13.5（`claude -p` の書き込み）は、archiveの手順で完了とみなした | `adapt-for-trellis-host` のtasks.md 128〜129行 |
| C7 | `localhost` だけを許す規則が実機で意図どおりに働くかは後回し | ADR-0015 |

### 2.4 記録は無いが、公式文書と設定から予測できる摩擦

この節は予測である。どれもリポジトリの記録には無い。

| 番号 | 端末 | 作業 | 理由（公式文書） |
|---|---|---|---|
| D1 | macOS | 開発サーバー、Metro、テスト用サーバーの起動。localhostのDBへの接続 | `allowLocalBinding` が `false` だと、ポートを開けず、localhostへ直接接続できない |
| D2 | macOS | iOS Simulator、Playwright | XPCで通信する道具は `allowMachLookup` にサービスを並べる必要がある。文書はこの2つを例に挙げる |
| D3 | macOS | `open`、`osascript`、ブラウザでの認証 | sandboxはApple Eventsを既定で止める（エラー `-600`） |
| D4 | 両方 | `jest` | `watchman` はsandboxと両立しない。`jest --no-watchman` で避ける |
| D5 | Linux | Chromium、Electron、rootlessのPodman | sandboxの中ではユーザー名前空間を作れない |
| D6 | Linux | ホストで動くDB（dockerのコンテナなど）へのテストからの接続 | コマンドごとのlocalhostはホストに届かない |
| D7 | 両方 | `npx skills add expo/skills -y`（`skills/ui-guidelines/SKILL.md` 40〜41行） | `npx` はsandboxの中に残り、書き先の `.claude/skills` は保護パスである |
| D8 | 両方 | 2.1.341へ更新した後の、sandboxの中の `aws`、`gcloud`、SSHの鍵での署名、GPGの署名 | 認証情報の置き場を既定で隠す |
| D9 | 両方 | sandboxの中の読み取り専用でないコマンドのすべて | 2.1.325から、auto modeではclassifierの判定を待つ。文書は判定ごとに往復が1回増えると書く |
| D10 | 両方 | `git worktree add <絶対パス>` | 2.1.323から、sandboxの中の `git worktree add` は書き込みに失敗する。絶対パスの形は外に出ない |

## 3. 脅威の目録

### 3.1 制限ごとの狙いと事象

| 制限 | 止めたいもの | 実際に起きたか | 根拠 |
|---|---|---|---|
| write-guard | 作業ディレクトリの外のプロジェクトの直接編集 | 起きた。2026-09-05に1件 | `cross-repo-guard` のproposal.md、`docs/proposal-2026-09.md` §11 |
| bash-guardの規則1と2 | 生きたdotfilesと別リポジトリのBashでの書き換え | 記録は無い。利用者の要件 | 同じ §11のQ30 |
| sandbox（ルートの外への書き込み） | スクリプトとビルドの間接の書き込み | 記録は無い。推測の警告が見逃すことが動機 | ADR-0009の文脈 |
| 許可ファイルの保護 | エージェントが自分で境界を解く | 起きていない。監査が見つけた穴 | `fix-hook-bugs` のproposal.md |
| verify gateの状態の保護 | エージェントが検証を迂回する | 起きていない。監査の残課題 | `hook-native-features` のdesign.md |
| `denyWrite` の状態ディレクトリ | 上の2つをBashから行うこと | 同じ | ADR-0009の代替案の表 |
| bash-guardの規則6 | 未archiveのままの統合 | 起きた。PR #16と#18 | ADR-0014 |
| 利用者だけが打つ `/add-dir`、`/sandbox-exclude`、`/sandbox-allow-host` | エージェントが自分で緩める | 試みが1件。classifierが拒否した | コミット `b69215d` |
| 閉じた環境の設定断片と端末別設定の除外 | ユーザー層の値で最低線が緩む | 実機で確かめた（2026-11-25）。攻撃ではなく設定の性質 | ADR-0015 |
| 閉じた環境のhookの規則 | エージェントの書いたコードが、hookを通じてsandboxの外で動く。秘密の読み取りと外への送信 | 起きていない。Q18は監査で見つけた | ADR-0015、`adapt-for-trellis-host` のgrilling.md |
| 規則の書き込みの既定禁止 | 同じ経路でのユーザー層の設定、シェルの設定、LaunchAgentsの書き換え | 起きていない | `tighten-confined-hook-writes` のproposal.md |
| 閉じた環境のpushとPRの拒否 | 閉じた環境からの外部への公開 | 設計の決定（Q20） | ADR-0015 |

bash-guardの規則5、8、9は脅威への備えではない。失敗と再実行の往復を減らすための仕組みである（ADR-0011、ADR-0012）。

### 3.2 実際に起きた事象

1. 2026-09-05：作業ディレクトリの外のプロジェクトを直接編集した。原因は「sandbox検証の副作用」とだけ記録されている。
2. 2026-10-24：sandboxの中の `git switch -c` が、作業ツリーを切り替えた後、HEADを動かさずに止まった。
3. 2026-10-25：仮ファイルのため、terms-checkは手元の実行が通り、CIの実行が失敗した。
4. 2026-10-26：エージェントが自分の制限を緩めるコマンドを実行しようとし、classifierが拒否した。
5. 2026-10-26〜31：外す指定が846回あった。中で動くコマンドまで外で実行した。
6. 2026-11-02：Ubuntu 26.04で、sandboxの中のBashがすべて失敗した。doctorは `ok` を返していた。
7. 2026-11-25：最低線があっても、ユーザー層の `excludedCommands` と `WebFetch(domain:*)` がsandboxを緩めることを確かめた。
8. PR #16と#18が、archiveの無いままマージされた（ADR-0014）。sandboxではなく仕様の流れの事象である。

秘密の漏えい、悪意のあるコード、エージェントによる許可ファイルや状態ファイルの書き換えは、記録に無い。

### 3.3 脅威の想定の変遷

| 日付 | 想定 | 根拠 |
|---|---|---|
| 2026-09-05 | 協力的なモデルの誤り。サブシェルや `eval` による回避は対象外 | `cross-repo-guard` のdesign.mdのNon-Goals |
| 2026-09-25 | エージェントが自分の境界を解き、検証を迂回する | `fix-hook-bugs`、`hook-native-features` |
| 2026-10-23 | 中身を前もって読めない実行の、意図しない間接の書き込み | ADR-0009 |
| 2026-10-26 | 同じ想定のまま範囲を絞る。効果がコマンドの形で決まる道具は外へ | ADR-0011 |
| 2026-11-01 | 非敵対を明記。「わざと抜けるコードは対象でない」 | ADR-0012の結果の節 |
| 2026-11-25 | 敵対的なエージェント。値を書き換える、道具を差し替える、hookにコードを実行させる | ADR-0015、grillingのQ14、Q16、Q18、Q19、Q21 |
| 2026-12-08 | 同じ想定で、hookの書き込みを既定で禁じる | `tighten-confined-hook-writes` |

- 見解：管理者の環境は2026-11-01の非敵対の想定のまま、閉じた環境だけが敵対の想定である。2つの想定が同じコードに同居している。
- 事実：閉じた環境を名前に含むテストは50件、インストーラの関連の行は112行ある（`grep` の数え）。

### 3.4 管理者の環境の既定に残る経路

次の経路は、ADR-0012の非敵対の想定と矛盾しない。敵対の想定を持つ段階では、どれも塞ぐ対象になる。

- 事実：verify gateは、エージェントが編集したMakefileなどを、Stopのたびにsandboxの外で実行する（1.4）。
- 事実：`allowWrite` は `~/.local/share/mise` を含む。管理者の環境のhookは、その下のshimsをPATHの先頭に置いてsandboxの外で動く（`lib/common.sh` 126行）。
- 事実：公式文書は、`$PATH` の実行ファイルの置き場への書き込みを許すと、別の文脈でのコード実行につながると警告する（sandboxingの「Security limitations」）。
- 事実：2.1.332では、sandboxの中のコマンドが `~/.ssh` などを読め、接続先は全ホストである。公式文書は、接続を許す限り読めるデータは漏れうると書く（sandbox-environments）。
- 事実：`allowAllUnixSockets` により、`docker.sock` とD-Busを通じてsandboxを抜けられる。ADR-0012はこれを受け入れた。
- 事実：`failIfUnavailable: false` のLinuxでは、`bwrap` が無いとsandbox無しで動き続ける。2.1.328から、Claude Codeは最初のコマンドの拒否で1回知らせる。ハーネスはdoctorの `warn` で知らせる。
- 未確認：`Bash(git *)` などのallowルールが、auto modeでclassifierの判定を飛ばすか（1.3）。

## 4. 用途の目録

| 用途 | 推定の根拠 | 既定で拒否されるもの、または要るもの | 失いうるもの | 信頼できない内容 | 記録された摩擦 |
|---|---|---|---|---|---|
| U1 自分の製品リポジトリでの対話の作業（Web） | `README.md` 42行、ADR-0001 | 依存の導入は通る。開発サーバーのポート、localhostのDB、E2Eのブラウザは拒否されうる。dockerは外へ出す | 認証情報、全ホストへの接続、作業ツリー | 依存のinstallスクリプト、Webの内容、issueの本文 | A2、A7、A10、A15。D1〜D6は予測 |
| U2 React NativeとExpo、iOS Simulator | `skills/ui-guidelines/SKILL.md` 40〜43行 | Metroのポート、Simulator（XPC、Apple Events）、`.claude/skills` へのスキルの導入、`jest` と `watchman` | U1と同じ。Keychainの認証情報は、既定で隠す一覧の対象外（公式文書） | U1と同じ | 記録は無い。D1〜D4、D7は予測 |
| U3 ハーネスの開発 | `AGENTS.md`、`bin/uskn-harness` | `~/.claude` と `~/.local/bin` と `~/.config/uskn-harness` への書き込み（`uskn-harness *` を外へ）、入れ子の `claude -p`、`claude plugin validate` | ユーザー層そのもの。全セッションと全端末の設定とhook | 外部スキル（`deps.json` でピン）、Webの調査 | A5、A6、A13、B6〜B9。`make verify` をsandboxの外で実行した記録が多い（コミット `8e2157b` ほか） |
| U4 scratchpadのクローンから別リポジトリへのPR | `templates/user/CLAUDE.md` 7行 | 絶対パスへの `git clone` は中に残る。pushとPRの作成 | 別リポジトリ。PRなのでマージの前に人が見る | 別リポジトリのコードと文書 | B8。サブエージェントでpushの通常の形が無い |
| U5 第三者のコードやスキル集の試用（pstackを含む） | 所有者の決定、`deps.json`、scratchpadの `vendor/` | 取得と展開。プラグインとして入れると、そのhookがsandboxの外で毎回動く | ユーザー層、認証情報、接続 | 有る。この用途の中心 | 記録は無い |
| U6 外側のループの無人の実行 | ADR-0016 | `claude -p` はユーザー層を読まないので、ハーネスのsandboxの設定は適用されない | 別リポジトリ、push、接続 | issueの本文 | A10の546回は1つのswitchboardのセッション。当時の設定の出所は未確認 |
| U7 閉じた環境 | ADR-0015 | push、PR、Linux、uskn-loop、switchboard | 秘密の置き場、管理者の持ち物 | 想定上は有る | C1〜C7 |
| U8 クラウドのセッション | 公式文書 settings の「Settings in cloud sessions」 | ユーザー層を読まない。単一のリポジトリのセッションでは、リポジトリの `.claude/settings.json` を読む。VMと接続の許可リストが境界 | GitHubのトークンはプロキシが外で持つ | 有りうる | 記録は無い |
| U9 文書だけの作業と調査 | `skills/ja-writing/`、scratchpadの調査の文書 | ほぼ無い。textlintはhookでsandboxの外 | 読んだ秘密の送信 | Webの内容 | A9 |
| U10 端末の管理（Linuxのサービス、パッケージ、dotfiles） | `settings-linux.json`、`settings-seed.json`、ADR-0012 | D-Bus（許可済み）、`sudo`（中に残る）、chezmoi（規則1が拒否） | 端末そのもの、生きたホーム | 少ない | A10のUnixソケット39回 |

各用途の補足は次のとおり。

- 事実：`settings-seed.json` は、ハーネスの前にdotfilesが配った設定の記録である。`pyinfra`、`systemctl`、`lsblk`、`pvs`、`sudo`、`crontab`、`/workspace`、`/home/vscode/.claude` への許可を含む。端末の管理とdev containerの利用の跡である。
- 事実：クラウドのセッションは、`~/.claude/settings.json` を読まない（公式文書のsettings）。
- 事実：製品リポジトリは `.claude/settings.json` を持たない方針である（ADR-0003、`AGENTS.md` のHard constraints）。
- 見解：そのため、クラウドのセッションでは、ハーネスのsandboxの設定とhookはどちらも働かない。
- 事実：公式文書は、hookとMCPサーバーも境界の内側に置く環境を、無人の実行の推奨とする（sandbox-environments）。例はsandbox runtime、dev container、VMである。Bashのsandboxだけでは足りないとも書く。
- 事実：U6について、ADR-0016は外側のループがユーザー層を読ませないと書く（2026-11-26）。A10の集計（10-26〜31）では、switchboardのセッションにsandboxの外す指定があった。
- 未確認：当時と今のswitchboardのsandboxの設定の出所。

## 5. 段階制で置き換わる仕組みと、全段に残す不変条件

### 5.1 置き換えの候補

| 仕組み | 規模 | 存在する理由 | 段階制での扱い（見解） | 代わりになるネイティブ機能（事実） |
|---|---|---|---|---|
| 環境の種類、環境の印、種類別の設定断片、`confined_overlay`、`print-settings`、`install-shared`、`uskn-environment`、doctorの閉じた環境の検査 | インストーラの関連112行、テスト50件 | ユーザー層の値が最低線を緩める（2026-11-25の実機） | 「信頼できない内容」と「無人」の段階を、ハーネスの外の境界とその `--settings` に任せる。合意済みの方針4と合う | 管理者必須のsandboxは、リポジトリの緩める値だけを無視し、ユーザー層の値は残す。`excludedCommands` と `allowWrite` には、managed settingsだけに限るロックが無い。ユーザー層を緩めさせない手段は、端末の土台がユーザー層のファイルを持つことである（ADR-0015のQ30） |
| bash-guardの規則5、8、9と `sandbox-note` | bash-guardの一部 | 2026-10-26〜31の摩擦 | 外す。前提が2.1.332の動作と合わない（1.3）。外に出す道具が減れば対象も減る | 2.1.327から、外に出すはずのコマンドが中に残ったことをClaudeが知る。外す指定には `Bash(dangerouslyDisableSandbox:true)` のask規則か、`allowUnsandboxedCommands: false` |
| `/sandbox-exclude`、`/sandbox-allow-host`、`overlay_array`、sandboxの配列の集合のマージ | スキル2つ、インストーラの関数 | 端末で足した値をsyncが消さないため | 段階ごとの一覧に入れるか、利用者が `/sandbox` と自分の設定で足す | 配列は全スコープで結合される（settings-reference） |
| `confined.sb`、`run_prefix`、`confined_run`、hookのPATHの分岐 | 規則32行と `lib/common.sh` の約60行 | hookがエージェントの書いたコードをsandboxの外で動かす（Q18） | Claude Code全体を境界の中で動かす段階では不要になる | sandbox runtime、dev container、VMでは、hookとMCPサーバーも境界の中に入る |
| write-guard、DirectoryAdded、`allow-repo.sh`、許可ファイルの保護 | 24、17、35行。テストは14、5、4件 | 利用者の要件と2026-09-05の事象 | 不変条件1として残す。実装をネイティブ機能へ移せるか試す | `permissions.blockWritesOutsideWorkingDirectories`（2.1.314以降）。`/add-dir` で1つずつ通し、scratchpadとauto memoryは書ける。代わりにEnterWorktreeが無くなる |
| verify gateの状態の保護 | `lib/common.sh` の `GATE_*` | 監査 | 現状評価はverify gateの周辺の簡素化を勧める | 無し |
| doctorの `bwrap`、`socat`、入れ子の名前空間の確認 | `check_sandbox_deps` | A1、A14 | Linuxでsandboxを使う段階では残す | `/sandbox` のDependenciesのタブ。2.1.310と2.1.341が起動時の説明を足した |
| 仮ファイルの判定と、ユーザー層の `CLAUDE.md` の1行 | `is_placeholder`、約200バイト | A7、A9、A12 | Linuxだけの問題として扱う。macOSでは仮ファイルを観測しなかった | 2.1.326が残骸の不具合を直し、`claude doctor` が残骸を報告する |

### 5.2 全段に残す不変条件の候補

| 番号 | 不変条件 | 証拠 | 今の実装 | 安い実装の候補（見解） |
|---|---|---|---|---|
| 1 | 別リポジトリへの直接の書き込みは、利用者がそのセッションで許したときに限る | 利用者の明示の要件（2026-09-05）と、同じ日の事象 | write-guard、bash-guardの規則2、sandboxの書ける場所 | Bashはsandboxの書ける場所、ファイルのツールは `blockWritesOutsideWorkingDirectories` か今のwrite-guard |
| 2 | エージェントは自分の制限（設定、hook、許可、sandboxの一覧）を緩めない | 監査の穴（09-25）、試み1件（10-26）、最低線の実機の確認（11-25） | 許可ファイルと状態の保護、`denyWrite`、利用者だけが起動するスキル | Claude Codeの保護パス（sandboxと権限の両方）とclassifier。ハーネス独自の状態ファイルを減らすと、守る対象も減る |
| 3 | 制限を緩めるのは人の操作に限る | ADR-0010〜0012の設計 | `disable-model-invocation`、`/add-dir` | 段階の選択も人が行う |
| 4 | sandboxに頼る段階では、使えないときに黙って続けない | A14（doctorが `ok`）。`failIfUnavailable: false` ではsandbox無しで動き続ける | doctorの `warn` | 段階ごとに `failIfUnavailable` を決める |
| 5 | 検証の契約（検証規約とCI）は段階で変えない | ADR-0016 | verify gate、CI | 変更なし |

ブランチ保護は、所有者の決定によりハーネスの要件にしない。上の候補はどれもブランチ保護に依存しない。

### 5.3 段階を設計する人への注意（見解）

- 段階の選び方は、起動の時点で決まる形にする必要がある。外側のループはユーザー層を読まず（ADR-0016）、クラウドのセッションも読まないためである。
- 管理者の環境に相当する段階は、誤りを防ぐ段階だと明記するのが正確である。敵対の想定を持ち込むなら、Bashのsandboxでは足りず、プロセス全体を境界に入れる必要がある（公式文書のsandbox-environments）。
- Claude Codeの内部の照合規則を写したコードは、版が変わると誤りになる。bash-guardの規則5がその例である（B7）。
- 2.1.325の自動承認の既定の変更と、2.1.341の認証情報の既定の非表示は、どちらも段階の中身を変える。版の更新ごとの見直しの対象にする（合意済みの方針6）。
- macOSで製品を開発する段階には、`allowLocalBinding` と `allowMachLookup` の判断が要る。どちらも緩める値で、公式文書は危険を書いている。

## 6. 所有者に聞くこと

1. 今いちばん困っている用途はどれか。U1からU10の上位3つと、具体的に止まったコマンドを知りたい。
2. 主に使う端末はmacOSとLinuxのどちらか。2.1の846回の集計をした端末はどれか。
3. 閉じた環境は今使っているか。使っているなら、どの端末で、どの用途か。実機の確認の13.4と13.5は実施したか。
4. switchboardのセッションは、今どのsandboxと権限の設定で動いているか。ユーザー層を読まないなら、設定はswitchboard自身が渡しているか。
5. 対話の作業で、エージェントを敵対的と想定するか。Webやissueの本文からの指示による認証情報の持ち出しを、どの段階で防ぎたいか。
6. 全ホストへの接続（`WebFetch(domain:*)`）は、対話の作業で必須か。調査の段階と開発の段階で分けてよいか。
7. エージェントに開発サーバー、iOS Simulator、ブラウザを動かさせたいか。それとも利用者が自分で動かすか。
8. dockerは、どの製品で、どの操作に使うか。`docker *` をまるごと外に出す今の設定を続けるか。
9. 段階を選ぶのは誰で、どの単位か。リポジトリごと、起動ごと、端末ごとのどれがよいか。
10. 第三者のコードやスキル集（pstackを含む）を試すとき、コンテナや別のOSユーザーを使う手間を受け入れるか。
11. 管理者の環境のverify gateが、エージェントの編集したMakefileをsandboxの外で実行する現状を、受け入れるか。
12. Claude Codeを2.1.341以降へ上げる予定はあるか。上げると、sandboxの中から `~/.ssh` などが読めなくなる。

## 7. 確認できなかったこと

- `Bash(git *)` などのallowルールが、auto modeでclassifierの判定を飛ばすか。
- 846回の集計をした端末とOS。
- 当時と今のswitchboardのsandboxの設定の出所。
- 端末の土台が `--settings` で渡す最低線の中身。
- 閉じた環境が今使われているか。13.4と13.5の実機の確認の結果。
- `claude --version` がsandboxの中で失敗するか。
- plan modeのプランファイルの書き込みに、write-guardの拒否が実際に当たるか。
- `/sandbox-allow-host` が足すホスト名だけで、今の版でも端末自身のアドレスへ届くか。公式文書は、IPアドレスも足すよう書く。
- 閉じた環境の `permissions.allow` の素の `Edit` が、sandboxの書ける場所に何を足すか。公式文書は、`Edit` のallowルールを `allowWrite` に加えるとだけ書く。
- macOSでのiOS SimulatorとPlaywrightの具体的な失敗。記録が無く、試していない。
- 2026-09-05の事象の詳細（どのファイルを、どの操作で書き換えたか）。

## 付録：出典と実行したコマンド

リポジトリ（HEAD `1728c20`）

- ADR（`docs/adr/`）
    - `0001-harness-architecture.md`、`0009-bash-sandbox.md`、`0010-add-dir-records-allow.md`
    - `0011-narrow-sandbox-scope.md`、`0012-sandbox-rules-revisit.md`
    - `0013-nested-userns-on-ubuntu-26.md`、`0015-confined-environment.md`
    - `0016-loop-outside-harness.md`
- 設定断片（`templates/user/`）
    - `settings.json`、`settings-admin.json`、`settings-confined.json`
    - `settings-darwin.json`、`settings-linux.json`、`settings-seed.json`
- インストーラ（`bin/uskn-harness`）
    - 305〜402行：設定の合成
    - 479〜526行：`print-settings` とdoctorのsandboxの検査
    - 1359〜1448行：`sandbox-exclude` と `sandbox-allow-host`
- hook（`plugins/uskn-harness/hooks/scripts/`）
    - `bash-guard.sh`、`write-guard.sh`、`directory-added.sh`、`allow-repo.sh`
    - `verify-gate.sh`、`lib/common.sh`、`lib/confined.sb`
- スキル
    - `skills/sandbox-exclude/SKILL.md`、`skills/sandbox-allow-host/SKILL.md`
    - `skills/ui-guidelines/SKILL.md`
- 変更の記録（`openspec/changes/archive/`）
    - `2026-09-05-cross-repo-guard`、`2026-09-26-fix-hook-bugs`
    - `2026-09-26-hook-native-features`、`2026-10-26-adopt-bash-sandbox`
    - `2026-10-26-add-dir-records-allow`、`2026-10-26-narrow-sandbox-scope`
    - `2026-11-03-sandbox-rules-revisit`、`2026-11-03-doctor-probe-nested-userns`
    - `2026-11-26-adapt-for-trellis-host`、`2026-12-08-tighten-confined-hook-writes`
    - `2026-12-08-ignore-plugin-bin-warning`
- 文書
    - `docs/setup-new-machine.md`、`docs/proposal-2026-09.md` の§11
    - `templates/user/CLAUDE.md` の7行と9行
- コミット：`b69215d`、`3d12ef7`、`980fe77`、`d9a1a35`、`8e2157b`、`dca3338`

`2026-12-08-ignore-plugin-bin-warning` は、新しいClaude Codeの警告でCIが失敗した件である。sandboxとは関係しない。

公式文書（2026-12-11取得、原文を読んだ。各ページに更新日の表示は無い）

- https://code.claude.com/docs/en/sandboxing
- https://code.claude.com/docs/en/settings-reference
- https://code.claude.com/docs/en/permission-modes
- https://code.claude.com/docs/en/settings
- https://code.claude.com/docs/en/sandbox-environments
- https://code.claude.com/docs/en/claude-code-on-the-web
- https://code.claude.com/docs/en/changelog（2.1.296は2026-10-09、2.1.325は11-13、2.1.332は11-25、2.1.341は12-09）

実行したコマンド（すべて読み取り。書き込みはscratchpadだけ）

- `claude --version`
- `git log -1 --format="%h ... [$SANDBOX_RUNTIME] ..."` を単独、`&&` でつないだ形、`| cat` を付けた形、`-C` を付けた形で実行した
- `bash-guard.sh` と `write-guard.sh` に、作った入力を標準入力で渡した。`USKN_STATE_DIR` と `CLAUDE_PROJECT_DIR` を指定した
- インストーラを `USKN_HARNESS_SOURCED=1` で読み込み、`settings_compose` を `ENV_KIND` と `USKN_HARNESS_OS` の4通りで実行した
- `grep -c '^@test'` でテストを数え、`wc -l` で行数を数えた
