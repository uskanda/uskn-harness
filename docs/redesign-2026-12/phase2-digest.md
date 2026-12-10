=== VERIFY tdd (redesign-tdd-backpressure.md) : holds-with-corrections
結論の骨格は成り立つ。手順の順序は全経路では確かめられないので、成果物の性質（fail-to-pass）を計算で確かめ、リポジトリの規約（make verify、CI）に置く。fail-to-passの確認は一次資料で再確認した。headless.mdの『--bareなしの-pはプロジェクトのhookを実行し、--bareは将来-pの既定になる』、cloud-environments.mdの読み込みの範囲、plugin-evalsの採点の種類、arXiv 2602.07900と2606.18168の数値、ImpossibleBenchの>79%、読み取り専用の効果、Opus 4.1の50%、System Cardの3〜6倍、約80%、96.9%は、どれも一致した。da137fcの試作も再実行して同じ結果（F→P 1件、12秒）を得た。所有者の決定との衝突は無い（ブランチ保護を要求しない、/okとTDDを残す、TLA+とgrillingを強制しない）。

直すべき点は4つある。1つ目は、赤と緑の木に.gitが無いことである。gitに依存するテストは黙って空振りするか、判定と関係ない理由で失敗する。試作の28948f2で実際に起きており、テストの約3分の1が該当する。2つ目は、CIで基底の版のスクリプトを実行しても書き換えは防げないことである。pull_requestではワークフローとMakefileがPRの版になる。この部分は『防止』でなく『検知』と書き直すべきである。3つ目は、mainへの直接pushでVERIFY_BASEがHEADに落ち、検査が素通りすることである。保護の無い小さなプロジェクトでは、ここが主要な経路になる。4つ目は、f2p-errorを証拠に数えることである。これにより、新規ファイルを足す変更はテストの強さに関係なくほぼ合格する。

ほかに、製品リポジトリのStop gate（フルのmake verify）へ費用を測る前に入れる順序は見直す。小さな変更の免除の置き場、tool_orderが赤を見ない点、9割という数値がこのリポジトリ限りである点も書き足す。報告が見落とした案で判断を変えうるのは、pre-pushのgit hookである。ブランチ保護が無くてもローカルでpushを止められ、Claude Codeの設定にも依存しない。
-- changes-recommendation/material:
- [material] 写した木には `.git` が無い。gitを呼ぶテストは、黙って空振りして通るか、判定とは関係ない理由で失敗する。試作の再実行でもこの現象が出た。F→Pの判定が汚れるので、木の中に `git init` と初期コミットを作るか、`GIT_DIR` と `GIT_WORK_TREE` を渡す手順が要る。このリポジトリのテストの約3分の1がgitに依存する。
- [material] `pull_request` イベントでは、ワークフローファイルもMakefileもPRのマージコミットの版が使われる。PRが `.github/workflows/verify.yml` を書き換えれば、基底の版を呼ぶ手順そのものを消せる。防げるのは、ワークフローを変えずに、スクリプトか設定の節だけを書き換える場合に限られる。`pull_request_target` なら基底のワークフローが使われるが、PRのコードを実行すると秘密情報が漏れる危険がある。しかも、ブランチ保護が無い以上、どちらにしても止める力は無い。この限界は『検知』として書き直すべきである。
- [material] このリポジトリのCIは `push: branches: [main]` でも動く。mainへの直接pushでは、checkoutの既定（depth 1）のもとで merge-base が HEAD自身になるか失敗し、`VERIFY_BASE` は `HEAD` に落ちる。差分は空になり、検査は素通りする。ブランチ保護を置かない小さなプロジェクトでは直接pushが普通なので、主な経路で検査が効かない。push イベントでは `github.event.before` を基底にし、`fetch-depth` を足す設計が要る。
- [material] 新しいファイルやモジュールを足す変更では、基底の木でテストがほぼ必ず f2p-error になる。そのため、テストの強さに関係なく、新規の機能はほぼすべて合格する。報告はこれを注記にとどめている。しかしエージェントの変更の多くは追加型なので、『強いセンサー』が一番弱い場面がちょうど主要な場面になる。対策は2つ考えられる。1つは、f2p-errorだけが証拠の変更を `no-red` 相当の注記以上に扱うこと。もう1つは、基底に空の実装（存在するが何もしない）を置いて判定による失敗を求めること。どちらかを設計に入れるべきである。
- [material] 製品リポジトリの雛形には verify-fast が無い。そのため、Stopのたびに『木の写し2つ＋選んだテストの2回実行』がフルのverifyに上乗せされる。Vitestとjest-expoでの所要時間は報告自身が未確認としている。費用を測る前に製品のStopへ入れる順序になっている。費用を測ってから決めるのは、このリポジトリの verify-fast だけである。製品でもStopには入れず、CIと外側のループ、PRの前の確認に限ってから広げる方が、合意済みの『測ってから』に合う。
-- missed:
- gitのpre-push（またはpre-commit）hookで `<f2p-check>` を実行する案。ブランチ保護が無い下で、ローカルで実際にpushを止められる唯一の手段になる。Claude Codeの設定に依存しないので、`claude -p`、`--bare`、他のエージェントでも動く。`core.hooksPath` を `make` やonboardで設定する。`--no-verify` はdenyルールで塞ぐ。報告が『止める力が無い』とした部分を変える可能性がある。
- CIのpushイベントで `github.event.before` を基底にした事後判定と、失敗時のissueや通知。直接pushの運用では、PR前提の設計より効く。
- 新規ファイルの変更に対して、基底に『空の実装（存在するが何もしない）』を置いて赤を取る方式。f2p-errorへの退化を避けられる。
- TypeScriptの製品では、F2Pの代わりか補助として、Strykerの差分の変異（`--incremental` か `--mutate` の行指定）をCIの定期ジョブに置く案。強さを直接測れる。
- Stop gateからは外し、外側のループの完了条件と `verify` スキル（PRの前）にだけ置く構成。毎ターンの費用を避けられ、ADR-0016の判断とも矛盾しない。
-- owner conflicts:
- ブランチ保護への依存は無い。報告は保護を置かない前提で書かれており、/okの廃止、TLA+の強制、grillingの既定化も含まない。
- 所有者は『TDDの実践をセンサーで担保したい』と求めた。報告の強いセンサーが担保するのは成果物の性質（fail-to-pass）で、手順の順序は定期の集計とevalでしか見ない。これは意図的な範囲の変更なので、『順序は止めない、測るだけ』を所有者に明示して承認を取る必要がある。
- 『製品リポジトリへ広げる』の段で `make verify` 経由のStop gateに入れると、測ってから導入するという合意の方向に反する。先にCIと外側のループで測るべきである。

