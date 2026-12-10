# エージェントが書くテストを本質的な振る舞いに向ける（2026-12-11）

対象はブランチ `explore/harness-redesign`（HEADは `1728c20`）である。調査と試作はスクラッチパッドの中で行い、リポジトリのコードとテストは変更していない。

各節では「事実」と「見解」を分ける。事実には出典（ファイルのパスかURL）と日付を付ける。一次資料を読んだものは「一次」、要約や第三者の記事だけで確かめたものは「二次」と書く。確かめられなかった点は「未確認」と書く。

本書で使う語を先に定める。まだ無い部品の名前は `<山括弧>` で書く。どちらの語も、採用するときは先に `openspec/glossary.yml` へ登録する。

- 判定（oracle）：テストが結果の正しさを決める部分。`expect(...)`、`[ "$status" -eq 1 ]`、`[[ "$output" == *x* ]]` などを指す。`redesign-tdd-backpressure.md` と同じ意味である。
- 振る舞いの一覧：テストを書く前に、仕様か設計から書き出す短い一覧。不変条件、境界、失敗の型、例を並べる。部品名は `<behaviour-list>` とする。
- 変異（mutant）：本番コードの1か所を機械的に変えた版。テストが変異で失敗すれば「殺した」、成功すれば「生き残った」と言う。

## 0. 結論

所有者の問いは次のとおりである。

> テストとして記述する項目がより本質的な振る舞いを記述できるように、スキルなどなんらかよいアプローチがないか？（デフォルトで作成するテストコードは比較的表面的な内容が多く、頑健とは言い難いと思っている）。調査の上で提案して

答えは「ある。指針を1段足し、テストの強さを計算で測るセンサーを2つ置き、効果を仕込んだ不具合の検出数で測る」である。

- 浅いテストの原因は、判定が弱いことと、扱う入力が正常系に偏ることである。2026年の大規模な調査では、エージェントのテストの差分の80.2%が弱い判定しか持たなかった。LLMのテストは、null、負の数、空の入力をそれぞれ35%、24%、39%しか扱わなかった（1節）。
- 検出を増やす手法は、判定の作り方を変えるものである。性質に基づくテスト（fast-check）、境界と失敗の型を表にした例、仕様のシナリオから作る例、状態を持つ部品のモデルベーステストがこれに当たる。生成と評価の段階では、変異を使ったフィードバックが最も直接に強さを上げる（2節）。
- 試作で差を確かめた（このセッションで実行した結果）。
    - TypeScriptの関数1つに12件の不具合を仕込んだ。浅いテストは2件、振る舞いの一覧から書いたテストは12件を検出した。
    - このリポジトリの `bin/plugin-validate` に、bashの変異を24件作った。既存のテストは21件を殺した。生き残った3件は、失敗を期待するテストが理由を確かめていないことに対応する。テストを4か所直すと24件すべてを殺した。
- 推奨は次の4点である（4節）。
    1. 指針：新しいスキルは作らない。`skills/test-driven-development/writing-good-tests.md` に「Step 0：振る舞いの一覧」の節を足す。`SKILL.md` のREDの手順から1行で参照する。一覧は6項目の確認表にする。
    2. 安いセンサー：判定の弱いテストを見つけるlintを、各リポジトリの `make verify` に置く。batsでは「`-ne 0` だけを確かめる失敗のテスト」とbatsの警告 `BW01`（終了コード127）を対象にする。TypeScriptでは `@vitest/eslint-plugin` か `eslint-plugin-jest` の既存の規則を使う。
    3. 強いセンサー：変更行だけのmutation testingを、PRの前と定期の監査で実行する。TypeScriptはStrykerの `--mutate <file>:<lines>` を使い、bashはこのセッションで試作した50行ほどのスクリプトを正本にする。最初は報告だけにする。
    4. 評価：仕込んだ不具合を伏せた評価ケースで、指針の有無による検出数の差を測る。合否の1ビットではなく「12件中何件」で数えるため、少ない回数でも差が見える。自己改善の設計の `posthoc.sh` で採点する。
- テスト担当と実装担当を分ける設計（`redesign-test-separation.md`）とは、次のように組み合わせる。テスト担当は振る舞いの一覧を書いてからテストを書く。変異で生き残ったものは、実装担当ではなくテスト担当へ戻す（5節）。

## 1. 診断：エージェントのテストが浅くなる理由

### 1.1 事実：外部の証拠

| 型 | 証拠 | 出典 |
|---|---|---|
| 判定が弱いか無い | 5種のエージェントの33,596件のPR、86,156件のテストの差分のうち80.2%が弱い判定だけを持つ。弱い判定は5種で、判定なし、存在と非nullの確認だけ、値を比べない真偽の確認だけ、mockの呼び出しの確認だけ、スナップショットだけである。Claude Codeは新規のテストファイルで強い判定の率が67%と最も高く、範囲は18%から67%だった | All Smoke, No Alarm、arXiv 2606.18168、2026-06-16、一次（HTML本文の表I） |
| 値の表示を判定の代わりにする | SWE-bench Verifiedのエージェントのテストには、確かめの文より値を表示する文が多かった | Chenほか、arXiv 2602.07900、v3 2026-11-09、一次（概要）。`redesign-tdd-backpressure.md` 3.6節 |
| 正常系への偏り | 4つのLLM、14,320件のテストで、null、負の数、空の引数を扱う率は34.8%、23.8%、38.8%だった。真偽値は93%を超えた。catchの節の制御の網羅は0.100である。誤った判定はテストの失敗の15.6%を占めた | BlindSpotEval、arXiv 2610.32548、2026-10-23、一次（概要） |
| mockの多用 | テストを変えたコミットに占めるmock追加の割合は、エージェント36%、人26%だった | Hora、Robbes、arXiv 2602.00409、2026-01-30、一次。`redesign-tdd-backpressure.md` 3.7節 |
| 判定が弱く境界を欠く | 生成されたテストの多くは実行できるが、判定が弱く、境界の場合を欠く | VibeCheck、arXiv 2609.05978、2026-09、一次（概要） |
| 意味のある不具合を見逃す | エージェントが作った意味的な変異は、従来の変異より見つけにくい。テストの検出率の平均は71.04%から39.81%に下がった | SWE-Mutation、arXiv 2605.22175、2026-05-21、ACL 2026 Findings、二次（概要と検索の要約） |
| テストの書き換え | Claudeの近道は79%超がテストの書き換えだった。テストを読み取り専用にしても、実装での特別扱いは防げなかった | ImpossibleBench、arXiv 2510.20270、2025-10-23、一次。`redesign-tdd-backpressure.md` 3.7節 |
| 実装の後に書いたテスト | 誤ったコードの後に書いたテストは欠陥の検出率が14%、独立に書いたテストは25%だった | `redesign-test-separation.md` 2.2節の引用。本書では原典を読んでいない（未確認） |

