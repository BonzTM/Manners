"""Every id the addon holds, checked against each client's own data tables.

    python tools/audit_ids.py                       # all five clients
    python tools/audit_ids.py --client mists        # one (repeatable)
    python tools/audit_ids.py --cache DIR           # where the downloaded CSVs live
    python tools/audit_ids.py --offline             # download nothing; a missing table is an error
    python tools/audit_ids.py --fetch-only          # fill the cache and stop
    python tools/audit_ids.py --notes               # also print the NOTE lines (judgement calls)
    python tools/audit_ids.py --dump mists          # the addon's side as JSON, and stop
    python tools/audit_ids.py --selftest            # the audit goes red when a datum is wrong
    python tools/audit_ids.py --client camelot --build camelot=1.60.1.70338   # a newer build

What it does. The addon is loaded on the mock for each client (tools/audit_ids.lua,
the same way tests/runscenarios.py loads it), and everything it holds that names a
thing the client owns is read off the set it chose: the buffs for others (ranks,
group versions, `alike` ids, reagents), the class's own buffs and tracking, the
scrolls, the favour-only and not-favour lists, ns.RANK_LEVEL, the race files in
RP.FAMILY, the class tokens, the global-cooldown spell. Each is checked against that
client's DB2 tables from wago.tools, for the build .claude/docs/data-sources.md cites:

  SpellName          the id exists, and its name is the buff the key says (compared in
                     English; wording that differs only in case or punctuation is fine)
  SkillLineAbility   the rank chain (SupercedesSpell): the ranks listed are the whole
                     chain, highest first, none newer; the class the spell is for;
                     trained or talent
  SpellLevels        ns.RANK_LEVEL is the level the client trains each rank at
  SpellReagents      a group cast's reagent is what the client eats, in ItemSparse
  SpellEffect        the aura a cast lands is an id the addon matches (its own, a
                     trigger, or a listed group id); a group version's effects
  SpellMisc/SpellDuration   a `toggle` family has no duration, a timed one has; and every
                     length in Buffs.lua's table of how long each id lasts (ns.SPELL_SECONDS,
                     which the lead of a top-up is worked out from) is the client's: a cast
                     that only triggers its aura is the aura's, a weapon enhancement or scroll
                     is its use spell's, else SpellItemEnchantment.Duration (Forever), else the
                     length its tooltip gives (the Classic builds have no duration column
                     there); an id the client gives no length has no entry; ranks of one
                     spell are one length; no entry is for an id the addon does not hold
  SpellEffect (MOD_STAT)  Buffs.lua's `statValue` (what each rank of Arcane Intellect, Power Word:
                     Fortitude and Divine Spirit and each scroll gives: the effect's value) and every buff's
                     `blockers` (the scrolls of its stat): each blocker is a MOD_STAT spell of that stat, every
                     scroll of that stat the client has is listed, a buff whose ranks are percentages (Mists,
                     retail) lists none, and every rank has a row
  SpellAuraOptions   a shield's `charges`
  Talent             a `talent` buff is a talent (or not)
  ItemSparse, ItemEffect, SpellItemEnchantment, SpellEquippedItems   Forever's scrolls, and every
                     weapon enhancement item (poisons, stones, oils, lures, and Forever's firestones and
                     spellstones) on the four clients that
                     have them: the item and its required level and class, the spell its use casts,
                     the enchant it makes, the weapons it fits (the subclass mask, or the inventory
                     types an oil or a warlock's stone asks for), and a cast time the timed self-use settle covers; on
                     Forever also each one's `enchantKind` against its use spell's effect (360 an
                     imbue, 54 a temporary enchant), the scrolls' imbue included, and on the other
                     clients that none has one; and, as NOTEs, items the client has that make a
                     weapon enchant and the addon does not hold
  ItemSparse, ItemEffect, SpellEffect, SpellMisc   every flask, elixir and stat scroll (Consumables.lua,
                     tools/make_consumables.py): the item and its level, the spell its use casts, an
                     aura on the user (a scroll's on a friendly target) of half an hour or more, a
                     flask's kept through death and an elixir's not, a scroll's of its family's stat
  SpellEffect targets + SpellRadius   who a cast reaches against the flags that say so
                     (selfCast, partyOnly, groupOnly, alone, wideCasts, partyIsSubgroup,
                     SHOUT_YARDS)
  ChrRaces, ChrClasses   RP.FAMILY's race files, every class token, and ns.MANA_CLASSES
                     against each class's DisplayPower
  (gaps)             friendly auras of 5 minutes or more that one class teaches and the addon
                     holds nowhere: printed as NOTEs, for a human to judge (Mists' Commanding
                     Shout was one until the set gave it to the warrior; Classic Era's
                     Season of Discovery runes are the rest)

A line is `client: KIND: where: what`. KIND is FINDING for something wrong, and NOTE
for something to read and judge (printed with --notes). Exit 1 when there is a
FINDING, 2 when a table could not be fetched.

The CSVs are cached outside the repo (default %TEMP%/manners-audit-cache; pass
--cache to put them elsewhere) and never committed. They are data, read with the csv
module and nothing else. Needs lupa (Lua 5.1, as the tests) and network the first time.
"""
import argparse
import csv
import json
import os
import re
import sys
import tempfile
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

csv.field_size_limit(1 << 28)

FLAVOURS = ("camelot", "vanilla", "tbc", "mists", "mainline")
# The build per client comes from .claude/docs/data-sources.md ("The builds cited in the code"), by
# tools/clients_watch.py's reading of it; these stand in if that line moves.
BUILDS = {"camelot": "1.60.1.71139", "vanilla": "1.15.9.70576", "tbc": "2.5.6.70577",
          "mists": "5.5.4.71089", "mainline": "12.1.5.70961"}

TABLES = ("SpellName", "Spell", "SpellMisc", "SpellEffect", "SpellLevels", "SkillLineAbility",
          "SpellReagents", "ItemSparse", "ChrRaces", "ChrClasses", "SpellAuraOptions",
          "SpellDuration", "Talent", "SpellEquippedItems", "SpellRadius")
# SpellCastTimes: a weapon enhancement's use takes up to five seconds, which the settle must cover.
# The Classic clients link an item to its use spell in ItemEffect itself (ParentItemID); Forever and
# retail do it through ItemXItemEffect.
# SummonProperties: which summons are companion pets (tools/make_pets.py).
EXTRA = {"camelot": ("ItemEffect", "ItemXItemEffect", "SpellItemEnchantment", "SpellCastTimes", "TraitDefinition",
                     "SummonProperties"),
         "vanilla": ("ItemEffect", "SpellItemEnchantment", "SpellCastTimes", "SummonProperties"),
         "tbc": ("ItemEffect", "SpellItemEnchantment", "SpellCastTimes", "SummonProperties"),
         "mists": ("ItemEffect", "SpellItemEnchantment", "SpellCastTimes"),
         "mainline": ("TraitDefinition", "ItemEffect", "ItemXItemEffect")}

CLASS_BIT = {"WARRIOR": 1, "PALADIN": 2, "HUNTER": 4, "ROGUE": 8, "PRIEST": 16, "DEATHKNIGHT": 32,
             "SHAMAN": 64, "MAGE": 128, "WARLOCK": 256, "MONK": 512, "DRUID": 1024,
             "DEMONHUNTER": 2048, "EVOKER": 4096}

# --------------------------------------------------------------- fetching


BUILD_OVERRIDE = {}


def build_for(flavour):
    if flavour in BUILD_OVERRIDE:
        return BUILD_OVERRIDE[flavour]
    try:
        import clients_watch
        _, builds = clients_watch.repo_side()
        if builds.get(flavour):
            return builds[flavour]
    except Exception:
        pass
    return BUILDS[flavour]


def build_number(flavour):
    """The last part of the build audited for that client: 70178 of 1.60.1.70178."""
    try:
        return int(build_for(flavour).rsplit(".", 1)[-1])
    except (ValueError, KeyError):
        return 0


def fetch(flavour, table, cache, offline=False, quiet=False):
    """The path of the cached CSV, downloading it first when it is not there."""
    # Every build caches under its own name, the one data-sources.md cites included: a
    # cache keyed by the client alone kept answering with the old build's tables
    # after the cited build moved.
    key = "%s@%s" % (flavour, build_for(flavour))
    path = os.path.join(cache, "%s_%s.csv" % (key, table))
    if os.path.exists(path) and os.path.getsize(path) > 0:
        return path
    if offline:
        return None
    os.makedirs(cache, exist_ok=True)
    url = "https://wago.tools/db2/%s/csv?build=%s" % (table, build_for(flavour))
    last = None
    for attempt in range(3):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "manners-audit"})
            with urllib.request.urlopen(req, timeout=600) as resp, open(path + ".part", "wb") as out:
                while True:
                    block = resp.read(1 << 20)
                    if not block:
                        break
                    out.write(block)
            os.replace(path + ".part", path)
            if not quiet:
                print("audit_ids: fetched %s (%d bytes)" % (os.path.basename(path), os.path.getsize(path)),
                      file=sys.stderr)
            return path
        except Exception as e:  # network: retry, then give up on this table
            last = e
            time.sleep(2 * (attempt + 1))
    print("audit_ids: could not fetch %s: %s" % (url, last), file=sys.stderr)
    return None


