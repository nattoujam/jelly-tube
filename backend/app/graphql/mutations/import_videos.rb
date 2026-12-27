module Mutations
  class ImportVideos < BaseMutation
    field :videos, [Types::VideoType], null: false

    def resolve
      Video.import

      { videos: Video.order(:title) }
    end
  end
end
