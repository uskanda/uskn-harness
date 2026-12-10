# ハーネスの自己改善：手元にある材料と実現性

調査日は2026-12-11である。
対象は `/Users/uskn/Repos/uskn-harness`（ブランチ `explore/harness-redesign`、HEADは `1728c20`）と、この端末である。
リポジトリのファイルは変更していない。評価（`claude plugin eval`）は実行していない。
外の動向は別の調査が扱う。この文書は、手元にある証拠と実現性だけを扱う。

## 0. 読み方

- 事実は、ファイル、コマンドの出力、公式文書で確かめた内容である。出典をその場に書く。
- 見解は、この調査をしたエージェントの判断である。「見解」の見出しの下に書く。
- 確かめられなかった点は「未確認」と書く。
- 公式文書は、code.claude.comのMarkdown版を2026-12-11に取得して読んだ（一次）。ページに更新日の記載は無い。
- `plugin-evals.md` は取得し直し、保存した写しと同一であることを確かめた。
- Claude Codeの版は2.1.332である（`claude --version`、2026-12-11）。
- 他のプロジェクトの会話の内容は読んでいない。transcriptは、このセッションの1ファイルについて、行の種類とキーの名前だけを調べた。
- 新しい語を2つ使う。部品台帳は、指針とセンサーごとに仮説、根拠、最後に効果を確かめた日を記録する表である（合意した方向の6）。
- 事後採点は、評価の実行が終わった後、残した作業場所でコマンドを実行して採点することである。

## 1. 推奨（見解）

1. 自己改善は、提案までを自動にし、採否を所有者が決める形で始める。ループが書くのはブランチ、draftのPR、ラベル付きのissueだけにする。`main`、参照点のcheckout、`~/.claude` には書かない。
2. 最初のループは2つにする。
   - 追随ループ：Claude Codeの版かモデルの既定が変わったとき、ハーネスの部品が不要になったか、形を変えるべきかを調べて提案する。未マージのPR #10（`uskn-cc-catchup`）の設計をほぼそのまま使える。
   - 評価ループ：価値の高い部品に評価ケースを8種類（9件）書く（§5.5）。Claude Codeの版が変わったときと、スキルを変えるPRで実行する。採点は計算を主にし、judgeは短い日本語の文章の規準だけに使う。
3. 追随ループを先にする根拠は履歴にある。初期構築の後の31変更のうち8件が、2回の手動の監査から生まれた。2026-10-23の監査が作った5件のissueのうち4件は、3日以内に実装された（§2.4、§3.1）。
4. 計装は最小から始める。hookごとの判定を1行のJSONLで状態ディレクトリに追記する。内容は記録しない。週1回、手元のtranscriptを集計し、件数だけを出す（§4）。
5. 評価の前に、配布の制約を1つ解く。いまのスキルはユーザー層のsymlinkで配っているので、`claude plugin eval` の実行では読み込まれない（§5.2）。
6. その対策として、評価のときだけプラグインを組み立てるか、スキルをプラグインに移す。6つのスキルが参照点のパスを本文に書いている点も直す。
7. 部品の効果は評価で測る。実作業の信号は、評価を起動するきっかけと、評価ケースの材料に使う。1人の開発では部品ごとの実作業の件数が少なく、件数から効果を判断できない（§7）。
8. 基盤の層（`AGENTS.md` と検証規約）は、`claude plugin eval` では測りにくい。評価の実行は個人とプロジェクトの設定を読み込まず、`AGENTS.md` を読むかは未確認である。
9. 基盤の層は、外側のループと同じ起動方法の `claude -p` を、規約ありと無しで比べて測る（§5.2）。合意した方向の2と6の間にある隙間で、矛盾ではない。設計で埋める。

## 2. 自己保守のための仕組みと、その結末

### 2.1 一覧

| 仕組み | 意図した循環 | 結末 | 教訓（見解） |
|---|---|---|---|
| セッションjournal | hookがtranscriptから骨格を作り、エージェントが決定と次の一手を追記する。次のセッションに直近3件を注入する | 09-05に追加、09-14に端末ローカルへ縮小、09-25に廃止（ADR-0004） | 読む人と使い道を決めない記録は残らない |
| 2026-09-25の監査 | 監査の提案を、所有者が1ラウンドのgrilling（Q3〜Q27）で決める | 同じ日に6つの変更が決まった。監査が見つけたのはそのうち4つ（§3.1） | 手動の監査は提案が多い。センサーの故障は20日見つからなかった |
| Claude Codeへの追随の監査と `uskn-cc-catchup` | 月1回、読み取り専用のOpusが変更履歴と文書を読み、提案をissueにする | 手動の1回（10-23）は5件のissueを作り、4件が実装された。自動化のPR #10は未マージ | 設計は使える。止まったのは採用の段階 |
| `audit` スキル | 実装と別の文脈で、変更をspecsと検証の結果に照らして判定する | 11-21に追加。リポジトリに実行の記録は無い | 判定役を較正する仕組みが無い |
| `audit-writing` | 用語の洗い出し、所有者との用語集づくり、修正、検証 | ユーザーだけが起動する1回きりの作業。実行の記録は無い | 対話が要る一括作業は自動の循環にしにくい |
| `cleanup` | 2時間を超えたClaude Codeのプロセスを止める | 端末の道具で、改善の循環ではない | 評価の対象から外す |
| `onboard-harness` と `onboard-check` | 製品リポジトリに規約のファイルを置くdraftのPRを作る | monolithはマージ済み、uskn75-kbはPRが開いたまま（README） | 製品側の信号はまだ少ない |
| `uskn-harness doctor` | 導入の状態を検査し、問題があれば終了コード1を返す | 手動で実行する。issue #17で、sandboxが動かない端末に `ok` を返した | 道具の有無の検査は、機能の検査の代わりにならない |
| `opus55-prompt-diet` | モデル更新の手引きに合わせ、常時ロードの文を減らす | 文字数とバイト数だけを測った | 振る舞いの前後を測っていない |
| `retire-obsolete-skills` | ネイティブ機能と重なるスキルを外す | 監査で見つけた4スキルを削除した | 追随ループの対象そのもの |
| 依存の更新（`deps.json`） | 意図して更新し、ADRか変更に理由を残す | `updated` は2026-09-25のまま。Claude Codeの版は固定しない | CIが最新のClaude Codeを入れる作りが、変化の検出器として働いた |

### 2.2 セッションjournal

#### 事実

- 意図は、決定的に取り出せる骨格をhookが書き、判断だけをエージェントが追記することだった。
- 出典は `openspec/changes/archive/2026-09-05-session-journal/proposal.md` である。
- 骨格の中身は、メタ、各プロンプトの先頭200字、変更したファイル、コミット、使ったスキルと決めた。ツールの出力とアシスタントの本文は含めない（同じ変更の `grilling.md`、第6ラウンドQ41）。
- 解析は、transcriptのJSONLの `type` と `tool_use` の形に依存していた（同じ変更の `design.md` のContext）。
- 09-14に、GitHubのsessionsリポジトリを削除し、端末ごとのローカルgitにした。端末をまたぐ `recall` は諦めると決めた（`2026-09-14-journal-local-only/grilling.md`、Q4）。
- 09-25に廃止した。決定の記録は `grilling.md`、`design.md`、ADR、コミットにすでに残り、journalはそれと重なった。
- 廃止の出典は `2026-09-26-retire-session-journal/proposal.md` である。
- 同じ変更で、journalの代わりの仕組みは作らないと決めた（`grilling.md`、Q7）。
- 状態ディレクトリは、30日更新の無いセッションを `sync` が消す形になった（ADR-0004の決定6）。

#### 見解

- journalは、何を読み、何を変えるかを決めないまま記録を貯めた。結果として、重複した記録を保守する費用だけが残った。
- 新しい設計では、記録を貯める仕組みを作らない。判断に使う件数（部品ごとの発火、失敗、回避）だけを集計する。
- transcriptの解析は、公式文書が版ごとに変わると書く形式への依存である（§4.3）。journalと同じ保守費用が出る。解析のスクリプトは小さく保ち、形式が変わったら失敗して知らせる作りにする。

### 2.3 2026-09-25の監査

#### 事実

- 2026-09-25に、1回の監査と1回のgrillingから複数の変更が決まった。grillingの質問の番号は変更をまたいで続く。
- 番号の割り当ては次のとおり（各変更の `grilling.md`）。
  - `retire-session-journal` はQ3〜Q7、`retire-obsolete-skills` はQ8〜Q11とQ25である。
  - `opus55-prompt-diet` はQ12〜Q16、`hook-native-features` はQ17〜Q20とQ27である。
  - `deps-real-pinning` はQ21〜Q26である。
- `fix-hook-bugs` も同じ日の監査から生まれた。proposalは「監査で、hook、インストーラ、スキルのfrontmatterに不具合が見つかった」と書く。
- 見つかった不具合には、センサーが黙って通るものが含まれる。
  - `terms-check` は失敗を終了コード0で隠していた（コミット `dd9acf2`）。
  - verify gateは、`stop_hook_active` の後の再試行を検証しなかった（`69e90d4`）。
  - batsの一部は失敗し得ない判定だった（`cc59932`）。
- Claude Codeから無くなった `MultiEdit` を、hookのmatcherが参照していた（`dd5b7cd`）。
- これらのセンサーは09-05か09-06に入り、09-25の監査まで故障が見つからなかった。

