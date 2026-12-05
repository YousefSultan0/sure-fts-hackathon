# Walks Sure's daily balances to decide where the money pool stands in its
# hawl (حولان الحول).
#
# For each day it adds up the zakatable value of the money-pool accounts
# (converted at that day's rate) and compares it with that day's nisab. What
# a dip below the nisab means is the madhhab's call (rules.hawl_breaks_on_dip?).
#
# Zakat years are anchored on the day the hawl started (the day after the
# last dip, the user's stated start, or the first day of balance history)
# and fall due every lunar year from it, so a year's due date never moves.
# The tracker offers the latest completed year and the year now running;
# the calculator decides which one to show.
class Zakat::HawlTracker
  Point = Data.define(:date, :value, :nisab)

  Status = Data.define(
    :state,               # :below_nisab, :running or :complete
    :started_on,          # first day of this zakat year, nil when below nisab
    :completes_on,        # started_on + one lunar year: the year's due date
    :held_all_year,       # lowest value across the year (money held throughout)
    :history_incomplete,  # balance history does not reach back a full year
    :history_starts_on,
    :nisab_reached_on,    # the observed day wealth crossed the nisab, if in this year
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
    # show the start of the year on screen.
    def chart_series
      from = [ window_start, started_on ].compact.min - 14
      from = [ from, history_starts_on ].max if history_starts_on
      series.select { |point| point.date >= from }
    end
  end

  # holdings: [[account, value_factor], ...] for the money pool.
  # nisab_grams: { gold:, silver: } grams of pure metal (profile standard).
  def initialize(holdings:, prices:, rules:, nisab_basis:, as_of:, start_override: nil,
                 nisab_grams: { gold: rules::GOLD_NISAB_GRAMS, silver: rules::SILVER_NISAB_GRAMS })
    @holdings = holdings
    @prices = prices
    @rules = rules
    @nisab_grams = nisab_grams
    @nisab_basis = nisab_basis
    @as_of = as_of
    @start_override = start_override
    @window_start = as_of - rules::HAWL_DAYS
  end

  # The latest zakat year whose due date has passed (or is today), or nil
  # when no year has completed yet or wealth is below the nisab today.
  def completed_year
    return @completed_year if defined?(@completed_year)

    due_on = last_due_on
    @completed_year = due_on && year_status(due_on)
  end

  # The zakat year in progress today, or the below-nisab status.
  def running_year
    @running_year ||= anchor ? year_status(next_due_on) : below_nisab_status
  end

  # Each account's value on the calculation date, in its own currency:
  # { account_id => [amount, currency] }.
  def values_on_as_of
    walk unless @last_values
    @last_values
  end

  private
    def hawl_days
      @rules::HAWL_DAYS
    end

    def history_starts_on
      return @history_starts_on if defined?(@history_starts_on)

      @history_starts_on = account_ids.any? ? Balance.where(account_id: account_ids).minimum(:date) : nil
    end

    def history_incomplete?
      history_starts_on.nil? || history_starts_on > @window_start
    end

    # Walk all of the balance history (at least two lunar years), so the
    # last dip is found however long ago it was and the anchor stays put.
    def walk_start
      @walk_start ||= [ history_starts_on, @as_of - (hawl_days * 2) ].compact.min
    end

    # First day of the first zakat year in the current unbroken run above
    # the nisab; nil when below the nisab today.
    def anchor
      return @anchor if defined?(@anchor)

      today = walk.last
      return @anchor = nil if today.nil? || today.nisab.nil? || today.value < today.nisab

      @anchor = observed_start || history_starts_on || @as_of
    end

    # The day the nisab was reached, as far as is known: the day after the
    # last dip, or the start the user stated, whichever is later.
    def observed_start
      return @observed_start if defined?(@observed_start)

      dip_start = nil
      if @rules.hawl_breaks_on_dip?
        # Before Sure has any balance, a zero is missing history, not a dip.
        known = history_starts_on ? walk.select { |p| p.date >= history_starts_on } : walk
        last_dip = known.reverse.find { |p| p.nisab && p.value < p.nisab }
        dip_start = last_dip && last_dip.date + 1
      end
      @observed_start = [ dip_start, @start_override ].compact.max
    end

    def last_due_on
      return nil unless anchor

      years = (@as_of - anchor).to_i / hawl_days
      years.positive? ? anchor + (years * hawl_days) : nil
    end

    def next_due_on
      anchor + ((((@as_of - anchor).to_i / hawl_days) + 1) * hawl_days)
    end

    def year_status(completes_on)
      started_on = completes_on - hawl_days
      # Days before Sure has any balance are missing history, not zero money.
      from = [ started_on, history_starts_on ].compact.max
      to = [ completes_on, @as_of ].min
      held_all_year = walk.select { |point| point.date.between?(from, to) }.map(&:value).min || walk.last.value
      reached_on = observed_start if observed_start && observed_start >= started_on

      Status.new(
        state: completes_on <= @as_of ? :complete : :running,
        started_on:, completes_on:, held_all_year:,
        history_incomplete: history_incomplete?, history_starts_on:, nisab_reached_on: reached_on,
        window_start: @window_start, series: walk
      )
    end

    def below_nisab_status
      Status.new(state: :below_nisab, started_on: nil, completes_on: nil, held_all_year: nil,
                 history_incomplete: history_incomplete?, history_starts_on:, nisab_reached_on: nil,
                 window_start: @window_start, series: walk)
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

        (walk_start..@as_of).map do |date|
          (by_day[date] || []).each { |account_id, _, amount, currency| current[account_id] = [ amount.to_d, currency ] }
          Point.new(date:, value: total(current, date), nisab: nisab_on(date))
        end.tap { @last_values = current }
      end
    end

    def total(current, date)
      current.sum(BigDecimal("0")) do |account_id, (amount, currency)|
        rate = @prices.fx(currency, date)
        # An overdrawn account is a debt, not negative money: it counts as
        # zero rather than reducing zakat on other money (debts are not
        # deducted in the Shafi'i school).
        rate ? [ amount, 0 ].max * rate * factors.fetch(account_id) : BigDecimal("0")
      end
    end

    # The nisab on a date. "lower" takes whichever of gold or silver is lower
    # that day, so it follows the prices across the year.
    def nisab_on(date)
      amounts = %i[gold silver].index_with do |metal|
        price = @prices.per_gram(metal, date)
        price && (@nisab_grams.fetch(metal) * price)
      end
      return amounts.values.compact.min if @nisab_basis == "lower"

      amounts[@nisab_basis.to_sym]
    end

    def window_rows
      return [] if account_ids.empty?

      Balance.where(account_id: account_ids, date: walk_start..@as_of)
             .order(:date)
             .pluck(:account_id, :date, :end_balance, :currency)
    end

    def prior_values
      return {} if account_ids.empty?

      Balance.where(account_id: account_ids)
             .where("date < ?", walk_start)
             .select("DISTINCT ON (account_id) account_id, date, end_balance, currency")
             .order(:account_id, date: :desc)
             .to_h { |b| [ b.account_id, [ b.end_balance.to_d, b.currency ] ] }
    end
end
