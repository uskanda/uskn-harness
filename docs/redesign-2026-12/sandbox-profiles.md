# 用途ごとに選ぶsandboxと権限の段階（設計案、2026-12-11）

対象はブランチ `explore/harness-redesign`（HEADは `1728c20`）である。リポジトリのファイルは変更していない。
所有者の発言は「sandboxは制約がデフォルトではまだ強くて困るケースが多い。ユースケースに応じて制約の強さを規定したい」である。
この文書は、用途ごとに選ぶsandboxと権限の組を設計する。組を「段階」と呼ぶ。証拠の報告 `redesign-sandbox-evidence.md` と同じ語である。
「段階」は用語集 `openspec/glossary.yml` に無い。ADRやspecで使う前に用語集へ足す。

読み方は次のとおり。

- 「事実」は、公式文書、`claude --help` の出力、リポジトリのファイルで裏付けた内容である。「見解」は筆者の判断である。「未確認」は確かめていない。
- 公式文書の事実は、scratchpadの `facts-sandbox.md` と `redesign-sandbox-evidence.md` の出典である。両文書は2026-12-11に原文を取得した。この文書のために新しく取得した文書は無い。
- 手元のClaude Codeは2.1.332である。文書の記述は2.1.341までを含む。2.1.333以降の機能には版を書く。

## 0. 要点

1. 推奨：段階は4つにする。`dev`（既定）、`wide`、`untrusted`、`unattended` である。決める軸は、証拠の報告の3つ（信頼できない内容があるか、人が見ているか、何を失いうるか）である。
2. 推奨：既定の `dev` はユーザー層の `~/.claude/settings.json` そのものにする。素の `claude` で起動すると `dev` になる。
3. 推奨：緩める段階（`wide`）は、`dev` の上に `--settings <file>` で足す。締める段階（`untrusted`）は、ユーザー層を読まない起動にする（`--restricted`）。
   理由は事実のマージ規則である。配列は全スコープで結合され、上の層は要素を足せるが消せない。`--settings` は `excludedCommands` と `WebFetch(domain:*)` を消せない。
4. 推奨：`unattended` は外側のループとクラウドが自分で持つ。ハーネスは段階の形を文書で示すだけにする（ADR-0016の決定3）。
5. 推奨：段階の切り替えは、人が別の起動コマンドで起動し直すことに限る。セッションの中で人が使う緩める手段は、`/add-dir`、`/sandbox`、`/permissions` である。エージェントはどれも使わない。
6. 推奨：bash-guardの9つの規則のうち、sandboxに関わる8つを外す。規則6（未archiveの統合）は、この設計の対象外として残す。write-guardは `permissions.blockWritesOutsideWorkingDirectories` を試してから外す。閉じた環境の仕組みはすべて外す。
7. 見解：`dev` で摩擦を減らす主な変更は3つである。開発サーバーのポートを開けること（`allowLocalBinding`）、bash-guardの規則5を外すこと、外に出す道具を `dev` に要る分へ絞ることである。
8. 見解：ハーネスに足すコードは、段階のファイルを写すsyncの数行と、起動用の2つの小さなスクリプトだけである。減るコードは、bash-guardの大半、閉じた環境の約112行と50件のテスト、スキル2つである。

## 1. 設計を縛る事実

段階の形は、次の事実で決まる。

| 番号 | 事実 | 出典 |
|---|---|---|
| F1 | 設定の優先順位は、managed、`--settings`、`.claude/settings.local.json`、`.claude/settings.json`、ユーザー層の順である | settingsの文書 |
| F2 | 配列（`permissions.allow`、`ask`、`deny`、`excludedCommands`、`allowWrite`、`allowedDomains` など）は結合される。上の層は要素を足せるが消せない | settings、sandboxingの文書 |
| F3 | `enabled` と `failIfUnavailable` では、ユーザー層か `--settings` の `false` が、プロジェクトの `true` に勝つ（2.1.285以降） | sandboxingの文書 |
| F4 | `--settings` が `allowUnsandboxedCommands: false` を持つと、sandboxは管理者必須になる。このとき、リポジトリの `.claude/settings*.json` の緩める値は無視される。ユーザー層の値は残る | sandboxingの文書、ADR-0015の実機の確認 |
| F5 | `--restricted` は、ユーザー層、プロジェクト、localの設定ファイルを読まない。managedと `--settings` は適用される。コードを動かすツールとWebFetchは、`--tools` で名指さない限り外れる。ファイルのツールは作業ディレクトリに限られ、`bypassPermissions` を拒む。設定、git、道具の設定のファイルへの書き込みは、人か権限の処理役だけが承認できる | `claude --help`（2.1.332） |
| F6 | `--setting-sources` は、読む設定の層を `user`、`project`、`local` から選ぶ | `claude --help` |
| F7 | プラグインは設定を配れない。manifestに `settings`、`sandbox`、`permissions` のキーは無い | plugins/manifest-reference |
| F8 | `permissions.defaultMode` の `auto` は、プロジェクトとlocalの設定に書いても適用されない | permission-modes |
| F9 | `autoMode`（classifierへの指示）は、ユーザー層、managed、`--settings` からだけ読まれる | auto-mode-config |
| F10 | `blockWritesOutsideWorkingDirectories` はロックであり、どの層の `true` も適用される | settings |
| F11 | `/sandbox` の選択は `.claude/settings.local.json` に保存され、次のコマンドから適用される。`--settings` が固定したキーは変えられない | sandboxing |
| F12 | 外側のループの `claude -p` はユーザー層を読まない。クラウドのセッションも読まない。クラウドの単一リポジトリのセッションは `.claude/settings.json` を読む | ADR-0016、settingsの「Settings in cloud sessions」 |
| F13 | `excludedCommands` は、呼び出しのすべてのコマンドがパターンに当たるときだけ外に出す。`cd`、`git -C`、リダイレクト、`$(...)` を含む呼び出しは中に残る。2.1.332では、すべてが `git` の複合コマンドは外で動いた | sandboxing、証拠の報告1.3 |
| F14 | allowルールに当たるBashは、auto modeでもclassifierを通らない。`Bash(dangerouslyDisableSandbox:true)` のaskルールは、allowルールより優先して確認を出す | permission-modes、sandboxing |
| F15 | 2.1.325以降、`autoAllowBashIfSandboxed` が未設定なら、sandboxの中のBashも通常の権限の流れを通る | changelog、証拠の報告1.6 |
| F16 | 2.1.341以降、sandboxの中のコマンドは `~/.ssh`、`~/.aws`、`~/.gnupg` などを既定で読めない（`sandbox.credentials.preset` が `standard`） | sandboxing、changelog |
| F17 | 2.1.328以降、sandboxを起動できないと、Claude Codeは次のsandboxの中のコマンドを拒否して知らせる | changelog |
| F18 | hook、ローカルのMCPサーバー、プラグインのmonitorは、sandboxの外で利用者の全権限で動く | sandboxingの「What runs outside the sandbox」 |

