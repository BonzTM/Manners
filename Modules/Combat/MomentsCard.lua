-- Manners -- the card a button for the moment is drawn as (Prompt/Moments.lua
-- makes the buttons and says what each waits for). A lit button is a small
-- prompt in the player's own look: the look's picture (the one the Look page's
-- picker shows, Textures/Previews/Preview_<key>.tga, made from the look's own art
-- by tools/make_look_previews.py) with three things written live over it in the
-- look's recorded fonts and colours (Looks/CardArt.lua): the spell's icon, its
-- name and a short reason line ("you are stunned", "your target is casting").
-- Nothing is drawn in code.
--
-- A look keeps its regions on the one secure prompt, so the card cannot be a live
-- second copy of the prompt: it is the look's picture, and the look's own moving
-- art is not on it. Its motion is a pulse of an ADD copy of that same picture.
--
-- THE FRAMES (built by Moments.lua's Create, the regions here), over the secure
-- button, which has no region of its own and whose alpha is never written:
--   face   a plain gate, alpha 0 at rest, Lua's own
--   hint   on face, dim (alpha 0.4), under inner: the dim card Lua shows where the
--          game has painted inner away (the first of two clicks: picture, icon and
--          name; the drink out of a fight: its icon alone)
--   inner  on face. THE GAME paints its alpha from a hidden value. The lit card
--          (CardArt on it), the flare and the hover are regions of it, and the key
--          label; so every card region the game decides about is on inner
--   mark   on face above inner, Lua's own: the ring of the first of two clicks and
--          the PREVIEW tag, which the game never paints away
--
-- WHAT LUA MAY DO IN A FIGHT: show and hide hint, ring, flare, hover and tag, play
-- and stop the flare's animation, write the reason's text (no refit) and set the
-- alpha of face and inner. Everything that changes a texture, a font or a point
-- (Dress, SetIcon) is for out of a fight, from Refresh and Place.
--
-- The hidden-value rule: nothing here is ever handed a hidden value. The reason
-- comes from plain facts only; where only the game knows, the line is a general
-- one ("low health").

local ns = assert(MannersAPI and MannersAPI:ModuleContext("combat"), "Manners module API is missing")
local L = ns.L
local Looks = ns.Looks
local CardArt = Looks.CardArt
local InCombatLockdown = _G.InCombatLockdown

local Card = {}
ns.MomentCard = Card

local RING = "Interface\\AddOns\\Manners\\Textures\\Ring"
local RING_SQUARE = "Interface\\AddOns\\Manners\\Textures\\RingSq"
-- A look with no picture of its own wears the one of a look that is always drawn.
local FALLBACK_LOOK = "framed"
-- The pictures are 256 x 64; a card's size is its height, and its width four times it.
Card.RATIO = 4

-- NEON, a look of the combat card alone (never a buff prompt's): a square, the spell's
-- icon in a glowing red neon frame, painted (tools/make_neon_card.py cuts
-- Textures/Cards/Card_neon.tga from art/looks/neon-card/final.jpg). The card is the
-- square; the frame's picture is larger, so its bloom spills out round the square, and
-- is drawn with ADD blending, where black adds nothing. NEON_INNER is the picture's
-- square inside the inner line, as fractions of the picture: the icon fills it. With
-- moments.neonText the name and the reason sit to the right of the square, in a card
-- NEON_TEXT_WIDE times its height wide.
Card.NEON = "neon"
local NEON_FILE = "Interface\\AddOns\\Manners\\Textures\\Cards\\Card_neon"
local NEON_INNER = { l = 0.1708, t = 0.1708, r = 0.8301, b = 0.8301 }
local NEON_TEXT_WIDE = 4.2
-- The frame's alpha: dim and still on a dark card, steady when lit with no alert, and
-- between the two ends while the alert pulses (one cycle 1.2 s at pulse, 0.7 s strong).
local NEON_DIM, NEON_LOW, NEON_STRONG_LOW = 0.45, 0.55, 0.35
local NEON_HALF, NEON_STRONG_HALF = 0.6, 0.35
local NEON_INK = { name = { 1, 0.86, 0.84, 1 }, reason = { 1, 0.38, 0.32, 1 } }

-- Whether a look the combat card may wear: "same", a look of the registry, or Neon.
function Card.ValidLook(key)
	if key == "same" or key == Card.NEON then return true end
	return type(key) == "string" and Looks.Allowed()[key] == true
end

-- Whether the neon card shows its words beside the square.
function Card.NeonText()
	local m = ns.db and ns.db.profile and ns.db.profile.moments
	return type(m) == "table" and m.neonText == true
end

-- The card's width for its height: the square alone, or the square and the words.
function Card.NeonWidth(h)
	if Card.NeonText() then return math.floor(h * NEON_TEXT_WIDE + 0.5) end
	return h
end

---------------------------------------------------------------------------
-- the words
---------------------------------------------------------------------------

local function Pair(lit, game) return { lit = lit, game = game or lit } end

-- The reasons of a row, plain facts only: `lit` where Lua knows the need, `game`
-- where only the game does. One table of every variant per row (the longest
-- fits the line at Dress), and Reason picks the one that is true now.
local function Words(slot)
	local category = slot.row.category
	if category == "interrupt" or slot.row.key == "counterspell" then return Pair(L["your target is casting"]) end
	if category == "enemy_dispel" or category == "strip" then return Pair(L["your target has a removable buff"]) end
	if category == "target_heal" then return Pair(L["your friendly target is low on health"]) end
	if category == "party_heal" then return Pair(L["someone in your group is low on health"]) end
	if category == "target_freedom" then return Pair(L["your friendly target is slowed or rooted"]) end
	if category == "self_heal" or category == "self_defense" or category == "enemy_self_heal" then
		return Pair(L["your health is low"])
	end
	if category == "self_resource" then return Pair(L["your resource is low"]) end
	if category == "self_buff" then return Pair(L["your own buff is gone"]) end
	if category == "self_warning" then return Pair(L["your %s is on"]:format(slot.watchName or "")) end
	return Pair(L["combat need detected"])
end

-- The words for a state: "lit" and "game" (or the slot's own state).
function Card.Reason(slot, state)
	local words = Words(slot)
	if (state or slot.state) == "game" then return words.game end
	return words.lit
end

-- Every variant a row may say, for the fit: the longest of them decides the size
-- and the tag's width, so no variant is wider than the room it was fitted to.
local function Longest(slot)
	return Card.Reason(slot, "lit")
end

-- The reason written on the card for a state. In a fight this is a SetText on a
-- font string and nothing else, and only when the words differ.
function Card.ShowReason(slot, state)
	local text = Card.Reason(slot, state)
	if text ~= slot.reasonText then
		slot.reasonText = text
		slot.card.lines.reason:SetText(text)
	end
end

---------------------------------------------------------------------------
-- building: regions on the frames Moments.lua made
---------------------------------------------------------------------------

-- The colours the look records for its lines and its tag, put on the live regions.
local function Tint(card)
	for _, name in ipairs(card.names) do
		local fs, spec = card.lines[name], card.textAt and card.textAt[name]
		if fs and spec then
			local c = spec.color
			fs:SetTextColor(c[1], c[2], c[3], c[4])
		end
	end
	local pill = card.pillSpec
	for i, slices in ipairs(card.pill) do
		local layer = pill and pill.layers[i]
		if layer then
			local c = layer.color
			for _, t in ipairs(slices) do t:SetVertexColor(c[1], c[2], c[3], c[4]) end
		end
	end
end

function Card.Build(slot)
	local inner, hint, mark = slot.inner, slot.hint, slot.mark
	slot.card = CardArt.New(inner, { "name", "reason" })
	slot.card.onPill = Tint
	slot.hintCard = CardArt.New(hint, { "name" })
	slot.hintCard.onPill = Tint
	-- The pulse: an ADD copy of the picture, over the card.
	local flare = inner:CreateTexture(nil, "OVERLAY", nil, 1)
	flare:SetBlendMode("ADD")
	flare:SetAllPoints(inner)
	flare:Hide()
	local pulse = flare:CreateAnimationGroup()
	if type(pulse.SetLooping) == "function" then pulse:SetLooping("BOUNCE") end
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(0.6)
	fade:SetToAlpha(0.1)
	fade:SetDuration(0.45)
	-- The same picture, a little lit, under the pointer.
	local hover = inner:CreateTexture(nil, "OVERLAY", nil, 2)
	hover:SetBlendMode("ADD")
	hover:SetAllPoints(inner)
	hover:SetAlpha(0.25)
	hover:Hide()
	local keyText = inner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	keyText:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", -4, 3)
	keyText:SetText("")
	-- Lua's own layer: the prompt's own light round the icon (the first click of two)
	-- and the mark of a preview.
	local ring = mark:CreateTexture(nil, "OVERLAY")
	ring:SetTexture(RING_SQUARE)
	ring:SetAllPoints(mark)
	ring:SetVertexColor(1, 0.82, 0.2, 0.95)
	ring:Hide()
	local tag = mark:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	tag:SetPoint("TOPRIGHT", mark, "TOPRIGHT", -4, -3)
	tag:SetText(L["PREVIEW"])
	tag:Hide()
	-- Neon's breath: the frame's own alpha, bounced between two ends.
	local neon = slot.card.shot:CreateAnimationGroup()
	if type(neon.SetLooping) == "function" then neon:SetLooping("BOUNCE") end
	local neonFade = neon:CreateAnimation("Alpha")
	neonFade:SetFromAlpha(1)
	neonFade:SetToAlpha(NEON_LOW)
	neonFade:SetDuration(NEON_HALF)
	slot.neonPulse, slot.neonFade = neon, neonFade
	slot.flare, slot.pulse, slot.pulseFade = flare, pulse, fade
	slot.hover, slot.keyText, slot.ring, slot.tag = hover, keyText, ring, tag
	slot.glow = flare
end

---------------------------------------------------------------------------
-- dressing: out of a fight only
---------------------------------------------------------------------------

-- A change of the spell's icon (the drink's best drink, a gem): on every
-- region that wears it.
function Card.SetIcon(slot, file)
	slot.iconFile = file
	for _, card in ipairs({ slot.card, slot.hintCard }) do
		if card and card.at then
			card.iconFile = file
			card.icon:SetTexture(file)
		end
	end
end

-- The look's picture cut out of the gallery's backdrop (Textures/Cards/
-- Card_<key>.tga, tools/make_card_cutouts.py): the same size and layout as its
-- preview, transparent round the look, so the prompt over the world shows no
-- box behind it.
local function CardFile(key)
	local file = Looks.PreviewFile(key)
	return type(file) == "string" and (file:gsub("\\Previews\\Preview_([^\\]+)$", "\\Cards\\Card_%1")) or nil
end
Card.CardFile = CardFile

-- What a card's dressing was made from, so a repaint with nothing changed does
-- nothing: the look's picture, the size, the font and the words.
function Card.Signature(slot, key, w, h)
	local p = ns.db and ns.db.profile and ns.db.profile.prompt
	local file = CardFile(key) or CardFile(FALLBACK_LOOK)
	if key == Card.NEON then file = NEON_FILE .. tostring(Card.NeonText()) end
	return table.concat({ tostring(key), tostring(file), w, h, tostring(p and p.font), tostring(slot.name),
		tostring(slot.row and slot.row.key), tostring(ns.LOCALE) }, ":")
end

-- The card for a look at a size (w x h, four to one): the look's picture, the
-- icon at the look's icon rectangle and the name and reason in the look's own
-- lines. A look with no picture wears framed's.
function Card.Dress(slot, key, w, h)
	if InCombatLockdown() then return end
	if key == Card.NEON then return Card.DressNeon(slot, w, h) end
	-- Whatever Neon changed on the regions goes back.
	if slot.neonOn then Card.UndressNeon(slot) end
	local file, at, textAt = CardFile(key), Looks.PreviewIcon(key), Looks.PreviewText(key)
	slot.picture = "own"
	if not file then
		file, at, textAt = CardFile(FALLBACK_LOOK), Looks.PreviewIcon(FALLBACK_LOOK), Looks.PreviewText(FALLBACK_LOOK)
		slot.picture = "framed's"
	end
	slot.cardW, slot.cardH, slot.cardLook = w, h, key
	local words = Longest(slot)
	CardArt.Dress(slot.card, file, at, textAt, slot.iconFile, { name = slot.name, reason = words }, w, h)
	CardArt.Dress(slot.hintCard, file, at, textAt, slot.iconFile, { name = slot.name }, w, h)
	slot.reasonText = words
	Tint(slot.card)
	Tint(slot.hintCard)
	slot.flare:SetTexture(file)
	slot.hover:SetTexture(file)
	local k = h / 50
	slot.keyText:ClearAllPoints()
	slot.keyText:SetPoint("BOTTOMRIGHT", slot.inner, "BOTTOMRIGHT", -4 * k, 3 * k)
	-- The ring round the icon's rectangle, three units (of fifty) outside it.
	local ring, mark = slot.ring, slot.mark
	ring:ClearAllPoints()
	if at then
		local out = 3 * k
		ring:SetTexture(at.round and RING or RING_SQUARE)
		ring:SetPoint("TOPLEFT", mark, "TOPLEFT", at.l * w - out, -at.t * h + out)
		ring:SetPoint("BOTTOMRIGHT", mark, "TOPLEFT", at.r * w + out, -at.b * h - out)
	else
		ring:SetTexture(RING_SQUARE)
		ring:SetAllPoints(mark)
	end
	-- This is the one visible combat prompt: the whole panel is its click target,
	-- including the text and empty space, never only the spell icon.
	local button, cover = slot.button, slot.cover
	cover:ClearAllPoints()
	button:SetHitRectInsets(0, 0, 0, 0)
	cover:SetAllPoints(button)
end

-- A region over the picture's rectangle: the neon's, a little larger than the square.
local function Over(region, anchor, box, side)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", anchor, "TOPLEFT", -box.l * side, box.t * side)
	region:SetPoint("BOTTOMRIGHT", anchor, "TOPLEFT", (1 - box.l) * side, -(1 - box.t) * side)
end

-- The square card (w x h: h x h, or the words beside it): the spell's icon fills the
-- square at the card's left, the painted frame over it with ADD blending, larger by its
-- bloom, the words (when asked for) to the right. The whole card is the click target.
-- Out of a fight only.
function Card.DressNeon(slot, w, h)
	slot.picture = "own"
	slot.neon = true
	slot.cardW, slot.cardH, slot.cardLook = w, h, Card.NEON
	local words = Longest(slot)
	local text = Card.NeonText()
	local at = { l = 0, t = 0, r = h / w, b = 1 }
	local left = h * 1.12 / w
	local textAt = text and {
		name = { l = left, t = 0.14, r = 0.98, b = 0.5, h = "LEFT", v = "BOTTOM", size = 0.2, color = NEON_INK.name },
		reason = { l = left, t = 0.52, r = 0.98, b = 0.86, h = "LEFT", v = "TOP", size = 0.15, color = NEON_INK.reason },
	} or nil
	local side = h / (NEON_INNER.r - NEON_INNER.l)
	local fresh = not slot.neonOn
	CardArt.Dress(slot.card, NEON_FILE, at, textAt, slot.iconFile, text and { name = slot.name, reason = words } or {}, w, h)
	CardArt.Dress(slot.hintCard, NEON_FILE, at, textAt, slot.iconFile, text and { name = slot.name } or {}, w, h)
	for _, card in ipairs({ slot.card, slot.hintCard }) do
		card.shot:SetBlendMode("ADD")
		card.shot:SetDrawLayer("OVERLAY", 0)
		Over(card.shot, card.anchor, NEON_INNER, side)
	end
	slot.reasonText = text and words or nil
	Tint(slot.card)
	Tint(slot.hintCard)
	slot.neonOn = true
	slot.flare:SetTexture(NEON_FILE)
	slot.hover:SetTexture(NEON_FILE)
	Over(slot.hover, slot.inner, NEON_INNER, side)
	Over(slot.flare, slot.inner, NEON_INNER, side)
	local k = h / 50
	slot.keyText:ClearAllPoints()
	slot.keyText:SetPoint("BOTTOMRIGHT", slot.inner, "BOTTOMLEFT", h - 4 * k, 3 * k)
	local ring, mark = slot.ring, slot.mark
	ring:ClearAllPoints()
	ring:SetTexture(RING_SQUARE)
	ring:SetPoint("TOPLEFT", mark, "TOPLEFT", -3 * k, 3 * k)
	ring:SetPoint("BOTTOMRIGHT", mark, "TOPLEFT", h + 3 * k, -h - 3 * k)
	-- The PREVIEW tag on the icon square, not at the card's far right (words beside
	-- the square widen the card).
	slot.tag:ClearAllPoints()
	slot.tag:SetPoint("TOPRIGHT", mark, "TOPLEFT", h - 4 * k, -3 * k)
	local button, cover = slot.button, slot.cover
	cover:ClearAllPoints()
	button:SetHitRectInsets(0, 0, 0, 0)
	cover:SetAllPoints(button)
	-- The frame dim and still until a pulse says otherwise.
	if fresh then
		slot.neonLevel = nil
		slot.card.shot:SetAlpha(NEON_DIM)
	end
end

-- A fight button's face in the move mode (Placement.lua): the look's picture cut round its icon, the square button's size, or Neon's frame round the square. Out of a fight only.
function Card.DressSquare(face, key, size)
	if InCombatLockdown() then return end
	local shot, icon = face.shot, face.icon
	-- The icon over the look's picture (its placeholder tile is opaque); Neon's frame over the icon.
	icon:SetDrawLayer("ARTWORK", 3)
	if key == Card.NEON then
		shot:SetDrawLayer("OVERLAY", 0)
		shot:SetTexture(NEON_FILE)
		shot:SetBlendMode("ADD")
		shot:SetTexCoord(0, 1, 0, 1)
		Over(shot, face.frame, NEON_INNER, size / (NEON_INNER.r - NEON_INNER.l))
		icon:ClearAllPoints()
		icon:SetAllPoints(face.frame)
		return
	end
	local file, at = CardFile(key), Looks.PreviewIcon(key)
	if not file then
		file, at = CardFile(FALLBACK_LOOK), Looks.PreviewIcon(FALLBACK_LOOK)
	end
	shot:SetDrawLayer("ARTWORK", 0)
	shot:SetBlendMode("BLEND")
	if at and file then
		shot:SetTexture(file)
		local pad = 0.15
		local u = pad / Card.RATIO
		shot:SetTexCoord(math.max(0, at.l - u), math.min(1, at.r + u), math.max(0, at.t - pad), math.min(1, at.b + pad))
		shot:ClearAllPoints()
		shot:SetAllPoints(face.frame)
		local inset = math.floor(size * pad / ((at.b - at.t) + 2 * pad) + 0.5)
		icon:ClearAllPoints()
		icon:SetPoint("TOPLEFT", face.frame, "TOPLEFT", inset, -inset)
		icon:SetPoint("BOTTOMRIGHT", face.frame, "BOTTOMRIGHT", -inset, inset)
	else
		shot:SetTexture(RING_SQUARE)
		shot:SetTexCoord(0, 1, 0, 1)
		shot:ClearAllPoints()
		shot:SetAllPoints(face.frame)
		icon:ClearAllPoints()
		icon:SetAllPoints(face.frame)
	end
end

-- The regions back as a look of the registry has them.
function Card.UndressNeon(slot)
	slot.neonOn, slot.neon = nil, nil
	slot.neonPulse:Stop()
	slot.neonLevel = nil
	for _, card in ipairs({ slot.card, slot.hintCard }) do
		card.shot:SetBlendMode("BLEND")
		card.shot:SetDrawLayer("ARTWORK", 0)
		card.shot:SetAlpha(1)
	end
	slot.hover:ClearAllPoints()
	slot.hover:SetAllPoints(slot.inner)
	slot.flare:ClearAllPoints()
	slot.flare:SetAllPoints(slot.inner)
	slot.tag:ClearAllPoints()
	slot.tag:SetPoint("TOPRIGHT", slot.mark, "TOPRIGHT", -4, -3)
end

---------------------------------------------------------------------------
-- what Lua may show in a fight
---------------------------------------------------------------------------

-- The dim card on the hint frame: "full" the first of two clicks (the picture, the
-- icon and the name), "icon" the drink out of a fight while only the game knows
-- (the icon alone, at its spot), nil hidden.
function Card.Hint(slot, mode)
	local hint, card = slot.hint, slot.hintCard
	if not mode then
		hint:Hide()
		return
	end
	local full = mode == "full"
	-- A look whose picture records no icon has nothing else to show of a dim card.
	card.shot:SetShown(full or not card.at)
	card.lines.name:SetShown(full and card.lineSize.name ~= nil)
	hint:Show()
end

function Card.Ring(slot, on)
	slot.ring:SetShown(on and true or false)
end

function Card.Tag(slot, on)
	slot.tag:SetShown(on and true or false)
end

-- Calm effects, or a quiet fight, keep the flare steady: nothing loops.
-- The flare's breath while a card is lit or left to the game; stopped and hidden
-- when it goes dark.
function Card.Pulse(slot, on)
	local flare, pulse = slot.flare, slot.pulse
	local m = ns.db and ns.db.profile and ns.db.profile.moments
	local level = type(m) == "table" and m.alert or "pulse"
	if slot.row and slot.row.alert == "strong" then level = "strong" end
	local lib = ns.Prompt and ns.Prompt.lib
	local steady = lib and lib.FullEffects and not lib.FullEffects()
	if slot.neon then
		-- Neon: the frame's own alpha. Dim and still when dark, steady when lit with no
		-- alert (or calm effects), else bounced between two ends. Regions and alpha only.
		local frame, neon = slot.card.shot, slot.neonPulse
		pulse:Stop()
		flare:Hide()
		if not on then
			neon:Stop()
			frame:SetAlpha(NEON_DIM)
			slot.neonLevel = "dark"
			return
		end
		if level == "none" or steady then
			neon:Stop()
			frame:SetAlpha(1)
			slot.neonLevel = level == "none" and "none" or "steady"
			return
		end
		if slot.neonLevel ~= level then
			neon:Stop()
			local fade = slot.neonFade
			if level == "strong" then
				fade:SetToAlpha(NEON_STRONG_LOW)
				fade:SetDuration(NEON_STRONG_HALF)
			else
				fade:SetToAlpha(NEON_LOW)
				fade:SetDuration(NEON_HALF)
			end
			slot.neonLevel = level
		end
		frame:SetAlpha(1)
		if not neon:IsPlaying() then neon:Play() end
		return
	end
	if not on or level == "none" then
		pulse:Stop()
		flare:Hide()
		slot.pulseLevel = "none"
		return
	end
	if steady then
		pulse:Stop()
		flare:SetAlpha(0.35)
		flare:Show()
		slot.pulseLevel = "steady"
		return
	end
	if slot.pulseLevel ~= level then
		pulse:Stop()
		local fade = slot.pulseFade
		if level == "strong" then
			fade:SetFromAlpha(0.95)
			fade:SetToAlpha(0.25)
			fade:SetDuration(0.25)
		else
			fade:SetFromAlpha(0.55)
			fade:SetToAlpha(0.12)
			fade:SetDuration(0.45)
		end
		slot.pulseLevel = level
	end
	flare:Show()
	if not pulse:IsPlaying() then pulse:Play() end
end
