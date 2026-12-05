# A person's zakat preferences. Zakat is owed by an individual, so this
# belongs to a user rather than to the family.
class ZakatProfile < ApplicationRecord
  # silver / gold: that metal sets the nisab for money. lower: whichever of
  # the two is lower that day (ZATCA, the Saudi Permanent Committee).
  NISAB_BASES = %w[silver gold lower].freeze
  # Grams of pure metal in the nisab. The difference is only in how much the
  # historical dinar and dirham weighed; the ruling is the same.
  NISAB_STANDARDS = {
    "standard" => { gold: BigDecimal("85"), silver: BigDecimal("595") },      # Qaradawi, AAOIFI, ZATCA
    "tola" => { gold: BigDecimal("87.48"), silver: BigDecimal("612.36") }    # South Asian tola; NZF
  }.freeze
  MADHHABS = %w[shafii].freeze

  belongs_to :user

  validates :nisab_basis, inclusion: { in: NISAB_BASES }
  validates :nisab_standard, inclusion: { in: NISAB_STANDARDS.keys }
  validates :madhhab, inclusion: { in: MADHHABS }
  validates :currency, presence: true
  validates :gold_price_per_gram, :silver_price_per_gram, numericality: { greater_than: 0 }, allow_nil: true
  validates :hawl_start_override, comparison: { less_than_or_equal_to: -> { Date.current } }, allow_nil: true

  def rules
    Zakat::Rules.for(madhhab)
  end

  # { gold: 85, silver: 595 } or the tola equivalent.
  def nisab_grams
    NISAB_STANDARDS.fetch(nisab_standard)
  end
end
