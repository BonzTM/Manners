"""Structural checks: Lua syntax, XML well-formedness, and that every path the
game is told to load actually exists.

Paths are resolved relative to this file so it runs anywhere -- on a developer
machine, and on a CI runner that has never heard of the game.
"""
import glob, os, re, sys, xml.etree.ElementTree as ET
# Lua 5.1, because that is what the game runs. On the newer default the
# suites passed a build that could not load in game: 5.1 allows a function
# 60 upvalues where 5.4 allows 255, and Prompt:Create() had 69 (beta.6).
from lupa import lua51 as lupa

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import maketocs

# Manners.toc is the hand-edited source and the fallback for a client that does
# not honour a suffixed name; every per-flavour toc (tools/maketocs.py's
# FLAVOURS, one for each client) is generated from it.
TOCS = [maketocs.SOURCE] + [source for source, _ in maketocs.MODULES] + sorted(maketocs.expected())

# Our own Lua files, in the order Manners.toc loads them: every .lua it names
# directly (the translations come in through Locales.xml and are counted on
# their own below). Read from the toc, so a file split out of another is
# checked the moment it is listed, rather than when somebody remembers this.
OURS = [l.strip().replace("\\", "/")
        for l in open(os.path.join(ROOT, maketocs.SOURCE), encoding="utf-8")
        if not l.startswith("#") and l.strip().lower().endswith(".lua")]
for _source, _name in maketocs.MODULES:
    _base = os.path.dirname(_source).replace(os.sep, "/")
    for _line in open(os.path.join(ROOT, _source), encoding="utf-8"):
        if not _line.startswith("#") and _line.strip().lower().endswith(".lua"):
            OURS.append((_base + "/" + _line.strip().replace("\\", "/")).lstrip("/"))

L = lupa.LuaRuntime()
# loadstring: 5.1's load takes a reader function, not source text.
check = L.eval("function(s) local f, err = loadstring(s) return err end")
fail = 0


def lua_ok(path):
    global fail
    err = check(open(path, encoding="utf-8-sig").read())
    if err is not None:
        print("  LUA ERROR  %s\n             %s" % (os.path.relpath(path, ROOT), err))
        fail += 1
        return False
    return True


print("== our Lua files ==")
for f in OURS:
    p = os.path.join(ROOT, f)
    if not os.path.exists(p):
        print("  MISSING", f)
        fail += 1
        continue
    if lua_ok(p):
        print("  ok  %-12s %d lines" % (f, sum(1 for _ in open(p, encoding="utf-8"))))

# Lua 5.1 allows the main chunk of a file 200 locals, and a file past them does
# not load at all -- the whole addon with it, as beta.6 did over 60 upvalues.
# The house rule makes every handler a file-level local, so the big files creep
# towards the limit one fix at a time, and two branches that each pass alone
# can cross it together. Counted by prepending dummy locals until the file no
# longer compiles, and failed with room still left, so it is the merge that
# goes red and not the players' game.
LOCALS_MIN_FREE = 10


def locals_free(src):
    def fits(k):
        if k == 0:
            return check(src) is None
        names = ", ".join("__slot%d" % i for i in range(k))
        # On the first line, so the file's own line numbers stay as they are.
        return check("local %s; %s" % (names, src)) is None
    if not fits(0):
        return None
    lo, hi = 0, 201
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if fits(mid):
            lo = mid
        else:
            hi = mid
    return lo


print("\n== room left for file-level locals (Lua 5.1 allows 200) ==")
for f in OURS:
    p = os.path.join(ROOT, f)
    if not os.path.exists(p):
        continue
    free = locals_free(open(p, encoding="utf-8-sig").read())
    if free is None:
        continue
    if free < LOCALS_MIN_FREE:
        print("  TOO FULL  %-12s %d free, want %d -- put helpers only one function"
              " reads in a do ... end block with it" % (f, free, LOCALS_MIN_FREE))
        fail += 1
    else:
        print("  ok  %-12s %d free" % (f, free))

# The same two limits for every function, not only the main chunk: 60 upvalues
# and 200 locals active at once. beta.6 shipped with Prompt:Create() at 69
# upvalues and nothing here said a word, because the count only shows as a
# compile error once it is over. Lua 5.1's compiler writes both numbers into
# the bytecode, so they are read out of string.dump (tools/lua51_limits.py) and
# failed with room still left: at 56 the merge that got there goes red, not the
# players' game at 61. Every shipped Lua file is counted, translations included.
# The locals budget is the one above, 10 left free, and not a second one of its
# own: a main chunk's most active locals and its free slots are the same count
# read two ways, and two budgets had this file print "ok" and "TOO FULL" for
# Core.lua in one run once it went past 185.
import lua51_limits
UPVALUES_MAX = 55
ACTIVE_LOCALS_MAX = lua51_limits.MAX_LOCALS - LOCALS_MIN_FREE

print("\n== Lua 5.1 limits per function (60 upvalues, 200 active locals) ==")
_limit_rows = []
for f in OURS + sorted(os.path.relpath(p, ROOT).replace(os.sep, "/")
                       for p in glob.glob(os.path.join(ROOT, "Locales", "*.lua"))):
    p = os.path.join(ROOT, f)
    if not os.path.exists(p):
        continue
    try:
        protos = lua51_limits.functions(p)
    except (SyntaxError, ValueError) as e:
        # A syntax error is reported by the section above; anything else means
        # the dump format was not what this reads, and the counts cannot be
        # trusted, so it fails rather than passing on numbers it did not get.
        print("  COULD NOT COUNT %s: %s" % (f, e))
        fail += 1
        continue
    src_lines = open(p, encoding="utf-8-sig").read().split("\n")
    for proto in protos:
        where = ("main chunk" if proto.line == 0
                 else src_lines[proto.line - 1].strip()[:60])
        _limit_rows.append((f, proto, where))
_limits_bad = 0
for f, proto, where in _limit_rows:
    if proto.upvalues > UPVALUES_MAX or proto.locals > ACTIVE_LOCALS_MAX:
        print("  TOO FULL  %s:%d  %s -- %d upvalues (want at most %d), %d active"
              " locals (want at most %d)" % (f, proto.line, where, proto.upvalues,
                                             UPVALUES_MAX, proto.locals,
                                             ACTIVE_LOCALS_MAX))
        _limits_bad += 1
fail += _limits_bad
# Information, not a failure: where the next merge is most likely to cross.
_limit_rows.sort(key=lambda r: -max(r[1].upvalues / lua51_limits.MAX_UPVALUES,
                                    r[1].locals / lua51_limits.MAX_LOCALS))
print("  the five tightest:")
for f, proto, where in _limit_rows[:5]:
    print("    %-12s line %-5d upvalues %2d/%d  locals %3d/%d  %s"
          % (f, proto.line, proto.upvalues, lua51_limits.MAX_UPVALUES, proto.locals,
             lua51_limits.MAX_LOCALS, where))
if not _limits_bad:
    print("  ok  %d functions, none over %d upvalues or %d active locals"
          % (len(_limit_rows), UPVALUES_MAX, ACTIVE_LOCALS_MAX))

# Libs/ is gitignored: .pkgmeta declares the libraries as build-time externals,
# so a checkout legitimately has none. Check them when present, do not demand
# them.
print("\n== bundled libraries ==")
libs = os.path.join(ROOT, "Libs")
if not os.path.isdir(libs):
    print("  absent, as expected in a checkout -- the packager fetches them")
else:
    bad = n = 0
    for dp, _, files in os.walk(libs):
        for f in files:
            if f.endswith(".lua"):
                n += 1
                if not lua_ok(os.path.join(dp, f)):
                    bad += 1
    print("  %d lua files, %d failed" % (n, bad))

