-- EverlookDB Respec: one line in the talent window (what a respec costs now, when it gets cheaper) and its tooltip.
-- It only reads the price the game shows when you ask a trainer for a respec, and your gold going down by it.
local _, ns = ...
local P = ns.Price

local issecret = issecretvalue or function() return false end
local function Num(v) if v == nil or issecret(v) or type(v) ~= "number" or v ~= v then return nil end return v end
local function Call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if ok then return v end
end
-- the server's clock: the same on every login, also when the computer's clock is changed
local function Now() return Num(Call(GetServerTime)) or time() end

-- The records of this character: talents by spec (1, 2), because each spec seems to have its own price; legacy perks.
local function Store()
	if type(EverlookDBRespecChar) ~= "table" then EverlookDBRespecChar = {} end
	return EverlookDBRespecChar
end
local function Record(key, make)
	local db = Store()
	if type(db[key]) ~= "table" or not (make or Num(db[key].price)) then
		if not make then return nil end
		if type(db[key]) ~= "table" then db[key] = {} end
	end
	return db[key]
end
local function Spec() return Num(Call(C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup)) or 1 end
local function Specs() return Num(Call(GetNumSpecGroups)) or 1 end

------------------------------------------------------------------------
-- Words
------------------------------------------------------------------------
local function Money(copper)
	local s = Call(C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString, copper)
	if type(s) == "string" and s ~= "" then return s end
	local g, rest = math.floor(copper / 10000), copper % 10000
	if g > 0 and rest == 0 then return g .. "g" end
	return (g > 0 and g .. "g " or "") .. math.floor(rest / 100) .. "s"
end
-- "about" in front of a price nobody at a trainer has confirmed
local function Price(copper, sure) return (sure and "" or "~") .. Money(copper) end

local function Span(sec)
	local d, h = math.floor(sec / 86400), math.floor(sec % 86400 / 3600)
	if d > 0 then return h > 0 and d < 3 and ("%d d %d h"):format(d, h) or ("%d d"):format(d) end
	if h > 0 then return ("%d h"):format(h) end
	return ("%d min"):format(math.max(1, math.floor(sec / 60)))
end
local function Ago(at, now) return now - at < 60 and "just now" or Span(now - at) .. " ago" end

-- The line: "Respec 15g, 10g in 2 d".
function ns.Line(now)
	local r = Record(Spec())
	if not r then return "Respec: |cffffffffprice not seen yet|r" end
	local price, sure, nextAt, nextPrice = P.Now(r, now)
	local s = "Respec |cffffffff" .. Price(price, sure) .. "|r"
	if nextAt then s = s .. "|cffa0a0a0, " .. Price(nextPrice) .. " in " .. Span(nextAt - now) .. "|r" end
	return s
end

