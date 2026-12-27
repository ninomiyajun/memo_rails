# memo-app の規約

ハーネスの版: 1

この行は、このプロジェクトにハーネス（規約と検査の一式）を導入済みであることを示す印である。
`scripts/harness/check-docs.sh` が、この版で必須のファイルが揃っているかを確かめる。印の書式（「ハーネスの版: 」に
整数を続けた 1 行）は、ハーネスの規約が定めたものに合わせている。必須のファイルが増えても版の数は上げず、設定のファイル
`scripts/harness/harness.conf` の今の版の `required.<版>=<パス>` の行を足す。外すときは、その行を `# 外した: <パス>（<理由>）` にする。
`scripts/harness/` の検査の本体（冒頭に `harness-copy` の行があるファイル）は規約の正本の写しなので、手で変えない。
このプロジェクトだけの検査は `scripts/harness/checks.d/` に足す（決まりは同じ置き場の `README.md`）。

## このプロジェクト

`memo-app` は、本人が専用 PC 内のブラウザーで使う個人用メモアプリです。Rails と MySQL をローカル Docker で動かします。製品の目的と利用範囲は文書の地図の「製品の前提」に従います。

## コードから推測できない決定

- 作業ツリーごとに固有の Docker プロジェクト名を使い、MySQL の資格情報と再起動に必要な状態を作業ツリーの外に置きます。確認には合成メモを使います。起動と停止は文書の地図の「アプリの起動の手順」に従います。
- `Gemfile` に gem を足す・外す・更新したら、`bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> lock` で `Gemfile.lock` を更新する（rubygems.org へ通信する。コンテナも DB も起動しない。手順は `.claude/skills/memo-checks/SKILL.md` の 6.2）。
- マイグレーションを足したり変えたりしたら、`db/schema.rb` を `runner` の標準出力から受け取り直す（手順は `.claude/skills/memo-checks/SKILL.md` の 6.6）。マイグレーションは空の DB から全件を流せるように保つ（流せなくなったら、古いマイグレーションをまとめ直すかどうかは利用者に諮る）。

## 秘匿値と個人情報（必須）

- 秘匿値（API の鍵、トークン、Cookie、パスワード）をリポジトリのファイルに書かない。
- `.env` で始まるファイルは `.gitignore` で除外する。例外は、変数の名前だけを書く `.env.example` だけで、値は書かない。
- コミットするファイルに個人情報（アカウント名、姓名、メールアドレス）とホームの絶対パスを書かない。パスは `~/...` か
  プレースホルダーで書く。

## 破壊的な Docker 操作（必須）

- 素の `docker` / `docker compose` の `rm`・`volume rm`・`prune`・`down -v`（`--volumes` を含む。ボリュームを消す指定は、どの書き方でも
  実行しない）と、イメージの削除（`docker image rm`・`docker rmi`・`docker image remove`）は実行しない。実行は `bash bin/app-docker` の入口に限る
  （使い捨てのプロジェクトの片付け `destroy` が、入口の中でイメージを消すのは、この決まりが認める）。MySQL の実データのボリュームを消さないための決まりである。
- 使い捨てのプロジェクト（名前が `-neg-test` で終わるもの）の片付けは、`bash bin/app-docker` の `destroy` を使う。使い方は
  `.claude/skills/memo-checks/SKILL.md` にある。入口が表示した削除のコマンドは実行せず、対象と理由を利用者に伝える。
