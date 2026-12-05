class Zakat::StatementsController < ApplicationController
  include ZakatProfiled

  def show
    @statement = Current.user.zakat_statements.find(params[:id])
    # Finalized early and the due date has passed: confirm the final amount
    # with that day's balances and prices before showing it.
    @statement.settle!
    @total = @statement.total_to_pay
    @payments = @statement.year_payments.chronological
    @breadcrumbs = zakat_breadcrumbs([ t("zakat.statements.show.title", year: @statement.hijri_year), nil ])
  end
end