-- The tooltip's rows for one record: { left, right }.
function ns.Rows(r, now)
	local price, sure, nextAt, nextPrice = P.Now(r, now)
	local rows = { { "Costs now", Price(price, sure) } }
	if nextPrice then
		rows[#rows + 1] = { nextAt and "Cheaper in " .. Span(nextAt - now) or "Cheaper within a week", Price(nextPrice) }
	else
		rows[#rows + 1] = { "Doesn't get cheaper, as far as we know", "" }
	end
	rows[#rows + 1] = { "The one after that", Price(P.Up(price)) }
	if r.last then rows[#rows + 1] = { "Last respec " .. Ago(r.last, now), Money(r.paid) } end
	if r.seen then rows[#rows + 1] = { "Trainer's price " .. Ago(r.at, now), Money(r.price) } end
	if r.miss then rows[#rows + 1] = { "The estimate then was", Price(r.miss.said) } end
	return rows
end

local function Tooltip(owner)
	local now, tip = Now(), GameTooltip
	tip:SetOwner(owner, "ANCHOR_TOPLEFT", 0, 4)
	tip:SetText("Respec cost", 1, 1, 1)
	local any
	local function part(title, key)
		local r = Record(key)
		if not r then return end
		if title then tip:AddLine(any and " " or title); if any then tip:AddLine(title) end end
		any = true
		for _, row in ipairs(ns.Rows(r, now)) do tip:AddDoubleLine(row[1], row[2], 0.8, 0.8, 0.8, 1, 1, 1) end
	end
	local spec, two = Spec(), Specs() > 1
	part(two and "This spec" or nil, spec)
	if two then part("Your other spec", spec == 1 and 2 or 1) end
	part("Legacy perks", "legacy")
	if not any then
		tip:AddLine("Ask your class trainer to unlearn your talents. The game then asks if you are sure and names the price. Cancel is fine: the price is remembered.", 0.8, 0.8, 0.8, true)
	else
		tip:AddLine(" ")
		tip:AddLine("~ is an estimate: 5g more for each respec up to 50g, one step less for each week without one. Players worked this out; the next price a trainer names corrects it.", 0.6, 0.6, 0.6, true)
	end
	tip:Show()
end

------------------------------------------------------------------------
-- The line in the talent window
------------------------------------------------------------------------
local line
local function Refresh()
	if not line then return end
	local talents = line:GetParent()
	line:SetShown(not (type(talents.IsInspecting) == "function" and Call(talents.IsInspecting, talents)))
	line.text:SetText(ns.Line(Now()))
	line:SetWidth(math.max(60, (Num(line.text:GetStringWidth()) or 200) + 4))
end
ns.Refresh = Refresh

local function Build()
	local talents = PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame
	if line or not talents then return end
	line = CreateFrame("Frame", nil, talents)
	line:SetHeight(22)
	-- the free left end of the bar with the Apply button
	line:SetPoint("BOTTOMLEFT", talents, "BOTTOMLEFT", 24, 8)
	line:SetFrameLevel((Num(talents:GetFrameLevel()) or 1) + 20)
	line.text = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	line.text:SetPoint("LEFT", line, "LEFT", 0, 0)
	line:EnableMouse(true)
	line:SetScript("OnEnter", Tooltip)
	line:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local wait = 0
	line:SetScript("OnUpdate", function(_, dt) wait = wait + dt; if wait > 20 then wait = 0; Refresh() end end)
	talents:HookScript("OnShow", Refresh)
	ns.line = line
	Refresh()
end

------------------------------------------------------------------------
-- The price at the trainer, and paying it
------------------------------------------------------------------------
local asked -- { key, cost }: the question on screen
local paying -- { key, cost, gold, at }: you said yes, the gold has not gone yet

-- kind: the number of the question's text (CONFIRM_TALENT_WIPE_<kind>): 1 all talents, 5 legacy perks. The others (pet
-- skills, glyphs, changing the primary spec) are not a respec.
function ns.Asked(cost, kind)
	cost, kind = Num(cost), Num(kind)
	local key = kind == 1 and Spec() or kind == 5 and "legacy" or nil
	asked = nil
	if not cost or not key then return end
	P.Quote(Record(key, true), cost, Now())
	asked = { key = key, cost = cost }
	Refresh()
end

local function Paid(p)
	P.Respec(Record(p.key, true), p.cost, Now())
	Refresh()
end

local function Accepted()
	local a = asked
	asked = nil
	if not a then return end
	if a.cost == 0 then return Paid(a) end
	paying = { key = a.key, cost = a.cost, gold = Num(Call(GetMoney)), at = Now() }
end

local function MoneyChanged()
	local p = paying
	if not p then return end
	local gold = Num(Call(GetMoney))
	if Now() - p.at > 30 or not gold or not p.gold then paying = nil return end
	if p.gold - gold >= p.cost then paying = nil; Paid(p) end
end

if type(hooksecurefunc) == "function" then
	if type(ConfirmTalentWipeDialog_Show) == "function" then hooksecurefunc("ConfirmTalentWipeDialog_Show", ns.Asked) end
	if type(ConfirmTalentWipe) == "function" then hooksecurefunc("ConfirmTalentWipe", Accepted) end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_MONEY", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do pcall(events.RegisterEvent, events, e) end
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_MONEY" then MoneyChanged() return end
	if event == "ADDON_LOADED" or event == "PLAYER_LOGIN" then Build() end
	Refresh()
end)

SLASH_EVERLOOKRESPEC1, SLASH_EVERLOOKRESPEC2 = "/respec", "/erespec"
SlashCmdList.EVERLOOKRESPEC = function()
	DEFAULT_CHAT_FRAME:AddMessage("EverlookDB " .. ns.Line(Now()))
end