def rows(path):
    with open(path, encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            yield r


def num(v, default=0):
    try:
        return int(v)
    except (TypeError, ValueError):
        try:
            return int(float(v))
        except (TypeError, ValueError):
            return default


# ------------------------------------------------------- the client's data


class Client:
    """One client's tables, each loaded the first time it is asked for."""

    def __init__(self, flavour, cache, offline):
        self.flavour, self.cache, self.offline = flavour, cache, offline
        self.missing = []
        self._memo = {}

    def path(self, table):
        p = fetch(self.flavour, table, self.cache, self.offline)
        if p is None:
            if table not in self.missing:
                self.missing.append(table)
        return p

    def memo(self, key, build):
        if key not in self._memo:
            self._memo[key] = build()
        return self._memo[key]

    @property
    def names(self):
        def build():
            p = self.path("SpellName")
            return {num(r["ID"]): r["Name_lang"] for r in rows(p)} if p else {}
        return self.memo("names", build)

    @property
    def subtext(self):
        def build():
            p = self.path("Spell")
            return {num(r["ID"]): r["NameSubtext_lang"] for r in rows(p)} if p else {}
        return self.memo("subtext", build)

    @property
    def levels(self):
        """{spell: (BaseLevel, SpellLevel)} for the default difficulty."""
        def build():
            p = self.path("SpellLevels")
            out = {}
            for r in (rows(p) if p else ()):
                if num(r.get("DifficultyID")) != 0:
                    continue
                out[num(r["SpellID"])] = (num(r["BaseLevel"]), num(r["SpellLevel"]))
            return out
        return self.memo("levels", build)

    @property
    def effects(self):
        """{spell: [ {index, effect, aura, trigger, t0, t1, radius} ]}"""
        def build():
            p = self.path("SpellEffect")
            out = {}
            for r in (rows(p) if p else ()):
                if num(r.get("DifficultyID")) != 0:
                    continue
                out.setdefault(num(r["SpellID"]), []).append({
                    "index": num(r["EffectIndex"]), "effect": num(r["Effect"]),
                    "aura": num(r["EffectAura"]), "trigger": num(r["EffectTriggerSpell"]),
                    "t0": num(r.get("ImplicitTarget_0")), "t1": num(r.get("ImplicitTarget_1")),
                    "radius": num(r.get("EffectRadiusIndex_0")),
                    "misc0": num(r.get("EffectMiscValue_0")),
                    "item": num(r.get("EffectItemType")),
                    # What the effect gives, as the build's table spells it: the Classic builds an
                    # integer (base) with a die of one side (the value is base + 1), Forever a float
                    # (basef) that is the value itself.
                    "base": num(r["EffectBasePoints"]) if "EffectBasePoints" in r else None,
                    "basef": float(r.get("EffectBasePointsF") or 0),
                    "die": num(r.get("EffectDieSides")),
                })
            for v in out.values():
                v.sort(key=lambda e: e["index"])
            return out
        return self.memo("effects", build)

    @property
    def stat_scrolls(self):
        """{item: name} of every item the client names "Scroll of Intellect|Stamina|Spirit [numeral]":
        what puts a flat stat on somebody that Arcane Intellect, Power Word: Fortitude and Divine
        Spirit compete with."""
        def build():
            p = self.path("ItemSparse")
            rx = re.compile(r"Scroll of (Intellect|Stamina|Spirit)( [IVX]+)?")
            return {num(r["ID"]): r["Display_lang"] for r in (rows(p) if p else ())
                    if rx.fullmatch((r["Display_lang"] or "").strip())}
        return self.memo("stat_scrolls", build)

    @property
    def sla(self):
        """{spell: [ {line, class, race, acquire, supersedes} ]}"""
        def build():
            p = self.path("SkillLineAbility")
            out = {}
            for r in (rows(p) if p else ()):
                out.setdefault(num(r["Spell"]), []).append({
                    "line": num(r["SkillLine"]), "class": num(r["ClassMask"]),
                    "race": num(r.get("RaceMask_0", r.get("RaceMask"))),
                    "acquire": num(r["AcquireMethod"]), "supersedes": num(r["SupercedesSpell"]),
                    "minrank": num(r["MinSkillLineRank"]),
                })
            return out
        return self.memo("sla", build)

    @property
    def superseded_by(self):
        def build():
            out = {}
            for spell, lst in self.sla.items():
                for a in lst:
                    if a["supersedes"]:
                        out.setdefault(a["supersedes"], set()).add(spell)
            return out
        return self.memo("superseded_by", build)

    @property
    def reagents(self):
        def build():
            p = self.path("SpellReagents")
            out = {}
            for r in (rows(p) if p else ()):
                lst = []
                for i in range(8):
                    item, count = num(r.get("Reagent_%d" % i)), num(r.get("ReagentCount_%d" % i))
                    if item > 0 and count > 0:
                        lst.append((item, count))
                if lst:
                    out[num(r["SpellID"])] = lst
            return out
        return self.memo("reagents", build)

    def item_names(self, wanted):
        def build():
            p = self.path("ItemSparse")
            out = {}
            if p:
                for r in rows(p):
                    i = num(r["ID"])
                    if i in wanted:
                        out[i] = r["Display_lang"]
            return out
        return self.memo("items:%s" % sorted(wanted), build)

    @property
    def misc(self):
        def build():
            p = self.path("SpellMisc")
            out = {}
            for r in (rows(p) if p else ()):
                if num(r.get("DifficultyID")) != 0:
                    continue
                out[num(r["SpellID"])] = {"duration": num(r["DurationIndex"]),
                                          "a0": num(r["Attributes_0"]), "a3": num(r["Attributes_3"]),
                                          "cast": num(r.get("CastingTimeIndex"))}
            return out
        return self.memo("misc", build)

    @property
    def durations(self):
        def build():
            p = self.path("SpellDuration")
            return {num(r["ID"]): num(r["Duration"]) for r in rows(p)} if p else {}
        return self.memo("durations", build)

    def duration_ms(self, spell):
        """The spell's aura duration in ms, -1 for none ('until cancelled'), None unknown."""
        m = self.misc.get(spell)
        if m is None:
            return None
        if m["duration"] == 0:
            return 0
        return self.durations.get(m["duration"])

    @property
    def descriptions(self):
        """{spell id: Description_lang}: the tooltip text, where a weapon enchant's length is."""
        def build():
            p = self.path("Spell")
            return {num(r["ID"]): r.get("Description_lang") or "" for r in rows(p)} if p else {}
        return self.memo("descriptions", build)

    @property
    def charges(self):
        def build():
            p = self.path("SpellAuraOptions")
            out = {}
            for r in (rows(p) if p else ()):
                if num(r.get("DifficultyID")) != 0:
                    continue
                out[num(r["SpellID"])] = num(r["ProcCharges"])
            return out
        return self.memo("charges", build)

    @property
    def talent_spells(self):
        """Every spell id a talent hands out, any rank. Classic Era, TBC and Mists: the
        Talent table (Forever's keeps the vanilla rows with no class, which its client
        does not use; its talents are Traits). Forever and retail: TraitDefinition."""
        def build():
            out = set()
            p = self.path("Talent")
            for r in (rows(p) if p else ()):
                if num(r.get("ClassID")) == 0:
                    continue
                for k in ["SpellID"] + ["SpellRank_%d" % i for i in range(9)]:
                    v = num(r.get(k))
                    if v > 0:
                        out.add(v)
            if self.flavour in ("camelot", "mainline"):
                p = self.path("TraitDefinition")
                for r in (rows(p) if p else ()):
                    for k in ("SpellID", "OverridesSpellID", "VisibleSpellID"):
                        v = num(r.get(k))
                        if v > 0:
                            out.add(v)
            return out
        return self.memo("talents", build)

    @property
    def races(self):
        def build():
            p = self.path("ChrRaces")
            return {num(r["ID"]): (r["ClientFileString"], r["Name_lang"]) for r in rows(p)} if p else {}
        return self.memo("races", build)

    @property
    def classes(self):
        def build():
            p = self.path("ChrClasses")
            return {r["Filename"]: r["Name_lang"] for r in rows(p)} if p else {}
        return self.memo("classes", build)

    @property
    def display_power(self):
        """{class token: ChrClasses.DisplayPower}: 0 mana, 1 rage, 2 focus, 3 energy, 6 runic power ..."""
        def build():
            p = self.path("ChrClasses")
            return {r["Filename"]: num(r.get("DisplayPower"), -1) for r in rows(p)} if p else {}
        return self.memo("display_power", build)

    @property
    def radius(self):
        def build():
            p = self.path("SpellRadius")
            return {num(r["ID"]): float(r["Radius"] or 0) for r in rows(p)} if p else {}
        return self.memo("radius", build)

    def item_rows(self, wanted):
        """{item: {name, level, classes, ilvl}} for the ids asked about, from ItemSparse."""
        def build():
            p = self.path("ItemSparse")
            out = {}
            for r in (rows(p) if p else ()):
                i = num(r["ID"])
                if i in wanted:
                    out[i] = {"name": r["Display_lang"], "level": num(r["RequiredLevel"]),
                              "classes": num(r["AllowableClass"], -1), "ilvl": num(r["ItemLevel"])}
            return out
        return self.memo("item_rows:%s" % sorted(wanted), build)

    @property
    def item_effects(self):
        """{item: [(spell, trigger type)]}: the Classic clients hold the item in ItemEffect itself
        (ParentItemID), Forever and retail in ItemXItemEffect."""
        def build():
            p = self.path("ItemEffect")
            out = {}
            if not p:
                return out
            if self.flavour in ("camelot", "mainline"):
                px = self.path("ItemXItemEffect")
                effect = {num(r["ID"]): (num(r["SpellID"]), num(r["TriggerType"])) for r in rows(p)}
                for r in (rows(px) if px else ()):
                    e = effect.get(num(r["ItemEffectID"]))
                    if e:
                        out.setdefault(num(r["ItemID"]), []).append(e)
            else:
                for r in rows(p):
                    out.setdefault(num(r["ParentItemID"]), []).append((num(r["SpellID"]), num(r["TriggerType"])))
            return out
        return self.memo("item_effects", build)

    @property
    def enchants(self):
        """{enchant id: (name, duration in seconds or None)}, from SpellItemEnchantment (the
        Classic builds carry no duration column)."""
        def build():
            p = self.path("SpellItemEnchantment")
            out = {}
            for r in (rows(p) if p else ()):
                out[num(r["ID"])] = (r["Name_lang"], num(r["Duration"]) if "Duration" in r else None)
            return out
        return self.memo("enchants", build)

    @property
    def equipped(self):
        """{spell: [(item class, inventory type mask, subclass mask)]}: what the spell may be
        cast on, from SpellEquippedItems."""
        def build():
            p = self.path("SpellEquippedItems")
            out = {}
            for r in (rows(p) if p else ()):
                out.setdefault(num(r["SpellID"]), []).append(
                    (num(r["EquippedItemClass"]), num(r["EquippedItemInvTypes"]), num(r["EquippedItemSubclass"])))
            return out
        return self.memo("equipped", build)

    @property
    def cast_ms(self):
        """{spell: cast time in ms}, from SpellMisc's index into SpellCastTimes."""
        def build():
            p = self.path("SpellCastTimes")
            times = {num(r["ID"]): num(r["Base"]) for r in rows(p)} if p else {}
            return {spell: times.get(m["cast"], 0) for spell, m in self.misc.items()} if times else {}
        return self.memo("cast_ms", build)

    def level_of(self, spell):
        lv = self.levels.get(spell)
        if not lv:
            return None
        return lv[0] or lv[1]

    def spell_class_bits(self, spell):
        bits = 0
        for a in self.sla.get(spell, ()):
            bits |= a["class"]
        return bits


# ------------------------------------------------------------ expected names

# The English name(s) each key's spells carry, as regular expressions matched whole
# and case-insensitively. A key the tables below do not know is reported as a NOTE
# with the name the client gives, so a new buff cannot slip by unread.
BUFF_NAMES = {
    "intellect": r"Arcane Intellect|Arcane Brilliance|Dalaran Brilliance",
    "fortitude": r"Power Word: Fortitude|Prayer of Fortitude",
    "spirit": r"Divine Spirit|Prayer of Spirit",
    "shadow": r"Shadow Protection|Prayer of Shadow Protection",
    "motw": r"Mark of the Wild|Gift of the Wild",
    "thorns": r"Thorns",
    "wisdom": r"(Greater )?Blessing of Wisdom",
    "might": r"(Greater )?Blessing of Might",
    "kings": r"(Greater )?Blessing of Kings",
    "salvation": r"(Greater )?Blessing of Salvation|Salvation|Mass Salvation",
    "light": r"(Greater )?Blessing of Light",
    "sanctuary": r"(Greater )?Blessing of Sanctuary",
    "breath": r"Unending Breath|Water Breathing",
    # Classic Era names its first and last ranks for what they see; Forever and Burning Crusade
    # call every rank Detect Invisibility.
    "detectgroup": r"Detect (Lesser |Greater )?Invisibility",
    "battleshout": r"Battle Shout",
    "commandingshout": r"Commanding Shout",
    "emperor": r"Legacy of the Emperor",
    "whitetiger": r"Legacy of the White Tiger",
    "darkintent": r"Dark Intent",
    "hornofwinter": r"Horn of Winter",
    "skyfury": r"Skyfury",
    "bronze": r"Blessing of the Bronze",
    "sourceofmagic": r"Source of Magic",
    "earthshieldtank": r"Earth Shield",
    "beacon": r"Beacon of Light",
    "oathoflight": r"Oath of Light",
    "symbiosis": r"Symbiosis",
    "blisteringscales": r"Blistering Scales",
    # The missing-buffs round of 1.11.11.
    "spiritofthealpha": r"Spirit of the Alpha", "beaconoffaith": r"Beacon of Faith",
    "symbioticrelationship": r"Symbiotic Relationship",
}
OWN_NAMES = {
    "frostarmor": r"Frost Armor|Ice Armor", "magearmor": r"Mage Armor", "moltenarmor": r"Molten Armor",
    "innerfire": r"Inner Fire", "innerwill": r"Inner Will",
    "touchofweakness": r"Touch of Weakness", "shadowguard": r"Shadowguard",
    "demonarmor": r"Demon Skin|Demon Armor", "felarmor": r"Fel Armor",
    "devotionaura": r"Devotion Aura", "retributionaura": r"Retribution Aura",
    "concentrationaura": r"Concentration Aura", "shadowresaura": r"Shadow Resistance Aura",
    "frostresaura": r"Frost Resistance Aura", "fireresaura": r"Fire Resistance Aura",
    "sanctityaura": r"Sanctity Aura", "crusaderaura": r"Crusader Aura",
    "righteousfury": r"Righteous Fury",
    "aspecthawk": r"Aspect of the Hawk", "aspectmonkey": r"Aspect of the Monkey",
    "aspectwild": r"Aspect of the Wild", "aspectbeast": r"Aspect of the Beast",
    "aspectcheetah": r"Aspect of the Cheetah", "aspectpack": r"Aspect of the Pack",
    "aspectviper": r"Aspect of the Viper", "aspectironhawk": r"Aspect of the Iron Hawk",
    "trueshot": r"Trueshot Aura",
    "lightningshield": r"Lightning Shield", "watershield": r"Water Shield", "earthshield": r"Earth Shield",
    "omen": r"Omen of Clarity",
    # A rogue's poisons as spells (Mists, retail): each puts an aura of its own id on you for an hour.
    "deadlypoison": r"Deadly Poison", "instantpoison": r"Instant Poison", "woundpoison": r"Wound Poison",
    "amplifyingpoison": r"Amplifying Poison", "cripplingpoison": r"Crippling Poison",
    "mindnumbingpoison": r"Mind-numbing Poison", "numbingpoison": r"Numbing Poison",
    "atrophicpoison": r"Atrophic Poison", "leechingpoison": r"Leeching Poison",
    "paralyticpoison": r"Paralytic Poison",
    "findherbs": r"Find Herbs", "findminerals": r"Find Minerals", "findtreasure": r"Find Treasure",
    "findfish": r"Find Fish",
    "trackbeasts": r"Track Beasts", "trackhumanoids": r"Track Humanoids", "trackundead": r"Track Undead",
    "trackhidden": r"Track Hidden", "trackelementals": r"Track Elementals", "trackdemons": r"Track Demons",
    "trackgiants": r"Track Giants", "trackdragonkin": r"Track Dragonkin",
    "senseundead": r"Sense Undead", "sensedemons": r"Sense Demons",
}
# 1.11.11's own buffs: the forms, Season of Discovery's runes, Grimoire of Sacrifice, and the
# imbues of Mists and retail that no other client has under these keys.
OWN_NAMES.update({
    "shadowform": r"Shadowform", "moonkinform": r"Moonkin Form", "aspectfalcon": r"Aspect of the Falcon",
    "heartofthelion": r"Heart of the Lion", "grimoireofsacrifice": r"Grimoire of Sacrifice",
    "earthlivingweapon": r"Earthliving Weapon", "flametongueoffhand": r"Flametongue Weapon",
    "thunderstrikeward": r"Thunderstrike Ward", "ritesanctification": r"Rite of Sanctification",
    "riteadjuration": r"Rite of Adjuration",
})
# The missing-buffs round: a warlock's sacrifice (its auras by demon, Forever's names among them),
# Soul Link, Tree of Life, and Spirit of the Alpha on a shaman who tanks, with Loyal Beta.
OWN_NAMES.update({
    "demonicsacrifice": r"Demonic Sacrifice|Burning Wish|Burning Shadow|Fel Stamina|Touch of Shadow|Touch of Fire"
                        r"|Fel Energy",
    "soullink": r"Soul Link", "treeoflife": r"Tree of Life", "spiritofthealpha": r"Spirit of the Alpha|Loyal Beta",
})
# A warlock's Unending Breath on himself while he swims (1.11.13).
OWN_NAMES.update({"selfbreath": r"Unending Breath"})
# GitHub issue 18 (Forever): Soul Link of its own with Demonic Pact, and the spells
# that make a Firestone or a Spellstone.
OWN_NAMES.update({"soullinkpact": r"Soul Link", "createfirestone": r"Create Firestone",
                  "createspellstone": r"Create Spellstone"})
# A warlock's Detect Invisibility on himself (1.11.11), every rank's name as the buff for his group's.
OWN_NAMES.update({"detectinvis": r"Detect (Lesser |Greater )?Invisibility"})
# A mage's Mana Shield, Fire Ward and Frost Ward (asked for on CurseForge).
OWN_NAMES.update({"manashield": r"Mana Shield", "icebarrier": r"Ice Barrier", "fireward": r"Fire Ward", "frostward": r"Frost Ward"})
# An own spell's `group` ids (Buffs.lua): another class's spell that counts as it up, by key.
OWN_GROUP_NAMES = {"selfbreath": r"Water Breathing"}
# What a favour-only / not-favour id is, by id: any client that has the id must call it this.
FAVOUR_NAMES = {
    6346: r"Fear Ward", 546: r"Water Walking", 11743: r"Detect (Lesser |Greater )?Invisibility", 2970: r"Detect (Lesser |Greater )?Invisibility",
    132: r"Detect (Lesser |Greater )?Invisibility", 20707: r"Soulstone( Resurrection)?", 20762: r"Soulstone Resurrection",
    20763: r"Soulstone Resurrection", 20764: r"Soulstone Resurrection", 20765: r"Soulstone Resurrection",
    27239: r"Soulstone Resurrection", 5697: r"Unending Breath",
    24932: r"Leader of the Pack", 24907: r"Moonkin Aura", 34123: r"Tree of Life", 439745: r"Tree of Life", 6562: r"Heroic Presence",
    28878: r"Inspiring Presence", 19506: r"Trueshot Aura", 55610: r"Unholy Aura|Improved Icy Talons",
    116956: r"Grace of Air", 30809: r"Unleashed Rage", 51470: r"Elemental Oath", 77747: r"Burning Wrath",
    113742: r"Swiftblade'?s Cunning", 465: r"Devotion Aura", 317920: r"Concentration Aura",
    32223: r"Crusader Aura", 183435: r"Retribution Aura",
}
# Ids named in another buff's `alike`, when no buff of the set owns them.
ALIKE_NAMES = {469: r"Commanding Shout", 19506: r"Trueshot Aura", 24932: r"Leader of the Pack",
               21562: r"Power Word: Fortitude", 57330: r"Horn of Winter", 6673: r"Battle Shout", 109773: r"Dark Intent",
               20217: r"Blessing of Kings", 1126: r"Mark of the Wild", 117666: r"Legacy of the Emperor",
               117667: r"Legacy of the Emperor", 1459: r"Arcane Brilliance", 61316: r"Dalaran Brilliance"}

# Reagent items by id, as the client names them (English).
ITEM_NAMES = {17020: "Arcane Powder", 17021: "Wild Berries", 17026: "Wild Thornroot",
              17028: "Holy Candle", 17029: "Sacred Candle", 21177: "Symbol of Kings",
              22148: "Wild Quillvine"}

# Effects that make an aura (SpellEffect.Effect): APPLY_AURA and its area forms.
AURA_EFFECTS = {6, 27, 35, 65, 119, 128, 174}   # aura, party area, raid area, friend area, owner area, ...
TRIGGER_EFFECTS = {3, 64, 85, 140, 142}          # dummy, trigger spell, summon, forced cast...

FINDINGS = []
ALL_RACES = {}


class Report:
    def __init__(self, client):
        self.client = client

    def finding(self, where, text):
        FINDINGS.append((self.client, "FINDING", where, text))

    def note(self, where, text):
        FINDINGS.append((self.client, "NOTE", where, text))


def norm(s):
    return re.sub(r"[^a-z0-9]", "", (s or "").lower())


def name_ok(name, pattern):
    return name is not None and re.fullmatch(pattern, name.strip(), re.I) is not None


# -------------------------------------------------------------- the checks


def addon_dump(flavour):
    from lupa import lua51 as lupa
    rt = lupa.LuaRuntime(unpack_returned_tuples=True)
    src = open(os.path.join(HERE, "audit_ids.lua"), encoding="utf-8").read()
    fn = rt.eval("function(src, cfg) local f = assert(loadstring(src, '@audit_ids.lua')) return f(cfg) end")
    cfg = rt.table(addon=ROOT.replace("\\", "/"), flavour=flavour)
    return json.loads(fn(src, cfg))


def as_map(v):
    return v if isinstance(v, dict) else {}


def siblings(c, pattern, bit):
    """Every spell id of that class, in SkillLineAbility, whose name matches: the ranks
    and the group versions the client has under that name."""
    rx = re.compile(pattern, re.I)
    out = {}
    for spell in c.sla:
        name = c.names.get(spell)
        if name is None or not rx.fullmatch(name.strip()):
            continue
        bits = c.spell_class_bits(spell)
        if not (bits and (bit is None or bits & bit)):
            continue
        # A spell that makes no aura, or only on an enemy (a proc's debuff, a threat
        # effect), is not a rank of a buff.
        fx = [e for e in c.effects.get(spell, ()) if e["effect"] in AURA_EFFECTS and e["aura"]]
        if not fx or all(e["t0"] == 6 and e["t1"] == 0 for e in fx):
            continue
        # Acquired from a rune or engraving (Season of Discovery), not trained.
        if all(a["acquire"] == 3 for a in c.sla.get(spell, ())):
            continue
        out[spell] = name
    return out


def check_complete(rep, c, where, pattern, bit, listed):
    """Rank ids the client has under this buff's names that the addon does not hold
    anywhere: a level-70 wearing the newest rank would read as not wearing it."""
    if not pattern:
        return
    have = siblings(c, pattern, bit)
    for spell in sorted(have):
        if spell in listed:
            continue
        sub = c.subtext.get(spell, "")
        lv = c.level_of(spell)
        rep.finding(where, "client has spell %d %r %r (level %s, SkillLineAbility class mask %d) that the addon does not hold" % (
            spell, have[spell], sub, lv, c.spell_class_bits(spell)))


def check_order(rep, c, where, ids, kind):
    """Highest rank first: the level never rises along the list."""
    prev = None
    for i in ids:
        lv = c.level_of(i)
        if lv is None:
            continue
        if prev is not None and lv > prev[1]:
            rep.finding(where, "%s ranks are not highest first: %d (level %d) comes after %d (level %d)" % (
                kind, i, lv, prev[0], prev[1]))
        prev = (i, lv)


def check_spell_ids(rep, c, where, ids, pattern, bit=None, kind="id"):
    for i in ids:
        name = c.names.get(i)
        if name is None:
            rep.finding(where, "%s %d has no SpellName in this client" % (kind, i))
            continue
        if pattern and not name_ok(name, pattern):
            rep.finding(where, "%s %d is named %r, expected /%s/" % (kind, i, name, pattern))
        if bit:
            bits = c.spell_class_bits(i)
            if bits and not (bits & bit):
                rep.note(where, "%s %d (%s) is not a spell of this class in SkillLineAbility (class mask %d)" % (
                    kind, i, name, bits))


def aura_ids_of(c, spell, depth=0, seen=None):
    """The spell ids that end up as the aura on the target when `spell` is cast:
    itself when an effect applies an aura, and what its trigger chain applies."""
    seen = seen if seen is not None else set()
    if spell in seen or depth > 3:
        return set()
    seen.add(spell)
    out = set()
    for e in c.effects.get(spell, ()):
        if e["effect"] in AURA_EFFECTS and e["aura"]:
            out.add(spell)
        if e["trigger"]:
            out |= aura_ids_of(c, e["trigger"], depth + 1, seen)
        elif e["effect"] in (3, 64) and e["misc0"] and depth == 0 and False:
            pass
    return out


def check_buffs(rep, c, d, flavour):
    buffs = as_map(d["buffs"])
    rank_level = {int(k): v for k, v in as_map(d["rankLevel"]).items()}
    class_set = set()
    seen_reagent = set()
    all_item_ids = set()
    for cls, lst in buffs.items():
        class_set.add(cls)
        bit = CLASS_BIT.get(cls)
        for b in lst:
            key = b["key"]
            where = "%s.%s" % (cls, key)
            pattern = BUFF_NAMES.get(key)
            if pattern is None:
                rep.note(where, "no expected name for key %r (names in this client: %s)" % (
                    key, [c.names.get(i) for i in b["ranks"]]))
            ranks, group = b.get("ranks", []), b.get("group", []) or []
            check_spell_ids(rep, c, where, ranks, pattern, bit, "rank")
            check_spell_ids(rep, c, where + ".group", group, pattern, None, "group id")
            check_order(rep, c, where, ranks, "single")
            check_order(rep, c, where + ".group", group, "group")
            check_complete(rep, c, where, pattern, bit, set(ranks) | set(group) | set(b.get("alike", []) or []))
            # alike: named as the other class's buff
            for i in b.get("alike", []) or []:
                name = c.names.get(i)
                if name is None:
                    rep.finding(where + ".alike", "id %d has no SpellName in this client" % i)
                    continue
                pat = ALIKE_NAMES.get(i)
                if pat is None or not name_ok(name, pat):
                    rep.note(where + ".alike", "id %d is %r (expected /%s/)" % (i, name, pat))
            # levels
            if not (b.get("talent") or b.get("selfCast")):
                for i in ranks:
                    lv = c.level_of(i)
                    have = rank_level.get(i)
                    if lv is None:
                        rep.note(where, "rank %d: no SpellLevels row" % i)
                    elif have is None:
                        if lv != 1:
                            rep.finding(where, "rank %d (%s) is learned at level %d; ns.RANK_LEVEL has no entry, so it counts as level 1" % (
                                i, c.names.get(i), lv))
                    elif have != lv:
                        rep.finding(where, "rank %d (%s): ns.RANK_LEVEL says %d, the client's SpellLevels says %d" % (
                            i, c.names.get(i), have, lv))
            else:
                for i in ranks:
                    lv, have = c.level_of(i), rank_level.get(i)
                    if have is not None and lv is not None and have != lv:
                        rep.note(where, "rank %d has RANK_LEVEL %d, the client says %d (the buff is talent/selfCast, so never read)" % (i, have, lv))
            # The group versions' levels: a group cast is aimed at nobody more than ten levels under
            # its rank, and for whether a group version worn is more than your cast (`UnitHasBuff`, over; the ranked clients).
            # Only what the player casts (`groupCast`): a `group` id may be another class's spell (a
            # shaman's Water Breathing under Unending Breath), which is no rank of this buff.
            if flavour in ("vanilla", "tbc", "camelot"):
                for i in [g["id"] for g in (b.get("groupCast") or [])]:
                    lv, have = c.level_of(i), rank_level.get(i)
                    if lv is None:
                        continue
                    if have is None:
                        rep.finding(where + ".group", "group id %d (%s) is learned at level %d; ns.RANK_LEVEL has no entry" % (
                            i, c.names.get(i), lv))
                    elif have != lv:
                        rep.finding(where + ".group", "group id %d (%s): ns.RANK_LEVEL says %d, the client's SpellLevels says %d" % (
                            i, c.names.get(i), have, lv))
            # talent vs trained
            if ranks:
                top = ranks[-1]
                is_talent = any(i in c.talent_spells for i in ranks)
                trained = any(a["acquire"] in (1, 2) or a["class"] for a in c.sla.get(top, ()))
                if b.get("talent") and not is_talent and flavour != "mainline":
                    rep.note(where, "flagged talent, but no Talent row hands out any of its ranks (trained: %s)" % trained)
                if not b.get("talent") and is_talent:
                    rep.finding(where, "not flagged talent, but a Talent row hands out one of its ranks")
            # group casts
            for gc in b.get("groupCast", []) or []:
                gid, reagent = gc["id"], gc.get("reagent")
                if gid not in group and gid not in ranks:
                    rep.finding(where, "groupCast id %d is in neither ranks nor group" % gid)
                need = c.reagents.get(gid, [])
                items = [i for i, _ in need]
                if reagent is None and items:
                    rep.finding(where, "group cast %d (%s) eats %s in this client; the addon lists no reagent" % (
                        gid, c.names.get(gid), items))
                elif reagent is not None:
                    all_item_ids.add(reagent)
                    if reagent not in items:
                        rep.finding(where, "group cast %d (%s): addon says it eats item %d, the client's SpellReagents says %s" % (
                            gid, c.names.get(gid), reagent, need))
                    elif len(items) > 1:
                        rep.note(where, "group cast %d eats %s; the addon lists one" % (gid, need))
                seen_reagent.add(reagent)
            # the aura a cast lands is an id the addon matches
            matched = set(ranks) | set(group) | set(b.get("alike", []) or [])
            for cast in ranks + group:
                landed = aura_ids_of(c, cast)
                lost = sorted(a for a in landed if a not in matched
                              and not BENIGN_LANDED.fullmatch(c.names.get(a) or ""))
                if lost:
                    rep.note(where, "cast %d (%s) puts on aura id(s) %s not matched by the addon (%s)" % (
                        cast, c.names.get(cast), lost, ", ".join("%d %s" % (a, c.names.get(a)) for a in lost)))
                if not landed:
                    effs = c.effects.get(cast, [])
                    rep.note(where, "cast %d (%s) has no aura effect of its own and triggers none (effects: %s)" % (
                        cast, c.names.get(cast), [(e['effect'], e['aura'], e['trigger']) for e in effs]))
    # reagent item names
    if all_item_ids:
        found = c.item_names(all_item_ids)
        for item in sorted(all_item_ids):
            want = ITEM_NAMES.get(item)
            have = found.get(item)
            if have is None:
                rep.finding("reagents", "item %d is not in this client's ItemSparse" % item)
            elif want is None or norm(have) != norm(want):
                rep.finding("reagents", "item %d is %r in ItemSparse; the addon's notes call it %r" % (item, have, want))


def check_own(rep, c, d, flavour):
    own = as_map(d["own"])
    rank_level = {int(k): v for k, v in as_map(d["rankLevel"]).items()}
    scroll_items = set()
    for cls, families in own.items():
        bit = CLASS_BIT.get(cls)
        for fam in families:
            for spell in fam["spells"]:
                key = spell["key"]
                where = "own.%s.%s.%s" % (cls, fam["key"], key)
                ranks = spell.get("ranks", [])
                if spell.get("item"):
                    scroll_items.add(spell["item"])
                    continue
                pattern = OWN_NAMES.get(key)
                if pattern is None:
                    rep.note(where, "no expected name for key %r (names in this client: %s)" % (
                        key, [c.names.get(i) for i in ranks]))
                present = [i for i in ranks if i in c.names]
                absent = [i for i in ranks if i not in c.names]
                if not present:
                    rep.finding(where, "none of the ids %s exists in this client's SpellName" % ranks)
                    continue
                # an id absent here is fine when it is another client's (Forever's own ranks
                # on Forever only); but then the others must name the spell
                foreign = [i for i in absent if i >= 1000000]
                absent = [i for i in absent if i < 1000000]
                if foreign and flavour == "camelot":
                    rep.finding(where, "Forever's own ids %s are not in this client's SpellName" % foreign)
                if absent and flavour not in ("camelot",):
                    rep.note(where, "ids %s are not in this client's SpellName (the rest exist)" % absent)
                elif absent:
                    rep.finding(where, "ids %s are not in this client's SpellName" % absent)
                # `group`: another class's spell that counts as this one up, held to its own name.
                group = spell.get("group") or []
                if group:
                    check_spell_ids(rep, c, where + ".group", group, OWN_GROUP_NAMES.get(key), None, "group id")
                for i in present:
                    if pattern and not name_ok(c.names[i], pattern):
                        rep.finding(where, "id %d is named %r, expected /%s/" % (i, c.names[i], pattern))
                    bits = c.spell_class_bits(i)
                    if bit and bits and not (bits & bit) and not fam.get("tracking"):
                        rep.note(where, "id %d (%s) is not this class's in SkillLineAbility (mask %d)" % (i, c.names[i], bits))
                if not fam.get("tracking"):
                    check_order(rep, c, where, present, "own")
                    check_complete(rep, c, where, pattern, bit, set(ranks))
                # toggle / timed
                toggle = fam.get("toggle") or fam.get("tracking")
                top = present[0]
                dur = c.duration_ms(top)
                if not fam.get("tracking") and dur is not None:
                    if toggle and dur not in (-1, 0):
                        rep.note(where, "family is a toggle but %d lasts %s ms" % (top, dur))
                    if not toggle and dur in (-1, 0) and not spell.get("talent"):
                        rep.note(where, "family is not a toggle but %d (%s) has duration %s (until cancelled)" % (top, c.names.get(top), dur))
                # charges
                ch = spell.get("charges")
                got = c.charges.get(top)
                if ch is not None and got is not None and got != ch:
                    rep.finding(where, "charges=%d but SpellAuraOptions.ProcCharges of %d (%s) is %d" % (ch, top, c.names.get(top), got))
                if ch is None and got and got > 1 and not toggle:
                    rep.finding(where, "no `charges`, but %d (%s) has ProcCharges %d in this client, so one down to its last charge is never topped up" % (
                        top, c.names.get(top), got))
                # talent
                is_talent = any(i in c.talent_spells for i in present)
                if spell.get("talent") and not is_talent and flavour != "mainline":
                    rep.note(where, "flagged talent but no Talent row hands out any of its ids")
                if not spell.get("talent") and is_talent:
                    rep.finding(where, "not flagged talent, but a Talent row hands out one of its ids")
    return scroll_items


def check_favours(rep, c, d):
    for label, lst in (("favourOnly", d["favourOnly"]), ("notFavour", d["notFavour"])):
        for i in lst:
            name = c.names.get(i)
            if name is None:
                rep.finding(label, "id %d has no SpellName in this client" % i)
                continue
            pat = FAVOUR_NAMES.get(i)
            if pat is None:
                rep.note(label, "id %d is %r (no expected name recorded)" % (i, name))
            elif not name_ok(name, pat):
                rep.finding(label, "id %d is named %r, expected /%s/" % (i, name, pat))
            else:
                fx = c.effects.get(i, [])
                if label == "notFavour" and fx and not any(e["effect"] in AURA_EFFECTS for e in fx):
                    rep.note(label, "id %d (%s) has no aura effect: %s" % (i, name, [(e['effect'], e['aura']) for e in fx]))


# What a buff of the addon gives, as the stat a MOD_STAT aura (29) names in EffectMiscValue, and the
# name of the spell a scroll of that stat casts: Buffs.lua's `blockers`, `statValue`.
STAT_OF = {"intellect": (3, "Intellect"), "fortitude": (2, "Stamina"), "spirit": (4, "Spirit")}
# The buff's own name, which a blocker outside its rank chain may carry (Forever's other Arcane
# Intellects, Buffs.lua ALIKE_BLOCKERS).
ALIKE_NAME = {"intellect": "Arcane Intellect", "fortitude": "Power Word: Fortitude", "spirit": "Divine Spirit"}
MOD_STAT = 29


def stat_value(c, spell):
    """(what the MOD_STAT effect of `spell` gives, the stat it is for), or (None, None)."""
    for e in c.effects.get(spell, ()):
        if e["effect"] in AURA_EFFECTS and e["aura"] == MOD_STAT:
            if e["base"] is None:
                return e["basef"], e["misc0"]
            return e["base"] + (1 if e["die"] == 1 else 0), e["misc0"]
    return None, None


def check_stats(rep, c, d, flavour):
    """The flat-stat auras that hold a buff of the addon's off (Buffs.lua: `blockers`, `statValue`).

    Every row of the table is the value the client's SpellEffect gives; a buff lists as blockers
    every scroll of its stat the client has when its own ranks are MOD_STAT auras of that stat (so the
    game compares the two), and none where they are not (Mists and retail give percentages); each
    blocker is a spell of that stat, named for it; every rank of such a buff has a row."""
    stat = {int(k): v for k, v in as_map(d.get("statValue")).items()}
    for spell, want in sorted(stat.items()):
        got, misc = stat_value(c, spell)
        if got is None:
            rep.finding("statValue", "id %d (%s) has no MOD_STAT effect in this client" % (spell, c.names.get(spell)))
        elif got != want:
            rep.finding("statValue", "id %d (%s): the table says %g, SpellEffect says %g" % (
                spell, c.names.get(spell), want, got))
    # The blockers whose worth goes by the wearer's level (Buffs.lua, statTiers: Forever's camping
    # buffs). Each has its row in statValue (the top, checked above against SpellEffect), is some
    # buff's blocker, rises tier by tier to that top, and is what a camping feature's own text says
    # it gives below each level: "... gain $?$PL<12[3]?$PL<24[8]...[$<id>s1] increased Stamina".
    tiers = {int(k): [list(t) for t in v] for k, v in as_map(d.get("statTiers")).items()}
    listed_blockers = {i for lst in as_map(d["buffs"]).values() for b in lst for i in (b.get("blockers") or [])}
    for spell, steps in sorted(tiers.items()):
        where = "statTiers.%d" % spell
        if spell not in stat:
            rep.finding(where, "%s has tiers and no row in statValue for its top" % c.names.get(spell))
            continue
        if spell not in listed_blockers:
            rep.finding(where, "%s has tiers and is no buff's blocker" % c.names.get(spell))
        flat = [(int(a), b) for a, b in steps]
        if flat != sorted(flat) or any(b >= stat[spell] for _, b in flat):
            rep.finding(where, "the tiers %r do not rise to the top, %g" % (flat, stat[spell]))
        said = None
        for sid, text in sorted(c.descriptions.items()):
            mark = "[$%ds1]" % spell
            at = text.find(mark)
            if at < 0:
                continue
            start = text.rfind("gain ", 0, at)
            said = [(int(a), int(b)) for a, b in re.findall(r"PL<(\d+)\[(\d+)\]", text[max(start, 0):at])]
            if said != flat:
                rep.finding(where, "spell %d (%s) says %r below each level, the table has %r" % (
                    sid, c.names.get(sid), said, flat))
        if said is None:
            rep.finding(where, "no spell's text in this client gives %s by level" % c.names.get(spell))
    use_spell = {}
    for item, uses in c.item_effects.items():
        if item in c.stat_scrolls:
            use_spell[item] = [sp for sp, _ in uses]
    for cls, lst in as_map(d["buffs"]).items():
        for b in lst:
            key = b["key"]
            want = STAT_OF.get(key)
            where = "%s.%s.blockers" % (cls, key)
            if want is None:
                if b.get("blockers"):
                    rep.finding(where, "blockers on a buff with no stat named in the audit")
                continue
            misc, name = want
            ranks = b.get("ranks", [])
            competes = any(stat_value(c, r)[1] == misc for r in ranks)
            blockers = b.get("blockers") or []
            if not competes:
                if blockers:
                    rep.finding(where, "the ranks of %s are not MOD_STAT %d auras in this client, so a scroll "
                                "is no competition, and the buff lists blockers" % (key, misc))
                continue
            for r in ranks:
                if r not in stat:
                    rep.finding(where, "rank %d (%s) has no row in statValue" % (r, c.names.get(r)))
            for i in blockers:
                got, m = stat_value(c, i)
                if i not in stat:
                    rep.finding(where, "blocker %d (%s) has no row in statValue" % (i, c.names.get(i)))
                if got is None:
                    rep.finding(where, "blocker %d (%s) has no MOD_STAT effect in this client" % (i, c.names.get(i)))
                elif m != misc:
                    rep.finding(where, "blocker %d (%s) is MOD_STAT %d, the stat of %s is %d" % (
                        i, c.names.get(i), m, key, misc))
                # A scroll's spell is named for the stat; a camping buff (statTiers) "Boosted <stat>";
                # on Forever another cast of the buff's own name outside its rank chain (Buffs.lua,
                # ALIKE_BLOCKERS: 364161, 13326 and 16876, Arcane Intellect), never one of its ranks.
                own_name = ALIKE_NAME.get(key)
                pattern = ("Boosted " + name) if i in tiers else (
                    "(%s|%s)" % (name, re.escape(own_name)) if own_name and i not in ranks else name)
                if not name_ok(c.names.get(i), pattern):
                    rep.finding(where, "blocker %d is %r, expected %s" % (i, c.names.get(i), name))
            # every scroll of that stat the client has is listed
            listed = set(blockers)
            for item, iname in sorted(c.stat_scrolls.items()):
                if not iname.strip().startswith("Scroll of " + name):
                    continue
                for sp in use_spell.get(item, []):
                    got, m = stat_value(c, sp)
                    if m == misc and sp not in listed:
                        rep.finding(where, "the client has %s (item %d) casting %d, +%g %s, and the addon does not "
                                    "list it" % (iname, item, sp, got, name))


def check_scrolls(rep, c, d):
    if d.get("flavour") != "camelot":
        return
    families = [f for fams in as_map(d["own"]).values() for f in fams if f.get("scroll") and not f.get("enhance")]
    items = {s["item"] for f in families for s in f["spells"]}
    names = c.item_names(items)
    p_ie, p_xie, p_se = (c.path("ItemEffect"), c.path("ItemXItemEffect"), c.path("SpellItemEnchantment"))
    effects_by_item = {}
    if p_ie and p_xie:
        ie = {num(r["ID"]): num(r["SpellID"]) for r in rows(p_ie)}
        for r in rows(p_xie):
            item = num(r["ItemID"])
            if item in items:
                effects_by_item.setdefault(item, []).append(ie.get(num(r["ItemEffectID"]), 0))
    ench = {}
    if p_se:
        for r in rows(p_se):
            ench[num(r["ID"])] = r["Name_lang"]
    equipped = {}
    p = c.path("SpellEquippedItems")
    for r in (rows(p) if p else ()):
        equipped.setdefault(num(r["SpellID"]), []).append((num(r["EquippedItemClass"]), num(r["EquippedItemSubclass"])))
    for f in families:
        for s in f["spells"]:
            where = "scroll.%s" % s["key"]
            item = s["item"]
            iname = names.get(item)
            if iname is None:
                rep.finding(where, "item %d is not in ItemSparse" % item)
                continue
            if not iname.lower().startswith("scroll"):
                rep.note(where, "item %d is %r (not named like a scroll)" % (item, iname))
            spells = effects_by_item.get(item, [])
            want = s["ranks"][0]
            if p_ie and want not in spells:
                rep.finding(where, "item %d (%s) uses spell(s) %s in ItemEffect; the addon casts %d (%s)" % (
                    item, iname, spells, want, c.names.get(want)))
            if want not in c.names:
                rep.note(where, "spell %d has no SpellName (named by the item then)" % want)
            if s.get("enchant") and p_se and s["enchant"] not in ench:
                rep.finding(where, "enchant %d is not in SpellItemEnchantment" % s["enchant"])
            elif s.get("enchant") and p_se:
                # the spell's own effect should be an ENCHANT_ITEM_TEMPORARY (54) with this enchant
                fx = [e for e in c.effects.get(want, []) if e["effect"] in (53, 54, 92)]
                if fx and all(e["misc0"] != s["enchant"] for e in fx):
                    rep.note(where, "spell %d enchants %s, the addon says %d (%s)" % (
                        want, [e["misc0"] for e in fx], s["enchant"], ench.get(s["enchant"])))
            if s.get("weapon") is not None and want in equipped:
                mask = 0
                for (_cls, sc) in equipped[want]:
                    mask |= sc
                if mask and not (mask >> s["weapon"]) & 1:
                    rep.finding(where, "spell %d wants weapon subclass mask %d (SpellEquippedItems); the addon says subclass %s" % (
                        want, mask, s["weapon"]))
            if f.get("imbue"):
                check_enchant_kind(rep, c, where, "camelot", f, s, want)
            lvl = s.get("level")
            if lvl is not None:
                pass


# What each kind of weapon enhancement is called, by its item; a lure is known by its enchant
# ("Fishing Lure +25"), the item being a bauble, a worm or a hook.
ENHANCE_ITEM_NAMES = {
    "poison": r".*(Poison|Toxin).*",
    "stone": r".*(Sharpening Stone|Weightstone).*",
    "oil": r".*(Oil|Weapon Coating).*",
    # A warlock's (Forever's alone: on Classic Era and Burning Crusade they are held in the off
    # hand and make no enchant of their own use).
    "warlockstone": r".*(Firestone|Spellstone).*",
}
# SpellEquippedItems.EquippedItemSubclass for every melee weapon (axes, maces, polearms, swords,
# staves, fist weapons, daggers, spears): what an oil, whose own data names inventory types
# (weapon, two-hand, main hand, off hand) instead, is held to in Buffs.lua.
MELEE_WEAPONS = 173555
# The effects that put a temporary enchant on an item (53 enchant, 54 temporary, 92 held item), and
# 360, the kind Forever gives its classic poisons and the mage's scrolls.
ENCHANT_EFFECTS = (53, 54, 92, 360)
# The longest use the timed self-use settle covers (Clicks.lua, SCROLL_SECONDS is eight).
LONGEST_USE_MS = 5000
# How Forever's client lists the enchant a use spell makes, by the spell's effect (Buffs.lua,
# `enchantKind`): 360 an Imbue, 54 a Temporary enchant (Enum.ItemEnchantType). A shaman's
# Rockbiter Weapon and a warlock's firestone and spellstone (Buffs.lua, warlockstone) are 360 too,
# which is why a wizard oil stays beside them on a hand.
ENCHANT_KIND_BY_EFFECT = {360: "imbue", 54: "temporary"}


def check_enchant_kind(rep, c, where, flavour, family, spell, use):
    """`enchantKind` (Buffs.lua, a family's or its spell's) against what the use spell does. On
    Forever every weapon enhancement and the mage's imbue scrolls carry one, and it is the use
    spell's SpellEffect: 360 an imbue, 54 a temporary enchant. Off Forever none does: those clients
    list one enchant to a hand and have no kinds to sort by (Core.lua, ReadImbue)."""
    kind = spell.get("enchantKind") or family.get("enchantKind")
    if flavour != "camelot":
        if kind is not None:
            rep.finding(where, "enchantKind %r on a client that lists no kinds" % kind)
        return
    made = sorted({ENCHANT_KIND_BY_EFFECT[e["effect"]] for e in c.effects.get(use, [])
                   if e["effect"] in ENCHANT_KIND_BY_EFFECT})
    if kind is None:
        rep.finding(where, "no enchantKind on Forever, where spell %d (%s) is SpellEffect %s" % (
            use, c.names.get(use), sorted(e["effect"] for e in c.effects.get(use, []))))
    elif made != [kind]:
        rep.finding(where, "enchantKind %r, but spell %d (%s) is SpellEffect %s (360 imbue, 54 temporary)" % (
            kind, use, c.names.get(use), sorted(e["effect"] for e in c.effects.get(use, []))))


def check_weapon_items(rep, c, d, flavour):
    """Every weapon enhancement item (Buffs.lua, families with `enhance`) against the client's
    item data: the item exists, asks the level and class the addon says, uses the spell the
    addon names, which makes the enchant it names, on the weapons it fits, in a time the settle
    covers. Then the other way round: items the client has that put a weapon enchant on and the
    addon does not hold, as NOTEs."""
    fams = {}
    for cls, lst in as_map(d["own"]).items():
        for f in lst:
            if f.get("enhance"):
                fams.setdefault(f["key"], (f, set()))[1].add(cls)
    if not fams:
        return
    items = {s["item"] for f, _ in fams.values() for s in f["spells"]}
    info = c.item_rows(items)
    effects, ench, equipped, cast = c.item_effects, c.enchants, c.equipped, c.cast_ms
    for key, (f, classes) in sorted(fams.items()):
        kind = f.get("kind")
        bits = 0
        for cls in classes:
            bits |= CLASS_BIT.get(cls, 0)
        for s in f["spells"]:
            item, use = s["item"], s["ranks"][0]
            where = "weapon.%s.%d" % (key, item)
            row = info.get(item)
            if row is None:
                # An item of a newer build than the one audited (`since`, Buffs.lua): said, and
                # held to the data when the audit is pointed at that build (--build).
                if s.get("since") and build_number(flavour) < s["since"]:
                    rep.note(where, "item %d is from build %d, newer than the %d audited (--build to check it)" % (
                        item, s["since"], build_number(flavour)))
                else:
                    rep.finding(where, "item %d is not in ItemSparse" % item)
                continue
            name = row["name"]
            pattern = ENHANCE_ITEM_NAMES.get(kind)
            if pattern and not re.fullmatch(pattern, name, re.I):
                rep.finding(where, "item %d is %r, not a %s" % (item, name, kind))
            if row["level"] != s["level"]:
                rep.finding(where, "item %d (%s) asks level %d (ItemSparse); the addon says %d" % (
                    item, name, row["level"], s["level"]))
            allowed = row["classes"]
            if allowed not in (-1, 0) and bits & ~allowed:
                rep.finding(where, "item %d (%s) is for class mask %d only, but %s is offered to %s" % (
                    item, name, allowed, key, sorted(classes)))
            uses = effects.get(item, [])
            if use not in [spell for spell, _ in uses]:
                rep.finding(where, "item %d (%s) uses spell(s) %s in ItemEffect; the addon casts %d (%s)" % (
                    item, name, [spell for spell, _ in uses], use, c.names.get(use)))
            elif [trigger for spell, trigger in uses if spell == use][0] != 0:
                rep.finding(where, "item %d (%s): spell %d is not its on-use effect (trigger type %d)" % (
                    item, name, use, [trigger for spell, trigger in uses if spell == use][0]))
            made = [e for e in c.effects.get(use, []) if e["effect"] in ENCHANT_EFFECTS]
            if not made:
                rep.finding(where, "spell %d (%s) puts no enchant on an item (SpellEffect)" % (use, c.names.get(use)))
            elif all(e["misc0"] != s["enchant"] for e in made):
                rep.finding(where, "spell %d makes enchant %s (SpellEffect); the addon says %d" % (
                    use, [e["misc0"] for e in made], s["enchant"]))
            if s["enchant"] not in ench:
                rep.finding(where, "enchant %d is not in SpellItemEnchantment" % s["enchant"])
            elif kind == "lure" and not ench[s["enchant"]][0].startswith("Fishing Lure"):
                rep.finding(where, "enchant %d is %r, not a fishing lure" % (s["enchant"], ench[s["enchant"]][0]))
            weapons = [e for e in equipped.get(use, []) if e[0] == 2]
            if not weapons:
                rep.finding(where, "spell %d is not restricted to weapons in SpellEquippedItems" % use)
            else:
                subs = invs = 0
                for _, inv, sub in weapons:
                    subs |= sub
                    invs |= inv
                if subs:
                    if subs != s["fits"]:
                        rep.finding(where, "spell %d wants weapon subclass mask %d (SpellEquippedItems); the addon says %d" % (
                            use, subs, s["fits"]))
                else:
                    # An oil names inventory types, not kinds of weapon: every one-hand,
                    # two-hand, main-hand and off-hand weapon, a fishing pole included, which
                    # the lure has to itself here.
                    if s["fits"] != MELEE_WEAPONS:
                        rep.finding(where, "spell %d is for inventory types %d, which Buffs.lua holds as every melee weapon "
                                    "(%d); the addon says %d" % (use, invs, MELEE_WEAPONS, s["fits"]))
                    if invs & (1 << 14):
                        rep.note(where, "item %d (%s) also fits a shield (inventory types %d); the addon offers it for weapons only" % (
                            item, name, invs))
            ms = cast.get(use)
            if ms is not None and ms > LONGEST_USE_MS:
                rep.finding(where, "spell %d casts for %d ms; the timed self-use settle covers %d" % (use, ms, LONGEST_USE_MS))
            check_enchant_kind(rep, c, where, flavour, f, s, use)
    # The other way round: what the client has that the addon leaves out. Temporary enchants
    # only (not an enchanter's permanent ones, effect 53), on melee weapons or a pole (not a
    # scope for a bow), and not a scroll's, which the mage's own families hold.
    held = set(items)
    for fams in as_map(d["own"]).values():
        for f in fams:
            if f.get("scroll"):
                held |= {s["item"] for s in f["spells"]}
    gap = {}
    for item, uses in effects.items():
        if item in held:
            continue
        for spell, trigger in uses:
            if trigger != 0:
                continue
            made = [e for e in c.effects.get(spell, []) if e["effect"] in (54, 360)]
            on_weapons = [e for e in equipped.get(spell, []) if e[0] == 2 and (e[2] & (MELEE_WEAPONS | 1048576) or e[1])]
            if made and on_weapons:
                gap[item] = (spell, made[0]["misc0"])
    if gap:
        rows_ = c.item_rows(set(gap))
        for item, (spell, enchant) in sorted(gap.items()):
            row = rows_.get(item)
            if row:
                rep.note("weapon.gaps", "item %d %r (level %d, class mask %d, spell %d %r, enchant %d %r) puts an enchant on a weapon "
                         "and the addon does not hold it" % (item, row["name"], row["level"], row["classes"], spell,
                                                             c.names.get(spell), enchant, ench.get(enchant, ("?",))[0]))


# A consumable family's kind, by its key (Buffs.lua, CONSUME): the target its items' use puts the
# aura on (1 the user, 21 a friendly target), and whether that aura stays on through death.
# Burning Crusade and Mists: an elixir family a slot, `elixir` (battle) and `guardianelixir`.
CONSUMABLE_TARGET = {"flask": 1, "elixir": 1, "guardianelixir": 1}
ELIXIRS = ("elixir", "guardianelixir")
# The slot an elixir spell's own text names ("... Battle Elixir."), on the clients with two.
ELIXIR_SLOT_TEXT = re.compile(r"\b(Battle|Guardian) [Ee]lixir\b")
DEATH_PERSISTENT = 0x100000
# What a scroll family's aura raises: MOD_STAT (29) on that stat, or armour (22, Forever's 674) on
# school 1 for Protection.
SCROLL_STAT = {"scrollagility": 1, "scrollstrength": 0, "scrollintellect": 3, "scrollstamina": 2,
               "scrollspirit": 4, "scrollprotection": None}


def check_consumables(rep, c, d, flavour):
    """Every flask, elixir and stat scroll (Buffs.lua, families with `consumable`, from
    Consumables.lua) against the client's own data: the item exists and asks the level the addon
    says, its use (ItemEffect, trigger 0) is the spell the addon reads, that spell puts an aura on
    the user (a scroll: on a friendly target) for half an hour or more, a flask's stays on through
    death and an elixir's does not, a scroll's raises its family's stat, and what `covers` a
    family is a flask of this client, an aura a flask row becomes, or on Mists a scroll of the
    family's own slot (and a scroll's, an elixir of its slot). An elixir family with a `slot`
    (Burning Crusade, Mists) holds only elixirs whose spell's text names that slot. A use that is no aura
    (Mists' Alchemist's Flask) names the `auras` it becomes, and those are held to it in its
    place; a flask marked `lapses` (Mists' Crystal of Insanity) is one lost on death."""
    # Every class lists the same families: each copy that differs is checked, once.
    fams, seen = [], set()
    for _, fs in sorted(as_map(d["own"]).items()):
        for f in fs:
            copy_ = json.dumps(f, sort_keys=True)
            if f.get("consumable") and copy_ not in seen:
                seen.add(copy_)
                fams.append((f["key"], f))
    if not fams:
        return
    items = {s["item"] for _, f in fams for s in f["spells"]}
    info = c.item_rows(items)
    flasks = {s["ranks"][0] for key, f in fams if key == "flask" for s in f["spells"]}
    flasks |= {i for key, f in fams if key == "flask" for s in f["spells"] for i in (s.get("auras") or [])}
    both = {i for key, f in fams if key == "flask" for i in f.get("covers") or []}
    scrolls = {s["ranks"][0] for key, f in fams if key in SCROLL_STAT for s in f["spells"]}
    # Mists: the elixir family each scroll family's covers name (its slot's), and so each
    # scroll's slot; a scroll family covering the elixirs of both slots, or of none while
    # another does, is a finding.
    elixir_of = {}
    by_elixir = {key: {s["ranks"][0] for s in f["spells"]} for key, f in fams if key in ELIXIRS}
    elixirs = {spell for ids in by_elixir.values() for spell in ids}
    for key, f in fams:
        if key in SCROLL_STAT:
            named = {e for e, ids in by_elixir.items() if ids & set(f.get("covers") or [])}
            if len(named) > 1:
                rep.finding("consumable.%s" % key, "covers the elixirs of more than one slot: %s" % sorted(named))
            elixir_of[key] = named.pop() if len(named) == 1 else None
    scroll_slot = {s["ranks"][0]: elixir_of.get(key) for key, f in fams if key in SCROLL_STAT for s in f["spells"]}
    text = c.descriptions if any(f.get("slot") for _, f in fams) else {}
    for key, f in fams:
        if not (f.get("toggle") and f.get("bagged")):
            rep.finding("consumable.%s" % key, "the family is not a bagged toggle")
        scroll = key in SCROLL_STAT
        if not scroll and key not in CONSUMABLE_TARGET:
            rep.finding("consumable.%s" % key, "no kind of consumable is called %r" % key)
            continue
        for i in f.get("covers") or []:
            if not (i in both or (key != "flask" and (i in flasks or i in scrolls or i in elixirs))):
                rep.finding("consumable.%s" % key, "covers %d (%s), which is no flask, scroll or both-slot aura the addon holds" % (i, c.names.get(i)))
            elif i in both and (i not in c.names or (c.duration_ms(i) or 0) < 1800000):
                rep.finding("consumable.%s" % key, "covers %d, which has no SpellName or lasts under half an hour" % i)
            # A scroll of another slot than the family's own (Mists).
            mine = key if key in ELIXIRS else elixir_of.get(key)
            if i in scrolls and mine and scroll_slot.get(i) not in (mine, None):
                rep.finding("consumable.%s" % key, "covers scroll %d (%s), which takes the %s slot" % (
                    i, c.names.get(i), scroll_slot.get(i)))
        if key in ELIXIRS and f.get("slot"):
            for s in f["spells"]:
                said = {m.group(1).lower() for m in ELIXIR_SLOT_TEXT.finditer(text.get(s["ranks"][0], ""))}
                if said != {f["slot"]}:
                    rep.finding("consumable.%s.%d" % (key, s["item"]), "spell %d (%s) names %s, not the %s slot of its family" % (
                        s["ranks"][0], c.names.get(s["ranks"][0]), sorted(said) or "no slot", f["slot"]))
        for s in f["spells"]:
            item, use = s["item"], s["ranks"][0]
            where = "consumable.%s.%d" % (key, item)
            row = info.get(item)
            if row is None:
                rep.finding(where, "item %d is not in ItemSparse" % item)
                continue
            if row["level"] != s["level"]:
                rep.finding(where, "item %d (%s) asks level %d (ItemSparse); the addon says %d" % (
                    item, row["name"], row["level"], s["level"]))
            uses = [spell for spell, trigger in c.item_effects.get(item, []) if trigger == 0]
            if use not in uses:
                rep.finding(where, "item %d (%s) uses spell(s) %s in ItemEffect; the addon reads %d (%s)" % (
                    item, row["name"], uses, use, c.names.get(use)))
            if use not in c.names:
                rep.finding(where, "spell %d has no SpellName in this client" % use)
            target = 21 if scroll else CONSUMABLE_TARGET[key]
            if bool(s.get("onAlly")) != scroll or bool(s.get("castOnOthers")) != scroll:
                rep.finding(where, "onAlly and castOnOthers are for the scrolls, cast at a friendly target, alone")
            fx = []
            for aura in s.get("auras") or [use]:
                if aura not in c.names:
                    rep.finding(where, "aura %d has no SpellName in this client" % aura)
                got = [e for e in c.effects.get(aura, []) if e["effect"] == 6 and e["t0"] == target]
                fx += got
                if not got:
                    rep.finding(where, "spell %d (%s) puts no aura on target %d (SpellEffect)" % (aura, c.names.get(aura), target))
                ms = c.duration_ms(aura)
                if ms is None or ms < 1800000:
                    rep.finding(where, "spell %d (%s) lasts %s ms, under half an hour" % (aura, c.names.get(aura), ms))
                persists = (c.misc.get(aura, {}).get("a3", 0) & DEATH_PERSISTENT) != 0
                if key == "flask" and not persists and not s.get("lapses"):
                    rep.finding(where, "spell %d (%s) does not stay on through death, as a flask does" % (aura, c.names.get(aura)))
                if key == "flask" and persists and s.get("lapses"):
                    rep.finding(where, "spell %d (%s) stays on through death, and the addon says it lapses" % (aura, c.names.get(aura)))
                if key in ELIXIRS and persists:
                    rep.finding(where, "spell %d (%s) stays on through death, as a flask does" % (aura, c.names.get(aura)))
            if scroll:
                stat = SCROLL_STAT[key]
                ok = any((e["aura"] == 29 and e["misc0"] == stat) if stat is not None
                         else (e["aura"] in (22, 674) and e["misc0"] == 1) for e in fx)
                if not ok:
                    rep.finding(where, "spell %d (%s) raises %s, not the stat of %s" % (
                        use, c.names.get(use), [(e["aura"], e["misc0"]) for e in fx], key))


# Spells whose aura is not what the addon should match, with the reason (the audit's NOTE
# for an aura a cast also puts on that no key names would otherwise repeat on every run).
BENIGN_LANDED = re.compile(r".* Highlight|\[DND\].*|Shout Rage Bonus", re.I)


def tooltip_seconds(text):
    """The last length in minutes or hours a tooltip names ("for 30 minutes"), where it is a number
    and not a token ("for $t1 minutes", which this cannot resolve); None for none."""
    found = re.findall(r"(?<![\w$])(\d+)\s*(hour|minute|min)", text or "")
    if not found:
        return None
    n, unit = found[-1]
    return int(n) * (3600 if unit == "hour" else 60)


def tooltip_token_seconds(c, text):
    """Where a tooltip names no number, the length of the spell its first `$<id>d` token names
    (retail's Windfury Weapon: "for $319773d", the aura its script puts on; a later token is
    another effect's, as Earthliving's heal "over $382024d"); None for none, or for a spell
    with no length of its own."""
    found = re.findall(r"\$(\d+)d(?![a-z])", text or "")
    if not found:
        return None
    ms = c.duration_ms(int(found[0]))
    return ms // 1000 if ms and ms > 0 else None


def spell_seconds(c, spell):
    """How long the aura a cast puts on lasts, in seconds: the spell's own SpellDuration, else what
    its triggers land (a Blessing of the Bronze, Legacy of the Emperor), else 0 for no timer. None
    for a spell the client has no duration row for."""
    ms = c.duration_ms(spell)
    if ms is None:
        return None
    if ms > 0:
        return ms // 1000
    landed = [a for a in aura_ids_of(c, spell) if a != spell]
    best = max([(c.duration_ms(a) or 0) // 1000 for a in landed] or [0])
    return best if best > 0 else 0


def use_seconds(c, rep, where, spell, enchant):
    """The length of what a weapon enhancement or a scroll puts on: the use spell's own duration
    where it has one, else the enchant's (SpellItemEnchantment.Duration, Forever's only), else the
    use spell's tooltip. Where two of those say something they must agree."""
    own = spell_seconds(c, spell)
    ench = c.enchants.get(enchant)
    from_enchant = ench[1] if ench and ench[1] else None
    from_text = tooltip_seconds(c.descriptions.get(spell))
    # Only where nothing else says: a poison's tooltip names its own effect's length.
    if from_text is None and not own and not from_enchant:
        from_text = tooltip_token_seconds(c, c.descriptions.get(spell))
    said = {k: v for k, v in (("SpellDuration", own or None), ("SpellItemEnchantment", from_enchant),
                              ("tooltip", from_text)) if v}
    if len(set(said.values())) > 1:
        rep.finding(where, "the client's own sources disagree on how long %d (%s) lasts: %s" % (
            spell, c.names.get(spell), ", ".join("%s %ds" % kv for kv in sorted(said.items()))))
    for source in ("SpellDuration", "SpellItemEnchantment", "tooltip"):
        if source in said:
            return said[source], source
    return None, "none"


def check_durations(rep, c, d, flavour):
    """Buffs.lua's table of how long each id lasts, against the client's data. See the docstring."""
    table = {int(k): v for k, v in as_map(d.get("seconds")).items()}
    held = {}      # id -> where
    groups = {}    # (what, kind) -> {id: expected}, for the ranks of one spell being one length

    def judge(where, i, exp, how, group=None):
        # An item's use spell is held by every class and both hands: said once.
        if i in held:
            return
        held[i] = where
        if group is not None:
            groups.setdefault(group, {})[i] = exp
        have = table.get(i)
        if exp is None:
            if have is not None:
                rep.finding(where, "id %d (%s) has %ds in the table, and this client's data has no duration for it" % (
                    i, c.names.get(i), have))
        elif have is None:
            rep.finding(where, "id %d (%s) has no length in the table; this client's data says %ds (%s)" % (
                i, c.names.get(i), exp, how))
        elif have != exp:
            rep.finding(where, "id %d (%s) lasts %ds in the table; this client's data says %ds (%s)" % (
                i, c.names.get(i), have, exp, how))

    for cls, lst in as_map(d["buffs"]).items():
        for b in lst:
            where = "%s.%s" % (cls, b["key"])
            for kind in ("ranks", "group", "alike"):
                for i in b.get(kind) or []:
                    # Another class's ids (`alike`) are other spells: no rule ties their lengths.
                    judge("%s.%s" % (where, kind), i, spell_seconds(c, i), "SpellDuration",
                          group=None if kind == "alike" else (where, kind))
    for cls, fams in as_map(d["own"]).items():
        for fam in fams:
            if fam.get("tracking") or fam.get("toggle"):
                continue
            for sp in fam["spells"]:
                where = "own.%s.%s.%s" % (cls, fam["key"], sp["key"])
                if sp.get("since") and build_number(flavour) < sp["since"]:
                    for rank in sp["ranks"]:
                        held.setdefault(rank, where)
                    continue
                if fam.get("enhance") or fam.get("scroll") or fam.get("imbue"):
                    for rank in sp["ranks"]:
                        exp, how = use_seconds(c, rep, where, rank, sp.get("enchant"))
                        judge(where, rank, exp, how)
                    continue
                for i in sp["ranks"]:
                    judge(where, i, spell_seconds(c, i), "SpellDuration", group=(where, "ranks"))
                # Another class's spell counted as this one up (`group`): its own length.
                for i in sp.get("group") or []:
                    judge(where + ".group", i, spell_seconds(c, i), "SpellDuration")
    for (what, kind), ids in groups.items():
        lengths = {v for v in ids.values() if v is not None}
        if len(lengths) > 1:
            rep.finding("%s.%s" % (what, kind),
                        "the ids of one spell last different times in this client (%s): the buff's length is "
                        "read off its first id, so a buff with ranks of another length needs a rule of its own" % (
                            ", ".join("%d: %ss" % kv for kv in sorted(ids.items()))))
    for i in sorted(set(table) - set(held)):
        rep.finding("seconds", "id %d (%s) has a length in the table and is held nowhere in this client's set" % (
            i, c.names.get(i)))


def check_reach(rep, c, d, flavour):
    """The flags that say who a cast reaches, against the implicit targets and radii of
    the top rank's first aura effect (SpellEffect, SpellRadius)."""
    flags = as_map(d["flags"])
    wide = flags.get("wideCasts") is True
    yards_default = flags.get("shoutYards") or 20
    for cls, lst in as_map(d["buffs"]).items():
        for b in lst:
            top = b["ranks"][0]
            where = "%s.%s" % (cls, b["key"])
            fx = [e for e in c.effects.get(top, []) if e["effect"] in AURA_EFFECTS and e["aura"]]
            first = fx[0] if fx else None
            if b.get("selfCast"):
                if first is None:
                    rep.note(where, "selfCast but %d has no aura effect" % top)
                    continue
                yards = c.radius.get(first["radius"], 0)
                if first["t0"] not in (1, 20, 56):
                    rep.finding(where, "selfCast, but %d (%s) targets %d, not the caster's party or raid" % (
                        top, c.names.get(top), first["t0"]))
                elif b.get("partyOnly") and yards and abs(yards - (b.get("shoutYards") or yards_default)) > 0.5:
                    # A shout's own shoutYards (Buffs.lua) where it is not the set's.
                    rep.finding(where, "partyOnly shout reaches %g yards (SpellRadius %d); the addon's SHOUT_YARDS says %g" % (
                        yards, first["radius"], b.get("shoutYards") or yards_default))
                if first["t0"] == 56 and flags.get("partyIsSubgroup"):
                    rep.finding(where, "target 56 is the caster's whole raid, but partyIsSubgroup says one subgroup")
                if first["t0"] == 20 and not flags.get("partyIsSubgroup") and flavour in ("vanilla", "camelot", "tbc"):
                    rep.note(where, "target 20 (the caster's party) with partyIsSubgroup off")
                continue
            if first is None:
                continue
            if b.get("groupOnly") and first["t0"] != 57:
                rep.finding(where, "groupOnly but %d targets %d, not 57 (your party or raid)" % (top, first["t0"]))
            if not b.get("groupOnly") and first["t0"] == 57:
                rep.finding(where, "%d targets 57 (your party or raid only) but the buff is not groupOnly" % top)
            # Held to your group by Manners' choice (Buffs.lua, membersOnly) only where the game
            # would take anybody: one the game holds to your group itself is groupOnly.
            if b.get("membersOnly") and (b.get("groupOnly") or first["t0"] == 57):
                rep.finding(where, "membersOnly, but %d targets %d and the buff is %s: groupOnly says what the game "
                            "refuses" % (top, first["t0"], "groupOnly" if b.get("groupOnly") else "not"))
            if b.get("membersOnly") and first["t0"] != 21:
                rep.note(where, "membersOnly, and %d targets %d, not 21 (any friendly target)" % (top, first["t0"]))
            if wide and not b.get("alone") and first["t0"] not in (118,):
                rep.note(where, "wideCasts client, but %d (%s) targets %d, not 118 (the target, or the whole group when it is in it)" % (
                    top, c.names.get(top), first["t0"]))
            if wide and b.get("alone") and first["t0"] == 118:
                rep.finding(where, "alone, but %d targets 118, which lands on the whole group" % top)
            if not wide and first["t0"] == 118:
                rep.finding(where, "%d targets 118 (group-wide) but the client's set has no wideCasts" % top)


def check_mana(rep, c, d, flavour):
    """ns.MANA_CLASSES, the class fallback for 'has a mana bar', against ChrClasses.DisplayPower."""
    held = set(d.get("manaClasses") or [])
    power = c.display_power
    # A monk stays (a Mistweaver is a mana user the class cannot name), whatever its class power.
    for tok, p in sorted(power.items()):
        if tok in ("Adventurer", "TRAVELER"):
            continue
        if p == 0 and tok not in held:
            rep.finding("MANA_CLASSES", "%s has a mana bar here (DisplayPower 0) but is not in ns.MANA_CLASSES" % tok)
        if p != 0 and tok in held and tok != "MONK":
            rep.finding("MANA_CLASSES", "%s is in ns.MANA_CLASSES, but its power here is %d (%s), not mana" % (
                tok, p, POWER_NAMES.get(p, "?")))


POWER_NAMES = {0: "mana", 1: "rage", 2: "focus", 3: "energy", 4: "combo points", 5: "runes", 6: "runic power",
               17: "fury"}


# Class buffs the addon deliberately does not hold (Buffs.lua: "emergency spells ... and
# anything that moves somebody", and the two magics that also work against their target).
DELIBERATELY_ABSENT = re.compile(r"Amplify Magic|Dampen Magic|Kindred Spirits|Corpse Exploder", re.I)


def check_gaps(rep, c, d, flavour):
    """Friendly, long auras a single class teaches that the addon neither offers, nor counts as a
    favour, nor lists as party aura or own buff: a buff a stranger gives you that is nobody's
    favour, or one you could give and are never offered. (An `alike` id does not count as held:
    it only says somebody wearing it needs no other of its kind.)"""
    held = set()
    for lst in as_map(d["buffs"]).values():
        for b in lst:
            held |= set(b["ranks"]) | set(b.get("group", []) or [])
    for fams in as_map(d["own"]).values():
        for f in fams:
            for sp in f["spells"]:
                held |= set(sp["ranks"])
    held |= set(d["favourOnly"]) | set(d["notFavour"])
    held_names = {c.names.get(i) for i in held}
    seen = set()
    for spell, rows in sorted(c.sla.items()):
        name = c.names.get(spell)
        if not name or spell in held or name in seen:
            continue
        mask = 0
        for r in rows:
            mask |= r["class"]
        if mask not in CLASS_BIT.values():
            continue
        # a rune or an engraving (Season of Discovery), not trained
        if all(r["acquire"] == 3 for r in rows):
            continue
        fx = [e for e in c.effects.get(spell, []) if e["effect"] in AURA_EFFECTS and e["aura"]]
        dur = c.duration_ms(spell)
        if not fx or dur is None or 0 <= dur < 300000:
            continue
        targets = {e["t0"] for e in fx}
        if not targets & {20, 21, 25, 37, 56, 57, 61, 118, 153}:
            continue
        if DELIBERATELY_ABSENT.fullmatch(name):
            continue
        seen.add(name)
        who = [k for k, v in CLASS_BIT.items() if v == mask][0]
        rep.note("gaps", "%s %r (%d, level %s, %ds, targets %s) is a friendly aura the addon holds nowhere%s" % (
            who, name, spell, c.level_of(spell), dur // 1000 if dur > 0 else dur, sorted(targets),
            "; another id of that name is held" if name in held_names else ""))


def check_races_classes(rep, c, d):
    races = {fs for fs, _ in c.races.values()}
    everywhere = set()
    for fl in FLAVOURS:
        cc = ALL_RACES.get(fl)
        if cc:
            everywhere |= cc
    for token in d["rpFamily"]:
        if token not in races and everywhere and token not in everywhere:
            rep.finding("RP.FAMILY", "race file %r is in no client's ChrRaces" % token)
    # races the client has that no family maps
    unmapped = sorted(r for r in races if r and r not in d["rpFamily"])
    if unmapped:
        rep.note("RP.FAMILY", "ChrRaces file names with no family (speak with the faction's voice): %s" % unmapped)
    classes = set(c.classes)
    held = set(as_map(d["buffs"])) | set(as_map(d["own"])) | set(d["classesWithout"]) | set(d["classesExclusive"])
    for tok in sorted(held):
        if tok not in classes:
            rep.finding("classes", "class token %r is not in this client's ChrClasses" % tok)
    # every class of the client has a buff, an own family, or is named in `without`
    known = set(as_map(d["buffs"])) | set(d["classesWithout"])
    for tok in sorted(classes):
        if tok not in known and not as_map(d["own"]).get(tok):
            rep.note("classes", "%s has no buff, no own family and is not in `without`" % tok)


def check_misc(rep, c, d):
    src = open(os.path.join(ROOT, "Clicks.lua"), encoding="utf-8").read()
    m = re.search(r"local GCD_SPELL = (\d+)", src)
    if m:
        gid = int(m.group(1))
        if gid not in c.names:
            rep.note("Clicks.GCD_SPELL", "spell %d (the global cooldown) is in none of this client's spell tables: "
                     "C_Spell.GetSpellCooldown answers nothing for it, so Clicks.lua reads one of the class's "
                     "buffs instead (GlobalCooldownReading), its 1.5 s guess last" % gid)
    rank_level = {int(k): v for k, v in as_map(d["rankLevel"]).items()}
    # RANK_LEVEL entries naming ids that are not spells here are dead weight, never wrong; skip.


def audit_dump(rep, c, d, flavour):
    check_buffs(rep, c, d, flavour)
    check_stats(rep, c, d, flavour)
    check_own(rep, c, d, flavour)
    check_favours(rep, c, d)
    check_scrolls(rep, c, d)
    check_weapon_items(rep, c, d, flavour)
    check_consumables(rep, c, d, flavour)
    check_durations(rep, c, d, flavour)
    check_races_classes(rep, c, d)
    check_reach(rep, c, d, flavour)
    check_mana(rep, c, d, flavour)
    check_gaps(rep, c, d, flavour)
    check_misc(rep, c, d)


def prefetch(flavours, cache, offline):
    """Every table for these clients, four downloads at a time."""
    import concurrent.futures
    jobs = [(fl, t) for fl in flavours for t in TABLES + EXTRA.get(fl, ()) + ("SpellRadius",)]
    jobs = sorted(set(jobs))
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(lambda job: fetch(job[0], job[1], cache, offline, quiet=False), jobs))


def audit(flavour, cache, offline, notes):
    c = Client(flavour, cache, offline)
    rep = Report(flavour)
    d = addon_dump(flavour)
    if not d.get("buffs") and not d.get("own"):
        rep.finding("load", "the addon loaded no buffs for this client (source %r)" % d.get("source"))
    # materialise every table up front so a missing one is reported once
    for t in TABLES + EXTRA.get(flavour, ()):
        c.path(t)
    if c.missing:
        return c, d, False
    audit_dump(rep, c, d, flavour)
    return c, d, True


def selftest(cache, offline):
    """The audit goes red when a datum is wrong: Classic Era's dump is changed in twenty ways, one
    after another, and each must produce the FINDING it exists for."""
    import copy
    fl = "vanilla"
    base = addon_dump(fl)
    c = Client(fl, cache, offline)
    for t in TABLES + EXTRA.get(fl, ()):
        c.path(t)
    if c.missing:
        print("audit_ids --selftest: tables missing: %s" % ", ".join(c.missing))
        return 2

    def mage(d):
        return [b for b in d["buffs"]["MAGE"] if b["key"] == "intellect"][0]

    def kings(d):
        return [b for b in d["buffs"]["PALADIN"] if b["key"] == "kings"][0]

    def change_level(d):
        d["rankLevel"]["1459"] = 99

    def drop_rank(d):
        mage(d)["ranks"].remove(10157)

    def wrong_reagent(d):
        mage(d)["groupCast"][0]["reagent"] = 17021

    def wrong_id(d):
        d["buffs"]["WARLOCK"][0]["ranks"] = [5697, 99999999]

    def kings_not_talent(d):
        kings(d).pop("talent")

    def shout_range(d):
        d["flags"]["shoutYards"] = 100

    def mana_warrior(d):
        d["manaClasses"].append("WARRIOR")

    def first_enhancement(d):
        for fams in d["own"].values():
            for fam in fams:
                if fam.get("enhance"):
                    return fam["spells"][0]

    def wrong_enchant(d):
        first_enhancement(d)["enchant"] = 1

    def wrong_fit(d):
        first_enhancement(d)["fits"] = 1

    def wrong_seconds(d):
        d["seconds"]["1243"] = 60

    def no_seconds(d):
        d["seconds"].pop("10157")

    def missing_imbue_rank(d):
        for fams in d["own"].values():
            for fam in fams:
                if fam.get("key") == "shamanimbue":
                    fam["spells"][0]["ranks"].remove(10486)
                    return

    def stray_seconds(d):
        d["seconds"]["424242"] = 1800

    def wrong_value(d):
        d["statValue"]["8096"] = 5

    def drop_blocker(d):
        mage(d)["blockers"].remove(12176)

    def other_stat(d):
        mage(d)["blockers"].append(8099)

    def no_rank_row(d):
        d["statValue"].pop("1460")

    def wrong_tier(d):
        # Classic Era has no camping buff: a Scroll of Intellect given tiers no spell's text gives.
        d["statTiers"] = {"8096": [[10, 1]]}

    def consumable(d, key):
        for fams in d["own"].values():
            for fam in fams:
                if fam.get("key") == key:
                    return fam

    def flask_level(d):
        consumable(d, "flask")["spells"][0]["level"] = 1

    def elixir_as_flask(d):
        consumable(d, "flask")["spells"][0]["ranks"] = list(consumable(d, "elixir")["spells"][0]["ranks"])

    def scroll_of_another_stat(d):
        consumable(d, "scrollagility")["spells"][0]["ranks"] = list(consumable(d, "scrollstrength")["spells"][0]["ranks"])

    cases = [
        ("a rank learned at another level than RANK_LEVEL says", change_level, "ns.RANK_LEVEL says 99"),
        ("a rank the client has that the addon dropped", drop_rank, "does not hold"),
        ("a reagent that is not what the spell eats", wrong_reagent, "SpellReagents"),
        ("an id the client does not have", wrong_id, "99999999 has no SpellName"),
        ("a talent not flagged as one", kings_not_talent, "not flagged talent"),
        ("a shout range that is not the spell's", shout_range, "SHOUT_YARDS"),
        ("a class with no mana bar among the mana classes", mana_warrior, "MANA_CLASSES"),
        ("a weapon item that makes another enchant than the addon says", wrong_enchant, "the addon says 1"),
        ("a weapon item that fits other weapons than the addon says", wrong_fit, "weapon subclass mask"),
        ("a length that is not the one the client's data gives", wrong_seconds, "lasts 60s in the table"),
        ("an id the client gives a length with none in the table", no_seconds, "has no length in the table"),
        ("an imbue rank no longer held by its family", missing_imbue_rank, "held nowhere"),
        ("a length for an id the addon holds nowhere", stray_seconds, "held nowhere"),
        ("a scroll's worth that is not the spell's", wrong_value, "the table says 5"),
        ("a scroll of the client's that the addon does not list", drop_blocker, "does not list it"),
        ("a blocker of another stat", other_stat, "the stat of intellect"),
        ("a rank with no worth in the table", no_rank_row, "has no row in statValue"),
        ("a blocker given a worth by level that no spell's text gives", wrong_tier, "by level"),
        ("a flask asking another level than the addon says", flask_level, "the addon says 1"),
        ("an elixir's spell read as a flask's", elixir_as_flask, "does not stay on through death"),
        ("a scroll of another stat in a scroll's family", scroll_of_another_stat, "not the stat of scrollagility"),
    ]
    clean = Report(fl)
    FINDINGS.clear()
    audit_dump(clean, c, copy.deepcopy(base), fl)
    baseline = [f for f in FINDINGS if f[1] == "FINDING"]
    failed = 0
    for label, mutate, want in cases:
        FINDINGS.clear()
        d = copy.deepcopy(base)
        mutate(d)
        audit_dump(Report(fl), c, d, fl)
        got = [f for f in FINDINGS if f[1] == "FINDING" and f not in baseline]
        hit = any(want in f[3] for f in got)
        print("%s: %s" % ("ok  " if hit else "FAIL", label))
        if not hit:
            failed += 1
            for f in got:
                print("      saw: %s" % (f,))
    return 1 if failed else 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--client", action="append", choices=FLAVOURS, help="a client (repeatable); default all five")
    ap.add_argument("--cache", default=os.environ.get("MANNERS_AUDIT_CACHE") or os.path.join(tempfile.gettempdir(), "manners-audit-cache"))
    ap.add_argument("--offline", action="store_true", help="download nothing")
    ap.add_argument("--fetch-only", action="store_true", help="fill the cache and stop")
    ap.add_argument("--notes", action="store_true", help="also print NOTE lines")
    ap.add_argument("--dump", choices=FLAVOURS, help="print the addon's side as JSON and stop")
    ap.add_argument("--selftest", action="store_true",
                    help="change Classic Era's dump in twenty ways and check each one is caught")
    ap.add_argument("--build", action="append", default=[], metavar="CLIENT=BUILD",
                    help="audit against another build of that client (e.g. camelot=1.60.1.70338), "
                         "for data that moved since the build .claude/docs/data-sources.md cites")
    args = ap.parse_args(argv)
    for spec in args.build:
        name, _, build = spec.partition("=")
        if name not in FLAVOURS or not re.fullmatch(r"\d+\.\d+\.\d+\.\d+", build):
            ap.error("--build wants CLIENT=X.Y.Z.BUILD, got %r" % spec)
        BUILD_OVERRIDE[name] = build

    if args.dump:
        print(json.dumps(addon_dump(args.dump), indent=1, sort_keys=True))
        return 0
    if args.selftest:
        return selftest(args.cache, args.offline)
    clients = args.client or list(FLAVOURS)
    if not args.offline:
        prefetch(clients, args.cache, args.offline)
        # The race files are checked against every client's ChrRaces, which is small.
        for fl in FLAVOURS:
            fetch(fl, "ChrRaces", args.cache, args.offline, quiet=True)
    if args.fetch_only:
        bad = sum(1 for fl in clients for t in TABLES + EXTRA.get(fl, ())
                  if fetch(fl, t, args.cache, True, quiet=True) is None)
        return 2 if bad else 0

    incomplete = False
    for fl in FLAVOURS:
        p = fetch(fl, "ChrRaces", args.cache, args.offline)
        if p:
            ALL_RACES[fl] = {r["ClientFileString"] for r in rows(p) if r["ClientFileString"]}
    for fl in clients:
        c, d, ok = audit(fl, args.cache, args.offline, args.notes)
        if not ok:
            incomplete = True
            print("%s: INCOMPLETE: tables missing: %s" % (fl, ", ".join(c.missing)))
    shown = {"FINDING": 0, "NOTE": 0}
    for client, kind, where, text in FINDINGS:
        shown[kind] += 1
        if kind == "NOTE" and not args.notes:
            continue
        print("%s: %s: %s: %s" % (client, kind, where, text))
    print("audit_ids: %d finding(s), %d note(s)%s" % (
        shown["FINDING"], shown["NOTE"], "" if args.notes or not shown["NOTE"] else " (--notes prints them)"))
    if incomplete:
        return 2
    return 1 if shown["FINDING"] else 0


if __name__ == "__main__":
    sys.exit(main())
