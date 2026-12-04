# Computes one person's zakat on a date, under their profile's madhhab.
#
#   result = Zakat::Calculator.new(user: Current.user).call
#   result.total_due      # due now, on money held a full year + metals
#   result.total_advance  # recommended early payment on newer money
#
# Steps: classify each account by purpose → value it on the date → split it
# into the money, gold and silver pools → check each pool's nisab → check the
# money pool's hawl from balance history → apply the rate. Interest found in
# the year is reported separately for purification, never as zakat.
class Zakat::Calculator
  INTEREST_PATTERNS = [ "%interest%", "%فائد%", "%فوائد%" ].freeze

  attr_reader :user, :profile, :as_of

  def initialize(user:, profile: user.zakat_profile, as_of: Date.current)
    @user = user
    @profile = profile
    @as_of = as_of
  end

  def rules
    profile.rules
  end

  def accounts
    @accounts ||= user.family.accounts.visible
                      .where(owner_id: user.id)
                      .includes(:zakat_setting)
                      .order(:accountable_type, :name)
                      .to_a
  end

  def call
    classifiers = accounts.map { |account| Zakat::Classifier.new(account) }
    prices = Zakat::Prices.new(currency: currency, profile: profile, from: as_of - (rules::HAWL_DAYS * 2),
                               to: as_of, currencies: accounts.map(&:currency))
    money_holdings = classifiers.select { |c| c.pool == :money }.map { |c| [ c.account, c.value_factor ] }
    tracker = Zakat::HawlTracker.new(holdings: money_holdings, prices: prices, rules: rules,
                                     nisab_basis: profile.nisab_basis, as_of: as_of,
                                     start_override: profile.hawl_start_override)

    items = classifiers.map { |c| line_item(c, prices, tracker.values_on_as_of) }
    hawl = tracker.status
    Result.new(
      as_of: as_of, currency: currency, madhhab: rules.name_key, nisab_basis: profile.nisab_basis,
      rules: rules, prices: price_summary(prices), line_items: items, hawl: hawl,
      purification: purification(prices), paid: paid_toward(hawl)
    )
  end

  private
    def currency
      profile.currency
    end

    # Payments already made toward this zakat year, early ones included.
    def paid_toward(hawl)
      return BigDecimal("0") unless hawl.completes_on

      user.zakat_payments.for_hawl(hawl.completes_on).where(paid_on: ..as_of).sum(:amount).to_d
    end

    def line_item(classifier, prices, balances_on_date)
      account = classifier.account
      amount, item_currency = balances_on_date[account.id] || [ account.balance.to_d, account.currency ]
      rate = prices.fx(item_currency, as_of)
      value = rate && (amount * rate)
      pool = classifier.pool

      grams = if pool.in?(%i[gold silver])
        classifier.pure_grams || begin
          price = prices.per_gram(pool, as_of)
          price && value && (value / price)
        end
      end

      {
        account: account,
        purpose: classifier.purpose,
        pool: pool,
        home_pool: classifier.home_pool,
        left_out: classifier.left_out?,
        needs_review: classifier.needs_review?,
        value: value,
        counted_value: value && pool == :money ? value * classifier.value_factor : nil,
        grams: grams,
        missing_rate: value.nil?
      }
    end

    def price_summary(prices)
      {
        gold_per_gram: prices.per_gram(:gold, as_of),
        silver_per_gram: prices.per_gram(:silver, as_of),
        gold_source: prices.source(:gold),
        silver_source: prices.source(:silver),
        prices_as_of: prices.rate_date(:gold, as_of)
      }
    end

    def purification(prices)
      ids = accounts.select { |a| a.classification == "asset" }.map(&:id)
      return { total: BigDecimal("0"), entries: [] } if ids.empty?

      entries = Entry.joins("INNER JOIN transactions ON transactions.id = entries.entryable_id AND entries.entryable_type = 'Transaction'")
                     .joins("LEFT JOIN categories ON categories.id = transactions.category_id")
                     .where(account_id: ids, excluded: false, date: (as_of - rules::HAWL_DAYS)..as_of)
                     .where("entries.amount < 0")
                     .where(interest_condition)
                     .order(date: :desc)
                     .to_a

      converted = entries.filter_map do |entry|
        rate = prices.fx(entry.currency, entry.date)
        rate && { entry: entry, amount: entry.amount.abs * rate }
      end
      { total: converted.sum(BigDecimal("0")) { |row| row[:amount] }, entries: converted }
    end

    def interest_condition
      clauses = INTEREST_PATTERNS.flat_map { [ "entries.name ILIKE ?", "categories.name ILIKE ?" ] }
      [ clauses.join(" OR "), *INTEREST_PATTERNS.flat_map { |pattern| [ pattern, pattern ] } ]
    end

    # Everything the calculation produced, with the rule outcomes applied.
    class Result
      attr_reader :as_of, :currency, :madhhab, :nisab_basis, :prices, :line_items, :hawl, :purification, :paid

      def initialize(as_of:, currency:, madhhab:, nisab_basis:, rules:, prices:, line_items:, hawl:, purification:, paid: BigDecimal("0"))
        @as_of = as_of
        @currency = currency
        @madhhab = madhhab
        @nisab_basis = nisab_basis
        @rules = rules
        @prices = prices
        @line_items = line_items
        @hawl = hawl
        @purification = purification
        @paid = paid
      end

      def rate
        @rules::RATE
      end

      def hawl_days
        @rules::HAWL_DAYS
      end

      def nisab_grams
        nisab_basis == "gold" ? @rules::GOLD_NISAB_GRAMS : @rules::SILVER_NISAB_GRAMS
      end

      def nisab_amount
        price = nisab_basis == "gold" ? prices[:gold_per_gram] : prices[:silver_per_gram]
        price && (nisab_grams * price)
      end

      # Prices or rates are missing, so a total would understate what is due.
      def incomplete?
        nisab_amount.nil? || line_items.any? { |item| item[:missing_rate] && item[:pool] != :exempt && item[:pool] != :excluded } ||
          (metal_grams(:gold).positive? && prices[:gold_per_gram].nil?) ||
          (metal_grams(:silver).positive? && prices[:silver_per_gram].nil?)
      end

      def items_in(pool)
        line_items.select { |item| item[:pool] == pool }
      end

      # Items to list under a pool on screen. Accounts the user left out stay
      # in their usual group (shown muted) so they can be counted again.
      def display_items_in(pool)
        line_items.select { |item| (item[:left_out] ? item[:home_pool] : item[:pool]) == pool }
      end

      def needs_review_count
        line_items.count { |item| item[:needs_review] }
      end

      def debts
        items_in(:liability)
      end

      # Market value of a pool's accounts (what they are worth, before any
      # counting rule such as the long-term 25% factor).
      def pool_value(pool)
        items_in(pool).sum(BigDecimal("0")) { |item| item[:value].to_d }
      end

      # What counts toward zakat, before the nisab test: money pool plus the
      # market value of gold and silver.
      def counted_total
        money_value + metal_value(:gold) + metal_value(:silver)
      end

      def assets_total
        line_items.reject { |item| item[:pool] == :liability }.sum(BigDecimal("0")) { |item| item[:value].to_d }
      end

      def debt_total
        debts.sum(BigDecimal("0")) { |item| item[:value].to_d }
      end

      def deductible_debts
        @rules.deduct_debts? ? debt_total : BigDecimal("0")
      end

      # ---- money pool -------------------------------------------------
      def money_value
        gross = items_in(:money).sum(BigDecimal("0")) { |item| item[:counted_value].to_d }
        [ gross - deductible_debts, BigDecimal("0") ].max
      end

      def money_meets_nisab?
        nisab_amount.present? && money_value >= nisab_amount
      end

      # Due now: on money held the whole year (Shafi'i: newer money has its
      # own hawl). Only once the hawl is complete.
      def money_due
        return BigDecimal("0") unless money_meets_nisab? && hawl.complete?

        base = @rules.new_money_has_own_hawl? ? [ hawl.held_all_year, money_value ].min : money_value
        base * rate
      end

      # Recommended early payment (ta'jil) on money that has not yet been
      # held a full year, so the whole balance is settled on one date.
      def money_advance
        return BigDecimal("0") unless money_meets_nisab? && hawl.complete?

        money_value * rate - money_due
      end

      # While the hawl is still running: what would be due at today's value.
      def money_estimate
        money_meets_nisab? ? money_value * rate : BigDecimal("0")
      end

      # ---- gold and silver pools --------------------------------------
      def metal_grams(metal)
        items_in(metal).sum(BigDecimal("0")) { |item| item[:grams].to_d }
      end

      def metal_nisab_grams(metal)
        metal == :gold ? @rules::GOLD_NISAB_GRAMS : @rules::SILVER_NISAB_GRAMS
      end

      def metal_meets_nisab?(metal)
        metal_grams(metal) >= metal_nisab_grams(metal)
      end

      def metal_value(metal)
        price = prices[:"#{metal}_per_gram"]
        price ? metal_grams(metal) * price : BigDecimal("0")
      end

      # Metals are entered by hand, so their year cannot be read from
      # history: the review wizard asks the user to confirm a full year.
      def metal_due(metal)
        metal_meets_nisab?(metal) ? metal_value(metal) * rate : BigDecimal("0")
      end

      # ---- totals ------------------------------------------------------
      def total_due
        money_due + metal_due(:gold) + metal_due(:silver)
      end

      def total_advance
        money_advance
      end

      # This zakat year's amount at today's values: once the hawl is complete,
      # what is due plus the recommended advance on newer money; before that,
      # the estimate. It moves with balances and gold/silver prices, which is
      # why early payments are compared against it rather than a fixed figure.
      def year_total
        hawl.complete? ? total_due + total_advance : money_estimate + total_due
      end

      def remaining
        [ year_total - paid, BigDecimal("0") ].max
      end

      # Paid more than this year's amount (e.g. paid early, then wealth or
      # the gold price fell): the extra counts as voluntary charity.
      def overpaid
        [ paid - year_total, BigDecimal("0") ].max
      end

      def paid_early?
        paid.positive? && !hawl.complete?
      end

      def zakatable_amount
        (money_meets_nisab? ? money_value : 0) +
          (metal_meets_nisab?(:gold) ? metal_value(:gold) : 0) +
          (metal_meets_nisab?(:silver) ? metal_value(:silver) : 0)
      end

      def money(amount)
        Money.new(amount || 0, currency)
      end

      # A JSON-safe snapshot for ZakatStatement#details.
      def to_details
        {
          "nisab_basis" => nisab_basis,
          "nisab_grams" => nisab_grams.to_s,
          "nisab_amount" => nisab_amount&.round(4)&.to_s,
          "prices" => prices.transform_keys(&:to_s).transform_values { |v| v.is_a?(BigDecimal) ? v.round(6).to_s : v.to_s },
          "hawl" => {
            "state" => hawl.state.to_s,
            "started_on" => hawl.started_on&.iso8601,
            "completes_on" => hawl.completes_on&.iso8601,
            "held_all_year" => hawl.held_all_year&.round(4)&.to_s
          },
          "money" => { "value" => money_value.round(4).to_s, "due" => money_due.round(4).to_s, "advance" => money_advance.round(4).to_s },
          "gold" => { "grams" => metal_grams(:gold).round(4).to_s, "due" => metal_due(:gold).round(4).to_s },
          "silver" => { "grams" => metal_grams(:silver).round(4).to_s, "due" => metal_due(:silver).round(4).to_s },
          "debts" => { "total" => debt_total.round(4).to_s, "deducted" => deductible_debts.round(4).to_s },
          "line_items" => line_items.map do |item|
            {
              "account_id" => item[:account].id,
              "name" => item[:account].name,
              "purpose" => item[:purpose],
              "pool" => item[:pool].to_s,
              "value" => item[:value]&.round(4)&.to_s,
              "counted_value" => item[:counted_value]&.round(4)&.to_s,
              "grams" => item[:grams]&.round(4)&.to_s
            }
          end
        }
      end
    end
end
