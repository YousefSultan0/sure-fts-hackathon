# Money paid as zakat. It counts toward the zakat year whose hawl completes
# on `hawl_due_on`, whether it was paid early (before that day, ta'jil) or
# after; the statement link is optional and only records where it was entered.
class ZakatPayment < ApplicationRecord
  belongs_to :user
  belongs_to :statement, class_name: "ZakatStatement", foreign_key: :zakat_statement_id, inverse_of: :payments, optional: true

  validates :amount, numericality: { greater_than: 0 }
  validates :paid_on, :hawl_due_on, presence: true

  scope :chronological, -> { order(:paid_on, :created_at) }
  scope :for_hawl, ->(due_on) { where(hawl_due_on: due_on) }

  def early?
    paid_on < hawl_due_on
  end
end
