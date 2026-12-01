# AWS Emulator 学習用サンプル（Rails）

2026年11月に公開された AWS 公式の [AWS Emulator](https://github.com/aws/aws-emulator) を使い、
**AWS アカウントなし・ローカルの Docker だけで** S3 / SQS / Lambda を使う Rails アプリを動かす学習用プロジェクトです。

| # | 機能 | 使う AWS サービス | 状況 |
|---|---|---|---|
| ① | ブラウザから S3 へ直接アップロード（presigned PUT URL）、presigned GET URL で表示 | S3 | 準備中 |
| ② | ボタンで SQS にメッセージ投入 → Shoryuken が受信して DB のカウンターを +1（悲観ロック） | SQS | ✅ |
| ③ | Rails から Lambda 関数（Node.js の hello world）を呼び出す | Lambda | 準備中（関数のデプロイまで ✅） |

詳しい仕様・エミュレーターの検証結果は [docs/spec.md](docs/spec.md) を参照してください。

## 前提

- **Docker（Docker Desktop など）だけ**あれば動きます。Ruby / Rails / AWS CLI / PostgreSQL のローカルインストールは不要です。
- ローカルの `aws` や `psql` から中身を確認することもできます（任意。[後述](#aws-cli-で確認する)）。

## 構成

```
                         ┌──────────────── network namespace 共有（すべて 127.0.0.1 で通信） ────────────────┐
ブラウザ ── :3000 ─────▶ │ web (Rails / puma)                                                                │
         ── :9298 ─────▶ │ s3-proxy (nginx) ── Origin 等を除去 ──▶ aws-emulator (:9297, HTTPS)               │
ローカル aws ─ :9297 ──▶ │                                          ▲                                       │
                         │ worker (Shoryuken) ── long polling ──────┘                                       │
                         └──────────────────────────────────────────────────────────────────────────────────┘
                           web / worker ── db:5432 ──▶ db (PostgreSQL 17)  ◀── :5432 ── ローカル psql
```

| サービス | 役割 | ホストからのアクセス |
|---|---|---|
| `aws-emulator` | AWS Emulator 本体（S3 / SQS / Lambda など） | `https://127.0.0.1:9297` |
| `s3-proxy` | ブラウザ → S3 の presigned リクエストを中継（[既知の問題](#既知の問題と回避策)の回避） | `http://localhost:9298` |
| `web` | Rails アプリ | http://localhost:3000 |
| `worker` | Shoryuken（SQS の `counter` キューを処理） | - |
| `db` | PostgreSQL 17 | `127.0.0.1:5432` |
| `awscli` | 確認用 AWS CLI（`tools` プロファイル。普段は起動しない） | - |

`web` / `worker` / `s3-proxy` / `awscli` は `network_mode: service:aws-emulator` でエミュレーターとネットワークを共有しています。
エミュレーターは `127.0.0.1` での接続を前提としている（TLS 証明書・S3 のパススタイル判定）ため、この形にしています。

```
.
├── compose.yml
├── docker/
│   ├── aws-emulator/Dockerfile   # 公式手順ベース（arm64 / x86_64 の RPM を自動選択）
│   ├── rails/Dockerfile          # web / worker 共通の開発用イメージ
│   └── s3-proxy/nginx.conf
├── lambda/hello/index.mjs        # Lambda 関数（Node.js 22）
├── scripts/
│   ├── emulator-env.sh           # ローカルの aws / psql 用の環境変数
│   ├── smoke.sh                  # エミュレーター単体の動作確認
│   └── presign_put.rb
├── docs/spec.md                  # 仕様・検証結果
└── webapp/                       # Rails 8.1 アプリ
```

## 起動

```sh
docker compose up -d --build
```

初回は Ruby gem のインストールに数分かかります。`web` は起動時に次を自動で実行します。

1. `bin/rails db:prepare` … DB 作成・マイグレーション
2. `bin/rails aws:setup` … エミュレーター上に S3 バケット `uploads`・SQS キュー `counter`・Lambda 関数 `hello` を作成

`worker` は `web` が healthy になってから起動します（Shoryuken は起動時にキューが存在しないと失敗するため）。

```sh
docker compose ps          # すべて Up / web が healthy になれば OK
docker compose logs -f web worker
```

ブラウザで http://localhost:3000 を開きます。

停止・削除:

```sh
docker compose down        # 停止（DB のデータはボリュームに残る）
docker compose down -v     # DB・gem のボリュームも削除
```

> **エミュレーターは状態をメモリにしか持ちません。** `aws-emulator` コンテナが再起動するとバケット・キュー・関数は消え、認証情報と CA 証明書も再生成されます。
> その場合は `docker compose restart web` するか、`docker compose exec web bin/rails aws:setup` を実行してください（何度実行しても大丈夫です）。

## AWS CLI で確認する

アプリを動かしながら、AWS CLI でリソースの状態を確認・操作できます。実際の開発で「コードが作ったリソースを CLI で確かめる」「CLI からメッセージを流して Worker の動きを見る」のと同じ感覚で使えます。

### 方法 A: Docker の AWS CLI を使う（インストール不要）

```sh
docker compose run --rm awscli sts get-caller-identity

# 毎回打つのが長いのでエイリアスを作ると便利
alias awse='docker compose run --rm awscli'
awse s3 ls
```

### 方法 B: ローカルにインストールした AWS CLI を使う

インストール（どちらか）:

```sh
brew install awscli
# または公式インストーラー
curl "https://awscli.amazonaws.com/AWSCLIV2.pkg" -o AWSCLIV2.pkg && sudo installer -pkg AWSCLIV2.pkg -target /
```

プロジェクトルートで環境変数を読み込みます。

```sh
source scripts/emulator-env.sh
```

`scripts/emulator-env.sh` は次を設定します。

- `AWS_ENDPOINT_URL=https://127.0.0.1:9297`、認証情報・config はエミュレーターが `.emulator/9297/` に生成したもの
- `AWS_CA_BUNDLE` … 生成される `config` 内の CA パスはコンテナ内のパスなので、ホスト側のパスで上書き
- `AWS_PROFILE` / `AWS_ACCESS_KEY_ID` などを **unset**（本物の AWS の認証情報が使われないように）

> このシェルでは `aws` がエミュレーターを向きます。本物の AWS を操作するときは別のターミナルを使ってください。

以下のコマンド例は方法 B の `aws` で書いています。方法 A の場合は `aws` を `awse` に読み替えてください。

### 接続確認

```sh
aws sts get-caller-identity
```

`"Account": "000000000000"` と `"Arn": "arn:aws:iam::000000000000:user/emulator"` が返ればエミュレーターに接続できています。

### S3

```sh
aws s3 ls                          # バケット一覧（uploads があるはず）
aws s3 ls s3://uploads/            # オブジェクト一覧
aws s3api get-bucket-location --bucket uploads

# ファイルを置いて presigned URL を発行してみる
echo hello > /tmp/hello.txt
aws s3 cp /tmp/hello.txt s3://uploads/hello.txt
aws s3 presign s3://uploads/hello.txt --expires-in 300
```

> エミュレーターは**パススタイル**（`https://127.0.0.1:9297/<bucket>/<key>`）のみ受け付けます。

### SQS（② カウントアップの裏側を見る）

```sh
aws sqs list-queues
Q=https://127.0.0.1:9297/000000000000/counter

# キューの状態。NotVisible は Worker が受信して処理中（まだ削除していない）の件数
aws sqs get-queue-attributes --queue-url $Q \
  --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible VisibilityTimeout

# 画面のボタンを使わず、CLI からメッセージを投入する → worker が処理してカウンターが +1 される
aws sqs send-message --queue-url $Q --message-body '{"counter_id":1}'
docker compose logs --tail 5 worker
```

画面（http://localhost:3000/counter）を開いたまま `send-message` すると、数秒後に値が増えるのが見えます。

> `aws sqs receive-message` も使えますが、Worker と取り合いになります。受信したメッセージは可視性タイムアウト（30秒）の間 Worker から見えなくなり、削除しなければ 30 秒後に再配信されます（その挙動を観察するのも勉強になります）。

### Lambda

```sh
aws lambda list-functions --query 'Functions[].[FunctionName,Runtime,Handler]' --output table
# State は ListFunctions には含まれない（実 AWS と同じ）ので get-function で見る
aws lambda get-function --function-name hello --query 'Configuration.[FunctionName,Runtime,State,Handler]' --output text

# 呼び出し
aws lambda invoke --function-name hello \
  --cli-binary-format raw-in-base64-out --payload '{"name":"CLI"}' /dev/stdout
# => {"message":"Hello, CLI!","node":"v22.0.0",...}{"StatusCode": 200, ...}
```

関数のコードは `lambda/hello/index.mjs` です。変更したら `docker compose exec web bin/rails aws:setup` で再デプロイされます。

### PostgreSQL

```sh
# ローカルの psql（brew install libpq && brew link --force libpq）
source scripts/emulator-env.sh     # PGHOST / PGUSER / PGDATABASE なども設定される
psql -c 'select * from counters'

# インストールせずに
docker compose exec db psql -U app -d webapp_development -c 'select * from counters'
```

| 項目 | 値 |
|---|---|
| Host / Port | `127.0.0.1` / `5432` |
| User / Password | `app` / `password` |
| Database | **`webapp_development`**（`app` という DB もあるが空） |

## 既知の問題と回避策

### ブラウザからの presigned リクエストが 403 になる（aws/aws-emulator#51）

エミュレーター（v1.0.918 で確認）は、`Origin` / `Sec-Fetch-Site` ヘッダー付きの presigned リクエストを、バケットの CORS 設定に関係なく `403 InvalidAccessKeyId` で拒否します。
ブラウザの `fetch` による PUT は必ず `Origin` を付けるため、直接アップロードが失敗します。

- Issue: [aws/aws-emulator#51](https://github.com/aws/aws-emulator/issues/51)（AWS 認知済み・未修正）、関連 [#26](https://github.com/aws/aws-emulator/issues/26)
- 回避策: `s3-proxy`（nginx）がそれらのヘッダーを除去して転送し、CORS には nginx が応答します。Rails はブラウザ向けの presigned URL を `http://localhost:9298`（`S3_PRESIGN_ENDPOINT`）で署名します。
  副次効果として、ブラウザで自己署名証明書の警告が出ません。

### 他のコンテナから SDK を使うときの CA パス

エミュレーターが生成する `config` の `ca_bundle` は、エミュレーターコンテナ内のパス（`/home/emulator/.aws/emulator/9297/ca.pem`）です。
そのため、どのコンテナにも `.emulator` を**同じパス**にマウントしています。ホストから使う場合は `AWS_CA_BUNDLE` で上書きします。

### その他の注意

- IAM / リソースポリシーは評価されません（Lambda の role はダミーで OK）。
- Lambda の関数は作成直後 `Pending` で、その間は更新できません（実 AWS と同じ）。`aws:setup` では waiter で `Active` を待っています。
- 開発環境の Rails はクラスを遅延読み込みするため、Shoryuken の Worker が登録されません。`config/initializers/shoryuken.rb` で worker プロセスのみ eager load しています。

## エミュレーター単体の動作確認

```sh
docker compose run --rm --entrypoint sh awscli /scripts/smoke.sh
```

## 技術スタック

Ruby 3.4 / Rails 8.1（importmap + Hotwire）/ PostgreSQL 17 / Shoryuken 7 / aws-sdk-s3・sqs・lambda / nginx / AWS Emulator（LTS latest）
