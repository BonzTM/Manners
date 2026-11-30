-- Manners -- the consumables button: your food, flasks, elixirs, scrolls and a
-- weapon's oils, stones and poisons on a small button of their own, with
-- "Put consumables on a button of their own" on (ownBuffs.apart). Asked for on
-- CurseForge: the prompt in plain sight, the consumables somewhere out of the
-- way. The prompt then never offers them (Queue.lua, OwnPick); this button
-- offers the first one due (ns.SupplyEntry), by the same rules as "Myself".
--
-- A secure button of its own (MannersSupplies), with its own key
-- (Bindings.xml) and its own place (db.supplies, dragged in the one move mode
-- the options' Move opens, Prompt/Move.lua, where it wears an outline and a name
-- like everything else that moves). Its macro is the prompt's own for the item (Prompt/Macro.lua,
-- ns.ItemMacro), armed out of combat only. Nothing of yours is used in a
-- fight, so the fight always takes it away: a secure state driver, as Hide the
-- prompt in combat uses (Prompt/Fight.lua, which says why a driver alone is
-- not enough), takes the macro off and only then hides it, in the restricted
-- environment, at the pull. The next repaint after the fight arms it afresh.
-- The button wears the socket of the prompt's look (Painted.Socket, Looks/
-- Painted.lua): the painting's frame round the icon's hole, the icon in it, and
-- round where the socket is round. Plain under Earlier art for a look that has
-- earlier art. One texture and a cached check (Wear), out of combat, no setting:
-- it follows the look.
-- A press writes what a press on the prompt writes for one of your own: the
-- retry block, the hand an oil goes on busy, the scroll last used (Core.lua,
-- NoteScrollPress). A right-click skips the item for the skip time.
-- Show the item's name under the consumables button (ownBuffs.apartName) hides
-- the caption; the placeholder keeps it.

local api = assert(MannersAPI, "Manners is required")
local ns = assert(api:ModuleContext("mybuffs"), "Manners module API is missing")
local L = ns.L
local Prompt = ns.Prompt
local lib = Prompt.lib
local InCombatLockdown = _G.InCombatLockdown

local Supplies = {}
ns.Supplies = Supplies

-- The key binding that presses the button (Bindings.xml), which the options
-- window sets from My own buffs.
Supplies.COMMAND = "CLICK MannersSupplies:LeftButton"

local STATE = "mannerssupplies"
local DRIVER = "[combat] fight; peace"
-- Shown while the prompt is unlocked, for dragging: a bag.
local PLACEHOLDER = "Interface\\Icons\\INV_Misc_Bag_08"
-- The icon's round mask, the one the painted looks use.
local ROUND_MASK = "Interface\\AddOns\\Manners\\Textures\\Painted\\Mask"

local button, icon, header, socket, mask
-- The item's name under the button.
local caption
-- The move mode's overlay on the button, and whether it is up.
local handle, joined = nil, false
local Mover, PromptMove = ns.Mover, ns.PromptMove
local DEFAULT_SPOT = { point = "BOTTOM", relPoint = "BOTTOM", x = -170, y = 300 }
-- The entry the macro is armed for, and the macro itself, written only when
-- it changes.
local current, armedMacro
-- Where it was last put, so it is placed again only when that changes.
local placedKey
-- What it wears: the look, Earlier art and the size it was last dressed for, so
-- the socket is cut again only when one of them changes.
local woreStyle, woreEarlier, woreSize, masked

-- Runs in the restricted environment: disarmed first, then hidden, so a
-- snippet stopped half way leaves a button that uses nothing.
local SNIPPET = [=[
	if newstate ~= "fight" then return end
	local button = self:GetFrameRef("supplies")
	if button then
		button:SetAttribute("type1", nil)
		button:SetAttribute("macrotext1", nil)
		button:SetAttribute("type", nil)
		button:SetAttribute("macrotext", nil)
		button:Hide(true)
	end
]=]

local function Profile()
	return ns.db and ns.db.profile
end

local function Disarm()
	current = nil
	if armedMacro ~= nil then
		button:SetAttribute("type1", nil)
		button:SetAttribute("macrotext1", nil)
		button:SetAttribute("type", nil)
		button:SetAttribute("macrotext", nil)
		armedMacro = nil
	end
end

