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
	local m = ns.db.profile.moments
	local pummel, bash
	if not opts.noCards then
		pummel, bash = ns.caps.moments.byKey["combat-interrupt-pummel"], ns.caps.moments.byKey["combat-interrupt-shield-bash"]
		if not (pummel and bash) then fail(scenario, "SKIPPED -- both interrupts were not learned") return nil end
		m[pummel.row.key], m[bash.row.key] = true, true
	end
	m.layout, m.places, m.promptX, m.promptY = "row", nil, nil, nil
	m.moveSnap, m.moveGrid = false, true
	local prompt, p = ns.Prompt:GetButton(), ns.db.profile.prompt
	prompt.GetCenter = function()
		if p.point == "CENTER" and p.relPoint == "CENTER" then return 1000 + p.x, 400 + p.y end
		return 600 + (opts.frac or 0), 100 + (opts.frac or 0)
	end
	ns.Moments:Refresh()
	if opts.noCards then return ns, nil, nil, p, prompt end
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
		if (handle.face.name:GetText() or "") == "" then fail(scenario, "break free wears no name in the move") end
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

-- Where a fight button sits on the screen, read from its frame points (the mock keeps no
-- layout): the anchor's centre and the button's own anchor and offsets.
local function buttonCentre(ns, button)
	local p = button.points[#button.points]
	local a = ns.PromptMove.Anchor()
	local ap = a.points[#a.points]
	local ax, ay = ap[4], ap[5]
	if p[2] == a and p[1] == "CENTER" then return ax + p[4], ay + p[5], "spot" end
	if p[2] == a and p[1] == "LEFT" and p[3] == "RIGHT" then
		return ax + a:GetWidth() / 2 + p[4] + button:GetWidth() / 2, ay + p[5], "beside"
	end
	return nil
end

local function forsaken(scenario, opts)
	opts = opts or {}
	opts.forsaken, opts.noCards = true, true
	local ns, _, _, p, prompt = ready(scenario, opts)
	if not ns then return nil end
	ns.BreakFree:Refresh()
	local button = ns.BreakFree:Button()
	if not button then fail(scenario, "SKIPPED -- no break-free button") return nil end
	button.GetCenter = function() return buttonCentre(ns, button) end
	return ns, button, p, prompt
end

do
	local scenario = "move-mode: with no combat card armed the fight buttons are in the move, and a prompt drop keeps it up"
	local ns, button, p = forsaken(scenario)
	if ns then
		local PM, Mover = ns.PromptMove, ns.Mover
		PM.Begin()
		local h = ns.Moments.Move.FightHandle("@breakfree")
		if not (h and h:IsShown() and h.moverArt:IsShown()) then fail(scenario, "break free is not in a move with no card armed") end
		Mover.Nudge(PM.Handle(), 100, 0)
		if not (PM.Active() and Mover.Bar(true):IsShown() and Mover.Keys():IsShown() and Mover.Grid():IsShown()) then
			fail(scenario, "a drop of the prompt closed the move")
		end
		if not (PM.Handle():IsShown() and PM.Handle().moverArt:IsShown()) then fail(scenario, "the prompt lost its outline at its own drop") end
		if not (h:IsShown() and h.moverArt:IsShown()) then fail(scenario, "break free lost its outline at the prompt's drop") end
		PM.Finish()
	end
	done()
end

do
	local scenario = "move-mode: Reset all keeps the buff prompt in the move"
	local ns = ready(scenario)
	if ns then
		local PM, Mover = ns.PromptMove, ns.Mover
		PM.Begin()
		local reset = Mover.Bar(true).extras.reset
		reset:GetScript("OnClick")(reset)
		if not (PM.Active() and PM.Handle():IsShown() and PM.Handle().moverArt:IsShown()) then
			fail(scenario, "Reset all took the prompt out of the move")
		end
		if not (Mover.Keys():IsShown() and Mover.Grid():IsShown()) then fail(scenario, "Reset all took the keys or the grid away") end
		PM.Finish()
	end
	done()
end

do
	local scenario = "move-mode: a prompt drop leaves both fight buttons where they stand, as their frames say"
	local ns, button, p = forsaken(scenario, { frac = 0.4 })
	if ns then
		local PM, Mover = ns.PromptMove, ns.Mover
		-- A cure button hanging on break free, both with no place yet (a stand-in for the real one).
		local replaced = 0
		local cure = CreateFrame("Button", nil, UIParent)
		cure:SetSize(30, 30)
		cure.GetCenter = function()
			local bx, by = buttonCentre(ns, button)
			return bx + button:GetWidth() + 10, by
		end
		ns.CureFight = { Applies = function() return true end, Button = function() return cure end,
			Replace = function() replaced = replaced + 1 end,
			Face = function() return "Interface\Icons\Spell_Nature_RemoveCurse", "Remove Lesser Curse" end }
		PM.Begin()
		local x0, y0 = buttonCentre(ns, button)
		Mover.Nudge(PM.Handle(), 100, 0)
		local x1, y1, how = buttonCentre(ns, button)
		if how ~= "spot" then fail(scenario, "break free was not put again after the prompt moved") end
		if not x1 or math.abs(x1 - x0) > 0.51 or math.abs(y1 - y0) > 0.51 then
			fail(scenario, ("break free moved on the screen: %s, %s -> %s, %s"):format(tostring(x0), tostring(y0), tostring(x1), tostring(y1)))
		end
		local m = ns.db.profile.moments
		local bf, cu = m.places and m.places["@breakfree"], m.places and m.places["@cure"]
		if not (bf and cu) then fail(scenario, "a button with no place did not get one") done() return end
		-- The cure hangs a button's width and a gap from break free: neither was read after the other moved.
		if math.abs((cu.x - bf.x) - (button:GetWidth() + 10)) > 1.01 then
			fail(scenario, "the cure landed off break free's side: " .. tostring(cu.x - bf.x))
		end
		if bf.x ~= math.floor(bf.x) or bf.y ~= math.floor(bf.y) or cu.x ~= math.floor(cu.x) or m.promptX ~= math.floor(m.promptX) then
			fail(scenario, "a drop left a fraction: " .. tostring(bf.x))
		end
		-- A button with a place already, the prompt moved again: its frame follows the number.
		local x2, y2 = buttonCentre(ns, button)
		Mover.Nudge(PM.Handle(), 50, 0)
		local x3, y3, how3 = buttonCentre(ns, button)
		if how3 ~= "spot" or not x3 or math.abs(x3 - x2) > 0.51 or math.abs(y3 - y2) > 0.51 then
			fail(scenario, ("a button with a place followed the prompt: %s -> %s"):format(tostring(x2), tostring(x3)))
		end
		-- Reset all puts both back, frames as well as numbers.
		local was = replaced
		local reset = Mover.Bar(true).extras.reset
		reset:GetScript("OnClick")(reset)
		local _, _, how4 = buttonCentre(ns, button)
		if how4 ~= "beside" then fail(scenario, "Reset all left break free where it was dragged") end
		if replaced <= was then fail(scenario, "Reset all did not put the cure button again") end
		PM.Finish()
		ns.CureFight = nil
	end
	done()
end

do
	local scenario = "move-mode: saved layouts stay exactly as they were on the upgrade, once"
	local ns, a = ready(scenario)
	if ns then
		local m = ns.db.profile.moments
		-- A row that kept places of an old free session: the row never read them.
		m.layout, m.grow, m.perLine = "row", "left", 3
		m.places = { [a.row.key] = { x = 200, y = 150 }, ["@breakfree"] = { x = 5, y = 6 } }
		m.placesMigrated = nil
		MannersAPI:Fire("ProfileChanged")
		if m.places and m.places[a.row.key] then fail(scenario, "a place a row never read was put to use on the upgrade") end
		if not (m.places and m.places["@breakfree"]) then fail(scenario, "a fight button's place was dropped") end
		if m.grow ~= "left" or m.perLine ~= 3 then fail(scenario, "a row's own growth and cards per line changed") end
		-- Once: a place set afterwards stays through a profile change.
		m.places[a.row.key] = { x = 210, y = 160 }
		MannersAPI:Fire("ProfileChanged")
		if not (m.places and m.places[a.row.key] and m.places[a.row.key].x == 210) then fail(scenario, "the migration ran again") end
		-- A free layout grew right, in one line, whatever the row's settings were.
		m.layout, m.grow, m.perLine, m.placesMigrated = "free", "up", 4, nil
		m.places = { [a.row.key] = { x = 300, y = 120 } }
		MannersAPI:Fire("ProfileChanged")
		if m.layout ~= "row" or (m.grow or "right") ~= "right" or (m.perLine or 0) ~= 0 then
			fail(scenario, ("a free layout did not keep growing right in one line: %s %s %s"):format(
				tostring(m.layout), tostring(m.grow), tostring(m.perLine)))
		end
		if not (m.places and m.places[a.row.key] and m.places[a.row.key].x == 300) then fail(scenario, "a free layout lost a place") end
	end
	done()
end

do
	local scenario = "move-mode: Move after a setting's preview opens the mode"
	local ns = ready(scenario)
	if ns then
		ns.Moments.Restyle()
		if not ns.Moments.Previewing() or ns.Moments.Moving() then fail(scenario, "SKIPPED -- no setting preview") end
		ns.Moments.TogglePreview()
		if not (ns.PromptMove.Active() and ns.Moments.Moving()) then
			fail(scenario, "Move over a setting's preview only ended the preview")
		end
		ns.PromptMove.Finish()
	end
	done()
end

do
	local scenario = "move-mode: a lock by any road but Done leaves no page to come back to"
	local ns = ready(scenario)
	if ns then
		ns.OpenOptions("combat", true)
		ns.PromptMove.Begin()
		ns.addon:HandleSlash("lock")
		if ns.PromptMove.Active() then fail(scenario, "SKIPPED -- the lock left the mode up") end
		ns.addon:HandleSlash("unlock")
		ns.Mover.Bar(true).done:GetScript("OnClick")(ns.Mover.Bar(true).done)
		if ns.OptionsOpen() then fail(scenario, "a later move reopened a page it was not begun from") end
	end
	done()
end

do
	local scenario = "move-mode: a prompt drop leaves the cards on whole points"
	local ns, a = ready(scenario, { frac = 0.4 })
	if ns then
		local m = ns.db.profile.moments
		m.places = { [a.row.key] = { x = 200, y = 150 } }
		ns.Moments:Refresh()
		ns.PromptMove.Begin()
		ns.Mover.Nudge(ns.PromptMove.Handle(), 100, 0)
		local at = m.places and m.places[a.row.key]
		if not at then fail(scenario, "the card lost its place")
		elseif at.x ~= math.floor(at.x) or at.y ~= math.floor(at.y) then
			fail(scenario, "the card's place is a fraction: " .. tostring(at.x))
		end
		ns.PromptMove.Finish()
	end
	done()
end

-- Break free and the cure beside it, as the move shows them: the real break-free button and
-- a stand-in cure (its own Replace puts it back on the prompt's anchor, as the real one does).
local function fightPair(scenario)
	local ns, button, p = forsaken(scenario)
	if not ns then return nil end
	-- The mock's textures forget their file: these keep it, as the frame tree's do.
	local real = CreateFrame
	rawset(_G, "CreateFrame", function(...)
		local f = real(...)
		local make = f.CreateTexture
		f.CreateTexture = function(self, ...)
			local t = make(self, ...)
			local set = t.SetTexture
			t.SetTexture = function(me, file, ...) me._file = file return set(me, file, ...) end
			t.GetTexture = function(me) return me._file end
			return t
		end
		return f
	end)
	ns.restoreCreate = function() rawset(_G, "CreateFrame", real) end
	local PM = ns.PromptMove
	local cure = CreateFrame("Button", nil, UIParent)
	cure:SetSize(30, 30)
	cure.GetCenter = function() return 1000, 400 end
	ns.CureFight = { Applies = function() return true end, Button = function() return cure end,
		Replace = function()
			cure:ClearAllPoints()
			cure:SetPoint("CENTER", PM.Anchor(), "CENTER", 0, 0)
		end,
		Face = function() return "Interface\Icons\Spell_Nature_RemoveCurse", "Remove Lesser Curse" end }
	return ns, { ["@breakfree"] = button, ["@cure"] = cure }, p
end

do
	local scenario = "move-mode: a click or a drag keeps break free and the cure on screen, their own size"
	local ns, buttons = fightPair(scenario)
	if ns then
		local PM, Mover = ns.PromptMove, ns.Mover
		PM.Begin()
		local px, py = ns.Moments.PromptCentre()
		for _, key in ipairs({ "@breakfree", "@cure" }) do
			local h, button = ns.Moments.Move.FightHandle(key), buttons[key]
			local function same(when)
				if not (h:GetWidth() > 0 and h:GetHeight() > 0) then
					fail(scenario, key .. " has no size " .. when .. ": " .. tostring(h:GetWidth()))
				end
				if h:GetWidth() ~= button:GetWidth() or h:GetHeight() ~= button:GetHeight() then
					fail(scenario, key .. " is not the button's size " .. when)
				end
				if not (h:IsShown() and h.moverArt:IsShown()) then fail(scenario, key .. " is hidden " .. when) end
			end
			if not h then fail(scenario, "no handle for " .. key) break end
			-- A click.
			h:GetScript("OnMouseDown")(h, "LeftButton")
			h:GetScript("OnMouseUp")(h, "LeftButton")
			same("after a click")
			-- A drag and a drop.
			h:GetScript("OnDragStart")(h)
			same("in a drag")
			if not h.face.frame:IsShown() then fail(scenario, key .. " lost its face in a drag") end
			h.GetCenter = function() return px + 120, py + 80 end
			h:GetScript("OnDragStop")(h)
			same("after a drop")
			local last = h.points[#h.points]
			if not (last and last[1] == "CENTER" and last[2] == button) then fail(scenario, key .. " does not hang on its button after a drop") end
			local b = button.points[#button.points]
			if not (b and b[1] == "CENTER" and b[2] == PM.Anchor()) then fail(scenario, key .. "'s button is left hanging on its handle after a drop") end
			if Mover.Dragging() then fail(scenario, "a drop left the drag up") end
			-- A drag let go of unsaved.
			h:GetScript("OnDragStart")(h)
			Mover.Cancel()
			same("after a cancelled drag")
			last = h.points[#h.points]
			if not (last and last[1] == "CENTER" and last[2] == button) then fail(scenario, key .. " does not hang on its button after a cancel") end
			b = button.points[#button.points]
			if not (b and b[1] == "CENTER" and b[2] == PM.Anchor()) then fail(scenario, key .. "'s button is left on its handle after a cancel") end
			if Mover.Dragging() then fail(scenario, "a cancel left the drag up") end
			-- A drop the place is refused for (nothing to keep it in).
			local m = ns.db.profile.moments
			h:GetScript("OnDragStart")(h)
			ns.db.profile.moments = false
			h:GetScript("OnDragStop")(h)
			ns.db.profile.moments = m
			same("after a refused drop")
			b = button.points[#button.points]
			if not b or b[2] == h then fail(scenario, key .. "'s button is left on its handle after a refused drop") end
		end
		PM.Finish()
		ns.CureFight = nil
		ns.restoreCreate()
	end
	done()
end

do
	local scenario = "move-mode: break free and the cure wear the card look with the spell's icon and name, only in the move"
	local ns, buttons, p = fightPair(scenario)
	if ns then
		local PM = ns.PromptMove
		local m = ns.db.profile.moments
		p.iconSize, p.scale = 30, 1
		m.look, m.cardSize = "neon", 135
		local size = ns.CombatLayout.Size(p)
		local alpha, shown = buttons["@breakfree"]:GetAlpha(), buttons["@breakfree"]:IsShown()
		local want = { ["@breakfree"] = { "Will of the Forsaken", ns.BreakFree.Face() }, ["@cure"] = { "Remove Lesser Curse", ns.CureFight.Face() } }
		PM.Begin()
		for key, w in pairs(want) do
			local h = ns.Moments.Move.FightHandle(key)
			if not h then fail(scenario, "no handle for " .. key) break end
			local f = h.face
			if not f.frame:IsShown() then fail(scenario, key .. " shows no face") end
			if f.icon:GetTexture() ~= w[2] then
				fail(scenario, key .. "'s face is not the spell's icon: " .. tostring(f.icon:GetTexture()))
			end
			if not tostring(f.shot:GetTexture()):find("Card_neon", 1, true) then fail(scenario, key .. " wears no Neon frame: " .. tostring(f.shot:GetTexture())) end
			if f.name:GetText() ~= w[1] then fail(scenario, key .. "'s name is " .. tostring(f.name:GetText())) end
			if (h.moverArt.name:GetText() or "") ~= "" then fail(scenario, key .. " keeps the label above its corner") end
			if h:GetWidth() ~= size then fail(scenario, key .. " is the card's size, not the button's: " .. tostring(h:GetWidth())) end
			if f.name:GetWidth() ~= size + 10 then fail(scenario, key .. "'s name box is not the size and a gap wide: " .. tostring(f.name:GetWidth())) end
		end
		-- Another look: the picture of that look, the icon inset in it.
		m.look = "glass"
		PM.Finish()
		PM.Begin()
		for key in pairs(want) do
			local f = ns.Moments.Move.FightHandle(key).face
			if not tostring(f.shot:GetTexture()):find("Card_glass", 1, true) then fail(scenario, key .. " wears no glass picture: " .. tostring(f.shot:GetTexture())) end
			if not ((f.icon._sublevel or 0) > (f.shot._sublevel or 0) and f.icon._layer == f.shot._layer) then
				fail(scenario, key .. "'s icon is not drawn over the look's picture")
			end
			local tl = f.icon.points and f.icon.points[1]
			if not (tl and tl[1] == "TOPLEFT" and (tl[4] or 0) > 0) then fail(scenario, key .. "'s icon is not inset in the picture") end
		end
		PM.Finish()
		for key in pairs(want) do
			local h = ns.Moments.Move.FightHandle(key)
			if h.face.frame:IsShown() then fail(scenario, key .. "'s face outlives the move") end
		end
		local b = buttons["@breakfree"]
		if b:GetAlpha() ~= alpha or b:IsShown() ~= shown then fail(scenario, "the move changed break free's alpha or shown state") end
		ns.CureFight = nil
		ns.restoreCreate()
	end
	done()
end