print("\n== XML ==")
for f in ["embeds.xml", "Bindings.xml"]:
    p = os.path.join(ROOT, f)
    try:
        ET.parse(p)
        print("  ok  %s" % f)
    except Exception as e:
        print("  XML ERROR %s: %s" % (f, e))
        fail += 1
for source, _ in maketocs.MODULES:
    folder = os.path.dirname(source)
    bindings = os.path.join(ROOT, folder, "Bindings.xml")
    if not os.path.exists(bindings):
        continue
    try:
        ET.parse(bindings)
        print("  ok  %s" % os.path.relpath(bindings, ROOT).replace(os.sep, "/"))
    except Exception as e:
        print("  XML ERROR %s: %s" % (source, e))
        fail += 1
    for toc in [source] + [
            toc for toc in maketocs.expected()
            if toc.startswith(folder.replace(os.sep, "/") + "/")
    ]:
        lines = [line.strip() for line in open(os.path.join(ROOT, toc), encoding="utf-8")]
        if "Bindings.xml" in lines:
            print("  BINDINGS %s: Bindings.xml is auto-loaded and must not be listed in the toc" % toc)
            fail += 1

# The secure button only acts on a down click, so every advertised route has to
# deliver one. Neither route can be proven from here -- this only catches the
# two shapes that are known not to cast.
print("\n== the prompt is clicked on the way down ==")
for b in ET.parse(os.path.join(ROOT, "Bindings.xml")).getroot().iter("Binding"):
    name = b.get("name", "")
    body = (b.text or "").strip()
    bad = False
    # A CLICK binding is delivered by the client itself and honours
    # RegisterForClicks("AnyDown"); anything else needs a body to do the work.
    if not name.startswith("CLICK ") and not body:
        print("  BINDING %s: no body, and not a CLICK binding" % name)
        fail += 1
        bad = True
    # Click() with no arguments is Click("LeftButton", false) -- an up click.
    if re.search(r":Click\(\s*\)", body):
        print("  BINDING %s: Click() with no down flag is an up click" % name)
        fail += 1
        bad = True
    if not bad:
        print("  ok  <Binding name=\"%s\">" % name)

# The click macro is Clicks.lua's. The client will not run a macro from inside
# another one (Blizzard, WoWUIBugs #552), so no macro may /click the prompt,
# which runs one: the bar macro's first line clicks MannersBar, a plain button
# with no secure template, and the macro carries the cast under it.
clicks_src = open(os.path.join(ROOT, "Clicks.lua"), encoding="utf-8").read()
if re.search(r'^local BAR_LINE = "/click MannersBar"$', clicks_src, re.M):
    print("  ok  BAR_LINE /click MannersBar")
else:
    print("  BAR_LINE in Clicks.lua is not \"/click MannersBar\"")
    fail += 1
panel_src = open(os.path.join(ROOT, "Prompt", "Panel.lua"), encoding="utf-8").read()
if re.search(r'CreateFrame\("Button", "MannersBar", UIParent\)', panel_src):
    print("  ok  MannersBar is a plain button")
else:
    print("  MannersBar is not CreateFrame(\"Button\", \"MannersBar\", UIParent) in Prompt/Panel.lua"
          " -- a template would make it a button a macro may not click")
    fail += 1
# Everything a macro could carry: a string literal naming a /click of the
# prompt, outside Clicks.lua's list of the bodies older versions wrote.
legacy = re.search(r"^local LEGACY_BODIES = \{.*?^\}", clicks_src, re.M | re.S)
for f in OURS:
    src = open(os.path.join(ROOT, f), encoding="utf-8").read()
    if f == "Clicks.lua" and legacy:
        src = src[:legacy.start()] + src[legacy.end():]
    for m in re.finditer(r'"/click\s+MannersPrompt', src):
        line = src.count("\n", 0, m.start()) + 1
        print("  %s:%d: a macro must not /click the prompt: the client refuses a macro"
              " that clicks a button which runs a macro" % (f, line))
        fail += 1
readme_src = open(os.path.join(ROOT, "README.md"), encoding="utf-8").read()
if "/click MannersPrompt LeftButton 1" in readme_src:
    print("  README.md still gives the macro as /click MannersPrompt LeftButton 1")
    fail += 1
elif "/click MannersBar" not in readme_src:
    print("  README.md does not say the macro's first line, /click MannersBar")
    fail += 1
else:
    print("  ok  README.md gives the bar macro's first line")

# Every page of the options window has its own "### <title>" part in the
# README (the page list there follows Layout.lua), and no listing names a
# label the menu pass renamed.
_layout_src = "\n".join(
    open(os.path.join(ROOT, path), encoding="utf-8").read()
    for path in (
        os.path.join("Options", "Window", "Layout.lua"),
        os.path.join("Modules", "MyBuffs", "Layout.lua"),
        os.path.join("Modules", "Pets", "Options.lua"),
    )
)
_page_titles = re.findall(r'\n\t\t\ttitle = L\["([^"]+)"\],\n\t\t\tblurb = ', _layout_src)
_missing = [x for x in _page_titles if "\n### %s\n" % x not in readme_src]
if len(_page_titles) < 12 or _missing:
    print("  README.md has no '### <page>' part for: %s (%d pages in Layout.lua)"
          % (", ".join(_missing) or "?", len(_page_titles)))
    fail += 1
else:
    print("  ok  README.md has a part for each of the %d options pages" % len(_page_titles))
for _listing in ("curseforge-description.md", "wago-description.md"):
    _text = open(os.path.join(ROOT, ".github", _listing), encoding="utf-8").read()
    for _old in ("Hide the prompt in combat", "Offer my cure in a fight when somebody needs it"):
        if _old in _text:
            print("  .github/%s names '%s', which the menu pass renamed" % (_listing, _old))
            fail += 1
    # The fight's options 1.12 removed, named nowhere a player reads (Hide the
    # prompt in a fight came back after 1.14.0).
    for _gone in ("In a fight, my key casts", "No flashes in a fight",
                  "Dim the prompt in combat"):
        if _gone in _text:
            print("  .github/%s names '%s', which 1.12 removed" % (_listing, _gone))
            fail += 1
for _gone in ("In a fight, my key casts", "No flashes in a fight",
              "Dim the prompt in combat"):
    if _gone in readme_src:
        print("  README.md names '%s', which 1.12 removed" % _gone)
        fail += 1

print("\n== the %d generated toc(s) are what the generator would write =="
      % len(maketocs.expected()))
# The one line that differs from the source is the interface number, and
# hand-maintained copies of the same file list are a drift waiting to happen.
# Re-rendering here is exact: a hand edit to a generated toc -- or an edit to
# Manners.toc that nobody regenerated after -- fails this and nothing else.
for name, want in sorted(maketocs.expected().items()):
    path = os.path.join(ROOT, name)
    if not os.path.exists(path):
        print("  MISSING %s -- run python tools/maketocs.py" % name)
        fail += 1
    elif open(path, encoding="utf-8").read() != want:
        print("  STALE   %s -- run python tools/maketocs.py" % name)
        fail += 1
    else:
        print("  ok  %-22s interface %s" % (
            name, re.search(r"^## Interface:\s*(.+)$", want, re.M).group(1)))

tocs = {name: open(os.path.join(ROOT, name), encoding="utf-8").read()
        for name in TOCS if os.path.exists(os.path.join(ROOT, name))}
toc = tocs.get(maketocs.SOURCE, "")

