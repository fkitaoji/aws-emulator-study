# AWS Emulator 学習用 Rails アプリ 仕様

## 方針
- 環境はすべて Docker（ローカルに Ruby/Rails/AWS CLI はインストールしない）
- AWS は公式 AWS Emulator を使用（`127.0.0.1:9297`、自己署名証明書）
- 認証なし、シンプルな Web アプリ

## 技術スタック
| 項目 | 選定 |
|---|---|
| Ruby | 3.4 |
| Rails | 8.1.4.1（`--skip-solid`、importmap + Hotwire） |
| DB | PostgreSQL 17（コンテナ。RDS エミュレーションは使わない） |
| 非同期 | Shoryuken 7（ネイティブ Worker。Active Job アダプタは使わない） |
| AWS SDK | aws-sdk-s3 / aws-sdk-sqs / aws-sdk-lambda |

## 機能1: S3 アップロード / 表示
- ブラウザから S3 へ **presigned PUT URL** で直接アップロード（API サーバーを経由しない）
- 流れ: Rails で PUT URL 発行 → ブラウザが PUT → Rails に完了通知（DB 記録）→ GET presigned URL で表示
- バケットに CORS 設定が必要

## 機能2: SQS + Shoryuken カウントアップ
- 画面のボタン「+1」「+10（10通まとめて投入）」→ Rails が `send_message`（body: `{"counter_id": N}`）
- Shoryuken の `CounterWorker` が受信 → **悲観ロック（`with_lock`）** で `counters.value` を +1
- 処理の遅れを見せるため Worker 内に `sleep 1`
- 画面は Turbo Frame + Stimulus で 2 秒ごとに自動更新
- テーブル: `counters(id, name, value integer default 0, timestamps)`

## 機能3: Lambda 呼び出し
- Node.js の hello world 関数を Rails から `invoke` して結果を表示

## エミュレーター検証結果（2026-12-01, LTS latest）
| 項目 | 結果 |
|---|---|
| 起動 / health / STS | OK（account 000000000000） |
| S3 バケット作成・PUT・LIST | OK（パススタイル） |
| S3 presigned GET / PUT（Origin なし） | OK |
| S3 PutBucketCors / preflight (OPTIONS) | OK（正しい CORS ヘッダーを返す） |
| **S3 presigned GET / PUT（Origin あり）** | **NG: 403 InvalidAccessKeyId**。CORS 設定の有無・`--auth off` でも同じ |
| SQS create / send / receive | OK（Queue URL: `https://127.0.0.1:9297/000000000000/<name>`） |
| SQS long polling | OK（空キューで WaitTimeSeconds だけ待って返る） |
| Lambda nodejs22.x create / invoke | OK（エミュレーターコンテナに node の追加インストール不要） |
| S3 presigned（Origin あり）via nginx s3-proxy | OK（`docker/s3-proxy/nginx.conf`。preflight 204 / PUT 200 / GET 200、改ざん・Content-Type 不一致は 403） |
| コンテナ間接続 | `network_mode: service:aws-emulator` で 127.0.0.1 共有して OK |

### 既知の問題: Origin ヘッダー付き presigned リクエストが拒否される
- ブラウザの `fetch` による PUT は必ず Origin を付けるため、ブラウザ直接アップロードがそのままでは失敗する
- `<img>`（crossorigin 属性なし）は Origin を送らないので表示は OK の見込み
- 再現: `scripts/presign_put.rb` で URL 発行 → `curl -X PUT -H "Origin: http://localhost:3000" ...`
- 既存 Issue: [aws/aws-emulator#51](https://github.com/aws/aws-emulator/issues/51)（AWS 認知済み・未修正）、関連 [#26](https://github.com/aws/aws-emulator/issues/26)。v1.0.918 でも再現
- 回避策: nginx `s3-proxy`（`http://localhost:9298`）で Origin / Sec-Fetch-* を除去して転送、CORS は nginx が応答。presigned URL は endpoint=`http://localhost:9298` で署名

### その他の注意点
- エミュレーター生成の `config` の `ca_bundle` はエミュレーターコンテナ内パス。他コンテナでも `.emulator` を **`/home/emulator/.aws/emulator` に同じパスでマウント**する
- 認証情報・CA はエミュレーター起動ごとに再生成、状態はメモリのみ（再起動でバケット等は消える → 起動時セットアップが必要）