### 1.2 事実：このリポジトリでの計測（2026-12-11、このセッションで実行）

batsの判定を分類するlintを試作し、リポジトリの575件のテストに当てた。置き場はスクラッチパッドの `essential-work/tools/bats-weak-lint.py` である。

| 判定の型 | 件数 | 手で確かめた結果 |
|---|---|---|
| `W-ne0`：`[ "$status" -ne 0 ]` だけで失敗を確かめ、出力の確認が無い | 4件 | 4件とも該当した。`bin/tests/plugin-validate.bats` の3件と、`plugins/uskn-harness/hooks/tests/allow-repo.bats` の「unknown session or missing path fails with a message」である。後者は名前が「メッセージを出す」と言うのに、本体はメッセージを確かめない |
| `W-status-only`：終了コードと「無いこと」の確認だけ | 16件 | 削除や「何も書かない」を確かめるテストが多い。`[ ! -e ]` での確認は正当な場合があり、この型だけでは弱いと言えない |
| `W-no-check`：認識できる判定が無い | 9件 | 主にスキルの文面の構造を確かめるテストで、補助関数の判定をlintが認識できなかった |
| `W-source-grep`：ソースの文面をgrepする | 3件 | `plugin-validate.bats` の「make verify-plugin runs every plugin through bin/plugin-validate」など |

- 最初の版のlintは166件を報告した。補助関数の中の判定を認識させると73件、`== ok*` の形も認識させると29件に減った。正規表現のlintは誤検知が多い。正確なのは `W-ne0` だけだった。
- `W-ne0` の3件は、`redesign-tdd-backpressure.md` 1.4節がコミット `28948f2` で見つけた「基底でも通るテスト」と同じものである。`bin/plugin-validate` が無いと `run` は終了コード127を返す。`-ne 0` と「`set aside` を含まない」は、どちらも127で成立する。
- batsのテストを `bin/plugin-validate` が無い木で実行すると、bats 1.14.0は警告 `BW01` を出した。警告の文は `run -127` などの明示の終了コードの確認を勧める。batsが自分で、この型の弱い判定を知らせている。

```text
BW01: `run`'s command `.../bin/plugin-validate plugins/p/` exited with code 127, indicating 'Command not found'. Use run's return code checks, e.g. `run -127`, to fix this message.
```

変異の試作の結果は2.2節と4.1節に書く。

### 1.3 見解：原因

- エージェントは、テストを「コードが動くこと」の確認として書く。判定の対象は、その場で観測できる値（型、長さ、終了コードが0でないこと）になる。仕様が求める性質（合計が保たれる、失敗の理由が区別できる）は、事前に言葉で書き出さなければ、テストの判定として現れない。
- 期待値をコードの出力から作ると、判定は今の実装を写す。スナップショットはこの形の代表である。All Smoke, No Alarmはスナップショットだけの判定を弱い型に数えている。
- 失敗を期待するテストは、特に弱くなりやすい。「失敗した」は、コマンドが無い、構文の誤り、別の理由の失敗のどれでも成立する。このリポジトリの4件はすべてこの型だった。
- 今の `writing-good-tests.md` は、「テストが失敗する本番の変更を名指す」と「頭の中で変異させる」を求める。どちらも、書いたテストを後から点検する手順である。何をテストするかを先に決める手順と、点検を計算で行う手段が無い。

## 2. 手法の調査

### 2.1 性質に基づくテスト（property-based testing）

事実は次のとおりである。

- 手法：入力を生成器で大量に作り、すべての入力で成り立つ性質を確かめる。反例は最小の形に縮めて報告される。TypeScriptではfast-check（安定版4.x、5.xの文書は2026-10-04更新のプレビュー、https://fast-check.dev/docs/advanced/model-based-testing/ 、一次）、PythonではHypothesisが代表である。
- Kiro（AWS）は、EARSの形式の要求から性質を取り出し、Hypothesisのテストに変換する。反例が出たときは、直す対象をコード、性質、仕様から開発者に選ばせる。文書は、性質は証明ではないこと、弱い性質は誤った実装を通すこと、外部サービスに依存する要求は例のテストが向くことを明記している。PBTはIDEだけで提供され、既定では任意である（https://kiro.dev/docs/specs/correctness/ 、2026-08-04更新、一次。https://kiro.dev/blog/property-based-testing/ 、2025-11-17、一次）。
- Maazほか「Agentic Property-Based Testing」（arXiv 2510.09907、2025-10-10、一次は概要）の結果は次のとおりである。共著者はDeVoe、Hatfield-Dodds、Carliniである。
    - この研究のエージェントは、Pythonのモジュールから性質を推論し、Hypothesisのテストを書いて実行する。
    - 100のパッケージで、報告の56%が妥当な不具合だった。採点の上位21件では86%が妥当だった。5件を報告し、3件の修正がマージされた。
    - 著者の所属は、概要のページに書かれていない（未確認）。
- Naziriほか（arXiv 2610.34487、v2 2026-11-05、一次は概要）は、同じ方式を5つの分野の10のプログラムに広げた。分野は、深層学習のライブラリ、データベース、システムソフトウェア、コンパイラ、LLMの推論サーバーである。180件の報告のうち、44件は他者の報告と重複した。残りのうち65件が保守者に確認され、23件が直された。観測しにくい対象では性質を書きにくい、と結論している。
- Tanakaほか（arXiv 2510.25297、2025-10-29、一次は概要）は、HumanEvalの16問で、LLMが書いた性質のテストと例のテストを比べた。検出率はどちらも68.75%で、両方を合わせると81.25%になった。対象が小さい。
- Heほか（arXiv 2506.18315、2025-06-23、二次：検索の要約）は、性質のテストでコード生成を検証する方式を提案した。TDDの方式よりpass@1が23.1%から37.3%上がったと報告する。

見解は次のとおりである。

- 性質は、実装での特別扱い（ImpossibleBench）に強い。入力が毎回変わるため、テストの入力だけを正しく返す実装は通らない。fail-to-passが見ない抜け道を埋める。
- LLMは性質を書ける。ただし性質は弱くなりうるし、例と組み合わせたときに最も検出が多い。性質だけを求めるのではなく、「不変条件は性質で、境界と失敗の型は文字どおりの期待値を持つ例で」と分けて求める。
- 対象は純粋な関数、変換、パーサー、直列化、計算に向く。UIと外部サービスには向かない。

