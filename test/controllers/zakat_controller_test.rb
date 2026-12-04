require "test_helper"

class ZakatControllerTest < ActionDispatch::IntegrationTest
  include BalanceTestHelper

  setup do
    @user = users(:family_admin)
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => true))
    sign_in @user
    ensure_tailwind_build
  end

  test "redirects users without preview access" do
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => false))

    get zakat_url

    assert_redirected_to root_path
  end

  test "sends a first-time user to setup" do
    get zakat_url

    assert_redirected_to edit_zakat_setup_path
  end

  test "setup creates the profile and starts the review" do
    get edit_zakat_setup_url
    assert_response :success

    patch zakat_setup_url, params: { zakat_profile: { nisab_basis: "silver", currency: "USD", silver_price_per_gram: "1" } }

    assert_redirected_to zakat_review_path(step: 1)
    assert_equal "silver", @user.reload.zakat_profile.nisab_basis
  end

  test "dashboard renders the hawl, nisab and breakdown" do
    create_profile

    get zakat_url

    assert_response :success
    assert_match I18n.t("zakat.summary.year"), response.body
    assert_match I18n.t("zakat.breakdown.counts"), response.body
  end

  test "review wizard saves purposes, shows the result and finalizes a statement" do
    create_profile
    vehicle = accounts(:vehicle)

    get zakat_review_url(step: 1)
    assert_response :success

    patch zakat_review_url, params: { settings: { vehicle.id => { purpose: "resale" } } }
    assert_redirected_to zakat_review_path(step: 2)
    assert_equal "resale", vehicle.reload.zakat_setting.purpose

    get zakat_review_url(step: 2)
    assert_response :success

    get zakat_review_url(step: 3)
    assert_response :success

    assert_difference -> { @user.zakat_statements.count }, 1 do
      post zakat_review_url, params: { metals_held_full_year: "1" }
    end
    statement = @user.zakat_statements.last
    assert_redirected_to zakat_statement_path(statement)
  end

  test "finalizing requires confirming metals were held a full year" do
    create_profile

    assert_no_difference -> { ZakatStatement.count } do
      post zakat_review_url
    end
    assert_redirected_to zakat_review_path(step: 3)
  end

  test "payments are recorded against a statement" do
    create_profile
    post zakat_review_url, params: { metals_held_full_year: "1" }
    statement = @user.zakat_statements.last

    post zakat_statement_payments_url(statement), params: { zakat_payment: { amount: "10", paid_on: Date.current } }

    assert_redirected_to zakat_statement_path(statement)
    assert_equal BigDecimal("10"), statement.reload.paid_amount

    get zakat_statement_url(statement)
    assert_response :success
  end

  test "another user's statement is not reachable" do
    other = users(:family_member)
    other_profile = other.create_zakat_profile!(currency: "USD", silver_price_per_gram: 1)
    statement = ZakatStatement.record!(user: other, result: Zakat::Calculator.new(user: other, profile: other_profile).call)

    get zakat_statement_url(statement)

    assert_response :not_found
  end

  test "the plan hub shows the zakat card" do
    get plan_url

    assert_response :success
    assert_match I18n.t("plans.zakat_card.set_up"), response.body

    create_profile
    get plan_url
    assert_response :success
    assert_select "a[href=?]", zakat_path
  end

  private
    def create_profile
      @user.create_zakat_profile!(currency: "USD", nisab_basis: "silver", silver_price_per_gram: 1, gold_price_per_gram: 100)
    end
end
