require "test_helper"

# Shafi'i calculation cases. Prices are set by hand on the profile so every
# figure can be checked on paper:
#   silver 1.00 / g  -> money nisab 595.00 (silver basis)
#   gold 100.00 / g  -> gold nisab 85 g = 8,500.00
class Zakat::CalculatorTest < ActiveSupport::TestCase
  include BalanceTestHelper, EntriesTestHelper

  setup do
    # family_member owns no fixture accounts, so each test controls exactly
    # what the calculation sees.
    @user = users(:family_member)
    @family = @user.family
    @profile = @user.create_zakat_profile!(currency: "USD", nisab_basis: "silver",
                                           silver_price_per_gram: 1, gold_price_per_gram: 100)
    @today = Date.current
  end

  test "below the nisab nothing is due and the hawl has not started" do
    cash_account(balances: { 400 => 500 })

    result = calculate

    assert result.hawl.below_nisab?
    assert_nil result.hawl.started_on
    assert_equal 0, result.total_due
    assert_equal 0, result.money_estimate
  end

  test "a full year above the nisab makes 2.5% due" do
    cash_account(balances: { 400 => 1_000 })

    result = calculate

    assert result.hawl.complete?
    assert_equal BigDecimal("25"), result.total_due
    assert_equal 0, result.total_advance
  end

  test "a dip below the nisab restarts the hawl" do
    cash_account(balances: { 400 => 1_000, 100 => 500, 99 => 1_000 })

    result = calculate

    assert result.hawl.running?
    assert_equal @today - 99, result.hawl.started_on
    assert_equal @today - 99 + 354, result.hawl.completes_on
    assert_equal 0, result.total_due
    assert_equal BigDecimal("25"), result.money_estimate
  end

  test "money received during the year is an advance, not yet due" do
    cash_account(balances: { 400 => 1_000, 30 => 3_000 })

    result = calculate

    assert result.hawl.complete?
    assert_equal BigDecimal("25"), result.total_due, "only the 1,000 held all year is due"
    assert_equal BigDecimal("50"), result.total_advance, "the newer 2,000 is recommended in advance"
  end

  test "debts are listed but not deducted" do
    cash_account(balances: { 400 => 1_000 })
    loan = @family.accounts.create!(name: "Car loan", accountable: Loan.new, currency: "USD", balance: 5_000, owner: @user)

    result = calculate

    assert_includes result.debts.map { |item| item[:account] }, loan
    assert_equal BigDecimal("5000"), result.debt_total
    assert_equal 0, result.deductible_debts
    assert_equal BigDecimal("25"), result.total_due
  end

  test "worn jewelry is exempt and stored jewelry counts by pure weight" do
    metal_account("Wedding set", purpose: "jewelry_worn", grams: 200, purity: "0.875")
    metal_account("Saved bangles", purpose: "jewelry_stored", grams: 100, purity: "0.875")

    result = calculate

    assert_equal BigDecimal("87.5"), result.metal_grams(:gold)
    assert result.metal_meets_nisab?(:gold)
    assert_equal BigDecimal("218.75"), result.metal_due(:gold)
    assert_equal [ "Wedding set" ], result.items_in(:exempt).map { |item| item[:account].name }
  end

  test "gold and silver are not combined to reach a nisab" do
    metal_account("Gold coins", purpose: "gold_bullion", grams: 80, purity: "1.0")
    metal_account("Silver bars", purpose: "silver_bullion", grams: 590, purity: "1.0")

    result = calculate

    assert_not result.metal_meets_nisab?(:gold)
    assert_not result.metal_meets_nisab?(:silver)
    assert_equal 0, result.total_due
  end

  test "personal-use property and vehicles are exempt" do
    cash_account(balances: { 400 => 1_000 })
    @family.accounts.create!(name: "Home", accountable: Property.new, subtype: "single_family_home", currency: "USD", balance: 300_000, owner: @user)
    @family.accounts.create!(name: "Car", accountable: Vehicle.new, currency: "USD", balance: 20_000, owner: @user)

    result = calculate

    assert_equal %w[Car Home], result.items_in(:exempt).map { |item| item[:account].name }.sort
    assert_equal BigDecimal("1000"), result.money_value
  end

  test "property bought to resell is counted as trade goods" do
    land = @family.accounts.create!(name: "Plot", accountable: Property.new, subtype: "plot", currency: "USD", balance: 10_000, owner: @user)
    land.balances.delete_all
    create_balance(account: land, date: @today - 400, balance: 10_000)
    land.create_zakat_setting!(purpose: "resale")

    result = calculate

    assert_equal BigDecimal("10000"), result.money_value
    assert_equal BigDecimal("250"), result.total_due
  end

  test "interest is reported for purification and never counted as zakat" do
    account = cash_account(balances: { 400 => 1_000 })
    create_transaction(account: account, name: "Savings interest", amount: -12, date: @today - 10)

    result = calculate

    assert_equal BigDecimal("12"), result.purification[:total]
    assert_equal BigDecimal("25"), result.total_due
  end

  test "missing metal prices mark the result incomplete" do
    @profile.update!(silver_price_per_gram: nil, gold_price_per_gram: nil)
    ExchangeRate.stubs(:find_or_fetch_rate).returns(nil)
    cash_account(balances: { 400 => 1_000 })

    assert calculate.incomplete?
  end

  private
    def calculate
      Zakat::Calculator.new(user: @user, profile: @profile.reload, as_of: @today).call
    end

    # balances: { days_ago => amount }, carried forward until the next entry.
    def cash_account(balances:)
      account = @family.accounts.create!(name: "Savings", accountable: Depository.new, currency: "USD",
                                         balance: balances.min_by { |days_ago, _| days_ago }.last, owner: @user)
      account.balances.delete_all
      balances.each { |days_ago, amount| create_balance(account: account, date: @today - days_ago, balance: amount) }
      account
    end

    def metal_account(name, purpose:, grams:, purity:)
      account = @family.accounts.create!(name: name, accountable: OtherAsset.new, currency: "USD", balance: 1, owner: @user)
      account.create_zakat_setting!(purpose: purpose, metal_grams: grams, metal_purity: purity)
      account
    end
end
