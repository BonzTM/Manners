-- Manners -- the move tools, and moving the buff prompt with them.
--
-- ns.Mover is the one set of tools every "move it where you want it" mode uses,
-- out of a fight only:
--
--   bar      a small bar at the top of the screen: what is moved, how, the Grid and
--            Snap switches, the host's own buttons and Done. It can be dragged out
--            of the way.
--   grid     a light grid drawn from the middle of the screen, behind the UI.
--   movers   a frame made a mover (Dress) wears an outline and its name; the host
--            says what it is, where it sits, what it snaps to and how a place is kept.
--   snap     a drag snaps to other boxes' edges and centres (or just beside them,
--            a gap apart), to the middle of the screen, then to the grid; a guide
--            line shows what it snapped to. Alt held drags freely.
--   keys     the arrow keys nudge the mover last clicked (or the one under the
--            pointer) a point, ten with Shift; Escape ends the move. Only those
--            keys are taken: every other key goes on to the game.
--   panel    a right-click on a mover: its place typed in.
--
-- A HOST is the mode using the tools: { title, how(), done(), guard, refresh(),
-- closed(), extras = { { key, text, width, func, side } } }. A MOVER's SPEC, given to
-- Dress, is { name(), where() -> {x, y}, size() -> W, H, origin() -> px, py,
-- targets() -> boxes, screen, centre, canDrag(), hit() -> fn, nudgeHit() -> fn,
-- save(x, y) -> ok, onto, restore(), back(), backLabel, hint, place(frame, x, y),
-- follow(frame), closeClick() }: places are in points from origin(), a box is
-- { cx, cy, hw, hh }. The grid and snap switches are moments.moveGrid and
-- moments.moveSnap, shared by every host.
--
-- COMBAT: a fight's start ends the move before the lockdown (PromptMove.Close here,
-- the cards' own in Modules/Combat): the keys are let go, the drag dropped unsaved,
-- everything hidden. SetPropagateKeyboardInput is never called in a fight, and
-- Lua writes nothing on a secure frame under the lockdown.
--
-- The second half of this file is the one move mode every Move control opens
-- (PromptMove): the buff prompt unlocked is the move, Done locks it, and the combat
-- cards, the fight buttons and the consumables button join it as providers.

local _, ns = ...
local L = ns.L
local Prompt = ns.Prompt
local R = Prompt.regions
local InCombatLockdown = _G.InCombatLockdown
local GetTime = _G.GetTime

local Mover = {}
ns.Mover = Mover

-- How near a snap takes hold, a box's gap beside another, the grid's spacing,
-- and a nudge: a point, ten with Shift.
local SNAP, GAP, GRID, STEP, BIG = 8, 6, 32, 1, 10
Mover.SNAP, Mover.GAP, Mover.GRID, Mover.STEP, Mover.BIG = SNAP, GAP, GRID, STEP, BIG
local GOLD = { 1, 0.82, 0 }
local GUARD = "move tools"

local open, host
local selected, hovered, drag
local bar, grid, guides, panel, keys, driver
local movers = {}

local function Saved()
	local db = ns.db and ns.db.profile
	return db and type(db.moments) == "table" and db.moments or {}
end
function Mover.GridOn() return Saved().moveGrid ~= false end
function Mover.SnapOn() return Saved().moveSnap ~= false end
local function Round(v) return math.floor(v + 0.5) end

local function Say(text)
	if bar and bar.status then bar.status:SetText(text or "") end
end
Mover.Say = Say

---------------------------------------------------------------------------
-- snapping: pure, in the host's units from its origin
---------------------------------------------------------------------------

-- One axis. v is the box's centre, half its half size; a box is { cx, cy, hw, hh }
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

-- Where a W x H box dragged to x, y lands, and the guide lines (nil, nil for none).
-- centre is { x, y } of the screen's middle, nil where the client cannot say.
function Mover.Snap(x, y, W, H, boxes, centre, gridOn)
	local gx, gy
	x, gx = Axis(x, W / 2, boxes, 1, centre and centre[1], gridOn)
	y, gy = Axis(y, H / 2, boxes, 2, centre and centre[2], gridOn)
	return x, y, gx, gy
end

