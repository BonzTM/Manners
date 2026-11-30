-- The ask-blessing order list (Options/Window/WidgetsOrder.lua) draws the client's own
-- picture of each blessing's spell, also on a character of another class (a mage listing
-- a paladin's blessings, which the character's own probe knows nothing of); the question
-- mark is only for a spell the client has no picture of.
--
-- Every scenario name starts with "order-icons:" so the mutations in
-- tests/mutations/order-icons.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load

local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

do
	local scenario = "order-icons: blessings listed on a mage have their spell's picture, not a question mark"
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "MAGE"
	local ns = load(scenario)
	if ns then
		local ok, err = pcall(function()
			H.freshPrompt(ns, scenario)
			ns.db.profile.sources.ask = true
			ns.OpenOptions("who", true)
			local UI = ns.WindowUI
			UI.Reveal("who.askOrderPick")
			local row = UI.RowFor("who.askOrderPick")
			if not (row and row.lines and row.lines[1]) then
				fail(scenario, "SKIPPED -- the ask order list is not on Who to buff")
				return
			end
			local drawn = {}
			for i, line in ipairs(row.lines) do
				local real = line.icon.SetTexture
				line.icon.SetTexture = function(self, file, ...)
					drawn[i] = file
					return real(self, file, ...)
				end
			end
			ns.RefreshOptionsDisplay()
			local shown = 0
			for i, line in ipairs(row.lines) do
				if line:IsShown() then
					shown = shown + 1
					if drawn[i] == nil or drawn[i] == QUESTION then
						fail(scenario, "line " .. i .. " (" .. tostring(line.key) .. ") has no spell picture: " .. tostring(drawn[i]))
					end
				end
			end
			if shown == 0 then fail(scenario, "SKIPPED -- no line was drawn") end
		end)
		for _, e in ipairs(ns.errors or {}) do fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err)) end
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	Mock.reset()
end