print("\n== optional modules are their own addons ==")
_states = {
    "Manners_Combat": "enabled",
    "Manners_Achievements": "enabled",
    "Manners_Pets": "enabled",
    "Manners_MyBuffs": "enabled",
    "Manners_Services": "enabled",
}
_pkg = open(os.path.join(ROOT, ".pkgmeta"), encoding="utf-8").read()
for _source, _name in maketocs.MODULES:
    _text = tocs.get(_source, "")
    _move = "%s: %s" % (_source.removesuffix("/" + _name + ".toc"), _name)
    if "## Dependencies: Manners" not in _text:
        print("  %s does not depend on Manners" % _name)
        fail += 1
    if "## DefaultState: %s" % _states[_name] not in _text:
        print("  %s is not DefaultState %s" % (_name, _states[_name]))
        fail += 1
    if _move not in _pkg:
        print("  %s is not moved to the zip by .pkgmeta" % _name)
        fail += 1
    if not re.search(r"^## Title: Manners", _text, re.M):
        print("  %s has no Manners title" % _name)
        fail += 1
if "## SavedVariables: MannersAchievementsDB" not in tocs.get(
        "Modules/Achievements/Manners_Achievements.toc", ""):
    print("  Manners_Achievements has no own SavedVariables")
    fail += 1
if fail == 0:
    print("  ok  %d modules, dependencies/default states and package moves" % len(maketocs.MODULES))

print("\n== file references ==")
# A file list with a typo in it is the other way to ship an addon that is
# simply dead: the client loads what it can find, the missing file's chunk
# never runs, and every symbol it was meant to define is nil. There is no error
# message and nothing on screen, so it looks exactly like not having installed
# it. Every toc is walked, not just the source one, because after a per-flavour
# split they will not list the same files.
refs = re.findall(r'file="([^"]+)"', open(os.path.join(ROOT, "embeds.xml"), encoding="utf-8").read())
for name, text in sorted(tocs.items()):
    refs += [(name, l.strip()) for l in text.splitlines()
             if l.strip() and not l.startswith("#")]
refs = [r if isinstance(r, tuple) else ("embeds.xml", r) for r in refs]

missing = []
for where, r in refs:
    base = os.path.dirname(where) if where != "embeds.xml" else ""
    p = os.path.join(ROOT, base, r.replace("\\", os.sep))
    # embeds.xml points into Libs/, which a checkout does not have. When there
    # is one it is checked like everything else: skipping Libs/ unconditionally
    # is how a path one folder too shallow went out in a release, with a copy
    # right here that would have shown it missing.
    if (not os.path.exists(p) and not (r.replace("\\", "/").startswith("Libs/")
                                       and not os.path.isdir(libs))):
        missing.append((where, r))
for where, m in missing:
    print("  MISS %s names %s, which does not exist" % (where, m))
    fail += 1
print("  %d references checked across %d tocs and embeds.xml, %d missing%s"
      % (len(refs), len(tocs), len(missing),
         "" if os.path.isdir(libs) else " outside Libs/"))

print("\n== libraries: declared, fetched and loaded ==")
# .pkgmeta says what the packager fetches; embeds.xml says what the game loads.
# Nothing has ever compared the two, and they fail in opposite directions: a
# library in .pkgmeta but not embeds.xml is downloaded into the zip and never
# loaded, so the addon throws the first time it reaches for it; one in
# embeds.xml but not .pkgmeta loads from a developer's own disk and is simply
# absent from the release. Both package cleanly. Both are only ever heard about
# from a user.
pkgmeta = open(os.path.join(ROOT, ".pkgmeta"), encoding="utf-8").read()
declared = set(re.findall(r"^\s+Libs/([^:\s]+):", pkgmeta, re.M))
# embeds.xml writes Windows paths: file="Libs\AceGUI-3.0\AceGUI-3.0.xml".
# Split on the separator rather than trying to spell it inside a regex, where
# one backslash too few silently matches nothing and reports every library
# missing.
loaded = set()
for ref in re.findall(r'file="([^"]+)"', open(
        os.path.join(ROOT, "embeds.xml"), encoding="utf-8").read()):
    parts = ref.replace("\\", "/").split("/")
    if len(parts) > 1 and parts[0] == "Libs":
        loaded.add(parts[1])

print("  %d declared in .pkgmeta, %d loaded by embeds.xml" % (len(declared), len(loaded)))
for name in sorted(declared - loaded):
    print("  FETCHED BUT NEVER LOADED  %s" % name)
    fail += 1
for name in sorted(loaded - declared):
    print("  LOADED BUT NEVER FETCHED  %s" % name)
    fail += 1
if declared and declared == loaded:
    print("  ok  the two lists agree")
elif not declared:
    print("  could not read any library out of .pkgmeta")
    fail += 1

print("\n== libraries: loaded from where the packager puts them ==")
# Agreeing on the folder name is not agreeing on the file. The packager checks
# each url out into Libs/<folder>, and where the entry file lands inside that
# depends on the layout of whatever the url points at: an SVN url into Ace3's
# trunk is the library's own folder, a git url is the whole repository. When
# LibRangeCheck's url moved from CurseForge's inner folder to the repository
# root, its file moved one folder down and embeds.xml did not follow. The zip
# built cleanly, the client skipped the missing file without a word, and the
# check above passed because it only ever compared folder names.
#
# So each entry path is written down here beside the url it was read from. A
# url that changes fails until somebody looks where the file lives in the new
# checkout; an embeds.xml line that disagrees with the path fails outright.
UPSTREAM = {
    "LibStub": ("https://repos.curseforge.com/wow/ace3/trunk/LibStub",
                "LibStub.lua"),
    "CallbackHandler-1.0": ("https://repos.curseforge.com/wow/ace3/trunk/CallbackHandler-1.0",
                            "CallbackHandler-1.0.xml"),
    "AceAddon-3.0": ("https://repos.curseforge.com/wow/ace3/trunk/AceAddon-3.0",
                     "AceAddon-3.0.xml"),
    "AceEvent-3.0": ("https://repos.curseforge.com/wow/ace3/trunk/AceEvent-3.0",
                     "AceEvent-3.0.xml"),
    "AceTimer-3.0": ("https://repos.curseforge.com/wow/ace3/trunk/AceTimer-3.0",
                     "AceTimer-3.0.xml"),
    "AceConsole-3.0": ("https://repos.curseforge.com/wow/ace3/trunk/AceConsole-3.0",
                       "AceConsole-3.0.xml"),
    "AceDB-3.0": ("https://repos.curseforge.com/wow/ace3/trunk/AceDB-3.0",
                  "AceDB-3.0.xml"),
    "AceDBOptions-3.0": ("https://repos.curseforge.com/wow/ace3/trunk/AceDBOptions-3.0",
                         "AceDBOptions-3.0.xml"),
    "AceGUI-3.0": ("https://repos.curseforge.com/wow/ace3/trunk/AceGUI-3.0",
                   "AceGUI-3.0.xml"),
    "AceConfig-3.0": ("https://repos.curseforge.com/wow/ace3/trunk/AceConfig-3.0",
                      "AceConfig-3.0.xml"),
    "LibSharedMedia-3.0": ("https://repos.curseforge.com/wow/libsharedmedia-3-0/trunk/LibSharedMedia-3.0",
                           "lib.xml"),
    "LibDataBroker-1.1": ("https://github.com/tekkub/libdatabroker-1-1",
                          "LibDataBroker-1.1.lua"),
    "LibDBIcon-1.0": ("https://repos.curseforge.com/wow/libdbicon-1-0/trunk/LibDBIcon-1.0",
                      "lib.xml"),
    "LibRangeCheck-3.0": ("https://github.com/WeakAuras/LibRangeCheck-3.0",
                          "LibRangeCheck-3.0/LibRangeCheck-3.0.lua"),
}
urls = dict(re.findall(r"^\s+Libs/([^:\s]+):\s*\n\s+url:\s*(\S+)", pkgmeta, re.M))
layout_bad = 0
for name in sorted(declared):
    if name not in UPSTREAM:
        print("  NO LAYOUT  %s -- write down where its entry file sits in what"
              " %s checks out" % (name, urls.get(name, "its url")))
        layout_bad += 1
    elif urls.get(name) != UPSTREAM[name][0]:
        print("  URL MOVED  %s now comes from %s; its entry path was read from %s --"
              " look where the file lives in the new checkout"
              % (name, urls.get(name), UPSTREAM[name][0]))
        layout_bad += 1
