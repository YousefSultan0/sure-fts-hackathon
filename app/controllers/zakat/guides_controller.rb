# How Sure calculates zakat, rendered from docs/zakat/guide.md in the
# settings layout next to Sure's own Guides page. Headings carry ids
# (#nisab, #zakat-year, ...) so the "?" hints can link to a section.
class Zakat::GuidesController < ApplicationController
  include ZakatProfiled

  layout "settings"

  def show
    @breadcrumbs = [
      [ t("breadcrumbs.home"), root_path ],
      [ t("breadcrumbs.zakat"), zakat_path ],
      [ t("breadcrumbs.zakat_guide"), nil ]
    ]
    @guide_content = self.class.render_guide
  end

  # filter_html drops any raw HTML in the file, so the output is only the
  # markup Redcarpet generates and is safe to render as is.
  def self.render_guide
    markdown = Redcarpet::Markdown.new(Redcarpet::Render::HTML.new(with_toc_data: true, filter_html: true), autolink: true, tables: true)
    markdown.render(Rails.root.join("docs/zakat/guide.md").read)
  end
end