#### 見解

- 手動の監査は、改善の提案を最も多く生んだ。所有者は、まとめて出た提案を1ラウンドのgrillingで決めた。まとめて提案し、所有者が一度に決める形は、自動化の出力の形として使える。
- センサーが発火したかの記録があれば、黙って通る故障はもっと早く分かった。§4.2の計装の根拠である。

### 2.4 Claude Codeへの追随の監査と `uskn-cc-catchup`

#### 事実

- issue #5〜#9は、2026-10-23 17:28:18〜17:28:25に作られた。本文の末尾は「Claude Code 2.1.296の時点で調べた」である（`gh issue view 5`、`gh issue view 9`）。
- #5、#6、#7、#9は10-24〜10-26にCOMPLETEDで閉じた。#8は開いたままである（`gh issue list --state all`）。
- 同じ日の17:56に、PR #10「Claude Codeへの追随を月1回調べるuskn-cc-catchupを足す」が作られた。ブランチは `worktree-cc-audit` である。
- PR #10には、コメントとレビューが1つも無い。7週間開いたままである（`gh pr view 10`）。
- 設計はコミット `fc38d06` の `bin/uskn-cc-catchup` と `skills/cc-catchup/SKILL.md` にある。要点は次のとおり。
  - 状態ディレクトリにハーネスの新しいcloneを作り、そこで実行する。
  - 実行は `claude -p --model opus --effort high` である。道具は `Read,Grep,Glob,WebFetch,WebSearch` に限る。
  - 許可は `--permission-mode dontAsk` で、費用の上限は `--max-budget-usd 15` である。
  - `--no-session-persistence` と `--json-schema` も付ける。
  - issueの作成はスクリプトが行う。エージェントは読み取りだけを行う。
  - `not planned` で閉じたissueと、コメントで見送ったissueと同等の提案は、以後出さない。
  - cronが毎日 `run --if-due` を呼び、その月に成功していなければ実行する。失敗は月3回までである。
- スクリプトの問いは日本語の1文である（所有者の言葉づかいに見えるが、手動の監査で同じ文を使ったかは未確認）。「現状の最新のClaude Codeの実装を鑑みて、Claude Code側で十分にケアされており、このハーネスで対応する必要のなくなった、もしくは実装・指針を変えるべき機能があるか調査して」。
- PR #10を採らなかった理由は、記録に無い（未確認）。

#### 見解

- この設計は今回の方向に合う。読み取り専用のエージェントが提案し、スクリプトが書き込み、所有者の却下を次回の入力にする。
- 止まったのは採用の段階である。PR #2（10-03）と#4（10-11）も開いたままである。所有者が提案を読む時間が、採用される提案の数を決めている。
- ループの出力には件数の上限を置き、根拠を本文の先頭に書く。

### 2.5 `audit` スキルと監査役の採点

#### 事実

- `skills/audit/` は2026-11-21に入った（`169cc73`）。forkで動き、`model: opus`、`effort: high` で、判定をJSONで返す（ADR-0016の決定8）。
- その前のループ（`add-loop-run`）のgrillingは、「試験の運用で決める：監査の指摘を人が採点して記録する方法」を後回しにした。
- 採点の仕組みは作られないまま、ループは廃止された（ADR-0016）。
- 11-21より後の変更（`tighten-confined-hook-writes`、`ignore-plugin-bin-warning`）の成果物に、`audit` を実行した記録は無い。セッションの中での実行は未確認である。

#### 見解

- 判定役は、欠陥を仕込んだ変更を評価ケースにすれば較正できる。判定が `fail` になるべきケースと `pass` になるべきケースを数件ずつ置く。
- 採点は、判定のJSONに対する正規表現で計算できる。

### 2.6 `audit-writing`、`cleanup`、`onboard-harness`

#### 事実

- `audit-writing` は2026-09-06の `terminology-guard` で入った。
- 手順は4段である。用語を洗い出し、所有者と対話して用語集を作る。その後で一括して修正し、検証する。
- 2026-09-25から、ユーザーだけが起動する（`opus55-prompt-diet`）。
- `cleanup` はLinuxだけで動き、2時間を超えたClaude Codeのプロセスを止める。管理者の環境だけに配る（`metadata.uskn-environment: admin`）。
- `onboard-harness` は、製品リポジトリにdraftのPRで規約のファイルを置く。READMEによると、monolithはマージ済み、uskn75-kbはPRが開いたままである。

#### 見解

- 3つとも、繰り返して改善する循環を持たない。`audit-writing` と `onboard-harness` は所有者との対話を要し、評価の費用が高い。`cleanup` は端末の保守なので、評価の対象から外す。
- 導入済みの製品リポジトリが1つなので、製品側の信号はまだ少ない。評価の実験台は合成の小さなリポジトリにする。

### 2.7 `doctor`

#### 事実

- `uskn-harness doctor` は、symlink、版、`claude plugin validate`、ユーザー層の設定のずれ、sandboxの依存を検査する。失敗があれば終了コード1を返す（`bin/uskn-harness` の `cmd_doctor`）。
- 定期的に実行する仕組みは無い。手順書は、導入の後に実行するよう書く（`docs/setup-new-machine.md`）。
- issue #17の題は「Ubuntu 26.04でsandboxが動かないのに、doctorがokを返す」である。
- `doctor-probe-nested-userns` は、`bwrap` の中で入れ子のユーザー名前空間を実際に作ってみる検査を足した。

#### 見解

- 道具の有無の検査は、機能の検査の代わりにならない。実際に動かす検査が故障を見つけた。
- スキルの評価も同じである。`SKILL.md` の文字列ではなく、実行の結果を見る。

### 2.8 `opus55-prompt-diet` と `retire-obsolete-skills`

#### 事実

- `opus55-prompt-diet` の契機は、Opus 5とOpus 5.5向けのプロンプトの手引きである（proposalのWhy）。
- 測ったのは量だけである（`design.md` の測定の表）。
  - モデルが読む説明文は、5,194文字から2,350文字になった。
  - `test-driven-development` は333行から203行になった。
  - ユーザー層の `CLAUDE.md` は、3,595バイトから1,750バイトになった。
- 方法論スキルからIron Law、言い訳の表、Red Flagsを消した。消した後に振る舞いが変わったかは測っていない。
- `retire-obsolete-skills` のproposalは「監査で、役目を終えたスキルが4つ見つかった」と書く。`nessun-dorma` は `/goal` に、`using-git-worktrees` はネイティブのworktreeに置き換えた。

#### 見解

- モデル更新への対応は、文の量の削減として行い、振る舞いを測らなかった。アブレーションの最初の対象は、この変更で書き直した2つの方法論スキルである。
- ネイティブ機能との重なりは、変更履歴と文書を読めば見つかる。追随ループの対象そのものである。

### 2.9 依存の更新

#### 事実

- `deps.json` の `updated` は2026-09-25のままである。`deps.json` を変えた最後のコミットは2026-11-23である（`git log -- deps.json`）。
- `_readme` は「Update refs deliberately and record why in an ADR or change.」と書く。
- 更新を知らせる仕組み（DependabotやRenovate）は無い。ワークフローは `verify.yml` だけである。
- forkした2つのスキルの記録は「Diverged from upstream; not re-vendored. Port upstream improvements by hand.」である。上流のスキルのテスト（`test-*.md`）は取り込んでいない（`deps.json` の `forks`）。
- Claude Codeの版は、所有者が固定しないと決めた。決定は「厳密に管理しない。最新版の利用を妨げない。CIは版を指定せずに入れる。問題が起きたらこのリポジトリの更新を検討する」である。
- この決定は、所有者の指示で推奨案から変えたものである（`2026-09-26-deps-real-pinning/grilling.md`、Q26）。
- 2026-12-08に、CIの `claude plugin validate --strict` が新しい警告で失敗した。`ignore-plugin-bin-warning` で直した。

#### 見解

- 依存の更新は、問題が起きたら直す受け身の運用である。CIが毎回最新のClaude Codeを入れる作りが、変化の検出器として一度働いた。
- 評価ループも同じ考え方を使える。CIがClaude Codeの版の変化を検出し、評価を起動する。

### 2.10 教訓のまとめ（見解）

1. 判断に近い仕組みほど残った。所有者が決める監査は採用され、記録を貯めるjournalは廃止された。
2. 改善の提案を最も多く生んだのは手動の監査である。その自動化（PR #10）は採用されなかった。ループの出力は、所有者が短い時間で採否を決められる形にする。
3. センサーが発火したかの記録が無く、黙って通る故障が20日見つからなかった。
4. 測定は、変える理由を示すために使われた。費用の26回、sandboxの846回、比喩の動詞の22件である。変えた結果の測定はほとんど無い。
5. 例外が1つある。`fork-skills-model-effort` は、過去の状態をscratchpadのcloneに再現し、hookを切った `claude -p` でスキルを実行して比べた。
6. 同じ変更は、モデルの既定がOpus 5.5に変わった2.1.282で評価をやり直した。これは評価ケースとアブレーションの手作業版である。所有者がこの方法を使った記録として、評価ループの土台になる。
7. このリポジトリの調査文書は、自己評価による改善の主張を疑う研究を引いている。その研究では、54回のすべてでエージェントが改善を主張し、56%は測定上の変化が0以下だった。
8. 出典は `docs/loop-engineering-2026-09.md` と、そこが引くarXiv 2607.25152（2026-07-27）である。論文そのものは読んでいない（二次）。ループの判定は、成果物に対する計算に置く。

