# Proposal

## Why

閉じた環境のhookは、リポジトリのコードを`sandbox-exec`の規則の中で動かす。いまの規則は書き込みを禁じていない。
そのため、検証規約やtextlintの設定に書いたコードが、ユーザー層の設定、シェルの設定、LaunchAgentsを書き換えられる。
ユーザー層の設定は、端末の土台が渡すsandboxの最低線を緩められる。これは2026-11-25に実機で確かめた。

## What Changes

- `confined.sb`は、書き込みを既定で禁じる。許すのは次の場所だけにする。
  - 検査するリポジトリのルートと、そのリポジトリの共有の`.git`ディレクトリ。
  - 一時ディレクトリ（`/private/tmp`と、OSのユーザーごとの一時ディレクトリ）。
  - 決まったキャッシュ（`~/.cache`、`~/.npm`、`~/Library/Caches`）。
  - `/dev/null`などの出力先。
- hookは、規則を呼ぶときに、リポジトリのルートと共有の`.git`ディレクトリを規則へ渡す。
- 秘密の置き場の読み書きの禁止と、外への接続の禁止は変えない。

## Capabilities

### New Capabilities

- なし。

### Modified Capabilities

- `confined-hook-sandbox`：「規則が禁じるもの」に、許した場所の外への書き込みの禁止を足す。

## Impact

- 規則の`plugins/uskn-harness/hooks/scripts/lib/confined.sb`を直す。
- `lib/common.sh`の`run_prefix`と、それを呼ぶverify gate、textlint-check、terms-checkを直す。
- テスト：`plugins/uskn-harness/hooks/tests/common.bats`ほか。
- 閉じた環境の検証規約が、許した場所の外へ書くと失敗する。管理者の環境は変わらない。
