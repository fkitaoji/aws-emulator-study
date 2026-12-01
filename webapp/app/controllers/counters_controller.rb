class CountersController < ApplicationController
  def show
    @counter = Counter.default
  end

  # 2 秒ごとに Turbo Frame から再読み込みされる部分
  def status
    @counter = Counter.default
    @queue = queue_attributes
    render partial: "status"
  end

  # SQS にメッセージを投入するだけで、すぐに画面へ戻る（カウントアップは Worker が非同期に行う）
  def increment
    counter = Counter.default
    times = params[:times].to_i.clamp(1, 10)
    sqs = AwsClients.sqs
    url = AwsClients.counter_queue_url
    body = { counter_id: counter.id }.to_json

    if times == 1
      sqs.send_message(queue_url: url, message_body: body)
    else
      # SendMessageBatch は 1 回の API 呼び出しで最大 10 件まで送れる
      entries = Array.new(times) { |i| { id: "msg#{i}", message_body: body } }
      sqs.send_message_batch(queue_url: url, entries: entries)
    end

    redirect_to counter_path, notice: "SQS に #{times} 件投入しました"
  end

  private

  # キューの状況。ApproximateNumberOfMessages: 待機中 / NotVisible: Worker が処理中（受信済み・未削除）
  def queue_attributes
    attrs = AwsClients.sqs.get_queue_attributes(
      queue_url: AwsClients.counter_queue_url,
      attribute_names: %w[ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible]
    ).attributes
    { waiting: attrs["ApproximateNumberOfMessages"].to_i, in_flight: attrs["ApproximateNumberOfMessagesNotVisible"].to_i }
  end
end
