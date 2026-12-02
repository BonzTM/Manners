# Mutations for Passers-by's pets too (sources.strangerPets, issue 98): the
# second round of a pet the walk found by token (Queue.lua visit, IterateUnits),
# what leaves one out (ns.StrayNameShared, ns.GroupNames), what lets one through
# (Context.lua), the words (Prompt/Paint.lua, Prompt/Button.lua) and the setting
# (Core.lua, Options/Advanced.lua, Options/Window/Layout.lua). Each is caught by
# the scenario in tests/scenarios/strangerpets.lua that names it.

S = "runscenarios.py"

# ------------------------------------------------------------ the switch
# On in a new profile: nobody asked for a stranger's pet on the prompt.
mutate("Core.lua",
       "\t\t\tstrangerPets = false,\n",
       "\t\t\tstrangerPets = true,\n",
       "strangerpets: on in a new profile",
       expect="strangerpets: off by default, and no passer-by's pet is offered", script=S)

# Walked with Passers-by off.
mutate("Queue.lua",
       "if db.sources.strangerPets == true and db.sources.strangers == true and not groupOnly then",
       "if db.sources.strangerPets == true and not groupOnly then",
       "strangerpets: the pets are walked with Passers-by off",
       expect="strangerpets: with Passers-by off no pet is offered", script=S)

# Walked for a class that reaches nobody outside the group.
mutate("Queue.lua",
       "if db.sources.strangerPets == true and db.sources.strangers == true and not groupOnly then",
       "if db.sources.strangerPets == true and db.sources.strangers == true then",
       "strangerpets: the pets are walked for a buff that reaches the group alone",
       expect="strangerpets: with Passers-by off no pet is offered", script=S)

# ------------------------------------------------------------ the walk
# The strays never walked a second time.
mutate("Queue.lua",
       "\t\tfor i = 1, #strays do fn(strays[i], nil, nil, nil, true) end\n",
       "",
       "strangerpets: the strays are not walked",
       expect="strangerpets: a passer-by's beast you target is offered, its cast line guarded with [help]", script=S)

# The cursor takes a pet in too.
mutate("Queue.lua",
       "and opts.strays and unit ~= \"mouseover\"\n",
       "and opts.strays\n",
       "strangerpets: a pet under the cursor is taken in",
       expect="strangerpets: a pet seen only under the cursor is not offered", script=S)

# Anything a player controls is a pet: totems and guardians too.
mutate("Queue.lua",
       "\t\t\t\tand plain(_G.UnitPlayerControlled(unit)) == true\n\t\t\t\tand type(plain(_G.UnitCreatureFamily(unit))) == \"string\" then\n",
       "\t\t\t\tand plain(_G.UnitPlayerControlled(unit)) == true then\n",
       "strangerpets: no creature family asked of a pet",
       expect="strangerpets: a totem or a unit with no creature family is not offered", script=S)

# A turned-down stray writes a verdict over its name.
mutate("Queue.lua",
       "\t\t\tif stray then return end\n",
       "",
       "strangerpets: a stray turned down writes a verdict",
       expect="strangerpets: a hostile pet writes no verdict over its name", script=S)

# ------------------------------------------------------------ memory
# A passer-by's pet remembered by its name alone.
mutate("Queue.lua",
       "\t\tif not pointed and not stray then\n",
       "\t\tif not pointed then\n",
       "strangerpets: a passer-by's pet is remembered",
       expect="strangerpets: a passer-by's pet on a nameplate is offered and never remembered", script=S)

# ------------------------------------------------------------ the name
# A name anything near shares no longer leaves the pet out.
mutate("Queue.lua",
       "if stray and (opts.petNames[full] or ns.StrayNameShared(full, unit)) then return end",
       "if stray and opts.petNames[full] then return end",
       "strangerpets: a name seen on anything else is no clash",
       expect="strangerpets: a pet named as anybody else seen is left out", script=S)

# A pet of the group seen on a plate is a passer-by's.
mutate("Queue.lua",
       "if stray and (opts.petNames[full] or ns.StrayNameShared(full, unit)) then return end",
       "if stray and ns.StrayNameShared(full, unit) then return end",
       "strangerpets: a group pet's name is no clash",
       expect="strangerpets: a group member's pet is left to My group's pets too", script=S)

# ------------------------------------------------------------ what lets one through
# The vehicle test asked of nobody.
mutate("Context.lua",
       "\tif pet and owner then\n",
       "\tif pet then\n",
       "strangerpets: the vehicle test is asked of a pet with no owner",
       expect="strangerpets: a passer-by's beast you target is offered, its cast line guarded with [help]", script=S)

# ------------------------------------------------------------ the words
mutate("Prompt/Paint.lua",
       "\tif entry.pet and not entry.owner then return L[\"A passer-by's pet\"] end\n",
       "",
       "strangerpets: the reason line does not say it",
       expect="strangerpets: the prompt says A passer-by's pet, says no line and files nothing in the ledger", script=S)

mutate("Prompt/Button.lua",
       "\telseif entry.pet then\n\t\tGameTooltip:AddLine(L[\"A passer-by's pet\"], 0.7, 0.7, 0.7, true)\n",
       "",
       "strangerpets: the tooltip does not say it",
       expect="strangerpets: the prompt says A passer-by's pet, says no line and files nothing in the ledger", script=S)

# ------------------------------------------------------------ the setting
mutate("Options/Advanced.lua",
       "\"sources.strangers\", \"sources.strangerPets\", ",
       "\"sources.strangers\", ",
       "strangerpets: the page's reset does not reach the switch",
       expect="strangerpets: the switch sits under Passers-by, hides with it, is on the reset list and is repaired to off", script=S)

mutate("Options/Window/Layout.lua",
       "\t\t[\"who.strangerPets\"] = \"who.strangers\",\n",
       "",
       "strangerpets: search is not told which switch shows it",
       expect="strangerpets: the switch sits under Passers-by, hides with it, is on the reset list and is repaired to off", script=S)
