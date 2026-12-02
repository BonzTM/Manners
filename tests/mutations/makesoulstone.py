# Mutations for GitHub issue 99 (a warlock's Soulstone to make: Buffs.lua's
# makesoulstone family, the layout slot and the debug line). Each is caught by
# the scenario in tests/scenarios/makesoulstone.lua that names it.

S = "runscenarios.py"

# Classic Era and Forever left without the family.
mutate("Buffs.lua",
       "\tPlace(VANILLA_OWN.WARLOCK, MakeSoulstone(STONE_RANKS, STONE_ITEMS))\n"
       "\tPlace(CAMELOT_OWN.WARLOCK, MakeSoulstone(STONE_RANKS, STONE_ITEMS))\n",
       "",
       "makesoulstone: Classic Era and Forever have no family",
       expect="makesoulstone: offered on Classic Era, Forever and Burning Crusade, absent on Mists and retail", script=S)

# On by default.
mutate("Buffs.lua",
       "\t\t\toptIn = true, soulstone = true, reagent = 6265,\n",
       "\t\t\tsoulstone = true, reagent = 6265,\n",
       "makesoulstone: on by default",
       expect="makesoulstone: off in a new profile; ticked it is offered, unticked nothing is", script=S)

# Made on the run.
mutate("Buffs.lua",
       "toggle = true, holds = true, still = true,\n\t\t\toptIn = true, soulstone",
       "toggle = true, holds = true,\n\t\t\toptIn = true, soulstone",
       "makesoulstone: made on the run",
       expect="makesoulstone: on the move it waits; standing still it comes back", script=S)

# No Soul Shard asked for.
mutate("Buffs.lua",
       "optIn = true, soulstone = true, reagent = 6265,\n",
       "optIn = true, soulstone = true,\n",
       "makesoulstone: no shard asked for",
       expect="makesoulstone: forever: no Soul Shard, nothing is offered and the debug line says so", script=S)

# One rank's stone not counted.
mutate("Buffs.lua",
       "local STONE_ITEMS = { 16896, 16895, 16893, 16892, 5232 }",
       "local STONE_ITEMS = { 16896, 16895, 16893, 5232 }",
       "makesoulstone: a Lesser Soulstone does not count",
       expect="makesoulstone: forever: a Soulstone of any rank in the bags, nothing is offered", script=S)

# The switch not placed on the page.
mutate("Modules/MyBuffs/Layout.lua",
       "\t\t\t\t\t{ \"who.own_makesoulstone\", indent = true },\n",
       "",
       "makesoulstone: the switch not placed",
       expect="makesoulstone: the switch is placed on My own buffs under the warlock's own", script=S)

# The debug line silent about the Soulstone in the bags.
mutate("Commands.lua",
       "\t\telseif why == \"up\" and family.soulstone then\n",
       "\t\telseif why == \"up\" and family.soulstone and false then\n",
       "makesoulstone: the debug line silent",
       expect="makesoulstone: the debug line says a Soulstone is in your bags", script=S)
