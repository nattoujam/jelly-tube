# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Auth API', :aggregate_failures, type: :request do
  def auth_headers
    response.headers.slice('access-token', 'client', 'uid')
  end

  def sign_in(email:, password:)
    post '/api/v1/auth/sign_in', params: { email: email, password: password }, as: :json
  end

  def post_videos_query(headers)
    post '/graphql', params: { query: '{ videos { id } }' }, headers: headers, as: :json
  end

  describe 'POST /api/v1/auth' do
    context '新しい email のとき' do
      before do
        post '/api/v1/auth', params: { email: 'new@example.com', password: 'password' }, as: :json
      end

      it '利用者を作る' do
        expect(response).to have_http_status(:ok)
        expect(User.where(email: 'new@example.com').count).to eq(1)
      end

      it '返したヘッダーで /graphql を呼べる' do
        post_videos_query(auth_headers)

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.dig('data', 'videos')).to eq([])
      end
    end
  end

  describe 'POST /api/v1/auth/sign_in' do
    let(:user) { create(:user) }

    context 'password が正しいとき' do
      before { sign_in(email: user.email, password: 'password') }

      it '認証のヘッダーを返す' do
        expect(response).to have_http_status(:ok)
        expect(auth_headers.keys).to contain_exactly('access-token', 'client', 'uid')
      end
    end

    context 'URL が http のとき' do
      before { sign_in(email: user.email, password: 'password') }

      it 'secure を付けずに、HttpOnly で SameSite=Strict の cookie を返す' do
        cookie = Array(response.headers['set-cookie']).grep(/\Ajelly-tube-auth=/)

        expect(cookie.size).to eq(1)
        expect(cookie[0]).to match(/; httponly/i)
        expect(cookie[0]).to match(/; samesite=strict/i)
        expect(cookie[0]).not_to match(/; secure/i)
      end
    end

    context 'frontend の Origin から送ったとき' do
      before do
        post '/api/v1/auth/sign_in', params: { email: user.email, password: 'password' },
                                     headers: { 'Origin' => 'http://localhost:4000' }, as: :json
      end

      it 'cookie を使うことを許可する' do
        expect(response.headers['access-control-allow-credentials']).to eq('true')
      end
    end

    context 'password が違うとき' do
      before { sign_in(email: user.email, password: 'wrong-password') }

      it '401 を返す' do
        expect(response).to have_http_status(:unauthorized)
        expect(auth_headers).to be_empty
      end
    end
  end

  describe 'GET /api/v1/auth/validate_token' do
    let(:user) { create(:user) }

    context '認証のヘッダーがあるとき' do
      before { get '/api/v1/auth/validate_token', headers: user.create_new_auth_token }

      it '利用者を返す' do
        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.dig('data', 'email')).to eq(user.email)
      end
    end
  end

  describe 'DELETE /api/v1/auth/sign_out' do
    let(:headers) { create(:user).create_new_auth_token }

    context '認証のヘッダーがあるとき' do
      before { delete '/api/v1/auth/sign_out', headers: headers }

      it 'そのヘッダーを使えなくする' do
        expect(response).to have_http_status(:ok)

        post_videos_query(headers)

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
