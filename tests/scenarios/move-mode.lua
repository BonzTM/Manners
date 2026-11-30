-- The one move mode (Prompt/Move.lua's PromptMove.Begin, Modules/Combat/Placement.lua,
-- Modules/MyBuffs/Supplies.lua): every Move control opens the same mode, where the buff
-- prompt, each combat card, the break-free and cure buttons and the consumables button
-- are outlined and named and each is moved alone, nothing locks on a mouse release,
-- Done and Escape lock everything and bring the options window back on the page it was
-- opened from, and a fight's start ends it cleanly.
--
-- Every scenario name starts with "move-mode:" so the mutations in
-- tests/mutations/move-mode.py can name the one that has to catch them.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive

-- Two warrior cards, the buff prompt at 1000 + p.x, 400 + p.y once it sits on CENTER.
local function ready(scenario, opts)
	opts = opts or {}
	Mock.reset()
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true, [72] = true }
	if opts.forsaken then
		Mock.playerRace = "Scourge"
		Mock.knownSpells[7744] = true
	end
	Mock.screenWidth, Mock.screenHeight = 2000, 800
	local ns = load(scenario)
	if not ns then return nil end
	if opts.forsaken then ns.defaults.profile.prompt.breakFree = true end
	drive(scenario, ns)
	ns.Guard("probe combat actions", ns.ProbeCapabilities)
	local pummel, bash = ns.caps.moments.byKey["combat-interrupt-pummel"], ns.caps.moments.byKey["combat-interrupt-shield-bash"]
	if not (pummel and bash) then fail(scenario, "SKIPPED -- both interrupts were not learned") return nil end
	local m = ns.db.profile.moments
	m[pummel.row.key], m[bash.row.key] = true, true
	m.layout, m.places, m.promptX, m.promptY = "row", nil, nil, nil
	m.moveSnap, m.moveGrid = false, true
	local prompt, p = ns.Prompt:GetButton(), ns.db.profile.prompt
	prompt.GetCenter = function()
		if p.point == "CENTER" and p.relPoint == "CENTER" then return 1000 + p.x, 400 + p.y end
		return 600, 100
	end
	ns.Moments:Refresh()
	return ns, ns.Moments:Slot(pummel.row.slot), ns.Moments:Slot(bash.row.slot), p, prompt
end

local function done()
	rawset(_G, "GetCursorPosition", nil)
	Mock.modifiers = {}
	Mock.inCombat = false
	Mock.reset()
end

-- Where a card sits on the screen: the buff prompt's centre and the card's place from it.
local function onScreen(ns, slot)
	local cx, cy = ns.Moments.PromptCentre()
	return cx + slot.placedAt[1], cy + slot.placedAt[2]
end

