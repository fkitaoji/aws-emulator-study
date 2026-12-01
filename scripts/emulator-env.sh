# ローカル（Mac）のツールから Docker 内のサービスに接続するための環境変数
#   使い方: プロジェクトルートで `source scripts/emulator-env.sh`
#   ※ アプリの動作には不要。ローカルの aws / psql から中身を確認したいとき用
_root="$(cd "$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")/.." && pwd)"
_emu="$_root/.emulator/9297"

# --- AWS CLI → AWS Emulator ---
# 本物の AWS 認証情報が誤って使われないようにクリア
unset AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
export AWS_ENDPOINT_URL=https://127.0.0.1:9297
export AWS_SHARED_CREDENTIALS_FILE="$_emu/emulator_credentials"
export AWS_CONFIG_FILE="$_emu/config"
# config 内の ca_bundle はエミュレーターコンテナ内のパスなので、ホスト側のパスで上書き
export AWS_CA_BUNDLE="$_emu/ca.pem"
export AWS_EC2_METADATA_DISABLED=true
export AWS_REGION=us-east-1
export AWS_DEFAULT_REGION=us-east-1

# --- psql → PostgreSQL ---
export PGHOST=127.0.0.1 PGPORT=5432 PGUSER=app PGPASSWORD=password PGDATABASE=webapp_development

unset _root _emu
echo "emulator env loaded (aws → $AWS_ENDPOINT_URL, psql → $PGHOST:$PGPORT/$PGDATABASE)"
