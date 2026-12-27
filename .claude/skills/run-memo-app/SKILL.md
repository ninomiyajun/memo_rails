---
name: run-memo-app
description: このプロジェクトのアプリを起動し、動いていることを確かめ、止めて、止まったことを確かめる手順。アプリを run / start / launch する、起動して画面を確かめる、変更が動いているアプリで効いているかを見る、受け入れ確認でアプリを動かす、と頼まれたときに使う。
---

# memo-app の起動・確認・停止

パスはすべてリポジトリの根からの相対である。

## 前提

macOS の Docker Desktop（ローカルの `desktop-linux`）、Docker Compose、Bash、jq、OpenSSL、lockf、curl を使います。旧環境は Docker Engine 29.9.3 と Compose 5.7.1 の Linux arm64 環境で起動を確認しました。コンテナでは Ruby 3.4.13、Rails 8.1.4.1、MySQL イメージ（タグ 8.4.13.1）を固定し、アプリの依存は `build` で導入します。ホストの `127.0.0.1:3000` を使用できることを確認してください。

macOS ホストでリポジトリのルートから操作し、Rails と MySQL はローカル Docker のコンテナで動かします。確認用のブラウザーもこのホストの `127.0.0.1` に接続します。

受け入れ確認では、この手順に書いた場所で起動する（手順に無い場所で起動しない）。ブラウザ（Playwright MCP）は、
受け入れ確認の担当が動いている場所の 127.0.0.1 にだけつなぐので、その場所とここに書いた場所を合わせる。

## 起動のコマンド

通常の開発環境は `~/Documents/works/projects/memo_rails` の `memo-app-dev` です。次の変数を同じシェルで設定します。
`init` はその名前での初回だけ実行し、作業ツリー外の状態ディレクトリに MySQL の資格情報と所有情報を作ります。
切り替えでは、監督が合成データでの移行を確認し、新 DB を準備してから旧環境の停止とメモの引き継ぎを進めます。

```sh
memo_root="$HOME/Documents/works/projects/memo_rails"
memo_project=memo-app-dev
memo_state="$HOME/.local/share/memo-app"
mkdir -p "$memo_state" &&
  bash "$memo_root/bin/app-docker" development "$memo_project" "$memo_state" init &&
  bash "$memo_root/bin/app-docker" development "$memo_project" "$memo_state" build &&
  bash "$memo_root/bin/app-docker" development "$memo_project" "$memo_state" prepare
```

通常の再開では同じ名前と状態ディレクトリで次を実行します。3000 番を別の環境が使っている場合は起動を保留します。

```sh
bash "$memo_root/bin/app-docker" development "$memo_project" "$memo_state" start
```

コード変更後は `build` を実行し、稼働中なら `down` で停止してから `start` で再開します。
DB のマイグレーションは `migrate` で明示的に実行します。既存の資格情報を変更する場合は MySQL 側の変更が必要です。

## 起動の完了の確かめ方

`bash "$memo_root/bin/app-docker" development "$memo_project" "$memo_state" status` で Rails と MySQL の稼働を確認します。同じホストから次のコマンドを実行し、終了コード0と HTTP 200 を確認します。

```sh
curl --noproxy '*' --fail --max-time 3 -sS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:3000/up
```

## 止め方と止まったことの確かめ方

起動に使った自分のプロジェクト名と状態ディレクトリで、次の `down`、`status`、接続確認、保存領域の確認を順に実行します。`status` で対象のコンテナが表示されず、`curl` が接続を拒否され、`volume inspect` が成功することを確認します。

```sh
bash "$memo_root/bin/app-docker" development "$memo_project" "$memo_state" down
bash "$memo_root/bin/app-docker" development "$memo_project" "$memo_state" status
curl --noproxy '*' --max-time 3 http://127.0.0.1:3000/up
docker --context desktop-linux volume inspect "${memo_project}_mysql-data" --format '{{.Name}}'
```

## 確認用のデータで起動する方法

- 初回は、確認対象の作業ツリーの絶対パスを `memo_root` に、作業ツリー外の空の状態ディレクトリの絶対パスを `memo_state` に指定します。`memo_project` には `memo-check-dev` など未使用の `-dev` で終わる名前を選び、`init`、`build`、`prepare` を実行します。別の作業ツリーで確認するときも、未使用の `-dev` で終わる名前を選んで初回の手順を行います。
- 同じ作業ツリーで再利用するときは、元のプロジェクト名と状態ディレクトリを指定し、`init` を省いて `build`、`prepare` を実行します。

3000 番が空いたことを確認して `start` し、同じホストのブラウザーで合成メモだけを使います。例はタイトル「買い物」、本文は 1 行目に「牛乳」、2 行目に「卵」です。

## 旧環境へ戻すとき

memo-app のフォルダーは古い環境に戻すときだけ使い、ふだんは起動しない。

- 新環境で編集を始める前に戻す場合は、新環境を停止し、3000 番への接続が拒否されることを確認します。監督が元の物理パス `~/Documents/works/projects/memo-app` にある旧版の手順で `memo-local-dev` を起動し、保全した状態とボリュームを使います。
- 新環境で編集を始めた後に戻す場合は、新旧両方でメモの編集を止め、新環境を停止し、両方の保存領域を残します。監督と利用者が追加・更新・削除されたメモの差を確認し、利用者が差の扱いを決めるまで旧環境で編集を再開しません。
