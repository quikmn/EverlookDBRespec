# EverlookDB Respec

Shows in the talent window what a respec costs you now, and when it gets cheaper: "Respec ~15g, ~10g in 2 d". Point at
it for your other spec, the legacy perks, your last respec and what the next one would cost.

The game only names the price when you ask a trainer to unlearn your talents, so ask once (Cancel is fine). From then on
the addon counts by itself. A price with ~ is an estimate by the rules players worked out: 1g, 5g, 10g, then 5g more for
each respec up to 50g, and one step less for each week without one. Blizzard has not published these rules. Each price a
trainer names replaces the estimate.

`/respec` prints the line in chat. The prices are kept per character on your computer; nothing is sent anywhere.

## Development

    python -P tests/run.py             the offline tests (needs lupa)
