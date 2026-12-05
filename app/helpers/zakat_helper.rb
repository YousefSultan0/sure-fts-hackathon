module ZakatHelper
  CHART_WIDTH = 600
  CHART_HEIGHT = 140

  PURITY_OPTIONS = {
    "24k (99.9%)" => "1.0",
    "22k (91.6%)" => "0.9167",
    "21k (87.5%)" => "0.875",
    "18k (75%)" => "0.75",
    "14k (58.5%)" => "0.585",
    "Sterling silver (92.5%)" => "0.925"
  }.freeze

  POOL_STYLES = {
    money: { icon: "wallet", tone: :green, swatch: "bg-success", chip: "bg-success/10 text-success" },
    gold: { icon: "coins", tone: :amber, swatch: "bg-warning", chip: "bg-warning/10 text-warning" },
    silver: { icon: "gem", tone: :gray, swatch: "bg-info", chip: "bg-info/10 text-info" },
    exempt: { icon: "shield-check", tone: :gray, swatch: "bg-surface-inset", chip: "bg-surface-inset text-secondary" },
    excluded: { icon: "hourglass", tone: :amber, swatch: "bg-warning/40", chip: "bg-warning/10 text-warning" },
    liability: { icon: "receipt", tone: :gray, swatch: "bg-destructive/60", chip: "bg-destructive/10 text-destructive" }
  }.freeze

  def zakat_pool_icon(pool) = POOL_STYLES.fetch(pool)[:icon]
  def zakat_pool_tone(pool) = POOL_STYLES.fetch(pool)[:tone]
  # Background class for the pool's bar segment and legend dot.
  def zakat_pool_swatch(pool) = POOL_STYLES.fetch(pool)[:swatch]
  # Background and text classes for the pool's icon tile.
  def zakat_pool_chip(pool) = POOL_STYLES.fetch(pool)[:chip]

  # The figure shown on a "What counts" row header for a pool.
  def zakat_pool_total_label(result, pool)
    case pool
    when :money then zakat_money(result.money_value, result.currency)
    when :gold, :silver then t("zakat.breakdown.grams", grams: number_with_precision(result.metal_grams(pool), precision: 1, strip_insignificant_zeros: true))
    when :liability then zakat_money(result.debt_total, result.currency)
    else
      # Only the rows listed under this group (left-out accounts are shown
      # muted in their usual group, not here).
      listed = result.display_items_in(pool).reject { |item| item[:left_out] }
      zakat_money(listed.sum(BigDecimal("0")) { |item| item[:value].to_d }, result.currency)
    end
  end

  NOTIFICATION_ICONS = { "nisab_reached" => "trending-up", "nisab_lost" => "trending-down", "due_soon" => "calendar", "due_now" => "hand-coins" }.freeze

  def zakat_notification_icon(notification) = NOTIFICATION_ICONS.fetch(notification.kind, "bell")

  # Colour per priority: destructive when due, warning when close, a muted
  # warning when coming up, success for good news. Always paired with a text
  # label, so the colour is never the only signal.
  NOTIFICATION_STYLES = {
    critical: { icon: "bg-destructive/10 text-destructive", accent: "border-destructive", dot: "bg-destructive", label: "text-destructive", badge: "bg-destructive text-inverse", ring: "ring-destructive/40" },
    high: { icon: "bg-warning/10 text-warning", accent: "border-warning", dot: "bg-warning", label: "text-warning", badge: "bg-warning text-inverse", ring: "ring-warning/40" },
    medium: { icon: "bg-warning/5 text-warning", accent: "border-secondary", dot: "bg-warning/60", label: "text-secondary", badge: "bg-inverse text-inverse", ring: "ring-warning/20" },
    positive: { icon: "bg-success/10 text-success", accent: "border-success", dot: "bg-success", label: "text-success", badge: "bg-inverse text-inverse", ring: "ring-success/40" }
  }.freeze

  def zakat_notification_style(priority)
    NOTIFICATION_STYLES.fetch(priority || :positive)
  end

  def zakat_notification_label(notification)
    t("zakat.notifications.priorities.#{notification.kind == "nisab_lost" ? "action" : notification.priority}")
  end

  # A statement's amount right now. A provisional statement for the current
  # zakat year follows the live calculation already on the page.
  def zakat_statement_total(statement, result)
    if statement.provisional? && statement.hawl_due_on == result.hawl.completes_on
      result.year_total
    else
      statement.total_to_pay
    end
  end

  # The nisab "?" text, including the gold/silver prices it was computed with.
  def zakat_nisab_help(result)
    metal = t("zakat.metals.#{result.nisab_metal}")
    text = t("zakat.help.nisab", grams: result.nisab_grams.to_i, metal: metal)
    prices = result.prices
    return text unless prices[:gold_per_gram] || prices[:silver_per_gram]

    source = if prices[:gold_source] == :manual || prices[:silver_source] == :manual
      t("zakat.help.prices_manual")
    elsif prices[:prices_as_of]
      t("zakat.help.prices_live", date: l(prices[:prices_as_of], format: :long))
    else
      ""
    end
    "#{text} #{t("zakat.help.prices",
                gold: prices[:gold_per_gram] ? zakat_money(prices[:gold_per_gram], result.currency) : "—",
                silver: prices[:silver_per_gram] ? zakat_money(prices[:silver_per_gram], result.currency) : "—")} #{source}".strip
  end

  # A money figure that counts up to its value (see zakat_count_up_controller).
  # The final formatted text is rendered server-side, so it reads correctly
  # without JS and its width is reserved before the animation starts.
  def zakat_count_up(amount, currency, key:)
    tag.span(zakat_money(amount, currency), class: "tabular-nums",
             data: { controller: "zakat-count-up", zakat_count_up_value_value: amount.to_f.round(2),
                     zakat_count_up_currency_value: currency, zakat_count_up_key_value: key })
  end

  def zakat_count_up_number(value, key:)
    tag.span(value, class: "tabular-nums",
             data: { controller: "zakat-count-up", zakat_count_up_value_value: value, zakat_count_up_decimals_value: 0,
                     zakat_count_up_key_value: key })
  end

  def zakat_money(amount, currency)
    format_money(Money.new(amount || 0, currency))
  end

  # The "?" that reveals what a figure means, instead of inline hint text.
  # With `guide:` (a section id of docs/zakat/guide.md) the icon also links
  # to that section of the zakat guide for the full explanation.
  # "+$500.00 added" or "−$500.00 taken off", then the user's note.
  def zakat_adjustment_label(amount, currency, note = nil)
    key = amount.to_d.negative? ? "taken_off" : "added"
    label = t("zakat.adjustment.#{key}", amount: zakat_money(amount.to_d.abs, currency))
    [ label, note.presence ].compact.join(" · ")
  end

  def zakat_help(text, guide: nil)
    return render(DS::Tooltip.new(text: text, icon: "circle-help", size: "xs", color: "default")) unless guide

    hint = safe_join([ text, tag.span(t("zakat.help.read_more"), class: "block mt-1 opacity-70") ])
    link_to zakat_guide_path(anchor: guide), class: "inline-flex items-center rounded focus-ring",
            aria: { label: t("zakat.help.open_guide") }, data: { turbo_frame: "_top" } do
      render DS::Tooltip.new(text: hint, icon: "circle-help", size: "xs", color: "default", as: :span)
    end
  end

  def zakat_hijri(date)
    return "—" if date.nil?

    Zakat::Hijri.from_date(date).to_s
  end

  def zakat_hijri_with_gregorian(date)
    return "—" if date.nil?

    t("zakat.shared.hijri_and_gregorian", hijri: zakat_hijri(date), gregorian: l(date, format: :long))
  end

  def zakat_purpose_label(purpose)
    t("zakat.purposes.#{purpose}.label")
  end

  def zakat_purpose_options(account)
    Zakat::Classifier.purposes_for(account).map { |purpose| [ zakat_purpose_label(purpose), purpose ] }
  end

  def zakat_metal_fields?(account)
    account.accountable_type == "OtherAsset" ||
      (account.accountable_type == "Investment" && Zakat::Classifier::GOLD_INVESTMENT_SUBTYPES.include?(account.subtype))
  end

  def zakat_hawl_percent(hawl, as_of, days)
    return 0 unless hawl.started_on
    return 100 if hawl.complete?

    ((hawl.days_elapsed(as_of).to_f / days) * 100).clamp(0, 100).round
  end

  ZAKAT_CALENDARS = %w[hijri gregorian].freeze

  # The calendar the zakat year card shows, as last chosen in this session.
  def zakat_calendar
    preferred = Current.session&.get_preferred_tab("zakat_calendar")
    ZAKAT_CALENDARS.include?(preferred) ? preferred : "hijri"
  end

  # The same two figures for a cached Zakat::Summary snapshot.
  def zakat_summary_percent(summary, days)
    case summary.state
    when "complete" then 100
    when "running" then (((days - summary.days_left.clamp(0, days)).to_f / days) * 100).round
    else 0
    end
  end

  def zakat_summary_tone(summary)
    { "complete" => :success, "running" => :warning }.fetch(summary.state, :neutral)
  end

  # The money pool across the zakat year as a Sure time series, drawn by the
  # shared time-series-chart controller (same look and interactions as the
  # Net Worth chart). Nil when there is not enough history to draw.
  def zakat_hawl_series(hawl, currency)
    points = hawl.chart_series.reject { |p| p.value.nil? }
    return if points.size < 2

    Series.from_raw_values(points.map { |p| { date: p.date, value: Money.new(p.value, currency) } })
  end
end
