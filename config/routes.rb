Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "memos#index"
  resources :memos do
    get :delete_confirmation, on: :member
  end
end