do
	local scenario = "move-mode: dragging the buff prompt moves none of the combat cards"
	local ns, a, b, p, prompt = ready(scenario)
	if ns then
		ns.PromptMove.Begin()
		if not ns.PromptMove.Active() then fail(scenario, "Begin opened no move mode") end
		local ax, ay = onScreen(ns, a)
		local bx, by = onScreen(ns, b)
		local h = ns.PromptMove.Handle()
		-- The prompt moved 120 points right (a row start just above it stays clear of it),
		-- let go: kept, never locked.
		ns.Mover.Nudge(h, 120, 0)
		local ax2, ay2 = onScreen(ns, a)
		local bx2, by2 = onScreen(ns, b)
		if math.abs(ax2 - ax) > 0.01 or math.abs(ay2 - ay) > 0.01 or math.abs(bx2 - bx) > 0.01 or math.abs(by2 - by) > 0.01 then
			fail(scenario, ("a card moved with the prompt: %s, %s -> %s, %s"):format(ax, ay, ax2, ay2))
		end
		if p.x ~= -280 or p.y ~= -300 then fail(scenario, "the prompt was not moved: " .. tostring(p.x) .. ", " .. tostring(p.y)) end
		if p.locked ~= false then fail(scenario, "moving the prompt locked it") end
		local at = ns.Moments.Anchor().points[#ns.Moments.Anchor().points]
		if not (at and at[2] == ns.PromptMove.Anchor()) then fail(scenario, "the cards hang on the prompt itself, not on its spot") end
		-- During the drag itself the cards stay put too (they hang on the prompt's spot).
		local spot = ns.PromptMove.Anchor()
		local before = spot.points[#spot.points]
		local cursor = { 1000 - 280, 400 - 300 }
		rawset(_G, "GetCursorPosition", function() return cursor[1], cursor[2] end)
		h:GetScript("OnDragStart")(h)
		cursor[1], cursor[2] = cursor[1] + 200, cursor[2]
		ns.Mover.Step()
		-- Whatever repaints the prompt's style meanwhile (a timer, a setting) leaves the spot
		-- alone, though the prompt itself is where the drag has put it.
		local centre = prompt.GetCenter
		prompt.GetCenter = function() return 1000 + p.x + 200, 400 + p.y end
		ns.Prompt:ApplyStyle()
		prompt.GetCenter = centre
		local during = spot.points[#spot.points]
		if not (before and during and before[4] == during[4] and before[5] == during[5]) then
			fail(scenario, "the cards' spot followed the prompt during the drag")
		end
		h:GetScript("OnDragStop")(h)
		local ax3, ay3 = onScreen(ns, a)
		if math.abs(ax3 - ax) > 0.01 or math.abs(ay3 - ay) > 0.01 then fail(scenario, "a card moved with the prompt's drop") end
		ns.addon:HandleSlash("lock")
	end
	done()
end

do
	local scenario = "move-mode: the one mode is opened by every Move and Done brings the options back on that page"
	local ns, _, _, p = ready(scenario)
	if ns then
		local PM = ns.PromptMove
		-- Opened from the Combat page: the window goes, the mode comes up.
		ns.OpenOptions("combat", true)
		if not ns.OptionsOpen() then fail(scenario, "SKIPPED -- the window did not open") return end
		local move = H.findOption(ns.optionsTable, "combatActionMove")
		move.func()
		if ns.OptionsOpen() then fail(scenario, "the options window stayed over the move") end
		if not (PM.Active() and ns.Moments.Moving() and p.locked == false) then fail(scenario, "the Combat page's Move opened no shared mode") end
		ns.Mover.Bar(true).done:GetScript("OnClick")(ns.Mover.Bar(true).done)
		if not (ns.OptionsOpen() and ns.OptionsTab() == "combat") then
			fail(scenario, "Done did not bring the options back on the Combat page: " .. tostring(ns.OptionsTab()))
		end
		if p.locked ~= true or PM.Active() or ns.Moments.Previewing() then fail(scenario, "Done left something up or unlocked") end
		-- Opened from Look, ended with Escape: back on Look.
		ns.OpenOptions("appearance", true)
		ns.OptionsPage.MoveControl(1).func()
		if not PM.Active() or ns.OptionsOpen() then fail(scenario, "Look's Move did not open the same mode") end
		ns.Mover.KeyDown(ns.Mover.Keys(), "ESCAPE")
		if not (ns.OptionsOpen() and ns.OptionsTab() == "appearance" and p.locked == true) then
			fail(scenario, "Escape did not lock and return to Look: " .. tostring(ns.OptionsTab()))
		end
		ns.CloseOptions()
		-- From a slash command no window was open, so none comes back.
		ns.addon:HandleSlash("move")
		if not PM.Active() then fail(scenario, "/manners move opened no mode") end
		ns.Mover.Bar(true).done:GetScript("OnClick")(ns.Mover.Bar(true).done)
		if ns.OptionsOpen() then fail(scenario, "Done opened a window nobody had open") end
	end
	done()
end

do
	local scenario = "move-mode: a fight's start ends the mode cleanly and nothing opens after it"
	local ns, _, _, p = ready(scenario)
	if ns then
		ns.OpenOptions("combat", true)
		ns.PromptMove.Begin()
		if not ns.PromptMove.Active() then fail(scenario, "SKIPPED -- no mode") return end
		ns.addon:PLAYER_REGEN_DISABLED()
		Mock.inCombat = true
		if ns.PromptMove.Active() or ns.Moments.Previewing() then fail(scenario, "a fight left the mode up") end
		if p.locked ~= true then fail(scenario, "a fight left the prompt unlocked") end
		Mock.inCombat = false
		ns.addon:PLAYER_REGEN_ENABLED()
		if ns.PromptMove.Active() or ns.OptionsOpen() then fail(scenario, "the mode or the window came back after the fight") end
	end
	done()
end

do
	local scenario = "move-mode: break free and the cure are in the move, each moved alone and kept"
	local ns, _, _, p = ready(scenario, { forsaken = true })
	if ns then
		ns.BreakFree:Refresh()
		local button = ns.BreakFree:Button()
		if not button then fail(scenario, "SKIPPED -- no break-free button") done() return end
		ns.PromptMove.Begin()
		local handle = ns.Moments.Move.FightHandle("@breakfree")
		if not handle then fail(scenario, "no mover for the break-free button") done() return end
		if not (handle:IsShown() and handle.moverArt:IsShown()) then fail(scenario, "break free wears no outline in the move") end
		if (handle.moverArt.name:GetText() or "") == "" then fail(scenario, "the outline on break free has no name") end
		-- Dragged to 300 right and 200 up of the prompt: its own place is kept, nothing else moves.
		local m = ns.db.profile.moments
		local px, py = ns.Moments.PromptCentre()
		local cardBefore = m.places
		handle:GetScript("OnDragStart")(handle)
		handle.GetCenter = function() return px + 300, py + 200 end
		handle:GetScript("OnDragStop")(handle)
		local at = m.places and m.places["@breakfree"]
		if not (at and at.x == 300 and at.y == 200) then
			fail(scenario, "the break-free button's place was not kept: " .. tostring(at and at.x))
		end
		if cardBefore ~= nil and cardBefore ~= m.places and next(cardBefore) ~= nil then fail(scenario, "a card's place changed with it") end
		if p.locked ~= false then fail(scenario, "a drop locked the prompt") end
		-- Where it sits now is where it was put.
		local c = button.points[#button.points]
		if not (c and c[1] == "CENTER" and c[4] == 300 and c[5] == 200) then
			fail(scenario, "the button is not placed where it was dropped: " .. tostring(c and c[4]))
		end
		-- The buff prompt moved afterwards: break free stays where it stands.
		ns.Mover.Nudge(ns.PromptMove.Handle(), 100, 0)
		at = m.places["@breakfree"]
		if not (at and at.x == 200 and at.y == 200) then
			fail(scenario, "the buff prompt's move dragged break free along: " .. tostring(at and at.x))
		end
		ns.addon:HandleSlash("lock")
		-- Reset all gives it back its place beside the prompt.
		ns.Moments:ResetPosition()
		if m.places and m.places["@breakfree"] then fail(scenario, "Reset all kept the break-free place") end
	end
	done()
end
