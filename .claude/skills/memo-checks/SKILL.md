---
name: memo-checks
description: このプロジェクトの検査（lint・セキュリティ・依存の脆弱性・スキーマとモデルの整合・スキーマの整合〔schemacheck〕・試験・ci・Brakeman の版の確認・Dockerfile の検査）を実行する、`Gemfile` を変えた後に `Gemfile.lock` を更新する（lock）、マイグレーションを足したり変えたりした後に `db/schema.rb` を受け取り直す、検査を足す、意図した違反を入れて検査が失敗することを確かめる、使い捨てプロジェクト（名前が -neg-test で終わるもの）を片付ける、と頼まれたときに使う。
---

# memo-app の検査の実行と、違反の確かめ方

パスはすべてリポジトリの根からの相対である（コマンドは根で実行し、`cd` を前置きしない）。

検査の一覧とコマンドの正本は、`AGENTS.md` の「検査のコマンド」の表である。この手順書は、表の検査を動かす前提と手順、終了コードの
読み方、検査が失敗することの確かめ方、使い捨てプロジェクトの片付けだけを書く。検査を足したり直したりするときは表を直し、
ここに同じ表を書かない。

破壊的な Docker 操作の決まり（素の `docker` / `docker compose` の `rm`・`volume rm`・`prune`・`down -v`〔`--volumes` を含む。
ボリュームを消す指定は、どの書き方でも実行しない〕と、イメージの削除〔`docker image rm`・`docker rmi`・`docker image remove`〕は実行しない）は
`AGENTS.md` の「破壊的な Docker 操作」に従う。この手順書の片付けは、すべて `bin/memo-docker` の入口で行う
（`destroy` が入口の中でイメージを消すのは、この決まりが認める）。

## 1. 前提

- 試験用プロジェクトの名前は、末尾を `-test` にする（例 `memo-check-test`）。末尾が `-dev` の名前は、開発用の `start` の
  名前なので使わない。イメージの名前は、名前の末尾の `-test` を `-app` に替えたもので決まる。同じ接頭辞の `-dev` の
  プロジェクトと同じイメージ名になるので、同じ作業ツリーのコードを `build` したイメージを共有する。
  動いている開発用のプロジェクトと同じ接頭辞（引き渡しの開発用の `memo-local-` など）は使わない。`build` が、開発用が
  使っているイメージ（例 `memo-local-app`）を、今の作業ツリーのコードで上書きするため。
- 状態ディレクトリ（MySQL の資格情報などを置く場所）は、作業ツリーの外にある、既存のディレクトリの絶対パスを選ぶ。文字は
  英数字と `_` `.` `/` `-` だけにする。`init` は、その下に `<試験プロジェクト名>` のディレクトリを作るだけなので、
  選んだディレクトリは先に作っておく。同じ名前の `init` は、そのディレクトリが残っていると失敗する。
- 初回は、次の順に実行する。`<試験プロジェクト名>` と `<状態ディレクトリの絶対パス>` は、毎回同じ値を渡す。

```sh
bin/memo-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> init
bin/memo-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> build
bin/memo-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> prepare
```

- 検査は、イメージにコピーしたコードに対して走る。コードを変えたら、検査の前に `build` をやり直す（変えたのに `build` を
  省くと、変える前のコードを検査する）。`init` は初回だけで、2 回目以降は `build` から始める。
- `lint`・`test`・`security`・`audit`・`dbcheck`・`schemacheck`・`freshness`・`ci` はコンテナを使う。`dockercheck` と `lock` はコンテナも MySQL も起動せず、
  ホストの Docker だけで動く（`init` で状態ディレクトリを作っておくことは要る）。

## 2. 検査の実行と、終了コードの読み方

動作の名前を表のコマンドの最後に置く。形はどれも次のとおり（表のコマンドと同じ）。

```sh
bin/memo-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> <動作>
```

各検査が何を確かめるか、事前に何が要るかは `AGENTS.md` の表にある。ここには、出力と終了コードの読み方だけを書く。

| 動作 | 終了コードと出力の読み方 |
|---|---|
| `lint` | 指摘があると非ゼロ。出力の規則名（例 `Lint/UselessAssignment`）と場所を読んで直す |
| `test` | 失敗した試験があると非ゼロ |
| `security` | 警告があると終了コード 3。出力に警告の種類と場所が出る。解析自体の失敗は別の非ゼロの終了コードで、出力に原因が出る |
| `audit` | 既知の脆弱性があると終了コード 1。出力は 6 節 |
| `freshness` | 古いままだと終了コード 5。通信できない場合の終了コードと出力は未確認なので、5 以外の非ゼロでは、通信の失敗を疑う |
| `dbcheck` | 指摘があると終了コード 1。出力は 6.3 |
| `schemacheck` | 食い違いや戻せないマイグレーションがあると非ゼロ。どの段で失敗したかは出力の段の見出しで分かる。出力は 6.6 |
| `ci` | 失敗すると非ゼロで、出力に失敗した段の名前が出る。その段の動作（`lint` など）を単独で実行して直す。途中の段が失敗しても、後の段は続けて実行される |
| `dockercheck` | 指摘があると非ゼロ。出力に指摘の規則名（例 `JSONArgsRecommended`）が出る |

