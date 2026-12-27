class M3u8ConverterJob < ApplicationJob
    queue_as :convert_video
    sidekiq_options retry: 3
    discard_on ActiveRecord::RecordNotFound

    def perform(title)
        video = Video.find(title)

        video.store_hls! do |dir|
            system('ffmpeg', '-i', video.source_path,
                   '-c:v', 'copy',
                   '-c:a', 'copy',
                   '-f', 'hls',
                   '-hls_time', '9',
                   '-hls_playlist_type', 'vod',
                   File.join(dir, Video::PLAYLIST_NAME),
                   exception: true)
        end
    end
end
