# Tasks

## 1. 規則

- [x] 1.1 `plugins/uskn-harness/hooks/tests/common.bats`に、規則のテストを先に書く。macOSで`sandbox-exec`があるときだけ動かす。対象は5つ。`ROOT`の下と`TMP`の下へは書ける。`HOME`の下の`.claude/settings.json`へは書けない。`GITDIR`を渡すと、その下へ書ける。`SECRETS`の下は、`ROOT`の中にあっても書けない。テストが失敗することを確かめる
- [x] 1.2 `plugins/uskn-harness/hooks/scripts/lib/confined.sb`を、design.mdのD2の形に直す。1.1のテストが通ることで確かめる

## 2. 規則へ値を渡す

- [x] 2.1 `run_prefix`と`confined_run`のテストを先に直す。閉じた環境では、`ROOT`、`HOME`、`TMP`と、あれば`GITDIR`が`-D`で渡ることを確かめる。テストが失敗することを確かめる
- [x] 2.2 `lib/common.sh`の`run_prefix`と`confined_run`を、リポジトリのルートを受け取る形に直す。verify gate、textlint-check、terms-check、`tree_fingerprint`の呼び出しを合わせる。2.1のテストと、hookのテスト全体が通ることで確かめる

## 3. 文書

- [x] 3.1 `docs/setup-new-machine.md`の「hookの規則」の節と、`docs/adr/0015-confined-environment.md`に、書き込みの禁止と許す場所を書く。書いた名前が実在することと、`make verify`が通ることで確かめる
