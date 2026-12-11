# Proposal

## Why

読み上げ通知は、VOICEVOXでも `say` でも、日本語の文の中の英単語（リポジトリの名前、`Claude`、`PR` など）を聞き取りにくい読みで発話する。
ユーザーは、英単語をカタカナ語に変えてから読み上げることを求めた。発話のたびにLLMを呼ばず、辞書に無い語だけをセッション中のスキルで直す（grilling.md）。

## What Changes

- 英単語をカタカナ語に変えるコマンド `claude-notify-kana` を `plugins/uskn-notify/bin/` に足す。変換は、ユーザーの辞書、大文字の略語の1文字ずつの読み、kanalizerによる推定の順に試す。kanalizerが無い端末では、辞書と略語に無い語を英字のまま残す
- `claude-notify` は、発話と転送の前に、メッセージを `claude-notify-kana` に通す。変換に失敗したときは元の文で発話する
- kanalizerを入れるコマンド `install-kanalizer` を足す。VOICEVOX ENGINEと同じopt-inで、syncは入れない
- 辞書に読みを足すスキル `notify-kana` を足す。Claudeが語の読みを決め、dotfilesが配る辞書（chezmoiの元ファイル）に書き、`chezmoi apply` で反映する
- `deps.json` にkanalizerの版を固定する

対象外は次のとおり。Windowsネイティブの `claude-notify.ps1` の単独の経路、VOICEVOXのユーザー辞書への登録、発話の中での `claude -p` の呼び出し。
辞書の初期の中身と、dotfilesの `.chezmoiignore` の変更は、dotfilesのリポジトリで扱う。

## Capabilities

### New Capabilities

- `notify-kana`: 読み上げの前に英単語をカタカナ語へ変える規則と、辞書に読みを足すスキル

### Modified Capabilities

- `notify-plugin`: `bin/` のコマンドに `claude-notify-kana` と `install-kanalizer` を足して9つにする。opt-inのものに `install-kanalizer` を足す

## Impact

- `plugins/uskn-notify/bin/`：`claude-notify` の変更、`claude-notify-kana`（Python）と `install-kanalizer`（bash）の追加
- `skills/notify-kana/SKILL.md` の追加
- `bin/tests/notify-plugin.bats` とその他のテスト、`plugins/uskn-notify/README.md`、`deps.json`
- 依存：kanalizer 0.1.1（MIT、VOICEVOXのプロジェクトが公開）。専用のvenvに入れ、ハーネスの他の部分は使わない