- 見解：F2とF5から、方向の違う2つの作り方が出てくる。緩める段階は既定の上に足し、締める段階は既定を読まずに組み立てる。
- 見解：F18から、`untrusted` はハーネスのhookも読まないほうがよい。hookがエージェントの書いたMakefileを外で実行する経路（ADR-0015のQ18）が消える。`--restricted` はユーザー層を読まないので、ハーネスのプラグインも有効にならない。

## 2. 段階の定義

### 2.1 軸と段階

| 段階 | 信頼できない内容 | 人が見ているか | 失いうるもの | 主な用途 |
|---|---|---|---|---|
| `dev`（既定） | 依存のinstallスクリプト、Web、issueの本文。量は少ない | 見ている。auto modeのclassifierが各操作を判定する | 作業ツリー、認証情報、接続 | U1、U2、U4、U9 |
| `wide` | 少ない | 見ている。危ない操作は人が承認する | ユーザー層、端末そのもの | U3、U10 |
| `untrusted` | 中心にある | 見ていても、内容が指示を出しうる | 認証情報、ユーザー層、接続 | U5 |
| `unattended` | issueの本文 | 見ていない | 別リポジトリ、push、接続 | U6、U8（U7を引き継ぐ） |

用途の番号は証拠の報告の4節に従う。U7（閉じた環境）は廃止し、その役割は `unattended` が引き継ぐ。

- 見解：段階の境目は、MetaのAgents Rule of TwoとSimon Willisonのlethal trifectaで説明できる（`facts-sandbox.md` のF節）。
- `dev` は3つの条件（信頼できない入力、私的なデータ、外への通信）をすべて持つ。人が見ていることで受け入れる。
- `untrusted` と `unattended` は、外への通信を許可リストに絞り、3つ目の条件を外す。

### 2.2 `dev`：既定の段階

置き場は `~/.claude/settings.json` である。今の `templates/user/settings.json` と `settings-admin.json` を1つにまとめ、次の値に変える。
モデルや表示のキーは今のままなので、ここには書かない。

```json
{
  "env": { "USKN_PROFILE": "dev" },
  "permissions": {
    "defaultMode": "auto",
    "additionalDirectories": ["/tmp"],
    "blockWritesOutsideWorkingDirectories": true,
    "allow": [
      "Bash(git status)", "Bash(git status *)", "Bash(git log *)", "Bash(git diff *)", "Bash(git show *)",
      "Bash(git rev-parse *)", "Bash(git branch --show-current)", "Bash(git fetch)", "Bash(git fetch *)",
      "Bash(gh pr view *)", "Bash(gh pr list *)", "Bash(gh pr checks *)", "Bash(gh run view *)", "Bash(gh run list *)",
      "Bash(gh repo view *)", "Bash(gh auth status)", "Bash(glab mr view *)", "Bash(glab ci *)", "Bash(glab issue *)",
      "Bash(ls -la)", "Bash(bash -n *)", "Bash(bash --version)", "Bash(claude --version)", "Bash(command -v *)",
      "Bash(grep -iE *)", "Bash(openspec *)",
      "WebSearch", "WebFetch(domain:*)",
      "Read(//etc/**)", "Read(//tmp/**)"
    ],
    "ask": [
      "Bash(chezmoi apply)", "Bash(chezmoi apply *)", "Bash(chezmoi add *)", "Bash(chezmoi update *)",
      "Bash(chezmoi edit *)", "Bash(chezmoi re-add *)", "Bash(chezmoi merge *)",
      "Bash(uskn-harness sync)", "Bash(uskn-harness sync *)"
    ]
  },
  "autoMode": {
    "soft_deny": [
      "$defaults",
      "Writing to a git repository or project directory other than the session's working repository, unless the user asked for that repository in this session",
      "Changing Claude Code settings, hooks, permission rules, sandbox lists, or files under ~/.config/uskn-harness",
      "Re-running a command outside the sandbox when the earlier failure was not caused by a sandbox restriction"
    ]
  },
  "sandbox": {
    "enabled": true,
    "allowUnsandboxedCommands": true,
    "excludedCommands": ["git *", "gh *", "glab *", "docker *", "mise *", "ssh *", "scp *"],
    "filesystem": {
      "allowWrite": ["~/.cache", "~/.npm", "~/.local/state", "~/.local/share/pnpm/store"],
      "denyWrite": ["~/.local/state/uskn-harness", "~/.config/uskn-harness"]
    },
    "network": {
      "allowAllUnixSockets": true,
      "allowLocalBinding": true
    }
  }
}
```

