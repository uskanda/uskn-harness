# grillingの面談を任意にする設計：判定の基準と勧め方（2026-12-11）

対象はブランチ `explore/harness-redesign`（HEADは `1728c20`）である。リポジトリは読むだけで、変更していない。
前提は `current-assessment.md`、`trend-research.md`、所有者と合意した方向（2026-12-10と2026-12-11）である。
各節で事実と見解を分ける。事実には出典を付ける。見解は「見解」と書く。
この文書の「所有者」は、ハーネスの文書と記録が「ユーザー」と呼ぶ人と同じである。

この文書の新しい語は次の4つである。実装するときは、先に `openspec/glossary.yml` へ足す。

- 計画の判定：計画の入口が、変更ごとに面談の深さを決める手順。
- ユーザーに残る決定：エージェントがコード、文書、過去の決定から決められず、ユーザーだけが決められる選択。
- 短い確認：ユーザーに残る決定だけを、推奨回答つきで最大3問、1ラウンドで尋ねる確認。
- 面談：grillingスキルによるラウンド形式の聞き取り。現在の `/spec` が毎回行うもの。

## 0. 結論

- 推奨は、計画の入口 `/spec` の最初に計画の判定を置く案である。判定の結果は「確認なし」「短い確認」「面談を勧める」の3つで、面談は勧めるだけにする。
- 面談は `/spec --grill` で始まる。所有者が明示したときと、判定が勧めて所有者が `/ok` で応じたときだけ動く。
- 判定の軸は変更の大きさではない。主な軸はユーザーに残る決定の数である。新しい能力が公開の境界か戻せない影響を持つときも、見落としの費用が大きいので面談を勧める。
- 履歴では、面談30回で番号付きの質問が288問あった。推奨と違う回答と所有者の追加は、明示されたものが20件（約7%）だった。
- 変更したファイル数は、面談で結果が変わるかを予測しなかった。6ファイル以上の面談は23回中10回、6ファイル未満は7回中3回で、どちらも43%である。
- 所有者が結果を変えた20件は、使い方の好み、運用の方針、所有者だけが知る事情、作る価値の判断に集中した。コードから決まる技術の選択で変わった例は1件だけである。
- 面談を省略した7件の理由は、どれも「ユーザーに残る決定が無い」か「短いやり取りで決め終えた」だった。この理由は、判定の「確認なし」と「短い確認」の基準と同じである。
- `no-grilling`、`grilling-guard`、schema `uskn` の成果物 `grilling` は廃止する。面談をした変更だけが `grilling.md` を持つ。
- 成果物 `grilling` をschemaに残すと、面談しない変更の `openspec status` が未完了を返す。`archive-push` はその警告で止まるため、成果物ごと外す。
- ユーザー層の `CLAUDE.md` の計画の行は、255バイトの1行に置き換える。UserPromptSubmit hookと、各リポジトリの `AGENTS.md` への規則は置かない。
- センサーは判定の記録と、その後の手戻り、実装中の問い、見込みとの差、面談での逸脱を照らし合わせる。改善のループは別の担当が設計する。

## 1. 前提と読んだもの

### 1.1 合意済みの方向との関係

- 面談の仕組みは、ユーザー層のプラグインに置く便利機能として扱う。面談には所有者がその場にいる必要があり、無人の実行では成り立たないためである。
- 判定の記録は、変更の記録（1ファイルの記録、または大きな変更のOpenSpec）に書く。記録はリポジトリの規約に属するので、外側のループの実行からも読める。
- 記録の形式と置き場は、仕様の流れを担当する別の設計に従う。この文書は、記録に入れる項目だけを決める。
- ブランチ保護には依存しない。センサーは統合後のgit履歴だけを使う。

合意した方向との矛盾は見つからなかった。ただし「OpenSpecは大きな変更だけ」と「面談は大きな変更だけ」は、別の軸として扱う必要がある。理由は2.6節に書く。

### 1.2 読んだもの

- 計画のスキル：`skills/spec/SKILL.md`（60行）と `skills/no-grilling/SKILL.md`（75行）。
- 承認とarchiveのスキル：`skills/ok/SKILL.md`（53行）と `skills/archive-push/SKILL.md`。
- hook：`plugins/uskn-harness/hooks/scripts/grilling-guard.sh`（46行）とそのbats（7件）。
- 設定とschema：`schemas/uskn/schema.yaml`、`templates/user/CLAUDE.md`、`deps.json`。
- 外部のgrillingスキル：`~/.claude/skills/grilling/SKILL.md`（mattpocock/skills、`deps.json` でピン）。ラウンドごとに番号付きの質問と推奨回答を出し、frontierが空になるまで続ける。
- 変更の記録：46個の変更の `grilling.md` と `proposal.md`。`openspec/changes/archive/` の45個と `retire-uskn-loop` である。
- 面談の記録：`docs/proposal-2026-09.md` の§10〜§14と、issue #19のコメント（`gh issue view 19 --comments`）。
- コミット：`git log --numstat` の非マージ203コミット。
- 中断した前回の実行の作業ファイル（`grilling-optin-work/`）。コミットと変更の対応表 `table.py` の `M` は、各コミットが触った変更のディレクトリと照合して確かめた。面談の数え方は、`grilling.md` を全件読み直して付け直した（`grilling-optin-work/analysis.py`）。

## 2. リポジトリの履歴から分かること

### 2.1 数え方

- 面談：`grilling.md` に番号付きの質問がある変更。2つの変更が1回の面談を共有した例は1回と数える（`add-spec-pr` と `add-loop-run`）。2026-09-05の9変更は、ハーネス全体の面談（`docs/proposal-2026-09.md` §10〜§14、6ラウンド、Q1〜Q47）の抜粋なので、あわせて1回と数える。面談は計30回になる。
- 質問：記録が出典として挙げた質問番号の異なり数。後回しの節にある番号も数える。
- 逸脱：番号付きの質問のうち、記録が「推奨と違う」「推奨案から変更」「ユーザーが上書き」「ユーザーが追加」「ユーザーの質問を受けて選択肢を作り直した」などと明記したもの。
- 追加：番号の外で、ユーザーの指示や前提として記録された決定。変更そのものの発端になった依頼は数えない。
- 実装中：出典に「実装中」とある決定。
- 番号外：出典に「会話中」「最終確認」「ユーザーの指示」「監査の提案」「実装中」があり、番号付きの質問を挙げない行の数。正規表現で数えた。
- 種類：proposalのWhyとCapabilitiesから評価者が分類した。新機能、廃止・転換、改修、修正・保守の4つである。
- 大きさ：変更の実装コミット（`openspec/` を除く）のファイル数と追加・削除行数。

### 2.2 変更ごとの表

「全体」は2026-09-05のハーネス全体の面談を指す。「共有」は `add-spec-pr` と `add-loop-run` が共有した面談を指す。どちらも数値は面談1回分を示す。

