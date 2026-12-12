# claude-plugin-packaging Specification

## Purpose
ハーネスのhookをClaude Codeに配るための最小のプラグイン。skills-dirプラグインとしてsymlinkで読み込まれ、marketplaceを要しない。

## Requirements

### Requirement: プラグインの構成
`plugins/` の下の各プラグインは、`.claude-plugin/plugin.json` と `hooks/hooks.json` を持たなければならない（MUST）。
`plugin.json` はディレクトリ名と同じname、version、description、authorを持つ。
hookのコマンドは、`${CLAUDE_PLUGIN_ROOT}` 起点の相対パスで自身のプラグインの中のファイルを参照する。
プラグイン外へ向くsymlinkを含んではならない（MUST NOT）。

#### Scenario: symlink で読み込む
- **WHEN** `~/.claude/skills/uskn-harness` が `plugins/uskn-harness` へのsymlinkである
- **THEN** `claude plugin list` に `uskn-harness@skills-dir` がloadedとして現れ、SessionStart hookが登録される

#### Scenario: 2 つ目のプラグイン
- **WHEN** `~/.claude/skills/uskn-notify` が `plugins/uskn-notify` へのsymlinkである
- **THEN** `claude plugin list` に `uskn-notify@skills-dir` がloadedとして現れ、Stop hookが登録される

### Requirement: 検証を通る
`plugins/` の下の各プラグインについて、`claude plugin validate --strict` が成功しなければならない（MUST）。`make verify` はこの検証を含む。
ただし、次の2つを満たすときは成功とみなす。
1つは、`--strict` を付けない検証が成功すること。もう1つは、`--strict` で出た警告が、プラグインの `bin/` にファイルがあるというclaude.ai向けの警告だけであること。
このハーネスはclaude.aiへプラグインを出さないためである。成功とみなしたときは、その旨を出力に書く。

#### Scenario: CI
- **WHEN** `make verify` を実行する
- **THEN** `plugins/uskn-harness` と `plugins/uskn-notify` の検証が実行され、どちらかが失敗すればverifyも失敗する

#### Scenario: bin の警告だけ
- **WHEN** `claude plugin validate --strict` が、`bin/` にファイルがあるというclaude.ai向けの警告1つだけで失敗し、`--strict` を付けない検証は成功する
- **THEN** そのプラグインの検証は成功とみなされ、出力にclaude.ai向けの警告を除いた旨が書かれる

#### Scenario: ほかの警告もある
- **WHEN** `claude plugin validate --strict` が、`bin/` の警告と、別の警告で失敗する
- **THEN** そのプラグインの検証は失敗し、verifyも失敗する

### Requirement: スキルを同梱しない
`plugins/` の下の各プラグインは `skills/` を持たず、スキルの配布は `sync` のsymlinkに委ねなければならない（MUST）。

#### Scenario: 名前の衝突を避ける
- **WHEN** `~/.claude/skills/commit` がsymlinkで導入されている
- **THEN** `uskn-harness:commit` のような名前空間付きの重複は現れない

### Requirement: hook の起動条件
`hooks.json` は、対象のファイルが決まっているhookに `if` を付けなければならない（MUST）。
textlint-checkとterms-checkは、Writeに `Write(**/*.md)`、Editに `Edit(**/*.md)` を付ける。
grilling-guardは、Writeに `Write(**/openspec/changes/**)`、Editに `Edit(**/openspec/changes/**)` を付ける。
`if` は1つの規則しか持てないので、ツールごとにmatcherを分け、そのツールの規則を1つずつ書く。
write-guard、bash-guard、SessionStartとStopのhookには `if` を付けない。

#### Scenario: Markdown 以外の編集
- **WHEN** `if` を解するClaude Codeで、作業ディレクトリの `src/a.ts` をEditする
- **THEN** textlint-checkとterms-checkは起動しない

#### Scenario: hooks.json の構成
- **WHEN** `hooks.json` のPostToolUseを読む
- **THEN** textlint-checkとterms-checkは、matcherが `Write` の項目と `Edit` の項目に1つずつある
- **AND** `if` は、`Write` の項目では `Write(**/*.md)`、`Edit` の項目では `Edit(**/*.md)`

### Requirement: if を解さない版での絞り込み
`if` で絞るhookのスクリプトは、同じ条件を自分で確かめなければならない（MUST）。
`if` を解さない版のClaude Codeでは、hookがすべての書き込みで起動するからである。