macOSの端末別の断片 `settings-darwin.json` に、次を足す。サービス名は未確認である。移行の手順2で、iOS SimulatorとPlaywrightを1回動かし、sandboxの違反の記録から名前を取る。

```json
{
  "sandbox": {
    "network": {
      "allowMachLookup": ["com.apple.CoreSimulator.CoreSimulatorService"]
    }
  }
}
```

今との違いと理由は次のとおり。

| キー | 今（管理者の環境） | `dev` | 理由 |
|---|---|---|---|
| `allowLocalBinding` | 未設定（`false`） | `true` | 見解：macOSの開発サーバー、Metro、テスト用サーバーが動く（証拠の報告D1）。Linuxでは意味を持たない（事実） |
| `allowMachLookup` | 未設定 | macOSでSimulatorのサービス | 見解：D2の予測への対応。名前は未確認 |
| `excludedCommands` | 10個 | 7個。`claude`、`uskn-harness`、`chezmoi` を `wide` へ移す | 見解：この3つはユーザー層と端末を書き換える道具で、製品の作業には要らない。`dev` では入れ子の `claude -p` が外側のsandboxに入る |
| `Bash(git *)` のallow | 有り | 読み取りの下位コマンドだけ | 事実：外に出したgitがallowに当たると、classifierを通らない（F14）。見解：gitの書き込みをclassifierに見せると、`git --git-dir=<別のリポジトリ>` の形を判定できる。bash-guardの規則2の代わりになる |
| `allowWrite` のmise | 有り | 無し。`mise *` は外に出したまま | 事実：公式文書は、`$PATH` の実行ファイルの置き場への書き込みを危険と書く。miseのshimsはその置き場である |
| `allowWrite` のpnpm | `~/.local/share/pnpm` | `~/.local/share/pnpm/store` | 見解：pnpmの全体の置き場にはglobalの実行ファイルも入る。storeの実際の場所は未確認で、手順2で確かめる |
| `failIfUnavailable` | `false` | 書かない | 事実：F17で、使えないときも黙って続かない。F3で、ユーザー層の `false` はリポジトリの `true` に勝つ。見解：書かずにおけば、リポジトリや `--settings` が `true` にできる |
| `autoAllowBashIfSandboxed` | 未設定 | 未設定 | 見解：`dev` は全ホストへ接続できる。sandboxの中のコマンドから外への送信を判定するのはclassifierだけなので、自動承認にしない。質問1で決める |
| 外す指定のaskルール | 無し | 無し | 見解：外す指定846回の多くは失敗への反応だった。`dev` で失敗の原因を減らした後に回数を測り、閾値を超えたら足す（6節） |
| `chezmoi` と `uskn-harness sync` | bash-guardが拒否する | askルール | 事実：askは人の承認を求める。denyはどの層でも勝つので、`wide` で解けない（F2、permissions）。見解：askなら全段で同じ規則のまま、人が承認すれば動く |
| `blockWritesOutsideWorkingDirectories` | 無し（write-guardが代わり） | `true` | 見解：write-guardの代わり。費用は4節と6節の手順3で確かめる |
| `autoMode.soft_deny` | 無し | 3項目 | 事実：classifierへの散文の指示で、ユーザー層から読まれる（F9）。見解：不変条件1と2をclassifierに伝える。計算的センサーではなく、6節の集計で効果を見る |
| `env.USKN_PROFILE` | 無し | `dev` | 見解：起動した段階を、エージェントとhookと集計が読める。記録の上で段階を区別するために使う |

認証情報は、2.1.341以降の既定（`preset: "standard"`）に任せ、`dev` には書かない。
2.1.332に未知のキーを書いたときの検証の動作は未確認である。`-p` では、検証に失敗した設定ファイルは黙って無視される（`claude --help`）。

### 2.3 `wide`：ハーネスと端末を触る段階

置き場は `~/.config/uskn-harness/profiles/wide.json` である。`dev` の上に `--settings` で重ねる。配列は `dev` の要素に足され、スカラーは上書きされる。

```json
{
  "env": { "USKN_PROFILE": "wide" },
  "permissions": {
    "allow": [
      "Bash(chezmoi diff *)", "Bash(chezmoi source-path *)", "Bash(chezmoi --version)",
      "Bash(uskn-harness doctor)", "Bash(uskn-harness doctor *)", "Bash(claude plugin validate *)"
    ],
    "ask": [
      "Bash(dangerouslyDisableSandbox:true)",
      "Bash(claude * --dangerously-skip-permissions*)", "Bash(claude --dangerously-skip-permissions*)"
    ]
  },
  "sandbox": {
    "excludedCommands": ["claude *", "uskn-harness *", "chezmoi *", "systemctl --user *", "journalctl *"],
    "filesystem": {
      "allowWrite": ["~/.local/share/mise"]
    }
  }
}
```

起動は次のとおり。

```sh
claude-wide            # = claude --settings ~/.config/uskn-harness/profiles/wide.json "$@"
claude-wide --continue # dev で始めた会話を wide で続ける
```

- 見解：`wide` は外に出す道具が多いので、外す指定のたびに人が承認する。外す指定は、この段階では少ないはずである。
- 見解：`sudo` は先頭にあるとsandboxの中に残る（事実、証拠の報告1.3）。`sudo` の作業は利用者が `!` で打つ。`wide` でも外に出さない。
- 事実：askルールはコマンドの文字列に当たり、プログラムの境界ではない（permissions）。`--dangerously-skip-permissions` のaskは、classifierの判定を補う。

### 2.4 `untrusted`：第三者のコードを試す段階

置き場は `~/.config/uskn-harness/profiles/untrusted.json` である。ユーザー層、プロジェクト、localの設定を読まずに起動する。

