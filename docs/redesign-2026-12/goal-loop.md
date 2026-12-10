# コーディング時に既定でgoal相当の継続を行う設計（2026-12-11）

所有者の要望（原文）は次のとおり。

> コーディング時はデフォルトで goal コマンド相当のループを回すようにしたい（明示的にループしない指示はできるように）
本書は事実（出典つき）と見解を分けて書く。出典はすべて2026-12-11に取得した一次資料である。
取得した写しの置き場は次のとおり（セッションのscratchpadで、消える）。

```text
/private/tmp/claude-501/-Users-uskn-Repos-uskn-harness/c4031e57-8895-459a-8870-bde25abdd3fc/scratchpad/goal-work/
```

手元のClaude Codeは2.1.332である。文書は2.1.341までの版を反映しているので、版の差がある記述には版を書く。

## 0. 結論（見解）

1. ネイティブの `/goal` は既定にできない。`/goal` は組み込みのコマンドで、利用者が打つものである。モデルが呼ぶ経路も、hookが起動する経路も、設定の既定値も文書に無い（1.3節）。
2. 既定のループは、verify gateを広げた1本のStop hook（command型）で実現する。仮の名前を `<goal-gate>` とする。会話で作業ツリーが変わったターンを「コーディング」とみなし、完了条件を満たすまで止まらせない。
3. 完了条件の既定は「検証規約が通る」である。エージェントが作業の初めに確認コマンドつきの目標を置けば、それも条件に加わる。置き場はプラグインのコマンド `<uskn-goal>` とセッションの状態ファイルである。OpenSpecのchangeを結び付ければ、tasks.mdの未完了項目も条件に入る。
4. 明示の解除は、所有者のプロンプトに「ループなし」と書くことで行う。UserPromptSubmitのcommand hookが文字列を照合して記録する。再開は「ループあり」と書く。
5. 上限は、所有者の1プロンプトあたり継続6回、作業ツリーが2回続けて変わらなければ打ち切り、の2つとする。Claude Code自身の上限（道具を呼ばない継続8回）は最後の防壁として残る。
6. モデルによる判定（prompt型、agent型、`/goal` の評価役）は既定に入れない。`/goal` は、所有者が長い作業のときに自分で打つ道具として残す。agent型の判定は自己改善の評価の中で、決定的な検査だけの構成と比べてから採否を決める。
7. verify gateは置き換える（同じスクリプトを広げる）。Stop hookを2本にすると、ブロックの数え方と検証の実行が二重になるためである。
8. fail-to-passはStopの既定に入れない。費用を測る前にStopへ入れない、という第2段階の検証の修正に従う。エージェントが置く目標の確認コマンドとして使うことはできる。
9. 外側のループ（`claude -p`、ユーザー層を読まない）では、このhookは働かない。完了の定義は `AGENTS.md` と検証規約に書き、外側のループの製品が使う。ADR-0016の決定3と4のとおりである。

## 1. 事実：`/goal` とは何か

出典は次のとおり。どれも一次資料で、全文を取得して読んだ。

- https://code.claude.com/docs/en/goal.md
- https://code.claude.com/docs/en/commands.md
- https://code.claude.com/docs/en/hooks.md
- https://code.claude.com/docs/en/hooks-guide.md
- https://code.claude.com/docs/en/changelog.md
- https://code.claude.com/docs/en/settings-reference.md
- https://code.claude.com/docs/en/env-vars.md
- https://code.claude.com/docs/en/skills.md
- https://code.claude.com/docs/en/headless.md
- https://code.claude.com/docs/en/workflows.md
- `claude --help`（2.1.332）

### 1.1 設定と駆動

