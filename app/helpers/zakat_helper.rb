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
    else zakat_money(result.pool_value(pool), result.currency)
    end
  end

  NOTIFICATION_ICONS = { "nisab_reached" => "trending-up", "nisab_lost" => "trending-down", "due_soon" => "calendar", "due_now" => "hand-coins" }.freeze

  def zakat_notification_icon(notification) = NOTIFICATION_ICONS.fetch(notification.kind, "bell")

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

  # Chart "B": the money pool across the zakat year. The area below the
  # nisab is shaded grey, the counting year is a green band, and the day the
  # hawl began gets a marker. Shapes are SVG; labels, the marker and the axis
  # are HTML positioned in percent so the stretched SVG cannot distort them.
  def zakat_hawl_chart(hawl)
    points = hawl.chart_series.reject { |p| p.value.nil? }
    return if points.size < 2

    max = [ points.map(&:value).max, points.map { |p| p.nisab || 0 }.max ].max.to_f * 1.12
    max = 1.0 if max <= 0
    x_of = ->(i) { (i.to_f / (points.size - 1) * CHART_WIDTH).round(2) }
    y_of = ->(v) { (CHART_HEIGHT - (v.to_f / max * CHART_HEIGHT)).round(2) }
    line = ->(values) { values.each_with_index.map { |v, i| "#{x_of.(i)},#{y_of.(v)}" }.join(" ") }
    pct_x = ->(i) { (x_of.(i) / CHART_WIDTH * 100).round(2) }
    pct_y = ->(v) { (y_of.(v) / CHART_HEIGHT * 100).round(2) }

    nisabs = points.map { |p| p.nisab || 0 }
    start_index = hawl.started_on && points.index { |p| p.date >= hawl.started_on }
    band_x = start_index ? x_of.(start_index) : nil

    shapes = []
    # Grey zone: everything under the nisab line.
    shapes << tag.path(d: "M0,#{CHART_HEIGHT} L#{line.(nisabs).gsub(' ', ' L')} L#{CHART_WIDTH},#{CHART_HEIGHT} Z",
                       fill: "currentColor", "fill-opacity": "0.12", class: "text-secondary")
    shapes << tag.polyline(points: line.(nisabs), fill: "none", stroke: "currentColor", "stroke-width": 1,
                           "vector-effect": "non-scaling-stroke", class: "text-subdued")
    # Green band: the year being counted.
    if band_x
      shapes << tag.rect(x: band_x, y: 0, width: (CHART_WIDTH - band_x).round(2), height: CHART_HEIGHT,
                         fill: "currentColor", "fill-opacity": "0.08", stroke: "currentColor", "stroke-opacity": "0.35",
                         "stroke-width": 1, "vector-effect": "non-scaling-stroke", class: "text-success")
    end
    shapes << tag.polyline(points: line.(points.map(&:value)), fill: "none", stroke: "currentColor", "stroke-width": 2,
                           "stroke-linejoin": "round", "vector-effect": "non-scaling-stroke", class: "text-primary")

    svg = tag.svg(safe_join([ tag.title(t("zakat.hawl_chart.title")), *shapes ]),
                  viewBox: "0 0 #{CHART_WIDTH} #{CHART_HEIGHT}", preserveAspectRatio: "none",
                  class: "w-full h-full block", role: "img", "aria-label": t("zakat.hawl_chart.title"))

    marker = start_index && {
      left: pct_x.(start_index), top: pct_y.(points[start_index].value),
      date: points[start_index].date, observed: hawl.nisab_reached_on.present?
    }

    # One axis label per Hijri month, thinned to about six.
    month_starts = points.each_with_index.select { |p, i| i.zero? || Zakat::Hijri.from_date(p.date).month != Zakat::Hijri.from_date(points[i - 1].date).month }
    step = [ (month_starts.size / 6.0).ceil, 1 ].max
    ticks = month_starts.each_slice(step).map(&:first).map do |p, i|
      { left: pct_x.(i), label: t("zakat.hijri.months.#{Zakat::Hijri.from_date(p.date).month_key}") }
    end

    { svg: svg, marker: marker, ticks: ticks, band_left: band_x && (band_x / CHART_WIDTH * 100).round(2),
      nisab_top: pct_y.(nisabs.first), from: points.first.date, to: points.last.date }
  end
end
