require "application_system_test_case"

class TaxExportsSystemTest < ApplicationSystemTestCase
  setup do
    sign_in
  end

  test "show page renders year selector and summary cards" do
    visit tax_export_path
    assert_text "Tax Export"
    assert_selector "select[name=year]"
    assert_selector ".summary-card", minimum: 3
    assert_text "Per-Client Breakdown"
    assert_link "Download CSV"
    assert_link "Download ZIP (PDFs + UBL XML)"
  end

  test "choosing a year loads that year's invoices" do
    invoices(:acme_january).update_columns(issue_date: Date.new(2025, 2, 1))

    visit tax_export_path(year: 2026)
    assert_link "#146"
    assert_no_link "#145"

    select "2025", from: "year"

    assert_link "#145"
    assert_no_link "#146"
    assert_current_path tax_export_path(year: 2025)
  end
end
