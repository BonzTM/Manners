-- The pace of asking (Ask.lua, db.ask.rest, db.ask.targetNow, db.ask.minLevel;
-- Options/Who.lua): the wait after any ask, whether somebody you target is
-- asked through it, and the lowest level asked. A player who touches nothing
-- gets what asking always did: two minutes, no bypass, anybody.
--
-- Every scenario name starts with "ask-pace:" so tests/mutations/ask-pace.py
-- can name the one that has to catch each rule.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, pressButton = H.strangers, H.freshPrompt, H.pressButton

local TOUCHED = { "IsResting", "UnitAffectingCombat", "IsInInstance", "UnitIsAFK", "UnitIsDND", "UnitLevel",
	"UnitExists", "UnitInRange", "UnitIsVisible", "issecretvalue" }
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
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local function noErrors(scenario, ns)
	for _, e in ipairs(ns.errors or {}) do
		fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
	end
end

local function asking(ns)
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.ask then return entry end
	end
	return nil
end

-- A warrior wearing nothing; `class` is everybody else's. Anna Aim stands on
-- a nameplate, asking is on. `done` is the undo for the units.
local function ready(scenario, class)
	Mock.reset()
	Mock.class = "WARRIOR"
	Mock.unitClass = class or "PRIEST"
	Mock.playerHeld = {}
	local restore = strangers({ nameplate1 = { "Anna", "Aim" } })
	local ns = load(scenario)
	if not ns then
		restore()
		return nil
	end
	freshPrompt(ns, scenario)
	ns.db.profile.sources.ask = true
	ns.Ask.ARRIVE_SECONDS = 0
	return ns, restore
end

-- Anna is asked (pressed), then Bram Bold is the one you target.
local function askedAnnaThenTargetBram(scenario, ns)
	ns.Prompt:Refresh()
	local first = asking(ns)
	if not (first and first.name == "Anna Aim") then
		fail(scenario, "SKIPPED -- Anna is not asked to begin with")
		return nil
	end
	ns.Prompt:Refresh()
	local ran = pressButton(ns)
	if type(ran) ~= "string" or not ran:find("^/w Anna Aim") then
		fail(scenario, "SKIPPED -- the press asked nobody: " .. tostring(ran))
		return nil
	end
	return strangers({ nameplate1 = { "Anna", "Aim" }, target = { "Bram", "Bold" } }), first
end

-- ------------------------------------------------------------- the defaults
do
	local scenario = "ask-pace: out of the box the rest is two minutes, a target waits it out, and anybody is asked"
	with(scenario, { UnitLevel = function() return 5 end }, function()
		local ns, restore = ready(scenario)
		if not ns then return end
		local d = ns.defaults.profile.ask
		if d.rest ~= 120 or d.targetNow ~= false or d.minLevel ~= 0 then
			fail(scenario, ("the defaults are rest %s, targetNow %s, minLevel %s"):format(tostring(d.rest),
				tostring(d.targetNow), tostring(d.minLevel)))
		end
		local undo = askedAnnaThenTargetBram(scenario, ns)
		if undo then
			Mock.advance(60)
			if asking(ns) then fail(scenario, "somebody you target is asked a minute after an ask with no switch on") end
			Mock.advance(61)
			local got = asking(ns)
			if not (got and got.name == "Bram Bold") then
				fail(scenario, "two minutes on, the person you target is not asked: " .. tostring(got and got.name))
			end
			undo()
		end
		noErrors(scenario, ns)
		restore()
	end)
end

-- ----------------------------------------------------------- the wait slider
do
	local scenario = "ask-pace: the wait between asks changes the rest, and 0 is none"
	with(scenario, {}, function()
		local ns, restore = ready(scenario)
		if not ns then return end
		ns.db.profile.ask.rest = 0
		local undo = askedAnnaThenTargetBram(scenario, ns)
		if undo then
			local got = asking(ns)
			if not (got and got.name == "Bram Bold") then
				fail(scenario, "with no wait, the next person is not asked at once: " .. tostring(got and got.name))
			end
			undo()
		end
		noErrors(scenario, ns)
		restore()

		ns, restore = ready(scenario)
		if not ns then return end
		ns.db.profile.ask.rest = 300
		undo = askedAnnaThenTargetBram(scenario, ns)
		if undo then
			Mock.advance(200)
			if asking(ns) then fail(scenario, "a five minute wait is over after 200 seconds") end
			Mock.advance(101)
			if not asking(ns) then fail(scenario, "a five minute wait is not over after 301 seconds") end
			undo()
		end
		noErrors(scenario, ns)
		restore()
	end)
end