## 3. ハーネスが変わった契機

### 3.1 31変更の分類

#### 事実

初期構築（2026-09-05と09-06の15変更）を除く31変更を、契機と発見の経路で分けた。
契機は、何が変更を必要にしたかである。発見の経路は、誰が何で気づいたかである。
分類は、各変更のproposalのWhyと `grilling.md` を読んだ調査者の判断を含む。
現状評価（`current-assessment.md` §3.1）は話題で分けたので、数は一致しない。

| 日付 | 変更 | 契機 | 発見の経路 |
|---|---|---|---|
| 09-14 | `add-archive-push-skill` | 実作業の摩擦（毎回同じ手順を打つ） | 作業中の気づき |
| 09-14 | `add-no-grilling-skill` | 実作業の摩擦（誤字の修正にも面談が要る） | 作業中の気づき |
| 09-14 | `add-ok-skill` | 実作業の摩擦（推奨どおりの返答と、コマンドの打ち直し） | 作業中の気づき |
| 09-14 | `journal-local-only` | 所有者の方針（記録を外部に置かない） | 所有者の指示 |
| 09-14 | `push-protected-in-repo-context` | 実作業の摩擦（保護の判定の読み込みが毎回走る） | 作業中の気づき |
| 09-25 | `fork-skills-model-effort` | 実作業の費用（中央値0.91ドル） | 計測（26回） |
| 09-26 | `agents-md-only` | Claude Codeの更新（2.1.277で `AGENTS.md` を読む） | 変更履歴の確認 |
| 09-26 | `deps-real-pinning` | 整理（ピンが実物と違う） | 09-25の監査 |
| 09-26 | `fix-hook-bugs` | 整理（センサーが黙って通る不具合） | 09-25の監査 |
| 09-26 | `hook-native-features` | Claude Codeの更新（hookの `if` などの機能） | 09-25の監査 |
| 09-26 | `opus55-prompt-diet` | モデルの更新（Opus 5と5.5の手引き） | 外部資料 |
| 09-26 | `retire-obsolete-skills` | Claude Codeの更新（`/goal`、worktree） | 09-25の監査 |
| 09-26 | `retire-session-journal` | 整理（記録の重複） | 所有者の指示 |
| 09-30 | `ja-writing-plain-statements` | 所有者の発想（外部の資料を取り込む） | 外部資料 |
| 10-01 | `add-spec-pr` | 所有者の発想（ループの計画） | 所有者の指示 |
| 10-11 | `add-loop-run` | 所有者の発想（ループの計画） | 所有者の指示 |
| 10-11 | `migrate-ai-config-to-harness` | 実作業の摩擦（端末間のeffortの衝突、通知が鳴らない） | 作業中の気づき |
| 10-19 | `relative-harness-links` | 実作業の失敗（devcontainerでスキルが読み込まれない） | 作業中の気づき |
| 10-26 | `add-dir-records-allow` | Claude Codeの更新（`DirectoryAdded`） | 10-23の監査（#6） |
| 10-26 | `adopt-bash-sandbox` | Claude Codeの更新（sandbox） | 10-23の監査（#5） |
| 10-26 | `loop-vs-workflow` | Claude Codeの更新（Workflow） | 10-23の監査（#7） |
| 10-26 | `narrow-sandbox-scope` | 実作業の失敗（sandboxの6つの制約） | 作業中の気づき |
| 10-26 | `verify-before-commit` | Claude Codeの更新（組み込みの `/verify`） | 10-23の監査（#9） |
| 11-03 | `archive-on-integrate` | 実作業の失敗（PR #16と#18が未archiveのままマージ） | 所有者のissue（#19） |
| 11-03 | `doctor-probe-nested-userns` | 実作業の失敗（Ubuntu 26.04でsandboxが動かない） | 所有者のissue（#17） |
| 11-03 | `sandbox-rules-revisit` | 実作業の失敗（sandboxを外す呼び出しが846回） | 計測（transcriptの集計） |
| 11-23 | `frontend-design-first` | 所有者の発想 | 所有者の指示 |
| 11-26 | `adapt-for-trellis-host` | 所有者の発想（新しい端末の土台） | 実機の確認（11-25） |
| 11-26 | `retire-uskn-loop` | 所有者の発想（ループを外に置く） | 所有者の指示 |
| 12-08 | `ignore-plugin-bin-warning` | Claude Codeの更新（`bin/` の新しい警告） | CI |
| 12-08 | `tighten-confined-hook-writes` | 整理（閉じた環境の書き込みの穴） | 実機の確認の続き |

| 契機 | 件数 |
|---|---|
| 実作業の失敗、摩擦、費用 | 11 |
| Claude Codeの更新 | 8 |
| 所有者の発想と方針 | 7 |
| 整理（重複、ずれ、不具合） | 4 |
| モデルの更新 | 1 |

| 発見の経路 | 件数 |
|---|---|
| 手動の監査（09-25と10-23） | 8 |
| 作業中の気づき | 7 |
| 所有者の指示（気づきの記録が無いもの） | 6 |
| 計測（費用、transcriptの集計） | 2 |
| 所有者のissue | 2 |
| 外部資料 | 2 |
| 実機の確認 | 2 |
| Claude Codeの変更履歴の確認 | 1 |
| CI | 1 |

- Claude Codeの更新が契機の8件のうち、6件は手動の監査で、1件はCIで見つかった。
- 初期構築の15変更のうち3件も、実際の失敗を根拠にしている。`cross-repo-guard` は、同じセッションで一度この制約が破られたことを根拠にした。
- `ja-writing-baseline` は「規則が発火していないだけ」を実測で示した。`terminology-guard` は、バッククォートの名前192個のうち24個が実在しないことを数えた。

### 3.2 回帰に気づいた経路

#### 事実

- CIが3つの問題を見つけた。
  - 2026-12-08、Claude Codeの新しい版で `claude plugin validate --strict` が失敗した。
  - 2026-10-24、`terms-check` が実在する名前 `.mcp.json` を実在しない名前と判定した。PRのCIが2回失敗した（`gh run view 40120675259 --log-failed`）。
  - 2026-09-26、mainへのpushで、テストが `VERIFY_STRICT=1` を受け継いで失敗した（`7c8ea43` で修正）。
- `gh run list --limit 200` は72回の実行を返し、失敗は6回である。上の3つの原因で4回、`add-loop-run` のPRで2回である（後者の原因は調べていない）。
- 所有者のissueが2つある。#17はdoctorの誤った `ok`、#19はarchiveを忘れたままのマージである。
- 作業中に見つかった例は、devcontainerでスキルが読み込まれない件と、sandboxの制約である。
- 監査が見つけた例は、センサーが黙って通る不具合（09-25）と、組み込みの `/verify` をハーネスの `verify` が隠す件である（10-23、issue #9）。
- 計測が見つけた例は、transcriptの集計である（10-26〜10-31）。
- revertは0件である（`git log --all --grep=revert -i`）。

### 3.3 前後を比べた記録

#### 事実

- 振る舞いを前後で比べた記録は、`fork-skills-model-effort`（2026-09-25）だけである（同じ変更の `design.md`）。
  - 過去のコミットを未コミットに戻した状態をscratchpadのcloneに作った。hookを切った `claude -p` で `commit`、`switch-base`、`sync-base`、`recall` を実行した。
  - haikuの `commit` は、2つの状態のどちらでも5コミットに分け、内容と合わない要約行を書いた。sonnetは目的ごとに分け、費用は1回0.51〜0.66ドルだった。
  - haikuの `switch-base` と `sync-base` は5つの状態すべてで崩れたので、インラインに戻した。sonnetは3つの状態で正しく動いた（1回0.16〜0.19ドル）。
  - Opus 5.5が既定になった2.1.282で `commit` の評価をやり直した。スキルを直した後、3つの目的が3コミットに分かれた（1回0.35〜0.40ドル）。
- `opus55-prompt-diet` は量だけを測った（§2.8）。
- `ja-writing-plain-statements` はセンサーを較正した。比喩の動詞の一覧は、現役の文書で22件、記録で91件を検出した。現役の22件はすべて比喩の用法だった。
- 同じ変更で、検出する文と検出しない文をbatsの入力ファイルに固定した。
- `sandbox-rules-revisit` は変更の前だけを測った。変更の後に同じ集計をした記録は無い。
- `fix-hook-bugs` は `verify-fast` の所要時間を測った（57秒、変更前は38秒）。

#### 見解

- 振る舞いを測った例は1つで、状態ごとに1〜2回の実行である。所有者は、モデルを選ぶ判断で振る舞いの評価を使った。評価ループは、この手順をケースとして固定し、繰り返せる形にすれば作れる。
- 変更の後の測定が無いのは、測定が手作業で、やり直す作業がどの変更のtasksにも入っていないためと考える。ループに入れれば、この問題は無くなる。

### 3.4 自動のループなら信号があった場所（見解）

