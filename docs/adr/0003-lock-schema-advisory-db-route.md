# 0003 Gemfile.lock と db/schema.rb を取り出す経路、脆弱性データベースの渡し方

## 背景

第 2 段で、依存の脆弱性の検査（bundler-audit）、スキーマとモデルの整合の検査、新しい gem（rubocop-minitest など）、スキーマの整合の検査を足す。
これらには、まだ実装していない 2 つの設計課題がある。

- **コンテナの中で作ったファイルをホストへ戻す経路（P1）**: `app` にボリュームが無く、実行は `compose run --rm` なので、コンテナの中で更新した
  `Gemfile.lock` と `db/schema.rb` は、コンテナを消すと残らない。いまは Gemfile に gem を足すと、Dockerfile の `gems` 段が `BUNDLE_FROZEN=1` で失敗する。
- **bundler-audit の脆弱性データベースの渡し方（P2）**: `bundle-audit check` は、データベースのディレクトリが無いか空のときだけ `git clone` で取得する。
  実行段のイメージに git が無いので、何もしなければ取得に失敗する。

どちらの案も、隔離の規則（`bin/memo-docker` の `verify_config`。`app` にボリューム 0 個、追加の環境変数なし）を緩めない形に決める。

## 判断

第 2 段の導入のときに、次の案で実装する。この ADR は決定の記録で、第 1 段では実装していない。上の P1・P2 の案（下の 1〜5）は、利用者が 2026-12-10 に承認した。
P2（4 と 5）は、第 2 段の 2-1 で実装した（下の「結果」の実装の記録）。P1 のうち `Gemfile.lock`（1）は 2-2 で、`db/schema.rb`（2）は 2-3 で実装した（生成器の扱い（3）は方針で、実装するものは無い）。6 と 7 は承認の後に足した判断で、出どころはそれぞれに書く。

1. **`Gemfile.lock`**: `Dockerfile` に、lock を作る段（`BUNDLE_FROZEN` を設定せず、`bundle lock` を実行する）と、`scratch` から作って `Gemfile.lock` だけをコピーする段を足す。
   `docker buildx build --target <その段> --output type=local,dest=<作業ツリーの外の一時ディレクトリ>` で `Gemfile.lock` だけをホストへ書き出し、作業ツリーへ複写する。
   コンテナもボリュームも compose のプロジェクトも使わない。
2. **`db/schema.rb`**: 既存の動作 `runner` で、スキーマを標準出力へ出し、ホスト側でファイルに受ける。標準出力にはコンテナ起動時の確認の行が混ざるので、スキーマの前後に区切りの行を出して
   その間だけを取り出し、取り出した後に、先頭が Rails の自動生成の注釈の行であることと、確認の行が含まれないことを確かめる。
3. **生成器（`rails generate`）の出力は戻さない。** マイグレーションなど、手で書けるファイルはホストで手書きする。経路が要るファイルを `Gemfile.lock` と `db/schema.rb` の 2 つに絞れる。
4. **脆弱性データベース**: ビルド用の独立した段（`COPY Gemfile` より前）で、固定したコミットの ruby-advisory-db を取得して `.git` を除き、`app` 段の決まった場所へコピーする。
   場所は `Dockerfile` の `ENV BUNDLER_AUDIT_DB=…` で固定する。イメージの `ENV` は compose の `environment` ではないので、`verify_config` に触れない。
   固定するコミットは `Dockerfile` の `ARG ADVISORY_DB_COMMIT` に書く。`ARG` にする理由は、更新を 1 行の変更にして、SHA の置き場を `Dockerfile` の 1 か所にするためである
   （`--build-arg` で上書きもできるが、入口の `build` は `compose build` で、`compose.yaml` に `build.args` が無いので、上書きは使わない）。
   取得は、この段の層のキャッシュが効いている間は起きない。固定コミットを変えたときのほか、`base` の段や `apt` の行を変えたとき、ビルドのキャッシュが消えたときにも起きる。
   実行時は、データベースが存在するので取得も更新も起きず、通信も git も要らない。判定に使ったコミット（SHA とコミットの日付）は、データベースの外のファイル
   `/opt/ruby-advisory-db.commit` にイメージへ残す。
