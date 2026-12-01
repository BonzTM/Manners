-- Detected combat actions: every class gets a learned, opt-in action on each
-- client, and none is active before the player enables it.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive

-- A learned action that is not the interrupt, whatever this client calls it.
local function otherThanPummel(ns)
	-- Every rank this client's warrior rows name, known: the ids differ by client.
	for _, row in ipairs(ns.MOMENTS and ns.MOMENTS.WARRIOR or {}) do
		for _, id in ipairs(row.ranks or {}) do Mock.knownSpells[id] = true end
	end
	ns.Guard("probe combat actions", ns.ProbeCapabilities)
	for _, entry in ipairs(ns.caps.moments and ns.caps.moments.list or {}) do
		if entry.row and entry.row.key ~= "combat-interrupt-pummel" and not entry.row.calm then return entry end
	end
	return nil
end

local ALL = {
	[ "camelot" ] = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" },
	vanilla = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" },
	tbc = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" },
	mists = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK",
		"DRUID", "MONK" },
	mainline = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK",
		"DRUID", "MONK", "DEMONHUNTER", "EVOKER" },
}

do
	-- The defensives a class reaches for when low: each on the list once, as
	-- Forever's spell book names it.
	local scenario = "combat-actions: Forever lists every class's emergency defensives once"
	Mock.reset()
	local ns = load(scenario)
	if ns then
		local want = {
			WARRIOR = "combat-self_defense-shield-wall", MAGE = "combat-self_defense-mana-shield",
			HUNTER = "combat-self_defense-feign-death", ROGUE = "combat-self_defense-vanish",
			PRIEST = "combat-target_heal-power-word-shield", PALADIN = "combat-target_heal-blessing-of-protection",
			DRUID = "combat-self_defense-barkskin",
		}
		for class, rows in pairs(ns.MOMENT_SETS and ns.MOMENT_SETS.camelot or {}) do
			local keys, names = {}, {}
			for _, row in ipairs(rows) do
				keys[row.key] = true
				local name = row.key:gsub("^combat%-[%w_]+%-", "")
				if row.key:find("^combat%-") then
					if names[name] then fail(scenario, class .. " lists " .. name .. " twice") end
					names[name] = true
				end
			end
			if want[class] and not keys[want[class]] then fail(scenario, class .. " has no " .. want[class]) end
		end
	end
end

