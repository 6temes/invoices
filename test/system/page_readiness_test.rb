require "application_system_test_case"

class PageReadinessTest < ApplicationSystemTestCase
  test "a page that loads no JavaScript is ready once it has loaded" do
    page.visit rails_health_check_path

    assert page_ready?
  end

  test "the browser session stays in step after a page runs out its wait" do
    page.visit rails_health_check_path
    # Each check spends its time inside the browser, so the cap runs out during one.
    define_singleton_method(:page_ready?) { page.evaluate_async_script "setTimeout(arguments[0], 700, false)" }

    wait_for_page_ready cap: 1

    assert_equal 2, page.evaluate_script("1 + 1")
  end
end
