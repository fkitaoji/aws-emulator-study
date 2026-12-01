# AWS クライアントの生成をまとめる。
# 接続先（エンドポイント・認証情報・CA）は環境変数 AWS_ENDPOINT_URL / AWS_CONFIG_FILE 等から SDK が自動で読む。
# エミュレーターは再起動のたびに認証情報を再生成するため、クライアントは都度生成する（学習用の割り切り）。
module AwsClients
  S3_BUCKET       = ENV.fetch("S3_BUCKET", "uploads")
  COUNTER_QUEUE   = ENV.fetch("COUNTER_QUEUE", "counter")
  HELLO_FUNCTION  = ENV.fetch("HELLO_FUNCTION", "hello")

  module_function

  # エミュレーターはパススタイル (https://host/bucket/key) のみ受け付ける
  def s3 = Aws::S3::Client.new(force_path_style: true)

  # ブラウザに渡す presigned URL 用。s3-proxy (http://localhost:9298) のアドレスで署名する（aws/aws-emulator#51 回避）
  def s3_presigner
    client = Aws::S3::Client.new(force_path_style: true, endpoint: ENV.fetch("S3_PRESIGN_ENDPOINT", ENV["AWS_ENDPOINT_URL"]))
    Aws::S3::Presigner.new(client: client)
  end

  def sqs = Aws::SQS::Client.new
  def lambda = Aws::Lambda::Client.new

  def counter_queue_url = sqs.get_queue_url(queue_name: COUNTER_QUEUE).queue_url
end
