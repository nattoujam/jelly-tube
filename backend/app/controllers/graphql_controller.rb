class GraphqlController < ApplicationController
  # If accessing from outside this domain, nullify the session
  # This allows for outside API access while preventing CSRF attacks,
  # but you'll have to authenticate your user separately
  # protect_from_forgery with: :null_session

  # 同じホストの別 port からの CSRF を防ぐ
  before_action :ignore_auth_cookie
  before_action :authenticate_api_v1_user!

  def execute
    variables = prepare_variables(params[:variables])
    query = params[:query]
    operation_name = params[:operationName]
    context = { current_user: current_api_v1_user }
    result = AppSchema.execute(query, variables: variables, context: context, operation_name: operation_name)
    render json: result
  rescue StandardError => e
    raise e unless Rails.env.development?

    handle_error_in_development(e)
  end

  private

  def ignore_auth_cookie
    request.cookies.delete(DeviseTokenAuth.cookie_name)
  end

  # Handle variables in form data, JSON body, or a blank value
  def prepare_variables(variables_param)
    case variables_param
    when String then parse_json_variables(variables_param)
    when Hash then variables_param
    when ActionController::Parameters then variables_param.to_unsafe_hash # GraphQL-Ruby validates name and type
    when nil then {}
    else raise ArgumentError, "Unexpected parameter: #{variables_param}"
    end
  end

  def parse_json_variables(variables_param)
    return {} if variables_param.blank?

    JSON.parse(variables_param) || {}
  end

  def handle_error_in_development(error)
    logger.error error.message
    logger.error error.backtrace.join("\n")

    render json: { errors: [{ message: error.message, backtrace: error.backtrace }], data: {} }, status: 500
  end
end