## 3. 意図した違反で検査が失敗することを確かめる

検査を足したときと、検査の設定を変えたときに行う。本物の作業ツリーと本物のデータベースには違反を入れない。違反は、作業ツリーを
写した複製にだけ入れる。

### 3.1 複製と使い捨てプロジェクトの作り方

1. 複製の場所を、`/tmp` の下の、まだ無い新しいディレクトリに決める（例 `/tmp/memo-neg-copy`。以下 `<複製の絶対パス>`）。
   複製の状態ディレクトリも、`/tmp` の下の、まだ無い別のディレクトリに決める（例 `/tmp/memo-neg-state`。以下
   `<複製の状態ディレクトリの絶対パス>`）。どちらも、文字は英数字と `_` `.` `/` `-` だけにする（`bin/memo-docker` の制限）。
   状態ディレクトリは複製の外にする。
2. 2 つのディレクトリを作り、作業ツリーを、`.git` を除いて複製へ写す（`<作業ツリーの絶対パス>` は、このリポジトリの
   根の絶対パス。末尾に `/` を付ける）。`mkdir` は親のディレクトリを作らないので、決めた場所の親が無い
   ときは先に作る（例 複製を `/tmp/memo-neg/copy` に置くなら、先に `/tmp/memo-neg` を作る）。

```sh
mkdir <複製の絶対パス>
mkdir <複製の状態ディレクトリの絶対パス>
rsync -a --exclude .git <作業ツリーの絶対パス>/ <複製の絶対パス>/
```

   コミットがある後は、複製を `git worktree add` で作ってもよい（`.git` を除いた写しの代わり。状態ディレクトリは
   複製の外のまま）。その場合も、複製のプロジェクト名は `-neg-test` で終わる名前にし、Docker 側は `destroy` で片付ける。
   複製の作業ツリーの片付けだけが変わる（4.2）。

3. 複製に、確かめたい違反を 1 種類だけ入れる（3.2）。編集は、複製のファイルだけを対象にする。
4. 複製のプロジェクト名は、末尾を `-neg-test` にする（例 `memo-neg-test`。イメージは `memo-neg-app`）。実環境の名前
   （`memo-test`・`memo-dev` などと同じ接頭辞）を使うと、イメージ名が同じになり、実環境のイメージを違反入りのもので
   上書きする。以下 `<複製のプロジェクト名>` と書く。
5. 複製の `bin/memo-docker` を、絶対パスで呼ぶ（状態ディレクトリは、初期化した作業ツリーの根を覚えているので、
   複製の検査は複製の `bin/memo-docker` で行う）。順は、`init`、`build`、`prepare`、検査、`destroy`。

```sh
<複製の絶対パス>/bin/memo-docker test <複製のプロジェクト名> <複製の状態ディレクトリの絶対パス> init
<複製の絶対パス>/bin/memo-docker test <複製のプロジェクト名> <複製の状態ディレクトリの絶対パス> build
<複製の絶対パス>/bin/memo-docker test <複製のプロジェクト名> <複製の状態ディレクトリの絶対パス> prepare
<複製の絶対パス>/bin/memo-docker test <複製のプロジェクト名> <複製の状態ディレクトリの絶対パス> <検査の動作>
<複製の絶対パス>/bin/memo-docker test <複製のプロジェクト名> <複製の状態ディレクトリの絶対パス> destroy
```

- 先に、違反を入れる前の作業ツリー（または複製）で同じ検査が通ることを確かめておく。通らなければ、失敗の原因が違反だと
  言えない。
- 違反を入れた後・戻した後は、必ず `build` をやり直す。別の違反を続けて確かめるときは、違反を戻して `build` し直すか、
  複製とプロジェクトを `destroy` で片付けて作り直す。
- `dockercheck` の確かめは、コンテナも MySQL も使わず、イメージも作らないので、`build` と `prepare` は要らない
  （`init` は要る）。

### 3.2 検査ごとの違反と、期待する失敗

違反は、複製のファイルに足す。期待する結果と違うときは、検査か違反の入れ方のどちらかが誤っているので、結果を報告する。

