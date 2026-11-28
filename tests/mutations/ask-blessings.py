# A Paladin blessing choice is real, and the second Paladin is not redundant.

S = "runscenarios.py"

mutate("Core.lua",
       '\t\t\tinTowns = false,\n',
       '\t\t\tinTowns = false,\n\t\t\tblessing = "kings",\n',
       "ask-blessings: a new profile pins one Paladin blessing",
       expect="ask-blessings: an invalid saved choice is repaired to Automatic",
       script=S)

mutate("Ask.lua",
       "\t\t\t\tif buff and Suits(buff, me, unit, grouped, level, own and i == 1)\n",
       "\t\t\t\tif buff and Suits(buff, me, unit, grouped, level, false)\n",
       "ask-blessings: an explicit Paladin blessing is ignored",
       expect="ask-blessings: a chosen Paladin blessing is the one Manners asks for",
       script=S)

mutate("Ask.lua",
       "\t\t\t\t\tif giver == nil and not AskedByOtherPaladin(name, buff.key, now) then return nil end\n",
       "\t\t\t\t\tif giver == nil then return nil end\n",
       "ask-blessings: the second Paladin repeats the first blessing",
       expect="ask-blessings: Automatic asks another reachable Paladin for a different blessing",
       script=S)

mutate("Options/Who.lua",
       '\t\tname = L["Blessing to ask a paladin for"],\n',
       '\t\tname = L["Ask in"],\n',
       "ask-blessings: the Paladin choice has no own control",
       expect="ask-blessings: a chosen Paladin blessing is the one Manners asks for: the blessing control does not list this client's blessings",
       script=S)
