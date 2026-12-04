# Changes one account's zakat purpose in place, from the "What counts"
# accordion on the dashboard.
class Zakat::AccountSettingsController < ApplicationController
  include ZakatProfiled

  def update
    account = Current.user.family.accounts.where(owner_id: Current.user.id).find(params[:id])
    setting = account.zakat_setting || account.build_zakat_setting

    setting.update(purpose: params.require(:purpose))
    # The form sits inside the "zakat_results" Turbo Frame, so following this
    # redirect only swaps that frame: no full reload, scroll stays put, and
    # the group being edited stays open.
    redirect_to zakat_path(open: params[:open].presence), status: :see_other
  end
end
