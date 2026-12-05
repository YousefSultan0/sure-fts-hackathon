class AddNisabStandardToZakatProfiles < ActiveRecord::Migration[8.1]
  # - nisab_standard: grams used for the nisab. "standard" is 85 g gold /
  #   595 g silver (Qaradawi, AAOIFI, ZATCA); "tola" is 87.48 g / 612.36 g
  #   (the South Asian tola, used by NZF and many Hanafi muftis).
  # - nisab_basis gains "lower": whichever of gold or silver gives the lower
  #   threshold that day (ZATCA, Saudi Permanent Committee).
  def change
    add_column :zakat_profiles, :nisab_standard, :string, null: false, default: "standard"
    add_check_constraint :zakat_profiles, "nisab_standard IN ('standard', 'tola')", name: "chk_zakat_profiles_nisab_standard"

    remove_check_constraint :zakat_profiles, "nisab_basis IN ('gold', 'silver')", name: "chk_zakat_profiles_nisab_basis"
    add_check_constraint :zakat_profiles, "nisab_basis IN ('gold', 'silver', 'lower')", name: "chk_zakat_profiles_nisab_basis"
  end
end