for ref in re.findall(r'file="([^"]+)"', open(
        os.path.join(ROOT, "embeds.xml"), encoding="utf-8").read()):
    parts = ref.replace("\\", "/").split("/")
    if len(parts) < 3 or parts[0] != "Libs" or parts[1] not in UPSTREAM:
        continue
    want = UPSTREAM[parts[1]][1]
    if "/".join(parts[2:]) != want:
        print("  WRONG PATH embeds.xml loads %s, and the packaged %s has it at"
              " Libs/%s/%s" % (ref, parts[1], parts[1], want))
        layout_bad += 1
fail += layout_bad
if not layout_bad:
    print("  ok  every library is loaded from where its checkout puts it")

print("\n== the two lists of flavours agree ==")
# Two places say which clients this addon claims, and they are read by
# different things. tools/maketocs.py's table decides which per-flavour toc
# files exist; Manners.toc's Interface line is what the packager reads to tag
# the build's game versions. That line is a single number today, 16001, but a
# client that understands one takes a comma-delimited list there, so it is
# still read as one.
#
# They drifted the first time a flavour was dropped: the _TBC.toc was deleted
# because there are no Burning Crusade spell ids in this addon, and 20506 was
# left in what was then a comma list, so the build went on advertising
# Burning Crusade support that had just been withdrawn. Nothing noticed until the packager was
# run by hand and its "Game version:" line was read.
sys.path.insert(0, os.path.join(ROOT, "tools"))
try:
    import maketocs
except Exception as e:          # noqa: BLE001 - reported, not raised
    print("  could not import tools/maketocs.py: %s" % e)
    fail += 1
else:
    generated = {iface for _, iface in maketocs.FLAVOURS}
    base = open(os.path.join(ROOT, "Manners.toc"), encoding="utf-8").read()
    m = re.search(r"^## Interface:\s*(.+)$", base, re.M)
    declared = set()
    if m:
        for part in m.group(1).split(","):
            part = part.strip()
            if part.isdigit():
                declared.add(int(part))
    print("  %d generated tocs, %d interfaces declared in Manners.toc"
          % (len(generated), len(declared)))
    for iface in sorted(generated - declared):
        print("  %d has a toc but is not in Manners.toc's Interface line" % iface)
        fail += 1
    for iface in sorted(declared - generated):
        print("  %d is claimed by Manners.toc but has no toc and no data" % iface)
        fail += 1
    if generated and generated == declared:
        print("  ok  the same %d clients either way" % len(generated))

print("\n== a staged toc cannot ship ==")
# tools/maketocs.py's STAGED tocs (Classic Era's, today) are written and kept
# current, but only somebody who copies one into their AddOns folder runs it.
# Two ways one would go out on the next tag, both silent: a Manners_<Flavour>.toc
# in the top folder, which the BigWigs packager reads from the checkout itself
# -- whatever .pkgmeta keeps out of the zip -- to tag the CurseForge and Wago
# upload with that client's game version; and a staging folder .pkgmeta no
# longer ignores, which puts the file in the zip for anybody to load.
_staged_bad = 0
_shipped = {"Manners_%s.toc" % suffix for suffix, _ in maketocs.FLAVOURS}
for _path in sorted(glob.glob(os.path.join(ROOT, "Manners[-_]*.toc"))):
    _name = os.path.basename(_path)
    if _name not in _shipped:
        print("  %s is in the top folder but not in maketocs.FLAVOURS -- the packager"
              " would publish for that client" % _name)
        _staged_bad += 1
_ignored = set()
_m = re.search(r"^ignore:\s*\n((?:[ \t]+-[^\n]*\n?)+)", pkgmeta, re.M)
if _m:
    _ignored = {l.strip()[1:].strip().strip("/") for l in _m.group(1).splitlines() if l.strip()}
_top = maketocs.STAGED_DIR.replace(os.sep, "/").split("/")[0]
if maketocs.STAGED and _top not in _ignored:
    print("  .pkgmeta does not ignore %s/, so the staged tocs in %s would ship"
          % (_top, maketocs.STAGED_DIR.replace(os.sep, "/")))
    _staged_bad += 1
fail += _staged_bad
if not _staged_bad:
    print("  ok  %d staged (%s), none where the packager or the game reads it"
          % (len(maketocs.STAGED), ", ".join(s for s, _ in maketocs.STAGED) or "none"))

print("\n== the tocs' Notes make no testing disclaimer ==")
# The Notes are the addon's public one-line description: the game's AddOns list
# shows them, and so does every site that reads the toc. A line saying which
# classes were tested and which are "unverified" is a disclaimer, and public
# text does not carry them.
# The words are the ones that line used, in each language it was written in.
_DISCLAIMER = re.compile(
    r"unverified|untested|tested in game|not verified"
    r"|ungeprüft|getestet"
    r"|sin verificar|probad[ao] en el juego"
    r"|non vérifié|testé en jeu"
    r"|non verificat|testato in gioco"
    r"|검증되지|테스트했"
    r"|não verificad|testad[ao] no jogo"
    r"|未验证|实测|未驗證|實測", re.I)
_notes_bad = 0
for name, text in sorted(tocs.items()):
    for line in text.splitlines():
        if re.match(r"^## Notes(-\w+)?:", line) and _DISCLAIMER.search(line):
            print("  %s: %s" % (name, line[:90]))
            _notes_bad += 1
fail += _notes_bad
if not _notes_bad:
    print("  ok  %d Notes lines across %d tocs" % (
        sum(len(re.findall(r"^## Notes(?:-\w+)?:", t, re.M)) for t in tocs.values()), len(tocs)))

print("\n== release notes for the current version ==")
# The release workflow uploads exactly this section to CurseForge and Wago, and
# refuses to ship if it is empty. Checked here too so the first time anybody
# hears about a missing note is not the moment a tag is pushed.
try:
    import release_notes
except Exception as e:          # noqa: BLE001 - reported, not raised
    print("  could not import tools/release_notes.py: %s" % e)
    fail += 1
else:
    _toc = open(os.path.join(ROOT, "Manners.toc"), encoding="utf-8").read()
    _v = re.search(r"^## Version:\s*(\S+)", _toc, re.M)
    _body = release_notes.section(_v.group(1)) if _v else None
    if _body is None:
        print("  no notes under '## %s' in CHANGELOG.md -- the release would"
              " refuse to build" % (_v.group(1) if _v else "?"))
        fail += 1
    else:
        print("  ok  %s has %d lines of notes" % (_v.group(1), _body.count("\n") + 1))

print("\n== the changelog's sections are whole ==")
# Two ways the log has been damaged without anybody reading it. A version
# heading renamed in place (the old setversion did this to 0.9.5) leaves that
# version's notes inside the next one, which then has two "### Fixed" blocks --
# and release_notes.py hands CurseForge the wrong release's fixes under the
# right number. And a heredoc that eats a backslash turns `\n` into a backtick,
# a raw line break and a backtick: an empty code span where the text named the
# token, which is how 1.5.0 said nothing about how to get a new line.
_log = open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read()
_log_bad = 0
for _part in re.split(r"^(?=## )", _log, flags=re.M):
    _head = _part.split("\n", 1)[0]
    _subs = re.findall(r"^### (.+?)\s*$", _part, re.M)
    for _sub in sorted(set(s for s in _subs if _subs.count(s) > 1)):
        print("  TWICE  '### %s' under '%s' -- a version heading has gone missing"
              " above the second" % (_sub, _head))
        _log_bad += 1
