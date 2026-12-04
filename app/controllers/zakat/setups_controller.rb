class Zakat::SetupsController < ApplicationController
  include ZakatProfiled

  def edit
    @profile = Current.user.zakat_profile || Current.user.build_zakat_profile(currency: Current.family.primary_currency_code)
    @breadcrumbs = zakat_breadcrumbs([ t("zakat.setups.edit.title"), nil ])
  end

  def update
    @profile = Current.user.zakat_profile || Current.user.build_zakat_profile(currency: Current.family.primary_currency_code)
    first_time = @profile.new_record?

    if @profile.update(profile_params)
      redirect_to first_time ? zakat_review_path(step: 1) : zakat_path, notice: t(".success")
    else
      @breadcrumbs = zakat_breadcrumbs([ t("zakat.setups.edit.title"), nil ])
      render :edit, status: :unprocessable_entity
    end
  end

  private
    def profile_params
      params.require(:zakat_profile).permit(:nisab_basis, :currency, :gold_price_per_gram, :silver_price_per_gram, :hawl_start_override, :email_notifications)
    end
end