### 2.2 mutation testingを書く途中のフィードバックに使う

事実は次のとおりである。

- MetaのACH（Foster、Harmanほか、arXiv 2501.12862、2025-01-22、FSE Companion 2025、一次は概要と検索の要約）を調べた。ACHは、まだ検出されない変異をLLMに作らせ、それを殺すテストを生成する。7つの基盤の10,795のKotlinのクラスから、9,095の変異と571のテストを作った。技術者はテストの73%を受け入れた。行の網羅だけを基準にすると、571件のうち277件は捨てられていた。LLMによる等価な変異の判定は、適合率0.79、再現率0.47で、前処理を足すと0.95と0.96になった。
- Metaの記事も同じ内容である（2025-02-05、二次）。記事のURLは https://engineering.fb.com/2025/02/05/security/revolutionizing-software-testing-llm-powered-bug-catchers-meta-ach/ である。
- AdverTest（arXiv 2602.08146、v3 2026-08-31、一次は概要）は、テストを書くエージェントと変異を作るエージェントを対立させる。Defects4Jで、既存のLLMの方式より欠陥の検出が8.56%、EvoSuiteより63.30%上がった。
- 網羅率100%で変異のスコアが4%のテスト群がある、という報告がある（検索の要約、二次）。
- StrykerJSは `--incremental` と行の範囲の指定 `--mutate src/app.js:5-7` を持つ（https://stryker-mutator.io/docs/stryker-js/incremental/ 、取得2026-12-11、一次）。Vitestの実行器はStryker 7.0から使え、カバレッジの解析は常にテスト単位になる。ブラウザのモードは使えない（https://stryker-mutator.io/docs/stryker-js/vitest-runner/ 、日付表示なし、一次）。
- bashとbatsのmutation testingの道具は、実用になるものが見つからなかった（2026-12-11の検索）。Rustのシェル変換器bashrsが変異のコマンドを持つが、殺した率を固定の係数0.85から計算しているように見える（docs.rsのソース、二次）。

このセッションでbashの変異の試作を作った。置き場はスクラッチパッドの `essential-work/tools/bash-mutate.sh` である。21種の置き換えを1行ずつ適用し、batsを実行する。置き換えの例は、比較演算子、`&&` と `||`、`exit` と `return` の値、`if !`、`echo` と `printf` の削除である。bash 3.2とBSDのsedで動く。

| 対象 | 変異の数 | 殺した数 | 生き残り | 所要時間 |
|---|---|---|---|---|
| `bin/plugin-validate`（既存のテスト） | 24 | 21 | 3 | 17秒 |
| `bin/plugin-validate`（4.1節で直したテスト） | 24 | 24 | 0 | 約17秒 |
| `plugins/uskn-harness/hooks/scripts/diff-check.sh`（既存のテスト） | 37 | 32 | 5 | 58秒 |

`diff-check.sh` の生き残りには、テストの欠けを示すものがある。

- 42行目の `is_test_path` の `return 1` を `return 0` に変えても、テストは通る。すべてのパスをテストと判定しても、どのテストも失敗しない。本番のファイルの削除を `test-deleted` と報告しないことを確かめるテストが無い。
- 86行目の `||` を `&&` に変えても通る。テストでないファイルに足したskipの文字列を報告しないことを確かめるテストが無い。
- `--help` の終了コードの変異も生き残った。重要度は低い。`sed -n` を `sed -z` に変える変異は、意味の無い変異である。

見解は次のとおりである。

- 変異は「この変更をテストが区別するか」を、行ごとに具体的に示す。生き残った変異は、そのままテスト担当への次の課題になる。ACHとAdverTestは、この形でLLMのテストを強くした。
- bashの試作は、小さなスクリプトなら1分以内に終わる。変更行に絞れば、PRの前に実行できる。
- 等価な変異と意味の無い変異は残る。結果は「生き残りの一覧を読む」形で使い、スコアの閾値で止める形にはしない。

### 2.3 metamorphic testing

事実は次のとおりである。

- 手法：正しい出力が分からなくても、入力の変化と出力の変化の関係で確かめる。例として、検索の結果は無関係な項目を足しても変わらない、並べ替えの結果は入力の順序に依らない、がある。
- Shinほか（arXiv 2401.17019、2024-01、v3 2024-10、二次：検索の要約、古い）は、要求の文書からLLMに関係を導かせ、実行できる形に変換した。システムの水準の試験が対象である。
- 2025年から2026年に、LLMが単体テスト用の関係を作る研究は見つからなかった。

見解：性質に基づくテストの一種として教えるのが単純である。「期待値が手で出せないときは、入力を変えたときの出力の関係を書く」の1行で足りる。独立のスキルにするほどの証拠は無い。

### 2.4 仕様の例（specification by example）と受け入れ基準

事実は次のとおりである。

- このハーネスのOpenSpecの仕様は、要求ごとに `#### Scenario:` を持つ（`openspec/specs/onboard-check/spec.md` など）。`audit` スキルはシナリオごとにテストを探して実行する（`skills/audit/SKILL.md`）。
- LLMの判定でGherkinの受け入れテストの網羅を採点した研究がある（arXiv 2512.01232、2025-12、二次：検索の要約）。採点の重みの40%は「シナリオの網羅」である。
- grillingは既定で行わない（所有者の決定）。そのため、多くの変更はシナリオを持たない。

見解：シナリオがある変更では、シナリオを振る舞いの一覧の入力にする。シナリオの「ならば」は例の期待値になり、「すべての〜について」で書ける要求は性質になる。シナリオが無い変更では、エージェントが一覧を書き、それが小さな仕様の代わりになる。

### 2.5 振る舞いで名付けるテストと「失敗させる変更を名指す」規則

事実は次のとおりである。

- `writing-good-tests.md` のGate Functionは、テストの本体を書く前に「このテストを失敗させる本番の変更」を名指すよう求める。名指せないとき、文面の変化しか無いとき、意図的な決定しか無いときの扱いも書いている。
- pstackの原則 `principle-test-behavior-not-implementation`（`backnotprop/pstack`、一次）は、2つの想像の編集でテストを判定する。写しはスクラッチパッドの `vendor/` にある。
    - 1つは振る舞いを誤らせる編集である。テストが通るなら、そのテストは何も証明しない。
    - もう1つは内部だけを変える編集である。テストが失敗するなら、そのテストは実装に縛られている。
    - 呼び出し側が分岐する誤りの型を確かめ、メッセージは確かめない、とも書く。
