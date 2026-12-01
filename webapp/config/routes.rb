Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "home#index"

  # ① S3 アップロード
  resources :uploads, only: %i[index create destroy] do
    post :presign, on: :collection
  end

  # ② SQS + Shoryuken
  resource :counter, only: :show do
    get :status
    post :increment
  end

  # ③ Lambda
  resource :lambda_invocation, only: %i[show create], path: "lambda"
end