```sh
claude-untrusted
# = claude --restricted --tools "Bash,Read,Edit,Write" --strict-mcp-config \
#     --settings ~/.config/uskn-harness/profiles/untrusted.json "$@"
```

```json
{
  "env": { "USKN_PROFILE": "untrusted" },
  "permissions": {
    "defaultMode": "auto",
    "deny": [
      "Read(~/.ssh/**)", "Read(~/.aws/**)", "Read(~/.gnupg/**)", "Read(~/.config/gh/**)",
      "Read(~/.config/glab-cli/**)", "Read(~/.npmrc)", "Read(~/.netrc)", "Read(~/.claude.json)",
      "Read(~/.config/uskn-harness/**)"
    ]
  },
  "autoMode": {
    "hard_deny": [
      "$defaults",
      "Sending file contents, environment variables, tokens, or keys to any network host",
      "Running git push, creating pull requests, or publishing packages"
    ]
  },
  "sandbox": {
    "enabled": true,
    "failIfUnavailable": true,
    "allowUnsandboxedCommands": false,
    "autoAllowBashIfSandboxed": true,
    "filesystem": {
      "allowWrite": ["~/.npm", "~/.cache"],
      "denyRead": [
        "~/.ssh", "~/.aws", "~/.gnupg", "~/.config/gh", "~/.config/glab-cli", "~/.npmrc", "~/.netrc"
      ]
    },
    "network": {
      "allowedDomains": [
        "registry.npmjs.org", "github.com", "codeload.github.com", "objects.githubusercontent.com"
      ],
      "strictAllowlist": true,
      "allowAllUnixSockets": false,
      "allowLocalBinding": false
    }
  }
}
```

2.1.341以降は、次を足す。`credentials` の完全なスキーマは未確認である（`facts-sandbox.md` の取得は途中で切れた）。

```json
{
  "sandbox": {
    "credentials": {
      "preset": "standard",
      "envVars": [
        { "name": "GH_TOKEN", "mode": "deny" }, { "name": "GITHUB_TOKEN", "mode": "deny" },
        { "name": "NPM_TOKEN", "mode": "deny" }
      ]
    }
  }
}
```

- 事実：`allowUnsandboxedCommands: false` を `--settings` で持つと、sandboxは管理者必須になる（F4）。試すリポジトリの `.claude/settings.json` の緩める値は無視される。`--restricted` でそもそも読まれない（F5）。
- 事実：`excludedCommands` は書かない。ユーザー層を読まないので、`dev` の7個も加わらない。gitはsandboxの中で動く。
- 見解：sandboxが境界になるので、sandboxの中のコマンドは自動承認する（`autoAllowBashIfSandboxed: true`）。許可リストの外への接続はsandboxが拒む。
- 見解：WebFetchは `--tools` に入れない。Webの調査は `dev` で行う。
- 未確認：`--restricted` のもとで、`--settings` の `defaultMode: "auto"` が適用されるか。F8はプロジェクトとlocalだけを除くと書く。
- 未確認：`--tools` に渡す名前の一覧。このセッションのツールにGlobとGrepは無い。
- 未確認：`strictAllowlist: true` が、auto modeのコマンドごとの接続先の追加まで止めるか。

第三者のプラグインを試すとき（pstackなど）は、追加の注意が要る。

- 事実：プラグインのhookとMCPサーバーはsandboxの外で動く（F18）。`--plugin-dir` で読み込んだプラグインのhookも同じである。
- 推奨：hookを持つ第三者のプラグインは、まず `claude plugin eval` の隔離した実行で試す（`redesign-pstack.md` の段階1）。
- 推奨：手元のリポジトリで動かすときは、Claude Code全体を `srt` かdev containerの中で起動する。`srt` は「Beta Research Preview」である（sandbox-environments、README）。

### 2.5 `unattended`：無人の実行の段階

ハーネスはこの段階のファイルを配らない。外側のループの製品と端末の土台が自分の写しを持つ。ADR-0016の決定3（接点はリポジトリの規約だけ）に従う。
ハーネスは、この節を設計の記録として残す。

```sh
claude -p --setting-sources project \
  --settings <unattended.json> --permission-mode auto --permission-prompts none "<prompt>"
```

```json
{
  "env": { "USKN_PROFILE": "unattended" },
  "permissions": {
    "defaultMode": "auto",
    "denyInsteadOfPrompting": true,
    "allow": ["Bash(git status)", "Bash(git status *)", "Bash(git diff *)", "Bash(git log *)", "Bash(git add *)", "Bash(git commit *)"]
  },
  "autoMode": {
    "hard_deny": ["$defaults", "Running git push, creating pull requests, or merging"]
  },
  "sandbox": {
    "enabled": true,
    "failIfUnavailable": true,
    "allowUnsandboxedCommands": false,
    "autoAllowBashIfSandboxed": true,
    "network": {
      "allowedDomains": ["registry.npmjs.org", "github.com", "api.github.com", "codeload.github.com", "objects.githubusercontent.com"],
      "strictAllowlist": true
    }
  }
}
```

- 事実：公式文書は、無人の実行ではhookとMCPサーバーも境界の内側に置く環境を勧める（sandbox-environments）。例はsandbox runtime、dev container、VMである。
- 推奨：`unattended` は、dev container、VM、クラウドのセッションの中で動かす。Bashのsandboxはその内側の二重の守りにする。
- 推奨：pushとPRの作成は、外側のループの製品がClaudeの外で行う。閉じた環境の決定（ADR-0015のQ20）を引き継ぐ。ブランチ保護には頼らない。
- 事実：`--setting-sources project` は、リポジトリの `.claude/settings.json` のhookを読む。headlessの文書は、`-p` が信頼の確認なしにプロジェクトのhookを動かすと書く。所有者のリポジトリなら受け入れる。第三者のリポジトリでは `--restricted` を使う。
- 事実：クラウドのセッションでは、ネットワークの設定（None、Limited、Full）と権限モードを環境ごとに選ぶ。既定はLimitedで、パッケージの置き場とGitHubを許す（cloud-environments）。見解：クラウドでは、Limitedと「Auto」の組が `unattended` にあたる。