---------------------------------------------------------------------------
-- the movers' look
---------------------------------------------------------------------------

local function Edge(art, a, b)
	local t = art:CreateTexture(nil, "OVERLAY")
	t:SetPoint(a, art, a, 0, 0)
	t:SetPoint(b, art, b, 0, 0)
	return t
end

-- A plain outlined box with a name over it, on `frame` (a mover or a host's own
-- outline): fill, four 1-point edges, name and place.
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
Mover.Outline = Outline

local function Colour(art, r, g, b, a, fill)
	for _, t in ipairs(art.edges) do t:SetColorTexture(r, g, b, a) end
	art.fill:SetColorTexture(r, g, b, fill)
end
Mover.Colour = Colour

local function Where(frame)
	local spec = frame.mover
	return spec and spec.where()
end

local function SizeOf(frame)
	local spec = frame.mover
	if spec and spec.size then
		local w, h = spec.size()
		if w then return w, h end
	end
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
	if frame == selected and bar and bar.coords then
		bar.coords:SetText(at and ("%s: %d, %d"):format(frame.mover.name(), Round(at[1]), Round(at[2])) or "")
	end
end
Mover.Paint = Paint

local function Select(frame)
	local was = selected
	selected = frame
	if was and was ~= frame then Paint(was) end
	if frame then Paint(frame) end
end
Mover.Select = Select
function Mover.Selected() return selected end
function Mover.Deselect(frame)
	if selected == frame then selected = nil end
end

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
function Mover.Grid() return grid end

function Mover.Guides()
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

-- Where a mover is put at x, y in UIParent's units (its own way, or its centre there).
local function Put(frame, ax, ay)
	local spec = frame.mover
	if spec and spec.place then return spec.place(frame, ax, ay) end
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", ax, ay)
end

-- Where the drag has the mover now, snapped and kept on the screen.
local function Step()
	local d = drag
	if not d then return end
	if InCombatLockdown() then return Mover.Cancel() end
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
	if Mover.SnapOn() and not (IsAltKeyDown and IsAltKeyDown()) then
		x, y, gx, gy = Mover.Snap(x, y, d.W, d.H, d.boxes, d.centre, open and Mover.GridOn())
	end
	local s = d.screen
	if s then
		x = math.max(s[1] + d.W / 2, math.min(s[2] - d.W / 2, x))
		y = math.max(s[3] + d.H / 2, math.min(s[4] - d.H / 2, y))
	end
	d.x, d.y = x, y
	if cx then Put(d.frame, d.px + x, d.py + y) end
	Guides(gx, gy, d.px, d.py)
	if d.hit then d.onto = d.hit(x, y) end
	Paint(d.frame)
end
Mover.Step = Step

local function DragStart(self)
	local spec = self.mover
	if drag or InCombatLockdown() or not (spec and spec.canDrag()) then return end
	local at = spec.where()
	local px, py = spec.origin()
	if not (at and px) then return end
	local W, H = SizeOf(self)
	local boxes, screen, centre = spec.targets()
	local cx, cy = Cursor()
	drag = { frame = self, spec = spec, px = px, py = py, x = at[1], y = at[2], W = W, H = H,
		boxes = boxes, screen = screen, centre = centre, cursor = cx ~= nil,
		dx = cx and (px + at[1] - cx) or 0, dy = cy and (py + at[2] - cy) or 0,
		hit = spec.hit and spec.hit() or nil }
	Select(self)
	if panel then panel:Hide() end
	Put(self, px + at[1], py + at[2])
	if spec.follow then spec.follow(self) end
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
	local _, onto = d.spec.save(d.x, d.y)
	if onto then Say(L["Moved just clear of %s: a card under another can't be clicked in a fight."]:format(onto)) end
	Paint(self)
end

-- A drag let go of unsaved (a fight, the move ended): everything goes back to its place.
function Mover.Cancel()
	local d = drag
	drag = nil
	if driver then driver:Hide() end
	Guides(nil, nil)
	if d and not InCombatLockdown() and d.spec.restore then d.spec.restore() end
end
function Mover.Dragging() return drag ~= nil end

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

