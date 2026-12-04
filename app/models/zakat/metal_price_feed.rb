# Free, keyless gold (XAU) and silver (XAG) prices for the zakat nisab.
#
#   Zakat::MetalPriceFeed.new.daily(Date.current, currencies: %w[USD EGP])
#   # => { "XAU" => { "USD" => 3735.45, "EGP" => 201063.42 }, "XAG" => {...} }  (per troy ounce)
#
#   Zakat::MetalPriceFeed.new.live("XAU", "USD")  # => 3790.09 (spot, per troy ounce)
#
# Sources:
# - Daily and historical: fawazahmed0/exchange-api (CC0 data, no key, no
#   rate limit, 150+ currencies plus XAU/XAG, one JSON file per date, updated
#   once a day). Served from the jsDelivr CDN, with Cloudflare Pages as the
#   project's documented fallback host.
# - Live spot for today: gold-api.com (no key; returns the spot price in the
#   requested currency).
class Zakat::MetalPriceFeed
  METALS = %w[XAU XAG].freeze
  DAILY_HOSTS = [
    ->(stamp) { "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@#{stamp}/v1/currencies/usd.min.json" },
    ->(stamp) { "https://#{stamp}.currency-api.pages.dev/v1/currencies/usd.min.json" }
  ].freeze
  LIVE_URL = "https://api.gold-api.com/price/%<metal>s/%<currency>s".freeze

  Error = Class.new(StandardError)

  def initialize(timeout: 4)
    @timeout = timeout
  end

  # Prices on a date (per troy ounce, in each currency), derived from the
  # USD file: XAU->C = (C per USD) / (XAU per USD). Pass :latest for the
  # newest file. Returns [date, { "XAU" => {...}, "XAG" => {...} }].
  def daily(date, currencies:)
    stamp = date == :latest ? "latest" : date.iso8601
    body = fetch_json(DAILY_HOSTS.map { |host| host.call(stamp) })
    usd = body.fetch("usd")
    file_date = Date.iso8601(body.fetch("date"))

    prices = METALS.to_h do |metal|
      per_usd = usd[metal.downcase].to_d
      raise Error, "no #{metal} in #{stamp}" unless per_usd.positive?

      [ metal, currencies.to_h do |currency|
        per_currency = currency == "USD" ? BigDecimal("1") : usd[currency.downcase].to_d
        [ currency, per_currency.positive? ? (per_currency / per_usd) : nil ]
      end.compact ]
    end

    [ file_date, prices ]
  end

  # Live spot price per troy ounce, or nil if the service is unavailable.
  def live(metal, currency)
    body = fetch_json([ format(LIVE_URL, metal: metal, currency: currency) ])
    price = body["price"].to_d
    price.positive? ? price : nil
  rescue Error
    nil
  end

  private
    def fetch_json(urls)
      errors = []
      urls.each do |url|
        response = connection.get(url)
        return JSON.parse(response.body) if response.success?

        errors << "#{url}: HTTP #{response.status}"
      rescue Faraday::Error, JSON::ParserError => e
        errors << "#{url}: #{e.class}"
      end
      raise Error, errors.join("; ")
    end

    def connection
      @connection ||= Faraday.new do |f|
        f.options.timeout = @timeout
        f.options.open_timeout = @timeout
        f.headers["Accept"] = "application/json"
      end
    end
end
