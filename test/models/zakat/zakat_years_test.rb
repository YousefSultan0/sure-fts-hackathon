require "test_helper"

# Zakat years after the first: each year falls due on a fixed anniversary of
# the day the hawl started, and a completed year stays on screen until it is
# finalized or paid in full.
#   silver 1.00 / g -> money nisab 595.00
#   gold 100.00 / g -> gold nisab 85 g
class Zakat::ZakatYearsTest < ActiveSupport::TestCase
  include BalanceTestHelper

  setup do
    @user = users(:family_member)
    @family = @user.family
    @profile = @user.create_zakat_profile!(currency: "USD", nisab_basis: "silver",
                                           silver_price_per_gram: 1, gold_price_per_gram: 100)
    @today = Date.current
  end

  # 10,000 held for 900 days: two zakat years completed (the latest 192 days
  # ago) and the third due in 162 days.
  test "a long-time saver's due date does not move from one day to the next" do
    cash(900 => 10_000)

    today = calculate
    tomorrow = calculate(as_of: @today + 1)

    assert today.hawl.complete?
    assert_equal @today - 192, today.hawl.completes_on
    assert_equal today.hawl.completes_on, tomorrow.hawl.completes_on
  end

  test "a payment toward the year still counts the next day" do
    cash(900 => 10_000)
    due_on = calculate.hawl.completes_on

    pay(100, due_on)

    tomorrow = calculate(as_of: @today + 1)
    assert_equal due_on, tomorrow.hawl.completes_on
    assert_equal BigDecimal("100"), tomorrow.paid
    assert_equal BigDecimal("150"), tomorrow.remaining
  end

  test "once the completed year is paid in full, the next year is shown" do
    cash(900 => 10_000)
    pay(250, calculate.hawl.completes_on)

    result = calculate

    assert result.hawl.running?
    assert_equal @today + 162, result.hawl.completes_on
    assert_equal 0, result.paid
    assert_equal 0, result.overpaid
  end

  test "once the completed year is finalized, the next year is shown and cannot be finalized twice" do
    cash(900 => 10_000)
    completed = calculate
    ZakatStatement.record!(user: @user, result: completed)

    assert_equal @today + 162, calculate.hawl.completes_on

    again = Zakat::Calculator.new(user: @user, profile: @profile, as_of: @today, for_due_on: completed.hawl.completes_on).call
    assert_raises(ActiveRecord::RecordInvalid) { ZakatStatement.record!(user: @user, result: again) }
  end

  test "an unpaid completed year stays due" do
    cash(900 => 10_000)

    result = calculate(as_of: @today + 100)

    assert result.hawl.complete?
    assert_equal @today - 192, result.hawl.completes_on
    assert_equal BigDecimal("250"), result.remaining
  end

  test "an early payment toward next year is not mistaken for charity while this year is due" do
    cash(900 => 10_000)
    pay(50, @today + 162)

    result = calculate

    assert result.hawl.complete?
    assert_equal 0, result.overpaid
  end

  test "a statement settles with the settings it was finalized with" do
    cash(300 => 1_000)
    statement = ZakatStatement.record!(user: @user, result: calculate)

    # Gold nisab at 100 / g is 8,500: under the new setting 1,000 is below it.
    @profile.update!(nisab_basis: "gold")
    statement.settle!(today: statement.hawl_due_on)

    assert_equal BigDecimal("25"), statement.reload.due_amount
  end

  test "a statement settles with gold valued on its due date, not today" do
    cash(400 => 1_000)
    gold = @family.accounts.create!(name: "Gold", accountable: OtherAsset.new, currency: "USD", balance: 0, owner: @user)
    gold.balances.delete_all
    create_balance(account: gold, date: @today - 400, balance: 10_000)
    create_balance(account: gold, date: @today - 10, balance: 0)
    gold.create_zakat_setting!(purpose: "gold_bullion")

    # Finalized early, 100 days ago; the year fell due 46 days ago, when the
    # 100 g of gold was still held (it was sold 10 days ago).
    statement = ZakatStatement.record!(user: @user, result: calculate(as_of: @today - 100))
    assert_equal @today - 46, statement.hawl_due_on

    statement.settle!
    assert_equal BigDecimal("275"), statement.reload.due_amount, "25 on the money plus 250 on 100 g of gold"
  end

  private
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

    def pay(amount, due_on)
      @user.zakat_payments.create!(amount: amount, paid_on: @today, hawl_due_on: due_on)
    end
end
