-- Manners -- moving the combat cards (Move the cards on the Combat page).
--
-- The move is the preview of Moments.lua with the core's move tools round it (the
-- core's Prompt/Move.lua, ns.Mover, which the buff prompt's own move uses too), out
-- of a fight only. This file keeps what is the cards' own: what a card is to the
-- tools, what it snaps to, how its place is kept, the bar's Reset all and Each where
-- I drag it, and the outline of the buff prompt. The tools are:
--
--   bar      a small bar at the top of the screen: what is moved, how, and Grid,
--            Snap, Each where I drag it, Reset all and Done. It can be dragged out
--            of the way.
--   grid     a light grid drawn from the middle of the screen, behind the UI.
--   movers   each card (Each where I drag it), or the row's first card (In a row,
--            All in one spot), wears an outline and its name; the buff prompt's
--            place is outlined too, since no card may sit on it.
--   snap     a drag snaps to the other cards' edges and centres (or just beside
--            them, a row's gap apart), to the buff prompt's, to the middle of the
--            screen, then to the grid; a guide line shows what it snapped to. Alt
--            held drags freely.
--   keys     the arrow keys nudge the card last clicked (or the one under the
--            pointer) a point, ten with Shift; Escape ends the move. Only those
--            keys are taken: every other key goes on to the game.
--   panel    a right-click on a card: its place typed in, from the buff prompt's
--            centre, and the card back in the row.
--
-- A card can never be left on another card or on the buff prompt (Blizzard does
-- not let an addon change which is on top in a fight): a drop or a typed place
-- is put just clear (Moments.SaveCardAt), a nudge onto one is refused. Places are
-- whole points from the buff prompt's centre, as they always were.
--
-- COMBAT: a fight's start ends the move before the lockdown (Moments:Take ->
-- Refresh -> ClosePreview -> Close): the keys are let go, the drag dropped
-- unsaved, everything hidden. SetPropagateKeyboardInput is never called in a
-- fight. Nothing here runs while the cards are not being moved: the drag's
-- OnUpdate frame is shown only during a drag.

local ns = assert(MannersAPI and MannersAPI:ModuleContext("combat"), "Manners module API is missing")
local L = ns.L
local Moments = assert(ns.Moments, "Moments.lua loads first")
local Mover = assert(ns.Mover, "the core's move tools load first")
local PromptMove = assert(ns.PromptMove, "the core's move tools load first")
local InCombatLockdown = _G.InCombatLockdown

local Move = {}
Moments.Move = Move

-- The tools themselves are the core's (Prompt/Move.lua); the names stay here.
Move.SNAP, Move.GAP, Move.GRID, Move.STEP, Move.BIG = Mover.SNAP, Mover.GAP, Mover.GRID, Mover.STEP, Mover.BIG
Move.GridOn, Move.SnapOn, Move.Snap = Mover.GridOn, Mover.SnapOn, Mover.Snap
Move.Paint, Move.Selected, Move.Grid, Move.Guides = Mover.Paint, Mover.Selected, Mover.Grid, Mover.Guides
Move.Step, Move.Cancel, Move.Dragging, Move.Nudge = Mover.Step, Mover.Cancel, Mover.Dragging, Mover.Nudge
Move.KeyDown, Move.Keys, Move.Panel, Move.FillPanel = Mover.KeyDown, Mover.Keys, Mover.Panel, Mover.FillPanel
Move.ApplyPanel, Move.OpenPanel, Move.Bar = Mover.ApplyPanel, Mover.OpenPanel, Mover.Bar

local free = false
local movers = {}

local function Profile() return ns.db and ns.db.profile end

