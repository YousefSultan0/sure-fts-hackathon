require "test_helper"

# Worked examples published by zakat authorities, reproduced in Sure and
# checked against the published answer.
#
# Sources:
# - ZATCA, "Zakat Jurisprudence of Individuals" (Saudi Zakat, Tax and Customs
#   Authority): https://www.zatca.gov.sa/en/HelpCenter/guidelines/Documents/ZakatJurisIndivisuals.pdf
# - NZF, deductible liabilities: https://nzf.org.uk/knowledge/payment-of-zakat-deductible-liabilities/
# - IFG, funds: https://www.islamicfinanceguru.com/articles/calculate-zakat-on-funds-pension-funds-mutual-funds-index-funds-etc
# - SeekersGuidance, long-term investments:
#   https://seekersguidance.org/answers/hanafi-fiqh/how-is-zakat-calculated-on-long-term-investments/
#
# Every account is held for more than a lunar year, so the hawl is complete.
class Zakat::RealWorldExamplesTest < ActiveSupport::TestCase
  include BalanceTestHelper

  setup do
    @user = users(:family_member)
    @family = @user.family
  end

  # ZATCA 3.1: "25000 ÷ 40 = 625 riyals."
  test "ZATCA: 25,000 riyals in cash owes 625" do
    profile(currency: "SAR", silver: 1, gold: 70)
    account("Cash", Depository.new, 25_000, currency: "SAR")

    assert_equal BigDecimal("625"), result.total_due
  end

  # ZATCA 3.2: 150 g of gold at 70 riyals per gram -> 10,500 -> 262.5.
  test "ZATCA: 150 g of gold at 70 riyals a gram owes 262.5" do
    profile(currency: "SAR", silver: 1, gold: 70)
    metal("Gold", purpose: "gold_bullion", grams: 150, purity: 1, currency: "SAR")

    assert_equal BigDecimal("10500"), result.metal_value(:gold)
    assert_equal BigDecimal("262.5"), result.metal_due(:gold)
  end

  # ZATCA 3.2.1: (weight x karat x price x 2.5%) / 24. 120 g of 21k at 70:
  # 120 x 21 x 70 x 0.025 / 24 = 183.75.
  test "ZATCA: gold mixed with other metals is counted by karat" do
    profile(currency: "SAR", silver: 1, gold: 70)
    metal("Bangles", purpose: "jewelry_stored", grams: 120, purity: BigDecimal(21) / 24, currency: "SAR")

    assert_equal BigDecimal("105"), result.metal_grams(:gold)
    assert_equal BigDecimal("183.75"), result.metal_due(:gold)
  end

  # ZATCA 3.2.2: jewelry for personal use is exempt (also the Shafi'i view).
  test "ZATCA: jewelry worn for personal use owes nothing" do
    profile(currency: "SAR", silver: 1, gold: 70)
    metal("Wedding set", purpose: "jewelry_worn", grams: 300, purity: 1, currency: "SAR")

    assert_equal 0, result.total_due
  end

  # ZATCA 3.4 A: 10,000 cash + 2,000 owed by an able debtor -> zakat on 12,000.
  test "ZATCA: a debt owed by an able debtor is added" do
    profile(currency: "SAR", silver: 1, gold: 70)
    account("Cash", Depository.new, 10_000, currency: "SAR")
    account("Loan to Ali", OtherAsset.new, 2_000, currency: "SAR", purpose: "receivable_expected")

    assert_equal BigDecimal("12000"), result.money_value
    assert_equal BigDecimal("300"), result.total_due
  end

  # ZATCA 3.4 B: the debtor won't pay -> zakat on the 10,000 only.
  test "ZATCA: a doubtful debt is left out until received" do
    profile(currency: "SAR", silver: 1, gold: 70)
    account("Cash", Depository.new, 10_000, currency: "SAR")
    account("Loan to Sami", OtherAsset.new, 2_000, currency: "SAR", purpose: "receivable_doubtful")

    assert_equal BigDecimal("250"), result.total_due
  end

  # ZATCA 3.4 second type (and the Shafi'i new school): 10,000 cash, owes
  # 2,000 -> zakat on the full 10,000.
  test "ZATCA: debts the payer owes are not deducted" do
    profile(currency: "SAR", silver: 1, gold: 70)
    account("Cash", Depository.new, 10_000, currency: "SAR")
    account("Owed to a friend", OtherLiability.new, 2_000, currency: "SAR")

    assert_equal BigDecimal("250"), result.total_due
  end

  # ZATCA 3.5: silver nisab 200; goods 150 alone owe nothing; with 70 cash
  # the total 220 reaches the nisab and is zakatable.
  test "ZATCA: trade goods below the nisab, then completed by cash" do
    profile(currency: "SAR", silver: BigDecimal(200) / 595, gold: 70)
    account("Shop stock", OtherAsset.new, 150, currency: "SAR", purpose: "resale")
    assert_equal 0, result.total_due, "150 alone is below the 200 nisab"

    account("Cash", Depository.new, 70, currency: "SAR")
    assert_equal BigDecimal("5.5"), result.total_due, "220 / 40"
  end

  # ZATCA 3.5.2: 20 pieces at today's price of 15 -> 300 -> 7.5.
  test "ZATCA: trade goods are valued at today's market price" do
    profile(currency: "SAR", silver: BigDecimal(200) / 595, gold: 70)
    account("Remaining stock", OtherAsset.new, 300, currency: "SAR", purpose: "resale")

    assert_equal BigDecimal("7.5"), result.total_due
  end

  # ZATCA investment funds held for trading: 100 units x 20 = 2,000 -> 50.
  test "ZATCA: fund units held for trading owe 2.5% of their value" do
    profile(currency: "SAR", silver: 1, gold: 70)
    account("Fund units", Investment.new(subtype: "mutual_fund"), 2_000, currency: "SAR", purpose: "trading")

    assert_equal BigDecimal("50"), result.total_due
  end

  # ZATCA 1.4.1 / nisab: when gold nisab is 1,000 and silver 200, banknotes
  # use the lower one -> 300 riyals in cash is zakatable.
  test "ZATCA: the lower nisab applies to cash" do
    profile(currency: "SAR", silver: BigDecimal(200) / 595, gold: BigDecimal(1000) / 85, basis: "lower")
    account("Cash", Depository.new, 300, currency: "SAR")

    # Per-gram prices are stored to 4 decimals (0.3361), so 595 g -> 199.98.
    assert_in_delta 200, result.nisab_amount.to_f, 0.05
    assert_equal :silver, result.nisab_metal
    assert_equal BigDecimal("7.5"), result.total_due
  end

  # NZF: "£10,000 today and £12,000 of mortgage payments ... pay £250 of
  # Zakat on £10,000" (the no-deduction view, which is the Shafi'i one).
  test "NZF: a mortgage is not deducted in the Shafi'i school" do
    profile(currency: "GBP", silver: 1, gold: 80)
    account("Savings", Depository.new, 10_000, currency: "GBP")
    account("Mortgage", Loan.new(subtype: "mortgage"), 180_000, currency: "GBP")

    assert_equal BigDecimal("250"), result.total_due
  end

  # IFG: long-term fund £4,000 -> 25% proxy -> £25.
  test "IFG: a long-term fund pays 2.5% on 25% of its value" do
    profile(currency: "GBP", silver: 1, gold: 80)
    account("Index fund", Investment.new(subtype: "brokerage"), 4_000, currency: "GBP", purpose: "long_term")
    account("Savings", Depository.new, 1_000, currency: "GBP")

    assert_equal BigDecimal("50"), result.total_due, "£25 on the fund + £25 on £1,000 savings"
  end

  # SeekersGuidance: $100,000 trading portfolio -> $2,500.
  test "SeekersGuidance: a trading portfolio pays 2.5% of market value" do
    profile(currency: "USD", silver: 1, gold: 100)
    account("Brokerage", Investment.new(subtype: "brokerage"), 100_000, currency: "USD", purpose: "trading")

    assert_equal BigDecimal("2500"), result.total_due
  end

  # NZF publishes the nisab on 612.36 g of silver (the South Asian tola
  # standard): at £1.026/g that is £628.28 (NZF's published figure).
  test "NZF: the 612.36 g tola standard gives NZF's published silver nisab" do
    profile(currency: "GBP", silver: BigDecimal("1.026"), gold: 80, standard: "tola")

    assert_in_delta 628.28, result.nisab_amount.to_f, 0.01
  end

  # NZF today: gold £83.37/g on 87.48 g -> published £7,292.94 (NZF rounds
  # the displayed per-gram price, hence the small tolerance).
  test "NZF: the 87.48 g tola standard gives NZF's published gold nisab" do
    profile(currency: "GBP", silver: BigDecimal("1.026"), gold: BigDecimal("83.37"), basis: "gold", standard: "tola")

    assert_in_delta 7292.94, result.nisab_amount.to_f, 0.5
  end

  # A foreign-currency account is converted at the stored rate.
  test "an account in another currency is converted to the zakat currency" do
    profile(currency: "USD", silver: 1, gold: 100)
    ExchangeRate.create!(from_currency: "EUR", to_currency: "USD", date: Date.current - 400, rate: 1.1)
    account("Euro savings", Depository.new, 10_000, currency: "EUR")

    assert_equal BigDecimal("11000"), result.money_value
    assert_equal BigDecimal("275"), result.total_due
  end

  # An overdraft is a debt: it must not reduce zakat on other cash.
  test "an overdrawn account does not reduce zakat on other money" do
    profile(currency: "USD", silver: 1, gold: 100)
    account("Savings", Depository.new, 10_000, currency: "USD")
    account("Checking", Depository.new, -2_000, currency: "USD")

    assert_equal BigDecimal("10000"), result.money_value
    assert_equal BigDecimal("250"), result.total_due
  end

  # Exactly at the nisab is enough.
  test "wealth exactly at the nisab is zakatable" do
    profile(currency: "USD", silver: 1, gold: 100)
    account("Cash", Depository.new, 595, currency: "USD")

    assert result.money_meets_nisab?
    assert_equal BigDecimal("14.875"), result.total_due
  end

  # Accounts owned by another family member are theirs, not this user's.
  test "another family member's accounts are not counted" do
    profile(currency: "USD", silver: 1, gold: 100)
    account("My savings", Depository.new, 1_000, currency: "USD")
    other = @family.accounts.create!(name: "Spouse savings", accountable: Depository.new, currency: "USD",
                                     balance: 50_000, owner: users(:family_admin))
    other.balances.delete_all
    create_balance(account: other, date: Date.current - 400, balance: 50_000)

    assert_equal BigDecimal("25"), result.total_due
  end

  private
    def profile(currency:, silver:, gold:, basis: "silver", standard: "standard")
      @profile = @user.create_zakat_profile!(currency: currency, nisab_basis: basis, nisab_standard: standard,
                                             silver_price_per_gram: silver, gold_price_per_gram: gold)
    end

    def result
      Zakat::Calculator.new(user: @user, profile: @profile.reload).call
    end

    def account(name, accountable, amount, currency:, purpose: nil)
      account = @family.accounts.create!(name: name, accountable: accountable, currency: currency,
                                         balance: amount, owner: @user)
      account.balances.delete_all
      create_balance(account: account, date: Date.current - 400, balance: amount)
      account.create_zakat_setting!(purpose: purpose) if purpose
      account
    end

    def metal(name, purpose:, grams:, purity:, currency:)
      account = @family.accounts.create!(name: name, accountable: OtherAsset.new, currency: currency,
                                         balance: 1, owner: @user)
      account.create_zakat_setting!(purpose: purpose, metal_grams: grams, metal_purity: purity.round(4))
      account
    end
end
