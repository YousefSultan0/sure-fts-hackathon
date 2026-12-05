# The always-on zakat dashboard: where the current hawl stands, whether the
# user is above the nisab, the running estimate and past statements.
class ZakatController < ApplicationController
  include ZakatProfiled

  before_action :require_zakat_profile!

  def show
    Zakat::MetalPriceSync.ensure_fresh!(@profile)
    @result = Zakat::Calculator.new(user: Current.user, profile: @profile).call
    Zakat::Summary.record(Current.user, @result)
    @statements = Current.user.zakat_statements.recent.limit(10).to_a
    @statements.each(&:settle!)
    @current_statement = @statements.find { |s| s.hawl_due_on == @result.hawl.completes_on && !s.auto_recorded? }
    @unpaid_years = Zakat::UnpaidYears.new(Current.user).besides(@result)
    @breadcrumbs = zakat_breadcrumbs
  end
end
