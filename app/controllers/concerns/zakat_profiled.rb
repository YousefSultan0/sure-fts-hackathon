# Shared by the zakat controllers: preview gating, the signed-in user's zakat
# profile (setup first when it is missing) and the breadcrumb prefix.
module ZakatProfiled
  extend ActiveSupport::Concern

  included do
    before_action :require_preview_features!
  end

  private
    def require_zakat_profile!
      @profile = Current.user.zakat_profile
      redirect_to edit_zakat_setup_path unless @profile
    end

    def zakat_breadcrumbs(*trail)
      plan_breadcrumb_prefix + [ [ t("breadcrumbs.zakat"), trail.any? ? zakat_path : nil ] ] + trail
    end
end
