require "test_helper"

# Scenario matrix: hawl edge cases, payment combinations and a portfolio
# holding every kind of account, each checked against a hand calculation.
#   silver 1.00 / g -> money nisab 595.00 (silver basis, 595 g standard)
#   gold 100.00 / g -> gold nisab 85 g
class Zakat::ScenariosTest < ActiveSupport::TestCase
  include BalanceTestHelper

  setup do
    @user = users(:family_member)
    @family = @user.family
    @profile = @user.create_zakat_profile!(currency: "USD", nisab_basis: "silver",
                                           silver_price_per_gram: 1, gold_price_per_gram: 100)
    @today = Date.current
  end

  # ---- hawl -------------------------------------------------------------

  test "above the nisab all year but below it on the due date: nothing is due" do
    account("Savings", Depository.new, { 400 => 1_000, 5 => 500 })

    assert calculate.hawl.below_nisab?
    assert_equal 0, calculate.total_due
  end

  test "money moved between accounts on the same day is not a dip" do
    a = account("Current", Depository.new, { 400 => 1_000, 100 => 200 })
    account("Savings", Depository.new, { 400 => 0, 100 => 800 })

    assert calculate.hawl.complete?, "the combined total never fell below 595"
    assert_equal BigDecimal("25"), calculate.total_due
    assert a
  end

  test "less than a year of history: the year runs from the first balance" do
    account("Savings", Depository.new, { 100 => 2_000 })

    hawl = calculate.hawl
    assert hawl.running?
    assert hawl.history_incomplete
    assert_equal @today - 100, hawl.started_on
  end

  test "less than a year of history with a stated start date: the year can complete" do
    @profile.update!(hawl_start_override: @today - 400)
    account("Savings", Depository.new, { 100 => 2_000 })

    assert calculate.hawl.complete?
    assert_equal BigDecimal("50"), calculate.total_due
  end

  test "with a gold nisab, a rise in the gold price can break the year" do
    @profile.update!(nisab_basis: "gold", gold_price_per_gram: nil, silver_price_per_gram: nil)
    ounce = Zakat::Prices::TROY_OUNCE_GRAMS
    # 85 g at 50/g = 4,250 nisab; at 70/g = 5,950 (above the 5,000 held).
    { 400 => 50, 200 => 70, 150 => 50 }.each do |days_ago, per_gram|
      ExchangeRate.create!(from_currency: "XAU", to_currency: "USD", date: @today - days_ago, rate: per_gram * ounce)
      ExchangeRate.create!(from_currency: "XAG", to_currency: "USD", date: @today - days_ago, rate: ounce)
    end
    account("Savings", Depository.new, { 400 => 5_000 })

    hawl = calculate.hawl
    assert hawl.running?, "the nisab rose above the savings 200 days ago, restarting the year"
    assert_equal @today - 150, hawl.started_on
  end

  # ---- payments ---------------------------------------------------------

  test "several partial payments add up, and removing one restores the balance" do
    account("Savings", Depository.new, { 400 => 4_000 })
    due_on = calculate.hawl.completes_on
    pay(30, due_on)
    second = pay(40, due_on)

    assert_equal BigDecimal("100"), calculate.year_total
    assert_equal BigDecimal("30"), calculate.remaining

    second.destroy!
    assert_equal BigDecimal("70"), calculate.remaining
  end

  test "paying in full leaves nothing remaining and nothing extra" do
    account("Savings", Depository.new, { 400 => 4_000 })
    due_on = calculate.hawl.completes_on
    pay(100, due_on)

    paid_year = Zakat::Calculator.new(user: @user, profile: @profile.reload, as_of: @today, for_due_on: due_on).call
    assert_equal 0, paid_year.remaining
    assert_equal 0, paid_year.overpaid
    assert calculate.hawl.running?, "the dashboard moves on to the next year"
  end

  test "an early payment before wealth falls below the nisab becomes charity" do
    savings = account("Savings", Depository.new, { 300 => 4_000 })
    pay(100, calculate.hawl.completes_on)
    create_balance(account: savings, date: @today - 1, balance: 400)

    result = calculate
    assert result.hawl.below_nisab?
    assert_equal 0, result.year_total
    assert_equal BigDecimal("100"), result.overpaid
  end

  test "a payment must be a positive amount" do
    payment = @user.zakat_payments.new(amount: 0, paid_on: @today, hawl_due_on: @today)
    assert_not payment.valid?
    payment.amount = -5
    assert_not payment.valid?
  end

  test "a statement with an edited amount keeps it and credits payments against it" do
    account("Savings", Depository.new, { 400 => 4_000 })
    statement = ZakatStatement.record!(user: @user, result: calculate, due_amount: BigDecimal("120"))
    pay(50, statement.hawl_due_on, statement: statement)

    assert_equal BigDecimal("120"), statement.total_to_pay
    assert_equal BigDecimal("70"), statement.remaining_amount
    assert_equal "100.0", statement.details["calculated_due_amount"]
  end

  # ---- every kind of account at once -------------------------------------

  # Hand calculation (all held more than a year, silver nisab 595):
  #   money pool: cash 10,000 + overdraft 0 + trading 20,000 + long-term
  #     40,000 x 25% = 10,000 + crypto 5,000 + withdrawable retirement 8,000
  #     + land for resale 30,000 + car for resale 12,000 + loan expected
  #     3,000 = 98,000 -> 2,450
  #   gold: coins 60 g + stored 22k jewelry 60 x 22/24 = 55 g -> 115 g
  #     >= 85 g -> 115 x 100 x 2.5% = 287.50
  #   silver: 400 g < 595 g -> 0 (not combined with gold, Shafi'i)
  #   exempt / excluded / debts: no zakat
  #   total due: 2,737.50; interest to give away: 120
  test "a portfolio with every kind of account matches the hand calculation" do
    cash = account("Savings", Depository.new, { 400 => 10_000 })
    account("Checking", Depository.new, { 400 => -1_500 })
    account("Trading account", Investment.new(subtype: "brokerage"), { 400 => 20_000 })
    account("Index fund", Investment.new(subtype: "brokerage"), { 400 => 40_000 }, purpose: "long_term")
    account("Bitcoin", Crypto.new, { 400 => 5_000 })
    account("401(k)", Investment.new(subtype: "401k"), { 400 => 60_000 })
    account("Old pension", Investment.new(subtype: "pension"), { 400 => 8_000 }, purpose: "retirement_accessible")
    account("Home", Property.new(subtype: "single_family_home"), { 400 => 400_000 })
    account("Rental flat", Property.new(subtype: "investment_property"), { 400 => 200_000 })
    account("Plot", Property.new(subtype: "plot"), { 400 => 30_000 }, purpose: "resale")
    account("Family car", Vehicle.new, { 400 => 25_000 })
    account("Car for sale", Vehicle.new, { 400 => 12_000 }, purpose: "resale")
    account("Loan to cousin", OtherAsset.new, { 400 => 3_000 }, purpose: "receivable_expected")
    account("Loan to friend", OtherAsset.new, { 400 => 1_000 }, purpose: "receivable_doubtful")
    metal("Gold coins", "gold_bullion", 60, 1)
    metal("Stored bangles", "jewelry_stored", 60, BigDecimal(22) / 24)
    metal("Wedding set", "jewelry_worn", 150, BigDecimal(21) / 24)
    metal("Silver bars", "silver_bullion", 400, 1)
    account("Mortgage", Loan.new(subtype: "mortgage"), { 400 => 250_000 })
    account("Visa", CreditCard.new, { 400 => 2_000 })
    Entry.create!(account: cash, name: "Savings interest", date: @today - 20, amount: -120, currency: "USD",
                  entryable: Transaction.new)

    result = calculate
    assert result.hawl.complete?
    assert_equal BigDecimal("98000"), result.money_value
    assert_equal BigDecimal("2450"), result.money_due
    assert_in_delta 115, result.metal_grams(:gold).to_f, 0.01
    assert_in_delta 287.5, result.metal_due(:gold).to_f, 0.05
    assert_equal 0, result.metal_due(:silver)
    assert_in_delta 2737.5, result.total_due.to_f, 0.05
    assert_equal 0, result.deductible_debts
    assert_equal BigDecimal("120"), result.purification[:total]
    assert_equal %w[Family\ car Home Rental\ flat Wedding\ set], result.items_in(:exempt).map { |i| i[:account].name }.sort
    assert_equal [ "401(k)", "Loan to friend" ], result.items_in(:excluded).map { |i| i[:account].name }.sort
  end

  test "account shares add up to this year's zakat, and a left-out account has none" do
    account("Savings", Depository.new, { 400 => 10_000 })
    account("Index fund", Investment.new(subtype: "brokerage"), { 400 => 40_000 }, purpose: "long_term")
    account("Spare cash", Depository.new, { 400 => 2_000 }, purpose: "exclude")
    metal("Gold coins", "gold_bullion", 100, 1)

    result = calculate
    shares = result.account_shares.index_by { |row| row[:account].name }

    assert_equal BigDecimal("250"), shares["Savings"][:zakat]
    assert_equal BigDecimal("250"), shares["Index fund"][:zakat], "25% of 40,000 at 2.5%"
    assert_equal BigDecimal("250"), shares["Gold coins"][:zakat], "100 g x 100 at 2.5%"
    assert_not shares["Spare cash"][:included]
    assert_equal 0, shares["Spare cash"][:zakat]
    assert_equal BigDecimal("2000"), shares["Spare cash"][:counted]
    assert_equal result.year_total, result.account_shares.sum { |row| row[:zakat] }
  end

  test "a left-out holding comes off its account, and the parts add up to the account" do
    brokerage = account("Brokerage", Investment.new(subtype: "brokerage"), { 400 => 10_000 })
    apple = holding(brokerage, "AAPL", 6_000)
    holding(brokerage, "VTI", 3_000) # + 1,000 cash

    row = calculate.account_shares.find { |r| r[:account] == brokerage }
    assert_equal BigDecimal("250"), row[:zakat]
    assert_equal [ 150, 75 ], row[:holdings].map { |h| h[:zakat].to_i }
    assert_equal BigDecimal("25"), row[:cash][:zakat]

    brokerage.zakat_holding_exclusions.create!(security: apple)
    result = calculate
    row = result.account_shares.find { |r| r[:account] == brokerage }
    assert_equal BigDecimal("4000"), result.money_value, "10,000 less the 6,000 of AAPL"
    assert_equal BigDecimal("100"), row[:zakat]
    assert_equal 0, row[:holdings].find { |h| h[:ticker] == "AAPL" }[:zakat]
    assert_equal row[:zakat], row[:holdings].sum { |h| h[:zakat] } + row[:cash][:zakat]
  end

  test "a change made by hand takes money off an account or adds to it, with its note kept" do
    bank = account("Bank", Depository.new(subtype: "checking"), { 400 => 10_000 })
    adjustment = bank.create_zakat_amount_adjustment!(amount: -500, note: "Held for my brother")

    result = calculate
    item = result.line_items.find { |i| i[:account] == bank }
    assert_equal BigDecimal("9500"), item[:value]
    assert_equal BigDecimal("-500"), item[:adjusted_by]
    assert_equal BigDecimal("9500"), result.money_value
    row = result.to_details["line_items"].find { |i| i["account_id"] == bank.id }
    assert_equal "Held for my brother", row["adjustment_note"]

    adjustment.update!(amount: 1_500, note: "Cash at home")
    assert_equal BigDecimal("11500"), calculate.money_value

    adjustment.update!(amount: -20_000)
    assert_equal 0, calculate.line_items.find { |i| i[:account] == bank }[:value], "never takes off more than the account holds"
  end

  test "a change made by hand to an investment account is its own part, so the parts still add up" do
    brokerage = account("Brokerage", Investment.new(subtype: "brokerage"), { 400 => 10_000 })
    holding(brokerage, "AAPL", 6_000)
    holding(brokerage, "VTI", 3_000) # + 1,000 cash
    brokerage.create_zakat_amount_adjustment!(amount: -2_000)

    result = calculate
    row = result.account_shares.find { |r| r[:account] == brokerage }
    assert_equal BigDecimal("8000"), result.money_value
    assert_equal BigDecimal("-2000"), row[:adjusted][:value]
    assert_equal row[:zakat], row[:holdings].sum { |h| h[:zakat] } + row[:cash][:zakat] + row[:adjusted][:zakat]
  end

  private
    def holding(account, ticker, amount)
      security = Security.create!(ticker: ticker, name: ticker)
      account.holdings.create!(security: security, date: @today, qty: 1, price: amount, amount: amount, currency: "USD")
      security
    end

    def calculate
      Zakat::Calculator.new(user: @user, profile: @profile.reload, as_of: @today).call
    end

    def account(name, accountable, history, purpose: nil)
      account = @family.accounts.create!(name: name, accountable: accountable, currency: "USD",
                                         balance: history.min_by(&:first).last, owner: @user)
      account.balances.delete_all
      history.each { |days_ago, amount| create_balance(account: account, date: @today - days_ago, balance: amount) }
      account.create_zakat_setting!(purpose: purpose) if purpose
      account
    end

    def metal(name, purpose, grams, purity)
      account = @family.accounts.create!(name: name, accountable: OtherAsset.new, currency: "USD", balance: 1, owner: @user)
      account.create_zakat_setting!(purpose: purpose, metal_grams: grams, metal_purity: purity.round(4))
    end

    def pay(amount, due_on, statement: nil)
      @user.zakat_payments.create!(amount: amount, paid_on: @today, hawl_due_on: due_on, statement: statement)
    end
end
