# A finalized yearly zakat calculation. It stores everything it was computed
# from (prices, rates, line items) so the figure can be audited later even
# after balances or prices change.
class ZakatStatement < ApplicationRecord
  belongs_to :user
  has_many :payments, class_name: "ZakatPayment", dependent: :destroy

  validates :zakat_date, :hijri_year, :currency, :madhhab, :finalized_at, presence: true
  validates :hijri_year, uniqueness: { scope: :user_id }

  scope :recent, -> { order(zakat_date: :desc) }

  # Freezes a Zakat::Calculator::Result into a statement.
  def self.record!(user:, result:)
    create!(
      user: user,
      madhhab: result.madhhab,
      zakat_date: result.as_of,
      hijri_year: Zakat::Hijri.from_date(result.as_of).year,
      currency: result.currency,
      zakatable_amount: result.zakatable_amount,
      due_amount: result.total_due,
      advance_amount: result.total_advance,
      purification_amount: result.purification[:total],
      details: result.to_details,
      finalized_at: Time.current
    )
  end

  def total_to_pay
    due_amount + advance_amount
  end

  def paid_amount
    payments.select(&:persisted?).sum(BigDecimal("0"), &:amount)
  end

  def remaining_amount
    [ total_to_pay - paid_amount, 0 ].max
  end

  def paid_in_full?
    remaining_amount.zero?
  end

  def money(amount)
    Money.new(amount, currency)
  end
end
