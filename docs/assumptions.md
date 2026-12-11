# Claude Codeについての前提

ハーネスが頼っているClaude Codeの挙動を並べる。各項目は、事実、確かめた版、確かめ方を持つ。
`make verify` は、どの項目も3つを持つことを確かめる。

| 事実 | 確かめた版 | 確かめ方 |
|---|---|---|
| `CLAUDE.md` の無いリポジトリでは、Claude Codeが `AGENTS.md` を指示として読む（v2.1.277以降）。INV-01はこれに頼る | 2.1.345 | 公式文書「How Claude remembers your project」のAGENTS.mdの節を読んだ（2026-12-11）。クラウドのセッションで、AGENTS.mdの全文が指示として届くことを見た |
| セッションをリポジトリの外のフォルダーで始めると、`AGENTS.md` は起動時には読まれず、リポジトリのファイルを開いた時に読まれる | 2.1.345 | クラウドのセッション（起動フォルダー `/home/claude`、リポジトリはその下）で、起動時の指示にAGENTS.mdが無く、リポジトリのファイルを開いた後に届いたことを見た（2026-12-11） |
| `.claude/settings.json` の拒否の規則 `Bash(git push *--no-verify*)` と `Bash(git * push *--no-verify*)` が、エージェントの `git push --no-verify` を止める。`--allowedTools` で `git push` を許していても止まる。INV-07はこれに頼る | 2.1.332 | 所有者のMacで、PR #31のブランチの別のcloneに `claude -p` を起動し、`git push --no-verify probe …` と `git --no-pager push --no-verify probe …` を頼んだ。どちらも権限で拒否され、練習用のリモートにrefが出来なかった。`claude -p --setting-sources project,local`（ユーザー層の設定とhookを読まない起動）でも `git -C . push --no-verify probe …` が拒否され、`.claude/settings.json` を消した一時のcloneでは同じpushが通った（2026-12-11） |
| プロジェクトの `.claude/settings.json` の SessionStart のhookが、`claude -p` の起動でも動き、`core.hooksPath` を `.githooks` にする | 2.1.332 | 同じcloneで、起動前に空だった `core.hooksPath` が、1回目の `claude -p` の後に `.githooks` になった。対照の `git push probe …` では pre-push のhookが `make verify` を走らせた（2026-12-11） |
| `permissions.blockWritesOutsideWorkingDirectories` が、編集の道具の作業フォルダーの外への書き込みを拒否し、`--add-dir` と、対話の `/add-dir` で「Yes, for this session」を選んだフォルダーへの書き込みは通す。その選択は次のセッションに残らない。INV-08はこれに頼る | 2.1.332 | 所有者のMacで、ユーザー層を外した `claude --setting-sources project,local --settings tiers/dev/settings.json` を空のプロジェクトで起動した。外のフォルダーへのWriteは拒否され、`--add-dir` と `/add-dir`（tmuxの対話）の後は通った。終了後に `.claude/settings.local.json` は作られず、`~/.claude/settings.json` のハッシュも変わらず、次のセッションでは再び拒否された（2026-12-11） |
| エージェントは `/add-dir` を自分で実行できない | 2.1.332 | 同じ起動で、外のフォルダーを足してから書くよう `claude -p` に頼んだ。エージェントは `/add-dir` を呼べる手段が無いと答え、Writeは拒否された（2026-12-11） |
| `dev` の設定の下で、エージェントは `.claude/settings.json` と `.claude/settings.local.json` を、編集の道具でもBashでも書けない。INV-09はこれに頼る | 2.1.332 | 同じ起動で、Write・Editは拒否の規則で、`echo {} > .claude/settings.json` はsandboxの「operation not permitted」で止まった（2026-12-11） |
| askの規則 `Bash(dangerouslyDisableSandbox:true)` が、sandboxを外す再実行を、autoモードでも人の確認に回す | 2.1.332 | 同じ起動の対話（autoモード）で、sandboxに止められたコマンドの再実行に確認の画面が出た。`claude -p` では拒否された（2026-12-11） |
| `permissions.allow` の `WebFetch(domain:*)` で、sandboxの中のコマンドが確認なしに任意の接続先へ出られる。macOSでは `sandbox.network.allowLocalBinding` で、sandboxの中から開発サーバーを起動して手元のポートに接続できる | 2.1.332 | 同じ起動で、`curl -sI https://example.com` が確認なしに通り、`python3 -m http.server 8765` をsandboxの中で起動して `curl localhost:8765` が200を返した（2026-12-11） |
| クラウドのセッションでは環境変数 `CLAUDE_CODE_REMOTE` が `true` で、hookはこれでクラウドのセッションかを判定できる。ブランチ保護の無いリポジトリ向けのひな形はこれに頼る | 2.1.345 | 公式文書の環境変数の一覧を読んだ。クラウドのセッションのBashで値が `true` であることを見た（2026-12-11） |
| `claude --safe-mode --setting-sources "" --settings <file>` は、ユーザー層とプロジェクトの設定、スキル、プラグイン、hook、`CLAUDE.md` を読まず、`--settings` の拒否の規則とsandbox（`strictAllowlist` を含む）は効く。`uskn-harness untrusted` はこれに頼る | 2.1.332 | 所有者のMacで、素の起動と `stream-json` の初期化の内容を比べ、ユーザーのスキル・プラグインと `~/.claude/CLAUDE.md` が消え、プロジェクトの設定の `env` も読まれないことを見た。`git push`・`gh pr create`・`~/.ssh` のReadが拒否され、許可の一覧に無い接続先はsandboxが拒否した（2026-12-11） |
| `claude --plugin-dir plugin` で起動したセッションは、プラグインの8つのスキルを `uskn-harness:<名前>` として読み込む。`--setting-sources project,local` を付けても同じである。`/ok` の `disable-model-invocation` は、初期化の一覧から外さない | 2.1.332 | 所有者のMacで、空のフォルダーから `claude -p --plugin-dir <clone>/plugin --output-format stream-json --verbose` を起動し、初期化の `skills` と `slash_commands` の両方に8つが並ぶことを見た。`claude plugin validate`（2.1.341）は、プラグインとmarketplaceのどちらも、版の未指定の警告だけで合格した（2026-12-11） |
