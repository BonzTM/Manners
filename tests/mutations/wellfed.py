# Mutations for Well Fed (Buffs.lua FOOD and Foods.lua, Core.lua, Options/Who.lua,
# the layout): off by default and unread until switched on, read as an aura by
# name, never offered while a meal is on or mounted, the best food first, named
# by its item, on every class of the four clients with a table. Each is caught
# by the scenario in tests/scenarios/wellfed.lua that names it (or layout.lua).

S = "runscenarios.py"

# --- off until switched on ---

mutate("Core.lua",
       "\t\tif family.food then defaults.profile.ownBuffs.pick[family.key] = \"off\" end\n",
       "",
       "wellfed: on by default",
       expect="wellfed: off by default", script=S)

mutate("Core.lua",
       "\t\t\t\t\tlocal listed = family.scroll or (family.bagged and ns.OwnPick(family) ~= \"off\")\n",
       "\t\t\t\t\tlocal listed = family.scroll or family.bagged\n",
       "wellfed: the bags read for food with the switch off",
       expect="wellfed: off by default", script=S)

mutate("Core.lua",
       "\t\t\t\t\tlocal listed = family.scroll or (family.bagged and ns.OwnPick(family) ~= \"off\")\n",
       "\t\t\t\t\tlocal listed = family.scroll\n",
       "wellfed: food never counted in the bags",
       expect="wellfed: off by default", script=S)

mutate("Modules/MyBuffs/Options.lua",
       "\t\t\t\tif family.bagged and ns.ForgetScrolls then ns.ForgetScrolls() end\n",
       "",
       "wellfed: the bags not read again when it is switched on",
       expect="wellfed: off by default", script=S)

# --- what is offered ---

mutate("Core.lua",
       "\t\tif family.scroll or family.bagged then\n\t\t\tlocal held, heldWhy\n",
       "\t\tif family.scroll then\n\t\t\tlocal held, heldWhy\n",
       "wellfed: Automatic does not choose among foods",
       expect="wellfed: the best food you can use is the one offered", script=S)

mutate("Core.lua",
       "\t\tif family.food then local up, spell, left = ReadWellFed(family, GetTime()) if up == nil and ns.GoneWithDeath(\"own:\" .. family.key, family.throughDeath) then return false end return up, spell, left end\n",
       "",
       "wellfed: the aura never read",
       expect="wellfed: Well Fed up", script=S)

mutate("Core.lua",
       "\t\tif type(aura) == \"table\" then return true, nil, Left(aura, now) end\n",
       "\t\tif false then return true, nil, Left(aura, now) end\n",
       "wellfed: a Well Fed on you not seen",
       expect="wellfed: Well Fed up", script=S)

mutate("Core.lua",
       "\t\tif not ok or Withheld(aura) then return nil end\n\t\tif type(aura) == \"table\"",
       "\t\tif not ok then return nil end\n\t\tif type(aura) == \"table\"",
       "wellfed: a refused read taken as none",
       expect="wellfed: Well Fed up", script=S)

mutate("Core.lua",
       "\t\t\tif Eating(family) then\n\t\t\t\tmealOn = true\n\t\t\t\treturn nil, up, left, \"tried\", spell\n\t\t\tend\n",
       "",
       "wellfed: another food offered mid-meal",
       expect="wellfed: not while a meal is on", script=S)

mutate("Core.lua",
       "\t\t\tif not ok or Withheld(aura) then return true end\n",
       "\t\t\tif not ok then return true end\n",
       "wellfed: a secret active-meal read taken as absent",
       expect="wellfed: a secret or thrown meal read", script=S)

mutate("Core.lua",
       "\t\t\tif not ok or Withheld(aura) then return true end\n",
       "\t\t\tif Withheld(aura) then return true end\n",
       "wellfed: a thrown active-meal read taken as absent",
       expect="wellfed: a secret or thrown meal read", script=S)

mutate("Core.lua",
       "\t\t\tif type(_G.IsMounted) == \"function\" and plain(_G.IsMounted()) == true then\n",
       "\t\t\tif false then\n",
       "wellfed: food offered mounted",
       expect="wellfed: not while a meal is on", script=S)

