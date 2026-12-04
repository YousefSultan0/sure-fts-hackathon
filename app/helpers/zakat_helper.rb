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
    money: { icon: "wallet", tone: :green, color: "var(--color-success)" },
    gold: { icon: "coins", tone: :amber, color: "var(--color-yellow-500)" },
    silver: { icon: "gem", tone: :gray, color: "var(--color-gray-400)" },
    exempt: { icon: "shield-check", tone: :gray, color: "var(--color-gray-300)" },
    excluded: { icon: "hourglass", tone: :amber, color: "var(--color-warning)" },
    liability: { icon: "receipt", tone: :gray, color: "var(--color-gray-400)" }
  }.freeze

  def zakat_pool_icon(pool) = POOL_STYLES.fetch(pool)[:icon]
  def zakat_pool_tone(pool) = POOL_STYLES.fetch(pool)[:tone]
  def zakat_pool_color(pool) = POOL_STYLES.fetch(pool)[:color]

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

  # Colour per priority: red when due, orange when close, yellow when coming
  # up, green for good news. Always paired with a text label.
  NOTIFICATION_STYLES = {
    critical: { icon: "bg-red-500/10 text-red-500", accent: "border-red-500", dot: "bg-red-500", label: "text-red-500", badge: "bg-red-500 text-white" },
    high: { icon: "bg-orange-500/10 text-orange-500", accent: "border-orange-500", dot: "bg-orange-500", label: "text-orange-500", badge: "bg-orange-500 text-white" },
    medium: { icon: "bg-yellow-500/15 text-yellow-600", accent: "border-yellow-500", dot: "bg-yellow-500", label: "text-yellow-600", badge: "bg-yellow-500 text-black" },
    positive: { icon: "bg-success/10 text-success", accent: "border-success", dot: "bg-success", label: "text-success", badge: "bg-inverse text-inverse" }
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
    metal = t("zakat.metals.#{result.nisab_basis}")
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
  def zakat_help(text)
    render DS::Tooltip.new(text: text, icon: "circle-help", size: "xs", color: "default")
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

  def zakat_hawl_tone(hawl)
    return :success if hawl.complete?
    return :warning if hawl.running?

    :neutral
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
