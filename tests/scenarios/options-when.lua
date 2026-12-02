-- The When to offer tab (Options/When.lua, BuildWhenTab): "when does the
-- prompt offer, and when does it hold back". Two sections, Already buffed and
-- Hold back; the favours, timings and targeting are defined in the Advanced
-- group, and the options window draws them on this page, so no note points
-- there. The combat switch and the mana floor moved here from other tabs
-- without changing the keys they save under, and the floor says under itself
-- what it does at the value it is set to.
--
-- Called by scenarios.lua with the addon directory and its helpers.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive
local optionText = H.optionText

local function noErrors(scenario, ns)
	for _, e in ipairs(ns.errors or {}) do
		fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
	end
end

local function session(scenario)
	Mock.reset()
	local ns = load(scenario)
	if not ns then return nil end
	drive(scenario, ns)
	return ns
end

local function whenTab(ns)
	return ns.optionsTable and ns.optionsTable.args and ns.optionsTable.args.when
end

-- ------------------------------------------------------------------ when 1
-- The tab holds its two sections in order, and nothing else: the timings are
-- not on it, and the combat switch and the mana floor are.
do
	local scenario = "when tab: the two sections in order"
	local ns = session(scenario)
	local tab = ns and whenTab(ns)
	if ns and not tab then
		fail(scenario, "no When to offer tab on the page")
	elseif tab then
		-- The combat switch went to Look: it only stops the flashes, and
		-- among the switches that stop offers it read as one of them.
		-- Your own buffs under a heading of their own, after other people's
		-- (round 37).
		local ORDER = { "rightNow", "buffedHeader", "whenBuffed", "refreshUnder", "refreshRaid",
			"alwaysNote", "verifiedOnly", "selfHeader", "selfTopUp", "selfLead", "selfLeadNote",
			"wayHeader", "hideMounted", "hideFishing", "hideCrafting", "manaFloor", "manaFloorKeeps", "manaNote",
			-- In battlegrounds and arenas (tests/scenarios/battleground.lua).
			"battleHeader", "battleTeam", "battleSpeak", "battleThank", "battleItems" }
		local last
		for _, key in ipairs(ORDER) do
			local control = tab.args[key]
			if not control then
				fail(scenario, key .. " is not on the When to offer tab")
			else
				if last and not (control.order > last.order) then
					fail(scenario, ("the section order is wrong: %s (%s) does not come after %s (%s)")
						:format(key, tostring(control.order), last.key, tostring(last.order)))
				end
				last = { key = key, order = control.order }
			end
		end
		for key in pairs(tab.args) do
			local known = false
			for _, k in ipairs(ORDER) do if k == key then known = true end end
			if not known then
				fail(scenario, key .. " is on the When to offer tab, which should hold only its two sections")
			end
		end
		-- Defined in the Advanced group, under the keys they always had.
		for _, key in ipairs({ "timingHeader", "reciprocateWindow", "keepDebts",
			"retryCooldown", "scanInterval" }) do
			if tab.args[key] then
				fail(scenario, key .. " is still on the When to offer tab rather than under Advanced")
			end
		end
		if tab.order ~= 3 then
			fail(scenario, "the tab is at order " .. tostring(tab.order) .. " rather than third")
		end
		-- How long a favour waits is asked here first, and answered by the
		-- control itself: the window draws Favours on this page, open.
		if ns.WindowLayout then
			local pageId, section = H.placedOn(ns, "advanced.reciprocateWindow")
			if pageId ~= "when" or (section and section.fold) then
				fail(scenario, "When to offer does not show how long a favour waits")
			end
		end
		noErrors(scenario, ns)
	end
end