-- What a mover snaps to: the buff prompt, and for a card each other card on show;
-- the screen round the buff prompt (left, right, bottom, top); its middle.
local function Targets(slot)
	local hw, hh, screen = Moments.Around()
	local boxes = {}
	if hw then boxes[1] = { 0, 0, hw, hh } end
	if slot then
		for n = 1, Moments.MAX do
			local o = Moments:Slot(n)
			if o and o ~= slot and o.armed and o.placedAt and o.placedSize and o.button:IsShown() then
				boxes[#boxes + 1] = { o.placedAt[1], o.placedAt[2], o.placedSize[1] / 2, o.placedSize[2] / 2 }
			end
		end
	end
	local centre = screen and { (screen[1] + screen[2]) / 2, (screen[3] + screen[4]) / 2 }
	return boxes, screen, centre
end
Move.Targets = Targets

---------------------------------------------------------------------------
-- what a card, or the row, is to the tools
---------------------------------------------------------------------------

local function Name(slot)
	return slot and tostring(slot.name or slot.row.key) or L["Combat prompt"]
end

-- The spec the tools take for a card's handle (slot) or the row's drag frame (nil).
local function SpecFor(frame, slot)
	local spec = {}
	function spec.name() return Name(slot) end
	function spec.where()
		if slot then return slot.placedAt end
		return Moments.rowAt
	end
	function spec.size()
		if slot and slot.placedSize then return slot.placedSize[1], slot.placedSize[2] end
	end
	function spec.origin() return Moments.PromptCentre() end
	function spec.canDrag() return Moments.Previewing() end
	function spec.targets() return Targets(slot) end
	if slot then
		-- Built once for a drag: what a card would sit on there.
		function spec.hit() return (Moments.Hitter(slot)) end
		spec.nudgeHit = spec.hit
		function spec.save(x, y) return Moments.SaveCardAt(slot, x, y) end
		function spec.back() Moments.ForgetCard(slot) end
		spec.backLabel = L["Back in the row"]
		-- The card follows its handle while it is dragged.
		function spec.follow(handle)
			local b = slot.button
			b:ClearAllPoints()
			b:SetPoint("CENTER", handle, "CENTER", 0, 0)
		end
	else
		-- The row has only the screen's edge to keep to.
		function spec.nudgeHit()
			local _, _, screen = Moments.Around()
			local W, H = frame:GetWidth(), frame:GetHeight()
			return function(x, y)
				if screen and (x - W / 2 < screen[1] or x + W / 2 > screen[2] or y - H / 2 < screen[3] or y + H / 2 > screen[4]) then
					return false
				end
				return nil
			end
		end
		function spec.save(x, y) return Moments.SaveRowAt(x, y) end
		function spec.back() Moments.ForgetRow() end
		spec.backLabel = L["Reset"]
	end
	spec.hint = L["From the buff prompt's centre, in points: right and up are positive."]
	-- A drag let go of unsaved: the cards go back to their places.
	function spec.restore()
		local db = Profile()
		if db then Moments.Place(db.prompt) end
	end
	-- A preview shown for a look or a setting ends with a right-click.
	function spec.closeClick()
		if Moments.Previewing() and Moments.EndPreview then Moments.EndPreview() end
	end
	return spec
end

---------------------------------------------------------------------------
-- the bar's own buttons
---------------------------------------------------------------------------

-- Each where I drag it, from the bar: the layout is put at "free" and every card
-- is seeded where it sits now, so nothing jumps; off, the layout the player had.
local before, seeded

local function SetFree(on)
	local db = Profile()
	local moments = db and db.moments
	if InCombatLockdown() or type(moments) ~= "table" then return end
	if on then
		if moments.layout == "free" then return end
		before, seeded = moments.layout, {}
		moments.layout = "free"
		moments.places = type(moments.places) == "table" and moments.places or {}
		for n = 1, Moments.MAX do
			local slot = Moments:Slot(n)
			local key = slot and slot.row and slot.row.key
			if key and slot.armed and slot.placedAt and not moments.places[key] then
				moments.places[key] = { x = slot.placedAt[1], y = slot.placedAt[2] }
				seeded[key] = moments.places[key]
			end
		end
	else
		if moments.layout ~= "free" then return end
		moments.layout = (before == "stack") and "stack" or "row"
		-- The places only seeded, never moved, go with it.
		for key, at in pairs(seeded or {}) do
			if moments.places and moments.places[key] == at then moments.places[key] = nil end
		end
		if type(moments.places) == "table" and next(moments.places) == nil then moments.places = nil end
		before, seeded = nil, nil
	end
	Moments.Place(db.prompt)
	if ns.RefreshOptionsDisplay then ns.Guard("options repaint", ns.RefreshOptionsDisplay) end
end
Move.SetFree = SetFree

local function How()
	return free
		and L["Drag each card to its place. Arrow keys nudge the one you clicked (Shift: 10). Right-click a card to type its place. Hold Alt to drag without snapping."]
		or L["Drag the first card: the others follow it in a row. Arrow keys nudge it (Shift: 10). Right-click it to type its place. Hold Alt to drag without snapping."]
end

-- The cards share the move with the buff prompt: the same bar, grid, keys and Done
-- (Prompt/Move.lua). What is theirs goes in with them: Reset all, Each where I drag it.
PromptMove.RegisterPartner({
	active = function() return Moments.Moving() end,
	start = function() Moments.Preview(true, true) end,
	stop = function() Moments.EndPreview() end,
	title = L["Moving the combat cards"],
	how = How,
	extras = {
		{ key = "reset", text = L["Reset all"], width = 90, func = function()
			if Moments:ResetPosition() then Moments.Preview(true, true) end
		end },
		{ key = "layout", side = "left", text = L["Each where I drag it"], width = 150,
			on = function() return free end,
			func = function() SetFree(not free) end },
	},
})

---------------------------------------------------------------------------
-- the movers
---------------------------------------------------------------------------

-- A card's handle, or the row's drag frame (slot nil), made a mover.
function Move.Dress(frame, slot)
	if frame.moverArt then return end
	frame.moverSlot = slot
	Mover.Dress(frame, SpecFor(frame, slot))
	movers[#movers + 1] = frame
end

-- From every Place (Moments.lua): the tools up while the cards are moved, else down.
function Move.Show(on, isFree)
	if not on or InCombatLockdown() then return Move.Close() end
	free = isFree == true
	-- The buff prompt is unlocked into the same move, and outlined by it.
	PromptMove.Join()
	Mover.Open(PromptMove.host)
	for _, frame in ipairs(movers) do
		local slot = frame.moverSlot
		local shown = frame:IsShown() and frame:IsMouseEnabled() and (slot ~= nil) == free
		frame.moverArt:SetShown(shown)
		if shown then
			frame.moverArt.name:SetText(Name(slot))
			Mover.Paint(frame)
		else
			Mover.Deselect(frame)
		end
	end
end

function Move.Open() return Moments.Moving() and Mover.IsOpen(PromptMove.host) end

-- The move over (Done, Escape, a fight's start before the lockdown, the preview
-- ended): the drag dropped unsaved, the keys let go, the tools hidden.
function Move.Close()
	if Mover.IsOpen(PromptMove.host) then
		Mover.Close(true)
	elseif Mover.Dragging() then
		Mover.Cancel()
	end
	before, seeded = nil, nil
end
