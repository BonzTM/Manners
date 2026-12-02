-- Manners -- the combat prompt's rows for your own self-buffs (GitHub issue 86:
-- "whenever my inner fire is gone I want to refresh it mid fight"). One row per
-- family of a fixed list, built from the class's own-buff families (Buffs.lua),
-- off until switched on, lit in a fight only once the buff is found gone
-- (Prompt/MomentsSense.lua, Sense.owngone). Loaded after ActionsData.lua so the
-- generated rows keep their ranks and slots as they were.
--
-- A row: { key = "own_<family>", category = "self_buff", own = "<family>",
-- ranks = every rank of the family, best first, needs = fight, usable, owngone }.
-- No `stop` and no `self`: a bare /cast, which lands on you alone.
--
-- And one more, for a hunter: "packwarn" (category self_warning, off), the
-- opposite way round. It lights in a fight only while the player's OWN Aspect
-- of the Pack is on (the source is checked, Sense.packup) and one click casts a
-- fighting aspect, which replaces the Pack (aspects are exclusive). `watch` is
-- the Pack's rank, `ranks` the aspects the click may cast, `others` every
-- aspect rank but the Pack (a cast of one takes the card down).

local ns = assert(MannersAPI and MannersAPI:ModuleContext("combat"), "Manners module API is missing")

-- Inner Fire, the shaman's Lightning or Water Shield, the mage's armor, the
-- warlock's Demon Skin or Armor, and Shadowguard where the client has it.
local FAMILIES = { "innerfire", "shield", "armor", "demonarmor", "shadowguard" }
local NEEDS = { "fight", "usable", "owngone" }
local LAST_SLOT = 64

local function Ranks(family)
	local out, seen = {}, {}
	for _, spell in ipairs(family.spells or {}) do
		if not spell.item then
			for _, id in ipairs(spell.ranks or {}) do
				if not seen[id] then
					seen[id] = true
					out[#out + 1] = id
				end
			end
		end
	end
	return out
end

local function AddOwnBuffs()
	local own = ns.OWN_BUFFS
	if type(own) ~= "table" or type(ns.MOMENTS) ~= "table" then return end
	for class, families in pairs(own) do
		for _, wanted in ipairs(FAMILIES) do
			for _, family in ipairs(families) do
				if family.key == wanted then
					local ranks = Ranks(family)
					local list = ns.MOMENTS[class] or {}
					ns.MOMENTS[class] = list
					local last = 0
					for _, row in ipairs(list) do last = math.max(last, row.slot or 0) end
					if #ranks > 0 and last < LAST_SLOT then
						local row = { key = "own_" .. family.key, slot = last + 1, category = "self_buff",
							own = family.key, ranks = ranks, needs = NEEDS }
						list[#list + 1] = row
						ns.MOMENT_DEFAULTS[row.key] = false
						ns.MOMENT_KEYS[#ns.MOMENT_KEYS + 1] = row.key
					end
				end
			end
		end
	end
end

AddOwnBuffs()

-- A shout is the class's own group buff (Battle Shout, cast on yourself, reaches
-- the party): not an own-buff family, so a row of its own from Buffs.lua's
-- selfCast, partyOnly buffs. Same card, same rules as the families above
-- (Sense.owngone: a plain read, else a kept record, else dark), off by default.
local function AddShouts()
	local buffs = ns.BUFFS
	if type(buffs) ~= "table" or type(ns.MOMENTS) ~= "table" then return end
	for class, list in pairs(buffs) do
		local seen = {}
		for _, buff in ipairs(list) do
			if buff.selfCast and buff.partyOnly and type(buff.ranks) == "table" and #buff.ranks > 0
				and not seen[buff.key] then
				seen[buff.key] = true
				local moments = ns.MOMENTS[class] or {}
				ns.MOMENTS[class] = moments
				local last = 0
				for _, row in ipairs(moments) do last = math.max(last, row.slot or 0) end
				if last < LAST_SLOT then
					local row = { key = "own_" .. buff.key, slot = last + 1, category = "self_buff",
						own = buff.key, ranks = buff.ranks, needs = NEEDS }
					moments[#moments + 1] = row
					ns.MOMENT_DEFAULTS[row.key] = false
					ns.MOMENT_KEYS[#ns.MOMENT_KEYS + 1] = row.key
				end
			end
		end
	end
end

AddShouts()

-- The aspects the click may cast, in this order. Never the Pack.
local SWITCH = { "aspectfalcon", "aspectironhawk", "aspecthawk", "aspectmonkey" }

local function AddPackWarning()
	local own = ns.OWN_BUFFS
	local families = type(own) == "table" and own.HUNTER or nil
	if type(families) ~= "table" or type(ns.MOMENTS) ~= "table" then return end
	local family
	for _, each in ipairs(families) do
		if each.key == "aspect" then family = each end
	end
	if not family then return end
	local byKey, watch = {}, nil
	for _, spell in ipairs(family.spells or {}) do
		byKey[spell.key] = spell
		if spell.key == "aspectpack" then watch = spell.ranks end
	end
	if not watch then return end
	local ranks, seen, others = {}, {}, {}
	for _, key in ipairs(SWITCH) do
		local spell = byKey[key]
		if spell and not spell.item then
			for _, id in ipairs(spell.ranks or {}) do
				if not seen[id] then
					seen[id] = true
					ranks[#ranks + 1] = id
				end
			end
		end
	end
	for _, spell in ipairs(family.spells or {}) do
		if spell.key ~= "aspectpack" then
			for _, id in ipairs(spell.ranks or {}) do others[#others + 1] = id end
		end
	end
	local list = ns.MOMENTS.HUNTER or {}
	ns.MOMENTS.HUNTER = list
	local last = 0
	for _, row in ipairs(list) do last = math.max(last, row.slot or 0) end
	if #ranks > 0 and last < LAST_SLOT then
		local row = { key = "packwarn", slot = last + 1, category = "self_warning", watch = watch, mine = true,
			packWarn = true, ranks = ranks, others = others, switchKeys = SWITCH,
			needs = { "fight", "packup" }, alert = "strong" }
		list[#list + 1] = row
		ns.MOMENT_DEFAULTS[row.key] = false
		ns.MOMENT_KEYS[#ns.MOMENT_KEYS + 1] = row.key
	end
end

AddPackWarning()
