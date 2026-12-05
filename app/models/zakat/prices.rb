# Dated conversion rates for one zakat calculation: currency exchange rates
# and gold/silver prices per gram, both in the calculation currency.
#
# Gold and silver are read from the exchange_rates table as the ISO 4217
# metal codes XAU and XAG (one troy ounce each), so any provider that stores
# them gives the feature a price history for free. A manual price on the
# zakat profile always wins.
#
# Rates for the whole window are loaded in one query and carried forward
# day by day, so walking a year of balances does not query per day.
class Zakat::Prices
  TROY_OUNCE_GRAMS = BigDecimal("31.1034768")
  METALS = { gold: "XAU", silver: "XAG" }.freeze

  attr_reader :currency

  def initialize(currency:, profile:, from:, to:, currencies: [])
    @currency = currency
    @profile = profile
    @from = from
    @to = to
    @series = load_series((currencies + METALS.values).uniq - [ currency ])
    @fetched = {}
  end

  # Multiplier converting an amount in `from_currency` to the calculation
  # currency on `date`; nil when no rate is known at all.
  def fx(from_currency, date)
    return BigDecimal("1") if from_currency == currency

    rate_on(from_currency, date)
  end

  def per_gram(metal, date)
    manual = manual_price(metal)
    return manual if manual

    ounce = rate_on(METALS.fetch(metal), date)
    ounce && (ounce / TROY_OUNCE_GRAMS)
  end

  def source(metal)
    return :manual if manual_price(metal)

    per_gram(metal, @to) ? :market : :missing
  end

  # The date of the stored price used for `date` (prices carry forward).
  def rate_date(metal, date)
    return nil if manual_price(metal)

    rows = @series[METALS.fetch(metal)]
    return nil if rows.blank?

    (row_on_or_before(rows, date) || rows.first).first
  end

  private
    def manual_price(metal)
      value = metal == :gold ? @profile.gold_price_per_gram : @profile.silver_price_per_gram
      value.presence&.to_d
    end

    def load_series(codes)
      return {} if codes.empty?

      ExchangeRate.where(from_currency: codes, to_currency: currency)
                  .where("rate > 0")
                  .where(date: (@from - 30.days)..@to)
                  .order(:date)
                  .pluck(:from_currency, :date, :rate)
                  .group_by(&:first)
                  .transform_values { |rows| rows.map { |_, date, rate| [ date, rate.to_d ] } }
    end

    # Latest rate on or before the date; else the earliest after it. With no
    # rate in the window at all, the latest stored (or freshly fetched) rate
    # is used for every date, since an approximate rate beats none.
    def rate_on(code, date)
      rows = @series[code]
      if rows.present?
        before = row_on_or_before(rows, date)
        return before ? before.last : rows.first.last
      end

      @fetched.fetch(code) { @fetched[code] = fallback_rate(code) }
    end

    # rows are sorted by date; called once per day of the hawl walk.
    def row_on_or_before(rows, date)
      after = rows.bsearch_index { |row_date, _| row_date > date }
      return rows.last if after.nil?

      after.zero? ? nil : rows[after - 1]
    end

    def fallback_rate(code)
      stored = ExchangeRate.find_stored_rate(from: code, to: currency, date: @to)
      return stored.rate.to_d if stored

      fetched = ExchangeRate.find_or_fetch_rate(from: code, to: currency, date: @to)
      fetched&.rate&.to_d
    rescue StandardError => e
      Rails.logger.warn("[Zakat::Prices] no #{code}/#{currency} rate: #{e.class}: #{e.message}")
      nil
    end
end
