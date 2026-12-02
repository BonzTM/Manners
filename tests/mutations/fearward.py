# Mutations for Fear Ward (Buffs.lua's fearward: optIn, oneTarget, neverSelf,
# cooldown; Queue.lua's Affordable; Core.lua's ns.CoolingDown; Requests.lua's
# names; the own-spell list's Covered). Each is caught by the scenario in
# tests/scenarios/fearward.lua that names it.

S = "runscenarios.py"

# The Classic Era entry (the first of three, which Forever copies), told apart
# by the lines before it.
BEFORE = ("\t\t\t-- every ten minutes. Forever's copy and Burning Crusade's are the same.\n"
          "\t\t\toptIn = true,\n\t\t},\n"
          "\t\t-- Issue 99, the owner's request: off until ticked; one tank of your group at\n"
          "\t\t-- a time; never while it cools down; its favour is thanked with the lines\n"
          "\t\t-- written for it (gift).\n")
ENTRY = ('\t\t{ key = "fearward", ranks = { 6346 }, optIn = true, oneTarget = true, neverSelf = true, '
         'cooldown = true, gift = "fearward" },\n')

# ------------------------------------------------ the data
mutate("Buffs.lua",
       BEFORE + ENTRY,
       BEFORE + ENTRY.replace("optIn = true, ", ""),
       "fearward: on without being ticked",
       expect="fearward: off by default, nobody is offered it", script=S)

mutate("Buffs.lua",
       BEFORE + ENTRY,
       BEFORE + ENTRY.replace("oneTarget = true, ", ""),
       "fearward: offered to everybody, not one tank",
       expect="fearward: ticked, the tank of your group is offered it and nobody else", script=S)

# ------------------------------------------------ the cooldown
mutate("Queue.lua",
       "\t\tif not ((usable == false and noMana == true) or (buff.cooldown and ns.CoolingDown(id))) then\n",
       "\t\tif not (usable == false and noMana == true) then\n",
       "fearward: offered while it cools down",
       expect="fearward: never offered while it cools down", script=S)

mutate("Core.lua",
       "\treturn type(start) == \"number\" and type(duration) == \"number\" and duration > 3\n",
       "\treturn type(start) == \"number\" and type(duration) == \"number\" and duration > 300\n",
       "fearward: a thirty-second cooldown read as ready",
       expect="fearward: never offered while it cools down", script=S)

# ------------------------------------------------ a spell of your own
mutate("Modules/MyBuffs/OwnSpells.lua",
       "\tif other and not other.neverSelf then return TEXT.COVERED_BUFF:format(name) end\n",
       "\tif other then return TEXT.COVERED_BUFF:format(name) end\n",
       "fearward: an own-spell Fear Ward covered by the buff for others",
       expect="fearward: an own-spell Fear Ward is kept, not covered", script=S)

# ------------------------------------------------ asked for
mutate("Requests.lua",
       "\t\tfearward = { \"fear ward\" },\n",
       "",
       "fearward: no name to ask for it by",
       expect="fearward: a group member who asks by name is offered it; a passer-by is not", script=S)
