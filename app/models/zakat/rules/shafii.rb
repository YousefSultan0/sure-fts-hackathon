# The Shafi'i rule set, following the relied-upon (mu'tamad) positions of
# the school as summarised in the project research
# (reports/Zakat in Sure by madhhab.md). Needs scholarly review before the
# preview gate is lifted.
#
# Agreed by all four schools (kept here so the calculator reads one object):
#   - rate 2.5% on wealth held one lunar year (354 days)
#   - nisab 85 g pure gold / 595 g pure silver
#   - personal-use property (home, car, furniture) is exempt
#   - interest is not the owner's wealth: given away, never counted as zakat
class Zakat::Rules::Shafii
  NAME = "shafii".freeze
  RATE = BigDecimal("0.025")
  HAWL_DAYS = 354
  GOLD_NISAB_GRAMS = BigDecimal("85")
  SILVER_NISAB_GRAMS = BigDecimal("595")

  class << self
    def name_key
      NAME
    end

    # R1: permissible jewelry worn by a woman is exempt (al-Majmu').
    def worn_jewelry_zakatable?
      false
    end

    # R2: gold and silver are separate kinds and are not added together to
    # complete a nisab. Money is assessed against the user's chosen nisab;
    # gold and silver holdings each against their own.
    def combine_gold_and_silver?
      false
    end

    # R3: the nisab must be held for the whole year. A dip below it restarts
    # the hawl (trade goods excepted, which this version does not separate).
    def hawl_breaks_on_dip?
      true
    end

    # R4: money acquired during the year (salary, gifts) starts its own hawl.
    # The calculator splits what was held all year (due) from newer money
    # (recommended as an advance payment, ta'jil).
    def new_money_has_own_hawl?
      true
    end

    # R5: in the new school, debts do not prevent zakat and are not deducted.
    def deduct_debts?
      false
    end

    # R6: a debt owed by a solvent, acknowledging debtor is zakatable every
    # year; a doubtful one only once collected (then for past years).
    def doubtful_receivables_counted?
      false
    end
  end
end
