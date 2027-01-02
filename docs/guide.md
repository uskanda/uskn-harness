# ハーネスを使った開発の手引き

この文書は、uskn-harness を使って製品を開発する手順と、スキルの使い方をまとめる。
ハーネスが何をするかの定めは `README.md` にあり、この文書と食い違うときは `README.md` が正しい。
このリポジトリそのものを変えるときの規則は `AGENTS.md` にある。

## 全体の流れ

1. 端末を準備する（端末ごとに1回）。
2. 製品リポジトリを準備する（リポジトリごとに1回）。
3. 変更ごとに、計画、承認、テスト、実装、検証、PRの順に進める。
4. ハーネスは、毎晩の改善のループで評価され、合格したコミットへ `stable` が進む。

| 段階 | 誰が | 使うもの |
|---|---|---|
| 端末の準備 | 所有者 | `uskn-harness install`、`claude plugin` |
| 製品リポジトリの準備 | 所有者 | `uskn-harness init`、`uskn-harness doctor` |
| 計画 | エージェント | `/spec`、`/spec --grill`（`grilling`） |
| 承認 | 所有者 | `/ok` |
| テストと実装 | エージェント | `tdd`、`ui`、文章のスキル |
| 検証 | エージェントとpre-pushのhook | `make verify` |
| コミットとPR | エージェントか所有者 | `commit-commands`、`gitlab-mr`、gitのスキル |

## 端末の準備

ハーネスのcloneから、ユーザー層へ部品を置く。エージェントは `install` と `init` を実行できないので、所有者が端末で打つ。

1. ハーネスをcloneする。Macでは `~/.local/share/uskn-harness` に置き、dotfilesが `chezmoi apply` のたびに最新のmainへ合わせる。
2. `uskn-harness install --dry-run` で差分を見て、`uskn-harness install` で書く。
3. プラグインを入れる。

```sh
claude plugin marketplace add uskanda/uskn-harness#main
claude plugin install uskn-harness@uskn-harness
```

`install` が置くものは次のとおりである。

| 置くもの | 置き場 |
|---|---|
| `dev` の設定 | `~/.claude/settings.json` |
| `untrusted` の設定 | `~/.claude/uskn-harness/untrusted/settings.json` |
| 共通の指示 | `~/.claude/CLAUDE.md` |
| 外部のスキル（`grilling`） | `~/.claude/skills/grilling/` |
| スキルが使う道具（node、textlint、impeccable） | `~/.claude/uskn-harness/tools/` |

プラグインを入れると、依存の `commit-commands` も一緒に入る。
既にあるファイルとぶつかったときは、`install` が衝突として知らせ、ファイルを変えない。
退避してから置き換えるときは、`--adopt` を付ける。

Macでは、Claude Codeがプラグインを自動で更新する（`hosts/aimini` の `autoUpdate`）。セッションの最初のメッセージの後、10分以内に最新のmainの版を取り込む。新しい版は、次の起動か `/reload-plugins` で効く。
設定、共通の指示、道具、外部のスキルは、自動では更新されない。mainが進んだ後に、端末で `uskn-harness update` を打つ。cloneへ最新のmainを取り込み、`install`、プラグインの更新、`doctor` の挙げる物の `trust` を続けて行う。
`install` と `trust` は、それぞれ書く前に `[y/N]` で確かめる。`--yes` を付けると `install` の問いを省けるが、`trust` は省けない。

`uskn-harness doctor` は、ユーザー層と今いるリポジトリを診断する。問題が無ければ何も出力しない。
ユーザー層に `install` の置いていないスキル、プラグイン、mod、hookがあれば、1件ずつ挙げる。自分で入れた物なら、端末で `uskn-harness trust <名前>` を打って記録する。
記録は、中身が変わるまで挙げないための物である。同じ利用者の権限で動く悪意のあるコードは、記録も書き換えられる。
`doctor` は、端末だけの値（`hosts/<端末名>/settings.json`）も重ねた設定と比べる。Macの `sandbox.failIfUnavailable` の `false` も端末だけの値なので、違いとして挙がらない。

## 製品リポジトリの準備

### 必須の3つ

ハーネスが製品リポジトリに求めるのは、次の3つだけである。

- `AGENTS.md`：エージェントへの指示。守らせる取り決めは、Hard constraintsの節に `INV-01` の形で書く。
- `README.md`：利用者から見た振る舞い。
- `make verify`：すべての検査を走らせる1つのコマンド。