| 検査 | 複製に入れる違反 | 期待する失敗 |
|---|---|---|
| security | `app/controllers/memos_controller.rb` の `index` に、`params` を文字列補間した `where` を足す（下の例） | `security` が終了コード 3 で終わり、出力に SQL インジェクションの警告が出る |
| lint | `app/models/memo.rb` のクラスの中に、使われない変数を持つメソッドを足す（`def lint_probe` の中で `value = 1` だけを書いて `end`） | `lint` が非ゼロで終わり、出力に `Lint/UselessAssignment` の規則名が出る |
| ci | 上の security の違反を入れる（lint の違反でもよい） | `ci` が非ゼロで終わり、出力に失敗した段の名前が出る |
| dockercheck | 複製の `Dockerfile` の末尾に `CMD echo hi`（シェル形式）を足す | `dockercheck` が非ゼロで終わり、出力に `JSONArgsRecommended` の指摘が出る |

security の違反の例（`index` の中に足す。確認が終わったら複製ごと片付けるので、戻す必要は無い）:

```ruby
Memo.where("title = '#{params[:q]}'").to_a
```

`freshness` は、時間と通信で結果が変わるので、違反を入れた複製では確かめない。通信できるときに、本物の作業ツリーで 1 回実行し、
終了コードと出力を確かめる。

## 4. 使い捨てプロジェクトの片付け

### 4.1 destroy

名前が `-neg-test` で終わる使い捨てプロジェクトだけに使える。実環境の名前（`-dev`、`-neg-test` で終わらない `-test`）は
拒否される。名前の判定は Docker を呼ぶ前に行われる。

```sh
<複製の絶対パス>/bin/memo-docker test <複製のプロジェクト名> <複製の状態ディレクトリの絶対パス> destroy
```

- 消すもの: そのプロジェクトのコンテナ・ネットワーク・ボリューム、名前が `-neg-app` で終わるイメージ。Docker 側が 1 つも
  残っていないことを確かめてから、状態ディレクトリの中のファイルを名前で消し、最後に空になったディレクトリを
  `rmdir` で消す。Docker 側に 1 つでも残ると、状態ディレクトリは消さずに失敗して止まる（残ったものの持ち主を
  確かめる手がかりを失わないため）。
- 状態ディレクトリで消すファイルの名前: `db-password`・`root-password`・`worktree`・`owner`・`wrong-rails-password`
  （`--probe-password` の接続の確認で、呼ぶ側が置くファイル）と、実行のたびに作られる一時ファイル `compose.*`。消す前に、
  ドットで始まる名前を含むすべてのエントリを調べ、これ以外の名前、シンボリックリンク、通常でないファイルが 1 つでも
  あれば、何も消さずに失敗する（資格情報も残る）。消す直前にも、各エントリに同じ名前と種類の判定をやり直し、確かめた後に
  足されたファイルは消さずに失敗する。
- 消さないもの: 複製の作業ツリー、状態ディレクトリを入れた親のディレクトリ（`<複製の状態ディレクトリの絶対パス>` 自体）、
  拒否の確認に使った状態ディレクトリ。これらは、呼ぶ側が 4.2 で片付ける。
- `destroy` が失敗したときは、失敗の文で、どの段で止まったかを見分ける。
  - Docker 側の段（「…remains; the state directory was kept」など）で止まったときは、同じ入口をもう一度実行してよい
    （残りの片付けが進む）。それでも残るときは、残ったものを報告し、素の `docker` で消さない。
  - 状態ディレクトリを調べる段（「Unexpected entry in the state directory; nothing was removed」「Refusing to remove a
    symbolic link; nothing was removed」など。何も消えていない）で止まったときは、もう一度実行しても同じ所で止まる。
    `ls -A <複製の状態ディレクトリの絶対パス>/<複製のプロジェクト名>` で中身を見て、想定外のエントリの名前を報告し、消さずに止める。
  - 状態ディレクトリを消す段（「Unexpected entry appeared in the state directory」「Refusing to remove a symbolic link or
    non-regular file」、または `rmdir` の「Directory not empty」）で止まったときは、調べた後に中身が変わっている。既知のファイルの
    一部はすでに消えていることがあり、もう一度実行すると資格情報の検査（「A project secret is missing…」など）で止まる。
    同じ `ls -A` で中身を報告し、残りは利用者の判断を得てから名前を指定して片付ける。

### 4.2 複製の作業ツリーと状態ディレクトリの片付け

`destroy` が成功した後に、呼ぶ側が片付ける。`rm -rf` は使わない。変数や展開に頼らず、確かめた絶対パスを字面で
書く。次の順に行う。

