-- The prompt's own key casting the cure for a fight (Modules/Combat/CureFight.lua,
-- ArmPromptKey; prompt.cureFightPromptKey, off): at the pull, after the hide and
-- rota verdicts and before the lockdown, when the pull left the prompt holding
-- nothing, the keys bound to the prompt are pointed at the first cure button by
-- an override binding, lifted at the release. A prompt that holds a buff keeps
-- its key. Held to the mock's model of override bindings (tests/mockapi.lua:
-- refused under the lockdown, read first by GetBindingAction), not to the client.
--
-- Built on tests/scenarios/curefight-cover.lua: a druid in a party on Classic
-- Era, the mock's aura list replaced by a table of the session's own.
--
-- Every name starts with "curefight-promptkey:".

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, owe = H.strangers, H.freshPrompt, H.owe

local PROMPT = "CLICK MannersPrompt:LeftButton"
local CURE = "CLICK MannersCureFight:LeftButton"
local PARTY = { party1 = { "Gwen", "Hale" }, party2 = { "Hugo", "Holt" } }
local MOTW, CURE_POISON, REMOVE_CURSE = 1126, 8946, 2782
local NAMES = { [1126] = "Mark of the Wild", [8946] = "Cure Poison", [2782] = "Remove Curse" }
local TOUCHED = { "IsSpellKnown", "IsPlayerSpell", "UnitInParty", "C_UnitAuras", "C_Spell", "UnitIsUnit",
	"UnitGUID", "UnitCanAssist" }

