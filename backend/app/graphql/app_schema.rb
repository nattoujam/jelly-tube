class AppSchema < GraphQL::Schema
  mutation(Types::MutationType)
  query(Types::QueryType)

  # For batch-loading (see https://graphql-ruby.org/dataloader/overview.html)
  use GraphQL::Dataloader

  # Union and Interface Resolution
  def self.resolve_type(_abstract_type, _obj, _ctx)
    # TODO: Implement this method
    # to return the correct GraphQL object type for `obj`
    raise(GraphQL::RequiredImplementationMissingError)
  end

  # Stop validating when it encounters this many errors:
  validate_max_errors(100)

  rescue_from(ActiveRecord::RecordNotFound, VideoDirectory::NotFound) do |err|
    raise GraphQL::ExecutionError.new(err.message, extensions: { code: 'NOT_FOUND' })
  end

  rescue_from(ActiveRecord::RecordInvalid, VideoDirectory::Invalid) do |err|
    raise GraphQL::ExecutionError.new(err.message, extensions: { code: 'INVALID' })
  end
end
