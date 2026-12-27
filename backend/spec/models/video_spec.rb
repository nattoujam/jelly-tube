# frozen_string_literal: true

# GENERATED FROM spec/tables/models/video.yml - DO NOT EDIT
require 'rails_helper'
require 'tmpdir'

RSpec.describe Video, :aggregate_failures, type: :model do
  let(:tmpdir) { Pathname(Dir.mktmpdir) }

  before { allow(Rails).to receive(:public_path).and_return(tmpdir) }

  after { FileUtils.remove_entry(tmpdir) }

  describe '.import' do
    subject(:result) { described_class.import }

    context '登録していないディレクトリがあるとき' do
      before do
        FileUtils.mkdir_p([tmpdir.join('videos/foo'), tmpdir.join('videos/Foo'), tmpdir.join('videos/.upload')])
        FileUtils.touch(tmpdir.join('videos/note.txt'))
      end

      specify do
        result
        expect(described_class.count).to eq(2)
        expect(described_class.where(title: 'foo').count).to eq(1)
        expect(described_class.where(title: 'Foo').count).to eq(1)
      end
    end

    context 'ディレクトリのある動画と、ディレクトリの無い動画を登録しているとき' do
      before do
        FileUtils.mkdir_p(tmpdir.join('videos/foo'))
        create(:video, :tagged, title: 'foo')
        create(:video, :tagged, title: 'gone')
      end

      specify do
        result
        expect(described_class.count).to eq(1)
        expect(described_class.where(title: 'foo').count).to eq(1)
        expect(TagVideoRelation.count).to eq(1)
      end
    end

    context '動画のディレクトリが 1 つも無いとき' do
      before do
        FileUtils.mkdir_p(tmpdir.join('videos/.upload'))
        create(:video, :tagged, title: 'foo')
      end

      specify do
        expect { result }.to raise_error(ActiveRecord::RecordNotFound)
        expect(described_class.count).to eq(1)
        expect(TagVideoRelation.count).to eq(1)
      end
    end

    context '動画の置き場所が無いとき' do
      before { create(:video, title: 'foo') }

      specify do
        expect { result }.to raise_error(ActiveRecord::RecordNotFound)
        expect(described_class.count).to eq(1)
      end
    end
  end

  describe '#save' do
    subject(:result) { video.save }

    context '新しい title のとき' do
      let(:video) { build(:video, title: 'foo') }

      specify do
        expect(result).to be(true)
        expect(video.errors).to be_empty
      end
    end

    context '同じ title の動画があるとき' do
      let(:video) { build(:video, title: 'foo') }

      before { create(:video, title: 'foo') }

      specify do
        expect(result).to be(false)
        expect(video.errors).to be_of_kind(:title, :taken)
      end
    end

    context '大文字小文字だけが違う title の動画があるとき' do
      let(:video) { build(:video, title: 'foo') }

      before { create(:video, title: 'Foo') }

      it { expect(result).to be(true) }
    end

    context 'title が空文字のとき' do
      let(:video) { build(:video, title: '') }

      specify do
        expect(result).to be(false)
        expect(video.errors).to be_of_kind(:title, :blank)
      end
    end

    context 'title が "/" を含むとき' do
      let(:video) { build(:video, title: 'a/b') }

      specify do
        expect(result).to be(false)
        expect(video.errors).to be_of_kind(:title, :invalid)
      end
    end

    context 'title が "." で始まるとき' do
      let(:video) { build(:video, title: '.upload') }

      specify do
        expect(result).to be(false)
        expect(video.errors).to be_of_kind(:title, :invalid)
      end
    end
  end

  describe '#update!' do
    subject(:result) { video.update!(attributes) }

    context 'title を変えるとき' do
      let(:video) { create(:video, title: 'foo') }
      let(:attributes) { { title: 'bar' } }

      it { expect { result }.to raise_error(ActiveRecord::ReadonlyAttributeError) }
    end
  end

  describe '#destroy' do
    subject(:result) { video.destroy }

    context 'ファイルと tag の関連があるとき' do
      let(:video) { create(:video, :tagged, title: 'foo') }

      before do
        FileUtils.mkdir_p([tmpdir.join('videos/foo'), tmpdir.join('videos/bar')])
        FileUtils.touch(tmpdir.join('videos/foo/source.mp4'))
        create(:video, :tagged, title: 'bar')
      end

      specify do
        result
        expect(File.exist?(tmpdir.join('videos/foo'))).to be(false)
        expect(File.exist?(tmpdir.join('videos/bar'))).to be(true)
        expect(described_class.where(title: 'foo').count).to eq(0)
        expect(TagVideoRelation.count).to eq(1)
      end
    end
  end

  describe '#source_path' do
    subject(:result) { video.source_path }

    context 'title が ".." のとき' do
      let(:video) { build(:video, title: '..') }

      it { expect { result }.to raise_error(ArgumentError) }
    end

    context 'title が空文字のとき' do
      let(:video) { build(:video, title: '') }

      it { expect { result }.to raise_error(ArgumentError) }
    end

    context 'title が "a/../b" のとき' do
      let(:video) { build(:video, title: 'a/../b') }

      it { expect { result }.to raise_error(ArgumentError) }
    end
  end

  describe '#store_hls!' do
    subject(:result) { video.store_hls!(&block) }

    context 'ブロックが成功したとき' do
      let(:video) { build(:video, title: 'foo') }
      let(:block) { ->(argument) { FileUtils.touch(File.join(argument, 'index.m3u8')) } }

      before { FileUtils.mkdir_p(tmpdir.join('videos/foo')) }

      specify do
        result
        expect(File.exist?(tmpdir.join('videos/foo/hls/index.m3u8'))).to be(true)
        expect(File.exist?(tmpdir.join('videos/foo/.hls'))).to be(false)
      end
    end

    context 'ブロックが失敗したとき' do
      let(:video) { build(:video, title: 'foo') }
      let(:block) { ->(*) { raise RuntimeError } }

      before { FileUtils.mkdir_p(tmpdir.join('videos/foo')) }

      specify do
        expect { result }.to raise_error(RuntimeError)
        expect(File.exist?(tmpdir.join('videos/foo/hls/index.m3u8'))).to be(false)
        expect(File.exist?(tmpdir.join('videos/foo/.hls'))).to be(false)
      end
    end

    context '前の hls があるとき' do
      let(:video) { build(:video, title: 'foo') }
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
