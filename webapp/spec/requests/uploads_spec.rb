require "rails_helper"

# request spec（AWS はスタブ）: AWS には接続せず、「自分のコードのロジック」だけを検証する。
# aws-sdk の stub_responses: true のクライアントはネットワークに出ず、指定した応答を返す。
# 呼び出された API は api_requests に記録されるので「何を呼んだか」も検証できる。
RSpec.describe "POST /uploads（アップロード完了通知）", type: :request do
  let(:s3) { Aws::S3::Client.new(stub_responses: true) }
  let(:key) { "files/#{SecureRandom.uuid}/original.png" }

  before do
    allow(AwsClients).to receive(:s3).and_return(s3)
  end

  context "S3 上のオブジェクトがサイズ上限を超えている場合" do
    before do
      s3.stub_responses(:head_object, content_length: Upload::MAX_BYTE_SIZE + 1, content_type: "image/png")
    end

    it "オブジェクトを削除して 422 を返し、DB に記録しない" do
      expect {
        post uploads_path, params: { key: key, filename: "big.png" }, as: :json
      }.not_to change(Upload, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to eq "ファイルサイズが上限を超えています"

      expect(s3.api_requests.map { it[:operation_name] }).to eq %i[head_object delete_object]
      expect(s3.api_requests.last[:params]).to include(bucket: AwsClients::S3_BUCKET, key: key)
    end
  end
end
