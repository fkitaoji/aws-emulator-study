# エミュレーターは状態をメモリにしか持たないため、起動のたびにリソースを作り直す。
# 何度実行しても同じ結果になる（冪等）ように書く。
namespace :aws do
  desc "S3 バケット / SQS キュー / Lambda 関数をエミュレーター上に作成する"
  task setup: :environment do
    setup_s3
    setup_sqs
    setup_lambda
  end

  def setup_s3
    s3 = AwsClients.s3
    # us-east-1 では自分が所有する既存バケットへの CreateBucket は成功扱いになる（実 AWS と同じ）
    s3.create_bucket(bucket: AwsClients::S3_BUCKET)
    puts "[s3] bucket ready: #{AwsClients::S3_BUCKET}"
  rescue Aws::S3::Errors::BucketAlreadyOwnedByYou, Aws::S3::Errors::BucketAlreadyExists
    puts "[s3] bucket exists: #{AwsClients::S3_BUCKET}"
  end

  def setup_sqs
    # CreateQueue は同名・同属性なら既存の URL を返すので冪等
    url = AwsClients.sqs.create_queue(
      queue_name: AwsClients::COUNTER_QUEUE,
      attributes: { "VisibilityTimeout" => "30" }
    ).queue_url
    puts "[sqs] queue ready: #{url}"
  end

  def setup_lambda
    src = Pathname("/lambda/hello")
    zip = Rails.root.join("tmp/hello.zip")
    FileUtils.rm_f(zip)
    system("zip", "-qj", zip.to_s, *Dir[src.join("*")], exception: true)

    lambda = AwsClients.lambda
    name = AwsClients::HELLO_FUNCTION
    begin
      lambda.get_function(function_name: name)
      # 作成直後・更新直後の関数は Pending / InProgress の間は変更できない（ResourceConflictException）。
      # 実 AWS と同様に waiter で Active / 更新完了を待つ
      lambda.wait_until(:function_active_v2, function_name: name)
      lambda.wait_until(:function_updated_v2, function_name: name)
      lambda.update_function_code(function_name: name, zip_file: zip.binread)
      lambda.wait_until(:function_updated_v2, function_name: name)
      puts "[lambda] function updated: #{name}"
    rescue Aws::Lambda::Errors::ResourceNotFoundException
      lambda.create_function(
        function_name: name,
        runtime: "nodejs22.x",
        handler: "index.handler",
        role: "arn:aws:iam::000000000000:role/lambda-role", # IAM は評価されないのでダミーで良い
        code: { zip_file: zip.binread }
      )
      lambda.wait_until(:function_active_v2, function_name: name)
      puts "[lambda] function created: #{name}"
    end
  end
end
