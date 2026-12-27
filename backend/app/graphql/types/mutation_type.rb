module Types
  class MutationType < Types::BaseObject
    field :create_video, mutation: Mutations::CreateVideo,
                         description: '新しいVideoを追加'
    field :delete_video, mutation: Mutations::DeleteVideo,
                         description: '指定したVideoを削除'
    field :import_videos, mutation: Mutations::ImportVideos,
                          description: 'VIDEOS_DIRに手で置いた動画を追加し、手で消した動画を削除'
    field :convert_streaming_video, mutation: Mutations::ConvertStreamingVideo,
                                    description: 'VideoをStreaming用の形式へ変換'

    field :create_tag, mutation: Mutations::CreateTag,
                       description: '新しいTagを追加'
    field :delete_tag, mutation: Mutations::DeleteTag,
                       description: '指定したTagを削除'
  end
end