-- A mover moved by dx, dy points. Never onto what it may not sit on, nor off the
-- screen: it stays and says why.
function Mover.Nudge(frame, dx, dy)
	local spec = frame and frame.mover
	if not spec or InCombatLockdown() then return false end
	local at = spec.where()
	if not at then return false end
	local x, y = at[1] + dx, at[2] + dy
	local onto = (spec.nudgeHit())(x, y)
	if onto ~= nil then
		Flash(frame)
		Say(L["It can't go there: it would sit on %s."]:format(onto or L["the edge of the screen"]))
		return false
	end
	spec.save(x, y)
	Say("")
	Paint(frame)
	if panel and panel:IsShown() and panel.frame == frame then Mover.FillPanel() end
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
		elseif host and host.done then
			ns.Guard(host.guard or GUARD, host.done)
		end
		return
	end
	local arrow = ARROWS[key]
	local target = selected or hovered
	if arrow and target and not drag then
		self:SetPropagateKeyboardInput(false)
		local step = (IsShiftKeyDown and IsShiftKeyDown()) and BIG or STEP
		ns.Guard(GUARD, Mover.Nudge, target, arrow[1] * step, arrow[2] * step)
		return
	end
	self:SetPropagateKeyboardInput(true)
end
Mover.KeyDown = KeyDown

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
function Mover.Keys() return keys end

local function Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	b:SetScript("OnClick", function() ns.Guard(host and host.guard or GUARD, onClick) end)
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
		ns.Guard(GUARD, Mover.ApplyPanel)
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
	local xl, xb = Box(panel, "X")
	xl:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -58)
	local yl, yb = Box(panel, "Y")
	yl:SetPoint("LEFT", xb, "RIGHT", 18, 0)
	panel.x, panel.y = xb, yb
	panel.set = Button(panel, L["Set"], 60, function() Mover.ApplyPanel() end)
	panel.set:SetPoint("LEFT", yb, "RIGHT", 10, 0)
	panel.back = Button(panel, L["Back in the row"], 120, function()
		local frame = panel.frame
		if not (frame and frame.mover.back) then return end
		frame.mover.back()
		Mover.FillPanel()
		Paint(frame)
	end)
	panel.back:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 10, 10)
	panel.close = Button(panel, L["Close"], 70, function() panel:Hide() end)
	panel.close:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 10)
	panel:Hide()
	return panel
end
function Mover.Panel() return panel end

function Mover.FillPanel()
	if not panel or not panel.frame then return end
	local frame = panel.frame
	local spec = frame.mover
	panel.title:SetText(spec.name())
	panel.hint:SetText(spec.hint or "")
	panel.back:SetText(spec.backLabel or "")
	local at = Where(frame)
	panel.x:SetText(at and tostring(Round(at[1])) or "")
	panel.y:SetText(at and tostring(Round(at[2])) or "")
end

-- The typed place, as a drop: just clear of what it would sit on.
function Mover.ApplyPanel()
	if not panel or not panel.frame or InCombatLockdown() then return false end
	local x, y = tonumber(panel.x:GetText()), tonumber(panel.y:GetText())
	if not (x and y) then
		Say(L["Type a number in X and in Y."])
		return false
	end
	local frame = panel.frame
	local _, onto = frame.mover.save(x, y)
	Say(onto and L["Moved just clear of %s: a card under another can't be clicked in a fight."]:format(onto) or "")
	Select(frame)
	Mover.FillPanel()
	return true
end

function Mover.OpenPanel(frame)
	if not frame or InCombatLockdown() then return end
	local p = Panel()
	p.frame = frame
	Select(frame)
	p:ClearAllPoints()
	p:SetPoint("TOPLEFT", frame, "TOPRIGHT", 10, 0)
	Mover.FillPanel()
	p:Show()
end

---------------------------------------------------------------------------
-- the bar
---------------------------------------------------------------------------

local function PaintBar()
	if not bar then return end
	bar.grid:SetText(Mover.GridOn() and L["Grid: on"] or L["Grid: off"])
	bar.snap:SetText(Mover.SnapOn() and L["Snap: on"] or L["Snap: off"])
	if host then
		bar.title:SetText(type(host.title) == "function" and host.title() or host.title or "")
		bar.how:SetText(host.how and host.how() or "")
		for _, extra in ipairs(host.extras or {}) do
			local b = bar.extras and bar.extras[extra.key]
			if b then
				b:SetText(type(extra.text) == "function" and extra.text() or extra.text)
				-- A switch shows whether it is on by the lit button.
				if extra.on and type(b.LockHighlight) == "function" then
					if extra.on() then b:LockHighlight() else b:UnlockHighlight() end
				end
			end
		end
	end