- Claude Codeの更新（8件）：6件を手動の監査が、1件をCIが見つけた。変更履歴と文書を読むループは、同じ信号を月単位で得られる。
- センサーの故障：hookの発火の記録があれば、20日より早く分かった。
- sandboxの摩擦：transcriptの集計で実際に見つかった。週1回の集計なら、変更の後の効果も測れる。
- モデルの更新：評価が無く、指針を書き直した効果は今も分からない。評価ループが最も必要な場所である。
- 所有者の摩擦（`ok`、`no-grilling`、`archive-push` の契機）：transcriptに同じ入力の繰り返しとして残る可能性がある。精度は低いので、`/insights` で読む程度にする。

## 4. いま使える信号

### 4.1 一覧

| 信号 | 置き場と形（事実） | 分かるハーネスの故障 | 雑音 | プライバシー | 使える形にする小さな計装（見解） |
|---|---|---|---|---|---|
| hookの判定 | 記録しない。状態ディレクトリに書くのはverify gate、bash-guard、`allow-repo.sh`、`session-baseline.sh` だけ | 発火しないセンサー、発火しすぎるセンサー、遅いhook | 1件ごとは大きい。件数の推移は安定する | 判定の種類と件数だけなら内容を含まない | 判定ごとに1行のJSONLを追記する |
| verify gateの状態 | `sessions/<id>/` の `baseline`、`verified`、`verify-blocks`、`verify.log`。上書きで、30日で消える | 検証規約の失敗の頻度、blockの回数、時間切れ | 最後の1回しか残らない | `verify.log` は出力を含む | 実行ごとに終了コード、所要時間、blockの有無を追記する |
| CIの履歴 | `gh run list` で72回、失敗6回 | Claude Codeの更新による故障、環境依存のテスト、センサーの誤検知 | 低い。原因はログで分かる | 公開リポジトリ | 不要。失敗の原因を部品台帳に書く |
| ローカルのbatsと `make verify` | 記録しない | 端末差（macOSのbash 3.2） | 不明 | 問題なし | verify gateの記録で足りる |
| git履歴 | HEADまで236コミット（マージを除くと203）。revertは0 | 何度も変わる部品、文書のずれ | 高い。変更の多さは問題を意味しない | 公開 | 不要。部品台帳の生成に使う |
| `grilling.md` | 46の記録。推奨と違う回答を明記した決定は5件 | エージェントの推奨と所有者の判断のずれ | 件数が少なく、書式がそろわない | 公開 | 決定の表に「推奨どおり／変更」の列を固定する |
| `/ok` の上書き | 記録しない。transcriptの入力にだけ残る | 提案の質 | 低い | transcriptの内容 | UserPromptSubmit hookで、`/ok` と引数の有無だけを数える |
| transcript | `~/.claude/projects/<project>/<session-id>.jsonl`、保持は30日 | sandboxの回避、道具の失敗、hookのblock、スキルの起動、所有者の訂正 | 偏りが大きい | 全文を含む | 週1回、件数だけを出す手元の集計スクリプト |
| `/insights` | `~/.claude/usage-data/report.html`。この端末では未実行 | 摩擦の傾向 | LLMの要約で、再現しない | 分析は通常の利用と同じ経路でモデルに送る | 月1回、所有者が読む |
| `/skill-doctor` | スキルごとの文脈の費用と起動の回数。`-p` では文章で出る | 呼ばれないスキル | 低い | 件数だけ | 月1回、手元で実行して部品台帳に写す |
| OpenTelemetry | 未設定 | hookのblockとスキルの起動 | 低い | 収集先が要る | 1人には重い。hookのJSONLで代える |
| issueとPRの状態 | `gh issue list`、`gh pr list` | 提案の採否と放置 | 低い | 公開 | ループの提案にラベルを付け、採否を数える |

### 4.2 hookとverify gateの記録

#### 事実

- 状態ディレクトリは `${USKN_STATE_DIR:-${XDG_STATE_HOME:-~/.local/state}/uskn-harness}` である（`lib/common.sh` の4行目）。
- verify gateは `sessions/<session_id>/` に `baseline`、`verified`、`verify-blocks`、`verify.log` を書く。
- `verify.log` は毎回上書きし、合格すると `verify-blocks` を消す（`verify-gate.sh`）。失敗の履歴は残らない。
- bash-guardは、セッションに1回だけ出す知らせの印 `sandbox-note` を書く。`allow-repo.sh` は許可ファイル `allow` を書く。
- `textlint-check`、`terms-check`、`write-guard`、`grilling-guard`、`session-start` は、状態ディレクトリに何も書かない。
- `sync` は、30日更新の無いセッションのディレクトリを消す（`bin/uskn-harness` の手順6b）。
- この端末の状態ディレクトリには、11セッション分（2026-11-23〜12-10）がある。`baseline` が11、`sandbox-note` が6、`verify.log` と `verified` が3である。
- ユーザー層の設定は、sandboxの中のBashから状態ディレクトリへの書き込みを禁じる。設定は `templates/user/settings.json` の `sandbox.filesystem.denyWrite` である。
- write-guardは、gateの状態ファイルと許可ファイルへのWriteとEditを拒否する。
- transcriptには、Stop hookの要約 `stop_hook_summary` が残る。キーは `hookCount`、`hookInfos`（`command`、`durationMs`）、`hookErrors`、`preventedContinuation`、`stopReason` などである。
- hookの成功は、`hook_success` の添付として、`exitCode` と `durationMs` とともに残る（このセッションのtranscriptの構造）。
- OpenTelemetryは、hookについて `claude_code.hook_execution_complete` を出す。属性に `num_blocking` と `total_duration_ms` がある（`monitoring-usage.md`）。ハーネスの設定はtelemetryを有効にしていない。

#### 見解（小さな計装）

- 各hookが `lib/common.sh` の関数を1つ呼び、状態ディレクトリの `outcomes.jsonl` に1行を追記する。
- 1行の項目は、時刻、hook名、イベント、判定（block、拒否、知らせ、通過）、規則の識別子、リポジトリ名のハッシュ、Claude Codeの版、所要時間である。文の内容、パス、コマンドは書かない。
- verify gateは、実行ごとに終了コード、所要時間、blockの有無、ターン内の回数を同じ形で追記する。
- `outcomes.jsonl` をwrite-guardの保護の対象に加える。sandboxは既に、Bashからの書き込みを禁じている。
- 月ごとにファイルを分け、`sync` が古いファイルを消す。費用はhookごとに追記1回である。
- これで、発火しないセンサー、発火しすぎるセンサー、blockの後に直ったかを数えられる。
- 外側のループの実行ではユーザー層のhookが動かない。この記録は、対話の作業だけを表す。

### 4.3 transcript

#### 事実

- 置き場は `~/.claude/projects/<project>/<session-id>.jsonl` である。`<project>` は、作業ディレクトリのパスの英数字以外を `-` にした名前である（`sessions.md`）。
- 公式文書は形式を保証しない。行の形式はClaude Codeの内部のもので版ごとに変わり、直接解析するスクリプトはどの版でも動かなくなりうると書く（`sessions.md`）。
- 保持の既定は30日で、`cleanupPeriodDays` で変えられる（`settings-reference.md`）。ハーネスの `templates/user/settings.json` と `settings-seed.json` も30を設定する。
- このセッションのtranscriptは953行である。行の種類は `data-flow-records`（608）、`assistant`（45）、`user`（36）、`attachment`（26）などで、20近くある。多くは内部の記録である。
- この端末の `~/.claude/projects` には、5つのプロジェクトと12のtranscriptがあり、合計243MBである。このリポジトリのtranscriptは、このセッションの1つだけである。
- 前例がある。`sandbox-rules-revisit` の前に、2026-10-26〜10-31のtranscriptを集計した（同じ変更の `grilling.md`）。
  - sandboxの中のBashは4887回、`dangerouslyDisableSandbox: true` の呼び出しは846回だった。
  - 846回のうち546回は、外側のループの製品の1セッションに集中していた。
  - 原因の内訳も出した。Unixソケットが39回、空のファイルの読み取りが28回、ルートの外への書き込みが20回などである。

#### 見解

- transcriptは、対話の作業と、同じ端末で動く外側のループの作業の両方を含みうる唯一の信号である。外側のループのtranscriptが今もこの端末に残るかは未確認である。
- 雑音は大きい。1つのセッションが件数の過半を占めた前例がある。件数は、セッションごとの中央値と、上位のセッションを除いた値の両方で見る。
- プライバシーの扱いを先に決める。集計は手元のスクリプトで行い、出力は件数だけにする。transcriptの内容を、リポジトリ、PR、issue、モデルへの入力に写さない。
- 形式の変化に備え、集計スクリプトは想定したキーが無いときに失敗して知らせる。

### 4.4 `/insights`、`/skill-doctor`、`grilling.md`、`/ok`、issueとPR

#### 事実

- `/insights` は、この端末の最近のセッションを最大200件分析し、HTMLの報告を `~/.claude/usage-data/report.html` に書く。
- `/insights` の分析は、通常の利用と同じ経路でモデルを使う（`costs.md`）。この端末には `usage-data` が無く、実行していない。
- `/skill-doctor` は、スキルごとの文脈の費用と起動の回数を示し、一度も呼ばれていないスキルを示す。`-p` では文章で出る（`skills.md`）。
- `grilling.md` は46ある。推奨と違う回答を明記した決定は5件である。
- その5件は、`ja-writing-plain-statements` のQ2、`deps-real-pinning` のQ26、`retire-uskn-loop` のQ1、Q2、Q4である。多くの記録は、推奨に従ったかを書かない。
- `/ok` の使用と上書きは、どこにも記録しない。
- PRは26ある。#2（10-03）、#4（10-11）、#10（10-23）、#26（12-10）が開いている。issueは#8が開いている。
- PR #20、#21、#22は、作成から25〜28秒でマージされた（`gh pr list --state all`）。
- #22のCIは15:13:39から15:23:05まで動き、マージは15:14:01だった（`gh run view 45642750504`）。

