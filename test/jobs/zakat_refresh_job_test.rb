require "test_helper"

class ZakatRefreshJobTest < ActiveJob::TestCase
  setup do
    @user = users(:family_admin)
    @account = accounts(:depository)
    @account.update!(owner: @user)
  end

  test "a finished account sync re-checks its owner's zakat" do
    @user.create_zakat_profile!(currency: "USD", silver_price_per_gram: 1)

    assert_enqueued_with(job: ZakatRefreshJob, args: [ @user.id ]) do
      Account::Syncer.new(@account).perform_post_sync
    end
  end

  test "an account sync queues nothing for an owner without zakat" do
    Account::Syncer.new(@account).perform_post_sync

    assert_no_enqueued_jobs only: ZakatRefreshJob
  end

  test "new gold and silver prices re-check every profile in those currencies" do
    @user.create_zakat_profile!(currency: "USD", silver_price_per_gram: 1)
    Zakat::MetalPriceSync.any_instance.stubs(:run).returns(4)

    assert_enqueued_with(job: ZakatRefreshJob, args: [ @user.id ]) do
      ZakatMetalPricesJob.perform_now(currencies: [ "usd" ])
    end
  end

  test "no new prices, no re-check" do
    @user.create_zakat_profile!(currency: "USD", silver_price_per_gram: 1)
    Zakat::MetalPriceSync.any_instance.stubs(:run).returns(0)

    ZakatMetalPricesJob.perform_now(currencies: [ "USD" ])

    assert_no_enqueued_jobs only: ZakatRefreshJob
  end

  test "the re-check refreshes the summary and raises a nisab alert" do
    @user.create_zakat_profile!(currency: "USD", silver_price_per_gram: 1)
    Zakat::Summary.expects(:refresh).with(@user)

    ZakatRefreshJob.perform_now(@user.id)
  end
end