- `/goal <条件>` で完了条件を置く。条件は4,000文字まで。1セッションに1つで、新しい条件は古い条件を置き換える（goal.md）。
- 置いた時点で、条件そのものを指示として1ターンが始まる。別のプロンプトは要らない（goal.md）。
- 仕組みは「セッションに限ったprompt型のStop hook」である（goal.md、hooks.mdのStopの節）。ターンが終わるたびに、条件と会話の全体を「small fast model」（既定はHaiku系）に送る。
- 評価役の判定は3種類である。「未達」なら理由を指示として次のターンが始まる。「達成」なら目標を消し、記録を残す。「不可能」なら目標を消し、失敗の記録を残す（goal.md）。
- 評価役は道具を呼ばない。コマンドの実行もファイルの読み取りもせず、会話に出た内容だけで判定する（goal.md）。そのため条件は「`npm test` が0で終わる」のように、会話に出る結果で書くよう文書は勧めている。
- 評価役のモデルは `ANTHROPIC_DEFAULT_HAIKU_MODEL` で変えられる。この変数は他の背景処理のモデルも変える（goal.md）。評価のトークンは本体のターンと別に課金される（goal.md）。
- 権限モードは変えない。無人で回すにはauto modeを併用する（goal.md）。

### 1.2 上限、終了、解除、報告

- 反復の回数、時間、トークンに組み込みの上限は無い。上限を置くには「or stop after 20 turns」のように条件の文に書く。評価役はそれを会話から判定する（goal.md）。
- 進展の無い継続は止まる。道具を呼ばないターンが続くと、警告を出して制御を利用者に返す。目標は残る（goal.md）。仕組みはStop hookの連続継続の上限で、既定は8回である。道具を呼ぶたびに数え直す。`CLAUDE_CODE_STOP_HOOK_BLOCK_CAP` で変えられる（hooks.md、env-vars.md）。
- 解除は `/goal clear`。別名は `stop`、`off`、`reset`、`none`、`cancel`。`/clear` でも消える（goal.md、commands.md）。
- 回復できない誤り（認証の失敗、残高切れ、圧縮で解けない文脈あふれ、使えないモデル）では目標が自動で消える（goal.md、2.1.234）。その他の誤りでは目標が残り、対話のセッションでは再試行か一時停止をする（2.1.269以降）。
- 背景の作業（subagent、背景のシェル）が動いている間は評価を飛ばす。30分待つと確認のターンが入る。間隔は `CLAUDE_CODE_GOAL_CHECKIN_MINUTES` で変えられる（goal.md、env-vars.md）。
- 報告は次のとおり。実行中は `◎ /goal active` の表示が出る。各判定は記録に残り、Ctrl+Oで理由が見える。引数なしの `/goal` は条件、経過時間、評価したターン数、トークン量、最新の理由を表示する（goal.md）。
- `--resume` と `--continue` で、目標は回数と時間を0に戻して復元される（goal.md）。

### 1.3 実行経路

- `claude -p "/goal ..."` は、1回の呼び出しでループを最後まで回す（goal.md、2.1.139の変更履歴）。
- デスクトップアプリ、Remote Control、クラウドのセッション（Claude Code on the web）で動く。クラウドについては2.1.341の修正項目が `/goal` を使う前提で書かれている（changelog.md）。
- 利用の条件はhookと同じである。settingsのhookと同じ信頼の規則に従う（goal.md）。
- `disableAllHooks` か `allowManagedHooksOnly` があると使えない（goal.md、settings-reference.md）。
- `--bare` の下での可否は文書に書かれていない。`--bare` は「Claude Codeに組み込みの機能は影響を受けない」とCLIの説明にある。これを根拠に動くと推定するが、未確認である。
- subagentとWorkflowの中で `/goal` を置く手段は文書に無い。subagentのfrontmatterのStop hookはSubagentStopに変わる（hooks.md）。
- モデルが `/goal` を呼べるか：commands.mdで `/goal` は組み込みのコマンドとして載り、bundled skillの印が無い。skills.mdは「多くの組み込みのコマンドは固定の処理を実行する」と書き、モデルが呼べるのはskillだと読める。このセッション（2.1.332）のSkill道具の一覧にも `goal` は無い。モデルが呼ぶ経路は、確かめた範囲の文書に無い。
- hookが `/goal` を起動できるか：UserPromptSubmitはプロンプトを置き換えられず、文脈を足すだけである（hooks.md）。SessionStartの `initialUserMessage` は `-p` で最初の発話を与えるが、組み込みのコマンドとして解釈されるかは書かれていない（未確認）。
- 設定の既定値として目標を置く項目は、settings-reference.mdとenv-vars.mdに無い。