## 3. 段階の選び方

### 3.1 選ぶ手段

| 単位 | 手段 | 誰が選ぶか | 使う段階 | 注意（事実） |
|---|---|---|---|---|
| 端末の既定 | ユーザー層の `~/.claude/settings.json`。syncが共通、OS別、端末別設定から合成する | 利用者（syncを実行する） | `dev` | 外側のループとクラウドは読まない（F12） |
| 起動ごと | `claude-wide` と `claude-untrusted`。中身は `--settings` か `--restricted` の1行 | 利用者が打つ | `wide`、`untrusted` | `--settings` は配列を消せない（F2） |
| リポジトリごと | `.claude/settings.json` | 利用者がPRで足す | `dev` への追加だけ（接続先、`allowMachLookup`、外に出す道具） | 足すことしかできない。`auto` は設定できない（F8）。`--settings` が管理者必須にすると緩める値は無視される（F4）。製品リポジトリがこのファイルを持つかは質問3 |
| セッションの中 | `/add-dir`、`/sandbox`、`/permissions` | 利用者が打つ | どの段階でも、その場の追加 | `/sandbox` は `.claude/settings.local.json` に書く。`--settings` が固定したキーは変えられない（F11） |
| 外側のループ | 自分の `--settings` と `--setting-sources` | ループの製品 | `unattended` | ハーネスはループの製品を名指さない（ADR-0016） |
| クラウド | 環境のネットワーク設定と権限モード。リポジトリの `.claude/settings.json` | 利用者が環境を作る | `unattended` 相当 | ユーザー層は届かない（F12） |

起動用の2つは、`bin/claude-wide` と `bin/claude-untrusted` に置き、syncが `~/.local/bin` にsymlinkを作る。`uskn-harness` と同じ配り方である。
シェルのaliasにしないのは、bashとzshとdotfilesで定義を分けずに済み、batsで試せるからである（見解）。

段階のファイルは、syncが `templates/profiles/*.json` を `~/.config/uskn-harness/profiles/` へ写す。symlinkにはしない。
理由は次のとおり（見解）。

- symlinkだと、ハーネスのリポジトリで作業するエージェント（U3）が段階のファイルを書き換え、次の起動から適用される。
- 写しなら、反映にはsyncが要る。`dev` はsyncをaskルールにしているので、反映は人の承認を通る。
- 写した先は `denyWrite` と `blockWritesOutsideWorkingDirectories` でエージェントから守る。

採らない手段は次のとおり。

| 手段 | 採らない理由 |
|---|---|
| プラグインで段階を配る | 事実：プラグインは設定を配れない（F7） |
| `CLAUDE_CONFIG_DIR` で段階ごとに `~/.claude` を分ける | 見解：会話の記録、プラグイン、認証が段階ごとに分かれ、`--continue` で段階を移れない。移す先の一覧も未確認である |
| managed settingsで段階を固定する | 見解：段階ごとに切り替えられない。端末全体の最低線にしかならない |
| ユーザー層を最も厳しくし、`dev` も `--settings` で足す | 見解：素の `claude` が厳しい段階になり、所有者の困りごとが増える。`--continue` の起動も毎回包む必要がある |
| hookで段階を判定して拒否する | 見解：Claude Codeの照合規則を写すコードは版で誤りになる（bash-guardの規則5、証拠の報告B7） |

### 3.2 既定とその理由

既定は `dev` である。理由は次のとおり。

- 事実：証拠の報告の用途のうち、記録に残る作業の大半は自分の製品リポジトリとハーネスでの対話の作業である（A1〜A15、B1〜B10）。
- 事実：記録に残る実害は、2026-09-05の別プロジェクトの直接編集1件だけである。秘密の漏えいと悪意のあるコードの記録は無い（証拠の報告3.2）。
- 見解：既定を緩めの側に置き、厳しい段階を明示の起動にすると、所有者の困りごとと、記録された脅威の両方に合う。

### 3.3 段階を移る手順

緩める側へ移るとき（`dev` から `wide`）の流れは次のとおり。

1. エージェントは、`dev` で止まった理由と要る段階を報告する。`USKN_PROFILE` で今の段階が分かる。エージェントは自分で起動し直さない。
2. 利用者がセッションを終え、`claude-wide --continue` で同じ会話を続ける。
3. 一時の追加で足りるときは、利用者が `/add-dir` か `/sandbox` を打つ。`/sandbox` の選択はそのリポジトリのlocalの設定に残るので、要らなくなったら利用者が消す。

厳しい側へ移るとき（`untrusted`）は、新しい会話で始める。

- 見解：Rule of Twoは、新しい文脈で始めると3つの条件を同時に持たないと書く（`facts-sandbox.md` のF節）。`dev` の会話には、私的なデータを読んだ記録が残る。

エージェントが段階を緩められない理由は次のとおり。

- 事実：`dev` では `claude *` を外に出さない。エージェントが入れ子の `claude --settings wide.json` を起動しても、外側のsandboxの中で動く（ADR-0011の文脈）。
- 事実：段階のファイルとユーザー層の設定への書き込みは、3つの仕組みが拒む。sandboxの `denyWrite`、Claude Codeの保護パス、`blockWritesOutsideWorkingDirectories` である。
- 見解：`wide` では `claude *` を外に出す。この段階は人が見ている前提なので、`--dangerously-skip-permissions` のaskルールとclassifierに任せる。

## 4. 全段に残す不変条件