end

local function Toggle(field)
	local db = ns.db and ns.db.profile
	if not (db and type(db.moments) == "table") then return end
	db.moments[field] = db.moments[field] == false
	if host and host.refresh then host.refresh() end
	if ns.RefreshOptionsDisplay then ns.Guard("options repaint", ns.RefreshOptionsDisplay) end
end

-- The host's own buttons: side "right" (the default) chains left of Done, "left"
-- chains right of Snap. Made once each, shown only for the host that has them.
local function LayoutExtras()
	bar.extras = bar.extras or {}
	for _, b in pairs(bar.extras) do b:Hide() end
	local right, left = bar.done, bar.snap
	for _, extra in ipairs(host.extras or {}) do
		if not extra.shown or extra.shown() then
			local b = bar.extras[extra.key]
			if not b then
				b = Button(bar, "", extra.width, function() extra.func() end)
				bar.extras[extra.key] = b
			end
			b:ClearAllPoints()
			if extra.side == "left" then
				b:SetPoint("LEFT", left, "RIGHT", 6, 0)
				left = b
			else
				b:SetPoint("RIGHT", right, "LEFT", -6, 0)
				right = b
			end
			b:Show()
		end
	end
end

function Mover.Bar(onlyMade)
	if bar or onlyMade then return bar end
	bar = CreateFrame("Frame", "MannersCombatPromptMover", UIParent)
	bar:SetSize(720, 112)
	bar:SetPoint("TOP", UIParent, "TOP", 0, -40)
	bar:SetFrameStrata("TOOLTIP")
	bar:SetFrameLevel(60)
	bar:SetClampedToScreen(true)
	bar:SetMovable(true)
	bar:EnableMouse(true)
	bar:RegisterForDrag("LeftButton")
	-- Out of the way of a mover: the bar can be dragged too (not kept).
	bar:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
	bar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	Plate(bar)
	local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", bar, "TOPLEFT", 10, -8)
	bar.title = title
	bar.status = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bar.status:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -10, -10)
	bar.status:SetPoint("LEFT", title, "RIGHT", 12, 0)
	bar.status:SetJustifyH("RIGHT")
	bar.status:SetTextColor(1, 0.55, 0.4)
	bar.how = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bar.how:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	bar.how:SetWidth(700)
	bar.how:SetJustifyH("LEFT")
	-- The picked box's name and place, in the points the tools keep it in.
	bar.coords = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	bar.coords:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 10, 38)
	bar.coords:SetJustifyH("LEFT")
	bar.done = Button(bar, L["Done"], 80, function() if host and host.done then host.done() end end)
	bar.done:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 8)
	bar.grid = Button(bar, L["Grid: on"], 96, function() Toggle("moveGrid") end)
	bar.grid:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 8)
	bar.snap = Button(bar, L["Snap: on"], 96, function() Toggle("moveSnap") end)
	bar.snap:SetPoint("LEFT", bar.grid, "RIGHT", 6, 0)
	bar:Hide()
	return bar
end

---------------------------------------------------------------------------
-- the movers and the mode
---------------------------------------------------------------------------