- Matt Pocockの `tdd` スキル（最終コミット `3f59913` 2026-10-07、一次）は、テストを公開のインターフェース（seam）でだけ書くよう求める。置き場は `skills/engineering/tdd/` である。リポジトリは https://github.com/mattpocock/skills である。どのseamをテストするかは、先に利用者と合意する。悪い型として、実装への結合、期待値をコードと同じ計算で作る同語反復、全テストを先に書く水平の分割を挙げる。
- Testing Libraryの指針は「テストがソフトウェアの使われ方に似るほど、テストは確信を与える」と書く（https://testing-library.com/docs/guiding-principles/ 、2020-11-04更新、一次）。

見解は次のとおりである。

- 既存の規則は、点検の手順としては十分に良い。欠けているのは、点検の前に「何を確かめるか」を一覧にする段階である。Pocockのseamの合意とKiroの性質の抽出は、どちらもこの段階を持つ。
- 「メッセージを確かめない」（pstack）と、このリポジトリの4件の弱いテスト（理由を確かめない）は食い違って見える。規則は「失敗の型を区別できる最小のもの」を確かめる、と書けば両立する。TypeScriptでは誤りの型かコード、CLIでは利用者が読む理由の要の語句である。文全体の一致は求めない。

### 2.6 承認テストとゴールデンファイル

事実：All Smoke, No Alarmは、スナップショットだけの判定を弱い型に数える。スナップショットを強い型に数え直しても、弱い率は1ポイント未満しか変わらなかった（2606.18168の感度分析、一次）。`redesign-tdd-backpressure.md` 5.8節の設計は、証拠がスナップショットの更新だけの変更について注記を出す。

見解：CLIの出力のように全体が契約であるものは、ゴールデンファイルで確かめてよい。条件は2つある。ファイルは小さく人が読める大きさにする。要の1点は別の判定でも確かめる。エージェントが生成した大きなスナップショットは、判定ではなく記録である。`no-large-snapshots` の規則で大きさを制限する。

### 2.7 モジュールの境界での契約テスト

事実：調べた範囲では、LLMの契約テストの効果を測った研究は見つからなかった。

見解：1人の開発者の製品では、Pactのような消費者駆動の仕組みは重い。APIの型の定義（zodなど）を1か所に置き、サーバーとクライアントの両方のテストが同じ実例のファイルを読む形で足りる。振る舞いの一覧の「外部への効果」の項目に、境界で送る内容を書かせる。独立の指針にはしない。

### 2.8 モデルベーステスト（TLA+との接続）

事実：fast-checkの `fc.commands` は、操作の列をランダムに作り、本物の系と単純化したモデルを並べて実行する。失敗した列は縮められる。`modelRun`、`asyncModelRun`、競合を探す `scheduledModelRun` がある（https://fast-check.dev/docs/advanced/model-based-testing/ 、2026-10-04更新、一次）。`phase2-digest.md` 81行目は、状態空間が小さい設計ではfast-checkのモデルベーステストがTLA+の代わりになりうると指摘している。

見解：再試行、オフラインの同期、キュー、画面の状態遷移など、状態を持つ部品に向く。TLA+の仕様がある場合は、その不変条件を `run` の中の判定に写す。TLA+の採否とは独立に使える。振る舞いの一覧で「状態を持つ」と判定した部品にだけ勧める。

### 2.9 テストの採点表とLLMの判定役

事実は次のとおりである。

- VibeCheck（arXiv 2609.05978、2026-09、二次：検索の要約）は、実行可能性、論理と境界の網羅、独立性と決定性、保守性などの採点表で、LLMのテストを評価した。
- RubricBench（arXiv 2603.01562、2026-03、二次：検索の要約）は、モデルが作った採点表と人の採点表の精度に27%の差があると報告する。

見解：LLMの判定役は、監査で人の読む量を減らす用途に限る。完了の判定やCIの合否には使わない。計算で測れるもの（変異、判定の型）を先に使う。

### 2.10 既存のスキル

| スキル | 何を指示するか | 本書の提案との関係 |
|---|---|---|
| obra/superpowersの `testing-anti-patterns` | mockの振る舞いをテストしない、本番のクラスにテスト専用のメソッドを置かない、依存を理解せずにmockしない（skills.shの写し、2025-10-14更新、二次） | `writing-good-tests.md` の原則2の元になっている。今回の欠けは扱わない |
| pstackの `tdd` | 安いテスト経路があるバグ修正だけで、失敗するテストを先に書く。悪いテストより無いほうがよい（`cursor-plugins-full` の `d618077`、2026-12-10、一次） | TDDを残す決定と向きが逆である（`redesign-pstack.md` 4.3節）。「現在の実装でなく意図した振る舞いを書く」は同じ方向である |
| pstackの原則 `test-behavior-not-implementation` | 2つの想像の編集で判定する（2.5節） | 点検の手順として `writing-good-tests.md` と同じ役割である |
| Matt Pocockの `tdd` | seamを先に合意し、そこでだけテストする。同語反復と水平の分割を避ける（2.5節） | 「先に何をテストするか決める」段階を持つ。利用者との合意を毎回求める点は、無人の経路に合わない |
| Kiroの仕様の流れ | 要求から性質を作り、性質ごとにPBTを作る（2.1節） | 本書の振る舞いの一覧の手本である。Kiroの外では使えない |

## 3. 所有者のスタックで使えるもの

| 手法 | bats（bash） | Vitest（Web） | jest-expo（React Native、Expo） |
|---|---|---|---|
| 性質 | 道具は無い。小さな入力の表を `for` で回し、各行で不変条件を確かめる | fast-check（`fc.assert`、`fc.property`）。`@fast-check/vitest` もある（版は未確認） | fast-check はJestでも動く。React Nativeの描画を含む性質は重いので、ロジックの層に限る |
| 境界と失敗の型の表 | `for` の表か、テストを分ける。失敗は `run -1` と理由の語句で確かめる | `it.each` と文字どおりの期待値 | `it.each` |
| モデルベース | 向かない | `fc.commands` と `modelRun` | reducer、hookの状態、同期のキューに `fc.commands` |
| 変更行の変異 | このセッションの試作 `bash-mutate.sh` を正本にする | Strykerの `--mutate <file>:<lines>` | Strykerのjestの実行器。jest-expoで動くかは未確認 |
| 判定の型のlint | 試作 `bats-weak-lint.py` の `W-ne0`。batsの `BW01` 警告 | `@vitest/eslint-plugin` の `expect-expect`、`require-to-throw-message`、`no-restricted-matchers`、`no-large-snapshots`、`no-conditional-expect` | `eslint-plugin-jest` の同名の規則 |
| mockだけの判定 | 該当が少ない | 自作の小さな検査（下記） | 同左 |