local scenario = "combat-actions: every client and class has an off-by-default detected action"
Mock.reset()
local ns = load(scenario)
if ns then
	drive(scenario, ns)
	if not (ns.MOMENTS and ns.MOMENT_SETS and ns.MOMENT_DEFAULTS) then
		fail(scenario, "Manners: Combat did not expose its action catalog")
	else
		for flavour, classes in pairs(ALL) do
			local set = ns.MOMENT_SETS[flavour]
			if not set then
				fail(scenario, flavour .. " has no combat-action set")
			else
				for _, class in ipairs(classes) do
					local rows = set[class]
					if not (rows and #rows > 0) then
						fail(scenario, flavour .. " " .. class .. " has no detected combat action")
					else
						local seen = {}
						local seenRanks = {}
						for _, row in ipairs(rows) do
							local category = row.category
							local valid = category == nil or category == "interrupt" or category == "enemy_dispel"
								or category == "self_heal" or category == "target_heal" or category == "party_heal"
								or category == "self_defense" or category == "enemy_self_heal" or category == "self_resource"
								or category == "target_freedom" or category == "self_buff" or category == "self_warning"
							if not valid then fail(scenario, flavour .. " " .. class .. " has unsupported " .. tostring(category)) end
							if not (row.slot >= 1 and row.slot <= 64) then
								fail(scenario, flavour .. " " .. class .. " " .. row.key .. " uses slot " .. tostring(row.slot))
							end
							for _, need in ipairs(row.needs or {}) do
								if type(ns.Sense[need]) ~= "function" then
									fail(scenario, row.key .. " asks for an unimplemented signal " .. need)
								end
							end
							if ns.MOMENT_DEFAULTS[row.key] ~= false then
								fail(scenario, flavour .. " " .. class .. " " .. row.key .. " is on by default")
							end
							if seen[row.slot] then
								fail(scenario, flavour .. " " .. class .. " uses action slot " .. row.slot .. " twice")
							end
							seen[row.slot] = true
							for _, rank in ipairs((row.own or row.watch) and {} or row.ranks or {}) do
								if seenRanks[rank] then
									fail(scenario, flavour .. " " .. class .. " lists spell " .. rank .. " in more than one action")
								end
								seenRanks[rank] = true
							end
						end
					end
				end
			end
		end
		for key, value in pairs(ns.MOMENT_DEFAULTS) do
			if value ~= false and key ~= "health" and key ~= "mana" and key ~= "cardSize" then
				fail(scenario, key .. " has default " .. tostring(value))
			end
		end
		for slot = 1, 64 do
			if ns.Moments:Button(slot) then fail(scenario, "action slot " .. slot .. " was made while everything is off") end
		end
	end
end
Mock.reset()

do
	scenario = "combat-actions: enabling a learned action exposes its option and one secure button"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true }
	Mock.secureActions = true
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		local key = "combat-interrupt-pummel"
		if not ns.Moments.Has(key) then
			local rows = ns.MOMENTS.WARRIOR or {}
			local listed = {}
			for _, row in ipairs(rows) do listed[#listed + 1] = row.key end
			fail(scenario, "the learned warrior interrupt was not discovered: " .. table.concat(listed, ", "))
		end
		local option = H.findOption(ns.optionsTable, "momentCombat_interrupt_pummel")
		if ns.WindowUI.PageOf("appearance.momentCombat_interrupt_pummel") ~= "combat" then
			fail(scenario, "the generated action is not on the Combat page")
		end
		if ns.WindowUI.PageOf("appearance.combatActionHealth") ~= "combat"
			or ns.WindowUI.PageOf("appearance.combatActionMove") ~= "combat" then
			fail(scenario, "the one combat prompt controls are not on the Combat page")
		end
		if H.findOption(ns.optionsTable, "momentCombat_interrupt_pummelKey") then
			fail(scenario, "the one combat prompt still exposes a per-action key")
		end
		if not option or (option.hidden and option.hidden()) then
			fail(scenario, "the learned Pummel action has no visible option")
		else
			option.set({ "appearance", "momentCombat_interrupt_pummel" }, true)
			Mock.runTimers(0)
			local entry = ns.caps.moments and ns.caps.moments.byKey[key]
			local button = entry and ns.Moments:Button(entry.row.slot)
			if not button then
				local errors = {}
				for _, err in ipairs(ns.errors or {}) do errors[#errors + 1] = tostring(err.where) .. ": " .. tostring(err.err) end
				fail(scenario, "enabling Pummel did not make its secure button (" .. table.concat(errors, " / ") .. ")")
			else
				local macro = button:GetAttribute("macrotext1")
				local name = ns.Moments.NameOf(key)
				if not (type(macro) == "string" and macro:find("/cast " .. tostring(name), 1, true)) then
					fail(scenario, "Pummel button macro is " .. tostring(macro))
				end
				local width, height = ns.Moments.CardSize(ns.db.profile.prompt)
				if ns.db.profile.moments.cardSize ~= 150 or button._width ~= width or button._height ~= height then
					fail(scenario, "the combat prompt did not start at the attention-grabbing 150% size")
				end
				local hit = button._hitRect
				if not button:IsMouseEnabled() or not (hit and hit[1] == 0 and hit[2] == 0
					and hit[3] == 0 and hit[4] == 0) then
					fail(scenario, "the combat prompt did not keep the whole panel clickable")
				end
			end
			local look = H.findOption(ns.optionsTable, "combatActionLook")
			local alert = H.findOption(ns.optionsTable, "combatActionAlert")
			local sound = H.findOption(ns.optionsTable, "combatActionSound")
			if not (look and alert and sound) then
				fail(scenario, "the combat prompt theme and alert controls are missing")
			end
			local dressed = ns.Moments:Slot(ns.caps.moments.byKey[key].row.slot)
			local shot
			if dressed and dressed.card and dressed.card.shot then
				dressed.card.shot.SetTexture = function(_, file) shot = file end
			end
			look.set(nil, "frost")
			if dressed.cardLook ~= "frost" then fail(scenario, "the combat prompt could not use an independent look") end
			if not (type(shot) == "string" and shot:find("\\Card_frost$")) then
				fail(scenario, "the combat prompt wears the gallery's boxed picture, not its cut-out: " .. tostring(shot))
			end
			look.set(nil, "same")
			if dressed.cardLook ~= ns.db.profile.prompt.style then
				fail(scenario, "Same as Manners did not follow the normal prompt look")
			end
			alert.set(nil, "strong")
			sound.set(nil, true)
			if ns.db.profile.moments.alert ~= "strong" or ns.db.profile.moments.alertSound ~= true then
				fail(scenario, "combat alert settings were not kept")
			end
			local strata = {}
			local liftedButton = ns.Moments:Button(ns.caps.moments.byKey[key].row.slot)
			if liftedButton then
				local realStrata = liftedButton.SetFrameStrata
				liftedButton.SetFrameStrata = function(self, s, ...)
					strata[#strata + 1] = s
					if realStrata then return realStrata(self, s, ...) end
				end
			end
			local movedSlot = ns.Moments:Slot(ns.caps.moments.byKey[key].row.slot)
			if not ns.Moments.Preview(nil, true) or not (movedSlot.handle and movedSlot.handle:IsMouseEnabled()) then
				fail(scenario, "the safe combat prompt move could not be dragged")
			end
			if strata[#strata] ~= "FULLSCREEN_DIALOG" then
				fail(scenario, "the preview is drawn under the options window: " .. tostring(strata[#strata]))
			end
			local move = H.findOption(ns.optionsTable, "combatActionMove")
			if not move or move.name() ~= "Done moving" then
				fail(scenario, "the move button does not offer Done moving while the preview is up")
			end
			Mock.runTimers(10)
			if not ns.Moments.Previewing() then
				fail(scenario, "the preview closed on its own before the player finished moving it")
			end
			look.set(nil, "frost")
			if not ns.Moments.Previewing() then
				fail(scenario, "changing the look closed the preview instead of showing the change")
			end
			move.func()
			if ns.Moments.Previewing() or move.name() ~= "Move" then
				fail(scenario, "Done moving did not end the preview")
			end
			if strata[#strata] ~= "MEDIUM" then
				fail(scenario, "the prompt stayed over every window after the preview: " .. tostring(strata[#strata]))
			end
			look.set(nil, "same")
			if not ns.Moments.Previewing() then
				fail(scenario, "changing the look did not show the combat prompt to see the change")
			end
			-- A preview that is no move only shows: nothing in it takes a drag or a click.
			ns.Moments.Preview()
			local anchorFrame = ns.Moments.Anchor()
			if anchorFrame:IsMouseEnabled() or (movedSlot.handle and movedSlot.handle:IsMouseEnabled()) then
				fail(scenario, "a preview that is no move can be dragged")
			end
			ns.Moments.EndPreview()
			local allOff = H.findOption(ns.optionsTable, "combatActionAllOff")
			local status = H.findOption(ns.optionsTable, "combatActionStatus")
			if not (allOff and status) then
				fail(scenario, "the Combat page has no status line or Turn all off")
			elseif not status.name():find("1 of 1", 1, true) then
				fail(scenario, "the status line does not count what is on: " .. tostring(status.name()))
			end
			local reset = ns.OptionsPage.RESET.combat
			local listed = {}
			for _, path in ipairs(reset or {}) do listed[path] = true end
			if not (listed["moments." .. key] and listed["moments.look"]) or listed["moments.promptX"] then
				fail(scenario, "Reset this page on Combat does not put back the actions and look, or moves the prompt")
			end
			local pages = ns.WindowLayout and ns.WindowLayout.pages or {}
			local function onPage(page, path)
				for _, section in ipairs(page and page.sections or {}) do
					for _, item in ipairs(section.items or {}) do
						if item == path or (type(item) == "table" and item[1] == path) then return true end
					end
				end
			end
			for _, path in ipairs({ "appearance.fightRota", "appearance.breakFree" }) do
				if onPage(pages.fight, path) or not onPage(pages.combat, path) then
					fail(scenario, path .. " is not on the Combat page alone")
				end
			end
			-- Each kind of action's switches two to a row, as a compact list.
			for _, section in ipairs(pages.combat and pages.combat.sections or {}) do
				if section.home then
					for _, item in ipairs(section.items) do
						if type(item) ~= "table" or item.columns ~= 2 then
							fail(scenario, section.key .. " lists an action one to a row")
							break
						end
					end
				end
			end
			ns.db.profile.moments[key] = false
			ns.Moments:Refresh()
			if ns.Moments.Previewing() or ns.Moments.Anchor():IsMouseEnabled() then
				fail(scenario, "turning off the last action left the drag frame over the prompt")
			end
			local shield = H.findOption(ns.optionsTable, "momentCombat_interrupt_shield_bash")
			if shield and not shield.hidden() then fail(scenario, "an unlearned Shield Bash is shown in the menu") end
		end
	end
	Mock.reset()
end

do
	scenario = "combat-actions: a generated interrupt uses a plain target-cast signal without secure writes"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true }
	Mock.secureActions = true
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local savedAttack, savedCast, savedChannel, savedSound =
			rawget(_G, "UnitCanAttack"), rawget(_G, "UnitCastingInfo"), rawget(_G, "UnitChannelInfo"),
			rawget(_G, "PlaySound")
		local ok, err = pcall(function()
			ns.Guard("probe combat actions", ns.ProbeCapabilities)
			local key = "combat-interrupt-pummel"
			local entry = ns.caps.moments and ns.caps.moments.byKey[key]
			if not entry then fail(scenario, "Pummel was not learned") return end
			ns.db.profile.moments[key] = true
			ns.db.profile.moments.alert, ns.db.profile.moments.alertSound = "strong", true
			ns.Guard("combat action", ns.Moments.Refresh, ns.Moments)
			local button = ns.Moments:Button(entry.row.slot)
			if not button then fail(scenario, "Pummel made no button") return end
			local slotBefore = ns.Moments:Slot(entry.row.slot)
			slotBefore.inner.SetAlphaFromBoolean = function(self, value, off, on)
				self._hiddenAlpha = (value == Mock.SECRET and off) or on
				return self
			end
			ns.Sense.Probe(slotBefore.inner)
			Mock.protect(button)
			Mock.protectedCalls = {}
			Mock.eventSink = ns.addon
			local casting, sounds = false, 0
			rawset(_G, "PlaySound", function() sounds = sounds + 1 end)
			rawset(_G, "UnitCanAttack", function() return true end)
			rawset(_G, "UnitCastingInfo", function()
				if casting then return "Dangerous Cast", "", 0, 0, 2000, false, nil, Mock.SECRET end
			end)
			rawset(_G, "UnitChannelInfo", function() return nil end)
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_DISABLED()
			Mock.inCombat = true
			Mock.frameEvent("PLAYER_REGEN_DISABLED")
			Mock.advance(0.2)
			Mock.runTimers(0)
			Mock.timers = {}
			local units = ns.Moments:Frame().unitEvents["UNIT_SPELLCAST_START"]
			if not (units and units[1] == "target") then
				fail(scenario, "Pummel did not register target-cast events for target")
			end
			casting = true
			local heard = Mock.deliver(ns.Moments:Frame(), "UNIT_SPELLCAST_START", "target")
			if not heard then fail(scenario, "the Pummel action did not register the target cast event") end
			Mock.advance(0.2)
			local slot = ns.Moments:Slot(entry.row.slot)
			if not slot or slot.state ~= "lit" then
				fail(scenario, "Pummel did not light for a target cast with secret interruptibility: " .. tostring(slot and slot.why))
			end
			if slot.cover:IsShown() or not button:IsMouseEnabled() then
				fail(scenario, "the interrupt still needed a first reveal click instead of casting at once")
			end
			if slot.pulseLevel ~= "strong" then fail(scenario, "the selected combat alert level did not reach the card") end
			if sounds ~= 1 then
				fail(scenario, "a newly selected combat need did not play exactly one alert sound")
			end
			if #Mock.protectedCalls > 0 then
				fail(scenario, "combat changed protected attributes: " .. table.concat(Mock.protectedCalls, ", "))
			end
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_ENABLED()
		end)
		Mock.inCombat = false
		rawset(_G, "UnitCanAttack", savedAttack)
		rawset(_G, "UnitCastingInfo", savedCast)
		rawset(_G, "UnitChannelInfo", savedChannel)
		rawset(_G, "PlaySound", savedSound)
		Mock.reset()
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	Mock.reset()
end

do
	scenario = "combat-actions: generated friend, group, resource and own-aura signals read plain state"
	Mock.reset()
	Mock.class = "PRIEST"
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local saved, names = {}, { "UnitExists", "UnitCanAssist", "UnitIsDeadOrGhost", "UnitHealth", "UnitHealthMax",
			"UnitPower", "UnitPowerMax", "UnitPowerType", "UnitPowerPercent", "GetNumGroupMembers", "IsInRaid",
			"UnitGUID", "C_UnitAuras" }
		for _, name in ipairs(names) do
			saved[name] = rawget(_G, name)
		end
		local ok, err = pcall(function()
			rawset(_G, "UnitExists", function() return true end)
			rawset(_G, "UnitCanAssist", function() return true end)
			rawset(_G, "UnitIsDeadOrGhost", function() return false end)
			rawset(_G, "UnitHealth", function(unit) return unit == "party1" and 5 or 100 end)
			rawset(_G, "UnitHealthMax", function() return 100 end)
			rawset(_G, "UnitPower", function() return 10 end)
			rawset(_G, "UnitPowerMax", function() return 100 end)
			rawset(_G, "UnitPowerType", function() return 0 end)
			rawset(_G, "UnitPowerPercent", nil)
			rawset(_G, "GetNumGroupMembers", function() return 2 end)
			rawset(_G, "IsInRaid", function() return false end)
			rawset(_G, "UnitGUID", function(unit) return "Player-" .. unit end)
			local aura = nil
			rawset(_G, "C_UnitAuras", { GetUnitAuraBySpellID = function() return aura end })
			local slot = { row = { ranks = { 17 } } }
			if ns.Sense.friendly(slot) ~= "yes" then fail(scenario, "a friendly target was not accepted") end
			if ns.Sense.friendlowhealth(slot) ~= "no" then fail(scenario, "a healthy friendly target was called low") end
			if ns.Sense.partylowhealth(slot) ~= "yes" then fail(scenario, "a low-health group member was missed") end
			if ns.Sense.lowpower(slot) ~= "yes" then fail(scenario, "low primary resource was missed") end
			if ns.Sense.missingown(slot) ~= "yes" then fail(scenario, "a missing own protection was missed") end
			aura = { spellId = 17 }
			if ns.Sense.missingown(slot) ~= "no" then fail(scenario, "an active own protection was called missing") end
			rawset(_G, "C_UnitAuras", {
				GetUnitAuraBySpellID = function() error("aura read refused") end,
			})
			if ns.Sense.missingown(slot) ~= "blind" then
				fail(scenario, "a refused own-aura read was treated as no protection")
			end
		end)
		for _, name in ipairs(names) do rawset(_G, name, saved[name]) end
		Mock.reset()
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	Mock.reset()
end

do
	scenario = "combat-actions: simultaneous needs each show in their own place, with no secure frame raised in a fight"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true, [72] = true }
	Mock.secureActions = true
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local savedAttack, savedCast, savedChannel =
			rawget(_G, "UnitCanAttack"), rawget(_G, "UnitCastingInfo"), rawget(_G, "UnitChannelInfo")
		local ok, err = pcall(function()
			ns.Guard("probe combat actions", ns.ProbeCapabilities)
			local pummel = ns.caps.moments and ns.caps.moments.byKey["combat-interrupt-pummel"]
			local bash = ns.caps.moments and ns.caps.moments.byKey["combat-interrupt-shield-bash"]
			if not (pummel and bash) then fail(scenario, "both warrior interrupts were not learned") return end
			ns.db.profile.moments[pummel.row.key] = true
			ns.db.profile.moments[bash.row.key] = true
			ns.Moments:Refresh()
			local first, second = ns.Moments:Button(pummel.row.slot), ns.Moments:Button(bash.row.slot)
			local firstSlot, secondSlot = ns.Moments:Slot(pummel.row.slot), ns.Moments:Slot(bash.row.slot)
			Mock.protect(first)
			Mock.protect(second)
			Mock.protectedCalls = {}
			Mock.eventSink = ns.addon
			local casting = true
			rawset(_G, "UnitCanAttack", function() return true end)
			rawset(_G, "UnitCastingInfo", function()
				if casting then return "Dangerous Cast", "", 0, 0, 2000, false, nil, false end
			end)
			rawset(_G, "UnitChannelInfo", function() return nil end)
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_DISABLED()
			Mock.inCombat = true
			Mock.frameEvent("PLAYER_REGEN_DISABLED")
			Mock.advance(0.2)
			Mock.runTimers(0)
			local chosen = ns.Moments.selected
			if not chosen or chosen.row.key ~= pummel.row.key then
				fail(scenario, "the priority action was not the one combat prompt")
			end
			if firstSlot.face:GetAlpha() ~= 1 or secondSlot.face:GetAlpha() ~= 1 then
				fail(scenario, "two needed actions did not both show")
			end
			if firstSlot.cover:IsShown() or secondSlot.cover:IsShown() then
				fail(scenario, "a card that shows keeps its cover, so its click does nothing")
			end
			local pummelPoint, bashPoint = first.points[1], second.points[1]
			if not (pummelPoint and bashPoint and pummelPoint[2] == ns.Moments.Anchor()
				and bashPoint[2] == ns.Moments.Anchor() and pummelPoint[4] ~= bashPoint[4]) then
				fail(scenario, "two actions share one place, so only the one on top could take a click")
			end
			if #Mock.protectedCalls > 0 then
				fail(scenario, "routing changed a protected action in combat: " .. table.concat(Mock.protectedCalls, ", "))
			end
			casting = false
			if not Mock.deliver(ns.Moments:Frame(), "UNIT_SPELLCAST_STOP", "target") then
				fail(scenario, "the stop event was no longer registered on the target")
			end
			Mock.advance(0.2)
			Mock.runTimers(0)
			if ns.Moments.selected or firstSlot.face:GetAlpha() ~= 0
				or secondSlot.face:GetAlpha() ~= 0 then
				fail(scenario, ("the combat prompt stayed visible without a detected need: selected %s, levels %s/%s, alpha %s/%s")
					:format(tostring(ns.Moments.selected and ns.Moments.selected.row.key) .. " state "
						.. tostring(firstSlot.state) .. "/" .. tostring(secondSlot.state),
						tostring(first:GetFrameLevel()), tostring(second:GetFrameLevel()),
						tostring(firstSlot.face:GetAlpha()), tostring(secondSlot.face:GetAlpha())))
			end
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_ENABLED()
		end)
		Mock.inCombat = false
		rawset(_G, "UnitCanAttack", savedAttack)
		rawset(_G, "UnitCastingInfo", savedCast)
		rawset(_G, "UnitChannelInfo", savedChannel)
		Mock.reset()
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	Mock.reset()
end

do
	scenario = "combat-actions: suspending and restoring Combat restores the pull listener"
	Mock.reset()
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true }
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		ns.db.profile.moments["combat-interrupt-pummel"] = true
		ns.Moments:Refresh()
		MannersAPI:SetModuleEnabled("combat", false)
		MannersAPI:SetModuleEnabled("combat", true)
		local events = ns.Moments:Frame() and ns.Moments:Frame().events
		if not (events and events.PLAYER_REGEN_DISABLED) then
			fail(scenario, "the combat action frame did not regain PLAYER_REGEN_DISABLED")
		end
	end
	Mock.reset()
end

do
	scenario = "combat-actions: generated categories keep dangerous and pet-owned spells correct"
	Mock.reset()
	Mock.setFlavour("mists")
	Mock.class = "WARLOCK"
	Mock.knownSpells = {}
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local life
		for _, row in ipairs(ns.MOMENT_SETS.mists.WARLOCK or {}) do
			if row.key == "combat-self_resource-life-tap" then life = row end
			if row.key == "combat-self_defense-life-tap" then fail(scenario, "Life Tap became a low-health defense") end
		end
		if not life or not table.concat(life.needs, ","):find("healthabove", 1, true) then
			fail(scenario, "Life Tap has no health guard")
		end
		local book = rawget(_G, "C_SpellBook")
		rawset(_G, "C_SpellBook", {
			IsSpellKnown = function(id, bank) return id == 132409 and bank == 1 end,
			IsSpellInSpellBook = function(id, bank) return id == 132409 and bank == 1 end,
		})
		ns.Guard("probe pet combat actions", ns.ProbeCapabilities)
		rawset(_G, "C_SpellBook", book)
		if not ns.Moments.Has("combat-interrupt-spell-lock") then
			fail(scenario, "Spell Lock was not learned from the pet spellbook")
		else
			local entry = ns.caps.moments.byKey["combat-interrupt-spell-lock"]
			ns.db.profile.moments[entry.row.key] = true
			ns.Moments:Refresh()
			local units = ns.Moments:Frame().unitEvents["UNIT_SPELLCAST_SUCCEEDED"]
			local player, pet = false, false
			for _, unit in ipairs(units or {}) do
				player = player or unit == "player"
				pet = pet or unit == "pet"
			end
			if not (player and pet) then fail(scenario, "pet successful casts are not registered") end
			local now = GetTime()
			Mock.deliver(ns.Moments:Frame(), "UNIT_SPELLCAST_SUCCEEDED", "pet", "cast-guid", entry.id)
			if (ns.Moments:Slot(entry.row.slot).readyAt or 0) <= now then
				fail(scenario, "a pet cast did not start Spell Lock's own cooldown")
			end
		end
		local hunter
		for _, row in ipairs(ns.MOMENT_SETS.mainline.HUNTER or {}) do
			if row.key == "combat-self_heal-exhilaration" then
				hunter = row.ranks[1] == 109304
			end
		end
		if not hunter then fail(scenario, "the learned Exhilaration self-heal rank was merged into another trigger") end
		for _, row in ipairs(ns.MOMENT_SETS.mainline.WARLOCK or {}) do
			for _, rank in ipairs(row.ranks or {}) do
				if rank == 1233448 then
					fail(scenario, "a pet-targeted resource spell was made into a self cast")
				end
			end
		end
		local dawn
		for _, row in ipairs(ns.MOMENT_SETS.mists.PALADIN or {}) do
			if row.ranks[1] == 85222 then dawn = row end
		end
		if not dawn or dawn.partyOnly == true then
			fail(scenario, "Light of Dawn was incorrectly restricted to one raid subgroup")
		end
	end
	Mock.reset()
end

do
	scenario = "combat-actions: one click casts where only the game knows; a dark card swallows it"
	Mock.reset()
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true, [2565] = true }
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		local defense = otherThanPummel(ns)
		if not defense then fail(scenario, "the action was not learned") return end
		ns.db.profile.moments[defense.row.key] = true
		ns.Moments:Refresh()
		local slot = ns.Moments:Slot(defense.row.slot)
		ns.Sense.fighting = true
		slot.state, slot.mouseOn = "game", true
		ns.Moments.Route()
		if ns.Moments.CoverWanted(slot) or slot.cover:IsShown() then
			fail(scenario, "a cover stands over a card the game shows, so a click does nothing")
		end
		slot.state = "dark"
		if not ns.Moments.CoverWanted(slot) then
			fail(scenario, "no cover over a dark card, so a click there would cast")
		end
		local interrupt = ns.caps.moments.byKey["combat-interrupt-pummel"]
		if interrupt then
			ns.db.profile.moments[interrupt.row.key] = true
			ns.Moments:Refresh()
			local urgent = ns.Moments:Slot(interrupt.row.slot)
			slot.state, urgent.state = "lit", "lit"
			ns.Moments.Route()
			if ns.Moments.selected ~= urgent then
				fail(scenario, "with two actions lit, the less urgent one took the prompt")
			end
		else
			fail(scenario, "Pummel was not learned")
		end
		ns.Sense.fighting = false
	end
	Mock.reset()
end

do
	scenario = "combat-actions: a party heal does not light for another raid subgroup"
	Mock.reset()
	Mock.class = "PRIEST"
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local saved = {}
		for _, name in ipairs({ "IsInRaid", "GetNumGroupMembers", "GetRaidRosterInfo", "UnitIsUnit",
			"UnitExists", "UnitIsDeadOrGhost", "UnitHealth", "UnitHealthMax", "UnitGUID" }) do
			saved[name] = rawget(_G, name)
		end
		rawset(_G, "IsInRaid", function() return true end)
		rawset(_G, "GetNumGroupMembers", function() return 6 end)
		rawset(_G, "GetRaidRosterInfo", function(index)
			return "Raider " .. index, "CLASS", index == 6 and 2 or 1
		end)
		rawset(_G, "UnitIsUnit", function(unit) return unit == "raid1" or unit == "player" end)
		rawset(_G, "UnitExists", function() return true end)
		rawset(_G, "UnitIsDeadOrGhost", function() return false end)
		rawset(_G, "UnitHealth", function(unit) return unit == "raid6" and 5 or 100 end)
		rawset(_G, "UnitHealthMax", function() return 100 end)
		rawset(_G, "UnitGUID", function(unit) return "guid-" .. unit end)
		local partyOnly = { row = { partyOnly = true } }
		local anyGroup = { row = {} }
		if ns.Sense.partylowhealth(partyOnly) ~= "no" then
			fail(scenario, "another raid subgroup lit a party-only heal")
		end
		if ns.Sense.partylowhealth(anyGroup) ~= "yes" then
			fail(scenario, "raid-wide fallback no longer reaches a low raid member")
		end
		for name, value in pairs(saved) do rawset(_G, name, value) end
	end
	Mock.reset()
end

do
	scenario = "combat-actions: moving the prompt puts the settings away and brings them back"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true }
	Mock.secureActions = true
	ns = load(scenario)
	if ns then
		drive(scenario, ns)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		local key = "combat-interrupt-pummel"
		ns.db.profile.moments[key] = true
		ns.Moments:Refresh()
		ns.OpenOptions("combat")
		local move = H.findOption(ns.optionsTable, "combatActionMove")
		if not (move and ns.OptionsOpen()) then
			fail(scenario, "SKIPPED -- no move button or no settings window")
		else
			move.func()
			local bar = ns.Moments.Mover()
			if not ns.Moments.Previewing() then fail(scenario, "the move did not show the prompt") end
			if ns.OptionsOpen() then fail(scenario, "the settings stayed open over the prompt being moved") end
			if not (bar and bar:IsShown()) then fail(scenario, "no bar says how to move the prompt and finish") end
			if bar and bar.done then bar.done:GetScript("OnClick")(bar.done) end
			if ns.Moments.Previewing() then fail(scenario, "Done on the bar did not finish the move") end
			if not ns.OptionsOpen() or ns.OptionsTab() ~= "combat" then
				fail(scenario, "the settings did not come back on the Combat page: " .. tostring(ns.OptionsTab()))
			end
			-- Trying a look from the gallery shows it on the combat prompt, without the bar.
			local same = H.findOption(ns.optionsTable, "combatActionLookSame")
			local look = H.findOption(ns.optionsTable, "combatActionLook")
			local trials = ns.WindowLayout and ns.WindowLayout.trials
			local tryLook = trials and trials["appearance.combatActionLook"]
			if look and look.tryLook ~= nil then fail(scenario, "the option carries a key AceConfig refuses (tryLook)") end
			if not (same and look and type(tryLook) == "function") then
				fail(scenario, "the combat look has no gallery to try looks from")
			else
				same.set(nil, false)
				tryLook("frost")
				local slot = ns.Moments:Slot(ns.caps.moments.byKey[key].row.slot)
				if not (ns.Moments.Previewing() and slot and slot.cardLook == "frost") then
					fail(scenario, "a look under the pointer was not shown on the combat prompt")
				end
				if bar and bar:IsShown() then fail(scenario, "trying a look showed the move bar") end
				if ns.db.profile.moments.look == "frost" then fail(scenario, "a look only tried was kept") end
				tryLook(nil)
				if slot and slot.cardLook == "frost" then fail(scenario, "the tried look stayed after the pointer left") end
				same.set(nil, true)
				if ns.db.profile.moments.look ~= "same" or not look.hidden() then
					fail(scenario, "Wear the Manners prompt's look did not take the gallery's place")
				end
			end
		end
	end
	Mock.reset()
end

do
	-- A switch that names a spell wears its icon in the window, between the box
	-- and the name, so the name moves right to make room.
	local scenario = "combat-actions: a combat action's switch wears its spell's icon"
	Mock.reset()
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true, [2565] = true }
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		local entry = ns.caps.moments and ns.caps.moments.byKey["combat-interrupt-pummel"]
		if not entry then fail(scenario, "Pummel was not learned") Mock.reset() return end
		local ctx = { changes = {}, holds = {}, pages = {}, relayouts = 0 }
		ctx.Window = CreateFrame("Frame", "MannersOptionsIconTest", UIParent)
		ctx.Window:SetSize(820, 600)
		ctx.OnChange = function() end
		ctx.OnHold = function() end
		ctx.ScrollPage = function() end
		ctx.Relayout = function(row) row:Layout(row.width) end
		local suffix = entry.row.key:sub(1, 1):upper() .. entry.row.key:sub(2)
		local item = ns.WindowBind.Item("appearance.moment" .. suffix:gsub("[^%w_]", "_"), {}, ctx)
		if not item then fail(scenario, "the model has no switch for Pummel") Mock.reset() return end
		local row = ns.WindowWidgets.Build("toggle", ctx.Window, item)
		row:Refresh()
		row:Layout(560)
		local want = ns.Moments.IconOf(entry.row.key)
		if want == nil then fail(scenario, "Pummel has no icon to wear") end
		if not row.icon:IsShown() or ns.WindowWidgets.Image(row) ~= want then
			fail(scenario, "the switch shows no Pummel icon: " .. tostring(ns.WindowWidgets.Image(row)))
		end
		local point = row.label.points and row.label.points[#row.label.points]
		local x = point and point[4]
		if not (x and x > 25 + 17) then fail(scenario, "the name sits over the icon (x=" .. tostring(x) .. ")") end
	end
	Mock.reset()
end

do
	-- The combat prompt sits on Manners by default. A card only the game can see
	-- (a hidden health) must not take the click meant for the buff prompt, nor may
	-- the drink out of a fight; a card Lua knows is needed in a fight still wins,
	-- and a combat prompt moved off the buff prompt never gives way.
	local scenario = "combat-actions: the buff prompt keeps its clicks over a card only the game sees"
	Mock.reset()
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true, [2565] = true }
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		local entry = otherThanPummel(ns)
		if not entry then fail(scenario, "Shield Block was not learned") Mock.reset() return end
		ns.db.profile.moments[entry.row.key] = true
		ns.Moments:Refresh()
		local slot = ns.Moments:Slot(entry.row.slot)
		local showing = { name = "Ann" }
		local was = ns.Prompt.Showing
		ns.Prompt.Showing = function() return showing end
		ns.Sense.fighting = true
		slot.mouseOn = true

		slot.state = "game"
		ns.Moments.Route()
		if ns.Moments.selected == slot then
			fail(scenario, "a card only the game can see took the top over a buff prompt that offers somebody a buff")
		end
		if not slot.cover:IsShown() then
			fail(scenario, "the card under the buff prompt has no cover, so a click round its edge casts it")
		end

		slot.state = "lit"
		ns.Moments.Route()
		if ns.Moments.selected ~= slot then fail(scenario, "a card Lua knows is needed in a fight gave way to the buff prompt") end

		showing = nil
		slot.state = "game"
		ns.Moments.Route()
		if ns.Moments.selected ~= slot then fail(scenario, "with no buff on offer the card only the game sees did not take the top") end

		showing = { name = "Ann" }
		local function rect(frame, l, r, b, t)
			frame.GetLeft = function() return l end
			frame.GetRight = function() return r end
			frame.GetBottom = function() return b end
			frame.GetTop = function() return t end
		end
		rect(slot.button, 600, 900, 600, 700)
		rect(ns.Prompt:GetButton(), 100, 320, 100, 144)
		ns.Moments.Route()
		if ns.Moments.selected ~= slot then
			fail(scenario, "a combat prompt moved off the buff prompt still gave way to it")
		end
		rect(slot.button, 80, 340, 80, 160)

		ns.Sense.fighting = false
		slot.row = setmetatable({ calm = true }, { __index = slot.row })
		slot.state = "lit"
		ns.Moments.Route()
		if ns.Moments.selected == slot then fail(scenario, "the drink took the top over a buff prompt out of a fight") end
		showing = nil
		ns.Moments.Route()
		if ns.Moments.selected ~= slot then fail(scenario, "the drink did not come back once the buff prompt went") end
		ns.Prompt.Showing = was
	end
	Mock.reset()
end

do
	-- Where it sits: above the buff prompt by default, not on it, a place for
	-- each action; a card over the buff prompt goes under it, set out of a fight.
	-- And a self row on Forever targets you by name, as the buff prompt does.
	local scenario = "combat-actions: the combat prompt sits above the buff prompt, a place each, and a self row has a macro"
	Mock.reset()
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true, [72] = true }
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		local pummel = ns.caps.moments.byKey["combat-interrupt-pummel"]
		local bash = ns.caps.moments.byKey["combat-interrupt-shield-bash"]
		if not (pummel and bash) then fail(scenario, "both interrupts were not learned") Mock.reset() return end
		ns.db.profile.moments[pummel.row.key] = true
		ns.db.profile.moments[bash.row.key] = true
		ns.db.profile.moments.promptX, ns.db.profile.moments.promptY = nil, nil
		ns.Moments:Refresh()
		local at = ns.Moments.Anchor()
		local point = at.points and at.points[#at.points]
		if not (point and type(point[5]) == "number" and point[5] > 0) then
			fail(scenario, "by default the combat prompt sits on the buff prompt, where the two fight over one click")
		end
		local a, b = ns.Moments:Button(pummel.row.slot), ns.Moments:Button(bash.row.slot)
		if not (a.points[1] and b.points[1] and a.points[1][4] ~= b.points[1][4]) then
			fail(scenario, "two actions share one place")
		end
		local slot = ns.Moments:Slot(pummel.row.slot)
		local prompt = ns.Prompt:GetButton()
		local function rect(frame, l, r, bo, t)
			frame.GetLeft = function() return l end
			frame.GetRight = function() return r end
			frame.GetBottom = function() return bo end
			frame.GetTop = function() return t end
		end
		rect(prompt, 100, 320, 100, 144)
		rect(slot.button, 80, 340, 80, 160)
		ns.Moments.Place(ns.db.profile.prompt)
		if slot.button:GetFrameLevel() >= 500 then
			fail(scenario, "a card over the buff prompt sits above it, so it takes the buff prompt's click")
		end
		rect(slot.button, 600, 900, 600, 700)
		ns.Moments.Place(ns.db.profile.prompt)
		if slot.button:GetFrameLevel() ~= 500 then fail(scenario, "a card off the buff prompt was not put on top") end
		ns.db.profile.moments.grow = "up"
		ns.Moments.Place(ns.db.profile.prompt)
		local pa, pb = a.points[1], b.points[1]
		if not (pa and pb and pa[4] == pb[4] and pa[5] ~= pb[5]) then
			fail(scenario, "a row set to grow up did not stack its cards upwards")
		end
		ns.db.profile.moments.grow = "right"
		ns.db.profile.moments.layout = "stack"
		rect(b, 600, 900, 600, 700)
		ns.Moments.Place(ns.db.profile.prompt)
		-- One spot with two cards armed: a card under another could never take a
		-- click in a fight (a level cannot change there), so they sit in a row.
		pa, pb = a.points[1], b.points[1]
		if not (pa and pb) or (pa[4] == pb[4] and pa[5] == pb[5]) then
			fail(scenario, "one spot with two cards put one under the other, where it can never be clicked")
		end
		if a:GetFrameLevel() ~= b:GetFrameLevel() then
			fail(scenario, "one spot with two cards still raised one over the other")
		end
		local sa = ns.Moments:Slot(pummel.row.slot)
		-- Each where I drag it: a card dragged by its own handle keeps its own
		-- place; one never dragged stays where the row puts it.
		do
			-- The section that moves it: the choice under Combat prompt, a line
			-- saying what a drag does, and the reset only once something moved.
			local hint, reset = H.findOption(ns.optionsTable, "combatActionPlaceHint"), H.findOption(ns.optionsTable, "combatActionReset")
			local start
			for _, section in ipairs(ns.WindowLayout.pages.combat.sections) do
				if section.key == "combat.start" then start = section end
			end
			local inStart = false
			for _, item in ipairs(start and start.items or {}) do
				if item == "appearance.combatActionLayout" then inStart = true end
			end
			if not inStart then fail(scenario, "How the cards are placed is not on the Combat page's first tab") end
			for _, item in ipairs(start and start.items or {}) do
				local path = type(item) == "table" and item[1] or item
				if path == "appearance.combatActionReset" or path == "appearance.combatActionPlaceHint" then
					fail(scenario, "the Combat page still draws " .. tostring(path) .. ", which the move bar holds")
				end
			end
			if not (hint and reset) then
				fail(scenario, "the Combat page has no hint for the drag or no reset")
			else
				ns.db.profile.moments.layout = "stack"
				local stackLine = hint.name()
				ns.db.profile.moments.layout = "row"
				local rowLine = hint.name()
				if stackLine == rowLine then
					fail(scenario, "the line under the choice does not say what a drag does for each choice")
				end
				ns.db.profile.moments.promptX, ns.db.profile.moments.promptY, ns.db.profile.moments.places = nil, nil, nil
				if not reset.hidden() then fail(scenario, "Reset position shows with nothing moved") end
				ns.db.profile.moments.places = { x = { x = 1, y = 1 } }
				if reset.hidden() then fail(scenario, "Reset position is hidden after a card was moved") end
			end
		end
		ns.db.profile.moments.layout = "row"
		ns.db.profile.moments.places = nil
		-- Dropped where it is let go: the snap has its own file (combat-placement.lua).
		ns.db.profile.moments.moveSnap = false
		if not ns.Moments.Preview(true, true) then fail(scenario, "SKIPPED -- the preview would not show") end
		local handle = sa.handle
		if not (handle and handle:IsShown() and handle:IsMouseEnabled()) then
			fail(scenario, "a card has no handle of its own to drag in a free layout")
		elseif ns.Moments.Anchor():IsMouseEnabled() then
			fail(scenario, "the row's drag frame takes the drag over the cards' own handles")
		else
			local centre = prompt.GetCenter
			prompt.GetCenter = function() return 500, 300 end
			handle.GetCenter = function() return 800, 500 end
			handle:GetScript("OnDragStart")(handle)
			local follow = a.points[#a.points]
			if not (follow and follow[2] == handle) then fail(scenario, "the card does not follow its handle while dragged") end
			handle:GetScript("OnDragStop")(handle)
			prompt.GetCenter = centre
			local kept = ns.db.profile.moments.places and ns.db.profile.moments.places[pummel.row.key]
			if not (kept and kept.x == 300 and kept.y == 200) then
				fail(scenario, "the dragged card's place was not kept: " .. tostring(kept and kept.x) .. "," .. tostring(kept and kept.y))
			end
			pa, pb = a.points[#a.points], b.points[#b.points]
			if not (pa and pa[4] == 300 and pa[5] == 200) then fail(scenario, "the dragged card is not where it was dropped") end
			if pb and pb[4] == 300 and pb[5] == 200 then fail(scenario, "a card never dragged went with the other") end
		end
		ns.Moments.EndPreview()
		if handle and handle:IsShown() then fail(scenario, "a card's handle stays up after the preview") end
		ns.Moments:ResetPosition()
		if ns.db.profile.moments.places ~= nil then fail(scenario, "Reset leaves the cards' own places") end
		ns.db.profile.moments.layout = "row"
	end
	Mock.reset()
	Mock.class = "MAGE"
	Mock.knownSpells = {}
	local ns2 = load(scenario)
	if ns2 then
		drive(scenario, ns2)
		for _, row in ipairs(ns2.MOMENTS.MAGE or {}) do
			if row.self then for _, id in ipairs(row.ranks or {}) do Mock.knownSpells[id] = true end end
		end
		ns2.Guard("probe combat actions", ns2.ProbeCapabilities)
		local picked
		for _, entry in ipairs(ns2.caps.moments.list or {}) do
			if entry.row.self and not entry.row.calm and not entry.row.items then picked = entry break end
		end
		if not picked then fail(scenario, "SKIPPED -- no self row for a mage") Mock.reset() return end
		ns2.db.profile.moments[picked.row.key] = true
		ns2.Moments:Refresh()
		local macro = ns2.Moments:Button(picked.row.slot):GetAttribute("macrotext1") or ""
		if not (macro:find("^/target") and macro:find("/cast ", 1, true) and macro:find("/targetlasttarget", 1, true)) then
			fail(scenario, "a self row on Forever has no macro: |" .. macro .. "|")
		end
	end
	Mock.reset()
end

do
	-- The layout text must not promise a key the cards never had, and must say
	-- that only the top card takes a click.
	local scenario = "combat-actions: one spot promises no key"
	Mock.reset()
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local opt = H.findOption(ns.optionsTable, "combatActionLayout")
		local desc = opt and opt.desc
		if type(desc) == "function" then desc = desc() end
		if type(desc) ~= "string" then
			fail(scenario, "no combatActionLayout description")
		else
			local anyKey = false
			for _, k in ipairs(ns.MOMENT_KEYS) do
				if ns.Moments.Command(k) ~= nil then anyKey = true break end
			end
			if desc:find("key", 1, true) and not anyKey then
				fail(scenario, "the layout text mentions a key no card has: " .. desc)
			end
			if not desc:find("with two or more on, the cards sit in a row", 1, true) then
				fail(scenario, "the layout text does not say two or more cards sit in a row")
			end
			-- The owner: say plainly that it is Blizzard who blocks it, here and under the choice.
			local hint = H.findOption(ns.optionsTable, "combatActionPlaceHint")
			ns.db.profile.moments.layout = "stack"
			local hintLine = hint and hint.name and hint.name() or ""
			ns.db.profile.moments.layout = "row"
			for _, text in ipairs({ desc, hintLine }) do
				if not text:find("Blizzard does not let an addon change which card is on top during a fight", 1, true) then
					fail(scenario, "the one-spot text does not say Blizzard blocks a card on top in a fight: " .. text)
				end
			end
		end
	end
	Mock.reset()
end

do
	-- A priest's Silence is one of the interrupts on every client that has
	-- priests: found when learned, off until ticked, with an option on the
	-- Combat page and the same needs as the other interrupts; not offered to a
	-- priest who has not learned it.
	local key = "combat-interrupt-silence"
	for _, flavour in ipairs({ "camelot", "vanilla", "tbc", "mists", "mainline" }) do
		local scenario = "combat-actions: a priest's Silence is an interrupt (" .. flavour .. ")"
		Mock.reset()
		Mock.setFlavour(flavour)
		Mock.class = "PRIEST"
		Mock.knownSpells = {}
		Mock.secureActions = true
		ns = load(scenario)
		if ns then
			drive(scenario, ns)
			ns.Guard("probe combat actions", ns.ProbeCapabilities)
			if ns.Moments.Has(key) then fail(scenario, "Silence is offered to a priest who has not learned it") end
			Mock.knownSpells = { [15487] = true }
			ns.Guard("probe combat actions", ns.ProbeCapabilities)
			if not ns.Moments.Has(key) then
				fail(scenario, "the learned Silence (15487) was not discovered")
			else
				local row = ns.caps.moments.byKey[key].row
				if row.category ~= "interrupt" then fail(scenario, "Silence is a " .. tostring(row.category)) end
				if row.cooldown ~= 45 then fail(scenario, "Silence cools down " .. tostring(row.cooldown) .. " seconds") end
				local needs = {}
				for _, need in ipairs(row.needs or {}) do needs[need] = true end
				for _, need in ipairs({ "fight", "ready", "enemy", "casting", "interruptible", "inrange", "usable" }) do
					if not needs[need] then fail(scenario, "Silence does not need " .. need) end
				end
				if ns.MOMENT_DEFAULTS[key] ~= false then fail(scenario, "Silence is on by default") end
				if ns.db.profile.moments[key] == true then fail(scenario, "Silence is ticked in a new profile") end
				local option = H.findOption(ns.optionsTable, "momentCombat_interrupt_silence")
				if not option or (option.hidden and option.hidden()) then
					fail(scenario, "the learned Silence has no visible option")
				elseif ns.WindowUI.PageOf("appearance.momentCombat_interrupt_silence") ~= "combat" then
					fail(scenario, "Silence is not on the Combat page")
				end
			end
		end
		Mock.reset()
	end
end

do
	-- The owner's Blink lit at the pull with nothing on him, "you are stunned or
	-- rooted; passed over: a loss of control" (29 November): the loss-of-control
	-- reader was never handed to Blink, and a need nobody read was passed over.
	-- Blink lights on a plain stun or root; where the game withholds the kind,
	-- only on what the game itself says: control lost, and Blink left free under it.
	local scenario = "combat-actions: Blink lights only on a stun it breaks, never on a loss of control nobody read"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "MAGE"
	Mock.knownSpells = { [1953] = true }
	Mock.secureActions = true
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local savedFull, savedSpell = rawget(_G, "HasFullControl"), rawget(_G, "C_Spell")
		local realSpell = _G.C_Spell
		local full, lock = true, nil
		local ok, err = pcall(function()
			rawset(_G, "HasFullControl", function() return full end)
			rawset(_G, "C_Spell", setmetatable({ GetSpellLossOfControlCooldownInfo = function()
				if lock == nil then return nil end
				return { isActive = lock, startTime = 0, duration = 0, modRate = 1, shouldReplaceNormalCooldown = false }
			end }, { __index = realSpell }))
			ns.Guard("probe combat actions", ns.ProbeCapabilities)
			local entry = ns.caps.moments and ns.caps.moments.byKey.blink
			if not entry then fail(scenario, "Blink was not learned") return end
			ns.db.profile.moments.blink = true
			ns.Moments:Refresh()
			local slot = ns.Moments:Slot(entry.row.slot)
			Mock.eventSink = ns.addon
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_DISABLED()
			Mock.inCombat = true
			Mock.frameEvent("PLAYER_REGEN_DISABLED")
			Mock.advance(0.2)
			Mock.runTimers(0)
			if slot.state ~= "dark" then
				fail(scenario, "Blink lit at the pull with nothing on you (" .. tostring(slot.state) .. ", passed over: "
					.. tostring(slot.note) .. ")")
			end
			local S = Mock.SECRET
			local cases = {
				{ { { locType = S } }, true, false, "dark", "a loss of control of a kind withheld that leaves you in control (a root, a disarm, a school lockout)" },
				{ { { locType = S } }, nil, nil, "dark", "a loss of control of a kind withheld, with nothing else readable" },
				{ { { locType = S } }, false, true, "dark", "a loss of control the game locks Blink under (a fear, a sheep)",
					"the game locks it under this loss of control" },
				{ { { locType = S } }, false, nil, "dark", "control lost, with no word from the game on Blink" },
				{ { { locType = S } }, false, false, "lit", "control lost, and the game leaves Blink free (a stun)" },
				{ { { locType = "STUN" } }, false, nil, "lit", "a plain stun" },
				{ { { locType = "ROOT" } }, true, nil, "lit", "a plain root" },
				{ { { locType = "STUN" } }, false, true, "dark", "a plain stun the game locks Blink under" },
				{ { { locType = "FEAR" } }, false, nil, "dark", "a plain fear" },
			}
			for _, case in ipairs(cases) do
				Mock.lossOfControl, full, lock = case[1], case[2], case[3]
				local got, why, passed = ns.Sense.Evaluate(slot, GetTime())
				if got ~= case[4] then
					fail(scenario, ("Blink was %s for %s, not %s (%s; passed over: %s)"):format(tostring(got), case[5], case[4],
						tostring(why), tostring(passed)))
				elseif case[6] and why ~= case[6] then
					-- The check-up must say the game locks it, not that nothing could be read.
					fail(scenario, ("Blink's reason for %s is %s, not %s"):format(case[5], tostring(why), case[6]))
				end
			end
			-- Lit on the game's own word, the card takes the click and casts Blink.
			Mock.lossOfControl, full, lock = { { locType = S } }, false, false
			Mock.deliver(ns.Moments:Frame(), "LOSS_OF_CONTROL_ADDED", "player")
			Mock.advance(0.2)
			Mock.runTimers(0)
			local macro = ns.Moments:Button(entry.row.slot):GetAttribute("macrotext1") or ""
			if slot.state ~= "lit" or slot.cover:IsShown() or not macro:find("/cast " .. tostring(slot.name), 1, true) then
				fail(scenario, ("a stun Blink breaks left a card that does not cast: %s, cover %s, macro |%s|"):format(
					tostring(slot.state), tostring(slot.cover:IsShown()), macro))
			end
			Mock.lossOfControl = nil
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_ENABLED()
		end)
		Mock.inCombat = false
		rawset(_G, "HasFullControl", savedFull)
		rawset(_G, "C_Spell", savedSpell)
		Mock.reset()
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	Mock.reset()
end

do
	-- A button the pull leaves with no macro (no gem to use or conjure, a macro
	-- over the limit) is shown for the fight but casts nothing: its card must
	-- never light, or the player clicks a card that does nothing.
	local scenario = "combat-actions: a card with no macro on it never lights"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true }
	Mock.secureActions = true
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local savedAttack, savedCast, savedChannel =
			rawget(_G, "UnitCanAttack"), rawget(_G, "UnitCastingInfo"), rawget(_G, "UnitChannelInfo")
		local ok, err = pcall(function()
			ns.Guard("probe combat actions", ns.ProbeCapabilities)
			local key = "combat-interrupt-pummel"
			local entry = ns.caps.moments and ns.caps.moments.byKey[key]
			if not entry then fail(scenario, "Pummel was not learned") return end
			ns.db.profile.moments[key] = true
			ns.Moments:Refresh()
			local slot = ns.Moments:Slot(entry.row.slot)
			-- What Arm leaves when it has nothing to put on the button.
			slot.button:SetAttribute("macrotext1", nil)
			slot.button:SetAttribute("type1", nil)
			slot.armedMacro = nil
			Mock.eventSink = ns.addon
			rawset(_G, "UnitCanAttack", function() return true end)
			rawset(_G, "UnitCastingInfo", function() return "Dangerous Cast", "", 0, 0, 2000, false, nil, false end)
			rawset(_G, "UnitChannelInfo", function() return nil end)
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_DISABLED()
			Mock.inCombat = true
			Mock.frameEvent("PLAYER_REGEN_DISABLED")
			Mock.advance(0.2)
			Mock.runTimers(0)
			Mock.deliver(ns.Moments:Frame(), "UNIT_SPELLCAST_START", "target")
			Mock.advance(0.2)
			Mock.runTimers(0)
			if slot.state ~= "dark" or ns.Moments.selected == slot then
				fail(scenario, "a card with no macro lit for a cast, so its click would do nothing: " .. tostring(slot.state))
			end
			if not slot.cover:IsShown() then fail(scenario, "a card with no macro has no cover over it") end
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_ENABLED()
		end)
		Mock.inCombat = false
		rawset(_G, "UnitCanAttack", savedAttack)
		rawset(_G, "UnitCastingInfo", savedCast)
		rawset(_G, "UnitChannelInfo", savedChannel)
		Mock.reset()
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	Mock.reset()
end

do
	-- A level cannot change in a fight, so a card on another card or on the buff
	-- prompt leaves a click dead for the whole fight. Out of a fight every card is
	-- put where it shares nothing: a card dropped onto another or onto the buff
	-- prompt lands just clear of it and is kept there (the pull never moves a
	-- card the player placed); a row growing over the buff prompt takes the row's
	-- next free place (the trail says both); a row too long for the screen goes
	-- on in a line above, not off the edge.
	local scenario = "combat-actions: no card sits on another card or on the buff prompt, or off the screen"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true, [72] = true }
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local savedHeight, savedCenter = UIParent.GetHeight, nil
		local ok, err = pcall(function()
			ns.Guard("probe combat actions", ns.ProbeCapabilities)
			local pummel = ns.caps.moments.byKey["combat-interrupt-pummel"]
			local bash = ns.caps.moments.byKey["combat-interrupt-shield-bash"]
			if not (pummel and bash) then fail(scenario, "both interrupts were not learned") return end
			local m = ns.db.profile.moments
			m[pummel.row.key], m[bash.row.key] = true, true
			m.promptX, m.promptY, m.cardSize = nil, nil, 100
			local prompt = ns.Prompt:GetButton()
			savedCenter = prompt.GetCenter
			prompt._width, prompt._height = 220, 44
			ns.Moments:Refresh()
			local a, b = ns.Moments:Button(pummel.row.slot), ns.Moments:Button(bash.row.slot)
			local at = ns.Moments.Anchor()
			local W, H = ns.Moments.CardSize(ns.db.profile.prompt)
			-- Where a card's centre sits, from the buff prompt's.
			local function centre(button)
				local p = button.points[#button.points]
				if p[2] == prompt or p[2] == ns.PromptMove.Anchor() then return p[4], p[5] end
				local q = at.points[#at.points]
				return q[4] + p[4], q[5] + p[5]
			end
			local function shares(x1, y1, x2, y2, w2, h2)
				return math.abs(x1 - x2) < (W + w2) / 2 and math.abs(y1 - y2) < (H + h2) / 2
			end
			local function trailed(text)
				for _, line in ipairs(ns.addon.db.char.trail or {}) do
					if tostring(line.text):find(text, 1, true) then return true end
				end
				return false
			end
			-- Each where I drag it: every card has its own handle; one dropped on the
			-- other, or on the buff prompt, lands just clear of it, and that is kept.
			m.layout, m.places = "row", nil
			-- Dropped where let go: the snap has its own file (combat-placement.lua).
			m.moveSnap = false
			prompt.GetCenter = function() return 683, 300 end
			UIParent.GetHeight = function() return 768 end
			if not ns.Moments.Preview(true, true) then fail(scenario, "SKIPPED -- the preview would not show") return end
			local sa, sb = ns.Moments:Slot(pummel.row.slot), ns.Moments:Slot(bash.row.slot)
			local function drop(slot, x, y)
				local handle = slot.handle
				if not (handle and handle:IsShown() and handle:IsMouseEnabled()) then
					fail(scenario, slot.row.key .. " has no handle of its own to drag")
					return
				end
				handle.GetCenter = function() return 683 + x, 300 + y end
				handle:GetScript("OnDragStart")(handle)
				handle:GetScript("OnDragStop")(handle)
			end
			drop(sa, 400, 200)
			local kept = m.places and m.places[pummel.row.key]
			if not (kept and kept.x == 400 and kept.y == 200) then fail(scenario, "a card dropped in a clear place was not kept there") end
			drop(sb, 410, 205)
			local ax, ay = centre(a)
			local bx, by = centre(b)
			local saved = m.places[bash.row.key]
			if not (ax == 400 and ay == 200) then fail(scenario, "dropping one card moved the other") end
			if shares(ax, ay, bx, by, W, H) then
				fail(scenario, "a card dropped onto another stays on it, where one of them can never be clicked in a fight")
			elseif not (saved and saved.x == bx and saved.y == by) then
				fail(scenario, "the place a dropped card was put just clear at is not the one kept")
			elseif math.abs(bx - 410) + math.abs(by - 205) > H + 12 then
				fail(scenario, ("a card dropped on another went far off, not just clear of it: %s, %s"):format(bx, by))
			end
			if not trailed("Moved just clear of") then fail(scenario, "a card put clear of another says nothing on the trail") end
			drop(sa, 0, 0)
			ax, ay = centre(a)
			if shares(ax, ay, 0, 0, 220, 44) then
				fail(scenario, "a card dropped onto the buff prompt stays under it, where the buff prompt takes its click")
			end
			ns.Moments.EndPreview()
			-- The pull never moves a card the player placed: what is saved is where it sits.
			m.places = { [pummel.row.key] = { x = 400, y = 200 }, [bash.row.key] = { x = -300, y = 150 } }
			ns.Moments.Place(ns.db.profile.prompt)
			ax, ay = centre(a)
			bx, by = centre(b)
			if not (ax == 400 and ay == 200 and bx == -300 and by == 150) then
				fail(scenario, "a card the player placed was moved from where they put it")
			end
			-- A card never dragged goes round one that was, not under it.
			m.places = { [pummel.row.key] = { x = 0, y = select(5, unpack(at.points[#at.points])) } }
			ns.Moments.Place(ns.db.profile.prompt)
			ax, ay = centre(a)
			bx, by = centre(b)
			if shares(ax, ay, bx, by, W, H) then
				fail(scenario, "a card never dragged sits under one the player placed on its spot")
			end
			prompt.GetCenter = savedCenter
			-- A row growing down from above the buff prompt grows over it.
			m.layout, m.places, m.grow = "row", nil, "down"
			ns.Moments.Place(ns.db.profile.prompt)
			ax, ay = centre(a)
			bx, by = centre(b)
			if shares(ax, ay, 0, 0, 220, 44) or shares(bx, by, 0, 0, 220, 44) then
				fail(scenario, "a row growing over the buff prompt leaves a card under it")
			end
			if shares(ax, ay, bx, by, W, H) then fail(scenario, "a row moved off the buff prompt put two cards together") end
			if not trailed("placed in the row's next free place, off the buff prompt") then
				fail(scenario, "a row card moved off the buff prompt says nothing on the trail")
			end
			-- Cards too wide for two on a line: the second goes on in a line above, on the screen.
			m.grow, m.cardSize = "right", 400
			W, H = ns.Moments.CardSize(ns.db.profile.prompt)
			prompt.GetCenter = function() return 683, 200 end
			UIParent.GetHeight = function() return 768 end
			ns.Moments.Place(ns.db.profile.prompt)
			local sw = UIParent:GetWidth()
			for _, button in ipairs({ a, b }) do
				local x = centre(button) + 683
				if x - W / 2 < 0 or x + W / 2 > sw then
					fail(scenario, ("a card sits off the edge of the screen, where nobody can click it (%d to %d of %d)"):format(
						x - W / 2, x + W / 2, sw))
				end
			end
			ax, ay = centre(a)
			bx, by = centre(b)
			if shares(ax, ay, bx, by, W, H) then fail(scenario, "a second line put two cards together") end
			prompt.GetCenter = savedCenter
			m.cardSize, m.layout = nil, "row"
		end)
		UIParent.GetHeight = savedHeight
		Mock.reset()
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	Mock.reset()
end

do
	-- The owner's mage, nine actions on at 135% (cards about 297 by 59): the row ran
	-- off the right edge of the screen and the cards past it could never be clicked.
	-- A line now ends before the screen's edge and the next goes on above it, away
	-- from the buff prompt; Cards per line makes a grid of its own; the preview
	-- shows the same grid; and no card shares any of the screen with another.
	local scenario = "combat-actions: nine cards wrap into lines that stay on the screen, and Cards per line makes the grid"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "MAGE"
	Mock.knownSpells = {}
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local savedHeight, savedWidth = UIParent.GetHeight, Mock.screenWidth
		local prompt = ns.Prompt:GetButton()
		local savedCenter = prompt.GetCenter
		local ok, err = pcall(function()
			for _, row in ipairs(ns.MOMENTS.MAGE or {}) do
				for _, id in ipairs(row.ranks or {}) do Mock.knownSpells[id] = true end
				for _, id in ipairs(row.makes or {}) do Mock.knownSpells[id] = true end
			end
			-- A name of its own for every spell, so no two rows collapse into one.
			local savedName = ns.SpellNameFor
			ns.SpellNameFor = function(id) return "Spell " .. tostring(id) end
			ns.Guard("probe combat actions", ns.ProbeCapabilities)
			ns.SpellNameFor = savedName
			local m = ns.db.profile.moments
			local on = 0
			for _, entry in ipairs(ns.caps.moments and ns.caps.moments.list or {}) do
				if on < 9 and not entry.row.calm then
					m[entry.row.key] = true
					on = on + 1
				end
			end
			if on < 9 then
				local keys = {}
				for _, entry in ipairs(ns.caps.moments and ns.caps.moments.list or {}) do keys[#keys + 1] = entry.row.key end
				local all = {}
				for _, row in ipairs(ns.MOMENTS.MAGE or {}) do all[#all + 1] = row.key end
				fail(scenario, "SKIPPED -- only " .. on .. " mage actions were learned: " .. table.concat(keys, " ")
					.. " of " .. table.concat(all, " "))
				return
			end
			m.cardSize, m.layout, m.grow, m.perLine, m.promptX, m.promptY = 135, "row", "right", 0, nil, nil
			prompt._width, prompt._height = 220, 44
			-- A narrow screen, the buff prompt in its middle.
			local screen = { w = 1024, cx = 512 }
			Mock.screenWidth = screen.w
			prompt.GetCenter = function() return screen.cx, 200 end
			UIParent.GetHeight = function() return 768 end
			ns.Moments:Refresh()
			local at = ns.Moments.Anchor()
			local W, CH = ns.Moments.CardSize(ns.db.profile.prompt)
			local function cards()
				local list = {}
				for n = 1, 64 do
					local slot = ns.Moments:Slot(n)
					if slot and slot.armed then
						local p = slot.button.points[#slot.button.points]
						local x, y = p[4], p[5]
						if p[2] ~= prompt then
							local q = at.points[#at.points]
							x, y = x + q[4], y + q[5]
						end
						list[#list + 1] = { key = slot.row.key, x = x, y = y, p = p }
					end
				end
				return list
			end
			local function check(list, what)
				for i, c in ipairs(list) do
					local sx, sy = c.x + screen.cx, c.y + 200
					if sx - W / 2 < 0 or sx + W / 2 > screen.w or sy - CH / 2 < 0 or sy + CH / 2 > 768 then
						fail(scenario, ("%s: %s sits off the screen, where nobody can click it (%d, %d)"):format(what, c.key, sx, sy))
					end
					if math.abs(c.x) < 110 + W / 2 and math.abs(c.y) < 22 + CH / 2 then
						fail(scenario, what .. ": " .. c.key .. " sits on the buff prompt")
					end
					for j = i + 1, #list do
						local d = list[j]
						if math.abs(c.x - d.x) < W and math.abs(c.y - d.y) < CH then
							fail(scenario, ("%s: %s and %s share the screen, so one can never be clicked"):format(what, c.key, d.key))
						end
					end
				end
			end
			local list = cards()
			if #list ~= 9 then fail(scenario, "nine actions on, " .. #list .. " cards placed") end
			check(list, "as many as fit")
			local placed = ns.Moments.placed
			if not (placed and placed.cols == 2 and placed.perCol == 5) then
				fail(scenario, ("on a 1024 wide screen the grid is not two a line in five lines: %s by %s"):format(
					tostring(placed and placed.cols), tostring(placed and placed.perCol)))
			end
			-- Cards per line: three lines of three, on a screen that holds five a line.
			screen.w, screen.cx = 1920, 400
			Mock.screenWidth = screen.w
			m.perLine = 3
			ns.Moments.Place(ns.db.profile.prompt)
			list = cards()
			check(list, "three per line")
			local lines = {}
			for _, c in ipairs(list) do lines[c.y] = (lines[c.y] or 0) + 1 end
			local count = 0
			for _, k in pairs(lines) do
				count = count + 1
				if k ~= 3 then fail(scenario, "Cards per line 3 put " .. k .. " cards on a line") end
			end
			if count ~= 3 then fail(scenario, "Cards per line 3 made " .. count .. " lines, not three") end
			placed = ns.Moments.placed
			if not (placed.cols == 3 and placed.perCol == 3) then
				fail(scenario, "the grid reported is not three by three: " .. tostring(placed.cols) .. " by " .. tostring(placed.perCol))
			end
			-- Wider than the screen holds: the screen wins.
			m.perLine = 8
			ns.Moments.Place(ns.db.profile.prompt)
			check(cards(), "eight per line asked")
			if ns.Moments.placed.cols ~= 5 then
				fail(scenario, "Cards per line 8 on a screen that holds five: " .. tostring(ns.Moments.placed.cols) .. " a line")
			end
			-- The preview shows the same grid as the fight will.
			m.perLine = 3
			ns.Moments.Place(ns.db.profile.prompt)
			local before = {}
			for _, c in ipairs(cards()) do before[c.key] = c.x .. "," .. c.y end
			if not ns.Moments.Preview(true, true) then fail(scenario, "SKIPPED -- the preview would not show") return end
			for _, c in ipairs(cards()) do
				if before[c.key] ~= c.x .. "," .. c.y then fail(scenario, "the preview shows " .. c.key .. " somewhere else") end
			end
			if not (ns.Moments.placed.cols == 3 and ns.Moments.placed.perCol == 3) then
				fail(scenario, "the preview does not report the same grid")
			end
			ns.Moments.EndPreview()
			-- The control: on the Combat page beside how the cards are placed, reset with the page.
			local opt = H.findOption(ns.optionsTable, "combatActionPerLine")
			if not (opt and opt.type == "range" and opt.min == 0) then fail(scenario, "no Cards per line control from 0") end
			local beside = false
			for _, section in ipairs(ns.WindowLayout.pages.combat.sections) do
				if section.key == "combat.start" then
					for _, item in ipairs(section.items) do
						if type(item) == "table" and item[1] == "appearance.combatActionPerLine" then beside = true end
					end
				end
			end
			if not beside then fail(scenario, "Cards per line is not beside How the cards are placed") end
			if ns.defaults.profile.moments.perLine ~= 0 then fail(scenario, "Cards per line is not as many as fit by default") end
		end)
		prompt.GetCenter = savedCenter
		UIParent.GetHeight = savedHeight
		Mock.screenWidth = savedWidth
		Mock.reset()
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	Mock.reset()
end

do
	-- A player's report (1.15.5): with no clear place anywhere for a card, the
	-- card takes the row's own spot and the cards after it go on, with no error.
	local scenario = "combat-actions: with no clear place on the screen the cards are still placed"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "MAGE"
	Mock.knownSpells = {}
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local savedHeight, savedWidth = UIParent.GetHeight, Mock.screenWidth
		local prompt = ns.Prompt:GetButton()
		local savedCenter = prompt.GetCenter
		local ok, err = pcall(function()
			for _, row in ipairs(ns.MOMENTS.MAGE or {}) do
				for _, id in ipairs(row.ranks or {}) do Mock.knownSpells[id] = true end
				for _, id in ipairs(row.makes or {}) do Mock.knownSpells[id] = true end
			end
			local savedName = ns.SpellNameFor
			ns.SpellNameFor = function(id) return "Spell " .. tostring(id) end
			ns.Guard("probe combat actions", ns.ProbeCapabilities)
			ns.SpellNameFor = savedName
			local m = ns.db.profile.moments
			local on = 0
			for _, entry in ipairs(ns.caps.moments and ns.caps.moments.list or {}) do
				if on < 6 and not entry.row.calm then
					m[entry.row.key] = true
					on = on + 1
				end
			end
			if on < 3 then fail(scenario, "SKIPPED -- only " .. on .. " mage actions were learned") return end
			m.cardSize, m.layout, m.grow, m.perLine, m.promptX, m.promptY = 135, "row", "right", 0, nil, nil
			prompt._width, prompt._height = 220, 44
			-- A screen hardly bigger than the buff prompt: no card fits clear of it.
			Mock.screenWidth = 240
			prompt.GetCenter = function() return 120, 40 end
			UIParent.GetHeight = function() return 80 end
			ns.errors = {}
			ns.Moments:Refresh()
			ns.Moments.Place(ns.db.profile.prompt)
			for _, e in ipairs(ns.errors or {}) do
				fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
			end
			local placed = 0
			for n = 1, 64 do
				local slot = ns.Moments:Slot(n)
				if slot and slot.armed and slot.button.points and #slot.button.points > 0 then placed = placed + 1 end
			end
			if placed < on then fail(scenario, placed .. " of " .. on .. " cards were placed") end
		end)
		prompt.GetCenter = savedCenter
		UIParent.GetHeight = savedHeight
		Mock.screenWidth = savedWidth
		Mock.reset()
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	Mock.reset()
end