local function Arm(entry)
	current = entry
	local macro = ns.ItemMacro(entry)
	-- Asked of the button too: a fight's snippet empties it behind our back.
	if macro == armedMacro and button:GetAttribute("macrotext1") == macro then return end
	button:SetAttribute("type1", "macro")
	button:SetAttribute("macrotext1", macro)
	button:SetAttribute("type", "macro")
	button:SetAttribute("macrotext", macro)
	armedMacro = macro
end

local function Place(db)
	local s = db.supplies
	local key = table.concat({ tostring(s.point), tostring(s.relPoint), tostring(s.x), tostring(s.y), tostring(s.size) }, ":")
	if key == placedKey then return end
	placedKey = key
	button:ClearAllPoints()
	button:SetPoint(s.point or "BOTTOM", UIParent, s.relPoint or "BOTTOM", tonumber(s.x) or 0, tonumber(s.y) or 0)
	button:SetSize(s.size, s.size)
end

-- The socket of the prompt's look round the icon (Painted.Socket), the icon in
-- its hole and rounded where the socket is. The whole button stays the size the
-- player set; a look with no socket, or Earlier art, leaves the icon on all of it.
local function Wear(db)
	local p = db.prompt
	local style, earlier, size = p.style, p.classicArt == true, db.supplies.size
	if style == woreStyle and earlier == woreEarlier and size == woreSize then return end
	woreStyle, woreEarlier, woreSize = style, earlier, size
	local Looks = ns.Looks
	local look = Looks and style and Looks.list[style]
	local key = (look and look.fallback) or style
	if look and look.fallback then look = Looks.list[key] end
	local d = ns.PaintedData and key and ns.PaintedData[key]
	local Painted = Looks and Looks.Painted
	local round, fill = false, nil
	if d and Painted and Painted.Socket and (not earlier or (look and look.paintedOnly)) then
		local u0, u1, v0, v1, share, isRound = Painted.Socket(d)
		socket:SetTexture(d.left.file)
		socket:SetTexCoord(u0, u1, v0, v1)
		Looks.Colour(socket, 1, 1, 1)
		socket:Show()
		fill, round = share, isRound
	else
		socket:Hide()
	end
	icon:ClearAllPoints()
	if fill then
		local inset = size * (1 - fill) / 2
		icon:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
		icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
	else
		icon:SetAllPoints(button)
	end
	if round and mask then
		if not masked then icon:AddMaskTexture(mask); masked = true end
		mask:Show()
	elseif masked then
		icon:RemoveMaskTexture(mask); masked = nil; mask:Hide()
	end
end


-- A left press: what a press on the prompt writes for one of your own.
local function PreClick(_, mouse)
	if InCombatLockdown() or mouse ~= "LeftButton" or not current then return end
	-- Moving since the scan armed it (Core.lua, ns.StillCut): nothing is used.
	if ns.StillCut(current, _G.GetTime()) then
		Disarm()
		return
	end
	ns.MarkAttempted(current.name, current.buff.key)
	ns.NoteScrollPress(current.buff)
	ns.Trail("press", ("pressed: %s, from the consumables button"):format(tostring(current.buff.key)), current.name)
end

-- A right press: not now, for the skip time; the next due comes up.
local function OnClick(_, mouse)
	if mouse ~= "RightButton" or InCombatLockdown() or not current then return end
	ns.SkipOwn(current.name, current.buff.key, ns.OwnSkipSeconds())
	Supplies:Refresh()
end

local function OnEnter(self)
	local tip = _G.GameTooltip
	if not tip then return end
	tip:SetOwner(self, "ANCHOR_TOP")
	if current and not joined then
		tip:AddLine(L["Manners: consumables"], 1, 0.82, 0)
		tip:AddLine(ns.BuffName(current.buff) or "", 1, 1, 1)
		tip:AddLine(L["Left-click to use it, right-click to skip it for now."], 0.75, 0.75, 0.75, true)
	elseif joined then
		tip:AddLine(L["Manners: consumables"], 1, 1, 1)
		tip:AddLine(L["Drag it to move it."], 0.75, 0.75, 0.75, true)
	else
		tip:AddLine(L["Manners: consumables"], 1, 1, 1)
		tip:AddLine(L["Drag to move it. Lock the prompt to use it."], 0.75, 0.75, 0.75, true)
	end
	ns.AddSettingsLine(tip, "who.ownApart")
	tip:Show()
end

local function OnLeave()
	local tip = _G.GameTooltip
	if tip then tip:Hide() end
end

