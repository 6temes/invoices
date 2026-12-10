require "application_system_test_case"

class PageReadinessTest < ApplicationSystemTestCase
  test "a page that loads no JavaScript is ready once it has loaded" do
    page.visit rails_health_check_path

    assert page_ready?
  end
end
