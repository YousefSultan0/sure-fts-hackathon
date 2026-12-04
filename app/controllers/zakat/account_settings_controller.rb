# Changes one account's zakat purpose in place, from the "What counts"
# accordion on the dashboard.
class Zakat::AccountSettingsController < ApplicationController
  include ZakatProfiled

  def update
    account = Current.user.family.accounts.where(owner_id: Current.user.id).find(params[:id])
    setting = account.zakat_setting || account.build_zakat_setting

    if setting.update(purpose: params.require(:purpose))
      redirect_to zakat_path(anchor: "what-counts"), notice: t(".success", name: account.name)
    else
      redirect_to zakat_path(anchor: "what-counts"), alert: setting.errors.full_messages.to_sentence
    end
  end
end
