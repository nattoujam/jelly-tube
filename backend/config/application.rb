require_relative 'boot'

require 'rails'
require 'active_record/railtie'
require 'active_job/railtie'
require 'action_controller/railtie'

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module App
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 7.0
    config.paths.add 'lib', eager_load: true

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    config.active_job.queue_adapter = :sidekiq

    # false だと、attr_readonly の属性を変えて保存しても、エラーにならずに無視されるため
    config.active_record.raise_on_assign_to_attr_readonly = true

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true

    # public/videos を認証なしで配信しないため
    config.public_file_server.enabled = false

    # X-Forwarded-Proto を付けない proxy の後ろでも Secure の cookie を返すため
    config.assume_ssl = ENV['URL'].to_s.start_with?('https://')

    # devise_token_auth が session を使うため、外すと認証済みのリクエストが 500 になる
    config.session_store :cookie_store, key: 'jelly-tube-session'
    config.middleware.use ActionDispatch::Cookies
    config.middleware.use config.session_store, config.session_options
  end
end
