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

  # for_due_on: calculate the zakat year falling due on that date (a
  # statement's year) instead of the one the dashboard would show.
  def initialize(user:, profile: user.zakat_profile, as_of: Date.current, for_due_on: nil)
    @user = user
    @profile = profile
    @as_of = as_of
    @for_due_on = for_due_on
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
                                     nisab_basis: profile.nisab_basis, nisab_grams: profile.nisab_grams, as_of: as_of,
                                     start_override: profile.hawl_start_override)

    balances = balances_on_as_of(tracker)
    items = classifiers.map { |c| line_item(c, prices, balances) }
    shared = {
      as_of: as_of, currency: currency, madhhab: rules.name_key, nisab_basis: profile.nisab_basis,
      nisab_standard: profile.nisab_standard, nisab_grams_by_metal: profile.nisab_grams,
      rules: rules, prices: price_summary(prices), line_items: items, purification: purification(prices)
    }
    live_due_dates = [ tracker.completed_year&.completes_on, tracker.running_year.completes_on ].compact
    build = lambda do |hawl|
      Result.new(**shared, hawl: hawl, paid: paid_toward(hawl),
                           broken_year_paid: paid_toward_broken_years(live_due_dates))
    end

    return build.call(year_due_on(tracker, @for_due_on)) if @for_due_on

    # A completed year stays on screen until it is finalized or paid in
    # full; then the year now running takes its place. An unpaid year that
    # leaves the screen stays owed (Zakat::UnpaidYears).
    result = tracker.completed_year && build.call(tracker.completed_year)
    result = build.call(tracker.running_year) if result.nil? || year_closed?(result)
    result
  end

  private
    def currency
      profile.currency
    end

    # The year due on that date; when the hawl has since restarted and no
    # year falls due then, the latest completed year, else the running one.
    def year_due_on(tracker, due_on)
      years = [ tracker.completed_year, tracker.running_year ].compact
      years.find { |hawl| hawl.completes_on == due_on } || years.first
    end

    # A year the system recorded as unpaid stays on screen: the user can
    # still review and finalize it.
    def year_closed?(result)
      result.remaining.zero? || user.zakat_statements.finalized_by_user.exists?(hawl_due_on: result.hawl.completes_on)
    end

    # Each account's balance on the calculation date: the money pool's from
    # the hawl walk, the rest from balance history when the date is in the
    # past (Account#balance is today's).
    def balances_on_as_of(tracker)
      values = tracker.values_on_as_of
      return values if as_of >= Date.current

      others = accounts.map(&:id) - values.keys
      return values if others.empty?

      Balance.where(account_id: others, date: ..as_of)
             .select("DISTINCT ON (account_id) account_id, end_balance, currency")
             .order(:account_id, date: :desc)
             .to_h { |b| [ b.account_id, [ b.end_balance.to_d, b.currency ] ] }
             .merge(values)
    end

    # Early payments toward a zakat year that never completed: the due date
    # is still ahead but it is neither the completed year's nor the running
    # year's (the wealth fell below the nisab, restarting the hawl). In the
    # Shafi'i school these no longer count as zakat; they stand as voluntary
    # charity.
    def paid_toward_broken_years(live_due_dates)
      user.zakat_payments.where("hawl_due_on > ?", as_of).where.not(hawl_due_on: live_due_dates)
          .where(paid_on: ..as_of).sum(:amount).to_d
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
      holdings = holding_rows(account, prices)
      full_value = value
      cash_value = holdings.any? && full_value ? [ full_value - holdings.sum(BigDecimal("0")) { |h| h[:value] }, 0 ].max : nil

      # Holdings the user left out are taken off the account's value today.
      excluded = holdings.reject { |h| h[:included] }.sum(BigDecimal("0")) { |h| h[:value] }
      value = [ value - excluded, 0 ].max if value && excluded.positive?

      # The user's own change to the account: added, or taken off (never more
      # than the account holds).
      adjustment = amount_adjustments[account.id]
      adjusted_by = BigDecimal("0")
      adjustment_fx = adjustment && value && prices.fx(account.currency, as_of)
      if adjustment_fx
        change = adjustment.amount * adjustment_fx
        adjusted_by = change.negative? ? -[ -change, [ value, 0 ].max ].min : change
      end
      before_adjustment = value
      value += adjusted_by if adjusted_by.nonzero?

      grams = if pool.in?(%i[gold silver])
        if (pure = classifier.pure_grams)
          # Grams entered by hand change in proportion to the adjustment.
          before_adjustment&.positive? && adjusted_by.nonzero? ? pure * (value / before_adjustment) : pure
        else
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
        # An overdrawn account counts as zero (see HawlTracker#total).
        counted_value: value && pool == :money ? [ value, 0 ].max * classifier.value_factor : nil,
        grams: grams,
        missing_rate: value.nil?,
        value_factor: classifier.value_factor,
        holdings: holdings,
        # The part of an investment account that is not in a holding (its cash).
        cash_value: cash_value,
        adjustment: adjustment,
        # In the zakat currency: positive added, negative taken off.
        adjusted_by: adjusted_by
      }
    end

    # An investment or crypto account's holdings today, in the zakat currency,
    # each marked included unless the user left it out. Only for today: past
    # holdings are not kept per day.
    def holding_rows(account, prices)
      return [] unless account.accountable_type.in?(%w[Investment Crypto]) && as_of >= Date.current

      fx = prices.fx(account.currency, as_of)
      return [] unless fx

      left_out = holding_exclusions.fetch(account.id, Set.new)
      account.current_holdings.includes(:security).filter_map do |holding|
        amount = holding.amount_in_account_currency(unconvertible: nil)
        next unless amount

        security = holding.security
        { security: security, name: security.name.presence || security.ticker, ticker: security.ticker,
          value: amount.to_d * fx, included: !left_out.include?(holding.security_id) }
      end
    end

    def amount_adjustments
      @amount_adjustments ||= ZakatAmountAdjustment.where(account_id: accounts.map(&:id)).index_by(&:account_id)
    end

    def holding_exclusions
      @holding_exclusions ||= ZakatHoldingExclusion.where(account_id: accounts.map(&:id))
                                                  .pluck(:account_id, :security_id)
                                                  .group_by(&:first)
                                                  .transform_values { |pairs| pairs.map(&:last).to_set }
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
      attr_reader :as_of, :currency, :madhhab, :nisab_basis, :nisab_standard, :prices, :line_items, :hawl, :purification, :paid,
                  :broken_year_paid

      def initialize(as_of:, currency:, madhhab:, nisab_basis:, rules:, prices:, line_items:, hawl:, purification:,
                     paid: BigDecimal("0"), nisab_standard: "standard", nisab_grams_by_metal: nil,
                     broken_year_paid: BigDecimal("0"))
        @as_of = as_of
        @currency = currency
        @madhhab = madhhab
        @nisab_basis = nisab_basis
        @nisab_standard = nisab_standard
        @nisab_grams_by_metal = nisab_grams_by_metal || { gold: rules::GOLD_NISAB_GRAMS, silver: rules::SILVER_NISAB_GRAMS }
        @rules = rules
        @prices = prices
        @line_items = line_items
        @hawl = hawl
        @purification = purification
        @paid = paid
        @broken_year_paid = broken_year_paid
      end

      def rate
        @rules::RATE
      end

      def hawl_days
        @rules::HAWL_DAYS
      end

      # The metal that sets the money nisab: the chosen one, or for "lower"
      # whichever gives the lower amount today.
      def nisab_metal
        return nisab_basis.to_sym unless nisab_basis == "lower"

        amounts = %i[gold silver].index_with { |metal| metal_nisab_amount(metal) }.compact
        amounts.min_by { |_, amount| amount }&.first || :silver
      end

      def nisab_grams
        @nisab_grams_by_metal.fetch(nisab_metal)
      end

      def metal_nisab_amount(metal)
        price = prices[:"#{metal}_per_gram"]
        price && (@nisab_grams_by_metal.fetch(metal) * price)
      end

      def nisab_amount
        price = prices[:"#{nisab_metal}_per_gram"]
        price && (nisab_grams * price)
      end

      # Prices or rates are missing, so a total would understate what is due.
      def incomplete?
        nisab_amount.nil? || line_items.any? { |item| item[:missing_rate] && item[:pool] != :exempt && item[:pool] != :excluded } ||
          (metal_grams(:gold).positive? && prices[:gold_per_gram].nil?) ||
          (metal_grams(:silver).positive? && prices[:silver_per_gram].nil?)
      end

      # One row per account that can count toward this year's zakat, for the
      # pay wizard's accounts panel: what it counts for and its share of
      # year_total. Accounts the user left out are listed too, with no share,
      # so they can be counted again. Shares add up to year_total.
      def account_shares
        line_items.filter_map do |item|
          pool = item[:left_out] ? item[:home_pool] : item[:pool]
          next unless pool.in?(%i[money gold silver])

          counted = if item[:left_out]
            item[:value] && [ item[:value], 0 ].max # not counted, so shown at its value
          elsif pool == :money
            item[:counted_value]
          else
            metal_item_value(item, pool)
          end
          meets = pool == :money ? money_meets_nisab? : metal_meets_nisab?(pool)
          included = !item[:left_out]
          counts = included && meets
          # Share of a part of the account (a holding, its cash): same factor.
          factor = pool == :money ? item[:value_factor] : 1
          part = ->(value, on = true) { counts && on ? value * factor * rate : BigDecimal("0") }
          holdings = item[:holdings].map { |h| h.merge(zakat: part.call(h[:value], h[:included])) }
          cash = item[:cash_value]&.positive? ? { value: item[:cash_value], zakat: part.call(item[:cash_value]) } : nil
          # The hand-made change, as its own part so the parts still add up.
          adjusted = if item[:adjusted_by].nonzero?
            { value: item[:adjusted_by], note: item[:adjustment]&.note, zakat: part.call(item[:adjusted_by]) }
          end
          { account: item[:account], pool: pool, included: included, counted: counted,
            zakat: counts && counted ? counted * rate : BigDecimal("0"), holdings: holdings, cash: cash, adjusted: adjusted }
        end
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
        @nisab_grams_by_metal.fetch(metal)
      end

      def metal_meets_nisab?(metal)
        metal_grams(metal) >= metal_nisab_grams(metal)
      end

      def metal_value(metal)
        price = prices[:"#{metal}_per_gram"]
        price ? metal_grams(metal) * price : BigDecimal("0")
      end

      # One gold or silver account's value at today's price per pure gram.
      def metal_item_value(item, metal)
        price = prices[:"#{metal}_per_gram"]
        item[:grams] && price ? item[:grams].to_d * price : item[:value]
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

      # Rounded to cents: payments are entered in cents, so paying the shown
      # amount must leave nothing.
      def remaining
        [ (year_total - paid).round(2), BigDecimal("0") ].max
      end

      # Paid more than this year's amount (e.g. paid early, then wealth or
      # the gold price fell): the extra counts as voluntary charity.
      def overpaid
        [ (paid - year_total).round(2), BigDecimal("0") ].max + broken_year_paid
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
          "nisab_metal" => nisab_metal.to_s,
          "nisab_standard" => nisab_standard,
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
              "grams" => item[:grams]&.round(4)&.to_s,
              "adjusted_by" => item[:adjusted_by]&.round(4)&.to_s,
              "adjustment_note" => item[:adjustment]&.note
            }
          end
        }
      end
    end
end
