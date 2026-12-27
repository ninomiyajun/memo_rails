# Docker の共通化、メモの引き継ぎ、定期点検

## 作業の場所

ブランチは `feat/drift-scan-remove`、worktree のディレクトリ名は `memo-drift`。

## 目的

開発と試験の Docker 操作を共通部品 rails-docker に集約し、画面・URL・機能・DB スキーマと保存済みメモを引き継ぐ。続けて定期点検を導入し、手元と GitHub Actions で報告を確認した後に取り外す。共通化、定期点検の導入、取り外しはそれぞれ PR 1、PR 2、PR 3 で扱う（PR 1 は #2、PR 2 は #3、PR 3 は #4）。

製品の仕様は `docs/product-specs/memo.md`、構成と公開範囲は [ARCHITECTURE.md の不変条件](../../../ARCHITECTURE.md#不変条件) に従う。入口の併存、旧ボリュームの転用、正式登録を待つ案は [ADR 0004](../../adr/0004-adopt-rails-docker.md) に記録する。新旧のプロジェクト名と作業場所を分け、元の保存領域を保全する。

- 後回し: 共通部品 rails-docker を正式に登録する。持ち越し: TD-4

## 検証（完了の条件）

### V1 固定版とローカル検査の照合

- 前提: この計画の手順 1 の固定版との照合では、比較元の rails-docker を `4c6b695b` に固定する。
- 操作: 描画した 8 ファイルと差分、旧入口と専用試験の削除、Shell・Ruby・jq の構文、現行の参照と文書検査を確認する。検査用の複製で 8 ファイルを 1 件ずつ退避し、その都度文書検査を実行して戻す。
- 期待する結果: 描画との差は DB 起動引数、jq の対応する期待値、旧状態を除外する 2 行だけ。文書検査は欠落した各パスを報告し、復元後に通る。自己確認のログに終了値と差分を残す。
- 確かめ方: 自動テスト

### V2 Docker の構成・接続・検査・権限・復旧

- 前提: この計画の手順 1 の Docker での検証では、開発用と使い捨ての試験用の名前、作業ツリー外の状態、合成メモを使う。
- 操作: 両モードの `validate`、DB 起動引数の欠落と復元、`build`、`prepare`、全 6 段の `ci`、単独のスキーマ検査と Brakeman の版確認を記録する。稼働引数、DB 名、UUID とログ設定、Rails の権限と書き込み先を調べる。確認用の環境を停止し、監督が元の物理パスから旧環境を復旧する。
- 期待する結果: 引数欠落時に相違パスが出て起動を拒否し、復元後は通る。既存の試験ボリュームと UUID を保ったままバイナリログを無効にできる。開発・試験の DB、イメージ、ボリュームは別で、試験前後の合成メモの保存値は一致する。一般権限の Rails が必要な場所へ書け、旧環境の同じ保存領域で `/up` が HTTP 200 を返す。判断に使った終了値と観測値を残す。
- 確かめ方: 自動テスト

### MEMO-11 保存したメモの読み戻し

- 前提: 確認用の開発環境に合成メモを保存する。
- 操作: 保存領域を保って `down` と `start` で Rails と MySQL の両コンテナを作り直し、一覧、詳細、SQL の読み取りで照合する。
- 期待する結果: 再作成の前後で残したメモの ID、題名、本文、更新値が一致し、削除したメモは表示されない。再作成前後の画面と合成データの照合結果を記録する。
- 確かめ方: 受け入れ確認
- 対象ファイル: bin/app-docker bin/app-docker-config.jq bin/app-entrypoint bin/verify-database.rb Dockerfile compose.yaml compose.development.yaml config/database.yml config/routes.rb app/controllers/memos_controller.rb app/models/memo.rb app/views/memos/_detail.html.erb app/views/memos/_form.html.erb app/views/memos/delete_confirmation.html.erb app/views/memos/edit.html.erb app/views/memos/index.html.erb app/views/memos/new.html.erb app/views/memos/not_found.html.erb app/views/memos/show.html.erb db/schema.rb

### MEMO-12 サーバー描画と MySQL への保存

- 前提: 確認用の開発環境を起動し、合成メモだけを使う。
- 操作: ブラウザーで作成、一覧、詳細、編集、タイトルを空にした作成と編集、削除確認と削除を行う。各操作後にサーバーの HTML と MySQL の件数・保存値を照合する。
- 期待する結果: HTML の一覧と詳細に保存値が出る。保存・更新・削除が MySQL と一致し、無効な作成では件数、無効な編集では保存値が変わらず、入力エラーが表示される。各操作の画面と合成データの照合結果を記録する。
- 確かめ方: 受け入れ確認
- 対象ファイル: bin/app-docker bin/app-docker-config.jq bin/app-entrypoint bin/verify-database.rb Dockerfile compose.yaml compose.development.yaml config/database.yml config/routes.rb app/controllers/memos_controller.rb app/models/memo.rb app/views/memos/_detail.html.erb app/views/memos/_form.html.erb app/views/memos/delete_confirmation.html.erb app/views/memos/edit.html.erb app/views/memos/index.html.erb app/views/memos/new.html.erb app/views/memos/not_found.html.erb app/views/memos/show.html.erb db/schema.rb

### V3 メモの引き継ぎと再照合

- 前提: この計画の手順 2 では、まず合成データで移行を検証する。合格後、監督が新旧の名前、所有パス、状態と編集停止を確認してから切り替える。
- 操作: 空の新 DB に対し `prime`、`copy`、`verify` を実行する。新環境を起動して再作成し、再度 `verify` する。合成試験では最初から最後までの入力、途中失敗時のロールバック、確定応答を失った場合の再照合も実行する。
- 期待する結果: 件数、ID、題名、本文、作成・更新日時と次回採番値が一致し、再作成後も `match=yes` かつ `/up` が HTTP 200。実メモを記録せず、終了値と照合結果を残す。監督が機械の照合の合格を確かめて編集を解禁し、同時に利用者へ知らせる。
- 確かめ方: 自動テスト

### V4 定期点検の導入と取り外し

- 前提: この計画の手順 3 では、切り替え後に PR 2 で定期点検を導入し、PR 3 で取り外す。
- 操作: 手元と GitHub Actions で報告を受け取り、取り外し後に差分、文書検査、写しと正本の一致、検査の由来を照合する。
- 期待する結果: 手元で書式・コードの安全性・依存の脆弱性・DB 定義・DB 設計・Rails 試験の 6 件、GitHub Actions で書式・コードの安全性の 2 件の報告が届く。取り外し後は PR 2 の変更が戻り PR 1 が残る。文書検査と写しの照合が通り、検査の由来に取り外しの PR と理由が残る。
- 確かめ方: 自動テスト

## 手順

1. Docker の入口を置き換え、固定版との照合、文書検査、Docker での検証と画面の受け入れ確認を行う。
2. 合成データで移行を検証し、手順 1 と合成データでの移行検証が合格した後に、監督がメモを新環境へ引き継ぐ。
3. 定期点検を入れ、手元と GitHub Actions で報告を確かめてから外す。点検の準備は手順 1 の検証と並行でき、点検の実行は切り替え完了後に行う。

切り替えの手順は `~/.claude/plans/2026-12-27-memo-docker-drift-release.files/cutover.md` にある。

## 進捗

### 状態の表

| 項目 | 状態 | 根拠 |
|---|---|---|
| V1 | 済 | 2026-12-27、本計画の進捗に記した描画との照合、文書の検査、必須ファイル 8 件の欠落検出が合格（`@902e791` に未コミットの変更を含む）。 |
| V2 | 済 | 2026-12-27、進捗に記した Docker の検証が合格。監督が元の物理パスと元の版から旧環境を起動し直し、`/up` と一覧が HTTP 200 を返し、メモの件数は停止前と一致した。Docker の検証と旧環境の復旧は `@038b4b0` と同じ内容で確かめた（確認時は未コミットの変更を含む）。 |
| MEMO-11 | 済 | 2026-12-27、[2026-12-27-memo-docker-drift-release.acceptance.md](2026-12-27-memo-docker-drift-release.acceptance.md) の実行 1 で合格（確認開始時の未コミットの変更を含み、対象ファイルは `@038b4b0` と一致）。 |
| MEMO-12 | 済 | 2026-12-27、[2026-12-27-memo-docker-drift-release.acceptance.md](2026-12-27-memo-docker-drift-release.acceptance.md) の実行 1 で合格（確認開始時の未コミットの変更を含み、対象ファイルは `@038b4b0` と一致）。 |
| V3 | 済 | 2026-12-27、使い捨ての新旧の環境と合成メモ 3 件で、移行・途中失敗時の取り消し・再照合を含む 11 項目の試験がすべて合格した。2026-12-27、`@e2f6917` の入口で新環境 `memo-app-dev` を用意し（未コミットの変更なし）、旧環境を止めてからメモを写した。1 件の全項目と次回採番値が一致した（`match=yes`）。新環境を停止して起動し直した後も `match=yes` で、`/up`・一覧・詳細は HTTP 200 を返した。監督が編集を解禁した。 |
| V4 | 済 | 2026-12-27、手元では #2 の候補に定期点検を重ねた使い捨ての複製（`@f1db697`、未コミットの変更なし）で、lint・security・audit・schemacheck・dbcheck・test の 6 段がすべて終了コード 0 で、報告は 1 件だった。同日、`@ae9deeb` で GitHub Actions の手動実行（実行の番号 52058029197） が成功し、lint と security は終了コード 0 で、報告を成果物として受け取った。どちらの要対応も 1 件で、技術的負債の一覧の TD-3 の場所の書き方による既知の所見だった。#4 で #3 の変更を取り消し、`e2f6917` との差は検査の由来の記録の 1 行と、計画と受け入れ確認の記録だけだった。文書の検査と写しの照合は合格した（未コミットの変更を含めて確認）。 |
| 手順 1 | 済 | 2026-12-27、V1・V2・MEMO-11・MEMO-12 が済。 |
| 手順 2 | 済 | 2026-12-27、V3 のとおりメモを引き継いだ。旧環境を停止し、保存領域と状態フォルダーを残した。 |
| 手順 3 | 済 | 2026-12-27、手元と GitHub Actions の結果、取り外しの差分は V4 を参照。 |

- 2026-12-27、手順 1 の途中で区切った。作業担当は描画先 8 件の照合、旧 3 ファイルの削除、文書検査、Shell・Ruby・jq の構文確認を終えた。文書検査の試験は 187 件が期待どおりで、適用外は 2 件。検査用の複製で各必須ファイルの欠落を 8 件とも検出し、復元後は終了 0。ホストの Ruby は 2.6.10 を使った。
- 2026-12-27、取りまとめ役が使い捨ての試験環境と確認用の開発環境で実測した。構成の照合（DB 起動引数を外すと拒否）、同じ保存領域での `log_bin` の 1 から 0 への切り替え、`ci` の全 6 段、`schemacheck`、`freshness`、`dockercheck`、UID/GID 1000 での書き込み、試験前後の開発データの一致が合格した。
- 2026-12-27、画面の受け入れ確認は MEMO-11 と MEMO-12 ともに合格した。確認用の開発環境でサーバーの PID ファイルが作成され、`/up` が HTTP 200 を返すことを確かめた。実装レビューは 2 回目で必須の指摘が 0 件になった。手順 1 の残りは、監督による旧環境の復旧とマージである。
- 2026-12-27、旧環境の復旧、メモの引き継ぎ、定期点検の導入・確認・取り外しを終えた。

手順 1 の変更（`902e791` からの差分）と確認の記録は、次のとおり。

- Docker の共通化。新入口の `bin/app-docker`、構成照合の `bin/app-docker-config.jq`、コンテナ起動時の `bin/app-entrypoint` を追加した。`Dockerfile` を共通部品のイメージ定義に置き換え、`compose.yaml` でバイナリログを無効にし、`compose.development.yaml` で開発のローカル公開と健全性確認を定めた。`.dockerignore` を共通部品に合わせ、旧状態を引き続き除外した。旧入口の `bin/memo-docker` と `bin/memo-entrypoint`、専用試験の `test/bin/memo-docker.test.sh` を削除した。
- DB の接続と検査。`config/database.yml` と `bin/verify-database.rb` が読む接続用の環境変数を `APP_` 系に変更した。`config/ci.rb` のスキーマ検査と `test/integration/database_environment_test.rb` を新しい試験用 DB 名に合わせた。`.active_record_doctor.rb` の案内を新入口に変更し、`scripts/harness/harness.conf` の必須ファイルに描画先 8 件を追加した。
- 運用文書。`README.md` と `AGENTS.md` を現行の試験・片付けの入口に合わせた。`ARCHITECTURE.md` に環境分離と構成照合を、`docs/QUALITY_SCORE.md` に開発データの保全と検査の観測点を反映した。`docs/harness-log.md` に新入口への変更の由来を追記した。`.claude/skills/run-memo-app/SKILL.md` は起動・再利用・復旧を、`.claude/skills/memo-checks/SKILL.md` は検査・複製・片付けを現行の手順に合わせた。
- 判断と引き継ぎ。`docs/adr/0004-adopt-rails-docker.md` を追加して採用の判断を記録し、`docs/adr/README.md` の目録に載せた。本計画 `docs/exec-plans/active/2026-12-27-memo-docker-drift-release.md` を追加し、`docs/exec-plans/tech-debt-tracker.md` に部品の正式登録を引き継いだ。
- [2026-12-27-memo-docker-drift-release.acceptance.md](2026-12-27-memo-docker-drift-release.acceptance.md) に、画面の受け入れ確認で MEMO-11 と MEMO-12 が合格したときの操作と証拠を記録した。

## 発見

- 定期点検では、技術的負債 TD-3 の場所に行番号が付いているため、「ファイルが無い」と判定された。

## 判断の記録

固定版の採用、旧領域の保全、構成の照合は [ADR 0004](../../adr/0004-adopt-rails-docker.md) に記録した。追加の判断は、根拠とともにここに追記する。

- 手元の点検は切り替え前に #2 の候補版で行った。その後に #2 で変わったのは文書 8 件で、6 段が検査するコードは同じだったため、切り替え後の再実行は省いた。GitHub Actions での確認は切り替え後に行った。

## 結果と振り返り

Docker の入口を共通化し、旧環境の復旧を確認した。切り替え後は旧環境を停止し、保存領域と状態フォルダーを残した。
新環境に引き継いだメモ 1 件の全項目と次回採番値は、起動し直した後も一致した。`/up`・一覧・詳細は HTTP 200 を返し、監督が編集を解禁した。
手元と GitHub Actions の定期点検はすべての段が終了コード 0 で、要対応はそれぞれ既知の所見 1 件だった。#4 で定期点検を取り外し、文書の検査と写しの照合が通った。
共通部品 rails-docker の正式登録は、技術的負債の一覧の TD-4 に持ち越した。
