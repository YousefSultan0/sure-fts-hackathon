class Zakat::PaymentsController < ApplicationController
  include ZakatProfiled

  before_action :set_statement

  def create
    payment = @statement.payments.new(payment_params)
    if payment.save
      redirect_to zakat_statement_path(@statement), notice: t(".success")
    else
      redirect_to zakat_statement_path(@statement), alert: payment.errors.full_messages.to_sentence
    end
  end

  def destroy
    @statement.payments.find(params[:id]).destroy!
    redirect_to zakat_statement_path(@statement), notice: t(".success")
  end

  private
    def set_statement
      @statement = Current.user.zakat_statements.find(params[:statement_id])
    end

    def payment_params
      params.require(:zakat_payment).permit(:amount, :paid_on, :note)
    end
end
