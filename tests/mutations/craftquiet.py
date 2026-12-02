# Mutations for "Hide the prompt while I'm crafting" (filters.hideCrafting):
# Queue.lua's ns.HiddenWhileCrafting and its BuildQueue hold, Core.lua's
# profession window events, Resurrect.lua's hold and the Quiet times reset.
# Caught by tests/scenarios/craftquiet.lua.

S = "runscenarios.py"

# Not `~= false`: the switch is a boolean with a default, so that reads the same.
mutate("Queue.lua",
       "hideCrafting == true) then return false end",
       "hideCrafting ~= nil) then return false end",
       "craftquiet: the switch read as on whenever it is set",
       expect="craftquiet: off by default, an open profession window changes nothing", script=S)

mutate("Queue.lua",
       "\tif ns.HiddenWhileCrafting() then return {}, true end\n",
       "",
       "craftquiet: BuildQueue does not hold for crafting",
       expect="craftquiet: with the profession window open nobody is offered", script=S)

mutate("Core.lua",
       "function addon:TRADE_SKILL_CLOSE() ns.craftWindowOpen = false end",
       "function addon:TRADE_SKILL_CLOSE() ns.craftWindowOpen = true end",
       "craftquiet: closing the window leaves the hold on",
       expect="craftquiet: closing the window brings offers back", script=S)

mutate("Queue.lua",
       "if plain(trade) == true then",
       "if plain(trade) ~= nil then",
       "craftquiet: every cast counts as a craft",
       expect="craftquiet: a tradeskill cast holds the prompt, another cast does not", script=S)

mutate("Queue.lua",
       "or now) + 2",
       "or now) + 600",
       "craftquiet: the hold outlasts the craft",
       expect="craftquiet: the hold lasts two seconds past the last craft, then offers come back", script=S)

mutate("Queue.lua",
       "\tif InCombatLockdown() or (type(_G.UnitAffectingCombat) == \"function\" and plain(_G.UnitAffectingCombat(\"player\")) == true) then return false end\n",
       "",
       "craftquiet: the hold stands in a fight",
       expect="craftquiet: in a fight it holds nothing", script=S)

mutate("Resurrect.lua",
       "return (ns.HiddenWhileMounted() or ns.HiddenWhileCrafting()) and true or false",
       "return (ns.HiddenWhileMounted()) and true or false",
       "craftquiet: a resurrection offered while crafting",
       expect="craftquiet: no resurrection while crafting", script=S)

mutate("Options/Advanced.lua",
       "\"filters.hideFishing\", \"filters.hideCrafting\", ",
       "\"filters.hideFishing\", ",
       "craftquiet: Quiet times reset leaves the switch on",
       expect="craftquiet: Quiet times reset turns it off", script=S)
