-- The Neon look of the combat cards (Modules/Combat/MomentsCard.lua, DressNeon;
-- Moments.lua's CardSize; the two controls in Modules/Combat/Options.lua): a square
-- card, the spell's icon in a painted red neon frame drawn with ADD blending, its
-- name and reason beside the square only with moments.neonText, a glow that pulses
-- only while the card is lit with the alert on, and nothing written on a secure
-- button in a fight.
--
-- Every scenario name starts with "combat-neon:" so the mutations in
-- tests/mutations/combat-neon.py can name the one that has to catch them.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive

local PUMMEL, BASH = "combat-interrupt-pummel", "combat-interrupt-shield-bash"

-- Two warrior cards in a row, the buff prompt's centre at 600, 100 on a screen of 2000 x 800.
local function ready(scenario, look)
	Mock.reset()
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true, [72] = true }
	Mock.screenWidth, Mock.screenHeight = 2000, 800
	local ns = load(scenario)
	if not ns then return nil end
	drive(scenario, ns)
	ns.Guard("probe combat actions", ns.ProbeCapabilities)
	local pummel, bash = ns.caps.moments.byKey[PUMMEL], ns.caps.moments.byKey[BASH]
	if not (pummel and bash) then fail(scenario, "SKIPPED -- both interrupts were not learned") return nil end
	local m = ns.db.profile.moments
	m[PUMMEL], m[BASH] = true, true
	m.layout, m.grow, m.perLine, m.cardSize, m.look = "row", "right", 0, 135, look or "neon"
	m.places, m.promptX, m.promptY = nil, nil, nil
	local prompt = ns.Prompt:GetButton()
	prompt.GetCenter = function() return 600, 100 end
	ns.Moments:Refresh()
	return ns, ns.Moments:Slot(pummel.row.slot), ns.Moments:Slot(bash.row.slot), prompt
end

-- The mock's textures and animation groups keep nothing: a card's frame, pulse and fade
-- are made to remember what they were told, then the card is dressed again.
local function spy(slot)
	local shot, pulse, fade = slot.card.shot, slot.neonPulse, slot.neonFade
	shot.SetTexture = function(self, file) self._file = file end
	shot.SetBlendMode = function(self, mode) self._blend = mode end
	pulse.Play = function(self) self._playing = true end
	pulse.Stop = function(self) self._playing = false end
	pulse.IsPlaying = function(self) return self._playing == true end
	fade.SetToAlpha = function(self, v) self._to = v end
	fade.SetDuration = function(self, v) self._duration = v end
	slot.dressSig = nil
end

-- The height the size slider gives a card.
local function sliderHeight(ns)
	local p, m = ns.db.profile.prompt, ns.db.profile.moments
	return math.max(24, math.floor((tonumber(p.height) or 44) * m.cardSize / 100 * (tonumber(p.scale) or 1) + 0.5))
end

do
	local scenario = "combat-neon: the card is a square of the slider's height, its button the square's size"
	local ns, a, b = ready(scenario)
	if ns then
		local h = sliderHeight(ns)
		for _, slot in ipairs({ a, b }) do
			if not (slot.cardW == h and slot.cardH == h) then
				fail(scenario, ("the card is %s x %s, not a square of %d"):format(tostring(slot.cardW), tostring(slot.cardH), h))
			end
			if not (slot.button:GetWidth() == h and slot.button:GetHeight() == h) then
				fail(scenario, ("the secure button is %s x %s, not the square's %d"):format(
					tostring(slot.button:GetWidth()), tostring(slot.button:GetHeight()), h))
			end
		end
		local w, ch = ns.Moments.CardSize(ns.db.profile.prompt)
		if not (w == h and ch == h) then fail(scenario, "CardSize is not the square: " .. tostring(w) .. " x " .. tostring(ch)) end
		ns.db.profile.moments.look = "same"
		ns.Moments:Refresh()
		w = ns.Moments.CardSize(ns.db.profile.prompt)
		if w == h then fail(scenario, "the card stayed square with the look off") end
	end
	Mock.reset()
end