リポジトリに `CLAUDE.md` があると、Claude Codeは `AGENTS.md` を読まない。`CLAUDE.md` は置かない。

### `AGENTS.md` に書くこと

ブランチのモデルは、`## Branch model` の見出しの後のyamlで書く。gitのスキルとMRのスキルが、ここを読む。

````markdown
## Branch model

```yaml
default: main
integration: develop
qa: none
release_tag: calver
```
````

yamlが決めないブランチは、スキルがリモートのブランチから推定する。
`origin/develop` があれば統合先は `develop`、無ければ既定のブランチである。
`origin/qa` があればQAのブランチは `qa` である。

mainにブランチ保護があるかも書く。自分の計画の作法（OpenSpecなど）を持つリポジトリは、`Planning convention: <名前>` の1行を書く。
`/spec` は、その作法の置き場と書式で成果物を書く。

`AGENTS.md` を書くときは、`agent-docs` のスキルが働く。

### `uskn-harness init`

所有者が製品リポジトリの直下で `uskn-harness init` を打つ。`init` は3つのことを尋ねる。

| 問い | 「はい」のとき置くもの |
|---|---|
| 無人の実行を使うか | `.githooks/pre-push` と `.claude/settings.json` |
| mainにブランチ保護があるか | 「いいえ」なら、クラウドのセッションから統合先へのpushを止めるhook |
| 検査を使うか | 検査の写しを `scripts/harness/` に置き、`make verify` に足す行を出力する |

問いは `--unattended yes --protected yes --checks yes` のように引数でも答えられる。
`init` は既にあるファイルを上書きしない。既にある `.claude/settings.json` には、足りない設定を出力する。
`.gitignore` が `.claude/` を無視していると、置いた `.claude/settings.json` がgitに入らないので、先に直す。

`init` は、そのcloneでpre-pushのhookを有効にする。別のcloneでは、セッションの開始の時点で `.claude/settings.json` が有効にする。

### `harness.conf`

検査の写しを置いたリポジトリは、直下の `harness.conf` で検査の対象を宣言する。
テストがshでないリポジトリでは、ここを書かないと検査が働かない。

| 項目 | 書く場面 | 例 |
|---|---|---|
| `base_branch` | 統合先が `main` でない | `base_branch = develop` |
| `mode` | 指摘で検証を失敗させる | `mode = enforce` |
| `tests` | テストが `test/` か `tests/` の外にある | `tests = tests/*` |
| `test_command` | テストを `sh` で実行しない | `test_command = python3 -m pytest` |
| `test_name` | テストの名前の書き方が `it "名前"` でない | 下の例 |
| `test_path` | 空の `HOME` で道具が見つからない（miseなど） | `test_path = dirname "$(mise which python3)"` |

Pythonのテストの名前の例は次のとおりである。不変条件の番号は、`def` の行の末尾のコメントに書く。

```text
test_name = ^[[:space:]]*def (test_[A-Za-z0-9_]*(.*INV-[0-9]+)?).*$
```

最初は `mode = report` で始め、指摘が出なくなってから `enforce` に上げる。

## 1つの変更の進め方

### 1. 計画：`/spec`

エージェントに `/spec <案>` と頼む。エージェントは、所有者だけが決められる点を決定の表にまとめ、推奨を付けて示す。
所有者が読むのは、READMEの差分、受け入れテストの名前の一覧、決定の表の3つである。

```text
/spec CSVの出力に、列の順序を選べる設定を足す
```

所有者の決定が5つ以上あるか、戻せない影響があれば、大きな変更である。
大きな変更では、表の前に面談をする `/spec --grill <案>` を使う。面談には外部の `grilling` スキルを使う。
大きな変更の表は `plans/<名前>/decisions.md` に置き、小さな変更の表はコミットメッセージかPRの本文に置く。

### 2. 承認：`/ok`

所有者が `/ok` と打つと、承認になる。一部を推奨と変えるときは、行の番号で書く。

```text
/ok q2はB
```

`/ok` はモデルから呼べない設定にしてある。エージェントは `/ok` の前に作り始めない。

### 3. テストと実装：`tdd`

実装は `tdd` のスキルの順で進める。

