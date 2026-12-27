# frozen_string_literal: true

require 'rails_helper'
require 'tmpdir'

RSpec.describe 'GraphQL API', :aggregate_failures, type: :request do
  let(:tmpdir) { Pathname(Dir.mktmpdir) }
  let(:headers) { create(:user).create_new_auth_token }

  before do
    allow(Rails).to receive(:public_path).and_return(tmpdir)
    allow(M3u8ConverterJob).to receive(:perform_later)
  end

  after { FileUtils.remove_entry(tmpdir) }

  def videos_dir
    tmpdir.join('videos')
  end

  def place_directory(title, files: ['source.mp4', 'thumbnail.jpg'])
    FileUtils.mkdir_p(videos_dir.join(title))
    files.each { |name| videos_dir.join(title, name).write(name) }
  end

  def create_video(title, files: ['source.mp4', 'thumbnail.jpg'], tags: [])
    place_directory(title, files: files)
    create(:video, title: title, tags: tags)
  end

  def post_graphql(query, variables = {})
    post '/graphql', params: { query: query, variables: variables }, headers: headers, as: :json
  end

  def data(*keys)
    response.parsed_body.dig('data', *keys)
  end

  def errors
    response.parsed_body['errors']
  end

  def upload(filename)
    path = tmpdir.join("upload-#{filename}")
    path.write(filename)
    Rack::Test::UploadedFile.new(path, 'application/octet-stream', true, original_filename: filename)
  end

  def create_video_query
    <<~GRAPHQL
      mutation($title: String!, $movie: Upload!, $thumbnail: Upload!, $tagIds: [ID!]!) {
        createVideo(input: { title: $title, movie: $movie, thumbnail: $thumbnail, tagIds: $tagIds }) {
          video { id videoPath thumbnailPath tags { id name } }
        }
      }
    GRAPHQL
  end

  def create_video_operations(title, tag_ids)
    variables = { title: title, movie: nil, thumbnail: nil, tagIds: tag_ids }
    { query: create_video_query, variables: variables }.to_json
  end

  # apollo の multipart request の形式で送る
  def post_create_video(title: 'foo', movie: 'movie.mp4', thumbnail: 'image.jpg', tag_ids: [])
    params = {
      operations: create_video_operations(title, tag_ids),
      map: { '0' => ['variables.movie'], '1' => ['variables.thumbnail'] }.to_json,
      '0' => upload(movie),
      '1' => upload(thumbnail)
    }
    post '/graphql', params: params, headers: headers
  end

  describe 'POST /graphql' do
    context '認証ヘッダーが無いとき' do
      let(:headers) { {} }

      it '401 を返す' do
        post_graphql('{ videos { id } }')

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'sign_in した後に、認証ヘッダー無しで cookie だけを送るとき' do
      let(:headers) { {} }

      before do
        user = create(:user)
        post '/api/v1/auth/sign_in', params: { email: user.email, password: 'password' }, as: :json
      end

      it '401 を返す' do
        expect(cookies['jelly-tube-auth']).to be_present

        post_graphql('{ videos { id } }')

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe 'videos query' do
    context '動画があるとき' do
      let!(:foo) { create_video('foo') }
      let!(:bar) { create_video('bar', files: []) }

      before { post_graphql('{ videos { id title m3u8Path videoPath thumbnailPath } }') }

      it 'ファイルの無い動画を、パスを null にして title の順に返す' do
        expect(data('videos').size).to eq(2)
        expect(data('videos', 0)).to eq(
          'id' => bar.id.to_s, 'title' => 'bar', 'm3u8Path' => nil, 'videoPath' => nil, 'thumbnailPath' => nil
        )
      end

      it 'ファイルのある動画を、公開パスと一緒に返す' do
        expect(data('videos').size).to eq(2)
        expect(data('videos', 1)).to include('id' => foo.id.to_s, 'title' => 'foo', 'm3u8Path' => nil)
        expect(data('videos', 1, 'videoPath')).to eq('/videos/foo/source.mp4')
        expect(data('videos', 1, 'thumbnailPath')).to eq('/videos/foo/thumbnail.jpg')
      end
    end
  end

  describe 'importVideos mutation' do
    let(:query) { 'mutation { importVideos(input: {}) { videos { title tags { name } } } }' }

    context '手で置いた動画と、手で消した動画があるとき' do
      before do
        create_video('foo', tags: [create(:tag, name: 'music')])
        create(:video, title: 'gone')
        place_directory('bar')
        post_graphql(query)
      end

      it '取り込んだ後の一覧を返す' do
        expect(data('importVideos', 'videos').size).to eq(2)
        expect(data('importVideos', 'videos', 0)).to eq('title' => 'bar', 'tags' => [])
        expect(data('importVideos', 'videos', 1)).to eq('title' => 'foo', 'tags' => [{ 'name' => 'music' }])
      end

      it 'ディレクトリの中身を変えない' do
        expect(videos_dir.join('foo/source.mp4').read).to eq('source.mp4')
        expect(videos_dir.join('bar/source.mp4').read).to eq('source.mp4')
      end
    end

    context '動画のディレクトリが 1 つも無いとき' do
      before do
        create(:video, title: 'foo')
        post_graphql(query)
      end

      it 'NOT_FOUND を返し、動画を消さない' do
        expect(errors.size).to eq(1)
        expect(errors[0].dig('extensions', 'code')).to eq('NOT_FOUND')
        expect(Video.count).to eq(1)
      end
    end
  end

  describe 'video query' do
    let(:query) { 'query($id: ID!) { video(id: $id) { title m3u8Path tags { name } } }' }

    context '動画があるとき' do
      before do
        video = create_video('foo', tags: [create(:tag, name: 'music')])
        post_graphql(query, id: video.id)
      end

      it '動画を返す' do
        expect(data('video', 'title')).to eq('foo')
      end

      it '変換していないので m3u8Path は null にする' do
        expect(data('video')).to include('m3u8Path' => nil)
      end

      it '動画の tag を返す' do
        expect(data('video', 'tags').size).to eq(1)
        expect(data('video', 'tags', 0)).to eq('name' => 'music')
      end
    end

    context 'hls/index.m3u8 があるとき' do
      before do
        video = create_video('foo')
        FileUtils.mkdir_p(videos_dir.join('foo/hls'))
        FileUtils.touch(videos_dir.join('foo/hls/index.m3u8'))
        post_graphql(query, id: video.id)
      end

      it 'm3u8Path を返す' do
        expect(data('video', 'm3u8Path')).to eq('/videos/foo/hls/index.m3u8')
      end
    end

    context '動画が無いとき' do
      before { post_graphql(query, id: '0') }

      it 'NOT_FOUND を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0].dig('extensions', 'code')).to eq('NOT_FOUND')
      end
    end
  end

  describe 'tags query' do
    context 'tag があるとき' do
      let!(:music) { create(:tag, name: 'music') }
      let!(:game) { create(:tag, name: 'game') }

      before do
        create(:video, tags: [music])
        post_graphql('{ tags { id name videoCount } }')
      end

      it '動画の数と一緒に返す' do
        tags = data('tags').sort_by { |tag| tag['id'].to_i }
        expect(tags.size).to eq(2)
        expect(tags[0]).to eq('id' => music.id.to_s, 'name' => 'music', 'videoCount' => 1)
        expect(tags[1]).to eq('id' => game.id.to_s, 'name' => 'game', 'videoCount' => 0)
      end
    end
  end

  describe 'createVideo mutation' do
    context 'mp4 の動画と jpg の画像のとき' do
      let(:tag) { create(:tag, name: 'music') }

      before { post_create_video(movie: 'movie.MP4', thumbnail: 'image.JPG', tag_ids: [tag.id.to_s]) }

      it '作った動画を返す' do
        expect(Video.count).to eq(1)
        expect(data('createVideo', 'video', 'id')).to eq(Video.find_by!(title: 'foo').id.to_s)
        expect(data('createVideo', 'video', 'videoPath')).to eq('/videos/foo/source.mp4')
        expect(data('createVideo', 'video', 'thumbnailPath')).to eq('/videos/foo/thumbnail.jpg')
      end

      it '指定した tag を付ける' do
        expect(data('createVideo', 'video', 'tags').size).to eq(1)
        expect(data('createVideo', 'video', 'tags', 0)).to eq('id' => tag.id.to_s, 'name' => 'music')
      end

      it '固定の名前で保存する' do
        expect(videos_dir.join('foo/source.mp4').read).to eq('movie.MP4')
        expect(videos_dir.join('foo/thumbnail.jpg').read).to eq('image.JPG')
      end

      it '変換 job を enqueue する' do
        expect(M3u8ConverterJob).to have_received(:perform_later).with(Video.find_by!(title: 'foo')).once
      end
    end

    context 'title の末尾に空白があり、空白を除いた title の動画があるとき' do
      let!(:foo) { create_video('foo', tags: [create(:tag)]) }

      before { post_create_video(title: 'foo ') }

      it 'INVALID を返し、元の動画の tag の関連を残す' do
        expect(errors.size).to eq(1)
        expect(errors[0].dig('extensions', 'code')).to eq('INVALID')
        expect(videos_dir.join('foo ')).not_to exist
        expect(TagVideoRelation.where(video: foo).count).to eq(1)
      end
    end

    context 'ファイルの移動に失敗するとき' do
      before do
        allow(FileUtils).to receive(:mv).and_raise(Errno::EACCES)
        post_create_video(tag_ids: [create(:tag).id.to_s])
      end

      it 'ディレクトリも動画も残さず、job を enqueue しない' do
        expect(response).to have_http_status(:internal_server_error)
        expect(videos_dir.join('foo')).not_to exist
        expect(Video.count).to eq(0)
        expect(TagVideoRelation.count).to eq(0)
        expect(M3u8ConverterJob).not_to have_received(:perform_later)
      end
    end

    context '動画が mp4 ではないとき' do
      before { post_create_video(movie: 'movie.webm', tag_ids: [create(:tag).id.to_s]) }

      it 'INVALID を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0]['message']).to eq('Validation failed: Source file must be a .mp4 file')
        expect(errors[0].dig('extensions', 'code')).to eq('INVALID')
      end

      it 'ディレクトリと tag の関連を残さない' do
        expect(videos_dir.join('foo')).not_to exist
        expect(TagVideoRelation.count).to eq(0)
        expect(M3u8ConverterJob).not_to have_received(:perform_later)
      end
    end

    context '画像が jpg ではないとき' do
      before { post_create_video(thumbnail: 'image.png', tag_ids: [create(:tag).id.to_s]) }

      it 'INVALID を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0]['message']).to eq('Validation failed: Thumbnail file must be a .jpg file')
        expect(errors[0].dig('extensions', 'code')).to eq('INVALID')
      end

      it 'ディレクトリと tag の関連を残さない' do
        expect(videos_dir.join('foo')).not_to exist
        expect(TagVideoRelation.count).to eq(0)
        expect(M3u8ConverterJob).not_to have_received(:perform_later)
      end
    end

    context 'title が空のとき' do
      before { post_create_video(title: '', tag_ids: [create(:tag).id.to_s]) }

      it 'INVALID を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0]['message']).to eq("Validation failed: Title can't be blank")
        expect(errors[0].dig('extensions', 'code')).to eq('INVALID')
      end

      it 'ファイルと tag の関連を残さない' do
        expect(videos_dir.join('source.mp4')).not_to exist
        expect(TagVideoRelation.count).to eq(0)
        expect(M3u8ConverterJob).not_to have_received(:perform_later)
      end
    end

    context 'title が "/" を含むとき' do
      before { post_create_video(title: 'a/b', tag_ids: [create(:tag).id.to_s]) }

      it 'INVALID を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0]['message']).to eq('Validation failed: Title is invalid')
        expect(errors[0].dig('extensions', 'code')).to eq('INVALID')
      end

      it 'ディレクトリと tag の関連を残さない' do
        expect(videos_dir.join('a')).not_to exist
        expect(TagVideoRelation.count).to eq(0)
        expect(M3u8ConverterJob).not_to have_received(:perform_later)
      end
    end

    # .upload はアップロードの受け取りで作られるため、同じ title があるかを調べないことも確かめられる
    context 'title が "." で始まるとき' do
      before { post_create_video(title: '.upload', tag_ids: [create(:tag).id.to_s]) }

      it 'INVALID を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0]['message']).to eq('Validation failed: Title is invalid')
        expect(errors[0].dig('extensions', 'code')).to eq('INVALID')
      end

      it 'ファイルと tag の関連を残さない' do
        expect(videos_dir.join('.upload/source.mp4')).not_to exist
        expect(TagVideoRelation.count).to eq(0)
        expect(M3u8ConverterJob).not_to have_received(:perform_later)
      end
    end

    context '同じタイトルの動画があるとき' do
      let(:music) { create(:tag, name: 'music') }

      before do
        create_video('foo', tags: [music])
        post_create_video(tag_ids: [create(:tag, name: 'game').id.to_s])
      end

      it 'INVALID を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0]['message']).to eq('Validation failed: Title has already been taken')
        expect(errors[0].dig('extensions', 'code')).to eq('INVALID')
      end

      it '元のファイルと tag の関連を変えない' do
        expect(videos_dir.join('foo/source.mp4').read).to eq('source.mp4')
        expect(videos_dir.join('foo/thumbnail.jpg').read).to eq('thumbnail.jpg')
        expect(TagVideoRelation.count).to eq(1)
        expect(Video.find_by!(title: 'foo').tags).to contain_exactly(music)
        expect(M3u8ConverterJob).not_to have_received(:perform_later)
      end
    end

    context '手で置いて、まだ取り込んでいない同じタイトルの動画があるとき' do
      before do
        place_directory('foo')
        post_create_video
      end

      it 'INVALID を返し、元のファイルを変えない' do
        expect(errors.size).to eq(1)
        expect(errors[0]['message']).to eq('Validation failed: Title has already been taken')
        expect(videos_dir.join('foo/source.mp4').read).to eq('source.mp4')
        expect(Video.count).to eq(0)
      end
    end

    context '同じタイトルのファイルがあるとき' do
      before do
        FileUtils.mkdir_p(videos_dir)
        videos_dir.join('foo').write('note')
        post_create_video(tag_ids: [create(:tag).id.to_s])
      end

      it 'INVALID を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0]['message']).to eq('Validation failed: Title has already been taken')
        expect(errors[0].dig('extensions', 'code')).to eq('INVALID')
      end

      it 'ファイルを変えず、tag の関連を残さない' do
        expect(videos_dir.join('foo').read).to eq('note')
        expect(TagVideoRelation.count).to eq(0)
        expect(M3u8ConverterJob).not_to have_received(:perform_later)
      end
    end
  end

  describe 'deleteVideo mutation' do
    let(:query) { 'mutation($id: ID!) { deleteVideo(input: { id: $id }) { id } }' }

    context '動画があるとき' do
      let!(:video) { create_video('foo') }

      before { post_graphql(query, id: video.id) }

      it '動画を削除する' do
        expect(data('deleteVideo', 'id')).to eq(video.id.to_s)
        expect(videos_dir.join('foo')).not_to exist
        expect(Video.count).to eq(0)
      end
    end

    context '動画が無いとき' do
      before { post_graphql(query, id: '0') }

      it 'NOT_FOUND を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0].dig('extensions', 'code')).to eq('NOT_FOUND')
      end
    end
  end

  describe 'convertStreamingVideo mutation' do
    let(:query) { 'mutation($id: ID!) { convertStreamingVideo(input: { videoId: $id }) { id } }' }

    context '動画があるとき' do
      let!(:video) { create_video('foo') }

      before { post_graphql(query, id: video.id) }

      it '変換 job を enqueue する' do
        expect(data('convertStreamingVideo', 'id')).to eq(video.id.to_s)
        expect(M3u8ConverterJob).to have_received(:perform_later).with(video).once
      end
    end

    context '動画が無いとき' do
      before { post_graphql(query, id: '0') }

      it 'NOT_FOUND を返し、job を enqueue しない' do
        expect(errors.size).to eq(1)
        expect(errors[0].dig('extensions', 'code')).to eq('NOT_FOUND')
        expect(M3u8ConverterJob).not_to have_received(:perform_later)
      end
    end
  end

  describe 'createTag mutation' do
    let(:query) { 'mutation($name: String!) { createTag(input: { name: $name }) { tag { name } } }' }

    context '新しい name のとき' do
      before { post_graphql(query, name: 'music') }

      it 'tag を作る' do
        expect(data('createTag', 'tag')).to eq('name' => 'music')
        expect(Tag.where(name: 'music').count).to eq(1)
      end
    end

    context '同じ name の tag があるとき' do
      before do
        create(:tag, name: 'music')
        post_graphql(query, name: 'music')
      end

      it 'INVALID を返し、tag を増やさない' do
        expect(errors.size).to eq(1)
        expect(errors[0].dig('extensions', 'code')).to eq('INVALID')
        expect(Tag.count).to eq(1)
      end
    end
  end

  describe 'deleteTag mutation' do
    let(:query) { 'mutation($id: ID!) { deleteTag(input: { id: $id }) { id } }' }

    context 'tag があるとき' do
      let!(:tag) { create(:tag) }

      before { post_graphql(query, id: tag.id.to_s) }

      it 'tag を削除する' do
        expect(data('deleteTag', 'id')).to eq(tag.id.to_s)
        expect(Tag.count).to eq(0)
      end
    end

    context 'tag が無いとき' do
      before { post_graphql(query, id: '0') }

      it 'NOT_FOUND を返す' do
        expect(errors.size).to eq(1)
        expect(errors[0].dig('extensions', 'code')).to eq('NOT_FOUND')
      end
    end
  end
end
