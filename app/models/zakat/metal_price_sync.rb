# Stores gold and silver prices in Sure's exchange_rates table (XAU/XAG ->
# currency, per troy ounce), which is where Zakat::Prices reads them. So the
# nisab, gold values and the zakat-year chart all follow live prices with no
# other changes, and a manual price on the profile still wins.
#
#   Zakat::MetalPriceSync.new(currencies: %w[USD]).run
#
# Today: the live spot price (gold-api.com) when available, else the newest
# daily file. History: one daily file per week across two lunar years (plus
# every day of the last 30), fetched only for dates not stored yet. Prices are
# carried forward between stored dates, so weekly points are enough for the
# nisab line.
class Zakat::MetalPriceSync
  HISTORY_DAYS = Zakat::Rules::Shafii::HAWL_DAYS * 2
  RECENT_DAYS = 30
  MAX_FETCHES_PER_RUN = 40
  # A stored price this recent is fresh enough for a page: the daily file
  # is usually dated the day before, and the daily job keeps it current.
  FRESH_DAYS = 2
  # After a failed fetch, pages wait this long before trying again, so a
  # feed outage does not slow every page view.
  RETRY_AFTER = 15.minutes

  def self.currencies_in_use
    ZakatProfile.distinct.pluck(:currency).presence || [ "USD" ]
  end

  # Makes sure a recent price exists before a page shows the nisab: a quick
  # fetch of the latest prices only (history is left to the daily job).
  # Never raises; a page without fresh prices still shows the last stored ones.
  def self.ensure_fresh!(profile)
    return if profile.gold_price_per_gram.present? && profile.silver_price_per_gram.present?
    return if ExchangeRate.where(from_currency: "XAU", to_currency: profile.currency)
                          .where(date: (Date.current - FRESH_DAYS)..).exists?

    failed_key = "zakat-metal-prices-failed:#{profile.currency}"
    return if Rails.cache.read(failed_key)

    written = new(currencies: [ profile.currency ], backfill: false).run
    Rails.cache.write(failed_key, true, expires_in: RETRY_AFTER) if written.zero?
    written
  rescue StandardError => e
    Rails.logger.warn("[Zakat::MetalPriceSync] ensure_fresh! failed: #{e.class}: #{e.message}")
    nil
  end

  def initialize(currencies:, today: Date.current, feed: Zakat::MetalPriceFeed.new, backfill: true)
    @currencies = currencies.map(&:upcase).uniq
    @today = today
    @feed = feed
    @backfill = backfill
  end

  # Returns the number of rate rows written.
  def run
    rows = latest_rows
    rows.concat(history_rows) if @backfill
    store(rows)
  end

  private
    def latest_rows
      date, prices = @feed.daily(:latest, currencies: @currencies)
      rows = rows_for(date, prices)

      # Fresher intraday spot for today, where the live service answers.
      Zakat::MetalPriceFeed::METALS.each do |metal|
        @currencies.each do |currency|
          price = @feed.live(metal, currency)
          rows << row(metal, currency, @today, price) if price
        end
      end
      rows
    rescue Zakat::MetalPriceFeed::Error => e
      Rails.logger.warn("[Zakat::MetalPriceSync] latest prices unavailable: #{e.message}")
      []
    end

    def history_rows
      missing_dates.first(MAX_FETCHES_PER_RUN).flat_map do |date|
        file_date, prices = @feed.daily(date, currencies: @currencies)
        rows_for(file_date, prices)
      rescue Zakat::MetalPriceFeed::Error => e
        Rails.logger.warn("[Zakat::MetalPriceSync] #{date}: #{e.message}")
        []
      end
    end

    # Weekly across two lunar years, daily for the last month; newest first so
    # a capped run fills the dates that matter most.
    def missing_dates
      wanted = ((@today - HISTORY_DAYS)..(@today - 1)).select do |date|
        (@today - date) <= RECENT_DAYS || date.wday == 0
      end
      stored = ExchangeRate.where(from_currency: "XAU", to_currency: @currencies.first, date: wanted).pluck(:date).to_set
      (wanted.to_set - stored).sort.reverse
    end

    def rows_for(date, prices)
      prices.flat_map do |metal, by_currency|
        by_currency.map { |currency, rate| row(metal, currency, date, rate) }
      end
    end

    def row(metal, currency, date, rate)
      { from_currency: metal, to_currency: currency, date: date, rate: rate.round(10) }
    end

    def store(rows)
      rows = rows.select { |r| ExchangeRate.valid_rate?(r[:rate]) }
                 .reverse.uniq { |r| r.values_at(:from_currency, :to_currency, :date) }
      return 0 if rows.empty?

      ExchangeRate.upsert_all(rows, unique_by: %i[from_currency to_currency date])
      rows.size
    end
end
