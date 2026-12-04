# The always-on zakat dashboard: where the current hawl stands, whether the
# user is above the nisab, the running estimate and past statements.
class ZakatController < ApplicationController
  include ZakatProfiled

  before_action :require_zakat_profile!

  def show
    @result = Zakat::Calculator.new(user: Current.user, profile: @profile).call
    Zakat::Summary.record(Current.user, @result)
    @notifications = Current.user.zakat_notifications.unread.recent.limit(5)
    @statements = Current.user.zakat_statements.recent.includes(:payments).limit(10)
    @current_statement = @statements.find { |s| s.hijri_year == Zakat::Hijri.from_date(Date.current).year }
    @breadcrumbs = zakat_breadcrumbs
  end
end
