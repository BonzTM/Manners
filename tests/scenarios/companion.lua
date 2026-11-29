-- Moments with a companion pet (Modules/Pets/Companion.lua): any class, off by
-- default; a press targets the companion by name, does the emote and gives the
-- target back. Asked for by the addon's owner.
--
-- Every scenario name starts with "companion:" so tests/mutations/companion.py
-- can name the one that has to catch it.

local dir, H = ...
local fail, load, pressButton, findOption = H.fail, H.load, H.pressButton, H.findOption

local original = rawget(_G, "C_PetJournal")
local out = true
local function install()
	out = true
	rawset(_G, "C_PetJournal", {
		GetSummonedPetGUID = function() if out then return "BattlePet-0-0001" end return nil end,
		GetPetInfoByPetID = function(guid)
			if guid ~= "BattlePet-0-0001" then return nil end
			return 1, nil, 1, 0, 0, 0, false, "Panda Cub", 132599
		end,
		GetNumPets = function() return 1, 1 end,
	})
end

local function companionEntry(ns)
	for _, e in ipairs(ns.BuildQueue() or {}) do
		if type(e) == "table" and e.name == "?pet:companion" then return e end
	end
	return nil
end

local function armed(ns)
	ns.Prompt:InvalidateMacro()
	ns.Prompt:Refresh()
	return ns.Prompt:GetButton():GetAttribute("macrotext1")
end

local function fight(seconds)
	Mock.frameEvent("PLAYER_REGEN_DISABLED")
	Mock.advance(seconds)
	Mock.frameEvent("PLAYER_REGEN_ENABLED")
	Mock.advance(4)
end

-- The gesture and the answer are picked at random: the first of each here.
local random = math.random
local function with(scenario, fn)
	Mock.reset()
	Mock.class = "ROGUE"
	install()
	math.random = function(n) if n then return 1 end return 0.5 end
	local ns = load(scenario)
	if ns then H.drive(scenario, ns) fn(ns) end
	math.random = random
	rawset(_G, "C_PetJournal", original)
	Mock.reset()
end

do
	local scenario = "companion: off by default, a long fight offers nothing"
	with(scenario, function(ns)
		if ns.db.profile.beast.companion ~= false then fail(scenario, "the switch is not off by default") end
		fight(50)
		if companionEntry(ns) then fail(scenario, "a moment was offered with the switch off") end
		if not findOption(ns.optionsTable, "beastCompanion") then fail(scenario, "a rogue has no Moments with my companion") end
		local page = ns.WindowLayout.pages.pet
		if not (page and page.sections and page.sections[1] and page.sections[1].items[1] == "who.beastCompanion") then
			fail(scenario, "a rogue has no My companion page with the switch on it")
		end
	end)
end

do
	local scenario = "companion: after a long fight, a press pets the companion by name and gives the target back"
	with(scenario, function(ns)
		H.findOption(ns.optionsTable, "beastCompanion").set(nil, true)
		fight(20)
		if companionEntry(ns) then fail(scenario, "a short fight offered a moment") end
		fight(50)
		local entry = companionEntry(ns)
		if not (entry and entry.bond == "praise") then fail(scenario, "no well done after a long fight") return end
		if ns.Prompt:ReasonText(entry) ~= ns.L["tell %s: well done"]:format("Panda Cub") then
			fail(scenario, "the second line reads |" .. tostring(ns.Prompt:ReasonText(entry)) .. "|")
		end
		local macro = armed(ns)
		local want = "/targetexact Panda Cub\n/praise\n/emote gives Panda Cub a proud nod. Panda Cub nuzzles closer.\n/targetlasttarget"
		if macro ~= want then fail(scenario, "the macro is |" .. tostring(macro) .. "|") return end
		local said = table.concat(ns.BeastLines(), "\n")
		if not (said:find("Panda Cub", 1, true) and said:find("praise", 1, true)) then
			fail(scenario, "/manners debug does not show the moment waiting: " .. said)
		end
		if not ns.FullReport():find("moments with your companion", 1, true) then fail(scenario, "the full check-up leaves the companion out") end
		local ran = pressButton(ns)
		if ran ~= macro then fail(scenario, "the press ran " .. tostring(ran)) end
		if companionEntry(ns) then fail(scenario, "the moment is still offered after the press") end
		fight(50)
		if companionEntry(ns) then fail(scenario, "a second moment came inside the gap") end
	end)
