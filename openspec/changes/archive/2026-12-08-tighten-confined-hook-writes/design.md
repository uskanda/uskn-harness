# Design

## Context

動機はproposal.mdのWhyにある。いまの`run_prefix`は、`sandbox-exec -f confined.sb`に`SECRETS`だけを渡す。規則はリポジトリの場所を知らない。

## Goals / Non-Goals

**Goals:**

- hookから動くリポジトリのコードが、ユーザー層の設定、シェルの設定、LaunchAgentsへ書けないこと。

**Non-Goals:**

- 読み取りを絞ること。秘密の置き場の禁止は今のまま。
- 許す場所を、環境の印や端末別の設定で増やせるようにすること。必要になったら別の変更で扱う。

## Decisions

### D1 規則へ渡す値

`run_prefix`は、引数でリポジトリのルートを受け取る。規則へは次の値を`-D`で渡す。

- `ROOT`：リポジトリのルート（symlinkを解決した絶対パス）。
- `GITDIR`：共有の`.git`ディレクトリ（`git_common_dir`）。リポジトリの外にあるworktreeのためである。無ければ渡さない。
- `HOME`：キャッシュの場所を決めるため。
- `TMP`：OSのユーザーごとの一時ディレクトリ（`TMPDIR`を解決したもの）。

`GITDIR`を求めるgitは、規則の外で実行しない。`git_common_dir`は`.git/config`を読むので、規則の中で実行する。そのとき、書き込みの許可は`ROOT`だけで足りる。

textlint-checkは、ルートを決める前にgitを1回実行する。このときの`ROOT`は、書いたファイルのディレクトリにする。

### D2 規則の形

`(deny file-write*)`を既定にし、許す場所を`(allow file-write* (subpath ...))`で並べる。`/dev/null`、`/dev/tty`、`/dev/dtracehelper`は`literal`で許す。秘密の置き場の禁止は最後に置き、許した場所の中にあっても禁じる。

代案：守る場所だけを並べて禁じる形は採らない。一覧から漏れた場所が守られないためである（端末の土台のgrillingの第2ラウンドQ6）。

## Risks / Trade-offs

- 検証規約が、許した場所の外へ書くと失敗する。
  - 例は、ホームの下の別のキャッシュ（`~/.gradle`など）である。
  - 対策：失敗は検証の失敗として見えるので、必要になったら許す場所を足す変更を出す。
- 規則の書式は、macOSの版で変わることがある。
  - 対策：テストでは、規則を実際に`sandbox-exec`で動かし、書けることと書けないことの両方を確かめる。macOSでないときは飛ばす。
