-- "Ask for my missing buffs now" (Ask.lua, Ask.Now; issue 89): a one-minute
-- window, opened by a button on Who to buff and an entry in the minimap menu.
-- While it is open the ask leads the prompt, and the city rule, the two-minute
-- rest and the half-minute arrival wait stand aside; the off-in-a-fight,
-- battleground, ten-minute and never-offer rules hold. No setting is written.
--
-- The setup is tests/scenarios/ask.lua's: a quiet world (out in the open,
-- nobody fighting), each scenario changing the one thing it is about.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, pressButton, owe = H.strangers, H.freshPrompt, H.pressButton, H.owe
local findOption = H.findOption

local TOUCHED = { "IsResting", "UnitAffectingCombat", "IsInInstance", "UnitIsAFK", "UnitIsDND", "UnitLevel",
	"C_FriendList", "UnitIsDeadOrGhost", "UnitExists", "UnitInRange", "UnitIsVisible",
	"IsSpellKnown", "IsPlayerSpell", "MenuUtil" }
local original = {}
for _, name in ipairs(TOUCHED) do original[name] = rawget(_G, name) end

local QUIET = {
	IsResting = function() return false end,
	UnitAffectingCombat = function() return false end,
	UnitInRange = function() return true, true end,
	UnitIsVisible = function() return true end,
}

local function with(scenario, globals, body)
	for name, value in pairs(QUIET) do rawset(_G, name, value) end
	for name, value in pairs(globals or {}) do rawset(_G, name, value) end
	local ok, err = pcall(body)
	for _, name in ipairs(TOUCHED) do rawset(_G, name, original[name]) end
	Mock.inCombat = false
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local function noErrors(scenario, ns)
	for _, e in ipairs(ns.errors or {}) do
		fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
	end
end

local function said()
	return table.concat(Mock.printed, "\n")
end

-- The ask in the queue, or nil; and its place.
local function asking(ns)
	for i, entry in ipairs(ns.BuildQueue()) do
		if entry.ask then return entry, i end
	end
	return nil
end

-- `class` (a warrior by default: nothing to give anybody) with Anna Aim, a
-- priest, on a nameplate, and asking ticked. `setup` changes the mock first.
local function ready(scenario, setup, class)
	Mock.reset()
	Mock.class = class or "WARRIOR"
	Mock.unitClass = "PRIEST"
	Mock.playerHeld = {}
	local names = { nameplate1 = { "Anna", "Aim" } }
	if setup then names = setup(names) or names end
	local restoreUnits = strangers(names)
	local ns = load(scenario)
	if not ns then
		restoreUnits()
		return nil
	end
	freshPrompt(ns, scenario)
	ns.db.profile.sources.ask = true
	ns.Ask.ARRIVE_SECONDS = 0
	return ns, restoreUnits
end

