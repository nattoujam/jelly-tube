# frozen_string_literal: true

# devise の authenticate は session で判定し、トークンの cookie を見ないため、routes で直接検証する
class SignedInConstraint
  def self.matches?(request)
    auth = JSON.parse(request.cookies[DeviseTokenAuth.cookie_name] || '{}')
    User.find_by(uid: auth['uid'])&.valid_token?(auth['access-token'], auth['client'])
  end
end
