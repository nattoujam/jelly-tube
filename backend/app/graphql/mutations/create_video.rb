module Mutations
  class CreateVideo < BaseMutation
    field :video, Types::VideoType, null: false

    argument :title, String, required: true
    argument :movie, ApolloUploadServer::Upload, required: true
    argument :thumbnail, ApolloUploadServer::Upload, required: true
    argument :tag_ids, [ID]

    def resolve(title:, movie:, thumbnail:, tag_ids:)
      video = Video.new(title: title, tags: Tag.find(tag_ids))
      # ファイルを置けなかったときに、動画と tag の関連を残さないため
      Video.transaction do
        video.save!
        video.directory.store(movie, thumbnail)
      end
      M3u8ConverterJob.perform_later(video)

      { video: video }
    end
  end
end
