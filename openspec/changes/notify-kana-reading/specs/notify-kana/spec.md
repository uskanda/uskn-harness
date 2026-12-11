## Purpose

読み上げ通知の文の中の英単語を、発話の前にカタカナ語へ変える。読みはユーザーの辞書、大文字の略語の規則、kanalizerによる推定の順に決め、辞書に無い語の読みはセッション中のスキルで辞書に足す。

## ADDED Requirements

### Requirement: 辞書の読み
`claude-notify-kana` は、文の中の英単語が辞書にあるとき、その語を辞書の読みに置き換えなければならない（MUST）。
英単語とは、英字で始まり、英字と数字が続く並びである。`-` か `'` でつながる並びは1語とする。
照合は、まず書かれたとおりの綴りで、次に大文字と小文字を区別せずに行う。

#### Scenario: 辞書にある語
- **WHEN** 辞書に `GitHub` と `ギットハブ` の行があり、`GitHubで完了しました` を変換する
- **THEN** 出力は `ギットハブで完了しました` になる

#### Scenario: 大文字と小文字の違い
- **WHEN** 辞書に `claude` と `クロード` の行があり、`Claude` を変換する
- **THEN** 出力は `クロード` になる

### Requirement: 辞書の場所と形式
`claude-notify-kana` は、環境変数 `CLAUDE_NOTIFY_KANA_DICT` が示すファイルを辞書として読まなければならない（MUST）。
変数が無いときは `~/.config/claude-notify/kana-dict.tsv` を読む。
辞書は1行に1語で、英単語と読みをタブで区切る。`#` で始まる行と空行は読み飛ばす。

#### Scenario: 辞書の無い端末
- **WHEN** 辞書のファイルが無い端末で `PRを作りました` を変換する
- **THEN** コマンドは終了コード0で終わり、辞書以外の規則で変換した文を出力する

### Requirement: 大文字の略語
`claude-notify-kana` は、辞書に無い2文字から6文字の大文字だけの語を、英字の名前を1文字ずつ並べた読みに置き換えなければならない（MUST）。

#### Scenario: 略語
- **WHEN** 辞書に無い `API` を含む `APIを直しました` を変換する
- **THEN** 出力は `エーピーアイを直しました` になる

### Requirement: 推定の読み
kanalizerが使える間、`claude-notify-kana` は、辞書と略語の規則で決まらない英単語を、kanalizerが推定した読みに置き換えなければならない（MUST）。

#### Scenario: 辞書に無い語
- **WHEN** kanalizerを入れた端末で、辞書に無い `kanalizer` を変換する
- **THEN** 出力はカタカナの読み（`カナライザー`）になる

### Requirement: 推定の無い端末
kanalizerが無い間、`claude-notify-kana` は、辞書と略語の規則で決まらない英単語を、英字のまま残さなければならない（MUST）。

#### Scenario: kanalizer の無い端末
- **WHEN** kanalizerの無い端末で、辞書に無い `Kubernetes` を含む文を変換する
- **THEN** `Kubernetes` は英字のまま出力される。終了コードは0

### Requirement: 英単語以外は変えない
`claude-notify-kana` は、英単語以外の文字（日本語、数字だけの並び、記号、空白）を変えてはならない（MUST NOT）。

#### Scenario: 日本語と数字
- **WHEN** `3件の確認待ちです` を変換する
- **THEN** 出力は入力と同じになる

### Requirement: 発話の前の変換
`claude-notify` は、発話と転送の前に、メッセージを `claude-notify-kana` で変換しなければならない（MUST）。

#### Scenario: macOS の発話
- **WHEN** macOSで、辞書に `uskn-harness` と `ユースケンハーネス` の行がある状態で `claude-notify "uskn-harness、完了しました"` を実行する
- **THEN** VOICEVOXに渡る文は `ユースケンハーネス、完了しました` になる

### Requirement: 変換の失敗
変換が失敗したとき、`claude-notify` は元のメッセージで発話しなければならない（MUST）。
変換の失敗とは、`claude-notify-kana` が0以外の終了コードで終わるか、何も出力しないことである。

#### Scenario: Python の無い環境
- **WHEN** `claude-notify-kana` を実行できない環境で `claude-notify "PRを作りました"` を実行する
- **THEN** `PRを作りました` がそのまま発話される

### Requirement: 辞書に読みを足すスキル
スキル `notify-kana` を呼ばれたとき、Claudeは、指定された英単語の読みを決めて辞書に書かなければならない（MUST）。
辞書がchezmoiで管理されている間は、chezmoiの元ファイルに書き、`chezmoi apply` で `~/.config/claude-notify/kana-dict.tsv` に反映する。
管理されていないときは、`~/.config/claude-notify/kana-dict.tsv` に直接書く。
辞書に同じ語があるときは、行を足さずにその行の読みを書き換える。

#### Scenario: 新しい語
- **WHEN** ユーザーが `/notify-kana Kubernetes` を実行し、辞書がchezmoiで管理されている
- **THEN** chezmoiの元ファイルに `Kubernetes` の行が1行増え、反映後に `claude-notify-kana Kubernetes` がその読みを出力する

#### Scenario: 既にある語
- **WHEN** 辞書に `Claude` の行がある状態で、ユーザーが `/notify-kana Claude` で別の読みを指定する
- **THEN** 辞書の `Claude` の行は1行のままで、読みだけが変わる
