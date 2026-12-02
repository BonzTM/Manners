# Mutations for GitHub issue 99 (a mage's mana gem to conjure: Buffs.lua's
# makemanagem family, Core.lua's `bestItem` reading, the layout slot, the
# description and the debug line). Each is caught by the scenario in
# tests/scenarios/conjuregem.lua that names it.

S = "runscenarios.py"

# Any gem on the list counts, not only the best rank's.
mutate("Core.lua",
       "\t\t\t\t\t\t\tif family.bestItem then\n",
       "\t\t\t\t\t\t\tif false and family.bestItem then\n",
       "conjuregem: any gem counts, not the best",
       expect="conjuregem: forever: a lesser gem in the bags, the best is still offered", script=S)

# A rank learned does not make the bags be read again.
mutate("Core.lua",
       "\t\t\t\t\tif ns.ForgetScrolls then ns.ForgetScrolls() end\n",
       "",
       "conjuregem: a new rank waits for a bag change",
       expect="conjuregem: a new rank learned, the gem it makes is asked for", script=S)

# On by default.
mutate("Buffs.lua",
       "optIn = true, still = true, spells = { { key = \"conjuremanagem\"",
       "still = true, spells = { { key = \"conjuremanagem\"",
       "conjuregem: on by default",
       expect="conjuregem: off in a new profile; ticked it is offered, unticked nothing is", script=S)

# Made on the run.
mutate("Buffs.lua",
       "optIn = true, still = true, spells = { { key = \"conjuremanagem\"",
       "optIn = true, spells = { { key = \"conjuremanagem\"",
       "conjuregem: made on the run",
       expect="conjuregem: on the move it waits; standing still it comes back", script=S)

# Burning Crusade left without the family.
mutate("Buffs.lua",
       "\tPlace(TBC_OWN.MAGE, MakeManaGem({ 27101, 10054, 10053, 3552, 759 }, { 22044, 8008, 8007, 5513, 5514 }))\n",
       "",
       "conjuregem: TBC has no family",
       expect="conjuregem: offered on every client that has the spell", script=S)

# The switch not placed on the page.
mutate("Modules/MyBuffs/Layout.lua",
       "\t\t\t\t\t{ \"who.own_makemanagem\", indent = true },\n",
       "",
       "conjuregem: the switch not placed",
       expect="conjuregem: the switch is placed on My own buffs under the mage's own", script=S)

# The debug line silent about the gem in the bags.
mutate("Commands.lua",
       "\t\telseif why == \"up\" and family.holds and family.bestItem then\n",
       "\t\telseif why == \"up\" and family.holds and family.bestItem and false then\n",
       "conjuregem: the debug line silent",
       expect="conjuregem: the debug line says the best mana gem is in your bags", script=S)

# The switch's description falls back to the healthstone's.
mutate("Modules/MyBuffs/Options.lua",
       "\t\t\t\t\tor family.holds and family.bestItem\n",
       "\t\t\t\t\tor family.holds and family.bestItem and false\n",
       "conjuregem: the description is the healthstone's",
       expect="conjuregem: off in a new profile; ticked it is offered, unticked nothing is", script=S)
