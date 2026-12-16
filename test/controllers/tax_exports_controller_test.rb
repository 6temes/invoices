require "test_helper"

class TaxExportsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:daniel)
  end

  test "show renders tax export page" do
    get tax_export_path
    assert_response :success
  end

  test "show with year parameter" do
    get tax_export_path(year: 2025)
    assert_response :success
  end

  test "csv downloads CSV file" do
    get csv_tax_export_path(year: 2025)
    assert_response :success
    assert_equal "text/csv", response.media_type
  end

  test "zip downloads ZIP file" do
    get zip_tax_export_path(year: 2025)
    assert_response :success
    assert_equal "application/zip", response.media_type
  end

  test "csv contains correct headers and invoice data" do
    get csv_tax_export_path(year: 2025)
    assert_response :success

    lines = response.body.lines
    headers = lines.first.strip.split(",")
    assert_includes headers, "invoice_number"
    assert_includes headers, "client_name"
    assert_includes headers, "total"
    assert_includes headers, "status"
  end

  test "csv lists the year's issued invoices and leaves out drafts" do
    get csv_tax_export_path(year: 2026)

    numbers = CSV.parse(response.body, headers: true).pluck("invoice_number")
    assert_equal %w[ 145 146 ], numbers.sort
  end

  test "csv writes a client name that a spreadsheet would run as a formula as text" do
    formula = '=HYPERLINK("https://example.com","x")'
    [ formula, "+1", "-1", "@SUM(A1)", "\tTab", "\rReturn", "\nNewline", " =1+1",
      "＝1+1", "＋1", "－1", "＠SUM(A1)" ].each do |name|
      clients(:acme).update_columns(name:)

      assert_equal "'#{name}", csv_row(2026, "145")["client_name"]
    end
  end

  test "csv writes ordinary client names, amounts and dates unchanged" do
    clients(:acme).update_columns name: "A=B Corp."
    invoices(:acme_january).update_columns tax_amount: -10_000

    row = csv_row(2026, "145")

    assert_equal "A=B Corp.", row["client_name"]
    assert_equal "桜テクノロジー株式会社", csv_row(2026, "146")["client_name"]
    assert_equal %w[ 100000 -10000 110000 2026-02-01 2026-02-15 ],
      row.values_at("subtotal", "tax_amount", "total", "issue_date", "paid_on")
  end

  test "requires authentication" do
    sign_out
    get tax_export_path
    assert_redirected_to new_session_path
  end

  private
    def csv_row(year, invoice_number)
      get csv_tax_export_path(year:)
      CSV.parse(response.body, headers: true).find { it["invoice_number"] == invoice_number }
    end
end
