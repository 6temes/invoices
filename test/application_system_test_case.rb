require "test_helper"

# Capybara 3.40 resets a Chrome session with Storage.clearDataForOrigin and the
# origin "*", which Chrome 158 rejects, so reset! raises in every test's teardown
# (teamcapybara/capybara#2865). Clear every cookie, and the local storage of each
# origin the tab visited, instead. Drop this once a Capybara release fixes reset!.
module ChromeSessionResetWithoutWildcardOrigin
  private
    def execute_cdp(cmd, params = {})
      return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

      super("Network.clearBrowserCookies")
      return unless params[:storageTypes].include?("local_storage")

      visited_origins.each { super(cmd, { origin: it, storageTypes: "local_storage" }) }
    end

    def visited_origins
      browser.execute_cdp("Page.getNavigationHistory")["entries"]
        .filter_map { URI(it["url"]).then { |url| url.origin if url.is_a?(URI::HTTP) } }
        .uniq
    end
end

Capybara::Selenium::Driver::ChromeDriver.prepend ChromeSessionResetWithoutWildcardOrigin

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ] do |driver_option|
    driver_option.add_argument("--disable-back-forward-cache")
    # The login test submits the fixture password, which is in Chrome's breached
    # password list. Leak detection then opens a browser dialog a few seconds
    # later, and while it is up the tab ignores clicks, so whichever test runs
    # next loses its clicks without any error.
    driver_option.add_preference("profile.password_manager_leak_detection", false)
    driver_option.add_argument("--disable-dev-shm-usage") if ENV["CI"]
  end

  setup do
    # Generous retry budget: the suite runs single-process against one headless
    # Chrome, so assertions race rendering when the machine is loaded (tests pass
    # in isolation but flake in the full run). A higher ceiling only costs time on
    # genuine failures; passing assertions still return as soon as they match.
    Capybara.default_max_wait_time = ENV["CI"] ? 10 : 5
  end

  private

  def visit(...)
    super
    wait_for_page_ready
  end

  # Wait until the page's importmap-loaded JS is interactive before a test touches
  # it. visit() returns once the HTML is parsed, but Turbo and the Stimulus
  # controllers load as separate async module requests afterwards — clicking a
  # link or firing a Stimulus action before they're wired up is the root cause of
  # this suite's historical flakiness.
  #
  # We poll for: document fully loaded, Turbo's session started, Stimulus
  # present, and every on-page controller connected. A transient JavascriptError
  # (JS context torn down mid-navigation) means "not ready yet" and is retried
  # per-poll — it must never abandon the whole wait, which is exactly the bug
  # that let tests race ahead. The 15s cap is headroom for slow CI loads; the
  # common case exits in well under a second. A page stuck past it goes on, and
  # the test's assertions surface the real failure.
  #
  # The cap is a deadline checked between polls, not Timeout.timeout: a timeout
  # that fires inside a Selenium call leaves its response unread, and every
  # later command then reads the previous command's answer.
  #
  # Turbo's session, not just the global: window.Turbo is assigned before
  # start() runs, and start() is what installs the click and submit listeners.
  # Waiting on the global alone let a click reach a page Turbo was not yet
  # intercepting, so a button_to submitted natively and its turbo_confirm dialog
  # never opened.
  def wait_for_page_ready(cap: 15)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + cap
    sleep 0.05 until page_ready? || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
  end

  # A page without an importmap, like the public payment pages, loads no
  # JavaScript and is ready once the document is.
  def page_ready?
    page.evaluate_script(<<~JS)
      document.readyState === 'complete' && (
        !document.querySelector('script[type="importmap"]') || (
          window.Turbo?.session?.started === true &&
          typeof window.Stimulus !== 'undefined' &&
          [...document.querySelectorAll('[data-controller]')].every(el =>
            el.dataset.controller.split(' ').every(id =>
              window.Stimulus.getControllerForElementAndIdentifier(el, id)
            )
          )
        )
      )
    JS
  rescue Selenium::WebDriver::Error::JavascriptError
    false
  end

  # Set session cookie directly — avoids flaky form interactions with Turbo Drive.
  # Every test calls visit() after sign_in, so we only need the cookie set.
  def sign_in
    session = users(:daniel).sessions.create! user_agent: "System Test", ip_address: "127.0.0.1"

    cookie_jar = ActionDispatch::TestRequest.create.cookie_jar
    cookie_jar.signed[:session_id] = session.id

    # Call page.visit directly to bypass wait_for_stimulus on this throwaway page.
    page.visit new_session_path

    page.driver.browser.manage.add_cookie(
      name: "session_id",
      value: cookie_jar[:session_id],
      path: "/"
    )
  end
end
