require_relative "boot"

require "rails"
# Only the frameworks this app uses: no Active Storage (vouchers are
# generated pages, nothing is uploaded), Action Cable, Action Text or
# Action Mailbox. Turbo works without Action Cable.
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module TokyoMizoChurchPortal
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    config.time_zone = "Tokyo"

    # Shown on the Settings and sign-in pages.
    # Raise for each release users notice: 2.1 → 2.2 for new features,
    # 2.1 → 2.1.1 for fixes only; list the changes under "What's new" in
    # the README. The commit and build date show automatically (AppBuild.current).
    config.x.app_version = "2.2"
    config.x.app_developer = "Maloma Thado"
    # config.eager_load_paths << Rails.root.join("extras")

    # The `audited` gem YAML-serializes changed attribute values into
    # audited_changes; Psych's safe dump/load rejects any class not on this
    # list. FinanceTransaction has a `Date` column (transaction_date) and
    # FinanceCategory a time one (archived_at, when a category is hidden).
    config.active_record.yaml_column_permitted_classes = [ Symbol, Date, Time, ActiveSupport::TimeWithZone, ActiveSupport::TimeZone ]
  end
end