do
	local scenario = "combat-neon: the painted frame is the neon texture, ADD blended, larger than the square"
	local ns, a = ready(scenario)
	if ns then
		local h = sliderHeight(ns)
		spy(a)
		ns.Moments:Refresh()
		local shot = a.card.shot
		if type(shot._file) ~= "string" or not shot._file:find("Card_neon", 1, true) then
			fail(scenario, "the frame's picture is not the neon texture: " .. tostring(shot._file))
		end
		if shot._blend ~= "ADD" then fail(scenario, "the frame is not ADD blended: " .. tostring(shot._blend)) end
		local tl, br = shot.points[1], shot.points[2]
		if not (tl and br and tl[4] < 0 and tl[5] > 0 and br[4] > h and br[5] < -h) then
			fail(scenario, "the frame does not reach past the square on every side")
		end
		local at = a.card.at
		if not (at and at.l == 0 and at.t == 0 and at.b == 1 and math.abs(at.r * a.cardW - h) < 0.01) then
			fail(scenario, "the icon does not fill the square")
		end
		ns.db.profile.moments.look = "frost"
		ns.Moments:Refresh()
		if a.card.shot._blend == "ADD" then fail(scenario, "another look kept the frame's ADD blend") end
		if tostring(a.card.shot._file):find("Card_neon", 1, true) then fail(scenario, "another look kept the neon picture") end
	end
	Mock.reset()
end

do
	local scenario = "combat-neon: the name and reason sit beside the square only with the toggle"
	local ns, a = ready(scenario)
	if ns then
		local h = sliderHeight(ns)
		if a.card.lines.name:IsShown() or a.card.lines.reason:IsShown() then
			fail(scenario, "words are shown beside the square with the toggle off")
		end
		ns.db.profile.moments.neonText = true
		ns.Moments:Refresh()
		if not (a.card.lines.name:IsShown() and a.card.lines.reason:IsShown()) then
			fail(scenario, "no words beside the square with the toggle on")
		end
		if not (a.cardH == h and a.cardW > h and a.button:GetWidth() == a.cardW) then
			fail(scenario, "the card is not the square and its words: " .. tostring(a.cardW) .. " x " .. tostring(a.cardH))
		end
		ns.db.profile.moments.neonText = false
		ns.Moments:Refresh()
		if a.card.lines.name:IsShown() or a.cardW ~= h then fail(scenario, "the words stayed after the toggle went off") end
	end
	Mock.reset()
end

