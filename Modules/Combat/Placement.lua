-- Manners -- moving the combat cards (Move the cards on the Combat page).
--
-- The move is the preview of Moments.lua with tools round it, out of a fight only:
--
--   bar      a small bar at the top of the screen: what is moved, how, and Grid,
--            Snap, Reset all and Done. It can be dragged out of the way.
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
local InCombatLockdown = _G.InCombatLockdown
local GetTime = _G.GetTime

local Move = {}
Moments.Move = Move

-- How near a snap takes hold, a card's gap beside another (Moments' ROW_GAP),
-- the grid's spacing, and a nudge: a point, ten with Shift.
local SNAP, GAP, GRID, STEP, BIG = 8, 6, 32, 1, 10
Move.SNAP, Move.GAP, Move.GRID, Move.STEP, Move.BIG = SNAP, GAP, GRID, STEP, BIG
local GOLD = { 1, 0.82, 0 }

local open, free = false, false
local selected, hovered, drag
local bar, grid, guides, panel, keys, driver, promptBox
local movers = {}

local function Profile() return ns.db and ns.db.profile end
local function Saved()
	local db = Profile()
	return db and type(db.moments) == "table" and db.moments or {}
end
function Move.GridOn() return Saved().moveGrid ~= false end
function Move.SnapOn() return Saved().moveSnap ~= false end
local function Round(v) return math.floor(v + 0.5) end

local function Say(text)
	if bar and bar.status then bar.status:SetText(text or "") end
end

---------------------------------------------------------------------------
-- snapping: pure, in the cards' units from the buff prompt's centre
---------------------------------------------------------------------------

-- One axis. v is the card's centre, half its half size; a box is { cx, cy, hw, hh }
-- (i = 1 for x, 2 for y); centre the screen's middle on this axis. The nearest of:
-- an edge or the centre lined up with a box's, an edge a gap beside a box, the
-- screen's middle; else, with the grid on, an edge or the centre on a grid line.
-- Returns where the centre goes and the line to draw (nil for none).
local function Axis(v, half, boxes, i, centre, gridOn)
	local best, bestD, line
	local function Try(o, t, shown)
		local d = math.abs(v + o - t)
		if d <= SNAP and (not bestD or d < bestD) then best, bestD, line = t - o, d, shown end
	end
	for _, b in ipairs(boxes) do
		local c, h = b[i], b[i + 2]
		Try(-half, c - h, c - h)
		Try(0, c, c)
		Try(half, c + h, c + h)
		Try(-half, c + h + GAP, c + h + GAP)
		Try(half, c - h - GAP, c - h - GAP)
	end
	if centre then
		Try(-half, centre, centre)
		Try(0, centre, centre)
		Try(half, centre, centre)
	end
	if best then return best, line end
	if gridOn and centre then
		Try(-half, centre + Round((v - half - centre) / GRID) * GRID, nil)
		Try(0, centre + Round((v - centre) / GRID) * GRID, nil)
		Try(half, centre + Round((v + half - centre) / GRID) * GRID, nil)
	end
	if best then return best, nil end
	return v, nil
end

-- Where a W x H card dragged to x, y lands, and the guide lines (nil, nil for none).
-- centre is { x, y } of the screen's middle, nil where the client cannot say.
function Move.Snap(x, y, W, H, boxes, centre, gridOn)
	local gx, gy
	x, gx = Axis(x, W / 2, boxes, 1, centre and centre[1], gridOn)
	y, gy = Axis(y, H / 2, boxes, 2, centre and centre[2], gridOn)
	return x, y, gx, gy
end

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
-- the movers' look
---------------------------------------------------------------------------

local function Edge(art, a, b)
	local t = art:CreateTexture(nil, "OVERLAY")
	t:SetPoint(a, art, a, 0, 0)
	t:SetPoint(b, art, b, 0, 0)
	return t
end

