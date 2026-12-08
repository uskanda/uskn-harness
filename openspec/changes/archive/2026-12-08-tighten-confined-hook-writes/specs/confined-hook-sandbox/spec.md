## MODIFIED Requirements

### Requirement: 規則が禁じるもの
規則は、環境の印の `secrets` が指すディレクトリの下の読み書きを禁じなければならない（MUST）。
規則は、外への接続を禁じなければならない（MUST）。ただし `localhost` への接続は許す。
規則は、許した場所の外への書き込みを禁じなければならない（MUST）。
許す場所は、検査するリポジトリのルート、そのリポジトリの共有の `.git` ディレクトリ、一時ディレクトリ、`/dev/null` などの出力先である。
ほかに、決まったキャッシュ（`~/.cache`、`~/.npm`、`~/Library/Caches`）への書き込みも許す。
これ以外の操作は、OSのユーザーの権限に任せる。
印に `secrets` が無いときは、接続と書き込みの禁止だけを使う。

#### Scenario: 秘密を読む検証
- **WHEN** 閉じた環境のmacOSで、検証規約が `secrets` の下のファイルを `cat` する
- **THEN** 読み取りは拒否され、検証は失敗としてblockされる

#### Scenario: 外へ送る検証
- **WHEN** 閉じた環境のmacOSで、検証規約が `curl https://example.com` を実行する
- **THEN** 接続は拒否される

#### Scenario: 手元のテスト用のサーバー
- **WHEN** 閉じた環境のmacOSで、検証規約が `localhost` で待つテスト用のサーバーへ接続する
- **THEN** 接続は通る

#### Scenario: ユーザー層の設定を書き換える検証
- **WHEN** 閉じた環境のmacOSで、検証規約が `~/.claude/settings.json` に書き込む
- **THEN** 書き込みは拒否され、ファイルは変わらない

#### Scenario: リポジトリと一時ディレクトリへの書き込み
- **WHEN** 閉じた環境のmacOSで、検証規約がリポジトリの中と `$TMPDIR` の下にファイルを作る
- **THEN** どちらの書き込みも通る

#### Scenario: worktree の git
- **WHEN** 閉じた環境のmacOSで、worktreeの中でhookがgitを実行し、gitが共有の `.git` ディレクトリへ書く
- **THEN** 書き込みは通る
