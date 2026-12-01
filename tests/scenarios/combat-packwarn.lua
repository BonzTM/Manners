-- The Pack warning, a combat card for a hunter (off): lit in a fight only while
-- the player's OWN Aspect of the Pack is on, pulsing strong with a sound once,
-- and one click casts a fighting aspect, which replaces the Pack. Built on
-- combat-ownbuff.lua's run/pull/release harness. Routes (Sense.packup): a plain
-- read on a client that shows auras (Classic Era), and on Forever the read made
-- at the pull and kept (the aspect casts of the fight, a card press and the
-- removed list move it).
--
-- Every scenario name starts with "combat-packwarn:" so the mutations in
-- tests/mutations/combat-packwarn.py can name the one that has to catch them.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive

local PACK, HAWK, MONKEY, CHEETAH = 13159, 13165, 13163, 5118
local KEY = "packwarn"

local function settle()
	Mock.advance(0.2)
	Mock.runTimers(0)
end

local function pull(ns)
	Mock.inCombat = false
	ns.addon:PLAYER_REGEN_DISABLED()
	Mock.inCombat = true
	Mock.frameEvent("PLAYER_REGEN_DISABLED")
	settle()
end

local function release(ns)
	Mock.inCombat = false
	ns.addon:PLAYER_REGEN_ENABLED()
end

-- One hunter knowing the Pack and the Hawk, the card switched on, the player's
-- auras and the game's word on secrecy under the scenario's control. `secrecy`
-- is nil (every rank NeverSecret), "withheld" or "hidden" as in combat-ownbuff.
-- `known` adds spells, `prep(ns)` runs before the card is learned.
local function run(scenario, flavour, secrecy, body, known, prep)
	Mock.reset()
	Mock.setFlavour(flavour)
	Mock.class = "HUNTER"
	Mock.knownSpells = { [PACK] = true, [HAWK] = true }
	for id in pairs(known or {}) do Mock.knownSpells[id] = true end
	Mock.secureActions = true
	local ns = load(scenario)
	if not ns then return end
	drive(scenario, ns)
	if prep then prep(ns) end
	local ctx = { worn = {}, hidden = secrecy == "hidden" }
	local savedAuras, savedSecrets = rawget(_G, "C_UnitAuras"), rawget(_G, "C_Secrets")
	local savedSound = rawget(_G, "PlaySound")
	ctx.sounds = 0
	local ok, err = pcall(function()
		rawset(_G, "C_UnitAuras", setmetatable({
			GetUnitAuraBySpellID = function(unit, id)
				if unit ~= "player" then return nil end
				return ctx.worn[id]
			end,
		}, { __index = savedAuras }))
		rawset(_G, "C_Secrets", {
			ShouldAurasBeSecret = function() return false end,
			ShouldSpellAuraBeSecret = function() return ctx.hidden end,
			GetSpellAuraSecrecy = function() return secrecy and 1 or 0 end,
			HasSecretRestrictions = function() return false end,
		})
		rawset(_G, "PlaySound", function() ctx.sounds = ctx.sounds + 1 end)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		local entry = ns.caps.moments and ns.caps.moments.byKey[KEY]
		if not entry then fail(scenario, "a hunter who knows the Pack is not offered its warning") return end
		ns.db.profile.moments[KEY] = true
		ns.Moments:Refresh()
		ctx.entry = entry
		ctx.slot = ns.Moments:Slot(entry.row.slot)
		ctx.state = function() return ctx.slot.state end
		ctx.unit = function(info) return Mock.deliver(ns.Moments:Frame(), "UNIT_AURA", "player", info) end
		ctx.cast = function(id)
			return Mock.deliver(ns.Moments:Frame(), "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", id)
		end
		body(ns, ctx)
	end)
	Mock.inCombat = false
	rawset(_G, "C_UnitAuras", savedAuras)
	rawset(_G, "C_Secrets", savedSecrets)
	rawset(_G, "PlaySound", savedSound)
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local function pack(instance, ends, source)
	return { spellId = PACK, auraInstanceID = instance, expirationTime = ends, duration = 600,
		sourceUnit = source }
end

do
	local scenario = "combat-packwarn: off by default, and only for a hunter who knows Aspect of the Pack"
	Mock.reset()
	Mock.class = "HUNTER"
	Mock.knownSpells = { [PACK] = true, [HAWK] = true }
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		if ns.db.profile.moments[KEY] == true or ns.MOMENT_DEFAULTS[KEY] ~= false then
			fail(scenario, "the Pack warning is on by default")
		end
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		if not ns.Moments.Has(KEY) then fail(scenario, "the card is not learned") end
		if ns.Moments:Button(ns.caps.moments.byKey[KEY].row.slot) then fail(scenario, "a button was made while it is off") end
		for _, row in ipairs(ns.MOMENTS.WARRIOR or {}) do
			if row.category == "self_warning" then fail(scenario, "a warrior has the Pack warning") end
		end
	end
	Mock.reset()
	-- A hunter who has not learned the Pack is not offered it.
	Mock.class = "HUNTER"
	Mock.knownSpells = { [HAWK] = true }
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		if ns.Moments.Has(KEY) then fail(scenario, "a hunter without Aspect of the Pack is offered its warning") end
	end
	Mock.reset()
