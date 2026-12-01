# SQS の counter キューを Shoryuken がポーリングし、受信したメッセージごとに perform を呼ぶ。
#   body: {"counter_id": 1}
#   auto_delete: true → perform が例外なく終われば DeleteMessage される。
#                       例外時は削除されず、可視性タイムアウト (30秒) 後に再配信される。
class CounterWorker
  include Shoryuken::Worker
  shoryuken_options queue: AwsClients::COUNTER_QUEUE, auto_delete: true, body_parser: :json

  def perform(sqs_msg, body)
    counter = Counter.find(body.fetch("counter_id"))
    counter.increment_with_lock!(delay: 1)
    Rails.logger.info "[CounterWorker] message_id=#{sqs_msg.message_id} counter=#{counter.id} value=#{counter.value}"
  end
end
