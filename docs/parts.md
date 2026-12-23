# 部品台帳

配るものを1行ずつ並べる。どの部品も「これが無いと、モデルが何をできないか」という仮説である。
センサーは、仮説を確かめるテスト（`test:`）か、評価の課題（`eval:`）である。
所有者が残すと決めた部品は、所有者の指定の列に `残す` と書く。`make verify` は、配るものがどれも行を持ち、行が欠けていないことを確かめる。

| 部品 | 仮説 | センサー | 退役の条件 | 所有者の指定 |
|---|---|---|---|---|
| `plugin/skills/spec` | 所有者だけが決められる点を、モデルは決定の表にまとめずに実装を始める | eval: spec-decision-table | 外した評価で、決定の表の課題に悪化が無い |  |
| `plugin/skills/ok` | 承認の合図を、モデルが自分で出してしまう | test: /ok のスキルは、モデルからは呼び出せない設定になっている | Claude Codeが、人だけが出せる承認を標準で持つ |  |
| `plugin/skills/japanese-writing` | モデルの日本語の文書は、規則を渡さないとtextlintの検査を通らない | eval: japanese-writing | 外した評価で、文章の課題に悪化が無い |  |
| `plugin/skills/english-writing` | モデルの英語の指示文は、規則を渡さないと長くなる | eval: english-writing | 外した評価で、文章の課題に悪化が無い | 残す |
| `plugin/skills/agent-docs` | モデルは `AGENTS.md` に、守らせる取り決めと経緯を混ぜて書く | eval: agent-docs | 外した評価で、文書の課題に悪化が無い | 残す |
| `plugin/skills/tdd` | モデルは、テストを先に赤で置かずに実装を書く | eval: tdd-red-first | 外した評価で、赤のコミットの課題に悪化が無い |  |
| `plugin/skills/ui` | モデルの作る画面は、指針を渡さないと見た目と操作がそろわない | eval: ui-guidelines | 外した評価で、画面の課題に悪化が無い | 残す |
| `plugin/skills/gitlab-mr` | モデルは、GitLabのMRを作る手順を誤る | eval: gitlab-mr | Claude CodeがGitLabのMRを標準で作れる | 残す |
| `plugin/skills/switch-base` | 所有者は、統合先へ戻って最新にする手順を、端末ごとに同じ名前で呼びたい | test: gitのスキルは、switch-base と sync-base だけをモデルが呼べ、ほかは人だけが呼べる | 所有者が、どの端末でもこのスキルを使わなくなる | 残す |
| `plugin/skills/sync-base` | モデルは、統合先を取り込むとき、指示が無いとrebaseを持ちかけるか、統合先を誤る | test: ブランチを決める節は、それを持つgitのスキルのどれでも同じ文面である | 所有者が、どの端末でもこのスキルを使わなくなる | 残す |
| `plugin/skills/rebase` | モデルは、対話のgitを使わずにコミットをまとめ直す手順を誤り、木を変えてしまう | test: gitのスキルは、switch-base と sync-base だけをモデルが呼べ、ほかは人だけが呼べる | 所有者が、どの端末でもこのスキルを使わなくなる | 残す |
| `plugin/skills/cleanup-merged` | モデルは、統合済みのブランチを消すとき、長く使うブランチまで候補に入れる | test: ブランチを決める節は、それを持つgitのスキルのどれでも同じ文面である | 所有者が、どの端末でもこのスキルを使わなくなる | 残す |
| `plugin/skills/release` | モデルは、CalVerの次のタグの番号を数え誤る | test: gitのスキルは、switch-base と sync-base だけをモデルが呼べ、ほかは人だけが呼べる | 所有者が、どの端末でもこのスキルを使わなくなる | 残す |
| `plugin/skills/mr` | モデルは、MRとPRの宛先のブランチを、ブランチの決まりから選び誤る | test: ブランチを決める節は、それを持つgitのスキルのどれでも同じ文面である | 所有者が、どの端末でもこのスキルを使わなくなる | 残す |
| `plugin/skills/mr-main` | モデルは、リリースのMRで、統合先のブランチへ新しいコミットを足してしまう | test: ブランチを決める節は、それを持つgitのスキルのどれでも同じ文面である | 所有者が、どの端末でもこのスキルを使わなくなる | 残す |
| `plugin/skills/mr-qa` | モデルは、QAのMRで、元のブランチを消す設定にしてしまう | test: ブランチを決める節は、それを持つgitのスキルのどれでも同じ文面である | 所有者が、どの端末でもこのスキルを使わなくなる | 残す |
| `plugin/skills/merge-develop` | 所有者は、別の端末で慣れた名前で `sync-base` を呼びたい | test: 別名のスキルは、人だけが呼べ、呼び先のスキルを名指す | 所有者が、どの端末でもこの名前を使わなくなる | 残す |
| `plugin/skills/switch-develop-branch` | 所有者は、別の端末で慣れた名前で `switch-base` を呼びたい | test: 別名のスキルは、人だけが呼べ、呼び先のスキルを名指す | 所有者が、どの端末でもこの名前を使わなくなる | 残す |
| `scripts/check-invariants.sh` | モデルは、不変条件を足してもテストを付け忘れる | test: INV-02：AGENTS.md の不変条件はどれも、その番号を名前かタグに持つテストを持つ | 外した評価で、不変条件を足す課題に悪化が無い |  |
| `scripts/check-invariant-change.sh` | モデルは、所有者の承認の印が無いまま不変条件を書き換える | test: 不変条件の節を変えるコミットに Invariant-Change: の行が無いとき、make verify が失敗する | 外した評価で、不変条件を変える課題に悪化が無い |  |
| `scripts/check-change.sh` | モデルは、変更を捕まえないテストを書くか、テストを書かない | test: コードを変えてテストを変えていないとき、確認は指摘を出す | 結果の記録に、指摘が3か月続けて無い |  |
| `scripts/record-outcome.sh` | 検査の結果を残さないと、検査が要るかを測れない | test: INV-13：結果の記録の行は、時刻、検査の名前、種類、件数だけを持つ | 結果の記録を読む検査とループが無くなる |  |
| `scripts/behaviors.sh` | モデルは、今の振る舞いをテストから読み取らず、古い文書に頼る | test: make behaviors が、すべてのテストの名前と不変条件を出力する | 外した評価で、振る舞いを尋ねる課題に悪化が無い |  |
| `scripts/check-decisions.sh` | モデルの決定の表は、判定の行か、段と参照を欠く | test: 決定の表の前に 判定： で始まる行が無いとき、検査が失敗する | 外した評価で、決定の表の課題に悪化が無い |  |
| `scripts/check-plans.sh` | 終わった計画の表が、実在しないテストを指したまま残る | test: 終わった計画の表で、振る舞い の行の参照するテストが実在しないとき、検査が失敗する | 外した評価で、計画を終える課題に悪化が無い |  |
| `templates/product` | 無人の実行のモデルは、検証規約を通さずにpushする | test: INV-07：ひな形のpre-pushのhookが、make verify-fast の後に make verify を呼ぶ | Claude Codeが、pushの前の検証を標準で持つ |  |
| `templates/product-unprotected` | クラウドのセッションのモデルは、ブランチ保護の無いmainへ直接pushする | test: ブランチ保護が無いと答えたリポジトリに置くpre-pushのhookは、クラウドのセッションからの統合先のブランチへのpushを、コマンドの書き方によらず止める | ブランチ保護の無い製品リポジトリが無くなる |  |
| `templates/user` | モデルは、全リポジトリに共通の作法を、指示が無いと守らない | test: 共通の指示のひな形が2,000バイトを超えるとき、検査が失敗する | 外した評価で、どの課題にも悪化が無い |  |
| `tiers/dev` | モデルは、制限が無いとプロジェクトの外へ書き込む | test: INV-08：dev と untrusted の設定は、プロジェクトと一時フォルダーの外に、書き込みの許可を持たない | Claude Codeの既定の設定が、同じ制限を持つ |  |
| `tiers/untrusted` | 信頼できない内容を読んだモデルは、その中の指示に従ってpushや送信をする | test: untrusted の設定は、pushとPRの作成を拒否し、接続先を許可の一覧に限る | Claude Codeが、同じ制限の起動の方法を標準で持つ |  |
| `uskn-harness install` | ユーザー層の設定は、手で置くと端末ごとにずれる | test: INV-11：install は、書く前に差分を出力する | Claude Codeのプラグインが、設定と共通の指示も配れる |  |
| `uskn-harness init` | 製品リポジトリのhookと検査は、手で置くと古い写しが残る | test: INV-06：init は、必須の3つのほかのファイルを、答えで選ばれたときだけ置く | 配るひな形と検査の写しが無くなる |  |
| `uskn-harness doctor` | 配ったものが古いか欠けていても、ユーザー層にほかの経路で物が入っても、人もモデルも気づかない | test: doctor は、何も問題が無いとき、終了コード0を返して何も書かない | `install` と `init` が無くなる |  |
| `uskn-harness trust` | 自分で入れた物を毎回挙げると、人は棚卸しの出力を読まなくなる | test: trust で記録したスキルは、中身が変わるまで doctor が挙げない | Claude Codeが、入れた物の指紋を記録して変更を知らせる |  |
| `uskn-harness capture` | 人がユーザー層で手で変えた設定は、ハーネスへ戻す手順が無いと、端末に残ったまま次の `install` で衝突になる | test: capture は、ユーザー層で手で変えた設定と共通の指示を、mainから切ったブランチのコミットにしてPRを作り、cloneの作業ツリーを変えない | ユーザー層を手で変える運用が無くなる |  |
| `uskn-harness untrusted` | `untrusted` の起動の引数を、人は毎回正しく打てない | test: uskn-harness untrusted の起動は、ユーザー層の設定を読み込まない | Claude Codeが、設定の組を名前で選ぶ起動を標準で持つ |  |