| 日付 | 変更 | 種類 | 面談 | 質問（ラウンド） | 決定の行 | 番号外 | 逸脱＋追加 | 実装中 | ファイル | 行（+/-） |
|---|---|---|---|---|---|---|---|---|---|---|
| 09-05 | ci | 新機能 | 実施 | 5（1） | 6 | 0 | 0 | 0 | 7 | +119/-9 |
| 09-05 | cross-repo-guard | 新機能 | 全体 | 47（6） | 3 | 0 | 1＋1 | 0 | 10 | +173/-2 |
| 09-05 | docs-match-reality | 修正・保守 | 実施 | 5（1） | 7 | 2 | 0 | 0 | 4 | +13/-12 |
| 09-05 | harness-installer | 新機能 | 全体 | 47（6） | 11 | 0 | 1＋1 | 0 | 19 | +677/-2354 |
| 09-05 | ja-writing-baseline | 改修 | 実施 | 8（1） | 8 | 0 | 0 | 0 | 14 | +299/-167 |
| 09-05 | methodology-forks | 新機能 | 全体 | 47（6） | 5 | 0 | 1＋1 | 0 | 14 | +1851/-0 |
| 09-05 | migrate-git-skills | 新機能 | 全体 | 47（6） | 10 | 0 | 1＋1 | 0 | 24 | +1029/-11 |
| 09-05 | onboard-harness | 新機能 | 実施 | 10（2） | 10 | 0 | 0 | 0 | 9 | +296/-10 |
| 09-05 | session-journal | 新機能 | 全体 | 47（6） | 9 | 0 | 1＋1 | 0 | 22 | +585/-0 |
| 09-05 | spec-workflow | 新機能 | 全体 | 47（6） | 5 | 0 | 1＋1 | 0 | 18 | +539/-10 |
| 09-05 | sync-pull | 修正・保守 | 実施 | 5（1） | 6 | 1 | 0 | 0 | 4 | +113/-6 |
| 09-05 | ui-guidelines | 新機能 | 全体 | 47（6） | 5 | 0 | 1＋1 | 0 | 3 | +207/-0 |
| 09-05 | verify-gate | 新機能 | 全体 | 47（6） | 3 | 0 | 1＋1 | 0 | 10 | +270/-4 |
| 09-05 | writing-guidelines | 新機能 | 全体 | 47（6） | 6 | 0 | 1＋1 | 0 | 9 | +299/-2 |
| 09-06 | terminology-guard | 新機能 | 実施 | 5（1） | 9 | 4 | 0 | 0 | 12 | +618/-10 |
| 09-14 | add-archive-push-skill | 新機能 | 実施 | 13（2） | 16 | 1 | 1＋0 | 1 | 5 | +121/-2 |
| 09-14 | add-no-grilling-skill | 新機能 | 実施 | 8（2） | 12 | 4 | 0 | 0 | 6 | +81/-4 |
| 09-14 | add-ok-skill | 新機能 | 実施 | 12（2） | 12 | 1 | 1（推定）＋0 | 0 | 4 | +70/-1 |
| 09-14 | journal-local-only | 廃止・転換 | 実施 | 7（2） | 8 | 1 | 0 | 0 | 10 | +23/-32 |
| 09-14 | push-protected-in-repo-context | 改修 | 省略 | - | 1 | - | - | - | 7 | +83/-12 |
| 09-25 | fork-skills-model-effort | 改修 | 実施 | 6（1） | 14 | 7 | 1＋1 | 0 | 4 | +158/-22 |
| 09-26 | agents-md-only | 改修 | 実施 | 12（3） | 12 | 0 | 0 | 0 | 10 | +317/-42 |
| 09-26 | deps-real-pinning | 修正・保守 | 実施 | 5（1） | 6 | 0 | 1＋0 | 0 | 10 | +636/-69 |
| 09-26 | fix-hook-bugs | 修正・保守 | 省略 | - | 1 | - | - | - | 31 | +967/-151 |
| 09-26 | hook-native-features | 改修 | 実施 | 5（1） | 6 | 0 | 0 | 0 | 34 | +788/-71 |
| 09-26 | opus55-prompt-diet | 修正・保守 | 実施 | 5（1） | 5 | 0 | 0 | 0 | 30 | +263/-465 |
| 09-26 | retire-obsolete-skills | 廃止・転換 | 実施 | 5（1） | 7 | 2 | 0＋1 | 0 | 23 | +318/-498 |
| 09-26 | retire-session-journal | 廃止・転換 | 実施 | 5（1） | 7 | 2 | 0 | 0 | 32 | +246/-527 |
| 09-30 | ja-writing-plain-statements | 改修 | 実施 | 11（2） | 13 | 3 | 1＋0 | 0 | 11 | +216/-25 |
| 10-01 | add-spec-pr | 新機能 | 共有 | 25（3） | 10 | 2 | 2＋0 | 1 | 4 | +179/-3 |
| 10-11 | add-loop-run | 新機能 | 共有 | 25（3） | 21 | 1 | 2＋0 | 1 | 26 | +1645/-10 |
| 10-11 | migrate-ai-config-to-harness | 新機能 | 実施 | 17（4） | 17 | 0 | 1＋0 | 0 | 29 | +2852/-37 |
| 10-19 | relative-harness-links | 修正・保守 | 省略 | - | 1 | - | - | - | 7 | +207/-14 |
| 10-26 | add-dir-records-allow | 改修 | 実施 | 2（1） | 7 | 5 | 0 | 0 | 19 | +145/-73 |
| 10-26 | adopt-bash-sandbox | 新機能 | 実施 | 7（3） | 13 | 6 | 2＋0 | 1 | 12 | +242/-39 |
| 10-26 | loop-vs-workflow | 廃止・転換 | 実施 | 1（1） | 4 | 3 | 0 | 0 | 2 | +2/-1 |
| 10-26 | narrow-sandbox-scope | 改修 | 実施 | 8（2） | 11 | 2 | 1＋0 | 0 | 14 | +385/-33 |
| 10-26 | verify-before-commit | 修正・保守 | 実施 | 2（2） | 6 | 4 | 0 | 0 | 3 | +30/-1 |
| 11-03 | archive-on-integrate | 新機能 | 実施 | 6（1） | 7 | 0 | 0（全問を照合） | 0 | 18 | +578/-21 |
| 11-03 | doctor-probe-nested-userns | 修正・保守 | 省略 | - | 1 | - | - | - | 5 | +114/-9 |
| 11-03 | sandbox-rules-revisit | 改修 | 実施 | 7（2） | 9 | 2 | 0 | 0 | 20 | +552/-77 |
| 11-23 | frontend-design-first | 改修 | 省略 | - | 4 | - | - | - | 4 | +58/-6 |
| 11-26 | adapt-for-trellis-host | 新機能 | 実施 | 30（6） | 31 | 0 | 1＋0 | 0 | 49 | +2398/-212 |
| 12-08 | ignore-plugin-bin-warning | 修正・保守 | 省略 | - | 1 | - | - | - | 6 | +217/-2 |
| 12-08 | tighten-confined-hook-writes | 修正・保守 | 省略 | - | 1 | - | - | - | 11 | +215/-44 |
| 進行中 | retire-uskn-loop | 廃止・転換 | 実施 | 4（1） | 7 | 3 | 3＋1 | 0 | 45 | +673/-1802 |

`archive-on-integrate` だけは、issue #19のコメントに推奨回答が残っている。Q1〜Q6の回答はすべて推奨と一致した（Q1「推奨どおりで」、Q2〜Q6は推奨と同じA、A、B、A、A）。

### 2.3 集計

事実は次のとおり（`grilling-optin-work/analysis.py`）。

- 面談30回、番号付きの質問288問、決定の行374。
- 明示された逸脱は16件である。うち1件は推定（`add-ok-skill` の別名 `go`）。番号の外での所有者の追加は4件。合計20件で、質問の約7%に当たる。
- 逸脱か追加が1件以上あった面談は30回中13回である。
- 実装中に決めた行は3回の面談にあった（`add-archive-push-skill`、共有の面談、`adopt-bash-sandbox`）。

種類で分けると次のとおり。

| 種類 | 面談 | 逸脱か追加あり | 割合 |
|---|---|---|---|
| 新機能 | 12 | 7 | 58% |
| 廃止・転換 | 5 | 2 | 40% |
| 改修 | 8 | 3 | 38% |
| 修正・保守 | 5 | 1 | 20% |

質問の数で分けると次のとおり。

| 質問の数 | 面談 | 逸脱か追加あり | 割合 |
|---|---|---|---|
| 10問以上 | 9 | 7 | 78% |
| 5〜9問 | 17 | 5 | 29% |
| 4問以下 | 4 | 1 | 25% |

変更したファイルの数で分けると次のとおり。

| ファイル数 | 面談 | 逸脱か追加あり | 割合 |
|---|---|---|---|
| 6以上 | 23 | 10 | 43% |
| 6未満 | 7 | 3 | 43% |

- 6ファイル未満で結果が変わったのは `add-archive-push-skill`（5ファイル）、`add-ok-skill`（4）、`fork-skills-model-effort`（4）である。
- 6ファイル以上で結果が変わらなかった例には `hook-native-features`（34）、`retire-session-journal`（32）、`opus55-prompt-diet`（30）がある。

