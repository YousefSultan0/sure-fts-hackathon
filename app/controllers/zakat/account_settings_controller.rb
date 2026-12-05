# Changes one account's zakat purpose in place, from the "What counts"
# accordion on the dashboard.
class Zakat::AccountSettingsController < ApplicationController
  include ZakatProfiled

  def update
    account = owned_accounts.find(params[:id])
    setting = account.zakat_setting || account.build_zakat_setting

    saved = setting.update(purpose: purpose_for(account))
    flash_message = saved ? {} : { alert: setting.errors.full_messages.to_sentence }

    # From the pay wizard's accounts panel: answer with the panel again, so
    # only it (and the amounts it carries) refreshes.
    if params[:return_to] == "pay"
      redirect_to accounts_zakat_payments_path, status: :see_other, **flash_message
    else
      # The form sits inside the "zakat_results" Turbo Frame, so following
      # this redirect only swaps that frame: no full reload, scroll stays put,
      # and the group being edited stays open.
      redirect_to zakat_path(open: params[:open].presence), status: :see_other, **flash_message
    end
  end

  # One holding inside an investment or crypto account, from the pay
  # wizard's accounts panel: include=0 leaves it out of zakat, 1 counts it.
  def holding
    account = owned_accounts.find(params[:id])
    security = account.holdings.find_by!(security_id: params[:security_id]).security

    if params[:include] == "1"
      account.zakat_holding_exclusions.where(security: security).delete_all
    else
      account.zakat_holding_exclusions.find_or_create_by!(security: security)
    end
    redirect_to accounts_zakat_payments_path, status: :see_other
  end

  # A hand-made change to what the account counts, from the "What counts"
  # table: direction "add" or "subtract", a positive amount in the account's
  # currency and a note. Remove, or a blank or zero amount, clears it.
  def adjustment
    account = owned_accounts.find(params[:id])
    adjustment = account.zakat_amount_adjustment || account.build_zakat_amount_adjustment

    amount = params[:amount].to_s.strip
    flash_message = if params[:remove].present? || amount.blank? || amount.to_d.zero?
      adjustment.destroy if adjustment.persisted?
      {}
    elsif adjustment.update(amount: signed_amount(amount), note: params[:note])
      {}
    else
      { alert: adjustment.errors.full_messages.to_sentence }
    end
    redirect_to zakat_path(open: params[:open].presence), status: :see_other, **flash_message
  end

  private
    def owned_accounts
      Current.user.family.accounts.where(owner_id: Current.user.id)
    end

    # Either a purpose picked from the list, or an include switch: off leaves
    # the account out, on puts it back to its usual purpose.
    def purpose_for(account)
      return params.require(:purpose) unless params.key?(:include)

      params[:include] == "1" ? Zakat::Classifier.default_purpose_for(account) : "exclude"
    end

    def signed_amount(amount)
      value = amount.to_d.abs
      params[:direction] == "add" ? value : -value
    end
end
