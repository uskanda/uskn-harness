# 構築の計画

この文書は、ハーネスを作る間だけ使う手順と制約を書く。
ハーネスができた後も続く振る舞いと規則は、ここには書かない。

| 知りたいこと | 読む文書 |
|---|---|
| ハーネスが行うことと、製品リポジトリに求めること | `README.md` |
| このリポジトリで作業するときの規則 | `AGENTS.md` |
| 決定の理由 | `docs/adr/` |
| 作る順序と、作る間だけの規則 | この文書 |

最後の段階が終わったら、所有者が `build/` と、`AGENTS.md` のBuildingの節を消す。

## 作る間だけの規則

1. 読むのは、このブランチのファイルと、公式の文書だけにする。公式の文書とは、Claude Codeの文書と、版の一覧に載せる道具の文書である。ほかのブランチ、ほかのリポジトリ、端末のユーザー層にあるスキルや設定を、手がかりにしない。このリポジトリには `v2` より前のブランチが残っていて、cloneに `main` などが含まれることがある。それらは、含まれていても読まない。
2. `README.md` と `AGENTS.md` の指針は、完成した姿を書いている。ある節の機能は、その段階が終わるまで無い。
3. 仕様が決めていないことは、実装者が決める。対象は、スクリプトを書く言語、フォルダーの構成、仕様が名前を挙げていないファイルとコマンドの名前である。言語を選んだ理由は、ADRに書く。検査は、写しとして製品リポジトリに置かれ、ユーザー層が空の環境のLinuxとmacOSで動く。言語は、この条件に合うものを選ぶ。
4. `README.md` には、名前が決まっていないファイルが4つある。実装者が名前を決め、その段階のPRで `README.md` を書き換える。`<版の一覧>` は段階1、`<設定ファイル>` と `<結果の記録>` は段階2、`<部品台帳>` は段階6で決める。
5. 仕様が食い違うときは、推測で進めない。決めないと進めないことが所有者の判断に当たるときも、同じである。PRの本文に問いを書く。
6. 段階ごとに作業のブランチを切り、検証規約が通ったら、ブランチ `v2` へのPRを出す。マージは所有者がする。
7. 受け入れテストの名前は、段階ごとのファイル `build/tests-0N-*.md` に並んでいる。名前のとおりのテストを先に書き、失敗を確かめてから実装する。名前を変えるとき、テストを足すとき、外すときは、PRの本文に理由を書く。
8. 不変条件は、段階ごとに `AGENTS.md` へ足す。足す文面は「段階ごとの不変条件」にある。その段階のPRに、その番号を持つテストを含める。`AGENTS.md` へ足すコミットには、`Invariant-Change:` の行を書く。
9. 「最初の版に作らないもの」は作らない。必要だと考えたら、作らずにPRの本文で提案する。
10. 「確かめること」の事実は、実物のClaude Codeで確かめる。結果と方法をPRの本文に書く。成り立った事実のうち、ハーネスができた後も頼るものは、`docs/assumptions.md` に足す。クラウドのセッションで確かめられないものは、手順を書いて所有者に渡す。

## 段階

| 段階 | 作るもの | 読む節 | 足す不変条件 | テストの名前 |
|---|---|---|---|---|
| 1 土台 | 検証規約、`make setup`、CI、版の一覧、不変条件とテストの対応の検査、ADRの長さの検査、前提の一覧の書式の検査 | `README.md` の「不変条件」「固定する版」「Claude Codeについての前提」 | INV-01〜05（最初から `AGENTS.md` にある） | `tests-01-foundation.md` |
| 2 検証とテスト | pre-pushのhookと `.claude/settings.json` のひな形、それをこのリポジトリに置いたもの、`Invariant-Change:` の行の検査、テストが変更を捕まえていることの確認、テストの復元、結果の記録、振る舞いの一覧 | 「不変条件」「検証とテスト」 | INV-07、INV-13 | `tests-02-verify.md` |
| 3 計画と記録 | 決定の表の検査、`/spec` と `/ok` のスキル | 「計画と記録」「プラグイン」 | なし | `tests-03-planning.md` |
| 4 sandboxの段階 | `dev` と `untrusted` の設定、`untrusted` の起動、設定のひな形に足すmainへのpushを止める仕組み | 「sandboxの段階」 | INV-08、INV-09 | `tests-04-sandbox.md` |
| 5 配布 | プラグインとmarketplace、残りのスキル、`install`、`init`、`doctor`、文章の検査、`/spec --grill` の面談を版を固定した外部の `grilling` の参照に差し替える（段階3では手順をスキルに短く書いた） | 「製品リポジトリに求めること」「配布」 | INV-06、INV-10、INV-11 | `tests-05-distribution.md` |
| 6 計測と自己改善 | 部品台帳、評価、改善のループ | 「計測と自己改善」 | INV-12 | `tests-06-measurement.md` |

段階5の後に、所有者がこのブランチをmainにする。段階6は、その後に始める。
それまで、このリポジトリは、統合先のブランチを `v2` と宣言する。

## 段階ごとの不変条件

段階1の5項目は、最初から `AGENTS.md` にある。残りは、次の文面をその段階で足す。