### 2.4 所有者が結果を変えた20件の中身

| # | 変更と問い | 記録の文言（抜粋） | 分類 |
|---|---|---|---|
| 1 | 全体 Q38 | 推奨は分割だったがユーザー判断で一本化 | 作業の進め方 |
| 2 | 全体 §11 | 追加制約：作業ディレクトリ外のプロジェクトを直接編集しない（ユーザー指示） | 方針 |
| 3 | add-archive-push-skill Q3 | 第1ラウンド Q3（ユーザーが上書き） | 方針（完了の基準） |
| 4 | add-ok-skill 別名 `go` | 第2ラウンドへの回答（第1ラウンド Q1と第2ラウンド Q1は不要になった） | 使い方の好み（推定） |
| 5 | fork-skills-model-effort Q2 | 引数が無いときの扱いはユーザーが追加 | 使い方の好み |
| 6 | fork-skills-model-effort | モデルは別名だけ（会話中に確認、ユーザーの指示） | 方針 |
| 7 | deps-real-pinning Q26 | ユーザーの指示で推奨案から変更（Claude Codeの版を厳密に管理しない） | 方針（危険の許容） |
| 8 | ja-writing-plain-statements Q2 | ユーザーの指示で推奨案から変更（抽象的な動詞も検出） | 所有者の基準 |
| 9 | add-spec-pr 第2ラウンド Q3 | ユーザーがBに上書き（エージェントも起動できる） | 使い方の好み |
| 10 | 共有の面談 第2ラウンド Q4 | ユーザーがGitLabの考慮を追加 | 所有者だけが知る事情 |
| 11 | migrate-ai-config-to-harness Q12とQ17 | effortは頻繁に変えるので、端末の現在の設定を永続化しない | 使い方の習慣 |
| 12 | adopt-bash-sandbox Q2 | ユーザーの質問を受けて選択肢を作り直した（外部への接続） | 方針（危険の許容） |
| 13 | adopt-bash-sandbox Q7 | ユーザーの質問を受けてQ4から分けた | 作業の進め方 |
| 14 | narrow-sandbox-scope Q1 | 第1ラウンド Q1へのユーザーの追加の指示（一覧をデータで持ち、足すスキルを用意） | 運用の好み |
| 15 | adapt-for-trellis-host Q1 | 自律の実行と手動の実行を分けて考える（ユーザーの追加） | 構成の考え |
| 16 | retire-obsolete-skills | エイリアスは残す（ユーザーの指示） | 使い方の習慣 |
| 17 | retire-uskn-loop Q1 | 推奨と違う「1つにまとめる」 | 作業の進め方 |
| 18 | retire-uskn-loop Q2 | 推奨と違う「廃止する」（`spec-pr`） | 価値の判断 |
| 19 | retire-uskn-loop Q4 | 推奨と違う「ADRに書くだけ」 | 費用と価値の判断 |
| 20 | retire-uskn-loop | 他の端末でも開発する（ユーザーが前提として示した） | 所有者だけが知る事情 |

分類の内訳は、使い方と作業の進め方が9件、方針と危険の許容が5件、所有者だけが知る事情が2件、価値と費用の判断が2件、所有者の基準が1件、構成の考えが1件である。分類は評価者の判断である。

見解：20件のうち、コードを読めば決まる技術の選択は#15の1件だけで、それも所有者の運用の構想に由来する。面談が結果を変えた場面は、公式のbest practicesが「Claudeがコードから読めない」と書く情報（好み、運用、環境の事情）と一致する（3.1節）。

### 2.5 省略した7件の理由とその後

| 変更 | 省略の理由（記録の文言の要約） | その後 |
|---|---|---|
| push-protected-in-repo-context | 方式をユーザーが選び済み | 手戻りの記録は無い |
| fix-hook-bugs | 既存の要件の範囲の不具合修正 | 残課題1件を `hook-native-features` が計画どおり閉じた |
| relative-harness-links | 原因と対策を会話で示し `/ok` で承認 | archiveの後に、テストの期待値を直すコミット `906bb73` が同日にあった |
| doctor-probe-nested-userns | 原因と直し方を実機で確認済み | 手戻りの記録は無い |
| frontend-design-first | 残る2つの論点を推奨案と `/ok` で決めた | 手戻りの記録は無い |
| ignore-plugin-bin-warning | 決まっている | 3日しか経っていない |
| tighten-confined-hook-writes | 別の変更のgrillingで決めた | 3日しか経っていない |

- 事実：7件とも、理由は「ユーザーに残る決定が無い」か「短いやり取りで決め終えた」である。
- 事実：`frontend-design-first` と `relative-harness-links` は省略の記録だが、推奨案を示して `/ok` で承認を得ている。これは短い確認と同じ形である。
- 事実：2026-11-01以降の8変更では、省略が4件、面談が4件である。所有者の運用は、すでに任意の面談へ移りつつある。
- 事実：仕様の流れを通らずにスクリプトやテストを変えたコミットもある。例は `158426b`（macOSのbash 3.2対応、12ファイル、+301/-211）と `9a29c64`（syncのnode解決）である。

### 2.6 面談の後に起きた手戻り

| 面談した変更 | その後 | 間隔 | 手戻りの原因（評価者の分類） |
|---|---|---|---|
| session-journal（全体の面談） | `journal-local-only` でpushをやめ、`retire-session-journal` で廃止 | 9日、21日 | 所有者の考えの変化 |
| add-spec-pr、add-loop-run（共有の面談、25問） | `retire-uskn-loop` で廃止。段階1のまま使われなかった | 6〜7週 | 状況の変化（外側のループの製品） |
| adopt-bash-sandbox（7問、逸脱2） | 同じ日に `narrow-sandbox-scope`、8日後に `sandbox-rules-revisit` | 0日、8日 | 実機で分かった事実 |
| adapt-for-trellis-host（30問） | `tighten-confined-hook-writes`。合意した方向では、閉じた環境の仕組みが廃止の候補 | 12日 | 実機で分かった事実と方針の変化 |

間隔は、もとの変更のarchiveから後の変更のarchiveか計画のコミットまでの日数である。

見解は次のとおり。

- 面談は「どう作るか」の決定を整える。「作る価値があるか」は問わなかった。新機能の面談12回のうち4回は、7週以内に廃止か大きな改修に至った。
- 実機で分かる事実による手戻りは、面談では防げない。sandboxの例は、試作か実機での確認が先に要る種類の不確かさだった。
- したがって手戻りをセンサーに使うときは、原因を「決定の見落とし」「事実の発見」「状況の変化」に分ける必要がある。省略を責められるのは「決定の見落とし」だけである（5節）。
- 変更の大きさは、記録にOpenSpecと1ファイルのどちらを使うかを決める軸である。面談の深さを決める軸ではない。
- Uvikの調査は、仕様の効果を大きさで説明する。一方で、面談で結果が変わったことは、2.3節のとおり大きさで説明できない。

### 2.7 面談の価値を予測した合図（見解）

- 最も強い合図は、ユーザーに残る決定の数である。10問以上の面談は9回中7回で結果が変わった。ただし質問の数は面談の後に分かる値なので、判定では「ユーザーに残る決定」を事前に列挙して数える。
- 次に強い合図は種類である。新機能は12回中7回で結果が変わった。修正・保守は5回中1回だった。
- 新しい能力が公開の境界か戻せない影響を持つかは、弱い合図である。公開の境界は、他のリポジトリや外側のループが読む規約、設定、データの形式を指す。戻せない影響は、セキュリティ、課金、別リポジトリ、データの削除を指す。
- 評価者の判断でこの組み合わせに当たる面談は15回あり、8回（53%）で結果が変わった。当たらない15回では5回（33%）だった。
- この組み合わせで結果が変わらなかった例は、`archive-on-integrate`、`add-dir-records-allow`、`agents-md-only` である。
- ファイル数は面談の価値を予測しない。
- 判定の閾値は、この30回に当てはめて作った。別のデータで確かめていないので、仮説として扱い、5節のセンサーで検証する。