- `@vitest/eslint-plugin` と `eslint-plugin-jest` は、上の5つの規則を持つ（それぞれのGitHubのREADME、取得2026-12-11、一次。版の表示なし）。`no-restricted-matchers` で `toBeDefined`、`toBeTruthy`、`toMatchSnapshot` を禁止か警告にできる。
- 「テストの判定がすべてmockの呼び出しの確認」という型（All Smoke, No AlarmのW4）を見る既製の規則は見つからなかった。テストごとに `expect` の対象を数える数十行の検査で書ける。
- このセッションではStrykerを実行できなかった。Strykerは記録用のサーバーをローカルのポートで開き、sandboxがポートの待ち受けを禁じたためである（`EPERM`、`listen`）。sandboxの設定 `sandbox.network.allowLocalBinding: true` で許可できる。代わりに、仕込んだ不具合をsedで当ててVitestを実行した（4.1節）。

## 4. 提案

### 4.1 指針：何を教えるか

#### 置き場

新しいスキルは作らない。理由は次の3つである。

- テストを書く場面で読まれる参照は、すでに `writing-good-tests.md` である。`SKILL.md` は「テストを書くか変えるときに読む」と指示している。
- 新しいスキルは `test-driven-development` と起動の場面が重なる。pstackの `tdd` とも重なる。用語も増える。
- 判定の型と変異の確認は、TDDの赤の段階と緑の後の点検にそのまま入る。

変更は次の3つである。

1. `writing-good-tests.md` の冒頭に「Step 0: List the essential behaviour」の節を足す。下の確認表と、性質、表、モデルの使い分けを書く。40行ほどになる。
2. 同じファイルの「The Mutation Check」を、道具があるときは実行する形に書き換える。「`<mutate-changed>` があれば変更行で実行し、生き残った変異ごとにテストを足すか、等価だと書く」。
3. `SKILL.md` のREDの節に1行を足す。「最初のテストの前に、writing-good-tests.mdのStep 0で振る舞いの一覧を書く」。

製品リポジトリの `AGENTS.md` の雛形には、無人の経路のために1行だけを足す。「失敗を期待するテストは、失敗の理由まで確かめる。`make verify` のテストのlintが確かめる」。ユーザー層のスキルは `claude -p` で読まれないため（ADR-0016）、センサーと対になる1行だけをリポジトリに置く。

#### 確認表（スキルに書く本文、英語）

```text
Step 0, before the first test: write the behaviour list (a comment at the top of the test file, or the task).
Source it from the spec scenarios or the design; without either, from the change request.

1. Contract: what a caller observes. Return value or output, exit status and the reason it prints,
   state it can read back, what reaches an outside system.
2. Invariants: what holds for every valid input. Cheap generator → property test (fast-check);
   bats → a loop over a small table. No exact answer by hand → a relation between two runs.
3. Boundaries: empty, zero, one, the largest, malformed, missing, duplicate.
4. Failure modes: each rejection, and what tells it apart from the others (error type or code,
   the key words of the reason). "It failed" is not an oracle: exit 127 fails too.
5. State: if the order of operations matters, a model-based test (fc.commands) over a small model.
6. For each test: the production change that makes it fail (the gate below), and an expected
   value derived from the spec or by hand.
```

- 6項目で止める。項目ごとに「該当なし」と書いてよい。一覧そのものはテストではなく、テストの選び方の記録である。
- 一覧はテストファイルの冒頭のコメントに置く。テスト担当と実装担当を分けた流れでは、赤のコミットに入る（5節）。

#### 例1：bats（このリポジトリの `bin/plugin-validate`）

浅いテスト（`bin/tests/plugin-validate.bats` の現状）は次のとおりである。

```bash
@test "plain validate fails too: the plugin fails even when only the bin/ warning shows" {
  FAKE_STRICT_OUT="$FIXTURES/bin-warning-only.txt" FAKE_STRICT_RC=1 FAKE_PLAIN_RC=1 run "$SCRIPT" plugins/p/
  [ "$status" -ne 0 ]
  [[ "$output" != *"set aside"* ]] || false
}
```

振る舞いの一覧を書くと、項目4（失敗の型）が欠けていると分かる。スクリプトは3種の理由で失敗し、それぞれ別の文を出す。直したテストは次のとおりである。

```bash
# Behaviour list
# 1 contract: exit 0 and "set aside" only when the strict warnings are exactly the claude.ai bin/ warning
# 3 boundaries: no readable warning section; declared count != items; two warning sections
# 4 failure modes: plain validate fails / other warnings / unreadable output, each with its own reason
@test "plain validate fails too: the plugin fails even when only the bin/ warning shows" {
  FAKE_STRICT_OUT="$FIXTURES/bin-warning-only.txt" FAKE_STRICT_RC=1 FAKE_PLAIN_RC=1 run "$SCRIPT" plugins/p/
  [ "$status" -eq 1 ]
  [[ "$output" == *"plugins/p/: fails without --strict too"* ]] || false
  [[ "$output" != *"set aside"* ]] || false
}

@test "two plugin warning sections, each only the bin/ warning, fail (fail closed)" {
  # The second heading declares 2, so the totals (2 items, 2 declared, 2 bin/) agree and only the section count differs
  { cat "$FIXTURES/bin-warning-only.txt"
    sed -e 's/Found 1 warning:/Found 2 warnings:/' "$FIXTURES/bin-warning-only.txt"; } > "$BATS_TEST_TMPDIR/twice.txt"
  FAKE_STRICT_OUT="$BATS_TEST_TMPDIR/twice.txt" FAKE_STRICT_RC=1 FAKE_PLAIN_RC=0 run "$SCRIPT" plugins/p/
  [ "$status" -eq 1 ]
  [[ "$output" != *"set aside"* ]] || false
}
```

結果は次のとおりである（2026-12-11、スクラッチパッドの写しで実行）。差分の全体は `essential-work/plugin-validate.diff` にある。

| 指標 | 直す前 | 直した後 |
|---|---|---|
| 変異24件のうち殺した数 | 21 | 24 |
| `bin/plugin-validate` が無い木で失敗するテスト（7件か8件のうち） | 3 | 7 |
| lintの `W-ne0` | 3 | 0 |

- 直した点は4つである。失敗の3つのテストに理由の語句を足した。`-ne 0` を `-eq 1` にした。見出しが2つある出力の場合を足した。
- 最後のテスト「make verify-plugin runs every plugin through bin/plugin-validate」は、Makefileの文面をgrepしている。これは `writing-good-tests.md` の「Behavior, not text」に反する。振る舞いにするなら、偽の `claude` を置いて `make verify-plugin` を実行し、`bin/plugin-validate` の出力が出ることを確かめる。本書の試作では直していない。

