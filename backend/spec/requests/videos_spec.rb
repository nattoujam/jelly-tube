# frozen_string_literal: true

require 'rails_helper'
require 'tmpdir'

RSpec.describe 'Videos', :aggregate_failures, type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:tmpdir) { Pathname(Dir.mktmpdir) }
  let(:user) { create(:user) }

  before do
    allow(Rails).to receive(:public_path).and_return(tmpdir)
    place_file('foo/source.mp4', '0123456789')
    place_file('foo/thumbnail.jpg', 'thumbnail')
    place_file('foo/hls/index.m3u8', 'playlist')
    place_file('foo/hls/index0.ts', 'segment')
  end

  after { FileUtils.remove_entry(tmpdir) }

  def place_file(name, content)
    path = tmpdir.join('videos', name)
    FileUtils.mkdir_p(path.dirname)
    path.write(content)
  end

  def sign_in
    post '/api/v1/auth/sign_in', params: { email: user.email, password: 'password' }, as: :json
  end

  def auth_cookie
    cookies['jelly-tube-auth']
  end

  # cookie jar を空にして、指定した値の cookie だけを送る
  def get_with_cookie(value)
    cookies.delete('jelly-tube-auth')
    get '/videos/foo/source.mp4', headers: { 'Cookie' => "jelly-tube-auth=#{Rack::Utils.escape(value)}" }
  end

  describe 'GET /videos/*' do
    files = {
      'source.mp4' => ['0123456789', 'video/mp4'],
      'hls/index.m3u8' => ['playlist', 'application/x-mpegurl'],
      'hls/index0.ts' => ['segment', 'video/mp2t'],
      'thumbnail.jpg' => ['thumbnail', 'image/jpeg']
    }

    context '未ログインのとき' do
      files.each_key do |name|
        it "#{name} に 401 を返す" do
          get "/videos/foo/#{name}"

          expect(response).to have_http_status(:unauthorized)
          expect(response.body).not_to include(files[name].first)
          expect(response.parsed_body['errors']).to be_present
        end
      end
    end

    context 'sign_in した後のとき' do
      before { sign_in }

      files.each do |name, (body, content_type)|
        it "#{name} を返す" do
          get "/videos/foo/#{name}"

          expect(response).to have_http_status(:ok)
          expect(response.body).to eq(body)
          expect(response.media_type).to eq(content_type)
        end

        it "#{name} の再利用のたびに確認を求める" do
          get "/videos/foo/#{name}"

          directives = response.headers['cache-control'].split(', ')
          expect(directives).to include('private', 'max-age=0', 'must-revalidate')
          expect(directives).not_to include('public')
        end
      end
    end

    context 'HEAD で求めたとき' do
      before do
        sign_in
        head '/videos/foo/source.mp4'
      end

      it 'ファイルの大きさだけを返す' do
        expect(response).to have_http_status(:ok)
        expect(response.headers['content-length']).to eq('10')
        expect(response.body).to be_empty
      end
    end

    context 'If-Modified-Since が last-modified と同じとき' do
      before do
        sign_in
        get '/videos/foo/source.mp4'
        get '/videos/foo/source.mp4', headers: { 'If-Modified-Since' => response.headers['last-modified'] }
      end

      it '304 を返す' do
        expect(response).to have_http_status(:not_modified)
        expect(response.body).to be_empty
      end
    end

    context '新規登録した後のとき' do
      before do
        post '/api/v1/auth', params: { email: 'new@example.com', password: 'password' }, as: :json
      end

      it '動画を返す' do
        get '/videos/foo/source.mp4'

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq('0123456789')
      end
    end

    context 'ヘッダーで validate_token を呼んだ後のとき' do
      before { get '/api/v1/auth/validate_token', headers: user.create_new_auth_token }

      it '動画を返す' do
        get '/videos/foo/source.mp4'

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq('0123456789')
      end
    end

    context 'Range を指定したとき' do
      before do
        sign_in
        get '/videos/foo/source.mp4', headers: { 'Range' => 'bytes=2-5' }
      end

      it '指定した範囲を返す' do
        expect(response).to have_http_status(:partial_content)
        expect(response.headers['content-range']).to eq('bytes 2-5/10')
        expect(response.body).to eq('2345')
      end

      it '再利用のたびに確認を求める' do
        directives = response.headers['cache-control'].split(', ')
        expect(directives).to include('private', 'max-age=0', 'must-revalidate')
        expect(directives).not_to include('public')
      end
    end

    context 'Range がファイルの末尾より後のとき' do
      before do
        sign_in
        get '/videos/foo/source.mp4', headers: { 'Range' => 'bytes=100-' }
      end

      it '416 とファイルの大きさを返す' do
        expect(response).to have_http_status(:range_not_satisfiable)
        expect(response.headers['content-range']).to eq('bytes */10')
      end
    end

    context 'title が空白・日本語・"%" を含むとき' do
      let(:title) { 'a b 動画 100%' }

      before do
        place_file("#{title}/source.mp4", 'special')
        sign_in
      end

      it 'video_path のパスで開ける' do
        get Video.new(title: title).video_path

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq('special')
      end
    end

    context 'sign_out した後のとき' do
      let!(:old_cookie) do
        sign_in
        auth_cookie
      end

      before do
        delete '/api/v1/auth/sign_out', headers: response.headers.slice('access-token', 'client', 'uid')
      end

      it 'cookie を消して 401 を返す' do
        expect(auth_cookie).to be_blank

        get '/videos/foo/source.mp4'

        expect(response).to have_http_status(:unauthorized)
      end

      it '前の cookie の値を送り直しても 401 を返す' do
        get_with_cookie(Rack::Utils.unescape(old_cookie))

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'トークンの期限が切れた後のとき' do
      let!(:old_cookie) do
        sign_in
        auth_cookie
      end

      before { travel DeviseTokenAuth.token_lifespan + 1.second }

      it '401 を返す' do
        get_with_cookie(Rack::Utils.unescape(old_cookie))

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'cookie が有効な値のとき' do
      it '動画を返す' do
        get_with_cookie(user.create_new_auth_token.to_json)

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq('0123456789')
      end
    end

    context 'cookie の uid が不正な UTF-8 のとき' do
      let(:cookie) do
        value = user.create_new_auth_token.merge('uid' => 'INVALID').to_json
        Rack::Utils.escape(value).sub('INVALID', '%FF')
      end

      it '中身を返さず 500 になる' do
        get '/videos/foo/source.mp4', headers: { 'Cookie' => "jelly-tube-auth=#{cookie}" }

        expect(response).to have_http_status(:internal_server_error)
        expect(response.body).not_to include('0123456789')
      end
    end

    context '利用者を削除した後のとき' do
      let!(:old_cookie) do
        sign_in
        auth_cookie
      end

      before { user.destroy! }

      it '前の cookie の値では 401 を返す' do
        get_with_cookie(Rack::Utils.unescape(old_cookie))

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'cookie が壊れた JSON のとき' do
      it '中身を返さず 500 になる' do
        get_with_cookie('{broken')

        expect(response).to have_http_status(:internal_server_error)
        expect(response.body).not_to include('0123456789')
      end
    end

    context 'cookie が Hash でない JSON のとき' do
      it '中身を返さず 500 になる' do
        get_with_cookie('["uid"]')

        expect(response).to have_http_status(:internal_server_error)
        expect(response.body).not_to include('0123456789')
      end
    end

    context 'cookie の uid を別の利用者に差し替えたとき' do
      let(:forged) do
        user.create_new_auth_token.merge('uid' => create(:user).uid).to_json
      end

      it '401 を返す' do
        get_with_cookie(forged)

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'ログイン済みで videos の外のファイルを指すとき' do
      before do
        # 404 の応答には指したパスが含まれるため、ファイル名に無い文字列を中身にする
        tmpdir.join('secret.txt').write('outside-content')
        sign_in
      end

      ['..%2f', '%2e%2e/', '%2e%2e%2f'].each do |parent|
        ["/videos/#{parent}secret.txt", "/videos/foo/#{parent}#{parent}secret.txt"].each do |path|
          it "#{path} に 404 を返す" do
            get path

            expect(response).to have_http_status(:not_found)
            expect(response.body).not_to include('outside-content')
          end
        end
      end
    end

    context '未ログインで videos を別の書き方で指すとき' do
      {
        '/%76ideos/foo/source.mp4' => :not_found,
        '//videos/foo/source.mp4' => :unauthorized,
        '/videos/%2e%2e/videos/foo/source.mp4' => :unauthorized
      }.each do |path, status|
        it "#{path} で中身を返さない" do
          get path

          expect(response).to have_http_status(status)
          expect(response.body).not_to include('0123456789')
        end
      end
    end
  end

  describe 'middleware' do
    it '静的配信をしない' do
      expect(Rails.application.middleware.map(&:klass)).not_to include(ActionDispatch::Static)
    end
  end
end
