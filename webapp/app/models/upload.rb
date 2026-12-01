class Upload < ApplicationRecord
  MAX_BYTE_SIZE = 10.megabytes
  PRESIGN_EXPIRES_IN = 5.minutes.to_i

  validates :key, :filename, :content_type, :byte_size, presence: true

  KEY_FORMAT = %r{\Afiles/\h{8}-\h{4}-\h{4}-\h{4}-\h{12}/[\w.\-]+\z}

  # アップロード先のキーを発行する。キーはサーバーで決め、ブラウザには選ばせない。
  # キーには ASCII の安全な文字だけを使う（元のファイル名は filename カラムに保存して表示に使う）
  def self.generate_key(filename)
    ext = File.extname(filename.to_s).downcase.gsub(/[^a-z0-9.]/, "")
    "files/#{SecureRandom.uuid}/original#{ext}"
  end

  def image? = content_type.start_with?("image/")

  # S3 のオブジェクトを消してから DB のレコードを消す。
  # S3 の削除が失敗（例外）したらレコードは残るので、画面から再試行できる。
  # DeleteObject は対象が存在しなくても成功する（冪等）。
  def destroy_with_object!
    AwsClients.s3.delete_object(bucket: AwsClients::S3_BUCKET, key: key)
    destroy!
  end

  # 表示用の presigned GET URL（s3-proxy 経由。有効期限 5 分）
  def presigned_get_url
    AwsClients.s3_presigner.presigned_url(:get_object, bucket: AwsClients::S3_BUCKET, key: key, expires_in: PRESIGN_EXPIRES_IN)
  end
end