=== VERIFY grilling-optin（面談を任意にする設計）の敵対的検証 : holds-with-corrections
結論の骨格は成り立つ。面談は既定で行わず、明示か勧めで始める。no-grillingとgrilling-guardは廃止する。/okは残す。判定の主な軸はユーザーに残る決定の数とする。OpenSpec 1.13.2のコードで確かめた事実として、schemaには任意の成果物という概念が無い。成果物grillingを残すと、grilling.mdの無い変更ではstatusが未完了になる。archive-pushはこの警告でcancelする規則を持つ。宣言しないgrilling.mdがvalidateを通ることも、コードと矛盾しない。標本7件の数は表と一致した。

直す点は次のとおり。(1) 2026-09-26の5変更は、Q3〜Q27を共有する1回の監査の面談で、面談は30回でなく26回になる。(2) ユーザー層の1行が「sizes the change ... for a large one」と書き、報告の中心の主張（大きさは軸でない）と矛盾する。(3) archiveを止める仕組みはCLIでなくプロンプト上の規則で、履歴ではdesign.mdの無い2件が通った。validateは成果物の完了を見ないので根拠にならない。(4) 移行の範囲から、hooks-json.bats、claude-plugin-packagingの要件、templates/repoのconfig注記が漏れている。(5) plugin evalで測るには、スキルをプラグインへ統合する作業が先に要る。(6) 公開の境界の照合は、bash 3.2のglobに頼らずgitのpathspecで行う。

所有者の決定とのずれが1点ある。S1とS2の組み合わせはハーネスのほぼ全変更で立ち、面談の勧めが実質の既定になる。決め直しうる代案は2つある。成果物をtriage.mdとして毎回書く案と、推奨つきの決定表を1ラウンドで示して/okで上書きする2段の案である。cloudのセッションへの影響は未確認である。
-- changes-recommendation/material:
- [material] これら5変更の記録は、どれも「第1ラウンド」の通し番号（Q3〜Q27）を引用する。共有理解はどれも「2026-09-25に/okで確認」である。2026-09-05の全体の面談と同じく、1回の監査の面談を分けて書いた記録と読むべきである。数え直すと面談は26回になる。質問数の区分は「10問以上」が10回中8回、「5〜9問」が12回中3回に変わる。付録で短い確認へ入れたdeps-real-pinningとretire-obsolete-skillsも、1回の大きな面談の一部になる。結論の向き（質問の多さが強い合図）はむしろ強まる。ただし、ファイル数の分析と、判定を変更ごとに当てはめた付録の前提が崩れる。
- [material] 提案の1行は「`/spec <idea>` sizes the change ... recommends the full interview for a large one」と書く。これは報告の中心の主張「判定の軸は大きさではなく、ユーザーに残る決定の数」（0節、2.6節、6.1節のS5）と矛盾する。常時ロードの行が大きさを軸として教えると、モデルは大きさで面談を勧める。文言を「lists the choices only the user can make; asks up to three; recommends the full interview when there are more, or when a new capability crosses a public boundary or cannot be undone」の趣旨に直す必要がある。直した後のバイト数は未確認。
-- missed:
- 成果物grillingを外さずに、毎回書く `triage.md`（判定の節と「推奨との関係」の列を持つ決定の表）へ置き換える案。openspec statusは常に完了になり、archive-pushを変えずに済む。センサーが読む記録の場所と見出しも、変更ごとに1か所に固定される。報告は判定の節を「記録の先頭」に置くとするが、OpenSpecでどのファイルに置くかを決めていない。
- archive-pushの手順5に、条件つきの成果物（design、grilling）の扱いを明記する案。readyのまま残っていても止めない。これで既存の不整合（design.mdの無い2件）も同時に正せる。この案なら、grillingを任意の成果物として残せる。
- 変更ごとにschemaを選ぶ案（`openspec new change --schema`）。面談する変更だけが、grillingを持つschemaを使う。
- 上限3問の「短い確認」と閾値S4≥4をやめる2段の案。毎回、推奨回答つきの決定の表を1ラウンドで示し、所有者が `/ok q2はB` で上書きする。所有者が頼んだときだけgrillingのラウンドへ進む。2026-09-25の監査は約25問を1ラウンドで示し、/okで確定した。番号付きの問いの約93%は推奨どおりだった（下限）。事前にS4を数える判断はモデルに不安定で（報告3.2節）、付録のS4は面談の後から数えた値である。この案は、判定が決められるかという問題そのものを消す。
- cloudのセッションという実行経路を扱っていない。cloudのセッションがユーザー層のプラグインと~/.claude/CLAUDE.mdを読むかは未確認である。読まない場合、/specも判定も1行も届かず、センサーの記録は対話の実行に偏る。
-- owner conflicts:
- ブランチ保護への依存、/okの廃止、TDDの廃止、TLA+の強制は見当たらない。
- 所有者の決定「grillingは既定で切る（明示するか、ハーネスが勧める）」と、精神の面でずれる。S1（ユーザーが呼ぶか見るものを足す）とS2（他のリポジトリや実行が読む規約）は、ハーネス自身のほとんどの変更で同時に立つ。当てはめでも30回中19回（数え直すと26回中16回前後）が「面談を勧める」になった。勧めに `/ok` で応じるのが楽な道なので、ハーネスのリポジトリでは実質的に面談が既定へ戻る。S2の定義を狭める（データの形式、API、他のリポジトリの必須の規約に限る）か、S1+S2だけでは短い確認に留めるかを決める必要がある。

=== VERIFY pstack : holds-with-corrections
pstack報告の事実の骨格は確認できた。PR #637は2026-10-16にpotetoがマージした。marketplaceの名前はcursor-plugins、項目はpstack、版は0.15.51である。pstackを最後に変えたコミットはaa9d1dfe（2026-12-04）で、main HEADのd618077と木のハッシュ345e9e6aが一致する。SHAによるピンにはClaude Code 2.1.324以降が要り、owner/repo@refの形も使える。60スキルのうち59がdisable-model-invocationである。hook、コマンド、設定ファイルは持たない。setup-pstackは~/.claude/rules/pstack-models.mdに書き、write-guardがそれを拒否する。衝突の4点（TDDは任意、尋ねずに進める、shippingのsquash mergeと--auto、PR書式）も一次資料で確かめた。上流のpluginを使い、merge系を外すという推奨は成り立つ。

