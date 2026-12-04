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
      post zakat_review_url
    end
    statement = @user.zakat_statements.last
    assert_redirected_to zakat_statement_path(statement)
  end

  # Issue #2: the due-now amount is editable inline on step 3.
  test "step 3 has no metal-holding checkbox and prefills due now with the estimate" do
    create_profile
    expected = ZakatStatement.calculated_due(Zakat::Calculator.new(user: @user).call).round(2)

    get zakat_review_url(step: 3)

    assert_response :success
    assert_select "input[name=metals_held_full_year]", count: 0
    assert_select "input[name=due_amount][value=?]", expected.to_s("F")
  end

  test "finalizing without the checkbox saves the calculated due amount" do
    create_profile
    expected = ZakatStatement.calculated_due(Zakat::Calculator.new(user: @user).call)

    assert_difference -> { @user.zakat_statements.count }, 1 do
      post zakat_review_url, params: { due_amount: expected.round(2).to_s("F") }
    end
    statement = @user.zakat_statements.last
    assert_equal expected.round(2), statement.due_amount.round(2)
    assert_equal false, statement.details["due_amount_overridden"]
  end

  test "an edited due amount is saved and the calculated one kept for reference" do
    create_profile
    calculated = ZakatStatement.calculated_due(Zakat::Calculator.new(user: @user).call)

    post zakat_review_url, params: { due_amount: "1234.56" }

    statement = @user.zakat_statements.last
    assert_redirected_to zakat_statement_path(statement)
    assert_equal BigDecimal("1234.56"), statement.due_amount
    assert_equal calculated.round(4).to_s, statement.details["calculated_due_amount"]
    assert_equal true, statement.details["due_amount_overridden"]
    assert_not statement.provisional?, "a chosen amount is not recalculated later"
  end

  test "invalid or negative due amounts are rejected" do
    create_profile

    [ "-5", "abc", "" ].each do |bad|
      assert_no_difference -> { ZakatStatement.count }, "accepted #{bad.inspect}" do
        post zakat_review_url, params: { due_amount: bad }
      end
      assert_redirected_to zakat_review_path(step: 3)
    end
  end

  test "payments are recorded against a statement" do
    create_profile
    post zakat_review_url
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