end

do
	local scenario = "combat-packwarn: Classic Era reads your own Pack plainly, lit in a fight while it is on"
	run(scenario, "vanilla", nil, function(ns, ctx)
		ctx.worn[PACK] = pack(7, Mock.now + 600, "player")
		pull(ns)
		if ctx.state() ~= "lit" then fail(scenario, "dark with the Pack up: " .. tostring(ctx.slot.why)) end
		ctx.worn[PACK] = nil
		ctx.unit({})
		settle()
		if ctx.state() ~= "dark" then fail(scenario, "still lit with the Pack gone") end
		ctx.worn[PACK] = pack(8, Mock.now + 600, "player")
		ctx.unit({})
		settle()
		if ctx.state() ~= "lit" then fail(scenario, "dark after the Pack was put back") end
		release(ns)
	end)
end

do
	local scenario = "combat-packwarn: dark out of a fight"
	run(scenario, "vanilla", nil, function(ns, ctx)
		ctx.worn[PACK] = pack(7, Mock.now + 600, "player")
		ctx.unit({})
		settle()
		if ctx.state() ~= "dark" then fail(scenario, "lit out of a fight") end
		pull(ns)
		release(ns)
		settle()
		if ctx.state() ~= "dark" then fail(scenario, "still lit after the fight") end
	end)
end

do
	local scenario = "combat-packwarn: another hunter's Pack on you leaves the card dark"
	run(scenario, "vanilla", nil, function(ns, ctx)
		ctx.worn[PACK] = pack(7, Mock.now + 600, "party1")
		pull(ns)
		if ctx.state() ~= "dark" then fail(scenario, "another hunter's Pack lit the card") end
		ctx.worn[PACK] = pack(8, Mock.now + 600, nil)
		ctx.unit({})
		settle()
		if ctx.state() ~= "dark" then fail(scenario, "a Pack from no named source lit the card") end
		release(ns)
	end)
end

do
	local scenario = "combat-packwarn: on Forever your Pack read at the pull lights the card in the fight"
	run(scenario, "camelot", "withheld", function(ns, ctx)
		-- Put on after the card was armed: only the read at the pull can know.
		ctx.worn[PACK] = pack(7, Mock.now + 600, "player")
		pull(ns)
		ctx.hidden = true
		if ctx.state() ~= "lit" then fail(scenario, "dark with the Pack read up at the pull: " .. tostring(ctx.slot.why)) end
		release(ns)
	end)
end

do
	local scenario = "combat-packwarn: on Forever with no record the card stays dark"
	run(scenario, "camelot", "hidden", function(ns, ctx)
		pull(ns)
		if ctx.state() ~= "dark" then fail(scenario, "lit on a read nobody could make") end
		release(ns)
	end)
end

do
	local scenario = "combat-packwarn: a cast of Aspect of the Pack in the fight lights the card"
	run(scenario, "camelot", "withheld", function(ns, ctx)
		pull(ns)
		if ctx.state() ~= "dark" then fail(scenario, "lit with the Pack plainly off at the pull") end
		ctx.hidden = true
		ctx.cast(PACK)
		settle()
		if ctx.state() ~= "lit" then fail(scenario, "dark after the Pack was cast: " .. tostring(ctx.slot.why)) end
		release(ns)
	end)
end

do
	local scenario = "combat-packwarn: a cast of another aspect in the fight takes the card down"
	run(scenario, "camelot", "withheld", function(ns, ctx)
		ctx.worn[PACK] = pack(7, Mock.now + 600, "player")
		ns.Moments:Refresh()
		pull(ns)
		ctx.hidden = true
		if ctx.state() ~= "lit" then fail(scenario, "not lit with the Pack up") return end
		ctx.cast(HAWK)
		settle()
		if ctx.state() ~= "dark" then fail(scenario, "still lit after another aspect was cast") end
		release(ns)
	end)
end

do
	local scenario = "combat-packwarn: a press of the card takes it down"
	run(scenario, "camelot", "withheld", function(ns, ctx)
		ctx.worn[PACK] = pack(7, Mock.now + 600, "player")
		ns.Moments:Refresh()
		pull(ns)
		ctx.hidden = true
		if ctx.state() ~= "lit" then fail(scenario, "not lit with the Pack up") return end
		local button = ctx.slot.button
		button:GetScript("PreClick")(button, "LeftButton")
		-- Whatever the game reports, a press the game saw go out is the click's cast.
		ctx.cast(12345)
		settle()
		if ctx.state() ~= "dark" then fail(scenario, "still lit after the card was pressed") end
		release(ns)
	end)
end

