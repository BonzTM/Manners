# The Pack warning, a combat card for a hunter (off).
S = "runscenarios.py"
P = "combat-packwarn: "
OFF = P + "off by default, and only for a hunter who knows Aspect of the Pack"
ERA = P + "Classic Era reads your own Pack plainly, lit in a fight while it is on"
ANOTHER = P + "another hunter's Pack on you leaves the card dark"
FOREVER = P + "on Forever your Pack read at the pull lights the card in the fight"
CAST = P + "a cast of Aspect of the Pack in the fight lights the card"
DROP = P + "a cast of another aspect in the fight takes the card down"
PRESS = P + "a press of the card takes it down"
CASTS = P + "the card casts Aspect of the Hawk, never the Pack"
PULSE = P + "the card pulses strong and sounds once whatever the alert setting"

mutate("Modules/Combat/OwnBuffs.lua",
       "needs = { \"fight\", \"packup\" }, alert = \"strong\" }\n\t\tlist[#list + 1] = row\n\t\tns.MOMENT_DEFAULTS[row.key] = false",
       "needs = { \"fight\", \"packup\" }, alert = \"strong\" }\n\t\tlist[#list + 1] = row\n\t\tns.MOMENT_DEFAULTS[row.key] = true",
       "combat-packwarn: the warning is on by default",
       expect=OFF, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\t\t\tif mine then\n\t\t\t\t\tlocal src = plain(aura.sourceUnit)\n"
       "\t\t\t\t\tif not (type(src) == \"string\" and _G.UnitIsUnit(src, \"player\") == true) then return \"blind\" end\n"
       "\t\t\t\tend\n",
       "",
       "combat-packwarn: another hunter's Pack lights the card",
       expect=ANOTHER, script=S)
mutate("Modules/Combat/MomentsSense.lua",
       "\t\tif status == \"up\" then\n\t\t\town.worn = FOUND.id\n\t\t\treturn \"yes\"\n\t\tend\n"
       "\t\treturn \"no\", \"your Aspect of the Pack is off\"",
       "\t\tif status == \"up\" then\n\t\t\town.worn = FOUND.id\n\t\t\treturn \"no\", \"your Aspect of the Pack is on\"\n\t\tend\n"
       "\t\treturn \"yes\"",
       "combat-packwarn: a plain read of the Pack up leaves the card dark",
       expect=ERA, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\t\tif id ~= nil and Listed(slot.ownIds, id) then\n\t\t\t\tSense.OwnRecast(slot, now)",
       "\t\t\tif false then\n\t\t\t\tSense.OwnRecast(slot, now)",
       "combat-packwarn: a cast of the Pack does not light the card",
       expect=CAST, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\t\telseif (id ~= nil and Listed(slot.row.others, id)) or Went(slot) then",
       "\t\t\telseif Went(slot) then",
       "combat-packwarn: a cast of another aspect leaves the card lit",
       expect=DROP, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\t\telseif (id ~= nil and Listed(slot.row.others, id)) or Went(slot) then",
       "\t\t\telseif (id ~= nil and Listed(slot.row.others, id)) then",
       "combat-packwarn: a press of the card leaves it lit",
       expect=PRESS, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\t\tand (not row.watch or WatchKnown(row)) then",
       "\t\t\tthen",
       "combat-packwarn: the card is learned without knowing the Pack",
       expect=OFF, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\t\t\t\tif spell.key == key then\n",
       "\t\t\t\t\tif true then\n",
       "combat-packwarn: a picked Cheetah is what the card casts",
       expect=CASTS, script=S)
mutate("Modules/Combat/OwnBuffs.lua",
       "local SWITCH = { \"aspectfalcon\",",
       "local SWITCH = { \"aspectpack\", \"aspectfalcon\",",
       "combat-packwarn: the card may cast the Pack",
       expect=CASTS, script=S)
mutate("Modules/Combat/MomentsCard.lua",
       "\tif slot.row and slot.row.alert == \"strong\" then level = \"strong\" end\n",
       "",
       "combat-packwarn: the card follows the alert setting",
       expect=PULSE, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\t\tif slot.ownRoute == \"watch\" then Sense.OwnWatch(slot, GetTime()) end\n",
       "",
       "combat-packwarn: the Pack is not read at the pull",
       expect=FOREVER, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\tand (m.alertSound == true or best.row.alert == \"strong\") then",
       "\t\tand m.alertSound == true then",
       "combat-packwarn: the card is silent when the alert sound is off",
       expect=PULSE, script=S)