- `.claude/settings.json` の拒否の設定は補助である。コマンドの文字列に一致させる方式なので、止まらない書き方がある。
  - 試験の範囲: 2026-12-10 に、今の 39 本の規則を実機で 1 回試した（Claude Code 2.1.336。入れ子の `claude -p` を `--setting-sources project` で
    起動し、作業ツリーの設定と同じ内容の写しをプロジェクトの設定として読ませた）。docker は引数を記録するだけの偽物で、本物の Docker には
    届かない作りにした。試験は利用者の設定を読ませず、Bash を事前に許可した `claude -p` で行ったので、版や許可のモードが変われば結果も
    変わりうる。試験したのは拒否の規則（`permissions.deny` の 39 本）で、そのときの設定の写しの SHA-256 は `07fafbfec8c3232c1e8ff5ec465f1351dc66f2493ab111d021b11a03f37189b5` である。その後に早期通知のフック（`hooks`）を足したので今のファイルの SHA-256 とは違うが、拒否の規則は変えていない（写しは、このファイルを初めて入れたコミットの中身と同じで、その後の変更は `git log -p -- .claude/settings.json` で確かめられる）。拒否の規則を変えたら、この試験の結果は今の規則の
    ものではなくなる。起動は 4 回で、リポジトリの外の作業の記録（`denytest-2026-12-10` の試験の道具と結果）に残したが、置き場は一時的な場所なので、
    消えている場合がある。
    結果: 39 本の規則のすべてに、拒否されたコマンドが 1 つ以上当たった。期待との食い違いは 0 件で、通るはずの日常の操作
    （`docker ps`、`docker volume ls`、`docker compose down`、`docker compose run --rm app bin/rails test` など）は通った。
    `sh -c`・`bash -c`・`zsh -c`・`eval`・`env`・`command`・`timeout`・`FOO=bar`・`true;`・`$(…)`・`xargs … <<<`・`python3 -c 'os.system(…)'`・
    完全なパス・`--context=`・`--config=`・`-H` で包んだ破壊的な操作は拒否され、同じ包み方で中身だけ無害な `volume ls` は通った
    （規則以外の仕組みによる拒否ではないことの確かめ。ただし `zsh -c`・`bash -xc`・引用符で囲まない `eval` は無害な対照を試していない）。
    規則に当たらない破壊的に見える操作（`docker rmi`、`docker image remove`）は通った（試験の見張りであり、実行してよいという意味ではない）。
    試していないもの: スクリプトのファイルの中から `docker` を呼ぶ形（ファイルの中身はコマンドの文字列に現れないので、止まらない見込みだが未試験）。
  - すり抜けた形（試験で確かめた。偽物の docker に届いた）: パイプで語を渡す `echo "volume rm x" | xargs docker`、サブコマンドを `$(echo prune)` で
    作る形（この 2 つは、語がコマンドの文字列に現れないか、続いて現れないので、規則に一致しない）、引数の無い `sh -c 'docker rm'`（規則が `rm` の
    後に空白を求めるため一致しない。引数が無いので害は無い）。守るのはこの節の最初の決まり（素の `docker` / `docker compose` の `rm`・`volume rm`・
    `prune`・`down -v` と、イメージの削除〔`docker image rm`・`docker rmi`・`docker image remove`〕を、どの書き方でも実行しない）であり、この設定ではない。
  - 書いたままの文面では規則に当たらないのに拒否された形（理由は未確認。当てにしない）: 変数に語を入れる `V=-v; docker compose … down $V`、
    引用符で語を区切る `docker "volume" prune`・`docker volume r""m`・`docker volume "rm"`・`down "-v"`、`docker \volume prune`、空白を 2 つ入れた形など。
    Claude Code が `;` の区切り・変数・引用符・空白・エスケープを解いてから規則に当てた可能性と、別の仕組みで止まった可能性を、区別できていない。
    版や許可のモードが変われば、通るかもしれない。
  - 効く範囲（次の 2 文とも公式文書に基づく。この試験では未確認）: memo-app の作業ツリーを作業ディレクトリにして始めた会話に効き、
    作業ツリーの外で始めて絶対パスで操作する会話には効かない。`/cd` で作業ツリーへ移った後は効く。試験は設定の写しを置いた別の場所で行ったので、
    作業ツリーそのものを作業ディレクトリにした会話では試していない。
  - 副作用: 先頭が `*` の規則は、`docker volume rm` などの語を並べただけのコマンドも止める。そのため、コミットや PR の文面はファイルに書いて
    `git commit -F` や `--body-file` で渡し、文書の検索は Bash の grep ではなく検索のツールで行う。また `docker* rm *` の規則は、引数の `rm` にも
    当たるため、`docker exec … rm …`、`docker compose run app rm …`、`docker context rm …`、`docker image rm …` も止まる（試験で確かめた）。
    これらが要るときは、規則を直すかどうかを含めて利用者に諮る。止まった Docker の操作を、通る別の書き方（`docker rmi`・`docker image remove`、`sh -c` で
    包む、引用符で区切る など）に言い換えて実行しない（この項目と手順書が示す直し方、たとえばコミットの文面を `git commit -F` で渡す、検索のツールを使う、
    docker の読み取りと `rm` を別々の Bash の呼び出しに分ける、は除く）。イメージの削除も、この節の最初の決まりのとおり素のコマンドでは実行せず、
    要るときは利用者に諮る。
  - 守るのはこの決まりで、設定が無い・効かないことを実行してよい理由にしない。