-- ------------------------------------------------------------------ when 2
-- The Already buffed choices run from least mana to most, and the lines under
-- them follow the choice. "Only offer people whose buffs can be read" goes
-- with Always offer, which reads nobody's buffs and so is never refused one:
-- shown there, it would be a switch that changes nothing.
do
	local scenario = "when tab: the already-buffed choices and what follows them"
	local ns = session(scenario)
	local tab = ns and whenTab(ns)
	if tab then
		local choice = tab.args.whenBuffed
		local sorting = choice.sorting
		if type(sorting) ~= "table" or sorting[1] ~= "skip" or sorting[2] ~= "refresh"
			or sorting[3] ~= "always" then
			fail(scenario, "the choices are not listed skip, refresh, always")
		end
		for _, key in ipairs({ "skip", "refresh", "always" }) do
			if type(choice.values[key]) ~= "string" then
				fail(scenario, "the " .. key .. " choice has no label")
			end
		end
		local f = ns.db.profile.filters
		local saved = f.whenBuffed
		local refresh, note = tab.args.refreshUnder, tab.args.alwaysNote
		local verified = tab.args.verifiedOnly
		if not verified then
			fail(scenario, "Only offer people whose buffs can be read is not on the When to offer tab")
		end
		for _, case in ipairs({
			{ "skip", true, true, false }, { "refresh", false, true, false }, { "always", true, false, true },
		}) do
			f.whenBuffed = case[1]
			if refresh.hidden() ~= case[2] then
				fail(scenario, "with " .. case[1] .. " chosen, the top-up slider is "
					.. (case[2] and "shown" or "hidden"))
			end
			if note.hidden() ~= case[3] then
				fail(scenario, "with " .. case[1] .. " chosen, the Always note is "
					.. (case[3] and "shown" or "hidden"))
			end
			if verified and verified.hidden() ~= case[4] then
				fail(scenario, "with " .. case[1] .. " chosen, Only offer people whose buffs can be read is "
					.. (case[4] and "shown" or "hidden"))
			end
		end
		f.whenBuffed = "always"
		local text = optionText(note.name)
		if not (text:find("My target first", 1, true) and text:find("Who to buff", 1, true)) then
			fail(scenario, "the Always note does not name My target first and its tab: " .. text)
		end
		f.whenBuffed = saved
		noErrors(scenario, ns)
	end
end

-- ------------------------------------------------------------------ when 4
-- The line under the mana floor says what the floor does at its value, and
-- goes with the floor on a class with no mana bar.
do
	local scenario = "when tab: the mana note follows the floor"
	local ns = session(scenario)
	local tab = ns and whenTab(ns)
	if tab then
		local note, floor = tab.args.manaNote, tab.args.manaFloor
		local f = ns.db.profile.filters
		local saved = f.manaFloor

		f.manaFloor = 0
		local text = optionText(note.name)
		if not text:find("Off", 1, true) then
			fail(scenario, "the mana note at zero does not say the floor is off: " .. text)
		end

		f.manaFloor = 30
		text = optionText(note.name)
		if not text:find("Below 30%", 1, true) then
			fail(scenario, "the mana note at 30 does not say where it stops: " .. text)
		elseif not text:find("35%", 1, true) then
			fail(scenario, "the mana note at 30 does not say the rest comes back at 35%: " .. text)
		end
		f.manaFloor = saved

		local class = ns.caps.class
		ns.caps.class = "WARRIOR"
		if not note.hidden() then
			fail(scenario, "the mana note is on a warrior's page")
		end
		if not floor.hidden() then
			fail(scenario, "the mana floor is on a warrior's page")
		end
		ns.caps.class = "MAGE"
		if note.hidden() then
			fail(scenario, "the mana note is missing from a mage's page")
		end
		ns.caps.class = class
		noErrors(scenario, ns)
	end
end

-- ------------------------------------------------------------------ when 5
-- "Only offer people whose buffs can be read" is read on every scan as a yes
-- or no (Queue.lua): a string or a number a damaged or hand-edited file holds
-- is true there for good, holding back every unverified offer, and the box on
-- the page cannot show it. The repair puts it back to off, and leaves a real
-- answer as it is.
do
	local scenario = "when tab: a nonsense Only offer people whose buffs can be read is repaired"
	local ns = session(scenario)
	local tab = ns and whenTab(ns)
	if tab then
		local f = ns.db.profile.filters
		local saved = f.verifiedOnly
		for _, good in ipairs({ true, false }) do
			f.verifiedOnly = good
			ns.ClampSettings()
			if f.verifiedOnly ~= good then
				fail(scenario, "the repair changed a saved " .. tostring(good) .. " to "
					.. tostring(f.verifiedOnly))
			end
		end
		for _, nonsense in ipairs({ "yes", 1 }) do
			f.verifiedOnly = nonsense
			ns.ClampSettings()
			if f.verifiedOnly ~= false then
				fail(scenario, "a nonsense value for Only offer people whose buffs can be read survived"
					.. " the repair: " .. tostring(f.verifiedOnly))
			end
		end
		f.verifiedOnly = saved
		noErrors(scenario, ns)
	end
end
Mock.reset()