mutate("Core.lua",
       "\t\t\t\tlocal name = SpellNameFor(spell.ranks[1])\n\t\t\t\tif name and not seen[name] then\n",
       "\t\t\t\tlocal name = nil\n\t\t\t\tif name and not seen[name] then\n",
       "wellfed: no meal names known",
       expect="wellfed: not while a meal is on", script=S)

mutate("Buffs.lua",
       "\t\t\t\tnameFromItem = L[\"Well Fed\"] }\n",
       "\t\t\t\t}\n",
       "wellfed: a food named for the spell its use casts",
       expect="wellfed: food in the bags and no Well Fed is offered", script=S)

mutate("Core.lua",
       "buff.family and (buff.family.enhance or buff.family.bagged) then\n",
       "buff.family and buff.family.enhance then\n",
       "wellfed: a food never probed",
       expect="wellfed: food in the bags and no Well Fed is offered", script=S)

# --- the data and its place in every class ---

mutate("Foods.lua",
       "\t\t{ 238637, 55, 1225769 },\n\t\t{ 238638, 55, 1225771 },\n",
       "\t\t{ 238638, 55, 1225771 },\n\t\t{ 238637, 55, 1225769 },\n",
       "wellfed: the table out of order",
       expect="wellfed: every client's table of food is whole and in order", script=S)

mutate("Buffs.lua",
       "\tAddFood(VANILLA_OWN[class], \"vanilla\")\n",
       "",
       "wellfed: Classic Era has no food",
       expect="wellfed: every class on a client with the table", script=S)

mutate("Buffs.lua",
       "\t\tAddFood(TBC_OWN[class], \"tbc\")\n",
       "",
       "wellfed: Burning Crusade has no food",
       expect="wellfed: every class on a client with the table", script=S)

mutate("Buffs.lua",
       "\t\tAddFood(list, \"camelot\")\n",
       "",
       "wellfed: Forever has no food",
       expect="wellfed: every class on a client with the table", script=S)

mutate("Buffs.lua",
       "\t\tAddFood(MISTS_OWN[class], \"mists\")\n",
       "",
       "wellfed: Mists has no food",
       expect="wellfed: every class on a client with the table", script=S)

mutate("Buffs.lua",
       "\t\t\tif family.key ~= \"omen\" and not family.enhance and not family.bagged then list[#list + 1] = family end\n",
       "\t\t\tif family.key ~= \"omen\" and not family.enhance then list[#list + 1] = family end\n",
       "wellfed: Classic Era's food copied to Forever",
       expect="wellfed: every class on a client with the table", script=S)

# --- the page ---

mutate("Modules/MyBuffs/Options.lua",
       "\t\t\t\t\tif family.food then return false end\n\t\t\t\t\t-- A companion pet",
       "\t\t\t\t\t-- A companion pet",
       "wellfed: the switch hidden until food is in the bags",
       expect="wellfed: off by default", script=S)

mutate("Modules/MyBuffs/Options.lua",
       "\t\t\tif (#family.spells > 1 or family.tank) and not family.bagged then\n",
       "\t\t\tif #family.spells > 1 or family.tank then\n",
       "wellfed: the switch a list of every food",
       expect="wellfed: off by default", script=S)

mutate("Options/Shared.lua",
       "\tif family.food then return true end\n\treturn ns.OwnPick(family) ~= \"off\"",
       "\tif false then return true end\n\treturn ns.OwnPick(family) ~= \"off\"",
       "wellfed: a warrior has no Myself",
       expect="wellfed: Myself is a warrior's too", script=S)

mutate("Modules/MyBuffs/Layout.lua",
       "\t\t\t\t\t\"who.own_food\",\n",
       "",
       "wellfed: the switch not placed on the page",
       expect="own_food", script=S)

# --- the page's order: each sub-option under its switch ---