-- A plain outlined box with a name over it, on `frame` (a mover or the buff
-- prompt's outline): fill, four 1-point edges, name and place.
local function Outline(frame)
	local art = CreateFrame("Frame", nil, frame)
	art:SetAllPoints(frame)
	art.fill = art:CreateTexture(nil, "BACKGROUND")
	art.fill:SetAllPoints(art)
	art.edges = { Edge(art, "TOPLEFT", "TOPRIGHT"), Edge(art, "BOTTOMLEFT", "BOTTOMRIGHT"),
		Edge(art, "TOPLEFT", "BOTTOMLEFT"), Edge(art, "TOPRIGHT", "BOTTOMRIGHT") }
	art.edges[1]:SetHeight(1)
	art.edges[2]:SetHeight(1)
	art.edges[3]:SetWidth(1)
	art.edges[4]:SetWidth(1)
	art.name = art:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	art.name:SetPoint("BOTTOMLEFT", art, "TOPLEFT", 1, 3)
	art.where = art:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	art.where:SetPoint("BOTTOMRIGHT", art, "TOPRIGHT", -1, 3)
	art:Hide()
	return art
end

local function Colour(art, r, g, b, a, fill)
	for _, t in ipairs(art.edges) do t:SetColorTexture(r, g, b, a) end
	art.fill:SetColorTexture(r, g, b, fill)
end

local function Where(frame)
	if frame.moverSlot then return frame.moverSlot.placedAt end
	return Moments.rowAt
end

local function SizeOf(frame)
	local slot = frame.moverSlot
	if slot and slot.placedSize then return slot.placedSize[1], slot.placedSize[2] end
	return frame:GetWidth(), frame:GetHeight()
end

-- Gold at rest, white under the pointer or picked, red over what it may not sit on.
local function Paint(frame)
	local art = frame.moverArt
	if not art then return end
	local wrong = (drag and drag.frame == frame and drag.onto ~= nil) or (frame.flashUntil and GetTime() < frame.flashUntil)
	if wrong then
		Colour(art, 1, 0.25, 0.2, 1, 0.18)
	elseif frame == selected then
		Colour(art, 1, 1, 1, 1, 0.14)
	elseif frame == hovered then
		Colour(art, 1, 1, 1, 0.85, 0.08)
	else
		Colour(art, GOLD[1], GOLD[2], GOLD[3], 0.75, 0.05)
	end
	local at = drag and drag.frame == frame and { drag.x, drag.y } or Where(frame)
	if at and (frame == selected or (drag and drag.frame == frame)) then
		art.where:SetText(("%d, %d"):format(Round(at[1]), Round(at[2])))
	else
		art.where:SetText("")
	end
end
Move.Paint = Paint

local function Select(frame)
	local was = selected
	selected = frame
	if was and was ~= frame then Paint(was) end
	if frame then Paint(frame) end
end
function Move.Selected() return selected end

---------------------------------------------------------------------------
-- the grid and the guides
---------------------------------------------------------------------------

local function Line(parent, layer)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND")
	t:Hide()
	return t
end

local function Vertical(t, parent, x)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, 0)
	t:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, 0)
	t:SetWidth(1)
	t:Show()
end

local function Horizontal(t, parent, y)
	t:ClearAllPoints()
	t:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, y)
	t:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, y)
	t:SetHeight(1)
	t:Show()
end

