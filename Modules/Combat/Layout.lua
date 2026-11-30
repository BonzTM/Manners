-- Manners: Combat -- shared placement for the optional secure fight buttons.

local ns = assert(MannersAPI:ModuleContext("combat"), "Manners module API is missing")

local Layout = {}
ns.CombatLayout = Layout

local GAP = 10

function Layout.Size(profile)
	profile = profile or {}
	return math.floor(math.max(24, math.min(48, tonumber(profile.iconSize) or 30))
		* (tonumber(profile.scale) or 1) + 0.5)
end

-- The place a fight button was dragged to (the move mode, Placement.lua): from the
-- centre of the buff prompt's spot, in whole points, kept with the cards' places.
function Layout.Spot(key)
	local db = ns.db and ns.db.profile
	local places = db and type(db.moments) == "table" and db.moments.places
	local at = type(places) == "table" and key and places[key]
	local x, y = type(at) == "table" and tonumber(at.x), type(at) == "table" and tonumber(at.y)
	if x and y then return x, y end
	return nil
end

-- Beside `relative`, or, for a button with a key, where it was dragged to: from the
-- buff prompt's spot (ns.PromptMove.Anchor, which a drag of the prompt leaves behind).
function Layout.PlaceRight(button, relative, profile, key)
	button:ClearAllPoints()
	local x, y = Layout.Spot(key)
	if x then
		button:SetPoint("CENTER", ns.PromptMove.Anchor(), "CENTER", x, y)
	else
		if key and relative == ns.Prompt.regions.button then relative = ns.PromptMove.Anchor() end
		button:SetPoint("LEFT", relative, "RIGHT", GAP, 0)
	end
	local size = Layout.Size(profile)
	button:SetSize(size, size)
end

function Layout.PlaceBelow(button, relative, profile)
	button:ClearAllPoints()
	button:SetPoint("TOP", relative, "BOTTOM", 0, -GAP)
	local size = Layout.Size(profile)
	button:SetSize(size, size)
end

function Layout.RightOf(...)
	local last
	for index = 1, select("#", ...) do
		local component = select(index, ...)
		if component and type(component.Button) == "function" then
			local button = component:Button()
			local macro = button and button:GetAttribute("macrotext1")
			if type(macro) == "string" and macro ~= "" then last = button end
		end
	end
	return last or ns.Prompt.regions.button
end
