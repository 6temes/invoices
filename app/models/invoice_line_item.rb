class InvoiceLineItem < ApplicationRecord
  belongs_to :invoice
  has_many :extra_hours, dependent: :restrict_with_error

  enum :origin, %w[extra_hours manual retainer].index_by(&:itself)

  attr_readonly :invoice_id

  validates :item_type, presence: true
  validates :description, presence: true
  validates :quantity, presence: true, numericality: { greater_than: 0 }
  validates :unit_price, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :amount, presence: true
  validate :frozen_once_issued, if: :has_changes_to_save?

  before_validation :calculate_amount
  before_destroy :prevent_destroy_once_issued

  private

  # A missing invoice is belongs_to's error to report.
  def frozen_once_issued
    return if invoice.nil? || invoice.draft?

    errors.add :base, "cannot change a line item of a #{invoice.status} invoice"
  end

  # Deleting an invoice deletes its line items; this only stops one being removed from an invoice that stays.
  def prevent_destroy_once_issued
    return if invoice.draft? || destroyed_by_association

    errors.add :base, "cannot delete a line item of a #{invoice.status} invoice"
    throw :abort
  end

  def calculate_amount
    return unless quantity && unit_price

    self.amount = (quantity * unit_price).floor
  end
end
