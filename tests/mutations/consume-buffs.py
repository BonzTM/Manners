# Mutations for flasks, elixirs and stat scrolls (Buffs.lua CONSUME and
# ns.ConsumableAuras, Consumables.lua, Core.lua ReadConsumable and OwnVerdict,
# Options/Who.lua, the layout, Prompt/Macro.lua allyscroll, Clicks.lua's bar
# shape): the families on every class of four clients, off by default, shown
# with one in the bags, read by the auras' ids, a flask in both elixir slots on
# Burning Crusade and Mists, a scroll per stat used on you by name and never
# over a class buff of its stat, held back mounted and, with the switch, out of
# dungeons. Each is caught by the scenario in tests/scenarios/consume-buffs.lua
# that names it (or layout.lua).

S = "runscenarios.py"

# --- the data and the families ---

mutate("Consumables.lua",
       "\ttbc = {\n\t\tflaskFills = true,\n",
       "\ttbc = {\n",
       "consume-buffs: Burning Crusade's flask fills no elixir slot",
       expect="consume-buffs: every client's table is whole and in order", script=S)

mutate("Buffs.lua",
       "\tfor _, family in ipairs(CONSUME[client] or {}) do\n\t\ttable.insert(list, at, family)\n",
       "\tfor _, family in ipairs(client == \"mists\" and CONSUME[client] or {}) do\n\t\ttable.insert(list, at, family)\n",
       "consume-buffs: the families on Mists' lists alone",
       expect="consume-buffs: every class has the families, retail none", script=S)

mutate("Buffs.lua",
       "\t\tif flask and data.flaskFills then\n",
       "\t\tif flask and data.flaskFills and false then\n",
       "consume-buffs: a flask fills no elixir slot",
       expect="consume-buffs: a flask fills both elixir slots on Burning Crusade and Mists", script=S)

mutate("Buffs.lua",
       "\t\tif flask and data.flaskFills then\n",
       "\t\tif flask then\n",
       "consume-buffs: a flask fills the elixir slot everywhere",
       expect="consume-buffs: a flask beside an elixir on Classic Era and Forever", script=S)

mutate("Buffs.lua",
       "\t\t\t\tnameFromItem = label, onAlly = ally, castOnOthers = ally }\n",
       "\t\t\t\tnameFromItem = label, castOnOthers = ally }\n",
       "consume-buffs: a scroll used on whoever is targeted",
       expect="consume-buffs: a scroll is used on you by name", script=S)

mutate("Buffs.lua",
       "\t\t\t\tnameFromItem = label, onAlly = ally, castOnOthers = ally }\n",
       "\t\t\t\tnameFromItem = label, onAlly = ally }\n",
       "consume-buffs: a scroll from somebody else taken for your own aura",
       expect="consume-buffs: a scroll stays a blocker and another's is their favour", script=S)

mutate("Buffs.lua",
       "\t\t\tfor _, id in ipairs(buff.blockers or {}) do blocked = blocked or own[id] == true end\n",
       "",
       "consume-buffs: a scroll offered over the class buff of its stat",
       expect="consume-buffs: a Scroll of Intellect waits under Arcane Intellect", script=S)

mutate("Buffs.lua",
       "\tfor _, id in ipairs(family.covers or {}) do add(id) end\n",
       "",
       "consume-buffs: what covers a family never read",
       expect="consume-buffs: a flask fills both elixir slots on Burning Crusade and Mists", script=S)

# --- off until switched on, and the page ---

mutate("Core.lua",
       "\t\tif family.consumable then defaults.profile.ownBuffs.pick[family.key] = \"off\" end\n",
       "",
       "consume-buffs: on by default",
       expect="consume-buffs: off by default", script=S)

mutate("Modules/MyBuffs/Options.lua",
       "\t\t\t\t\tif family.consumable then return pick() == \"off\" and not Consumable.Held(family) end\n",
       "",
       "consume-buffs: the switch hidden until switched on",
       expect="consume-buffs: off by default", script=S)

