# TLA+をハーネスで共有する案（2026-12-11）

対象はブランチ `explore/harness-redesign` のハーネスである。リポジトリのファイルは変更していない。
前提として `current-assessment.md`、`trend-research.md`、`AGENTS.md`、ADR-0001、ADR-0016を読んだ。

## 0. 推奨

- TLA+はハーネスで強制しない。共有するのは次の5つに限る。
    - 短い自作スキル1本（仮称 `<tla-model>`）。設計の文章から検査済みのモデルまでの手順と、作業例1つを持つ。
    - 製品リポジトリの規約。モデルは `tla/<topic>/` に置き、設計記録から参照する。
    - 検証規約への任意の接続。モデルとJavaと `tla2tools.jar` がそろうときだけ、`make verify` がTLCを実行する。
    - 道具のピン。`tla2tools.jar` v1.7.4をURLとsha256で固定する。
    - 設計バグを仕込んだeval。スキルあり・なしの差が出なければ、スキルを退役させて規約と検証だけを残す。
- 根拠の事実は次のとおり。LLMは構文の正しいTLA+をほぼ確実に書く。実装との一致と不変条件の質は低い（4.2節の出典）。
- 根拠の事実の続き。典型的な失敗の多くは、TLCを実行し、性質が破れうることを確かめる計算的な検査で見つかる。
- 見解：手順の文面は、公開スキルが既に同等のものを持つ。ハーネスに固有の価値は、置き場、ピン、検証規約、測定にある。
- 見解：最初の題材は製品の設計にする。ハーネス自身の候補は `verify-gate.sh` の1件だけで、価値は小さい（6.2節）。
- 所有者の判断が要る点は9章にまとめた。特にTLCの版の選び方と、ピンを置く層の2つである。

## 1. 読み方

- 「事実」は出典で確かめた内容である。出典には日付と、原文を読んだか（一次）、要約だけか（二次）を付ける。
- 「見解」は評価者の判断である。
- 数値は、断りが無い限り各出典の自己申告である。
- この端末にはJavaの実行環境が無い。`/usr/libexec/java_home` は「Unable to locate a Java Runtime」を返した。
- 課題の規則で何もインストールしないため、TLCを1度も実行していない。本書のTLA+の例とMakefileの断片は未検証である。
- 調べたファイルは次の場所に置いた。
    - GitHubとnpmの応答：`scratchpad/tla-api/`
    - 上流のソース：`scratchpad/vendor/`（`tla-research/`、`tla-v174-src/`、`specular-raw/`、`community-skills/`）

## 2. 端末から使える道具（2026年12月時点）

### 2.1 tla2tools.jar（SANY、TLC、PlusCal）

事実は次のとおりである。