5. 新しい脆弱性を取り込むのは、固定コミットを更新して再ビルドする、意図した変更とする。更新の目安は `docs/QUALITY_SCORE.md` の見直しの目安に合わせる。
   固定コミットの今の SHA の正本は `Dockerfile` の `ARG` で、日付はその隣の注釈に書く。この ADR には今の SHA を書かない（下の実装の記録は当時の履歴）。
6. **勧告を無視する決まり（正本はこの項目。`config/bundler-audit.yml` と `.claude/skills/memo-checks/SKILL.md` は、ここを参照するだけにする）**:
   出どころ: 2-1 のレビュー第 1 回を受けて、2026-12-10 に手順20 の作業の中で足した。まとめ役が決めた（2026-12-10）。無視には利用者の承認を要するとする、承認の場面を増やす向きの決まりで、承認済みの範囲を広げないため、利用者には諮らず知らせた。この決まりを緩める（利用者の承認なしに勧告の無視を認める）ときは、利用者に諮る。
   既定は直す（版を上げる。使っていない gem は外す）。`config/bundler-audit.yml` の `ignore` に足してよいのは、直った版が無いか上げられない事情があり、かつ
   アプリが影響を受けないことを確かめたときだけで、利用者の承認を得て行う。`ignore` の各項目には、勧告の識別子、影響を受けない理由、見直しの日
   （固定コミットの見直しの目安以内）、利用者の承認の日と出どころ（計画のファイル名と節、または PR の番号。人の名前は書かない）を、注釈で書く。
   無視している勧告は `check` の件数から除かれるので、品質目標（`docs/QUALITY_SCORE.md` の「既知の脆弱性が 0 件」）は、`check` が報告する件数と
   `ignore` に書いた勧告の件数の合計で測る。無視している件数は `ignore` の一覧そのものを数え、ほかの文書に今の件数を書かない。
7. **スキーマの整合の検査（`schemacheck`）の手順と制約（正本はこの項目。実装の記録は結果の節）**:
   出どころ: 2-3 の実機の確かめを受けて、2026-12-10 に手順20 の作業の中で足した。まとめ役が決めた（2026-12-10）。利用者には諮らなかった。理由は、利用者に示した文面が
   「マイグレーションをやり直して `db/schema.rb` と突き合わせる自作の検査」と、変えるファイル・通信・作り方で、`db:migrate` という命令の選び方は内部の設計であり、
   この判断で文面も結果（承認された検査の目的）も変わらないため。
   - 試験用の環境の試験用 DB（`memo_test`）だけで動かす。入口は `test` モードでしか通さず、手順の最初でも環境変数で確かめて、違えば止まる。開発用の DB には触れない。
   - DB はマイグレーションの全件から作り直す。`db:purge` で空にし、空であることを確かめ、コンテナの中の `db/schema.rb` を別の名前へ移してから `db:migrate` で全件を流す。
     移す理由は、Rails 8.1.4.1 の `db:migrate` が、記録の表の無い DB では `db/schema.rb` があればマイグレーションを流さずにそれを読み込むため（結果の節の実装の記録）。移さないと、書き換えた `db/schema.rb` を見逃す。
   - 突き合わせの相手は、手順の先頭で保存した `db/schema.rb` の写しにする。`db:migrate` と `db:migrate:redo` は、コンテナの中の `db/schema.rb` を書き換える
     （`dump_schema_after_migration` は `production.rb` でだけ無効）ので、保存を先頭に置く。作業ツリーの `db/schema.rb` は変わらない（コンテナは使い捨て）。
   - `bin/ci` の最後の段に置く。redo がコンテナの中の `db/schema.rb` を書き換え、試験用 DB を作り直すので、後ろに段を置かない。
   - マイグレーションは、空の DB から全件を流せるように保つ。マイグレーションの中でアプリのモデルや外部に頼らない。空の DB から流せなくなったら、古いマイグレーションをまとめ直すかどうかは、利用者に諮る（コミット済みのマイグレーションを書き換える決めなので、承認の場面を減らさない側に倒す）。
   - 制約: `db:migrate:redo` で戻せるかを確かめるのは、最後のマイグレーションだけ。それより前のマイグレーションの `down` は確かめない（`db/schema.rb` との突き合わせは全件の結果が対象）。