1. 振る舞いを、利用者から見た名前のテストにする。
2. テストだけを、失敗する状態でコミットする（赤のコミット）。
3. テストが通る最小のコードを書き、`make verify` を実行する。
4. テストが通る状態で整理し、整理は別のコミットにする。

赤のコミットの後でテストを書き換えるには、所有者の承認と `Test-Amend: <理由>` の行が要る。
テストを足さない変更は、`Test-Exempt: <種類>: <理由>` の行を書く。
種類は `refactor`、`config`、`generated`、`ui-visual`、`removal`、`spike` である。
文書だけの変更には、どちらの行も要らない。

これらの行は、`Co-Authored-By:` などのほかの行と空行を挟まずに続けて書く。空行があると、gitは行を認めない。

画面を作るときは `ui` のスキルが働き、変えた画面のファイルに `impeccable detect` をかける。指摘は直すか、残す理由をPRに1行書く。日本語の文書には `japanese-writing`、英語には `english-writing` が働く。

### 4. 検証：`make verify`

`make verify` は、テストが変更を捕まえていることを、変更の前の木と後の木の両方で確かめる。

指摘は `finding <種類>: <詳細>` の行で出る。次の `fix:` の行が、次にする事を英語で1行に書く。

| 種類 | 起きたこと | 直し方 |
|---|---|---|
| `no-test` | コードを変えたのにテストを変えていない。または、テストを消してほかのテストを変えていない | 変更の前の木で失敗するテストをコミットする。テストで示せない変更なら `Test-Exempt:` の行を書く。テストを消しただけなら、種類は `removal` |
| `bad-exempt` | `Test-Exempt:` の行の種類か理由が正しくない | `Test-Exempt: <種類>: <理由>` の形に書き直す。種類は `refactor`、`config`、`generated`、`ui-visual`、`removal`、`spike` のどれか。直前のコミットなら `git commit --amend` |
| `passes-before` | 足したテストが変更の前の木でも通る | テストが変更を捕まえていない。変更が変えた振る舞いを確かめるように直す |
| `fails-after` | 足したテストが変更の後の木でも失敗する | 出力の末尾を読み、実装を直す。赤のコミットの後にテストを変えるなら、先に所有者に聞き、`Test-Amend:` の行を書く |

テストがすべて通ったとき、`make verify` はテストの件数を1行だけ出す。失敗したテストは、名前とログを全文で出す。1件ずつ見たいときは `USKN_TEST_VERBOSE=1 make verify` と打つ。CIでは、記録に残すため、いつも1件ずつ出す。

CIは、PRではLinuxだけで `make verify` を実行する。macOSでは、`main` へのpushの後に実行する（README「CI」）。Macで作業したときは、PRを出す前に、そのMacで `make verify` を実行し、結果をPRに書く。

`main` へのpushの後の macOS のジョブは、GitHub の macOS のランナーが足りないと、手順を1つも実行しないまま約15分で取り消される。`after-verify` のワークフローが、ランナーが付かずに取り消されたジョブだけを、3回まで自動で再実行する。ほかの理由で落ちたジョブがあるときは、再実行しない。再実行しない実行が `main` へのpushの後のものであるときは、issueを1件出す（README「CI」）。issueの題は「mainのCIが通らなかった：」で始まる。

pre-pushのhookは、push の前に `make verify-fast`（あれば）と `make verify` を実行する。エージェントは `--no-verify` を使えない。

### 5. コミット、push、PR

コードを変えたら、実装が終わって `make verify` が通った後、最後のコミットの前に、`/code-review medium` を1回かける。PRごとに1回である。
コードの変更に指摘が無いとき、変更の確認は、この案内を最後に1行出す。
`/code-review` は、経緯を知らないレビュー役が差分だけを読むコマンドで、Claudeも自分から呼べる。
対象を省くと、ブランチのコミットと、まだコミットしていない追跡中のファイルの変更を読む。新しいファイルは、先に `git add` しておく。
段階を省くと、最後に人が打った段階を使い回して費用がぶれるので、`medium` と書く。
指摘を直したら、もう一度 `make verify` を通し、直しも同じコミットに入れる。
全部コミットした後で気付いたときは、PRを出す前に同じコマンドをかける。文書だけの変更には、レビューは要らない。
Opus 5 の `medium` と `high` は、対象を省くとupstreamと比べるので、push済みのコミットを読まない。push済みのブランチでは、`/code-review medium main...HEAD` のように対象を書く。