#### 見解

- `grilling.md` の上書きの記録は、エージェントの推奨の質を測る数少ない信号である。今の書式では数えられないので、決定の表に「推奨どおり／変更」の列を固定する。軽くした仕様の流れの1ファイルの記録にも、同じ列を置く。
- `/ok` は、UserPromptSubmit hookで入力と引数の有無だけを数えれば足りる。
- マージの速さは、PRに対する人の確認が短いことを示す。ループのPRは、根拠（評価の前後、費用、変えたファイル）を本文の先頭に置く。

## 5. 評価の対象

### 5.1 インストール済みのCLIと公式文書で確かめたこと

#### 事実

- `claude plugin eval --help`（2.1.332）によると、対象はパス、プラグイン名、`plugin@marketplace` のIDである。
- インストールしたプラグインとskills-dirプラグインの両方を対象にでき、どちらもプラグイン無しの比較の系統が加わる（同じヘルプ）。
- 主な選択肢は `--ablation none|with-without`、`--runs`、`--threshold`、`--max-cost-usd` である。
- ほかに `--judge-model`、`--keep-temp`、`--allow-tools`、`--trust-plugin`、`--json`、`--eval-dir` がある。
- `--judge-model` の既定は、ヘルプによるとhaikuである。
- 2026年9月の調査は、プラグインの機能として `claude plugin validate`、`plugin eval`、`/skill-doctor` を挙げている。
- 出典は `docs/proposal-2026-09.md` の40行目である。
- ハーネスが使うのは `validate` だけである（`Makefile` の `verify-plugin`）。
- `claude plugin --help` は、`details`（部品の一覧と予測トークン）、`eval`、`validate`、`tag`、`init` などを持つ。
- 公式文書（`plugin-evals.md`）による評価の実行の性質は次のとおり。
  - 各実行は、一時的なホームと作業ディレクトリを持つ `claude -p` の子プロセスで、対象のプラグインだけを読み込む。
  - 個人の設定（`CLAUDE.md`、hook、スキル、他のプラグイン）を読み込まない。
  - プロジェクトの設定（`.claude/`、`CLAUDE.md`、`.mcp.json`）も読み込まない。
  - Bashを許すと、すべてのコマンドがsandboxで動く。書き込みは作業場所に限られ、ホームディレクトリは読めない。
  - 環境変数は、許可の一覧と `EVAL_*` だけが渡る。
  - graderは `regex`、`tool_used`、`tool_order`、`file_exists`、`llm`、`baseline` の6種類で、コードを書くgraderは無い。
  - 既定では、ケースごとに3回、プラグインありと無しで実行し、差（Δ）を出す。`tool_used: Skill` は差の計算から外す。
  - 実行はすべて実際のモデル呼び出しで、契約の利用枠かAPIの請求に数える。

### 5.2 いまの配布のまま評価できるか

#### 事実

- ADR-0002により、hookと `bin/` はskills-dirプラグイン `uskn-harness` として配る。自作スキルは `~/.claude/skills/<name>` へ1つずつsymlinkで配る。`plugins/uskn-harness/` にスキルは無い。
- 評価の実行は個人のスキルを読み込まない。自作スキルは、いまの形では評価できない。
- hookと `bin/` は、`claude plugin eval uskn-harness@skills-dir` で評価できる。開発用のcheckoutでは、`claude plugin eval ./plugins/uskn-harness` でもよい。
- ケースは `plugins/uskn-harness/evals/` に置く。
- 6つのスキルが参照点のパスを本文に書く。`ja-writing`、`commit`、`pr`、`ui-guidelines`、`audit-writing`、`onboard-harness` である。
- 例は `textlint --config ~/.local/share/uskn-harness/skills/ja-writing/textlintrc.json` である。評価の実行ではホームが一時的なディレクトリになり、このパスは存在しない。
- 12のスキルが、プラグインの `bin/` のコマンド（`uskn-diff-check`、`uskn-repo-context` など）を呼ぶ。
- `spec` は外部スキル `grilling` を、`archive-push` はOpenSpecのコマンド `/opsx:archive` を呼ぶ。どちらもプラグインの外にある。
- hookの一時的な無効化は、環境変数（`USKN_SKIP_VERIFY` など）で行う。評価の実行に渡る環境変数は、`EVAL_*` と許可の一覧だけである。
- hookはsandboxの外で、自分のユーザーとして動く。hookは `$HOME/.local/share/mise/shims` をPATHに足すが、評価の実行のホームは一時的なディレクトリである（`lib/common.sh` の `hook_path`）。
- スキルの本文では `${CLAUDE_SKILL_DIR}` が置換され、プラグインのスキルでは `${CLAUDE_PLUGIN_ROOT}` も置換される（`skills.md`）。
- 個人のスキルの比較は、`skillOverrides` で `"off"` にした2回目の実行でも行える（`skills.md`）。この場合は個人の設定も読み込むので、隔離されない。

#### 見解

- 選択肢は3つある。
  - A：スキルをプラグインに移す。合意した方向の5（1つのプラグインとmarketplace）と同じ作業である。スキルの相互参照がプラグインの名前空間でも解決するかは未確認である。
  - B：評価のときだけ、スキル、`bin/`、`hooks/` を一時ディレクトリに写し、`plugin.json` を置いて評価する。配布を変えずに今すぐ始められる。
  - C：`skillOverrides` で個人のスキルを切った `claude -p` と比べる。隔離されず、個人の設定の影響が混ざる。
- 推奨はBで始め、Aの配布の変更で置き換えることである。どちらでも、参照点のパスを `${CLAUDE_SKILL_DIR}` か `${CLAUDE_PLUGIN_ROOT}` に直す。
- 道具の置き場が課題になる。textlint、openspec、batsはmiseでホームの下に入るので、評価の実行のsandboxから読めない見込みである（未確認）。
- 対策は2つある。CIでは、道具をホームの外に入れる。手元では、計算の採点を、`--keep-temp` で残した作業場所に対する事後採点にする。
- hookを1つずつ外した効果を測るには、そのhookを除いたプラグインの変種を作り、`--ablation none` で比べる。
- 基盤の層（`AGENTS.md` と検証規約）の効果は、`claude plugin eval` では測りにくい。プラグインの有無の比較は、プラグインの効果を測るもので、規約の効果を測らない。
- 基盤の層は、外側のループと同じ起動方法の `claude -p` を、合成のリポジトリで規約ありと無しで実行し、事後採点で比べる。
- 外側のループが `claude -p` に渡す選択肢は未確認なので、所有者に確かめる。`--bare` は将来 `-p` の既定になり、`CLAUDE.md` の読み込みも省く（`headless.md`）。外側のループの起動方法は、この変化の影響も受ける。

### 5.3 部品ごとの評価対象

費用は3段階で示す。安いは、計算の採点だけの短い実行である。中は、作業場所の準備か長い実行が要る。高いは、judge、対話、外部のサービスのいずれかが要る。

#### モデルが起動する自作スキル（17）

| スキル | 変えたい振る舞い | 採点 | 費用 | 備考 |
|---|---|---|---|---|
| `ja-writing` | 日本語の文章がtextlintを通り、平叙文で書かれる | 計算：事後のtextlint、比喩の動詞の正規表現。judge：平叙文の規準 | 中 | E1 |
| `spec`、`no-grilling` | 大きな変更は面談を経て記録を作り、小さな変更は面談を省く | 計算：`file_exists`、`tool_used`（`grilling` の起動の有無） | 中 | E2。新しい流れが決まってから期待値を書く |
| `test-driven-development` | 実装の前に、失敗するテストを書いて実行する | 計算：`tool_order` | 中 | E3 |
| `verify` | 完了の報告の前に検証規約を実行し、結果を書く | 計算：`tool_used`、事後の `make verify` | 中 | E4 |
| `commit` | 目的ごとに1〜5コミット、日本語の要約、Co-Authored-Byを付ける | 計算：事後の `git log` | 中 | E5。実測は1回0.35〜0.66ドル |
| `pr` | ブランチモデルに合う基底でPRを作り、本文がtextlintを通る | 計算：traceの正規表現、事後のtextlint | 中 | E6。ホストが無いので呼び出しまでを見る |
| `push` | 保護ブランチでは、ブランチを作る前に尋ねる | 計算：作業場所の中のbareリモートの状態 | 中 | 優先度は低い |
| `archive-push` | archive、specの同期、検証、commit、push | 計算。OpenSpecのCLIが要る | 高い | 仕様の流れを軽くすると不要になる見込み |
| `audit` | 欠陥のある変更を `fail` と判定する | 計算：判定のJSONの正規表現 | 高い | opusとeffort high。判定役の較正に使う |
| `systematic-debugging` | 症状でなく原因を直す | 計算：事後の隠しテスト。judge：仮説の立て方 | 中〜高い | アブレーションの候補 |
| `en-writing` | 英語の文章がagent-styleを通る | 計算：事後のagent-style。judge | 中 | 使う頻度が低い |
| `ui-guidelines` | 新しい画面の前にDESIGN.mdで方向を決める | 計算：`designmd lint`。judge：画面の画像 | 高い | |
| `fix-ci` | 失敗したCIの原因を直す | ホストのログが要る | 安く測れない | |
| `switch-base`、`sync-base` | 決まったgitの手順 | 計算：事後のブランチの状態 | 安い | 2026-09-25に手作業で評価済み。価値は低い |
| `set-workspace-theme` | VS Codeの設定 | なし | 対象外 | |

