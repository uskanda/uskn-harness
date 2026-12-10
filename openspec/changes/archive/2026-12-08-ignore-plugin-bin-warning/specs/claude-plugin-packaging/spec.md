## MODIFIED Requirements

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
