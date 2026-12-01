class Counter < ApplicationRecord
  def self.default = find_or_create_by!(name: "default")

  # 悲観ロックでカウントアップする。
  # with_lock は BEGIN; SELECT ... FOR UPDATE; で行をロックし、ブロック終了時に COMMIT してロックを解放する。
  # 他のスレッド / プロセスは同じ行のロック取得で待たされるので、読んで +1 して書く処理が直列化される。
  def increment_with_lock!(delay: 0)
    with_lock do
      sleep delay # 学習用: ロック中に時間がかかる処理を模擬
      self.value += 1
      save!
    end
  end
end