-- A context menu in the shape the client's MenuUtil hands the generator.
local function newMenu(text, fn)
	local d = { text = text, fn = fn, items = {}, enabled = true }
	local function add(child)
		d.items[#d.items + 1] = child
		return child
	end
	function d:CreateTitle(t) return add({ text = t, title = true, items = {} }) end
	function d:CreateDivider() return add({ divider = true, items = {} }) end
	function d:CreateButton(t, f) return add(newMenu(t, f)) end
	function d:CreateCheckbox(t, get, set)
		local c = newMenu(t, set)
		c.kind, c.get = "checkbox", get
		return add(c)
	end
	function d:CreateRadio(t, get, set)
		local c = newMenu(t, set)
		c.kind, c.get = "radio", get
		return add(c)
	end
	function d:SetEnabled(on) self.enabled = on and true or false end
	function d:SetTooltip(fn) self.tooltip = fn end
	return d
end

local function openMenu()
	local opened
	rawset(_G, "MenuUtil", {
		CreateContextMenu = function(owner, generator)
			local root = newMenu()
			generator(owner, root)
			opened = root
			return root
		end,
	})
	local ok, err = pcall(Mock.broker.OnClick, {}, "RightButton")
	if not ok then error("right-clicking threw -> " .. tostring(err)) end
	return opened
end

local function entryOf(menu, pattern)
	for _, item in ipairs(menu and menu.items or {}) do
		if item.text and tostring(item.text):find(pattern) then return item end
	end
end

local NOW = "^Ask for my missing buffs now"

-- ---------------------------------------------------------------------- 1
do
	local scenario = "ask-now: in a city with Ask in cities and inns too off, the button puts the ask first for the next press"
	with(scenario, { IsResting = function() return true end }, function()
		local ns, restoreUnits = ready(scenario, function()
			Mock.groupSize = 2
			return { party1 = { "Anna", "Aim" } }
		end)
		if not ns then return end
		local db = ns.db.profile
		if db.ask.inTowns ~= false then fail(scenario, "SKIPPED -- ask.inTowns is not off") end
		if asking(ns) then fail(scenario, "somebody is asked in a city before the button") end
		Mock.printed = {}
		ns.Ask.Now()
		local entry, place = asking(ns)
		if not entry then
			fail(scenario, "after the button nobody is asked in a city")
		else
			if place ~= 1 then fail(scenario, "the ask is number " .. tostring(place) .. " in the queue, not first") end
			if entry.priority ~= ns.Ask.NOW_PRIORITY then fail(scenario, "its priority is " .. tostring(entry.priority)) end
		end
		ns.Prompt:Refresh()
		local showing = ns.Prompt:Showing()
		if not (showing and showing.ask) then fail(scenario, "the prompt is not on the ask") end
		local macro = ns.Prompt:GetButton():GetAttribute("macrotext1")
		if type(macro) ~= "string" or not macro:find("^/w Anna Aim ") then
			fail(scenario, "the prompt's macro is |" .. tostring(macro) .. "|, not the whisper")
		end
		if not said():find("Anna", 1, true) then
			fail(scenario, "the button did not say who the next press asks: |" .. said() .. "|")
		end
		if db.ask.inTowns ~= false then fail(scenario, "the button ticked Ask in cities and inns too") end
		noErrors(scenario, ns)
		restoreUnits()
	end)
end

-- ---------------------------------------------------------------------- 2
do
	local scenario = "ask-now: the ask comes ahead of passers-by waiting for your buff, without the half-minute or the two-minute wait"
	with(scenario, {}, function()
		-- A mage, two people owed Intellect, and two priests who wear it.
		local ns, restoreUnits = ready(scenario, function()
			return { nameplate1 = { "Anna", "Aim" }, nameplate2 = { "Bram", "Bold" } }
		end, "MAGE")
		if not ns then return end
		Mock.held = { [1459] = true }
		ns.ForgetAuraCache()
		owe(ns, "Zed Zap")
		owe(ns, "Yan Yew")
		ns.Ask.ARRIVE_SECONDS = 30
		-- Two minutes of rest not yet over, nobody here half a minute.
		ns.Ask.lastAt = GetTime() - 10
		if asking(ns) then fail(scenario, "somebody is asked inside the half minute and the rest, with no button") end
		local before = ns.BuildQueue()
		if #before < 2 then fail(scenario, "SKIPPED -- nobody is waiting for your buff: " .. #before) end
		ns.Ask.Now()
		local queue = ns.BuildQueue()
		local first = queue[1]
		if not (first and first.ask) then
			fail(scenario, "with " .. (#queue - 1) .. " waiting for your buff the ask is not first (" .. tostring(first and first.reason) .. ")")
		elseif #queue < 3 then
			fail(scenario, "SKIPPED -- the people waiting are gone from the queue: " .. #queue)
		end
		ns.Prompt:Refresh()
		local showing = ns.Prompt:Showing()
		if not (showing and showing.ask) then fail(scenario, "the prompt does not show the ask over those waiting") end
		noErrors(scenario, ns)
		restoreUnits()
	end)
end

-- ---------------------------------------------------------------------- 3
do
	local scenario = "ask-now: two presses in the minute ask two people for two buffs, and nobody twice in ten minutes"
	with(scenario, {}, function()
		local ns, restoreUnits = ready(scenario, function()
			return { nameplate1 = { "Anna", "Aim" }, nameplate2 = { "Bram", "Bold" } }
		end)
		if not ns then return end
		ns.Ask.Now()
		local seen, presses = {}, 0
		for _ = 1, 8 do
			local entry = asking(ns)
			if not entry then break end
			local pair = entry.name .. "/" .. tostring(entry.buff and entry.buff.key)
			if seen[pair] then fail(scenario, pair .. " is asked twice in the window") end
			seen[pair] = true
			ns.Prompt:Refresh()
			local ran = pressButton(ns)
			if type(ran) ~= "string" or not ran:find("^/w " .. entry.name) then
				fail(scenario, "a press ran |" .. tostring(ran) .. "|, not a whisper to " .. entry.name)
				break
			end
			presses = presses + 1
			Mock.advance(3)
		end
		if presses < 2 then fail(scenario, "only " .. presses .. " press(es) asked anybody in the minute, not two") end
		local people = {}
		for pair in pairs(seen) do people[pair:match("^(.-)/")] = true end
		if not (people["Anna Aim"] and people["Bram Bold"]) then
			fail(scenario, "the presses did not reach both people")
		end
		-- The window over and ten minutes not yet: nobody is asked for the same buff again.
		Mock.advance(61)
		ns.Ask.Now()
		for pair in pairs(seen) do
			local entry = asking(ns)
			if entry and (entry.name .. "/" .. tostring(entry.buff and entry.buff.key)) == pair then
				fail(scenario, pair .. " is asked again inside ten minutes")
			end
		end
		noErrors(scenario, ns)
		restoreUnits()
	end)
end

-- ---------------------------------------------------------------------- 4
do
	local scenario = "ask-now: after a minute the usual rules are back: last on the prompt, held in a city"
	with(scenario, {}, function()
		local ns, restoreUnits = ready(scenario, function()
			return { nameplate1 = { "Anna", "Aim" }, nameplate2 = { "Bram", "Bold" } }
		end, "MAGE")
		if not ns then return end
		Mock.held = { [1459] = true }
		ns.ForgetAuraCache()
		owe(ns, "Zed Zap")
		ns.Ask.Now()
		if not ns.Ask.NowOpen() then fail(scenario, "the window is not open after the button") end
		Mock.advance(59)
		if not ns.Ask.NowOpen() then fail(scenario, "the window shut before a minute") end
		Mock.advance(1)
		if ns.Ask.NowOpen() then fail(scenario, "the window is still open after a minute") end
		Mock.advance(5)
		if ns.Ask.NowOpen() then fail(scenario, "the window opened again of itself") end
		-- Out in the world the ask is last again.
		owe(ns, "Zed Zap")
		local queue = ns.BuildQueue()
		local entry, place = asking(ns)
		if entry and place ~= #queue then fail(scenario, "after the window the ask is number " .. place .. " of " .. #queue) end
		if entry and entry.priority ~= ns.Ask.PRIORITY then fail(scenario, "its priority is " .. tostring(entry.priority)) end
		-- In a city it is held again, and so is the half minute and the rest.
		rawset(_G, "IsResting", function() return true end)
		if asking(ns) then fail(scenario, "somebody is asked in a city after the window") end
		if ns.Ask.HeldBack(ns.db.profile, GetTime()) ~= "town" then
			fail(scenario, "a city does not hold the ask back after the window: " .. tostring(ns.Ask.HeldBack(ns.db.profile, GetTime())))
		end
		rawset(_G, "IsResting", QUIET.IsResting)
		ns.Ask.lastAt = GetTime() - 10
		if ns.Ask.HeldBack(ns.db.profile, GetTime()) ~= "rest" then
			fail(scenario, "the two-minute rest does not hold after the window")
		end
		ns.Ask.lastAt = nil
		ns.Ask.ARRIVE_SECONDS = 30
		-- Gone out of reach for a scan and back: the half minute starts again.
		local nameplates = ns.nameplateUnits
		ns.nameplateUnits = {}
		asking(ns)
		ns.nameplateUnits = nameplates
		Mock.advance(5)
		if asking(ns) then
			fail(scenario, "somebody who just came near is asked after the window, with no half minute")
		end
		noErrors(scenario, ns)
		restoreUnits()
	end)
end

-- ---------------------------------------------------------------------- 5
do
	local scenario = "ask-now: works with Ask people for a buff I'm missing off and changes no setting"
	with(scenario, { IsResting = function() return true end }, function()
		-- A rogue (nothing to give) and a mage (a prompt of its own): both with the switch off.
		local ns, restoreUnits = ready(scenario, nil, "ROGUE")
		if not ns then return end
		local db = ns.db.profile
		db.sources.ask = false
		if ns.defaults.profile.sources.ask ~= false or ns.defaults.profile.ask.inTowns ~= false then
			fail(scenario, "asking or asking in cities is on out of the box")
		end
		if ns.CanCastAnything() then fail(scenario, "SKIPPED -- a rogue has a prompt with asking off") end
		ns.Ask.Now()
		if db.sources.ask ~= false then fail(scenario, "the button switched asking on") end
		if db.ask.inTowns ~= false then fail(scenario, "the button changed ask.inTowns") end
		if not ns.CanCastAnything() then fail(scenario, "a rogue has nothing to cast in the window, with asking off") end
		local entry = asking(ns)
		if not entry then fail(scenario, "nobody is asked by a rogue in a city in the window, with asking off") end
		ns.Prompt:Refresh()
		if not ns.Prompt:GetButton():IsShown() then fail(scenario, "no prompt comes up for a rogue in the window") end
		Mock.advance(61)
		if ns.CanCastAnything() or asking(ns) then fail(scenario, "the rogue is still asking after the window, with the switch off") end
		noErrors(scenario, ns)
		restoreUnits()

		ns, restoreUnits = ready(scenario, nil, "MAGE")
		if not ns then return end
		db = ns.db.profile
		db.sources.ask = false
		Mock.held = { [1459] = true }
		ns.ForgetAuraCache()
		owe(ns, "Zed Zap")
		if asking(ns) then fail(scenario, "a mage asks with the switch off and no window") end
		ns.Ask.Now()
		local queue = ns.BuildQueue()
		if not (queue[1] and queue[1].ask) then
			fail(scenario, "a mage with buffs to give is not first asked in the window, with asking off")
		end
		if db.sources.ask ~= false or db.ask.inTowns ~= false then fail(scenario, "a setting changed") end
		noErrors(scenario, ns)
		restoreUnits()
	end)
end

-- ---------------------------------------------------------------------- 6
do
	local scenario = "ask-now: never in a fight or a battleground, and the menu entry is greyed in a fight"
	with(scenario, {}, function()
		local ns, restoreUnits = ready(scenario)
		if not ns then return end
		local ns2 = ns
		-- The window open before the fight: the fight shuts it out all the same.
		ns.Ask.Now()
		if not asking(ns) then fail(scenario, "SKIPPED -- nobody to ask in the window") end
		Mock.inCombat = true
		if asking(ns) then fail(scenario, "somebody is asked in a fight with the window open") end
		if ns.Ask.HeldBack(ns.db.profile, GetTime()) ~= "fight" then fail(scenario, "a fight does not hold an open window back") end
		Mock.inCombat = false
		for _, kind in ipairs({ "pvp", "arena" }) do
			rawset(_G, "IsInInstance", function() return true, kind end)
			if asking(ns) then fail(scenario, "somebody is asked in " .. kind .. " with the window open") end
		end
		-- The button in a fight, and in a battleground, says no and opens nothing.
		ns.Ask.nowUntil = nil
		Mock.inCombat = true
		Mock.printed = {}
		ns.Ask.Now()
		if ns.Ask.NowOpen() then fail(scenario, "the button opened the window in a fight") end
		if not said():find("fight", 1, true) then fail(scenario, "the button said nothing in a fight: |" .. said() .. "|") end
		Mock.inCombat = false
		Mock.printed = {}
		ns.Ask.Now()
		if not said():find("battleground", 1, true) then fail(scenario, "the button said nothing in a battleground: |" .. said() .. "|") end
		rawset(_G, "IsInInstance", original.IsInInstance)
		-- The menu entry, greyed with the fight's label and a tooltip, clicked anyway.
		ns.Ask.nowUntil = nil
		Mock.inCombat = true
		local menu = openMenu()
		local item = entryOf(menu, NOW)
		if not item then
			fail(scenario, "the minimap menu has no entry in a fight")
		else
			if item.enabled ~= false then fail(scenario, "the entry is not greyed out in a fight") end
			if not tostring(item.text):find("after the fight", 1, true) then fail(scenario, "the entry does not say it waits for the fight: " .. tostring(item.text)) end
			if type(item.tooltip) ~= "function" then fail(scenario, "the entry has no tooltip in a fight") end
			if item.fn then item.fn() end
			if ns.Ask.NowOpen() then fail(scenario, "a click in a fight opened the window") end
		end
		-- The options button is greyed in a fight too.
		local button = findOption(ns.optionsTable, "askNow")
		if not button then
			fail(scenario, "Who to buff has no askNow button")
		elseif type(button.disabled) ~= "function" or button.disabled() ~= true then
			fail(scenario, "the button is not disabled in a fight")
		end
		Mock.inCombat = false
		if button and button.disabled and button.disabled() then fail(scenario, "the button is disabled out of a fight") end
		noErrors(scenario, ns2)
		restoreUnits()
	end)
end

-- ---------------------------------------------------------------------- 7
do
	local scenario = "ask-now: Never in cities and inns does not hold back an ask"
	with(scenario, { IsResting = function() return true end }, function()
		local ns, restoreUnits = ready(scenario)
		if not ns then return end
		local db = ns.db.profile
		db.filters.quietInTowns = true
		db.ask.inTowns = true
		if not asking(ns) then
			fail(scenario, "with Ask in cities and inns too ticked, Never in cities and inns holds the ask back")
		end
		noErrors(scenario, ns)
		restoreUnits()
	end)
end

-- ---------------------------------------------------------------------- 8
do
	local scenario = "ask-now: the button sits under Ask people for a buff I'm missing on Who to buff, and the minimap menu lists it"
	with(scenario, {}, function()
		local ns, restoreUnits = ready(scenario)
		if not ns then return end
		local button = findOption(ns.optionsTable, "askNow")
		if not button then
			fail(scenario, "Who to buff has no askNow button")
		else
			if button.type ~= "execute" then fail(scenario, "askNow is a " .. tostring(button.type)) end
			if button.name ~= ns.L["Ask for my missing buffs now"] then fail(scenario, "its name is " .. tostring(button.name)) end
			ns.db.profile.sources.ask = false
			if type(button.hidden) == "function" and button.hidden() then fail(scenario, "the button is hidden with asking off") end
			ns.db.profile.sources.ask = true
			local page, section = H.placedOn(ns, "who.askNow")
			if page ~= "click" or not (section and section.key == "click.asking") then
				fail(scenario, "who.askNow is not drawn on What I say, under Asking for a buff (" .. tostring(page) .. ")")
			end
			local ask = findOption(ns.optionsTable, "ask")
			if not ask or (button.order or 0) <= (ask.order or 0) then fail(scenario, "the button does not follow the switch") end
			-- Pressed from the options.
			button.func()
			if not ns.Ask.NowOpen() then fail(scenario, "the options button did not open the window") end
			ns.Ask.nowUntil = nil
		end
		local menu = openMenu()
		local item = entryOf(menu, NOW)
		if not item then
			fail(scenario, "the minimap menu does not list it")
		else
			if item.enabled == false then fail(scenario, "the menu entry is greyed out of a fight") end
			if tostring(item.text):find("after the fight", 1, true) then fail(scenario, "the entry is labelled for a fight out of one") end
			item.fn()
			if not ns.Ask.NowOpen() then fail(scenario, "the menu entry did not open the window") end
		end
		noErrors(scenario, ns)
		restoreUnits()
	end)
end

-- ---------------------------------------------------------------------- off
do
	local scenario = "ask-now: with Manners off, the button does not say a press will ask somebody"
	with(scenario, {}, function()
		local ns, restoreUnits = ready(scenario, function()
			Mock.groupSize = 2
			return { party1 = { "Anna", "Aim" } }
		end)
		if not ns then return end
		ns.db.profile.enabled = false
		Mock.printed = {}
		ns.Ask.Now()
		if said():find("Your next press", 1, true) then
			fail(scenario, "it promised a press with Manners off: |" .. said() .. "|")
		end
		noErrors(scenario, ns)
		restoreUnits()
	end)
end
