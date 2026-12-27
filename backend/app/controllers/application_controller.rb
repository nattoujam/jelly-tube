class ApplicationController < ActionController::API
  # API mode の controller には cookies が無く、devise_token_auth が cookie を書くのに要る
  include ActionController::Cookies
  include DeviseTokenAuth::Concerns::SetUserByToken
end