### 2.8 データの限界

- 推奨回答を問いごとに残した記録は、issue #19と `retire-uskn-loop` などごく一部である。逸脱が書かれていない問いを「推奨どおり」とは断定できない。数値は下限である。
- 「会話中に確認」の行は、ユーザーとエージェントのどちらが言い出したかを書かない。
- この端末には、このセッションの会話記録しか無い。過去の面談の質問文、所要時間、推奨回答は復元できなかった。
- 対象はハーネス自身の変更だけである。ハーネスの利用者は所有者本人なので、使い方の好みに関わる決定が多めに出ている可能性がある。製品リポジトリ（Web、React Native/Expo）の履歴は調べていない。
- 種類の分類と20件の分類は評価者の判断である。

## 3. 外部の根拠

### 3.1 Claude Codeのネイティブ機能（2.1.332）

すべて一次情報で、文書の取得日は2026-12-11である。文書には2.1.341までの記述がある。インストール済みの版は2.1.332（`claude --version`）。

- best practicesは「Brainstorm with Claude first」の節で、望むものが固まっていないときに面談を頼む使い方を示す。例文は `Interview me until you could write the spec, then write it to SPEC.md.` である。面談は利用者が頼む使い方として書かれ、既定の動作ではない（<https://code.claude.com/docs/en/best-practices>）。
- 同じ文書によると、2つの妥当な案のどちらを好むかはコードから読めない。そのため文書は、好みがあれば最初に伝えるよう勧める。この内容は2.4節の20件の分類と一致する。
- 同じ文書は、無人の実行の前に「完了の定義（goal、spec、失敗するテスト）」などの5つを確かめるよう勧める。理由は、誰も訂正しない実行が誤った前提のまま夜通し進むためである。
- `/plan [description]` はplan modeに入る組み込みのコマンドで、commandsの文書は「大きな変更の前に使う」と書く。`/ultraplan` は削除された（<https://code.claude.com/docs/en/commands>）。
- plan modeでは、Claudeは調べて計画を書く。ファイルツールによる編集は、通常は承認まで止まる。ただし計画中のシェルのコマンドはファイルを変えうる（<https://code.claude.com/docs/en/permission-modes>）。
- plan modeの入り方はShift+Tab、`/plan`、`--permission-mode plan` の3つである。plan modeの制限は `-p` の実行でも保たれる。
- `AskUserQuestion` は1回に1〜4問、各2〜4択である。subagentでは使えない。文書は「確認の質問はplan modeで特に多い」と書く（<https://code.claude.com/docs/en/agent-sdk/user-input>）。
- 同じ文書によると、SDKのホストはPreToolUse hookの `defer` で質問を保留し、プロセスを終えて後で再開できる。外側のループの製品が使える仕組みで、ADR-0016の決定3によりハーネスの範囲外である。
- UserPromptSubmit hookにはmatcherが無く、毎回のプロンプトで起動する。標準出力か `additionalContext` で文脈を足せる。既定のtimeoutは30秒である。hookの種類には、1回だけモデルに判定させる `prompt` 型がある（<https://code.claude.com/docs/en/hooks>）。
- changelogの最新は2.1.341（2026-12-09）である。2.1.339で選択式の質問が自由入力を受け付けるようになった。面談や仕様づくりの組み込み機能は見当たらない（<https://code.claude.com/docs/en/changelog>）。
- 2.1.332の `claude plugin eval` は、`evals/` に置いたケースをプラグインに対して実行し、プラグインなしの比較群も実行する（`claude plugin --help`）。判定の振る舞いは、この仕組みで測れる。
- 推論（未検証）：CLIのhelpは `--permission-prompts none` を「確認が要る操作を自動で拒否する」と説明する。permission-modesの文書は `AskUserQuestion` を、どのモードでも自動承認しないツールに挙げる。したがって無人の `claude -p` では質問できないと推定する。

見解：面談に当たるネイティブ機能は、プロンプトの使い方（best practices）と、plan modeでの確認の質問である。面談を既定にする仕組みは無い。判定の基準と、記録をリポジトリに残すことは、ハーネスが持つ価値として残る。

### 3.2 確認の質問についての研究

- Ambig-SWE（Vijayvargiyaほか、ICLR 2026、v3は2026-02-21、一次・概要）：モデルは指示が十分か不十分かを見分けるのが苦手である。不十分な指示で対話すると、対話しない場合より最大74%改善した（<https://arxiv.org/abs/2502.13069>）。
- Ask or Assume（Edwards、Schuster、EMNLP 2026 Findings、一次・本文）の出典は <https://arxiv.org/html/2603.26233v3> である。
- 同じ論文のv3は2026-09-07に公開された。対象のモデルはClaude Sonnet 4.5とKimi K2.6である。
- 同じ論文で、Claude Sonnet 4.5の解決率は、完全な課題で70.80%、情報を隠して対話しない場合に54.80%だった。質問ツールを足した単一エージェントは61.20%、不足の検出を分けた構成は69.40%だった。
- 同じ論文で、質問を指示で強制した基準線は、Claude Sonnet 4.5で70.40%だった。この基準線は必要の有無にかかわらず質問し、496件の課題で質問した。Kimi K2.6では、同じ基準線が47.20%に下がった。
- 不足の検出を分けた構成は、易しい課題では質問を減らし、難しい課題で増やした。
- HiL-Bench（Trinhほか、v4は2026-05-04、一次・概要）：質問すべきかの判断に「大きな判断の差」があり、完全な情報のときの性能の一部しか回復できなかった（<https://arxiv.org/abs/2604.09408>）。
- CONTRA（Fangほか、2026-10-01、一次・概要）：答えによってプログラムの振る舞いが変わる問いだけを選んで尋ねる手法である。Claude CodeとOpenHandsより確認の再現率とF1が高かった（<https://arxiv.org/abs/2610.01769>）。
- 限界：どの研究も、バグ修正などの課題から情報を人工的に隠して測っている。設計の決定をユーザーに尋ねる面談と同じではない。

見解：研究は2点で一致する。足りない情報があるときに尋ねると、結果が大きく改善する。一方で、尋ねるべきかをモデルに任せる判断は不安定である。判定ではモデルに「ユーザーに残る決定」を列挙させ、所有者がその一覧を見て直せる形にする。

### 3.3 仕様駆動の調査

- Uvikのベンチマーク（最終更新2026-12-02、実施2026-10-15、一次）：著者は開発受託の会社である。数値は自己申告である（<https://uvik.net/blog/spec-driven-development-benchmark/>）。
- 同じ調査で、50件のPythonのチケットのマージ率は、仕様なしで72%、仕様ありで80〜84%だった。誤差の幅は約10ポイントである。
- 同じ調査で、仕様の効果は機能追加とデータパイプラインで最大30ポイントあった。バグ修正とリファクタリングでは差が無かった。1〜2ファイルでは仕様なしも85%で並び、6ファイル以上では仕様なしが50%に下がった。
- 同じ調査の仕様の段階では、エンジニアがエージェントの質問に答えた。この段階の効果は分けて測っていない。
- 同じ調査は「Spec Fit Test」を示す。6項目（3ファイル以上、受け入れ基準4件以上、境界をまたぐ、データの形式か公開APIを変える、複数人、規制）のうち3つ以上で仕様を書く。根拠は大きさの結果だけで、他の5項目と閾値は検証されていない。
- Agarwalほか（2026-08-25、v5は2026-11-16、一次・概要）：仕様駆動は主に新機能で選択的に使われていた。個人の利点は「委任の前に意図をはっきりさせること」から来る可能性がある（<https://arxiv.org/abs/2608.25202>）。

### 3.4 他のツールの確認の段