end

do
	local scenario = "companion: put away, the moment goes with it"
	with(scenario, function(ns)
		H.findOption(ns.optionsTable, "beastCompanion").set(nil, true)
		fight(50)
		if not companionEntry(ns) then fail(scenario, "no moment after a long fight") return end
		out = false
		if companionEntry(ns) then fail(scenario, "the moment stayed after the companion was put away") end
	end)
end

do
	local scenario = "companion: each moment and the answer have a switch of their own"
	with(scenario, function(ns)
		for _, key in ipairs({ "beastCompanionPace", "beastCompanionHello", "beastCompanionPraise",
			"beastCompanionRoad", "beastCompanionAnswer", "beastCompanionWords" }) do
			if not findOption(ns.optionsTable, key) then fail(scenario, "the My companion page has no " .. key) end
		end
		H.findOption(ns.optionsTable, "beastCompanion").set(nil, true)
		H.findOption(ns.optionsTable, "beastCompanionPraise").set(nil, false)
		fight(50)
		if companionEntry(ns) then fail(scenario, "well done was offered with its switch off") end
		H.findOption(ns.optionsTable, "beastCompanionPraise").set(nil, true)
		H.findOption(ns.optionsTable, "beastCompanionAnswer").set(nil, false)
		fight(50)
		if not companionEntry(ns) then fail(scenario, "no well done with its switch back on") return end
		local macro = armed(ns)
		if macro ~= "/targetexact Panda Cub\n/praise\n/emote gives Panda Cub a proud nod.\n/targetlasttarget" then
			fail(scenario, "with the answer off the macro is |" .. tostring(macro) .. "|")
		end
	end)
end

do
	-- Life's small events each bring their own moment, with their own emote,
	-- reason and gesture: a level, a quest handed in, an inn, back from the dead,
	-- standing still a while, and the companion called out after login.
	local scenario = "companion: a level, a quest, an inn, a return, a pause and a summon each bring a moment"
	with(scenario, function(ns)
		H.findOption(ns.optionsTable, "beastCompanion").set(nil, true)
		ns.db.profile.beast.companionPace = "often"
		local C = ns.Beast.Companion
		local function clear()
			C.Suspend()
			C.Resume()
			ns.addon.db.char.companionBondAt = nil
		end
		local function expect(kind, emote, gesture)
			local entry = companionEntry(ns)
			if not (entry and entry.bond == kind) then
				fail(scenario, kind .. ": no moment (" .. tostring(entry and entry.bond) .. ")")
				return
			end
			local macro = armed(ns) or ""
			if not macro:find("\n" .. emote .. "\n", 1, true) then fail(scenario, kind .. ": the emote is not " .. emote .. ": " .. macro) end
			if not macro:find(gesture:format("Panda Cub"), 1, true) then fail(scenario, kind .. ": no gesture in " .. macro) end
			clear()
		end
		Mock.frameEvent("PLAYER_LEVEL_UP")
		Mock.runTimers(4)
		expect("levelup", "/proud", ns.L["lifts %s up high to celebrate."])
		Mock.frameEvent("QUEST_TURNED_IN")
		Mock.advance(1)
		expect("quest", "/praise", ns.L["slips %s a little treat."])
		rawset(_G, "IsResting", function() return true end)
		Mock.frameEvent("PLAYER_UPDATE_RESTING")
		rawset(_G, "IsResting", function() return false end)
		Mock.frameEvent("PLAYER_UPDATE_RESTING")
		Mock.advance(60)
		rawset(_G, "IsResting", function() return true end)
		Mock.frameEvent("PLAYER_UPDATE_RESTING")
		Mock.runTimers(4)
		if companionEntry(ns) then fail(scenario, "a minute out of town and back brought a cuddle") end
		rawset(_G, "IsResting", function() return false end)
		Mock.frameEvent("PLAYER_UPDATE_RESTING")
		Mock.advance(700)
		rawset(_G, "IsResting", function() return true end)
		Mock.frameEvent("PLAYER_UPDATE_RESTING")
		Mock.runTimers(4)
		expect("home", "/cuddle", ns.L["makes a cozy spot for %s to curl up in."])
		rawset(_G, "IsResting", function() return false end)
		Mock.frameEvent("PLAYER_DEAD")
		Mock.frameEvent("PLAYER_UNGHOST")
		Mock.runTimers(4)
		expect("back", "/hug", ns.L["hugs %s, who waited the whole time."])
		rawset(_G, "GetUnitSpeed", function() return 0 end)
		for _ = 1, 9 do Mock.advance(10) companionEntry(ns) end
		expect("play", "/beckon", ns.L["tosses a pebble for %s to chase."])
		rawset(_G, "GetUnitSpeed", function() return 7 end)
		out = false
		companionEntry(ns)
		out = true
		companionEntry(ns)
		local entry = companionEntry(ns)
		if not (entry and entry.bond == "hello") then fail(scenario, "calling it out after login said no hello") end
		clear()
		ns.db.profile.beast.companionQuest = false
		Mock.frameEvent("QUEST_TURNED_IN")
		Mock.advance(1)
		if companionEntry(ns) then fail(scenario, "a quest brought a moment with its switch off") end
		local said = {}
		for i = 1, 30 do
			local line = C.Words and C.Words("praise", "Panda Cub", 200)
			if line then said[line] = true end
		end
		if not said[(ns.L["You were so brave back there, {name}!"]:gsub("{name}", "Panda Cub"))] then
			fail(scenario, "the companion's own words are not said")
		end
	end)
