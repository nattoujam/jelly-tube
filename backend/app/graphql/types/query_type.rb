module Types
  class QueryType < Types::BaseObject
    # Add root-level fields here.
    # They will be entry points for queries on your schema.

    field :video, Types::VideoType, null: false, description: 'Videoの取得' do
      argument :id, ID, required: true
    end
    field :videos, [Types::VideoType], null: false,
                                       description: 'Videoの一覧取得'
    field :tags, [Types::TagType], null: false,
                                   description: 'Tagの一覧取得'

    def video(id:)
      Video.find(id)
    end

    def videos
      Video.order(:title)
    end

    def tags
      Tag.all
    end
  end
end
