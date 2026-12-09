require "test_helper"
require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"

# Chrome 158 rejects the wildcard origin that Capybara 3.40 passes to
# Storage.clearDataForOrigin when it resets the browser between tests
# ("* is not a valid URL"). Clear cookies browser-wide and storage for the
# test server's own origin instead. Remove once Capybara ships a fix.
module ChromeResetWithoutWildcardOrigin
  def execute_cdp(command, **params)
    return super unless command == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    origin = Capybara.current_session.server&.base_url
    super(command, **params, origin: origin) if origin
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcardOrigin)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ]

  setup { ActionController::Base.cache_store.clear }
end