mutate("Modules/MyBuffs/Options.lua",
       "if type(n) == \"number\" and n > 0 then return true end",
       "if type(n) == \"number\" and n > 0 then return false end",
       "consume-buffs: the switch hidden with one in the bags",
       expect="consume-buffs: off by default", script=S)

mutate("Modules/MyBuffs/Layout.lua",
       "\t\t\t\t\t\"who.own_flask\",\n",
       "",
       "consume-buffs: the flask switch not placed on the page",
       expect="own_flask", script=S)

mutate("Modules/MyBuffs/Options.lua",
       "\t\t\t\tname = L[\"Consumables only in dungeons and raids\"],\n\t\t\t\tdesc = L[\"On: the reminder for an oil or a stone for your weapon, for food, and for a flask, an elixir or a scroll comes up only in a dungeon or a raid, not out in the world. Poisons and fishing lures are not held back.\"],\n",
       "\t\t\t\tname = L[\"Oils, stones and food only in dungeons and raids\"],\n\t\t\t\tdesc = L[\"On: the reminder for an oil or a stone for your weapon, and for food, comes up only in a dungeon or a raid, not out in the world. Poisons and fishing lures are not held back.\"],\n",
       "consume-buffs: the dungeon switch's words left as they were",
       expect="consume-buffs: held to dungeons and raids with the switch", script=S)

# --- the reading ---

mutate("Core.lua",
       "\t\tif family.consumable then local up, spell, left = ReadConsumable(family, GetTime()) if up == nil and ns.GoneWithDeath(\"own:\" .. family.key, family.throughDeath) then return false end return up, spell, left end\n",
       "",
       "consume-buffs: read as a spell of yours",
       expect="consume-buffs: a flask fills both elixir slots on Burning Crusade and Mists", script=S)

mutate("Core.lua",
       "\t\t\tlocal aura = byId(\"player\", id)\n\t\t\tif Withheld(aura) then\n",
       "\t\t\tlocal aura = byId(\"player\", id)\n\t\t\tif false then\n",
       "consume-buffs: a refused read taken as none",
       expect="consume-buffs: a flask up, or a refused read, is not offered", script=S)

mutate("Core.lua",
       "\t\t\telseif not refused and HiddenAura(id) then\n\t\t\t\trefused = true\n\t\t\tend\n\t\tend\n\t\tif refused then return nil end\n\t\treturn false\n\tend\n\t-- Elixirs to keep up (Buffs.lua, `keep`; ns.KeepTicks): the auras that say\n",
       "\t\t\tend\n\t\tend\n\t\tif refused then return nil end\n\t\treturn false\n\tend\n\t-- Elixirs to keep up (Buffs.lua, `keep`; ns.KeepTicks): the auras that say\n",
       "consume-buffs: an aura the client keeps secret read as missing",
       expect="consume-buffs: a flask up, or a refused read, is not offered", script=S)

mutate("Core.lua",
       "\t\t\telseif type(aura) == \"table\" then\n\t\t\t\treturn true, Left(aura, now)\n",
       "\t\t\telseif type(aura) == \"table\" and false then\n\t\t\t\treturn true, Left(aura, now)\n",
       "consume-buffs: a flask on you not seen",
       expect="consume-buffs: a flask up, or a refused read, is not offered", script=S)

mutate("Core.lua",
       "\t\tlocal ok, up, left = pcall(ScanConsumable, byId, ns.ConsumableAuras(family), now)\n",
       "\t\tlocal ok, up, left = true, ScanConsumable(byId, ns.ConsumableAuras(family), now)\n",
       "consume-buffs: a read that throws taken past",
       expect="consume-buffs: a flask up, or a refused read, is not offered", script=S)

# --- held back ---

mutate("Core.lua",
       "\t\tif family.consumable and type(_G.IsMounted) == \"function\" and plain(_G.IsMounted()) == true then\n",
       "\t\tif false then\n",
       "consume-buffs: offered mounted",
       expect="consume-buffs: mounted, nothing is offered", script=S)

