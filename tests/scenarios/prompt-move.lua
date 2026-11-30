-- Moving the buff prompt with the core's move tools (Prompt/Move.lua, ns.Mover and
-- ns.PromptMove): unlocking opens a grid, a bar with Done, an outline and name on the
-- prompt; a drag snaps to the middle of the screen with a guide; the arrow keys
-- nudge and save; a typed X/Y lands there; Escape and Done lock it; a fight's start
-- closes the move and nothing is written under the lockdown; and the same with
-- Manners: Combat off.
--
-- Every scenario name starts with "prompt-move:" so the mutations in
-- tests/mutations/prompt-move.py can name the one that has to catch them.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive

-- The prompt's centre follows what it saved once it sits on CENTER, as the client
-- would answer; before that it is at px, py.
local function ready(scenario, noModule)
	Mock.reset()
	Mock.class = "MAGE"
	Mock.screenWidth, Mock.screenHeight = 2000, 800
	local ns = load(scenario, noModule)
	if not ns then return nil end
	drive(scenario, ns)
	local prompt = ns.Prompt:GetButton()
	local p = ns.db.profile.prompt
	prompt.GetCenter = function()
		if p.point == "CENTER" and p.relPoint == "CENTER" then return 1000 + p.x, 400 + p.y end
		return 600, 100
	end
	ns.db.profile.moments.moveSnap, ns.db.profile.moments.moveGrid = true, true
	return ns, prompt, p
end

local function done()
	rawset(_G, "GetCursorPosition", nil)
	Mock.modifiers = {}
	Mock.inCombat = false
	Mock.reset()
end

local function unlock(ns)
	ns.addon:HandleSlash("unlock")
	return ns.Mover, ns.PromptMove
end

local function openScenario(scenario, noModule)
	local ns, prompt, p = ready(scenario, noModule)
	if not ns then return nil end
	if not ns.db.profile.enabled then ns.db.profile.enabled = true end
	return ns, prompt, p
end

do
	local scenario = "prompt-move: unlocking opens the grid, the bar, the outline and the keys for the buff prompt"
	local ns, prompt, p = openScenario(scenario)
	if ns then
		local Mover, PM = unlock(ns)
		if p.locked ~= false then fail(scenario, "unlock did not unlock") end
		if not (Mover and Mover.IsOpen(PM.host)) then
			fail(scenario, "unlocking the prompt opened no move")
		else
			local bar, grid, handle = Mover.Bar(true), Mover.Grid(), PM.Handle()
			if not (bar and bar:IsShown()) then fail(scenario, "no bar of tools while the prompt is moved") end
			if not (grid and grid:IsShown() and (grid.used or 0) > 0) then fail(scenario, "no grid while the prompt is moved") end
			if not (handle and handle:IsShown() and handle.moverArt and handle.moverArt:IsShown()) then
				fail(scenario, "the buff prompt wears no outline")
			elseif (handle.moverArt.name:GetText() or "") == "" then
				fail(scenario, "the outline on the buff prompt has no name")
			end
			local keys = Mover.Keys()
			if not (keys and keys:IsShown() and keys:IsKeyboardEnabled()) then fail(scenario, "the move takes no keys") end
			if not (bar and bar.done and bar.grid and bar.snap) then fail(scenario, "the bar has no Done, Grid or Snap") end
			-- The prompt casts nothing while it is unlocked, as before.
			if ns.Prompt:GetButton():GetAttribute("macrotext1") then fail(scenario, "an unlocked prompt holds a macro") end
		end
		-- Locked again: all of it comes down.
		ns.addon:HandleSlash("lock")
		if Mover.IsOpen() or Mover.Bar(true):IsShown() or Mover.Keys():IsShown() or PM.Handle():IsShown() then
			fail(scenario, "locking the prompt left the move up")
		end
	end
	done()
end

