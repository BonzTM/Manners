-- Moving the combat cards (Modules/Combat/Placement.lua): snapping with guide
-- lines, the grid, arrow-key nudges, a typed place, no card left on another or
-- on the buff prompt, Escape and a fight's start ending the move, places saved
-- before this move read as they were, and a buff prompt with a scale of its own.
--
-- Every scenario name starts with "combat-placement:" so the mutations in
-- tests/mutations/combat-placement.py can name the one that has to catch them.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive

local PUMMEL, BASH = "combat-interrupt-pummel", "combat-interrupt-shield-bash"

-- Two warrior cards, each where it is dragged, the buff prompt's centre at px, py
-- on a screen of 2000 x 800 (what Around and the grid read).
local function ready(scenario, layout, px, py)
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
	ns.db.profile.moments[PUMMEL], ns.db.profile.moments[BASH] = true, true
	ns.db.profile.moments.layout = layout or "row"
	ns.db.profile.moments.places, ns.db.profile.moments.promptX, ns.db.profile.moments.promptY = nil, nil, nil
	local prompt = ns.Prompt:GetButton()
	prompt.GetCenter = function() return px or 600, py or 100 end
	ns.Moments:Refresh()
	return ns, ns.Moments:Slot(pummel.row.slot), ns.Moments:Slot(bash.row.slot), prompt
end

local function done()
	rawset(_G, "GetCursorPosition", nil)
	Mock.modifiers = {}
	Mock.reset()
end

do
	local scenario = "combat-placement: snapping lines a card up with the others, the buff prompt, the middle and the grid"
	local ns = ready(scenario)
	if ns then
		local Move = ns.Moments.Move
		local W, Hh = 330, 66
		local prompt = { { 0, 0, 110, 22 } }
		local x, y, gx = Move.Snap(3, 300, W, Hh, prompt, nil, false)
		if x ~= 0 or gx ~= 0 then fail(scenario, "a centre 3 points off the buff prompt's did not line up with it: " .. tostring(x)) end
		x, y, gx = Move.Snap(110 + Move.GAP + W / 2 + 5, 300, W, Hh, prompt, nil, false)
		if x ~= 110 + Move.GAP + W / 2 or gx ~= 110 + Move.GAP then
			fail(scenario, "a card 5 points from a gap beside the buff prompt did not snap beside it: " .. tostring(x))
		end
		x = Move.Snap(3, 300, W, Hh, { { 10, 1000, 110, 22 }, { 0, 0, 110, 22 } }, nil, false)
		if x ~= 0 then fail(scenario, "a farther line took the card over the nearest one: " .. tostring(x)) end
		x = Move.Snap(400 + 4, 300, W, Hh, {}, { 400, 0 }, false)
		if x ~= 400 then fail(scenario, "a card near the middle of the screen did not snap to it: " .. tostring(x)) end
		x, y, gx = Move.Snap(100 + 3 * Move.GRID + 3, 300, 32, Hh, {}, { 100, 1000 }, true)
		if x ~= 100 + 3 * Move.GRID or gx ~= nil then
			fail(scenario, "a card near a grid line did not snap to it (or drew a guide for the grid): " .. tostring(x))
		end
		x = Move.Snap(100 + 3 * Move.GRID + 3, 300, 32, Hh, {}, { 100, 1000 }, false)
		if x ~= 100 + 3 * Move.GRID + 3 then fail(scenario, "the grid snapped while it is off") end
		x, y = Move.Snap(250, 300, W, Hh, prompt, nil, true)
		if x ~= 250 then fail(scenario, "a card far from everything was moved: " .. tostring(x)) end
		if y ~= 300 then fail(scenario, "y moved with nothing near it") end
	end
	done()
end

