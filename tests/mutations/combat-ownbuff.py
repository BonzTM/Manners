# Your own self-buffs as a combat card (GitHub issue 86).
S = "runscenarios.py"
P = "combat-ownbuff: "
OFF = P + "off by default, and only for a class that has the buff"
ERA = P + "Classic Era reads the buff plainly, lit when gone and dark while up"
BLANK = P + "a rank the game withholds, with nothing recorded, stays dark"
MISSING = P + "a buff plainly missing at the pull lights the card"
CLOCK = P + "the clock reaching the buff's end lights the card"
REMOVED = P + "a removed list holding the kept instance lights the card"
SECRET = P + "a removed list the game withholds is never read as a removal"
OTHER = P + "somebody else's removed instance leaves the card dark"
RECAST = P + "a recast by its plain id goes dark and the new instance is adopted"
NEVER = P + "a rank the game calls NeverSecret is read plainly on Forever"
HIDDEN = P + "a nil read while the game may be hiding the aura stays dark"
PLACED = P + "the card's switch is placed in its own section of the Combat page"

mutate("Modules/Combat/OwnBuffs.lua",
       "ns.MOMENT_DEFAULTS[row.key] = false",
       "ns.MOMENT_DEFAULTS[row.key] = true",
       "combat-ownbuff: the card is on by default",
       expect=OFF, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\tif status == \"up\" then\n\t\t\town.worn = FOUND.id\n\t\t\treturn \"no\", \"your own buff is up\"\n\t\tend\n",
       "",
       "combat-ownbuff: a buff plainly up still lights the card",
       expect=ERA, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\tif not ok or status == \"blind\" then return \"blind\", \"your auras\" end\n",
       "\t\tif not ok then return \"blind\", \"your auras\" end\n",
       "combat-ownbuff: a blind plain read lights the card",
       expect=HIDDEN, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\tfor i = 1, #ids do\n\t\tif MaybeHidden(ids[i]) then return \"blind\" end\n\tend\n\treturn \"gone\"",
       "\treturn \"gone\"",
       "combat-ownbuff: an empty read counts as gone whatever the game says of secrecy",
       expect=BLANK, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\telseif status == \"gone\" then\n\t\town.instance, own.endsAt, own.gone = nil, nil, true\n",
       "\telseif status == \"gone\" then\n\t\town.instance, own.endsAt = nil, nil\n",
       "combat-ownbuff: a buff missing at the pull is not noted",
       expect=MISSING, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\tif own.endsAt and now >= own.endsAt then return \"yes\" end\n",
       "",
       "combat-ownbuff: the clock never lights the card",
       expect=CLOCK, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\t\tif plain(removed[i]) == own.instance then\n",
       "\t\t\tif plain(removed[i]) ~= nil then\n",
       "combat-ownbuff: any removed aura lights the card",
       expect=OTHER, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\tlocal removed = plain(info.removedAuraInstanceIDs)\n",
       "\tlocal removed = plain(info.removedAuraInstanceIDs)\n"
       "\tif removed == nil and info.removedAuraInstanceIDs ~= nil then own.instance, own.gone = nil, true end\n",
       "combat-ownbuff: a withheld removed list is taken as a removal",
       expect=SECRET, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\tif own.instance and type(removed) == \"table\" then\n",
       "\tif false and type(removed) == \"table\" then\n",
       "combat-ownbuff: the removed list is never read",
       expect=REMOVED, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\town.gone, own.instance = false, nil\n",
       "\town.instance = nil\n",
       "combat-ownbuff: a recast leaves the card lit",
       expect=RECAST, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\t\t\t\town.instance, own.adoptUntil = instance, nil\n",
       "\t\t\t\t\town.adoptUntil = nil\n",
       "combat-ownbuff: the recast's new instance is never adopted",
       expect=RECAST, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\tif Withholds() and (never == nil or level ~= never) then plainAll = false end\n",
       "\t\tif Withholds() then plainAll = false end\n",
       "combat-ownbuff: a NeverSecret rank is still watched, not read",
       expect=NEVER, script=S)
mutate("Modules/Combat/Options.lua",
       "\tself_buff = { order = 5.5, title = L[\"My own buffs\"], key = \"combat.ownbuff\" },\n",
       "",
       "combat-ownbuff: the card has no section of its own",
       expect=PLACED, script=S)