mutate("Core.lua",
       "\t\tif family.consumable then return true end\n",
       "",
       "consume-buffs: not held to dungeons",
       expect="consume-buffs: held to dungeons and raids with the switch", script=S)

mutate("Core.lua",
       "\t\tif type(usable) == \"function\" and plain(usable(item)) ~= true then\n",
       "\t\tif false and type(usable) == \"function\" and plain(usable(item)) ~= true then\n",
       "consume-buffs: an item the game refuses is still offered",
       expect="consume-buffs: unusable and cooling bag items are passed over", script=S)

mutate("Core.lua",
       "\t\t\tand start + duration - GetTime() > 0 then\n",
       "\t\t\tand start + duration - GetTime() < 0 then\n",
       "consume-buffs: an item on cooldown is offered",
       expect="consume-buffs: unusable and cooling bag items are passed over", script=S)

mutate("Core.lua",
       "\t\tif type(usable) == \"function\" and plain(usable(item)) ~= true then\n",
       "\t\tif type(usable) == \"function\" and plain(usable(item)) == false then\n",
       "consume-buffs: a secret item answer is offered",
       expect="consume-buffs: unusable and cooling bag items are passed over", script=S)

# --- the press ---

mutate("Prompt/Macro.lua",
       "\t\tif entry.buff and entry.buff.onAlly then return \"allyscroll\" end\n",
       "",
       "consume-buffs: a scroll used on whoever is targeted, by the macro",
       expect="consume-buffs: a scroll is used on you by name", script=S)

mutate("Prompt/Macro.lua",
       "\tlocal restore = not StillTargeted(entry) or Prompt.armedForFight == true\n\treturn lines, restore,\n\t\t{ targeted = true, selfCast = false, onSelf = true, aimedAt = entry.targetName or entry.name }\nend\n\n-- Whether the client reads",
       "\treturn lines, false,\n\t\t{ targeted = true, selfCast = false, onSelf = true, aimedAt = entry.targetName or entry.name }\nend\n\n-- Whether the client reads",
       "consume-buffs: your target not handed back after a scroll",
       expect="consume-buffs: a scroll is used on you by name", script=S)

mutate("Clicks.lua",
       "\t\telseif command == \"use\" and arg:match(\"^item:%d+$\") and OneOfMine(select(2, Command(rest[2]))) then\n\t\t\ti = i + 1\n",
       "",
       "consume-buffs: the bar's scroll used on you taken for the player's",
       expect="consume-buffs: the bar macro keeps a scroll used on you as its own", script=S)

# Magical Awareness off on a new profile (Core.lua, onByDefault never read).
mutate("Core.lua",
       "\t\tif family.onByDefault then defaults.profile.ownBuffs.pick[family.key] = \"auto\" end\n",
       "",
       "consume-buffs: Magical Awareness off by default",
       expect="Magical Awareness is not on on a new profile", script=S)

# Magical Awareness gone from Forever.
mutate("Buffs.lua",
       "\t\t\t\tlist[#list + 1] = aware\n",
       "",
       "consume-buffs: no Magical Awareness on Forever",
       expect="Forever has no Magical Awareness family", script=S)

# The censer left out.
mutate("Buffs.lua",
       "{ { 281371, 1, 1297774 }, { 275730, 1, 1297774 } }",
       "{ { 281371, 1, 1297774 } }",
       "consume-buffs: the censer left out of Magical Awareness",
       expect="a censer in the bags: not offered", script=S)

# Magical Awareness's switch shown to everyone, item or not.
mutate("Modules/MyBuffs/Options.lua",
       "\t\t\t\t\tif family.onByDefault then return not Consumable.Held(family) end\n",
       "",
       "consume-buffs: Magical Awareness's switch shown with nothing in the bags",
       expect="the switch shows with no attractor or censer in the bags", script=S)

# Magical Awareness's page shown to every class, on and with nothing in the bags.
mutate("Options/Shared.lua",
       "\tif family.onByDefault then return Page.BaggedHeld(family) end\n",
       "",
       "consume-buffs: Magical Awareness gives every class Myself",
       expect="the page counts Magical Awareness with nothing in the bags", script=S)
