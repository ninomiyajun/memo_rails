# ADR（設計判断の記録）

設計判断を 1 件ずつ記録する。現在の設計の正本は `ARCHITECTURE.md` で、ここは判断の履歴である。

## 書式

ファイル名は `NNNN-<題>.md`（`NNNN` は 4 桁の連番）。中身は次の節を持つ。

- 背景: なぜ判断が要ったか
- 判断: 何に決めたか
- 検討した代わりの案: 採らなかった案と理由
- 結果: 判断で何が変わるか、残る制約

状態は、この目録の表の「状態」の列だけに持つ（提案、採用、廃止、置換）。ファイルの中には書かない。

## 目録

ADR を足したら、この表に行を足す（`bash scripts/harness/check-docs.sh` が漏れを検出する）。

| 番号 | 題 | 状態 |
|---|---|---|
| [0001](0001-check-entry-points.md) | 検査の入口の分け方 | 採用 |
| [0002](0002-destroy-boundary.md) | 使い捨てプロジェクトの片付け（destroy）の境界と順序 | 採用 |
| [0003](0003-lock-schema-advisory-db-route.md) | Gemfile.lock と db/schema.rb を取り出す経路、脆弱性データベースの渡し方（第 2 段で実装） | 採用 |
| [0004](0004-adopt-rails-docker.md) | Docker の操作に共通部品 rails-docker を採用する | 採用 |