-- env.on: the switch (default true); env.key: the prompt's key (default "E",
-- false for none); env.owe: somebody owed a buff; env.hide: Hide the prompt in a
-- fight, with the bar macro on slot 2; env.flavour.
local function with(scenario, env, body)
	Mock.reset()
	Mock.setFlavour(env.flavour or "vanilla")
	Mock.class = "DRUID"
	Mock.groupSize = 3
	Mock.held = { [MOTW] = true }
	local restore = strangers(PARTY)
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local world = { debuffs = {}, known = {} }
	for _, id in ipairs({ MOTW, CURE_POISON, REMOVE_CURSE }) do world.known[id] = true end
	local ok, err = pcall(function()
		rawset(_G, "IsSpellKnown", function(id) return world.known[id] == true end)
		rawset(_G, "IsPlayerSpell", function(id) return world.known[id] == true end)
		rawset(_G, "UnitInParty", function(unit) return type(unit) == "string" and unit:find("^party%d+$") ~= nil end)
		local baseAuras, baseSpell = C_UnitAuras, C_Spell
		rawset(_G, "C_UnitAuras", setmetatable({
			GetAuraDataByIndex = function(unit, index, filter)
				if filter ~= "HARMFUL" then return baseAuras.GetAuraDataByIndex(unit, index, filter) end
				local d = world.debuffs[unit] and world.debuffs[unit][index]
				if not d then return nil end
				return { name = "Poison thing", spellId = 90000, dispelName = d.kind, expirationTime = Mock.now + d.left,
					duration = 60, canActivePlayerDispel = true, isHarmful = true, auraInstanceID = 9000 + index }
			end,
		}, { __index = baseAuras }))
		rawset(_G, "C_Spell", setmetatable({
			GetSpellName = function(id) return NAMES[id] or baseSpell.GetSpellName(id) end,
			IsSpellUsable = function() return true, false end,
		}, { __index = baseSpell }))
		local realIsUnit, realCanAssist = saved.UnitIsUnit or UnitIsUnit, saved.UnitCanAssist or UnitCanAssist
		rawset(_G, "UnitIsUnit", function(a, b) return realIsUnit(a, b) end)
		rawset(_G, "UnitGUID", function(unit) return "G-" .. tostring(unit) end)
		rawset(_G, "UnitCanAssist", function(a, b) return realCanAssist(a, b) end)
		local ns = load(scenario)
		if not ns then return end
		freshPrompt(ns, scenario)
		Mock.timers = {}
		Mock.secureActions = true
		Mock.eventSink = ns.addon
		ns.KeyNudge = nil
		local p = ns.db.profile.prompt
		ns.db.profile.verbose = true
		p.cureFight = true
		p.cureFightEach = false
		p.cureFightPromptKey = env.on ~= false
		p.hideInFight = env.hide == true
		ns.Guard("probe", ns.ProbeCapabilities)
		Mock.bindings = Mock.bindings or {}
		local key = env.key
		if key == nil then key = "E" end
		if key then Mock.bindings[key] = PROMPT end
		if env.owe then owe(ns, "Gwen Hale") end
		ns.addon:Tick()
		if env.hide then
			ns.CreateClickMacro()
			Mock.dropOnBar(2)
			ns.addon:Tick()
		end
		Mock.runTimers(0)
		body(ns, world)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	Mock.inCombat = false
	Mock.modifiers = {}
	restore()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local function pull(ns)
	Mock.inCombat = false
	ns.addon:PLAYER_REGEN_DISABLED()
	Mock.inCombat = true
	Mock.frameEvent("PLAYER_REGEN_DISABLED")
	Mock.runTimers(0)
end

local function release(ns)
	Mock.inCombat = false
	ns.addon:PLAYER_REGEN_ENABLED()
	Mock.frameEvent("PLAYER_REGEN_ENABLED")
	Mock.runTimers(0)
end

local function settle(seconds) Mock.runTimers(seconds or 0.11) end
local function drain() for _ = 1, 6 do settle() end end

local function landed(unit)
	Mock.frameEvent("UNIT_AURA", unit, { addedAuras = { { isHarmful = true, dispelName = "Poison" } } })
	settle()
	drain()
end

local function castNames()
	local out = {}
	for _, e in ipairs(Mock.castLog or {}) do
		if e.spell and not e.refused then out[#out + 1] = tostring(e.spell) end
	end
	return out
end

local function lineHas(ns, text)
	for _, line in ipairs(ns.CureFightLines()) do
		if line:find(text, 1, true) then return true end
	end
	return false
end

local function overrideOf(key) return GetBindingAction(key, true) end

do
	local s = "curefight-promptkey: off by default, the prompt's key keeps to buffs in a fight"
	with(s, { on = false }, function(ns)
		if ns.CureFight == nil then fail(s, "no CureFight") return end
		pull(ns)
		drain()
		if overrideOf("E") ~= PROMPT then fail(s, "the key moved with the switch off: " .. tostring(overrideOf("E"))) end
		if next(Mock.overrides or {}) then fail(s, "an override was set with the switch off") end
	end)
end

do
	local s = "curefight-promptkey: on with nobody to buff, the pull points the prompt's key at the cure"
	with(s, {}, function(ns, world)
		pull(ns)
		drain()
		if overrideOf("E") ~= CURE then fail(s, "the key is " .. tostring(overrideOf("E"))) end
		world.debuffs.party1 = { { kind = "Poison", left = 30 } }
		landed("party1")
		local before = #castNames()
		Mock.pressKey("E")
		local after = castNames()
		if #after ~= before + 1 then fail(s, "the key cast " .. (#after - before) .. " spells") return end
		local spell = after[#after]
		if not (spell:find("Cure Poison", 1, true) or spell:find("Remove Curse", 1, true)) then
			fail(s, "the key cast " .. spell)
		end
		if not lineHas(ns, "casts the cure this fight (E)") then
			fail(s, "the debug line: " .. table.concat(ns.CureFightLines(), " / "))
		end
	end)
end

do
	local s = "curefight-promptkey: on with a buff on the prompt at the pull, its key keeps to buffs"
	with(s, { owe = true }, function(ns)
		local armed = ns.Prompt.regions.button:GetAttribute("macrotext1")
		if type(armed) ~= "string" or armed == "" then fail(s, "nobody was on the prompt to begin with") return end
		pull(ns)
		drain()
		if overrideOf("E") ~= PROMPT then fail(s, "the key moved off a prompt that holds a buff: " .. tostring(overrideOf("E"))) end
		if not lineHas(ns, "the prompt's key: keeps to buffs") then
			fail(s, "the debug line: " .. table.concat(ns.CureFightLines(), " / "))
		end
	end)
end

do
	local s = "curefight-promptkey: hidden for the fight (Hide the prompt in a fight), the key casts the cure"
	with(s, { owe = true, hide = true }, function(ns)
		pull(ns)
		drain()
		local fh = ns.Prompt:FightHeader()
		if not (fh and fh:GetAttribute("manners-hide") == true) then fail(s, "the pull did not hide the prompt") return end
		if overrideOf("E") ~= CURE then fail(s, "the key is " .. tostring(overrideOf("E"))) end
	end)
end

do
	local s = "curefight-promptkey: the override is gone after the fight and never set or cleared under the lockdown"
	with(s, {}, function(ns, world)
		pull(ns)
		drain()
		world.debuffs.party1 = { { kind = "Poison", left = 30 } }
		landed("party1")
		world.debuffs.party1 = nil
		Mock.frameEvent("UNIT_AURA", "party1", {})
		drain()
		release(ns)
		if overrideOf("E") ~= PROMPT then fail(s, "the key stayed on the cure after the fight: " .. tostring(overrideOf("E"))) end
		if next(Mock.overrides or {}) then fail(s, "an override outlived the fight") end
		for _, line in ipairs(Mock.printed or {}) do
			if tostring(line):find("ADDON_ACTION_BLOCKED", 1, true) then fail(s, "blocked: " .. tostring(line)) end
		end
		-- (The welcome preview may have come up on the clock; a pull ends none.)
		if ns.Prompt:InTest() then ns.Prompt:ExitTest() end
		ns.addon:Tick()
		-- And once more: a second fight sets and lifts it again.
		pull(ns)
		drain()
		if overrideOf("E") ~= CURE then fail(s, "the second fight did not route the key: " .. tostring(ns.Prompt.regions.button:GetAttribute("macrotext1")) .. " / " .. table.concat(ns.CureFightLines(), " / ")) end
		release(ns)
		if next(Mock.overrides or {}) then fail(s, "the second fight's override outlived it") end
	end)
end

do
	local s = "curefight-promptkey: a press by the prompt's key is no cover leak"
	with(s, {}, function(ns)
		pull(ns)
		drain()
		Mock.pressKey("E")
		if (ns.db.global.cureCoverLeaks or 0) ~= 0 then fail(s, "counted as a leak: " .. tostring(ns.db.global.cureCoverLeaks)) end
		if not lineHas(ns, "let 0 through") then fail(s, "the debug line: " .. table.concat(ns.CureFightLines(), " / ")) end
	end)
end

do
	local s = "curefight-promptkey: the button says press E when only the prompt's key casts it"
	with(s, {}, function(ns, world)
		pull(ns)
		drain()
		world.debuffs.party1 = { { kind = "Curse", left = 30 } }
		landed("party1")
		local look = ns.CureFight:Look()
		local text = look and look.key and look.key:GetText()
		if not (type(text) == "string" and text:find("press E", 1, true)) then
			fail(s, "the key line is " .. tostring(text))
		end
	end)
end

do
	local s = "curefight-promptkey: a prompt key with Shift drops the Shift clause from the cure's macro"
	with(s, { key = false }, function(ns)
		local macro = ns.CureFight:Button():GetAttribute("macrotext1")
		if type(macro) ~= "string" or not macro:find("mod:shift", 1, true) then
			fail(s, "the plain macro holds no Shift clause to begin with: " .. tostring(macro))
			return
		end
		Mock.bindings["SHIFT-E"] = PROMPT
		Mock.frameEvent("UPDATE_BINDINGS")
		ns.addon:Tick()
		Mock.runTimers(0)
		macro = ns.CureFight:Button():GetAttribute("macrotext1")
		if type(macro) ~= "string" or macro:find("mod:shift", 1, true) then
			fail(s, "the Shift clause stayed under a Shift prompt key: " .. tostring(macro))
		end
	end)
end

do
	local s = "curefight-promptkey: nothing is shown in a fight with nobody needing a cure"
	with(s, {}, function(ns)
		pull(ns)
		drain()
		if overrideOf("E") ~= CURE then fail(s, "the key was not routed") return end
		local look = ns.CureFight:Look()
		if not look or (look.alpha or 0) ~= 0 then fail(s, "the cure button is shown: " .. tostring(look and look.alpha)) end
		if not ns.CureFight:Cover():IsShown() then fail(s, "the cover is down with nobody in need") end
	end)
end

do
	local s = "curefight-promptkey: forever: the routed key casts the bare /cast"
	with(s, { flavour = "camelot" }, function(ns)
		pull(ns)
		drain()
		if overrideOf("E") ~= CURE then fail(s, "the key is " .. tostring(overrideOf("E"))) return end
		local macro = ns.CureFight:Button():GetAttribute("macrotext1")
		if type(macro) ~= "string" or macro:find("@", 1, true) then fail(s, "the macro is " .. tostring(macro)) end
		local before = #castNames()
		Mock.pressKey("E")
		if #castNames() ~= before + 1 then fail(s, "the key cast nothing on Forever") end
	end)
end

-- The macro named Manners on an action bar button: its key is the prompt's
-- key for a player who never bound the prompt (ns.PromptKeys, Clicks.lua).
local function onSlot(ns, s, slot)
	ns.CreateClickMacro()
	if not Mock.dropOnBar(slot) then
		fail(s, "SKIPPED -- the macro could not be put on slot " .. slot)
		return false
	end
	return true
end

do
	local s = "curefight-promptkey: bar key: the macro on slot 3 gives its key to the cure, given back at the release"
	with(s, { key = false }, function(ns)
		Mock.bindings["3"] = "ACTIONBUTTON3"
		Mock.bindings["G"] = "MULTIACTIONBAR3BUTTON6"
		if not onSlot(ns, s, 3) then return end
		pull(ns)
		drain()
		if overrideOf("3") ~= CURE then fail(s, "key 3 is " .. tostring(overrideOf("3"))) end
		if overrideOf("G") ~= "MULTIACTIONBAR3BUTTON6" then fail(s, "a bar key the macro is not on moved: " .. tostring(overrideOf("G"))) end
		if not lineHas(ns, "casts the cure this fight (3)") then
			fail(s, "the debug line: " .. table.concat(ns.CureFightLines(), " / "))
		end
		local before = #castNames()
		Mock.pressKey("3")
		release(ns)
		if next(Mock.overrides or {}) then fail(s, "an override outlived the fight") end
		if overrideOf("3") ~= "ACTIONBUTTON3" then fail(s, "key 3 is " .. tostring(overrideOf("3")) .. " after the fight") end
	end)
end

do
	local s = "curefight-promptkey: bar key: the macro on a MULTIACTIONBAR slot gives its key to the cure"
	with(s, { key = false }, function(ns)
		Mock.bindings["N"] = "MULTIACTIONBAR3BUTTON6"
		if not onSlot(ns, s, 30) then return end
		pull(ns)
		drain()
		if overrideOf("N") ~= CURE then fail(s, "key N is " .. tostring(overrideOf("N"))) end
		release(ns)
		if next(Mock.overrides or {}) then fail(s, "an override outlived the fight") end
	end)
end

do
	local s = "curefight-promptkey: bar key: the macro on no slot leaves every key alone"
	with(s, { key = false }, function(ns)
		Mock.bindings["3"] = "ACTIONBUTTON3"
		ns.CreateClickMacro()
		Mock.cursor = nil
		pull(ns)
		drain()
		if next(Mock.overrides or {}) then fail(s, "a key was routed with the macro on no slot") end
	end)
end

do
	local s = "curefight-promptkey: bar key: a key bound both ways is routed once"
	with(s, {}, function(ns)
		if not onSlot(ns, s, 25) then return end
		Mock.actionPage = 3
		local real = rawget(_G, "GetBindingKey")
		rawset(_G, "GetBindingKey", function(command)
			if command == "ACTIONBUTTON1" or command == "MULTIACTIONBAR3BUTTON1" then return "E" end
			return real(command)
		end)
		local ok, err = pcall(function()
			local keys = ns.PromptKeys()
			if #keys ~= 1 or keys[1] ~= "E" then fail(s, "the keys are " .. table.concat(keys, ",") .. ", wanted E once") end
			pull(ns)
			drain()
			local n = 0
			for _ in pairs(Mock.overrides or {}) do n = n + 1 end
			if n ~= 1 then fail(s, n .. " keys were routed") end
			release(ns)
		end)
		rawset(_G, "GetBindingKey", real)
		if not ok then error(err, 0) end
	end)
end

do
	local s = "curefight-promptkey: bar key: nothing is set under the lockdown"
	with(s, { key = false }, function(ns)
		Mock.bindings["3"] = "ACTIONBUTTON3"
		if not onSlot(ns, s, 3) then return end
		Mock.inCombat = true
		if #ns.PromptKeys() ~= 0 then fail(s, "the bar's keys were read under the lockdown") end
		ns.CureFight:ArmPromptKey()
		if next(Mock.overrides or {}) then fail(s, "a key was routed under the lockdown") end
		Mock.inCombat = false
	end)
end

do
	local s = "curefight-promptkey: bar key: a bar key with Shift drops the Shift clause from the cure's macro"
	with(s, { key = false }, function(ns)
		Mock.bindings["3"] = "ACTIONBUTTON3"
		if not onSlot(ns, s, 3) then return end
		local macro = ns.CureFight:Button():GetAttribute("macrotext1")
		if type(macro) ~= "string" or not macro:find("mod:shift", 1, true) then
			fail(s, "the plain macro holds no Shift clause to begin with: " .. tostring(macro))
			return
		end
		Mock.bindings["3"] = nil
		Mock.bindings["SHIFT-3"] = "ACTIONBUTTON3"
		Mock.frameEvent("UPDATE_BINDINGS")
		ns.addon:Tick()
		Mock.runTimers(0)
		macro = ns.CureFight:Button():GetAttribute("macrotext1")
		if type(macro) ~= "string" or macro:find("mod:shift", 1, true) then
			fail(s, "the Shift clause stayed under a Shift bar key: " .. tostring(macro))
		end
	end)
end