消えたことの確かめ（`docker` の読み取り）と、片付け（`rm`・`rmdir`）は、同じ `bash -c` に並べず、別の Bash の呼び出しに分ける。
`.claude/settings.json` の拒否の設定が、`bash -c` の中に `docker` と `rm` が並ぶと、片付けの `rm` を `docker rm` と見なして止めることがあるため。

1. 消す対象が、自分が作った複製であることを確かめる。`ls -A <複製の絶対パス>` を実行し、作業ツリーの根の中身から `.git` を
   除いたものと同じ並び（`bin`・`app`・`Dockerfile` など）であることを見る。パスが `/tmp` の下で、4.1 で使った複製であることも、
   もう一度読んで確かめる。
2. 複製の中に、外を指すシンボリックリンクが無いことを確かめる。`find <複製の絶対パス> -type l` を実行し、出力が空であること
   （あれば、指す先が複製の中であることを 1 つずつ確かめ、疑わしければ消さずに報告する）を見る。
3. `rm -r <複製の絶対パス>` を実行する（`-f` を付けない。確認を求められたら、中身を見直す）。
   複製を `git worktree add` で作った場合は、`rm -r` の代わりに次の手順にする。
   1. 複製が自分の作ったものであることを確かめる。`git -C <作業ツリーの絶対パス> worktree list` に `<複製の絶対パス>` が載っていることと、
      `git -C <複製の絶対パス> status --short` が、3.2 で入れた違反だけを示すことを見る。
   2. 元の作業ツリーから `git -C <作業ツリーの絶対パス> worktree remove <複製の絶対パス>` を実行する。入れた違反は未コミットの変更なので、
      これは「変更がある」と拒否する。1 と 2 と、この手順の確かめで複製であることを確かめた後に限り、`--force` を付けて実行する。
   3. 作ったブランチを `git -C <作業ツリーの絶対パス> branch -d <ブランチ名>` で消す。
4. 複製の状態ディレクトリは、`destroy` が `<複製のプロジェクト名>` の下を片付けた後なので、空のはずである。
   `ls -A <複製の状態ディレクトリの絶対パス>` で空を確かめ、`rmdir <複製の状態ディレクトリの絶対パス>` を実行する。空でなければ
   `rmdir` が失敗するので、消さずに中身を報告する。

### 4.3 destroy の拒否の確かめ方

`destroy` が実環境の名前を拒否することを、実データの無い新しい名前で確かめる。実環境の名前（`memo-dev` 系など、
実データを持つもの）では確かめない（判定が誤っていたときに、実データのボリュームが消えるため）。

1. `/tmp` の下に、まだ無い新しいディレクトリを作る（例 `/tmp/memo-guard-state`。以下 `<拒否の確認用の状態ディレクトリの絶対パス>`）。
2. 名前が `-neg-test` で終わらない新しい名前（例 `memo-guard-test`）で `init` する。`init` は状態ディレクトリを作るだけで、
   コンテナ・ネットワーク・ボリュームは作らない。

```sh
mkdir <拒否の確認用の状態ディレクトリの絶対パス>
bin/memo-docker test memo-guard-test <拒否の確認用の状態ディレクトリの絶対パス> init
bin/memo-docker test memo-guard-test <拒否の確認用の状態ディレクトリの絶対パス> destroy
```

3. 3 つ目が、非ゼロの終了コードと、名前の規則を理由とする拒否の文で終わることを確かめる。成功したときは、そこで
   止めて報告する（判定の誤りである）。
4. 状態ディレクトリは `destroy` が拒否したので残っている。呼ぶ側が、絶対パスを字面で指定して片付ける。
   `ls -A <拒否の確認用の状態ディレクトリの絶対パス>/memo-guard-test` で中身を見て、`init` が作った既知のファイル
   （`db-password`・`root-password`・`worktree`・`owner`）だけであることを確かめ、`rm` で 1 つずつ名前を指定して消す。
   続けて、`rmdir <拒否の確認用の状態ディレクトリの絶対パス>/memo-guard-test` と
   `rmdir <拒否の確認用の状態ディレクトリの絶対パス>` を実行する。想定外のファイルがあれば、`rmdir` が失敗するので、
   消さずに報告する。

## 5. 検査を足すとき

- `bin/memo-docker` に、次の 4 か所を足す。新しい動作は `test` モード（試験用の `-test` プロジェクト）で動かす。
  1. 使い方の行（`usage`）。
  2. 動作の許可（`case "$mode:$action"`）。
  3. 引数の数の判定（`case "$action"`。引数を 1 つ取る動作は `runner|sql` の行へ、取らない動作は何もしなくてよい）。
  4. 動作の振り分け。コンテナと MySQL が要らない動作は、`verify_ownership` の後の最初の `case "$action"`（`build`・`status`・`down`・
     `dockercheck`・`destroy` と同じ所）へ、MySQL を使う動作は、最後の `case "$action"`（`lint`・`security` と同じ所）へ足す。
