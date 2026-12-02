# Where this stands

Working notes. Not part of the shipped addon: `.pkgmeta` leaves it out. How to
work on the project: `CLAUDE.md`. How to release: `RELEASING.md`. The long
notes on every feature up to 1.11.36, with the questions only the game can
answer, are in `.claude/docs/status-history.md`. This file holds only what
stands now. Keep it short: what ships goes to the history file or away.

## Where I left off

*1 December 2026. Last release: 1.15.12. Installed in the game (`_forever_`; the
game's modules are `AddOns/Manners_<Module>`).*

- **Unreleased, branch `fixes-data1202` (issue 99), fifth piece:** *Reagent heads-up* (`groupBuffs.lowStock` 5,
  range 1-20, replaces GroupBuffs.lua's `LOW_STOCK`; `groupBuffs.restNote` off): `ns.NoteRestingStock` says the
  count of each group reagent at or below the number, once per arrival (Core.lua `PLAYER_UPDATE_RESTING`,
  `ns.Resting() == true`, never in a fight, needs `groupBuffs.use`, `sources.group`, not `silentChat`; no
  `verbose`). Test and mutations in `groupbuffs.lua`/`groupbuffs.py`.
- **Unreleased, branch `fixes-data1202` (issue 99), fourth piece:** *Fear Ward* (`fearward`, Buffs.lua after
  Shadow Protection on Classic Era, Forever and TBC, after Fortitude on Mists; `optIn`, `oneTarget`, `neverSelf`,
  `cooldown`, `gift`): off until ticked, one tank at a time, never while it cools down (`ns.CoolingDown` in Core.lua,
  read in Queue.lua `Affordable`; `Usable` uses it too). Left `favourOnly`; `OwnSpells.lua` `Covered` skips
  `neverSelf` buffs so an own-spell Fear Ward stays. `ns.OneTargetLine` gives each one-target buff its sentence.
  Test `fearward.lua`, mutations `fearward.py`.
- **Unreleased, branch `fixes-data1202` (issue 99), third piece:** *Make a Soulstone* (`makesoulstone`, Buffs.lua
  inside the healthstone `do` block, after the mana gem; `holds`, `soulstone`, `optIn`, `reagent` 6265, `still`):
  Create Soulstone offered to a warlock with no Soulstone of any rank in the bags and a Soul Shard; Classic Era,
  Forever, TBC only. Makes the stone only. Test `makesoulstone.lua`, mutations `makesoulstone.py`.
- **Unreleased, branch `fixes-data1202` (issue 99), second piece:** *Make a mana gem* (`makemanagem`,
  Buffs.lua inside the healthstone `do` block; `holds`, `bestItem`, `optIn`, `still`): a mage with the best
  known rank's gem not in the bags is offered Conjure Mana <gem>. `bestItem` makes ScrollCount count only
  that rank's item; `ProbeCapabilities` calls `ns.ForgetScrolls` so a learned rank is read at once. Not on
  retail. Test `conjuregem.lua`, mutations `conjuregem.py`.
- **Unreleased, branch `fixes-data1202` (issue 99):** Well Fed counts foods whose buff has its own name
  (`make_foods.py` `OTHER_FED`, Foods.lua's optional fourth field, `family.fedAuras`, `ReadWellFed` reads
  them by id). Test `wellfed.lua`, mutations `wellfed.py`.
- **Unreleased, branch `feedback-pets98` (issue 98), second piece:** *Not to hunters and warlocks
  with their pet out* (`buff.notPetOut`, sparse set of tankChoice keys, off; `who.notPetOut_<key>`
  under `who.notMeInside_<key>`). `ns.PetOwnersOut` (Queue.lua) names the group's hunters and
  warlocks whose partyN/raidN pet token exists; `visit` sets `opts.notPetOut` (not for a request
  by name, not for a pet), `Castable` turns the buff away unless `freed` (Also offer to my target).
  Test `thornspets.lua`, mutations `thornspets.py`.
- **Unreleased, branch `feedback-pets98` (issue 98):** *Passers-by's pets too*
  (`sources.strangerPets`, off, under *Passers-by*; needs `strangers` on and more than the
  group reachable). `visit` sends a token it turned away as an NPC round again as a stray
  (`opts.strays`, `IterateUnits(fn, pets, strays)`) when `UnitPlayerControlled` is true and
  `UnitCreatureFamily` a string (totems have none), never from mouseover, never remembered,
  no verdict written for a refused stray. Left out under a name the group, your own pet, a
  group pet (`GroupNames` now wipes `petNames` solo too) or anything seen on target, focus,
  mouseover or a nameplate goes by (`ns.StrayNameShared`, first words counted too). Entry
  `pet` without `owner`: reason "A passer-by's pet", no line, no ledger. Test
  `strangerpets.lua`, mutations `strangerpets.py`. The group's mutations were re-aimed.
- **Unreleased, branch `feedback-cf1201`:** *Hide the prompt while I'm crafting*
  (`filters.hideCrafting`, off; CurseForge, SecksPotato): `ns.HiddenWhileCrafting` in Queue.lua
  (TRADE_SKILL_SHOW/CLOSE flag, the classic CraftFrame, a tradeskill `UnitCastingInfo` cast plus 2 s;
  never in a fight), one early return in BuildQueue. Test `craftquiet.lua`, mutations `craftquiet.py`.
  Also on this branch: a campsite's Boosted Stamina/Intellect/Spirit are hidden auras (Attributes_0
  0x80), so `UnitHasBuff` reads Camp Benefits' tooltip line for the feature (`ns.CAMP_FEATURE` from
  Buffs.lua, `ns.CampBenefitsAura` in Core.lua), for you and for others. The read runs with `buff.spareCamp` off too: the camp's worth against what lands (`ns.CampWorth`) holds a buff off by default; the switch holds it off whatever it is worth.
  Ledger owed-row tooltip explains the crafting hold (`TIP_OWED_CRAFTING*`).
  Test `campbenefits.lua`, mutations `campbenefits.py`. Not built here: Demon Skin/Armor never
  prompting for a warlock.