```text
INV-06: The harness requires three things of a product repository: `AGENTS.md`, `README.md`, and a `verify` target. Everything else is opt-in.
INV-07: The pre-push hook, here and in the template for product repositories, runs the verify convention; the settings beside it deny an agent's `git push --no-verify`.
INV-08: Writes stay inside the project root, the temp directory, and the directories a person added for this session (`/add-dir`). No settings the harness ships grant more. Otherwise work reaches another repository as a pull request or a handoff document.
INV-09: Only a person loosens a limit. No settings the harness ships let the agent edit settings, permissions, or sandbox configuration, or run `uskn-harness install` or `uskn-harness init`.
INV-10: The user layer carries conveniences only: the plugin ships skills and no hooks. Whatever a repository needs to pass `make verify` or to stop a bad push lives in that repository.
INV-11: `uskn-harness install` and `uskn-harness init` show each change before writing and leave files they do not manage as they are; `install --adopt` backs such a file up before taking it over.
INV-12: Self-improvement never applies itself. A proposed change arrives as a draft pull request with its eval results, a report without a change as an issue. The one automatic change is moving `stable` to a commit that passed the evals.
INV-13: The outcomes log holds a timestamp, a check name, a kind from a closed list, and a count: no prose, paths, or commands.
```

## 確かめること

| 段階 | 事実 | 成り立たないとき |
|---|---|---|
| 1 | このセッションが、`AGENTS.md` を指示として読み込んでいる。Claude Codeは、v2.1.277以降、`CLAUDE.md` の無いリポジトリの `AGENTS.md` を自分で読む。セッションをリポジトリの外のフォルダーで始めたときは、リポジトリのファイルをReadで開いた時に読む。クラウドのセッションは外で始まるので、段階の依頼文は冒頭で `AGENTS.md` をReadで開かせる。読み込んでいるスキルと指示の一覧を、PRの本文に書く | 作業を止めて、所有者に知らせる |
| 1 | `v2` と作業のブランチのほかのブランチのファイルを、作業の手がかりに読んでいない。cloneに含まれるブランチの一覧を、PRの本文に書く | 作業を止めて、所有者に知らせる |
| 2 | `.claude/settings.json` の拒否の規則が、エージェントの `git push --no-verify` を止める | PRの本文に書く |
| 2 | `.claude/settings.json` のセッションの開始時の設定で、pre-pushのhookが有効になる | PRの本文に書く |
| 4 | `/add-dir` で足したフォルダーが、次のセッションに残らない | 人が許可したフォルダーをセッションごとに記録して照合する小さなhookを、PRの本文で提案する |
| 4 | エージェントが、自分では `/add-dir` を実行できない | 同じ |
| 4 | 作業フォルダーの外への編集を拒否する設定が、`/add-dir` で足したフォルダーへの編集を通す | 同じ |
| 4 | クラウドのセッションであることを、hookが環境から判定できる | ブランチ保護が無いと答えたリポジトリでは、どのセッションでもエージェントのmainへのpushを拒否する。`README.md` の該当の文をその内容に直す（所有者の決定） |
| 4 | `untrusted` の起動で、ユーザー層の設定、スキル、指示が読み込まれない | PRの本文に書く |
| 4 | macOSの `dev` で、エージェントが開発サーバーを起動できる | PRの本文に書く |
| 5 | プラグインを入れたセッションで、8つのスキルが読み込まれる | PRの本文に書く |
| 6 | 評価の実行が、Claudeのサブスクリプションの認証で動く | PRの本文に書く。所有者がAPIの課金に切り替えるかを決める |

## 最初の版に作らないもの

所有者が、測った結果を見てから決める。

- 変異テスト（コードにわざと誤りを入れて、テストが失敗するかを見る検査）
- テストを書く役と実装する役を、別のエージェントに分ける仕組み
- 対話のセッションの終わりに検証規約を走らせて、終了を止めるhook
- 完了するまで作業を続けさせるループ
- 確認の仕組みの書き換えを防ぐ仕組み（書き換えたことは注記に出す）
- 失敗から評価の課題を作るループ
- デバッグの手順のスキル
- 形式検証のスキル
- 決定の表を定期に見直す監査
- 接続先の許可やsandboxの例外を足すためのスキル
- gitとPRのスキル（GitLabのMRを作る手順を除く）
- 製品リポジトリの検証規約に、文章の検査を入れる手段

## 所有者が行うこと

- 各段階のPRを読み、マージする。
- 手元の対話のセッションでしか確かめられない事実を確かめる。
- 段階2の後、確認を `report` で2週間動かす。誤った指摘が5%未満なら、`enforce` に切り替える。製品リポジトリに検査を置くのは、その後にする。
- 段階5の後、このブランチをmainにする。
- mainにした直後に、`stable` のブランチをmainの先端に作る。プラグインの導入の手順が、この参照を追う。
- mainにした後、mainにブランチ保護を付ける。PRを必須にし、CIの `verify` の成功を必須にする。
- 段階6ができるまで、`stable` の参照を手で進める。
- 段階6を始める時に、評価の課題のリポジトリを非公開で作る。
- 最後の段階の後、`README.md` に名前の決まっていないファイルが残っていないことを確かめる。
- 最後の段階の後、`build/` と `AGENTS.md` のBuildingの節を消す。
