# 品質目標

このプロジェクトの品質目標と、測る項目。

## 目標

| 目標 | 測る項目 | 確かめ方 | 検査の識別子 |
|---|---|---|---|
| 文書が実物と合っている | 必須のファイル、地図、リンク、目録の不整合（0 を保つ） | `bash scripts/harness/check-docs.sh` | - |
| 保存の正しさと開発・試験の分離を保ちます。 | Rails 試験の失敗と RuboCop の指摘（Lint・Security・Rails の分類とテストコードの規約 Minitest を含み、新しい規則も有効）は0件。画面と MySQL の保存値の不一致、および試験による開発データの変化は0件。 | 試験用 Docker で Rails 試験と RuboCop を実行します（言語の検査の全部は、`bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> ci` でまとめて確かめられます（段は `AGENTS.md` の表）。事前に `build` と `prepare` が要ります）。独立した受け入れ確認で、画面と SQL、コンテナ再作成後の保存値、試験前後の開発データを照合します。 | - |
| Brakeman の警告が 0 件 | Brakeman（セキュリティの静的検査）の警告の件数（0 を保つ） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> security`（`ci` の入口にも含まれる） | - |
| 既知の脆弱性が 0 件 | `bin/bundler-audit check` が報告する依存 gem の既知の脆弱性の件数と、`config/bundler-audit.yml` の `ignore` に書いた勧告の件数の合計（0 を保つ）。判定に使うデータベースは `Dockerfile` の `ADVISORY_DB_COMMIT` で固定したコミットで、固定コミットの見直しは本文の見直しの目安に合わせる。無視の決まりは ADR 0003 の判断 6 | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> audit`（`ci` の入口にも含まれる）の件数と、`config/bundler-audit.yml` の `ignore` の項目の数 | - |
| Active Record Doctor の指摘が 0 件 | `active_record_doctor` の指摘の件数（0 を保つ）。無視してよいのは `docs/adr/0001-check-entry-points.md` の判断 7 の条件に合うものだけで、無視の数は、`.active_record_doctor.rb` に書いた名前（属性名とモデル名）の単位で数える（検出器を丸ごと止めたときは、その検出器を 1 件と数える） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> dbcheck`（`ci` の入口にも含まれる）の件数と、`.active_record_doctor.rb` の無視の名前の数 | - |
| スキーマとマイグレーションの不一致が 0 件 | マイグレーションの全件から作った DB のスキーマと `db/schema.rb` の食い違い、および戻せないマイグレーション（`db:migrate:redo` の失敗）の件数（0 を保つ）。`schemacheck` が終了コード 0 で通ることで測る。戻せるかを確かめるのは最後のマイグレーションだけ | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> schemacheck`（`ci` の入口にも含まれる）の終了コード | - |
| Dockerfile の検査の指摘が 0 件 | `docker build --check` の指摘の件数（0 を保つ） | `bash bin/app-docker test <試験プロジェクト名> <状態ディレクトリの絶対パス> dockercheck` | - |

検査の識別子は、定期の走査（`scripts/harness/drift-scan.sh`）が読む検査の一式の段の名前（バッククォートで囲み、
コンマで区切る）。段が無い目標は `-` と書く。

## 現在の評価

領域ごとの評価。段階は次の 4 つ。

- A: 目標を満たし、検査で守っている。
- B: 目標を満たしているが、守りの一部が人の確かめに頼る。
- C: 目標の一部を満たしていない。直す計画がある。
- D: 目標を満たしていない。直す計画が無い。

見直しの目安: 90 日

定期の走査は、評価した日から見直しの目安の日数を超えた行と、評価が A か B なのに検査の識別子の段が失敗した行を要対応にする。
表は列の名前で読むので、列の名前を変えない。

| 領域 | 評価 | 検査の識別子 | 根拠 | 評価した日 | 評価したコミット |
|---|---|---|---|---|---|