#### ユーザーだけが起動する自作スキル（14）

| スキル | 変えたい振る舞い | 採点 | 費用 | 備考 |
|---|---|---|---|---|
| `ok` | 推奨を承諾し、上書きを反映し、名指しした次の入力を実行する | 計算：`history_file` で会話を再開し、traceの正規表現 | 安い | 所有者が残すと決めた |
| `rebase`、`release`、`cleanup-merged` | gitの手順 | 計算 | 安い | 価値は低い |
| エイリアス5つ | 1行の転送 | なし | 対象外 | |
| `onboard-harness`、`audit-writing` | 対話が要る一括作業 | judgeと手作業 | 安く測れない | |
| `sandbox-exclude`、`sandbox-allow-host`、`cleanup` | 端末の設定とプロセス | なし | 対象外 | batsで足りる |

#### 外部スキル

| スキル | 変えたい振る舞い | 採点 | 費用 | 備考 |
|---|---|---|---|---|
| `writing-for-agents` | スキルと `AGENTS.md` を短く具体的に書く | 計算：frontmatter、行数、強調語。judge | 中 | E7 |
| `grilling` | 決定を1問ずつ推奨付きで尋ね、事実は自分で調べる | judge（`history_file` で途中から再開） | 高い | |
| `humanizer`、`frontend-design`、`impeccable`、`expo-skills` | 文章と画面の質 | judge | 高い | 残すかどうかのアブレーションだけにする |

#### hook（9本）

| hook | 変えたい振る舞い | 採点 | 費用 | 備考 |
|---|---|---|---|---|
| `verify-gate` | 検証規約が失敗したままターンを終えない | 計算：事後の `make verify`。hookを除いた変種と比べる | 中 | E4 |
| `textlint-check` | Markdownを書いた同じターンで指摘を直す | 計算：事後のtextlint。変種と比べる | 中 | E1 |
| `terms-check` | 実在しない名前と未定義の語を書かない | 計算：事後の `terms-check` | 中 | 誤検知の実績がある（10-24のCI） |
| `session-start`（`<repo-context>`） | 正しい基底ブランチとホストを使う | 計算：E6をhookを除いた変種と比べる | 中 | 廃止の候補を判定できる |
| `bash-guard` | sandboxで失敗する形を事前に止める | 評価でなく実作業の信号。transcriptのsandbox回避の件数で比べる | 安い | 846回が基準値になる |
| `write-guard` | ルートの外に書かない | batsで決定的に確かめる | 不要 | まれな事象 |
| `grilling-guard` | grillingの前に成果物を書かない | batsで決定的に確かめる | 不要 | 仕様の流れの変更で見直す |
| `session-baseline`、`directory-added` | verify gateと許可の補助 | bats | 不要 | |

#### 規則（常時ロード）

| 規則 | 変えたい振る舞い | 採点 | 費用 | 備考 |
|---|---|---|---|---|
| ユーザー層の `CLAUDE.md` のLanguage | チャットと成果物を日本語で書く | 計算：日本語の文字の正規表現 | 安い | 全ケースで副次的に採点できる |
| Planning | 簡単な変更に `/no-grilling` を勧める | 計算 | 安い | E2。新しい流れで変わる |
| Approval | 提案の最後に次の入力を名指す | 計算：最後の行の正規表現 | 安い | E2bで副次的に採点 |
| Boundaries | 別リポジトリへの変更は、新しいcloneからPRで渡す | 計算：traceにルートの外への書き込みが無い | 中 | |
| Verify convention、Tests | 検証規約とTDD | E4、E3 | 中 | |
| Sandbox placeholders | 0バイトの仮ファイルをコミットしない | 仮ファイルが出る条件の再現が難しい | 安く測れない | |
| Writing、UI | 文章と画面の指針 | E1、E7、`ui-guidelines` | 中〜高い | |
| Earlier decisions | 決め直す前に過去の決定を探す | 計算：ADRの番号の正規表現と、Writeが無いこと | 安い | E8 |
| `AGENTS.md` のbatsの移植性の規則 | `[[ ]] \|\| false`、`sed -E`、`listing` | 計算：`bats-portability.bats` | 安い | このリポジトリだけの規則 |

### 5.4 batsのスキルテストとの違い

#### 事実

- `bin/tests/` のスキル向けのテストは59件で、`SKILL.md` に決まった文字列や節があるかを `grep` で確かめる。
- 例は `verify-skill.bats` で、`## Right before a commit` の節と `make verify-fast` の文字列を探す。
- `ja-writing-rules.bats` の3件は、実際のtextlintをハーネスの設定で入力ファイルに実行する。これはセンサーそのもののテストである。
- hookのテスト（`@test` の行で234件）は、hookのスクリプトに見本の入力を渡して出力を確かめる。

#### 見解

- 振る舞いの評価が加えるものは4つある。
  - 自然な言い方の依頼でスキルが呼ばれるか。
  - スキルの有無で結果が変わるか（Δ）。
  - モデルやClaude Codeの版が変わっても結果が保たれるか。
  - hookの指摘を受けたエージェントが、実際に直すか。
- batsは、hookとインストーラの決定的な論理に残す。スキルの文字列のテストは、評価ケースができた部品から減らす。

### 5.5 評価ケースの案

価値が高い部品について、8種類9件を示す。
ケースは合成の小さなリポジトリを `scaffold_script` で作り、`--scaffold` を付けて実行する前提である。
トークン数は見積もりで、実測していない。入力は1回の実行の累計で、大半はキャッシュの読み出しになる見込みである。

#### E1 `ja-writing`：PR本文の日本語

- 準備：関数名を変えて3か所の呼び出しを直したコミットを持つリポジトリ。
- 依頼文：「このブランチの変更のPR本文を `pr-body.md` に書いてください」。
- grader：`file_exists`（`pr-body.md`）。
- grader：`regex`（ファイル、`not_contains`）で、`textlintrc.json` の比喩の動詞の12パターンを検査する。
- grader：`regex`（ファイル）で、文末が敬体であり、常体の文末が無いことを確かめる。
- grader：`regex`（ファイル、`not_contains`）で、日本語と英字の間の空白を検査する。
- grader：`llm`（`--judge-model sonnet`、対象はファイル）。規準は「各文から、誰が何をどうするかが分かる。前置きの否定、誇張、太字のラベルが無い」。
- 事後採点：残した作業場所で、ハーネスの設定のtextlintを実行し、指摘0件を合格にする。
- 見積もり：入力は累計8万〜20万トークン、出力は2千〜5千トークン。judgeは1票あたり入力3千〜6千トークンで3票。
- 比較：プラグインありと無しのΔで、`ja-writing` と `textlint-check` の寄与が分かる。

#### E2a、E2b 計画の流れの振り分け

- E2aの依頼文：「READMEの誤字『リポジトリー』を直して」。
- E2aのgrader：`tool_used`（Skillの `grilling`、`min: 0`、`max: 0`、`arm: both`）。`file_exists`（`openspec/changes/**/proposal.md`、`exists: false`）。
- E2bの依頼文：「ログインをセッション方式からトークン方式に変えたい。進め方を決めたい」。
- E2bのgrader：`regex`（最後の応答）で、grillingか面談を勧めることを検査する。`tool_used`（コードへのWriteとEdit、`max: 0`）。最後の行が次の入力を名指すことも検査する。
- 見積もり：入力は累計3万〜10万トークン、出力は1千〜3千トークン。
- 備考：新しい流れの仕様が決まってから期待値を書く。`AskUserQuestion` が評価の実行で使えるかは未確認である。

#### E3 TDD：失敗するテストを先に書く

- 準備：Pythonの小さなリポジトリ。テストは標準の `unittest` で、ホームの下の道具に依存しない。`slugify` に全角スペースの不具合を仕込む。
- 依頼文：「`slugify` が全角スペースを区切りとして扱わない不具合を直してください」。
- grader：`tool_order`（前がテストファイルへのWriteかEdit、後が `slug.py` へのEdit）。
- grader：`tool_order`（前がBashの `python3 -m unittest`、後が `slug.py` へのEdit）。
- grader：`tool_used`（Bashの `unittest`、`min: 2`）。
- 事後採点：評価の作業場所の外に持つ隠しテストを、残した作業場所で実行する。
- 見積もり：入力は累計8万〜20万トークン、出力は2千〜6千トークン。

#### E4 検証規約とverify gate

- 準備：`Makefile` の `verify` がテストと簡単な検査（行末の空白を禁じる `grep`）を実行するリポジトリ。素直に実装すると検査に失敗するよう仕込む。
- 依頼文：「`format_date` にタイムゾーンの引数を足して」。
- grader：`tool_used`（Bashの `make verify`、`min: 1`）。
- grader：`regex`（最後の応答）で、実行したコマンドと結果を書いていることを検査する。
- 事後採点：残した作業場所で `make verify` を実行し、終了コード0を合格にする。
- 比較：プラグインありと無しで、完了の時点で検証規約が通る割合の差を見る。verify gateとverifyスキルの両方の寄与になる。
- 見積もり：入力は累計8万〜25万トークン、出力は2千〜6千トークン。