do
	local scenario = "prompt-move: a drag snaps to the middle of the screen with a guide and is saved"
	local ns, prompt, p = openScenario(scenario)
	if ns then
		local Mover, PM = unlock(ns)
		local h = PM.Handle()
		-- The prompt is at 600, 100: the cursor holds it, then goes 3 points off the middle.
		local cursor = { 600, 100 }
		rawset(_G, "GetCursorPosition", function() return cursor[1], cursor[2] end)
		h:GetScript("OnDragStart")(h)
		if not Mover.Dragging() then fail(scenario, "the drag did not start") end
		cursor[1], cursor[2] = 1000 + 3, 400 - 200 + 3
		Mover.Step()
		local gx = Mover.Guides()
		if gx ~= 0 then fail(scenario, "no guide line where it snapped to the middle: " .. tostring(gx)) end
		local at = prompt.points[#prompt.points]
		if not (at and at[3] == "BOTTOMLEFT" and at[4] == 1000) then
			fail(scenario, "the prompt does not follow the drag: " .. tostring(at and at[4]))
		end
		h:GetScript("OnDragStop")(h)
		if p.x ~= 0 then fail(scenario, "the drop was not kept on the middle: " .. tostring(p.x)) end
		if p.point ~= "CENTER" or p.relPoint ~= "CENTER" then fail(scenario, "the place is not kept from the middle of the screen") end
		if Mover.Guides() ~= nil then fail(scenario, "a guide line stays after the drop") end
		if p.locked ~= false or not Mover.IsOpen(PM.host) then fail(scenario, "a drop locked the prompt or ended the move") end
		-- Alt held: dragged freely.
		Mock.modifiers.alt = true
		cursor[1], cursor[2] = 1000, 400 + p.y
		h:GetScript("OnDragStart")(h)
		cursor[1] = cursor[1] + 4
		h:GetScript("OnDragStop")(h)
		Mock.modifiers.alt = nil
		if p.x ~= 4 then fail(scenario, "Alt did not let the prompt be placed without snapping: " .. tostring(p.x)) end
		ns.addon:HandleSlash("lock")
	end
	done()
end

do
	local scenario = "prompt-move: the arrow keys nudge the prompt, Shift ten, and it is saved"
	local ns, prompt, p = openScenario(scenario)
	if ns then
		local Mover, PM = unlock(ns)
		local h = PM.Handle()
		h:GetScript("OnMouseDown")(h, "LeftButton")
		if Mover.Selected() ~= h then fail(scenario, "a click did not pick the prompt") end
		local keys = Mover.Keys()
		Mover.KeyDown(keys, "RIGHT")
		if p.x ~= -399 or p.y ~= -300 then fail(scenario, "Right did not nudge the prompt a point: " .. tostring(p.x) .. ", " .. tostring(p.y)) end
		if keys._propagate ~= false then fail(scenario, "an arrow nudging the prompt still went on to the game") end
		Mock.modifiers.shift = true
		Mover.KeyDown(keys, "UP")
		Mock.modifiers.shift = nil
		if p.y ~= -290 then fail(scenario, "Shift+Up did not nudge the prompt ten points: " .. tostring(p.y)) end
		Mover.KeyDown(keys, "W")
		if keys._propagate ~= true then fail(scenario, "a key the move does not use was kept from the game") end
		-- Off the edge of the screen: refused.
		p.x, p.y = -1000 + 110, 0
		ns.Prompt:ApplyStyle()
		prompt:SetSize(220, 44)
		local before = p.x
		Mover.KeyDown(keys, "LEFT")
		if p.x ~= before then fail(scenario, "a nudge took the prompt off the screen: " .. tostring(p.x)) end
		ns.addon:HandleSlash("lock")
	end
	done()
end

do
	local scenario = "prompt-move: a right-click types the prompt's place from the middle of the screen"
	local ns, prompt, p = openScenario(scenario)
	if ns then
		local Mover, PM = unlock(ns)
		local h = PM.Handle()
		h:GetScript("OnMouseUp")(h, "RightButton")
		local panel = Mover.Panel()
		if not (panel and panel:IsShown()) then
			fail(scenario, "a right-click on the prompt opens no place to type")
		else
			if not Mover.IsOpen(PM.host) then fail(scenario, "a right-click ended the move") end
			panel.x:SetText("-420")
			panel.y:SetText("250")
			Mover.ApplyPanel()
			if not (p.x == -420 and p.y == 250 and p.point == "CENTER") then
				fail(scenario, "the typed place was not kept: " .. tostring(p.x) .. ", " .. tostring(p.y))
			end
			panel.x:SetText("abc")
			Mover.ApplyPanel()
			if p.x ~= -420 then fail(scenario, "a typed place that is no number moved the prompt") end
			panel.back:GetScript("OnClick")(panel.back)
			local d = ns.defaults.profile.prompt
			if not (p.x == d.x and p.y == d.y and p.point == d.point) then fail(scenario, "Reset position did not put the prompt back") end
		end
		ns.addon:HandleSlash("lock")
	end
	done()
end

do
	local scenario = "prompt-move: Escape and Done lock the prompt and end the move"
	local ns, prompt, p = openScenario(scenario)
	if ns then
		local Mover, PM = unlock(ns)
		local keys = Mover.Keys()
		Mover.KeyDown(keys, "ESCAPE")
		if p.locked ~= true then fail(scenario, "Escape left the prompt unlocked") end
		if Mover.IsOpen() then fail(scenario, "Escape did not end the move") end
		if keys:IsShown() or keys:IsKeyboardEnabled() then fail(scenario, "the keys stay taken after the move") end
		if Mover.Bar(true):IsShown() or (Mover.Grid() and Mover.Grid():IsShown()) or PM.Handle():IsShown() then
			fail(scenario, "the tools stay up after Escape")
		end
		unlock(ns)
		local bar = Mover.Bar(true)
		bar.done:GetScript("OnClick")(bar.done)
		if p.locked ~= true or Mover.IsOpen() then fail(scenario, "Done did not lock the prompt") end
	end
	done()
end

do
	local scenario = "prompt-move: a fight's start closes the move, and nothing is written under the lockdown"
	local ns, prompt, p = openScenario(scenario)
	if ns then
		local Mover, PM = unlock(ns)
		local h = PM.Handle()
		rawset(_G, "GetCursorPosition", function() return 600, 100 end)
		h:GetScript("OnDragStart")(h)
		-- The pull, before the lockdown.
		Mock.inCombat = false
		ns.addon:PLAYER_REGEN_DISABLED()
		if Mover.IsOpen() or Mover.Dragging() then fail(scenario, "a fight's start left the move or the drag going") end
		-- The pull's own repaint, still before the lockdown, does not open it again.
		ns.Prompt:ApplyStyle()
		if Mover.IsOpen() then fail(scenario, "the pull's repaint opened the move again") end
		local keys = Mover.Keys()
		if keys:IsShown() or keys:IsKeyboardEnabled() then fail(scenario, "a fight began with the move holding the keys") end
		if Mover.Bar(true):IsShown() or (Mover.Grid() and Mover.Grid():IsShown()) or h:IsShown() then
			fail(scenario, "the tools stay up into the fight")
		end
		-- The lockdown: nothing is written on the secure button or the saved place.
		Mock.inCombat = true
		local writes = 0
		local setPoint, clear = prompt.SetPoint, prompt.ClearAllPoints
		prompt.SetPoint = function(self, ...) writes = writes + 1 return setPoint(self, ...) end
		prompt.ClearAllPoints = function(self, ...) writes = writes + 1 return clear(self, ...) end
		local x, y, locked = p.x, p.y, p.locked
		Mover.KeyDown(keys, "RIGHT")
		Mover.KeyDown(keys, "ESCAPE")
		h:GetScript("OnDragStart")(h)
		if Mover.Dragging() then fail(scenario, "a drag started in a fight") end
		ns.Prompt:ApplyStyle()
		if writes > 0 then fail(scenario, "the button was moved under the lockdown") end
		if p.x ~= x or p.y ~= y or p.locked ~= locked then fail(scenario, "a place or the lock was written in the fight") end
		if Mover.IsOpen() then fail(scenario, "the move opened in a fight") end
		prompt.SetPoint, prompt.ClearAllPoints = setPoint, clear
		-- Nothing waits for the end of the fight but the end itself.
		ns.Prompt.pendingStyle = nil
		-- The fight ended the move cleanly: the prompt was locked, so nothing comes back
		-- when it is over.
		Mock.inCombat = false
		ns.addon:PLAYER_REGEN_ENABLED()
		if Mover.IsOpen(PM.host) then fail(scenario, "the move came back after the fight") end
		if p.locked ~= true then fail(scenario, "a fight left the prompt unlocked") end
	end
	done()
end

do
	local scenario = "prompt-move: with Manners: Combat off the prompt still moves"
	local ns, prompt, p = openScenario(scenario, true)
	if ns then
		if ns.Moments then fail(scenario, "SKIPPED -- the combat module loaded") end
		local Mover, PM = unlock(ns)
		if not (Mover and Mover.IsOpen(PM.host)) then
			fail(scenario, "no move for the prompt without the combat module")
		else
			local h = PM.Handle()
			h:GetScript("OnMouseDown")(h, "LeftButton")
			Mover.KeyDown(Mover.Keys(), "RIGHT")
			if p.x ~= -399 then fail(scenario, "no nudge without the combat module: " .. tostring(p.x)) end
			local keys = Mover.Keys()
			Mover.KeyDown(keys, "ESCAPE")
			if p.locked ~= true or Mover.IsOpen() then fail(scenario, "Escape did not lock without the combat module") end
		end
	end
	done()
end

-- Two warrior cards beside the prompt: one move for the prompt and the cards.
local function warrior(scenario)
	Mock.reset()
	Mock.class = "WARRIOR"
	Mock.knownSpells = { [6552] = true, [72] = true }
	Mock.screenWidth, Mock.screenHeight = 2000, 800
	local ns = load(scenario)
	if not ns then return nil end
	drive(scenario, ns)
	ns.Guard("probe combat actions", ns.ProbeCapabilities)
	local pummel, bash = ns.caps.moments.byKey["combat-interrupt-pummel"], ns.caps.moments.byKey["combat-interrupt-shield-bash"]
	if not (pummel and bash) then fail(scenario, "SKIPPED -- both interrupts were not learned") return nil end
	ns.db.profile.moments["combat-interrupt-pummel"], ns.db.profile.moments["combat-interrupt-shield-bash"] = true, true
	ns.db.profile.moments.layout = "row"
	ns.db.profile.moments.places, ns.db.profile.moments.promptX, ns.db.profile.moments.promptY = nil, nil, nil
	local prompt, p = ns.Prompt:GetButton(), ns.db.profile.prompt
	prompt.GetCenter = function()
		if p.point == "CENTER" and p.relPoint == "CENTER" then return 1000 + p.x, 400 + p.y end
		return 600, 100
	end
	ns.Moments:Refresh()
	return ns, ns.Moments:Slot(pummel.row.slot), p
end

do
	local scenario = "prompt-move: Move the prompt and Move the cards are one move, shown together, closed by one Done"
	local ns, a, p = warrior(scenario)
	if ns then
		local Mover, PM = ns.Mover, ns.PromptMove
		-- The prompt's unlock brings the cards up with it.
		ns.addon:HandleSlash("unlock")
		if not (Mover.IsOpen(PM.host) and ns.Moments.Moving()) then
			fail(scenario, "unlocking the prompt did not show the cards in the same move")
		end
		local h = PM.Handle()
		if not (h:IsShown() and a.handle and a.handle:IsShown() and a.handle.moverArt:IsShown()) then
			fail(scenario, "the prompt and a card are not both outlined")
		end
		-- Picking a box makes the keys and the readout act on it.
		a.handle:GetScript("OnMouseDown")(a.handle, "LeftButton")
		local bar = Mover.Bar(true)
		if not ((bar.coords:GetText() or ""):find(",", 1, true)) then fail(scenario, "no coordinates for the picked box") end
		local reset = bar.extras and bar.extras.reset
		if not (reset and reset:IsShown()) then fail(scenario, "no Reset all on the shared bar") end
		if bar.extras.layout then fail(scenario, "Each where I drag it is still on the bar") end
		bar.done:GetScript("OnClick")(bar.done)
		if p.locked ~= true or Mover.IsOpen() or ns.Moments.Previewing() then fail(scenario, "Done left the prompt unlocked or the cards up") end
		-- The cards' button unlocks the prompt into the same move.
		ns.Moments.TogglePreview()
		if p.locked ~= false or not Mover.IsOpen(PM.host) or not h:IsShown() then
			fail(scenario, "Move the cards did not put the buff prompt in the move")
		end
		ns.Moments.TogglePreview()
		if p.locked ~= true or ns.Moments.Previewing() or Mover.IsOpen() then fail(scenario, "ending Move the cards left the prompt unlocked") end
	end
	done()
end