-- Lines every GRID points out from the middle of the screen, the middle ones
-- brighter. Drawn again only when the screen's size changed.
local function DrawGrid()
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	if type(sw) ~= "number" or type(sh) ~= "number" or sw <= 0 or sh <= 0 then return end
	if not grid then
		grid = CreateFrame("Frame", "MannersCardGrid", UIParent)
		grid:SetAllPoints(UIParent)
		grid:SetFrameStrata("BACKGROUND")
		grid:EnableMouse(false)
		grid.lines = {}
		grid:Hide()
	end
	if grid.w == sw and grid.h == sh then return end
	grid.w, grid.h = sw, sh
	for _, t in ipairs(grid.lines) do t:Hide() end
	local used = 0
	local function Put(vertical, at, middle)
		used = used + 1
		local t = grid.lines[used]
		if not t then
			t = Line(grid)
			grid.lines[used] = t
		end
		if vertical then Vertical(t, grid, at) else Horizontal(t, grid, at) end
		t:SetColorTexture(1, 1, 1, middle and 0.35 or 0.09)
	end
	local cx, cy = sw / 2, sh / 2
	for k = 0, math.ceil(cx / GRID) do
		Put(true, cx + k * GRID, k == 0)
		if k > 0 then Put(true, cx - k * GRID, false) end
	end
	for k = 0, math.ceil(cy / GRID) do
		Put(false, cy + k * GRID, k == 0)
		if k > 0 then Put(false, cy - k * GRID, false) end
	end
	grid.used = used
end

local function Guides(gx, gy, px, py)
	if not guides then
		if gx == nil and gy == nil then return end
		guides = CreateFrame("Frame", nil, UIParent)
		guides:SetAllPoints(UIParent)
		guides:SetFrameStrata("TOOLTIP")
		guides:EnableMouse(false)
		guides.x, guides.y = Line(guides, "OVERLAY"), Line(guides, "OVERLAY")
		guides.x:SetColorTexture(0.3, 0.9, 1, 0.8)
		guides.y:SetColorTexture(0.3, 0.9, 1, 0.8)
	end
	if gx and px then Vertical(guides.x, guides, px + gx) else guides.x:Hide() end
	if gy and py then Horizontal(guides.y, guides, py + gy) else guides.y:Hide() end
	guides.gx, guides.gy = gx, gy
end
function Move.Grid() return grid end

function Move.Guides()
	if not guides then return nil, nil end
	return guides.gx, guides.gy
end

---------------------------------------------------------------------------
-- dragging
---------------------------------------------------------------------------

local function Cursor()
	local get = _G.GetCursorPosition
	if type(get) ~= "function" then return nil end
	local x, y = get()
	local s = UIParent:GetEffectiveScale()
	if type(x) ~= "number" or type(y) ~= "number" or type(s) ~= "number" or s <= 0 then return nil end
	return x / s, y / s
end

-- Where the drag has the mover now, snapped and kept on the screen.
local function Step()
	local d = drag
	if not d then return end
	if InCombatLockdown() then return Move.Cancel() end
	local x, y
	local cx, cy
	if d.cursor then cx, cy = Cursor() end
	if cx then
		x, y = cx + d.dx - d.px, cy + d.dy - d.py
	else
		-- No pointer to follow (the frame was moved for us): where it is now.
		local fx, fy = d.frame:GetCenter()
		if type(fx) ~= "number" or type(fy) ~= "number" then return end
		x, y = fx - d.px, fy - d.py
	end
	local gx, gy
	if Move.SnapOn() and not (IsAltKeyDown and IsAltKeyDown()) then
		x, y, gx, gy = Move.Snap(x, y, d.W, d.H, d.boxes, d.centre, open and Move.GridOn())
	end
	local s = d.screen
	if s then
		x = math.max(s[1] + d.W / 2, math.min(s[2] - d.W / 2, x))
		y = math.max(s[3] + d.H / 2, math.min(s[4] - d.H / 2, y))
	end
	d.x, d.y = x, y
	if cx then
		d.frame:ClearAllPoints()
		d.frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", d.px + x, d.py + y)
	end
	Guides(gx, gy, d.px, d.py)
	if d.hit then d.onto = d.hit(x, y) end
	Paint(d.frame)
end
Move.Step = Step

