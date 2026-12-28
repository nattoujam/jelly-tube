# frozen_string_literal: true

# GENERATED FROM spec/tables/models/video_directory.yml - DO NOT EDIT
require 'rails_helper'
require 'tmpdir'

RSpec.describe VideoDirectory, :aggregate_failures, type: :model do
  let(:tmpdir) { Pathname(Dir.mktmpdir) }

  before { allow(Rails).to receive(:public_path).and_return(tmpdir) }

  after { FileUtils.remove_entry(tmpdir) }

  describe '.titles' do
    subject(:result) { described_class.titles }

    context '動画のディレクトリのほかに、ファイルと作業用のディレクトリがあるとき' do
      before do
        FileUtils.mkdir_p([tmpdir.join('videos/foo'), tmpdir.join('videos/.upload')])
        FileUtils.touch(tmpdir.join('videos/note.txt'))
      end

      specify do
        expect(result.size).to eq(1)
        expect(result[0]).to eq('foo')
      end
    end

    context '動画のディレクトリが 1 つも無いとき' do
      before { FileUtils.mkdir_p(tmpdir.join('videos/.upload')) }

      it { expect { result }.to raise_error(VideoDirectory::NotFound) }
    end

    context '動画の置き場所が無いとき' do
      it { expect { result }.to raise_error(VideoDirectory::NotFound) }
    end
  end

  describe '#source_path' do
    subject(:result) { video_directory.source_path }

    context 'title が ".." のとき' do
      let(:video_directory) { described_class.new('..') }

      it { expect { result }.to raise_error(ArgumentError) }
    end

    context 'title が空文字のとき' do
      let(:video_directory) { described_class.new('') }

      it { expect { result }.to raise_error(ArgumentError) }
    end

    context 'title が "a/../b" のとき' do
      let(:video_directory) { described_class.new('a/../b') }

      it { expect { result }.to raise_error(ArgumentError) }
    end
  end

  describe '#store_hls' do
    subject(:result) { video_directory.store_hls(&block) }

    context 'ブロックが成功したとき' do
      let(:video_directory) { described_class.new('foo') }
      let(:block) { ->(argument) { FileUtils.touch(File.join(argument, 'index.m3u8')) } }

      before { FileUtils.mkdir_p(tmpdir.join('videos/foo')) }

      specify do
        result
        expect(File.exist?(tmpdir.join('videos/foo/hls/index.m3u8'))).to be(true)
        expect(File.exist?(tmpdir.join('videos/foo/.hls'))).to be(false)
      end
    end

    context 'ブロックが失敗したとき' do
      let(:video_directory) { described_class.new('foo') }
      let(:block) { ->(*) { raise RuntimeError } }

      before { FileUtils.mkdir_p(tmpdir.join('videos/foo')) }

      specify do
        expect { result }.to raise_error(RuntimeError)
        expect(File.exist?(tmpdir.join('videos/foo/hls/index.m3u8'))).to be(false)
        expect(File.exist?(tmpdir.join('videos/foo/.hls'))).to be(false)
      end
    end

    context '前の hls があるとき' do
      let(:video_directory) { described_class.new('foo') }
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

  describe '#remove' do
    subject(:result) { video_directory.remove }

    context 'ほかの動画のディレクトリもあるとき' do
      let(:video_directory) { described_class.new('foo') }

      before do
        FileUtils.mkdir_p([tmpdir.join('videos/foo'), tmpdir.join('videos/bar')])
        FileUtils.touch(tmpdir.join('videos/foo/source.mp4'))
      end

      specify do
        result
        expect(File.exist?(tmpdir.join('videos/foo'))).to be(false)
        expect(File.exist?(tmpdir.join('videos/bar'))).to be(true)
      end
    end
  end
end
