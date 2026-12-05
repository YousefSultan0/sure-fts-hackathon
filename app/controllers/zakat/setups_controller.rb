class Zakat::SetupsController < ApplicationController
  include ZakatProfiled

  def edit
    @profile = Current.user.zakat_profile || Current.user.build_zakat_profile(currency: Current.family.primary_currency_code)
    @market = market_prices(@profile.currency)
    @breadcrumbs = zakat_breadcrumbs([ t("zakat.setups.edit.title"), nil ])
  end

  def update
    @profile = Current.user.zakat_profile || Current.user.build_zakat_profile(currency: Current.family.primary_currency_code)
    first_time = @profile.new_record?

    if params[:refresh_prices].present?
      # Latest prices only: filling history is left to the daily job, so the
      # button answers within a few seconds.
      written = Zakat::MetalPriceSync.new(currencies: [ @profile.currency ], backfill: false).run
      return redirect_to edit_zakat_setup_path, (written.positive? ? { notice: t(".prices_refreshed") } : { alert: t(".prices_failed") })
    end

    if @profile.update(profile_params)
      ZakatMetalPricesJob.perform_later(currencies: [ @profile.currency ])
      redirect_to first_time ? zakat_review_path(step: 1) : zakat_path, notice: t(".success")
    else
      @breadcrumbs = zakat_breadcrumbs([ t("zakat.setups.edit.title"), nil ])
      render :edit, status: :unprocessable_entity
    end
  end

  private
    # Today's stored market prices per gram, ignoring any manual override.
    def market_prices(currency)
      prices = Zakat::Prices.new(currency: currency, profile: ZakatProfile.new(currency: currency),
                                 from: Date.current - 30, to: Date.current)
      { gold: prices.per_gram(:gold, Date.current), silver: prices.per_gram(:silver, Date.current),
        as_of: prices.rate_date(:gold, Date.current) }
    rescue StandardError
      { gold: nil, silver: nil, as_of: nil }
    end

    def profile_params
      params.require(:zakat_profile).permit(:nisab_basis, :nisab_standard, :currency, :gold_price_per_gram, :silver_price_per_gram, :hawl_start_override, :email_notifications)
    end
end