## 検討した代わりの案

- **`docker cp` で取り出す案**: `compose run --rm` の形から外れ、取り出しと片付けの手順が増える。lock の段の出力のほうが単純で、コンテナを使わない。
- **ホストの作業ツリーを書き込み可能にマウントする別の入口**: 隔離の規則（`app` にボリューム 0 個）を緩める案で、利用者の判断が別に要る。
- **ホストの Ruby で `bundle lock` を作る案**: ホストの Ruby に依存しない方針に反する。
- **実行段に git を足し、実行のたびに GitHub から取得する案**: 実行段に git が入り、実行のたびに通信が要り、結果が時間で変わる。`bin/ci` に audit を入れられなくなる。
- **bundler-audit を入口に載せない案**: 依存の脆弱性の検査が無くなる。
- **`schemacheck` の DB の作り直しで、`db:migrate` の前にコンテナの中の `db/schema.rb` を移さない案（設計の最初の形）**: `db:migrate` が `db/schema.rb` から DB を作ってしまい、
  書き換えた `db/schema.rb` を見逃すので採らない（下の 2-3 の実装の記録）。
- **`db:migrate:reset` と見られるタスクで作り直す案（案 A）・環境変数 `SCHEMA` で読み込みの判定を外す案（案 C）**: どちらも、実機の記録が無い前提（空のスキーマを読み込んだ後の動き、`SCHEMA` が読み込みの判定にも効くこと）に頼るので採らなかった。未試験。
- **`rails runner` で `MigrationContext` を直接呼ぶ案**: Rails の内部の呼び方に頼り、版が変わると壊れやすいので採らない。

## 結果

- 第 2 段で、上の案をもとに実装する。実機で確かめる項目（`--output type=local` が使えること、`ENV BUNDLER_AUDIT_DB` の場所を `bundle-audit check` が読むこと、
  固定コミットだけを取得する手順、`bin/bundler-audit` が `config/bundler-audit.yml` を読んだまま動くこと）は、第 2 段の手順の中で確かめる。
- 別の案に変えるときは、この ADR を置き換える新しい ADR を書き、承認を取り直す。
- 実装の記録（P2、2-1 の実装の時点〔2026-12-10〕の記録。今の SHA の正本は `Dockerfile` の `ARG`）: `Dockerfile` に段 `advisory-db` を足し、`ARG ADVISORY_DB_COMMIT` で
  固定したコミット（この時点は `b1a41cd1d1464a317abc560eec50da5e5000af9e`、コミットの日付 2026-12-10）の ruby-advisory-db を `/opt/ruby-advisory-db` へ取得して `.git` を除いた。
  app 段が `COPY --from=advisory-db` で受け取り、`ENV BUNDLER_AUDIT_DB=/opt/ruby-advisory-db` で場所を固定している。実行段に git は無い。
  実機で、ENV で指した場所を `bin/bundler-audit check` が読むこと、固定コミットだけを取得する手順が動き、ビルドの出力に SHA と日付が出ること、
  `config/bundler-audit.yml` を読んだまま動くこと、実行時に取得が起きないことを確かめた。固定コミットを更新するときは、`ARG` の値と隣の日付の注釈を変えて `build` し直す（取得が起きる）。
  レビュー第 1 回の後に、判定に使ったコミットを `/opt/ruby-advisory-db.commit` へ書いてイメージに残す形にし（`runner` で読んで、SHA と日付が `Dockerfile` の `ARG` と注釈に
  一致することを確かめた）、`ARG` を `apt` の行の後ろへ移して、固定コミットを変えても `apt` の取得が起きないようにした。