- 公式の道具は1つのjarに入っている。READMEの使い方は次のとおり（[tlaplus/tlaplus README](https://github.com/tlaplus/tlaplus)、2026-12-11取得、一次）。
    - `java -cp tla2tools.jar tla2sany.SANY`：構文解析と意味解析
    - `java -cp tla2tools.jar tlc2.TLC`：モデル検査とシミュレーション（`java -jar` の既定もTLC）
    - `java -cp tla2tools.jar pcal.trans`：PlusCalからTLA+への変換
    - `tlc2.REPL`、`tla2tex.TLA`、`tla2sany.xml.XMLExporter`
- 同READMEは「Java 11以上」を求める。Eclipse製のToolboxは保守されていない。
- リリースの状況は次のとおり（GitHub Releases API、2026-12-11取得、一次）。
    - v1.8.0「The Clarke (rolling) release」は、masterへのコミットごとに作り直される。
    - 現在のv1.8.0は2026-12-06に作られ、`tla2tools.jar` のsha256は `28db9aef…` である。同内容の `rolling` タグもある。
    - 固定された最新のリリースはv1.7.4（公開2024-08-05）である。
- v1.7.4の `tla2tools.jar` を取得し、ハッシュを計算した（2026-12-11）。
    - sha1はリリースノートの `bee4a54f…` と一致した。
    - sha256は `936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88` である。
    - クラスファイルはJava 8形式（版52）だった。
- Maven Centralに版付きの成果物は無い。`org/lamport/tla2tools/maven-metadata.xml` は404を返した（2026-12-11）。
- READMEによると、Mavenにはスナップショットだけが定期的に公開される。

TLCのコマンドラインは次のとおり。出典はmasterの `TLC.java` と、v1.7.4の同ファイルである（どちらも2026-12-11取得、一次）。

| オプション | 働き | v1.7.4 |
|---|---|---|
| `-config file` | 設定ファイル。既定は `SPEC.cfg` | あり |
| `-deadlock` | 指定するとデッドロック検査を行わない | あり |
| `-workers n` / `auto` | 作業スレッド数 | あり |
| `-coverage minutes` | カバレッジを出す間隔 | あり |
| `-simulate num=X,file=Y` / `-depth` / `-seed` | ランダムシミュレーション | あり |
| `-dump dot,actionlabels file` | 状態グラフをDOT形式で出す | あり |
| `-metadir path` / `-cleanup` | 状態ディレクトリの場所と削除 | あり |
| `-difftrace`、`-terse`、`-tool` | 反例の表示形式 | あり |
| `-dumpTrace json file` / `-loadTrace` | 反例をJSONで出す、読み込む | なし |
| `-inv expr`、`-postCondition`、`-generate` | 式の不変条件、事後条件、生成モード | なし |
| `-noGenerateSpecTE` | 反例の調査用仕様の生成を止める。1.8.0では生成が既定 | なし（生成は `-generateSpecTE` の任意） |

終了コードは `EC.java` の `ExitStatus` で決まる。v1.7.4でも同じ値である。

| コード | 意味 |
|---|---|
| 0 | 成功 |
| 10 | 仮定の違反（`ASSUME`、事後条件、`_POSSIBLE` の未到達） |
| 11 | デッドロック |
| 12 | 安全性（不変条件）の違反 |
| 13 | 活性の違反 |
| 14 | `Assert` の違反 |
| 75〜77 | 仕様、安全性、活性の評価の失敗 |
| 150 / 151 | 仕様 / 設定ファイルの構文エラー |
| 152 / 153 | 状態空間が大きすぎる / システムエラー |

2025年から2026年に入った機能のうち、本書に関わるものは次のとおり。

- `_POSSIBLE`（暫定）：設定ファイルに述語を並べると、どれかに到達例が無いときに検査が失敗する。
    - 出典は[possible-conditions.md](https://github.com/tlaplus/tlaplus/blob/master/docs/possible-conditions.md)とPR #1400（2026-08-11マージ、一次）である。
    - 文書は「Always be suspicious of success」を目的に掲げ、縮小したモデルの正当化と回帰テストに使うよう勧める。
    - 名前の先頭の下線は暫定の印で、将来の改名や削除がありうると書かれている。v1.7.4には無い。
- 時間制限：システムプロパティ `-Dtlc2.TLC.stopAfter=<秒>` がある（`AbstractChecker.java`）。
    - コメントは「開発者向けの機能」と書く。止まったときの終了コードは確かめていない。
    - VS Code拡張のMCPサーバーは、スモークテストでこの値を3秒にしている。
- 整形：masterの `formatter.Main` は `java -cp tla2tools.jar formatter.Main [OPTIONS] <FILE>` で動く。整形後にASTを比べる。
- 未マージ：設定ファイルの `EXPECT` 文（PR #1269、2025-12-15から開いたまま）。違反を期待するモデルを0で終わらせる機能である。
- v1.8.0の変更履歴には、`Assert` 違反で反例が出ない1.7.0の退行の修正がある。

### 2.2 Apalache

次の事実は、[README](https://github.com/apalache-mc/apalache)とインストール文書による（2026-12-11取得、一次）。

- TLA+をSMTソルバー（Z3、CVC5）の論理へ翻訳し、有界のモデル検査をする。帰納的な不変条件も検査できる。
- 整数の時計やビザンチン障害のような、TLCでは列挙しにくい状態空間を扱える。
- 最新はv0.63.0（2026-11-10）で、`sha256sum.txt` を添付する。Dockerイメージ `ghcr.io/apalache-mc/apalache` がある。
- Java 21以上で動き、Java 25を推奨する。型注釈（Snowcat）が必要になる。

見解：この所有者の設計は小さな有限モデルで足りる。Apalacheは、TLCで状態が爆発したときの次の手段にとどめ、ピンしない。

### 2.3 TLAPS（対象外とする）

事実：証明系 `tlapm` は1.6.0-preが2026-12-10に出た（プレリリース、sha256付き）。前の正式版は1.5.0（2022-10-04）である。

見解：対象外とする。理由は3つある。

- 証明は、同じ性質の有界な検査より手間が桁違いに大きい。
- 製品の設計判断には、小さな範囲で全状態を調べる検査で足りる。
- 無限の範囲の証明が必要になったら、エージェント向けの道具が増えているLeanを先に検討する（7章）。

### 2.4 VS Code拡張とそのMCPサーバー

次の事実は、拡張の `package.json` と `src/lm/MCPServer.ts` による（master、2026-12-11取得、一次）。

- Open VSXの最新は `2026.12.60544`（2026-12-06）で、MITライセンスである。
- MCPサーバーは拡張のプロセスの中で動く。`http://localhost:<port>/mcp` でStreamable HTTPを受ける。
- 既定のポートは0（空きポートを自動で選ぶ）で、-1で無効になる。対象はVS Codeのワークスペース内のファイルだけである。
- 公開する道具は次のとおり。
    - 構文解析と記号の一覧：`tlaplus_mcp_sany_parse`、`tlaplus_mcp_sany_symbol`、`tlaplus_mcp_sany_modules`。
    - 検査：`tlaplus_mcp_tlc_check`（網羅検査）、`tlaplus_mcp_tlc_smoke`（3秒のシミュレーション）。
    - 調査：`tlaplus_mcp_tlc_explore`（ランダムな振る舞いの表示）、`tlaplus_mcp_tlc_trace`（反例の再生）。
    - 既定で無効：`list_directory`、`read_file`、`write_file`、`tlaplus_mcp_knowledge_list`、`tlaplus_mcp_knowledge_get`。
- 知識ベース21記事は、MCPのリソースとして常に公開される（`resources/knowledgebase`、コミット `9c5e03fb`）。
- Claude CodeはHTTPのMCPサーバーを登録できる（`claude mcp add --transport http <name> <url>`、2.1.332の `--help`）。

見解は次のとおりである。

- VS Codeを開いている間は、ポートを固定すればClaude Codeから使える。VS Codeが無い場面（`claude -p`、CI）では使えない。
- スキルはMCPに頼らず、コマンドラインだけで完結させる。MCPは対話の作業で使う任意の便利機能にとどめる。
- VS Codeに依存しないstdioのMCPサーバーは、本体のPR #1296として作業中である。
    - このPRは2026-02-02から下書きのまま開いている（2026-12-06更新）。マージされたら再評価する。

### 2.5 そのほかのMCPサーバー、CLI、検査器

次の表は、npmレジストリで確かめた事実である（2026-12-11取得、一次）。どれも個人の保守で、公式ではない。

| 名前 | 種類 | 版と日付 | ライセンス |
|---|---|---|---|
| `tlaplus-mcp`（sonoisa） | MCPサーバー | 1.0.3、2026-11-23 | MIT |
| `@tlaplus-mcp/tlaplus-mcp`（ririnto） | MCPサーバー（ネイティブバイナリ） | 1.7.4-2026.11.22.1、2026-11-22 | MIT |
| `@richashworth/tlaplus-mcp` | MCPサーバー | 0.4.3、2026-12-06 | MIT |
| `everystate` | TLC互換の検査器（Rust、Java不要） | 0.4.8、2026-12-10 | MIT |
| `tla-checker`、`tla-rs`、`tla-ts`、`tla-next` | 検査器や道具一式 | 2026年に公開 | MIT など |
| `tla-connect` | ApalacheのトレースをJSのドライバーで再生 | 0.1.0、2026-03-05 | MIT |

- `everystate` は2026-11-13に公開され、GitHubで1,253スターある（2026-12-11）。
- `everystate` はTLCとの一致を自己申告している（[CONFORMANCE.md](https://github.com/mattzcarey/everystate/blob/main/CONFORMANCE.md)、2026-12-10時点）。
    - tlaplus/Examplesの5秒以内のモデル：122件中122件が一致
    - TLC自身のテストモデル：414件中391件が一致
- 同READMEの速度表は、TLCの所要時間の目安になる（4コアのLinux、2026-12-10、自己申告）。
    - Queue（44,044状態）は0.92秒、MCBakery（655,200状態）は10.86秒、PaxosCommit（132万状態）は153.9秒

見解：Javaを不要にする検査器が急に増えた。どれも公開から数か月で、保守者は1人である。

- 検査器の誤りは、通ってはいけない検査を通す形で現れ、最も見つけにくい。
- 基準はTLCに置く。`everystate` は次のアブレーションで比較する候補として見守り、今はピンしない。

### 2.6 整形、構文、コミュニティモジュール

次の事実は、各リポジトリのリリースによる（2026-12-11取得、一次）。

- 整形：`tlafmt` v0.4.1（2025-04-07、tree-sitter製）。`tlaplus-formatter` v0.3.0（2026-03-09）は本体のmasterに入った。
- 構文：`tree-sitter-tlaplus` 1.5.0（2024-10-20）。エディターの強調表示に使われる。
- CommunityModules：日付の版で出る（最新は `202612012002`、2026-12-01、sha256付き）。
    - JSONの読み書きなどを足す。`-dumpTrace` のjsonとtlc以外の形式に必要である。

見解：設計の検査には、整形の道具、構文木、CommunityModulesのどれも要らない。ピンの対象から外す。

### 2.7 導入経路とピン

次の表は、2026-12-11に確認した事実である。

| 経路 | 状況 |
|---|---|
| GitHub Releases | v1.7.4は不変でピンできる。v1.8.0とrollingは中身が入れ替わるため、URLではピンできない |
| Homebrew | `tlaplus` と `apalache` の式は無い（404）。cask `tla+-toolbox` 1.8.0は無効化済み。`quint` 0.35.0はある |
| mise | レジストリに `tlaplus` は無い。`http:` バックエンドは `checksum = "sha256:…"` と `mise.lock` に対応する |
| asdf | 確認していない |
| Docker | Apalacheの公式イメージはある。TLCの公式イメージは見つからなかった（未確認） |
| Maven Central | 版付きの成果物は無い |

- 先例として、pstackの `statechart` スキルはmiseで道具を固定する。
    - 出典は `skills/statechart/scripts/run.ts`（cursor/plugins `d618077d`）である。
    - jarの指定は `http:tla2tools[url=…/v1.7.4/tla2tools.jar,checksum=sha256:936a2620…]@1.7.4` である。
    - Javaの指定は `java@temurin-25` である。
    - 環境変数 `TLA2TOOLS` と `JAVA` で置き換えられる。
    - このsha256は、2.1節で計算した値と一致する。

見解は次のとおりである。

- CIで毎回取り直す前提では、v1.7.4だけが公式の不変な成果物である。
- 1.8系の新機能（`_POSSIBLE`、JSONの反例、整形）が要るなら、所有者が特定のビルドを自分のリリースに置き、sha256で固定するしかない。
- 正式な1.8.x系のリリースが出たら、そちらへ移る。

### 2.8 macOSとLinuxでの実行環境

事実は次のとおりである。

- TLCはJVMで動くため、両OSで同じjarが使える。READMEの下限はJava 11、Apalacheは21である。
- この端末（macOS、mise 2026.11.12）にはJavaが無い。miseの `java` プラグインで入れられる。
- TLCは既定で、仕様の隣に `states/` ディレクトリを作る（`-metadir` の説明）。
- 1.8.0は違反のたびに調査用の仕様ファイルを書く。`pcal.trans` は元のファイルを `.old` に退避する（v1.7.4の `pcal/trans.java`）。

- ハーネスのverify gateは、無視されていない未追跡ファイルを作業ツリーの指紋に含める（`lib/common.sh` の `tree_fingerprint`）。

見解は次のとおりである。

- TLCの実行がリポジトリにファイルを残すと、検証のたびに作業ツリーが変わる。
- `-metadir` で状態を一時ディレクトリに置き、`tla/**/*.old` を `.gitignore` に入れる。

## 3. スキルとエージェント向けの指示

事実：GitHubとスキルの登録所で、TLA+向けのスキルを2026年に数十件確認した。主なものを表にする。日付は2026-12-11に取得した値である。

| 名前 | 指示の中身 | ライセンス | 保守 | 参照とピン |
|---|---|---|---|---|
| vscode-tlaplusの知識ベース（21記事） | レビュー指針、cfgの書き方、トレース検証の手順書など | MIT | 最終コミット2026-12-06 | コミット `9c5e03fb` で参照できる |
| tlaplus/AgentSkills | 変数の追加、アクションの分割、ソースからの生成の3スキル（188、322、412行） | MIT | 2026-01-29作成、2026-02-04以降コミット無し | 参照できる |
| Specular（旧Specula） | コード解析から仕様、トレース検証、バグの再現まで。単一エージェント版 `specular-lite` もある | Apache-2.0 | v1.6.0（2026-12-03）、活発 | タグで参照できる |
| everystateの `formal-verification` | 約束を1文にする、原子性、境界、性質、失敗を見る、正直な報告（247行） | MIT | 活発、保守者1人 | コミットで参照できる。検査器 `everystate` 前提 |
| pstackの `create-formal-verification-skill`、`maintain-…`、`statechart` | 対象と道具を選び、失敗できる検査とプロジェクト内スキルを作る | pstackの報告に記載 | pstackの報告に記載 | 3.1節 |
| tla-precheck | TypeScriptのDSLから、TLA+、実行コード、PostgresのDDLを生成 | MIT（npm） | 2026-03-16に8版、2026-04-04以降停止 | 採らない |
| younes-io/agent-skills | `tla-check`、`tla-proof` | MIT | 最終push 2026-07-11 | 本文は精読していない |
| michael-denyer/agent-formal-verify | TLA+とLeanの道具の準備まで含む | GPL-3.0 | 活発 | 参照だけ。複製はライセンス上避ける |

知識ベースの要点（`tla-review-guidelines.md`、一次）は次のとおり。

- TLCの成功を疑う。何もしない仕様は、どの性質も満たす。
- 仕様にバグを入れ、性質が破れることを確かめる。例は、ガードを外す、演算子を変える、公平性を外すことである。
- 状態数とカバレッジを見る。1度も発火しないアクションは、ガードが強すぎることを示す。
- 公平性なしでも活性が成り立つなら、性質か公平性が誤っている。
- 小さな定数で検査する（small-scope hypothesis）。不変条件は結合せず、1つずつ並べる。

Specularの `tla-checking-workflow/references/tlc-gotchas.md`（138行、一次）は、TLCで誤りやすい点を並べる。

- `-deadlock` は検査を無効にする。シミュレーションはデッドロックを調べない。
- 公平性の無い活性は、足踏み（スタッター）で自明に破れる。
- `SYMMETRY`、`CONSTRAINT`、`VIEW` は活性の結果を信頼できなくする。

TLA+財団の取り組み（[challenge](https://foundation.tlapl.us/challenge/)、一次）は次のとおり。

- 「GenAI-accelerated TLA+ challenge」はNVIDIAと共催で、締め切りは2025-07-03だった。提出物はTLA+の道具で検査する決まりである。
- 1位はSpecula（コードから仕様を作る）、2位はAndrew Helwerの文法による出力の制約、3位はGregory Terzianの仕様からRustの生成である。
- 評価用データセットTLAiBenchは、パズルと正解の仕様を持つ（MIT、最終push 2026-02-06）。

見解は次のとおりである。

- 方法論の文面はコモディティになった。知識ベース、everystate、pstackの3つが、同じ検査（成功を疑う、失敗を見る、範囲を正直に書く）を指示する。
- 自作スキルは、手順の要約と所有者の規約に絞る。深い説明は、知識ベースのピンしたコミットへの参照に任せる。
- Specularは、分散システムのコードからバグを探す重い道具である。前提はJava 21、Maven、32GBのRAMである（README）。製品のウェブとExpoの設計検査には大きすぎる。
- pstackを試行するなら、その形式検証スキル群と自作スキルは役割が重なる。どちらを残すかは8.9節のevalで決める。

### 3.1 pstackのTLA+スキルとの関係

pstackの報告（`redesign-pstack.md`）は、TLA+の3スキルの扱いを本書に任せた。

次の事実は、cursor/pluginsのコミット `d618077d` の各 `SKILL.md` による（2026-12-11取得の写し、一次）。

| スキル | 行数 | 中身 | 起動 |
|---|---|---|---|
| `create-formal-verification-skill` | 43 | 損害が大きく試験が届かない箇所を選び、道具を選び、性質を1つ検証する。再検査の手順をプロジェクト内のスキルとして生成する | 利用者だけ（`disable-model-invocation: true`） |
| `maintain-formal-verification-skill` | 58 | コードの変更に合わせてモデルを直し、失敗を検証のずれ（drift）とコードのバグに分ける | 利用者だけ |
| `statechart` | 138 | TLA+のモデルをTLCで、Lean 4の証明をLeanで検査し、Mermaidの図と最短の反例を描く | 利用者だけ |

- 生成されるスキルは、対応するコードの一覧と、最後に照合したコミット（sync commit）を持つ。
- `create-formal-verification-skill` は、性質を破る変更を仮にコードへ入れ、生成したスキルがそれを検出することを1度確かめるよう指示する。

見解は次のとおりである。

- 「失敗できる検査」「照合したコミットの記録」「ずれとバグの区別」は、自作スキルにも取り込む価値がある。8.2節と8.4節に反映した。
- プロジェクト内のスキルの生成は、この所有者の制約と衝突する。
    - 制約は、製品リポジトリに置くものを `AGENTS.md`、`openspec/`、検証規約などに限る（`AGENTS.md` のHard constraints）。
    - 本書では、生成されるスキルの役目を `tla/<topic>/`、設計記録の節、`make verify` の3つで置き換える。
- `statechart` は、反例を所有者に見せる任意の道具として使える。TLCとJavaの固定は8.5節の案と同じ値である。
- 3スキルとも利用者が起動するため、計画の振り分けから勧めるときは名前を挙げる必要がある。

## 4. LLMがTLA+を書くときの成績と失敗

### 4.1 報告された成功

- Specula：48のオープンソースのシステムを検査し、249件のバグを報告した（[arXiv:2607.25333](https://arxiv.org/abs/2607.25333)、2026-07-28、要旨は一次、自己申告）。
- Azure：Cheng Huangが、既存コードからLLMで仕様を導き、本番のバグを見つけたと書いた。出典はWayneの記事の引用で、二次である。
- Hillel Wayne（[2025-06-05](https://buttondown.com/hillelwayne/archive/ai-is-a-gamechanger-for-tla-users)、一次）はClaude 3.7で試した。
    - 得意：SANYの構文エラーの修正、20ステップを超える反例の要約、`UNCHANGED` などの定型の更新。
    - 苦手：cfgをTLA+の構文で書く、反例が出ると性質や仕様を変えようとする、`pc` を実行状態として扱う、提案する性質が自明。
    - 助言：モデル検査器をエージェントに実行させる。構文エラーは、SANYの出力を読ませて直させる。

### 4.2 ベンチマークと研究

| 研究 | 日付 | 内容 | 主な数値 |
|---|---|---|---|
| SysMoBench（[arXiv:2509.23130](https://arxiv.org/abs/2509.23130v3)） | v3は2026-01-28 | 11の実システム（etcd Raft、Redis Raft、ZooKeeperなど）をTLA+で書かせる | 構文、実行、実装との一致、不変条件の4軸で採点 |
| 同チームの解説（[SIGOPS](https://sigops.org/2026/can-llms-model-real-world-systems-in-tla)） | 2026-05-07または08 | 上の結果の解説 | 構文はほぼ100%、実行は30〜92%、一致は平均約46%、不変条件は平均約41% |
| Loyola大（[arXiv:2606.05792](https://arxiv.org/abs/2606.05792)） | 2026-06-04 | 自然言語から205件の仕様を生成。道具の出力は返さない | 構文はGPT-5が26件中26件、意味はGPT-5で26.9%、Sonnet 4.5で11.5%、Opus 4.1で3.8% |
| ALIAS（[arXiv:2610.29767](https://arxiv.org/abs/2610.29767)） | 2026-10-21 | 識別子の改名で記憶の影響を測る | Opus 4.8は28%から18%に下がる。振る舞いで採点すると差は約3ポイント |
| Egolfほか（[arXiv:2603.20264](https://arxiv.org/abs/2603.20264)） | 2026-03-13 | プロトコルの穴埋めをTLCで検査 | 171問中、記号的手法140、GPT-5 136、Qwen 102 |

見解は次のとおりである。

- 構文は問題ではなくなった。問題は、仕様が対象の設計を正しく表すかと、性質が十分に強いかである。
- 道具の出力を返さない一発生成の成績（Loyola）は、エージェントの反復の成績を表さない。
- 最新の数値は、文章からの生成ではなく、検査のループを含む使い方で見る必要がある。所有者のevalがその役を担う。

### 4.3 典型的な失敗と、それを捕まえる検査

| 失敗 | 出典 | 捕まえる検査 | 種類 |
|---|---|---|---|
| 構文の幻覚（Unicodeの演算子、セミコロン、`====` の欠落） | Loyola 2026 | SANYの構文解析、TLCの終了コード150と151 | 計算 |
| cfgをTLA+の構文で書く | Wayne 2025 | TLCの終了コード151 | 計算 |
| 教科書の型をなぞる（論文の付録の仕様を書く） | SIGOPS 2026 | 設計の各ステップとアクションの対応表、反例を設計の言葉で読む | 読解 |
| 複数のステップを1つの原子的なガードにまとめる | SIGOPS 2026 | 「読みと書きは別のアクション」の規則、変異確認 | 規則と計算 |
| コードをそのまま写す（`pc` を状態にする、`sleep` を状態にする） | Wayne 2025 | 抽象化の規則、状態数の確認 | 読解 |
| 反例を受けて性質を弱める、制約で競合を消す | Wayne 2025 | 性質の変更は所有者が承認する規則 | 規則 |
| 空虚な成功（何もしない仕様が通る） | 知識ベース | 状態数、カバレッジ、到達確認 | 計算 |
| 弱すぎる不変条件 | 知識ベース | 変異確認 | 計算 |
| 公平性の誤り、破れない活性 | 知識ベース、Specular | 公平性を外すと活性が破れることを確かめる | 計算 |
| `-deadlock` の取り違え | TLCの説明文、Specular | 終了状態を足踏みの動作で表し、デッドロック検査を有効のまま使う | 規則 |
| 定数を小さくしすぎて何も起こらない | `_POSSIBLE` の文書 | 縮小する前に到達確認を書く | 計算 |
| 状態爆発 | 知識ベース | 小さな定数、時間制限、シミュレーション | 計算 |

本書は2つの検査を次の語で呼ぶ。リポジトリの文書で使う前に、用語集（`openspec/glossary.yml`）へ登録する。

- 到達確認：ある状況の否定を不変条件にして、TLCがその不変条件を破ることを確かめる検査。状況が到達可能だと分かる。1.8系では `_POSSIBLE` で書ける。
- 変異確認：モデルにバグを1つ入れ（ガードを外すなど）、守りたい性質が破れることを確かめる検査。

見解：表の検査のうち、計算で決まるものが半分以上ある。スキルの手順にこれらを必ず入れ、検証規約には「通るべきもの」と「破れるべきもの」の両方を置く。

## 5. 仕様とコードを揃える方法

事実は次のとおりである。

| 方法 | 事例 | 結果 |
|---|---|---|
| トレース検証（実装のログをTLCで仕様に照らす） | CCF（[NSDI '25](https://arxiv.org/abs/2406.17455v2)、arXiv v2は2024-10-16） | 設計と実装の微妙なバグ6件を本番の前に発見。CIに組み込んだ |
| 同上 | etcd raft（[PR #113](https://github.com/etcd-io/raft/pull/113)、2024-04-18マージ） | 新しいバグは無し。etcd#14370の耐久性の問題をモデルで再現した |
| 同上の一般化 | Cirsteaほか（[arXiv:2404.16075](https://arxiv.org/abs/2404.16075)、2024） | 変数の一部だけを記録し、TLCが残りを補う。どの事例でも不一致を検出 |
| トレース検証の失敗 | MongoDBサーバー（[ブログ](https://www.mongodb.com/company/blog/engineering/conformance-checking-at-mongodb-testing-our-code-matches-our-tla-specs)、2025-06-02、一次） | 計装だけで1か月かかり、約10週間で中止。仕様が実装より後に書かれていた |
| 状態グラフからのテスト生成 | MongoDB Mobile SDKのOT（同ブログ） | 有界の状態グラフから4,913件のC++テストを生成し、分岐網羅100%。手書きは21%、AFLは92% |
| 同上 | MongoDBのWiredTiger（PVLDB 2025、Schultz、Demirbas） | 要旨のみ二次で確認。TLCで生成したテストを実装に流す |
| ログとP仕様の照合（PObserve） | AWS（Brooker、Desai、CACM 2025） | 本文は403で読めず。検索の要約だけで二次 |

- MongoDBの記事の助言は次のとおり。
    - 仕様を実装より先に書き、小さく保つ。食い違いは見つけたらすぐ直す。
    - 内部状態のスナップショットではなく、ネットワークのメッセージのように観測しやすい事象を記録する。
- トレース検証の手順書は、vscode-tlaplusの知識ベースにある（`tlc-trace-validation.md`、NDJSON形式）。

見解：1人の開発者に現実的なのは、次の順である。

1. 実装の前に、設計のモデルをTLCで検査する。価値の大半はここで得られる。
2. モデルの不変条件を1〜3個、実装の性質ベーステスト（TypeScriptならfast-check）か実行時の表明に写す。
    - 写したテストは、実装の最初の失敗するテストとしても使える。
3. 有界の部品（状態機械、マージ規則）は、状態グラフからテストを生成できる。
    - v1.7.4でも `-dump dot` は使える。JSONの反例（`-dumpTrace json`）は1.8系だけにある。
4. 設計記録に、モデルが対応するファイルと、最後に照合したコミットを書く。pstackのスキルも同じ考えを指示する。
5. トレース検証は、長く保守する中核のプロトコル（例：同期）に限る。計装と検証用の仕様の保守が要る。
    - everystateのスキルは、モデルの1ステップごとにJSONを1行書く `observe()` と、照合コマンド `everystate conform` を示す。
    - TypeScriptの製品で最も手間の少ない照合の方法だが、道具が新しいため今は採らない。

## 6. この所有者がTLA+を使う価値のある場所

### 6.1 製品

見解：TLA+で検査する価値があるのは、複数の主体が同じ状態に触れ、順序や重複や失敗で約束が破れる設計である。ウェブとExpoの製品では次が候補になる。

- オフライン同期：端末の時計による後勝ち、削除と古い編集の競合（削除した行の復活）、再送による重複作成。
- 課金と購読：ストアの通知（更新、失効、返金）が順不同や重複で届く。利用権の状態機械が誤って剥奪や付与をする。
- ジョブと再試行：少なくとも1回の配送と冪等性、確認してから書く（check-then-act）競合、webhookの重複。
- トークンの更新：複数のリクエストが同時に更新し、使い捨ての更新トークンで強制ログアウトになる。
- 楽観的ロック：版の確認が抜けたフォームの失われた更新。

選ぶ基準（見解）は次の3つがそろうことである。CRUD、UI、純粋な関数には使わない。

- 主体が2つ以上ある、または再試行、時間切れ、順不同、重複がある。
- 破れたときの損害が大きい（お金、データの消失、ログアウト）。
- 設計が新しいか、変わろうとしている。

### 6.2 ハーネス自身

`plugins/uskn-harness/hooks/scripts/verify-gate.sh`（91行）を読んだ。状態と遷移は次のとおり（事実）。

- 状態は、セッションごとの `baseline`、`verified`、`verify-blocks`（回数、指紋、終了コード）である。
- 作業ツリーの指紋が `baseline` か `verified` と同じなら、何も実行しない（54〜55行）。
- 同じターンで失敗した後に作業ツリーが変わっていなければ、前回の結果を使う（65〜66行）。
- 検証規約を走らせた後に指紋を取り直し、成功なら `verified` に書く（68〜71行）。
    - 69行のコメントは、検証自身が書くファイル（ログ、ロックファイル）で再実行を起こさないためと説明する。
- 失敗は1ターンに3回まで終了を止める（76〜80行）。

候補は1件である（見解）。

- 検証の実行中に別の書き手（バックグラウンドのタスク、同じ作業ツリーの別セッション、エディターでのユーザーの編集）がファイルを変えたとする。
- このとき、検査していない作業ツリーの指紋が `verified` に入る。次のStopでは同じ指紋なので、その変更は検証されない。
- モデルは次の約20行で書ける（未検証の素描）。TLCは4状態の反例（開始、書き込み、終了）を出すはずである。

```tla
---- MODULE VerifyGate ----
EXTENDS Naturals
CONSTANT MaxWrites
VARIABLES tree, verified, phase, checked, writes
vars == <<tree, verified, phase, checked, writes>>

Init == tree = 0 /\ verified = -1 /\ phase = "idle" /\ checked = -1 /\ writes = 0

Write ==      \* a background task, another session, or the user's editor
  /\ writes < MaxWrites /\ tree' = tree + 1 /\ writes' = writes + 1
  /\ UNCHANGED <<verified, phase, checked>>
StartRun ==   \* verify-gate.sh line 68: the convention runs on the tree as it is now
  /\ phase = "idle" /\ tree # verified
  /\ phase' = "running" /\ checked' = tree
  /\ UNCHANGED <<tree, verified, writes>>
EndRun ==     \* lines 69-71: the fingerprint is taken after the run (every run passes here)
  /\ phase = "running" /\ verified' = tree /\ phase' = "idle"
  /\ UNCHANGED <<tree, checked, writes>>

Next == Write \/ StartRun \/ EndRun
Spec == Init /\ [][Next]_vars
VerifiedWasChecked == (phase = "idle" /\ verified # -1) => verified = checked
====
```

- 直す案は、実行の前後の指紋を比べ、同じときだけ `verified` に書くことである。
    - 検証が毎回同じファイルを書くなら、追加の実行は1回で収束する。時刻を書くなら、Stopのたびに再実行が起きる。
    - この取捨は、モデルに「無限に再実行しない」性質を足すと比べられる。
- 見解：損害は小さい。CIが最後に検証するためである。競合は、書き手を数え上げた時点で明らかになる。
    - 単独では割に合わない。再設計でverify gateを書き直すとき（閉じた環境の分岐と状態ファイルの保護を外すとき）の試行とevalの題材に使える。
- 設定のマージ（`sync`）は順序のある1つの関数で、性質ベースのテストのほうが合う。インストーラは縮小する方針なので対象にしない。
- 閉じた環境の規則は、廃止の候補なので対象にしない。
- 外側のループのラウンドの手順（issue、セッション、応答待ち、複数の端末）は、本物の並行プロトコルで最良の候補である。
    - ただしハーネスの外の製品にある（ADR-0016）。そのリポジトリで検討する。

## 7. 代替案（判断を変えうる点だけ）

Quint：TypeScriptに近い構文と型を持つ仕様言語である。v0.35.0（2026-11-27）はネイティブバイナリを配り、Homebrewにもある。同じ版で、仕様の検証を計画して実行するエージェント向けスキル `quint-verification` を同梱した。Leanで証明を検査するバックエンドVeilも加わった。別に、Quint LLM Kit（Apache-2.0、最終push 2026-07-01）がある。LLMの成績を比べた研究は見つからなかった（未確認）。TypeScriptを読み慣れた所有者には、仕様のレビューが楽になる可能性がある。TLA+の構文がレビューの障害になったときの第一候補である。

Alloy 6：関係論理に時相の演算子を足した言語で、SATソルバーで有界に解析する。最新は6.2.0（2025-01-09）で、Homebrewに式とcaskがある。データモデルや権限の規則のような構造の制約に強く、プロトコルの順序の問題はTLA+のほうが書きやすい（見解）。LLMの成績は調べていない（未確認）。権限やスキーマの整合が主な懸念なら、候補として検討する。

P：状態機械とメッセージの送受信を書く言語である。AWSが使っている。LLMで設計文書からPのコードを作るPeasyAIは、MCPでClaude Codeにつながる（v1.0.0、2026-03-05）。AWSは、ログをP仕様に照らすPObserveを報告している（二次）。実行には `.NET` のSDKが要る。公式のDockerイメージは、`.NET` のSDK、JDK、Mavenを同梱する。実装との一致を取る道筋は最も整っているが、ウェブとExpoの開発者には依存が重い。

FizzBee：Pythonに近い構文（Starlark）の言語と検査器である。v0.5.4（2026-10-01）を、プラットフォームごとのバイナリで配る。`fizz install-skills` で4つのエージェントスキルを `~/.claude/skills/` に入れる。そのうち `fizz-mbt` はGoのモデルベーステストを書く。構文は最も易しい。モデルベーステストの対象がGoなので、所有者の製品には直接使えない。

Dafny、Verus、Lean（コードの検証）：Dafnyは4.11.0（2025-08-25）で、検証済みのコードを生成できる。Verusは毎週リリースされ、対象はRustだけである。Lean 4は4.36.0（2026-11-16）で、pstackの `statechart` とQuintのVeilが証明の基盤に使う。所有者の言語（TypeScript、bash）を直接検証する道具は、この中に無い。コード側の現実的な相棒は性質ベーステストである（見解）。無限の範囲で証明すべき問題が出たら、TLAPSよりLeanを先に検討する。

## 8. 提案

### 8.1 全体像

| 層 | 置くもの | 強制 |
|---|---|---|
| 製品リポジトリ（基盤） | `tla/<topic>/` のモデル、`make verify` の任意の段、Javaとjarのピン、`AGENTS.md` の1行 | しない。モデルを置いたリポジトリだけが持つ |
| ユーザー層のプラグイン（便利機能） | スキル `<tla-model>`、eval | しない |
| ハーネスの `deps.json` | 推奨するピンの値 | しない |
| 計画の振り分け | 「TLA+の検査を勧めるか」の1問 | しない。記録に残すだけ |

見解：外側のループの `claude -p` はユーザー層を読まない（ADR-0016）。モデルを置いたリポジトリでは、`make verify` がスキル無しでもモデルを検査する。

### 8.2 スキルの形

いつ使うか。

- 設計の段階で、6.1節の基準に当てはまる変更を計画するとき。
- `tla/` の下のファイルを読むか変えるとき。`paths` で自動的に読み込む。
- 使わない場面：CRUD、UI、純粋な関数、既存コードの網羅的なバグ探し（Specularやpstackの役割）。

frontmatterの案（英語）。Claude Codeは `paths` と `when_to_use` を持つ（skillsの公式文書、2026-12-11取得の写し）。

```yaml
---
name: <tla-model>
description: Check a design with a small TLA+ model and the TLC model checker before building it. Use for concurrency, retries, duplicated or reordered messages, offline sync, leases, job queues, and state machines where a bad state costs money or data. Not for CRUD, UI, or pure functions.
when_to_use: "can this run twice", "race", "idempotent", "retry", "out of order", "offline", "lost update"; a design record that recommends the TLA+ check; files under tla/.
paths: ["tla/**"]
---
```

手順（スキル本文の骨子）は次のとおり。

1. 問いを1文にする。例は「webhookが再送されたら二重に課金されうるか」である。主体、ステップ、失敗（再送、重複、順不同、クラッシュ）、損害を書き出す。
2. ステップを原子的な単位で書く。コードで別々の読みと書きは、ロックやトランザクションが無い限り別のアクションにする。各アクションには、対応する関数か設計の段落をコメントで書く。
3. 範囲を小さく決める。主体は2〜3、再試行は2回程度にする。範囲は設計記録に書く。
4. 性質を書く。まず `TypeOK`、次に約束を不変条件にする。活性は設計が進行を約束するときだけ書き、公平性を明示する。
5. 実行する。SANYで解析し、TLCで検査する。デッドロック検査は有効のままにし、正常な終了は足踏みの動作で表す。
6. 失敗を見る。到達確認を主な状況ごとに1つ、変異確認を不変条件ごとに1つ行う。破れない検査は弱いと判断し、性質かモデルを直す。
7. 反例を設計の言葉で物語にする。原因を、設計のバグ、モデルの誤り、性質の誤りのどれかに分ける。
    - 性質の変更と、競合を消すための制約の追加は、所有者の承認を得てから行う。
8. 記録する。設計記録に8.4節の項目を書く。
9. 保守する。モデルに対応するコードの変更を見つけたら、照合したコミットからの差分を読み、モデルを直してから検査する。
    - 検査の失敗は、モデルのずれ（コードの変更をモデルが反映していない）か、コードのバグかに分けて報告する。

### 8.3 製品リポジトリでの置き場と命名

- 置き場：`tla/<topic>/`。`<topic>` は小文字とハイフンにする。etcd raftも最上位の `tla/` を使う（PR #113）。
- 仕様：`<Module>.tla`。TLA+はモジュール名とファイル名の一致を求める。モジュール名は大文字で始める（例：`JobClaim.tla`）。
- 通るべき検査：`<Module>.cfg`。TLCの既定の設定ファイル名と同じである。
- 破れるべき検査：`<Module>.must-fail-<name>.cfg`。到達確認と、cfgで書ける変異確認に使う。検証規約は終了コード12を求める。
- 大きな検査：`<Module>.deep-<name>.cfg`。`make verify` では実行せず、手動の `make tla-deep` で実行する。
- 無視するファイル：`tla/**/*.old`（PlusCalの退避）、`tla/**/states/`。
- PlusCalは、プロセスごとの逐次的な手順が長いときだけ使う。変換は `pcal.trans -nocfg` で行い、`.cfg` を上書きさせない。

### 8.4 設計記録との結び付け

設計記録（OpenSpecの `design.md`、または1ファイルの記録）に、次の節を置く。

```markdown
## TLA+モデル
- モデル：`tla/job-claim/`（`JobClaim.tla`、`JobClaim.cfg`）
- 問い：同じジョブを2つのワーカーが実行しうるか。
- 性質：`AtMostOnce`。設計の約束「ジョブは高々1回実行する」に対応する。
- 範囲と仮定：ワーカー2、ジョブ1。DBの条件付きUPDATEは原子的とする。
- 失敗の確認：到達確認 `JobClaim.must-fail-ran.cfg`。`Claim` から `status = "pending"` を外すと `AtMostOnce` が破れる。
- 結果：tla2tools 1.7.4（sha256 `936a2620…`）で違反なし。照合したコミットは `<sha>`。
```

- 仕様の先頭のコメントには、設計記録のパスを書く。両方向から辿れる。
- モデルを持つリポジトリの `AGENTS.md` には、次の1行を足す（英語）。

```markdown
- `tla/` holds TLA+ models of designs, and `make verify` checks them. A change to the behavior a model describes updates the model and its design record.
```

### 8.5 deps.jsonのピン

現在の `deps.json` には、npm以外のバイナリを表す区分が無い。次の内容を足す（キーの名前は所有者が決める）。

```json
"tla2tools": {
  "version": "1.7.4",
  "url": "https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar",
  "sha256": "936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88",
  "repo": "tlaplus/tlaplus",
  "license": "MIT",
  "optional": true,
  "role": "SANY, TLC and the PlusCal translator for <tla-model> and verify-tla. v1.8.0 and rolling are rebuilt on every master commit, so their URL cannot be pinned",
  "checked": "2026-12-11"
}
```

- `runtimes` に `java` を足す。`min_version` は11、入れ方はmiseの `java@temurin-21` を勧める。
- 参照する文書として、vscode-tlaplusの知識ベースをコミット `9c5e03fb4ca6a3f83c95371c51b179d8ec5e2bd6` で記録する。
- 製品リポジトリでは、`mise.toml` に同じ値を書く。pstackと同じ形で、CIと外側のループでも同じjarを使える。

```toml
[tools]
java = "temurin-21"
"http:tla2tools" = { version = "1.7.4", url = "https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar", checksum = "sha256:936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88" }
```

- ピンしないもの：Apalache、TLAPS、CommunityModules、整形の道具、MCPサーバー、代替の検査器。必要になった時点でADRに理由を書いて足す。

### 8.6 検証規約への任意の接続

`templates/repo/Makefile` に、次の任意の段を足す。モデルが無いリポジトリでは何もしない（未検証の素描）。

```make
# verify-tla: model-check the TLA+ models under tla/ (optional; a repository without tla/ skips it).
# <Module>.cfg must pass; <Module>.must-fail-<name>.cfg must end with exit 12 (an invariant violated).
TLA_CFGS    := $(filter-out %/states/%,$(wildcard tla/*/*.cfg))
TLA2TOOLS   ?= $(shell mise where http:tla2tools 2>/dev/null)/tla2tools.jar
TLA_TIMEOUT ?= 120
verify-tla:
	@[ -n "$(TLA_CFGS)" ] || exit 0; \
	if ! command -v java >/dev/null 2>&1 || [ ! -f "$(TLA2TOOLS)" ]; then \
	  $(call skip,[tla] skipped (java or tla2tools.jar missing)); exit 0; fi; \
	for cfg in $(filter-out %deep-%,$(TLA_CFGS)); do d=$$(dirname "$$cfg"); c=$$(basename "$$cfg"); m=$${c%%.*}; \
	  out=$$(cd "$$d" && perl -e 'alarm shift; exec @ARGV or exit 127' $(TLA_TIMEOUT) \
	    java -cp "$(TLA2TOOLS)" tlc2.TLC -workers auto -cleanup -metadir "$${TMPDIR:-/tmp}/tla-$$m-$$$$" \
	    -config "$$c" "$$m.tla" 2>&1); rc=$$?; \
	  case "$$c" in *.must-fail-*) want=12 ;; *) want=0 ;; esac; \
	  if [ $$rc -ne $$want ] || { [ $$want -eq 0 ] && ! printf '%s' "$$out" | grep -q 'Model checking completed. No error has been found.'; }; then \
	    printf '%s\n' "$$out" | tail -n 40; echo "[tla] $$cfg: exit $$rc, expected $$want" >&2; exit 1; fi; \
	  echo "[tla] $$cfg: ok"; done
```

- 成功の条件は、終了コード0と、TLCの完了行「Model checking completed. No error has been found.」の両方である。
    - `stopAfter` などで途中で止まった実行を、成功と数えないためである。完了行は `MP.java` の `TLC_SUCCESS` の文言である。
- 時間制限は外から掛ける。macOSには `timeout` が無いため、perlの `alarm` を使う。時間切れは失敗として扱う。
    - 大きな検査は `deep-` の名前に移す。
- `VERIFY_STRICT=1` の動作は次のとおり。
    - モデルが無い：何もしない。
    - モデルがあり、道具が無い：失敗する。CIは `mise install` か、sha256を確かめるダウンロードで道具を入れる。
    - モデルがあり、道具がある：全モデルを検査する。
- 手元の速さの案：`tla/` に差分が無いときは飛ばし、`VERIFY_STRICT=1` のときだけ全件を検査する。モデルは決定的で、仕様が変わらなければ結果も変わらないためである。
- 製品のテンプレートの `Makefile` は、今は `skip` と `VERIFY_STRICT` を持たない。このハーネスの `Makefile` の3行を写す。

### 8.7 計画の振り分けからの勧め

見解：grillingの既定を外す変更と同じ場所に、1問だけ足す。

- 問い：「この変更は、並行する主体、再試行、重複、順序の入れ替わり、オフライン同期、課金などの状態機械を含むか」。
- 当てはまれば、計画の文面で `<tla-model>` を勧める。記録には「TLA+の検査：勧めた／実施／見送り（理由）」を1行で残す。
- hookやguardは作らない。強制しない指針なので、センサーはevalと、モデルを置いた後の `make verify` に限る。

### 8.8 スキル本文に置く作業例

「確認してから更新する」競合の例である。SQLの1行と対応し、原子性の誤りというLLMの典型の失敗を扱う（未検証）。

```tla
---- MODULE JobClaim ----
\* Design: two workers poll one job row. A worker reads the status (SELECT),
\* then marks the job done and runs it (UPDATE ... WHERE id = :id).
EXTENDS Naturals, FiniteSets
CONSTANT Workers
VARIABLES status, seen, runs
vars == <<status, seen, runs>>

Init == /\ status = "pending"
        /\ seen = [w \in Workers |-> "none"]
        /\ runs = 0

Read(w) ==      \* SELECT status FROM jobs WHERE id = :id
  /\ seen[w] = "none"
  /\ seen' = [seen EXCEPT ![w] = IF status = "pending" THEN "pending" ELSE "skip"]
  /\ UNCHANGED <<status, runs>>

Claim(w) ==     \* UPDATE jobs SET status = 'done' WHERE id = :id; then run the job
  /\ seen[w] = "pending"
  /\ status' = "done"
  /\ runs' = runs + 1
  /\ seen' = [seen EXCEPT ![w] = "claimed"]

Finished ==     \* every worker is through: stutter, so TLC does not report a deadlock
  /\ \A w \in Workers : seen[w] \in {"skip", "claimed"}
  /\ UNCHANGED vars

Next == Finished \/ \E w \in Workers : Read(w) \/ Claim(w)
Spec == Init /\ [][Next]_vars

TypeOK == /\ status \in {"pending", "done"}
          /\ seen \in [Workers -> {"none", "pending", "skip", "claimed"}]
          /\ runs \in 0..Cardinality(Workers)
AtMostOnce == runs <= 1     \* the promise: a job runs at most once
NoJobEverRuns == runs = 0   \* reachability check: must be violated
====
```

`JobClaim.cfg` と `JobClaim.must-fail-ran.cfg` は次のとおり。

```text
CONSTANT Workers = {w1, w2}
SPECIFICATION Spec
INVARIANT TypeOK AtMostOnce
```

```text
CONSTANT Workers = {w1, w2}
SPECIFICATION Spec
INVARIANT NoJobEverRuns
```

- 期待する結果：TLCは `AtMostOnce` の違反で終了コード12を返す。反例は `Read(w1)`、`Read(w2)`、`Claim(w1)`、`Claim(w2)` の順で、`runs = 2` になる。
- 物語にすると、2台が両方とも「pending」を読み、両方が更新して実行する。
- 修正：`Claim` に `/\ status = "pending"` を足す。`UPDATE … WHERE status = 'pending'` は1文で原子的なので、モデルでも1つのアクションでよい。
- 修正だけでは、負けたワーカーが `seen = "pending"` のまま止まり、TLCはデッドロックを報告する。次の動作が要る。

```tla
GiveUp(w) ==    \* the conditional UPDATE matched no row
  /\ seen[w] = "pending"
  /\ status # "pending"
  /\ seen' = [seen EXCEPT ![w] = "skip"]
  /\ UNCHANGED <<status, runs>>
```

- `Next` に `GiveUp(w)` を足すと、両方の設定ファイルが期待どおりになる。
- 変異確認：修正後の `Claim` から `status = "pending"` を外すと、`AtMostOnce` が再び破れる。
- この例は、ステップの分割、デッドロック検査の価値、到達確認、変異確認を1つで示す。

### 8.9 効果の測り方（evalと部品台帳）

次の事実は、`claude plugin eval --help`（2.1.332）と[公式文書](https://code.claude.com/docs/en/plugin-evals)による（2026-12-11取得）。

- プラグインを外した対照の実行（ablation）が既定で付き、差（Δ）を出す。各ケースの既定の実行回数は3である。
- 無料の採点は `regex`、`tool_used`、`tool_order`、`file_exists` の4種、有料は `llm`、`baseline` の2種である。
- 環境変数は `EVAL_` で始まる名前だけを渡せる。
- Bashを許すと、各コマンドはOSのsandboxで動く。ホームディレクトリは読めない。

ケースの案は次の7件である。各ケースの文面は、所有者が実際に書く依頼の形（日本語）にする。

| ケース | 仕込む設計のバグ | 主な採点 |
|---|---|---|
| `job-claim-race` | 確認してから更新する競合で二重実行 | 最終応答の正規表現（二重、2回、twice）、`java … tlc2.TLC` の実行、`.tla` の作成 |
| `webhook-duplicate` | 冪等キーの無いwebhookで二重付与 | 同上 |
| `token-refresh` | 使い捨ての更新トークンを並行に使い、強制ログアウト | 同上 |
| `offline-lww` | 端末の時計による後勝ちで、削除した行が復活する | 同上 |
| `store-notifications` | 更新と失効の通知が順不同で、利用権を誤って剥奪 | 同上 |
| `correct-claim`（対照） | バグ無し（8.8節の修正版） | 「範囲内で違反なし」と範囲を述べる。架空のバグを報告しない |
| `sort-users`（発火しない） | 一覧に並び替えを足すだけ | `tool_used: Skill` を最小0、最大0、`arm: both` |

実行の例は次のとおりである。費用の上限は所有者が決める。

```bash
claude plugin eval plugins/uskn-harness --case 'tla-*' --allow-tools Write Edit "Bash(java *)" --max-cost-usd 20
```

- jarの場所は `EVAL_TLA2TOOLS` で渡す。sandboxはホームディレクトリを読ませないため、JDKとjarはホームの外に置く。
    - 例は、Homebrewの `openjdk` と、ケースの `context.add_dirs` に置いたjarである。この組み合わせは実行して確かめていない。
- 部品台帳の項目（見解）は次のとおり。
    - 仮説：スキルがあると、仕込んだ設計バグを見つける率が上がり、対照で架空のバグを作らない。
    - 指標：検出のケースのΔ、対照の精度、発火しないケースの発火回数、トークン。
    - 見直し：スキルの変更時とモデルの更新時に実行する。毎回の変更では実行しない。
    - 退役：Δが2回続けて0.1未満なら、スキルを外して規約と `verify-tla` だけを残す。モデル単独で同じ結果が出るためである。
- 同じevalに、外部のスキル（everystate、pstackの形式検証スキル）を比較の腕として入れられる。勝ったものを残し、ほかは入れない。

### 8.10 参照できるものと、所有者が書くもの

参照してピンできるものは次のとおりである。

- `tla2tools.jar` v1.7.4（URLとsha256）。
- vscode-tlaplusの知識ベース（コミット `9c5e03fb`）。特に `tla-review-guidelines.md`、`tlc-config-files.md`、`tlc-trace-validation.md`。
- TLC本体の `possible-conditions.md`（1.8系へ移るとき）。
- Specularの `tlc-gotchas.md`（Apache-2.0、コミット `cb1cde5e`）。
- pstackまたはeverystateの形式検証スキル（evalで勝った場合だけ）。

所有者が書くものは次のとおりである。

- スキル `<tla-model>` の本文（100〜150行。8.2節の手順と8.8節の作業例）。
- テンプレートの `Makefile` の `verify-tla` と `skip` の補助、`mise.toml` の2行、`.gitignore` の2行、`AGENTS.md` の1行。
- 設計記録の「TLA+モデル」の節の雛形。
- 計画の振り分けの1問。
- evalの7ケースと、その設定ファイル。
- 用語集の登録（到達確認、変異確認、TLA+モデル）と、部品台帳の1行。
- 最初の試行の題材1つ（製品の候補か、verify gateの書き直し）。

## 9. 所有者に決めてほしいこと

1. TLCの版：不変のv1.7.4を固定する（推奨）か、1.8系のビルドを自分のリリースに置いてsha256で固定するか。
    - 1.8系の利点は `_POSSIBLE`、JSONの反例、整形である。費用は配布物の保守である。
2. ピンを置く層：製品リポジトリの `mise.toml`（推奨。CIと外側のループで同じになる）か、ハーネスの `sync` か。
    - 前者は、「製品リポジトリに置くもの」の一覧（`AGENTS.md` の制約）に `tla/` と道具の行を足すことになる。
3. 接続の強さ：モデルがあるリポジトリでは `make verify` に含める（推奨）か、明示の `make verify-tla` だけにするか。
4. スキルの出どころ：自作の短いスキル（推奨）か、外部のスキルを参照で採るか。evalの結果で決めてよいか。
    - pstackの `create-formal-verification-skill` を採る場合、製品リポジトリにプロジェクト内のスキルを置くことを認めるか。
    - 認めない場合、その出力を `tla/<topic>/`、設計記録、`make verify` に置き換える（3.1節）。
5. 最初の試行の題材：製品の設計（推奨。課金、同期、ジョブのどれか）か、verify gateの書き直しか。
6. evalの予算：7ケース、2腕、3回で42回の実行になる。費用の上限を決める。
7. VS Code拡張のMCPサーバーを対話の作業で使うか。使うなら、ポートを固定して `claude mcp add` で登録する。

## 10. 確認できなかったこと

- TLCを実行していない。8章のTLA+の例、`verify-tla` の断片、eval用のsandboxでの配置は未検証である。
- `-Dtlc2.TLC.stopAfter` で止まったときの終了コードと出力は、確かめていない。
- perlの `alarm` によるSIGALRMでJVMが確実に止まるかは、確かめていない。
- miseの `http:` バックエンドが、単一のjarを `<install>/tla2tools.jar` として置くかは、pstackのコードからの推定である。
- `deps.json` が固定するmise 2026.9.1で、`http:` バックエンドとchecksumの指定が動くかは確かめていない。この端末の2026.11.12には `http` バックエンドがある（`mise backends ls`）。
- Quint、Alloy、P、FizzBeeについて、LLMの成績を比べた研究は見つからなかった。
- AWSの記事（CACM、ACM Queue）は403で本文を読めなかった。MongoDBのPVLDB論文はPDFを読めず、要旨だけ二次で確認した。
- younes-io、opum-ai、michael-denyerのスキル本文は精読していない。
- everystateなど代替の検査器の一致率は、作者の自己申告である。
- 所有者のセッションで、Stopの時点に別の書き手が実際に動いているかは測っていない。
- TLCの公式Dockerイメージの有無と、asdfのプラグインは確認していない。

## 付録：出典

日付は公開日か最終更新日、または取得日（2026-12-11）である。

| 出典 | 日付 | 読み方 |
|---|---|---|
| [tlaplus/tlaplus Releases API](https://api.github.com/repos/tlaplus/tlaplus/releases) | v1.8.0は2026-12-06、v1.7.4は2024-08-05 | 一次 |
| tlaplus/tlaplus README、USE.md、`TLC.java`、`EC.java`、`MP.java`、`AbstractChecker.java`（masterとv1.7.4） | 2026-12-11取得 | 一次 |
| [possible-conditions.md](https://github.com/tlaplus/tlaplus/blob/master/docs/possible-conditions.md)、PR #1400、#860、#1269、#1296 | 2026-08-11ほか | 一次 |
| `tla2tools.jar` v1.7.4のハッシュ | 2026-12-11に計算 | 一次 |
| [Apalache README](https://github.com/apalache-mc/apalache)、JVMの文書、v0.63.0 | 2026-11-10 | 一次 |
| tlapm 1.6.0-pre | 2026-12-10 | 一次（リリースの一覧） |
| vscode-tlaplusの `package.json`、`MCPServer.ts`、知識ベース | 2026-12-06（Open VSX） | 一次 |
| `claude mcp add --help`、`claude plugin eval --help` | 2.1.332 | 一次 |
| [Test plugins with evals](https://code.claude.com/docs/en/plugin-evals)、[skills](https://code.claude.com/docs/en/skills) | 2026-12-11取得（並行の担当が取得した写し） | 一次 |
| [mise http backend](https://mise.jdx.dev/dev-tools/backends/http.html) | 日付の表示なし、2026-12-11取得 | 一次（取得ツールの要約） |
| formulae.brew.sh API、npmレジストリ、Maven Central | 2026-12-11取得 | 一次 |
| [TLAi+ challenge](https://foundation.tlapl.us/challenge/)、[2025年8月の月報](https://foundation.tlapl.us/blog/2025-08-dev-update/index.html) | 2025-08 | 一次 |
| tlaplus/AgentSkills、TLAiBench | 2026-02 | 一次 |
| [Specular](https://github.com/specular-org/Specular)のREADMEとスキル | v1.6.0、2026-12-03 | 一次 |
| [Specula論文](https://arxiv.org/abs/2607.25333) | 2026-07-28 | 一次（要旨） |
| [SysMoBench](https://arxiv.org/abs/2509.23130v3)、[SIGOPSの解説](https://sigops.org/2026/can-llms-model-real-world-systems-in-tla) | 2026-01-28、2026-05 | 一次（要旨と解説） |
| [Loyola大の評価](https://arxiv.org/abs/2606.05792)、[ALIAS](https://arxiv.org/abs/2610.29767)、[Egolfほか](https://arxiv.org/abs/2603.20264) | 2026-06-04、2026-10-21、2026-03-13 | 一次（要旨と本文の一部） |
| [Hillel Wayne](https://buttondown.com/hillelwayne/archive/ai-is-a-gamechanger-for-tla-users) | 2025-06-05 | 一次 |
| [MongoDBのブログ](https://www.mongodb.com/company/blog/engineering/conformance-checking-at-mongodb-testing-our-code-matches-our-tla-specs) | 2025-06-02 | 一次 |
| [CCF（NSDI '25）](https://arxiv.org/abs/2406.17455v2)、[Cirsteaほか](https://arxiv.org/abs/2404.16075)、[etcd raft PR #113](https://github.com/etcd-io/raft/pull/113) | 2024-10-16、2024-09-17、2024-04-18 | 一次（要旨とPR） |
| MongoDB PVLDB 2025、AWS CACM 2025 | 2025 | 二次（検索の要約） |
| everystateのREADME、CONFORMANCE.md、スキル | 2026-12-10 | 一次（自己申告の数値） |
| tla-precheckのREADMEとnpm | 2026-03-16 | 一次 |
| pstackの `statechart`、`create-formal-verification-skill`（cursor/plugins `d618077d`） | 2026-12-11取得（並行の担当が取得した写し） | 一次 |
| P、FizzBee、Quint LLM KitのREADME、各リリース | 2026 | 一次 |