GitHubでは、公式の `commit-commands` のコマンドを使う。名前には名前空間が付く。

| コマンド | 内容 |
|---|---|
| `/commit-commands:commit` | 変更をコミットする |
| `/commit-commands:commit-push-pr` | コミット、push、PRの作成をまとめて行う |
| `/commit-commands:clean_gone` | リモートで消えたブランチを手元から消す |

GitLabでは、`gitlab-mr` のスキルが `git push` のオプションでMRを作る。

PRとMRは、次の条件をすべて満たすとき、draftでなくレビューできる状態で出す。

- `make verify` が通る。
- 所有者への確認点が残っていない。
- Macでの実地の確認などの、残りの作業が無い。

どれかが残るときはdraftで出し、本文の冒頭に残りを書く。残りが片付いたら、draftを外す。
改善のループのPR（`loop/` で始まるブランチ）は、draftで出す。外部の固定を動かすPR（`loop/pins-` で始まるブランチ）だけは、draftにしない。

## スキルの一覧

ハーネスのプラグイン `uskn-harness` は、19のスキルを持つ。「呼べる者」が「人だけ」のスキルは、モデルが自分から使わない。

### 計画と書き方

| スキル | 呼べる者 | 使う場面 |
|---|---|---|
| `/spec` | 人とモデル | 変更を作る前に、所有者の決定を表にまとめる。`--grill` で面談から始める |
| `/ok` | 人だけ | 所有者が決定の表を承認する。`/ok q2はB` で一部を変える |
| `tdd` | 人とモデル | 機能を作るときと、不具合を直すとき |
| `ui` | 人とモデル | 画面、部品、見た目を作るときと変えるとき |
| `japanese-writing` | 人とモデル | 日本語の文書を書くとき。textlintの設定を持つ |
| `japanese-audit` | 人とモデル | すでにある日本語の文章や画面の文言を点検し、AIらしい言い回しを直すとき |
| `english-writing` | 人とモデル | 英語の指示文、コメント、PRの文を書くとき |
| `agent-docs` | 人とモデル | `AGENTS.md`、スキル、引き継ぎの文書を書くとき |
| `gitlab-mr` | 人とモデル | GitLabでMRを作るとき |

### gitの決まった手順

所有者が別の端末でも同じ名前で使う手順である。ブランチは `AGENTS.md` の `## Branch model` から決める。

| スキル | 呼べる者 | 内容 |
|---|---|---|
| `switch-base` | 人とモデル | 統合先のブランチへ移り、最新にする |
| `sync-base` | 人とモデル | 統合先の最新を、今のブランチへマージする |
| `rebase` | 人だけ | 基底からのコミットを、1〜5の意味のあるコミットにまとめ直す |
| `cleanup-merged` | 人だけ | 統合済みの手元のブランチを、確かめてから消す |
| `release` | 人だけ | 既定のブランチの先端に、CalVerのタグ（`vYY.MM.X`）を付けてリリースする |
| `mr` | 人だけ | 今のブランチから統合先へのMRかPRを作る |
| `mr-main` | 人だけ | 統合先から既定のブランチへのリリースのMRかPRを作る |
| `mr-qa` | 人だけ | 今のブランチからQAのブランチへのMRかPRを作る |
| `merge-develop` | 人だけ | `sync-base` の別名 |
| `switch-develop-branch` | 人だけ | `switch-base` の別名 |

## 外部のスキルとプラグイン

### 固定の更新

外部のスキルとプラグインは、上流のコミットに固定してある。固定は、上流に出て7日たった版へ、夜のループが週に1回動かす。
所有者がふだんすることは無い。条件と限界は、`README.md` の「固定の更新」にある。

| 届くもの | 所有者がすること |
|---|---|
| PR「外部の固定を動かす」 | 無い。検査が通れば、次の夜にループがマージする。止めたいときは、PRを閉じる |
| issue「外部の固定：人が読むまで動かさない版がある」 | 変更を読む。良ければ、issueにあるコマンドを打ってPRで出す。入れないなら、issueを閉じる |
| issue「外部の固定のPRを、1週間マージできていない」 | 原因をmainの側で直すか、PRを閉じる |

7日を待たずに入れたい版は、変更を読んでから `sh scripts/update-plugins.sh --now <名前>` で動かし、PRで出す。
入った版に問題があれば、`sh scripts/update-plugins.sh --now <名前>@<前のコミット>` で戻し、PRで出す。戻した固定には `stay` の印が付き、もう一度 `--now <名前>` で動かすまで、ループは触らない。

