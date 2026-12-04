require "test_helper"

class Zakat::HijriTest < ActiveSupport::TestCase
  test "the civil epoch is 1 Muharram 1 AH" do
    hijri = Zakat::Hijri.from_date(Date.new(622, 7, 16))

    assert_equal [ 1, 1, 1 ], [ hijri.year, hijri.month, hijri.day ]
  end

  test "1 Ramadan 1447 falls within a day of 18 February 2026" do
    tabular = Zakat::Hijri.new(1447, 9, 1).to_date

    assert_in_delta Date.new(2026, 2, 18).jd, tabular.jd, 1
  end

  test "converting a date to Hijri and back returns the same date" do
    (Date.new(2020, 1, 1)..Date.new(2030, 12, 31)).step(37).each do |date|
      assert_equal date, Zakat::Hijri.from_date(date).to_date, "round trip failed for #{date}"
    end
  end

  test "a lunar year is 354 or 355 days" do
    start = Zakat::Hijri.new(1447, 1, 1).to_date
    finish = Zakat::Hijri.new(1448, 1, 1).to_date

    assert_includes [ 354, 355 ], (finish - start).to_i
  end

  test "formats with the month name" do
    assert_equal "1 Ramadan 1447 AH", Zakat::Hijri.new(1447, 9, 1).to_s
  end
end
