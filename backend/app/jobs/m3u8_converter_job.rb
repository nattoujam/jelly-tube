class M3u8ConverterJob < ApplicationJob
  queue_as :convert_video
  sidekiq_options retry: 3
  discard_on ActiveJob::DeserializationError

  def perform(video)
    directory = video.directory
    directory.store_hls do |work_dir|
      system('ffmpeg', '-i', directory.source_path,
             '-c:v', 'copy', '-c:a', 'copy',
             '-f', 'hls', '-hls_time', '9', '-hls_playlist_type', 'vod',
             File.join(work_dir, VideoDirectory::PLAYLIST_NAME), exception: true)
    end
  end
end