直すべき点は次のとおりである。
(1) pstackが決めているのはPRのタイトルと本文で、commitの書式ではない。
(2) bug-fixのplaybookは、失敗する再現を修正より先に履歴へ入れるよう求めている。TDDとの衝突は、tddスキル、feature、refactoringに絞って書く。
(3) opening-a-prは全playbookの最後に実行され、尋ねずにpushし、draftでないPRを開く。そのため「望まないpushで打ち切る」規則と両立しない。段階2では実PRが約20件できる。PRを出させない指示、fork、拒否規則のどれかを先に決める必要がある。
(4) 段階1のevalについて。install済みのpluginを名前で指定すると、pstackにはevalケースが無いので走らない。case.yamlのpluginsでcloneを指す必要がある。また隔離によってCLAUDE.mdが読まれないので、TDD、日本語、/okの衝突は段階1では測れない。
(5) クラウドセッションではuser scopeとlocal scopeのpluginが使えない。この経路を書き足す。

見解として、TDDの順守は目視ではなく、evalのtool_order graderとTDDのセンサーで測るほうが、オーナーの決定に合う。ハーネス自身のmarketplaceにgit-subdirとshaで載せる方法をとれば、--sparseの未確認点を避けられる。
-- changes-recommendation/material:
- [material] opening-a-prは自分以外のすべてのplaybookの最後に実行される。worktreeでcommitを分け、利用者に尋ねずにdraftでないPRを開く。bug-fix、feature、refactoringの1回目の課題で、pushとPRの作成が起きる。段階2は課題10件を2つの腕で実行するので、製品リポジトリに実PRが約20件できる。この「望まないpush」を打ち切り条件と両立させるには、どれかを試行の条件として先に決める必要がある。候補は、PRを開かせない指示、試行用のfork（remote）、`gh pr create`/`git push` の拒否規則である。
- [material] 名前で指定したinstall済みのpluginを対象にすると、evalはそのplugin自身のeval dirにあるケースを使う。pstackはevalsを持たないので、そのままでは走らない。自分で書いたケースは、`case.yaml` の `plugins:` にピンしたcloneの `harness/pstack/claude-code` を相対パスで指定し、パスを対象にして実行する必要がある。また、evalの隔離では個人とプロジェクトの `CLAUDE.md`（およびそれに代わる指示ファイル）が読まれない。pluginは `CLAUDE.md` を持てない。そのため、ハーネスの腕にTDD、日本語、`/ok` の規則を入れられず、4.3節の衝突は段階1では測れない。「段階1で差が無ければ段階2を取りやめる」という打ち切りの判断は、この制約を書いた上で行うべきである。
- [material] クラウドセッションの経路が抜けている。user scopeやlocal scopeで入れたpluginは、クラウドセッションでは使えない。試行も、将来ハーネスのmarketplaceから配る形も、端末の対話セッションに限られる。これを適用範囲として書くべきである。`claude -p` については、`--bare` を付けなければ作業ディレクトリと `~/.claude` の設定を対話と同じく読む。そのため、local scopeのpstackが外側のループに入るかは、外側のループの製品が渡すフラグで決まる。headlessの文書は、`--bare` が将来 `-p` の既定になると書いている。
-- missed:
- 試行の初めから、ハーネス自身のmarketplaceに `git-subdir` 型の項目（url cursor/plugins、path harness/pstack/claude-code、sha d618077）を置いて入れる方法。cursor/plugins全体（約40MB、origin-appsを含む）を第三者marketplaceとして足さずに済み、未確認の「--sparseとSHAのrefの併用」を避けられる。合意済みの「plugin 1つとmarketplace」の方向の予行にもなる。
- TDDのセンサーを試行の計測に使う方法。`claude plugin eval` の `tool_order` grader（無料）で、テストの失敗の実行が編集より先かを判定できる。段階2では、redesign-tdd-backpressureが提案するセンサーを両方の腕で動かす。目視の代わりに計算で測れて、オーナーの「TDDにセンサーを」の決定と合う。
- pstack全体ではなく、強い部品（bug-fix playbook、interrogate、correct、no-prose、evalのplaybook）だけを `deps.json` の `forks` に取り込むか、日本語と/okに合わせて書き換えて試す方法。作法の衝突（言語、PR書式、尋ねない、opening-a-prの自動PR）の大半は poteto-mode と worker.md に由来する。部品単位なら、衝突の除去と部品台帳のアブレーションが同時にできる。
- 段階2を製品リポジトリではなく、製品リポジトリの使い捨てのfork（またはremoteを差し替えたclone）で実行する方法。opening-a-prの自動push・PRを実害なしで許せるので、pstackを手を加えない状態のまま測れる。
-- owner conflicts:
- /ok：決定7の6は、pstackの腕で「尋ねずに進める」を許すかをオーナーに問う形になっている。試行の変数として測るのはよい。ただしオーナーは/okを残すと決めているので、許すのは試行の腕の中だけで、採用時の既定にはしないと明記すべきである。
- ブランチ保護：報告はブランチ保護に依存していない。merge系のplaybookを外す推奨は、保護の有無を各リポジトリが決めるという決定と整合する。ただし、merge以外でもopening-a-prがpushとPR作成を無断で行う点は、保護の無い小さなリポジトリで直接効く（訂正3）。
- TDD：TDDは両方の腕で守らせるとしている。ただし順守の測り方がトランスクリプトの目視とgit履歴だけで、オーナーが求めるTDDのセンサーを使っていない。
- grilling：既定にしていない。TLA+：statechartは別枠で、強制していない。どちらも問題は無い。

=== VERIFY tla : holds-with-corrections
再確認で成り立った点は次のとおり。v1.7.4のjarを再取得し、sha256の936a2620…とリリースノートのsha1の一致を確かめた。v1.8.0はmasterへのpushごとにアセットを消して上げ直す（main.yml）。Java 11以上の記述、v1.7.4の終了コード、VS Code拡張のMCPの道具名と既定値、SysMoBenchとSIGOPSの数値（一致は約46%、不変条件は約41%、実行は30〜92%）も一次の出典と一致した。verify-gate.shの68〜71行にある競合も、コードのとおり実在する。pstackのstatechartは同じv1.7.4とsha256を固定し、3つの形式検証スキルは利用者だけが起動する。報告の3.1節はこの重なりを正しく扱っている。

