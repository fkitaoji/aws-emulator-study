# presigned PUT/GET URL を発行して標準出力へ
#   PRESIGN_ENDPOINT: ブラウザが叩くエンドポイント（s3-proxy の http://localhost:9298）
require "aws-sdk-s3"
signer = Aws::S3::Client.new(force_path_style: true, endpoint: ENV.fetch("PRESIGN_ENDPOINT", ENV["AWS_ENDPOINT_URL"]))
p = Aws::S3::Presigner.new(client: signer)
puts p.presigned_url(:put_object, bucket: "smoke-bucket", key: ARGV[0], content_type: "text/plain", expires_in: 300)
puts p.presigned_url(:get_object, bucket: "smoke-bucket", key: ARGV[0], expires_in: 300)
