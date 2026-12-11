# Design

## Context

`claude-notify` は、メッセージを受け取り、macOSではVOICEVOX、だめなら `say` で発話する。SSHとdevcontainerでは手元の受信へ転送し、受信は手元の `claude-notify` を呼ぶ。
メッセージは `claude-notify-hook` が組み立て、リポジトリの名前や英語の語を含むことが多い。
VOICEVOXと `say` は、日本語の文の中の英単語を、英語の発音でもカタカナ語の発音でもない読みで発話する。

## Goals / Non-Goals

**Goals:**

- 発話の前に、英単語をカタカナ語へ変える。発話の遅れは数十ミリ秒に収める
- ユーザーが直した読みを、dotfilesの辞書として全端末に配る
- kanalizerとPythonの無い端末で、今と同じ発話を保つ

**Non-Goals:**

- 発話の中でLLMを呼ぶこと（grilling.md）
- Windowsネイティブの単独の経路、VOICEVOXのユーザー辞書
- 英語の文全体を自然に読むこと。対象は日本語の文に混ざる語である

## Decisions

### 変換を別のコマンドにする

変換は `claude-notify-kana`（Python 3.9以上、標準のモジュールだけ）に置き、`claude-notify` から呼ぶ。
`claude-notify-hook` が組み立てるメッセージも、受信の経由も、最後は `claude-notify` を通るので、1か所で足りる。
リモートで変換した文を手元の受信がもう一度変換しても、英単語が残っていないので結果は変わらない。
独立したコマンドにすると、スキルが読みを確かめるときにも使える。

### 変換の順番

1. 辞書の綴りどおりの行、次に大文字と小文字を区別しない行
2. 2文字から6文字の大文字だけの語は、英字の名前を1文字ずつ並べる（`PR` → `ピーアール`）。7文字以上は略語とみなさない
3. kanalizerが使えるときは、その推定。kanalizerは小文字の綴りを受け取るので、`camelCase` と英字と数字の境目で分け、部分ごとに推定してつなぐ
4. どれでも決まらないときは英字のまま

`-` でつながる語（`uskn-harness`）は、まず全体で辞書を引き、無ければ部分ごとに同じ順番を適用する。

### kanalizer は専用の venv に入れる

kanalizerはPyPIのwheel（macOSとLinuxのarm64とx86_64、abi3）で配られる。
`install-kanalizer` は `~/.local/share/claude-notify/venv` にvenvを作り、`deps.json` で固定した版を入れる。
`claude-notify` は、そのvenvのPythonがあれば `claude-notify-kana` をそれで実行し、無ければ `python3` で実行する。
VOICEVOX ENGINEと同じopt-inにした。理由は2つある。syncは端末にPythonのパッケージを入れない。kanalizerの無い端末でも、辞書と略語の変換は動く。

代替として、Rustのcrateをビルドして置く案と、alkana（GPLv2の辞書）を同梱する案を比べた。前者はRustの道具を要し、後者はライセンスがハーネスのMITと合わない。

### スキルの書き先

辞書の正はdotfilesにある。スキル `notify-kana` は、`chezmoi source-path ~/.config/claude-notify/kana-dict.tsv` で元ファイルを求めて書く。
書いた後は、`chezmoi apply` でその1ファイルを反映する。
chezmoiが無いか、辞書がchezmoiの管理外のときは、`~/.config/claude-notify/kana-dict.tsv` に直接書き、そのことを報告する。
dotfilesへのコミットはスキルの外に置き、ユーザーに任せる。スキルを呼ぶセッションは、dotfiles以外のリポジトリで動いていることが多いためである。


## Risks / Trade-offs

- kanalizerの推定は外れる語を持つ → 気になった語をスキルで辞書に足す。案Aの前提どおり
- 大文字だけの語には、略語でない語（`HELLO` のような強調）もある → 6文字までに限り、辞書で上書きできる
- `claude-notify` の起動ごとにPythonが1回動く → 標準のモジュールだけなら数十ミリ秒で、VOICEVOXの合成より十分短い
