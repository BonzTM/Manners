# Mutations for the one move mode (Prompt/Move.lua's PromptMove, Modules/Combat/
# Placement.lua, Modules/Combat/Moments.lua's Pin, Layout.lua's spots,
# Modules/MyBuffs/Supplies.lua). Each names the scenario in
# tests/scenarios/move-mode.lua that has to catch it.

S = "runscenarios.py"
N = "move-mode: "
CARDS = N + "dragging the buff prompt moves none of the combat cards"
ONE = N + "the one mode is opened by every Move and Done brings the options back on that page"
FIGHT = N + "a fight's start ends the mode cleanly and nothing opens after it"
BUTTONS = N + "break free and the cure are in the move, each moved alone and kept"
M = "Prompt/Move.lua"
P = "Modules/Combat/Placement.lua"

mutate(M,
       "\tfor _, f in ipairs(followers) do ns.Guard(\"prompt move followers\", f.pin, dx, dy) end\n",
       "",
       "move-mode: a drop of the prompt does not keep the cards where they stand",
       expect=CARDS, script=S)
mutate(M,
       "\tif not anchor or (held and not first) or (InCombatLockdown() and not first) then return end\n",
       "\tif not anchor or (InCombatLockdown() and not first) then return end\n",
       "move-mode: the cards' spot follows the prompt while it is dragged",
       expect=CARDS, script=S)
mutate("Modules/Combat/Moments.lua",
       "\tm.promptX = Round((tonumber(m.promptX) or 0) - dx)\n",
       "\tm.promptX = Round((tonumber(m.promptX) or 0) + dx)\n",
       "move-mode: the row's start is pinned the wrong way",
       expect=CARDS, script=S)
mutate("Modules/Combat/Moments.lua",
       "\tat:SetPoint(\"CENTER\", origin, \"CENTER\", tonumber(moments.promptX) or 0, tonumber(moments.promptY) or DefaultY(H))\n",
       "\tat:SetPoint(\"CENTER\", R.button, \"CENTER\", tonumber(moments.promptX) or 0, tonumber(moments.promptY) or DefaultY(H))\n",
       "move-mode: the cards hang on the prompt itself",
       expect=CARDS, script=S)
mutate(M,
       "\treturnPage = open and page or nil\n",
       "\treturnPage = nil\n",
       "move-mode: Done does not come back to the page the move began on",
       expect=ONE, script=S)
mutate(M,
       "\tif open and ns.CloseOptions and db.enabled then ns.Guard(\"options close\", ns.CloseOptions) end\n",
       "",
       "move-mode: the options window stays over the move",
       expect=ONE, script=S)
mutate("Options/Shared.lua",
       "\t\t\tif ns.PromptMove then ns.PromptMove.Begin() end\n",
       "\t\t\tns.addon:HandleSlash(\"unlock\")\n",
       "move-mode: Look's Move opens a mode of its own, with no way back",
       expect=ONE, script=S)
mutate(M,
       "\tlocal db = ns.db and ns.db.profile\n\tif was and db and db.prompt.locked == false and not (Prompt.EditUnlocked and Prompt:EditUnlocked()) then\n\t\tdb.prompt.locked = true\n\tend\n",
       "",
       "move-mode: a fight leaves the prompt unlocked, so the move comes back after it",
       expect=FIGHT, script=S)
mutate(P,
       "\t\tif not SetSpot(def.key, x, y) then return false end\n",
       "\t\tif false then return false end\n",
       "move-mode: a dropped fight button's place is not kept",
       expect=BUTTONS, script=S)
mutate("Modules/Combat/Layout.lua",
       "\t\tbutton:SetPoint(\"CENTER\", ns.PromptMove.Anchor(), \"CENTER\", x, y)\n",
       "\t\tbutton:SetPoint(\"LEFT\", relative, \"RIGHT\", GAP, 0)\n",
       "move-mode: a fight button ignores the place it was dragged to",
       expect=BUTTONS, script=S)
mutate(P,
       "\t\tlocal shown = frame:IsShown() and frame:IsMouseEnabled() and (slot ~= nil) == (not stacked)\n",
       "\t\tlocal shown = frame:IsShown() and frame:IsMouseEnabled() and (slot ~= nil) == true\n",
       "move-mode: one spot shows the cards' movers, not its box",
       expect="combat-placement: All in one spot is one box to drag, and a look shows the cards one after another",
       script=S)
mutate(P,
       "\tShowFight()\nend\n",
       "end\n",
       "move-mode: break free wears no outline in the move",
       expect=BUTTONS, script=S)