local function DragStart(self)
	if drag or InCombatLockdown() or not Moments.Previewing() then return end
	local at = Where(self)
	local px, py = Moments.PromptCentre()
	if not (at and px) then return end
	local slot = self.moverSlot
	local W, H = SizeOf(self)
	local boxes, screen, centre = Targets(slot)
	local cx, cy = Cursor()
	drag = { frame = self, slot = slot, px = px, py = py, x = at[1], y = at[2], W = W, H = H,
		boxes = boxes, screen = screen, centre = centre, cursor = cx ~= nil,
		dx = cx and (px + at[1] - cx) or 0, dy = cy and (py + at[2] - cy) or 0,
		hit = slot and Moments.Hitter(slot) or nil }
	Select(self)
	if panel then panel:Hide() end
	self:ClearAllPoints()
	self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", px + at[1], py + at[2])
	if slot then
		-- The card follows its handle while it is dragged.
		local b = slot.button
		b:ClearAllPoints()
		b:SetPoint("CENTER", self, "CENTER", 0, 0)
	end
	if not driver then
		driver = CreateFrame("Frame")
		driver:SetScript("OnUpdate", Step)
	end
	driver:Show()
end

-- The drop: kept where it landed (a card just clear of what it would sit on).
local function DragStop(self)
	if not (drag and drag.frame == self) then return end
	Step()
	local d = drag
	if not d then return end
	drag = nil
	if driver then driver:Hide() end
	Guides(nil, nil)
	if InCombatLockdown() then return end
	if d.slot then
		local _, onto = Moments.SaveCardAt(d.slot, d.x, d.y)
		if onto then Say(L["Moved just clear of %s: a card under another can't be clicked in a fight."]:format(onto)) end
	else
		Moments.SaveRowAt(d.x, d.y)
	end
	Paint(self)
end

-- A drag let go of unsaved (a fight, the move ended): the cards go back to their places.
function Move.Cancel()
	local d = drag
	drag = nil
	if driver then driver:Hide() end
	Guides(nil, nil)
	if d and not InCombatLockdown() then
		local db = Profile()
		if db then Moments.Place(db.prompt) end
	end
end
function Move.Dragging() return drag ~= nil end

---------------------------------------------------------------------------
-- nudging and typed places
---------------------------------------------------------------------------

local function Flash(frame)
	frame.flashUntil = GetTime() + 0.6
	Paint(frame)
	local timer = _G.C_Timer
	if type(timer) == "table" and type(timer.After) == "function" then
		timer.After(0.65, function() Paint(frame) end)
	end
end

-- A card or the row moved by dx, dy points. A card is never nudged onto another
-- card or the buff prompt, nor off the screen: it stays and says why.
function Move.Nudge(frame, dx, dy)
	if not frame or InCombatLockdown() then return false end
	local at = Where(frame)
	if not at then return false end
	local x, y = at[1] + dx, at[2] + dy
	local slot = frame.moverSlot
	if slot then
		local onto = (Moments.Hitter(slot))(x, y)
		if onto ~= nil then
			Flash(frame)
			Say(L["It can't go there: it would sit on %s."]:format(onto or L["the edge of the screen"]))
			return false
		end
		Moments.SaveCardAt(slot, x, y)
	else
		local _, _, screen = Moments.Around()
		local W, H = SizeOf(frame)
		if screen and (x - W / 2 < screen[1] or x + W / 2 > screen[2] or y - H / 2 < screen[3] or y + H / 2 > screen[4]) then
			Flash(frame)
			Say(L["It can't go there: it would sit on %s."]:format(L["the edge of the screen"]))
			return false
		end
		Moments.SaveRowAt(x, y)
	end
	Say("")
	Paint(frame)
	if panel and panel:IsShown() and panel.frame == frame then Move.FillPanel() end
	return true
end

local ARROWS = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }

