require 'sidekiq/web'

Sidekiq::Web.use ActionDispatch::Cookies
Sidekiq::Web.use ActionDispatch::Session::CookieStore, key: '_interslice_session'

Rails.application.routes.draw do
  namespace :api do
    namespace :v1 do
      mount_devise_token_auth_for 'User', at: 'auth'
    end
  end

  post "/graphql", to: "graphql#execute"

  # Sidekiq::Web.use で足す middleware は asset の配信より後ろに入るため、外側から包む
  mount RequireSignIn.new(Sidekiq::Web) => '/sidekiq', as: :sidekiq_web

  # spec が Rails.public_path を差し替えるため、root はリクエストごとに取る。
  # ログアウト後にブラウザや proxy の cache から出さないように、cache-control で毎回の確認を求める
  videos = lambda do |env|
    status, headers, body = Rack::Files.new(Video.root.to_s, { 'cache-control' => 'private, no-cache' }).call(env)
    # x-cascade: pass が付いたままだと router が次の route へ進み、416 が 404 になるため外す
    [status, headers.except('x-cascade'), body]
  end
  mount RequireSignIn.new(videos) => '/videos', as: :videos
end
