# Decides how an account takes part in the zakat calculation.
#
# Every account resolves to a *purpose* (what the user holds it for), and the
# purpose to a *pool*:
#   :money    — cash, investments, crypto, trade goods, expected debts owed
#               to the user. Assessed together against the chosen nisab, and
#               the only pool whose hawl is checked from balance history.
#   :gold     — gold bullion and stored gold jewelry, against 85 g of pure gold.
#   :silver   — silver bullion, coins and stored silver, against 595 g of silver.
#   :exempt   — personal-use property, rented buildings, worn jewelry.
#   :excluded — left out until something changes (locked retirement money,
#               doubtful debts, accounts the user excludes).
#   :liability — debts the user owes. Listed; deducted only if the rules say so.
class Zakat::Classifier
  PURPOSES = %w[
    cash trading long_term retirement_locked retirement_accessible
    personal_use rental resale
    gold_bullion silver_bullion jewelry_worn jewelry_stored
    receivable_expected receivable_doubtful
    exclude debt
  ].freeze

  # Share of market value that counts. long_term uses the National Zakat
  # Foundation's 25% proxy for the company's zakatable assets (contemporary,
  # not a madhhab rule).
  VALUE_FACTORS = Hash.new(BigDecimal("1")).merge("long_term" => BigDecimal("0.25")).freeze

  POOL_BY_PURPOSE = {
    "cash" => :money, "trading" => :money, "long_term" => :money,
    "retirement_accessible" => :money, "resale" => :money, "receivable_expected" => :money,
    "gold_bullion" => :gold, "silver_bullion" => :silver,
    "jewelry_stored" => :gold, "jewelry_worn" => :exempt,
    "personal_use" => :exempt, "rental" => :exempt,
    "retirement_locked" => :excluded, "receivable_doubtful" => :excluded, "exclude" => :excluded,
    "debt" => :liability
  }.freeze

  RESIDENCE_SUBTYPES = %w[single_family_home multi_family_home condominium townhouse apartment second_home].freeze
  RENTAL_SUBTYPES = %w[investment_property commercial].freeze
  GOLD_INVESTMENT_SUBTYPES = %w[gold gold_etf gold_mf sgb].freeze

  class << self
    # The purposes the user may pick for this account.
    def purposes_for(account)
      case account.accountable_type
      when "Depository" then %w[cash exclude]
      when "Investment"
        if retirement?(account)
          %w[retirement_locked retirement_accessible]
        elsif GOLD_INVESTMENT_SUBTYPES.include?(account.subtype)
          %w[gold_bullion exclude]
        else
          %w[trading long_term exclude]
        end
      when "Crypto" then %w[cash exclude]
      when "Property" then %w[personal_use rental resale]
      when "Vehicle" then %w[personal_use resale]
      when "OtherAsset"
        %w[exclude cash resale gold_bullion silver_bullion jewelry_stored jewelry_worn receivable_expected receivable_doubtful]
      else %w[debt]
      end
    end

    def default_purpose_for(account)
      case account.accountable_type
      when "Depository", "Crypto" then "cash"
      when "Investment"
        if retirement?(account) then "retirement_locked"
        elsif GOLD_INVESTMENT_SUBTYPES.include?(account.subtype) then "gold_bullion"
        else "trading"
        end
      when "Property"
        RENTAL_SUBTYPES.include?(account.subtype) ? "rental" : "personal_use"
      when "Vehicle" then "personal_use"
      when "OtherAsset" then "exclude"
      else "debt"
      end
    end

    # Accounts whose default needs the user's eye: an "other asset" could be
    # anything, so the review wizard flags it until a purpose is saved.
    def needs_review?(account, setting)
      setting.nil? && account.accountable_type == "OtherAsset"
    end

    def retirement?(account)
      return false unless account.accountable_type == "Investment"

      Investment::SUBTYPES.dig(account.subtype, :tax_treatment) == :tax_deferred ||
        account.subtype.in?(%w[roth_401k roth_ira lisa pension retirement epf nps ppf apy])
    end
  end

  attr_reader :account, :setting

  def initialize(account, setting: account.zakat_setting)
    @account = account
    @setting = setting
  end

  def purpose
    setting&.purpose.presence || self.class.default_purpose_for(account)
  end

  def pool
    POOL_BY_PURPOSE.fetch(purpose)
  end

  # True when the user chose to leave this account out.
  def left_out?
    purpose == "exclude" && self.class.default_purpose_for(account) != "exclude"
  end

  # The pool the account belongs to by default, before being left out.
  def home_pool
    POOL_BY_PURPOSE.fetch(self.class.default_purpose_for(account))
  end

  def value_factor
    VALUE_FACTORS[purpose]
  end

  # Pure metal weight, when the user gave grams. Otherwise nil, and the
  # account value is converted to grams at the market price.
  def pure_grams
    return nil unless setting&.metal_grams.present?

    setting.metal_grams * (setting.metal_purity || BigDecimal("1"))
  end

  def needs_review?
    self.class.needs_review?(account, setting)
  end
end