-- Made the first time it is wanted, out of combat.
function Supplies:Create()
	if button or InCombatLockdown() then return end
	button = CreateFrame("Button", "MannersSupplies", UIParent, "SecureActionButtonTemplate")
	button:SetFrameStrata("MEDIUM")
	button:SetClampedToScreen(true)
	button:RegisterForClicks("AnyDown")
	-- A key press is a down click: without this the client takes it as neither
	-- the action nor a release while ActionButtonUseKeyDown is off (Panel.lua).
	button:SetAttribute("pressAndHoldAction", true)
	socket = button:CreateTexture(nil, "BACKGROUND")
	socket:SetAllPoints(button)
	socket:Hide()
	icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints(button)
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	if button.CreateMaskTexture and icon.AddMaskTexture then
		mask = button:CreateMaskTexture()
		mask:SetTexture(ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(icon)
		mask:Hide()
	end
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	local hl = button:GetHighlightTexture()
	if hl then hl:SetAllPoints(icon) end
	-- On the frame, for the scenarios to read.
	button.socket, button.socketMask = socket, mask
	-- Only the left button uses the item: every other one is told to do
	-- nothing, the modifier-prefixed lookups too (Prompt/Macro.lua says why).
	for index = 2, 31 do
		if index <= 5 then button:SetAttribute("type" .. index, "none") end
		button:SetAttribute("*type" .. index, "none")
	end
	button:SetScript("PreClick", PreClick)
	button:HookScript("OnClick", OnClick)
	-- What it is, under it, so a lone square on the screen reads as Manners'.
	caption = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	caption:SetPoint("TOP", button, "BOTTOM", 0, -2)
	caption:SetWidth(140)
	caption:SetWordWrap(false)
	button.caption = caption
	-- The pull ends a move (the driver hides the button itself).
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_REGEN_DISABLED")
	watch:SetScript("OnEvent", function() Supplies:Pull() end)
	button:SetScript("OnEnter", OnEnter)
	button:SetScript("OnLeave", OnLeave)
	button:Hide()
	if type(_G.RegisterStateDriver) == "function" then
		local ok, made = pcall(CreateFrame, "Frame", nil, UIParent, "SecureHandlerStateTemplate")
		if ok and type(made) == "table" and type(made.SetFrameRef) == "function" then
			made:SetFrameRef("supplies", button)
			made:SetAttribute("_onstate-" .. STATE, SNIPPET)
			_G.RegisterStateDriver(made, STATE, DRIVER)
			header = made
		end
	end
end

-- On every scan (Core.lua, TickBody), and at both ends of a fight. Out of
-- combat only: in one, the snippet has it, and nothing of yours is offered.
function Supplies:Refresh(now)
	local db = Profile()
	if not db or InCombatLockdown() then return end
	if not ns.ModuleActive("mybuffs") or not ns.ItemsApart(db) then
		if button then
			Disarm()
			button:Hide()
		end
		return
	end
	if not button then self:Create() end
	if not button then return end
	-- The next pull is a change whatever the driver last read.
	if header and header:GetAttribute("state-" .. STATE) ~= "peace" then
		header:SetAttribute("state-" .. STATE, "peace")
	end
	Place(db)
	-- Before the unlocked branch: the drag placeholder wears the look too.
	Wear(db)
	-- Unlocked (the move mode is up): shown, holding nothing, to be dragged where it goes.
	if not db.prompt.locked then
		Disarm()
		icon:SetTexture(PLACEHOLDER)
		caption:SetText(L["Manners: consumables"])
		caption:Show()
		button:Show()
		return
	end
	now = now or GetTime()
	local entry = db.enabled and not ns.SnoozeLeft(now) and ns.SupplyEntry(db, now) or nil
	if not entry then
		Disarm()
		button:Hide()
		return
	end
	Arm(entry)
	icon:SetTexture(lib.EntryIcon(entry))
	caption:SetText(ns.BuffName(entry.buff) or "")
	caption:SetShown(db.ownBuffs.apartName ~= false)
	button:Show()
end

-- Whether a scan has anything to do here: the switch on, or a button made
-- before it went off, to be taken down.
function Supplies:Wanted()
	return ns.ModuleActive("mybuffs") and (button ~= nil or ns.ItemsApart(Profile()))
end

function Supplies:Suspend()
	Supplies.Stop()
	if not button then return end
	Disarm()
	button:Hide()
end

-- In the one move mode (Prompt/Move.lua) ---------------------------------

local function Round(v) return math.floor(v + 0.5) end

-- The button's centre from the middle of the screen, in UIParent's units.
local function CentreNow()
	local x, y = button:GetCenter()
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	if type(x) ~= "number" or type(y) ~= "number" or type(sw) ~= "number" or type(sh) ~= "number" then return nil end
	local k, s, us = 1, button:GetEffectiveScale(), UIParent:GetEffectiveScale()
	if type(s) == "number" and type(us) == "number" and s > 0 and us > 0 then k = s / us end
	return x * k - sw / 2, y * k - sh / 2
end

local function Limit()
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	if type(sw) ~= "number" or type(sh) ~= "number" or sw <= 0 or sh <= 0 then return nil end
	return { -sw / 2, sw / 2, -sh / 2, sh / 2 }
end

-- The handle back over the button, once it sits where it was kept.
local function Reattach()
	if not handle then return end
	handle:ClearAllPoints()
	handle:SetAllPoints(button)
end

local function Replace()
	placedKey = nil
	Supplies:Refresh()
	Reattach()
end

local SPEC = {}
function SPEC.name() return L["Manners: consumables"] end
function SPEC.where()
	local x, y = CentreNow()
	return x and { x, y } or nil
end
function SPEC.size() return button:GetWidth(), button:GetHeight() end
function SPEC.origin()
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	if type(sw) ~= "number" or type(sh) ~= "number" then return nil end
	return sw / 2, sh / 2
end
function SPEC.canDrag() return Mover.IsOpen(PromptMove.host) and not InCombatLockdown() end
function SPEC.targets()
	local sw = UIParent:GetWidth()
	return {}, Limit(), type(sw) == "number" and { 0, 0 } or nil
end
function SPEC.nudgeHit()
	local screen, W, H = Limit(), button:GetWidth(), button:GetHeight()
	return function(x, y)
		if screen and (x - W / 2 < screen[1] or x + W / 2 > screen[2] or y - H / 2 < screen[3] or y + H / 2 > screen[4]) then
			return false
		end
		return nil
	end
end
-- Kept from the middle of the screen, in whole points, out of a fight only.
function SPEC.save(x, y)
	local db = Profile()
	if not db or InCombatLockdown() or type(x) ~= "number" or type(y) ~= "number" then return false end
	local s = db.supplies
	s.point, s.relPoint, s.x, s.y = "CENTER", "CENTER", Round(x), Round(y)
	Replace()
	return true
end
-- The button follows its handle while it is dragged.
function SPEC.follow(h)
	button:ClearAllPoints()
	button:SetPoint("CENTER", h, "CENTER", 0, 0)
end
function SPEC.restore() Replace() end
SPEC.backLabel = L["Reset position"]
SPEC.hint = L["From the middle of the screen, in points: right and up are positive."]
function SPEC.back() Supplies:ResetSpot() end

-- Whether the button is part of the move now.
function Supplies:Moving() return joined end

-- The move mode's overlay on the button, for tests.
function Supplies:Handle() return handle end

function Supplies.Start()
	if InCombatLockdown() or not ns.ModuleActive("mybuffs") then return end
	local db = Profile()
	if not (db and ns.ItemsApart(db)) then return end
	if not button then Supplies:Create() end
	if not button then return end
	Supplies:Refresh()
	if not handle then
		handle = CreateFrame("Frame", "MannersSuppliesMover", UIParent)
		handle:SetFrameStrata("TOOLTIP")
		handle:SetClampedToScreen(true)
		handle:SetMovable(true)
		Mover.Dress(handle, SPEC)
	end
	Reattach()
	handle:EnableMouse(true)
	handle:Show()
	handle.moverArt:Show()
	handle.moverArt.name:SetText(SPEC.name())
	Mover.Paint(handle)
	joined = true
end

function Supplies.Stop()
	joined = false
	if not handle then return end
	handle:EnableMouse(false)
	handle:Hide()
	handle.moverArt:Hide()
	Mover.Deselect(handle)
end

PromptMove.RegisterProvider({
	active = function() return joined end,
	start = Supplies.Start,
	stop = Supplies.Stop,
})

-- Back where it starts, under the prompt's left.
function Supplies:ResetSpot()
	local db = Profile()
	if not db or InCombatLockdown() then return end
	for k, v in pairs(DEFAULT_SPOT) do db.supplies[k] = v end
	Replace()
end

-- A fight ends the move: the driver hides the button, and nothing is armed.
function Supplies:Pull()
	Supplies.Stop()
end

-- For tests and /manners selftest.
function Supplies:Button() return button end
function Supplies:Header() return header end
function Supplies:Current() return current end