- `AGENTS.md` の表で `ci` の入口に含まれると書いた検査は、`config/ci.rb` にも同じコマンドがある。入口と `config/ci.rb` の両方を、同時に直す。
- 変更だけで結果が決まる検査は `config/ci.rb`（`bin/ci`）に入れる。時間や通信で結果が変わる検査は別の入口にして、
  `bin/ci` に入れない（`freshness` がその例）。
- `AGENTS.md` の「検査のコマンド」の表と、`docs/QUALITY_SCORE.md` の「目標」の表に行を足し、`docs/harness-log.md` に
  行を足す（決まりは `scripts/harness/checks.d/README.md`）。
- 足した検査について、3 の手順で意図した違反を入れ、失敗することを確かめる。

## 6. 第2段で足す検査

第2段で足す。2-1（audit）と 2-2（Gemfile.lock の更新、スキーマとモデルの整合、テストの規約）の手順は下に書いた。2-3（スキーマの整合）の手順は 6.6 と 6.7 に書いた。

### 6.1 audit（依存の脆弱性）

- 事前に `build` と `prepare` が要る。脆弱性のデータベースは、`Dockerfile` の `ADVISORY_DB_COMMIT` で固定したコミットを、`build` のときにイメージへ入れたもの
  （`/opt/ruby-advisory-db`）である。実行時に取得も更新もしない（実行段に git は無い）ので、結果は `Gemfile.lock`、`config/bundler-audit.yml` の `ignore`、固定コミットだけで決まる。
  使われたコミットは、イメージの `/opt/ruby-advisory-db.commit`（SHA と日付の 1 行）に残る。`runner` の動作で
  `puts File.read("/opt/ruby-advisory-db.commit")` を実行して読み、`Dockerfile` の `ARG ADVISORY_DB_COMMIT` と、その隣の日付の注釈に一致することを確かめる。
- 出力の読み方: 脆弱性があると、gem の名前（`Name`）、版（`Version`）、識別子（`CVE`・`GHSA`）、重大度（`Criticality`）、`Solution`（直った版）が
  1 件ずつ出て、最後に `Vulnerabilities found!` が出て終了コード 1 になる。なければ終了コード 0。
  `Solution` の版へ上げるか、使わない gem なら外す。`config/bundler-audit.yml` の `ignore` に足してよい場合と、足すときに書くことは、
  `docs/adr/0003-lock-schema-advisory-db-route.md` の判断 6 に従う（既定は直す）。
- 固定コミットを更新する手順: `git ls-remote https://github.com/rubysec/ruby-advisory-db.git refs/heads/master` で上流の既定のブランチの先頭のコミットの SHA を得て
  （固定する SHA が、そのブランチのものであることを、ここで守る）、`Dockerfile` の `ADVISORY_DB_COMMIT` の値と、その隣の日付の注釈を書き換え、`build` をし直す
  （この段の取得が起きる）。`build` の出力の `advisory-db commit: <SHA> <日付>` の行と、上の `runner` の確かめで、固定したコミットと日付を確かめる。
  更新の目安は `docs/QUALITY_SCORE.md` の見直しの目安に合わせる。
- 失敗することの確かめ方（3.1 の複製を使う）: 複製の `Gemfile.lock` の `rack (<版>)` の 1 行（specs の行）だけを、既知の勧告に当たる版に書き換える。
  `Gemfile` は変えない。版は、`runner` の動作で `/opt/ruby-advisory-db/gems/rack/` の勧告（YAML）の `patched_versions` を読んで選ぶ。
  lock の中で rack に依存する gem の制約（`rack-session` は `>= 3.0.0` など）を満たし、rubygems.org にある版にする。
  複製で `build`（lock を変えるので `gems` の段を作り直し、このイメージの platform に当たるすべての gem〔約 100 個。2026-12-10 の確認では取得が 102 行、導入の後の表示は 105 gems〕を rubygems.org から取得する）→ `prepare` → `audit` と進め、終了コード 1 で、その gem の名前と勧告の識別子が出ることを確かめ、
  `destroy` で片付ける。2026-12-10 の確認では、rack 3.2.8 で CVE-2026-142590 から CVE-2026-142594 の 5 件が出た。

### 6.2 lock（Gemfile.lock の更新）

- `Gemfile` に gem を足す・外す・更新したら、`build` の前に実行する。`Dockerfile` の `gems` 段は `BUNDLE_FROZEN=1` なので、`Gemfile` と `Gemfile.lock` がずれていると `build` が失敗する。
  `init` で状態ディレクトリを作っておくことだけが要る（`build` と `prepare` は要らない）。
