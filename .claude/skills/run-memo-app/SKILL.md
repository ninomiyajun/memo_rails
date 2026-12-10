---
name: run-memo-app
description: このプロジェクトのアプリを起動し、動いていることを確かめ、止めて、止まったことを確かめる手順。アプリを run / start / launch する、起動して画面を確かめる、変更が動いているアプリで効いているかを見る、受け入れ確認でアプリを動かす、と頼まれたときに使う。
---

# memo-app の起動・確認・停止

パスはすべてリポジトリの根からの相対である。

## 前提

macOS の Docker Desktop（ローカルの `desktop-linux`）、Docker Compose、Bash、jq、OpenSSL、curl を使います。Docker Engine 29.9.3、Compose 5.7.1 の Linux arm64 環境で起動を確認済みです。コンテナでは Ruby 3.4.13、Rails 8.1.4.1、MySQL イメージ（タグ 8.4.13.1）を固定し、アプリの依存は `build` で導入します。ホストの `127.0.0.1:3000` を使用できることを確認してください。

macOS ホストでリポジトリのルートから操作し、Rails と MySQL はローカル Docker のコンテナで動かします。確認用のブラウザーもこのホストの `127.0.0.1` に接続します。

受け入れ確認では、この手順に書いた場所で起動する（手順に無い場所で起動しない）。ブラウザ（Playwright MCP）は、
受け入れ確認の担当が動いている場所の 127.0.0.1 にだけつなぐので、その場所とここに書いた場所を合わせる。

## 起動のコマンド

`memo-local-dev` を作業ツリー専用の未使用名に置き換えます。末尾は `-dev` にします。`init` はその名前の初回に実行し、作業ツリー外の状態ディレクトリに MySQL の資格情報と所有情報を作ります。再開時は同じ名前と状態ディレクトリで `start` を実行します。3000番を別の環境が使っている場合は、その環境が空くまで起動を保留します。

```sh
memo_project=memo-local-dev
memo_state="$HOME/.local/share/memo-app"
mkdir -p "$memo_state" &&
  bin/memo-docker development "$memo_project" "$memo_state" init &&
  bin/memo-docker development "$memo_project" "$memo_state" build &&
  bin/memo-docker development "$memo_project" "$memo_state" prepare &&
  bin/memo-docker development "$memo_project" "$memo_state" start
```

コード変更を反映するには `build` を再実行します。DB のマイグレーションは `migrate` で明示的に実行します。既存データの資格情報を変更する場合は MySQL 側の変更が必要です。

## 起動の完了の確かめ方

`bin/memo-docker development "$memo_project" "$memo_state" status` で Rails と MySQL の稼働を確認します。同じホストから次のコマンドを実行し、終了コード0と HTTP 200 を確認します。

```sh
curl --noproxy '*' --fail --max-time 3 -sS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:3000/up
```

## 止め方と止まったことの確かめ方

起動に使った自分のプロジェクト名と状態ディレクトリで、次の `down`、`status`、接続確認、保存領域の確認を順に実行します。`status` で対象のコンテナが表示されず、`curl` が接続を拒否され、`volume inspect` が成功することを確認します。

```sh
bin/memo-docker development "$memo_project" "$memo_state" down
bin/memo-docker development "$memo_project" "$memo_state" status
curl --noproxy '*' --max-time 3 http://127.0.0.1:3000/up
docker --context desktop-linux volume inspect "${memo_project}_mysql-data" --format '{{.Name}}'
```

## 確認用のデータで起動する方法

確認専用の未使用 `-dev` 名を選び、その名前と状態ディレクトリで先に `init`、`build`、`prepare` を済ませます。確認時は同じ名前と状態ディレクトリで `start` し、同じホストのブラウザーで空の一覧を確認してから、確認用のメモを手入力します。例はタイトル「買い物」、本文は1行目に「牛乳」、2行目に「卵」です。メモの確認には、この PC 内の Rails と確認専用の MySQL を使います。外部ネットワークを遮断した状態での起動は未確認です。