直すべき点は次のとおり。(1) GitHubはv1.7.4をimmutableと扱わない。不変性はsha256のピンが担保し、v1.7.4は「固定された最新の版」と書くべきである。(2) verify gateはverify-fastを優先して実行する。verify-tlaをverifyにだけ入れると、Stop時の検査で走らない。(3) 「CIが最後に検証するので損害は小さい」という評価は、ブランチ保護の無い小さな製品では成り立たない。(4) クラウドのセッションとsandboxの中で、Javaとjarを取得できるかを検討していない。取得に失敗すると、verify-tlaは黙ってskipする。(5) Javaの版がtemurin-21で、pstackのtemurin-25とずれている。(6) ピンを2〜3か所に書くのに、ずれを検出するセンサーが無い。

TLA+を強制しないこと、/ok、TDD、grillingの既定とは衝突しない。推奨の骨格（規約、任意の検証、ピン、evalでの退役）は維持してよい。ただし、試行するpstackのスキルを先にスキルの腕に使い、自作は差が出たときだけにする順序のほうが、手間が少ない。
-- changes-recommendation/material:
- [material] verify-gate.sh は Makefile に verify-fast があればそちらを優先して実行する（36〜37行）。このハーネス自身は verify-fast を持ち、製品にも広がりうる。verify-tla を verify にだけ入れると、Stop時の検査で走らない。報告の「手元の速さの案」（tla/に差分が無ければ飛ばす）は、実質的に verify-fast の段として書く必要がある。
- [material] 所有者は、小さな製品ではブランチ保護を置かないと決めた。保護が無ければCIの失敗はマージを止めない。CIを最後の砦とする論拠は、保護のあるリポジトリでしか成り立たない。保護の無いリポジトリでは、verify gateとCIの通知を読む習慣が実際の防壁になる。損害の評価を「保護の有無で変わる」と書き直すべきである。
- [material] クラウドのセッションとsandboxの中の実行経路を検討していない。Javaとjarは mise install で github.com と Javaの配布元から取得する。クラウド環境にJavaやmiseがあるか、その通信が許可されているかは未確認である。手元のClaude Codeのsandboxでも、許可されていない取得先があれば初回の mise install は失敗する。そのとき VERIFY_STRICT=0 の verify-tla は黙って skip し、モデルが未検査のまま verify gate を通る。
-- missed:
- pstackの試行は決定済みである。先に statechart と create-formal-verification-skill をスキルの腕に使い、ハーネスは規約（tla/、verify-tla、ピン）だけを書く順序がある。evalでpstackに足りない点が出たときだけ自作スキルを書けば、自作の100〜150行の手間を後回しにできる。報告は自作を推奨にしてから比較するため、順序が逆である。pstackの3スキルは利用者だけが起動するため、自動で読み込ませたいなら paths 付きの薄い入口だけを自作する案もある。
- TypeScriptの製品では、fast-checkのモデルベーステスト（fc.commands）で並行や再試行の状態機械を直接検査する案がある。Javaが要らず、TDDのセンサーにそのまま乗る。報告はTLA+の補助としてだけ扱うが、状態空間が小さい設計ではTLA+の代わりになりうる。
- CIでは mise を使わず、actions/setup-java とsha256を確かめるjarの取得だけで済ませる案がある。製品の mise.toml を増やさずに済み、AGENTS.md の制約の改訂を小さくできる。
- VS Code拡張は自前のTLCを同梱している可能性がある（未確認）。対話の作業ではそれを使い、CIと verify だけをピンする分担も考えられる。
-- owner conflicts:
- 6.2節の「CIが最後に検証するので損害は小さい」と、8.6節の VERIFY_STRICT=1 による担保は、CIの失敗がマージを止めることを暗に前提にする。ブランチ保護を製品ごとに決め、小さな製品では置かないという決定の下では、この前提が崩れる。
- /ok、TDD、grillingの既定、TLA+の非強制とは矛盾しない。8.7節の1問はハーネスが勧めるだけで記録に残す形であり、「TLA+は勧めるが強制しない」と合う。5章で不変条件を性質ベーステストに写して最初の失敗するテストにする案は、TDDの決定と整合する。
- 製品リポジトリに tla/ と mise.toml を足す案は、AGENTS.md の Hard constraints（製品リポジトリに置くものの一覧）の改訂を要する。報告は9章の2でこれを明記している。

=== DESIGN /private/tmp/claude-501/-Users-uskn-Repos-uskn-harness/c4031e57-8895-459a-8870-bde25abdd3fc/scratchpad/redesign-selfimprove-design.md
推奨：自己改善の仕組みは、ループが計測して評価結果つきの変更案をdraftのPRで出し、所有者が採否を決める形を主にします。自動で適用するのは1種類だけです。各端末の sync は、評価に合格した main のコミットまでしか進みません。この「承認済みの版」は、人がマージし、評価にも通った版を指します。改善の単位は評価ケースです。観測した失敗を、今のハーネスで失敗するケースにしてから変更で通します。TDDと同じ順序です。

構成：
- 部品台帳 <ledger/parts.yml> に手で書く項目を置きます。仮説、センサー、評価ケース、仕込んだ違反、owner_keep、safety、retire_by、status です。
- 測った値は、ラッパーが loop/results ブランチの JSONL に追記します。台帳と結果はスクリプトで結合するので、ループが台帳を書き換える必要はありません。
- 評価ケースは plugins/uskn-harness/evals/ に置きます。今のスキルは symlink 配布のため、評価のときだけ一時ディレクトリにプラグインを組み立てます。
- 実行の固定値は次のとおりです。--model claude-opus-5-5 と --judge-model（Sonnet）を固定し、--threshold 0 を渡します。終了コード1を基盤の失敗だけに使うためです。合否は <bin/uskn-eval-compare> が2つの aggregate-result.json をケースごとの対で比べて決めます。plugin eval は版と版を比べないためです。
- 計装は、hookの判定、verify gate、f2p の結果、/ok の上書きの有無を outcomes.jsonl に1行ずつ記録します。文、パス、コマンドは記録しません。
- 基盤の層（AGENTS.md、make verify）は、<bin/uskn-foundation-eval> が合成のリポジトリを規約あり・なしで claude -p 実行して比べます。probe ケースは、AGENTS.md の目印が応答に届くかを Claude Code の版ごとに確かめます。