### `grilling`（mattpocock/skills）

`/spec --grill` の面談に使う外部のスキルである。`install` が、`versions.txt` で固定したコミットの写しを `~/.claude/skills/grilling/` に置く。
見つからないときは、`/spec` が `uskn-harness install` を頼む。エージェントは記憶から面談をしない。
面談の問いの番号は、ラウンドをまたいで `Q1` からの通し番号にする。

### `commit-commands`（anthropics/claude-plugins-official）

Anthropicの公式のプラグインで、ハーネスのプラグインの依存として入る。版は `versions.txt` とmarketplaceの両方で、上流のコミットに固定する。
上流が版の番号を変えていないときは、固定が動いても写しは更新されないので、各端末で入れ直す。

```sh
claude plugin uninstall commit-commands@uskn-harness && claude plugin install commit-commands@uskn-harness
```

### pstack（cursor/plugins、試用中）

pstack は、Cursorの poteto が公開するスキルの集まりである。所有者がユーザー層に手で入れ、試用している。
ハーネスの部品ではなく、ハーネスの評価にも入らない。評価のエージェントはユーザー層を読まないからである。

| 項目 | 内容 |
|---|---|
| 入れ方 | `claude plugin marketplace add cursor/plugins` の後、`claude plugin install pstack@cursor-plugins` |
| 版 | 0.15.51（Macに 2026-12-14 に入れた版）。第三者のmarketplaceは自動更新が既定で無効なので、版は勝手に動かない。固定が無く、7日の待ちも効かないので、自動更新は入れない |
| 中身 | スキル60とエージェント2（`pstack:poteto-agent`、`pstack:comment-sicko`） |
| 呼び方 | 名前空間が付く。`/poteto-mode` は `/pstack:poteto-mode` と打つ |
| 呼べる者 | `setup-pstack` のほかは、すべて人だけ。モデルが自分から使うことは無い |
| 棚卸し | `doctor` が、固定の無いmarketplaceとプラグインとして挙げる。中身を見てから `uskn-harness trust cursor-plugins pstack@cursor-plugins` で記録すると、上流の更新で中身が変わったときだけ挙げる |

主に使うのは次のスキルである。

| スキル | 使う場面 |
|---|---|
| `/pstack:poteto-mode` | 手間をかけて確かめる作業の入口。依頼を22の手順書のどれかに振り分け、ほかのスキルを呼ぶ |
| `/pstack:poteto-help` | どのスキルを使えばよいか分からないとき |
| `/pstack:how`、`/pstack:why`、`/pstack:teach` | 仕組みと、そう作った理由を調べるとき |
| `/pstack:architect` | 型、関数の形、モジュールの構成を、コードの前に決めるとき |
| `/pstack:blast-radius` | 小さく見える変更が、ほかに何を壊しうるかを調べるとき |
| `/pstack:interrogate` | 差分を複数のモデルに壊させ、実行で証明できた指摘だけを残すとき |
| `/pstack:arena`、`/pstack:swarm` | 同じ作業を並列で試すときと、範囲を分けて並列で調べるとき |
| `/pstack:unslop`、`/pstack:technical-writing` | 文章からAIらしさを除くときと、技術文書を整えるとき |
| `/pstack:benchmark-checklist` | 測った数値を報告する前に確かめるとき |
| `/pstack:recall`、`/pstack:ketchup` | 過去の作業の文脈を戻すときと、会話の進み具合を短く知るとき |

次のスキルと手順書は使わない。

| 避けるもの | 理由 |
|---|---|
| `setup-pstack` | `~/.claude/rules/pstack-models.md` を書き、全セッションがそれを読む |
| `reflect`、`automate-me` | `~/.claude/skills/` にスキルを書き込む |
| `poteto-mode` の手順書 shipping、autopilot-full、autopilot-stack | 所有者に尋ねずにpushし、マージまで進める |
| `poteto-mode` の手順書 opening-a-pr | 尋ねずにpushし、レビューできる状態のPRを英語の題で開く |

`poteto-mode` は、ほかの手順書の最後に opening-a-pr を呼ぶ。ハーネスを入れたリポジトリでは、依頼の文に「PRは開かない」と書く。
PRは、ハーネスの規則（上の「コミット、push、PR」）で出す。