- 仕組み: `Dockerfile` の段 `lock` が `bundle lock` を実行し、段 `lock-out` が `Gemfile.lock` だけを持つ。`--update` は付けないので、`Gemfile` で要求を変えた gem と、そのために必要な依存だけが選び直され、ほかの gem の版は保たれる。
  版を指定していない gem や間接の依存の版を上げるときは、`Gemfile` にその gem の下限を書いてから `lock` を実行する。
  入口が `docker buildx build --target lock-out --output type=local,dest=<一時ディレクトリ>` で、その 1 ファイルを作業ツリーの外の一時ディレクトリへ書き出し、
  中身を確かめてから `Gemfile.lock` へ複写し、一時ディレクトリを名前で消す。コンテナも DB も compose のプロジェクトも使わない。
- 通信: `Gemfile.lock` が `Gemfile` を満たしていれば、`bundle lock` は通信しない。満たしていなければ（gem を足す・外す・要求を変えたとき）、rubygems.org へ問い合わせる（層のキャッシュが効かないと apt の取得も起きる）。通信が要るときに通信できないと失敗し、`Gemfile.lock` は変わらない。
- 結果の確かめ方: `Gemfile.lock` の差分を読み、`Gemfile` で変えた gem とその依存だけが変わっていることを見る。ほかの gem の版、PLATFORMS、BUNDLED WITH が変わっていたら、そのまま使わず原因を調べる。
- 失敗の文: 「The lock-out build failed.」はビルドの失敗（出力を読む）。「Unexpected entry in the export」「The exported Gemfile.lock is empty or is not a Gemfile.lock.」は
  書き出しが想定と違う。いずれも `Gemfile.lock` は変えない。「It was kept: <パス>」は、一時ディレクトリに想定外のものが残ったので、中身を見て報告する（消さない）。
  「Copying Gemfile.lock to the worktree failed.」は複写の失敗で、`Gemfile.lock` が途中まで書かれていることがある。差分で確かめ、もう一度 `lock` を実行する。

### 6.3 dbcheck（スキーマとモデルの整合）

- 事前に `build` と `prepare` が要る。マイグレーションを変えたら、`build` の後に `prepare` をやり直してから `dbcheck` を実行する（試験用 DB に新しいテーブル定義を反映するため）。
  `bin/rails active_record_doctor`（Active Record Doctor）が、試験用 DB のテーブル定義とモデルを突き合わせる。設定は `.active_record_doctor.rb`。
- 出力の読み方: ほかの動作と同じく、`Container …` の行と `Verified test database …` の行が先に出る（指摘が無いときもこの 2 種類は出る）。指摘は、その後に 1 行ずつ出て、指摘があると終了コード 1。指摘が無ければ終了コード 0。
  例: ``add a `presence` validator to Memo.title - it's NOT NULL but lacks a validator``（検出器 `missing_presence_validation`。NOT NULL の列にモデルの検証が無い）。
- 直し方: 指摘の内容に合わせて、モデルかマイグレーションを直す。無視を足してよい場合と、書くことは `docs/adr/0001-check-entry-points.md` の判断 7 に従う（既定は直す）。

### 6.4 lint の Minitest の規則

- `.rubocop.yml` の `plugins:` で rubocop-minitest を読み込んでおり、`lint` が `test/` の書き方も見る。出力の規則名は `Minitest/…`（例 `Minitest/AssertNil`、`Minitest/EmptyLineBeforeAssertionMethods`）。
- `Minitest/MultipleAssertions`（1 つの試験の assertion が 3 個を超えると指摘）は、`test/integration` だけ `.rubocop.yml` の `Exclude` で除いている（理由は同じ所の注釈）。ほかの `test/` では有効。

### 6.5 2-2 の違反確認（3.1 の複製を使う）

- dbcheck（A5）: 複製の `app/models/memo.rb` から `validates :title, presence: …` の行を消す（`title` は NOT NULL の列）。複製で `init` → `build` → `prepare` → `dbcheck` と進め、
  終了コード 1 で ``add a `presence` validator to Memo.title …`` の行が出ることを確かめる。`.active_record_doctor.rb` の無視は `missing_presence_validation` を止めない（2026-12-10 の確認）。
- Minitest（A6b）: 複製の `test/models/memo_test.rb` の `assert_includes` の後に `assert_equal nil, modes.first` を 1 行足す。`build` → `prepare` → `lint` で、終了コード 1 と
  `Minitest/AssertNil: Prefer using assert_nil(modes.first).` が出ることを確かめる。
- どちらも、確かめた後は `destroy` と、4.2 の片付けを行う。