ループは5つです。
- (a) 追随：PR #10 の設計をそのまま使い、版の変更を起動の条件に足します。出力は最大3件の issue で、1回15ドル以下です。
- (b) PRの評価：基底の版と PR の版を3回ずつ実行します。1回2〜9ドルです。
- (c) 失敗からケースを作る：週1回、件数だけを集計します。新しいケースのディレクトリだけを追加する draft PR を出し、今の版での赤を確認して本文に書きます。
- (d) アブレーション：モデル更新時に5回ずつ実行し、全体から1部品ずつ外して比べます。
- (e) 退役：月1回、最大3件の削除 draft PR を出します。

2つの調査が分かれた点は次のように決めました。外部調査が挙げた3種のL3のうち、descriptionの自動調整はL2での実績を待ちます。auto memory はハーネスの部品ではないので扱いません。定期の処理は手元の1台にまとめ、PR評価だけをCIに置きます。CIに置くのは、認証情報を置く場合に限ります。

守り方：
- エージェントは --restricted と読み取りの道具だけで動きます。認証情報は持ちません。
- ラッパーがパスの許可リストで差分を検査し、loop/<kind>/<slug> にだけ push して draft PR を作ります。
- hook、権限、sandbox の設定、既存の評価ケースと採点、判定のスクリプトは、ループが変更しません。

統計：
- 3回ずつの対では 0/3 と 3/3 の差でも p=0.10 です。5回ずつなら 0/5 と 4/5 で p≈0.048 になります。
- 全体は符号検定で判定し、最初に A/A較正でノイズ幅を測ります。
- 判定不能のときは、新しい指針を採りません。既存の指針は、2つのモデルの版で続けて判定不能なら退役を提案します。センサーは仕込んだ違反の検出で確かめます。owner_keep の部品と safety の部品は残します。

導入：
- 1週目は計装、台帳10行、ケース3件、A/A較正、PR #10 のマージです。
- 1か月目は比較スクリプト、PR評価、基盤の評価、失敗からケースを作るループ、sync の留めです。pstack の試行の段階1もここに入れ、最初の実験として事前登録して実行します。pstack は59/60スキルが disable-model-invocation なので、pstack の腕は /pstack:poteto-mode で始めます。

費用はすべて見積もり（1回0.1〜0.5ドル）で、textlint は通過済みです。
-- Q:
- 評価とループに使える月額の上限はいくらですか。契約の利用枠を使いますか、API鍵で別に払いますか（推奨は、最初の1か月を上限100ドルで動かし、実測で決め直すことです）
- 定期の処理を集める常時起動の端末はありますか。macOSとLinuxのどちらで回しますか
- このリポジトリのCIに ANTHROPIC_API_KEY か CLAUDE_CODE_OAUTH_TOKEN を置いてよいですか。置かない場合、PRの評価は手元のコマンドで実行します
- 外側のループの製品は claude -p にどの選択肢（--bare、--setting-sources、権限モード）を渡していますか。基盤の層の評価の起動をこれに合わせます
- transcriptについて、手元のスクリプトで件数を数えることは許しますか。内容をモデルに読ませる分析は許しますか（推奨は件数だけを許すことです）
- 製品リポジトリの失敗から作るケースは、合成のリポジトリに縮めて公開のハーネスに置きますか（推奨）。それとも非公開のケースの置き場を作りますか
- 承認の経路は、draftを外す操作にしますか（推奨）。それとも /ok で承認したPRだけをラッパーがレビュー待ちに変えますか
- 唯一の自動適用として、sync が評価に合格した版までしか進まない仕組みを入れますか
- ループが作ったissueを、外側のループの製品に実装させてよいですか
- PR #10（uskn-cc-catchup）を今マージし、版の変更での起動などの4点を後から足してよいですか

=== DESIGN /private/tmp/claude-501/-Users-uskn-Repos-uskn-harness/c4031e57-8895-459a-8870-bde25abdd3fc/scratchpad/redesign-sandbox-profiles.md
推奨は、sandboxと権限の設定を用途に合わせて4つの段階に分けることです。`dev`（既定）、`wide`、`untrusted`、`unattended` の4つで、何を基準に分けるかは証拠の報告が挙げた3つの軸です。信頼できない内容があるか、人が見ているか、何を失いうるかで分けます。

作り方は、Claude Codeの設定の重ね方に合わせて2通りにします。配列（`excludedCommands`、`allow`、`allowWrite` など）は全スコープで結合され、上の層は要素を足せますが消せません。そのため、緩める段階は既定の上に `--settings` で足します。締める段階は、ユーザー層を読まない起動から組み立てます。

- `dev`：ユーザー層の `~/.claude/settings.json` そのもので、素の `claude` で起動するとこの段階になります。困りごとを減らす変更は3つです。1つ目は `allowLocalBinding: true` で、開発サーバーとMetroがポートを開けるようになります。2つ目はmacOSの `allowMachLookup` で、iOS Simulatorに要りますが、サービス名は未確認です。3つ目はbash-guardの規則5、8、9の削除です。外に出す道具は7個に絞り、`claude`、`uskn-harness`、`chezmoi` は `wide` へ移します。`Bash(git *)` のallowは読み取りの下位コマンドだけにして、gitの書き込みはclassifierに判定させます。`chezmoi` の書き込みと `uskn-harness sync` はaskルールにし、人の承認で動くようにします。`autoMode.soft_deny` で不変条件をclassifierに伝え、write-guardの代わりに `blockWritesOutsideWorkingDirectories` を試します。接続先は今と同じく全ホストに開いたままにします。
- `wide`：`claude-wide`（= `claude --settings ~/.config/uskn-harness/profiles/wide.json`）で起動します。ハーネスの開発と端末の管理のための段階で、sandboxを外して再実行するときは毎回人に確認します。
- `untrusted`：`claude-untrusted`（= `claude --restricted --tools ... --strict-mcp-config --settings untrusted.json`）で起動します。ユーザー層、プロジェクト、localの設定とハーネスのhookを読みません。接続先は許可リストに絞り、`allowUnsandboxedCommands: false` と `failIfUnavailable: true` にし、sandboxの中のコマンドは自動承認します。hookを持つ第三者のプラグインは、`claude plugin eval` か `srt` の中で試します。
- `unattended`：ハーネスはファイルを配らず、段階の形を記録するだけです（ADR-0016）。外側のループが `--setting-sources project` と自分の `--settings` を渡し、`--permission-prompts none` で動かします。動かす場所はコンテナ、VM、クラウドで、pushは外側が行います。

段階は、人が起動コマンドを選ぶことで切り替えます。セッションの中で緩めるのは、人が打つ `/add-dir`、`/sandbox`、`/permissions` に限ります。エージェントには「`claude-wide --continue` で起動し直してほしい」と報告させます。段階のファイルはsyncがsymlinkではなく写しで置き、`denyWrite` と書き込みのロックで守ります。

