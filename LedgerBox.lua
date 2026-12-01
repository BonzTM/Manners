-- Manners -- the buffs-given box.
--
-- A small box that is always on screen, for a player who wants the count of
-- buffs given without opening the ledger (CurseForge, GitHub issue 87): today's
-- and the lifetime count, from the ledger's own Summary. Off by default
-- (`givenBox`, General > Favour ledger, and the launcher menu). Plain UI, no
-- secure frame: it repaints in a fight as the ledger window does. Drag it to
-- move it (kept per character); a click opens the ledger.

local _, ns = ...
local L = ns.L

local Box = {}
ns.LedgerBox = Box

local TEXT = {
	-- %1$d today, %2$d in all: every buff you cast for somebody else, a favour
	-- returned or one given first.
	LINE = L["Buffs given: %d today, %d in all"],
	TIP = L["Drag to move it. Click to open the ledger."],
}

local box

-- Today's and the lifetime count of buffs given: returned favours and buffs
-- given first, to your group and to strangers.
function Box.Counts()
	local sum = ns.Ledger and ns.Ledger.Summary()
	if type(sum) ~= "table" then return 0, 0 end
	local t = sum.totals or {}
	local today = (sum.returned or 0) + (sum.given or 0)
	local total = (t.returned or 0) + (t.group or 0) + (t.strangers or 0)
	return today, total
end

local function Wanted()
	local profile = ns.db and ns.db.profile
	return type(profile) == "table" and profile.givenBox == true
end

local function Saved()
	local char = ns.db and ns.db.char
	return type(char) == "table" and char or nil
end

local function Place()
	box:ClearAllPoints()
	local char = Saved()
	local at = char and char.givenBoxAt
	if type(at) == "table" and type(at.point) == "string" and type(at.x) == "number" and type(at.y) == "number" then
		box:SetPoint(at.point, UIParent, type(at.relPoint) == "string" and at.relPoint or at.point, at.x, at.y)
	else
		box:SetPoint("TOP", UIParent, "TOP", 0, -120)
	end
end

local function Keep()
	local char = Saved()
	if not char or not box.GetPoint then return end
	local point, _, relPoint, x, y = box:GetPoint(1)
	if type(point) == "string" and type(x) == "number" and type(y) == "number" then
		char.givenBoxAt = { point = point, relPoint = relPoint, x = x, y = y }
	end
end

local function Build()
	box = CreateFrame("Button", "MannersGivenBox", UIParent)
	box:SetSize(220, 26)
	box:SetFrameStrata("MEDIUM")
	box:SetClampedToScreen(true)
	box:SetMovable(true)
	box:EnableMouse(true)
	box:RegisterForDrag("LeftButton")
	box:Hide()

	local back = box:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0.04, 0.04, 0.06, 0.82)
	local edge = box:CreateTexture(nil, "BORDER")
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	edge:SetWidth(3)
	box.edge = edge

	local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("LEFT", box, "LEFT", 10, 0)
	text:SetPoint("RIGHT", box, "RIGHT", -8, 0)
	text:SetJustifyH("LEFT")
	box.text = text

	box:SetScript("OnDragStart", function(self) self:StartMoving() end)
	box:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		Keep()
	end)
	box:SetScript("OnClick", function()
		if ns.Ledger then ns.Guard("ledger window", ns.Ledger.Show) end
	end)
	box:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine(L["Favour ledger"])
		GameTooltip:AddLine(TEXT.TIP, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	box:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	Place()
end

-- Shown or hidden as the switch says, with the counts as they are now. Called
-- by the ledger whenever its numbers change, at login, and by the switch.
function Box.Refresh()
	if not Wanted() then
		if box then box:Hide() end
		return
	end
	if not box then Build() end
	local c = ns.db.profile.prompt and ns.db.profile.prompt.accentColor
	if type(c) == "table" and type(c[1]) == "number" then
		box.edge:SetColorTexture(c[1], c[2], c[3], 0.9)
	else
		box.edge:SetColorTexture(0.45, 0.4, 0.9, 0.9)
	end
	local today, total = Box.Counts()
	box.text:SetText(TEXT.LINE:format(today, total))
	box:Show()
end

function Box.Set(on)
	ns.db.profile.givenBox = on == true
	Box.Refresh()
end

-- For the scenarios.
function Box.Frame()
	return box
end