- GitHub Spec Kitの `/speckit.clarify`（mainのテンプレート、日付なし、2026-12-11取得、一次）：1セッションで最大5問を1問ずつ尋ねる。各問に推奨の選択肢を付け、影響と不確かさの積で問いを選ぶ。省略は許すが、手戻りの危険が増えると警告する。planの前に実行する（<https://raw.githubusercontent.com/github/spec-kit/main/templates/commands/clarify.md>）。
- Kiroのspecs（日付なし、2026-12-11取得、一次）：機能、バグ修正、軽いQuick Specの3種類がある。Quick Specは承認の段なしで3つの文書を作る。CLIは「必要なら」確認の質問をする（<https://kiro.dev/docs/specs/>）。
- 実務者の報告（VelvetShark、2026-01-02、二次）：面談は曖昧さがあるときに役立ち、曖昧さが無ければ過剰だと書く。大きな機能では40〜60問になるという（<https://velvetshark.com/stop-prompting-claude-code-let-it-interview-you>）。
- Vercelの評価（2026-01-27、`trend-research.md` 経由）：スキルは既定では56%のケースで呼ばれなかった。常時ロードの指示に置いた索引は100%だった。

見解：2026年の道具は、確認を「必要なときだけ」「上限つき」「推奨つき」にそろえている。面談を毎回必須にする現在のハーネスは、これらより重い。

## 4. 設計の選択肢

共通の前提は次のとおり。

- 面談の本体は外部のgrillingスキルのまま使う。
- 質問の形は、番号と推奨回答を付けたテキストにする。`/ok q2はB` で答えられ、issueのコメント（#19の例）でも同じ形が使える。
- `AskUserQuestion` は1回4問まで、各2〜4択である。答える人か、質問を中継するSDKのホストが要る。補助に留める。

### 4.1 (a) 既定を反転する

- 中身：`/spec` は面談せずに記録を書く。面談は `/spec --grill <idea>` で明示したときだけ行う。
- 判定：所有者だけが行う。基準は持たない。
- 記録：記録は毎回書き、エージェントが決めた仮定を一覧にする。`grilling.md` は面談したときだけ作る。
- 長所：部品が最も少ない。公式のbest practicesの使い方（頼まれたら面談する）と同じである。
- 短所：所有者が要否を毎回判断する。2.3節のとおり、所有者が大きさで判断すると、小さい変更に残る決定（`add-ok-skill` など）を見逃す。所有者の希望の「ハーネスが勧める」を満たさない。

### 4.2 (b) 計画の判定

- 中身：計画の入口が、最初に変更を基準に照らして判定し、深さと理由を示す。所有者は `/ok` で応じるか、深さを変える。
- 判定：モデルが一覧つきで判断する。合図の一部（ファイル数、公開の境界のパス）は後から計算で確かめる。
- 記録：判定の結果、点いた合図、見込みのファイル数、所有者の応答を記録に残す。
- 長所：所有者の希望（勧めてくる）を満たす。大きさで判断すると見逃す決定も、一覧に載せて所有者に見せられる。
- 短所：計画のたびに判定の数行を読む手間が増える。判定の精度はモデルの判断に依存する（3.2節）。

### 4.3 (c) 深さの段階（短い確認）

- 中身：ユーザーに残る決定が1〜3件のときは、その問いだけを1ラウンドで尋ねる。各問に推奨回答を付け、エージェントが決めた仮定も並べる。
- 判定：(b) の判定が選ぶ。
- 記録：決定の表に「推奨との関係」の列を足し、推奨どおり、推奨と違う、所有者の追加、仮定を区別する。
- 長所：履歴の `frontend-design-first`、`relative-harness-links`、issue #19の形（推奨案と `/ok`）を正式な段にする。Spec Kitの上限（5問）とも整合する。
- 短所：3問の上限を超える決定が出たら、面談へ上げる判断が要る。
- `AskUserQuestion` を使う案：選択のUIは速い。一方で `/ok` の上書きが使えない。issueのコメントで答える流れ（#19）とも形が合わない。対話中の1問だけの確認に限って使う。

### 4.4 (d) 計画の外での一言

所有者が `/spec` を使わずに「Xを実装して」と言った場合の勧め方である。置き場を比べる。

| 置き場 | 届く実行 | 判定するもの | 費用 | 評価 |
|---|---|---|---|---|
| 各リポジトリの `AGENTS.md` | 対話と外側のループの `claude -p` | モデル | 製品リポジトリごとに常時ロードの1行 | 採らない。無人の実行では面談できない。外側のループの計画の段は外の製品の責務（ADR-0016の決定3） |
| ユーザー層の `CLAUDE.md` | ユーザー層を読む対話の実行 | モデル | 今の計画の行（262バイト）の置き換え | 採る |
| UserPromptSubmit hook（command） | ユーザー層を読む実行 | キーワードの照合 | 毎回のプロンプトで起動する | 採らない。日本語の依頼の言い回しで誤検知と見逃しが多くなる |
| UserPromptSubmit hook（prompt型） | ユーザー層を読む実行 | 別のモデルの1回の判定 | 毎回のプロンプトでモデルを呼ぶ。timeoutは30秒 | 採らない。費用と待ち時間が増え、判定の精度の根拠も無い |
| `spec` スキルのdescription | ユーザー層を読む実行 | モデル | 既存の説明文の変更 | 補助として採る。単独ではVercelの評価のとおり呼ばれないことがある |

- 無人の実行への対処：外側のループの製品は、issueのコメントで計画の質問をすでに行っている（issue #19、switchboardの `mode=plan`）。ハーネスが `AGENTS.md` に規則を足すと、同じ判断が2か所に置かれる。
- 外側のループの無い端末では、実行は対話のセッションなので、ユーザー層の1行が届く。

### 4.5 (e) ネイティブのplan modeに任せる（参考）

- 中身：中くらいの変更は `/plan` で計画させ、確認の質問は `AskUserQuestion` に任せる。
- 長所：ハーネスのコードが要らない。保守はAnthropicが行う。
- 短所：判定の基準が無く、質問するかはモデル任せになる（3.2節の弱点）。計画は `~/.claude/plans/` に残り、リポジトリの記録にならない。計画の承認は選択のUIなので、記録に判定を残す手順が別に要る。
- 評価：主な仕組みにはしない。`/spec` はplan modeと競合しない名前のまま残す。ハーネスのスキルに `plan` という名前を付けると、組み込みの `/plan` と衝突する。

### 4.6 比較

| 観点 | (a) 反転 | (b) 判定 | (c) 短い確認 | (d) 一言（CLAUDE.md） | (e) plan mode |
|---|---|---|---|---|---|
| 所有者の希望「勧めてくる」 | 満たさない | 満たす | (b) と組む | `/spec` の外で満たす | 部分的 |
| 規則の少なさ | 最良 | スキル内の基準1つ | 基準と同じ場所 | 1行の置き換え | 最良 |
| 無人の実行 | 影響なし | 影響なし | 影響なし | 影響なし | 影響なし |
| 後からの測定 | 判定の記録が無い | 判定を記録できる | 逸脱を記録できる | 判定は `/spec` が記録 | 記録が残らない |
| 履歴との一致 | 省略の判断は所有者に残る | 省略の理由（決定が残らない）と同じ基準 | 既存の `/ok` の使い方と同じ | 計画の行の後継 | 該当なし |

推奨は、次の4つを組み合わせる案である。

- 4.2節の計画の判定
- 4.3節の短い確認
- 4.1節の明示の入口（`/spec --grill`）
- 4.4節のユーザー層の1行

### 4.7 既存の部品の扱い

