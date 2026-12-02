# Mutations for Battle Shout held in a fight (GitHub issue 97).

S = "runscenarios.py"

mutate("Prompt/Paint.lua",
       "\tif ShoutOnMe(buff) == true then\n",
       "\tif false then\n",
       "battleshout-fight: a shout on you never reads as up",
       expect="battleshout-fight: a held shout found on you reads as already up", script=S)

mutate("Prompt/Paint.lua",
       "\telse\n\t\tself:UngreyIcon()\n\tend\nend\n\nfunction Prompt:Paint(",
       "\tend\nend\n\nfunction Prompt:Paint(",
       "battleshout-fight: the icon stays grey after the shout drops",
       expect="battleshout-fight: the shout gone again is a ready prompt again", script=S)

mutate("Prompt/Paint.lua",
       "\t\tif isSecret and isSecret(aura) then return nil end\n",
       "\t\tif isSecret and isSecret(aura) then return true end\n",
       "battleshout-fight: a secret read counts as up",
       expect="battleshout-fight: a secret read leaves the held face as it was", script=S)

mutate("Modules/Combat/OwnBuffs.lua",
       "\t\t\t\t\tmoments[#moments + 1] = row\n",
       "",
       "battleshout-fight: no card for the shout",
       expect="battleshout-fight: the shout card is offered, off by default", script=S)

mutate("Modules/Combat/OwnBuffs.lua",
       "\t\t\t\t\tns.MOMENT_DEFAULTS[row.key] = false\n\t\t\t\t\tns.MOMENT_KEYS[#ns.MOMENT_KEYS + 1] = row.key\n\t\t\t\tend\n\t\t\tend\n\t\tend\n\tend\nend\n\nAddShouts()",
       "\t\t\t\t\tns.MOMENT_DEFAULTS[row.key] = true\n\t\t\t\t\tns.MOMENT_KEYS[#ns.MOMENT_KEYS + 1] = row.key\n\t\t\t\tend\n\t\t\tend\n\t\tend\n\tend\nend\n\nAddShouts()",
       "battleshout-fight: the shout card on by default",
       expect="battleshout-fight: the shout card is offered, off by default", script=S)
