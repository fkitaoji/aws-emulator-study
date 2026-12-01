#!/bin/sh
# テスト用エミュレーターを毎回まっさらな状態で起動して RSpec を流し、終わったら片付ける。
#   scripts/test.sh                      # すべて
#   scripts/test.sh --tag '~aws'         # AWS に接続しない spec のみ
#   scripts/test.sh spec/requests        # 引数は rspec にそのまま渡る
# CI（GitHub Actions）でもこのスクリプトをそのまま使う。終了コードは rspec のものを返す。
set -u
cd "$(dirname "$0")/.."

cleanup() { docker compose --profile test rm -sf aws-emulator-test s3-proxy-test >/dev/null 2>&1; }
trap cleanup EXIT

cleanup  # 前回の残りがあれば消してから始める（状態はメモリのみなので作り直せば空になる）

# エミュレーター（uid 1000）が認証情報・CA を書き込むディレクトリ。
# Linux では存在しないと Docker が root 所有で作ってしまい書き込めないため、先に作って書き込み可能にする
mkdir -p .emulator-test && chmod 777 .emulator-test

if [ $# -gt 0 ]; then
  docker compose --profile test run --rm test sh -c 'bundle check >/dev/null || bundle install; bin/rails db:prepare && bundle exec rspec "$@"' -- "$@"
else
  docker compose --profile test run --rm test
fi
status=$?
exit $status
