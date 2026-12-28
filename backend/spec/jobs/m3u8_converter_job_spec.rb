# frozen_string_literal: true

# GENERATED FROM spec/tables/jobs/m3u8_converter_job.yml - DO NOT EDIT
require 'rails_helper'

RSpec.describe M3u8ConverterJob, :aggregate_failures, type: :job do
  describe '#perform' do
    subject(:result) { m3u8_converter_job.perform(video) }

    context 'store_hls がブロックを呼んだとき' do
      let(:m3u8_converter_job) { described_class.new }
      let(:video_directory) { instance_double(VideoDirectory) }
      let(:video) { instance_double(Video) }

      before do
        allow(video).to receive(:directory).and_return(video_directory)
        allow(video_directory).to receive(:source_path).and_return('foo/source.mp4')
        allow(video_directory).to receive(:store_hls).and_yield('work')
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
  end
end