### 6.6 schemacheck（スキーマの整合）と db/schema.rb の受け取り直し

- 事前に要るのは `build` だけ（`prepare` は要らない。試験用 DB は `schemacheck` が作り直す）。`schemacheck` は、試験用の環境の試験用 DB（`memo_test`）でなければ最初に止まる。
  そうであれば、試験用の DB を `db:purge`（DB を消して作り直す）で空にし、空であることを確かめ、`db/schema.rb` をコンテナの中だけで別の場所へ移してから `db:migrate` で
  マイグレーションの全件を流し、書き出された `db/schema.rb` を、先に保存した元と突き合わせる。続けて `db:migrate:redo` をして、もう一度突き合わせる。
  `db/schema.rb` を移すのは、`db:migrate` が、記録の表の無い DB では `db/schema.rb` があればそれを読み込み、マイグレーションを流さないため（理由と確かめは ADR 0003）。
  作業ツリーの `db/schema.rb` は変わらない。実行後の試験用 DB はマイグレーションから作られた状態になる（`test` はその後も通る）。
- 出力の読み方: 段ごとに `== schemacheck <番号>: …` の見出しが出る。見出しの次の行から次の見出しまでが、その段の出力である。
  - 段 0 の前で失敗（見出しが出る前に「schemacheck runs only in the test environment on memo_test」）: 試験用の環境の試験用 DB ではない。入口は `test` モードでしか `schemacheck` を通さないので、
    ふつうは起きない。止まる側は、複製の入口の期待値の文字列を書き換える違反確認 (d)（6.7）で実機で確かめた（終了コード 1。起動時の `Verified …` の行の後、段 0 の見出しより前に、この文が出る）。
  - 段 0 で失敗: `db/schema.rb` が無い（段 1 以降は実行されず、DB は作り直されない）。次の手順の、`db/schema.rb` が無いときの道で受け取る。
  - 段 1・2 で失敗: DB を作り直せない（権限や接続）、または空にならなかった。出力を読む。段 1（`db:purge`）の途中で止まって試験用 DB が無くなると、次の実行は、
    止まった直後（DB のコンテナの健康診断が続けて失敗して「健康でない」と判定されるまでの約 90 秒）は `Verified …` の行より前に `Unknown database 'memo_test'` で失敗し、
    その後は DB のコンテナの健康診断が通らず、`bin/memo-docker` が DB の起動待ち（最大 120 秒）で失敗する（どちらの症状も推測で、実機では試していない）。そのときの戻し方（これも未試験）は、
    古いプロジェクトを `down` で止めたうえで、名前が `-neg-test` で終わる使い捨てのプロジェクトなら `destroy` で片付ける。
    それ以外の試験用プロジェクトは、新しいプロジェクト名で `init` からやり直し、残った古いボリュームの名前を報告する（ボリュームは消さない。素の `docker` でも消さない）。
  - 段 3 で失敗: マイグレーションが流れない。出力のマイグレーションの名前と例外を読む。
  - 段 4 で失敗: `diff -u` が出る。`-` が作業ツリーの `db/schema.rb`、`+` がマイグレーションの全件から作った結果。マイグレーションを直すか、`db/schema.rb` を受け取り直す。
  - 段 5 で失敗: `db:migrate:redo`（最後のマイグレーションを戻して流し直す）の失敗。`ActiveRecord::IrreversibleMigration` なら、`down` が無いか戻せない。
  - 段 6 で失敗: redo の後のスキーマが元と違う（`down` と `up` が対称でない）。
  最後に `== schemacheck: OK` が出て終了コード 0 なら通過。