全段に残す不変条件は3つです。別リポジトリへ直接書かない、エージェントが自分の制限を緩めない、緩めるのは人の操作に限る、の3つで、それぞれの証拠と段階ごとの実装は報告に表で示しました。

外す仕組みは次のとおりです。bash-guardの規則のうち、sandboxに関わる8つを外します。規則6（archiveされていない統合の拒否）だけは、この設計の対象外として残します。閉じた環境の仕組みはすべて外し、`settings-admin.json` は統合します。スキル `sandbox-exclude` と `sandbox-allow-host`、インストーラの対応する部分も外します。ブランチ保護には頼りません。

移行は7つの手順（0〜6）で、1手順に1つの変更だけを入れます。まず1週間の基準値をとり、次にClaude Codeを2.1.341へ上げてから `dev` を入れます。測る指標は、sandboxを外した呼び出しの率（基準は846/5,733 = 15%、目標は5%未満）、原因の種類別・用途別の失敗数、hookの拒否数です。安全の側では、別リポジトリを指すgitや承認済みの外す指定の抜き取り検査も見ます。緩すぎると分かったら、deny/soft_denyを1行足す、外す指定にaskを足す、接続先を許可リストにする、外した規則を戻す、の順に段階的に戻します。

報告のJSON断片6個はすべてJSONとして読めることを確かめ、textlintも問題なしで通りました。
-- Q:
- dev の接続先をどちらにしますか。A案（推奨）は今のまま全ホストを許し、sandboxの中のBashもclassifierが判定する形で、移行の後にclassifierの待ちを測って決め直します。B案はよく使うホストだけを許可リストにし、sandboxの中は自動承認する形です。
- 閉じた環境（別のOSユーザーと端末の土台）は今も使っていますか。使っていなければすぐ外します（推奨）。使っていれば、その端末で unattended の起動が動くことを確かめてから外します。
- 製品リポジトリに、sandboxへの追加（接続先、allowMachLookup、外に出す道具）だけを持つ .claude/settings.json を置いてよいですか。クラウドのセッションと外側のループが読める層はこのファイルだけです。ただし AGENTS.md のHard constraintsとADR-0003を変えることになります。
- Claude Codeを2.1.341以降へ上げてよいですか。推奨は、設定の変更とは別の手順として先に上げることです。上げると、sandboxの中から ~/.ssh などを読めなくなります。
- エージェントに開発サーバーとiOS Simulatorを動かさせますか。推奨は動かさせる形で、dev に allowLocalBinding と allowMachLookup を入れます。自分で動かす場合は、2つとも外します。

=== VERIFY selfimprove_design : holds-with-corrections
骨格は成り立つ。計測して draft の PR で提案し、所有者が採否を決める形である。自動で適用するのは1つだけで、改善の単位は評価ケースにする。判定には正確検定を使う。plugin eval の CLI と文書の事実（閾値、終了コード、judge の既定の食い違い、実行の隔離、費用の例）は、help と公式文書で確かめた。Fisher の正確検定と符号検定の数値もすべて正しい。所有者の決定とも衝突しない（ブランチ保護は任意、/ok と TDD は残す、TLA+ は提示だけ）。

