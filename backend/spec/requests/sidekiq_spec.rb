# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Sidekiq Web', :aggregate_failures, type: :request do
  let(:user) { create(:user) }
  let(:asset_path) { '/sidekiq/stylesheets/style.css' }

  def sign_in
    post '/api/v1/auth/sign_in', params: { email: user.email, password: 'password' }, as: :json
  end

  describe '/sidekiq' do
    context '未ログインのとき' do
      ['/sidekiq', '/sidekiq/queues', '/sidekiq/stylesheets/style.css'].each do |path|
        it "GET #{path} に 401 を返す" do
          get path

          expect(response).to have_http_status(:unauthorized)
        end
      end

      it 'POST に 401 を返す' do
        post '/sidekiq/queues/convert_video'

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'ログイン済みのとき' do
      before { sign_in }

      it 'asset を返す' do
        get asset_path

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq('text/css')
      end

      it '/sidekiq を Sidekiq::Web に渡す' do
        # /sidekiq の画面は Redis を読むため、応答を差し替える
        allow(Sidekiq::Web).to receive(:call).and_return([200, { 'content-type' => 'text/plain' }, ['sidekiq']])

        get '/sidekiq'

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq('sidekiq')
        expect(Sidekiq::Web).to have_received(:call).once
      end
    end

    context 'sign_out した後のとき' do
      before do
        sign_in
        delete '/api/v1/auth/sign_out', headers: response.headers.slice('access-token', 'client', 'uid')
      end

      it '401 を返す' do
        get asset_path

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
