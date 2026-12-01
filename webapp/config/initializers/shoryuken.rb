# Shoryuken が SQS をポーリングするときの設定（worker プロセスでのみ実行される）
Shoryuken.configure_server do |config|
  # 空のキューに対して最大 20 秒待つ long polling（API 呼び出し回数を減らす）
  config.sqs_client_receive_message_opts = { wait_time_seconds: 20 }

  # 開発環境は遅延読み込み（クラスを初めて参照したときに読み込む）なので、
  # このままだと Worker クラスが読み込まれず Shoryuken に登録されない（"No worker found for counter"）。
  # worker プロセスでは起動時に app/ 以下をすべて読み込む。
  Rails.application.config.after_initialize { Rails.application.eager_load! }
end