## 検査のコマンド

| 何を確かめるか | コマンド |
|---|---|
| 言語の検査の全部（`config/ci.rb` の段の順に、lint・セキュリティ・依存の脆弱性・スキーマとモデルの整合・試験・スキーマの整合（試験用 DB を作り直す）。型は無い。文書の検査とハーネスの試験、Brakeman の版の確認、Dockerfile の検査は含まない。事前に `build` と `prepare` が要る。失敗した段の名前が出る） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> ci` |
| lint（RuboCop。Lint・Security・Rails の分類と、テストコードの規約 Minitest を含む） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> lint` |
| 型 | なし |
| 試験 | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> test` |
| セキュリティの静的検査（Brakeman。警告があると終了コード 3） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> security` |
| 依存の脆弱性（bundler-audit。イメージに固定したデータベースのコミットで判定し、実行時の通信は無い。脆弱性があると終了コード 1） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> audit` |
| スキーマとモデルの整合（Active Record Doctor。テーブル定義とモデルの食い違いを DB を見て検査する。事前に `build` と `prepare` が要る。指摘があると終了コード 1） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> dbcheck` |
| スキーマの整合（schemacheck。試験用 DB を作り直し、マイグレーションの全件と `migrate:redo` の結果を `db/schema.rb` と突き合わせる。事前に要るのは `build` だけ。食い違いや戻せないマイグレーションがあると非ゼロ） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> schemacheck` |
| Brakeman の版の確認（新版の公開から 14 日を過ぎても古いと終了コード 5。rubygems.org へ通信し、結果が時間で変わるので、言語の検査の全部には含めない） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> freshness` |
| Dockerfile の検査（`docker build --check`。コンテナも DB も起動せず、イメージも作らない） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> dockercheck` |
| 文書（必須のファイル、CLAUDE.md、地図、リンク、目録、行数、ARCHITECTURE.md に書いたパス、計画の必須の節、受け入れ確認の記録、製品の仕様の目録と状態、古い計画、検査の由来の記録、写しの中身） | `bash scripts/harness/check-docs.sh` |
| 文書の検査の試験（`check-docs.sh` の検査と設定、追加の検査の口の試験） | `bash scripts/harness/check-docs.test.sh` |
| 早期通知と定期の走査の試験 | `bash scripts/harness/notify.test.sh` と `bash scripts/harness/drift-scan.test.sh` |
| 定期の走査（`DRIFT_SCAN_RAILS_PROJECT` に末尾が `-drift-neg-test` の専用の試験名、`DRIFT_SCAN_RAILS_STATE_DIR` に作業ツリー外の既存ディレクトリの絶対パスを設定してエクスポートし、`bash bin/app-docker test "$DRIFT_SCAN_RAILS_PROJECT" "$DRIFT_SCAN_RAILS_STATE_DIR" init` で初期化してから実行） | `bash scripts/harness/drift-scan.sh --out <新しい出力先>` |
| 写しの試験（Rails の定期点検の段と報告用の秘密検査を代役で確認） | `bash scripts/harness/stack-adapter.test.sh` |

イメージ内で動く検査は、コードを変えたら実行する前に `build` をし直す。実行の手順と、検査が失敗することを確かめる手順（意図した違反の入れ方）、使い捨てプロジェクトの片付けは、文書の地図の `.claude/skills/memo-checks/SKILL.md` にある（検査の一覧はこの表が正本で、手順書には同じ表を書かない）。

リンクの検査が見るのは、インラインのリンクと画像（角括弧の文字の直後に、丸括弧で囲んだ先を続ける形）で、先に空白も
`)` も含まないものだけである。参照形式のリンク、山括弧で囲んだ先、タイトル付きの先、自動リンク、HTML の a 要素は検査しないので、文書の中のリンクはインラインの形で書く。

## 文書の地図

| 種類 | パス | 読む条件 |
|---|---|---|
| 設計の正本（層、依存の向き、不変条件） | `ARCHITECTURE.md` | コードを変える前 |
| 設計判断の記録 | `docs/adr/README.md` | 設計を変える前、過去の判断の理由を知りたいとき |
| 製品の前提 | `docs/PRODUCT_SENSE.md` | 新しい機能や画面を考えるとき、範囲から外すと決めるとき、計画を閉じるとき、会話の終わりの判断と引き継ぎの前 |
| 製品の仕様（書式と目録） | `docs/product-specs/README.md` | 新しい機能や画面の仕様を書くとき、仕様を引く計画を書くとき・確かめるとき |
| 計画の書式 | `docs/PLANS.md` | 計画を書くとき、計画を読むとき |
| 画面の固定見本 | `docs/design-samples/solo-note-approved/` | 撮り直した見本とのつながりを確かめるとき（照合の元。実装の画面の照合の相手は下の撮り直した見本） |
| 画面の固定見本（撮り直し。V5 の照合の相手） | `docs/design-samples/solo-note-rerendered-2026-12-10/` | 実装の画面を違いを許さずに照合するとき、OS や Chrome の版が変わって撮り直すとき |
| 開発環境の定義（Docker） | `compose.yaml` | 開発環境を変えるとき（開発用の公開設定は `compose.development.yaml`、イメージは `Dockerfile` に書く） |
| アプリの起動の手順 | `.claude/skills/run-memo-app/SKILL.md` | アプリを起動して画面を確かめるとき（受け入れ確認を含む） |
| 検査の入口と違反の確かめ方の手順書 | `.claude/skills/memo-checks/SKILL.md` | 検査を実行するとき、検査を足すとき、意図した違反で検査を確かめるとき、使い捨てプロジェクトを片付けるとき |
| 進行中の計画 | `docs/exec-plans/active/` | 作業を再開するとき |
| 完了した計画 | `docs/exec-plans/completed/` | 過去の作業の経緯を知りたいとき |
| 技術的負債の一覧 | `docs/exec-plans/tech-debt-tracker.md` | 作業の範囲外の問題を見つけたとき、文書を点検するとき |
| 検査の由来の記録 | `docs/harness-log.md` | 指摘を検査にするとき、検査の理由を知りたいとき |
| 品質目標 | `docs/QUALITY_SCORE.md` | 設計の品質を判断するとき |
| 検査 | `scripts/harness/` | 検査を足すか変えるとき（本体は写しなので手で変えない。専用の検査は同じ置き場の checks.d に置く） |
| 検査（定期の走査） | `.github/workflows/drift-scan.yml` | 定期の走査（`scripts/harness/drift-scan.sh`）を変えるとき。段の読み取りは `scripts/harness/stack-adapter.sh` |

## 落とし穴

- Claude Code は、`CLAUDE.md` があるとこのファイルを自分からは読まない。そのため `CLAUDE.md` に `@AGENTS.md` だけの行を
  置いている。この行を消さず、指示はこのファイルに書く（`bash scripts/harness/check-docs.sh` が、`@AGENTS.md` だけの行があることを確かめる）。
