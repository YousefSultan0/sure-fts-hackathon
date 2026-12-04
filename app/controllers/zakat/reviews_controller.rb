# The yearly review wizard:
#   1. accounts — confirm what each account is for (its purpose)
#   2. result   — the calculation, line by line, with the hawl
#   3. finalize — confirm metals were held a full year, then freeze a statement
class Zakat::ReviewsController < ApplicationController
  include ZakatProfiled

  STEPS = 1..3

  before_action :require_zakat_profile!

  def show
    @step = params[:step].to_i.clamp(STEPS.min, STEPS.max)
    @calculator = Zakat::Calculator.new(user: Current.user, profile: @profile)
    @accounts = @calculator.accounts
    @result = @calculator.call if @step > 1
    @existing_statement = Current.user.zakat_statements.find_by(hijri_year: Zakat::Hijri.from_date(Date.current).year)
    @breadcrumbs = zakat_breadcrumbs([ t("zakat.reviews.show.title"), nil ])
  end

  # Saves the purposes chosen in step 1.
  def update
    accounts = Zakat::Calculator.new(user: Current.user, profile: @profile).accounts.index_by(&:id)
    errors = []

    ZakatAccountSetting.transaction do
      settings_params(accounts.keys).each do |account_id, attrs|
        account = accounts[account_id] or next
        setting = account.zakat_setting || account.build_zakat_setting
        setting.assign_attributes(
          purpose: attrs[:purpose],
          metal_grams: attrs[:metal_grams].presence,
          metal_purity: attrs[:metal_purity].presence
        )
        errors << account.name unless setting.save
      end
    end

    if errors.any?
      redirect_to zakat_review_path(step: 1), alert: t(".invalid", accounts: errors.to_sentence)
    else
      redirect_to zakat_review_path(step: 2)
    end
  end

  # Finalizes this Hijri year's statement. The user may adjust the "due now"
  # amount inline on step 3; it is saved as the statement's due amount while
  # the calculated figure stays in the snapshot.
  def create
    due_amount = nil
    if params.key?(:due_amount)
      due_amount = parse_amount(params[:due_amount])
      return redirect_to zakat_review_path(step: 3), alert: t(".invalid_amount") if due_amount.nil?
    end

    result = Zakat::Calculator.new(user: Current.user, profile: @profile).call
    if result.incomplete?
      return redirect_to zakat_review_path(step: 2), alert: t(".incomplete")
    end

    statement = ZakatStatement.record!(user: Current.user, result: result, due_amount: due_amount)
    redirect_to zakat_statement_path(statement), notice: t(".success")
  rescue ActiveRecord::RecordInvalid
    redirect_to zakat_path, alert: t(".already_finalized")
  end

  private
    # A finite, non-negative number with at most 2 decimals, or nil.
    def parse_amount(raw)
      value = BigDecimal(raw.to_s.strip.delete(","))
      value.finite? && !value.negative? ? value.round(2) : nil
    rescue ArgumentError, TypeError
      nil
    end

    def settings_params(account_ids)
      allowed = account_ids.map { |id| { id => %i[purpose metal_grams metal_purity] } }
      params.fetch(:settings, ActionController::Parameters.new).permit(*allowed).to_h.transform_values(&:symbolize_keys)
    end
end