-- A frame made a mover by its spec: outlined, dragged, clicked, nudged.
function Mover.Dress(frame, spec)
	if frame.moverArt then return end
	frame.mover = spec
	frame.moverArt = Outline(frame)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self) ns.Guard(GUARD, DragStart, self) end)
	frame:SetScript("OnDragStop", function(self) ns.Guard(GUARD, DragStop, self) end)
	frame:SetScript("OnMouseDown", function(self, button)
		if button == "LeftButton" and open then Select(self) end
	end)
	frame:SetScript("OnMouseUp", function(self, button)
		if button ~= "RightButton" then return end
		-- While moving, a right-click types the place; what is shown for a look or a
		-- setting ends with it.
		if open then
			ns.Guard(GUARD, Mover.OpenPanel, self)
		elseif spec.closeClick then
			ns.Guard(GUARD, spec.closeClick)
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

-- The tools up for `h`: the bar, the grid and the keys. Another host's move is
-- ended first. Out of a fight only.
function Mover.Open(h)
	if InCombatLockdown() then return Mover.Close() end
	if open and host ~= h then Mover.Close(true) end
	local opening = not open
	open, host = true, h
	Mover.Bar():Show()
	LayoutExtras()
	PaintBar()
	if opening then Say("") end
	if Mover.GridOn() then
		DrawGrid()
		if grid then grid:Show() end
	elseif grid then
		grid:Hide()
	end
	local k = Keys()
	if not k:IsShown() then
		k:EnableKeyboard(true)
		k:SetPropagateKeyboardInput(true)
		k:Show()
	end
end

-- The grid alone, while a look is previewed (no move is up): drawn when asked for,
-- put away when not; never taken down under a move that is open.
function Mover.ShowGrid(on)
	if open then return end
	if on and Mover.GridOn() then
		DrawGrid()
		if grid then grid:Show() end
	elseif grid then
		grid:Hide()
	end
end

function Mover.IsOpen(h) return open == true and (h == nil or host == h) end
function Mover.Host() return host end
function Mover.Repaint() PaintBar() end

-- The move over (Done, Escape, a fight's start before the lockdown): the drag
-- dropped unsaved, the keys let go, the tools hidden. `quiet`: another host is
-- taking the tools, so nobody else is told they are free.
function Mover.Close(quiet)
	if drag then Mover.Cancel() end
	if not open then return end
	open = false
	selected, hovered = nil, nil
	if bar and bar.coords then bar.coords:SetText("") end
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
	Guides(nil, nil)
	for _, frame in ipairs(movers) do
		frame.moverArt:Hide()
		frame.flashUntil = nil
	end
	local was = host
	host = nil
	if was and was.closed then was.closed() end
	if not quiet and Mover.idle then Mover.idle() end
end

---------------------------------------------------------------------------
-- the one move mode: the buff prompt, every combat card, the fight buttons and
-- the consumables button, each moved alone
---------------------------------------------------------------------------
--
-- Every Move control on every page (the options window's header, Look, the Combat
-- page, My own buffs, /manners move) opens this one mode: PromptMove.Begin. The
-- options window is put away, the prompt is unlocked (an unlocked prompt is what
-- the tools are up for, and it casts nothing), and every PROVIDER (the combat cards,
-- the fight buttons, the consumables button) puts its movers in the same session.
-- Done and Escape end it: everything locked, the options window back on the page it
-- was opened from. Nothing locks when a drag is let go.
--
-- Each item moves alone: what sits relative to the buff prompt (the cards, the fight
-- buttons) hangs on PromptMove.Anchor(), a plain frame left where the prompt was, and
-- a drop of the prompt hands every FOLLOWER the distance it moved so they all stay
-- where they stand.

local PromptMove = {}
ns.PromptMove = PromptMove

local handle
local fighting = false
-- Where the move was begun from: the options page to come back to, nil for none.
local returnPage
-- The prompt is being dragged now: what hangs on its anchor stays put.
local held = false

-- The screen's size in UIParent's units; nil where the client cannot say.
local function Screen()
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	if type(sw) ~= "number" or type(sh) ~= "number" or sw <= 0 or sh <= 0 then return nil end
	return sw, sh
end

-- How big the prompt's own units are against UIParent's.
local function Ratio()
	local b = R.button
	local s, us = b:GetEffectiveScale(), UIParent:GetEffectiveScale()
	if type(s) == "number" and type(us) == "number" and s > 0 and us > 0 then return s / us end
	return 1
end

-- The prompt's centre from the middle of the screen, in UIParent's units.
local function CentreNow()
	local b = R.button
	local sw, sh = Screen()
	if not (b and sw) then return nil end
	local x, y = b:GetCenter()
	if type(x) ~= "number" or type(y) ~= "number" then return nil end
	local k = Ratio()
	return x * k - sw / 2, y * k - sh / 2
end

local function Limit()
	local sw, sh = Screen()
	if not sw then return nil end
	return { -sw / 2, sw / 2, -sh / 2, sh / 2 }
end

---------------------------------------------------------------------------
-- the anchor: the prompt's place as the things set relative to it know it
---------------------------------------------------------------------------

local anchor
local followers = {}

-- A plain frame at the prompt's centre, the size of the prompt: the combat cards and
-- the fight buttons are placed from it, not from the prompt, so a drag of the prompt
-- moves none of them. It is put back on the prompt whenever the prompt's style is
-- applied (SnapAnchor), so a preset or Edit Mode still brings them along as before.
function PromptMove.Anchor()
	if anchor then return anchor end
	anchor = CreateFrame("Frame", "MannersPromptSpot", UIParent)
	anchor:SetSize(1, 1)
	anchor:EnableMouse(false)
	PromptMove.SnapAnchor(true)
	return anchor
end

-- Out of a fight only (nothing of the cards moves under the lockdown); never while
-- the prompt itself is being dragged.
function PromptMove.SnapAnchor(first)
	if not anchor or (held and not first) or (InCombatLockdown() and not first) then return end
	local b = R.button
	if not b then return end
	local sw = Screen()
	local x, y = b:GetCenter()
	anchor:ClearAllPoints()
	if sw and type(x) == "number" and type(y) == "number" then
		local k = Ratio()
		local w, h = b:GetWidth(), b:GetHeight()
		anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * k, y * k)
		if type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then anchor:SetSize(w * k, h * k) end
		anchor.at = { x * k, y * k }
	else
		-- The client cannot say where the prompt is yet: with it, until it can.
		anchor:SetAllPoints(b)
		anchor.at = nil
	end
end

-- A FOLLOWER hangs on the anchor: { pin = function(dx, dy) }, told how far the prompt
-- was moved (UIParent's units, right and up positive) so it can keep its own place.
function PromptMove.RegisterFollower(f)
	followers[#followers + 1] = f
end

-- Applies `change` (which moves the prompt) and then keeps every follower where it
-- stood. `x, y`: where the prompt's centre will be from the middle of the screen, when
-- the change says it; else read after.
local function Keep(change, x, y)
	local sw, sh = Screen()
	local from = anchor and anchor.at
	held = false
	change()
	if not (sw and from) then return end
	if x == nil then x, y = CentreNow() end
	if x == nil then return end
	-- Whole points, once, so no follower is left on a fraction.
	local dx, dy = Round(x - (from[1] - sw / 2)), Round(y - (from[2] - sh / 2))
	if dx == 0 and dy == 0 then return end
	for _, f in ipairs(followers) do ns.Guard("prompt move followers", f.pin, dx, dy) end
end

local SPEC = {}

function SPEC.name() return L["Buff prompt"] end
function SPEC.where()
	local x, y = CentreNow()
	return x and { x, y } or nil
end
function SPEC.size()
	local b = R.button
	local w, h = b:GetWidth(), b:GetHeight()
	local k = Ratio()
	if type(w) ~= "number" or type(h) ~= "number" then return nil end
	return w * k, h * k
end
function SPEC.origin()
	local sw, sh = Screen()
	if not sw then return nil end
	return sw / 2, sh / 2
end
function SPEC.canDrag() return Mover.IsOpen(PromptMove.host) and not fighting end

-- The middle of the screen. The cards and the fight buttons are placed from the
-- anchor, so they stay where they are: the prompt snaps to the screen only.
function SPEC.targets()
	local sw = Screen()
	return {}, Limit(), sw and { 0, 0 } or nil
end

function SPEC.nudgeHit()
	local screen = Limit()
	local W, H = SPEC.size()
	return function(x, y)
		if screen and W and (x - W / 2 < screen[1] or x + W / 2 > screen[2] or y - H / 2 < screen[3] or y + H / 2 > screen[4]) then
			return false
		end
		return nil
	end
end

-- The place kept: from the middle of the screen, in whole points, where the
-- prompt always keeps it (point, relPoint, x, y). Out of a fight only.
function SPEC.save(x, y)
	if InCombatLockdown() or type(x) ~= "number" or type(y) ~= "number" then return false end
	Keep(function()
		local p = ns.db.profile.prompt
		p.point, p.relPoint = "CENTER", "CENTER"
		p.x, p.y = Round(x), Round(y)
		Prompt:ApplyStyle()
	end, Round(x), Round(y))
	return true
end

-- A drag moves the prompt itself (its offsets are in its own scaled units).
function SPEC.place(_, ax, ay)
	local b = R.button
	local s = tonumber(ns.db.profile.prompt.scale) or 1
	held = true
	b:ClearAllPoints()
	b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", ax / s, ay / s)
end

function SPEC.restore()
	Keep(function() Prompt:ApplyStyle() end)
end

SPEC.backLabel = L["Reset position"]
SPEC.hint = L["From the middle of the screen, in points: right and up are positive."]
function SPEC.back()
	Keep(function()
		local d, now = ns.defaults.profile.prompt, ns.db.profile.prompt
		now.point, now.relPoint, now.x, now.y = d.point, d.relPoint, d.x, d.y
		Prompt:ApplyStyle()
	end)
end

-- The overlay on the prompt that takes the drag and the clicks while it is moved:
-- a plain frame over the button (the button's own scripts stay as they are).
local function Handle()
	if handle then return handle end
	handle = CreateFrame("Frame", "MannersPromptMover", UIParent)
	handle:SetFrameStrata("TOOLTIP")
	handle:EnableMouse(true)
	handle:SetAllPoints(R.button)
	Mover.Dress(handle, SPEC)
	handle:Hide()
	return handle
end
function PromptMove.Handle() return handle end

-- One mode, whoever opened it. A provider (Manners: Combat for its cards and fight
-- buttons, Manners: My Buffs for the consumables button) puts its own movers in the
-- same session: { active(), start(), stop(), extras }.
local providers = {}

local HOST = {
	guard = "prompt move",
	extras = {},
}
PromptMove.host = HOST

function HOST.title() return L["Moving Manners"] end

function HOST.how()
	return L["Drag anything you see where you want it. Arrow keys nudge the one you clicked (Shift: 10). Right-click one to type its place. Hold Alt to drag without snapping. Done or Escape ends the move."]
end

function PromptMove.RegisterProvider(p)
	providers[#providers + 1] = p
	for _, extra in ipairs(p.extras or {}) do
		extra.shown = extra.shown or function() return p.active() end
		HOST.extras[#HOST.extras + 1] = extra
	end
end
-- The name it had when only the cards joined.
PromptMove.RegisterPartner = PromptMove.RegisterProvider

-- Whether the mode is up.
function PromptMove.Active() return Mover.IsOpen(HOST) end

local joining = false

-- Everything's part of the move ended, the prompt first locked where it stands.
local function StopAll()
	for _, p in ipairs(providers) do
		if p.active() then ns.Guard("prompt move provider", p.stop) end
	end
end

-- Whether a hook of the options window leaving is due: what a look being tried left
-- on screen goes (Window.lua, the page left or the window shut).
local leftHooks = {}
function PromptMove.OnOptionsLeft(fn) leftHooks[#leftHooks + 1] = fn end
function PromptMove.OptionsLeft()
	for _, fn in ipairs(leftHooks) do ns.Guard("options left", fn) end
end

-- Done, Escape: the prompt locked where it stands, as /manners lock does, every part
-- of the move ended with it, and the options window back on the page the move was
-- begun from.
function HOST.done()
	local page = returnPage
	returnPage = nil
	if ns.addon and ns.addon.HandleSlash then ns.addon:HandleSlash("lock") end
	StopAll()
	if Mover.IsOpen(HOST) then Mover.Close() end
	if page and ns.OpenOptions and not InCombatLockdown() and not fighting then
		ns.Guard("options reopen", ns.OpenOptions, page, true)
	end
end
PromptMove.Finish = HOST.done

function HOST.refresh() PromptMove.Sync() end

function HOST.closed()
	if handle then
		handle:EnableMouse(false)
		handle:Hide()
	end
end

-- Whether the prompt is up to be moved: unlocked, the addon on, out of a fight,
-- and not in the game's Edit Mode, which moves it its own way.
local function Wanted()
	local db = ns.db and ns.db.profile
	if not (db and R.button) or fighting or InCombatLockdown() then return false end
	if not db.enabled or db.prompt.locked ~= false then return false end
	if Prompt.EditUnlocked and Prompt:EditUnlocked() then return false end
	return true
end

-- From every ApplyStyle and the end of a fight: the tools up while the prompt is
-- unlocked, down when it is locked or a fight began. Opening them brings every
-- provider's movers up with them, once.
function PromptMove.Sync()
	if joining then return end
	PromptMove.SnapAnchor()
	if not Wanted() then
		local db = ns.db and ns.db.profile
		local locked = db and db.enabled and db.prompt.locked == true
		-- Locked by any road ends the whole move; a fight or the addon off ends
		-- only what is the prompt's own (the providers end themselves).
		if locked then StopAll() end
		-- Ended by any road but Done (a lock, the launcher): no page is waiting any more.
		returnPage = nil
		if Mover.IsOpen(HOST) then Mover.Close() end
		if handle then handle:Hide() end
		return
	end
	Mover.Open(HOST)
	local h = Handle()
	h:EnableMouse(true)
	h:Show()
	h.moverArt:Show()
	h.moverArt.name:SetText(SPEC.name())
	Paint(h)
	for _, p in ipairs(providers) do
		if not p.active() then
			joining = true
			ns.Guard("prompt move providers", p.start)
			joining = false
		end
	end
end

-- The one way in: the options window put away, the prompt unlocked, every mover up.
-- `page` is the options page to come back to; by default the one in view, none when
-- the window is not open. Out of a fight only.
function PromptMove.Begin(page)
	local db = ns.db and ns.db.profile
	if not db or InCombatLockdown() or fighting then return false end
	if Prompt.EditUnlocked and Prompt:EditUnlocked() then return false end
	-- Already up: every provider is asked again (a preview of the cards may have ended).
	if Mover.IsOpen(HOST) then
		PromptMove.Sync()
		return true
	end
	local open = ns.OptionsOpen and ns.OptionsOpen()
	if page == nil and open and ns.OptionsTab then page = ns.OptionsTab() end
	returnPage = open and page or nil
	-- The window sits over the spot the prompt starts at, and a prompt behind it
	-- cannot be dragged: out of the way, whenever there is a prompt up to drag.
	if open and ns.CloseOptions and db.enabled then ns.Guard("options close", ns.CloseOptions) end
	if ns.addon and ns.addon.HandleSlash then ns.addon:HandleSlash("unlock") end
	if not Mover.IsOpen(HOST) then
		-- Nothing to drag (the addon is off): the window stays as it was.
		if open and not (ns.OptionsOpen and ns.OptionsOpen()) and ns.OpenOptions then
			ns.Guard("options reopen", ns.OpenOptions, returnPage, true)
		end
		returnPage = nil
		return false
	end
	return true
end

-- The combat cards' move (their Move button) once unlocked the prompt so it was in
-- the same move: now the same road, kept for the older callers.
function PromptMove.Join()
	local db = ns.db and ns.db.profile
	if not (db and db.enabled) or InCombatLockdown() or fighting or db.prompt.locked == false then return end
	if Prompt.EditUnlocked and Prompt:EditUnlocked() then return end
	if Prompt:InTest() then Prompt:ExitTest(nil, true) end
	db.prompt.locked = false
	joining = true
	ns.Guard("prompt move join", Prompt.Refresh, Prompt)
	joining = false
	PromptMove.Sync()
end

-- A fight's start, before the lockdown: the move ends and nothing is written.
function PromptMove.FightStarted()
	fighting = true
	returnPage = nil
	held = false
	local was = Mover.IsOpen(HOST)
	StopAll()
	if was then Mover.Close(true) end
	-- The move ends cleanly: the prompt is locked (a flag, written before the lockdown),
	-- so nothing opens again when the fight ends. A prompt unlocked for Edit Mode stays so.
	local db = ns.db and ns.db.profile
	if was and db and db.prompt.locked == false and not (Prompt.EditUnlocked and Prompt:EditUnlocked()) then
		db.prompt.locked = true
	end
end

function PromptMove.FightEnded()
	fighting = false
	PromptMove.Sync()
end
