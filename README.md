# Manners

**A buff given is a favour owed. Manners, a World of Warcraft addon, repays it
in one press.**

<img src="https://raw.githubusercontent.com/fpsacha/Manners/master/.github/media/manners-how.jpg" alt="How Manners works, in three pictures: it picks who is missing a buff, you press one key, the buff lands and the next person in line is already waiting" width="100%">

[![CI](https://github.com/fpsacha/Manners/actions/workflows/ci.yml/badge.svg)](https://github.com/fpsacha/Manners/actions/workflows/ci.yml)
[![CurseForge](https://img.shields.io/badge/CurseForge-Manners-f16436)](https://wow.curseforge.com/projects/1705364)
[![Wago](https://img.shields.io/badge/Wago-Manners-c1272d)](https://addons.wago.io/addons/rNkgzlNa)
[![Discord](https://img.shields.io/badge/Discord-Manners-5865f2)](https://discord.gg/JHc8YSDvur)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)

<img src=".github/media/manners-prompt.png" alt="Somebody buffed you: the prompt names Mort Defrette, who buffed you, with a mouse pointer on it and a key under it; one press, and the same prompt reads buffed Mort Defrette, the game confirmed it" width="640">

A priest buffs you in passing. By the time you find them among a dozen
nameplates, they are gone. Manners saw who it was and put them on one button,
*the prompt*. Press your key: they have your buff, and your own target comes
straight back.

Runs on **WoW Forever**, **Classic Era**, **Burning Crusade Classic**, **Mists
of Pandaria Classic** and **retail**, in nine languages.

## What it does for you

- **Returns a favour with one press.** Whoever buffed you, a stranger
  included, comes up on the prompt with the buff you owe them, remembered
  through a reload.
- **Your group and passers-by.** Group members missing your buff first, then
  players near you; one group cast when you carry the reagent (*Warn when this
  many reagents are left* sets the heads-up, and *Also remind me in a town or an
  inn* repeats it when you arrive), and top-ups timed to each buff.
- **Resurrection and cures** on the same button, and **courtesies** on request
  (water, portals, summons) with **Manners: Services**.
- **Asking.** A press whispers one polite line to somebody who could give you
  a buff you lack. *Wait between asks* (two minutes by default, 0 for none),
  *Someone I target can be asked at once* and *Lowest level to ask* set the
  pace for a trip round town. *Ask for my missing buffs now* (Who to buff, and
  the minimap menu) puts an ask first for a minute, in a city too, one person a
  press, even with asking switched off.
- **A blessing for each class.** A paladin picks the blessing each class is
  offered first.
- **Profiles that switch by themselves** for the world, dungeons, raids and
  battlegrounds, with a profile manager and *Undo*.
- **Thirty looks**, and options that start short: a Simple view and a
  painted icon for each page.
- **In character, if you like.** A line when you buff somebody, fitted to your
  race and class: the Forsaken alone have about a hundred.

Optional modules, each off until you enable it: **Combat** (one prompt that
lights up in a fight when an action you picked is needed), **My Buffs** (your
own buffs, food, flasks, scrolls and items), **Services**, **Achievements** and
**Pets** (pet care, and moments with your companion).

<img src=".github/media/manners-reasons.png" alt="Five prompts, each a different colour: your target, somebody who buffed you, somebody who asked in chat, a group member and a passer-by" width="640">

## New in 1.13

- **Combat prompt**: interrupts, defensives, dispels, heals and Blessing of
  Freedom on a slowed friend, each lit only when needed; one click casts. Cards
  sit in a row (right, left, up or down; a card you drag keeps its own place, the rest stay in the row) or on one spot (one action only: Blizzard blocks a card on top in a fight, so two or more sit in a row from it); *Cards per line* makes a grid, and a row too long for the screen wraps.
  *Neon* is a look of its own in the combat prompt's gallery (Combat, Look and alerts, on the *Alarm* shelf): each card a square, the spell's icon in a glowing red neon frame that pulses while it is lit, with *Show the name beside the icon* to add the words while Neon is the look.
  The Combat page is a few short tabs (the prompt and *Move*, the actions to offer, Look and alerts, *In a fight*, *Fight buttons*), with no all-in-one page.
  *Move* is the one move mode (every *Move* button opens the same): the cards sit on a light grid with a bar of tools, each moved alone: a card
  snaps to the others, the buff prompt and the middle of the screen as you
  drag it (Alt places it freely), the arrow keys nudge it (Shift: ten), and a
  right-click types its exact place; Escape or *Done* finishes and brings the
  options window back on the page you came from, and a fight's
  start ends the move with every place kept. No card can sit on another or
  on the buff prompt. A look or a setting shown on the preview only shows:
  nothing in it is dragged, and it goes when the options window is shut or its
  page is left.
- **Spells and items of my own**: add any buff spell, or an item or trinket
  whose use gives a buff, and Manners reminds you of it.
- **Achievements** that say what to do, with a goal count.
- **Companion moments**, longer right-click skips (15 to 60 minutes), a bigger
  consumables button (its name under it, or the icon alone), the Well-Rested bag before food, and Battle Shout kept to
  melee and tanks if you like.

## Installing

Install from **[Wago](https://addons.wago.io/addons/rNkgzlNa)** (and WowUp),
**[CurseForge](https://wow.curseforge.com/projects/1705364)**, or unzip a
[release](https://github.com/fpsacha/Manners/releases) into `Interface/AddOns`.
The optional modules come in the same zip and are enabled on *Choose modules*.

> **Do not install from a clone of this repository.** `Libs/` is fetched at
> build time, so a zip made from a checkout will not load. Use a release.

## The first minute

1. **See the prompt.** `/manners` opens the options on **Start here**; *Show me
   the prompt* previews it and *Move* opens one move for everything
   you can place: the prompt, each combat card, the break-free and cure buttons
   (also with no combat action on) and the consumables button, each with an outline and a name on a
   light grid with a bar of tools. Drag one (the others stay put), nudge with the arrow keys, right-click
   to type a place; *Done* or Escape locks everything and brings you back to the
   page you started from. Break free and the cure show their spell's icon in your
   combat card look, the name under it, while you move them. A fight's start ends the move.
2. **Put it on a key.** Set a key on Start here (**Options > Keybindings >
   Manners**), or press *Put Manners on an action bar* (`/manners macro`).
   A controller button works too.
3. **Stay in the Simple view** until you want more: the search box finds any
   setting.

<img src=".github/media/manners-actionbar.png" alt="The prompt with a key on its chip, a row of action bar slots with the Manners macro on one showing the spell a press would cast with its cooldown sweep, and the prompt with a controller button's picture on its chip" width="640">

<img src=".github/media/manners-options.png" alt="The options window on Start here in the Simple view: two questions and a key for the prompt, with the Simple view switch and the Move button ringed" width="640">

## How it works

**Who comes first.** Your target, somebody who buffed you, somebody who asked
in chat, your group, then passers-by, each in its own colour. Click a name in
the prompt's list to buff that person, right-click to skip them,
shift-right-click to never offer them again.

<img src=".github/media/manners-list.png" alt="Click any name in the list: left-click buffs that person, right-click skips them, shift-right-click never offers them again" width="640">

**The tooltip** says who, what and why in one line; hold Shift for everything.

<img src=".github/media/manners-tooltip.png" alt="The prompt twice with its tooltip above it: the Short one with the name, the spell, why they are offered and Hold Shift for more; the Full one with Shift held, saying what the press and each click do" width="640">

**Keys, bars and controllers.** The action bar macro's first line is
`/click MannersBar`; under it Manners writes what a press would cast, so the
slot shows its icon, cooldown and range.

**In a fight** the game freezes secure buttons, so the prompt keeps what it
held at the pull and casts nothing new. The fight's own buttons (cures, Will
of the Forsaken, Mend Pet, the combat prompt) come with **Manners: Combat**.
With *In a fight where the prompt holds nothing, its key casts my cure* on (off
by default), the prompt's own key casts your cure in a fight that starts with
nobody to buff.
With *In a fight, my key casts* set to a spell (Nothing by default; in the Combat
module), the prompt's own key casts that spell for the whole fight instead of
buffing: a shield on yourself, a heal on your target, anything you can cast,
chosen from a list of suggestions and then your spells, helpful ones first, with
*Who it lands on* beside it (you, your target if it is a friend, else you, or
where the game allows the player under your mouse). The key with Shift or Ctrl
held has a spell of its own. A click on the prompt still buffs, the choices are
kept for each class, and the cure button keeps its own key (its option to use
the prompt's key stands aside while a spell is picked here). If you press the
Manners macro from an action bar button instead of binding a key to the prompt,
the key of that button counts as the prompt's key for both.

## Your own buffs

With **Manners: My Buffs**: your armor, aura, aspect, shield or form, weapon
enhancements, food, flasks, elixirs, scrolls, tracking, the sleeping bag, a
companion pet, a mage's mana gem to conjure (*Make a mana gem*, off until you tick it; it
reminds you outside a fight when the best gem you know is not in your bags) and a warlock's
Soulstone to make (*Make a Soulstone*, off until you tick it; it only makes the stone), each with its own switch. Add any other buff spell, or an item
whose use gives a buff, under *Add a spell or an item*.

<img src=".github/media/manners-yourself.png" alt="Your own buffs on the prompt: a mage's armor, a rogue's poison for the main hand, your own Arcane Intellect" width="640">

## The favour ledger

Who buffed you, what you gave back, and who you buffed first: the last
10,000 buffs you gave, and every favour. Drag the purple scroll bar, click
beside it to jump there, or use the arrow buttons at the foot of the window to
go to the top or the bottom of a long list.

For the count without the window, turn on *Show a small box with my buffs
given* (General, under Favour ledger, or the minimap button's menu): a small
box, always on screen, with today's buffs given and the count in all. Drag it
where you like; a click opens the ledger.

<img src=".github/media/manners-ledger.png" alt="The favour ledger: today's count and all-time totals, then rows of favours still owed, returned and let go, and buffs given to the group and to strangers" width="640">

## The prompt's look

Thirty looks, from dark glass to a death knight's runeblade, each with its
own animation, picked from a gallery of cards.

<img src=".github/media/manners-looks.png" alt="The thirty looks for the prompt, the same favour drawn in each: Glass, the default, then Framed, Toast, Arcane, Minimal, Ghost, Hairline, Pill, Slate, Outline, Luxe, Ribbon, Letter, Warchief, Gearworks, Frost Mage, Fire Mage, Arcane Mage, Warlock, Druid, Paladin, Shaman, Death Knight, Hunter, Warrior, Priest, Rogue, Monk, Demon Hunter and Evoker" width="640">

<img src=".github/media/manners-moment.png" alt="Three film strips of the prompt, four frames each: somebody buffed you, your buff lands, the game refuses it" width="640">

<img src=".github/media/manners-palette.png" alt="The same prompt and list in the standard reason colours and in the colour-blind friendly set" width="640">

## The options window

### Start here
Two questions for a new profile, a key for the prompt, the bar macro, and the
game's friendly nameplates.

### Choose modules
Turn the optional modules on and off.

### Who to buff
What to cast, on whom: favours, your group, passers-by, yourself, a blessing
for each class, Battle Shout for melee and tanks only. *My group's pets too* (off)
adds the pets of your party and raid; *Passers-by's pets too* (off, under
*Passers-by*) adds a hunter's beast or a warlock's demon outside your group, when you
target or focus it or its nameplate shows. A pet is reached by its name, so one that
shares its name with anything near you is left out. Under Thorns' *Offer to*, *Not to hunters
and warlocks with their pet out* (off) leaves a group's hunters and warlocks alone while their
pet takes the hits; a request by name, or your target under *Also offer to my target*, still gets it.
*Fear Ward* (off until you tick it) goes to one tank of your group at a time, only while none of yours is
on anybody in it and never while it cools down; a member of your group who asks for it by name gets it too.

### Who to skip
People left alone, the never-offer list, and how long a right-click skips.

### When to offer
Favours, top-ups, timing and targeting.

### Quiet times
Cities and inns, dungeons, battlegrounds, the mana floor, snooze. *Hide the prompt
while I'm fishing* (off) keeps every offer away while a fishing pole is in your main
hand, so a press never ends a cast; a lure for the pole still comes up.
*Hide the prompt while I'm crafting* (off) does the same while a profession window is
open or something is being made, so a press never gets in the way of the next make;
it never holds anything back in a fight.

### What I say
A quick choice that sets the rest, thanks, the line said when you buff, In
character, whispers, and asking for a buff (with the order of the blessings
to ask a paladin for).

### In a fight
What the prompt does when a fight starts. *Hide the prompt in a fight* (off)
takes it and its list off the screen until the fight ends; nothing casts from
it meanwhile. In the Combat module, *My own buffs* on the Combat page (in *Actions
to offer*) has one switch for each of Inner Fire, Lightning or Water Shield, your
armor, Demon Skin or Armor and Shadowguard: switched on, its card lights in a fight
only once that buff is found gone, and one click casts it again. Off until you turn it on.
For a hunter, *Warn me in a fight while my Aspect of the Pack is on* (Combat page, Actions to offer, Warnings) flashes a card whenever your own Pack is up in a fight; one click switches you to Aspect of the Hawk, or the aspect you picked in My own buffs. Off until you turn it on.

### Look
Four short tabs: *Panel style* (the look, its own settings, the icon), *Position*
(move the prompt, size, the exact position), *Getting my attention* (flash,
sound, the waiting list) and *Text* (font, wording, the hover tooltip). Every
on/off setting in the window is a small switch.

### Profiles
Profiles that switch by themselves, and the profile manager with *Undo*.

### Diagnostics
Why the prompt is empty, the check-up and *Report a bug*. The small links
button at the foot of the window has Discord, CurseForge and GitHub to copy.

### My own buffs
Each of your own buffs, consumables and spells or items of your own
(Manners: My Buffs).

### My companion
Your companion pet, and moments with it: on the prompt, or by themselves as
an /emote (Manners: Pets).

### My pet
Feed Pet, Mend Pet and pet care (Manners: Pets, hunters).

## Commands

```
/manners                    the options
/manners on | off           switch it on or off
/manners snooze [min|off]   hide the prompt for a while
/manners test | move        preview the prompt, or drag it
/manners macro              the macro for your action bar
/manners ledger             the favour ledger
/manners spell [add|remove] your own spells and items
/manners never | allow      the never-offer list
/manners export | import    share your settings
/manners debug | errors     what Manners sees, and what broke
/manners bug | mark         report a bug, or mark this moment for one
/manners selftest           check Manners against your game
/manners help               every command
```

`/mnr` works in place of `/manners`.

## Languages

<img src=".github/media/manners-languages.png" alt="The prompt and its list in German, French and Simplified Chinese" width="640">

English, German, Spanish, French, Italian, Korean, Brazilian Portuguese,
Simplified and Traditional Chinese.

## The five clients

| Client | Version |
|---|---|
| WoW Forever | 1.60.1 |
| Classic Era, Season of Discovery included | 1.15.9 |
| Burning Crusade Classic (Anniversary) | 2.5.6 |
| Mists of Pandaria Classic | 5.5.4 |
| Retail (Midnight) | 12.1.5 |

One download holds all five, and each offers what its own game gives.

## What it cannot do, and why

- **It cannot cast by itself.** Only a key press or a click casts; Manners
  decides who and parks it on a secure button.
- **A fight freezes the button**: whoever it held at the pull stays until the
  fight ends.
- **Targeting is by name**, then your target comes back. `/target` matches the
  start of a name, so offering Mort could find Mortimer beside him; where the
  game does not say who received the spell, the favour is counted as repaid
  on the strength of the `/target` line alone.
- **It cannot see line of sight**, and sees passers-by mostly through the
  game's friendly nameplates. On WoW Forever turn those on to thank strangers.

## Troubleshooting

Press your key on the empty prompt, or read the first line of *Diagnostics*:
both say what holds it back. `/manners debug` says what Manners sees.
To report a bug press **Report a bug** (`/manners bug`): it fills in a GitHub
issue and a report to paste, with every name left out. Questions:
[Discord](https://discord.gg/JHc8YSDvur).

## For developers

Start with [CLAUDE.md](CLAUDE.md) and [.claude/docs/](.claude/docs/);
[tests/README.md](tests/README.md) and [tools/README.md](tools/README.md)
explain the suites and the tools.

```
python tools/lint.py                every file compiles, the tocs are current
python tools/check.py --release     everything a release is checked against
python tools/release.py X.Y.Z       release (--dry-run prints every step)
```

`.pkgmeta` declares all 14 libraries as build-time externals.

## Licence

MIT, see `LICENSE`. Bundled libraries keep their own terms, see
`THIRD-PARTY-NOTICES.md`.