| 部品 | 扱い | 理由と根拠 |
|---|---|---|
| `skills/no-grilling/` とspec `no-grilling-skill` | 廃止 | 面談しないことが既定になり、省略の記録が要らなくなる。archiveに残る省略の記録は、固定の文言のまま検索できる |
| `grilling-guard.sh`、bats 7件、spec `grilling-guard`、`hooks.json` の3登録 | 廃止 | 「`grilling.md` が無い変更への書き込みを拒否する」は、任意の面談と両立しない |
| schema `uskn` の成果物 `grilling` と `templates/grilling.md` | 成果物を外し、proposalの `requires` を空にする | 2026-12-11に、このschemaの写しで確かめた。`grilling.md` が無い変更では、`openspec status` が `grilling` を `ready`、全体を未完了と返す |
| 面談をした変更の `grilling.md` | schemaで宣言しないファイルとして変更のディレクトリに置く | 確かめた事実：宣言しないファイルは `openspec status` に出ず、`openspec validate --strict` も通る。archiveはディレクトリごと移す（OpenSpec 1.13.2の `dist/core/archive.js` の `moveDirectory`） |
| `archive-push` | grillingに関わる変更は不要。ただし上の成果物の削除が前提 | `/opsx:archive` は未完了の成果物があると警告し、`archive-push` はその警告で中止して報告する。成果物を残したまま任意にすると、面談しない変更のarchiveが毎回止まる |
| ユーザー層 `CLAUDE.md` の計画の行 | 6.4節の1行に置き換える | 255バイトで、上限2,000バイトのbats（`bin/tests/uskn-harness.bats` の418行目）を満たす |
| `skills/ok/` | 残す。例とspecの1シナリオを直す | specの「`/spec` か `/no-grilling` で進めてください」の例が古くなる。判定の返答は次の入力を1つだけ名指しするので、`/ok` の手順は変わらない |
| `skills/spec/` | 判定の段を足し、面談を `--grill` の場合に移す | 6.2節 |
| `deps.json` のgrillingとgrill-me | grillingは残し、`role` を「依頼か判定の推奨による面談」に直す。grill-meは任意で外す | grill-meは `/spec --grill` と役割が重なる |
| インストーラのテストとspec | 変更なし | grillingは外部スキルの例としてテストに使われているが、ピンを残すなら影響しない |
| `AGENTS.md` のLayoutの1行、README、`bin/uskn-harness` の注記、用語集「成果物」の定義 | 文言を直す | grillingがproposalの前提でなくなる |

既存の不整合も1つ見つかった。`loop-vs-workflow` と `ignore-plugin-bin-warning` は `design.md` を持たずにarchiveされた。このschemaでは `design` も `ready` と出るので、`/opsx:archive` は警告したはずである。どう通したかは確認できなかった。

## 5. 推奨を後から確かめるセンサー

判定（確認なし、短い確認、面談）ごとに、次の信号を集める。信号の定義と計算方法だけを書く。集計を判定の基準に戻すループは別の担当が設計する。

| 信号 | 定義 | 計算の方法 | 計算か推論か |
|---|---|---|---|
| 手戻り | 統合から30日以内に、後の変更の記録が「発端」に前の変更の名前を書く | 記録の「発端」欄を検索する。補助として、同じファイルの5割以上を触る後のコミットを `git log` で探す | 計算。原因の分類は推論 |
| 手戻りの原因 | 決定の見落とし、事実の発見、状況の変化の3つ | 後の変更の記録の発端欄に書く | 推論 |
| 実装中の問い | 実装を始めた後に決めた、ユーザーに残る決定 | 記録の決定の表で、出典が「実装中」の行を数える | 計算 |
| 見込みとの差 | 実際の変更が判定の見込みを超えた | `git diff --stat` のファイル数が見込みの2倍以上かつ6以上。または公開の境界のパス（例：`**/migrations/**`）を判定が挙げずに触った | 計算 |
| 面談の結果 | 面談と短い確認の各問が、推奨どおり、推奨と違う、所有者の追加のどれか | 決定の表の「推奨との関係」列を数える | 計算 |
| 判定への応答 | 所有者が判定を受け入れたか、深さを変えたか | 記録の「所有者の応答」欄 | 計算 |
| 前提の否定 | 新機能が60日以内に廃止された | 後の変更のproposalが廃止を書く | 計算（遅れて分かる） |

信号の読み方の例は次のとおり（見解）。

- 確認なしの変更で「決定の見落とし」の手戻りが続くなら、判定はユーザーに残る決定を数え損ねている。
- 面談を勧めた合図のうち、ある合図だけで始めた面談が5回続けて逸脱0なら、その合図は短い確認へ下げる候補になる。
- 短い確認で仮定の上書きが多いなら、判定は決定を仮定として扱いすぎている。
- 履歴の基準値は、面談30回で逸脱と追加20件、実装中の決定3回である。2.6節の手戻り4例の原因は、所有者の考えの変化、状況の変化、事実の発見で、決定の見落としは無かった。

前提は次の2つである。

- 計画の判定の結果と見込みを、記録に必ず残す。
- 決定の表に「推奨との関係」の列を足す。今の記録には推奨回答がほぼ残っておらず、2.8節の限界の主因になった。

## 6. 推奨

### 6.1 判定の基準

| 合図 | 中身 | 判定するもの | 後で確かめる方法 |
|---|---|---|---|
| S1 新しい能力 | ユーザーが呼ぶか見るものを足す、廃止する、置き場を移す | モデル | 記録の種類、OpenSpecのNew Capabilities、差分の削除 |
| S2 公開の境界 | 既存のスキーマやマイグレーション、APIの契約、保存済みのデータの形式、他のリポジトリや実行が読む規約や設定を変える | モデル | 差分のパスを、リポジトリごとの境界のglobと照合する |
| S3 戻せない影響 | データの削除、公開（ストアの申請、npm）、課金、認証情報、権限やセキュリティの方式、別のリポジトリ | モデル | 差分のパスの照合と、記録の確認 |
| S4 ユーザーに残る決定 | 好み、運用の方針、所有者だけが知る事情、作る価値。列挙して数える | モデルが列挙し、数は計算 | 決定の表の「推奨との関係」 |
| S5 見込みの大きさ | 変更するファイル数の見込み | モデルの見積もり | `git diff --stat` |
| S6 過去の決定との矛盾 | 依頼が見直しを明示していないのに、ADRやarchiveの記録と食い違う | モデル（検索つき） | 記録の発端欄 |

判定の規則は次のとおり。

- 面談を勧める：S4が4件以上、S1とS2の組み合わせ、S1とS3の組み合わせ、S6のどれか。所有者が頼んだときも面談する。
- 短い確認：面談の条件に当たらず、S4が1〜3件。
- 確認なし：面談の条件に当たらず、S4が0件。
- S5は面談の深さを変えない。S5は記録の種類を選ぶ材料にする。1ファイルの記録とOpenSpecのどちらを使うかは、仕様の流れの設計に従う。
- 面談の最初の問いは、S1の変更では前提の確認（作らない、または最小の形）にする。2.6節で、新機能の面談12回のうち4回が、7週以内に廃止か大きな改修に至ったためである。

見解は次のとおり。

- この規則を履歴の30回に当てはめると、面談は19回、短い確認は10回、確認なしは1回になる。面談しなかった7件は、短い確認か確認なしに入る。当てはめの一覧は付録に置く。
- 逸脱か追加のあった13回のうち、11回は面談に入る。残る2回（`deps-real-pinning`、`retire-obsolete-skills`）では、短い確認の問いか仮定の一覧を所有者が上書きできる。
- 面談に入る19回のうち8回ほどは、結果が変わらなかった回である（例：`archive-on-integrate`、`add-dir-records-allow`）。今の30回より面談は約3割減るが、勧めの半分近くは空振りになる。
- S1とS2かS3の組み合わせは、逸脱の率では弱い合図である（2.7節）。それでも面談を勧めるのは、公開の境界と戻せない影響では、決定を見落としたときの費用が大きいためである。所有者は勧めを断れる。
- 当てはめは評価者の判断で、同じデータで規則を作った。結果は過大評価の可能性がある。

### 6.2 計画の入口の新しい形