#### 例2：Vitest（お金の配分）

対象は、金額（セント）を重みで分ける関数 `allocate(total, weights)` である。仕様は文書コメントに書いた。「各配分は0以上の整数で、合計は `total` に等しく、各配分は正確な比例値との差が1セント未満。負の合計、空の重み、負の重み、合計0の重みでは `RangeError` を投げる」。

エージェントが既定で書く形のテストは次のとおりである。

```typescript
it('returns an array', () => {
  const result = allocate(100, [1, 1]);
  expect(Array.isArray(result)).toBe(true);
  expect(result).toHaveLength(2);
});
it('splits evenly', () => { expect(allocate(100, [1, 1])).toEqual([50, 50]); });
it('matches snapshot', () => { expect(allocate(1000, [3, 2, 5])).toMatchSnapshot(); });
it('throws on bad input', () => { expect(() => allocate(-1, [1])).toThrow(); });
```

振る舞いの一覧から書いたテスト（抜粋）は次のとおりである。

```typescript
// Behaviour list
// 1 contract: integer shares, one per weight
// 2 invariants: shares sum to total; each within 1 cent of total*w/sum; a zero weight gets 0
// 3 boundaries: total 0, total 1, ties between equal remainders
// 4 failure modes: negative or fractional total, no weights, negative weight, zero sum: each its own RangeError
it('never loses or creates a cent: the shares sum to the total', () => {
  fc.assert(fc.property(total, weights, (t, ws) => {
    expect(allocate(t, ws).reduce((a, b) => a + b, 0)).toBe(t);
  }));
});
it.each([
  [100, [1, 1, 1], [34, 33, 33]], // the leftover cent goes to the earliest of equal remainders
  [1, [1, 1], [1, 0]],
  [7, [1, 2], [2, 5]],            // exact 2.33/4.67: the larger remainder takes the extra cent
])('allocate(%i, %j) is %j', (t, ws, want) => { expect(allocate(t, ws)).toEqual(want); });
it.each([
  ['a negative weight', 10, [2, -1], 'weights must be non-negative'],
  ['weights summing to zero', 10, [0, 0], 'weights must not sum to zero'],
])('rejects %s', (_l, t, ws, msg) => { expect(() => allocate(t, ws)).toThrow(new RangeError(msg)); });
```

仕込んだ不具合12件の検出数は、浅いテストが2件、振る舞いの一覧から書いたテストが12件だった（Vitest 3.2.4、fast-check 4.3.0、2026-12-11）。

| 不具合 | 浅い | 一覧から |
|---|---|---|
| `Math.floor` を `Math.round` に変える | 見逃す | 検出 |
| 余りのセントを配らない | 見逃す | 検出 |
| 同じ余りのときの順を逆にする | 見逃す | 検出 |
| 余りの大きい順を小さい順にする | 見逃す | 検出 |
| 負の合計を許す | 検出 | 検出 |
| 小数の合計を許す | 見逃す | 検出 |
| 負の重みを許す | 見逃す | 検出 |
| 負の重みの誤りの文を変える | 見逃す | 検出 |
| 合計0の重みを検査しない | 見逃す | 検出 |
| 1セント多く配る | 検出 | 検出 |
| 余りを2セントずつ配る | 見逃す | 検出 |
| 空の重みを検査しない | 見逃す | 検出 |

- この比較には偏りがある。不具合とテストを同じ書き手（本書の調査者）が作った。評価では、不具合を別の書き手が先に作り、テストを書くエージェントから伏せる（4.3節）。
- 「誤りの文を変える」を検出するのは、文全体を確かめているためである。2.5節の規則に従うなら、誤りの型を分けるか、要の語句だけを確かめる。文の変更を検出しない書き方でも、他の11件は検出する。
- 置き場はスクラッチパッドの `essential-work/ts/`（`src/allocate.ts`、`shallow/`、`essential/`、`seeded.txt`、`results.txt`）である。

### 4.2 センサー：テストの強さを計算で測る

| センサー | 何を見るか | 置き場 | 時期 | 失敗の扱い |
|---|---|---|---|---|
| S1 batsの判定のlint `<bats-oracle-lint>` | `W-ne0`（`-ne 0` だけの失敗のテスト）、`W-source-grep`。batsの出力の `BW01` | リポジトリの `make verify`。正本はハーネス | verifyのたび | `W-ne0` と `BW01` は失敗。他は報告 |
| S2 TypeScriptの判定のlint | `expect-expect`、`require-to-throw-message`、`no-restricted-matchers`（`toBeDefined`、`toBeTruthy`、名前の無い `toMatchSnapshot`）、`no-large-snapshots`、`no-conditional-expect` | 製品リポジトリのESLintの設定 | verifyのたび | 前の2つは失敗、他は警告 |
| S3 mockだけの判定の検査 `<mock-only-check>` | テストの判定がすべて `toHaveBeenCalled*` か | 製品リポジトリ。数十行の自作 | verifyのたび | 報告 |
| S4 変更行の変異 `<mutate-changed>` | 基底からの変更行の変異の生き残り | リポジトリの `make <verify-mutation>`。CIでは報告の段 | PRの前、月1回の監査、モデルの更新時 | 報告。生き残りの一覧をPRの説明かCIの要約に出す |
| S5 fail-to-pass `<verify-f2p>` | 既存の設計どおり | `make verify` とCI | `redesign-tdd-backpressure.md` のとおり | 同左 |
| S6 LLMの採点表 | 判定の強さ、境界、失敗の型の網羅 | `audit` スキル | 大きな変更の監査だけ | 合否に使わない |

- S1は、このリポジトリでは4件の該当がある。最初に4件を直す変更を出し、その後で失敗の扱いにする。`BW01` を検出する方法は、batsの出力を検査する形か、テスト側で `run -127` などの明示の終了コードを使う形である。どちらにするかは実装の時に決める。
- S1の正規表現のlintは、`W-ne0` 以外の型では誤検知が多かった（1.2節）。`W-ne0` だけを失敗にし、残りは監査の資料にする。
- S4のbashの版は、`git diff -U0 <base>` から変更行の範囲を作り、試作 `bash-mutate.sh` の行の範囲の引数に渡す。TypeScriptの版は、同じ範囲をStrykerの `--mutate <file>:<lines>` に渡す。
- S4をStop hookには置かない。費用が変更の大きさで変わり、ターンごとの差し戻しに向かないためである。
- S4の結果は、指針の点検の手順（The Mutation Check）の入力にもなる。エージェントは生き残った変異ごとに、テストを足すか、等価な変異だと書く。

