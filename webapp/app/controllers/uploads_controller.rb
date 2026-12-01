# ブラウザから S3 へ直接アップロードする（ファイル本体は Rails を経由しない）
#
#   1. POST /uploads/presign  … Rails が presigned PUT URL を発行
#   2. PUT  <presigned URL>    … ブラウザが S3（s3-proxy 経由）へ直接アップロード
#   3. POST /uploads           … ブラウザが完了を通知 → Rails が S3 上の実物を確認して DB に記録
class UploadsController < ApplicationController
  def index
    @uploads = Upload.order(created_at: :desc)
  end

  def presign
    filename = params.require(:filename)
    content_type = params.require(:content_type)
    byte_size = params.require(:byte_size).to_i

    # presigned PUT ではサイズ上限を強制できないので、ここでは自己申告をチェックするだけ（実物は create で確認）
    if byte_size > Upload::MAX_BYTE_SIZE
      return render json: { error: "ファイルサイズは #{Upload::MAX_BYTE_SIZE / 1.megabyte}MB までです" }, status: :unprocessable_content
    end

    key = Upload.generate_key(filename)
    # content_type を署名に含める → ブラウザは同じ Content-Type ヘッダーで PUT しないと 403 になる
    url = AwsClients.s3_presigner.presigned_url(
      :put_object, bucket: AwsClients::S3_BUCKET, key: key,
      content_type: content_type, expires_in: Upload::PRESIGN_EXPIRES_IN
    )

    render json: { key: key, url: url, headers: { "Content-Type" => content_type } }
  end

  def create
    key = params.require(:key)
    filename = params.require(:filename)
    return head :bad_request unless key.match?(Upload::KEY_FORMAT)

    # ブラウザの申告を信用せず、S3 に実際に置かれたオブジェクトのメタデータを使う
    head = AwsClients.s3.head_object(bucket: AwsClients::S3_BUCKET, key: key)
    if head.content_length > Upload::MAX_BYTE_SIZE
      AwsClients.s3.delete_object(bucket: AwsClients::S3_BUCKET, key: key)
      return render json: { error: "ファイルサイズが上限を超えています" }, status: :unprocessable_content
    end

    Upload.create!(key: key, filename: File.basename(filename), content_type: head.content_type, byte_size: head.content_length)
    render json: { location: uploads_path }, status: :created
  rescue Aws::S3::Errors::NotFound
    render json: { error: "S3 にオブジェクトがありません" }, status: :unprocessable_content
  end

  def destroy
    upload = Upload.find(params[:id])
    upload.destroy_with_object!
    redirect_to uploads_path, notice: "#{upload.filename} を削除しました", status: :see_other
  end
end
