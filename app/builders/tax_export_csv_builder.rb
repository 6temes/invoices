class TaxExportCsvBuilder
  HEADERS = %w[ invoice_number issue_date paid_on client_name subtotal tax_amount total status ].freeze

  # Characters that start a spreadsheet formula, in ASCII and in the full-width
  # forms Japanese input produces, plus the whitespace some importers strip
  # from in front of one.
  FORMULA_PREFIX = /\A[=+\-@＝＋－＠\t\r\n ]/

  def initialize(invoices)
    @invoices = invoices
  end

  def to_csv
    CSV.generate do |csv|
      csv << HEADERS
      @invoices.each { |invoice| csv << row(invoice).map { text_only(it) } }
    end
  end

  private

  def row(invoice)
    [
      invoice.invoice_number, invoice.issue_date, invoice.paid_on,
      invoice.client.name, invoice.subtotal, invoice.tax_amount, invoice.total, invoice.status
    ]
  end

  def text_only(value)
    value.is_a?(String) && value.match?(FORMULA_PREFIX) ? "'#{value}" : value
  end
end
