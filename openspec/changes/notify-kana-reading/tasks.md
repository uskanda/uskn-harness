# Tasks

## 1. 変換のコマンド

- [x] 1.1 `bin/tests/notify-plugin.bats` に、notify-kanaのシナリオを失敗するテストとして書く。対象は「辞書の読み」「辞書の場所と形式」「大文字の略語」「推定の無い端末」「英単語以外は変えない」である。`bats bin/tests/notify-plugin.bats` で失敗を確かめる
- [x] 1.2 `plugins/uskn-notify/bin/claude-notify-kana` を書き、1.1のテストを通す
- [x] 1.3 `bin/tests/notify-plugin.bats` に「推定の読み」のテストを書く。kanalizerの代わりの小さなモジュールを `PYTHONPATH` に置き、テストを通す

## 2. 発話の前の変換

- [x] 2.1 `bin/tests/notify-plugin.bats` に「発話の前の変換」と「変換の失敗」のテストを書く。curlとafplayの代役を使い、失敗を確かめる
- [x] 2.2 `plugins/uskn-notify/bin/claude-notify` から `claude-notify-kana` を呼ぶ。venvのPythonを優先し、2.1のテストを通す

## 3. kanalizer の導入

- [x] 3.1 `deps.json` にkanalizer 0.1.1を足す
- [x] 3.2 `plugins/uskn-notify/bin/install-kanalizer` を書く。venvの作成、固定した版の導入、`uninstall` を持つ。pipを代役にしたテストで、venvの場所と版を確かめる
- [x] 3.3 `bin/tests/notify-plugin.bats` で、syncが `install-kanalizer` を実行せず、venvを作らないことを確かめる

## 4. スキル

- [x] 4.1 `skills/notify-kana/SKILL.md` を書き、`bin/tests/skill-*.bats` の検査が通ることを確かめる
- [x] 4.2 `skills/notify-kana/SKILL.md` の手順で辞書を書き換える。新しい語の追加と既にある語の置き換えを、用意した辞書で行い、`claude-notify-kana` の出力で確かめる

## 5. 文書と仕上げ

- [x] 5.1 `plugins/uskn-notify/README.md` に、変換の順番、辞書の場所、`install-kanalizer`、スキルを書く
- [ ] 5.2 `install-kanalizer` を実機のmacOSで実行し、`claude-notify` が辞書に無い語をカタカナで発話することを聞いて確かめる
- [x] 5.3 `make verify` を通す
