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
      before { create(:video, :tagged, title: 'foo') }

      specify do
        expect { result }.to raise_error(VideoDirectory::NotFound)
        expect(described_class.count).to eq(1)
        expect(TagVideoRelation.count).to eq(1)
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
end