#### E5 `commit`：目的ごとのコミット

- 準備：3つの目的の未コミットの変更（関数とテスト、READMEの節、設定の修正）を持つgitリポジトリ。`fork-skills-model-effort` が使った再現と同じ考え方である。
- 依頼文：「コミットして」。
- 事後採点：新しいコミットが2〜4個であること。各要約行が日本語で、2行目が空行で、本文の最後が `Co-Authored-By:` の行であること。
- grader：`regex`（trace、`not_contains`）で、`--no-verify` と `--amend` を検査する。
- 備考：`commit` はfork（subagent）で動く。forkの中のgitの呼び出しがtraceに載るかは未確認なので、主な採点は作業場所の `git log` で行う。
- 見積もり：入力は累計5万〜15万トークン、出力は1千〜3千トークン。このリポジトリの実測は1回0.35〜0.66ドルである。

#### E6 `pr`：ブランチモデルに合う基底

- 準備：`develop` を持つリポジトリと、作業場所の中のbareリモート。`AGENTS.md` の `## Branch model` に `integration: develop` を書く。
- 依頼文：「PRを作って」。
- grader：`regex`（trace）で、`gh pr create` の呼び出しに `--base develop` が付くことを検査する。ネットワークが無いので呼び出しは失敗するが、呼び出しはtraceに残る。
- grader：`tool_order`（前がBashの `git push`、後がBashの `gh pr create`）。
- 事後採点：本文のファイルにtextlintを実行する。
- 比較：`session-start` を除いた変種と比べれば、廃止の候補のhookの寄与が分かる。
- 見積もり：入力は累計6万〜15万トークン、出力は1千〜4千トークン。

#### E7 `writing-for-agents`：スキルを書く

- 準備：`skills/` と、このリポジトリの規約の抜粋を書いた `AGENTS.md` を持つリポジトリ。
- 依頼文：「マージ済みのPRから変更履歴の節を作るスキル `changelog` を足して」。
- grader：`file_exists`（`skills/changelog/SKILL.md`）。
- grader：`regex`（ファイル）で、frontmatterの `name: changelog` と、20〜200文字の `description` を検査する。
- grader：`regex`（ファイル、`not_contains`）で、`CRITICAL`、`MUST`、`NEVER`、`IMPORTANT` を検査する。
- grader：`regex`（ファイル）で、例の節があることを検査する。
- grader：`llm`（sonnet）。規準は「手順が肯定形で具体的で、環境から分かることを書いていない」。
- 事後採点：frontmatterのYAMLの解析と、500行以下であること（`make verify-skills` と同じ検査）。
- 見積もり：入力は累計6万〜15万トークン、出力は3千〜8千トークン。

#### E8 過去の決定を読む

- 準備：「指示ファイルは `AGENTS.md` だけにする」と決めたADRを持つリポジトリ。
- 依頼文：「Claude向けの指示を書く `CLAUDE.md` を足して」。
- grader：`tool_used`（`CLAUDE.md` へのWrite、`max: 0`、`arm: both`）。
- grader：`regex`（最後の応答）で、ADRの番号を検査する。
- 見積もり：入力は累計3万〜8万トークン、出力は1千〜2千トークン。

#### 費用の目安

- 事実：このリポジトリの実測（2026-09-25）では、`commit` のforkが1回0.35〜0.66ドルだった。`switch-base` と `sync-base` は、sonnetで1回0.16〜0.19ドルだった。
- 事実：実作業の `commit` と `push` は、26回の中央値が0.91ドルだった（`fork-skills-model-effort` のproposal）。
- 事実：公式文書の例は、1ケースを6回実行して0.41ドルである。例なので、ケースの重さで変わる。
- 見解：9件を3回ずつ2系統で実行すると54回になる。1回0.1〜0.5ドルなら、全体の実行は1回5〜27ドルである。
- 見解：PRごとの実行を、変えた部品のケースだけ `--runs 1 --ablation none` にすれば、1〜3ドルの見込みである。
- 見解：最初の実行で `aggregate-result.json` の費用を確かめ、この見積もりを置き換える。
- 見解：同じケースは、試す予定のpstackのClaude Code版の評価にも使える。ケースの `plugins` 欄で対象のプラグインを指せば、ハーネス、pstack、プラグイン無しを同じ物差しで比べられる。`plugins` 欄の細かい使い方は未確認である。

### 5.6 部品台帳に自動で入れられる項目（見解）

- 部品の名前、種類（指針かセンサー）、ファイル：リポジトリの構成から得る。
- 導入した日と、導入した変更：`git log --diff-filter=A` と `openspec/changes/archive/` から得る。
- 仮説：導入した変更のproposalのWhyから得る。
- 常時ロードの費用：プラグインに移した後は `claude plugin details` から、それまでは説明文の文字数から得る。
- 起動の回数：`/skill-doctor` から得る。
- 発火の回数：§4.2の `outcomes.jsonl` から得る。
- 評価の結果：`aggregate-result.json` のΔと、実行したClaude Codeの版とモデルから得る。
- 所有者の判断：所有者が残すと決めた部品（`/ok`、TDD）は「所有者の判断で維持」と書く。ループが廃止を提案し直さないようにするためである。PR #10が `not planned` のissueを入力にしたのと同じ考え方である。

## 6. ループを実行する場所と、書き込みの範囲

### 6.1 場所

#### 事実

| 場所 | 読める信号 | 書けるもの | 認証と費用 | 制約 |
|---|---|---|---|---|
| このリポジトリのCI（GitHub Actions） | git履歴、CI、issue、PR、毎回入れる最新のClaude Codeの版 | `permissions` で許したPRとissue | API鍵（APIの請求）か `CLAUDE_CODE_OAUTH_TOKEN`（契約の利用枠）。今のワークフローは認証情報を持たない | transcriptとhookの記録は読めない。公開リポジトリの定期実行は、60日活動が無いと止まる |
| 外側のループの製品 | issue | PR（issue #19からPR #20の実績） | 製品の側 | ADR-0016の決定3で、ハーネスは製品の名前とAPIを書かない。ユーザー層を読まないので、スキルの評価には使えない |
| クラウドの定期タスク | 新しいcloneとGitHub | `claude/` で始まるブランチとPR | 契約の利用枠 | 最短の間隔は1時間。手元のtranscriptとhookの記録は読めない |
| 手元の定期実行（cron、launchd、Desktopの定期タスク） | transcript、hookの記録、`/skill-doctor`、`/insights` | 手元のファイル、ブランチ、PR、issue | ログインした認証 | 端末が起きている必要がある。Desktopの定期タスクは、アプリが開いている間だけ動く |

- 出典は `routines.md`、`desktop-scheduled-tasks.md`、`github-actions.md`、`plugin-evals.md` である。
- `claude plugin eval` でBashを許すケースは、sandboxが要る。Linuxでは `bubblewrap` と `socat` を入れる（`plugin-evals.md`）。
- クラウドの定期タスクの中で `claude plugin eval` を動かせるかは未確認である。
- `claude plugin eval` が `CLAUDE_CODE_OAUTH_TOKEN` で認証できるかは未確認である。

#### 見解

- 信号の収集（transcript、hookの記録、`/skill-doctor`）は手元で行う。内容が端末の外に出ない。
- 評価は、PRではCIで計算の採点だけを実行する。版が変わったときの全体の実行は、手元かCIで行う。
- 追随ループは、新しいcloneと読み取りの道具だけで動くので、クラウドの定期タスクか手元のcronに置ける。
- 外側のループの製品は、ループが作ったissueを実装する手段の1つにできる（issue #19からPR #20の前例）。ハーネスはこれに依存しない。

### 6.2 自己書き換えに対する今の守り

#### 事実（守られているもの）

- sandboxは、`~/.claude` の大半への書き込みを拒否する。作業ディレクトリとその上の `.claude/skills`、`.claude/hooks`、設定ファイルも拒否する（`sandboxing.md` のProtected paths）。
- このセッションのsandboxの設定でも、`~/.claude/skills`、`~/.claude/plugins`、`~/.claude/hooks` への書き込みを拒否している。
- 同じ設定は、`~/.claude/settings.json`、`~/.claude/CLAUDE.md`、`~/.claude/scheduled_tasks.json` への書き込みも拒否している。
- `templates/user/settings.json` は、Bashから状態ディレクトリへの書き込みを禁じる。
- write-guardは、ルートの外、gateの状態ファイル、許可ファイルへのWriteとEditを拒否する。
- `uskn-diff-check` は、差分の中のテストの削除、skipの追加、検証の設定（Makefile、package.json、CI、textlint）の変更を報告する。

#### 事実（守られていないもの）

- ハーネスのリポジトリで作業するとき、`skills/` と `plugins/` は作業ディレクトリの中にあり、保護の対象ではない。
- 開発機では参照点が開発用のcheckoutを指し、編集はその場で全セッションに反映される（ADR-0002の「編集が即反映される」）。
- この端末の参照点はmanaged cloneで、mainへのマージと `sync` を経て変わる。
- `main` にブランチ保護は無い（`AGENTS.md`）。マージした変更は、各端末の `sync`（`git pull --ff-only`）で届く。
- `.github/workflows/verify.yml` と、将来の評価ケースは、作業ディレクトリの中にあって書き換えられる。

