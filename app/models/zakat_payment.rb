class ZakatPayment < ApplicationRecord
  belongs_to :statement, class_name: "ZakatStatement", foreign_key: :zakat_statement_id, inverse_of: :payments

  validates :amount, numericality: { greater_than: 0 }
  validates :paid_on, presence: true

  scope :chronological, -> { order(:paid_on, :created_at) }
end
