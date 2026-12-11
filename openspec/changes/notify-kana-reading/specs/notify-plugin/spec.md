## MODIFIED Requirements

### Requirement: プラグインの中身
`plugins/uskn-notify/` は、`.claude-plugin/plugin.json`、`hooks/hooks.json`、`bin/` を持たなければならない（MUST）。
`bin/` には次の9つのコマンドを置く。

- `claude-notify`、`claude-notify.ps1`、`claude-notify-hook`、`claude-notify-nag`
- `claude-notify-daemon`、`claude-notify-ntfy-sub`
- `install-voicevox-engine`
- `claude-notify-kana`、`install-kanalizer`

dotfilesから移したコマンドの振る舞いは、dotfilesが配っていたものと同じにする。ただし `claude-notify` は、発話の前に英単語をカタカナ語へ変える（notify-kana）。

#### Scenario: symlink で読み込む
- **WHEN** `~/.claude/skills/uskn-notify` が `plugins/uskn-notify` へのsymlinkである
- **THEN** `claude plugin list` に `uskn-notify@skills-dir` が現れる

### Requirement: opt-in の常駐はユーザーが入れる
syncは、受信の常駐プロセス、ntfyの購読、VOICEVOX ENGINE、kanalizerを新しく入れてはならない（MUST NOT）。
これらはユーザーがコマンドを実行して入れる。
コマンドは次の4つ。

- `claude-notify-daemon install`、`claude-notify-ntfy-sub install`
- `install-voicevox-engine`、`install-kanalizer`

#### Scenario: 新しい macOS 端末
- **WHEN** LaunchAgentの無いmacOS端末でsyncを実行する
- **THEN** `~/Library/LaunchAgents` に通知のplistは作られない

#### Scenario: kanalizer を入れない
- **WHEN** kanalizerの無い端末でsyncを実行する
- **THEN** kanalizerのvenvは作られない