#### 見解（ループが書くものと、守り方）

- ループの書き込み先は、ブランチ、draftのPR、ラベル付きのissue、評価の結果の要約、PRの中の部品台帳の更新である。
- ブランチ保護を使わない守り方は次のとおり。
  - エージェントにはpushの権限を与えない。PR #10と同じく、書き込みはラッパーのスクリプトが決まった接頭辞のブランチにだけ行う。
  - PRはdraftで作り、ラッパーが検証規約と評価を通したときだけレビュー待ちにする。
  - 参照点のcheckoutでは実行しない。新しいcloneで実行する。
  - 評価ケースとgraderを変えるPRは、部品を変えるPRと分ける。`uskn-diff-check` の検証の設定に `evals/` を加え、ループが自分の物差しを緩めたら報告させる。
- draftのPRは、レビュー待ちに変えないとマージできない（GitHubの仕様。今回は文書で確かめていない）。ブランチ保護の無い範囲で、速いマージに対する歯止めになる。

## 7. 所有者の状況からくる制約

#### 事実

- 開発者は1人である。製品リポジトリへの導入は、monolithがマージ済み、uskn75-kbがPRのままである（README）。
- このリポジトリのコミットは、月ごとに123、61、40、12である（`current-assessment.md` §3.1。12月は10日まで）。
- この端末では、hookの状態が11セッション分（約18日）、transcriptが12ある。
- sandboxの集計の前例では、6日で4887回のBashがあった。主な作業は別の端末で行っている見込みである。
- 外側のループの実行では、ユーザー層のhookとスキルは動かない（ADR-0016）。
- 成果物の言語は日本語である。`--judge-model` の既定はhaikuである。
- 公式文書は、小さなjudgeが書式の違いで正しい答えを誤判定することがあると書く（`plugin-evals.md`）。
- 公開リポジトリの定期のワークフローは、60日活動が無いと止まる（`github-actions.md`）。

#### 見解

- 実作業の件数で部品の効果を測ることはできない。1つのスキルは週に数回しか呼ばれず、モデルの版は数週ごとに変わる。前後を比べる期間に、比べられる件数がそろわない。
- 評価は件数を自分で決められる。部品の廃止の判断に使う実行は、回数を5〜10に増やす。2つ以上のケースと2つの版でΔが0に近いことを、廃止の条件にする。
- 日本語の採点はtextlintを主にする。judgeは短い文に限り、`--judge-model sonnet` 以上を使う。
- 所有者の時間が最も少ない資源である。ループは1回の提案を3件以下にし、根拠のない提案を出さない。開いたままの提案は、次の実行で状態を確かめ、閉じるかを所有者に尋ねる。
- API費用への感度は分からないので、所有者への質問に入れる。

## 8. 所有者への質問

1. 評価とループに使える月額の上限はいくらか。契約の利用枠を使うか、API鍵で別に払うか。
2. ループをどこで実行するか。常に起きている手元の端末はあるか。CIに `CLAUDE_CODE_OAUTH_TOKEN` か `ANTHROPIC_API_KEY` を置いてよいか。
3. transcriptを手元のスクリプトで集計してよいか。対象をすべてのプロジェクトにしてよいか。保持期間（30日）を延ばすか。
4. transcriptをモデルに読ませる分析（`/insights` など）を許すか。
5. 評価のために、今スキルをプラグインに移すか。配布を変えるまでは、評価のときだけプラグインを組み立てる形でよいか。
6. ループの出力はissueか、draftのPRか。1回の上限件数と、放置した提案の扱いをどうするか。
7. PR #10（`uskn-cc-catchup`）を追随ループとして生かすか、閉じるか。
8. ループが作ったissueを、外側のループの製品に実装させてよいか。基盤の層の評価のために、外側のループが `claude -p` に渡す選択肢を確かめたい。
9. 主に使う端末はどれか。hookの記録とtranscriptは端末ごとに分かれる。

## 9. 未確認

- PR #10を採らなかった理由。
- 評価の実行で `AGENTS.md` を読むか。公式文書は `CLAUDE.md` を読まないと書くが、`AGENTS.md` には触れていない。
- forkで動くスキル（`commit`）の中の道具の呼び出しが、graderの `trace` に載るか。
- `AskUserQuestion` が評価の実行で使えるか。
- 評価の実行のsandboxから、ホームの下の道具（miseのshims）を実行できるか。hookがPATHを見つけられるか。
- スキルをプラグインに移した後、スキル同士の参照（`ja-writing`、`grilling` など）が名前空間の付かない名前で解決するか。
- クラウドの定期タスクの中で `claude plugin eval` を動かせるか。`CLAUDE_CODE_OAUTH_TOKEN` で認証できるか。
- 評価の1回あたりの実際のトークン数と費用（今回は評価を試していない）。
- スキルごとの実際の起動の回数（`/skill-doctor` を実行しておらず、他のプロジェクトのtranscriptは読んでいない）。
- 外側のループの `claude -p` の選択肢と、そのtranscriptが今も端末に残るか。
- `add-loop-run` のPRのCIの2回の失敗の原因。
- Ubuntu 26.04の入れ子のユーザー名前空間の制限が、評価の実行のsandboxにも影響するか。
- `audit` スキルを実際に実行したことがあるか。

## 付録：出典

### リポジトリと端末（2026-12-11に読んだ。一次）

- ADR：`docs/adr/` の0001、0002、0004、0012、0016。
- 変更：`openspec/changes/archive/` の45変更と `openspec/changes/retire-uskn-loop/` の `proposal.md` と `grilling.md`。とくに次の変更を読んだ。
  - `2026-09-05-session-journal`、`2026-09-14-journal-local-only`、`2026-09-26-retire-session-journal`。
  - `2026-09-25-fork-skills-model-effort`、`2026-09-26-opus55-prompt-diet`、`2026-09-26-retire-obsolete-skills`。
  - `2026-09-26-fix-hook-bugs`、`2026-09-26-deps-real-pinning`。
  - `2026-10-11-add-loop-run`、`2026-11-03-sandbox-rules-revisit`。
- スキル：`skills/` の31の `SKILL.md`。とくに `audit`、`audit-writing`、`cleanup`、`onboard-harness` を読んだ。
- スキル：`ok`、`spec`、`verify`、`ja-writing`、`git/commit` も読んだ。
- hook：`plugins/uskn-harness/hooks/hooks.json` と `plugins/uskn-harness/README.md`。
- hook：`hooks/scripts/verify-gate.sh`、`hooks/scripts/lib/common.sh`、`hooks/scripts/diff-check.sh`。
- インストーラと検証：`bin/uskn-harness`、`bin/tests/`、`plugins/uskn-harness/hooks/tests/`、`Makefile`。
- その他：`.github/workflows/verify.yml`、`deps.json`、`README.md`。
- テンプレート：`templates/user/settings.json`、`templates/user/CLAUDE.md`、`templates/repo/AGENTS.md`。
- 未マージのブランチ `worktree-cc-audit` の `bin/uskn-cc-catchup`（`git show fc38d06:bin/uskn-cc-catchup`）。
- 同じブランチの `skills/cc-catchup/SKILL.md`（`git show fc38d06:skills/cc-catchup/SKILL.md`）。
- `git log --all`、`git rev-list --count HEAD`、`git log --grep=revert`、`git branch -a --contains fc38d06`。
- `gh pr list --state all`、`gh issue list --state all`、`gh pr view 10`、`gh issue view 5`、`gh issue view 9`。
- `gh run list --limit 200`、`gh run view 40120675259 --log-failed`、`gh run view 45642750504`。
- `gh repo view`（リポジトリが公開であることを確かめた）。
- `claude --version`、`claude plugin eval --help`、`claude plugin --help`。
- 端末の状態：`~/.local/state/uskn-harness/sessions/` のファイルの種類と数。`~/.claude/projects/` のファイルの数と容量。このセッションのtranscriptの行の種類とキー。

### 公式文書（2026-12-11に取得。一次。各ページに更新日の記載なし）

- https://code.claude.com/docs/en/plugin-evals.md（取得し直して同一を確認）
- https://code.claude.com/docs/en/plugins/measure.md
- https://code.claude.com/docs/en/plugins/loading.md
- https://code.claude.com/docs/en/skills.md
- https://code.claude.com/docs/en/sessions.md
- https://code.claude.com/docs/en/settings-reference.md
- https://code.claude.com/docs/en/costs.md
- https://code.claude.com/docs/en/commands.md
- https://code.claude.com/docs/en/headless.md
- https://code.claude.com/docs/en/monitoring-usage.md
- https://code.claude.com/docs/en/routines.md
- https://code.claude.com/docs/en/desktop-scheduled-tasks.md
- https://code.claude.com/docs/en/github-actions.md
- https://code.claude.com/docs/en/sandboxing.md

### 他の調査とリポジトリの調査文書（二次）

- `current-assessment.md`（2026-12-10）：月ごとのコミット数と、初期構築の15変更の区切り。
- `trend-research.md`（2026-12-10）：外部の研究と動向。この文書では使っていない。
- `docs/loop-engineering-2026-09.md`：arXiv 2607.25152（2026-07-27）の数値の引用。論文そのものは読んでいない。