- `ignore` の項目が効くことの確認（2026-12-10。まだ `image_processing` 1.14.0 の 2 件がある状態）: 試験用プロジェクトの `runner` の 1 回の実行の中で、使い捨てのコンテナの
  `config/bundler-audit.yml` に `GHSA-v99p-m5vm-fqqc` を `ignore` として書いて `bin/bundler-audit check` を実行したところ、その勧告は出力から消え、
  `GHSA-jm85-wxjw-3vv5` は残って終了コード 1 になった。作業ツリーのファイルは書き換えていない。
- 実装の記録（P1 の `Gemfile.lock`、2026-12-10）: `Dockerfile` に段 `lock`（`build-tools` から。`BUNDLE_FROZEN` を設定せず、`COPY Gemfile Gemfile.lock .ruby-version ./` の後に `bundle lock`。`--update` は付けない）と、
  `scratch` から作って `Gemfile.lock` だけをコピーする段 `lock-out` を、`app` の前に足した（`app` が最後の段のまま）。`bin/memo-docker` に動作 `lock`（`test` モードだけ。コンテナも compose のプロジェクトも使わない）を足した。
  `lock` は `docker buildx build --target lock-out --output type=local,dest=<作業ツリーの外の一時ディレクトリ>` を実行し、出力が `Gemfile.lock` 1 つだけで、`DEPENDENCIES` と `BUNDLED WITH` の行を含む空でないファイルであることを確かめてから、作業ツリーへ複写する。
  一時ディレクトリは、ファイルを名前で `rm --` し、`rmdir` で消す。`verify_config` は変えていない。
  実機で確かめた 2 項目: (a) `--target lock-out --output type=local` は、この Docker Desktop で動いた（出力は `Gemfile.lock` だけで、一時ディレクトリは消えた）。
  (b) `bundle lock` は、既存の gem の版、PLATFORMS（9 種）、BUNDLED WITH（2.6.9）を保ち、変わったのは足した gem（active_record_doctor 2.1.0、rubocop-minitest 0.41.0）と、外した gem（下）だけだった。
  gem を足す・外す・更新するたびに、`Gemfile` を直した後で `lock` を実行する（rubygems.org へ通信する）。
- `image_processing`（1.14.0。GHSA-jm85-wxjw-3vv5 と GHSA-v99p-m5vm-fqqc、どちらも Critical）を `Gemfile` から外した（2026-12-10、まとめ役の判断）。アプリのどこからも使っていない gem で、
  直った版へ上げずに外すほうが小さいため。`lock` で `Gemfile.lock` から、`image_processing` とそれだけが使っていた `mini_magick`・`ruby-vips`・`ffi` も消えた。