ただし、直すべき点が次のとおりある。
1. 提案するエージェントは、clone の中で evals/ を読める。保留ケースが漏れる。評価ケースは非公開の別リポジトリに分けるのがよい。
2. ループが足したケースの scaffold.sh が、レビューの前に sandbox の外で、所有者の権限で実行される。これは最大の穴であり、赤の確認をレビューの後に移す必要がある。
3. ループは台帳の safety と eval_cases、自分の手順のスキル（skills/cc-catchup）を変えられる。差分の検査を項目単位にする。
4. agents-md-reaches を plugin eval の probe に入れると、常に落ちる。その結果、sync の留めが永久に止まる。
5. 既定の10ターンと300秒、HOME が読めないこと（mise の道具）、CLAUDE_CONFIG_DIR では新しいログインが要ることを設計に入れる。費用の上限は2〜4倍に見直す。
6. 退行の規則は、PR 1件あたり20〜35%で誤って退行と出す。「判定不能なら退役を提案」という規則は、多くの指針を退役の候補にしてしまう。
7. pstack の比較は、without の腕が成り立たない。
8. sync の留めは、方向5（marketplace）の後は効かない。marketplace の stable ref に移すべきである。
9. PR #10 は衝突しており、そのままではマージできない。
-- changes-recommendation/material:
- [material] 読めないのは評価の対象のエージェントだけである。提案するエージェントは、ハーネスのリポジトリの新しい clone の中で Read、Grep、Glob を持って動く。このため plugins/uskn-harness/evals/ にある holdout を含むすべてのケースの prompt と採点を読める。保留ケースの意味が失われ、提案が採点に合わせた過学習になりうる。
- [changes-recommendation] 新しいケースの scaffold.sh と posthoc.sh は、エージェントが出力した文字列から作られる。それが所有者のレビューの前に --scaffold で実行される。scaffold は『runs as you, outside the agent's sandbox』と文書にある。入力の信号（CI のログ、grilling.md）を経たプロンプト注入が、所有者の権限で任意の bash を実行する経路になる。読み取りだけの道具という守りが、ここで効かなくなる。赤の確認は、所有者がケースを読んだ後に行うべきである。少なくとも、ループが生成した scaffold は使わず、既定の scaffold の雛形と引数だけを許す。
- [material] 許可パスの中に、守りを変える経路が2つ残る。(1) 台帳は owner_keep、safety、eval_cases を持つ。4.2節は eval_cases から評価するケースを選ぶ。ループが eval_cases を減らしたり safety を偽にしたりできる。検査がパス単位なので、項目単位の制限が無い。(2) skills/ にはループ自身の手順がある。PR #10 は skills/cc-catchup/SKILL.md を --append-system-prompt-file で使う。手順を書き換える案を、ループ自身が出せる。owner_keep、safety、eval_cases、sensor の項目と、ループの手順のスキルは、差分の検査で拒否する必要がある。
- [material] plugin eval の実行は、作業場所の中の CLAUDE.md と .claude/ を、scaffold が書いたものも含めて読み込まない。AGENTS.md も届かない可能性が高い（AGENTS.md について文書は明言しないので未確認）。その場合、plugin eval で動かす agents-md-reaches は常に落ちる。4.2節では毎回『退行』になり、4.6節では承認済みの版が永久に進まない。このケースは <bin/uskn-foundation-eval>（claude -p）の側だけで動かすべきで、plugin eval の probe に入れてはならない。
- [material] どちらも文書で決着する。(1) Bash を許した実行では『your home directory and Claude Code configuration are unreadable』とある。HOME も一時ディレクトリになる。mise で入れた bats、jq、textlint は eval の中の make verify では使えない。posthoc.sh を sandbox の外で動かす前提にするか、scaffold で道具の場所を用意する必要がある（Homebrew の /opt/homebrew なら読める可能性が高いが、未確認）。(2) CLAUDE_CONFIG_DIR は macOS の Keychain の項目もそのディレクトリに結び付けるので、新しいログインが要る。代わりに claude setup-token で作った CLAUDE_CODE_OAUTH_TOKEN を渡せばログインは要らない。ただし --bare はこのトークンを読まない。
- [material] ケースの既定は max_turns 10、timeout 300秒である。TDD のバグ修正（テストを書き、赤を確認し、直し、make verify を通す）は、10ターンを超えやすい。制限に当たると、失敗に数えられて採点が歪むか、上限を上げて費用が増える。報告書はこの既定に触れていない。実測の 0.35〜0.66ドルは commit の fork 1回分で、複数のターンのバグ修正を Opus 5.5 で行えば1回1ドル以上が現実的である（見解）。上限の側の見積もりは2〜4倍に広げるべきである。pstack の段階1は、harness と pstack を別々に with-without で実行するので、8×3×2×2=96回になり、72回ではない。
- [material] plugin eval は、1つのケースの prompt.md を with と without の両方の腕に使う。pstack の実行の without の腕には /pstack:poteto-mode が存在しないので、比較できない基準になる。pstack 用のケースは別の名前の別ケースになり、4.2節と6章の『同じケースでの対の比較』が成り立たない。without の腕を harness の実行から取り、pstack の実行は --ablation none にして、腕の間の対応を判定スクリプトで明示する必要がある。
- [material] 誤検出の率が書かれておらず、高い。真の合格率0.8、3回なら、1ケースで2回以上減る確率は約5.6%である。0.6なら約10%になる。PR 1件で4ケースを見れば、変化が無くても20〜35%が『退行』になる（本検証の計算）。改善は p=0.10 を要するのに、退行は Fisher で p≈0.4 に当たる差で判定するので、退行の側に偏っている。合格率95%の安全のケースを3回動かせば、14%で落ちる。このため4.6節の承認済みの版は頻繁に止まる。この誤検出の率を記載し、退行もA/Aのノイズ幅か、5回の再実行で確かめる規則にするべきである。
- [material] 検出できる差が約20〜26ポイント（12ケース×5回でも同じ程度）なので、効果が10ポイントある指針の多くも『判定不能』になる。この規則では、ほぼすべての指針が退役の候補になる。効果の証拠が無いことを、効果が無い証拠として扱っている。合意した方向の『効かなくなったら退役』とは別のものである。退役の提案には、判定不能に加えて常時ロードの費用か、所有者の判断を条件にするべきである。
- [material] 今の sync は、所有者が作業する checkout で git pull --ff-only を実行する。ブランチや upstream が条件に合わないときは更新を飛ばす。開発用の checkout は symlink で全セッションに即時に反映される。合意した方向5（1つの plugin と marketplace）の後は、配布は marketplace の参照になる。plugin.json が version "0.1.0" を固定しているので、更新は version の文字列で決まる。このため sync の留めでは配布を制御できない。L3 は、marketplace が指す ref（例 stable タグ）を CI が承認済みのコミットへ進める形にしないと、方向5で作り直しになる。
-- missed:
- 評価ケース（少なくとも holdout と、製品から作るケース）を非公開の別リポジトリに置く。提案するエージェントの clone から保留ケースを外せる。9章の問い6（公開リポジトリに製品のコードを置けない）も同時に解ける。評価のときだけ、組み立てで --eval-dir か case の plugins 欄で合流させる。
- L3 を sync の留めではなく、marketplace が追う stable のタグかブランチにする。CI が、評価に合格したコミットへそれを進める。方向5（1つの plugin と marketplace）と合い、作業用の checkout と配布の版を分けられる。
- 評価専用の CLAUDE_CONFIG_DIR に新しくログインする代わりに、claude setup-token の CLAUDE_CODE_OAUTH_TOKEN を環境変数で渡す。cron や launchd から macOS の Keychain を読めない問題も避けられる（cron からの Keychain の読み取りの可否は未確認）。--bare は除く。
- PR ごとの評価を固定の3回にせず、逐次の判定にする。まず3回実行し、判定不能か退行の候補のときだけ5回まで足す。退行の誤検出と費用を両方下げられる。
- 赤の確認を、所有者がケースの PR を読んだ後に CI か手元で行う。そうすれば、ループが生成した bash がレビューの前に動くことはない。
-- owner conflicts:
- ブランチ保護への依存は無い。5.2節は任意の ruleset に留めており、所有者の決定と合う。/ok と TDD（owner_keep）も残る。TLA+ は測る対象として提示するだけで、grilling は信号として使うだけである。これらに衝突は無い。
- 衝突に近い点が1つある。9章の問い7は、ループの PR の承認を『draft を外すこと』で行うよう推奨する。/ok を置き換えるものではないが、承認の経路が2つになる。所有者が /ok を残すと決めた意図に照らして、確認が要る。
- sandbox を用途ごとに緩める決定と、3.5節の守り（denyWrite に頼る）は、緩める用途の定義によっては両立しない。

=== VERIFY sandbox_design（redesign-sandbox-profiles.md の段階 dev / wide / untrusted / unattended） : holds-with-corrections
骨組みは成り立つ。dev をユーザー層に置く。緩める wide は --settings で足し、締める untrusted は --restricted でユーザー層を読まずに組む。unattended は外側の製品に持たせる。この分け方は公式文書のマージ規則と一致する。配列は全層で結合され上の層は消せない（settings）。--settings の allowUnsandboxedCommands:false でリポジトリの緩める値は無視される（sandboxing）。--restricted はユーザー、プロジェクト、localの設定を読まない（claude --help 2.1.332）。クラウドと claude -p の経路の読み分けも文書と ADR-0016 に合う。

