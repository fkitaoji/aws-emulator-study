Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "home#index"

  # ② SQS + Shoryuken
  resource :counter, only: :show do
    get :status
    post :increment
  end
end
