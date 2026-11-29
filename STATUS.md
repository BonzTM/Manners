# Where this stands

Working notes. Not part of the shipped addon: `.pkgmeta` leaves it out. How to
work on the project: `CLAUDE.md`. How to release: `RELEASING.md`. The long
notes on every feature up to 1.11.36, with the questions only the game can
answer, are in `.claude/docs/status-history.md`. This file holds only what
stands now. Keep it short: what ships goes to the history file or away.

## Where I left off

*29 November 2026. Last release: 1.15.4. Next release: 1.15.5 (patch numbers
only, `.claude/docs/release.md`).*

- **In 1.15.4:** combat cards: *All in one spot* holds one card (Blizzard's
  restricted code cannot read an addon frame in a fight, RestrictedFrames.lua
  line 81, so a card under another is dead); rows wrap to the screen, *Cards per
  line*, drops nudged clear; Blink lights only on a real loss of control
  (`BreakFree.ReadLoss` re-exported, no `blind = "weak"` on Blink); companion
  *By itself* sends on the next key press or click; Favour Ledger scrollbar.
  Only the game can say: `HasFullControl()` and Blink's lock read plainly under
  a hidden stun on Forever; real screen numbers for the wrap.
- **Unreleased:** *Move the cards* is a move mode (`Modules/Combat/Placement.lua`,
  `Moments.Move`): bar at the top (Grid, Snap, Reset all, Done), a light 32-point
  grid from the screen's middle, an outline and name on each mover, snap within
  8 points to other cards, the buff prompt, the screen's middle, then the grid,
  with guide lines (Alt: free); arrow keys nudge 1 (Shift 10), a right-click
  types X/Y, Escape or a fight's start ends it (`Moments:Take`). Places keep their
  form (whole points from the buff prompt's centre); the save now converts a
  scaled buff prompt's centre (`Moments.PromptCentre`). Options `moments.moveGrid`,
  `moments.moveSnap` (on; only seen while moving). Only the game can say: keyboard
  capture with `SetPropagateKeyboardInput` on Forever, the grid's look, the drag's feel.
- **Waiting on the owner:** posting gameusurper's Discord reply; allowing
  @everyone to send in #suggestions (Chrome is signed out of Discord).
- **Unreleased:** companion moments *By itself* no longer send chat from a scan
  (Forever blocks `SendChatMessage` outside a hardware event, ADDON_ACTION_BLOCKED
  from a player's error): the moment is parked and goes out on the next key press
  or world click out of a fight (`Modules/Pets/Companion.lua`, `Park`/`SendParked`);
  a block turns the session to the prompt. Needs a real-client check by players.
- **Unreleased:** the favour ledger's scroll bar takes the mouse (`Ledger.lua`
  `BuildBar`: drag the thumb, a press on the track jumps there, top and bottom
  buttons beside Clear; scrolling repaints from `listCache`, not the whole
  ledger; gameusurper on Discord).
- **Unreleased:** the fight key and the cure's prompt-key route also take the
  key of an action bar button holding the Manners macro (`ns.PromptKeys`,
  Clicks.lua; bonz on Discord). Slot to command table in its head comment.
- **In 1.15.2:** *In a fight, my key casts* back in the Combat module
  (`Modules/Combat/FightKey.lua`, off): any spell, *Who it lands on*, Shift and
  Ctrl picks, per class; the cure's key route stands aside while a spell is
  picked; priest Silence in the interrupts (Dr Kief).

- **In 1.15.1:** my own words read [buff], (buff) or {Buff} as {buff} and the
  same for {name} (#76); *Show the item's name under the consumables button*
  (`ownBuffs.apartName`, on; vexis58); *In a fight where the prompt holds
  nothing, its key casts my cure* (`prompt.cureFightPromptKey`, off;
  snugglerays: an override binding set at the pull, cleared at the release);
  the Combat page no longer promises a key for the cards (Dr Kief, PW:S); on
  Forever a player seen in the last 15 s counts as the only possible caster
  (`ns.NoteSeenPlayer`, Favours.lua; Buck Nakkidd).
- **Unreleased:** *In a fight, my key casts* (`Modules/Combat/FightKey.lua`,
  `prompt.fightKeyPicks` / `prompt.fightKeyWho` per class, Nothing by default;
  Dr Kief, Discord): the prompt's keys onto a secure button at the pull, a
  spell of the suggestions or the spellbook, Who it lands on, Shift and Ctrl
  spells; the cure's prompt-key route stands aside while a spell is picked.
  A priest's Silence (15487; retail also 226452) joins the generated interrupts
  (`tools/make_combat_actions.py`, `silences`). Not tried in a real fight.
- **Answered (all posted):** CurseForge vexis58, snugglerays, luthietin2 (the
  game's party frames), unsolved0785, ambreikas, psardoin x2, xh43k,
  ZachrielCl; Discord Buck Nakkidd (#help) and Dr Kief (#general).
- **Waiting on the owner:** pasting `.github/curseforge-description.md` and
  `wago-description.md` into the store pages.
- **Waiting on players:** Rantag's debug log (owner asked); eggz5844's
  `/manners debug`; jadejoker88 on #75; Buck Nakkidd's debug if a buff from
  someone beside him still goes unnamed.
- **Next:** ask before deleting the ~45 stale worktrees (`git worktree list`);
  the two old favour-caster mutations ("a withheld source is not asked about"
  MISSED, "the cast watch never asked" WRONG CHECK), options-fixes.py:109 and
  ux-redesign.py:234 MISSED, combat-actions "no spell icon" MISSED: all
  predate 1.15.1.
- **Watch out:** a remembered caster is named and owed but not /thanked when
  no token holds them. The blessing order trusts the recorded giver. The new
  translations are not reviewed by native speakers.

## State

- **Released:** 1.15.4 (29 November 2026), on all five clients through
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
