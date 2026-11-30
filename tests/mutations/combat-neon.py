# Mutations for the Neon look of the combat cards (Modules/Combat/MomentsCard.lua,
# Moments.lua's CardSize and Place, Init.lua's repair, the two controls in
# Modules/Combat/Options.lua). Caught by tests/scenarios/combat-neon.lua; each
# undoes one rule.

S = "runscenarios.py"
CARD = "Modules/Combat/MomentsCard.lua"
MOM = "Modules/Combat/Moments.lua"
OPT = "Modules/Combat/Options.lua"
INIT = "Modules/Combat/Init.lua"

mutate(MOM,
       "\t\treturn Card.NeonWidth(h), h, scale\n",
       "\t\treturn w, h, scale\n",
       "combat-neon: the card is not a square",
       expect="combat-neon: the card is a square of the slider's height", script=S)

mutate(CARD,
       "\t\tcard.shot:SetBlendMode(\"ADD\")\n",
       "\t\tcard.shot:SetBlendMode(\"BLEND\")\n",
       "combat-neon: the frame is not ADD blended",
       expect="combat-neon: the painted frame is the neon texture", script=S)

mutate(CARD,
       "\t\tOver(card.shot, card.anchor, NEON_INNER, side)\n",
       "\t\tcard.shot:SetAllPoints(card.anchor)\n",
       "combat-neon: the frame stops at the square, its bloom cut",
       expect="combat-neon: the painted frame is the neon texture", script=S)

mutate(CARD,
       "\tlocal at = { l = 0, t = 0, r = h / w, b = 1 }\n",
       "\tlocal at = { l = 0, t = 0, r = 0.5, b = 1 }\n",
       "combat-neon: the icon does not fill the square",
       expect="combat-neon: the painted frame is the neon texture", script=S)

mutate(CARD,
       "\tlocal text = Card.NeonText()\n\tlocal at =",
       "\tlocal text = true\n\tlocal at =",
       "combat-neon: the words show without the toggle",
       expect="combat-neon: the name and reason sit beside the square only with the toggle", script=S)

mutate(CARD,
       "\tif Card.NeonText() then return math.floor(h * NEON_TEXT_WIDE + 0.5) end\n\treturn h\n",
       "\treturn h\n",
       "combat-neon: the card is not wider with the words",
       expect="combat-neon: the name and reason sit beside the square only with the toggle", script=S)

mutate(MOM,
       "\tlocal dx, dy = W + ROW_GAP, 0\n",
       "\tlocal dx, dy = H + ROW_GAP, 0\n",
       "combat-neon: the row steps by the card's height, not its width",
       expect="combat-neon: the row's spacing uses the square's width", script=S)

mutate(CARD,
       "\t\tif not on then\n\t\t\tneon:Stop()\n",
       "\t\tif false then\n\t\t\tneon:Stop()\n",
       "combat-neon: the glow pulses on a dark card",
       expect="combat-neon: the glow pulses only while the card is lit", script=S)

mutate(CARD,
       "\t\tif level == \"none\" or steady then\n\t\t\tneon:Stop()\n",
       "\t\tif steady then\n\t\t\tneon:Stop()\n",
       "combat-neon: the glow pulses with the alert off",
       expect="combat-neon: the glow pulses only while the card is lit", script=S)

mutate(CARD,
       "\t\t\t\tfade:SetToAlpha(NEON_LOW)\n\t\t\t\tfade:SetDuration(NEON_HALF)\n\t\t\tend\n\t\t\tslot.neonLevel = level",
       "\t\t\t\tfade:SetToAlpha(0.1)\n\t\t\t\tfade:SetDuration(NEON_HALF)\n\t\t\tend\n\t\t\tslot.neonLevel = level",
       "combat-neon: the pulse dips to near nothing",
       expect="combat-neon: the glow pulses only while the card is lit", script=S)

mutate(CARD,
       "\t\tpulse:Stop()\n\t\tflare:Hide()\n\t\tif not on then\n\t\t\tneon:Stop()",
       "\t\tpulse:Stop()\n\t\tflare:Hide()\n\t\tslot.button:SetAttribute(\"type1\", nil)\n\t\tif not on then\n\t\t\tneon:Stop()",
       "combat-neon: the glow writes on the secure button in a fight",
       expect="combat-neon: the glow pulses only while the card is lit", script=S)

mutate(CARD,
       "\tif key == \"same\" or key == Card.NEON then return true end\n",
       "\tif key == \"same\" then return true end\n",
       "combat-neon: Neon is reset to the Manners look",
       expect="combat-neon: an unknown look still falls back", script=S)

mutate(CARD,
       "\treturn type(key) == \"string\" and Looks.Allowed()[key] == true\n",
       "\treturn true\n",
       "combat-neon: an unknown look is kept",
       expect="combat-neon: an unknown look still falls back", script=S)

mutate("Core.lua",
       "alert = \"pulse\", alertSound = false, neonText = false,",
       "alert = \"pulse\", alertSound = false, neonText = true,",
       "combat-neon: the name beside the icon is on by default",
       expect="combat-neon: an unknown look still falls back", script=S)

mutate(OPT,
       "width = \"full\", hidden = function() return Off() or not NeonLook() end,\n",
       "width = \"full\", hidden = Off,\n",
       "combat-neon: the name toggle shows with every look",
       expect="combat-neon: the controls", script=S)

mutate(OPT,
       "\t\tdesc = L[\"A square combat card: just the spell's icon in a glowing red neon frame, like an alarm light. The glow pulses with the alert below while the card is lit.\"],\n",
       "",
       "combat-neon: the Neon choice has no tooltip",
       expect="combat-neon: the controls", script=S)

mutate(OPT,
       "\t\t\tif value then\n\t\t\t\tm.look = \"neon\"\n",
       "\t\t\tif value then\n\t\t\t\tm.look = \"same\"\n",
       "combat-neon: choosing Neon sets nothing",
       expect="combat-neon: the controls", script=S)
