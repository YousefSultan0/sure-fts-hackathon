require "test_helper"

# Zakat that fell due and was not paid stays owed: it is recorded on its due
# date and outlives the next year completing or wealth dropping below the
# nisab. Later years keep their dates and are worked out on the full balance.
#   silver 1.00 / g -> money nisab 595.00
class Zakat::UnpaidYearsTest < ActiveSupport::TestCase
  include BalanceTestHelper

  setup do
    @user = users(:family_member)
    @family = @user.family
    @profile = @user.create_zakat_profile!(currency: "USD", nisab_basis: "silver",
                                           silver_price_per_gram: 1, gold_price_per_gram: 100)
    @today = Date.current
  end

  # 10,000 held for 900 days: the latest year fell due 192 days ago (250 due)
  # and the next falls due in 162 days.
  test "an unpaid year is recorded on its due date, without the advance" do
    cash(900 => 10_000)

    statement = unpaid.record_due_year!(calculate)

    assert statement.auto_recorded?
    assert_equal @today - 192, statement.hawl_due_on
    assert_equal BigDecimal("250"), statement.due_amount
    assert_equal 0, statement.advance_amount
    assert_not statement.provisional?
    assert calculate.hawl.complete?, "the year stays on the dashboard so it can still be finalized"
  end

  test "an unpaid year stays owed after the next year completes, and the next year is not reduced by it" do
    cash(900 => 10_000)
    unpaid.record_due_year!(calculate)

    later = calculate(as_of: @today + 170)

    assert_equal @today + 162, later.hawl.completes_on, "the hawl keeps its dates"
    assert_equal BigDecimal("250"), later.total_due, "the old debt is not deducted"
    owed = unpaid.besides(later)
    assert_equal [ @today - 192 ], owed.map(&:hawl_due_on)
    assert_equal BigDecimal("250"), owed.first.remaining_amount
  end

  test "falling below the nisab after the due date does not cancel the zakat" do
    cash(900 => 10_000, 10 => 100)
    unpaid.record_due_year!(calculate(as_of: @today - 190))

    assert calculate.hawl.below_nisab?
    assert_equal [ BigDecimal("250") ], unpaid.all.map(&:remaining_amount)
  end

  test "paying the year clears it" do
    cash(900 => 10_000)
    statement = unpaid.record_due_year!(calculate)
    @user.zakat_payments.create!(amount: 250, paid_on: @today, hawl_due_on: statement.hawl_due_on, statement: statement)

    assert_empty Zakat::UnpaidYears.new(@user).all
  end

  test "a year paid in full is not recorded" do
    cash(900 => 10_000)
    due_on = calculate.hawl.completes_on
    @user.zakat_payments.create!(amount: 250, paid_on: @today, hawl_due_on: due_on)

    assert_nil unpaid.record_due_year!(Zakat::Calculator.new(user: @user, profile: @profile, as_of: @today, for_due_on: due_on).call)
    assert_not @user.zakat_statements.exists?
  end

  test "finalizing a recorded year replaces the system record and keeps its payments" do
    cash(900 => 10_000)
    recorded = unpaid.record_due_year!(calculate)
    @user.zakat_payments.create!(amount: 100, paid_on: @today, hawl_due_on: recorded.hawl_due_on, statement: recorded)

    statement = ZakatStatement.record!(user: @user, result: calculate, due_amount: BigDecimal("300"))

    assert_equal [ statement ], @user.zakat_statements.reload.to_a
    assert_not statement.auto_recorded?
    assert_equal BigDecimal("200"), statement.remaining_amount
  end

  test "an unpaid year is brought up again every 30 days" do
    cash(900 => 10_000, 10 => 100)
    unpaid.record_due_year!(calculate(as_of: @today - 190))

    created = Zakat::Notifier.new(@user, result: calculate).run
    overdue = created.find { |n| n.kind == "overdue" }

    assert_equal "overdue:#{@today - 192}:6", overdue.dedup_key
    assert_equal :critical, overdue.priority
    assert_includes overdue.body, "250"
    assert_empty Zakat::Notifier.new(@user, result: calculate).run.select { |n| n.kind == "overdue" }
  end

  test "the summary counts earlier unpaid years apart from this year's amount" do
    cash(900 => 10_000)
    unpaid.record_due_year!(calculate)

    summary = Zakat::Summary.send(:snapshot, @user, calculate(as_of: @today + 170))

    assert summary.unpaid?
    assert_equal 1, summary.unpaid_years
    assert_equal BigDecimal("250"), summary.unpaid_amount
  end

  private
    def unpaid
      Zakat::UnpaidYears.new(@user)
    end

    def calculate(as_of: @today)
      Zakat::Calculator.new(user: @user, profile: @profile.reload, as_of: as_of).call
    end

    def cash(history)
      account = @family.accounts.create!(name: "Savings", accountable: Depository.new, currency: "USD",
                                         balance: history.min_by(&:first).last, owner: @user)
      account.balances.delete_all
      history.each { |days_ago, amount| create_balance(account: account, date: @today - days_ago, balance: amount) }
      account
    end
end
