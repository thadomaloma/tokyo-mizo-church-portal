Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  get "manifest.json", to: "pwa#manifest", as: :pwa_manifest
  get "service-worker", to: "pwa#service_worker", as: :pwa_service_worker
  get "offline", to: "pwa#offline", as: :pwa_offline

  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  devise_for :users, skip: [ :registrations ],
                     controllers: { sessions: "users/sessions", passwords: "users/passwords" }

  authenticated :user do
    root "admin/dashboard#index", as: :authenticated_root
  end

  devise_scope :user do
    unauthenticated do
      root "devise/sessions#new"
    end
  end

  # The code step of two-step sign-in, between the password and Home.
  get "users/two_step", to: "users/two_steps#new", as: :new_user_two_step
  post "users/two_step", to: "users/two_steps#create", as: :user_two_step

  namespace :admin do
    root "dashboard#index"

    resource :settings, only: :show
    resource :password, only: %i[edit update]
    resource :two_step, only: %i[show new create destroy] do
      post :recovery_codes
    end
    resource :backup, only: :create
    resource :problems_acknowledgement, only: :create
    resources :accounts, only: :index
    resources :activities, only: :index
    resources :offerings, only: %i[new create]
    resources :monthly_bills, only: %i[new create]
    resources :budgets, param: :year, only: %i[index show edit update], constraints: { year: /\d{4}/ } do
      resource :approval, only: %i[create destroy], module: :budgets
    end

    resources :users, except: %i[index show] do
      resource :two_step_reset, only: :create, module: :users
    end
    resources :finance_categories, except: :show do
      resource :archive, only: %i[create destroy], module: :finance_categories
    end
    resources :finance_transactions, except: :show do
      resource :voucher, only: :show, module: :finance_transactions
      resources :receipts, only: %i[show create destroy], module: :finance_transactions
    end
    scope "finance_periods/:year/:month", constraints: { year: /\d{4}/, month: /\d{1,2}/ } do
      get "/", to: "finance_periods#show", as: :finance_period
      resource :closure, only: %i[create destroy], module: :finance_periods, as: :finance_period_closure
      resources :balance_checks, only: %i[create destroy], module: :finance_periods, param: :location,
                                 constraints: { location: /cash|bank/ }, as: :finance_period_balance_checks
    end
    resources :finance_units, only: %i[index new create edit update] do
      resources :finance_unit_memberships, only: %i[create destroy]
    end
    resource :finance_report, only: :show
    resources :annual_reports, param: :year, only: :show, constraints: { year: /\d{4}/ }
  end
end