for _m in re.finditer(r"(?<!`)`\n`(?!`)", _log):
    print("  BROKEN CODE SPAN at line %d -- a backslash escape was eaten"
          % (_log.count("\n", 0, _m.start()) + 1))
    _log_bad += 1
fail += _log_bad
if not _log_bad:
    print("  ok  every version keeps its own notes")

print("\n== AceConfig schema ==")
# AceConfigRegistry validates the WHOLE options table and rejects all of it if
# any one key has the wrong type -- not the offending control, the entire table,
# so the options page cannot be drawn at all. Most keys accept a function, which
# makes it natural to reach for one on the few that do not.
#
# These are the number-only keys, read out of the bundled
# AceConfigRegistry-3.0 (`optnumber` = nil or number, no funcref). A function
# here is silent everywhere except in front of a user opening the panel.
NUMBER_ONLY = ["min", "softMin", "max", "softMax", "step", "bigStep",
               "relWidth", "imageHeight", "imageWidth"]

bad = 0
for opts_file in sorted(glob.glob(os.path.join(ROOT, "Options", "*.lua"))):
    opts = open(opts_file, encoding="utf-8").read()
    for key in NUMBER_ONLY:
        for m in re.finditer(r"(?<![\w.])" + key + r"\s*=\s*function\b", opts):
            line = opts.count("\n", 0, m.start()) + 1
            print("  Options/%s:%d  %s takes a number, not a function -- this "
                  "fails ValidateOptionsTable and the whole page stops drawing"
                  % (os.path.basename(opts_file), line, key))
            bad += 1
            fail += 1
if not bad:
    print("  ok  no function given where AceConfig wants a number (%d keys checked)"
          % len(NUMBER_ONLY))

print("\n== distribution files ==")
for f in ["LICENSE", "README.md", "CHANGELOG.md", "THIRD-PARTY-NOTICES.md",
          ".pkgmeta", "RELEASING.md"]:
    ok = os.path.exists(os.path.join(ROOT, f))
    print("  %-4s %s" % ("ok" if ok else "MISS", f))
    if not ok:
        fail += 1

print("\n== the release gates fail when selftest does ==")
# The step pipes selftest.py through tee so the log can be grepped, and a step
# with no `shell:` runs under `bash -e` without pipefail -- so the pipe's status
# is tee's, which is always 0. The grep then decided alone, and it only knew two
# of the four ways selftest reports failure: a WRONG CHECK, a NOT RESTORED or a
# traceback went green and the release published. `shell: bash` is the
# spelling GitHub runs with -eo pipefail, which hands selftest's own exit
# status to the step; the grep stays only to print a readable error, so it has
# to know every summary word selftest.py prints.
# RESULT is left out: it is the verdict line, printed on a passing run as well
# ("RESULT: every mutation was caught"), so a grep that knew it would fail
# every build.
_st_words = sorted(set(re.findall(r'print\("([A-Z][A-Z ]+): "',
                                  open(os.path.join(ROOT, "tests", "selftest.py"),
                                       encoding="utf-8").read())) - {"RESULT"})
_gate_bad = 0
for _wf in ("ci.yml", "release.yml", "selftest.yml"):
    _text = open(os.path.join(ROOT, ".github", "workflows", _wf),
                 encoding="utf-8").read()
    _steps = [s for s in re.split(r"^\s*- (?=name:|uses:|run:)", _text, flags=re.M)
              if "tests/selftest.py" in s]
    if not _steps:
        print("  %s has no step running tests/selftest.py -- the gate is gone" % _wf)
        _gate_bad += 1
        continue
    for _step in _steps:
        if "|" in _step and not re.search(r"^\s+shell:\s*bash\s*$", _step, re.M):
            print("  %s: selftest's exit status is lost in the pipe -- without"
                  " `shell: bash` a WRONG CHECK or a crash goes green" % _wf)
            _gate_bad += 1
        for _word in _st_words:
            if _word not in _step:
                print("  %s: the selftest step's grep does not know %r, so its"
                      " error line never names that failure" % (_wf, _word))
                _gate_bad += 1
        # Unanchored, the grep matched a mutation label that happened to
        # contain one of those words, and a run where every mutation was caught
        # failed the build. Only selftest's summary lines start with them.
        if not re.search(r'grep -q "\^', _step):
            print("  %s: the selftest step's grep is not anchored to the start of"
                  " a line, so a passing run whose labels use those words fails"
                  % _wf)
            _gate_bad += 1
fail += _gate_bad
if not _gate_bad:
    print("  ok  both workflows fail on selftest's own status (%s)"
          % ", ".join(_st_words))

print("\n== setversion only takes versions the packager files the same way ==")
# The packager reads the release type out of the tag: "alpha" in it makes an
# alpha, "beta" a beta, and anything else a full release -- CurseForge
# "release", Wago "stable", GitHub not a prerelease. A suffix setversion.py
# accepts without one of those words is therefore published as 1.0.0 flat,
# which is exactly the claim the pre-release suffix exists to avoid. -rc.N was
# accepted, and would have done it.
_sv = open(os.path.join(ROOT, "tests", "setversion.py"), encoding="utf-8").read()
_sv_re = re.search(r're\.match\(\s*r"([^"]+)"', _sv)
_sv_bad = 0
if not _sv_re:
    print("  could not find setversion.py's version pattern")
    _sv_bad += 1
else:
    for _v in ("1.0.0", "1.0.0-beta.5", "1.0.0-alpha.1"):
        if not re.match(_sv_re.group(1), _v):
            print("  setversion.py refuses %s, which it should take" % _v)
            _sv_bad += 1
    for _v in ("1.0.0-rc.1", "1.0.0-RC.1", "1.0.0-pre.1", "1.0.0-preview.1"):
        if re.match(_sv_re.group(1), _v) and not re.search(r"alpha|beta", _v, re.I):
            print("  setversion.py accepts %s, which the packager publishes as a"
                  " stable release" % _v)
            _sv_bad += 1
fail += _sv_bad
if not _sv_bad:
    print("  ok  only alpha and beta suffixes, which the packager marks as such")

print("\n== the release checklist can be followed ==")
# RELEASING.md's steps used to set the version, commit, tag, and push master
# and the tag together. setversion.py adds an empty changelog section unless
# the notes were already under "## Unreleased", so the tag's build refused to
# ship -- with the tag already on origin, where pushing it again only says it
# exists. Followed to the letter, the page produced a failed release every time.
_rel = open(os.path.join(ROOT, "RELEASING.md"), encoding="utf-8").read()
_readme = open(os.path.join(ROOT, "README.md"), encoding="utf-8").read()
_rl_bad = 0
_each = re.search(r"^## Each release\n(.*?)(?=^## )", _rel, re.M | re.S)
_cmds = []
if _each:
    for _block in re.findall(r"^```\n(.*?)^```", _each.group(1), re.M | re.S):
        _cmds += [l.strip() for l in _block.split("\n") if l.strip()]


def _first(prefix):
    return next((i for i, c in enumerate(_cmds) if c.startswith(prefix)), None)


_sv_at, _commit_at = _first("python tests/setversion.py"), _first("git commit")
_master_at, _tag_at = _first("git push origin master"), _first("git tag")
if None in (_sv_at, _commit_at, _master_at, _tag_at):
    print("  RELEASING.md's 'Each release' block is missing setversion, commit,"
          " the master push or the tag")
    _rl_bad += 1
else:
    if not _sv_at < _commit_at < _master_at < _tag_at:
        print("  RELEASING.md tags before master is pushed -- the tag is on origin"
              " before CI has said anything")
        _rl_bad += 1
    if any(c.startswith("git push") and ("--tags" in c or
           ("master" in c and re.search(r"\bv\d", c))) for c in _cmds):
        print("  RELEASING.md pushes the tag with master -- a failed build leaves"
              " a tag on origin")
        _rl_bad += 1