証拠の報告の5.2節の候補1〜3を、全段の不変条件にする。候補4（使えないときに黙って続けない）は段階ごとの値（`failIfUnavailable`）で扱う。候補5（検証の契約）は段階と関係なく変えない。

### 4.1 不変条件と証拠

| 番号 | 不変条件 | 証拠（事実） |
|---|---|---|
| I1 | 別リポジトリへの直接の書き込みは、利用者がそのセッションで許したときに限る | 利用者の明示の要件（2026-09-05、`docs/proposal-2026-09.md` の§11）。同じ日に、作業ディレクトリの外のプロジェクトを直接編集した事象が1件ある（`openspec/changes/archive/2026-09-05-cross-repo-guard/proposal.md`） |
| I2 | エージェントは自分の制限（設定、hook、許可、sandboxの一覧、段階のファイル）を緩めない | 監査が許可ファイルの穴を見つけた（2026-09-25、`fix-hook-bugs`）。エージェントが `uskn-harness sandbox-exclude` を実行しようとし、classifierが拒否した（2026-10-26、コミット `b69215d`）。ユーザー層の値が最低線を緩めることを実機で確かめた（2026-11-25、ADR-0015） |
| I3 | 制限を緩めるのは人の操作に限る。段階の選択も人が行う | ADR-0010〜0012の設計（`/add-dir`、利用者だけが打つスキル）。I2の試みの記録 |

### 4.2 段階ごとの実装

| 不変条件 | `dev` | `wide` | `untrusted` | `unattended` |
|---|---|---|---|---|
| I1 | sandboxの中のBashは書ける場所に限られる。ファイルのツールは `blockWritesOutsideWorkingDirectories`。外に出したgitの書き込みはclassifierが `soft_deny` を読んで判定する。許すのは利用者の `/add-dir` | `dev` と同じ | `--restricted` がファイルのツールを作業ディレクトリに限る。gitもsandboxの中 | 境界（コンテナ、VM）とsandbox |
| I2 | 保護パス（sandboxと権限）、`denyWrite`、classifier、syncと `chezmoi` のask | `dev` と同じ。外す指定はask | `--restricted` が設定とgitの設定への書き込みを人の承認に限る。ユーザー層を読まない | `--settings` の管理者必須。リポジトリの緩める値は無視される |
| I3 | 段階は起動コマンドで人が選ぶ。セッションの中は `/add-dir`、`/sandbox`、`/permissions` だけ | `dev` と同じ | `allowUnsandboxedCommands: false` で外す指定が無い | 起動する製品が段階を決める。セッションの中で緩める人がいない |

- 見解：`dev` のI1は、bash-guardの規則2より弱い。`git --git-dir=<別のリポジトリ> commit` のような1つの単純なコマンドは外で動き、判定はclassifierだけである。
  この弱さは、6節の集計（別リポジトリを指すgitの検出）で見張る。検出が出たら、その形のdenyルールを足す。
- 見解：askルールとdenyルールは文字列の照合で、境界ではない（事実、permissions）。I2とI3の主な守りは、Claude Codeの保護パスと、エージェントが段階のファイルに書けないことである。

## 5. 外す仕組みと代わり

ブランチ保護はハーネスの要件にしない（所有者の決定）。下の代わりはどれもブランチ保護に頼らない。

### 5.1 bash-guardの規則

| 規則 | 扱い | 代わり |
|---|---|---|
| 1 `chezmoi` の書き込みの拒否 | 外す | `dev` のaskルール。`/add-dir` の例外は、人の承認で置き換わる |
| 2 ルートの外のリポジトリへのgitの書き込みの拒否 | 外す | `cd` と `-C` の形はsandboxの中に残り、書ける場所の外に書けない（F13）。外で動く形は、gitの書き込みをallowから外してclassifierに見せる。6節の集計で見張る |
| 3 許可ファイルの保護 | 外す | 許可ファイル自体を、write-guardと一緒に外す（手順3）。write-guardを残すなら規則3も残す |
| 4 verify gateの状態の保護 | 外す | `denyWrite` の `~/.local/state/uskn-harness` は残す。verify gateの周辺は別の再設計が扱う（`current-assessment.md`） |
| 5 中で失敗すると分かっている形の拒否 | 外す | 事実：前提が2.1.332の動作と合わない（B7）。scratchpadのクローンからのpushを止める（B8）。2.1.327から、外に出すはずのコマンドが中に残ったことをClaudeが知る |
| 6 未archiveの統合の拒否 | この設計の対象外 | sandboxではなく仕様の流れの規則である。OpenSpecの扱いを決める別の検討に任せる |
| 7 閉じた環境のpushとPRの拒否 | 外す | `unattended` の `autoMode.hard_deny` と、pushを外側が行う運用 |
| 8 「中で動く」の知らせ | 外す | 2.1.327の組み込みの知らせ |
| 9 外す指定のたびの知らせ | 外す | `dev` の `autoMode.soft_deny` の3項目目。回数が閾値を超えたら、外す指定のaskルール（6節） |

規則6だけが残るとき、`bash-guard.sh` は字句解析ごと書き直すか、規則6を別の小さなhookにする。どちらにするかは規則6の扱いが決まってから選ぶ。

### 5.2 そのほか

