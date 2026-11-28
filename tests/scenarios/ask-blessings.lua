-- A chosen Paladin blessing, and a second reachable Paladin for another one.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, pressButton = H.strangers, H.freshPrompt, H.pressButton
local findOption = H.findOption

local TOUCHED = { "IsResting", "UnitAffectingCombat", "IsInInstance", "UnitIsAFK", "UnitIsDND",
	"UnitLevel", "UnitExists", "UnitInRange" }
local original = {}
for _, name in ipairs(TOUCHED) do original[name] = rawget(_G, name) end

local function restore()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, original[name]) end
end

local function ready(scenario)
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "WARRIOR"
	Mock.unitClass = "PALADIN"
	Mock.playerHeld = {}
	rawset(_G, "IsResting", function() return false end)
	rawset(_G, "UnitAffectingCombat", function() return false end)
	local restoreUnits = strangers({
		nameplate1 = { "Anna", "Aim" },
		nameplate2 = { "Bert", "Brave" },
	})
	local ns = load(scenario)
	if not ns then
		restoreUnits()
		restore()
		return nil
	end
	freshPrompt(ns, scenario)
	ns.db.profile.sources.ask = true
	ns.Ask.ARRIVE_SECONDS = 0
	return ns, function()
		restoreUnits()
		restore()
	end
end

local function asking(ns)
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.ask then return entry end
	end
end

do
	local scenario = "ask-blessings: a chosen Paladin blessing is the one Manners asks for"
	local ns, done = ready(scenario)
	if ns then
		local db = ns.db.profile
		local kings = ns.FindBuff("PALADIN", "kings")
		if not kings then
			fail(scenario, "SKIPPED -- this client has no Kings")
		else
			-- Kings first of an order of the player's own, as the one choice
			-- before it made it; Might worn, from another paladin. Kings is a
			-- talent on Classic Era, and the player's first is asked for even so.
			kings.talent = true
			db.ask.blessing = "kings"
			ns.ClampSettings()
			local might = ns.FindBuff("PALADIN", "might")
			Mock.playerHeld = { [might.ranks[1]] = true }
			ns.AskNoteGiver("Cora", might.ranks[1])
			ns.Ask.ForgetWorn()
			local entry = asking(ns)
			if not entry or entry.buff.wanted.key ~= "kings" then
				fail(scenario, "the explicit choice asked for "
					.. tostring(entry and entry.buff and entry.buff.wanted and entry.buff.wanted.key))
			end
			local values, sorting = ns.Ask.Blessings()
			local control = findOption(ns.optionsTable, "askOrderPick")
			if values.kings == nil or sorting[1] == nil or values.auto ~= nil
				or not control or control.name ~= ns.L["Blessing to ask a paladin for"] then
				fail(scenario, "the blessing control does not list this client's blessings")
			end
		end
		done()
	end
end

do
	local scenario = "ask-blessings: Automatic asks another reachable Paladin for a different blessing"
	local ns, done = ready(scenario)
	if ns then
		local first = asking(ns)
		if not first then
			fail(scenario, "no Paladin was asked for the first blessing")
		else
			local firstKey = first.buff.wanted.key
			ns.Prompt:Refresh()
			pressButton(ns)
			Mock.playerHeld = { [first.buff.wanted.ranks[1]] = true }
			ns.Ask.ForgetWorn()
			Mock.advance(121)
			local second = asking(ns)
			if not second then
				fail(scenario, "the other Paladin was not offered after the first request")
			elseif second.name == first.name then
				fail(scenario, "the same Paladin was asked for both blessings")
			elseif second.buff.wanted.key == firstKey then
				fail(scenario, "the other Paladin was asked for the same blessing")
			end
		end
		done()
	end
end

do
	local scenario = "ask-blessings: an invalid saved choice is repaired to Automatic"
	local ns, done = ready(scenario)
	if ns then
		ns.db.profile.ask.blessing = "missing"
		ns.AskClamp(ns.db.profile)
		if ns.db.profile.ask.blessingOrder ~= nil or ns.db.profile.ask.blessing ~= nil then
			fail(scenario, "the invalid Paladin choice was kept as " .. tostring(ns.db.profile.ask.blessing))
		end
		if ns.defaults.profile.ask.blessingOrder ~= nil or ns.defaults.profile.ask.blessing ~= nil then
			fail(scenario, "a new profile's Paladin choice is not Automatic")
		end
		done()
	end
end

-- Who gave a blessing, as the favour that named them filed it: read off the
-- combat log on Classic Era, where the log names the caster.
do
	local scenario = "ask-blessings: a blessing the combat log names from another paladin frees this one"
	Mock.reset()
	Mock.setFlavour("vanilla")
	Mock.class = "DRUID"
	Mock.unitClass = "PALADIN"
	Mock.playerHeld = {}
	-- Everybody else wears Mark of the Wild, so the queue holds only the ask.
	Mock.held = { [1126] = true, [5232] = true, [6756] = true, [5234] = true, [8907] = true, [9884] = true,
		[9885] = true, [21849] = true, [21850] = true }
	rawset(_G, "IsResting", function() return false end)
	rawset(_G, "UnitAffectingCombat", function() return false end)
	rawset(_G, "IsInInstance", function() return false, "none" end)
	local restoreUnits = strangers({ nameplate1 = { "Anna", "Aim" } })
	local ns = load(scenario)
	if ns then
		freshPrompt(ns, scenario)
		ns.db.profile.sources.ask = true
		ns.Ask.ARRIVE_SECONDS = 0
		local first = asking(ns)
		if not ns.combatLogArmed then
			fail(scenario, "SKIPPED -- the combat log was not armed")
		elseif not first then
			fail(scenario, "SKIPPED -- the paladin was not asked for the first blessing")
		else
			local id = first.buff.wanted.ranks[1]
			Mock.guids = { ["Player-1-CORA"] = { class = "PALADIN", name = "Cora", realm = "" } }
			Mock.cleu = { sourceGUID = "Player-1-CORA", sourceName = "Cora", spellId = id }
			ns.addon:COMBAT_LOG_EVENT_UNFILTERED()
			Mock.playerHeld = { [id] = true }
			ns.Ask.ForgetWorn()
			local second = asking(ns)
			if not second or second.buff.wanted.key == first.buff.wanted.key then
				fail(scenario, "wearing a blessing the log named Cora for, this paladin was asked for "
					.. tostring(second and second.buff.wanted.key))
			end
		end
	end
	restoreUnits()
	restore()
	Mock.reset()
end