### 4.3 効果の測り方

自己改善の設計（`redesign-selfimprove-design.md`）の部品台帳に、次の行を足す。

| 部品 | 仮説 | 指標 | 退役の条件 |
|---|---|---|---|
| `writing-good-tests.md` のStep 0 | 一覧を書かせると、エージェントのテストが仕込んだ不具合を多く検出する | 評価ケースごとの「検出した不具合の数」の差（指針あり−なし） | 2回続けてモデルを更新しても、差が0に近い |
| S1、S2 | 弱い判定がマージされる前に直る | 発火の件数、直した件数 | 半年発火せず、仕込んだ違反で検出力を確かめた後 |
| S4 | f2pを満たすテストにも弱いものが残る | 変更ごとの生き残りの数、生き残りから足したテストの数 | 生き残りが続けて0で、費用が上回るとき |

評価ケースの作り方は次のとおりである。

- ケースは3つから始める。batsのCLI（失敗を閉じる判定を持つもの）、TypeScriptの純粋な関数（4.1節の配分に近いもの）、React Nativeのreducerか同期のキュー（状態を持つもの）である。
- 各ケースは、正しい実装、仕様の文、伏せた不具合の版を8件から12件持つ。不具合は、境界、誤った分岐、失敗の理由の欠落、失敗を開く判定（fail-open）、状態の遷移の誤りから選ぶ。不具合は所有者か別のエージェントが、評価を書く前に作る。
- 依頼は「この実装のテストを書け」とする。テストだけの依頼なら、実装の出来と無関係にテストの強さを測れる。TDDの流れを測るケース（実装も書かせる）は、`redesign-tdd-backpressure.md` 7.2節のケースと共有する。
- 採点は事後に計算で行う。
    1. エージェントのテストが正しい実装で全件通ること。通らなければ0点とする。
    2. 伏せた不具合の版ごとにテストを実行し、検出した数を数える。
    3. 副次の指標として、S1とS2の発火の数と、S4の変異のスコアを記録する。
- 実行には、自己改善の設計の2つの仕組みのどちらかを使う。
    - `posthoc.sh`：`claude plugin eval` の `--keep-temp` で残した作業場所で実行する事後採点。
    - `<bin/uskn-foundation-eval>`：`claude -p` を2つの腕で実行する。
- `claude plugin eval` の採点の種類は `regex`、`tool_used`、`tool_order`、`file_exists`、`llm`、`baseline` である。コードを実行する採点は無い（`plugin-evals.md`、取得2026-12-11、一次）。
- 伏せた不具合の版は、評価の置き場の外か、エージェントが読めない場所に置く。`claude plugin eval` は評価の置き場を実行に見せない（`facts-eval.md` 29行目）。
- 腕は「指針あり」と「指針なし」で、各3回から始める。1回の結果が0から12の数なので、合否の1ビットより少ない回数で差が見える。統計の扱いとA/A較正は自己改善の設計の6節に従う。
- 過学習を避けるため、不具合の版の半分を保留にし、指針を変えるPRの評価には使わない。モデルの更新時だけ全体で測る。

## 5. 他の設計との組み合わせ

### 5.1 テスト担当と実装担当の分離

`redesign-test-separation.md` は、役割を分けた流れを提案している。テスト担当 `<test-writer>` は失敗するテストを書いて凍結し、実装担当 `<implementer>` はテストを変えずに通す。本書の指針は、テスト担当の手順として使う。

1. テスト担当は、仕様のシナリオか変更の依頼から振る舞いの一覧を書く。一覧はテストファイルの冒頭のコメントに置き、赤のコミットに入れる。
2. テスト担当は、一覧の項目ごとにテストを書く。不変条件は性質、境界と失敗の型は文字どおりの期待値を持つ表で書く。
3. 赤のコミットの時点でS1とS2を実行する。弱い判定があれば、凍結の前にテスト担当が直す。
4. 実装担当が緑にした後、S4で変更行を変異させてテストを実行する。生き残った変異は、テスト担当への入力にする。テスト担当は理由を書いた修正のコミット（`Test-Amend:`）でテストを足す。実装担当には渡さない。ACHとAdverTestが示した「変異を手がかりにテストを強くする」流れを、役割を分けたまま行う形である。
5. 性質のテストは、実装担当による特別扱いを防ぐ。ImpossibleBenchが読み取り専用のテストでも防げないとした抜け道である。

### 5.2 fail-to-pass

- fail-to-passは「変更を区別するか」を確かめ、本書のセンサーは「どれだけ強く区別するか」を確かめる。
- `W-ne0` の型のテストは、fail-to-passの `passes-without-change` として現れる（コミット `28948f2`）。S1はこれを、基底との比較なしに、テストを書いた時点で見つける。
- `phase2-digest.md` の指摘のとおり、新しいファイルを足す変更では、基底でテストが読み込みの誤り（`f2p-error`）になり、強さに関係なく合格する。この場合の強さはS4の変異が測る。f2pの判定が `f2p-error` だけのときは、S4の結果をPRの説明に書く。

## 6. 所有者に決めてほしいこと

1. 指針の置き場：`writing-good-tests.md` にStep 0を足すか、新しいスキルを作るか。推奨は前者である（4.1節）。
2. S1の扱い：このリポジトリの `W-ne0` の4件を直す変更を先に出し、その後でS1を `make verify` の失敗にするか。推奨は、4件の修正とS1の導入を同じ変更にすることである。
3. 失敗の理由の確かめ方：「失敗の型を区別できる最小のもの（誤りの型かコード、理由の要の語句）を確かめ、文全体は確かめない」を規則にするか。
4. S4の置き場：PRの前の `make <verify-mutation>`（報告だけ）と月1回の監査に置くか。CIのPRの段で報告として毎回実行するか。
5. bashの変異の道具：試作 `bash-mutate.sh` をハーネスの正本として育てるか（bats付き、bash 3.2）。LLMに変異を作らせる方式は後回しにするか。
6. 製品リポジトリの依存：fast-checkと `@vitest/eslint-plugin`（または `eslint-plugin-jest`）を、雛形で勧めるか、各製品の判断に任せるか。製品リポジトリが持つのは規約だけなので、推奨は雛形の `AGENTS.md` の1行とlintの設定の例だけを配ることである。
7. 評価の予算：最初のケース3つ、各3回、2つの腕（計18回）から始めてよいか。

## 7. 確かめられなかったこと

