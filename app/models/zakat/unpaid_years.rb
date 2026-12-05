# Zakat years that fell due and are not paid in full. Paying late does not
# cancel zakat: once a year falls due, what was due that day stays owed until
# it is paid. It is kept apart from Sure's debt accounts, and it changes
# nothing for later years: their hawl keeps its dates and their nisab and
# zakat are worked out on the full balance, without deducting the old debt.
#
# The calculator derives zakat years from balance history, which stops
# offering a year once the next one completes or wealth drops below the
# nisab. So on the day a year falls due unpaid it is recorded as a statement
# (`record_due_year!`), and from then on the debt is read from statements.
#
#   unpaid = Zakat::UnpaidYears.new(user)
#   unpaid.record_due_year!(result)   # result: the dashboard's calculation
#   unpaid.all                        # => statements with something left to pay
class Zakat::UnpaidYears
  def initialize(user)
    @user = user
  end

  # Records the completed year on screen, valued on its due date, unless it
  # is already recorded or nothing is left of what was due that day.
  def record_due_year!(result)
    hawl = result.hawl
    return nil unless hawl.complete?
    return nil if @user.zakat_statements.exists?(hawl_due_on: hawl.completes_on)

    on_due_date = Zakat::Calculator.new(user: @user, as_of: hawl.completes_on, for_due_on: hawl.completes_on).call
    return nil unless on_due_date.hawl.complete? && on_due_date.hawl.completes_on == hawl.completes_on
    return nil unless on_due_date.total_due.round(2) > @user.zakat_payments.for_hawl(hawl.completes_on).sum(:amount)

    ZakatStatement.record!(user: @user, result: on_due_date, auto_recorded: true)
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    nil # recorded by a concurrent run
  end

  # Every year whose due date has passed with something left to pay, oldest
  # first, whether the user finalized it or the system recorded it.
  def all(today = Date.current)
    @all ||= @user.zakat_statements.where(hawl_due_on: ..today).order(:hawl_due_on).to_a.select do |statement|
      statement.settle!(today: today)
      statement.remaining_amount.positive?
    end
  end

  # The unpaid years other than the one the dashboard already shows as due.
  def besides(result)
    shown = result.hawl.completes_on if result.hawl.complete?
    all(result.as_of).reject { |statement| statement.hawl_due_on == shown }
  end

  # Total left to pay in `currency`; years recorded in another currency are
  # listed on their own and not added in.
  def self.total(statements, currency)
    statements.select { |s| s.currency == currency }.sum(BigDecimal("0")) { |s| s.remaining_amount }
  end
end
