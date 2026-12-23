-- EverlookDB Respec: the price rules. Plain numbers in copper and seconds, no game calls, so the tests can run them.
--
-- The game only says the price when you ask a trainer for a respec. Between two visits the price is worked out with the
-- rules players report for WoW Forever (Blizzard has not published them):
--   1g, 5g, 10g, then 5g more for each respec, up to 50g; one step down for each week without a respec.
-- How low it goes again is disputed (5g or more), so 5g is the lowest price shown for someone who has paid that much.
-- Every price a trainer names replaces the estimate.
local _, ns = ...
local P = {}
ns.Price = P

local GOLD = 10000
P.WEEK = 7 * 86400
P.STEPS = { 1 * GOLD, 5 * GOLD }
for g = 10, 50, 5 do P.STEPS[#P.STEPS + 1] = g * GOLD end
local STEPS, WEEK = P.STEPS, P.WEEK

-- The price after one more respec at this price.
function P.Up(copper)
	for _, s in ipairs(STEPS) do if s > copper then return s end end
	return math.max(copper, STEPS[#STEPS])
end

-- The price n weeks later without a respec.
function P.Down(copper, n)
	if n <= 0 then return copper end
	local at = 0
	for i, s in ipairs(STEPS) do if s <= copper then at = i end end
	if at == 0 then return copper end
	-- a price between two steps falls to the step under it first
	if STEPS[at] < copper then n = n - 1 end
	return STEPS[math.max(math.min(at, 2), at - n)]
end

-- r: one price's record { price, at, seen, last, paid, n }: the price known at the time `at` (seen: a trainer said it;
-- else worked out after a respec), the last respec and what it cost, how many.
-- Returns the price now, whether that is certain, and the next drop: its time (nil when only "within a week" is
-- known, because no respec was recorded) and its price (nil at the lowest).
function P.Now(r, now)
	local from = r.last or r.at
	local weeks = math.floor((now - from) / WEEK)
	local passed = math.max(0, weeks - math.floor((r.at - from) / WEEK))
	local price, nextPrice = P.Down(r.price, passed), P.Down(r.price, passed + 1)
	if nextPrice >= price then nextPrice = nil end
	return price, (r.seen and passed == 0) or false, r.last and nextPrice and from + (weeks + 1) * WEEK or nil, nextPrice
end

-- A trainer named the price. Keeps what we would have said when that was wrong.
function P.Quote(r, copper, now)
	local said = r.price and P.Now(r, now)
	r.miss = said and said ~= copper and { said = said, real = copper, at = now } or nil
	r.price, r.at, r.seen = copper, now, true
end

-- You paid for a respec.
function P.Respec(r, paid, now)
	r.last, r.paid, r.n = now, paid, (r.n or 0) + 1
	r.price, r.at, r.seen = P.Up(paid), now, false
end