### 1.4 関連する仕組み

- Stop hookのcommand型：`decision: "block"` と `reason` で止まるのを拒む。入力に `stop_hook_active`、`last_assistant_message`、`background_tasks`、`session_crons` が入る（hooks.md）。
- prompt型のhook：入力JSONと指示文をモデルに送り、`{ok, reason, impossible}` を受け取る。既定の時間切れは30秒（hooks.md）。モデルに渡るのはhookの入力JSONである。会話の全体ではない。Stopの入力で本文として読めるのは `last_assistant_message` だけである（hooks.md）。
- agent型のhook（実験的）：subagentがRead、Grep、Globで調べ、最大50ターンで判定する（hooks.md）。Bashを持たないので、テストを自分で実行できない（hooks.mdの説明は「Read, Grep, and Glob」）。
- skillのfrontmatterのhook：モデルかユーザーがskillを呼んだ時点で登録される。`/clear` までセッションに残る（hooks.md「Hooks in skills and agents」）。
- 見解：Stop hookを持つskillをモデルが呼べば、モデルは自分でループを始められる。
- UserPromptSubmit：所有者の入力のほか、`/loop` の反復、背景のsubagentの報告、他のセッションからのメッセージでも動く（hooks.md）。
- `/loop`：時間の間隔で同じプロンプトを繰り返す。完了条件は持たない（goal.md、scheduled-tasks.md）。
- auto mode：1ターンの中の道具の承認を省くだけで、次のターンは始めない（goal.md）。
- Workflow道具：スクリプトの中で「検査が通るまで直す」型のループを書ける（workflows.md）。Workflowが起こすagentでhookが動くかは文書に書かれていない（facts-eval.mdと同じく未確認）。

## 2. 事実：ハーネスの現状

- verify gate（`plugins/uskn-harness/hooks/scripts/verify-gate.sh`）はプラグインのStop hookである。会話の始めの作業ツリーの指紋（`baseline`）と比べて変わったときだけ動く。
- 実行するのは `make verify-fast`、`make verify`、`pnpm run verify`、`npm run verify` のうち最初に見つかったものである。失敗すると1ターンに3回までブロックし、4回目は `systemMessage` で失敗のまま終わると伝える。
- subagent（`agent_type` がある）、`USKN_SKIP_VERIFY=1`、gitの外、検証規約の無いリポジトリでは動かない。
- 作業ツリーが前回の失敗から変わっていなければ、検証を再実行せず前回の結果を使う。
- ADR-0016の決定5は、外側のループの無い端末の検査を「verify gate、`/goal`、`audit` スキル」とした。決定4は、無人の実行でも守らせる決まりをリポジトリの規約に置くとした。
- ADR-0016の「後回し」に、差分の検査（`uskn-diff-check`）をverify gateに入れる案がある。理由は、Stop hookが止める以外の形で結果を渡せず、例外を宣言する仕組みも無いことである。
- `/ok` skillは `disable-model-invocation: true` を持つ（`skills/ok/SKILL.md`）。
- 提案は次の入力を名指しして終える決まりである（`templates/user/CLAUDE.md`）。
- 2026-09-26の変更で、`nessun-dorma` はネイティブの `/goal` が代わるとして削除された（`openspec/specs/git-workflow-skills/spec.md`）。

### 2.1 見解：既定のgoalループが足すものと重なるもの