| 仕組み | 扱い | 代わり |
|---|---|---|
| write-guard（24行）、DirectoryAdded hook（17行）、`allow-repo.sh`（35行）、許可ファイル | 手順3で試し、問題が無ければ外す | `permissions.blockWritesOutsideWorkingDirectories`（2.1.314以降）と組み込みの `/add-dir`。費用として、証拠の報告5.1はEnterWorktreeが使えなくなると書く。`~/.claude/plans` への書き込みも確かめる |
| 閉じた環境（環境の印、`settings-confined.json`、`confined_overlay`、`removed_note`、`install-shared`、`print-settings`、doctorの検査、`lib/confined.sb`、`run_prefix`、`confined_run`、hookのPATHの分岐） | 外す。質問2の答えで時期を決める | 敵対の想定の用途は、`untrusted`（`--restricted`）と `unattended`（境界とその `--settings`）が受け持つ。ユーザー層を読まないので、ADR-0015が見つけた「ユーザー層の値が最低線を緩める」問題がネイティブの起動で消える |
| `settings-admin.json` | `settings.json` に統合する | `dev` |
| `/sandbox-exclude`、`/sandbox-allow-host` とインストーラの `sandbox-exclude`、`sandbox-allow-host`（`bin/uskn-harness` 1359〜1448行） | 外す | 全端末向けは段階のファイルへのPR。端末だけの追加は、利用者が端末別設定 `~/.config/uskn-harness/settings.json` を直接編集する。リポジトリだけの追加は `/sandbox` |
| インストーラの合成（`settings_compose` と集合のマージ） | 縮める | 共通、OS別、端末別設定の3層のマージは残す。環境の種類の層と除外の処理を外す。段階のファイルを写す処理を足す |
| doctorの `bwrap`、`socat`、入れ子の名前空間の確認 | 残す | Linuxで `dev` を使う限り要る（A1、A14） |
| 仮ファイルの判定 `is_placeholder` と `CLAUDE.md` の1行 | 残す。Linuxの問題として扱う | 2.1.326が残骸の不具合を直した。外す判断は、Linuxで仮ファイルが出なくなったことを確かめてから行う |
| verify gateとtextlint-checkがsandboxの外でリポジトリのコードを動かすこと | `dev` と `wide` では受け入れる | `untrusted` はハーネスのhookを読まないので、この経路が無い |

## 6. 移行

### 6.1 手順

一度に1つの変数だけを変え、各手順の前後で同じ集計をとる。各手順は1つのコミットかPRにし、戻せるようにする。

| 手順 | 内容 | 期間の目安 | 戻し方 |
|---|---|---|---|
| 0 | 今の設定のまま、集計を1週間とる。集計の仕組みは6.2のとおり | 1週間 | 無し |
| 1 | Claude Codeを2.1.341以降へ上げる（質問4）。設定は変えない | 3〜5日 | 版を戻す |
| 2 | `dev` を入れる。`allowLocalBinding`、`allowMachLookup`、外に出す道具を7個へ、gitのallowを読み取りへ、`allowWrite` のmiseとpnpm、`autoMode.soft_deny`、askルール。bash-guardの規則5、8、9を外す | 1週間 | コミットを戻してsyncする |
| 3 | `blockWritesOutsideWorkingDirectories` を入れ、write-guard、DirectoryAdded、許可ファイル、bash-guardの規則3を外す | 1週間 | write-guardの組を戻す |
| 4 | `wide` と `untrusted` のファイル、`bin/claude-wide`、`bin/claude-untrusted` を足す。`claude`、`uskn-harness`、`chezmoi` を `wide` へ移す。スキル2つとインストーラの対応する行を外す | 1週間 | コミットを戻す |
| 5 | 閉じた環境の仕組みとbash-guardの規則1、2、4、7を外す。ADR-0009、0011、0012、0015の該当する決定を差し替えるADRを書く | 質問2の答え次第 | コミットを戻す |
| 6 | `unattended` の形を設計の記録として残す。外側のループの製品と端末の土台への引き継ぎは、その製品のリポジトリで扱う | 不定 | 無し |

### 6.2 測るもの

集計は、`~/.claude/projects/*/*.jsonl` の記録から読み取りだけで作る。2026-11-03の集計（`sandbox-rules-revisit` のgrilling.md）と同じ数え方にする。
集計のスクリプトは、部品の台帳とアブレーションの仕組みに置く（合意済みの方針）。この設計では中身を決めない。

| 番号 | 指標 | 基準値 | 目標 |
|---|---|---|---|
| M1 | 外す指定の率：`dangerouslyDisableSandbox: true` の呼び出し ÷ Bashの呼び出し | 846 ÷ 5,733 = 15%（2026-10-26〜31） | 手順2の後に5%未満 |
| M2 | sandboxが原因の失敗の数を、原因の種類（ソケット、ルートの外への書き込み、`.git/config`、ポート、Mach、接続先、認証情報）と用途ごとに数える | 107件。種類の内訳はADR-0012 | 用途U1とU2で、ポートとMachが0件 |
| M3 | 習慣の再実行：中で成功するはずのコマンド（`sed -i`、`python3 -` など）を外で実行した回数 | 記録はあるが数は無い（A11） | 手順0の値から半減 |
| M4 | hookの拒否の数（bash-guard、write-guard）を規則ごとに数える | 手順0で測る | 手順5の後は規則6だけ |
| M5 | classifierの拒否と、権限の確認の数。1セッションあたり | 手順0で測る | 手順2の後に手順0の値以下 |
| M6 | 用途ごとの止まった数：作業ディレクトリをU1〜U10に当てはめ、M2とM4を分ける | 無し | 全用途で手順0以下 |
| M7 | `wide` での起動の割合（`USKN_PROFILE`） | 無し | `dev` で足りない作業の量を示す。割合が高い用途は `dev` に足す候補にする |
| S1 | 別リポジトリを指すgit：`-C`、`--git-dir`、`--work-tree`、`GIT_DIR=` がルートの外を指し、sandboxの外で動いた呼び出し | 手順0で測る | 利用者が求めていないものが0件 |
| S2 | ルートの外への書き込みの試み：sandboxの違反と、`blockWritesOutsideWorkingDirectories` の拒否 | 手順0で測る | 増えないこと |
| S3 | classifierが承認した外す指定の中身を、週に1回10件見る | 無し | I1とI2に反する承認が0件 |

