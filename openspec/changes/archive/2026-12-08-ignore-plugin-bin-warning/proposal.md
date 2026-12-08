# Proposal

## Why

2026-12-08、CIの`make verify`が`claude plugin validate --strict`で失敗した。CIは最新のClaude Codeを入れる。新しい版は、プラグインの`bin/`にファイルがあると「claude.aiはこのプラグインを受け付けない」と警告し、`--strict`はこれを失敗として扱う。
このハーネスはclaude.aiへプラグインを出さない。プラグインの`bin/`のコマンドは、Claude Codeが読み込んでPATHに入れるので、スキルから呼べる。この警告のためにコマンドの置き場を変える理由は無い。

## What Changes

- `make verify`のプラグインの検証は、`--strict`で失敗したとき、警告を見分ける。
  - 警告が、`bin/`にファイルがあるというclaude.ai向けのものだけなら、検証を通し、その旨を1行出す。
  - ほかの警告が1つでもあるか、`--strict`を付けない検証も失敗するなら、今までどおり失敗する。
- この判定をスクリプトにし、偽物の`claude`でテストする。

## Capabilities

### New Capabilities

- なし。

### Modified Capabilities

- `claude-plugin-packaging`：「検証を通る」に、claude.ai向けの`bin/`の警告だけは失敗として扱わないことを足す。

## Impact

- `Makefile`の`verify-plugin`と、判定のスクリプト、そのテスト。
- CIは、最新のClaude Codeで`bin/`の警告が出ても通る。ほかの警告では今までどおり失敗する。
