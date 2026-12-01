# Lambda 関数 hello を同期呼び出し（RequestResponse）して結果を表示する
class LambdaInvocationsController < ApplicationController
  def show; end

  def create
    @name = params[:name].to_s
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    response = AwsClients.lambda.invoke(
      function_name: AwsClients::HELLO_FUNCTION,
      invocation_type: "RequestResponse",          # 同期呼び出し（結果を待つ）
      payload: { name: @name }.to_json,
      log_type: "Tail"                             # 実行ログの末尾 4KB を base64 で返してもらう
    )
    @result = {
      status_code: response.status_code,
      executed_version: response.executed_version,
      function_error: response.function_error,     # 関数内で例外が出ると "Unhandled" などが入る（status_code は 200 のまま）
      payload: JSON.pretty_generate(JSON.parse(response.payload.read)),
      # decode64 の結果はバイナリ（ASCII-8BIT）なので、日本語を含むログを表示するため UTF-8 として扱う
      log: response.log_result && Base64.decode64(response.log_result).force_encoding(Encoding::UTF_8),
      elapsed_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    }
    render :show
  end
end
