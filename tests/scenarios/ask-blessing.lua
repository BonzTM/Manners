-- Which blessing a paladin is asked for (GitHub issue 57, broodwave on
-- CurseForge: "As a druid, it seems to default to ask Paladins for Blessing of
-- Wisdom always ... Especially as a Feral, Wisdom is the least one I need").
-- Ask people for a buff I'm missing has the order of blessings to ask a
-- paladin for under it (ask.blessingOrder, Automatic by default: Wisdom with
-- mana, Might without, then the rest); the first one you lack is asked for,
-- and a blessing worn that another paladin gave leaves this one free to give
-- the next (Discord: "like we can set a preference order?").
--
-- Every scenario name starts with "ask-blessing:" so the mutations in
-- tests/mutations/ask-blessing.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, findOption = H.strangers, H.freshPrompt, H.findOption

local TOUCHED = { "IsResting", "UnitAffectingCombat" }

local function asking(ns)
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.ask then return entry end
	end
	return nil
end

local function with(scenario, body)
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	rawset(_G, "IsResting", function() return false end)
	rawset(_G, "UnitAffectingCombat", function() return false end)
	Mock.reset()
	Mock.class = "DRUID"
	Mock.unitClass = "PALADIN"
	Mock.playerHeld = {}
	-- Everybody else wears Mark of the Wild, so the queue holds only the ask.
	Mock.held = { [1126] = true, [5232] = true, [6756] = true, [5234] = true, [8907] = true, [9884] = true, [9885] = true }
	local restoreUnits = strangers({ nameplate1 = { "Anna", "Aim" } })
	local ok, err = pcall(function()
		local ns = load(scenario)
		if not ns then return end
		freshPrompt(ns, scenario)
		ns.db.profile.sources.ask = true
		ns.Ask.ARRIVE_SECONDS = 0
		ns.db.profile.sources.self = false
		ns.db.profile.sources.group = false
		ns.db.profile.sources.strangers = false
		body(ns)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	restoreUnits()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

-- The order is the list under it, and the scenarios below drive it.
local function control(ns, key)
	return findOption(ns.optionsTable, key)
end

-- The blessing of `key` as the paladin's buff, and its first rank's id.
local function blessing(ns, key)
	local buff = ns.FindBuff("PALADIN", key)
	return buff, buff and buff.ranks[1]
end

do
	local scenario = "ask-blessing: a druid who chose Might asks a paladin for Might"
	with(scenario, function(ns)
		local entry = asking(ns)
		if not entry then
			fail(scenario, "a paladin beside a druid with no blessing is not asked")
			return
		end
		if entry.buff.wanted.key ~= "wisdom" then
			fail(scenario, "with Automatic a druid with mana asks for " .. tostring(entry.buff.wanted.key) .. ", not Wisdom")
		end
		local pick, up = control(ns, "askOrderPick"), control(ns, "askOrderUp")
		if not (pick and up) then
			fail(scenario, "What I say has no order of blessings to ask a paladin for")
			return
		end
		if pick.hidden() then fail(scenario, "the order of blessings is hidden with asking on") end
		if ns.Ask.HasBlessingOrder() then fail(scenario, "a new profile has an order of its own") end
		if not pick.values().might then fail(scenario, "Blessing of Might is not in the order") end
		pick.set(nil, "might")
		for _ = 1, 4 do up.func() end
		if ns.Ask.BlessingOrder()[1] ~= "might" then
			fail(scenario, "Might moved up four places is " .. tostring(ns.Ask.BlessingOrder()[1]) .. " first")
		end
		ns.Ask.ForgetWorn()
		entry = asking(ns)
		if not (entry and entry.buff.wanted.key == "might") then
			fail(scenario, "with Might first the paladin is asked for " .. tostring(entry and entry.buff.wanted.key))
		end
		local page, section = H.placedOn(ns, "who.askOrderPick")
		if page ~= "click" or not (section and section.key == "click.asking") then
			fail(scenario, "the order is not drawn on What I say, under Asking for a buff")
		end
	end)
end

do
	local scenario = "ask-blessing: the arrows move a blessing and the reset puts back Automatic"
	with(scenario, function(ns)
		local pick, up, down, reset = control(ns, "askOrderPick"), control(ns, "askOrderUp"),
			control(ns, "askOrderDown"), control(ns, "askOrderReset")
		if not (pick and up and down and reset) then
			fail(scenario, "the order has no arrows or no reset")
			return
		end
		local automatic = ns.Ask.BlessingOrder()
		if #automatic < 2 then
			fail(scenario, "SKIPPED -- this client has fewer than two blessings")
			return
		end
		if not reset.hidden() then fail(scenario, "Back to Automatic is shown with Automatic in use") end
		pick.set(nil, automatic[1])
		if not up.disabled() then fail(scenario, "the first blessing can be moved up") end
		down.func()
		local moved = ns.Ask.BlessingOrder()
		if moved[2] ~= automatic[1] or moved[1] ~= automatic[2] then
			fail(scenario, "the first blessing moved down is " .. tostring(moved[1]) .. ", " .. tostring(moved[2]))
		end
		if not ns.Ask.HasBlessingOrder() or reset.hidden() then
			fail(scenario, "a moved blessing left no order of the player's own, or no way back")
		end
		reset.func()
		if ns.Ask.HasBlessingOrder() or ns.db.profile.ask.blessingOrder ~= nil then
			fail(scenario, "Back to Automatic kept the order")
		end
		if ns.Ask.BlessingOrder()[1] ~= automatic[1] then
			fail(scenario, "Automatic's first is " .. tostring(ns.Ask.BlessingOrder()[1]) .. " after the reset")
		end
	end)
end

do
	local scenario = "ask-blessing: a blessing another paladin gave leaves this one asked for the next"
	with(scenario, function(ns)
		local entry = asking(ns)
		if not entry then
			fail(scenario, "SKIPPED -- the paladin was not asked for the first blessing")
			return
		end
		local first = entry.buff.wanted.key
		local _, id = blessing(ns, first)
		Mock.playerHeld = { [id] = true }
		ns.AskNoteGiver("Bert", id)
		ns.Ask.ForgetWorn()
		local second = asking(ns)
		if not second then
			fail(scenario, "wearing " .. first .. " from another paladin, this one was asked for nothing")
		elseif second.buff.wanted.key == first then
			fail(scenario, "this paladin was asked for " .. first .. " again")
		end
	end)
end

do
	local scenario = "ask-blessing: a worn blessing from nobody known holds the ask back"
	with(scenario, function(ns)
		local entry = asking(ns)
		if not entry then
			fail(scenario, "SKIPPED -- the paladin was not asked for the first blessing")
			return
		end
		local _, id = blessing(ns, entry.buff.wanted.key)
		Mock.playerHeld = { [id] = true }
		-- Named once, then a landing that named nobody.
		ns.AskNoteGiver("Bert", id)
		ns.AskNoteGiver(nil, id)
		ns.Ask.ForgetWorn()
		local second = asking(ns)
		if second then
			fail(scenario, "wearing a blessing nobody named, the paladin was asked for " .. tostring(second.buff.wanted.key))
		end
		-- And one named long ago, past its length, is nobody known now.
		ns.AskNoteGiver("Bert", id)
		Mock.advance(4000)
		ns.Ask.ForgetWorn()
		second = asking(ns)
		if second then
			fail(scenario, "a giver named an hour ago still counts: asked for " .. tostring(second.buff.wanted.key))
		end
	end)
end

do
	local scenario = "ask-blessing: a blessing this paladin gave holds the ask back"
	with(scenario, function(ns)
		local entry = asking(ns)
		if not entry then
			fail(scenario, "SKIPPED -- the paladin was not asked for the first blessing")
			return
		end
		local _, id = blessing(ns, entry.buff.wanted.key)
		Mock.playerHeld = { [id] = true }
		ns.AskNoteGiver(entry.name, id)
		ns.Ask.ForgetWorn()
		local second = asking(ns)
		if second then
			fail(scenario, "the paladin who gave the blessing was asked for " .. tostring(second.buff.wanted.key))
		end
	end)
end

do
	local scenario = "ask-blessing: a choice that is no blessing goes back to Automatic"
	with(scenario, function(ns)
		local values, keys = ns.Ask.Blessings()
		ns.db.profile.ask.blessing = "fortitude"
		ns.ClampSettings()
		if ns.db.profile.ask.blessingOrder ~= nil or ns.db.profile.ask.blessing ~= nil then
			fail(scenario, "a saved choice of no blessing was kept: " .. tostring(ns.db.profile.ask.blessing))
		end
		-- The one blessing chosen before the order is its first.
		ns.db.profile.ask.blessing = "might"
		ns.ClampSettings()
		local order = ns.db.profile.ask.blessingOrder
		if not (type(order) == "table" and order[1] == "might" and #order == #keys) then
			fail(scenario, "Might chosen before became the order " .. table.concat(type(order) == "table" and order or {}, ","))
		end
		if ns.db.profile.ask.blessing ~= nil then fail(scenario, "the old choice is still saved") end
		-- A saved order with a key this client lacks, and one twice.
		ns.db.profile.ask.blessingOrder = { "bogus", "might", "might" }
		ns.ClampSettings()
		order = ns.db.profile.ask.blessingOrder
		local seen, sound = {}, type(order) == "table" and order[1] == "might" and #order == #keys
		for _, key in ipairs(type(order) == "table" and order or {}) do
			if seen[key] or not values[key] then sound = false end
			seen[key] = true
		end
		if not sound then
			fail(scenario, "a damaged order was repaired to " .. table.concat(type(order) == "table" and order or {}, ","))
		end
		-- A string from before the order, which chose Might, still brings it.
		ns.db.profile.sources.ask = false
		ns.db.profile.ask.blessingOrder = nil
		ns.db.profile.ask.blessing = "might"
		local old = ns.ExportSettings()
		ns.db.profile.ask.blessing = nil
		local ok, message = ns.ImportSettings(old)
		if not ok then
			fail(scenario, "an older string was refused: " .. tostring(message))
		elseif ns.Ask.BlessingOrder()[1] ~= "might" or not ns.Ask.HasBlessingOrder() then
			fail(scenario, "an older string choosing Might made " .. tostring(ns.Ask.BlessingOrder()[1]) .. " first")
		end
		-- And a string that carries the order brings it back.
		ns.Ask.MoveBlessing(ns.Ask.BlessingOrder()[2], -1)
		local want = table.concat(ns.Ask.BlessingOrder(), ",")
		local carried = ns.ExportSettings()
		ns.Ask.ClearBlessingOrder()
		ok, message = ns.ImportSettings(carried)
		if not ok or table.concat(ns.Ask.BlessingOrder(), ",") ~= want then
			fail(scenario, "a string carrying the order " .. want .. " brought "
				.. table.concat(ns.Ask.BlessingOrder(), ",") .. " (" .. tostring(message) .. ")")
		end
	end)
end
