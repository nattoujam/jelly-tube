require 'sidekiq/web'

Sidekiq::Web.use ActionDispatch::Cookies
Sidekiq::Web.use ActionDispatch::Session::CookieStore, key: '_interslice_session'

Rails.application.routes.draw do
  namespace :api do
    namespace :v1 do
      mount_devise_token_auth_for 'User', at: 'auth'
    end
  end

  post '/graphql', to: 'graphql#execute'

  get '/videos/*path', to: 'videos#show', format: false, as: :video_file

  constraints SignedInConstraint do
    mount Sidekiq::Web => '/sidekiq'
  end
end