pstackとハーネスの規則が違うときは、製品リポジトリの `AGENTS.md` と `make verify` に従う。違う点は次のとおりである。

| 点 | pstack | ハーネス |
|---|---|---|
| TDD | `/pstack:tdd` は、頼まれたときか安く試せるときだけ使う | `tdd` は、機能と不具合の変更の既定。赤のコミットを先に置く |
| 計画 | `architect` と手順書で進め、人に止めて尋ねない | 所有者の決定は `/spec` の表にし、`/ok` まで作らない |
| PR | 小さなコミット、英語の題、レビューできる状態で開く | 日本語のコミットメッセージ。残りがあればdraft |
| マージ | 手順書が自分でマージまで進める | 所有者がマージする |

試用の前後は、製品リポジトリの `.harness/outcomes.log` を、pstackを入れた時刻（2026-12-14T15:41:21Z）で分けて比べる。
pstackを足した評価は `USKN_EVAL_WITH=<プラグインのフォルダー>` で手で回せる。結果は鍵 `-with-pstack` で別に残る。

### `security-scan`（Anthropicの claude-security、任意）

Anthropicの公式のセキュリティの検査のプラグインである。ハーネスのmarketplaceに版を固定して載せるが、ハーネスとは一緒に入らない。
Claude Codeが第三者のmarketplaceに `claude-` で始まる名前を許さないので、項目の名前は `security-scan` にした。スキルは `/claude-security:claude-security` のように、上流の名前で呼ぶ。

| 項目 | 内容 |
|---|---|
| 使う場面 | 公開の前と、認証や権限に触る変更の後 |
| 入れ方 | `claude plugin install security-scan@uskn-harness --scope local --config live_view=false`。画面表示のmod（`live_view`）は切って始める |
| 消し方 | `claude plugin uninstall security-scan@uskn-harness --scope local` |
| 先に要る物 | Python 3.9以上 |
| 注意 | hook（Bashのたびの検査、push後の案内など）とmodを持ったまま入る。信用できないコードは、隔離した環境（`uskn-harness untrusted` か使い捨てのVM）で調べる |

## お試しの部品

