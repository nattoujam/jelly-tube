# frozen_string_literal: true

# GENERATED FROM spec/tables/models/video.yml - DO NOT EDIT
require 'rails_helper'
require 'tmpdir'

RSpec.describe Video, :aggregate_failures, type: :model do
  let(:tmpdir) { Pathname(Dir.mktmpdir) }

  before { allow(Rails).to receive(:public_path).and_return(tmpdir) }

  after { FileUtils.remove_entry(tmpdir) }

  describe '.valid_title?' do
    subject(:result) { described_class.valid_title?(title) }

    context '通常の文字列のとき' do
      let(:title) { 'foo' }

      it { expect(result).to be(true) }
    end

    context '"/" を含むとき' do
      let(:title) { 'a/b' }

      it { expect(result).to be(false) }
    end

    context '"." で始まるとき' do
      let(:title) { '.hls' }

      it { expect(result).to be(false) }
    end

    context '空文字のとき' do
      let(:title) { '' }

      it { expect(result).to be(false) }
    end

    context 'nil のとき' do
      let(:title) { nil }

      it { expect(result).to be(false) }
    end
  end

  describe '.titles' do
    subject(:result) { described_class.titles }

    context 'ディレクトリとファイルがあるとき' do
      before do
        FileUtils.mkdir_p([tmpdir.join('videos/foo'), tmpdir.join('videos/bar'), tmpdir.join('videos/.upload')])
        FileUtils.touch(tmpdir.join('videos/note.txt'))
      end

      specify do
        expect(result.size).to eq(2)
        expect(result[0]).to eq('bar')
        expect(result[1]).to eq('foo')
      end
    end
  end

  describe '.find' do
    subject(:result) { described_class.find(title) }

    context 'title のディレクトリが無いとき' do
      let(:title) { 'foo' }

      it { expect { result }.to raise_error(ActiveRecord::RecordNotFound) }
    end

    context 'title が "." で始まるとき' do
      let(:title) { '.upload' }

      before { FileUtils.mkdir_p(tmpdir.join('videos/.upload')) }

      it { expect { result }.to raise_error(ActiveRecord::RecordNotFound) }
    end

    context 'title のディレクトリがあるとき' do
      let(:title) { 'foo' }

      before { FileUtils.mkdir_p(tmpdir.join('videos/foo')) }

      it { expect(result).to have_attributes(title: 'foo') }
    end
  end

  describe '#destroy' do
    subject(:result) { video.destroy }

    context 'ファイルと tag の関連があるとき' do
      let(:video) { described_class.new('foo') }

      before do
        FileUtils.mkdir_p(tmpdir.join('videos/foo'))
        FileUtils.touch(tmpdir.join('videos/foo/source.mp4'))
        create(:tag_video_relation, video_title: 'foo')
        create(:tag_video_relation, video_title: 'bar')
      end

      specify do
        result
        expect(File.exist?(tmpdir.join('videos/foo'))).to be(false)
        expect(TagVideoRelation.where(video_title: 'foo').count).to eq(0)
        expect(TagVideoRelation.where(video_title: 'bar').count).to eq(1)
      end
    end
  end

  describe '#store_hls!' do
    subject(:result) { video.store_hls!(&block) }

    context 'ブロックが成功したとき' do
      let(:video) { described_class.new('foo') }
      let(:block) { ->(argument) { FileUtils.touch(File.join(argument, 'index.m3u8')) } }

      before { FileUtils.mkdir_p(tmpdir.join('videos/foo')) }

      specify do
        result
        expect(File.exist?(tmpdir.join('videos/foo/hls/index.m3u8'))).to be(true)
        expect(File.exist?(tmpdir.join('videos/foo/.hls'))).to be(false)
      end
    end

    context 'ブロックが失敗したとき' do
      let(:video) { described_class.new('foo') }
      let(:block) { ->(*) { raise RuntimeError } }

      before { FileUtils.mkdir_p(tmpdir.join('videos/foo')) }

      specify do
        expect { result }.to raise_error(RuntimeError)
        expect(File.exist?(tmpdir.join('videos/foo/hls/index.m3u8'))).to be(false)
        expect(File.exist?(tmpdir.join('videos/foo/.hls'))).to be(false)
      end
    end

    context '前の hls があるとき' do
      let(:video) { described_class.new('foo') }
      let(:block) { ->(argument) { FileUtils.touch(File.join(argument, 'index.m3u8')) } }

      before do
        FileUtils.mkdir_p(tmpdir.join('videos/foo/hls'))
        FileUtils.touch(tmpdir.join('videos/foo/hls/old.m3u8'))
      end

      specify do
        result
        expect(File.exist?(tmpdir.join('videos/foo/hls/index.m3u8'))).to be(true)
        expect(File.exist?(tmpdir.join('videos/foo/hls/old.m3u8'))).to be(false)
        expect(File.exist?(tmpdir.join('videos/foo/.hls'))).to be(false)
      end
    end
  end
end