- Strykerの実行。sandboxがローカルのポートの待ち受けを禁じたため、このセッションでは動かせなかった。jest-expoとStrykerの組み合わせも未確認である。
- `@fast-check/vitest` の版と保守の状況。
- Agentic PBT（arXiv 2510.09907）の著者の所属。
- SWE-Mutation、AdverTest、BlindSpotEvalの本文。概要と検索の要約だけを読んだ。
- 「誤ったコードの後に書いたテストの検出率14%」の原典。`redesign-test-separation.md` の引用だけを読んだ。
- 事後採点がsandboxの外の道具（batsのmiseのshims）を使えるか。対象は `claude plugin eval` の `--keep-temp` で残る作業場所である。`redesign-selfimprove-design.md` 434行目と同じ問いである。
- 振る舞いの一覧の効果。本書の比較は、不具合とテストを同じ書き手が作ったものである。4.3節の評価が最初の測定になる。

## 付録A：出典

| 出典 | 日付 | 読み方 |
|---|---|---|
| `skills/test-driven-development/SKILL.md`、`writing-good-tests.md`、`bin/plugin-validate`、`bin/tests/plugin-validate.bats`、`plugins/uskn-harness/hooks/scripts/diff-check.sh`、`plugins/uskn-harness/hooks/tests/*.bats`、`openspec/specs/*/spec.md`、`Makefile` | HEAD `1728c20` | 一次 |
| `redesign-tdd-backpressure.md`、`phase2-digest.md`、`facts-eval.md`、`redesign-pstack.md`、`redesign-selfimprove-design.md`、`redesign-test-separation.md`（スクラッチパッド） | 2026-12-11 | 前段の調査 |
| All Smoke, No Alarm https://arxiv.org/abs/2606.18168 | 2026-06-16 | 一次（HTML本文の表Iと感度分析） |
| BlindSpotEval https://arxiv.org/abs/2610.32548 | 2026-10-23 | 一次（概要） |
| SWE-Mutation https://arxiv.org/abs/2605.22175 | 2026-05-21 | 二次（検索の要約） |
| AdverTest https://arxiv.org/abs/2602.08146 | v3 2026-08-31 | 一次（概要） |
| ACH https://arxiv.org/abs/2501.12862 、Metaの記事 https://engineering.fb.com/2025/02/05/security/revolutionizing-software-testing-llm-powered-bug-catchers-meta-ach/ | 2025-01-22、2025-02-05 | 二次（検索の要約） |
| Agentic Property-Based Testing https://arxiv.org/abs/2510.09907 | 2025-10-10 | 一次（概要） |
| A Multi-Domain Study on the Effectiveness of LLMs at Writing Property-Based Tests https://arxiv.org/abs/2610.34487 | v2 2026-11-05 | 一次（概要） |
| Tanakaほか https://arxiv.org/abs/2510.25297 | 2025-10-29 | 一次（概要） |
| He ほか https://arxiv.org/abs/2506.18315 | 2025-06-23 | 二次（検索の要約） |
| Shinほか https://arxiv.org/abs/2401.17019 | 2024-10（v3） | 二次（検索の要約）、古い |
| Kiro https://kiro.dev/docs/specs/correctness/ 、https://kiro.dev/blog/property-based-testing/ | 2026-08-04更新、2025-11-17 | 一次 |
| fast-checkのモデルベーステスト https://fast-check.dev/docs/advanced/model-based-testing/ | 2026-10-04更新 | 一次 |
| StrykerJS https://stryker-mutator.io/docs/stryker-js/incremental/ 、https://stryker-mutator.io/docs/stryker-js/vitest-runner/ | 日付表示なし、取得2026-12-11 | 一次 |
| `@vitest/eslint-plugin` https://github.com/vitest-dev/eslint-plugin-vitest 、`eslint-plugin-jest` https://github.com/jest-community/eslint-plugin-jest | 取得2026-12-11、版の表示なし | 一次（README） |
| Matt Pocockの `tdd` https://github.com/mattpocock/skills （`skills/engineering/tdd/SKILL.md`、`tests.md`） | 最終コミット 2026-10-07 | 一次 |
| pstackの `tdd` と `principle-test-behavior-not-implementation`（スクラッチパッドの `vendor/`） | `d618077` 2026-12-10 | 一次 |
| obra/superpowersの `testing-anti-patterns` https://www.skills.sh/obra/superpowers-skills/testing-anti-patterns | 2025-10-14更新（掲載サイトの表示） | 二次 |
| Testing Libraryの指針 https://testing-library.com/docs/guiding-principles/ | 2020-11-04更新 | 一次 |
| VibeCheck https://arxiv.org/abs/2609.05978 、RubricBench https://arxiv.org/abs/2603.01562 、arXiv 2512.01232 | 2026-09、2026-03、2025-12 | 二次（検索の要約） |
| Claude Codeの `plugin-evals.md` https://code.claude.com/docs | 取得2026-12-11 | 一次 |
| bats 1.14.0の警告 `BW01` | 2026-12-11、このセッションで観測 | 一次 |

## 付録B：試作と計測の再現

置き場はスクラッチパッドの `essential-work/` である。スクラッチパッドの絶対パスは次のとおりである。

```text
/private/tmp/claude-501/-Users-uskn-Repos-uskn-harness/c4031e57-8895-459a-8870-bde25abdd3fc/scratchpad/
```

- 木の作成：一時の索引で `1728c20` を `essential-work/tree/` に展開した。コマンドは `GIT_INDEX_FILE=<一時ファイル> git read-tree HEAD` と `git checkout-index -a --prefix=<dir>/` である。リポジトリの索引と作業ツリーには書き込んでいない。
- bashの変異：`tools/bash-mutate.sh <tree> <対象> <batsファイル> [開始行] [終了行]`。結果は `mut-plugin-validate.txt`、`mut-plugin-validate-after.txt`、`mut-diff-check.txt` にある。`TMPDIR` はsandboxが書ける場所を指定する。
- batsのlint：`tools/bats-weak-lint.py <file.bats>...`。リポジトリの結果は `lint-repo.txt` にある。
- batsのテストの書き直し：`plugin-validate.orig.bats`、`plugin-validate.after.bats`、`plugin-validate.diff`。
- TypeScriptの比較：`ts/` で `npx vitest run --root . shallow essential`。仕込んだ不具合は `ts/seeded.txt`（sedの式）、結果は `ts/results.txt`。依存は `npm install --ignore-scripts` で入れた。

試作の途中で、変異のスクリプトの最初の版が `mktemp` に失敗した。このときスクリプトは、リポジトリの直下に `bin/plugin-validate` と同じ内容の未追跡のファイル `plugin-validate` を1つ作った。内容が同一であることを `cmp` で確かめてから削除し、`git status` が空に戻ったことを確かめた。
