# frozen_string_literal: true

# Rack app を包み、ログイン済みのリクエストだけを渡す
class RequireSignIn
  def initialize(app)
    @app = app
  end

  def call(env)
    return @app.call(env) if signed_in?(env)

    [401, { 'content-type' => 'text/plain', 'cache-control' => 'no-store' }, ['Unauthorized']]
  end

  private

  def signed_in?(env)
    uid, token, client = credentials(env)
    return false if [uid, token, client].any?(&:blank?)

    User.find_by(uid: uid)&.valid_token?(token, client) || false
  end

  def credentials(env)
    cookie = Rack::Request.new(env).cookies[DeviseTokenAuth.cookie_name]
    parsed = JSON.parse(cookie.to_s)
    return [] unless parsed.is_a?(Hash)

    # 不正な UTF-8 が入ると blank? が ArgumentError を投げるため、scrub する
    parsed.values_at('uid', 'access-token', 'client').map { |value| value.to_s.scrub }
  rescue JSON::ParserError
    []
  end
end