mutate("Modules/MyBuffs/Layout.lua",
       "\t\t\t\t\t{ \"who.own_leave_food\", indent = true },\n",
       "\t\t\t\t\t\"who.own_leave_food\",\n",
       "wellfed: the foods to leave out no further in than Well Fed",
       expect="the foods to leave out are not right under Well Fed", script=S)

mutate("Modules/MyBuffs/Options.lua",
       "\t\t\tif ns.OwnLeaveable(family) and (family.food and true or false) == (food == true) then\n",
       "\t\t\tif ns.OwnLeaveable(family) then\n",
       "wellfed: the foods in both lists",
       expect="a food is in the general list too", script=S)

mutate("Modules/MyBuffs/Options.lua",
       "\t\t\treturn not family or ns.OwnPick(family) == \"off\" or next(LeaveChoices(true)) == nil\n",
       "\t\t\treturn not family or next(LeaveChoices(true)) == nil\n",
       "wellfed: the foods to leave out shown with Well Fed off",
       expect="with Well Fed off the list of foods is still shown", script=S)

mutate("Modules/MyBuffs/Layout.lua",
       "\t\t\t\t\t{ \"who.own_scrollspirit\", indent = true },\n",
       "\t\t\t\t\t\"who.own_scrollspirit\",\n",
       "wellfed: a scroll no further in than the Scrolls switch",
       expect="is not one step further in than the Scrolls switch", script=S)

mutate("Modules/MyBuffs/Layout.lua",
       "\t\t\t\t\t{ \"who.ownPetChoice\", indent = true },\n",
       "\t\t\t\t\t\"who.ownPetChoice\",\n",
       "wellfed: Which pet no further in than Companion pet",
       expect="Which pet is not one step further in", script=S)

mutate("Options/Window/WindowPage.lua",
       "\treturn (n == true and 1 or tonumber(n) or 1) * INDENT\n",
       "\treturn INDENT\n",
       "wellfed: two steps in drawn as one",
       expect="a row two steps in starts at", script=S)

# --- My food, stones and oils after everybody else (issue 27) ---

mutate("Queue.lua",
       "\t\tentry.priority = PRIORITY.selfLast\n",
       "",
       "wellfed: the switch leaves my food first",
       expect="wellfed: my food goes after everybody else", script=S)

mutate("Modules/MyBuffs/Options.lua",
       "\t\t\t\t\tns.db.profile.ownBuffs.itemsLast = value == true\n",
       "",
       "wellfed: the last-of-all switch writes nothing",
       expect="wellfed: my food goes after everybody else", script=S)

mutate("Foods.lua",
       "\t\t{ 16766, 35, 1248394 },\n",
       "",
       "wellfed: Forever's Undermine Clam Chowder is not food (#73)",
       expect="wellfed: every client's table of food is whole and in order", script="runscenarios.py")

# --- foods whose buff has a name of its own (issue 99) ---

mutate("Core.lua",
       "\t\t\tif up ~= false then return up, nil, left end\n",
       "",
       "wellfed: a food's own buff never read",
       expect="wellfed: a food whose buff has its own name counts as fed", script=S)

mutate("Core.lua",
       "\t\t\tif up ~= false then return up, nil, left end\n",
       "\t\t\tif up then return up, nil, left end\n",
       "wellfed: a refused read of a food's own buff taken as none",
       expect="wellfed: a food whose buff has its own name counts as fed", script=S)

mutate("Core.lua",
       "\t\t\tif not fine then return nil end\n",
       "",
       "wellfed: a thrown read of a food's own buff taken as none",
       expect="wellfed: a food whose buff has its own name counts as fed", script=S)

mutate("Buffs.lua",
       "fedAuras = fedAuras[1] and fedAuras or nil",
       "fedAuras = nil",
       "wellfed: the foods' own buffs not gathered",
       expect="wellfed: Dragonbreath Chili, Blessed Sunfruit", script=S)

mutate("Foods.lua",
       "\t\t{ 21023, 45, 25660, 25661 },\n",
       "\t\t{ 21023, 45, 25660 },\n",
       "wellfed: Chimaerok Chops lose their buff",
       expect="wellfed: Dragonbreath Chili, Blessed Sunfruit", script=S)