-- The move's keys: the arrows and Escape, nothing else; never in a fight.
local function KeyDown(self, key)
	if InCombatLockdown() then return end
	if key == "ESCAPE" then
		self:SetPropagateKeyboardInput(false)
		if panel and panel:IsShown() then
			panel:Hide()
		elseif Moments.EndPreview then
			ns.Guard("moments", Moments.EndPreview)
		end
		return
	end
	local arrow = ARROWS[key]
	local target = selected or hovered
	if arrow and target and not drag then
		self:SetPropagateKeyboardInput(false)
		local step = (IsShiftKeyDown and IsShiftKeyDown()) and BIG or STEP
		ns.Guard("moments", Move.Nudge, target, arrow[1] * step, arrow[2] * step)
		return
	end
	self:SetPropagateKeyboardInput(true)
end
Move.KeyDown = KeyDown

local function Keys()
	if keys then return keys end
	keys = CreateFrame("Frame", "MannersCardMoveKeys", UIParent)
	keys:SetScript("OnKeyDown", KeyDown)
	keys:SetScript("OnKeyUp", function(self)
		if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end
	end)
	keys:Hide()
	return keys
end
function Move.Keys() return keys end

local function Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	b:SetScript("OnClick", function() ns.Guard("moments", onClick) end)
	return b
end

local function Plate(frame)
	local plate = frame:CreateTexture(nil, "BACKGROUND")
	plate:SetAllPoints()
	plate:SetColorTexture(0.05, 0.04, 0.03, 0.94)
	local rim = frame:CreateTexture(nil, "BORDER")
	rim:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	rim:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	rim:SetHeight(2)
	rim:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
end

local function Box(parent, label)
	local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetText(label)
	local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	box:SetSize(64, 20)
	box:SetAutoFocus(false)
	box:SetMaxLetters(6)
	box:SetPoint("LEFT", text, "RIGHT", 8, 0)
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
		ns.Guard("moments", Move.ApplyPanel)
	end)
	return text, box
end

local function Panel()
	if panel then return panel end
	panel = CreateFrame("Frame", "MannersCardPlace", UIParent)
	panel:SetSize(260, 128)
	panel:SetFrameStrata("TOOLTIP")
	panel:SetFrameLevel(80)
	panel:SetClampedToScreen(true)
	panel:EnableMouse(true)
	Plate(panel)
	panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -8)
	panel.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.hint:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -4)
	panel.hint:SetWidth(240)
	panel.hint:SetJustifyH("LEFT")
	panel.hint:SetText(L["From the buff prompt's centre, in points: right and up are positive."])
	local xl, xb = Box(panel, "X")
	xl:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -58)
	local yl, yb = Box(panel, "Y")
	yl:SetPoint("LEFT", xb, "RIGHT", 18, 0)
	panel.x, panel.y = xb, yb
	panel.set = Button(panel, L["Set"], 60, function() Move.ApplyPanel() end)
	panel.set:SetPoint("LEFT", yb, "RIGHT", 10, 0)
	panel.back = Button(panel, L["Back in the row"], 120, function()
		local frame = panel.frame
		if not frame then return end
		if frame.moverSlot then
			Moments.ForgetCard(frame.moverSlot)
		else
			Moments.ForgetRow()
		end
		Move.FillPanel()
		Paint(frame)
	end)
	panel.back:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 10, 10)
	panel.close = Button(panel, L["Close"], 70, function() panel:Hide() end)
	panel.close:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 10)
	panel:Hide()
	return panel
end
function Move.Panel() return panel end

function Move.FillPanel()
	if not panel or not panel.frame then return end
	local frame = panel.frame
	local slot = frame.moverSlot
	panel.title:SetText(slot and tostring(slot.name or slot.row.key) or L["Combat prompt"])
	panel.back:SetText(slot and L["Back in the row"] or L["Reset"])
	local at = Where(frame)
	panel.x:SetText(at and tostring(Round(at[1])) or "")
	panel.y:SetText(at and tostring(Round(at[2])) or "")
end

