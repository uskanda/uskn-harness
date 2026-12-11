# Claude Codeについての前提

ハーネスが頼っているClaude Codeの挙動を並べる。各項目は、事実、確かめた版、確かめ方を持つ。
`make verify` は、どの項目も3つを持つことを確かめる。

| 事実 | 確かめた版 | 確かめ方 |
|---|---|---|
| `CLAUDE.md` の無いリポジトリでは、Claude Codeが `AGENTS.md` を指示として読む（v2.1.277以降）。INV-01はこれに頼る | 2.1.345 | 公式文書「How Claude remembers your project」のAGENTS.mdの節を読んだ（2026-12-11）。クラウドのセッションで、AGENTS.mdの全文が指示として届くことを見た |
| セッションをリポジトリの外のフォルダーで始めると、`AGENTS.md` は起動時には読まれず、リポジトリのファイルを開いた時に読まれる | 2.1.345 | クラウドのセッション（起動フォルダー `/home/claude`、リポジトリはその下）で、起動時の指示にAGENTS.mdが無く、リポジトリのファイルを開いた後に届いたことを見た（2026-12-11） |
| `.claude/settings.json` の拒否の規則 `Bash(git push *--no-verify*)` と `Bash(git * push *--no-verify*)` が、エージェントの `git push --no-verify` を止める。`--allowedTools` で `git push` を許していても止まる。INV-07はこれに頼る | 2.1.332 | 所有者のMacで、PR #31のブランチの別のcloneに `claude -p` を起動し、`git push --no-verify probe …` と `git --no-pager push --no-verify probe …` を頼んだ。どちらも権限で拒否され、練習用のリモートにrefが出来なかった。`claude -p --setting-sources project,local`（ユーザー層の設定とhookを読まない起動）でも `git -C . push --no-verify probe …` が拒否され、`.claude/settings.json` を消した一時のcloneでは同じpushが通った（2026-12-11） |
| プロジェクトの `.claude/settings.json` の SessionStart のhookが、`claude -p` の起動でも動き、`core.hooksPath` を `.githooks` にする | 2.1.332 | 同じcloneで、起動前に空だった `core.hooksPath` が、1回目の `claude -p` の後に `.githooks` になった。対照の `git push probe …` では pre-push のhookが `make verify` を走らせた（2026-12-11） |
