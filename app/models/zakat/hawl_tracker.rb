# Walks Sure's daily balances across the last lunar year to decide whether
# the money pool has completed its hawl (حولان الحول).
#
# For each day it adds up the zakatable value of the money-pool accounts
# (converted at that day's rate) and compares it with that day's nisab. What
# a dip below the nisab means is the madhhab's call (rules.hawl_breaks_on_dip?).
class Zakat::HawlTracker
  Point = Data.define(:date, :value, :nisab)

  Status = Data.define(
    :state,               # :below_nisab, :running or :complete
    :started_on,          # first day of the current hawl, nil when below nisab
    :completes_on,        # started_on + one lunar year
    :held_all_year,       # lowest value across the hawl (money held throughout)
    :history_incomplete,  # balance history does not reach back a full year
    :history_starts_on,
    :nisab_reached_on,    # the observed day wealth crossed the nisab, if seen
    :window_start,        # first day of the last lunar year
    :series
  ) do
    def complete? = state == :complete
    def running? = state == :running
    def below_nisab? = state == :below_nisab

    def days_elapsed(as_of)
      started_on ? (as_of - started_on).to_i : 0
    end

    # Points for the chart: the last lunar year, reaching back far enough to
    # show the day the nisab was reached.
    def chart_series
      from = [ window_start, started_on ].compact.min - 14
      from = [ from, history_starts_on ].max if history_starts_on
      series.select { |point| point.date >= from }
    end
  end

  # holdings: [[account, value_factor], ...] for the money pool.
  def initialize(holdings:, prices:, rules:, nisab_basis:, as_of:, start_override: nil)
    @holdings = holdings
    @prices = prices
    @rules = rules
    @nisab_grams = nisab_basis == "gold" ? rules::GOLD_NISAB_GRAMS : rules::SILVER_NISAB_GRAMS
    @nisab_metal = nisab_basis.to_sym
    @as_of = as_of
    @start_override = start_override
    @window_start = as_of - rules::HAWL_DAYS
    # Walk two lunar years so the day the nisab was reached can be found
    # even when it falls before the current year.
    @walk_start = as_of - (rules::HAWL_DAYS * 2)
  end

  def status
    @status ||= build_status
  end

  # Each account's value on the calculation date, in its own currency:
  # { account_id => [amount, currency] }.
  def values_on_as_of
    walk unless @last_values
    @last_values
  end

  private
    def build_status
      series = walk
      history_starts_on = account_ids.any? ? Balance.where(account_id: account_ids).minimum(:date) : nil
      history_incomplete = history_starts_on.nil? || history_starts_on > @window_start
      today = series.last

      if today.nil? || today.nisab.nil? || today.value < today.nisab
        return Status.new(state: :below_nisab, started_on: nil, completes_on: nil, held_all_year: nil,
                          history_incomplete:, history_starts_on:, nisab_reached_on: nil,
                          window_start: @window_start, series:)
      end

      started_on, nisab_reached_on = hawl_start(series, history_starts_on, history_incomplete)
      completes_on = started_on + @rules::HAWL_DAYS
      in_hawl = series.select { |point| point.date >= [ started_on, @window_start ].max }
      held_all_year = in_hawl.map(&:value).min || today.value

      Status.new(
        state: completes_on <= @as_of ? :complete : :running,
        started_on:, completes_on:, held_all_year:,
        history_incomplete:, history_starts_on:, nisab_reached_on:,
        window_start: @window_start, series:
      )
    end

    # Returns [hawl start, observed nisab-reached date or nil].
    def hawl_start(series, history_starts_on, history_incomplete)
      considered = series
      # Before Sure has any balance, a zero is missing history, not a dip.
      considered = series.select { |p| p.date >= history_starts_on } if history_starts_on

      if @rules.hawl_breaks_on_dip?
        last_dip = considered.reverse.find { |p| p.nisab && p.value < p.nisab }
        return [ last_dip.date + 1, last_dip.date + 1 ] if last_dip
      end

      return [ @start_override, @start_override ] if history_incomplete && @start_override
      # Above the nisab for as long as Sure has history: the true start is
      # earlier, but this is the best known.
      return [ history_starts_on, nil ] if history_starts_on && history_starts_on > @walk_start

      [ @walk_start, nil ]
    end

    def account_ids
      @account_ids ||= @holdings.map { |account, _| account.id }
    end

    def factors
      @factors ||= @holdings.to_h { |account, factor| [ account.id, factor ] }
    end

    # One point per day from the walk start to the calculation date.
    def walk
      @series ||= begin
        current = prior_values
        by_day = window_rows.group_by { |_, date, _, _| date }

        (@walk_start..@as_of).map do |date|
          (by_day[date] || []).each { |account_id, _, amount, currency| current[account_id] = [ amount.to_d, currency ] }
          Point.new(date:, value: total(current, date), nisab: nisab_on(date))
        end.tap { @last_values = current }
      end
    end

    def total(current, date)
      current.sum(BigDecimal("0")) do |account_id, (amount, currency)|
        rate = @prices.fx(currency, date)
        rate ? amount * rate * factors.fetch(account_id) : BigDecimal("0")
      end
    end

    def nisab_on(date)
      price = @prices.per_gram(@nisab_metal, date)
      price && (@nisab_grams * price)
    end

    def window_rows
      return [] if account_ids.empty?

      Balance.where(account_id: account_ids, date: @walk_start..@as_of)
             .order(:date)
             .pluck(:account_id, :date, :end_balance, :currency)
    end

    def prior_values
      return {} if account_ids.empty?

      Balance.where(account_id: account_ids)
             .where("date < ?", @walk_start)
             .select("DISTINCT ON (account_id) account_id, date, end_balance, currency")
             .order(:account_id, date: :desc)
             .to_h { |b| [ b.account_id, [ b.end_balance.to_d, b.currency ] ] }
    end
end
