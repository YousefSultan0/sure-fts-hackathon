require "test_helper"

# Paying zakat early (ta'jil) and in parts. The amount is settled on the day
# the hawl completes, so payments are compared with the zakat *at today's
# values*: if wealth or the gold price rises after an early payment, more is
# due; if it falls, the extra is voluntary charity.
#   silver 1.00 / g -> money nisab 595.00
#   gold 100.00 / g -> gold nisab 85 g
class Zakat::PaymentsTest < ActiveSupport::TestCase
  include BalanceTestHelper

  setup do
    @user = users(:family_member)
    @family = @user.family
    @profile = @user.create_zakat_profile!(currency: "USD", nisab_basis: "silver",
                                           silver_price_per_gram: 1, gold_price_per_gram: 100)
    @today = Date.current
  end

  test "an early payment covers the zakat until wealth grows, then the difference is due" do
    account = cash_account(balances: { 300 => 1_000 })
    result = calculate
    assert result.hawl.running?, "the year is still in progress"
    assert_equal BigDecimal("25"), result.year_total

    pay(25, due_on: result.hawl.completes_on)
    result = calculate
    assert result.paid_early?
    assert_equal 0, result.remaining

    # Wealth grows before the due date: 3,000 now -> 75 zakat, 50 still due.
    create_balance(account: account, date: @today - 5, balance: 3_000)
    result = calculate
    assert_equal BigDecimal("75"), result.year_total
    assert_equal BigDecimal("50"), result.remaining
  end

  test "a partial payment leaves the rest to pay" do
    cash_account(balances: { 400 => 1_000 })
    result = calculate
    assert result.hawl.complete?

    pay(10, due_on: result.hawl.completes_on)

    assert_equal BigDecimal("15"), calculate.remaining
  end

  test "a rise in the gold price raises what is still due on gold" do
    gold = @family.accounts.create!(name: "Gold coins", accountable: OtherAsset.new, currency: "USD", balance: 1, owner: @user)
    gold.create_zakat_setting!(purpose: "gold_bullion", metal_grams: 100, metal_purity: 1)
    cash_account(balances: { 400 => 1_000 })
    result = calculate
    assert_equal BigDecimal("275"), result.year_total, "25 on money + 250 on 100 g of gold"

    pay(275, due_on: result.hawl.completes_on)
    assert_equal 0, calculate(for_due_on: result.hawl.completes_on).remaining
    assert calculate.hawl.running?, "paid in full: the dashboard moves on to the next year"

    # Not finalized, so the year follows the gold price and comes back as due.
    @profile.update!(gold_price_per_gram: 120)
    reopened = calculate
    assert_equal result.hawl.completes_on, reopened.hawl.completes_on
    assert_equal BigDecimal("50"), reopened.remaining, "100 g x 20 more per gram x 2.5%"
  end

  test "paying more than this year's zakat shows the extra as charity" do
    cash_account(balances: { 400 => 1_000 })
    due_on = calculate.hawl.completes_on
    pay(40, due_on: due_on)

    result = calculate(for_due_on: due_on)
    assert_equal 0, result.remaining
    assert_equal BigDecimal("15"), result.overpaid
  end

  test "payments toward another zakat year do not count" do
    cash_account(balances: { 400 => 1_000 })
    pay(25, due_on: @today - 400)

    assert_equal BigDecimal("25"), calculate.remaining
  end

  test "a statement finalized early is provisional and locks on the due date" do
    account = cash_account(balances: { 300 => 1_000 })
    result = calculate
    statement = ZakatStatement.record!(user: @user, result: result)
    assert statement.provisional?
    assert_equal BigDecimal("25"), statement.total_to_pay

    pay(25, due_on: statement.hawl_due_on, statement: statement)
    create_balance(account: account, date: @today - 1, balance: 2_000)
    assert_equal BigDecimal("50"), statement.total_to_pay, "follows live wealth until the due date"
    assert_equal BigDecimal("25"), statement.remaining_amount

    assert_not statement.settle!(today: statement.hawl_due_on - 1), "not before the due date"
    assert statement.settle!(today: statement.hawl_due_on)
    assert_not statement.reload.provisional?
    assert_equal BigDecimal("50"), statement.total_to_pay, "locked at the due date's values"
    assert_equal BigDecimal("25"), statement.remaining_amount, "the early payment is credited"
  end

  private
    # for_due_on: a specific zakat year, e.g. one already paid in full (the
    # dashboard has then moved on to the next year).
    def calculate(for_due_on: nil)
      Zakat::Calculator.new(user: @user, profile: @profile.reload, as_of: @today, for_due_on: for_due_on).call
    end

    def pay(amount, due_on:, statement: nil)
      @user.zakat_payments.create!(amount: amount, paid_on: @today, hawl_due_on: due_on, statement: statement)
    end

    def cash_account(balances:)
      account = @family.accounts.create!(name: "Savings", accountable: Depository.new, currency: "USD",
                                         balance: balances.min_by { |days_ago, _| days_ago }.last, owner: @user)
      account.balances.delete_all
      balances.each { |days_ago, amount| create_balance(account: account, date: @today - days_ago, balance: amount) }
      account
    end
end
