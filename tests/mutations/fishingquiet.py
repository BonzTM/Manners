# Mutations for "Hide the prompt while I'm fishing" (filters.hideFishing):
# Queue.lua's ns.HiddenWhileFishing, the lure-only SelfEntry, Resurrect.lua's
# hold and the Quiet times reset. Caught by tests/scenarios/fishingquiet.lua.

S = "runscenarios.py"

# Not `~= false`: the switch is a boolean with a default, so that reads the same.
mutate("Queue.lua",
       "db.filters.hideFishing == true) then return false end\n",
       "db.filters.hideFishing ~= nil) then return false end\n",
       "fishingquiet: the switch read as on whenever it is set",
       expect="fishingquiet: off by default, a pole changes nothing", script=S)

mutate("Queue.lua",
       "ns.HandWeapon(16) == 20\n",
       "ns.HandWeapon(16) ~= 20\n",
       "fishingquiet: any weapon but a pole held back",
       expect="fishingquiet: a mace in the hand offers as usual", script=S)

mutate("Queue.lua",
       "if not (apart and ns.ItemFamily(family)) and (not onlyKind or family.kind == onlyKind) then\n",
       "if not (apart and ns.ItemFamily(family)) then\n",
       "fishingquiet: every own buff offered on a pole, not the lure alone",
       expect="fishingquiet: only the lure, not another own buff", script=S)

mutate("Queue.lua",
       "\tif ns.CureSelf and not onlyKind then\n",
       "\tif ns.CureSelf then\n",
       "fishingquiet: a cure for yourself offered on a pole",
       expect="fishingquiet: a cure for yourself waits too, the lure does not", script=S)

mutate("Resurrect.lua",
       "if (rejected == true and YouCannot()) or ns.HiddenWhileFishing() then return nil, nil end",
       "if (rejected == true and YouCannot()) then return nil, nil end",
       "fishingquiet: a resurrection offered on a pole",
       expect="fishingquiet: no resurrection while fishing", script=S)

mutate("Options/Advanced.lua",
       "\"filters.hideMounted\", \"filters.hideFishing\", ",
       "\"filters.hideMounted\", ",
       "fishingquiet: Quiet times reset leaves the switch on",
       expect="fishingquiet: Quiet times reset turns it off", script=S)
