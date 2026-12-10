# メモアプリの開発環境

## 開発を始める

Docker の前提、開発環境の起動、稼働確認、停止は [アプリの起動の手順](.claude/skills/run-memo-app/SKILL.md) にあります。

## 試験する

リポジトリのルートで実行します。起動手順で設定した `memo_project` と `memo_state` を使います。開発用と試験用のプロジェクト名は末尾だけを `-dev` と `-test` に分けると、同じアプリイメージを使えます。試験用の `init` はその名前の初回に実行します。

~~~sh
memo_test_project="${memo_project%-dev}-test"
bin/memo-docker test "$memo_test_project" "$memo_state" init
bin/memo-docker test "$memo_test_project" "$memo_state" prepare
bin/memo-docker test "$memo_test_project" "$memo_state" test
bin/memo-docker test "$memo_test_project" "$memo_state" lint
~~~

## 試験環境を停止する

~~~sh
bin/memo-docker test "$memo_test_project" "$memo_state" down
~~~

開発・試験環境の分離、公開範囲、通常停止時の保存領域の扱いは [設計の不変条件](ARCHITECTURE.md#不変条件) を参照してください。保存と分離の確認方法は [品質目標](docs/QUALITY_SCORE.md#目標) にあります。
