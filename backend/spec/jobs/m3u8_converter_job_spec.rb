# frozen_string_literal: true

# GENERATED FROM spec/tables/jobs/m3u8_converter_job.yml - DO NOT EDIT
require 'rails_helper'

RSpec.describe M3u8ConverterJob, :aggregate_failures, type: :job do
  describe '#perform' do
    subject(:result) { m3u8_converter_job.perform(title) }

    context '動画があるとき' do
      let(:m3u8_converter_job) { described_class.new }
      let(:title) { 'foo' }
      let(:video) { instance_double(Video) }

      before do
        allow(Video).to receive(:find).and_return(video)
        allow(video).to receive(:store_hls!)
      end

      specify do
        result
        expect(Video).to have_received(:find).with('foo').once
        expect(video).to have_received(:store_hls!).once
      end
    end

    context 'store_hls! がブロックを呼んだとき' do
      let(:m3u8_converter_job) { described_class.new }
      let(:title) { 'foo' }
      let(:video) { instance_double(Video) }

      before do
        allow(Video).to receive(:find).with('foo').and_return(video)
        allow(video).to receive(:source_path).and_return('foo/source.mp4')
        allow(video).to receive(:store_hls!).and_yield('work')
        allow(m3u8_converter_job).to receive(:system)
      end

      specify do
        result
        expect(m3u8_converter_job).to have_received(:system).with(
          'ffmpeg', '-i', 'foo/source.mp4', '-c:v', 'copy', '-c:a', 'copy', '-f', 'hls',
          '-hls_time', '9', '-hls_playlist_type', 'vod', 'work/index.m3u8', exception: true
        ).once
      end
    end

    context '動画が無いとき' do
      let(:m3u8_converter_job) { described_class.new }
      let(:title) { 'foo' }

      before { allow(Video).to receive(:find).with('foo').and_raise(ActiveRecord::RecordNotFound) }

      it { expect { result }.to raise_error(ActiveRecord::RecordNotFound) }
    end
  end
end