- `db/schema.rb` の受け取り直し（導入時と、マイグレーションを足したり変えたりしたとき。`runner` の標準出力にはコンテナ起動時の確認の行が混ざるので、区切りの行の間だけを使う）:
  1. `db/schema.rb` が作業ツリーにあるとき: `build` の後に `schemacheck` を実行する（段 4 で失敗してよい）。段 3 まで進めば、試験用 DB はマイグレーションの全件から作られている（`prepare` や既存の DB の状態に頼らない。
     既存のマイグレーションを変えた後でも、DB が古い定義のままになることがない）。段 3 で失敗したら、先にマイグレーションを直す。
     `schemacheck` の後の DB は、段 4 で失敗したときは `db:migrate` を終えた状態、最後まで通ったときは `db:migrate:redo` を終えた状態になる（どちらも全件を流した状態）。
     段 5 で `db:migrate:redo` が失敗すると、DB は途中の状態になるので、その場合は先に失敗を直し、`schemacheck` を最後まで通してから受け取る。
     `db/schema.rb` が作業ツリーに無いとき（導入時、マイグレーションのまとめ直しの後）: `schemacheck` は段 0 で止まり、DB を作り直さない。名前が `-neg-test` で終わる使い捨てのプロジェクト（3.1 の名前の決まり）で `init` → `build` → `prepare` を実行する
     （`db/schema.rb` が無ければ、`prepare` はマイグレーションの全件を流す。2-3 より前の `prepare` の実行で、`CreateMemos: migrating` が出たことを確かめてある）。その DB を、次の手順 2 で書き出し、書き出した後に `destroy` で片付ける（ふつうの名前の試験用プロジェクトは `destroy` できず、ボリュームが残るため）。
     この道の全体（使い捨てのプロジェクトでの `prepare` の後に受け取る流れ）は、実機で通していない（`prepare` が全件を流すことだけを確かめた）。
  2. `runner` で、区切りの行の間にスキーマを出す。標準出力を作業ツリーの外のファイルに受け、標準エラーは別に受ける。
     `bin/memo-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> runner 'puts "-----BEGIN schema.rb-----"; ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, $stdout); puts "-----END schema.rb-----"' > <作業ツリーの外のファイル> 2> <標準エラーのファイル>`
  3. 受けたファイルで、次の 3 点を確かめる。(1) 区切りの行がそれぞれ 1 つだけある。(2) 区切りの間の最初の行が、Rails の注釈の `# This file is auto-generated from the current state of the database. Instead` である。
     (3) 区切りの間に `Verified` の行が無い。
  4. 区切りの 2 行を除いた間を `db/schema.rb` に書く。`version:` の値が `db/migrate/` の最新のマイグレーションの版と一致することを確かめる。
  5. `build` をやり直してから（作業ツリーに書いた `db/schema.rb` は、`build` をやり直すまでイメージに入らない）、もう一度 `schemacheck` を実行し、通ることを確かめる。
     `db/schema.rb` が無いときの道から来て、ふつうの試験用プロジェクトがまだ無いときは、`init` から始める。
- マイグレーションは、空の DB から全件を流せるように保つ。マイグレーションの中でアプリのモデルや外部に頼らない（`schemacheck` が空の DB から全件を流すため）。
  空の DB から流せなくなったら、古いマイグレーションをまとめ直すかどうかは、利用者に諮る（コミット済みのマイグレーションを書き換える決めなので、承認の場面を減らさない）。

### 6.7 2-3 の違反確認（3.1 の複製を使う）

複製ごとに `init` → `build` → `schemacheck` → `destroy` と進め（`prepare` は要らない。`schemacheck` が DB を作り直す）、4.2 の片付けを行う。違反は 1 回に 1 種類で、複製を 4 つ作る（(d) は検査の環境の確かめの確認）。

- (a) 複製の `db/schema.rb` の `memos` の列の行を 1 行書き換える（例 `t.text "title", size: :long, null: false` から `null: false` を外す）。期待: 非ゼロ。段 4 で失敗し、`diff` に書き換えた行だけが出る。
- (b) 複製に 2 件目のマイグレーション（小さな別の表を作る。版は 1 件目より後）を足し、複製の `db/schema.rb` を、その表と新しい版を含む内容に書き換えたうえで、`memos` の列の行を 1 行書き換える。
  期待: 非ゼロ。段 4 で失敗し、`diff` に `memos` の書き換えた行が出る。足した表の行が合わないと、その行も `diff` に出る。「最後の 1 件だけを戻す」検査の弱さ（それ以前のマイグレーションの食い違いを見逃す）を見つける試験である。
- (c) 複製に、スキーマを変えない戻せないマイグレーション（`up` は `execute "SELECT 1"` だけ、`down` は `raise ActiveRecord::IrreversibleMigration`）を足し、複製の `db/schema.rb` は `version:` の値だけを新しい版に直す。
  期待: 段 4 は通り、段 5 の `db:migrate:redo` が `ActiveRecord::IrreversibleMigration` で失敗して非ゼロ。
- (d) 環境の確かめの止まる側: 複製の `bin/memo-docker` の `schemacheck` の中の期待値の文字列 `test:memo_test` を別の値（例 `test:memo_other`）に書き換える（複製の `config/ci.rb` と作業ツリーは変えない）。
  期待: 終了コード 1。起動時の `Verified …` の行の後、`== schemacheck 0` の見出しより前に「schemacheck runs only in the test environment on memo_test」が出て止まる。DB には触れない。
- 実行前に、違反の無い作業ツリーで `schemacheck` が通り、段 3 の出力に `CreateMemos: migrating` が出る（マイグレーションが流れた）ことを確かめる。出なければ、`db/schema.rb` から DB が作られていて、(a)(b) を見逃す。