end

-- How a moment comes, By itself. Sending chat is a restricted call: outside a
-- hardware event the client blocks it (ADDON_ACTION_BLOCKED), so a scan or a
-- timer never sends. The moment is parked and the next key press or click in
-- the world sends it. The rig records what went out and the frames made, and
-- can make the send raise the block.
local function rig(ns, blocking)
	H.findOption(ns.optionsTable, "beastCompanion").set(nil, true)
	local mode = H.findOption(ns.optionsTable, "beastCompanionMode")
	if not mode then return nil end
	mode.set(nil, "auto")
	local r = { sent = {}, made = {}, chat = rawget(_G, "C_ChatInfo"), create = CreateFrame }
	rawset(_G, "C_ChatInfo", setmetatable({ SendChatMessage = function(text, channel)
		if blocking then
			Mock.frameEvent("ADDON_ACTION_BLOCKED", "Manners", "UNKNOWN()")
			error("blocked", 0)
		end
		r.sent[#r.sent + 1] = { text, channel }
	end }, { __index = r.chat }))
	CreateFrame = function(...)
		local f = r.create(...)
		r.made[#r.made + 1] = f
		return f
	end
	function r.keys()
		for _, f in ipairs(r.made) do
			if f.scripts and f.scripts.OnKeyDown then return f end
		end
		return nil
	end
	function r.done()
		rawset(_G, "C_ChatInfo", r.chat)
		CreateFrame = r.create
	end
	return r
end

do
	local scenario = "companion: by itself, the scan sends nothing and a key press sends the emote"
	with(scenario, function(ns)
		local mode = H.findOption(ns.optionsTable, "beastCompanionMode")
		if not mode then fail(scenario, "no How a moment comes on My companion") return end
		if mode.get() ~= "prompt" then fail(scenario, "a moment does not wait on the prompt out of the box") end
		local r = rig(ns)
		fight(50)
		local entry = companionEntry(ns)
		Mock.advance(1)
		companionEntry(ns)
		if entry then fail(scenario, "the moment waits on the prompt though it comes by itself") end
		if #r.sent ~= 0 then fail(scenario, "the scan sent the emote by itself") end
		local keys = r.keys()
		if not keys then r.done() fail(scenario, "no key frame waits for the next key press") return end
		if not (keys:IsShown() and keys._keyboard and keys._propagate) then
			fail(scenario, "the key frame is not shown, listening and passing keys on to the game")
		end
		if not table.concat(ns.BeastLines(), "\n"):find("waits for your next key press", 1, true) then
			fail(scenario, "/manners debug does not show the parked moment")
		end
		Mock.fire(keys, "OnKeyDown", "A")
		if #r.sent ~= 1 then r.done() fail(scenario, ("%d lines went out on the key press, not one"):format(#r.sent)) return end
		if r.sent[1][2] ~= "EMOTE" or r.sent[1][1] ~= "gives Panda Cub a proud nod. Panda Cub nuzzles closer." then
			fail(scenario, ("it said |%s| in %s"):format(tostring(r.sent[1][1]), tostring(r.sent[1][2])))
		end
		if keys:IsShown() then fail(scenario, "the key frame stays up after the send") end
		Mock.fire(keys, "OnKeyDown", "B")
		fight(50)
		companionEntry(ns)
		if r.keys():IsShown() then fail(scenario, "a second moment was parked inside the gap") end
		Mock.fire(keys, "OnKeyDown", "C")
		r.done()
		if #r.sent ~= 1 then fail(scenario, "a second moment came by itself inside the gap") end
	end)
end

do
	local scenario = "companion: by itself, a click in the world sends the emote"
	with(scenario, function(ns)
		local r = rig(ns)
		if not r then fail(scenario, "no How a moment comes on My companion") return end
		fight(50)
		companionEntry(ns)
		if #r.sent ~= 0 then r.done() fail(scenario, "the scan sent the emote by itself") return end
		Mock.fire(WorldFrame, "OnMouseDown", "LeftButton")
		r.done()
		if #r.sent ~= 1 or r.sent[1][2] ~= "EMOTE" then fail(scenario, ("%d lines went out on the click"):format(#r.sent)) end
		if r.keys():IsShown() then fail(scenario, "the key frame stays up after the click") end
	end)
end

do
	local scenario = "companion: by itself, nothing is sent or touched in a fight"
	with(scenario, function(ns)
		local r = rig(ns)
		if not r then fail(scenario, "no How a moment comes on My companion") return end
		fight(50)
		companionEntry(ns)
		local keys = r.keys()
		if not keys then r.done() fail(scenario, "no key frame was made") return end
		keys._propagate = "marker"
		Mock.inCombat = true
		Mock.frameEvent("PLAYER_REGEN_DISABLED")
		if keys:IsShown() then fail(scenario, "the key frame is still up when the fight starts") end
		Mock.fire(keys, "OnKeyDown", "A")
		Mock.fire(WorldFrame, "OnMouseDown", "LeftButton")
		companionEntry(ns)
		if keys:IsShown() then fail(scenario, "the scan raised the key frame in a fight") end
		if #r.sent ~= 0 then fail(scenario, "an emote went out in a fight") end
		if keys._propagate ~= "marker" then fail(scenario, "keyboard propagation was touched in a fight") end
		Mock.inCombat = false
		Mock.frameEvent("PLAYER_REGEN_ENABLED")
		Mock.advance(4)
		companionEntry(ns)
		if not keys:IsShown() then fail(scenario, "the parked moment did not come back after the fight") end
		Mock.fire(keys, "OnKeyDown", "A")
		r.done()
		if #r.sent ~= 1 then fail(scenario, "the moment parked before the fight did not go after it") end
	end)
end

do
	local scenario = "companion: by itself, a blocked send turns the session to the prompt"
	with(scenario, function(ns)
		local r = rig(ns, true)
		if not r then fail(scenario, "no How a moment comes on My companion") return end
		fight(50)
		companionEntry(ns)
		local keys = r.keys()
		if not keys then r.done() fail(scenario, "no key frame was made") return end
		Mock.fire(keys, "OnKeyDown", "A")
		local entry = companionEntry(ns)
		r.done()
		if not (entry and entry.bond == "praise") then fail(scenario, "the moment did not go on the prompt after the block") return end
		if keys:IsShown() then fail(scenario, "the key frame stays up after the block") end
		if not table.concat(ns.BeastLines(), "\n"):find("the game blocked the /emote", 1, true) then
			fail(scenario, "/manners debug does not say why moments are on the prompt")
		end
		local sent = #r.sent
		fight(50)
		Mock.fire(keys, "OnKeyDown", "B")
		if #r.sent ~= sent then fail(scenario, "a send was tried again after the block") end
	end)
end
