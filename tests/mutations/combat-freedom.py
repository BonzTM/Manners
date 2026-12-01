# Blessing of Freedom on a slowed or rooted friendly target (#71).
S = "runscenarios.py"
OFFER = "combat-freedom: a paladin is offered Blessing of Freedom, off by default"
SENSE = "combat-freedom: a slowed or rooted friendly target lights it, nothing else does"

mutate("Modules/Combat/MomentsData.lua",
       "\tset.PALADIN = set.PALADIN or {}\n\ttable.insert(set.PALADIN, 1, Freedom(cooldown))\n",
       "",
       "combat-freedom: no paladin row",
       expect=OFFER, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\tif id and list[id] then return \"yes\" end\n",
       "",
       "combat-freedom: a slowing debuff is never seen",
       expect=SENSE, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\tif Secret(rec) or Secret(rec.spellId) then return \"blind\", \"your target's debuffs\" end\n",
       "",
       "combat-freedom: a withheld debuff counts as none",
       expect=SENSE, script=S)
REFUSED = "combat-freedom: an aura read the game refuses in a fight is blind, not an error"
mutate("Modules/Combat/MomentsSense.lua",
       "\tlocal ok, verdict, why = pcall(BuffWalk, slot, kinds, purge, words)\n"
       "\tif not ok then return Refused(verdict, \"your target's buffs\") end\n"
       "\treturn verdict, why\n",
       "\treturn BuffWalk(slot, kinds, purge, words)\n",
       "combat-freedom: a refused read of the target's buffs throws (issue 85)",
       expect=REFUSED, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\tlocal ok, verdict, why = pcall(ImpairWalk)\n"
       "\tif not ok then return Refused(verdict, \"your target's debuffs\") end\n"
       "\treturn verdict, why\n",
       "\treturn ImpairWalk()\n",
       "combat-freedom: a refused read of the target's debuffs throws (issue 85)",
       expect=REFUSED, script=S)
mutate("Modules/Combat/ImpairData.lua",
       "ns.IMPAIRING = build and build() or {}",
       "ns.IMPAIRING = {}",
       "combat-freedom: the list of slowing spells is empty",
       expect=OFFER, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\tif OnlyGcd(slot, now) then return \"yes\" end",
       "\t\tif slot.row.fast and OnlyGcd(slot, now) then return \"yes\" end",
       "combat-freedom: only the fast cards light under the global cooldown",
       expect="combat-freedom: the global cooldown alone keeps every card lit", script=S)