-- ----------------------------------------------------------- target at once
do
	local scenario = "ask-pace: with the target switch on, the person you target is offered through the wait"
	with(scenario, {}, function()
		local ns, restore = ready(scenario)
		if not ns then return end
		ns.db.profile.ask.targetNow = true
		local undo = askedAnnaThenTargetBram(scenario, ns)
		if undo then
			local got = asking(ns)
			if not (got and got.name == "Bram Bold") then
				fail(scenario, "the priest you target is held back by the wait: " .. tostring(got and got.name))
			else
				-- Pressed, the same person is not asked again inside ten minutes.
				Mock.advance(1)
				ns.Prompt:Refresh()
								local ran = pressButton(ns)
				Mock.advance(300)
				if type(ran) ~= "string" then fail(scenario, "SKIPPED -- the press asked nobody") end
				if asking(ns) then fail(scenario, "the same person is asked again inside ten minutes") end
			end
			-- Still nobody who is only near you through the wait.
			undo()
		end
		noErrors(scenario, ns)
		restore()
	end)

	scenario = "ask-pace: with the target switch on, somebody only near you still waits the rest out"
	with(scenario, {}, function()
		Mock.reset()
		Mock.class = "WARRIOR"
		Mock.unitClass = "PRIEST"
		Mock.playerHeld = {}
		local restore = strangers({ nameplate1 = { "Anna", "Aim" }, nameplate2 = { "Carl", "Calm" } })
		local ns = load(scenario)
		if not ns then
			restore()
			return
		end
		freshPrompt(ns, scenario)
		ns.db.profile.sources.ask = true
		ns.Ask.ARRIVE_SECONDS = 0
		ns.db.profile.ask.targetNow = true
		ns.Prompt:Refresh()
		if not asking(ns) then
			fail(scenario, "SKIPPED -- nobody is asked to begin with")
		else
			ns.Prompt:Refresh()
			pressButton(ns)
			if asking(ns) then fail(scenario, "somebody you did not target is asked through the wait") end
			Mock.advance(121)
			if not asking(ns) then fail(scenario, "SKIPPED -- the other priest is not asked once the wait is over") end
		end
		noErrors(scenario, ns)
		restore()
	end)

	scenario = "ask-pace: with the target switch on, a not-now block on the person you target holds"
	with(scenario, {}, function()
		local ns, restore = ready(scenario)
		if not ns then return end
		ns.db.profile.ask.targetNow = true
		local undo = askedAnnaThenTargetBram(scenario, ns)
		if undo then
			ns.BlockPerson("Bram Bold", 300)
			if asking(ns) then fail(scenario, "somebody skipped with a right-click is asked through the wait") end
			undo()
		end
		noErrors(scenario, ns)
		restore()
	end)

	scenario = "ask-pace: with the target switch on, nobody is asked in a fight"
	with(scenario, {}, function()
		local ns, restore = ready(scenario)
		if not ns then return end
		ns.db.profile.ask.targetNow = true
		local undo = askedAnnaThenTargetBram(scenario, ns)
		if undo then
			rawset(_G, "UnitAffectingCombat", function(unit) return unit == "player" end)
			if asking(ns) then fail(scenario, "the person you target is asked in a fight") end
			rawset(_G, "UnitAffectingCombat", QUIET.UnitAffectingCombat)
			undo()
		end
		noErrors(scenario, ns)
		restore()
	end)

	-- A second paladin is offered what the first was asked for, only with the switch on.
	scenario = "ask-pace: with the target switch on, a second paladin is offered the blessing the first was asked for"
	with(scenario, {}, function()
		for _, now in ipairs({ true, false }) do
			local ns, restore = ready(scenario, "PALADIN")
			if not ns then return end
			ns.db.profile.ask.targetNow = now
			ns.db.profile.ask.rest = 0
			local undo, first = askedAnnaThenTargetBram(scenario, ns)
			if undo then
				local got = asking(ns)
				local same = got and first and got.buff and first.buff and got.buff.key == first.buff.key
				if now and not same then
					fail(scenario, "the paladin you target is not offered what the first was asked for")
				elseif not now and same then
					fail(scenario, "with the switch off the second paladin is asked for the same blessing")
				end
				undo()
			end
			noErrors(scenario, ns)
			restore()
		end
	end)
end

-- ------------------------------------------------------------------ the level
do
	local scenario = "ask-pace: the lowest level holds back a lower one, lets a higher one and an unknown one through"
	local function level(ns, minimum)
		ns.db.profile.ask.minLevel = minimum
		ns.Prompt:Refresh()
		return asking(ns)
	end
	with(scenario, { UnitLevel = function() return 10 end }, function()
		local ns, restore = ready(scenario)
		if not ns then return end
		if level(ns, 0) == nil then fail(scenario, "SKIPPED -- a level 10 is not asked with no lowest level") end
		if level(ns, 40) then fail(scenario, "a level 10 is asked with the lowest level at 40") end
		noErrors(scenario, ns)
		restore()
	end)
	with(scenario, { UnitLevel = function() return 45 end }, function()
		local ns, restore = ready(scenario)
		if not ns then return end
		if not level(ns, 40) then fail(scenario, "a level 45 is held back with the lowest level at 40") end
		noErrors(scenario, ns)
		restore()
	end)
	local secret = Mock.SECRET
	with(scenario, {
		UnitLevel = function(unit) if unit == "player" then return 60 end return secret end,
		issecretvalue = function(v) return v == secret end,
	}, function()
		local ns, restore = ready(scenario)
		if not ns then return end
		if not level(ns, 40) then fail(scenario, "somebody whose level is withheld is held back by the lowest level") end
		noErrors(scenario, ns)
		restore()
	end)
end

-- ---------------------------------------------------------------- the repair
do
	local scenario = "ask-pace: the three settings are put right when damaged"
	with(scenario, {}, function()
		local ns, restore = ready(scenario)
		if not ns then return end
		local a = ns.db.profile.ask
		a.rest, a.targetNow, a.minLevel = "soon", "yes", "high"
		ns.ClampSettings()
		if a.rest ~= 120 or a.targetNow ~= false or a.minLevel ~= 0 then
			fail(scenario, ("junk was left as %s / %s / %s"):format(tostring(a.rest), tostring(a.targetNow), tostring(a.minLevel)))
		end
		a.rest, a.minLevel = -5, 9999
		ns.ClampSettings()
		if a.rest ~= 0 then fail(scenario, "a negative wait was left as " .. tostring(a.rest)) end
		if a.minLevel ~= ns.MaxPlayerLevel() then fail(scenario, "a level over the cap was left as " .. tostring(a.minLevel)) end
		a.rest = 9999
		ns.ClampSettings()
		if a.rest ~= 600 then fail(scenario, "a wait of 9999 was left as " .. tostring(a.rest)) end
		noErrors(scenario, ns)
		restore()
	end)
end
