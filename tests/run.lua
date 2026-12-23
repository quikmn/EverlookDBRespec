-- Offline tests for EverlookDB Respec: the price rules on plain numbers, then the addon loaded in TOC order against
-- wowmock.lua: ask, cancel, pay, wait, ask again, another spec, legacy perks, being refused.
local ROOT = ...
local failures, passes = {}, 0
local function step(name, fn)
	local ok, err = pcall(fn)
	if ok then passes = passes + 1; print("  ok   " .. name)
	else failures[#failures + 1] = name; print("  FAIL " .. name .. "\n         " .. tostring(err)) end
end
local function eq(a, b, what) if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local G, DAY, WEEK = 10000, 86400, 7 * 86400

local clock, gold, spec, specs = 1000000, 100 * G, 1, 1
GetServerTime = function() return clock end
GetMoney = function() return gold end
GetNumSpecGroups = function() return specs end
C_SpecializationInfo = { GetActiveSpecGroup = function() return spec end }
C_CurrencyInfo = nil
SlashCmdList = SlashCmdList or {}
ConfirmTalentWipeDialog_Show = function() end
ConfirmTalentWipe = function() end
hooksecurefunc = function(name, fn) local old = _G[name]; _G[name] = function(...) old(...); fn(...) end end

local ns
local function start(saved)
	EverlookDBRespecChar = saved
	ConfirmTalentWipeDialog_Show = function() end
	ConfirmTalentWipe = function() end
	for _, w in ipairs(MOCK.widgets) do w.__events = {} end
	PlayerSpellsFrame = CreateFrame("Frame", "PlayerSpellsFrame", UIParent)
	PlayerSpellsFrame.TalentsFrame = CreateFrame("Frame", nil, PlayerSpellsFrame)
	rawset(PlayerSpellsFrame.TalentsFrame, "IsInspecting", function(self) return self.inspecting end)
	ns = {}
	for line in assert(io.open(ROOT .. "/EverlookDBRespec.toc")):read("*a"):gmatch("[^\r\n]+") do
		if line:match("%.lua%s*$") then assert(loadfile(ROOT .. "/" .. line:gsub("%s+$", "")))("EverlookDBRespec", ns) end
	end
	MOCK.Fire("PLAYER_LOGIN")
end
local function line() return strip(ns.line.text:GetText()) end
local function pay(cost) ConfirmTalentWipe(); gold = gold - cost; MOCK.Fire("PLAYER_MONEY") end

step("prices go up 1, 5, 10, 15 ... 50 and stop", function()
	start()
	local p, seen = 0, {}
	for i = 1, 13 do p = ns.Price.Up(p); seen[i] = p / G end
	eq(table.concat(seen, " "), "1 5 10 15 20 25 30 35 40 45 50 50 50")
end)
step("prices go down a step a week, not under 5g once paid", function()
	eq(ns.Price.Down(20 * G, 1), 15 * G); eq(ns.Price.Down(20 * G, 3), 5 * G); eq(ns.Price.Down(20 * G, 30), 5 * G)
	eq(ns.Price.Down(1 * G, 5), 1 * G); eq(ns.Price.Down(12 * G, 1), 10 * G); eq(ns.Price.Down(0, 3), 0)
end)
step("nothing known: the line says so", function()
	start(); eq(line(), "Respec: price not seen yet")
end)
step("asking and cancelling only notes the price", function()
	start(); ConfirmTalentWipeDialog_Show(15 * G, 1)
	eq(line(), "Respec 15g")
	gold = gold - 15 * G; MOCK.Fire("PLAYER_MONEY") -- bought something else for as much
	eq(EverlookDBRespecChar[1].last, nil, "a respec"); eq(line(), "Respec 15g")
end)
step("without a recorded respec the drop's day is not known", function()
	local rows = ns.Rows(EverlookDBRespecChar[1], clock)
	eq(rows[2][1], "Cheaper within a week"); eq(rows[2][2], "~10g")
end)
step("paying counts as a respec and raises the price", function()
	start(); ConfirmTalentWipeDialog_Show(15 * G, 1); pay(15 * G)
	eq(EverlookDBRespecChar[1].paid, 15 * G); eq(line(), "Respec ~20g, ~15g in 7 d")
end)
step("weeks bring it down, on the respec's own weekday", function()
	clock = clock + 5 * DAY; ns.Refresh(); eq(line(), "Respec ~20g, ~15g in 2 d")
	clock = clock + 2 * DAY; ns.Refresh(); eq(line(), "Respec ~15g, ~10g in 7 d")
	clock = clock + 4 * WEEK; ns.Refresh(); eq(line(), "Respec ~5g")
end)
step("the trainer's price wins over the estimate, which is kept for the tooltip", function()
	ConfirmTalentWipeDialog_Show(10 * G, 1)
	eq(EverlookDBRespecChar[1].miss.said, 5 * G); eq(line(), "Respec 10g, ~5g in 7 d")
	ConfirmTalentWipeDialog_Show(10 * G, 1); eq(EverlookDBRespecChar[1].miss, nil)
end)
step("a yes that the server refuses is no respec", function()
	start(); ConfirmTalentWipeDialog_Show(5 * G, 1); ConfirmTalentWipe()
	clock = clock + 60; gold = gold - 9 * G; MOCK.Fire("PLAYER_MONEY")
	eq(EverlookDBRespecChar[1].last, nil)
end)
step("a yes without our question does nothing", function() start(); pay(5 * G); eq(next(EverlookDBRespecChar or {}), nil) end)
step("a free respec counts", function() start(); ConfirmTalentWipeDialog_Show(0, 1); ConfirmTalentWipe(); eq(EverlookDBRespecChar[1].price, 1 * G) end)
step("each spec and the legacy perks have their own price; pets don't count", function()
	specs = 2; start(); ConfirmTalentWipeDialog_Show(10 * G, 1); spec = 2; MOCK.Fire("ACTIVE_TALENT_GROUP_CHANGED")
	eq(line(), "Respec: price not seen yet")
	ConfirmTalentWipeDialog_Show(1 * G, 1); ConfirmTalentWipeDialog_Show(25 * G, 5); ConfirmTalentWipeDialog_Show(3 * G, 4)
	eq(EverlookDBRespecChar[1].price, 10 * G); eq(EverlookDBRespecChar[2].price, 1 * G); eq(EverlookDBRespecChar.legacy.price, 25 * G)
	spec, specs = 1, 1
end)
step("a secret or odd price is ignored", function()
	start(); ConfirmTalentWipeDialog_Show(MOCK.Secret(5), 1); ConfirmTalentWipeDialog_Show("x", 1); ConfirmTalentWipeDialog_Show(5, nil)
	eq(line(), "Respec: price not seen yet")
end)
step("a broken saved file starts over", function() start({ [1] = "x", legacy = { price = "y" } }); eq(line(), "Respec: price not seen yet"); ConfirmTalentWipeDialog_Show(5 * G, 1); eq(line(), "Respec 5g") end)
step("hidden while you inspect someone", function()
	PlayerSpellsFrame.TalentsFrame.inspecting = true; ns.Refresh(); eq(ns.line:IsShown(), false)
	PlayerSpellsFrame.TalentsFrame.inspecting = nil; ns.Refresh(); eq(ns.line:IsShown(), true)
end)
step("the tooltip opens in every state", function()
	ns.line:GetScript("OnEnter")(ns.line); EverlookDBRespecChar = {}; ns.line:GetScript("OnEnter")(ns.line)
end)
step("the talent window may load later", function()
	PlayerSpellsFrame = nil; ns = {}
	for _, f in ipairs({ "Price.lua", "Core.lua" }) do assert(loadfile(ROOT .. "/" .. f))("EverlookDBRespec", ns) end
	MOCK.Fire("PLAYER_LOGIN"); eq(ns.line, nil)
	PlayerSpellsFrame = CreateFrame("Frame", "PlayerSpellsFrame", UIParent); PlayerSpellsFrame.TalentsFrame = CreateFrame("Frame", nil, PlayerSpellsFrame)
	MOCK.Fire("ADDON_LOADED", "Blizzard_PlayerSpells"); eq(ns.line ~= nil, true)
end)
print(("%d passed, %d failed"):format(passes, #failures))
for _, l in ipairs(MOCK.log) do if tostring(l):find("ERRORHANDLER", 1, true) then print(l); failures[#failures + 1] = l end end
return #failures > 0