if not _each or "## Unreleased" not in _each.group(1):
    print("  RELEASING.md never says to write the notes under '## Unreleased'"
          " -- setversion then adds an empty section and the release refuses")
    _rl_bad += 1
if "git push origin :refs/tags/" not in _rel:
    print("  RELEASING.md has no way back from a failed tag")
    _rl_bad += 1
# Counted from .pkgmeta, which is what the packager fetches.
_libs = len(re.findall(r"^  Libs/", open(os.path.join(ROOT, ".pkgmeta"),
                                          encoding="utf-8").read(), re.M))
_numbers = {"twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15}
for _name, _doc in (("RELEASING.md", _rel), ("README.md", _readme)):
    for _m in re.finditer(r"declares all (\w+)\s+libraries", _doc):
        _n = int(_m.group(1)) if _m.group(1).isdigit() else _numbers.get(_m.group(1))
        if _n != _libs:
            print("  %s says %s libraries; .pkgmeta has %d" % (_name, _m.group(1), _libs))
            _rl_bad += 1
    # An example tag naming a version that already shipped is one nobody can
    # push: copied as it stands, it fails on "already exists".
    for _m in re.finditer(r"git tag v(\d[\w.-]*)", _doc):
        if re.search(r"^## " + re.escape(_m.group(1)) + r"\s*$", _log, re.M):
            print("  %s's example tags v%s, which is already released"
                  % (_name, _m.group(1)))
            _rl_bad += 1
fail += _rl_bad
if not _rl_bad:
    print("  ok  notes, version, suites, commit, master, then the tag (%d libraries)"
          % _libs)

print("\n== the listing images refuse what they cannot vouch for ==")
# tools/make-screenshots.py draws the listing images with the renderers, from
# the addon on the mock client, so nothing about the prompt is restated there
# to go stale. What --strict adds is refusing, rather than drawing, a picture
# that would show something other than what it claims: a state the addon cannot
# reach, the wrong person or reason on the prompt, a translation still in
# English, a script the face cannot draw. It needs Pillow and a CJK face, which
# this suite does not have, so it runs in ci.yml's images job -- and a strict
# run that could never refuse would pass there every time, so that job also
# shows it refusing an addon whose German was emptied. Checked here is that the
# job still does both.
_ci = open(os.path.join(ROOT, ".github", "workflows", "ci.yml"), encoding="utf-8").read()
_img = re.search(r"^  images:\n(.*?)(?=^  \w|\Z)", _ci, re.M | re.S)
_img = _img.group(1) if _img else ""
_ss_bad = 0
if not re.search(r"make-screenshots\.py --strict\s*$", _img, re.M):
    print("  ci.yml's images job does not run make-screenshots.py --strict -- a picture"
          " of something the addon no longer builds would be drawn and pass")
    _ss_bad += 1
# The grep for the refusal's own words, not the phrase anywhere: the job's
# comments use it too.
if (not re.search(r"make-screenshots\.py --strict --addon", _img)
        or not re.search(r'^\s*grep -q "still in English"', _img, re.M)):
    print("  ci.yml's images job no longer shows --strict refusing an emptied translation"
          " -- a strict run that cannot fail would pass unnoticed")
    _ss_bad += 1
fail += _ss_bad
if not _ss_bad:
    print("  ok  CI draws the listing images strictly, and shows strict refusing")

print("\n== the listings tell the moment first ==")
# The gallery's order, titles, descriptions and alt text are GALLERY in
# tools/make-screenshots.py, a plain literal read here without Pillow. The
# galleries are filled by hand from .github/gallery.md and
# .github/media/UPLOAD.md, so both have to follow it row for row; and the
# first picture on every page a browsing player lands on (the README and the
# two descriptions) is GALLERY's first, the moment the addon is for. The
# 2026-11-15 review found that first picture showing only what happens after
# the press, so the hero is held to drawing the prompt before it as well.
import ast as _ast
_ms = open(os.path.join(ROOT, "tools", "make-screenshots.py"), encoding="utf-8").read()
_gallery = []
for _node in _ast.parse(_ms).body:
    if isinstance(_node, _ast.Assign) and getattr(_node.targets[0], "id", None) == "GALLERY":
        _gallery = _ast.literal_eval(_node.value)
_lf_bad = 0
_GH = os.path.join(ROOT, ".github")
_pages = {
    "README.md": open(os.path.join(ROOT, "README.md"), encoding="utf-8").read(),
    "curseforge-description.md": open(os.path.join(_GH, "curseforge-description.md"), encoding="utf-8").read(),
    "wago-description.md": open(os.path.join(_GH, "wago-description.md"), encoding="utf-8").read(),
}
# Every picture a page shows, in order, with its alt text: <img src alt> on
# the README, ![alt](url) in the descriptions.
_PIC = re.compile(r'<img src="\.github/media/(?P<f1>[^"]+)" alt="(?P<a1>[^"]*)"'
                  r'|!\[(?P<a2>[^\]]*)\]\([^)]*/media/(?P<f2>[^)/]+)\)')
_shown = {_name: [(m.group("f1") or m.group("f2"),
                   m.group("a1") if m.group("f1") else m.group("a2"))
                  for m in _PIC.finditer(_text)]
          for _name, _text in _pages.items()}
# The banner is the page's title art, not a gallery picture: it may stand at
# the very top of a page, above the moment, and nowhere else. Anywhere below
# the first picture it is held to GALLERY like any other.
_TITLE_ART = ("manners-how.jpg",)
for _name, _pics in _shown.items():
    while _pics and _pics[0][0] in _TITLE_ART:
        _pics.pop(0)
if not _gallery:
    print("  tools/make-screenshots.py has no GALLERY literal to hold the listings to")
    _lf_bad += 1
else:
    _rows = [(f, t, d) for f, t, d, _ in _gallery]

    def _table(path):
        out = []
        for line in open(path, encoding="utf-8").read().splitlines():
            m = re.match(r"^\|\s*(?:\d+\s*\|\s*)?`([^`]+)`\s*\|\s*(.*?)\s*\|\s*(.*?)\s*\|\s*$", line)
            if m:
                out.append(m.groups())
        return out
    for _rel in ("gallery.md", os.path.join("media", "UPLOAD.md")):
        _got = _table(os.path.join(_GH, _rel))
        if [g[0] for g in _got] != [r[0] for r in _rows]:
            print("  .github/%s lists the pictures as %s; GALLERY's order is %s"
                  % (_rel.replace(os.sep, "/"), ", ".join(g[0] for g in _got), ", ".join(r[0] for r in _rows)))
            _lf_bad += 1
        else:
            for _g, _r in zip(_got, _rows):
                if tuple(_g) != tuple(_r):
                    print("  .github/%s: %s's title or description is not GALLERY's"
                          % (_rel.replace(os.sep, "/"), _r[0]))
                    _lf_bad += 1
    for _name, _pics in _shown.items():
        if not _pics or _pics[0][0] != _gallery[0][0]:
            print("  %s's first picture is %s, not %s, the moment the addon is for"
                  % (_name, _pics[0][0] if _pics else "none", _gallery[0][0]))
            _lf_bad += 1
    _hero = re.search(r"^def picture_prompt\(.*?(?=^def )", _ms, re.M | re.S)
    if not _hero or 'prompt_layer("shot-hero-before"' not in _hero.group(0):
        print("  make-screenshots.py's first picture no longer draws the prompt before the press"
              " (shot-hero-before), only what happens after it")
        _lf_bad += 1
fail += _lf_bad
if not _lf_bad:
    print("  ok  %d pictures in one order on the gallery and the upload list,"
          " the moment first on every page" % len(_gallery))

print("\n== the listings name what ships ==")
# 1.11.25 shipped with profiles that switch by themselves as its highlight,
# and neither listing said so (the 2026-11-15 review). What a player deciding
# whether to install looks for, each said where a browser reads in the first
# seconds: the CurseForge description's opening (down to What you see), the
# README's (down to Installing) and the whole of Wago's short page. A
# headline that ships later belongs here too. The summary, the one line
# CurseForge's search shows, says what the addon is for, on one short line.
_HEADLINES = [
    ("buffing back with one press", r"one press"),
    ("resurrection", r"resurrect"),
    ("cures", r"\bcures?\b"),
    ("courtesies on request", r"courtes"),
    ("a blessing for each class", r"blessing for each class"),
    ("profiles that switch by themselves", r"profiles? that switch(es)? by themselves"),
    ("the profile manager's Undo", r"\*Undo\*"),
    ("pages in parts with painted icons", r"painted (page )?icons?"),
    ("the Forsaken's In character lines", r"Forsaken"),
]
_hl_bad = 0
_opening = {
    "README.md's opening": _pages["README.md"].split("\n## Installing", 1)[0],
    "curseforge-description.md's opening":
        _pages["curseforge-description.md"].split("\n### What you see", 1)[0],
    "wago-description.md": _pages["wago-description.md"],
}
for _where, _text in _opening.items():
    for _what, _pattern in _HEADLINES:
        if not re.search(_pattern, _text, re.I if _pattern != r"\*Undo\*" else 0):
            print("  %s does not mention %s" % (_where, _what))
            _hl_bad += 1
_summary = open(os.path.join(_GH, "curseforge-summary.txt"), encoding="utf-8").read().strip()
if "\n" in _summary or len(_summary) > 150:
    print("  curseforge-summary.txt is %d characters on %d line(s); the search results show one"
          " short line (150 at most)" % (len(_summary), _summary.count("\n") + 1))
    _hl_bad += 1
if not re.search(r"buff\w* (them|you) back|buffs? back", _summary, re.I):
    print("  curseforge-summary.txt does not say what the addon is for: buffing back whoever buffed you")
    _hl_bad += 1
fail += _hl_bad
if not _hl_bad:
    print("  ok  %d headline features on every page, the summary one line of %d characters"
          % (len(_HEADLINES), len(_summary)))

print("\n== the listings' small facts are the addon's ==")
# Small things that had gone stale and undercut trust (the 2026-11-15
# review): a picture described as another page than it shows (the README's
# alt text for the options window named Who to buff; the picture is Start
# here), "nearby" where the addon says "passer-by", a count of looks or of
# In character lines that the addon has outgrown. Every alt text is
# GALLERY's; the counts are read from the addon.
_sf_bad = 0
_alts = {g[0]: g[3] for g in _gallery}
for _name, _pics in _shown.items():
    for _file, _alt in _pics:
        if _file not in _alts:
            print("  %s shows %s, which is not in GALLERY" % (_name, _file))
            _sf_bad += 1
        elif _alt != _alts[_file]:
            print("  %s describes %s as %r; GALLERY says %r" % (_name, _file, _alt[:70], _alts[_file][:70]))
            _sf_bad += 1
_listing_text = {
    "curseforge-summary.txt": _summary,
    "curseforge-description.md": _pages["curseforge-description.md"],
    "wago-description.md": _pages["wago-description.md"],
    "gallery.md": open(os.path.join(_GH, "gallery.md"), encoding="utf-8").read(),
}
for _name, _text in _listing_text.items():
    _m = re.search(r"\bnearby\b", _text, re.I)
    if _m:
        print("  %s says %r; the addon's word is passer-by" % (_name, _text[max(0, _m.start() - 30):_m.end() + 10]))
        _sf_bad += 1
# The looks: the three Prompt/Panel.lua draws (NATIVE in Looks/Looks.lua) and
# every Looks.Register.
_looks_src = open(os.path.join(ROOT, "Looks", "Looks.lua"), encoding="utf-8").read()
_native = re.search(r"^local NATIVE = \{(.*?)^\}", _looks_src, re.M | re.S)
_nlooks = len(re.findall(r"^\t(\w+) = \{", _native.group(1), re.M)) if _native else 0
for _f in sorted(os.listdir(os.path.join(ROOT, "Looks"))):
    if _f.endswith(".lua"):
        _nlooks += len(re.findall(r'^local \w+ = ns\.Looks\.Register\("',
                                  open(os.path.join(ROOT, "Looks", _f), encoding="utf-8").read(), re.M))
# And the plain painted looks, registered from one table (Looks/Plain.lua).
_nlooks += len(re.findall(r'^	\{ key = "', open(os.path.join(ROOT, "Looks", "Plain.lua"), encoding="utf-8").read(), re.M))
_WORDS = {w: i for i, w in enumerate(
    "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen"
    " sixteen seventeen eighteen nineteen twenty twenty-one twenty-two twenty-three twenty-four"
    " twenty-five twenty-six twenty-seven twenty-eight twenty-nine thirty thirty-one thirty-two"
    " thirty-three thirty-four thirty-five".split())}
_said = dict(_listing_text, **{"README.md": _pages["README.md"]})
for _name, _text in _said.items():
    for _m in re.finditer(r"\b([A-Za-z-]+) looks\b", _text):
        _n = _WORDS.get(_m.group(1).lower())
        if _n is not None and _n != _nlooks:
            print("  %s says %s looks; the addon has %d" % (_name, _m.group(1), _nlooks))
            _sf_bad += 1
# The In character lines: every line of its pools, RP.RACE down to RP.LEGACY.
_ph = open(os.path.join(ROOT, "Phrases.lua"), encoding="utf-8").read()
_a, _b = _ph.find("\nRP.RACE = {"), _ph.find("\nRP.LEGACY = {")
_nlines = len(set(re.findall(r'L\["((?:[^"\\]|\\.)*)"\]', _ph[_a:_b]))) if 0 <= _a < _b else 0
for _name, _text in _said.items():
    for _m in re.finditer(r"over (\w+) thousand lines", _text):
        _k = _WORDS.get(_m.group(1).lower())
        if _k is None or not (_k * 1000 <= _nlines < (_k + 1) * 1000):
            print("  %s says over %s thousand In character lines; the set has %d"
                  % (_name, _m.group(1), _nlines))
            _sf_bad += 1
fail += _sf_bad
if not _sf_bad:
    print("  ok  every picture's alt text is GALLERY's, no 'nearby', %d looks and %d In character"
          " lines as said" % (_nlooks, _nlines))

print("\n== version consistency ==")
# Every toc carries a Version line -- the source and each generated one -- and
# setversion.py used to write exactly one. A bump that reaches the source and
# leaves the generated ones on the old number is the same mismatch setversion.py was written to prevent, arriving
# from a direction it did not know about -- and CurseForge would publish the
# flavour builds under a version that never existed.
build = re.search(r'ns\.BUILD = "([^"]+)"',
                  open(os.path.join(ROOT, "Prompt", "Prompt.lua"), encoding="utf-8").read())
# A top heading of "Unreleased" is work sitting in the log ahead of a bump, and
# is the one case where the three are meant to disagree: the toc still names
# what shipped. Compare against the newest heading that names a version, and
# say that is what is happening rather than reporting a mismatch nobody should
# act on. setversion.py renames whatever the top heading says, so a bump turns
# this back into the ordinary case by itself.
headings = re.findall(r"^## (\S+)", open(os.path.join(ROOT, "CHANGELOG.md"),
                                          encoding="utf-8").read(), re.M)
pending = bool(headings) and headings[0].lower() == "unreleased"
released = next((h for h in headings if h.lower() != "unreleased"), None)

versions = {
    "ns.BUILD": build.group(1) if build else None,
    "changelog": released,
}
for name, text in sorted(tocs.items()):
    found = re.search(r"^## Version:\s*(\S+)", text, re.M)
    versions[name] = found.group(1) if found else None
for k, v in versions.items():
    print("  %-20s %s" % (k, v))
if pending:
    print("  (changelog has an Unreleased section above it -- nothing tagged yet)")
if len(set(versions.values())) != 1:
    print("  MISMATCH -- a log that names the wrong build wastes an hour")
    fail += 1
if not headings:
    print("  the changelog has no version heading at all")
    fail += 1

# Something put on the shared namespace and never read back is either a
# half-finished feature or the remains of a finished one, and both read as
# working code. ns.clicks survived three releases as a counter nobody printed.
print("\n== namespace symbols nothing reads ==")
READERS = OURS + [os.path.join("tests", f) for f in
                  ("scenarios.lua", "harness.lua", "mockapi.lua")]
reader_src = "\n".join(open(os.path.join(ROOT, f), encoding="utf-8").read()
                       for f in READERS if os.path.exists(os.path.join(ROOT, f)))
declared = set()
for f in OURS:
    s = open(os.path.join(ROOT, f), encoding="utf-8").read()
    declared |= set(re.findall(r"\bns\.([A-Za-z_]\w*)\s*=", s))
    declared |= set(re.findall(r"\bfunction\s+ns\.([A-Za-z_]\w*)", s))

reader_lines = reader_src.splitlines()


def writes_only(line, name):
    """True when this line assigns ns.<name> and does nothing else with it.

    A read-modify-write -- ns.clicks = (ns.clicks or 0) + 1 -- is not somebody
    reading the value, so the whole line goes, right-hand side included."""
    # The first genuine assignment, so ~= < = > = and == are not mistaken for one.
    assign = re.search(r"(?<![=~<>])=(?!=)", line)
    if not assign:
        return False
    return re.search(r"\bns\." + name + r"\b", line[:assign.start()]) is not None


unread = []
for name in sorted(declared):
    pattern = re.compile(r"\bns\." + name + r"\b")
    definition = re.compile(r"\bfunction\s+ns\." + name + r"\b")
    read = False
    for line in reader_lines:
        if not pattern.search(line) or definition.search(line):
            continue
        if writes_only(line, name):
            continue
        read = True
        break
    if not read:
        unread.append(name)
for name in unread:
    print("  WRITE-ONLY ns.%s -- delete it, or use it" % name)
    fail += 1
print("  %d namespace symbols, %d nothing reads" % (len(declared), len(unread)))

print("\n== translations ==")
# See tools/locale_keys.py for what is checked and why. A translation that
# breaks a format string fails only for players in that language, which is
# exactly where nobody testing in English would ever notice it.
for path in sorted(glob.glob(os.path.join(ROOT, "Locales", "*.lua"))):
    lua_ok(path)
import locale_keys
_problems, _summary = locale_keys.audit()
for _line in _problems:
    print("  " + _line)
    fail += 1
print("  " + ", ".join(_summary))

print("\n== the main scenario file off Forever ==")
# tests/scenarios.lua is one chunk: a block that throws outside a scenario's own
# protection ends the file there, and everything after it never runs. On Mists
# and retail it stopped at block 16 (FindBuff("PALADIN", "wisdom") is nil
# there), 299 scenario loads early, and the baselines took the abort for a
# known red. Every block about a buff another client lacks now asks hasBuffs
# and is a skip there: those blocks are run here as mists and as mainline,
# narrowed to them (two seconds each), and must not throw past their guard.
# And tools/check.py --release must hold the whole-suite baselines of the four
# other clients, the one gate that sees a regression off Forever.
import subprocess
_main = open(os.path.join(ROOT, "tests", "scenarios.lua"), encoding="utf-8").read().split("\n")
_guarded = []
for _i, _line in enumerate(_main):
    if "hasBuffs(" in _line and "local function" not in _line:
        for _j in range(_i, max(0, _i - 3), -1):
            _m = re.search(r'load\("([^"]+)"\)', _main[_j])
            if _m:
                _guarded.append(_m.group(1))
                break
_before = fail
if len(_guarded) < 33:
    print("  only %d blocks of scenarios.lua ask hasBuffs by name (were 33): a guard was lost" % len(_guarded))
    fail += 1
_args = []
for _n in _guarded:
    _args += ["--scenario", _n]
_env = dict(os.environ, MANNERS_SCENARIO_JOBS="1", PYTHONIOENCODING="utf-8")
for _flavour in ("mists", "mainline"):
    _r = subprocess.run([sys.executable, os.path.join(ROOT, "tests", "runscenarios.py"), "--flavour", _flavour,
                         "--file", "scenarios.lua"] + _args, capture_output=True, text=True,
                        encoding="utf-8", errors="replace", env=_env)
    for _l in (_r.stdout + _r.stderr).splitlines():
        if _l.startswith("SCENARIO HARNESS ERROR") or "Traceback" in _l:
            print("  as %s: %s" % (_flavour, _l))
            fail += 1
sys.path.insert(0, os.path.join(ROOT, "tools"))
try:
    import check as _check
    _src = open(os.path.join(ROOT, "tools", "check.py"), encoding="utf-8").read()
    if "args.lint = args.flavours = args.anchors = args.baselines = True" not in _src \
            or "rest.extend(baseline_steps())" not in _src:
        print("  check.py --release no longer runs --baselines")
        fail += 1
    _names = [st.name for st in _check.baseline_steps()]
    for _client in ("vanilla", "tbc", "mists", "mainline"):
        _have = [n for n in _names if n.startswith(_client + ": whole suite ")]
        if len(_have) != _check.BASELINE_PARTS:
            print("  check.py --baselines runs %d of %d pieces of %s's whole suite against its baseline"
                  % (len(_have), _check.BASELINE_PARTS, _client))
            fail += 1
finally:
    sys.path.pop(0)
if fail == _before:
    print("  clean")

print("\n== package install keeps the release and its libraries ==")
_package = subprocess.run(
    [sys.executable, os.path.join(ROOT, "tools", "install_package.py"), "--selftest"],
    capture_output=True, text=True, encoding="utf-8", errors="replace")
if _package.returncode:
    for _line in (_package.stdout + _package.stderr).splitlines():
        if "package-install:" in _line or "libraries:" in _line:
            print("  " + _line)
    fail += 1
else:
    print("  " + _package.stdout.strip())

_services = subprocess.run(
    [sys.executable, os.path.join(ROOT, "tools", "audit_services.py"), "--selftest"],
    capture_output=True, text=True, encoding="utf-8", errors="replace")
if _services.returncode:
    print("  " + (_services.stdout + _services.stderr).strip())
    fail += 1
else:
    print("  " + _services.stdout.strip())

print("\n== shipped Lua has no new unused locals ==")
_unused = subprocess.run(
    [sys.executable, os.path.join(ROOT, "tools", "unused_lua.py")],
    capture_output=True, text=True, encoding="utf-8", errors="replace")
if _unused.returncode:
    for _line in (_unused.stdout + _unused.stderr).splitlines():
        if "unused local" in _line or "unused-lua:" in _line:
            print("  " + _line)
    fail += 1
else:
    print("  " + _unused.stdout.strip())

print("\n== stale names ==")
allsrc = "\n".join(open(os.path.join(ROOT, f), encoding="utf-8").read() for f in OURS) + toc
for bad_name in ["ArcaneManners", "ArcaneMannersDB", "ARCANEMANNERS"]:
    if bad_name in allsrc:
        print("  STILL PRESENT %s" % bad_name)
        fail += 1
print("  clean" if not fail else "")

print("\nRESULT:", "FAIL (%d)" % fail if fail else "all checks passed")
sys.exit(1 if fail else 0)
