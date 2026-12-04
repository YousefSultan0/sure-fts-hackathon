# A person's zakat preferences. Zakat is owed by an individual, so this
# belongs to a user rather than to the family.
class ZakatProfile < ApplicationRecord
  NISAB_BASES = %w[silver gold].freeze
  MADHHABS = %w[shafii].freeze

  belongs_to :user

  validates :nisab_basis, inclusion: { in: NISAB_BASES }
  validates :madhhab, inclusion: { in: MADHHABS }
  validates :currency, presence: true
  validates :gold_price_per_gram, :silver_price_per_gram, numericality: { greater_than: 0 }, allow_nil: true
  validates :hawl_start_override, comparison: { less_than_or_equal_to: -> { Date.current } }, allow_nil: true

  def rules
    Zakat::Rules.for(madhhab)
  end
end
