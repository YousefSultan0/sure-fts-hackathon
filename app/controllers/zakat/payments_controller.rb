# Records zakat payments. A payment counts toward a zakat year (the day its
# hawl completes), so it can be entered early from the dashboard, before any
# statement exists, or from a finalized statement.
class Zakat::PaymentsController < ApplicationController
  include ZakatProfiled

  before_action :require_zakat_profile!
  before_action :set_statement

  def create
    payment = Current.user.zakat_payments.new(payment_params)
    payment.statement = @statement
    payment.hawl_due_on = @statement&.hawl_due_on || current_hawl_due_on

    if payment.hawl_due_on.nil?
      redirect_to back_path, alert: t(".no_year")
    elsif payment.save
      redirect_to back_path, notice: t(".success")
    else
      redirect_to back_path, alert: payment.errors.full_messages.to_sentence
    end
  end

  def destroy
    Current.user.zakat_payments.find(params[:id]).destroy!
    redirect_to back_path, notice: t(".success")
  end

  private
    def set_statement
      @statement = Current.user.zakat_statements.find(params[:statement_id]) if params[:statement_id]
    end

    # The zakat year the user is in now: the day the current hawl completes.
    def current_hawl_due_on
      Zakat::Calculator.new(user: Current.user, profile: @profile).call.hawl.completes_on
    end

    def back_path
      @statement ? zakat_statement_path(@statement) : zakat_path
    end

    def payment_params
      params.require(:zakat_payment).permit(:amount, :paid_on, :note)
    end
end
