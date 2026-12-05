# Records zakat payments. A payment counts toward a zakat year (the day its
# hawl completes), so it can be entered early from the dashboard, before any
# statement exists, or from a finalized statement.
#
# `new` is the pay wizard (amount → date → review) shown in the modal frame;
# `create` answers it with a success step, or the wizard again on errors.
class Zakat::PaymentsController < ApplicationController
  include ZakatProfiled

  before_action :require_zakat_profile!
  before_action :set_statement

  def new
    @context = payment_context
    @payment = ZakatPayment.new(paid_on: Date.current)
  end

  # The accounts panel beside the wizard's review step: each account's share
  # of this year's zakat, with a switch to leave it out or count it again.
  def accounts
    @result = current_result
    @context = payment_context
    render partial: "zakat/payments/accounts", locals: { result: @result, context: @context }
  end

  def create
    @payment = Current.user.zakat_payments.new(payment_params)
    @payment.statement = @statement
    @payment.hawl_due_on = @statement&.hawl_due_on || current_result&.hawl&.completes_on

    if @payment.hawl_due_on.nil?
      @payment.errors.add(:base, t(".no_year"))
      respond_invalid
    elsif @payment.save
      respond_saved
    else
      respond_invalid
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

    def current_result
      @current_result ||= Zakat::Calculator.new(user: Current.user, profile: @profile).call
    end

    # What the wizard needs to show: how much is left and in which currency.
    def payment_context
      if @statement
        total = @statement.total_to_pay
        { currency: @statement.currency, total: total, paid: @statement.paid_amount,
          remaining: @statement.remaining_amount(total), due_now: nil }
      else
        result = current_result
        due_now = [ result.total_due - result.paid, 0 ].max
        { currency: result.currency, total: result.year_total, paid: result.paid, remaining: result.remaining,
          due_now: (due_now if result.hawl.complete? && due_now.positive? && due_now < result.remaining) }
      end
    end

    def modal_request?
      turbo_frame_request_id == "modal"
    end

    def respond_saved
      if modal_request?
        @statement&.reload
        @current_result = nil # computed before the payment was saved
        @context = payment_context
        render :created
      else
        redirect_to back_path, notice: t(".success")
      end
    end

    def respond_invalid
      if modal_request?
        @context = payment_context
        render :new, status: :unprocessable_entity
      else
        redirect_to back_path, alert: @payment.errors.full_messages.to_sentence
      end
    end

    def back_path
      @statement ? zakat_statement_path(@statement) : zakat_path
    end

    def payment_params
      params.require(:zakat_payment).permit(:amount, :paid_on, :note)
    end
end
