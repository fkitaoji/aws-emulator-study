require "rails_helper"
require "net/http"

# 結合テスト（AWS Emulator を使う）: スタブでは検証できない「AWS とのつなぎ目」を確かめる。
#   - presigned URL の署名（Content-Type を含む）が実際に受け付けられるか
#   - パススタイル / s3-proxy 経由のエンドポイント設定が正しいか
#   - head_object が実物のメタデータを返し、それが DB に記録されるか
#
# 実行: scripts/test.sh --tag aws（テスト専用のエミュレーターで動く）
RSpec.describe "S3 直接アップロードの流れ", :aws, type: :request do
  let(:created_keys) { [] }

  before { AwsClients.s3.create_bucket(bucket: AwsClients::S3_BUCKET) } # 冪等
  after  { created_keys.each { AwsClients.s3.delete_object(bucket: AwsClients::S3_BUCKET, key: it) } }

  def presign(filename:, content_type:, byte_size:)
    post presign_uploads_path, params: { filename:, content_type:, byte_size: }, as: :json
    expect(response).to have_http_status(:ok)
    response.parsed_body.tap { created_keys << it["key"] }
  end

  # ブラウザの代わりに PUT する（s3-proxy の http://localhost:9298 経由。web コンテナはネットワークを共有している）
  def http_put(url, body, headers)
    uri = URI(url)
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
      http.request(Net::HTTP::Put.new(uri, headers).tap { it.body = body })
    end
  end

  it "presigned PUT URL でアップロードしたファイルが、完了通知で DB に記録される" do
    body = "\x89PNG\r\n\x1A\n dummy image".b
    signed = presign(filename: "テスト.png", content_type: "image/png", byte_size: body.bytesize)

    put = http_put(signed["url"], body, "Content-Type" => "image/png", "Origin" => "http://localhost:3000")
    expect(put.code).to eq("200"), put.body

    expect {
      post uploads_path, params: { key: signed["key"], filename: "テスト.png" }, as: :json
    }.to change(Upload, :count).by(1)
    expect(response).to have_http_status(:created)

    upload = Upload.last
    expect(upload).to have_attributes(
      filename: "テスト.png",
      content_type: "image/png",     # ブラウザの申告ではなく S3 の実物から
      byte_size: body.bytesize
    )

    # presigned GET URL で同じ内容が取得できる
    got = Net::HTTP.get_response(URI(upload.presigned_get_url))
    expect(got.code).to eq "200"
    expect(got.body.b).to eq body
  end

  it "署名時と異なる Content-Type で PUT すると 403 で拒否される" do
    signed = presign(filename: "a.png", content_type: "image/png", byte_size: 3)

    put = http_put(signed["url"], "abc", "Content-Type" => "text/plain")
    expect(put.code).to eq "403"
    expect(put.body).to include "SignatureDoesNotMatch"
  end
end
