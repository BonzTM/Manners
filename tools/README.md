# tools

Two kinds of thing. First the tools for working on the addon: running the
suites (`check.py`, with `--release` for everything before a release), proving
a new mutation in seconds (`prove.py`), the quick checks for the middle of an
edit (`lint.py`, `anchors_for.py`), how many processes they run at once
(`jobs.py`), watching the clients' interface numbers (`clients_watch.py`),
making a release (`release.py`), keeping the translations
whole (`locale_todo.py`, `locale_add.py`, with `build_locale.py`,
`check_translation.py` and `locale_keys.py` under them) and adding In character
lines (`add_phrases.py`). Then the generators for the addon's per-flavour
`.toc` files, for the images on the CurseForge listing and in the README, and
for the addon's own icon, and the probes that measure it. Nothing in here
ships: `.pkgmeta` ignores this folder, and the game never loads it. The working
tools are run by hand, except `lint.py --quick`, which `.claude/settings.json`
runs after every edit an agent makes.

They live in the repository rather than on somebody's desktop so the listing can
be rebuilt when the addon changes. The first versions were one-off scripts, which
meant the published images could only ever drift away from the addon.

`install_package.py` is the safe handoff from a checkout or release zip into
the game's `Interface/AddOns` folder. It stages all six addon folders, refuses
an archive with missing libraries or unsafe paths, preserves an installed
`Libs/` when the source is a checkout, verifies every copied file with SHA-256,
and restores the previous folders if installation fails. Use `--dry-run` to
verify without changing the game.

`tools/maketocs.py` owns the core toc plus the five generated flavour tocs of
every optional module. `make_beastfoods.py` writes
`Modules/Pets/BeastFoods.lua`, not a root file. Packaging reads `.pkgmeta`'s
`move-folders`, while the test addon loader can read any module toc directly.

## install_package.py

```
python tools/install_package.py --source . "D:\wow\World of Warcraft\_forever_\Interface\AddOns" --dry-run
python tools/install_package.py --source . "D:\wow\World of Warcraft\_forever_\Interface\AddOns"
python tools/install_package.py --zip Manners-X.Y.Z.zip "<Interface/AddOns>"
python tools/install_package.py --selftest
```

The destination must be the `Interface/AddOns` folder, not an addon folder.
Zip mode verifies that all 14 declared libraries are present before replacing
anything. Source mode carries over the installed `Manners/Libs` verbatim
because that folder is intentionally absent from git.

## unused_lua.py

`lint.py` and `tests/validate.py` reject a newly unreferenced local in shipped
Lua. The conservative scan never follows macros or attempts scope analysis: if
a name occurs only at its declaration, it is unused. Historical findings that
pre-date the gate are recorded in `tools/unused_lua_known.txt`; remove an entry
when the declaration is removed or used again. `--selftest` proves the scanner
finds an unused function without counting strings or comments as uses.

## check.py

The suites in one command, one line each.

```
python tools/check.py                              # validate, harness, scenarios
python tools/check.py --flavours                   # and each client's own files as that client
python tools/check.py --anchors                    # and every mutation still finds its code
python tools/check.py --lint                       # tools/lint.py first; nothing else runs if it fails
python tools/check.py --flavours --anchors --jobs 3
python tools/check.py --release                    # everything a release is checked against
```

Each step is the existing script, run as it is:

| Step | Runs |
|---|---|
| `lint` (`--lint`) | `tools/lint.py`, before everything. If it reports a problem its lines are shown and no other step runs: a file that does not compile turns every other step red with noise |
| `validate` | `tests/validate.py` |
| `harness` | `tests/runharness.py` |
| `scenarios` | `tests/runscenarios.py --jobs N`: every scenario, as WoW Forever (camelot), the default client |
| `--flavours` | `tests/runscenarios.py --flavour X --file F`, one step per pair: `era.lua` as vanilla, `tbc.lua` as tbc, `mists.lua` as mists, `mainline.lua` as mainline, every `tests/scenarios/*-fixes.lua` as each of those four (the `scenarios` step has run them as camelot), and the files in `ALSO` (top of `check.py`) as mainline: `unverified.lua`, `hunt23-queue.lua`, `hunt23-favours.lua`. Retail hides other players' auras in a fight as Forever does, so the fight logic of 1.7.7 and what 1.7.8 fixed in the queue and the aura scan are run as both; these files follow the client the suite runs as, and take their stranger's name from it |
| `--anchors` | `tests/selftest.py --anchors --jobs N` |
| `--release` | `--lint`, `--flavours` and `--anchors`, and: `locales` (`tools/locale_keys.py`), `previews` (`tools/make_look_previews.py --check`), `bughunt` (`tests/bughunt.py`: it lists fault shapes with known false positives and never fails; its line carries the counts), `fuzz` (`tools/fuzz.py --quick --jobs N`, 24 seeds on each of the five clients) and `contrast` (`tools/audit_look_contrast.py --check`) |

`--release` is the one command before a release, in an order that shows a red
early: `lint` alone, then `validate`, `harness`, `anchors`, `locales`,
`previews` and `bughunt` side by side (seconds each), then `scenarios`, then
`fuzz`, then the clients' files with `contrast` (two minutes) beside them.
Every step runs whatever the others said, so one run lists everything red, and
under each red step is the command that shows it alone. It does not run the
mutations (`selftest.yml` does, on GitHub) and nothing in the game: that is
`RELEASE-CHECK.md`. Measured at `--jobs 6` with other work on the machine: 105
steps in 10 min 39 s (the scenarios 437 s, the contrast audit 127 s, the
fuzzer 28 s).

As each step ends it prints `PASS` or `FAIL`, its seconds and its own verdict
line (`RESULT: all checks passed`, `failures: 0`, `errors: 0`). Then, for each
step that failed, the lines of its output that say why (at most 25), and a
last line: `check: all 32 step(s) passed in 432s`, or which failed. For
`validate` the lines are each `== x ==` section that holds a failure, under its
heading; the tables and counts it prints on every run (the five tightest
functions, the version table, the translation counts) are shown only in a
section that failed. It exits 1 if any did. A failed step does not stop the
others. Every step's whole output
is kept in `%TEMP%/manners-check/<checkout>/<step>.txt`, a folder per checkout
so that worktrees checked side by side keep their own (it is emptied at the
start of each run and named on the first line), so a red step can be read
without running it again.

`--jobs N` is how many processes run at once, all steps together; the default
is `jobs.py`'s: the cores less two, which stay free, fewer when memory is
short, and `MANNERS_JOBS` at most. It is passed on as `--jobs`, so
`MANNERS_SCENARIO_JOBS` (which `runscenarios.py` reads when it gets no
`--jobs`) does not change it. `validate` and `harness` go first, then
`scenarios` on all N, then the rest N at a time. Pass `--jobs 3` when other
work is running on the machine. With `--flavours
--anchors --jobs 3`, while three other suites ran on the same 16 cores, the
whole thing took a little over seven minutes, six of them the `scenarios`
step; the 28 flavour steps take 1 to 26 seconds each, and `--anchors` under one.

Two things it is not. It is not the full mutation run: `python
tests/selftest.py` is still what a change is finished against and what is run
before a release (RELEASING.md); `--anchors` only proves every mutation still
finds the text it changes. And `--flavours` is not the whole suite as another
client: that is `python tests/runscenarios.py --flavour X`, a diagnostic whose
reds are mostly fixtures written for Camelot, and `--baseline` there prints
only the reds that are not in `tests/baselines/X.txt` (`tests/README.md`);
`--baselines` (part of `--release`) runs it for the four other clients, in
eight pieces each, and fails on a red not written down. The
files `--flavours` runs are the ones written for each client, and they are
green.

## prove.py

A mutation proven in seconds, while building: is it caught by the check it
names?

```
python tools/prove.py "thank: on by default"           # every mutation whose label holds the text
python tools/prove.py "thank:" "look-ebon"             # several texts
python tools/prove.py --file tests/mutations/thank.py  # every mutation of one file (a path, a name or a topic)
python tools/prove.py --list "thank:"                  # what would run, on which files; runs nothing
python tools/prove.py --file thank --jobs 6
```

