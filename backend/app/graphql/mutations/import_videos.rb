module Mutations
  class ImportVideos < BaseMutation
    field :videos, [Types::VideoType], null: false

    def resolve
      raise GraphQL::ExecutionError, 'No video directories found' unless Video.import

      { videos: Video.order(:title) }
    end
  end
end