do
	local scenario = "combat-packwarn: a removed list holding the kept instance takes the card down"
	run(scenario, "camelot", "withheld", function(ns, ctx)
		ctx.worn[PACK] = pack(7, Mock.now + 600, "player")
		ns.Moments:Refresh()
		pull(ns)
		ctx.hidden = true
		if ctx.state() ~= "lit" then fail(scenario, "not lit with the Pack up") return end
		ctx.unit({ removedAuraInstanceIDs = { 99 } })
		settle()
		if ctx.state() ~= "lit" then fail(scenario, "another aura's removal took the card down") end
		ctx.unit({ removedAuraInstanceIDs = { 7 } })
		settle()
		if ctx.state() ~= "dark" then fail(scenario, "still lit after the removed list named the Pack") end
		release(ns)
	end)
end

do
	local scenario = "combat-packwarn: the card casts Aspect of the Hawk, never the Pack"
	local function macroOf(ns, ctx)
		ctx.worn[PACK] = pack(7, Mock.now + 600, "player")
		ns.Moments:Refresh()
		pull(ns)
		if ctx.state() ~= "lit" then fail(scenario, "not lit with the Pack up") return "" end
		return ns.Moments:Button(ctx.entry.row.slot):GetAttribute("macrotext1") or ""
	end
	run(scenario, "vanilla", nil, function(ns, ctx)
		local macro = macroOf(ns, ctx)
		if not macro:find("/cast Aspect of the Hawk", 1, true) then fail(scenario, "the card does not cast the Hawk: " .. macro) end
		if macro:find("Pack", 1, true) then fail(scenario, "the card casts the Pack: " .. macro) end
		release(ns)
	end)
	run(scenario, "vanilla", nil, function(ns, ctx)
		local macro = macroOf(ns, ctx)
		if not macro:find("/cast Aspect of the Monkey", 1, true) then fail(scenario, "a Monkey pick does not cast the Monkey: " .. macro) end
		release(ns)
	end, { [MONKEY] = true }, function(ns)
		ns.db.profile.ownBuffs = ns.db.profile.ownBuffs or {}
		ns.db.profile.ownBuffs.pick = { aspect = "aspectmonkey" }
	end)
	run(scenario, "vanilla", nil, function(ns, ctx)
		local macro = macroOf(ns, ctx)
		if not macro:find("/cast Aspect of the Hawk", 1, true) then fail(scenario, "a Cheetah pick does not fall back to the Hawk: " .. macro) end
		if macro:find("Cheetah", 1, true) or macro:find("Pack", 1, true) then fail(scenario, "a Cheetah pick was cast: " .. macro) end
		release(ns)
	end, { [CHEETAH] = true }, function(ns)
		ns.db.profile.ownBuffs = ns.db.profile.ownBuffs or {}
		ns.db.profile.ownBuffs.pick = { aspect = "aspectcheetah" }
	end)
end

do
	local scenario = "combat-packwarn: the card pulses strong and sounds once whatever the alert setting"
	run(scenario, "vanilla", nil, function(ns, ctx)
		ns.db.profile.moments.alert, ns.db.profile.moments.alertSound = "none", false
		ctx.worn[PACK] = pack(7, Mock.now + 600, "player")
		pull(ns)
		if ctx.state() ~= "lit" then fail(scenario, "not lit with the Pack up") return end
		if ctx.slot.pulseLevel ~= "strong" then fail(scenario, "the card pulses " .. tostring(ctx.slot.pulseLevel)) end
		if ctx.sounds ~= 1 then fail(scenario, "the alert sounded " .. ctx.sounds .. " times, not once") end
		ctx.unit({})
		settle()
		if ctx.sounds ~= 1 then fail(scenario, "the alert sounded again on the next read") end
		release(ns)
	end)
end

do
	local scenario = "combat-packwarn: the switch is placed under Warnings on the Combat page"
	Mock.reset()
	Mock.class = "HUNTER"
	Mock.knownSpells = { [PACK] = true, [HAWK] = true }
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		local option = H.findOption(ns.optionsTable, "momentPackwarn")
		if not option then
			fail(scenario, "no switch for the Pack warning")
		elseif ns.WindowUI.PageOf("appearance.momentPackwarn") ~= "combat" then
			fail(scenario, "the switch is not on the Combat page")
		else
			local name = type(option.name) == "function" and option.name() or option.name
			if type(name) ~= "string" or not name:find("Aspect of the Pack", 1, true) then
				fail(scenario, "the switch is named " .. tostring(name))
			end
		end
		local count = 0
		for _, section in ipairs(ns.WindowLayout.pages.combat.sections) do
			for _, item in ipairs(section.items or {}) do
				local path = type(item) == "table" and item[1] or item
				if path == "appearance.momentPackwarn" then
					count = count + 1
					if section.key ~= "combat.warn" then fail(scenario, "placed in " .. tostring(section.key)) end
				end
			end
		end
		if count ~= 1 then fail(scenario, "the switch is placed " .. count .. " times") end
	end
	Mock.reset()
end