For each mutation: where its check is looked for is the scenario file of its
topic (`tests/mutations/<topic>.py` -> `tests/scenarios/<topic>.lua`;
`tests/scenarios.lua` for the ones written in `selftest.py`) plus every
scenario file whose text holds its `expect` (a plain search, any case; more
than eight such files name no place, and the topic's alone is run). Each of
those files is run once on the tree as it is, in a process of its own, and has
to be green; then the mutation is applied in a throwaway copy of the tree (one
per worker under `%TEMP%`, pictures hard-linked where the disk allows; the
checkout is never edited), the files run there one by one, the topic's first,
until one catches it, and the file is put back. A mutation judged by
`validate.py` or `runharness.py` runs that script instead.

| Verdict | Means |
|---|---|
| `CAUGHT` | a failing line holds `expect` |
| `MISSED` | nothing failed in those files. A check that lives in another file (a control's place, in `layout.lua`) is not looked for: name that scenario in `expect`, or let `selftest.py --only` find it |
| `WRONG CHECK` | something failed, and no line holds `expect` (the first three lines are shown) |
| `ANCHOR GONE` | its `old` text is no longer in the file |
| `RED BEFORE` | its files fail with no mutation applied (their lines are shown): fix that first |
| `NO FILE` | no scenario file of its topic, and its `expect` is in none: only the full selftest can place it |

Exit 0 when every one is `CAUGHT`, 1 otherwise, 2 when nothing matched. A
scenario file takes 2 to 25 seconds; `thank.py`'s 56 mutations took 41 s at
`--jobs 6`, three of `look-ebon.py`'s (a 25-second file) with one of
`scenarios.lua`'s 73 s. `tests/selftest.py` stays the judge: it tries what
this misses on every other scenario, and `selftest.yml` runs it whole on
GitHub. Its `--only` and `--changed` use this same rule first when no trace
is kept (`tests/README.md`).

A mutation whose check lives in another topic's file is proven by naming
that scenario in its `expect`: `battleground.py`'s "where you are is a
protected call every time" expects `perf-budget: a scan stays inside its pcall
budget on every client`, so `prove.py` runs `battleground.lua` and
`perf-budget.lua` for it. After an edit that moved a mutation's text
(`anchors_for.py --check-after` names it), re-aim it and prove it again:
an anchor that is live says only that the text is found, not that the fault
is still caught.

## jobs.py

How many processes the tools run at once when `--jobs` is not given:
`check.py`, `prove.py`, `fuzz.py`, `tests/runscenarios.py` and
`tests/selftest.py` all ask it.

```
python tools/jobs.py                     # 14 jobs (16 cores less 2; 13.0 GB free is enough)
MANNERS_JOBS=6 python tools/check.py --release       # bash: never more than six
$env:MANNERS_JOBS = 6                                # PowerShell, for the session
```

The cores less two, no more than the free memory allows at 0.75 GB a job, no
more than `MANNERS_JOBS`. Set `MANNERS_JOBS` while several agents or suites
share the machine; an explicit `--jobs N` is taken as it is.
`MANNERS_SCENARIO_JOBS` is still what `selftest.py` and `check.py` hand a
`runscenarios.py` they start, and is not for setting by hand. The selftest's
kept trace is keyed on the number of jobs, so a run with another count traces
afresh.

## lint.py

Did my edit break a file? Under a second, for after every edit.

```
python tools/lint.py                   # everything
python tools/lint.py Queue.lua tools/check.py    # only those files
python tools/lint.py --quick           # the hook: the file named in the hook's JSON on stdin
```

One line per problem, `file:line: what`, and a last line with the count; exit 1
if there is any.

| Checks | What |
|---|---|
| Lua | every file `Manners.toc` loads (`Locales.xml` expanded, `embeds.xml` left out, as `tests/addonfiles.lua` reads it), `tests/*.lua`, `tests/scenarios/*.lua` and `tools/*.lua`, compiled with Lua 5.1 (`lupa.lua51`) and `loadstring`, the game's own compiler: a `goto`, a `//` or a bitwise `&` is an error here as it is there |
| Python | every `.py` under `tools/` and `tests/` compiled with `compile()` (nothing written, no `__pycache__`), `SyntaxWarning`s included: an invalid escape sequence in a regular expression or a path is reported |
| tocs | every file the toc names exists, and each generated `Manners_<Flavour>.toc` is what `tools/maketocs.py` would write (its own `expected()`, imported) |

What it does not do: upvalue and local counts, references, translations and
versions are `tests/validate.py`'s, which is not importable and takes four
seconds. Run `validate` (or `check.py`) before handing work back; run this after
every edit.

`--quick` is for `.claude/settings.json`'s PostToolUse hook, which runs
`tools/lint.py --quick` after every Edit or Write, through a one-line
`python -c` that finds the script under `$CLAUDE_PROJECT_DIR` (the same text
reads in bash and in PowerShell, neither of which spells the variable alike; a
`cd tests` in the session would break a relative path) and does nothing if the
script is not there. With no FILE it reads the hook's JSON from stdin and lints `tool_input.file_path`
if that is a `.lua` or `.py` file (editing `Manners.toc` or `tools/maketocs.py`
re-checks the generated tocs); anything else, and an empty stdin, is silent. It
prints nothing when all is well and, on a problem, writes it to stderr and exits
2, which is how Claude Code shows a PostToolUse message to the agent. The
`exit $LASTEXITCODE` is for PowerShell, whose `-Command` would otherwise turn the
2 into a 1; Git Bash reads it as the exit status already in hand.

## anchors_for.py

Which mutations sit on the code you are about to change.

```
python tools/anchors_for.py Queue.lua                  # every mutation anchored in the file
python tools/anchors_for.py Queue.lua:340              # on or within 3 lines of line 340
python tools/anchors_for.py Queue.lua:340-352 Core.lua:90
python tools/anchors_for.py Queue.lua:SameName         # a function, from its line to its end
python tools/anchors_for.py --near 8 --brief Queue.lua:340
python tools/anchors_for.py --check-after              # the anchors that are gone
python tools/anchors_for.py --check-after Queue.lua    # ... only those in Queue.lua
```

A mutation (`tests/mutations/*.py`, and the ones written in `tests/selftest.py`)
replaces the first occurrence of an `old` text and requires the check named by
`expect` to go red. Change the lines that text sits on and it stops applying
until `selftest.py --anchors` says so. This reads the mutations the way
`selftest.py` does (each file of `tests/mutations` run with a recording
`mutate()`; the top-level `mutate()` statements of `selftest.py` evaluated one by
one, the file itself not run), finds where each `old` text sits now, and prints
for each one that matches:

```
Queue.lua:453  never-offer list matches exact case only
    expect: the never list persists and can be emptied
    in tests/mutations/people.py:57  (judged by runscenarios.py)
```

the file and lines the text covers (`xN` when it occurs N times: the first is the
one replaced), the label, the `expect`, and the file and line of the `mutate()`
call, which is where to edit. `FILE:NAME` is a Lua function (`function NAME(`,
`local function NAME(`, `NAME = function(`) or a Python `def`/`class`, from its
first line to its closing `end` or the next line indented no deeper (a Lua
function that closes on its own line is that one line); one section
is printed for each definition of the name. `FILE` is relative to the
repository or absolute, in the disk's case or not (`queue.lua` finds
`Queue.lua`'s mutations). Exit 0 whenever it lists.

`--check-after` is `python tests/selftest.py --anchors` with only the gone ones
printed (`ANCHOR GONE: label (file, mutation file:line)` and its `expect`), in
about a second and exit 1 if there is one, or if a file of `tests/mutations`
does not run (a typo in a new one): the mutations after the failing line are
never checked then, and `selftest.py --anchors` stops with a traceback on it
too. Re-aim a gone mutation at the new
code so it applies the same fault; never delete it, and never leave it for the
full selftest to find.

## clients_watch.py

Have the five clients moved on from the interface numbers in the tocs?

```
python tools/clients_watch.py
python tools/clients_watch.py --strict-builds
```

A client patched to a new interface number shows the addon as out of date to
every player on it until its toc says the new number. This reads, with `gh api`
(GET only; needs `gh` installed and logged in; prints no token):

- the repository: the number in `tools/maketocs.py` `FLAVOURS`, in `Manners.toc`'s
  `## Interface:` line, in each generated `Manners_<Flavour>.toc` and in
  `tests/mockapi.lua`'s `Mock.FLAVOURS`, and the build `.claude/docs/data-sources.md`
  cites for the data ("The builds cited in the code"); they must agree, and one line names the
  odd one out if they do not;
- upstream, per client: `version.txt` on that client's branch of
  `Gethe/wow-ui-source` (`forever`, `classic_era`, `classic_anniversary`,
  `classic`, `live`), `X.Y.Z.build`. The interface is `X*10000 + Y*100 + Z`
  (16001, 11509, 20506, 50504, 120100 today; Blizzard's own tocs there carry no
  `## Interface:` line to read). `Ketho/BlizzardInterfaceResources` states it too,
  as the fourth value of the `GetBuildInfo() => ...` line in each branch's
  README; its dump can trail `version.txt` by weeks and is shown beside it;
- every other branch of `Gethe/wow-ui-source` that has a `version.txt` (`ptr`,
  `ptr2`, `beta`, `classic_ptr`, `classic_beta`, `classic_era_ptr`,
  `classic_titan`...), with the interface it implies and whether that is newer than
  the toc of the client it belongs to (matched by the first digits of the number).

```
client           toc          repo  repo build     upstream      branch                iface   Ketho  status
WoW Forever      Camelot     16001  1.60.1.70532   1.60.1.70532  forever               16001   16001  ok
Classic Era      Vanilla     11509  1.15.9.70576   1.15.9.70576  classic_era           11509   11509  ok
...
  ptr2               12.1.5.70077   interface 120105  Ketho 120105  NEWER than Manners_Mainline.toc (120100)
```

`ok` means the interface and exact-data build agree. `newer build (+N)` means upstream is a later
build of the same version: the spell data in `Buffs.lua` was read from the older
one, which is not a toc matter. `--strict-builds` turns that into a failed
check so the nightly audit cannot silently keep old data. `DRIFT` means the number differs: change
`tools/maketocs.py` `FLAVOURS` and `Manners.toc`'s Interface line, run
`python tools/maketocs.py`, and put the new number in `RELEASING.md`'s table, the
mock and `CLAUDE.md`'s client table. Exit 0 when no client has drifted, 1 when one
has or when the repository disagrees with itself about a client's number (the
"repo disagrees" note on its row, repeated below the table), 2 when upstream
could not be read or `gh` is not installed (a call dropped by the network is made
once more). The test branches are information: `ptr2` with a number above the
toc's is the one to prepare for.

## release.py

RELEASING.md's "Each release", run in order, waiting where it says to wait.

```
python tools/release.py 1.7.4 --dry-run    # every check, then the exact list of commands; changes nothing
python tools/release.py 1.7.4
python tools/release.py 1.8.0-beta.1 --coauthor "Claude Opus 5.5 <noreply@anthropic.com>"
```

Before it: write the notes under `## Unreleased` at the top of `CHANGELOG.md`.
The full mutation selftest runs on GitHub (`selftest.yml`, sixteen parts, nightly,
on every push to master, and on demand for a branch: `gh workflow run
selftest.yml --ref <branch>`); the preflight reads its newest green run of a
commit this one holds (master's, or a branch's proven before it was merged)
and runs here only `tests/selftest.py --changed <that commit>`, or nothing
when that run was of this very commit. It stops when no such run exists (`gh
workflow run selftest.yml` starts one). `--skip-selftest` is for a full run
made by hand instead. Before any of it, the author's five minutes in the game:
`RELEASE-CHECK.md`.

Preflight, read-only; nothing changes unless every check passes:

- the version is `X.Y.Z`, `X.Y.Z-alpha.N` or `X.Y.Z-beta.N` (what
  `tests/setversion.py` takes) and newer than `Manners.toc`'s;
- `CHANGELOG.md`'s top section is `## Unreleased`, with notes under it;
- `gh` is installed and logged in;
- on master, with a clean tree: nothing modified and nothing untracked;
- origin's master is already in this branch (`git ls-remote`, no fetch);
- the tag `vX.Y.Z` exists neither here nor on origin;
- CI (`ci.yml`) passed on this commit, waited for while it runs; only a commit
  CI has not passed (unpushed or red) runs `python tools/check.py --release`
  here instead (its lines shown as it runs; about ten minutes). It was
  `--anchors` alone: a release of unpushed work was then checked by nothing
  but the anchors.

A check that fails names the command that shows it alone. `--dry-run` ends
with the exact list: every command the preflight ran (the `gh` reads, and
`check.py --release` or `selftest.py --changed <commit>` when it had to run
them) and every command a real run would run after it.

After the version commit it waits for CI on it, except when that commit changes
nothing but the version since a commit CI passed: then it tags at once. Pushing
the work before asking for a release is what makes both skips apply.

Then, stopping at the first thing that fails:

1. `python tests/setversion.py X.Y.Z`, then `python tests/validate.py`;
2. `git commit -a -m "Manners X.Y.Z"`, with `-m "Co-Authored-By: ..."` when
   `--coauthor` or the `MANNERS_COAUTHOR` environment variable gives one (the
   whole line, or just the name and address);
3. `git push origin master`;
4. waits for `ci.yml`'s run of that commit (`gh run watch --exit-status`);
5. `git tag -a vX.Y.Z -m "Manners X.Y.Z"`;
6. `git push origin vX.Y.Z`;
7. waits for `release.yml`'s run of the tag;
8. prints, from that run's log (`gh run view --log`, where the secrets are
   masked), which destinations were configured, the packager's
   `Game version:` line, and what each upload answered:

```
    CurseForge: id 1705364, token set
    Wago: id rNkgzlNa, token set
    warning: WoWInterface: no token and no X-WoWI-ID -- skipped
    Build type: multi-version non-alpha non-debug
    Game version: 12.1.0, 5.5.4, 2.5.6, 1.60.1, 1.15.9
    ...
    Uploading Manners-v1.7.3.zip (12.1.0,5.5.4,2.5.6,1.60.1,1.15.9 release) to https://wow.curseforge.com/projects/1705364 -> Success!
    Uploading Manners-v1.7.3.zip (12.1.0,5.5.4,2.5.6,1.60.1,1.15.9 release) to https://addons.wago.io/addons/rNkgzlNa -> Success!
    Creating GitHub release: https://github.com/fpsacha/Manners/releases/tag/v1.7.3
```

The `Game version:` line should name all five clients; see RELEASING.md's
"Game version" for what to do on the file page when it does not. A release run
that stopped before the packager (in its test job, say) has none of the
packager's lines, and the tool says so: the log has no `Package and publish`
step, so nothing was uploaded.

`gh run watch` redraws its table every few seconds, so its output goes to
`%TEMP%/manners-release-watch-<run>.txt` and the tool prints one line a
minute; on a red run it prints the end of that file, each job and step that
did not pass (`failed: images / The listing images still draw from the addon`)
and how to read its log (`gh run view <run> --log-failed`). CI's run is the
whole of `ci.yml`, so a red `images` job stops a release as a red `tests` job
does.

When it stops, it says where that leaves the release and what to do next. It
never deletes a tag or undoes a commit: a red CI run leaves master pushed and
nothing tagged -- fix, commit, push, and run it again with the same version,
which now finds the top section already named `X.Y.Z` (that counts as the
notes), sets nothing new, has nothing to commit, and goes on from the wait. A
red release build prints RELEASING.md's two commands for taking the tag off,
for you to run if nothing was uploaded.

`--dry-run` makes every preflight check -- all of them, rather than stopping at
the first -- prints each step's commands as `would run: ...`, changes nothing
(no file, commit, push or tag; `git status` stays clean), and exits 1 if a
real run would stop at a check.

## locale_todo.py

What every language still lacks, as files ready for a translator.

```
python tools/locale_todo.py               # into %TEMP%/manners-locale-todo/<checkout>
python tools/locale_todo.py --out todo
```

For each locale (`Locales/<code>.lua`, and any language `build_locale.py`
knows that has no file yet) it writes `DIR/<code>.todo.json`: a JSON object
of every English key the code asks for (`locale_keys.py`) that the locale does
not translate, each mapped to `""`, in the order the keys first appear in the
code. A translation set to an empty string counts as missing. A locale with
nothing missing gets no file, and one left from an earlier run is removed, so
the folder always says what is left. It prints one line per locale with its
count, and the total:

```
4232 strings to translate; writing to C:\...\Temp\manners-locale-todo\71b3f5e0
  deDE     16 missing -> deDE.todo.json
  ...
128 missing in all, across 8 of 8 locales
```

Fill in the values -- a translator writes the language, never Lua -- and give
the file to `locale_add.py`. The `{name}`, `%s` and `|cff...|r` in a key have
to come through unchanged, as `check_translation.py` requires.

## locale_add.py

Merges translations into `Locales/<code>.lua` without losing a line.

```
python tools/locale_add.py deDE todo/deDE.todo.json [more.json ...]
```

Each file maps English keys to their translation; later files win where two
translate the same key. A value left empty is skipped: it never takes the
place of a translation, whether an earlier file gives one or the locale has
one, so a todo file translated in part can be given as it is, in any order
with other files, and the keys no file translates are counted (`left empty`).
A file that cannot be read or is not a JSON object is named, with why, and
nothing is written. In order, and if any step objects the files are left as
they were:

1. the current file is read back as the game reads it
   (`locale_keys.load_locale`);
2. the new translations go through `check_translation.py`'s check -- a key the
   code does not ask for, a value that is not a string, or a `%s`, `{token}` or
   `|escape` that differs from the English stops it, with each one listed under
   the file it came from;
3. old and new are merged, the new winning, and the file is rebuilt by
   `build_locale.py` (so the escaping is done there, once);
4. every line of the old file has to be in the new one, except the lines of the
   keys it changed. A rebuild drops a translation the code no longer asks for,
   a comment written by hand and a line escaped some other way; if it would,
   the old file and `Locales/Locales.xml` are put back and the lines are listed,
   to be dealt with by hand;
5. the new file is read back and has to hold exactly what was merged.

```
deDE: 16 added, 0 changed, 0 already so; 4232 of 4232 keys translated
```

The count after the semicolon is the keys the file now translates against the
keys the code asks for; `still missing` follows when they differ. Run
`tools/check.py` after, as after any change.

## add_phrases.py

Adds In character lines to `Phrases.lua`, pool by pool.

```
python tools/add_phrases.py pools.json
```

`pools.json` is a list of `{"pool": ..., "lines": [...]}`, the pool named by its
path in Phrases.lua's tables:

```json
[
 {"pool": "RACE.dwarf.thanks", "lines": ["Much obliged, {name}. Ale's on me."]},
 {"pool": "CLASS.MONK.offer", "lines": ["...", "...", "..."]},
 {"pool": "SPELL.skyfury", "lines": ["...", "...", "..."]},
 {"pool": "GIFT.skyfury", "lines": ["...", "..."]},
 {"pool": "SAME.EVOKER", "lines": ["...", "...", "..."]}
]
```

`RACE.<family>.<kind>`, `CLASS.<CLASS>.<kind>`, `SPELL.<key>`, `GIFT.<key>`
and `SAME.<CLASS>` (and `RACE.<family>.outsider.<moment>` for a people with a
city in `RP.HOME`) are the shapes it creates. Any other pool that exists
already -- `TRADE`, `KIN`, `FACTION.Horde.offer`, `GENERAL.thanks`,
`PLACE.city`, `TARGET.MAGE`, `ONTO.intellect.ROGUE` -- can be added to;
`RP.LEGACY` never is.

A pool that exists gets the lines after its last one, so its first lines, the
phrase box's examples, stay first. One that does not is made at the end of the
table it belongs in, a new class's table with it, and needs as many lines as
`tests/scenarios/rp.lua` asks: `RP.SPREAD` (three) for most, two for a `GIFT`
pool or a people's outsider lines. Its name is checked the way rp.lua checks
where lines are filed: a family `RP.FAMILY` maps a race to, a class token, the
key of a buff some client's set in `Buffs.lua` gives to others (or, for
`GIFT`, a favour in `FAVOUR_KEY`), and a kind the picking reads. City and
outsider lines, in a new pool or an old one, are taken only for a people
`RP.HOME` gives a city, as the comment above `RP.RACE` says: a city's lines are
said only there, and the picking adds outsider lines for anybody who is not
kin and not at home -- for a people with no home, everybody, everywhere, which
rp.lua catches as a dwarf thanking in lines that are not a dwarf's thanks.

A file of pools that cannot be read or is not JSON is named, with why, and
nothing is written.

Every line is checked by rp.lua's rules before anything is written, and if any
breaks one, nothing is, and each is listed with its reason:

- over 85 bytes once `{name}` is "Bartholomewz" and `{buff}` and `{gift}` are
  "Power Word: Fortitude";
- `|`, `[`, `]`, a newline or another control character, a leading `/`, or
  nothing at all (not safe in a macro);
- a token other than `{name}`, `{buff}` and `{gift}`, or `{gift}` outside
  `TRADE` and `GIFT`, the only pools it is filled in;
- the word "buff" outside a token;
- the same as a line already in the file (outside `RP.LEGACY`) or another new
  line -- or the same letters, once tokens, spaces and punctuation are out and
  case is ignored.

Quotes and backslashes are escaped, and each line is written `L["..."],`. The
file is not searched for fixed anchors: its comments and strings are masked,
the `RP.<NAME> = { ... }` tables are walked brace by brace, and each nested
table is known by its key. The result is read back -- every new line in its
pool -- and compiled with Lua 5.1 before it is written.

Every new line is a new translation key, so afterwards `tests/validate.py`
reports it `MISSING` in every locale, and a new pool fails rp.lua's "every
language keeps a line for every moment" until its lines are translated. Start
to finish:

```
python tools/add_phrases.py pools.json
python tools/locale_todo.py --out todo
    (translate todo/<code>.todo.json, one per language)
python tools/locale_add.py deDE todo/deDE.todo.json      # and each other language
python tests/runscenarios.py --file rp.lua
python tools/check.py
```

What rp.lua checks and this cannot is left to it: a class that gives buffs
needs all four kinds, thanks, asked, offer and group.

## read_report.py

Reads a Manners full check-up (the report the in-game *Report a bug* window
makes, `Options/BugReport.lua`) the way a triager needs it.

```
python tools/read_report.py 41            # GitHub issue 41 (runs gh issue view)
python tools/read_report.py report.txt    # a saved report
python tools/read_report.py -             # a report on stdin
python tools/read_report.py --selftest    # on tests/fixtures/report-sample.txt
```

It prints the version, the client line and the class, the category and the
player's words, the errors grouped by where they came from with a count, the
self-test's FAIL and WARN lines, the settings that differ from the defaults (the
`MNR1:` string split on `;`), the five trail lines before and after each Mark
this moment, and the last three fight summaries. `--selftest` asserts every part
of that on a hand-written sample with every section, two marks and two errors,
and exits 1 on a miss; `check.py --quick` and `--release` run it. Standard
library only.

## make_whatsnew.py

Writes `WhatsNew.lua`, the notes behind the *What's new* fold at the foot of
Start here, from the first four `## ` sections of `CHANGELOG.md` that hold an
entry: per release its version, its date, each `###` title, and each entry as
its bold lead and first sentence in the game's colour codes. A release's date
is the line in italics under its heading (`*14 November 2026*`), else the date
of its tag, so run it in a clone that has the tags. `--check` exits 1 when the
file is not current. Run it after any change to the top of the changelog
(`tests/scenarios/whatsnew.lua` goes red otherwise, and also when the newest
release has no date line or does not start with `### Highlights`); setting the
version changes nothing in it: a release the changelog still calls Unreleased
is named by `ns.BUILD` when the fold is drawn. Standard library only.

## maketocs.py

Writes one flavour toc from each source in `MANNERS.toc` and `MODULES` for
every entry in `FLAVOURS`. The core makes five `Manners_<Flavour>.toc` files:
`Manners_Camelot.toc` (WoW Forever), `Manners_Vanilla.toc` (Classic Era),
`Manners_TBC.toc` (Burning Crusade Anniversary), `Manners_Mists.toc` (Mists
Classic) and `Manners_Mainline.toc` (retail). Each optional folder gets the
same five beside its own source toc; `Modules/Combat/Manners_Combat.toc`, for
example, writes `Manners_Combat_Camelot.toc` through `..._Mainline.toc`.

Its `STAGED` table is the step before shipping, empty while every client
ships: a flavour listed there is written to `tools/tocs/`, kept current and
checked like the shipped ones, and goes nowhere. Not beside `Manners.toc`,
because the BigWigs packager reads every `Manners_<Flavour>.toc` in the
checkout's top folder -- whatever `.pkgmeta` leaves out of the zip -- and tags
the upload with that client's game version; `tools/` is ignored by `.pkgmeta`,
and the packager never looks in it. To try a staged client, copy its file next
to `Manners.toc` in your own `Interface/AddOns/Manners`. `tests/validate.py`
fails if a toc in the top folder is not in `FLAVOURS`, or if `.pkgmeta` stops
ignoring the staging folder.

```
python tools/maketocs.py           # write them
python tools/maketocs.py --check   # say whether they are up to date
```

Needs nothing but the standard library, unlike the image tools below.

Each source toc is the only one anybody edits, and the core source stays in
the tree as the fallback for a client that does not honour a suffixed name.
The generated copies differ from their source in exactly one line — the
interface number — which is why
they are generated: hand-maintained copies of the same file list drift, and a
toc that has lost a line from its file list produces an addon that loads four
files instead of five, defines nothing, says nothing, and looks precisely like
not having been installed.

`tests/validate.py` re-runs the render in memory and fails if what is on disk
differs, so a hand edit to a generated file cannot survive a test run unnoticed.
`tests/setversion.py` writes the version into every source toc and then
re-runs this, which is what keeps them all agreeing.

## Running the image tools

`make-icon.py` needs [Pillow](https://pypi.org/project/Pillow/).
`make-screenshots.py` draws with the renderers below, so it needs what they
need -- lupa, Pillow and numpy -- and a face with Chinese in it for the
Chinese panel: Microsoft YaHei on Windows, `fonts-noto-cjk` on Linux. The
renderers (`render_prompt.py`, `render_ledger.py`, `render_options.py`) need
lupa, Pillow and numpy and nothing else.

```
python -m pip install Pillow numpy lupa
python tools/make-screenshots.py
python tools/make-icon.py
```

Output lands in `.github/media/`. Both are deterministic: running them without
changing anything rewrites the same bytes, so `git status` staying clean is the
check that nothing drifted.

## make-screenshots.py

The listing images for CurseForge, Wago and the README, in the gallery's order
(`.github/gallery.md`; `.github/media/UPLOAD.md` is the checklist for uploading
them at a release). The stills are 1280 wide, the animated ones 800:

| File | Shows |
|---|---|
| `manners-prompt.png` | the moment your buff lands: the confirmed prompt 0.20 s in, rings off the icon and the wave crossing the panel |
| `manners-moment.png` | film strips of one favour in Glass, four frames each (0.05, 0.15, 0.30, 0.60 s): they buffed you, your buff lands, the game refused it |
| `manners-reasons.png` | the five reasons somebody is offered, each in its colour, in the order they rank |
| `manners-more.png` | the newer kinds of entry, a prompt each: a priest's resurrection for a dead party member, a druid's cure for a poisoned one, water asked of a mage in /say, a warrior's ask of a priest beside him |
| `manners-list.png` | the prompt with the next four under it, the cursor on the second name: its wash lit and its tooltip up, and what each click does |
| `manners-tooltip.png` | the prompt twice with its tooltip above it: Short, the default, and the Full one with Shift held; the setting's choices and places named from the options model |
| `manners-actionbar.png` | the prompt (Arcane) with a key on its chip, a row of the game's action bar slots with the Manners macro on one -- the spell the prompt would cast, part way through a cooldown -- and the prompt with a controller button's glyph on its chip |
| `manners-yourself.png` | three prompts for "You": a mage's armor, a rogue's poison for the main hand, a mage's own Arcane Intellect |
| `manners-options.png` | the options window on Start here in the Simple view, for a mage with a key bound, with a ring on the Simple view switch and on Move |
| `manners-options-wide.png` | the window dragged to 1236 x 720 on Who to buff for a paladin, at the game's own size: the page in two columns |
| `manners-looks.png` | the same favour in each of the nineteen looks, named: Glass, the default, larger at the top, the other eighteen in six rows of three |
| `manners-look-stormcaller.gif`, `manners-look-lightbringer.gif` | a buff landing in a look (`FILMS`): the favour waiting, held, then the landing every 0.04 s to 0.80 s, the last frame held; loops |
| `manners-ledger.png` | the favour ledger with a day of ordinary play in it |
| `manners-languages.png` | the prompt and its list in German, French and Simplified Chinese |
| `manners-palette.png` | the standard reason colours beside the colour-blind set |

`--only looks,options` (words out of the file names; `gif` for the animated
ones) builds and draws only those, for a look at one picture while working on
it; everything, strictly, is about two and a half minutes.

These are **renders of the addon, not captures from the game**, and nothing
about the prompt, the ledger or the options window is drawn in this script. It
adds listing states to the lists in `render_prompt.lua`, `render_ledger.lua` and
`render_options.lua` at run time, which put the addon into each scene through its
own entry points (a debt, a line in /say, a party token, the ledger's Received and
Settled, the buff order's own move, the row's own `OnEnter`), draws them with
`render_prompt.py`, `render_ledger.py` and `render_options.py`, and lays the
result over a painted dusk. When the addon's look changes, re-run this and commit
the images.

Four things are its own. The spell icons are the game's own where `tools/icons`
keeps them and painted emblems elsewhere, rather than the renderers' initials
(Arcane Intellect's initials read as "AI"), the page icons of the options
window's sidebar likewise, and the backdrop and captions are painted here. And
five things are laid over the addon's drawing from what it said and where it put
things: the tooltip's box (its words and colours are what the addon handed
`GameTooltip`, recorded as it called `AddLine`; it stands over the prompt's
button, as `PlaceTooltip` puts it), a mouse pointer, the gold rings and numbers
on the options window, placed from the frame tree, a row of the game's action bar
slots (the Manners slot's icon is the prompt's own, the spell a press would
cast), and a controller button's glyph where the prompt's key chip holds the
client's inline atlas for it, which the renderer has no art for.

`--strict` writes nothing if any picture would show something other than what
it claims:

- a state the addon cannot build, or one that raised a guarded error;
- the wrong person or the wrong reason on top of the prompt;
- a list that is not the five people, reasons and buffs the list picture names,
  a name under the cursor the tooltip is not about, a tooltip that no longer says
  what each click does, or a name that is not lit;
- a resurrection, a cure, a courtesy or an ask that is not that kind of entry
  (`ShotKind`: a resurrection and a cure are both "group" to the queue, so the
  reason alone would pass a plain buff under either caption);
- an options window that fails `render_options.py --check` (text cut, rows
  overlapping, a control off the window, contrast under 4.5:1, a glyph the face
  lacks), that is not on the page its picture names, lacks the Simple view
  switch, is not in two columns where the picture says so, whose header reads
  Stop preview or lacks Move;
- an animated picture whose frames are mostly alike, drawn in another look
  than it names, or still saying "buffed you" after the press;
- a ledger row the queue disagrees with -- a buff given to a class it would
  never offer one to, or a favour called beyond anything you cast when it is
  not;
- a prompt tooltip that no longer says what its caption claims (the Short one
  its hint, the Full one what the clicks do), a setting whose choices are not
  the four the caption names, a key chip that does not read the bound key or
  hold the controller button's glyph, or a bar slot whose icon is not one
  `tools/icons` keeps;
- a line the client would cut with an ellipsis (one exception: a ledger
  row's line, which the row is built to let the client cut and whose
  tooltip has it whole, is refused cut only in the face the published pictures
  are drawn in, Candara; in CI's wider DejaVu it is printed as a note);
- a translated line still in English;
- a character the face would draw as a box, or no TrueType face at all.

Without `--strict` the same problems are printed and the images are written
anyway, so a local run still shows what went wrong. CI runs it strictly, and
shows it refusing an addon whose German was emptied.

Every player name in the output is invented. Real names from a live session
ended up in an earlier draft; they belong to real people and were scrubbed.
Keep it that way.

## render_prompt.py

Draws the prompt the way the addon builds it, with no game running. It loads
the addon on the mock client from `tests/`, puts the prompt into each of the
states listed in `render_prompt.lua` (somebody who buffed you, a refused buff,
held in combat, each look and accent mode, two scales, and more), and draws
what the frames were told: anchors, sizes, colours, gradients, blend modes,
masks, text, and where each animation is in its run. The frame tree comes from
`tests/frametree.lua`, which records every frame, texture, font string,
animation group and cooldown the addon makes.

```
python tools/render_prompt.py --out renders          # every state, plus sheet.png
python tools/render_prompt.py --states owed,refused  # just those
python tools/render_prompt.py --addon ../old --out before   # an older build
python tools/render_prompt.py --locale deDE --out de         # as a German client
python tools/render_prompt.py --style arcane --key F --out arcane   # every state in a look
python tools/render_prompt.py --name "Elowen Thistledown" --states counted --key F   # a name the length players have, with the count and a key up
python tools/render_prompt.py --compare before after compare.png
python tools/render_prompt.py --states success --at 0.2         # 0.2 s into the animation
python tools/render_prompt.py --states success --strip 0.05,0.15,0.3,0.5  # a film strip of it
python tools/render_prompt.py --size large                      # 320 x 58, 17 pt, icon 40
python tools/render_prompt.py --size extreme                    # 220 x 48, 17 pt, icon 40
python tools/render_prompt.py --size 160x32x13x24              # any WIDTHxHEIGHTxFONTxICON
```

`--at SECONDS` takes every picture that far into its animation instead of
at the state's own time, `--strip T1,T2,...` draws one picture per time side by
side (how an effect moves, which a single still of it cannot say), and
`--size large` is the top of the usual range, `extreme` the narrowest prompt
that holds the biggest icon (little room for light round it) and `tiny` an icon
of 16; four numbers, `160x32x13x24`, are a width, a height, a font size and an
icon size of your own (a tile shows 420 x 200 units, so a height over about 72 is
cut off at the top). A line a look sets in the game's narrow face
(`Fonts\ARIALN.TTF`) is drawn and measured in Arial Narrow where the machine has it,
and one set in its display serif (`Fonts\MORPHEUS.TTF`, the Leather look's names) in a
bold serif, which is nothing like its letters; a texture whose coordinates run past 1
(a repeated tile, loaded with the wrap mode `REPEAT`) is drawn tiled.

`--style` draws every state in that look (a state that names its own look,
such as `framed`, keeps it), and `--key` binds that key to the prompt first,
which the looks that show the key on the panel need. The `arcane-*` states
draw Arcane as a player who picks it sees it, with a key bound and the
favour's clock part-run. Each picture is taken `at` seconds after its state
settles, with the one-shot animations that have run out by then finished the
way the client finishes them, so a fight's dim is drawn as dim as it is.

The built-in looks' motion is drawn from the same frames: `entrance` and
`entrance-stranger` take the prompt down and bring it back, so the two rules of
light drawing out from the icon (`Rule`) are the last thing done, and
`--states success,refused --strip 0.05,0.12,0.25,0.40` is the film of a landing
(the edge light, the wave from the icon's right edge, `Shock`) and of a refusal
(the crack along the bottom band, `Crack`, the top rule sputtering, the icon
grey); a favour's glint (`Glint`) runs the same two rules. Every one of them
is a region of the prompt's art that `Prompt:Regions()` hands to the tests.
The renderer understates additive light by design, so a flourish drawn ADD
looks fainter here than it will in the game: its strength is read from the numbers
the scenarios hold (an edge light never over 0.40), not judged by eye.

`--locale` loads the addon as a client in that language (the mock's
`Mock.locale`), which is how a German or French line that runs off the panel
is found without the game. The addon measures its lines to fit them, and the
renderer answers those measurements with the font it draws in, so a line the
addon shrank to fit is drawn fitting. A state can ask for a bright world
behind it (`backdrop = "bright"` in `render_prompt.lua`) where dusk would flatter
the text, and a view lifted (`lift`) when something tall hangs over the panel.
Each picture is taken `at` seconds after the state's last step: the mock clock
is moved there and every one-shot animation that has finished by then is
finished, so a fade that ended shows what it left, not its last frame.

`--addon` draws another checkout of the addon with today's renderer, which is
the fair way to put a before and an after side by side. Every texture and
every font the addon ships is read from the tree being drawn (`ADDON`, set by
`load_states`; `draw_from(tree)` for a tool that loads the states itself, as
`render_ledger.py`, `render_options.py` and `make-screenshots.py` do), never
from this script's own checkout: drawn from here, `--addon OTHER` gives the
same bytes as `OTHER`'s own `render_prompt.py` wherever the two scripts and
their mocks agree. (Before 2026-11, the art came from this checkout, so an
older build's Lua was drawn with today's textures: master's Glass came out a
white pane, its Bevel and Gloss files gone.) Needs lupa, Pillow and numpy.

It is not pixel-true. The font is Candara standing in for Friz Quadrata, spell
icons are drawn tiles with the spell's initials, and Blizzard art files are
flat tiles with a note on stdout. It is faithful about layout, colour, text,
size and what is shown or hidden, because all of those are read from the addon
rather than restated here. Where a region is anchored by an edge and a centre
on the same axis, it is drawn from the edge and a note says so: which of the
two the client uses is not settled here.

## render_ledger.py

The same for the favour ledger window (`/manners ledger`), importing
`render_prompt.py`'s drawing code. `render_ledger.lua` fills the ledger through
`Ledger.lua`'s own entry points with days of play -- favours owed, returned and
let go for each reason, gifts to the group and to strangers, a long name, a name
with a realm, enough rows to scroll -- and opens the window on each tab, empty
and switched off too. Every state is drawn in English, German and French, and
the addon measures its text with the renderer's font, so a label sized to its
text is sized to what the picture draws. Strings the window cuts are listed on
stdout.

```
python tools/render_ledger.py --out renders                       # every state, en/de/fr
python tools/render_ledger.py --states all,empty --locales deDE
python tools/render_ledger.py --compare before after compare.png
```

Where a region is hung by an edge and a centre on one axis, this one sizes it
from both points rather than drawing it from the edge. That is the reading
`render_prompt.py` leaves open, and it is not known to be the client's: the
prompt and addons known to work on this client use the pairing without
trouble. It is taken on purpose, so that a ledger string leaning on the
unsettled case shows as out of place; the window hangs every string by two
points on one edge, which lands the same either way.

## render_options.py

The same for the options window, one picture a page, and a check of what it
draws. `render_options.lua` loads the addon as a class in a language, opens the
window on each page with `ns.OpenOptions(pageId)` and draws `ns.OptionsWindow`
(820 x 600) with a margin of screen round it, framed wider if anything of the
window strays off it. The pages come in sidebar order from
`ns.WindowLayout.groups`.

```
python tools/render_options.py --out renders                     # every page, a mage, English
python tools/render_options.py --class PRIEST --locale deDE --pages who,when
python tools/render_options.py --class DRUID --flavour mists       # another client's buffs (KNOWS covers SHAMAN too)
python tools/render_options.py --state combat --state search whisper --pages who
python tools/render_options.py --pages appearance --state look frost --state earlier --state tab all
                                                                 # Look with a look chosen, Earlier art on, a picker tab
python tools/render_options.py --check                           # exit 1 on any fault
python tools/render_options.py --demo                            # prove the drawing and the checks
```

Each class is drawn knowing what `tests/scenarios/window-classes.lua` gives it
for IA 1.11's table (a priest its three buffs, a hunter two aspects, a mage
Arcane Intellect and Frost Armor), and the buffs of its own IA 1.11 lists
under Myself (a priest's Inner Fire, a paladin's Devotion Aura and Righteous
Fury, a hunter's Trueshot Aura, and Track Beasts on the hunter's minimap
tracking list), since the mock on its own knows Arcane Intellect and nothing
else. The client's key bindings page is there (`Settings.OpenToCategory` and
`Settings.KEYBINDINGS_CATEGORY_ID`), so Start here shows Open key bindings, and
the clock answers `date("%H:%M")` in hours and minutes, as a snooze's end is
shown. The Profiles page gets AceDBOptions' own controls, built as the library
builds them, in English, over the mock's database: the mock's stand-in for the
library has only its opening paragraph. Its dropdowns and buttons are the
addon's own since `AutoProfile.lua`, which the renderer gives `GetProfiles`;
`--state switching` draws the page with *Switch profile automatically* on and
a second profile picked for raids.

`--state` puts the window into a state through the addon's own entry points,
and can be given more than once:

| State | How |
|---|---|
| `unlocked` | the prompt unlocked before the window opens |
| `topups` | "Offer a top-up when it runs low" chosen before the window opens, so When to offer shows the ceiling and the raid multiplier under it |
| `snoozed` | `ns.StartSnooze(15)` before it opens |
| `platesoff` | `GetCVar` answers "0" for the game's friendly nameplates (either client's name for them) before it opens, as a fresh install has them: the red notes, the red dot and the strip's line and button |
| `firstrun` | the profile's `firstRun` set to `pending` before it opens, so Quick setup's two questions are asking on Start here |
| `combat` | a fight starts once it is open, in the client's order: `PLAYER_REGEN_DISABLED` to Core and to every frame registered for it while lockdown has not begun, then lockdown and the next frame's timers |
| `order` | a paladin's, priest's or druid's buffs put in an order of the player's own before the window opens, by `ns.MoveBuff` (Wisdom, Spirit or Thorns up a place): Who to buff then shows the Buff order list with Back to Automatic |
| `returning` | a player who has had the window open before, before it opens: the first open of all starts the prompt's preview by itself, which turns the header's Show me the prompt into Stop preview |
| `folds-open` | every folded section in the layout written open in `ns.db.global.window.open`, the window shut and opened again |
| `scrolled` | the page scrolled to its end (`ns.WindowUI.ScrollTo`), for what a long page holds below the first screen |
| `modal` | the footer's "Put these back to default" pressed; on a page without one, `ns.WindowWidgets.Modal` opened with its words |
| `search WORDS` | the words typed into the sidebar's search box (`window.search`, else the topmost edit box in the sidebar), with the 0.15 s wait let run |
| `sub KEY` | the page's sub-division KEY (its first section's key, `who.myself`) chosen as a click on its chip in the bar over the page chooses it |

Before the picture is taken, every shown frame of the window gets a second of
`OnUpdate` with the clock and the timers moving, as the client would give it,
so a fade the window drives itself has finished, and one-shot animations are
settled as in `render_prompt.py`.

On top of what the prompt needs, this draws an edit box's own text (its font,
insets and justification, wrapped when it is multi-line, cut at its box), a
slider's thumb where its value puts it, a scroll frame's child moved by its
scroll and cut at its edges, `SetClipsChildren`, the game's font objects by
name (`GameFontNormal` gold, `GameFontHighlight` white, `GameFontDisable` grey;
12, with `Large` 16 and `Small` 10; each with its one-pixel shadow), alpha
passed down the tree, hidden frames left out, and text that wraps. The client's
own art files are drawn as stand-ins rather than flat tiles: an icon from
`Interface\Icons` as a tile with the initials of its name, a check box's tick,
arrows, plus and minus, the window's size grip (three strokes across the
corner), the close X (a `UIPanelCloseButton` is 24 square), the
loot window's Pass cross and the round portrait mask (white, for its colour),
each seen through its `SetTexCoord`, so a fold's arrow turned to point down
while it is open is drawn pointing down.

The addon is told how its text measures by the same font and the same line
breaking the picture is drawn with: `tests/frametree.lua` answers
`GetStringWidth`, `GetStringHeight` and `GetNumLines` through `FT.measure` and
`FT.wrap`, which this installs, and works out the width a string wraps at from
its anchors as the renderer does. So a row the window laid out to fit is drawn
fitting, and one that does not fit shows. A multi-line edit box grows to hold
its text, as the client's does, so the scroll frame round it has something to
scroll.

Chinese and Korean (`--locale zhCN`, `zhTW`, `koKR`) are drawn and measured in
a face that has their script (Microsoft YaHei, JhengHei, Malgun Gothic, or
Noto Sans CJK), set before anything is measured: Candara has none of it, and a
page measured in boxes is laid out wrong.

`--check` reads the drawn tree of the window for five faults, lists each with
the text it concerns, and exits 1 if there is any (2 if a page could not be
drawn at all):

- **(a) text cut short**: wider than its width with word wrap off; a single
  word wider than its width when it wraps; or more wrapped lines than its
  height or `SetMaxLines` leaves room for.
- **(b) rows overlapping**: in every frame of the window, the strings and
  child frames it holds compared two by two, each child frame by what it shows
  that can collide (its text and its controls, not its backgrounds, and only
  as much of a scroll frame as is inside it). A frame lifted above its
  siblings -- another strata, or a frame level set higher -- is meant to cover
  them (a menu, the search results, the confirm box), so it is left out of its
  parent's comparison, and checked within. A button with nothing of its own to
  draw (no art, no words, no frame inside it) is a place to click laid over
  what is there -- the footer's line has one over the author's name -- and
  collides with nothing.
- **(c) outside**: a control (button, edit box, slider) or a line of text
  outside the window; inside a scroll frame, one cut by its left or right edge
  or lying past the end of the scroll child, where no scrolling reaches it;
  inside a `SetClipsChildren` frame, one not wholly inside it.
- **(d) contrast** under 4.5:1 against what is drawn under the text, worked out
  as in `tests/scenarios/readable-*.lua`. The window is drawn once over a dusky
  world and once over snow, each colour the text carries is laid over each
  pixel under its lines at its alpha, and the ratio below which the worst
  twentieth of those pixels fall is the one held to 4.5. Greyed-out controls
  are held to it too: the game's grey passes on a dark panel.
- **(e) text the picture cannot be trusted for**: a character the face it is
  drawn in does not have (read from the face's own character map, with
  fontTools), or bytes that are not UTF-8. Those would stop the run at the
  first page that had one; instead they are drawn as U+FFFD, the region is
  named, and the run goes on to the next page.

`--demo` does not load the addon. `render_options.lua` builds a window of every
kind of frame the options window may use -- the frame types, font objects,
colour textures, gradients, art, an edit box, a multi-line edit box scrolled in
its own scroll frame, a slider, a number box, a clipping frame, a hidden row
and a faded one -- and draws it three ways: clean, clean with its content
scrolled to the end, and with one fault planted for each check, tagged `[a1]`,
`[b1]` and so on in its text (`[e1]` is Chinese in a Latin face, `[e2]` a
character cut in half). It exits 1 unless the clean ones pass every check
and the faults are found exactly. Run it after changing the renderer or
`tests/frametree.lua`.

Where the client's behaviour is not known for certain, these are the readings
taken, the same in the recorder and the renderer: a scroll child hangs from its
scroll frame's top left whatever it is anchored to, as wide as it is set (else
as the scroll frame) and as tall as it is set; a thumb is 16 along the slider
unless sized, and as thick as the slider; a vertical slider's minimum is at the
top; of `SetFontObject` and `SetTextColor`, the later decides the colour; a
frame moved to a new parent sits one level above it; a single-line edit box
shows its text from the start. A region hung by an edge and a centre on one
axis is drawn from the edge, as `render_prompt.py` draws it, and a note says
so.

## make-glow.py

`Textures/Glow.tga`, `GlowRound.tga`, `Ring.tga`, `RingSq.tga`, `Rule.tga`,
`Glint.tga`, `Shock.tga` and `Crack.tga`, the light the prompt's own looks
(glass, framed, minimal) are drawn with. Like `Manners64.tga` they ship in the
zip. Needs
numpy and Pillow; deterministic, with every number that shapes the art in
`PARAMS` at the top of the script. `--out DIR` writes the same files to DIR
(what `tests/scenarios/hunt35-effects.lua` compares with what ships) and
`--sheet FILE` draws a contact sheet.

`Glow.tga` is light falling off in every direction from its centre (a monotone
curve through the stops in `PARAMS`), and `Prompt/Prompt.lua` cuts it into
eight pieces round a square icon: the quarters are the corners and a line
through the middle is each side, so every join has the same brightness on both
sides of it. `GlowRound.tga` is a ring for the rounded icon; `ring_at` in the
script and `GLOW_RING_AT` in `Prompt/Prompt.lua` say where its rim is and have
to agree. `Ring.tga` and `RingSq.tga` are the thin rings that spread from the
icon when a buff lands (`ring_thin_at` and `RING_AT` agree likewise),
`Rule.tga` the rule of light the entrance draws along each edge, `Glint.tga`
what runs along it when a favour arrives, `Shock.tga` the wave that bursts from
the icon's edge across the panel when a buff lands, and `Crack.tga` the ground
breaking under the words when one is refused.
All are white, with the shape in the alpha, and the prompt colours them. The
glass's own material -- its pane, its light, the bezel round the icon and the
framed look's rim -- is `make_panel_textures.py`'s.

## make_panel_textures.py

`Textures/GlassPane.tga`, `GlassLight.tga`, `IconBezel.tga`,
`IconBezelRound.tga` and `TooltipRim.tga`: what the prompt's own looks are made
of, drawn through `materials.py` at four texels to the unit. `--out DIR` writes
the same files to DIR (what `tests/scenarios/panel-material.lua` compares with
what ships, twice, byte for byte) and `--sheet FILE` draws a contact sheet. One
line per file, `materials.describe`'s (`GlassPane.tga 128x128 cap=0.80 max=0.79
mean=0.74 minfeature=-`).

`GlassPane.tga` is the glass pane itself: a nine-slice (corners the outer
quarter of the file, 32 texels, drawn 8 units square) whose alpha is a rounded
rectangle with a cut edge and whose colour is a grey -- 0.78 in the middle,
0.60 at the edge -- that `Prompt/Panel.lua` tints with the panel colour, one
gradient per piece. `GlassLight.tga` is the light on it, the same nine-slice,
drawn BLEND at 0.9 of the panel's opacity: the pane as a thick slab of cut
glass struck from the upper left, all of it at the edges. The polished cut
(the outer 1.5 units), white, with the light pooled along it at the top-left
corner (about three units round the edge either way, tapered back to the
edge's own light inside the corner cell so the stretched strips never carry
it) and a fill light of 0.24 along the bottom and right, so the pane stays
outlined at scale 0.7 and in a landing; a dark gap a unit wide, so the cut and
the line stay apart at small scales; a refraction line a unit wide 3 units in,
light and tinted the cool white of a glass edge (0.86, 1.00, 0.96: any
greener reads as mint by the gold bezel) along the top and left, falling
away round the slab, and black along the bottom and right, so it darkens the
pane there and adds nothing in the landing's additive copy; and a faint glow
just under the top line, gone 6 units in. The middle cell carries no light,
since the words lie there and the stretch would smear anything drawn in it. `IconBezel.tga` and `IconBezelRound.tga` are the
chamfered metal bezel round the spell icon, grey, tinted by vertex colour with
the reason colour or a neutral metal: the icon fills the middle 96 of 128
texels, so the file is drawn at `iconSize / BEZEL_FRAME` (`ICON_FRAME` here,
`BEZEL_FRAME` in `Prompt/Prompt.lua`, which must agree). `TooltipRim.tga` is
the framed look's rail, grey, a nine-slice of 64 with 16-texel corners drawn 4
units square: a half-round lit from the upper left, a seam along its inner
side, nothing inside. The pane's grey over its middle cell is repeated in
`Prompt/Text.lua` (`PANE_MID`), which judges the text's ink against the pane
as drawn under the words; `tests/scenarios/panel-material.lua` holds every
figure to its twin.

## make_forge_textures.py

The twenty-six files of `Textures/Forge/` (the ember and the molten seam of the forge at rest, the plate in three pieces, the strap,
the bezel and its round twin and mask, the bezel's bloom in its shape -- a
rounded square whose band takes in the corner bolts, and a disc for the round
bezel -- and its hot rim, the slot and its core, the tag, the bead, the
glyphs, the heat, the spark, the steam, the rings), drawn through
`materials.py`: hammered iron under luma 0.55, the plate's mean under 0.32 so
the words read on it, planish cells of 5 units, rivets of 2.2 and bolts of 2
units. The plate's three pieces are lit as one strip so the middle tile wraps
onto itself without a seam; its hammer marks are struck full along the long
edges, by the straps, and calmed by `PLATE_CALM` in the middle rows where the
words stand. The spark's head is 9 of its 16 texels (1.7 units on its 3-unit
frame) with a tail behind it, so it reads at the default size. `--out DIR` writes the same files to DIR (what
`tests/scenarios/look-forge.lua` compares with what ships, twice, byte for
byte), `--sheet FILE` draws a contact sheet and `--reach` prints the ring
files' peak and reach. The figures `Looks/Forge.lua` must agree with
(`ICON_FRAME`, `DESIGN_H`, `STRAP_TILE`, `STRAP_H`, `RIVET`, `SLOT_W`,
`SLOT_H_MAX`, `RING_AT`, `TAG_CAPS`, `SPARK_CEIL`, `GLOW_SCALE`, `MASK_FILL`) sit at the top
of the script and `look-forge.lua` holds each to its twin.

## make_archmage_textures.py

The nineteen files of `Textures/Archmage/` (the crystal in three pieces, the
hexagonal setting, the two charge facets that SetTexCoord flips into six, the
halo, the lightning's four frames in one sheet, the hexagon mask, the ring,
the vein, the spill, the mote, the star, the tag, the bead, the shadow, the
glyphs). The crystal is shaded here (an amethyst ramp under luma 0.55, each
face of the cut in its own tone from the shared light's direction); the wire
and the prongs are electrum, a pale gold lit through `materials.py` under luma
0.66, so a favour's own gold is never one more piece of the metal. Everything
is cut at sixty degrees. `--out DIR` writes the same files to DIR (what
`tests/scenarios/look-archmage.lua` compares with what ships, twice, byte for
byte), `--sheet FILE` draws a contact sheet and `--reach` prints the ring
file's peak and reach. The figures `Looks/Archmage.lua` must agree with
(`ICON_FRAME`, `DESIGN_H`, `CAP_W`, `HEX_OUT`, `GLOW_SCALE`, `TAG_CAPS`,
`MASK_FILL`, `RING_AT`, `BEVEL_END`, `VEIN_H`) sit at the top of the script
and `look-archmage.lua` holds each to its twin.

## make_lightbringer_textures.py

The twenty-two files of `Textures/Lightbringer/` (the plate in three pieces,
the sun's bezel, its sixteen rays in gold and again in white, the nimbus, the
halo, the round mask, the ring, the gem, the inlay, the pillar, the wing, the
glint, the star, the tag, the bead, the shadow, the glyphs, the rim's light).
Silver under luma 0.72 and gold under 0.60, lit through `materials.py`; the
enamel is a royal-blue ramp shaded here. The rays are lit evenly, with no
side, because they turn, and are the same picture every 45 degrees. `--out
DIR` writes the same files to DIR (what `tests/scenarios/look-lightbringer.lua`
compares with what ships, twice, byte for byte), `--sheet FILE` draws a
contact sheet and `--reach` prints the ring file's peak and reach. The figures
`Looks/Lightbringer.lua` must agree with (`ICON_FRAME`, `DESIGN_H`, `CAP_W`,
`RAY_SCALE`, `RAY_TIP`, `GLOW_SCALE`, `TAG_CAPS`, `MASK_FILL`, `RING_AT`,
`GEM_AT`) sit at the top of the script and `look-lightbringer.lua` holds each
to its twin.

`render_prompt.py` draws a texture mirrored when its SetTexCoord runs left
past right or top past bottom (a wing, a facet, a strap end serving both
sides); it used to draw such a piece unmirrored. It reads the eight-number
SetTexCoord where it is a quarter turn of a piece (`Looks/Flow.lua` lays one
strip along a box's four sides with it), and writes every Flow as it stands
at the picture's moment (`Flow.TickAll`), since the mock runs no OnUpdate.
It draws a Rotation animation too: the texture the group is on, turned as
far as the picture's moment has it, about the animation's origin (a point of
the region and an offset; `tests/frametree.lua` records the degrees), which
is how Fel's runes go round their circle and Lightbringer's sun turns in a
GIF. `render_prompt.TURNS = False` leaves turns undrawn, and
`make_look_previews.py` sets it: a card is a still.

## make_fel_textures.py

The twenty-eight files of `Textures/Fel/` (the slab in three pieces, the
right one twice the slab's height for its horns; the fire behind the cracks;
the fire along the foot, a sheet of sixteen frames; the gout, another; the
summoning circle's disc, its eight runes, its drawn lines, the bloom, the
band; one horn; the soul shard and its light; the vein, the bolt, the ember,
the smoke, the star, the round mask, the ring, the tag, the bead, the
shadow, the glyphs, the rim's light, the shard struck). Felsteel under luma
0.42 and horn under 0.52, lit through `materials.py` and a second time from
below in fel green (`underlit`); the horns are figures (`figures.py`, cut
with `facet`, ringed with `line`). The slab's cracks are holes in its alpha,
for the scrolled fire under it. Both sheets are drawn by `tongues()`: columns
of flame whose heights drift round a loop, read further sideways the higher
they climb, over noise that rises a whole number of its periods in the
loop, so the last frame leads back to the first and every frame tiles along
its length (`tile_noise`). Needs scipy as well as numpy and Pillow. `--out
DIR` writes the same files to DIR (what `tests/scenarios/look-fel.lua`
compares with what ships, twice, byte for byte), `--sheet FILE` draws a
contact sheet and `--reach` prints the ring file's peak and reach. The
figures `Looks/Fel.lua` must agree with (`ICON_FRAME`, `CIRCLE_SCALE`,
`DESIGN_H`, `CAP_W`, `FORK_W`, `FORK_OVER`, `TILE_W`, `SHARD_AT`, `SHARD_H`,
`RUNES`, `RUNE_R`, `RUNE_BOX`, `HORN_X`, `HORN_Y`, `HORN_SIZE`, the two
sheets' `COLS`, `ROWS` and `FRAMES`, `TAG_CAPS`, `MASK_FILL`, `RING_AT`) sit
at the top of the script and `look-fel.lua` holds each to its twin.

## make_wild_textures.py

The thirty-four files of `Textures/Wild/` (the bough in three pieces, the
right one twice the bough's height for its crozier; the wreath; the moonwell
water, the ring it is cut to, the lip and the light over it; one antler; the
moon and its light; a sprig, a leaf, a husk, a petal; the vine, two sheets
of sixteen frames, one for each half of it; the blossom, a sheet of sixteen;
the mote, the wisp, the paw, the bloom,
the inlay, the star, the round mask, the ring, the tag, the list's leaf and
its plank, the shadow, the glyphs, the rim's light, the moon lit). Bark under
luma 0.46, heartwood under 0.23, antler under 0.80 and leaf under 0.60, lit
through `materials.py`; the antlers, the crozier, the sprig and the vine's
stem are limbs (`limb()`: a curve through points with a width at each, laid
with `figures.py`'s `part`), and every leaf is a `blade` cut with `facet`, so
it has a rib and a lit half. The three pieces of the bough are read from one
field that wraps every tile (`pnoise`, `bough()`), so the bark runs on from
the tile into each end. The wreath is two strands whose middle lines swing
either side of one circle and whose heights swing with them, so each passes
over the other in turn. The water tiles both ways. Needs scipy as well as
numpy and Pillow. `--out DIR` writes the same files to DIR (what
`tests/scenarios/look-wild.lua` compares with what ships, twice, byte for
byte), `--sheet FILE` draws a contact sheet and `--reach` prints the ring
file's peak and reach. The figures `Looks/Wild.lua` must agree with
(`ICON_FRAME`, `CIRCLE_SCALE`, `DESIGN_H`, `CAP_W`, `END_W`, `END_OVER`,
`END_ROOT`, `TILE_W`, `MOON_AT`, `MOON_UP`, `MOON_SIZE`, `ANTLER_X`,
`ANTLER_Y`, `ANTLER_SIZE`, the vine's `COLS`, `ROWS`, `FRAMES` and `STEM`, the
blossom's `COLS`, `ROWS` and `FRAMES`, `TAG_CAPS`, `MASK_FILL`, `RING_AT`)
sit at the top of the script and `look-wild.lua` holds each to its twin.

`render_prompt.py` draws a desaturated texture as the game does: the art is
greyed and then takes its vertex colour (Wild's leaves, browned by a
refusal), where it used to grey the tinted product.

## make_frost_textures.py

The thirty-six files of `Textures/Frost/` (the slab of glacial ice in three
pieces, the right one twice the slab's height for its shards; the
six-pointed crystal; the mist, the ring it is cut to, the lip and the light
over it; the rune and its light; an icicle, a flake of snow, a drop, a
shard, a splinter; the rime, two sheets of sixteen frames, one for each
half of it; the hoar laid over the rim; the snowflake, a sheet of sixteen;
the Ice Block and its fractures, Frost Nova's ring, a refusal's crack, the
vein, the star, the round mask, the ring, the tag, the list's crystal and
its plank, the shadow, the glyphs, the rim's light, the rune lit). The ice
is lit through `materials.py` and the crystals are cut from outlines by
`figures.py` (`facet`), so it needs scipy as well as numpy and Pillow. The
mist tiles both ways and the slab's middle along its width. `--out DIR`
writes the same files to DIR (what `tests/scenarios/look-frost.lua`
compares with what ships, twice, byte for byte), `--sheet FILE` draws a
contact sheet and `--reach` prints the ring file's peak and reach. The
figures `Looks/Frost.lua` must agree with (`ICON_FRAME`, `CIRCLE_SCALE`,
`DESIGN_H`, `CAP_W`, `END_W`, `END_OVER`, `END_ROOT`, `TILE_W`, `RUNE_AT`,
`RUNE_SIZE`, the rime's `COLS`, `ROWS`, `FRAMES` and `ROOT`, the
snowflake's `COLS`, `ROWS` and `FRAMES`, `TAG_CAPS`, `MASK_FILL`,
`RING_AT`) sit at the top of the script and `look-frost.lua` holds each to
its twin.

## make_stormcaller_textures.py, make_warchief_textures.py, make_gearworks_textures.py, make_ebon_textures.py

The art of the four looks added in 1.11.25, one script a look, each built as
`make_frost_textures.py` is: lit through `materials.py`, seeded and with no
clock, so two runs write the same bytes, and each look's own scenario file
(`tests/scenarios/look-<key>.lua`) holds the files that ship to a second run
and the figures at the top of the script to their twins in `Looks/<Look>.lua`.
`--out DIR` writes the same files to DIR, `--sheet FILE` draws a contact
sheet, `--reach` prints the ring file's peak and reach (0.773 and 0.914 on
all four, what `kit.RingArt` is told).

| Script | Writes | Needs | Notes |
|---|---|---|---|
| `make_stormcaller_textures.py` | `Textures/Stormcaller/`, 30 files: the slab of stone and its slate, the totem, the four sigils, lava and water for `Flow`, the lightning sheets, two ring files (round and square: the icon follows the round switch) | numpy, Pillow, scipy (`figures.py`) | caps: stone 0.60, the totem 0.82 for its tusks, feather 0.92 |
| `make_warchief_textures.py` | `Textures/Warchief/`, 27 files: the spiked iron slab, the tusks, the crest and its glow, the banner and sparks for `Flow`, the chamfered mask (`Warchief_Mask`) | numpy, Pillow, scipy | `--ground` prints how bright the iron is under the words; caps: iron 0.46, ivory 0.88, hide 0.30 |
| `make_gearworks_textures.py` | `Textures/Gearworks/`, 31 files: the brass housing and its enamel plate, the gauge, its needle and dial, three cogs, steam, the round mask (`Gearworks_Mask`) | numpy, Pillow | |
| `make_ebon_textures.py` | `Textures/Ebon/`, 32 files: the runeblade, the guard and its skull, the eight-sided mask (`Ebon_Mask`), three runes, soulfire and vapour for `Flow` | numpy, Pillow, scipy (`figures.py`) | |

After any of them: `python tools/make_look_previews.py` (the picker's card),
`python tools/make_card_cutouts.py` (the combat prompt's transparent card)
and `python tools/audit_look_contrast.py --looks <key>`.

## make_painted_look.py

A look's painted frame (`Looks/Painted.lua`) from one painting: `art/looks/<key>/`
holds `final-empty.jpg` and `meta.json` (not shipped). The tool keys the slate out
to alpha with no fringe, finds the bar's core in the `stretch` run, scales the bar
so the core is 128 texels, evens the light where an end may be cut back, darkens
the well under the words if it is too light, cuts it into `Left`, `Middle` and
`Right` TGAs under `Textures/Painted/<Key>/` and writes `Looks/PaintedData.lua`
(every number as a share of the core's height). `python tools/make_painted_look.py
<key> [--debug DIR]`, `--all`, `--check`. INTEGRATION.md is the recipe for wiring a
look to it.

## make_neon_card.py

The Neon combat card's texture: `art/looks/neon-card/final.jpg` (not shipped) cut
square round the frame's two red lines with the bloom kept, black kept black (the
game draws it ADD blended), 256 x 256 into `Textures/Cards/Card_neon.tga`. It
prints the inner square's fractions of the texture, which `NEON_INNER` in
`Modules/Combat/MomentsCard.lua` holds. `--check` says whether the file and the
constant are current. Needs Pillow and numpy.

## make_minimal_textures.py

The six files of `Textures/Minimal/`, what Minimal wears
(`Looks/MinimalDress.lua`): the hairline (`Line`), its end tick (`Cap`), its
glow, the cast bar's spark, and the ready check's tick and cross (`Check`,
`Cross`: sheets of eight frames, four by two, played by `Flow`). Nothing in it
is random, so it needs no seed; `--out DIR` and `--sheet FILE` as the others.
Needs numpy and Pillow. `tests/scenarios/look-minimal.lua` holds it.

## make_ribbon_textures.py, make_letter_textures.py, make_leather_textures.py

The three looks redrawn in 1.11.25, with the flags of the other generators
(`--out DIR`, `--sheet FILE`).

- `make_ribbon_textures.py`: 27 files in `Textures/Ribbon/`. Four are 256 x
  256 sheets of 32 frames, the fluttering fork and its trim at each end
  (`Cloth_End`, `Cloth_EndL`, `Trim_End`, `Trim_EndL`); new with the pennant
  are `Ribbon_Wave`, `Ribbon_Burst`, `Ribbon_Arc` and `Ribbon_RailGleam`.
- `make_letter_textures.py`: the torn, folded sheet; new are `Letter_Fold`,
  `Letter_Quill`, `Letter_Flourish` and `Letter_Glint`, and its `measured`
  line prints `paper_solid_rows`, `fold_shade` and `quill_box`, which
  `Looks/Letter.lua` must agree with.
- `make_leather_textures.py`: 32 files in `Textures/Leather/`; new are
  `Leather_Stud`, `Leather_Buckle`, `Leather_FeatherA`, `Leather_FeatherB`,
  `Leather_Brand`, `Leather_Ember` and `Leather_Smoke` (a sheet for `Flow`).
  `Leather_BodyM` stays 128 x 128, the launch check's `REPEAT` tile.

## make_glass_textures.py

The ten files of `Textures/Glass/`, what the default look wears
(`Looks/Glass.lua`): the gryphon of each end and its light alone
(`Glass_GryphonL/R`, `Glass_GryphonLitL/R`: seated, an eagle's head and
foreleg, a ruff of feathers, a lion's haunch and tail, the wing raised in a
fan; each end drawn and lit for itself rather than mirrored; needs scipy), the eye's ember, one tile of the beaded gilt rail, the
caustics (periodic both ways, for scrolling), one tile of the ready border
and its bloom, and the star. The gilt is an antique gold of its own (`GILT`,
luma cap 0.74). `--out DIR` and `--sheet FILE` as the other generators. `EYE`
(the eye's place in the file) and the tile sizes must agree with the Lua.

## figures.py

Figures for the looks: a module, as `materials.py` is. A hero piece (a
gryphon, a wolf's head, a skull) is too much for analytic distance fields, so
a part is an OUTLINE: `curve(points)` runs a smooth closed curve through a
handful of points, `blade(a, b, width, bend)` is a feather, a claw or a leaf,
and `Figure.part(poly, rise, soft, level)` fills it on the supersampled grid
and raises it into relief by blurring it (a pillow: the middle of a wide part
stands higher than a narrow one's, as chased metal does), each part on its
own `level` so a feather over a feather keeps its step.
`Figure.facet(poly, rise, width, level)` lays a part cut rather than rolled:
its surface climbs from its edge at a steady slope for `width` texels, so a
feather or a claw comes to a ridge along its middle and a wide part is a
bevelled plate (the true distance, from scipy, which only this call needs).
`cut` and `line` engrave. `figure.height` and `figure.alpha` then go through
`materials.shade()` like any other height field.

## look_gif.py

A look's animation as a GIF: `python tools/look_gif.py STYLE STATE OUT.gif
[--start --end --step --hold --box --size]`, or `--all STYLE DIR` for the five
moments (a favour arriving, owed, a buff landing, a refusal, at rest). One run
of `render_prompt.py --at T` a frame, four at a time, joined at the frames'
own times. The renderer understates additive light.

## make_window_textures.py

The seven files of `Textures/Window/`, what the options window wears
(`Options/Window/WindowDress.lua`): the gilt moulding (a nine-slice with a
boss on each corner), one tile of the beaded rail, the ground's grain
(periodic both ways) and its vignette, a soft light, a fade and a gilt stud.
`--out DIR` and `--sheet FILE` as the other generators. `FRAME_CORNER` and
`RAIL_TILE` must agree with the Lua.

## materials.py

The lit-material pipeline the texture generators share: a module, not a
generator (`from materials import *` in a `tools/make_*.py`; the script's own
directory is on `sys.path`). It turns a height field -- texture pixels of
relief on the supersampled grid, `SS = 4` -- into painted Warcraft material
with the light baked the same way for every look: a key light from the upper
left (`LIGHT`), a weaker fill from the lower right (`LIGHT2` at `FILL`), a
little sky on faces that look up (`SKY`), ambient occlusion in the hollows (up
to 35 %), grime in the concave (tone down, saturation x 0.70), wear on the
convex where a seeded noise says the metal is handled, micro-noise, and a
Rec.601 luma cap per material. `MATERIALS` holds `gold` (cap 0.60), `iron`
(0.55), `stone` (0.50), `glass` (0.80), `hide` (0.48) and `grey` (1.0, for
art `SetVertexColor` tints), each with its ramp stops, specular weight,
sharpness and tint. Needs numpy and Pillow; deterministic (only
`np.random.default_rng(seed)`, no clock).

The API, every array on the supersampled grid:

- `grid(w, h)`, `sstep`, `cover(d, px)`, `fold(x, y, w, h)` for 9-slices.
- Signed distances, texture pixels, negative inside: `rrect`, `disc`, `ring`,
  `superellipse`; `seg` and `polyline` are unsigned (subtract half a stroke).
- Profiles over a distance: `bevel(d, width, rise)` (rounded shoulders),
  `chamfer(d, width, rise)` (a 45-degree wall), `torus(d, r)`, `dome(d, r)`.
- Stamps: `planish(height, w, h, seed, cell_units, depth, tpu)` (seeded Voronoi
  hammer marks that wrap round the tile both ways, each dish's tilt read from
  its wrapped centre, so a REPEAT tile and a frame's file edge carry no
  cliff), `rivet(height, cx, cy, r_units, tpu)` (a dome and the shadow
  it casts, which goes to `shade(..., shadow=)`), `engrave(height, sdf,
  width_units, depth, tpu)` (a V-groove: a line, which may be 1 unit wide),
  `rope(height, x, y, cx, cy, radius, strands, helix_deg, band_fraction)`
  (half-round strands round a disc's outer band). Every stamp takes `tpu`,
  texels per unit, and raises `ValueError` under `MIN_FEATURE_UNITS` (2.0):
  nothing drawn is smaller than two units on screen. `feature(units)` declares
  a feature a stamp did not measure (an engraved mark's height, say).
- `shade(material, height, alpha, seed, tpu, wear=0.6, grime=1.0, micro=0.025,
  shadow=None)` returns the colour (capped) and the `light`: the specular and
  half the wear's highlight, as a separate array, never in the colour, so a
  grey file tinted by the Lua still carries the reason colour.
  `shade_grey(...)` is the grey ramp. `normals(height, relief)`, `noise`,
  `blur`, `ramp`, `luma`, `capped`, `bleed`, `finish` and `save(path, rgb,
  alpha)` (32-bit uncompressed TGA, power-of-two sides up to 256 or
  `ValueError`; appends to `materials.written`) are what the Toast generator
  had, with the same semantics. `report(path, cap)` reads a file back (max
  and mean luma of the opaque texels, the smallest feature declared while it
  was drawn) and `describe(path, cap)` is the line every generator prints:
  `Swatch_Gold.tga 128x128 cap=0.60 max=0.50 mean=0.32 minfeature=3.0`.
  `sheet(paths, out_png)` draws a contact sheet.

Texel budgets: rails, bevels, bezels and rims 4 texels per unit (a 32-texel
9-slice corner is 8 units); REPEAT body fills and soft glows 2 texels per
unit; never over 256 a side. The ADD rule: a `light` file is drawn BLEND in
`WARM_WHITE` (1.00, 0.94, 0.80) or a cool white at 0.3-0.5 alpha, never ADD at
rest; ADD only in flourishes under 0.6 s.

```
python tools/materials.py --selftest --out DIR              # six swatches and their light
python tools/materials.py --selftest --out DIR --sheet OUT.png
python tools/materials.py --seams                           # the planish across its wrap
```

The self-test draws `Swatch_Gold` (planished, 3-unit cells), `Swatch_Iron` (a
2.2-unit rivet on hammered iron), `Swatch_Glass` (a pane with a 4-unit cut
edge), `Swatch_Stone` (an engraved mark 6 units tall), `Swatch_Hide` (a grain
re-lit) and `Swatch_Grey` (the ramp over a dome), 128 x 128 at 4 texels per
unit, with a `_Light` file each. `tests/scenarios/materials.lua` runs it
twice and holds it to the same bytes, every cap, the two-unit floor and the
file format. `--seams` hammers three probe tiles and prints, per tile, the
height step across the wrap and the largest step inside; the same scenario
file holds the wrap to the inside ones.

`tests/materials_check.lua` is the reader for the shipped files, dofile'd by
each look's own scenario file (`local MC = dofile(dir ..
"/tests/materials_check.lua")`): `MC.readTGA(path)` (32-bit type 2 only),
`MC.capOK(path, cap)` -> ok, max luma over the opaque texels (alpha over
`MC.OPAQUE`, a half), `MC.underText(path)` -> ok, mean luma (at most
`MC.UNDER_TEXT`, 0.32), `MC.isGrey(path)` (r == g == b on every texel),
`MC.pow2(path)`. Each look's scenario file names its own files; nothing is
appended to `materials.lua` for another look.

## audit_look_contrast.py

How well the words on every prompt look read, measured on the pictures. Each
of the nineteen looks (`LOOKS` at the top of the script: a new look adds its
key there) is taken through the moments that change what is behind
its words or what colour they are (`tools/audit_look_contrast.lua`: every
reason at rest in both palettes with a class's colour on the name, somebody
owed at three moments of the lights' run, an outcome that succeeded and one
that was refused, under the cursor, the list shown, a fight), at the default
size and at the ends of the options' sliders (80 x 20 at 6 pt, 500 x 120 at
32 pt). Each moment is drawn twice with `render_prompt.py`: as it is, and
with every line's letters left out (`draw_state`'s `under`: the shadow and
the outline stay). Each line's own colour is held against the ring of pixels
half a unit wide round its letters by the WCAG formula; a shadow on the
letters' own side of the ground (dark under dark ink) counts as letter.

```
python tools/audit_look_contrast.py                 # the table: per look and line, the worst moment
python tools/audit_look_contrast.py --check         # exit 1 when a line is under its floor
python tools/audit_look_contrast.py --looks fel,forge --sizes default
python tools/audit_look_contrast.py --addon TREE    # an older build, with today's tool
python tools/audit_look_contrast.py --worst DIR     # each worst moment as a picture
python tools/audit_look_contrast.py --json OUT.json # every measurement, with the ground's luminance
```

The floors are 4.5:1 for the name, the reason line, a look's tags (the count,
the key) and the list's rows, judged on the 10th percentile of the ring so
one bright mote does not decide it; the lowest pixel is printed beside it.
Minimal is measured over dusk, a bright world and a dark cave. All nineteen
looks at three sizes take about four minutes on two workers (`--jobs`);
`--looks` splits it. A pass is necessary, not sufficient: the stand-in fonts
are bolder than the game's and additive light is drawn dimmer. Needs scipy.
`tests/scenarios/looks-read.lua` holds what a scenario can of the same rule.

## make_look_previews.py

The pictures on the look cards of the options window (`Options/Window/WidgetsTheme.lua`):
`Textures/Previews/Preview_<key>.tga`, one per look in the registry, and
`Looks/Previews.lua`, the generated list of which looks have one. For each look it
loads the addon on the mock client in that style, takes `render_prompt.lua`'s
"owed" state (somebody buffed you), draws it with `render_prompt.py` and cuts a
248 x 62 unit view out to 256 x 64, 32 bit, uncompressed. Needs lupa, numpy and
Pillow; the font is the machine's, so the bytes are the same on one machine only.

```
python tools/make_look_previews.py              # write the pictures and Looks/Previews.lua
python tools/make_look_previews.py --out DIR    # the same files, into DIR
python tools/make_look_previews.py --check      # current? exit 1 and say what is not
```

The pictures are framed on the gallery's slate backdrop. The combat prompt
(Manners: Combat) stands over the world, so it wears `Textures/Cards/Card_<key>[_earlier].tga`
instead: the same picture, same size and layout, made by
`python tools/make_card_cutouts.py` (`--check`: every look has one), which draws
each look over flat black and flat white (`render_prompt.py`'s `black` and `white`
backdrops) and works out each pixel's alpha and colour from the two.

Each picture holds a tile where the look draws the spell icon (the renderer has no game
art), and the card lays the real icon over it, drawn live by the client: no spell art is
in any shipped file. So `Looks/Previews.lua` also says where that is, in
`ns.Looks.previewIcon`: per look the icon region's rectangle (`l`, `t`, `r`, `b`, as
fractions of the 256 x 64 picture from its top left, read from the frame tree: the
prompt's `R.icon`, which every look places and masks for itself), the texcoord `crop` the
look uses, and `round`, with the `mask` file the look cuts its icon with, when that mask
lets under 85 % of its square through (a disc: Toast, Ribbon, Letter; a squircle or a
rounded square is square). `render_prompt.py`'s `draw_state.placed` lets the tool hold
that rectangle to where the tile was actually drawn.

`--check` needs lupa alone and draws nothing: it hashes the frame tree each look ends
up with, where each icon sits in it, every texture outside `Textures/Previews`, this
script and `render_prompt.py`, compares that with the hash in `Looks/Previews.lua`, and
compares the icon data in that file with what the looks give now. `tests/scenarios/theme-picker.lua`
runs it, so a look, a texture or a default that changes turns that scenario red until
the tool is run again; a look added to the registry has a card at once, with the addon's
icon in place of its picture, and gets its picture the same way.

## make_author_seal.py

`Textures/AuthorSeal.tga`, the wax seal shown, with its line under it, to somebody on WoW
Forever who buffs the author's character through the prompt (`Clicks.lua`,
`ns.NoteBuffedAuthor`): a crimson seal with a scalloped rim, a gold ring, the icon's two
arrows in gold, a laurel branch either side and two ribbon tails. No words, so nothing
to translate. Needs Pillow; deterministic. `--check` says whether the file is current.

## make-icon.py

`icon-512.png` (the CurseForge avatar), `icon-64.png`, and `icon-check.png`,
which is just the two sizes side by side so the small one can be judged at the
size it is actually seen.

It also writes `Textures/Manners64.tga`, which lives outside this folder because
it is the one thing these tools make that ships in the zip: the
game cannot load a PNG, and this is the icon in the addon list (`IconTexture` in
`Manners.toc`) and on the minimap button (`ICON` in `Options/Launcher.lua`).

Nothing is drawn here: the icon is a painting, `art/icon/manners-icon.jpg`
(a plate gauntlet tips its lit candle to light the candle in a bare hand; 2048
square, not shipped), and the tool only crops it (`CROP`, chosen at 64 px so the
flame and both hands read) and scales it. `--size N --out PATH` writes one more
square PNG of that crop, such as a 1024 for a site's avatar.

## fonts.py

Resolves a weight to whatever face is installed, preferring the Segoe UI the
images were designed against and falling back through DejaVu and Arial. It says
so on stderr when it falls back, because an image that silently rendered in the
bitmap default would look broken for a reason nobody could guess from looking
at it.

## profile_scan.py

What the scan costs in a crowd. It loads the addon on the mock client from
`tests/` (Lua 5.1, through lupa), stands the player in the worst place there is
— forty nameplates, a forty-player raid, forty buffs on the player, a hundred
favours outstanding, a two-hundred-name never-offer list, a hundred friends —
and reports, per call of `BuildQueue`, `Tick`, the prompt's repaint, the
player's own aura scan and another unit's `UNIT_AURA`: microseconds, and
kilobytes allocated. Then, per tick, how often each client API was asked and
which of the addon's functions ran most often, by file.

```
python tools/profile_scan.py
python tools/profile_scan.py --class PRIEST --owed 5 --friends isfriend
python tools/profile_scan.py --owed 5 --never 0   # what most players stand in
```

The never-offer list is most of what the worst case costs, and most players
have none, so measure `--never 0` as well before claiming a gain for everybody.

The times are the mock's, whose API is Lua where the game's is C, so they are
for comparing two versions of the addon on one machine; the call counts and the
allocations carry over. The crowd itself is in `profile_scan.lua`. To compare
against an older version, `git archive` it into a scratch folder, copy both
`profile_scan` files into its `tools/`, and run it there.

## perf_probe.py

How many protected calls a scan makes, where from, and what they cost. Written
after a player said on CurseForge that the addon (ab)uses `pcall` on busy code
paths, so that the answer is a count rather than an opinion either way.

It loads the addon on the mock client the way the test runners do (Lua 5.1
through lupa, `tests/mockapi.lua`, the files `tests/addonfiles.lua` reads from
`Manners.toc`), with `pcall` and `xpcall` replaced by counting versions before
the first file loads, and stands the player in six places, each in a fresh
Lua state:

- **idle** — alone out in the world, nobody targeted, no nameplates
- **city** — a capital: twenty strangers' nameplates, a target, a mouseover
- **dungeon** — a five-player party between pulls, three mobs' nameplates
- **raid** — forty players, ten nameplates, a ready check running
- **citynever** — the city with a never-offer list of `--never` names (fifty)
  that match nobody there, while the city's passers-by are remembered; the run
  fails if nobody is
- **raidgc** — the raid for a mage who has learned Arcane Brilliance (spells
  1459 and 23028, as `PROBE_KNOWN` would name them) and carries Arcane Powder,
  group casts on for two of a party missing the buff; the run fails if no group
  cast forms

Every scan there describes the same crowd: a favour owed arrives once and is
kept inside its window (and the "Let them go after" grace) for the whole run,
and the first login's twenty-second preview of the prompt is ended before the
warm-up. A favour arriving afresh every scan would replay the prompt's shine
on every repaint, which is not what standing in a city costs.

In each it runs a hundred scans (`addon:Tick`, which ends in the prompt's one
repaint, which builds the queue), then a hundred more with `UNIT_AURA` arriving
between them: two hundred for the other people there — in the raid, its forty
group tokens — and fifty for the player. It reports per scan and per event the
`pcall` count, each one charged to the line that made it
(`debug.getinfo(2, "Sl")`) and again, for a `pcall` made inside `ns.safecall`
or `ns.Guard`, to the line that asked for it; the `ns.safecall` and `ns.Guard`
calls; the client's own functions, by name, called from outside the mock
(`GetRaidRosterInfo` given on its own; `issecretvalue` listed but kept out of
the total, since `ns.plain` asks it of every value); the kilobytes allocated
(collector held off, a full collection first) and kept; and `os.clock` time. A
bench of one `pcall`, `safecall` and `Guard` against a direct call turns the
counts into the most that removing them could save.

And the queue each situation builds, as a fingerprint: per entry, in order, the
name, the buff's key, the reason, whether it was measured in range, and the
party a group cast lands on, taken after the warm-up and again after the
counted run. `--compare` prints any difference from the earlier run's and exits
1 on one, so a change that is meant to cost less and do the same is shown
doing the same.

```
python tools/perf_probe.py                                  # this tree
python tools/perf_probe.py --json before.json --text before.txt
python tools/perf_probe.py --addon ../Manners-1.4.0         # another checkout
python tools/perf_probe.py --compare before.json            # before -> after
python tools/perf_probe.py --situations raid,city --top 40
python tools/perf_probe.py --situations citynever --never 200
PROBE_KNOWN=1459,23028 python tools/perf_probe.py --situations dungeon   # spells known, by id
```

`--addon` runs the probe in this tree against the addon and the mock in that
one, so an old version is measured by `git worktree add` or `git archive` into
a scratch folder and nothing copied. It exits non-zero if any of the addon's
guards caught an error, if raidgc formed no group cast or citynever remembered
nobody, or if the count run and the time run built different queues, since a
situation like that is not the one it claims to be.

The situations are in `perf_world.lua`, which the probe takes from its own
tree (never the measured one's) and the budget scenario below loads too. The
unit API is answered from a table of distinct people there, because the shared
mock names every unit the same stranger and says every unit exists; and the
few client globals the mock lacks and the scan reads are added there, each
listed by the report when read ("read but not in the mock"). Every global it
replaces is kept and put back by `world.restore()`, since a scenario shares
its Lua state with the ones after it.

The times are the mock's, whose API is Lua where the game's is C (its
`issecretvalue` too, so `ns.plain` and `ns.safecall` read high), and are for
comparing two versions on one machine. The counts and allocations are the
addon's own. `profile_scan.py` is the other half: time and client API calls
per function, in one worst crowd.

### The pcall budget

`tests/scenarios/perf-budget.lua` holds a scan to what the protection policy
at the top of `Core.lua`'s secret-safe section leaves standing, on every
client. It stands a mage in the probe's situations through `perf_world.lua`
(idle, city, dungeon, raid, city with a never-offer list, raid with group
casts), runs ten scans to fill the caches and counts fifty, with `pcall` (and
`xpcall`) swapped for a counter around each `addon:Tick`, and counts the
client's own functions the scan calls and the memory it allocates. One
`BUDGET` table holds a ceiling per client and situation for each of the three,
at about measured + 25%, so a hot-path `safecall` put back, a call asked twice
or a table built per person goes red on the client where it happens.
`MANNERS_PERF_REPORT=1 python tests/runscenarios.py --file perf-budget.lua`
prints what each measures. No addon file keeps a copy of `pcall` of its own, or
the counter could not see it; the first scenario there checks that. A count
under three per scan (the Guards alone make three) fails as a counter that is
not counting, and a count over the ceiling fails with the measured figure and
the five lines charged most.

Measured at 1.7.4 (pcalls per scan, a mage): idle about 8, city about 10,
dungeon about 9.5, raid 14 to 16, raid with group casts about 16. A raid scan
on Burning Crusade was 28 before the aura reads were taken together (a buff has
up to eight ranks, each asked of the client on its own); the ids of a buff are
now read under one protected call, and a forty-slot walk of your own auras
under one as well. `tests/mutations/perf.py` puts the PvP flags back on
`safecall` (80 more per raid scan) and `tests/mutations/perf-budget.py` the
proximity ladder's rungs (18 more per city scan), and both are caught. What is
left is the aura reads the client restricts (about half a pcall per city scan
and four per raid scan), the three Guards, the walk's own pcall, and a handful
of once-per-scan calls (IsResting, UnitAffectingCombat, IsSpellUsable, the
group spell's reagent).

The same file checks that a cast by anybody else costs no Lua at all: the six
`UNIT_SPELLCAST_*` events are registered on a frame of the addon's own for the
player alone (`RegisterUnitEvent`), not through AceEvent.

## make_impairing.py

Writes `Modules/Combat/ImpairData.lua`, the spells that slow or root, per
client: every spell with an effect that applies aura 26 (root) or 33 (a
decrease in movement speed), read from the newest cached SpellEffect table of
each client (`audit_ids.py --fetch-only`). The combat prompt's `impaired`
check reads a friendly target's debuffs against it for Blessing of Freedom.
Each client's set is a function, so only the running client's is built.

```
python tools/make_impairing.py            # write ImpairData.lua
python tools/make_impairing.py --check    # exit 1 when the shipped file is not what the tables give
```

`tests/scenarios/combat-freedom.lua` holds the list and the check.

## make_foods.py

Writes `Foods.lua`, the food that gives *Well Fed*, per client: every item
whose use leads (up to two triggers deep) to a spell named "Well Fed", or whose
meal (a spell with an eating or drinking aura) leads to one of `OTHER_FED`, the
buffs some foods give under a name of their own (Dragonbreath Chili, Increased
Stamina, ...); that row carries the buff's aura id as an optional fourth field,
which the addon reads by id (`fedAuras`). Each row has the level it asks of
the player and the spell its use casts, best first (the highest level, then
the lowest item id, so every run gives the same file). Read from the tables
`audit_ids.py` downloads (`--fetch-only` fills the cache); retail is not
covered, its food being a different system.

```
python tools/make_foods.py            # write Foods.lua
python tools/make_foods.py --check    # exit 1 when the shipped file is not what the tables give at the builds its header names
python tools/make_foods.py --cache DIR
```

Nothing here ships but the output. `tests/scenarios/wellfed.lua` holds the
file to its shape (whole rows, no item twice, in order, a floor for each
client's count) without the cache, and `tests/mutations/wellfed.py` undoes
each rule.

## make_talents.py

Writes `Talents.lua`, Forever's talent trees for Automatic's pick of an item
(Core.lua, `Best`): per class (mage, priest, druid, shaman, paladin), each
tree's talents from `Talent.csv` by tab, each as the rank spells that have a
`TraitDefinition` row (on Forever's C_Traits only the first rank of a talent
has one, and only a talent with a definition can be reported taken); a
talent with none is dropped and counted. A warlock's marks (fire: Incinerate,
Conflagrate, Fire and Brimstone, Aftermath; shadow: Improved Shadow Bolt,
Shadow Mastery, Pandemic, Improved Drains) are chosen by hand. Exit 1 on
drift: a mark or a tree's deep talent with no definition, a mark whose text
names none of its school's spells, a deep talent in another tab, a tree under
eight talents. Reads the Forever build `.claude/docs/data-sources.md` names (1.60.1.70790) from
the tables `audit_ids.py` downloads.

```
python tools/make_talents.py            # write Talents.lua
python tools/make_talents.py --check    # exit 1 when the shipped file is not what the tables give
python tools/make_talents.py --cache DIR
```

Nothing here ships but the output. `tests/scenarios/autobest.lua` reads the
file through what Automatic offers, without the cache.

## make_pets.py

Writes `Pets.lua`, the companion pets used from the bags each time, per client
(Forever, Classic Era, Burning Crusade): every item whose use (ItemEffect
TriggerType 0) casts a SUMMON (SpellEffect 28) into the companion's
SummonProperties row (Slot 5, Title 5), leaving out an item that teaches the pet
(Forever's journal pets, used up once), one worn to be used (the Bloodsail
Admiral's Hat) and one for some classes only (the mage's familiar scrolls, a
family of their own). Rows of item, level, summon spell, by item id. Read from
the tables `audit_ids.py` downloads, which fetches SummonProperties for these
three clients; Mists and retail have only the pet journal and no rows.

```
python tools/make_pets.py            # write Pets.lua
python tools/make_pets.py --check    # exit 1 when the shipped file is not what the tables give at the builds its header names
python tools/make_pets.py --cache DIR
```

Nothing here ships but the output. `tests/scenarios/pets.lua` holds the file
to its rules (the turtle egg in, the familiars, the hat and Forever's Cat
Carrier out) without the cache.

## make_beastfoods.py

Writes `BeastFoods.lua`, what a hunter's pet eats: WoW Forever's foods (its
`Item.ItemPetFoodID`, the only client whose data has a diet column), each
client (Forever, Classic Era, Burning Crusade) keeping the items its own
ItemSparse has, at that table's item level, as `[item] = { diet, level }`;
and ItemPetFood's names per locale, which is what `GetPetFoodTypes` answers.
The item tables are the ones `audit_ids.py` downloads; the ItemPetFood tables
are fetched from wago.tools into the same cache the first time. A table that
cannot be read stops it.

```
python tools/make_beastfoods.py            # write BeastFoods.lua
python tools/make_beastfoods.py --check    # exit 1 when the shipped file is not what the tables give
python tools/make_beastfoods.py --cache DIR
```

## make_consumables.py

Writes `Consumables.lua`, the flasks, elixirs and stat scrolls per client
(Forever, Classic Era, Burning Crusade, Mists), best first, from the tables
`audit_ids.py` downloads, read for the build `.claude/docs/data-sources.md` cites. `-h` says what
counts as each kind (item subclass or name, the use spell's aura, its length,
whether it stays on through death).

```
python tools/make_consumables.py            # write Consumables.lua
python tools/make_consumables.py --check    # exit 1 when the shipped file is not what the tables give
python tools/make_consumables.py --cache DIR
```

Since round 37 it also:
- reads retail through `ItemXItemEffect`, keeping only *Flask of* and *Fleeting
  Flask of* items of level 71 or more (Midnight and The War Within), the higher
  quality tier (item level) first: retail has flasks only;
- takes, on Classic Era, any item Forever files as an elixir with the same use
  spell (Mageblood Potion, the Troll's Blood potions, Gift of Arthas);
- adds a `HAND` list (Mists' Alchemist's Flask with the `auras` its dummy use
  becomes, and the Crystal of Insanity, `lapses`: lost on death), each aura's
  text checked to say it counts as both elixirs;
- writes `scrollSlots` (Mists: the elixir slot each stat's scrolls take, read
  from the scroll's own text);
- writes each elixir's slot as a fourth value on Burning Crusade and Mists
  (`"battle"` or `"guardian"`, from `(Battle|Guardian) [Ee]lixir` in the
  spell's own text, which differs between the two clients for one spell);
  an elixir naming no slot, or both, stops it unless `NO_SLOT` lists it
  (Goldenmist Special Brew, 23444, left out), and on Classic Era and Forever
  an elixir that names a slot stops it: the client would have grown the split;
- sorts a flask that works only in some areas ("Only active in", "only apply
  in") after the rest, and leaves out experience elixirs.

`tests/scenarios/consume-buffs.lua` holds the families built from it, and
`audit_ids.py` (`check_consumables`) holds each row to the item data, with
`auras`, `lapses`, both-slot auras and Mists' scrolls of the family's own slot
as covers, and each slotted elixir family's spells to the slot their text names.

## audit_ids.py

Every id the addon holds, checked against each client's own data tables.

```
python tools/audit_ids.py                       # all five clients
python tools/audit_ids.py --client mists        # one (repeatable)
python tools/audit_ids.py --cache DIR           # where the downloaded CSVs live
python tools/audit_ids.py --offline             # download nothing; a missing table is an error
python tools/audit_ids.py --fetch-only          # fill the cache and stop
python tools/audit_ids.py --notes               # also print the NOTE lines (judgement calls)
python tools/audit_ids.py --dump mists          # the addon's side as JSON, and stop
python tools/audit_ids.py --selftest            # the audit goes red when a datum is wrong
python tools/audit_ids.py --client camelot --build camelot=1.60.1.70338   # a newer build
```

It holds the weapon enhancement items (poisons, stones, oils, lures) on the four clients that have them to the item data too: ItemSparse (required level, class), ItemEffect (the spell its use casts), SpellEffect and SpellItemEnchantment (the enchant), SpellEquippedItems (the weapons it fits) and SpellCastTimes (a use the timed settle covers), and with `--notes` lists the items the client has that put an enchant on a weapon and the addon leaves out. On Forever it also holds each item's `enchantKind` (Buffs.lua: how the client lists the enchant, which Core.lua's ReadImbue sorts a hand's enchants by) to the use spell's SpellEffect, 360 an imbue and 54 a temporary enchant, and finds one on any other client. An item marked `since` (newer than the cited build) is a NOTE until the audit is pointed at that build with `--build`.

It also holds Buffs.lua's table of how long each id lasts (`ns.SPELL_SECONDS`, in seconds, which a top-up's lead is worked out from) to the client's SpellMisc.DurationIndex and SpellDuration.Duration (a cast that only triggers its aura is the aura's; a weapon enhancement or scroll is its use spell's, else SpellItemEnchantment.Duration on Forever, else the length its tooltip names, since the Classic builds' enchantment table has no duration column, and for a spell with no SpellDuration row the `$<id>d` its tooltip cites): a FINDING for a number that differs, an id with no entry, an entry for an id the set does not hold, and ranks of one spell that differ. An id the client gives no length has no entry.

`python tools/audit_ids.py -h` has the rest. Not part of `tools/check.py`; it downloads what it needs into a cache outside the repo.

## audit_combat.py and make_combat_actions.py

```
python tools/audit_combat.py --out <directory>
python tools/make_combat_actions.py
python tools/make_combat_actions.py --check
```

`audit_combat.py` reads every class-owned spell in the exact DB2 build for
all five clients and writes the effect, target, passive flag, cooldown, power
cost and conservative trigger for each row. `make_combat_actions.py` uses the
same tables to write `Modules/Combat/ActionsData.lua`: only active learned
spells with a concrete runtime signal are included. Passives, internal test
spells, proc/rotation-only rows and context-only effects do not reach the
options menu. Rank chains are kept separate when the same display name has
different triggers, and the runtime learns at most one localized name so the
one combat prompt never gets duplicate rows. The generated file is shipped;
the audit cache and full JSON reports remain outside the repository.

## audit_services.py

The optional Services module, held to each client's exact DB2 build without
enabling any service. The module's own Lua definitions are the source of the
spell IDs. The audit verifies spell/class ownership, spell targets, reagents,
created and used items, Soulstone shapes, portals and Fire Shield's client
support, then prints the support matrix.

```
python tools/audit_services.py
python tools/audit_services.py --client camelot
python tools/audit_services.py --build camelot=1.60.1.71091
```

It is not part of `tools/check.py`; it downloads the same cached data as
`audit_ids.py`.

## audit_groups.py

Hold the group casts in Buffs.lua to each client's own spell tables.

```
python tools/audit_groups.py                    # all five clients
python tools/audit_groups.py --client camelot   # WoW Forever alone
python tools/audit_groups.py --refresh          # fetch the tables again
python tools/audit_groups.py --all              # print the INFO lines too
```

`python tools/audit_groups.py -h` has the rest. Not part of `tools/check.py`; it downloads what it needs into a cache outside the repo.

## audit_api.py

Every client API the addon uses, checked against each client's own API.

```
python tools/audit_api.py                       # all five clients
python tools/audit_api.py --client tbc          # one (repeatable)
python tools/audit_api.py --cache DIR           # where the downloaded resources live
python tools/audit_api.py --offline             # download nothing
python tools/audit_api.py --notes               # also print guarded uses and reads
python tools/audit_api.py --uses                # print every API the addon uses and stop
python tools/audit_api.py --json out.json       # everything found, for other tools
python tools/audit_api.py --selftest            # the scanner sees guarded and unguarded calls
python tools/audit_api.py --secrets             # which used APIs the clients tag as secret
```

`python tools/audit_api.py -h` has the rest. Not part of `tools/check.py`; it downloads what it needs into a cache outside the repo.

## audit_apis.py

Which game APIs, events, CVars and widget methods the addon uses that a client does not have, read out of the compiled Lua and compared with Ketho/BlizzardInterfaceResources' dump of that client.

```
python tools/audit_apis.py --fetch DIR      # download the dumps (needs gh)
python tools/audit_apis.py DIR              # the report, from those dumps
python tools/audit_apis.py DIR --flavour vanilla   # one client only (camelot vanilla tbc mists mainline)
python tools/audit_apis.py DIR --all        # also the guarded ones
python tools/audit_apis.py DIR --globals    # what the files assign and read as globals
python tools/audit_apis.py DIR --ptr ptr2   # what a later build no longer has
python tools/audit_apis.py --textures       # every Textures/*.tga against the client's rules
python tools/audit_apis.py --help           # this text
```

`python tools/audit_apis.py -h` has the rest. Not part of `tools/check.py`; it downloads what it needs into a cache outside the repo.

## audit_docs.py

What Blizzard's own API documentation says about the calls and events the addon uses, read from the generated documentation of each client's UI source (Gethe/wow-ui-source, Interface/AddOns/Blizzard_APIDocumentationGenerated).

```
python tools/audit_docs.py --fetch DIR      # sparse clones, about 10 MB a client (needs git)
python tools/audit_docs.py DIR secrets      # every API the addon calls whose docs name a Secret* rule
python tools/audit_docs.py DIR restricted   # every API it calls that is restricted, or has a precondition
python tools/audit_docs.py DIR events       # the payload of each event the addon handles, per client,
                                            # beside the handler's parameters
python tools/audit_docs.py DIR shapes       # calls whose return types differ between clients
python tools/audit_docs.py --help           # this text
```

`python tools/audit_docs.py -h` has the rest. Not part of `tools/check.py`; it downloads what it needs into a cache outside the repo.

## migration_check.py

What the current addon makes of the saved variables of every release.

```
python tools/migration_check.py                      # every release tag
python tools/migration_check.py --tags v1.0.0 v1.6.0 # only these
python tools/migration_check.py --since v1.0.0       # that release and every later one
python tools/migration_check.py --flavour mists      # as another client
python tools/migration_check.py --real FILE.lua      # also a real SavedVariables file
python tools/migration_check.py --cls ALL            # as each of the nine classes
python tools/migration_check.py --locale deDE        # the current addon on a German client
python tools/migration_check.py --jobs 2             # workers (default 2)
python tools/migration_check.py --verbose            # also what each stage printed
python tools/migration_check.py --scratch DIR        # keep the dumps in DIR
```

`python tools/migration_check.py -h` has the rest. Not part of `tools/check.py`; it downloads what it needs into a cache outside the repo.

## audit_saved_boxes.py

Does this tree still know the "In character" phrase box an earlier release saved?

```
python tools/audit_saved_boxes.py                       # every release tag (read from git), every language
python tools/audit_saved_boxes.py --tags v1.7.4 v1.6.5 --locales koKR zhCN
python tools/audit_saved_boxes.py --classes MAGE,PRIEST --races Human,Orc   # a smaller grid
python tools/audit_saved_boxes.py --list                # print the edited ones, not only a count
python tools/audit_saved_boxes.py --saved-as enUS       # boxes filled in English, read on every language
python tools/audit_saved_boxes.py --tags HEAD --saved-as deDE   # today's boxes as a German client saved them, read on every language
python tools/audit_saved_boxes.py --head v1.6.8         # recognised by that release's code, not this checkout's
python tools/audit_saved_boxes.py --head DIR            # ...or by a copy of the addon in a folder
```

`python tools/audit_saved_boxes.py -h` has the rest. Not part of `tools/check.py`; it downloads what it needs into a cache outside the repo.

## legacy_lines.py

The earlier translations of the "In character" example lines, for Phrases.lua.

```
python tools/legacy_lines.py                          # every release tag since beta.10, every language
python tools/legacy_lines.py --tags v1.6.5 --locales koKR
python tools/legacy_lines.py --check                  # whether the tables in Phrases.lua are complete and current
python tools/legacy_lines.py --lua                    # print the table as Lua, ready to paste
python tools/legacy_lines.py --write-other            # rewrite RP.OTHER_KEYS / RP.OTHER_HASH in Phrases.lua
python tools/legacy_lines.py --check-other            # only say whether those are current (exit 1 if not)
```

`RP.OTHER_KEYS` and `RP.OTHER_HASH` hold every set line and example line in every
language, by the hash of the text, so a box one language's client filled is read
by a client in another (`RP.InThisLanguage`).

`python tools/legacy_lines.py -h` has the rest. Not part of `tools/check.py`; it needs git and lupa.

## lua51_limits.py

How full each function is against Lua 5.1's two limits: 60 upvalues, and 200
locals active at once. The game runs 5.1, and a file with one function past
either does not compile, so the addon does not load -- 1.0.0-beta.6 shipped
that way with `Prompt:Create()` at 69 upvalues. It compiles each file with
`lupa.lua51`, reads the chunk `string.dump` produces, and takes every
function's upvalue count and the deepest overlap of its locals' live ranges
straight from the compiler's own bookkeeping.

```
python tools/lua51_limits.py Core.lua Queue.lua Prompt/*.lua Options/*.lua   # the twenty tightest
```

`tests/validate.py` uses it to fail any function in a shipped file over 55
upvalues or 190 active locals, and `tests/selftest.py` uses the same parse to
find which function a line of a scenario file sits in.