期限（2027-01-31）まで試す外部のプラグインである。既定では入らない。上流のhookは外して載せる。
入れる範囲は、使うリポジトリだけにする（`--scope project` か `--scope local`）。消すときは `claude plugin uninstall <名前>@uskn-harness --scope <入れた範囲>` を打つ。
期限を過ぎると、夜のループが残すか外すかを尋ねるissueを開く。やめる条件は `docs/parts.md` の各行にある。終わりに外すかは [issue 70](https://github.com/uskanda/uskn-harness/issues/70) で決める。

| 名前 | 何に使うか | 入れ方と先に要る物 | 注意 |
|---|---|---|---|
| `hyperframes` | HTMLから動画を作る（字幕、ナレーション、スライド） | `claude plugin install hyperframes@uskn-harness --scope local`。書き出しにFFmpegとChrome、CLIはnpmの `hyperframes` | 既定で利用状況を送る。`HYPERFRAMES_NO_TELEMETRY=1` を環境に置いてから使う |
| `archify` | 構成図、流れ図、シーケンス図を1枚のHTMLに描く | `claude plugin install archify@uskn-harness --scope local`。Node | 更新の通知のため、決まったURLを読む（送信はしないと上流は書く）。スキルは約29MB |
| `graphify` | フォルダーを知識のグラフにして、関係を引く | 先に `uv tool install graphifyy==0.9.126` で版を決めて入れてから、`claude plugin install graphify@uskn-harness --scope local` | スキルは見つからないと版を決めずに `graphifyy` を入れようとするので、必ず先に入れる。上流のhookとMCPは載せていない |
| `understand-anything` | 初めて読むリポジトリの案内、図、ツアーを作る | `claude plugin install understand-anything@uskn-harness --scope local`。Node と pnpm（初回に `pnpm install` とビルドをする） | hook 3つは外してある（`claude plugin details` の表示には名前が残る）。外した状態での動作は未確認なので、初めて使う時に、主なスキルが最後まで動くことと、`claude --debug hooks` でhookが走らないことを確かめる。更新の確認は `UA_NO_UPDATE_CHECK=1` で止まる |
| `rederive` | エージェントの書いたコードの設計を、問われて自分で組み立て直す | `claude plugin install rederive@uskn-harness --scope local`。git、bash、python3 | hookも送信も無い |

固定は、ほかの外部のプラグインと同じく、夜のループが動かす（上の「固定の更新」）。

## sandboxの段階の選び方

| 段階 | 選ぶ場面 | 始め方 |
|---|---|---|
| `dev` | ふだんの開発 | `claude` |
| `untrusted` | 外部のリポジトリの調査、第三者のプラグインの評価 | `uskn-harness untrusted` |
| `unattended` | 無人の実行（issueから起動する道具、クラウドのセッション） | 実行する側の設定。ハーネスは製品リポジトリの `.claude/settings.json` だけを配る |

`dev` では、書き込めるのはプロジェクト、一時フォルダー、`/add-dir` で足したフォルダーだけである。
ほかのリポジトリへの変更は、PRか引き継ぎの文書で渡す。
一時のファイルは `$TMPDIR` の下に置く。テストも同じで、そうしないと `dev` の中で `make verify` が通らない。
`dev` のsandboxの中からは、`~/.npmrc`、`~/.docker/config.json`、`~/.claude/.credentials.json` を読めない。非公開のレジストリへの `npm install` は、sandboxの外で動かすか、端末の設定で戻す。
スキルを skills.sh の一覧からエージェントに入れさせない（`npx skills add` は拒否される）。入れるスキルは人が選ぶ。
Linuxでは、sandboxの中から開発サーバーのポートを開けない。起動のコマンドは、sandboxの外で動かすコマンドとして設定に書く。

## ハーネスそのものを変えるとき

ハーネスの部品を変えるときも、上の進め方は同じである。加えて次のことを守る。

- 配るものを足したら、`docs/parts.md` に仮説、センサー、退役の条件の1行を足す。
- Claude Codeの挙動に頼るときは、`docs/assumptions.md` に事実、確かめた版、確かめ方を書く。
- 外から取るものは、`versions.txt` にコミットか、版とチェックサムで固定する。
- スキルの効果は、評価の課題（非公開の `uskn-harness-evals`）で測る。手で比べるときは `sh scripts/eval.sh compare <コミット> <基準>` を使う。
- 評価のエージェントのeffortは `medium` である。ほかのeffortと比べたいときは、`USKN_LOOP_EFFORT=xhigh` を付けて回す。記録は鍵 `-effort-xhigh` で別に残る。
- 評価の課題が触れない部品（センサーが `test:` だけの部品）は、テストで確かめる。部品の測り直しでは外して測らない。
- スキルの説明文を変えたら、`sh scripts/skill-trigger.sh HEAD` で、普段の言い方の依頼でスキルが呼ばれるかを確かめる。15件でおよそ15起動を使う。

毎晩04:00に、Macで改善のループ（`sh scripts/loop.sh run`）が動く。
ループは main の新しいコミットを評価し、合格すれば `stable` を進める。所有者の端末は `main` を追うので、新しいスキルは自動更新で、評価の前に届く。`#stable` で登録した端末には、合格するまで届かない。
ループが出す提案は、`loop/` のブランチのdraftのPRで届く。所有者がdraftを外すことが承認である。例外は、外部の固定を動かすPRだけである。
夜の評価は利用上限を使うので、手で評価を回すのは04:00の5時間前より前に終える。

## 困ったとき

| 症状 | 確かめること |
|---|---|
| `/spec --grill` が面談を始めない | `~/.claude/skills/grilling/` があるか。無ければ所有者が `uskn-harness install` |
| スキルが古い | Claude Codeを起動し直す。それでも古ければ、`uskn-harness update` を打つ |
| `AGENTS.md` が読まれない | `uskn-harness doctor`。`CLAUDE.md` があると読まれない |
| pushが止まる | `make verify` の出力。`--no-verify` は使えない |
| `make verify` が空の `HOME` で道具を見つけない | `harness.conf` の `test_path` |
| `doctor` が「hookが有効でない」と出す | そのcloneで `uskn-harness init` を打つか、Claude Codeのセッションを1回始める |
| `doctor` が自分で入れたスキルやプラグインを挙げる | 中身を見てから、端末で `uskn-harness trust <名前>` |
| `doctor` が `dev-mod` を挙げる | 要らなければ挙がった場所を消す。残すなら自分の置き場へ写してから消す |