do
	local scenario = "combat-placement: a dragged card snaps beside another with guide lines and is kept there"
	local ns, a, b = ready(scenario)
	if ns then
		local Move = ns.Moments.Move
		ns.Moments.TogglePreview()
		local h = a.handle
		if not (Move.Open() and h and h:IsShown() and h.moverArt and h.moverArt:IsShown()) then
			fail(scenario, "Move the cards gave the card no outlined mover")
		elseif not (ns.Moments.Mover() and ns.Moments.Mover():IsShown()) then
			fail(scenario, "no bar of tools while the cards are moved")
		else
			local W = a.placedSize[1]
			local bx, by = b.placedAt[1], b.placedAt[2]
			local cursor = { 600 + a.placedAt[1], 100 + a.placedAt[2] }
			rawset(_G, "GetCursorPosition", function() return cursor[1], cursor[2] end)
			h:GetScript("OnDragStart")(h)
			if not Move.Dragging() then fail(scenario, "the drag did not start") end
			local follow = a.button.points[#a.button.points]
			if not (follow and follow[2] == h) then fail(scenario, "the card does not follow its mover while dragged") end
			cursor[1], cursor[2] = 600 + bx + W + Move.GAP + 4, 100 + by + 2
			Move.Step()
			local gx, gy = Move.Guides()
			if gx ~= bx + W / 2 + Move.GAP or gy == nil then
				fail(scenario, "no guide line drawn where the card snapped: " .. tostring(gx) .. ", " .. tostring(gy))
			end
			h:GetScript("OnDragStop")(h)
			local kept = ns.db.profile.moments.places and ns.db.profile.moments.places[a.row.key]
			if not (kept and kept.x == bx + W + Move.GAP and kept.y == by) then
				fail(scenario, "the card was not kept where it snapped: " .. tostring(kept and kept.x) .. ", " .. tostring(kept and kept.y))
			end
			if Move.Guides() ~= nil then fail(scenario, "a guide line stays after the drop") end
			-- The other card closed up in the row once this one had a place of its own.
			bx, by = b.placedAt[1], b.placedAt[2]
			ns.Moments.SaveCardAt(a, bx + W + Move.GAP, by)
			-- Alt held: dragged freely.
			Mock.modifiers.alt = true
			cursor[1], cursor[2] = 600 + bx + W + Move.GAP, 100 + by
			h:GetScript("OnDragStart")(h)
			cursor[1] = cursor[1] + 4
			h:GetScript("OnDragStop")(h)
			Mock.modifiers.alt = nil
			kept = ns.db.profile.moments.places[a.row.key]
			if kept.x ~= bx + W + Move.GAP + 4 then fail(scenario, "Alt did not let the card be placed without snapping: " .. tostring(kept.x)) end
			-- Snap off in the bar: placed freely too.
			ns.db.profile.moments.moveSnap = false
			cursor[1] = 600 + kept.x
			h:GetScript("OnDragStart")(h)
			cursor[1] = cursor[1] - 3
			h:GetScript("OnDragStop")(h)
			if ns.db.profile.moments.places[a.row.key].x ~= bx + W + Move.GAP + 1 then
				fail(scenario, "with Snap off the card did not land where it was dropped")
			end
		end
		ns.Moments.EndPreview()
	end
	done()
end

do
	local scenario = "combat-placement: the arrow keys nudge the picked card, Shift ten, never onto another and never in a fight"
	local ns, a, b = ready(scenario)
	if ns then
		local Move = ns.Moments.Move
		ns.Moments.TogglePreview()
		local W = a.placedSize[1]
		-- Once a card has a place of its own, the others close up in the row.
		ns.Moments.SaveCardAt(a, 0, 400)
		local bx, by = b.placedAt[1], b.placedAt[2]
		ns.Moments.SaveCardAt(a, bx + W + 40, by)
		local h = a.handle
		h:GetScript("OnMouseDown")(h, "LeftButton")
		if Move.Selected() ~= h then fail(scenario, "a click did not pick the card") end
		local keys = Move.Keys()
		if not (keys and keys:IsShown() and keys:IsKeyboardEnabled()) then fail(scenario, "the move does not take the arrow keys") end
		local place = function() return ns.db.profile.moments.places[a.row.key] end
		Move.KeyDown(keys, "RIGHT")
		if place().x ~= bx + W + 41 then fail(scenario, "Right did not nudge the card a point: " .. tostring(place().x)) end
		if keys._propagate ~= false then fail(scenario, "an arrow nudging a card still went on to the game") end
		Mock.modifiers.shift = true
		Move.KeyDown(keys, "UP")
		Mock.modifiers.shift = nil
		if place().y ~= by + 10 then fail(scenario, "Shift+Up did not nudge the card ten points: " .. tostring(place().y)) end
		Move.KeyDown(keys, "W")
		if keys._propagate ~= true then fail(scenario, "a key the move does not use was kept from the game") end
		-- Against the other card, touching: a nudge onto it is refused.
		ns.Moments.SaveCardAt(a, bx + W, by)
		Move.KeyDown(keys, "LEFT")
		if place().x ~= bx + W then fail(scenario, "a nudge put the card onto another: " .. tostring(place().x)) end
		local bar = ns.Moments.Mover()
		if not (bar and bar.status and (bar.status:GetText() or "") ~= "") then fail(scenario, "a refused nudge says nothing") end
		-- In a fight: no key taken, nothing moved.
		local calls = 0
		local real = keys.SetPropagateKeyboardInput
		keys.SetPropagateKeyboardInput = function(self, on) calls = calls + 1 return real(self, on) end
		Mock.inCombat = true
		Move.KeyDown(keys, "RIGHT")
		Mock.inCombat = false
		keys.SetPropagateKeyboardInput = real
		if calls > 0 then fail(scenario, "the move touched the keyboard's propagation in a fight") end
		if place().x ~= bx + W then fail(scenario, "a key moved a card in a fight") end
		ns.Moments.EndPreview()
	end
	done()
end

do
	local scenario = "combat-placement: a typed place lands there, or just clear of the buff prompt, and a card goes back in the row"
	local ns, a = ready(scenario)
	if ns then
		local Move = ns.Moments.Move
		ns.Moments.TogglePreview()
		local h = a.handle
		h:GetScript("OnMouseUp")(h, "RightButton")
		if not ns.Moments.Previewing() then fail(scenario, "a right-click while moving ended the move") end
		local panel = Move.Panel()
		if not (panel and panel:IsShown()) then
			fail(scenario, "a right-click on a card opens no place to type")
		else
			panel.x:SetText("-420")
			panel.y:SetText("250")
			Move.ApplyPanel()
			local kept = ns.db.profile.moments.places and ns.db.profile.moments.places[a.row.key]
			if not (kept and kept.x == -420 and kept.y == 250) then
				fail(scenario, "the typed place was not kept: " .. tostring(kept and kept.x) .. ", " .. tostring(kept and kept.y))
			end
			panel.x:SetText("0")
			panel.y:SetText("0")
			Move.ApplyPanel()
			kept = ns.db.profile.moments.places[a.row.key]
			if (ns.Moments.Hitter(a))(kept.x, kept.y) ~= nil then
				fail(scenario, "a card typed onto the buff prompt was left on it")
			end
			panel.back:GetScript("OnClick")(panel.back)
			if ns.db.profile.moments.places and ns.db.profile.moments.places[a.row.key] then
				fail(scenario, "Back in the row kept the card's own place")
			end
		end
		ns.Moments.EndPreview()
	end
	done()
end

do
	local scenario = "combat-placement: Escape or a fight's start ends the move, lets the keys go and keeps every place"
	local ns, a = ready(scenario)
	if ns then
		local Move = ns.Moments.Move
		ns.Moments.TogglePreview()
		local keys = Move.Keys()
		Move.KeyDown(keys, "ESCAPE")
		if ns.Moments.Previewing() or Move.Open() then fail(scenario, "Escape did not end the move") end
		if keys:IsShown() or keys:IsKeyboardEnabled() then fail(scenario, "the keys stay taken after the move") end
		ns.Moments.SaveCardAt(a, -300, 200)
		ns.Moments.TogglePreview()
		local h = a.handle
		rawset(_G, "GetCursorPosition", function() return 600 - 300, 100 + 200 end)
		h:GetScript("OnDragStart")(h)
		-- The pull, before the lockdown.
		ns.addon:PLAYER_REGEN_DISABLED()
		if ns.Moments.Previewing() or Move.Open() or Move.Dragging() then fail(scenario, "a fight's start did not end the move") end
		if keys:IsShown() or keys:IsKeyboardEnabled() then fail(scenario, "a fight began with the move holding the keys") end
		local bar = ns.Moments.Mover()
		if bar and bar:IsShown() then fail(scenario, "the bar of tools stays up into the fight") end
		local grid = Move.Grid()
		if grid and grid:IsShown() then fail(scenario, "the grid stays up into the fight") end
		local kept = ns.db.profile.moments.places and ns.db.profile.moments.places[a.row.key]
		if not (kept and kept.x == -300 and kept.y == 200) then fail(scenario, "a fight's start lost the card's place") end
		local point = a.button.points[#a.button.points]
		if not point or point[2] == h then fail(scenario, "the card was left hanging from its mover at the pull") end
	end
	done()
end

do
	local scenario = "combat-placement: places saved before are read as they were, and a scaled buff prompt places true"
	local ns, a, _, prompt = ready(scenario)
	if ns then
		local Move = ns.Moments.Move
		ns.db.profile.moments.places = { [a.row.key] = { x = 123.4, y = -250.6 } }
		ns.Moments:Refresh()
		local point = a.button.points[#a.button.points]
		if not (point and point[4] == 123.4 and point[5] == -250.6) then
			fail(scenario, "a place saved before is not where it was: " .. tostring(point and point[4]))
		end
		ns.Moments.TogglePreview()
		ns.Moments.EndPreview()
		local kept = ns.db.profile.moments.places[a.row.key]
		if kept.x ~= 123.4 or kept.y ~= -250.6 then fail(scenario, "opening the move rewrote a place nobody moved") end
		ns.db.profile.moments.layout = "row"
		ns.db.profile.moments.promptX, ns.db.profile.moments.promptY = 10.25, 140.75
		ns.Moments:Refresh()
		local at = ns.Moments.Anchor().points[#ns.Moments.Anchor().points]
		if not (at and at[4] == 10.25 and at[5] == 140.75) then fail(scenario, "the row's place saved before moved") end
		-- A buff prompt at scale 2 answers its centre in its own units.
		ns.db.profile.moments.layout = "row"
		ns.db.profile.moments.moveSnap = false
		ns.db.profile.prompt.scale = 2
		prompt:SetScale(2)
		prompt.GetCenter = function() return 300, 50 end
		ns.Moments:Refresh()
		ns.Moments.TogglePreview()
		local h = a.handle
		h:GetScript("OnDragStart")(h)
		h.GetCenter = function() return 600 + 300, 100 + 400 end
		h:GetScript("OnDragStop")(h)
		kept = ns.db.profile.moments.places[a.row.key]
		if not (kept.x == 300 and kept.y == 400) then
			fail(scenario, "a drop beside a scaled buff prompt was saved off where it landed: " .. tostring(kept.x) .. ", " .. tostring(kept.y))
		end
		ns.Moments.EndPreview()
		if Move.Open() then fail(scenario, "Done left the move open") end
	end
	done()
end

do
	local scenario = "combat-placement: the grid and snap switches are in the options and on the bar"
	local ns = ready(scenario)
	if ns then
		local Move = ns.Moments.Move
		local gridOption = H.findOption(ns.optionsTable, "combatActionMoveGrid")
		local snapOption = H.findOption(ns.optionsTable, "combatActionMoveSnap")
		if not (gridOption and snapOption) or gridOption.hidden() or snapOption.hidden() then
			fail(scenario, "the Combat page has no Grid or Snap switch for the move")
		else
			if gridOption.get() ~= true or snapOption.get() ~= true then fail(scenario, "Grid and Snap are not on for the move") end
			ns.Moments.TogglePreview()
			local grid = Move.Grid()
			if not (grid and grid:IsShown() and (grid.used or 0) > 0) then fail(scenario, "the move draws no grid") end
			gridOption.set(nil, false)
			if ns.db.profile.moments.moveGrid ~= false or (grid and grid:IsShown()) then
				fail(scenario, "Grid off in the options left the grid up")
			end
			local bar = ns.Moments.Mover()
			bar.grid:GetScript("OnClick")(bar.grid)
			if ns.db.profile.moments.moveGrid ~= true or not grid:IsShown() then fail(scenario, "the bar's Grid did not bring the grid back") end
			bar.snap:GetScript("OnClick")(bar.snap)
			if ns.db.profile.moments.moveSnap ~= false then fail(scenario, "the bar's Snap did not turn snapping off") end
			local start
			for _, section in ipairs(ns.WindowLayout.pages.combat.sections) do
				if section.key == "combat.start" then start = section end
			end
			local found = 0
			for _, item in ipairs(start and start.items or {}) do
				local path = type(item) == "table" and item[1] or item
				if path == "appearance.combatActionMoveGrid" or path == "appearance.combatActionMoveSnap" then found = found + 1 end
			end
			-- Short page: Grid and Snap are off it (unplaced), on the move bar.
			if found ~= 0 then fail(scenario, "Grid and Snap are still on the Combat page") end
			local unplaced = ns.WindowLayout.unplaced or {}
			if not (unplaced["appearance.combatActionMoveGrid"] and unplaced["appearance.combatActionMoveSnap"]) then
				fail(scenario, "Grid and Snap are placed nowhere and not listed as unplaced")
			end
			if not (bar.grid and bar.snap) then fail(scenario, "Grid and Snap are not on the move bar") end
			ns.Moments.EndPreview()
		end
	end
	done()
end

do
	local scenario = "combat-placement: a look shown goes by itself, the move stays until Done"
	local ns = ready(scenario)
	if ns then
		ns.Moments.Preview(true)
		Mock.runTimers(10)
		if not ns.Moments.Previewing() then fail(scenario, "the preview closed on its own before the player finished moving it") end
		Mock.runTimers(200)
		if ns.Moments.Previewing() then fail(scenario, "a preview shown for a look never goes") end
		ns.Moments.TogglePreview()
		Mock.runTimers(300)
		if not ns.Moments.Previewing() then fail(scenario, "the move ended by itself before Done") end
		ns.Moments.EndPreview()
	end
	done()
end

do
	local scenario = "combat-placement: Each where I drag it is gone, and a save that chose it keeps every place as a row"
	local ns, a = ready(scenario)
	if ns then
		local m = ns.db.profile.moments
		m.layout, m.placesMigrated = "free", true
		m.places = { [a.row.key] = { x = 200, y = 150 } }
		MannersAPI:Fire("ProfileChanged")
		if m.layout ~= "row" then fail(scenario, "a save with Each where I drag it was not made a row: " .. tostring(m.layout)) end
		ns.Moments:Refresh()
		if not (a.placedAt and a.placedAt[1] == 200 and a.placedAt[2] == 150) then
			fail(scenario, "the row lost the place a card was dragged to: " .. tostring(a.placedAt and a.placedAt[1]))
		end
		local option = H.findOption(ns.optionsTable, "combatActionLayout")
		local count = 0
		for _ in pairs(option and option.values or {}) do count = count + 1 end
		if not option or count ~= 2 or option.values.free then fail(scenario, "the placement choice still offers Each where I drag it") end
		-- The bar has no switch for it either.
		ns.Moments.TogglePreview()
		local bar = ns.Moments.Mover()
		if bar and bar.extras and bar.extras.layout then fail(scenario, "the bar still has Each where I drag it") end
		ns.Moments.EndPreview()
	end
	done()
end

do
	local scenario = "combat-placement: All in one spot is one box to drag, and a look shows the cards one after another"
	local ns, a, b = ready(scenario, "stack")
	if ns then
		local Move = ns.Moments.Move
		ns.db.profile.moments.perLine = 1
		ns.db.profile.moments.moveSnap = false
		-- A look shown: the cards in a single line from the spot, never two columns, and nothing drags.
		ns.Moments.Restyle()
		if not (a.placedAt and b.placedAt and a.placedAt[2] == b.placedAt[2] and a.placedAt[1] ~= b.placedAt[1]) then
			fail(scenario, "the cards are not one after another in a line in one spot")
		end
		if ns.Moments.placed.side ~= "right" then
			fail(scenario, "two cards in one spot are not one after another in a row: " .. tostring(ns.Moments.placed.side))
		end
		if ns.Moments.Anchor():IsMouseEnabled() or (a.handle and a.handle:IsShown()) then
			fail(scenario, "a look shown could be dragged")
		end
		ns.Moments.EndPreview()
		-- The move: one box for the spot, no handle on any card.
		ns.Moments.TogglePreview()
		local box = ns.Moments.Anchor()
		if not (Move.Open() and box.moverArt and box.moverArt:IsShown()) then fail(scenario, "no box for the spot in the move") end
		if (a.handle and a.handle.moverArt:IsShown()) or (b.handle and b.handle.moverArt:IsShown()) then
			fail(scenario, "a card has a mover in one spot")
		end
		-- Dragged like any item: the spot is kept.
		box:GetScript("OnDragStart")(box)
		if not ns.Mover.Dragging() then fail(scenario, "the spot's box did not drag") end
		box.GetCenter = function() return 600 + 120, 100 + 300 end
		box:GetScript("OnDragStop")(box)
		local m = ns.db.profile.moments
		if not (m.promptX == 120 and m.promptY == 300) then
			fail(scenario, "the spot was not kept where it was dropped: " .. tostring(m.promptX) .. ", " .. tostring(m.promptY))
		end
		ns.PromptMove.Finish()
	end
	done()
end