-- The typed place, as a drop: a card just clear of what it would sit on.
function Move.ApplyPanel()
	if not panel or not panel.frame or InCombatLockdown() then return false end
	local x, y = tonumber(panel.x:GetText()), tonumber(panel.y:GetText())
	if not (x and y) then
		Say(L["Type a number in X and in Y."])
		return false
	end
	local frame = panel.frame
	if frame.moverSlot then
		local _, onto = Moments.SaveCardAt(frame.moverSlot, x, y)
		Say(onto and L["Moved just clear of %s: a card under another can't be clicked in a fight."]:format(onto) or "")
	else
		Moments.SaveRowAt(x, y)
		Say("")
	end
	Select(frame)
	Move.FillPanel()
	return true
end

function Move.OpenPanel(frame)
	if not frame or InCombatLockdown() then return end
	local p = Panel()
	p.frame = frame
	Select(frame)
	p:ClearAllPoints()
	p:SetPoint("TOPLEFT", frame, "TOPRIGHT", 10, 0)
	Move.FillPanel()
	p:Show()
end

---------------------------------------------------------------------------
-- the bar
---------------------------------------------------------------------------

local function PaintBar()
	if not bar then return end
	bar.grid:SetText(Move.GridOn() and L["Grid: on"] or L["Grid: off"])
	bar.snap:SetText(Move.SnapOn() and L["Snap: on"] or L["Snap: off"])
	bar.how:SetText(free
		and L["Drag each card to its place. Arrow keys nudge the one you clicked (Shift: 10). Right-click a card to type its place. Hold Alt to drag without snapping."]
		or L["Drag the first card: the others follow it in a row. Arrow keys nudge it (Shift: 10). Right-click it to type its place. Hold Alt to drag without snapping."])
end

local function Toggle(field)
	local db = Profile()
	if not (db and type(db.moments) == "table") then return end
	db.moments[field] = db.moments[field] == false
	Move.Show(open, free)
	if ns.RefreshOptionsDisplay then ns.Guard("options repaint", ns.RefreshOptionsDisplay) end
end

function Move.Bar(onlyMade)
	if bar or onlyMade then return bar end
	bar = CreateFrame("Frame", "MannersCombatPromptMover", UIParent)
	bar:SetSize(600, 92)
	bar:SetPoint("TOP", UIParent, "TOP", 0, -40)
	bar:SetFrameStrata("TOOLTIP")
	bar:SetFrameLevel(60)
	bar:SetClampedToScreen(true)
	bar:SetMovable(true)
	bar:EnableMouse(true)
	bar:RegisterForDrag("LeftButton")
	-- Out of the way of a card: the bar can be dragged too (not kept).
	bar:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
	bar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	Plate(bar)
	local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", bar, "TOPLEFT", 10, -8)
	title:SetText(L["Moving the combat cards"])
	bar.status = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bar.status:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -10, -10)
	bar.status:SetPoint("LEFT", title, "RIGHT", 12, 0)
	bar.status:SetJustifyH("RIGHT")
	bar.status:SetTextColor(1, 0.55, 0.4)
	bar.how = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bar.how:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	bar.how:SetWidth(580)
	bar.how:SetJustifyH("LEFT")
	bar.done = Button(bar, L["Done"], 80, function() Moments.EndPreview() end)
	bar.done:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 8)
	bar.reset = Button(bar, L["Reset all"], 90, function()
		if Moments:ResetPosition() then Moments.Preview(true, true) end
	end)
	bar.reset:SetPoint("RIGHT", bar.done, "LEFT", -6, 0)
	bar.grid = Button(bar, L["Grid: on"], 96, function() Toggle("moveGrid") end)
	bar.grid:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 8)
	bar.snap = Button(bar, L["Snap: on"], 96, function() Toggle("moveSnap") end)
	bar.snap:SetPoint("LEFT", bar.grid, "RIGHT", 6, 0)
	bar:Hide()
	return bar
end

---------------------------------------------------------------------------
-- the movers
---------------------------------------------------------------------------

