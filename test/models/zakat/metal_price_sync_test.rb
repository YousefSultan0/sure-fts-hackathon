require "test_helper"

class Zakat::MetalPriceSyncTest < ActiveSupport::TestCase
  # Stands in for the HTTP feed: fixed prices per troy ounce.
  class FakeFeed
    attr_reader :daily_calls

    def initialize(live: true)
      @live = live
      @daily_calls = []
    end

    def daily(date, currencies:)
      @daily_calls << date
      file_date = date == :latest ? Date.current : date
      [ file_date, { "XAU" => currencies.to_h { |c| [ c, BigDecimal("3110.34768") ] },
                     "XAG" => currencies.to_h { |c| [ c, BigDecimal("31.1034768") ] } } ]
    end

    def live(metal, _currency)
      return nil unless @live

      metal == "XAU" ? BigDecimal("3732.417216") : nil
    end
  end

  setup do
    @user = users(:family_member)
    @profile = @user.create_zakat_profile!(currency: "USD", nisab_basis: "silver")
  end

  test "stores gold and silver as XAU/XAG rates that the nisab reads" do
    Zakat::MetalPriceSync.new(currencies: [ "USD" ], feed: FakeFeed.new(live: false), backfill: false).run

    result = Zakat::Calculator.new(user: @user, profile: @profile).call
    assert_in_delta 100.0, result.prices[:gold_per_gram].to_f, 0.0001, "3,110.35 per ounce = 100 per gram"
    assert_in_delta 1.0, result.prices[:silver_per_gram].to_f, 0.0001
    assert_in_delta 595.0, result.nisab_amount.to_f, 0.001, "silver nisab: 595 g x 1.00"
    assert_equal Date.current, result.prices[:prices_as_of]
  end

  test "today's live spot price replaces the daily file for today" do
    Zakat::MetalPriceSync.new(currencies: [ "USD" ], feed: FakeFeed.new, backfill: false).run

    rate = ExchangeRate.find_by(from_currency: "XAU", to_currency: "USD", date: Date.current)
    assert_in_delta 3732.417216, rate.rate.to_f, 0.0001
  end

  test "a manual price on the profile overrides the live price" do
    Zakat::MetalPriceSync.new(currencies: [ "USD" ], feed: FakeFeed.new(live: false), backfill: false).run
    @profile.update!(silver_price_per_gram: 2)

    assert_in_delta 1190.0, Zakat::Calculator.new(user: @user, profile: @profile).call.nisab_amount.to_f, 0.001
  end

  test "backfill fetches only dates not stored yet" do
    feed = FakeFeed.new(live: false)
    Zakat::MetalPriceSync.new(currencies: [ "USD" ], feed: feed).run
    first_run = feed.daily_calls.size

    feed2 = FakeFeed.new(live: false)
    Zakat::MetalPriceSync.new(currencies: [ "USD" ], feed: feed2).run

    assert_operator first_run, :>, 1
    assert_empty (feed.daily_calls - [ :latest ]) & (feed2.daily_calls - [ :latest ]), "a second run never refetches a stored date"
  end

  test "a failing feed stores nothing and does not raise" do
    feed = FakeFeed.new
    feed.define_singleton_method(:daily) { |*_args, **_kw| raise Zakat::MetalPriceFeed::Error, "offline" }

    assert_equal 0, Zakat::MetalPriceSync.new(currencies: [ "USD" ], feed: feed).run
  end

  test "a page does not fetch when yesterday's price is stored" do
    ExchangeRate.create!(from_currency: "XAU", to_currency: "USD", date: Date.current - 1, rate: 3_000)
    Zakat::MetalPriceSync.any_instance.expects(:run).never

    Zakat::MetalPriceSync.ensure_fresh!(@profile)
  end

  test "after a failed fetch, pages wait before trying again" do
    Zakat::MetalPriceSync.any_instance.expects(:run).returns(0)
    Rails.cache.expects(:write).with("zakat-metal-prices-failed:USD", true, expires_in: Zakat::MetalPriceSync::RETRY_AFTER)

    Zakat::MetalPriceSync.ensure_fresh!(@profile)
  end
end