直すべき点は次のとおりである。
1. untrusted と unattended は autoAllowBashIfSandboxed:true を置く。このためsandboxの中のBashは classifier を通らず、hard_deny の「push しない」「送らない」は効かない。unattended は github.com を許すので、規則7の代わりとしては弱い。Bash の deny ルールと資格情報の遮断で表す。
2. クラウドでは Claude 自身が push でき、プロキシはブランチを制限しない。ブランチ保護を必須にしない決定と組むと、main への push を止める手段が無い。所有者の選択として明記するか、repo の deny で止める。
3. claude plugin eval は、ヘルプ自身が信頼できるプラグイン向けと書く。第三者のプラグインを隔離する手段にはならない。
4. allowLocalBinding は Linux で効かない。基準値の期間の大半は Linux なので、M2 の目標は Linux では届かない。
5. 「エージェントは段階を緩められない」は事実ではなく見解である。外す指定の再実行は classifier だけが判定する。
6. git --git-dir の形は、実際にはsandboxの中に残る（ADR-0012）。

ほかに、untrusted でも claude.ai のコネクタを確実に切るキー（disableClaudeAiConnectors など）が抜けている。
-- changes-recommendation/material:
- [changes-recommendation] 両段階は autoAllowBashIfSandboxed:true を置く。auto-allow ではsandboxの中のコマンドはclassifierを通らずに承認されるので、hard_deny はsandboxの中のBashに効かない。unattended は github.com と api.github.com を許可リストに入れており、環境に資格情報があればsandboxの中の git push が誰の判定も受けずに通る。規則7の代わりにするなら、内容を指定した `Bash(git push *)` のdenyルールを置く（auto-allowでもBashのdenyは効く）か、資格情報をsandboxから隠す（credentials.envVars の deny、資格情報を持たない環境）必要がある。
- [material] Anthropic が運用するクラウドでは、GitHubプロキシが資格情報を差し替えて push を通す。プロキシはどのブランチへのpushかを制限せず、制限したければブランチ保護かrulesetを使えと文書は書く。クラウドのセッションは push を自分で行えるので、「pushは外側が行う」という unattended の前提はクラウドでは成り立たない。所有者はブランチ保護を必須にしないと決めているので、クラウドで main への push を止める手段が段階の設計に無い。クラウドについては、repo の .claude/settings.json に `Bash(git push * main*)` 系の deny を置くか、push を許すことを所有者の選択として明記する必要がある。また「権限モードを環境ごとに選ぶ」は cloud-environments の文書で確認できなかった（未確認）。
- [material] claude plugin eval のヘルプは、利用者の権限で手元で動かすので信頼できるプラグインだけを評価せよ、sandboxは保証ではないと書く。pstackのような第三者のプラグインを隔離して試す手段にはならない。第三者のプラグインは srt、dev container、VM の中で起動する手段だけを推奨にする。
- [material] dev は allowUnsandboxedCommands:true で、dangerouslyDisableSandbox の ask ルールも置かない。外す指定の再実行は auto mode の classifier だけが判定する。また docker と mise は外に出したまま動く。したがって「エージェントは段階を緩められない」は仕組みの事実ではなく、classifier と soft_deny の散文に頼る見解である。Claude Code の保護パスは設定ファイルを守るもので、~/.config/uskn-harness/profiles が含まれる根拠は報告に無い（未確認）。I2を仕組みで守るなら、dev に `Bash(dangerouslyDisableSandbox:true)` の ask を最初から置くか（6.3の戻し方2を前倒し）、事実の欄を見解に直す。
- [material] allowLocalBinding は Linux では効かない（報告も書く）。報告自身が基準値の期間の大半は Linux の端末だと書くので、M1とM2の改善の主因と見込んだ変更が Linux の端末では何もしない。Linux では、sandboxの中のコマンドの localhost はそのコマンド専用で、別の呼び出しで起動した開発サーバーに届かない。Linux 向けには、開発サーバーや E2E の起動コマンドを excludedCommands に足すか、利用者が自分で起動するかを決める必要がある。macOS では、allowLocalBinding で localhost の全ポートへ接続できるようになり、認証の無いローカルのサービス（デバッガなど）がsandboxの外で代わりに動ける、と文書が警告する。この費用を質問5に書く。
-- missed:
- untrusted の --settings に disableClaudeAiConnectors:true、syncClaudeAiPlugins:false、syncClaudeAiSkills:false、enableArtifact:false を足す。この端末には claude.ai のコネクタ（Gmail、Drive、Notion など）がある。--strict-mcp-config と --restricted がこれらを外すかは未確認である。文書上、これらのキーは --settings から効くので、確かめずに締められる。lethal trifecta の「私的なデータ」を外すのに直接効く。
- unattended と untrusted では、push の禁止を散文の hard_deny ではなく、内容を指定した Bash の deny（`Bash(git push *)`、`Bash(gh pr create *)`）と credentials.envVars の deny で表す。auto-allow でも Bash の deny は効く。文字列の照合なので境界ではないが、classifier が見ない経路を塞ぐ。
- Linux の開発サーバーと E2E には、起動コマンド（例：pnpm dev、playwright test）を dev の excludedCommands に足すか、利用者が `!` で起動する運用を選ぶ。allowLocalBinding は Linux の代わりにならない。
- dev に最初から `Bash(dangerouslyDisableSandbox:true)` の ask を置き、M1 の率を見て外す順序にする（今の案は逆順）。I2 と I3 を classifier だけに頼らずに済む。手順2の前後で M1 と M5 を比べれば、摩擦の費用は測れる。
- autoMode.classifyAllShell:true（ユーザー層で有効）で、狭い allow ルールに当たる Bash も classifier に通す。git の allow を手で絞る代わりになる。classifier の待ち時間が増えるので、手順2で M5 と一緒に測る。
- 第三者のプラグインの試用は、claude plugin eval ではなく、srt か dev container の中の claude --restricted --plugin-dir で行う（claude plugin eval のヘルプが信頼できるプラグイン向けと書くため）。
-- owner conflicts:
- ブランチ保護：報告は頼らないと書く。ただしクラウドの unattended 相当（Limited と Auto）では、Claude 自身が push でき、プロキシはブランチを制限しない。ブランチを制限する手段として文書が挙げるのはブランチ保護とrulesetだけである。ブランチ保護の無い小さなプロジェクトでは、クラウドのセッションが main へ push できる。これを許すか、repo の deny ルールで止めるかを所有者に聞く必要がある。
- /ok、TDD、grilling、TLA+ に触れる記述は無く、矛盾は無い。
- 「用途ごとに強さを決める」という所有者の要望には合う。ただし Linux の端末では、dev の主な緩和（allowLocalBinding）が効かず、困りごとが減らない可能性がある。