| 入口 | いつ | 何をするか | 終わり方 |
|---|---|---|---|
| `/spec <idea>` | 所有者が計画を頼んだとき | 判定を示す。確認なしなら記録を書く。短い確認なら問いを出す。面談なら理由を示して勧める | 次の入力を1つ名指しする（`/ok`、または `/spec --grill <name>`） |
| `/spec --grill <idea>` | 所有者が面談を頼んだとき、判定の推奨に `/ok` したとき | grillingで面談し、`grilling.md` と記録を書く | 実装の入口を名指しする |
| `/ok` | 判定、短い確認、面談のラウンドへの返答 | 推奨を承認し、上書きを反映し、名指しされた次の入力を実行する | 変更なし |
| ユーザー層 `CLAUDE.md` の1行 | `/spec` を使わずに新しい能力の実装を頼まれたとき | 編集の前に `/spec` を提案する | 所有者が決める |
| `/no-grilling` | 廃止 | なし | なし |

`spec` スキルに足す判定の段の案を示す（スキルは英語）。

```markdown
### 2. Triage

Before any question, check the change against these signals and show the result in five lines or fewer.

- S1 new capability: adds, retires, or relocates something the user invokes or sees.
- S2 public boundary: changes a schema or migration, an API contract, a persisted format, or a convention that other repositories or runs read.
- S3 irreversible: deletes data, publishes, touches money, credentials, or the permission model, or changes another repository.
- S4 open choices: decisions you cannot settle from the code, the docs, or earlier records (a preference, a policy, a fact only the user knows, whether it is worth doing). List them.
- S5 size: the files you expect to change.
- S6 conflict: the plan contradicts an earlier decision (an ADR or an archived record) that the request does not itself revisit.

Full interview when S4 lists four or more, S1 comes with S2 or S3, or S6 holds; short when S4 lists one to three; none otherwise. S5 chooses the kind of record, never the depth.

- none: write the record with your assumptions listed, and name the next input.
- short: ask the S4 questions in one round, each with your recommended answer, list your assumptions, and name `/ok` as the next input. When the answers raise the open choices above three, recommend the full interview instead.
- full: name the signals that fired and name `/spec --grill <name>` as the next input. The user may answer `/ok`, or ask for short.

Never guess an S4 choice. A question nobody answered stays in the record as open.
```

### 6.3 記録に入れる項目

1ファイルの記録とOpenSpecの記録のどちらにも、先頭に判定の節を置く。面談をしたときだけ `grilling.md` を足す。

```markdown
## 判定

- 深さ：短い確認（ユーザーに残る決定2件）
- 合図：S1あり、S2なし、S3なし、S4=2、S5=4ファイル、S6なし
- 発端：なし（前の変更を直すときはその名前）
- 所有者の応答：`/ok q1はB`

## 決定

| 決定 | 選択 | 推奨との関係 | 出典 |
|---|---|---|---|
| 既定の時刻 | 未設定で通知しない | 推奨と違う（推奨はA） | 短い確認 Q1 |
| 選べる単位 | 30分刻み | 推奨どおり | 短い確認 Q2 |
| 保存先 | 端末の新しいキー | 仮定（エージェントが決めた） | 判定の仮定 |
```

### 6.4 ユーザー層 `CLAUDE.md` の1行

今の計画の行（262バイト）を、次の1行（255バイト）に置き換える。

```markdown
- Planning: `/spec <idea>` sizes the change, asks at most three questions, and recommends the full interview (`/spec --grill`) for a large one; the user decides. Before building a new capability with choices only the user can make, propose `/spec` first.
```

### 6.5 例：小さい変更

依頼は「記事詳細の公開日を『2026年12月11日』の形にそろえる」（Web）である。

- 合図：S1からS3はなし。S4は0件で、形式は依頼が決めている。S5は2ファイル。S6はなし。
- 判定：確認なし。
- 返答の例は次のとおり。

```text
判定：確認なし（ユーザーに残る決定0件、2ファイルの見込み）
仮定：既存の日付の整形関数を使う。タイムゾーンは表示側の既定のまま。
記録を書きました。実装は `/ok` で始めます。
```

- ハーネスでの同種の例：`ignore-plugin-bin-warning`。履歴でも省略した。

### 6.6 例：中くらいの変更

依頼は「通知の時刻を設定画面で選べるようにする（Expo、端末内の通知だけ）」である。

- 合図：S1あり（新しい設定）。S2なし（既存のデータを変えず、新しいキーを足すだけ）。S3なし。S4は2件（既定の時刻、選べる単位）。S5は4ファイル。
- 判定：短い確認。S1だけではS2かS3が無いので面談にしない。
- 返答の例は次のとおり。

```text
判定：短い確認（ユーザーに残る決定2件。新しい能力だが、公開の境界と戻せない影響は無い）
Q1 既定の時刻：A 8:00（推奨。今の固定値と同じ）／B 未設定で通知しない
Q2 選べる単位：A 30分刻み（推奨。既存のピッカーで作れる）／B 1分単位
仮定：値は端末の新しいキーに保存し、既存のキーは変えない。
推奨どおりなら `/ok`、変えるなら `/ok q1はB` で記録を書きます。
```

- 所有者が `/ok q1はB` と返すと、記録の決定の表に「推奨と違う」が1行残る。センサーはこれを面談の結果として数える。
- ハーネスでの同種の例：`verify-before-commit`（2問）、`deps-real-pinning`（版の方針の1問が所有者の決定）。

### 6.7 例：大きい変更

依頼は「アプリ内課金でプレミアムプランを足す」（Expoとサーバー）である。

- 合図：S1あり。S2あり（購入状態のデータモデルとAPI）。S3あり（課金とストアの審査）。S4は6件以上（価格、プランの構成、対象の機能、購入の復元、サーバーでの検証、試用期間）。S5は10ファイル以上。
- 判定：面談を勧める。
- 返答の例は次のとおり。

```text
判定：面談を勧めます。合図はS1（新しい能力）、S2（購入状態のデータとAPI）、S3（課金とストア審査）、ユーザーに残る決定6件以上です。
最初の問いは前提の確認（作らない、または最小の形）にします。
面談は `/spec --grill add-premium-plan` で始めます。
```

- 所有者が `/ok` で応じると、grillingのラウンドが始まる。記録は大きな変更の規則に従ってOpenSpecにし、`grilling.md` を足す。
- 所有者が `/spec` を使わずに「課金を入れて」と頼んだ場合も、ユーザー層の1行により、編集の前に同じ判定と提案が出る。
- 外側のループの実行では、この1行は読まれない。計画の質問は外側のループの製品がissueで行う（issue #19の形）。
- ハーネスでの同種の例：配布をプラグインとmarketplaceへ移す変更（S1、S2、S3、全端末に影響）。

### 6.8 移行の範囲

実装する変更に含めるものを挙げる。新しい振る舞いは、失敗するテストから始める。

1. 用語集に、計画の判定、短い確認、ユーザーに残る決定を足す。
2. `skills/spec/SKILL.md` に判定の段を足し、面談を `--grill` の場合へ移す。判定の節と決定の表の列をテンプレートにする。
3. schema `uskn` から成果物 `grilling` と `templates/grilling.md` を外す。`grilling.md` は宣言しないファイルとして扱う。
4. `grilling-guard.sh`、そのbats、`hooks.json` の3登録、spec `grilling-guard` を消す。
5. `skills/no-grilling/` とspec `no-grilling-skill` を消す。
6. ユーザー層 `CLAUDE.md` の計画の行を6.4節の1行にする。
7. `skills/ok/` の例と、spec `ok-skill` のシナリオを直す。
8. spec `user-layer-instructions`、spec `spec-skill`、spec `uskn-schema` を直す。
9. READMEと、`AGENTS.md` のLayoutの1行を直す。
10. 判定の振る舞いは、batsの文字列検査ではなく `claude plugin eval` のケースで測る。ケースは2.5節の省略7件と、2.4節の逸脱のある変更から作る。判定が「確認なし」になるべき例と「面談を勧める」になるべき例の両方を入れる。

## 7. 所有者に決めてもらうこと