#### Scenario: 古い版での Markdown 以外の編集
- **WHEN** `src/a.ts` のEditの入力を、textlint-checkとterms-checkのスクリプトに直接渡す
- **THEN** 2つのスクリプトは何も出力せず、終了コード0で終わる

### Requirement: スキル向けの短いコマンド
プラグインは `bin/` に、スキルがBashで呼ぶ補助スクリプトの短いコマンドを持たなければならない（MUST）。
`uskn-repo-context` は `session-start.sh` を、`uskn-terms-check` は `terms-check.sh` を、同じ引数で実行する。
`uskn-archive-check` も同じく、`archive-check.sh` を同じ引数で実行する。
`uskn-diff-check` も同じく、`diff-check.sh` を同じ引数で実行する。
終了コードと出力は、元のスクリプトと同じにする。
プラグインがsymlinkを通して読み込まれていても動く。

#### Scenario: ブランチモデルの取得
- **WHEN** gitリポジトリの中で `uskn-repo-context --plain branches` を実行する
- **THEN** `session-start.sh --plain branches` と同じ4行が出力される

#### Scenario: 用語の検査
- **WHEN** 実在しない名前を含む文書に `uskn-terms-check` を実行する
- **THEN** 指摘が出力され、終了コードは1

#### Scenario: 未archiveの変更の判定
- **WHEN** 未archiveの変更を足したブランチで `uskn-archive-check --base origin/main` を実行する
- **THEN** `archive-check.sh --base origin/main` と同じ出力と終了コードになる

#### Scenario: 差分の検査
- **WHEN** テストファイルを消したブランチで `uskn-diff-check --base origin/main` を実行する
- **THEN** `diff-check.sh --base origin/main` と同じ出力と終了コードになる

### Requirement: スキルは短いコマンドで呼ぶ
スキルは、`session-start.sh` と `terms-check.sh` を `hooks/scripts/` の長いパスで呼んではならない（MUST NOT）。
代わりに `uskn-repo-context` と `uskn-terms-check` を使う。

#### Scenario: スキルの監査
- **WHEN** `skills/` の下の `SKILL.md` を `hooks/scripts/session-start.sh` と `hooks/scripts/terms-check.sh` で検索する
- **THEN** 一致しない

### Requirement: DirectoryAdded の配線
`plugins/uskn-harness/hooks/hooks.json` は、`DirectoryAdded` に、追加されたディレクトリを記録するhookを1つ登録しなければならない（MUST）。
matcherと `if` は付けない。`slash_command` と `register_repo_root` の両方で起動するため。

#### Scenario: hooks.json の構成
- **WHEN** `hooks.json` の `DirectoryAdded` を読む
- **THEN** hookは1つで、matcherと `if` のどちらも持たない

### Requirement: 未archiveの変更の判定
`uskn-archive-check --base <ref>` は、未archiveの変更を1行に1つ出力しなければならない（MUST）。
対象は、`<ref>` とHEADのmerge-baseからHEADまでの差分で手を付けられ、HEADでまだarchiveされていない変更である。
変更とは `openspec/changes/<name>/` のことで、`openspec/changes/archive/` の下は数えない。
HEADの木で `openspec/changes/<name>/.archive-later` を持つ変更は、出力してはならない（MUST NOT）。
終了コードは、出力があれば1、無ければ0とする。
判定は、gitだけで行う。

#### Scenario: 変更を足したブランチ
- **WHEN** `origin/main` から分かれ、`openspec/changes/add-x/proposal.md` をコミットしたブランチで実行する
- **THEN** `add-x` が出力され、終了コードは1

#### Scenario: archive 済み
- **WHEN** 同じブランチで、`add-x` を `openspec/changes/archive/` へ移してコミットした後に実行する
- **THEN** 何も出力されず、終了コードは0

#### Scenario: archive保留の宣言
- **WHEN** `openspec/changes/add-x/.archive-later` もコミットしたブランチで実行する
- **THEN** 何も出力されず、終了コードは0

#### Scenario: ブランチが手を付けていない変更
- **WHEN** `origin/main` にもとからある変更 `old-y` に、ブランチが手を付けていない
- **THEN** `old-y` は出力されない

### Requirement: 判定できないときの終了コード
`<ref>` が無いときや、作業ツリーの外で実行したときなど判定できないとき、`uskn-archive-check` は終了コード2で終わり、標準エラーに理由を出さなければならない（MUST）。

#### Scenario: 比べる先が無い
- **WHEN** `origin/main` の無いリポジトリで `uskn-archive-check --base origin/main` を実行する
- **THEN** 終了コードは2で、標準出力は空
