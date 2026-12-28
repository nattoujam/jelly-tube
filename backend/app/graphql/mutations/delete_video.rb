module Mutations
  class DeleteVideo < BaseMutation
    field :id, ID, null: false

    argument :id, ID, required: true

    def resolve(id:)
      video = Video.find(id)
      video.destroy!
      video.directory.remove
      { id: id }
    end
  end
end