1. 短い確認（3問まで）を段として持つか。推奨は持つ。持たない場合は、確認なしと面談の2段になる。
2. `/no-grilling` を消すか、一定期間だけ `/spec` の別名として残すか。推奨は消す。ただし `retire-obsolete-skills` では、旧名の別名を残す指示があった。
3. 面談の入口を `/spec --grill` にするか、独立した `/grill` にするか。推奨は `/spec --grill` で、入口を1つに保つ。
4. ユーザー層 `CLAUDE.md` の1行を入れるか。入れる場合、提案した時点で編集を止めるか、作業を続けながら提案を伝えるか。推奨は止める。
5. 無人の実行がユーザーに残る決定を見つけたときの規約を、`AGENTS.md` へ置くか。推奨は置かない。外側のループの計画の段に任せる。
6. 面談を勧める条件に「S1とS2かS3の組み合わせ」を含めるか。推奨は含める。ただし履歴では、この組み合わせの面談で結果が変わったのは15回中8回（53%）で、空振りも多い。含めない場合は、S4の数とS6だけで面談を勧める。
7. 新しい能力の面談の最初に、前提の問い（作らない、最小の形）を置くか。推奨は置く。
8. 判定の節と「推奨との関係」の列を、計画ごとの記録へ必ず書くことに同意するか。センサーの前提になる。

## 8. 確認できなかったこと

- 面談1回の所要時間。過去の会話記録がこの端末に無い。
- 大半の問いの推奨回答。記録に残っていない。
- 「会話中に確認」の行を、ユーザーとエージェントのどちらが言い出したか。
- `design.md` の無い2つの変更が、`archive-push` の中止の規則をどう通ってarchiveされたか。
- 無人の `claude -p` で `AskUserQuestion` が拒否されるか。文書の記述からの推論で、実行して確かめていない。
- `AskUserQuestion` がRemote Controlやモバイルの画面で使えるか。
- 文書に書かれた2.1.341までの振る舞いが、インストール済みの2.1.332にすべて当てはまるか。
- 製品リポジトリ（monolith、uskn75-kb）での面談の結果。基準は製品リポジトリで検証していない。
- 外側のループの製品（switchboard）の計画の段の仕様。issue #19の1例しか見ていない。

## 付録：判定の規則の当てはめ

合図の有無とS4の件数は、`grilling.md` とproposalから評価者が判断した。結果の列は、2.2節の逸脱か追加が1件以上あったかを示す。

| 面談 | S1 | S2かS3 | S4の見込み | 判定 | 結果が変わった |
|---|---|---|---|---|---|
| 全体の面談（9変更） | あり | あり | 多数 | 面談 | はい |
| ci | あり | なし | 2 | 短い確認 | いいえ |
| docs-match-reality | なし | なし | 1 | 短い確認 | いいえ |
| ja-writing-baseline | なし | なし | 4以上 | 面談 | いいえ |
| onboard-harness | あり | あり（別リポジトリへのPR） | 4以上 | 面談 | いいえ |
| sync-pull | なし | なし | 0 | 確認なし | いいえ |
| terminology-guard | あり | あり（製品リポジトリの `AGENTS.md`） | 4以上 | 面談 | いいえ |
| add-archive-push-skill | あり | あり（push） | 4以上 | 面談 | はい |
| add-no-grilling-skill | あり | なし | 3 | 短い確認 | いいえ |
| add-ok-skill | あり | なし | 4 | 面談 | はい（推定） |
| journal-local-only | あり | あり（GitHubのリポジトリの削除） | 4 | 面談 | いいえ |
| fork-skills-model-effort | なし | なし | 4 | 面談 | はい |
| agents-md-only | あり | あり（製品リポジトリの規約） | 4以上 | 面談 | いいえ |
| deps-real-pinning | なし | なし | 3 | 短い確認 | はい |
| hook-native-features | なし | なし | 2 | 短い確認 | いいえ |
| opus55-prompt-diet | なし | なし | 3 | 短い確認 | いいえ |
| retire-obsolete-skills | あり | なし | 2 | 短い確認 | はい（仮定の上書き） |
| retire-session-journal | あり | なし | 3 | 短い確認 | いいえ |
| ja-writing-plain-statements | なし | なし | 4以上 | 面談 | はい |
| 共有の面談（spec-pr、loop-run） | あり | あり | 4以上 | 面談 | はい |
| migrate-ai-config-to-harness | あり | あり（dotfiles） | 4以上 | 面談 | はい |
| add-dir-records-allow | あり | あり（権限の方式） | 2 | 面談 | いいえ |
| adopt-bash-sandbox | あり | あり（sandbox） | 4以上 | 面談 | はい |
| loop-vs-workflow | なし | なし | 1 | 短い確認 | いいえ |
| narrow-sandbox-scope | あり | あり（sandbox） | 4以上 | 面談 | はい |
| verify-before-commit | なし | なし | 2 | 短い確認 | いいえ |
| archive-on-integrate | あり | あり（CIと統合の規約） | 4以上 | 面談 | いいえ |
| sandbox-rules-revisit | あり | あり（Unixソケット） | 4以上 | 面談 | いいえ |
| adapt-for-trellis-host | あり | あり | 4以上 | 面談 | はい |
| retire-uskn-loop | あり | あり（外側のループとの境界） | 4 | 面談 | はい |

## 付録：出典

リポジトリ（2026-12-11に読んだ）

- `openspec/changes/archive/*/grilling.md`、`openspec/changes/retire-uskn-loop/grilling.md`、各 `proposal.md`
- `docs/proposal-2026-09.md` §10〜§14（Q38の「推奨は分割だったがユーザー判断で一本化」、§11の追加制約）
- issue #19のコメント（`gh issue view 19 --comments`）：Q1〜Q6の推奨と回答、計画への `/ok`
- `git log --reverse --no-merges --numstat`（`grilling-optin-work/numstat.txt`）
- スキル：`skills/spec/`、`skills/no-grilling/`、`skills/ok/`、`skills/archive-push/`
- schemaとhook：`schemas/uskn/`、`plugins/uskn-harness/hooks/`
- ユーザー層：`templates/user/CLAUDE.md`、`bin/tests/uskn-harness.bats`
- OpenSpec 1.13.2の挙動：隔離した一時プロジェクト（`grilling-optin-work/osx-test/`）で確かめた。実行したのは `openspec status` と `openspec validate --strict` である。`dist/core/archive.js` も読んだ

外部（取得日2026-12-11）

- Best practices for Claude Code（日付なし、一次）：<https://code.claude.com/docs/en/best-practices>
- Choose a permission mode（日付なし、一次）：<https://code.claude.com/docs/en/permission-modes>
- Commands（日付なし、一次）：<https://code.claude.com/docs/en/commands>
- Handle approvals and user input（日付なし、一次）：<https://code.claude.com/docs/en/agent-sdk/user-input>
- Hooks reference（日付なし、一次。前半を読んだ）：<https://code.claude.com/docs/en/hooks>
- Changelog（最新2.1.341、2026-12-09、一次。冒頭を読んだ）：<https://code.claude.com/docs/en/changelog>
- `claude --help`（2.1.332、一次）
- Ambig-SWE（ICLR 2026、v3は2026-02-21、一次・概要）：<https://arxiv.org/abs/2502.13069>
- Ask or Assume（EMNLP 2026 Findings、v3は2026-09-07、一次・本文）：<https://arxiv.org/html/2603.26233v3>
- HiL-Bench（v4は2026-05-04、一次・概要）：<https://arxiv.org/abs/2604.09408>
- CONTRA（2026-10-01、一次・概要）：<https://arxiv.org/abs/2610.01769>
- Uvik Spec-Driven Development Benchmark 2026（最終更新2026-12-02、一次、自己申告）：<https://uvik.net/blog/spec-driven-development-benchmark/>
- Spec-Driven Development as Prescribed and as Practiced（v5は2026-11-16、一次・概要）：<https://arxiv.org/abs/2608.25202>
- Spec Kit `clarify` のテンプレート（mainのファイル、日付なし、一次）：<https://raw.githubusercontent.com/github/spec-kit/main/templates/commands/clarify.md>
- Kiro specs（日付なし、一次）：<https://kiro.dev/docs/specs/>
- Stop prompting Claude Code, let it interview you（VelvetShark、2026-01-02、二次）：<https://velvetshark.com/stop-prompting-claude-code-let-it-interview-you>
