# Converts between Gregorian dates and the tabular (arithmetic) Islamic
# calendar. The tabular calendar can differ from a moon-sighting or Umm
# al-Qura date by a day, occasionally two, so dates are shown as a guide.
#
# Algorithm: the civil tabular calendar with the 30-year leap cycle
# (leap years 2, 5, 7, 10, 13, 16, 18, 21, 24, 26, 29), working on Julian
# Day Numbers so no time-of-day arithmetic is involved.
class Zakat::Hijri
  include Comparable

  # JDN of 1 Muharram 1 AH (16 July 622, civil epoch).
  EPOCH_JDN = 1_948_440
  MONTH_KEYS = %w[
    muharram safar rabi_al_awwal rabi_al_thani jumada_al_ula jumada_al_akhirah
    rajab shaban ramadan shawwal dhu_al_qadah dhu_al_hijjah
  ].freeze

  attr_reader :year, :month, :day

  def self.from_date(date)
    jdn = date.jd
    year = ((30 * (jdn - EPOCH_JDN) + 10_646) / 10_631.0).floor
    month = [ ((jdn - (29 + jdn_for(year, 1, 1))) / 29.5).ceil + 1, 12 ].min
    day = jdn - jdn_for(year, month, 1) + 1
    new(year, month, day)
  end

  def self.jdn_for(year, month, day)
    day + (29.5 * (month - 1)).ceil + (year - 1) * 354 + ((3 + 11 * year) / 30.0).floor + EPOCH_JDN - 1
  end

  def initialize(year, month, day)
    @year = year
    @month = month
    @day = day
  end

  def to_date
    Date.jd(self.class.jdn_for(year, month, day))
  end

  def month_key
    MONTH_KEYS.fetch(month - 1)
  end

  def to_s
    I18n.t("zakat.hijri.format", day: day, month: I18n.t("zakat.hijri.months.#{month_key}"), year: year)
  end

  def <=>(other)
    [ year, month, day ] <=> [ other.year, other.month, other.day ]
  end
end