-- A card's handle, or the row's drag frame (slot nil), made a mover.
function Move.Dress(frame, slot)
	if frame.moverArt then return end
	frame.moverSlot = slot
	frame.moverArt = Outline(frame)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self) ns.Guard("moments", DragStart, self) end)
	frame:SetScript("OnDragStop", function(self) ns.Guard("moments", DragStop, self) end)
	frame:SetScript("OnMouseDown", function(self, button)
		if button == "LeftButton" and open then Select(self) end
	end)
	frame:SetScript("OnMouseUp", function(self, button)
		if button ~= "RightButton" then return end
		-- While moving, a right-click types the card's place; a preview shown for a
		-- look or a setting ends with it.
		if open then
			ns.Guard("moments", Move.OpenPanel, self)
		elseif Moments.Previewing() and Moments.EndPreview then
			ns.Guard("moments", Moments.EndPreview)
		end
	end)
	frame:SetScript("OnEnter", function(self)
		hovered = self
		Paint(self)
	end)
	frame:SetScript("OnLeave", function(self)
		if hovered == self then hovered = nil end
		Paint(self)
	end)
	movers[#movers + 1] = frame
end

local function PromptOutline()
	local hw, hh = Moments.Around()
	local px, py = Moments.PromptCentre()
	if not (hw and px) then
		if promptBox then promptBox:Hide() end
		return
	end
	if not promptBox then
		promptBox = CreateFrame("Frame", nil, UIParent)
		promptBox:SetFrameStrata("TOOLTIP")
		promptBox:EnableMouse(false)
		promptBox.art = Outline(promptBox)
		Colour(promptBox.art, 0.6, 0.6, 0.6, 0.8, 0.06)
		promptBox.art.name:SetText(L["Buff prompt"])
		promptBox.art:Show()
	end
	promptBox:ClearAllPoints()
	promptBox:SetPoint("CENTER", UIParent, "BOTTOMLEFT", px, py)
	promptBox:SetSize(hw * 2, hh * 2)
	promptBox:Show()
end

-- From every Place (Moments.lua): the tools up while the cards are moved, else down.
function Move.Show(on, isFree)
	if not on or InCombatLockdown() then return Move.Close() end
	local opening = not open
	open, free = true, isFree == true
	Move.Bar():Show()
	PaintBar()
	if opening then Say("") end
	if Move.GridOn() then
		DrawGrid()
		if grid then grid:Show() end
	elseif grid then
		grid:Hide()
	end
	PromptOutline()
	for _, frame in ipairs(movers) do
		local slot = frame.moverSlot
		local shown = frame:IsShown() and frame:IsMouseEnabled() and (slot ~= nil) == free
		frame.moverArt:SetShown(shown)
		if shown then
			frame.moverArt.name:SetText(slot and tostring(slot.name or slot.row.key) or L["Combat prompt"])
			Paint(frame)
		elseif selected == frame then
			selected = nil
		end
	end
	local k = Keys()
	if not k:IsShown() then
		k:EnableKeyboard(true)
		k:SetPropagateKeyboardInput(true)
		k:Show()
	end
end

function Move.Open() return open end

-- The move over (Done, Escape, a fight's start before the lockdown, the preview
-- ended): the drag dropped unsaved, the keys let go, the tools hidden.
function Move.Close()
	if drag then Move.Cancel() end
	if not open then return end
	open = false
	selected, hovered = nil, nil
	if keys then
		if not InCombatLockdown() then
			keys:SetPropagateKeyboardInput(true)
			keys:EnableKeyboard(false)
		end
		keys:Hide()
	end
	if bar then bar:Hide() end
	if grid then grid:Hide() end
	if panel then panel:Hide() end
	if promptBox then promptBox:Hide() end
	Guides(nil, nil)
	for _, frame in ipairs(movers) do
		frame.moverArt:Hide()
		frame.flashUntil = nil
	end
end