- **In 1.15.12:** Dampen Magic, Amplify Magic and Ice Barrier only with an enemy near
  (`ownBuffs.foeOnly`, on, `Buffs.lua` `foe`, `ns.EnemyNear` in Favours.lua: target
  attackable or a hostile nameplate); Forever's Magical Awareness (#92) from an Elemental
  Attractor 281371 or an Arcane Censer 275730 (`CONSUME` `awareness`, `onByDefault`, the
  owner's word; its switch and the page only while one is in the bags).
- **In 1.15.11:** the Pack warning (#88, `OwnBuffs.lua` `packwarn`, off, only your own Pack
  by `sourceUnit`, the click casts your fighting aspect); *Ask for my missing buffs now*
  (#89, `Ask.Now`, a one-minute window, no setting); passers-by refused for line of sight
  held 30 / 120 / 300 s (#90, `PASSER_SIGHT_STEPS`), the late reason in the trail; Ice
  Barrier under Myself (owner, optIn, brief); move mode's break free and cure keep their
  size and wear their spell's face (#91, `Placement.lua` `Cover`, `Card.DressSquare`).
  All closed; TavernFire and broodwave answered on CurseForge (201s).
- **Open from #90:** the bar macro written twice every 5 s for five minutes (owner's
  trail, Dampen Magic on yourself, Undercity). Not found in the code; the trail now says
  why (`bar macro written: ... (why: cooldown / prompt hidden / ...)`). Next check-up
  that shows it names the cause; "cooldown" would point at `CastReady` on Forever.
- **Watch out:** the newest CHANGELOG section must open with `### Highlights` and have a
  second section (whatsnew scenario and mutation), besides its `*date*` line.
- **Earlier:** the 1.15.11 release stopped once on CI: the CHANGELOG section had no
  `*date*` line under its heading (whatsnew scenario). Put the date under `## Unreleased`
  before releasing. A workflow builder's stash left a worktree all CRLF once, which made
  14 mutations MISSED after a merge: `grep -l $''` and re-checkout if prove disagrees.
- **In 1.15.10:** issue 85 (Forever, every fight: the target aura reads of the Dispel /
  Purge / Spellsteal / Freedom cards threw "Auras cannot be accessed when secret";
  MomentsSense `GuardedWalk`, one pcall a walk, blind on refusal); the buffs given box
  (#87, `LedgerBox.lua`, `givenBox` off); own-buff cards in a fight (#86,
  `Modules/Combat/OwnBuffs.lua`, `Sense.owngone`, off). All three closed and answered
  (GitHub, CurseForge 201s).
- **Game-only for #86 on Forever:** each rank's `GetSpellAuraSecrecy`, whether a player
  `UNIT_AURA` in a fight carries a plain `removedAuraInstanceIDs`, whether a spent charge
  is a remove. `/manners debug` prints the route ("never secret / by the removal list /
  by its clock only / blind") per armed own row: ask a player who turns it on.
- **In 1.15.9:** the cure never offers to cleanse Mother's Milk (16468, a poison carried
  to Ragged John for quest 4866) nor a poison beside it (Cures.lua `DENY`, Forever, Era,
  TBC). From an r/wowforever thread; a reply for the owner to post was drafted.
- **Hand-drawn look, waiting on the owner's drawing:** branch `hand-drawn`, worktree
  `Manners-wt-handdrawn`. Canvas `art/hand-drawn/draw-here.png`, how-to beside it,
  `python tools/hand_drawn_look.py build --open`. Registered (`handdrawn`, Themed) but
  not shipped: locales, previews, the look test lists (tools/LOOKS.md) once it is drawn.
  No AI touches that art.
- **In 1.15.8:** Gift of the Wild and the other group versions cover the single buff
  at any rank (issue #83, closed; multicolornightmare answered on CurseForge); passers-by
  out of reach let go and `/cast [help]` for people outside your group (issue #84, closed
  with a comment to npuldon); one move mode for everything (`PromptMove.Begin`, Done
  reopens the options page; break free, the cure and the consumables in it; a one-time
  `moments.placesMigrated` keeps every card where it was); a look preview only shows;
  Neon a look on the Alarm shelf; real icons in the ask order; NA in the made-by line.
- **Not checked in the game:** the neon gallery picture (Card_neon.tga, ADD blend); the
  cure's second button following the first; whether the client reports the modifier on
  a key bound with it.
- **Known misses, older than 1.15.8:** theme-picker "no gap between two cards" and
  "serif line too wide" MISSED, two previews-room checks and "look: Colour marker
  unsorted" WRONG CHECK, "combat actions: a switch has no spell icon" MISSED.
- **Waiting on players:** #79 (luthietin2) and #75 confirm after the update; Dr Kief
  (Discord) on Shift and Ctrl and on the double thank (#82: one Manners thank in his log).
- **Next:** the five `<scratchpad>/wt1155-*` worktrees hold an uncommitted bug hunt
  (about 400 lines, never merged): finish or drop it, the owner's call; fix the known
  misses; label-left option rows.
- **Watch out:** for a fresh release the CHANGELOG top must be `## Unreleased` (with the
  date and Highlights under it); a top already named the version makes release.py
  expect the tocs to say it. A builder agent must never run `selftest.py --changed`
  on a big diff (2,940 mutations, hours at --jobs 2). One agent, one suite, --jobs 4.

## State

- **Released:** 1.15.5 (29 November 2026), on all five clients through
  CurseForge, Wago and GitHub. `CHANGELOG.md` says what each version brought.
- **The owner does not test in the game** (21 November). The code is taken as
  working once the suites pass; players' reports find the rest, with
  `/manners debug`, `/manners errors` and the full check-up as their evidence.
  The game-only questions in the history file are notes for when a report
  comes in, not a to-do list.
- **Tests:** the whole scenario suite (`tests/runscenarios.py --jobs 4`, about
  15 minutes) runs before every release. The full selftest runs on GitHub
  (`selftest.yml`). Off Forever, `runscenarios.py --flavour X --baseline` shows
  only the reds not already in `tests/baselines/<X>.txt`. `check.py
  --baselines` runs that for all four other clients (about 95 minutes of two
  cores), so it is a release-time step, not one for every change.
- **Players' reports** are GitHub issues labelled `player`. `/answer-comments`
  and `/handoff` run the pass. The Wago page text is set aside by the owner:
  releases still upload there.

## Open

- **KoriKaiMoon: party members missing a paladin's blessings ignored in a
  dungeon (Forever).** Not reproduced. `tests/scenarios/dungeon-party.lua`
  walks a five-man in an instance out of a fight with the defaults: everybody
  missing a blessing is offered, also with the spell's range check silent and
  the follow prompt withheld, with Greater Blessing of Kings and its symbols
  (too few of one class for it), and again after a pull.
  `tests/scenarios/forclass.lua` already covers another paladin's blessing.
  Left to look at: range or aura reads that the game answers differently inside
  an instance (a "no" from `IsSpellInRange` or the follow prompt, or reads
  withheld after the fight is over), and *Only offer people whose buffs can be
  read*. A `/manners debug` from inside a dungeon while it happens is needed.

- **GitHub issue 28 (first press of a CLICK bind errors).** Nothing in the press
  path fails on a first press: the mock casts once on it. Waiting on the
  player's error text or a `/manners clicks` log. Meanwhile the key boxes take a
  controller button (`WidgetsChoice.lua`, `tests/scenarios/gamepad-key.lua`).
- **Other-client suite baselines remain conservative fixtures.** The exact data
  and client-specific focused files are green, but the whole off-Forever suites
  keep their historical failure baselines. New lines still fail a release;
  build/interface churn in those lines is normalized.
- **Release boundary.** Full Forever scenarios, the final quick gate, the
  package round trip and the game-folder hash install are the last pre-release
  steps. Commit, merge, publish and closing/replying to player issues remain the
  owner's call.

## Decisions

Code comments point here (`STATUS.md`) for these. They are decisions rather
than code; do not undo them.

- **`verbose` stays on by default** (decided 2026-10-17). Every player gets
  "X buffed you" and the line saying why a cast failed: a new player sees the
  addon notice favours. AceDB stores no value equal to its default, so changing
  the default would flip everybody who never touched the setting.
- **The real player names in git history stay** (decided 2026-10-17): nine
  names in two commits from before the v0.9.5 scrub, plus the pre-scrub
  screenshots as blobs. All of it was public long before, a rewrite would
  change every hash and tag and still leave copies in clones and GitHub's
  caches.

- **The bar macro carries the cast** (decided 2026-11-02): the client refuses a
  macro that /clicks a button which runs a macro (Blizzard, WoWUIBugs #552;
  retail 11.0.2, the Classic clients since), so no macro may /click
  MannersPrompt. Do not go back to a /click body. The bar's copy says no line:
  only a press of the prompt judges the line at the last moment (HoldLine).

- **The first-name fallback was removed deliberately.** The macro sends one
  `/target`, carrying the full name. Both `CHANGELOG.md` 1.3.0 and
  `.github/AUDIT.md` argue for offering the bare first name as well; both are
  marked superseded, and there is a note above `ExpirePendingClick` in
  `Clicks.lua` saying why. Do not restore it.
- **The aura scan corroborates rather than recognises.** It does not try to
  tell a refusal from an empty list — it cannot, because the shape a refusal
  arrives in is unknown. Nothing primes, prunes or announces on one reading.
  A refusal that repeats identically across two readings is indistinguishable
  from holding nothing, and that residue is documented in the code.
- **A favour names who was there when the aura landed**, not who holds that
  nameplate token when it is noticed. A sighting nobody could name is never
  announced.
- **The never-offer list does not apply to a favour owed.** Somebody on it
  who buffs you is still offered the return, because returning a favour is
  the point of the addon; the options page says so. Shift-right-clicking an
  owed person lets that one favour go too, or they would come straight back
  when the skip ran out -- including somebody who was already on the list.
  Friends-first orders people *within* a kind of offer (group, passers-by)
  and never across one, and below the range key: a friend known to be out of
  range never leads over somebody in range.
- **The mute list (Who to skip, `filters.skipMuted`, off) follows the never-offer
  list**: a favour owed and its thank are excepted, and, as with the other skip
  switches, your target and focus are still offered (a resurrection included;
  an ask holds a muted player regardless). Read live, never copied or written;
  its own muting switched off skips nobody. Shown only while its saved table is
  there (GitHub issue 30).
- **The combat log is an addition, never a replacement.** It is registered only
  on Classic Era, Burning Crusade and Mists — Forever and retail refuse it — and
  it exists for the one thing the aura scan cannot do anywhere: name a stranger
  with no unit token, from `SPELL_AURA_APPLIED`'s GUID via
  `GetPlayerInfoByGUID`. It goes through the same `NoteFavour`, not a queue of
  its own, and none of the aura scan's corroboration applies to it: a log line
  is an event, not a reading that might be wrong. Where both sources run they
  agree through one claimed-and-consumed mark, so a landing both of them see is
  announced once and a genuine recast still counts.