- 重なるもの：verify gateはすでに「検証が通るまで止まらせない」決定的なループである。条件が検証規約で足りる作業では、既定のgoalループは新しいことをしない。
- 足すもの：作業ごとの完了条件（特定のテスト、受け入れ条件、OpenSpecのtasks）。検証規約は既存の検査が通ることを確かめる。依頼された作業を終えたかは確かめない。
- 足すもの：上限の考え方の変更。今の3回はターンごとで、作業全体の上限ではない。
- `/goal` との相互作用（推定、未確認）：`/goal` の継続もStop hookのブロックなので、次のStopで `stop_hook_active` が `true` になると考えられる。そうであれば、verify gateの3回の数は `/goal` の実行全体を通して積み上がる。3回を使い切ると、その後のターンでverify gateは止めなくなる。

## 3. 選択肢

### 3.1 (a) 指示で、作業の初めに `/goal` を置かせる

- 完了条件の出どころ：エージェントが依頼から書く。
- 成り立たない点：モデルは `/goal` を呼べない（1.3節）。指示を書いても、エージェントは所有者に「`/goal ...` と打ってください」と頼むことしかできない。所有者の手間が増え、既定にならない。
- 変形 (a')：モデルが呼べるskillを作り、frontmatterにStop hookを置く。skillを呼んだ時点でループが始まる。ただし既定にするには、指示か別のhookでskillを呼ばせる必要がある。呼び忘れればループは始まらない。

### 3.2 (b) UserPromptSubmit hookがコーディングの依頼を見分けて目標を差し込む

- 成り立たない点：プロンプトを `/goal` に書き換えられない（1.3節）。差し込めるのは文脈だけである。
- 見分け方の問題：日本語の依頼を正規表現で「コーディングかどうか」に分けるのは誤りが多い。prompt型のUserPromptSubmitは文脈を足せず、`ok: false` でターンを終わらせるだけである（hooks.md）。
- このhookはsubagentの報告や `/loop` の反復でも動く（1.4節）。
- 役に立つ部分：解除の語（「ループなし」）の照合には向く。文字列の完全一致なら誤りは少ない。

### 3.3 (c) Stop hookで完了を判定する（verify gateを一般化する）

- 「コーディング」の判定：作業ツリーが会話の始めから変わったかで決める。verify gateがすでにこの判定を持つ。依頼の文を分類しなくて済む。
- 完了条件の出どころ：検証規約（常に）、エージェントが置く目標の確認コマンド、OpenSpecのtasks.md、のちに `uskn-diff-check` とfail-to-passの検査。
- command型の利点：決定的で、batsで試験でき、費用は検査の実行時間だけである。
- prompt型の限界：受け取るのは `last_assistant_message` だけである。エージェントの「終わりました」という主張を読んで判定することになる。`/goal` の評価役より材料が少ない。
- agent型の限界：実験的で、Bashが無いのでテストを実行できない。毎回のStopで最大50ターンのsubagentが動き、会話だけの質問のターンでも費用がかかる。Stopでは `if` による絞り込みが使えない（facts-eval.md D節）。

### 3.4 (d) 設定の既定値

- 存在しない（1.3節）。

### 3.5 (e) 無人の実行は外側のループに任せる

- `claude -p "/goal ..."` で1回の呼び出しの中でループが回る（1.3節）。外側のループの製品は、ハーネスと関係なくこれを使える。
- ADR-0016の決定3により、ハーネスは外側のループの製品の名前とAPIを書かない。ハーネスが渡せるのはリポジトリの規約、つまり `AGENTS.md` に書く完了の定義と検証規約である。
- プロジェクトの `.claude/settings.json` のhookは `--bare` 無しの `-p` と単一リポジトリのクラウドで動く。しかし製品リポジトリは規約の物しか持たない、という制約（`AGENTS.md` のHard constraints）があり、hookを置くには制約の変更が要る。`--bare` は将来 `-p` の既定になると予告されている。

### 3.6 比較（見解）

| 案 | 既定にできるか | 完了条件 | 解除 | 主な失敗 | 判定 |
|---|---|---|---|---|---|
| (a) 指示で `/goal` | できない | 依頼から | `/goal clear` | 所有者の手間 | 退ける |
| (a') skillのStop hook | 呼び忘れで外れる | skillの引数 | `/clear` か状態ファイル | 呼び忘れ | 部品として使わない |
| (b) UserPromptSubmitで注入 | 分類の誤り | 依頼から | 語で | 誤分類 | 解除の照合だけに使う |
| (c) command型Stop | できる | 検証、目標、tasks | 語で | 条件の弱さ | 採る |
| (c) prompt型、agent型Stop | できる | 最後の発話 | 語で | 主張の読み取り、費用 | 実験に回す |
| (d) 設定 | 項目が無い | なし | なし | なし | 該当なし |
| (e) 外側のループ | 製品次第 | `AGENTS.md` | 製品次第 | ハーネスの外 | 規約だけ整える |

## 4. 推奨の形（見解）

### 4.1 置き場

- `<goal-gate>`：`verify-gate.sh` を広げたStop hook。置き場はプラグイン `plugins/uskn-harness/` で、ユーザー層の設定として動く。新しい語なので、採るときは先に `openspec/glossary.yml` へ足す。
- `<uskn-goal>`：プラグインのコマンド（ADR-0005の形）。エージェントが目標を置き、見て、消すのに使う。状態は `sessions/<id>/goal` に書く。
- 解除の照合：UserPromptSubmitのcommand hook。照合だけをするので、30秒の時間切れに収まる。
- `templates/user/CLAUDE.md` に足す1行は次のとおり。

  > コーディングの作業は、初めに `<uskn-goal> set` で完了条件と確認コマンドを置く。所有者が「ループなし」と書いたときは置かない。

- 製品リポジトリの `AGENTS.md`（`templates/repo/AGENTS.md`）：完了の定義を1節で書く。外側のループと人間が読む。

### 4.2 何をもって完了とするか

`<goal-gate>` は、会話の始めから作業ツリーが変わったターンの終わりに、次をすべて満たすときだけ止まるのを許す。

1. 検証規約が通る。今のverify gateと同じで、`verify-fast` を優先する。
2. エージェントが目標を置いていれば、その確認コマンドが0で終わる。例：`<uskn-goal> set --check "pnpm vitest run src/auth" "ログインの失敗時に再試行する"`。
3. 目標にOpenSpecのchangeが結び付いていれば、そのtasks.mdに未完了の `- [ ]` が無い。`/opsx:apply` の手順が結び付ける。
4. （第2段）`uskn-diff-check` がテストの削除やskipの追加を報告しない。例外は目標に `--allow "<理由>"` で宣言でき、宣言は記録に残る。ADR-0016が後回しにした「例外の宣言」をここで解く。

目標が無いときは1だけが条件になる。これが「既定で常に回る」部分である。目標を置くと2と3が加わる。

### 4.3 止まるのを許す例外

- 所有者が「ループなし」と書いた後。ブロックせず、未達の内容を `systemMessage` で報告する。
- エージェントが所有者の判断を待つとき。最後の発話の最終行が決まった印（仮に「入力待ち：」で始まる行）なら許す。`/ok` で答える提案、grillingの質問、権限の外の操作の依頼がこれに当たる。指示にこの印の使い方を書く。
- 背景の作業が動いているとき（`background_tasks` が空でない）。`/goal` と同じく判定を次のターンへ送る。
- subagentのStop、gitの外、検証規約の無いリポジトリ、`USKN_SKIP_VERIFY=1`。今のverify gateと同じである。

### 4.4 上限

- 所有者の1プロンプトあたり、ブロックは6回まで。数は解除の照合と同じUserPromptSubmit hookが0に戻す。今の「ターンごとに3回」を置き換える。
- 進展の打ち切り：ブロックの後に作業ツリーの指紋が変わらないまま次のStopが来たら、2回目でブロックをやめる。今の「同じ木なら前回の結果を使う」処理を広げる。
- 上限で止まるときは `systemMessage` で「未完了のまま止まる」と、残った条件を報告する。
- Claude Codeの8回の上限は、道具を呼ばない継続にだけ掛かる。`<goal-gate>` の6回の上限は、それより先に作動する。

### 4.5 解除の書き方と記録

- 所有者のプロンプトに「ループなし」が含まれたら、そのセッションの以後のStopでブロックしない。「ループあり」で戻す。範囲をプロンプト単位にするかは所有者に確かめる（7節）。
- シェルから外すには `USKN_NO_LOOP=1`。`USKN_SKIP_VERIFY=1` は検証そのものを止める既存の変数として残す。
- 記録は `sessions/<id>/loop-off`（解除した時刻と `prompt_id`）と、自己改善の設計の `outcomes.jsonl` の1行。文、パス、コマンドは記録しない（redesign-selfimprove-design.md 3.5節の方針）。

### 4.6 verify gate、`/goal`、TDD、fail-to-passとの組み合わせ

- verify gate：置き換える。`verify-gate.sh` を `<goal-gate>` に広げ、openspecの `verify-gate` の仕様を改める。2本のStop hookは、同じ検証を2度実行し、数を別々に持つことになる。
- `/goal`：残す。所有者が長い作業のときに自分で打つ。`<goal-gate>` と同時に働き、両方がブロックすればエージェントは両方の理由を受け取る。ADR-0016の決定5の3つの検査は、そのまま成り立つ。
- TDD：`test-driven-development` skillの赤の段階で、エージェントは新しいテストを目標の確認コマンドに入れる。確認コマンドが初めから通る場合はテストが弱いので、`<uskn-goal> set` が最初の実行の結果を記録し、初回から0なら警告する。これは「赤を見た」ことの安い近似である。
- fail-to-pass：Stopの既定には入れない。まずこのリポジトリの `verify-fast` で費用を測り、その後に製品のStopへ入れるかを決める（phase2-digest.mdの修正）。`<verify-f2p>` ができれば、目標の確認コマンドとして使える。pre-pushのgit hookとCIが主な置き場である。

### 4.7 実行経路ごとの挙動

| 経路 | `<goal-gate>` | `/goal` | 完了の定義の置き場 |
|---|---|---|---|
| 手元の対話（プラグインあり） | 働く | 所有者が打てば働く | ユーザー層とリポジトリ |
| 所有者が手で打つ `claude -p`（`--bare` 無し） | 働く（ユーザー層を読む） | `-p "/goal ..."` で働く | 同上 |
| 外側のループの `claude -p`（ユーザー層を読まない） | 働かない | 製品が使えば働く | `AGENTS.md` と検証規約 |
| `--bare` | 働かない | 推定で働く（未確認） | `AGENTS.md` を明示で渡す |
| クラウドのセッション | 働かない（ユーザー層が無い） | 働く | `AGENTS.md` と検証規約 |
| subagent | 働かない（主のStopで確かめる） | 置けない | 主の会話 |
| Workflowのagent | hookが動くか未確認 | 置けない | スクリプトの中のループ |
| 閉じた環境 | 今のverify gateと同じ扱い | hookの規則に従う | 同左 |

## 5. 失敗の型と対策（見解）

- 終わらないループ：6回の上限、進展の打ち切り、Claude Codeの8回の上限の3段で止める。止まるときは必ず理由を報告する。
- 早すぎる勝利宣言：完了を決めるのは確認コマンドの終了コードで、エージェントの発話ではない。目標が無いときは検証規約だけなので、「頼まれたことを終えた」は確かめられない。この穴は指示（目標を置く）と、置かなかった率の計測で扱う。
- 完了の検査をごまかす：テストの書き換えはClaudeの近道の79%超を占めた（redesign-tdd-backpressure.md、ImpossibleBench）。確認コマンドを後から弱める、tasks.mdに印だけ付ける、テストを消すことが起こりうる。対策は3つある。`<uskn-goal>` が確認コマンドの変更を記録すること、第2段で `uskn-diff-check` を条件に入れること、`audit` と人のレビューで確かめることである。
- 待つべき場面で進んでしまう：`/ok` の提案やgrillingの質問の後にブロックすると、エージェントが自分で答えを決める。「入力待ち：」の印で許す。印の乱用（ループから逃げる）は、印で止まった数とその後の所有者の応答で測る。
- AskUserQuestion：1ターンの中で答えを待つ道具で、Stopは起きない。影響は無いと考える（未確認）。
- 誤った解除：「ループなし」を引用した文（例：本書を貼った依頼）で外れる。記録が残るので、`/goal` の状態表示と同じく `<uskn-goal> status` で確かめられるようにする。
- 費用：継続1回は本体のモデルの1ターン分の費用になる。上限6回は、最悪で依頼1件あたり6ターンの追加である。

## 6. 測るもの（見解）

自己改善の設計（redesign-selfimprove-design.md）の `outcomes.jsonl` に、Stopごとに1行を書く。

- 所有者の1プロンプトあたりの継続の回数と、その分布。
- 止まった理由：完了、上限、進展なし、入力待ちの印、解除、背景の作業。
- ブロックの理由の種類：検証、確認コマンド、tasks、差分の検査。
- 目標を置いた率：作業ツリーが変わったプロンプトのうち、`<uskn-goal> set` があった割合。
- 確認コマンドが初回から通った率（テストが弱い兆候）。
- 所有者の促しの無い完了：「完了」で止まった後、次の所有者のプロンプトが同じ作業の直しでない割合。判定は手で標本を見るか、次のプロンプトの後に同じ確認コマンドが再び失敗したかで近似する。
- 費用：transcriptの使用量から、継続のターンのトークン量を足す。transcriptの欄の名前は確かめていない（未確認）。
- 比較：導入前の2週間を基準にする。agent型の判定を足す案は、評価ケースでA/Bに比べてから決める。

## 7. 所有者に決めてほしいこと

1. 解除の範囲：「ループなし」の適用範囲を、セッションの残り全体とするか、そのプロンプトだけとするか。推奨はセッション全体。
2. 解除の強さ：「ループなし」で検証の失敗のブロックも止めるか。推奨は止める。検証の結果は報告として残る。
3. 上限：1プロンプトあたり6回でよいか。
4. 入力待ちの印：最終行の「入力待ち：」でよいか。別の語にするか。
5. verify gateを `<goal-gate>` に置き換え、仕様 `verify-gate` を改めてよいか。
6. 製品リポジトリの `AGENTS.md` に「完了の定義」の節を足してよいか。外側のループの製品はこれを読む。

## 8. 確かめられなかったこと

- `--bare` の下で `/goal` が動くか。CLIの説明からの推定だけである。
- モデルが `/goal` を呼ぶ経路が本当に無いか。文書に経路が無く、このセッションのSkill道具の一覧に無いことは確かめた。実際に呼ばせる試験はしていない。
- SessionStartの `initialUserMessage` に `/goal` を書いた場合に、組み込みのコマンドとして解釈されるか。
- `/goal` の継続のStopで `stop_hook_active` が `true` になるか。2.1節の相互作用はこれに依存する。
- Workflowのagentでhookが動くか。
- transcriptから継続のターンの費用を取り出す欄の名前。
- 文書は2.1.341までを反映し、手元は2.1.332である。2.1.333以降の `/goal` の修正（クラウドの表示、デスクトップの `/goal clear` など）は手元に無い。
