
How Sure works out your zakat (الزكاة), step by step. Sure follows the **Shafi'i** school (المذهب الشافعي). This guide explains each rule it applies and why.

> Sure's zakat feature is a preview. It is a calculator, not a fatwa: if your situation is unusual, ask a scholar you trust.

**On this page:** [Overview](#overview) · [Nisab](#nisab) · [Zakat year](#zakat-year) · [What counts](#what-counts) · [Gold and silver](#gold-and-silver) · [Worked example](#worked-example) · [Paying](#paying) · [Prices](#prices) · [Interest](#interest) · [Shafii positions](#shafii-positions) · [Sources](#sources)

## Overview

Zakat is **2.5%** (رُبع العُشر) of your zakatable wealth, once that wealth has reached the **nisab** (النصاب) and stayed above it for a full **lunar year** (الحول).

Sure does this in five steps:

1. **Sort each account** by what you hold it for: cash, trading, personal use, and so on. Sure picks a sensible default for each account type, and you can change it on the Zakat page.
2. **Value it** today, converted to your zakat currency.
3. **Group it** into three separate pools: *money*, *gold* and *silver*. Personal-use items are exempt, and some accounts are left out (see [What counts](#what-counts)).
4. **Check each pool against its nisab**, and check that your money stayed above the nisab for the whole year, using your balance history.
5. **Apply 2.5%** to every pool that passes.

Zakat is owed by a person, not a household, so Sure only counts the accounts **you own**, not those of other family members.

## Nisab

The nisab (النصاب) is the minimum wealth on which zakat is due. It is set in weights of pure metal:

| Standard | Gold (الذهب) | Silver (الفضة) | Used by |
|---|---|---|---|
| Standard (default) | 85 g | 595 g | ZATCA, AAOIFI, most calculators |
| Tola | 87.48 g | 612.36 g | South Asian scholars, NZF (UK) |

Both standards express the same ruling: 20 mithqal (مثقال) of gold or 200 dirhams (درهم) of silver. They differ only in how the historical coins are converted to grams. You choose the standard in **Zakat settings**.

For your **money** pool, you also choose which metal sets the nisab:

- **Silver** (default) uses the value of the selected silver weight. Its monetary threshold depends on the silver price.
- **Gold** uses the value of the selected gold weight.
- **Whichever is lower**: Sure compares the two every day and uses the lower one (the position of ZATCA and the Saudi Permanent Committee). Today that is almost always silver.

Your **nisab in money** = grams × the price per gram that day. The Zakat page shows which metal and price were used.

Being **exactly at** the nisab counts as reaching it.

## Zakat year

The zakat year, or hawl (الحول), is **one lunar year: 354 days**. Sure shows dates in both the Hijri and the Gregorian calendar.

**How Sure tracks it.** Sure compares daily money balances with the available nisab prices across the recorded account history. Each year falls due 354 days after its start.

- The year **starts** on the first day your money reached the nisab and stayed there.
- In the Shafi'i school, **if your money falls below the nisab at any point, the year restarts** (انقطاع الحول). The next time you reach the nisab, a new year begins.
- If you are **below the nisab on the due date**, nothing is due that year.
- **Moving money between your own accounts** on the same day is not a dip: Sure looks at the total, not each account.
- With the **gold basis**, a rise in the gold price raises the nisab, so it can break your year even if your balance did not change.

**Money received during the year** (salary, gifts) has its own year in the Shafi'i school. Sure splits your money into:

- **Held all year**: the lowest total during the year. Zakat on this is **due now**.
- **Newer money**: the rest. Paying zakat on it now is **recommended, not required** (تعجيل الزكاة, paying early). It keeps a single zakat date instead of one per deposit.

**Not enough history?** If Sure has less than a lunar year of balances (for example, you joined recently), the year runs from your first balance. If you know when your money really reached the nisab, enter that date in **Zakat settings** under *When did your money first reach the nisab?*. Sure then counts the year from that date, using only the days it has data for.

## What counts

Every account gets a *purpose*, which decides its pool. The defaults are below; you can change an account's purpose from the Zakat page.

| Account in Sure | Default | Zakat | Other choices |
|---|---|---|---|
| Cash, checking, savings | Cash | 2.5% of the balance | Leave out |
| Overdrawn account (negative balance) | Cash | Counted as 0. An overdraft is a debt, and debts are not deducted | Leave out |
| Brokerage, stocks, funds | Trading (عروض التجارة) | 2.5% of market value | Long-term, leave out |
| Investments you hold for the long term | Trading (switch it to Long-term) | 2.5% of **25%** of market value (proxy for the companies' zakatable assets, per NZF and IFG) | Trading, leave out |
| Crypto | Cash | 2.5% of market value | Leave out |
| Retirement you can't withdraw (401k, IRA, pension…) | Locked | Left out until you can access it | Withdrawable |
| Retirement you can withdraw | Withdrawable | 2.5% of what you could withdraw | Locked |
| Your home, second home | Personal use | Exempt | Rental, for resale |
| Rental property | Rental | Exempt (zakat is on the rent once it is in your accounts) | Personal use, for resale |
| Land or property bought to sell | Set the purpose to resale | 2.5% of market value under the money-pool rules | Personal use or rental |
| Car | Personal use | Exempt | For resale |
| Gold investments (gold ETF, SGB…) | Gold | Gold pool | Leave out |
| Other assets | Left out until you choose | Depends on what you pick | Cash, resale, gold, silver, jewelry, money owed to you |
| Money owed to you, debtor will pay (دين مرجو) | Expected | 2.5% every year | Doubtful |
| Money owed to you, doubtful (دين غير مرجو) | Doubtful | Left out until received | Expected |
| Mortgage, loans, credit cards | Debt | **Not deducted** (see [Shafii positions](#shafii-positions)) | — |

**Left out** accounts appear muted at the bottom of their group, so you can bring them back with one click.

## Gold and silver

You can describe gold and silver by **weight and purity** instead of value. Sure then works in grams of pure metal:

**Pure grams = weight × karat ÷ 24.** For example, 120 g of 21k is 120 × 21 ÷ 24 = **105 g** of pure gold.

- **Gold and silver are separate pools** in the Shafi'i school: each is compared with its own nisab under your selected weight standard, and they are **not added together** or added to cash to reach a nisab.
- **Gold bullion, coins and stored jewelry** count. Jewelry you **wear** (حلي مباح مستعمل) is exempt in the Shafi'i school.
- The value is **pure grams × today's price**, and zakat is 2.5% of that.
- Check each metal's holding period yourself before finalizing. Sure applies the weight test directly and has no acquisition date or full-year confirmation for metals.

## Worked example

Prices: gold $120/g, silver $1.50/g. Basis: silver, standard weights. **Nisab = 595 × $1.50 = $892.50.**

| Account | Purpose | Counts |
|---|---|---|
| Savings: $10,000 today, lowest this year $7,000 | Cash | $10,000 |
| Brokerage: $6,000 all year | Trading | $6,000 |
| Index fund: $8,000 | Long-term | $8,000 × 25% = $2,000 |
| Checking: −$500 | Cash | $0 |
| Home and car | Personal use | Exempt |
| Mortgage: $250,000 | Debt | Not deducted |
| Gold coins: 100 g of 24k | Gold | 100 g × $120 = $12,000 |
| Wedding jewelry: 60 g, worn | Worn jewelry | Exempt |
| Silver bars: 300 g | Silver | Below 595 g, so 0 |

**Money pool:** $10,000 + $6,000 + $2,000 = **$18,000**, above the nisab all year. The lowest total during the year was **$15,000** (held all year); the other $3,000 arrived during the year.

- Due now: $15,000 × 2.5% = **$375**
- Recommended early: $3,000 × 2.5% = **$75**

**Gold pool:** 100 g ≥ 85 g, so $12,000 × 2.5% = **$300**.

**Silver pool:** 300 g < 595 g, so **$0**. It is not added to the gold or the cash.

**This year's zakat:** $375 + $300 = **$675 due**, or **$750** including the early part on newer money.

## Paying

Open **Record a payment** on the Zakat page or a statement. The payment wizard shows the amount, date and review steps. Each payment is linked to the due date of the year it belongs to.

- **Partial payments** add up. *Left to pay* is this year's amount minus everything paid toward it. Deleting a payment restores the balance.
- **Paying early** (before the year completes) is allowed in the Shafi'i school (تعجيل الزكاة). Your payments count toward the year's total as it changes.
- **Wealth or prices change after you pay:** the year's amount follows today's values until the due date. If it rises, *Left to pay* shows the difference; if it falls below what you paid, the extra is shown as **paid more than due**.
- **Your year breaks after an early payment** (you fall below the nisab): the payment can't count as zakat for that year. Sure shows it as voluntary charity (صدقة), not lost.
- **Changing the amount in the review:** if your scholar or your own records give a different figure, you can edit the amount before saving the statement. Sure keeps both the calculated and the edited amount.
- **Statements.** An early statement is provisional and can change until settlement on or after its due date. A completed year or an edited due amount locks the statement immediately. An unpaid obligation recorded for a past year stays payable against that year's due date.

## Prices

Sure updates gold and silver prices every day from free, open sources:

- **[exchange-api](https://github.com/fawazahmed0/exchange-api)** by Fawaz Ahmed (CC0): daily currency, gold and silver rates, including past dates. The sync requests daily observations for the most recent 30 days and weekly observations further back. The calculation carries available rates between observations.
- **[gold-api.com](https://gold-api.com)**: today's live spot price.

Prices are per gram of **pure** metal (24k gold, 999 silver). You can override either price in **Zakat settings**, for example to use a local dealer's price. The manual price applies to the historical calculation as well as today. Available market quotes can differ by date or provider.

Accounts in other currencies are converted with Sure's exchange rates on each day.

## Interest

Interest (الربا / الفوائد) is not your wealth in Islam: it should be given away to charity, and it **can't be counted as zakat**. Sure finds interest received in the last lunar year (by transaction name or category containing "interest", "فائدة" or "فوائد") and lists it separately under **Interest to give away**.

## Shafii positions

Where the four schools differ, Sure applies the Shafi'i relied-upon position (المعتمد):

| Question | Shafi'i (used in Sure) | Others |
|---|---|---|
| Do debts you owe reduce zakat? | **No** (the new school, المذهب الجديد) | Hanafi and Hanbali deduct debts; Maliki partly |
| Is worn jewelry zakatable? | **No**, if permissible and worn | Hanafi: yes |
| Are gold and silver combined to reach a nisab? | **No**, each on its own | Hanafi and Maliki combine them |
| Does falling below the nisab break the year? | **Yes** | Hanafi: only the start and end of the year matter |
| Does money received during the year have its own year? | **Yes**; Sure suggests paying early so you keep one date | Hanafi: added to the existing year |

**Still debated within the Shafi'i school:** whether paper money should be measured by gold or by silver, and whether it can be combined with gold. Sure uses your chosen basis for money, and keeps gold and silver holdings in their own pools.

## Sources

- ZATCA, *Zakat Jurisprudence of Individuals*. Sure's tests reproduce its worked examples: [zatca.gov.sa](https://www.zatca.gov.sa/en/HelpCenter/guidelines/Documents/ZakatJurisIndivisuals.pdf)
- National Zakat Foundation (NZF), nisab and deductible liabilities: [nzf.org.uk](https://nzf.org.uk/knowledge/payment-of-zakat-deductible-liabilities/)
- Islamic Finance Guru (IFG), zakat on funds and pensions: [islamicfinanceguru.com](https://www.islamicfinanceguru.com/articles/calculate-zakat-on-funds-pension-funds-mutual-funds-index-funds-etc)
- SeekersGuidance, zakat on investments: [seekersguidance.org](https://seekersguidance.org/answers/hanafi-fiqh/how-is-zakat-calculated-on-long-term-investments/)
- Al-Nawawi, *al-Majmu'* and *Minhaj al-Talibin*: the Shafi'i rulings above
- Yusuf al-Qaradawi, *Fiqh al-Zakah*: the 85 g and 595 g weights