do
	local scenario = "combat-neon: the row's spacing uses the square's width, with the words and without"
	local ns, a, b = ready(scenario)
	if ns then
		local function gap()
			local ax = a.button.points[#a.button.points][4]
			local bx = b.button.points[#b.button.points][4]
			return math.abs(ax - bx)
		end
		local h = sliderHeight(ns)
		local d = gap()
		if d < h then fail(scenario, ("two square cards overlap: %d apart, %d wide"):format(d, h)) end
		if d > h + 40 then fail(scenario, ("two square cards sit %d apart, far past their %d width"):format(d, h)) end
		if ns.Moments.placed.w ~= h or ns.Moments.placed.h ~= h then fail(scenario, "the placement does not report the square") end
		ns.db.profile.moments.neonText = true
		ns.Moments:Refresh()
		local w = a.cardW
		d = gap()
		if d < w then fail(scenario, ("two cards with words overlap: %d apart, %d wide"):format(d, w)) end
		if d > w + 40 then fail(scenario, ("two cards with words sit %d apart, past their %d width"):format(d, w)) end
		-- Cards per line: two to a line, the second line below the first, a card's height apart.
		ns.db.profile.moments.neonText = false
		ns.db.profile.moments.perLine = 1
		ns.Moments:Refresh()
		local ay, by = a.button.points[#a.button.points][5], b.button.points[#b.button.points][5]
		if math.abs(ay - by) < h then fail(scenario, "one card per line put the cards less than a square apart") end
		if math.abs(a.button.points[#a.button.points][4] - b.button.points[#b.button.points][4]) > 0.5 then
			fail(scenario, "one card per line did not stack the squares")
		end
	end
	Mock.reset()
end

do
	local scenario = "combat-neon: the controls, Neon a look of the gallery and the name toggle only for Neon"
	local ns = ready(scenario, "same")
	if ns then
		local gallery = H.findOption(ns.optionsTable, "combatActionLook")
		local text = H.findOption(ns.optionsTable, "combatActionNeonText")
		if H.findOption(ns.optionsTable, "combatActionNeon") then fail(scenario, "Neon is still a switch of its own") end
		if not (gallery and text) then
			fail(scenario, "the Combat page has no look gallery or no name toggle")
		else
			if type(text.desc) ~= "string" or text.desc == "" then fail(scenario, "the name toggle has no tooltip") end
			local m = ns.db.profile.moments
			if not text.hidden() then fail(scenario, "the name toggle shows with the look the Manners prompt's") end
			-- Neon is on a shelf of its own, Alarm, in the combat prompt's gallery only.
			local Looks = ns.Looks
			if not (gallery.values.neon and select(2, ns.Looks.Choices(true))) then fail(scenario, "Neon is not in the gallery") end
			local _, sorting = Looks.Choices(true)
			local found
			for _, key in ipairs(sorting) do if key == "neon" then found = true end end
			if not found then fail(scenario, "the combat prompt's gallery does not list Neon") end
			if Looks.Category("neon") ~= "alarm" then fail(scenario, "Neon is not on the Alarm shelf: " .. tostring(Looks.Category("neon"))) end
			local _, plain = Looks.Choices()
			for _, key in ipairs(plain) do if key == "neon" then fail(scenario, "the Manners prompt's gallery lists Neon") end end
			if Looks.Allowed().neon then fail(scenario, "the Manners prompt could wear Neon") end
			m.look = "frost"
			gallery.set(nil, "neon")
			if m.look ~= "neon" or gallery.get() ~= "neon" then fail(scenario, "choosing Neon in the gallery did not set the look") end
			if gallery.hidden() then fail(scenario, "the gallery went away with Neon chosen") end
			if text.hidden() then fail(scenario, "the name toggle is hidden with Neon chosen") end
			text.set(nil, true)
			if m.neonText ~= true or not text.get() then fail(scenario, "the name toggle did not set neonText") end
			gallery.set(nil, "frost")
			if m.look ~= "frost" then fail(scenario, "another look did not replace Neon") end
			if not text.hidden() then fail(scenario, "the name toggle shows with another look") end
			local title, line = ns.Looks.Card("neon")
			if title ~= "Neon" or (line or "") == "" then fail(scenario, "the Neon card has no name or line") end
			-- The window's gallery has its card, on the Alarm shelf's tab.
			ns.OpenOptions("combat", true)
			local UI = ns.WindowUI
			UI.Reveal("appearance.combatActionLook")
			local gallery = UI.RowFor("appearance.combatActionLook")
			local card
			for _, c in ipairs(gallery and gallery.cards or {}) do
				if c.key == "neon" then card = c end
			end
			if not card then
				fail(scenario, "the combat prompt's gallery has no Neon card")
			elseif card.category ~= "alarm" then
				fail(scenario, "the Neon card is on the " .. tostring(card.category) .. " shelf")
			end
			if gallery and not (gallery.tabs.alarm and gallery.tabs.alarm.shown) then fail(scenario, "no Alarm tab over the cards") end
			ns.CloseOptions()
			-- Tried under the pointer, Neon is shown square, then put away.
			ns.Moments.TryLook("neon")
			local w, h = ns.Moments.CardSize(ns.db.profile.prompt)
			if w ~= h and w ~= ns.MomentCard.NeonWidth(h) then fail(scenario, "Neon tried is not shown as the neon card") end
			ns.Moments.TryLook(nil)
			local want = { ["appearance.combatActionNeonText"] = true }
			for _, section in ipairs(ns.WindowLayout.pages.combat.sections) do
				if section.key == "combat.look" then
					for _, item in ipairs(section.items) do
						local path = type(item) == "table" and item[1] or item
						want[path] = nil
						if path == "appearance.combatActionNeon" then fail(scenario, "Look and alerts still places the Neon switch") end
					end
				end
			end
			if next(want) then fail(scenario, "Look and alerts does not place " .. tostring(next(want))) end
		end
	end
	Mock.reset()
end

do
	local scenario = "combat-neon: an unknown look still falls back to the Manners look, Neon stays"
	local ns = ready(scenario, "no-such-look")
	if ns then
		local m = ns.db.profile.moments
		ns.addon:RefreshConfig("OnProfileChanged")
		if m.look ~= "same" then fail(scenario, "an unknown look was kept: " .. tostring(m.look)) end
		m.look = "neon"
		ns.addon:RefreshConfig("OnProfileChanged")
		if m.look ~= "neon" then fail(scenario, "Neon was reset: " .. tostring(m.look)) end
		if ns.Looks.Allowed().neon then fail(scenario, "Neon is a look of the buff prompt") end
		if m.neonText ~= false then fail(scenario, "the name toggle does not default off: " .. tostring(m.neonText)) end
		m.neonText = "yes"
		ns.addon:RefreshConfig("OnProfileChanged")
		if m.neonText ~= false then fail(scenario, "a bad neonText was kept") end
	end
	Mock.reset()
end

do
	local scenario = "combat-neon: the glow pulses only while the card is lit with the alert on, and a fight writes nothing"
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
			local entry = ns.caps.moments and ns.caps.moments.byKey[PUMMEL]
			if not entry then fail(scenario, "Pummel was not learned") return end
			local m = ns.db.profile.moments
			m[PUMMEL], m.look, m.alert = true, "neon", "pulse"
			ns.Guard("combat action", ns.Moments.Refresh, ns.Moments)
			local button = ns.Moments:Button(entry.row.slot)
			local slot = ns.Moments:Slot(entry.row.slot)
			if not (button and slot) then fail(scenario, "Pummel made no button") return end
			slot.inner.SetAlphaFromBoolean = function(self, value, off, on)
				self._hiddenAlpha = (value == Mock.SECRET and off) or on
				return self
			end
			ns.Sense.Probe(slot.inner)
			spy(slot)
			ns.Guard("combat action", ns.Moments.Refresh, ns.Moments)
			Mock.protect(button)
			Mock.protectedCalls = {}
			Mock.eventSink = ns.addon
			local casting = false
			rawset(_G, "UnitCanAttack", function() return true end)
			rawset(_G, "UnitCastingInfo", function()
				if casting then return "Dangerous Cast", "", 0, 0, 2000, false, nil, Mock.SECRET end
			end)
			rawset(_G, "UnitChannelInfo", function() return nil end)
			local look = ns.Moments:Look(entry.row.slot)
			if look.neonPulse:IsPlaying() then fail(scenario, "the glow pulses on a dark card") end
			if math.abs(look.neon:GetAlpha() - 0.45) > 0.001 then
				fail(scenario, "a dark card's frame is not dim: " .. tostring(look.neon:GetAlpha()))
			end
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_DISABLED()
			Mock.inCombat = true
			Mock.frameEvent("PLAYER_REGEN_DISABLED")
			Mock.advance(0.2)
			Mock.runTimers(0)
			Mock.timers = {}
			casting = true
			Mock.deliver(ns.Moments:Frame(), "UNIT_SPELLCAST_START", "target")
			Mock.advance(0.2)
			if slot.state ~= "lit" then fail(scenario, "Pummel did not light: " .. tostring(slot.why)) return end
			if not look.neonPulse:IsPlaying() then fail(scenario, "the glow does not pulse on a lit card") end
			if look.neon:GetAlpha() < 0.549 then fail(scenario, "the glow started below the pulse's low end") end
			local fade = slot.neonFade
			local low, dur = fade._to, fade._duration
			if math.abs(low - 0.55) > 0.001 or math.abs(dur * 2 - 1.2) > 0.001 then
				fail(scenario, ("the pulse is %s to 1 over a %s s cycle, not 0.55 to 1 over 1.2"):format(tostring(low), tostring(dur * 2)))
			end
			if slot.pulse:IsPlaying() or slot.flare:IsShown() then fail(scenario, "the card's own flare ran under Neon") end
			if #Mock.protectedCalls > 0 then
				fail(scenario, "combat changed protected attributes: " .. table.concat(Mock.protectedCalls, ", "))
			end
			-- The cast ends: dark again, still and dim.
			casting = false
			Mock.deliver(ns.Moments:Frame(), "UNIT_SPELLCAST_STOP", "target")
			Mock.advance(0.5)
			if slot.state == "lit" then fail(scenario, "Pummel stayed lit after the cast") return end
			if look.neonPulse:IsPlaying() then fail(scenario, "the glow kept pulsing on a card gone dark") end
			-- Lit again with the alert off: the frame is steady, nothing loops.
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_ENABLED()
			Mock.inCombat = false
			m.alert = "none"
			ns.Guard("combat action", ns.Moments.Refresh, ns.Moments)
			Mock.inCombat = false
			ns.addon:PLAYER_REGEN_DISABLED()
			Mock.inCombat = true
			Mock.frameEvent("PLAYER_REGEN_DISABLED")
			Mock.advance(0.2)
			Mock.runTimers(0)
			Mock.timers = {}
			casting = true
			Mock.deliver(ns.Moments:Frame(), "UNIT_SPELLCAST_START", "target")
			Mock.advance(0.2)
			if slot.state ~= "lit" then fail(scenario, "Pummel did not light with the alert off") return end
			if look.neonPulse:IsPlaying() then fail(scenario, "the glow pulses with the alert off") end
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
	local scenario = "combat-neon: the PREVIEW tag sits on the icon square, also with the words beside it"
	local ns, a = ready(scenario)
	if ns then
		ns.db.profile.moments.neonText = true
		ns.Moments.Preview(true)
		local point = a.tag.points[#a.tag.points]
		if not (point and point[1] == "TOPRIGHT" and point[3] == "TOPLEFT") then
			fail(scenario, "the tag is not pinned to the icon square on a neon card with words: "
				.. tostring(point and point[1]) .. " of " .. tostring(point and point[3]))
		end
		ns.Moments.EndPreview()
		-- Another look gives it back its place at the card's right.
		ns.db.profile.moments.look = "frost"
		ns.Moments:Refresh()
		ns.Moments.Preview(true)
		point = a.tag.points[#a.tag.points]
		if not (point and point[1] == "TOPRIGHT" and point[3] == "TOPRIGHT") then
			fail(scenario, "the tag did not go back to the card's right with another look")
		end
		ns.Moments.EndPreview()
	end
	Mock.reset()
end
