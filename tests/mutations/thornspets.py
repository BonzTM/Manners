# Mutations for Thorns, not to hunters and warlocks with their pet out (issue
# 98): the switch buff.notPetOut holds a tankChoice buff off a hunter or a
# warlock of the group whose pet is out (Core.lua Castable, Queue.lua visit and
# ns.PetOwnersOut), its place in Who to buff and in the window, its repair, its
# export and its reset. Each is caught by the scenario in
# tests/scenarios/thornspets.lua that names it.

S = "runscenarios.py"

DEFAULT = "thornspets: off by default, a hunter with his pet out is offered Thorns"
HELD = "thornspets: the switch keeps Thorns off a hunter and a warlock with their pet out, not off one without"
ASKED = "thornspets: a passer-by hunter and somebody asking for Thorns by name are still offered it"
TARGET = "thornspets: Also offer Thorns to my target lifts it for the target"
SWITCH = "thornspets: the switch is in Who to buff, sets only its own set, and sits under Not on me in the options window"
REPAIR = "thornspets: the set is repaired and travels with a profile"

mutate("Core.lua",
       "\t\tif opts.notPetOut and buff.tankChoice and opts.notPetOut[buff.key] and not freed then return false end\n",
       "",
       "thornspets: Castable ignores the set",
       expect=HELD, script=S)

mutate("Queue.lua",
       "\t\topts.notPetOut = not opts.asked and not owner and opts.petOwners and opts.petOwners[full] and opts.petOutHeld or nil\n",
       "",
       "thornspets: visit never hands the set on",
       expect=HELD, script=S)

mutate("Queue.lua",
       "if class and GROUP_TOKENS.petClasses[class] and plain(UnitExists(pet)) == true then",
       "if class and true and plain(UnitExists(pet)) == true then",
       "thornspets: any class with a pet out is held",
       expect=HELD, script=S)

mutate("Queue.lua",
       "if class and GROUP_TOKENS.petClasses[class] and plain(UnitExists(pet)) == true then",
       "if class and GROUP_TOKENS.petClasses[class] then",
       "thornspets: a hunter is held with no pet out",
       expect=HELD, script=S)

mutate("Queue.lua",
       "opts.notPetOut = not opts.asked and not owner",
       "opts.notPetOut = not owner",
       "thornspets: asking by name does not lift it",
       expect=ASKED, script=S)

mutate("Core.lua",
       "opts.notPetOut[buff.key] and not freed then return false end",
       "opts.notPetOut[buff.key] then return false end",
       "thornspets: Also offer to my target does not lift it",
       expect=TARGET, script=S)

mutate("Core.lua",
       "\t\t\tnotPetOut = {},\n",
       "\t\t\tnotPetOut = { thorns = true },\n",
       "thornspets: on by default",
       expect=DEFAULT, script=S)

mutate("Options/Who.lua",
       "B().notPetOut[buff.key] = value and true or nil",
       "local _ = value",
       "thornspets: the switch sets nothing",
       expect=SWITCH, script=S)

mutate("Options/Window/Layout.lua",
       "\t\t\t\tif buff.tankChoice then items[#items + 1] = { \"who.notPetOut_\" .. tostring(buff.key), indent = true } end\n",
       "",
       "thornspets: the window leaves the switch out",
       expect=SWITCH, script=S)

mutate("Core.lua",
       "\tif type(profile.buff.notPetOut) ~= \"table\" then profile.buff.notPetOut = {} end\n",
       "",
       "thornspets: a damaged set is left as it is",
       expect=REPAIR, script=S)

mutate("Commands.lua",
       "\t\t\t\t\t\t\tor name == \"buff.notPetOut\"\n",
       "",
       "thornspets: the export leaves the set out",
       expect=REPAIR, script=S)

mutate("Options/Advanced.lua",
       "\"buff.notMeInside\", \"buff.notPetOut\",",
       "\"buff.notMeInside\",",
       "thornspets: the reset leaves the set behind",
       expect="model: the reset puts", script=S)