- `bundle lock` に `--update` を付ける案（`ARG` で渡す）は採らなかった。入口の引数を増やさず、`Gemfile` に要求を書く手順で足りるため。`Gemfile` の下限が増えて扱いにくくなったら見直す。
- 実装の記録（P1 の `db/schema.rb`、2-3、2026-12-10。出どころは手順20 の作業の記録〔リポジトリの外〕）:
  - 経路: 動作 `runner` で `ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, $stdout)` を、区切りの行 `-----BEGIN schema.rb-----` と `-----END schema.rb-----` の間に出し、
    標準出力を作業ツリーの外のファイルに受け、間だけを `db/schema.rb` に書いた。確かめた 3 点は、区切りの行が 1 組だけあること、間の最初の行が
    `# This file is auto-generated from the current state of the database. Instead` であること、「Verified」の行が無いこと。DB の版（`schema_migrations`）とマイグレーションのファイルの版が一致することも確かめた。
    手順は `.claude/skills/memo-checks/SKILL.md` の 6.6。`verify_config` は変えていない。
  - `schemacheck`: 動作 `schemacheck`（`test` モードだけ）と `config/ci.rb` の最後の段に、同じ手順の文字列を 2 か所に書いた（ADR 0001 の判断 4。新しいスクリプトは足さない）。手順は判断 7 のとおり。
    `db:purge`（試験用 DB のアカウントの権限で動いた）と、空であることの確かめ、環境の確かめ（通る側と止まる側の両方を実機で確かめた。止まる側は、使い捨ての複製の入口の期待値の文字列を書き換えて `schemacheck` を実行し、終了コード 1 で、段 0 の見出しより前に止まった）を含む。
  - **実機の事実（Rails 8.1.4.1）**: `db:migrate` は、記録の表（`schema_migrations`）が無い DB では、`db/schema.rb` があればマイグレーションを流さずにそれを読み込む。最初の手順
    （`db:drop` → `db:create` → `db:migrate`）では、`db/schema.rb` から DB が作られた。観察は 2 つある。(1) その手順の `schemacheck` で、段 3 の `db:migrate` がマイグレーションの出力を何も出さず、
    それなのに段 5 の `db:migrate:redo` は `memos` の表を戻して作り直せた。(2) 使い捨てのコンテナの中だけで `db/schema.rb` の `title` の行から `null: false` を外して drop → create → migrate を流したところ、
    migrate の出力は空で、その後の `db/schema.rb` の `title` の行も外したままだった。(2) は drop と create の出力が記録に無く、DB の状態は直接出ていないので、(1) と合わせた推論である。
    仕組みは、作業担当がイメージの中の Rails のソース（`activerecord/lib/active_record/tasks/database_tasks.rb` の `migrate` が `initialize_database` を呼び、記録の表が無く `db/schema.rb` があると `load_schema` を呼ぶ）を読んだもので、ソースの写しは残していない。
  - 案 B（段 3 の前にコンテナの中の `db/schema.rb` を別の名前へ移す）を選んだ（まとめ役の決め、2026-12-10）。理由は、`db/schema.rb` が無い新しい DB で、マイグレーションが全件流れた実機の記録が 3 つあるため
    （`db/schema.rb` が無い状態の `prepare` の出力 3 つで、いずれも `CreateMemos: migrating` が出た）。新しいファイルも通信も要らず、P1・P2・`verify_config` を変えない。
    案 B の実機の確かめ: 違反の無い作業ツリーで、段 3 に `== 20261207090600 CreateMemos: migrating` が出て終了コード 0。違反確認 3 回は、(a) 書き換えた `memos` の列の行が段 4 の `diff` に出て非ゼロ、
    (b) 2 件目のマイグレーションを足し `memos` の列の行を書き換えた複製で、2 件のマイグレーションが段 3 で流れ、書き換えた `memos` の行だけが段 4 の `diff` に出て非ゼロ、
    (c) 戻せないマイグレーションで、段 4 は通り、段 5 が `ActiveRecord::IrreversibleMigration` で非ゼロ。案 A・C は試していない。
  - 2-3 でこの ADR に足したものは、判断 7、この記録、上の代わりの案の 3 項目、冒頭の判断の節の実装済みの範囲の文である。判断 6 の出どころの最後の 1 文
    （「この決まりを緩める（利用者の承認なしに勧告の無視を認める）ときは、利用者に諮る。」）は、まとめ役の指示で 2-3 の作業の中で足した（まとめ役の決め、2026-12-10）。
    無視の条件は変えず、緩めるときの手続きを足した。
- 残る制約: 経路が要るファイルは `Gemfile.lock` と `db/schema.rb` に限る。固定コミットの見直しと、`ignore` の各項目の見直しの日を知らせる仕組みは無い
  （`docs/exec-plans/tech-debt-tracker.md` の TD-2）。
