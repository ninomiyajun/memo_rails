# メモアプリの開発環境

## 開発を始める

Docker の前提、開発環境の起動、稼働確認、停止は [アプリの起動の手順](.claude/skills/run-memo-app/SKILL.md) にあります。

## 試験する

リポジトリのルートで実行します。試験用の `memo-check-neg-test` は専用の保存領域とイメージを使います。
状態ディレクトリは作業ツリー外に用意し、同じ名前での `init` は初回だけ実行します。

~~~sh
check_state="$HOME/.local/share/memo-app"
mkdir -p "$check_state"
bash bin/app-docker test memo-check-neg-test "$check_state" init
bash bin/app-docker test memo-check-neg-test "$check_state" build
bash bin/app-docker test memo-check-neg-test "$check_state" prepare
bash bin/app-docker test memo-check-neg-test "$check_state" test
bash bin/app-docker test memo-check-neg-test "$check_state" lint
bash bin/app-docker test memo-check-neg-test "$check_state" down
~~~

使い捨て環境を片付けるときは `bash bin/app-docker test memo-check-neg-test "$check_state" destroy` を実行します。[検査の手順](.claude/skills/memo-checks/SKILL.md#4-使い捨てプロジェクトの片付け) の 4.2 は、作業ツリーの複製を作った場合だけ行います。

開発・試験環境の分離、公開範囲、通常停止時の保存領域の扱いは [設計の不変条件](ARCHITECTURE.md#不変条件) を参照してください。保存と分離の確認方法は [品質目標](docs/QUALITY_SCORE.md#目標) にあります。
