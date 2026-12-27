module Mutations
  class CreateTag < BaseMutation
    field :tag, Types::TagType, null: false

    argument :name, String, required: true

    def resolve(name:)
      { tag: Tag.create!(name: name) }
    end
  end
end
