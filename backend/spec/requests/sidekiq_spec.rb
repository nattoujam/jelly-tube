# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Sidekiq Web', :aggregate_failures, type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create(:user) }
  let(:asset_path) { '/sidekiq/stylesheets/style.css' }

  def sign_in
    post '/api/v1/auth/sign_in', params: { email: user.email, password: 'password' }, as: :json
  end

  # cookie jar を空にして、指定した値の cookie だけを送る
  def get_with_cookie(value)
    cookies.delete('jelly-tube-auth')
    get asset_path, headers: { 'Cookie' => "jelly-tube-auth=#{Rack::Utils.escape(value)}" }
  end

  describe '/sidekiq' do
    context '未ログインのとき' do
      ['/sidekiq', '/sidekiq/queues', '/sidekiq/stylesheets/style.css'].each do |path|
        it "GET #{path} に 404 を返す" do
          get path

          expect(response).to have_http_status(:not_found)
        end
      end

      it 'POST に 404 を返す' do
        post '/sidekiq/queues/convert_video'

        expect(response).to have_http_status(:not_found)
      end
    end

    context 'ログイン済みのとき' do
      before { sign_in }

      it 'asset を返す' do
        get asset_path

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq('text/css')
      end

      it 'GET を Sidekiq::Web に渡す' do
        # /sidekiq の画面は Redis を読むため、応答を差し替える
        allow(Sidekiq::Web).to receive(:call).and_return([200, { 'content-type' => 'text/plain' }, ['sidekiq']])

        get '/sidekiq'

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq('sidekiq')
        expect(Sidekiq::Web).to have_received(:call).once
      end

      it 'POST を Sidekiq::Web に渡す' do
        allow(Sidekiq::Web).to receive(:call).and_return([200, { 'content-type' => 'text/plain' }, ['sidekiq']])

        post '/sidekiq/queues/convert_video'

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq('sidekiq')
        expect(Sidekiq::Web).to have_received(:call).once
      end
    end

    context 'sign_out した後のとき' do
      let!(:old_cookie) do
        sign_in
        cookies['jelly-tube-auth']
      end

      before do
        delete '/api/v1/auth/sign_out', headers: response.headers.slice('access-token', 'client', 'uid')
      end

      it 'cookie を消して 404 を返す' do
        expect(cookies['jelly-tube-auth']).to be_blank

        get asset_path

        expect(response).to have_http_status(:not_found)
      end

      it '前の cookie の値を送り直しても 404 を返す' do
        get_with_cookie(Rack::Utils.unescape(old_cookie))

        expect(response).to have_http_status(:not_found)
      end
    end

    context 'cookie が有効な値のとき' do
      it 'asset を返す' do
        get_with_cookie(user.create_new_auth_token.to_json)

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq('text/css')
      end
    end

    context 'トークンの期限が切れた後のとき' do
      let!(:old_cookie) do
        sign_in
        cookies['jelly-tube-auth']
      end

      before { travel DeviseTokenAuth.token_lifespan + 1.second }

      it '404 を返す' do
        get_with_cookie(Rack::Utils.unescape(old_cookie))

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
