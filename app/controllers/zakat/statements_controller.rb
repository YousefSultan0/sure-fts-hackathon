class Zakat::StatementsController < ApplicationController
  include ZakatProfiled

  def show
    @statement = Current.user.zakat_statements.find(params[:id])
    @payments = @statement.payments.chronological
    # Built detached from the association so the blank form object is not
    # counted in the statement's paid total.
    @payment = ZakatPayment.new(statement: @statement, paid_on: Date.current,
                                amount: @statement.remaining_amount.positive? ? @statement.remaining_amount : nil)
    @breadcrumbs = zakat_breadcrumbs([ t("zakat.statements.show.title", year: @statement.hijri_year), nil ])
  end
end