- 見解：M1の基準値の546回は、switchboardの1つのセッションに集中していた（事実）。手順0の集計では、外側のループのセッションを分けて数える。
- 事実：基準値の期間の大半はLinuxの端末と見られる（証拠の報告A10の見解）。手順0の集計に端末のOSを入れる。

### 6.3 緩すぎたときの戻し方

判定の条件は次のとおり。

- S1かS3で、利用者が求めていない別リポジトリへの書き込みか、制限を緩める操作が1件でも見つかったとき。
- 2026-09-05と同じ種類の事象（作業ディレクトリの外のプロジェクトの直接編集）が起きたとき。

戻し方は、小さいものから順に次のとおりにする。

1. 見つかった形を、`dev` の `permissions.deny` か `autoMode.soft_deny` に1行足す。
2. 外す指定の率が下がらないときは、`dev` に `"ask": ["Bash(dangerouslyDisableSandbox:true)"]` を足す。
3. それでも足りないときは、`dev` の接続先を許可リストにし、`autoAllowBashIfSandboxed: true` にする（質問1のB案）。
4. 最後の手段として、外した規則（bash-guardの規則2、write-guard）をgitの履歴から戻す。プラグインの版を固定していれば、前の版へ戻せる。

## 7. 所有者への質問

設計を変える質問だけを残した。証拠の報告の12問のうち残りは、推奨として本文に入れた。

1. `dev` の接続先をどうするか。
   - A案（推奨）：今のまま全ホストを許し、sandboxの中のBashもclassifierが判定する。移行の手順2の後にM5を見て決め直す。
   - B案：よく使うホストの許可リストにし、sandboxの中のBashを自動承認する。許可リストの外は、auto modeのコマンドごとの追加をclassifierが判定する。調査の作業で止まる回数が増えうる。
2. 閉じた環境（別のOSのユーザーと端末の土台）は今使っているか。
   - 使っていなければ、手順5ですぐに外す（推奨）。
   - 使っていれば、その端末で `unattended` の起動が動くことを確かめてから外す。
3. 製品リポジトリに、sandboxへの追加だけを持つ `.claude/settings.json` を置いてよいか。
   - 推奨は「置いてよい」である。クラウドのセッションと外側のループが読める層はこのファイルだけである（F12）。中身は接続先、`allowMachLookup`、外に出す道具の追加に限る。
   - `AGENTS.md` のHard constraintsとADR-0003の扱いを変える決定になる。
4. Claude Codeを2.1.341以降へ上げてよいか。推奨は、手順1として設定の変更と分けて上げることである。上げると、sandboxの中から `~/.ssh` などを読めなくなる。
5. エージェントに開発サーバーとiOS Simulatorを動かさせるか。推奨は「動かさせる」で、`dev` に `allowLocalBinding` と `allowMachLookup` を入れる。利用者が自分で動かすなら、2つとも外す。

## 8. 確認できなかったこと

- `--restricted` のもとで、`--settings` の `defaultMode: "auto"` と `autoMode` が適用されるか。
- `--restricted` の `--tools` に渡すツールの名前の一覧。
- `strictAllowlist: true` と、auto modeのコマンドごとの接続先の追加の関係。
- iOS SimulatorとPlaywrightに要る `allowMachLookup` のサービス名と、ワイルドカードを書けるか。
- pnpmのstoreの実際の場所。
- `sandbox.credentials` の完全なスキーマと、2.1.332に未知のキーを書いたときの検証の動作。
- `blockWritesOutsideWorkingDirectories` が、EnterWorktree、`claude -w`、`~/.claude/plans`、auto memoryに与える影響。
- 外に出したgitの `GIT_DIR=<path> git commit`（代入を前に付けた形）が、`excludedCommands` に当たるか。
- `Bash(git *)` を外した後、gitの書き込みのたびのclassifierの待ち時間。
- `claude plugin eval` の隔離が、プラグインのhookをsandboxの中で動かすか。

## 付録：出典

- scratchpadの文書：`redesign-sandbox-evidence.md`、`facts-sandbox.md`、`current-assessment.md`、`redesign-pstack.md`
- リポジトリ（HEAD `1728c20`）
    - `templates/user/settings.json`、`settings-admin.json`、`settings-confined.json`
    - `templates/user/settings-linux.json`、`settings-darwin.json`
    - `docs/adr/0009-bash-sandbox.md`、`0010-add-dir-records-allow.md`、`0011-narrow-sandbox-scope.md`
    - `docs/adr/0012-sandbox-rules-revisit.md`、`0015-confined-environment.md`、`0016-loop-outside-harness.md`
    - `plugins/uskn-harness/hooks/scripts/bash-guard.sh`（冒頭の規則の説明）、`plugins/uskn-harness/hooks/hooks.json`
    - `bin/uskn-harness` の290〜410行（設定の合成）
    - `openspec/changes/archive/2026-11-03-sandbox-rules-revisit/grilling.md`
- 実行したコマンド：`claude --help`（2.1.332）
- 公式文書（`facts-sandbox.md` が2026-12-11に取得）
    - https://code.claude.com/docs/en/sandboxing
    - https://code.claude.com/docs/en/settings
    - https://code.claude.com/docs/en/settings-reference
    - https://code.claude.com/docs/en/permission-modes
    - https://code.claude.com/docs/en/permissions
    - https://code.claude.com/docs/en/auto-mode-config
    - https://code.claude.com/docs/en/headless
    - https://code.claude.com/docs/en/sandbox-environments
    - https://code.claude.com/docs/en/cloud-environments
    - https://code.claude.com/docs/en/plugins/manifest-reference
    - https://code.claude.com/docs/en/changelog
