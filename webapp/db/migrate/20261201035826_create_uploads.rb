class CreateUploads < ActiveRecord::Migration[8.1]
  def change
    create_table :uploads do |t|
      t.string :key, null: false             # S3 のオブジェクトキー
      t.string :filename, null: false        # 元のファイル名（表示用）
      t.string :content_type, null: false
      t.bigint :byte_size, null: false
      t.timestamps
    end
    add_index :uploads, :key, unique: true
  end
end
