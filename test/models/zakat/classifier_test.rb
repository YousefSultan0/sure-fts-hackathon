require "test_helper"

class Zakat::ClassifierTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
  end

  test "defaults follow the account type" do
    assert_equal "cash", default_for(Depository.new)
    assert_equal "cash", default_for(Crypto.new)
    assert_equal "personal_use", default_for(Vehicle.new)
    assert_equal "personal_use", default_for(Property.new, subtype: "single_family_home")
    assert_equal "rental", default_for(Property.new, subtype: "investment_property")
    assert_equal "trading", default_for(Investment.new, subtype: "brokerage")
    assert_equal "retirement_locked", default_for(Investment.new, subtype: "401k")
    assert_equal "gold_bullion", default_for(Investment.new, subtype: "gold_etf")
    assert_equal "exclude", default_for(OtherAsset.new)
    assert_equal "debt", default_for(Loan.new)
  end

  test "a saved purpose overrides the default" do
    account = @family.accounts.build(accountable: Vehicle.new, currency: "USD", balance: 1)
    setting = ZakatAccountSetting.new(account: account, purpose: "resale")

    assert_equal :money, Zakat::Classifier.new(account, setting: setting).pool
  end

  test "a purpose that does not fit the account is rejected" do
    account = @family.accounts.create!(name: "Car", accountable: Vehicle.new, currency: "USD", balance: 1)
    setting = ZakatAccountSetting.new(account: account, purpose: "jewelry_worn")

    assert_not setting.valid?
  end

  test "an other asset without a purpose needs review" do
    account = @family.accounts.build(accountable: OtherAsset.new, currency: "USD", balance: 1)

    assert Zakat::Classifier.new(account, setting: nil).needs_review?
  end

  private
    def default_for(accountable, subtype: nil)
      account = @family.accounts.build(accountable: accountable, subtype: subtype, currency: "USD", balance: 1)
      Zakat::Classifier.default_purpose_for(account)
    end
end
