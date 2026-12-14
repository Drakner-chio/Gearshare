-- GearShare tests. Run from the repo root: lua5.1 tests/run.lua

local function STEP(name) LOG[#LOG + 1] = "STEP " .. name end
local function check(cond, msg) if not cond then error(msg or "check failed", 2) end end
local function near(a, b, eps) return a and b and math.abs(a - b) <= (eps or 1e-6) end
local function logHas(text)
    for i = #LOG, 1, -1 do if LOG[i]:find(text, 1, true) then return true end end
    return false
end

---------------------------------------------------------------------------
-- The items of the tests
---------------------------------------------------------------------------
ITEMS = {
    [100] = { name = "Old Helm", equipLoc = "INVTYPE_HEAD", ilvl = 30, values = { A = 100, B = 80 } },
    [101] = { name = "New Helm", equipLoc = "INVTYPE_HEAD", ilvl = 33, values = { A = 110, B = 96 } },
    [102] = { name = "Cloth Hood", equipLoc = "INVTYPE_HEAD", ilvl = 40, values = { A = 50, B = 50 }, armorOK = false },
    [110] = { name = "Ring One", equipLoc = "INVTYPE_FINGER", ilvl = 30, values = { A = 40 } },
    [111] = { name = "Ring Two", equipLoc = "INVTYPE_FINGER", ilvl = 28, values = { A = 20 } },
    [112] = { name = "New Ring", equipLoc = "INVTYPE_FINGER", ilvl = 32, values = { A = 30 } },
    [120] = { name = "Sword", equipLoc = "INVTYPE_WEAPON", ilvl = 30, values = { A = 60 } },
    [121] = { name = "Shield", equipLoc = "INVTYPE_SHIELD", ilvl = 30, values = { A = 40 } },
    [122] = { name = "Greataxe", equipLoc = "INVTYPE_2HWEAPON", ilvl = 33, values = { A = 120 } },
    [123] = { name = "Big Shield", equipLoc = "INVTYPE_SHIELD", ilvl = 35, values = { A = 70 } },
    [124] = { name = "New Sword", equipLoc = "INVTYPE_WEAPON", ilvl = 34, values = { A = 72 } },
    [130] = { name = "Boots", equipLoc = "INVTYPE_FEET", ilvl = 31, values = { A = 50 } },
    [140] = { name = "Odd Trinket", equipLoc = "INVTYPE_TRINKET", ilvl = 35, values = {} },
    [141] = { name = "Worn Trinket", equipLoc = "INVTYPE_TRINKET", ilvl = 30, values = {} },
    [142] = { name = "Worn Trinket 2", equipLoc = "INVTYPE_TRINKET", ilvl = 32, values = {} },
    [150] = { name = "Potion", equipLoc = "", ilvl = 1 },
    [7719] = { name = "Raging Berserker's Helm", equipLoc = "INVTYPE_HEAD", ilvl = 42, values = { A = 130, B = 90 } },
}
local function wear()
    WORN = {
        [1] = "item:100::::::::30:71", [11] = "item:110::::::::30:71", [12] = "item:111::::::::30:71",
        [13] = "item:141::::::::30:71", [14] = "item:142::::::::30:71",
        [16] = "item:120::::::::30:71", [17] = "item:121::::::::30:71",
    }
end
wear()
InstallPawn({ "A", "B" })

local ns = LoadAddon(".")
FireEvent("ADDON_LOADED", "GearShare")
check(ns.db and ns.db.autoShow == true, "settings are made with their defaults")
local G, Loot, Comm = ns.Gear, ns.Loot, ns.Comm
local function eval(id, canNeed) return G.Evaluate(MakeLink("item:" .. id .. "::::::::30:71"), canNeed) end

---------------------------------------------------------------------------
STEP("item keys are the same in every client")
local mine = "item:101:0:0:0:0:0:0:123456:30:71:0:0:0"
local theirs = "item:101:0:0:0:0:0:0:987654:28:262:0:0:0"
check(Loot.Key(mine) == Loot.Key(theirs), "level, spec and unique ID don't change the key")
check(Loot.Normalize(mine) == Loot.Normalize(theirs), "nor the item string that is sent")
check(Loot.Key("item:101:0:0:0:0:0:-12:1") ~= Loot.Key("item:101:0:0:0:0:0:-14:1"), "a random suffix does")
check(Loot.Key("item:101::::::::30:71::5:2:400:401") ~= Loot.Key("item:101::::::::30:71::5:1:400"), "bonus IDs do")
check(Loot.Key("item:101::::::::30:71::5:2:400:401") == "101:0:400,401", "key: id, suffix, bonus IDs")
check(Loot.ItemStringOf(MakeLink("item:101::::::::30:71")) == "item:101::::::::30:71", "item string out of a link")

---------------------------------------------------------------------------
STEP("rating: the best Pawn scale against what I wear")
local r = eval(101)
check(r.status == "U", "a better helm is an upgrade")
check(near(r.pct, 20), "scale B gains 20 % (A only 10 %): the best scale counts, got " .. tostring(r.pct))
check(r.scale == "Scale B", "and its name comes along")
check(r.ilvl == 3 and r.slot == 1, "item level difference and slot")

r = eval(100)
check(r.status == "S" and r.pct == 0, "the helm I wear is no upgrade")

r = eval(102)
check(r.status == "X" and r.reason == "armor", "Pawn says: not my armor type")
r = eval(101, false)
check(r.status == "X" and r.reason == "need", "I can't roll need on it")
r = eval(150)
check(r.status == "-", "a potion is nothing you wear")

r = eval(112)
check(r.status == "U" and near(r.pct, 50), "a ring is measured against the weaker ring (20 -> 30 = +50 %)")
check(r.slot == 12, "and would go where the weaker one is")

r = eval(130)
check(r.status == "E" and r.slot == 8, "boots where I have none fill an empty slot")

r = eval(140)
check(r.status == "U" and near(r.pct, 5 / 30 * 100), "a trinket Pawn can't score: the item level decides, against the weaker one")
check(r.scale == nil, "and no scale is named then")

---------------------------------------------------------------------------
STEP("rating: weapons")
r = eval(122)
check(r.status == "U" and r.slot == 16, "two-hander against sword + shield together")
check(near(r.pct, 20), "120 against 60 + 40 = +20 %, got " .. tostring(r.pct))
r = eval(124)
check(near(r.pct, 20) and r.slot == 16, "a one-hander against the main hand when not dual wielding")
r = eval(123)
check(near(r.pct, 75) and r.slot == 17, "a shield against the shield")

WORN[16], WORN[17] = "item:122::::::::30:71", nil
r = eval(123)
check(near(r.pct, (70 - 60) / 60 * 100), "a shield next to a two-hander: against half of it")
r = eval(124)
check(near(r.pct, 20), "a one-hander next to a two-hander too: 72 against 60")

WORN[16], WORN[17] = "item:120::::::::30:71", "item:124::::::::30:71"
DUAL_WIELD = true
ITEMS[125] = { name = "Third Sword", equipLoc = "INVTYPE_WEAPON", ilvl = 34, values = { A = 66 } }
r = eval(125)
check(r.slot == 16 and near(r.pct, 10), "dual wielding: against the weaker weapon")
DUAL_WIELD = false
wear()

---------------------------------------------------------------------------
STEP("rating: waits for item data, works without Pawn")
NOT_LOADED[101] = true
local r1, why = eval(101)
check(r1 == nil and why == "wait", "not loaded yet: wait")
NOT_LOADED[101] = nil
NOT_LOADED[100] = true
r1, why = eval(101)
check(r1 == nil and why == "wait", "the worn helm not loaded yet: wait too")
NOT_LOADED[100] = nil

RemovePawn()
r = eval(101)
check(r.status == "U" and near(r.pct, 10) and r.scale == nil, "without Pawn the item level decides (30 -> 33)")
r = eval(102)
check(r.status == "U", "without Pawn nothing knows the armor type")
InstallPawn({ "A", "B" })

---------------------------------------------------------------------------
STEP("Pawn still loading")
PAWN_READY = false
check(not G.HasPawn() and eval(101).scale == nil, "Pawn not ready yet: item level")
PAWN_READY = true
check(G.HasPawn(), "ready: Pawn")

---------------------------------------------------------------------------
STEP("rating with Naowh Forever's stat weights")
InstallNaowh()
r = eval(101)
check(r.scale == "Scale B", "automatic: Pawn first while it is there")
ns.db.source = "naowh"
r = eval(101)
check(r.status == "U" and near(r.pct, 10) and r.scale == "Naowh: Arms", "Naowh chosen: its weights, slot against slot (100 -> 110)")
r = eval(102)
check(r.status == "X" and r.reason == "armor", "Naowh says: not for this class")
r = eval(124)
check(near(r.pct, 20) and r.slot == 16, "weapons the same way")
ns.db.source = "pawn"
check(eval(101).scale == "Scale B", "Pawn chosen: Pawn")
ns.db.source = "auto"
RemovePawn()
r = eval(101)
check(r.scale == "Naowh: Arms", "automatic without Pawn: Naowh")
check(G.Snapshot()[1].score == 100, "gear scores come from Naowh then too")
ns.db.source = "pawn"
check(eval(101).scale == "Naowh: Arms", "Pawn chosen but missing: Naowh after all")
ns.db.source = "auto"
InstallPawn({ "A", "B" })

BIS[101] = 1
r = eval(101)
check(r.bis == 1, "a drop on my Naowh BiS list says so")
r = eval(101, false)
check(r.bis == 1 and r.status == "X", "even when I can't roll need on it")
BIS[101] = nil
check(eval(101).bis == nil, "not on the list: nothing")
local keep = NaowhForever
RemoveNaowh()
check(G.HasNaowh(), "Naowh's global gone after loading: still found (kept)")
NaowhForever = keep

---------------------------------------------------------------------------
STEP("gear messages")
local snap = G.Snapshot()
check(#snap == 16, "16 slots shared")
local msgs = Comm.GearMessages(snap)
for _, m in ipairs(msgs) do check(#m <= 250, "a gear message fits") end
-- lots of big numbers still fit
for _, e in ipairs(snap) do e.itemID, e.ilvl, e.score = 234567, 640, 12345.6 end
msgs = Comm.GearMessages(snap)
check(#msgs >= 2, "and are split when needed")
for _, m in ipairs(msgs) do check(#m <= 250, "every part fits") end
for _, m in ipairs(msgs) do Comm.Receive(m, "Thrall-MyRealm") end
local th = ns.members.Thrall
check(th and th.gear[1].itemID == 234567 and th.gear[1].ilvl == 640 and near(th.gear[1].score, 12345.6), "gear arrives whole")
check(th.gear[18] == nil and th.gear[17].itemID == 234567, "every slot of it")
Comm.Receive("G^8:0:0:", "Thrall-MyRealm")
check(th.gear[8] == false, "an empty slot is sent as empty")
Comm.Receive("G^1:100:30:", SECRET)
check(ns.members[SECRET] == nil, "a hidden sender is ignored")

---------------------------------------------------------------------------
STEP("a roll: rate, send, show")
GROUP = { { name = "Thrall", class = "SHAMAN" }, { name = "Jaina", class = "MAGE" }, { name = "Varian", class = "WARRIOR" } }
FireEvent("GROUP_ROSTER_UPDATE")
check(ns.members.Thrall, "people still in the group are kept")
Comm.Receive("H^1^0.1.0", "Thrall-MyRealm")
Comm.Receive("H^1^0.1.0", "Varian")
RunTimers(5)
SENT = {}
ROLLS[7] = { "item:101::::::::30:71" }
FireEvent("START_LOOT_ROLL", 7, 60000)
RunTimers(1)
local d = Loot.drops[1]
check(d and d.key == "101:0:", "the drop is listed")
check(d.results.Alex and d.results.Alex.status == "U", "and I rated it")
local sentE
for _, m in ipairs(SENT) do if m.text:sub(1, 2) == "E^" then sentE = m end end
check(sentE and sentE.channel == "PARTY", "my verdict went to the party")
check(sentE.text == "E^item:101^U^20.0^3^Scale B^^^", "as one short line: " .. tostring(sentE and sentE.text))
check(GearShareLootFrame and GearShareLootFrame:IsShown(), "the loot window opened by itself")

-- the others answer (Thrall's client saw the drop with his own level and spec)
Comm.Receive("E^item:101::::::::28:262^U^35.5^5^Enhancement^^1", "Thrall-MyRealm")
Comm.Receive("E^item:101^X^^^^armor", "Varian")
RunTimers(1)
check(#Loot.drops == 1, "their verdicts land on the same drop")
local rank = Loot.Ranking(d)
check(rank[1].name == "Thrall" and rank[2].name == "Alex", "biggest upgrade first")
check(rank[3].name == "Varian" and rank[3].kind == "X", "then who can't use it")
check(rank[4].name == "Jaina" and rank[4].kind == "none", "Jaina has no GearShare: last")
local text = AllText(GearShareLootFrame)
check(text:find("+35.5 %", 1, true) and text:find("wrong armor", 1, true) and text:find("no GearShare", 1, true), "the window shows it all")
check(text:find("Enhancement", 1, true), "with the scale")
check(d.results.Thrall.bis == 1 and text:find("BiS", 1, true), "and Thrall's BiS star")
Comm.Receive("E^item:101^X^^^^armor", "Varian")
check(d.results.Varian.bis == nil, "an older GearShare without the field: no star")

-- an item that is new to me (no roll window for me): I rate it as well
SENT = {}
Comm.Receive("E^item:130^E^^31^^", "Thrall-MyRealm")
RunTimers(1)
local boots = Loot.byKey["130:0:"]
check(boots and boots.results.Alex and boots.results.Alex.status == "E", "I rated the boots too")
check(#SENT == 1 and SENT[1].text:find("^E%^item:130"), "and sent it")
check(Loot.Ranking(boots)[1].kind == "E", "an empty slot ranks first")

-- a potion verdict is no drop
Comm.Receive("E^item:150^U^5^1^^", "Thrall-MyRealm")
RunTimers(1)
check(Loot.byKey["150:0:"] == nil or Loot.byKey["150:0:"].results.Thrall, "a potion is not rated by me")

---------------------------------------------------------------------------
STEP("from which quality on")
ITEMS[160] = { name = "Green Gloves", equipLoc = "INVTYPE_HAND", ilvl = 30, values = { A = 30 }, quality = 2 }
ns.db.minQuality = 3
GearShareLootFrame:Hide()
SENT = {}
ROLLS[8] = { "item:160::::::::30:71" }
FireEvent("START_LOOT_ROLL", 8, 60000)
RunTimers(1)
local gloves = Loot.byKey["160:0:"]
check(gloves and gloves.results.Alex, "a green drop is still rated")
check(#SENT == 1 and SENT[1].text:find("^E%^item:160"), "and my verdict goes to the group")
check(not GearShareLootFrame:IsShown(), "but the window doesn't open for it (rare and up)")
ns.LootWindow:Open()
RunTimers(1)
check(not AllText(GearShareLootFrame):find("Green Gloves", 1, true), "nor lists it")
check(AllText(GearShareLootFrame):find("New Helm", 1, true), "the epic helm is still there")
ns.db.minQuality = 2
ns.LootWindow:Refresh()
RunTimers(1)
check(AllText(GearShareLootFrame):find("Green Gloves", 1, true), "uncommon and up: there it is")

---------------------------------------------------------------------------
STEP("wishlist")
FireEvent("PLAYER_LOGIN")
local Wish = ns.Wish
local bootsLink = MakeLink("item:130::::::::30:71")
HandleModifiedItemClick(bootsLink)
check(not Wish.On(130), "a plain click does nothing")
CTRL, ALT = true, true
HandleModifiedItemClick(bootsLink)
check(Wish.On(130) == "gs", "Ctrl+Alt+click: on the wishlist")
check(GearShareCharDB.wish[130].slot == 8, "with its slot")
HandleModifiedItemClick(bootsLink)
check(not Wish.On(130), "again: off")
-- from the game's journal: the boss comes along
EncounterJournal = CreateFrame("Frame", "EncounterJournal")
EncounterJournal.instanceID, EncounterJournal.encounterID = 63, 89
JOURNAL = { instance = "The Deadmines", boss = "Sneed" }
HandleModifiedItemClick(bootsLink)
CTRL, ALT = false, false
EncounterJournal:Hide()
JOURNAL = nil
check(Wish.SourceOf(130).instance == "The Deadmines" and Wish.SourceOf(130).boss == "Sneed", "the journal tells where from")
-- key binding over a tooltip
TOOLTIP_ITEM = MakeLink("item:112::::::::30:71")
GameTooltip.__shown = true
GearShare_WishHovered()
check(Wish.On(112) == "gs", "the key binding takes the item under the mouse")
check(Wish.SourceOf(112) == nil, "where from: not known")
-- tooltip line
check(ShowTooltipFor(bootsLink):find("On your wishlist (GearShare)", 1, true), "a line on the tooltip")
check(not ShowTooltipFor(MakeLink("item:101")):find("wishlist", 1, true), "not on items off the list")
-- OneForAll's wishlist counts too
OneForAllCharDB = { wishlist = { [123] = true, ["ench:1"] = true } }
check(Wish.On(123) == "ofa", "OneForAll's wishlist counts")
check(ShowTooltipFor(MakeLink("item:123")):find("(OneForAll)", 1, true), "and says so on the tooltip")
ns.db.useOneForAll = false
check(not Wish.On(123), "unless switched off")
ns.db.useOneForAll = true
-- it's in my verdict and in everyone's ranking
check(eval(130).wish == 1 and eval(101).wish == nil, "verdicts say wish")
SENT = {}
Comm.Receive("C^item:130", "Varian")
RunTimers(2)
check(SENT[1] and SENT[1].text:find("%^1$"), "and send it: " .. tostring(SENT[1] and SENT[1].text))
Comm.Receive("E^item:130^U^5.0^2^Arms^^^1", "Varian")
local bootsDrop = Loot.byKey["130:0:"]
check(bootsDrop.results.Varian.wish == 1, "a wish arrives")
check(Loot.BisTag(bootsDrop.results.Varian):find("wish", 1, true), "and shows as a star")
-- learning where drops come from
IN_INSTANCE = "Shadowfang Keep"
FireEvent("ENCOUNTER_END", 1069, "Arugal", 1, 5, 1)
ROLLS[9] = { "item:112::::::::30:71" }
FireEvent("START_LOOT_ROLL", 9, 60000)
RunTimers(1)
IN_INSTANCE = nil
check(Wish.SourceOf(112).instance == "Shadowfang Keep" and Wish.SourceOf(112).boss == "Arugal", "a drop teaches where it comes from")
-- the window
SlashCmdList.GEARSHARE("wish")
local wt = AllText(GearShareWishFrame)
check(GearShareWishFrame:IsShown(), "/gs wish opens the window")
check(wt:find("THE DEADMINES  ·  SNEED", 1, true) and wt:find("SHADOWFANG KEEP  ·  ARUGAL", 1, true), "grouped by instance and boss")
check(wt:find("Boots", 1, true) and wt:find("New Ring", 1, true) and wt:find("Big Shield", 1, true) and wt:find("(OneForAll)", 1, true), "mine and OneForAll's")
SlashCmdList.GEARSHARE("wish " .. MakeLink("item:112::::::::30:71"))
check(not Wish.On(112), "/gs wish [item]: off again")
check(not AllText(GearShareWishFrame):find("Shadowfang", 1, true), "and the window follows")

---------------------------------------------------------------------------
STEP("Foreverline: what goes out")
local FL = ns.Foreverline
local out = FL.Write()
check(out and out.format == 1 and out.locale == "enUS", "written with format and language")
local drop = out.drops[112]
check(drop.name == "New Ring" and drop.q == 4 and drop.i == 134400, "with the item's name, quality and icon")
check(drop and drop.iid == 33 and drop.eid == 1069 and drop.instance == "Shadowfang Keep" and drop.boss == "Arugal" and drop.n == 1,
    "a drop seen: instance and boss, by ID and name")
check(out.drops[130] == nil, "where an item comes from by the journal alone is not a drop seen")
local me = out.wishlists["Alex-MyRealm"]
check(me and me.name == "Alex" and me.class == "WARRIOR" and me.faction == "Horde", "my wishlist, with my character")
check(me.items[130] and me.items[130].from == "gs" and me.items[130].instance == "The Deadmines" and me.items[130].boss == "Sneed",
    "a wished item with where it comes from")
check(me.items[123] and me.items[123].from == "ofa", "OneForAll's wishes marked as such")
check(me.items[130].name == "Boots", "wishes with their name too")
local tt = me.items[130].tt
check(tt and tt[1][1] == "Boots" and tt[1][2] == "0070dd", "and their tooltip: the name in its colour")
check(tt[2][3] == "Plate" and tt[2][4] == "ffffff", "right-hand text too")
check(#tt == 3 and #tt[3][1] == 160 and tt[3][2] == "1eff00", "empty lines left out, long ones cut")
check(drop.tt and drop.tt[1][1] == "New Ring", "drops carry the tooltip as well")
NOT_LOADED[141] = true
check(FL.Tooltip(141, nil) == nil, "an item still loading: no tooltip yet")
NOT_LOADED[141] = nil
NOT_LOADED[130] = true
local fresh = FL.Write().wishlists["Alex-MyRealm"].items[130]
check(fresh.name == nil, "a name the game hasn't sent yet: left out")
NOT_LOADED[130] = nil
FireEvent("GET_ITEM_INFO_RECEIVED", 130)
RunTimers(3)
check(GearShareDB.foreverline.wishlists["Alex-MyRealm"].items[130].name == "Boots", "and written once it comes")
check(me.items[112] == nil, "taken off: gone")
GearShareDB.foreverline.wishlists["Twink-MyRealm"] = { name = "Twink", items = { [101] = {} } }
FL.Write()
check(GearShareDB.foreverline.wishlists["Twink-MyRealm"], "other characters' lists stay")
GearShareCharDB.shareWish = false
FL.Write()
check(GearShareDB.foreverline.wishlists["Alex-MyRealm"] == nil, "switched off: my list goes")
GearShareCharDB.shareWish = nil
ns.db.shareDrops = false
FL.Write()
check(GearShareDB.foreverline.drops == nil, "drops switched off")
ns.db.shareDrops = true
-- nothing to share: nothing written
local saveWish, saveSrc, saveFL = GearShareCharDB.wish, ns.db.sources, GearShareDB.foreverline
GearShareCharDB.wish, ns.db.sources, GearShareDB.foreverline, OneForAllCharDB = {}, {}, nil, nil
check(FL.LIVE, "Foreverline is live")
check(FL.Write() == nil and GearShareDB.foreverline == nil, "nothing to share: nothing there")
GearShareCharDB.wish, ns.db.sources = saveWish, saveSrc

---------------------------------------------------------------------------
STEP("Foreverline: what comes back")
check(Wish.SourceOf(140) == nil and not FL.HasData(), "no data addon: nothing")
ForeverlineData = { version = 1, gearshare = {
    drops = { [140] = { iid = 48, eid = 1, instance = { deDE = "Tiefschwarze Grotte", enUS = "Blackfathom Deeps" }, boss = { enUS = "Ghamoo-ra" } } },
    wishes = { [101] = { "Thrall", "Alex", "Jaina" } },
} }
local src = Wish.SourceOf(140)
check(src and src.instance == "Blackfathom Deeps" and src.boss == "Ghamoo-ra" and src.foreverline, "where the group saw it drop, in my language")
LOCALE = "deDE"
check(Wish.SourceOf(140).instance == "Tiefschwarze Grotte", "German client: the German name")
LOCALE = nil
local tip = ShowTooltipFor(MakeLink("item:101"))
check(tip:find("Also wished by: Thrall, Jaina", 1, true), "who else wants it, on the tooltip (not me): " .. tip)
GearShareCharDB.wish[140] = { slot = 13 }
SlashCmdList.GEARSHARE("wish")
SlashCmdList.GEARSHARE("wish")
check(AllText(GearShareWishFrame):find("BLACKFATHOM DEEPS  ·  GHAMOO-RA", 1, true), "the wishlist window groups by it")
GearShareCharDB.wish[140] = nil
ForeverlineData, OneForAllCharDB = nil, nil

---------------------------------------------------------------------------
STEP("Naowh's BiS list as wishes")
InstallNaowh()
NAOWH_LIST = { slots = { [1] = 7719, [11] = 112 }, extra = { [1] = { 102, 101 } } }
FireEvent("PLAYER_LOGIN")
FAKE_TIME = FAKE_TIME + 5
check(Wish.On(7719) == "naowh" and Wish.Naowh()[7719].rank == 1, "my Naowh BiS counts as a wish")
check(Wish.Naowh()[101].rank == 3 and Wish.Naowh()[101].slot == 1, "backups with their rank")
check(ShowTooltipFor(MakeLink("item:7719")):find("On your BiS list (Naowh)", 1, true), "said on the tooltip")
check(eval(7719).wish == nil, "a Naowh pick shows as BiS in the ranking, not as a wish too")
GearShareWishFrame:Hide()
SlashCmdList.GEARSHARE("wish")
local wn = AllText(GearShareWishFrame)
check(wn:find("Raging Berserker's Helm", 1, true) and wn:find("BiS|r |cff8a909b(Naowh)", 1, true), "in the wishlist window, marked")
check(wn:find("3. pick", 1, true), "with the backup's rank")
local up = FL.Write().wishlists["Alex-MyRealm"].items[7719]
check(up and up.from == "naowh" and up.rank == 1 and up.slot == 1, "goes to Foreverline as from = naowh")
NAOWH_BIS_ON = false
FAKE_TIME = FAKE_TIME + 5
check(Wish.On(7719) == nil, "Naowh's BiS List switched off: nothing")
NAOWH_BIS_ON = nil
ns.db.useNaowh = false
FAKE_TIME = FAKE_TIME + 5
check(Wish.On(7719) == nil, "switched off in GearShare: nothing")
ns.db.useNaowh = true
RemoveNaowh()
NaowhForever = nil
FAKE_TIME = FAKE_TIME + 5

---------------------------------------------------------------------------
STEP("the game's dungeon journal")
local J = ns.Journal
check(Wish.SourceOf(141) == nil, "an item nobody knows the origin of")
EJ_DATA = { tiers = {
    { dungeons = {
        { jid = 63, name = "The Deadmines", map = 36, bosses = {
            { jeid = 89, eid = 1144, name = "Sneed", items = { 130, 141 } },
            { jeid = 90, eid = 1145, name = "Edwin VanCleef", items = { 142 } } } },
        { jid = 64, name = "Shadowfang Keep", map = 33, bosses = {} } },
      raids = { { jid = 741, name = "Molten Core", map = 409, bosses = { { jeid = 1, eid = 663, name = "Lucifron", items = { 102 } } } } } },
    { dungeons = { { jid = 63, name = "The Deadmines", map = 36, bosses = {} } } },
} }
SlashCmdList.GEARSHARE("journal")
RunTimers(5)
check(logHas("Journal read: 3 instances, 3 bosses, 4 items."), "read every instance once, raids too")
check(EJ_LOOT_FILTER and EJ_LOOT_FILTER[1] == 0, "loot of every class")
local js = Wish.SourceOf(141)
check(js and js.instance == "The Deadmines" and js.boss == "Sneed" and js.iid == 36 and js.eid == 1144 and js.journal,
    "the journal says where it drops")
check(Wish.SourceOf(112).instance == "Shadowfang Keep", "what the group saw drop comes first")
local jout = FL.Write()
check(jout.journal and jout.journal.items[142].boss == "Edwin VanCleef" and jout.journal.items[102].iid == 409, "and goes to Foreverline")
check(jout.journal.items[112] == nil, "only what the journal knows")
ns.db.shareDrops = false
check(FL.Write().journal == nil, "not with drops switched off")
ns.db.shareDrops = true
-- an empty journal
EJ_DATA = { tiers = { { dungeons = { { jid = 5, name = "Empty Place", map = 1, bosses = { { jeid = 2, eid = 3, name = "Nobody", items = {} } } } } } } }
SlashCmdList.GEARSHARE("journal")
RunTimers(5)
check(logHas("no loot for these instances"), "says when the journal has no loot")
check(Wish.SourceOf(141) == nil, "and the old reading is gone")

---------------------------------------------------------------------------
STEP("auction prices for wishes")
check(FL.Price(130) == nil, "no auction addon: no price")
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id) return id == 130 and 54321 or nil end } } }
check(FL.Price(130) == 54321, "Auctionator's price")
TSM_API = { GetCustomPriceValue = function(src, s) return s == "i:123" and 999 or nil end }
check(FL.Price(123) == 999, "TSM when Auctionator has none")
check(FL.Write().wishlists["Alex-MyRealm"].items[130].ah == 54321, "wishes go up with their price")
Auctionator, TSM_API = nil, nil

---------------------------------------------------------------------------
STEP("posting the ranking")
CHAT = {}
Loot:Announce(d)
check(#CHAT == 1 and CHAT[1].channel == "PARTY", "one line to the party")
check(CHAT[1].text:find("Thrall (BiS) +35.5 %", 1, true) and CHAT[1].text:find("Alex +20.0 %", 1, true), "who gains how much: " .. CHAT[1].text)
check(not CHAT[1].text:find("Varian", 1, true), "only those it helps")

---------------------------------------------------------------------------
STEP("/gs check")
SENT = {}
SlashCmdList.GEARSHARE("check " .. MakeLink("item:112::::::::30:71"))
RunTimers(2)
check(SENT[1] and SENT[1].text == "C^item:112", "the question goes out first")
check(SENT[2] and SENT[2].text:find("^E%^item:112%^U"), "then my own verdict")
SENT = {}
Comm.Receive("C^item:130", "Varian")
RunTimers(2)
check(#SENT == 1 and SENT[1].text:find("^E%^item:130%^E"), "someone else's question gets my answer")

---------------------------------------------------------------------------
STEP("the queue waits for the end of combat and for the game")
SENT = {}
IN_COMBAT = true
Comm.SendGear()
RunTimers(3)
check(#SENT == 0, "nothing goes out in combat")
IN_COMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
RunTimers(3)
check(#SENT >= 1 and SENT[1].text:sub(1, 2) == "G^", "it goes out after combat")
SENT = {}
SEND_RESULT = 3
Comm.SendHello()
RunTimers(3)
check(#SENT == 0, "the game says no: nothing sent")
SEND_RESULT = 0
RunTimers(5)
check(#SENT >= 2 and SENT[1].text:sub(1, 2) == "H^", "it is tried again")

---------------------------------------------------------------------------
STEP("group overview")
SlashCmdList.GEARSHARE("gear")
RunTimers(1)
check(GearShareGroupFrame and GearShareGroupFrame:IsShown(), "it opens")
local g = AllText(GearShareGroupFrame)
check(g:find("Thrall", 1, true) and g:find("640", 1, true), "Thrall's gear is in it")
check(g:find("2 without GearShare data", 1, true), "Jaina and Varian sent no gear")

---------------------------------------------------------------------------
STEP("slash commands and the test drop")
ns.LootWindow:Open()
Click((function()
    for _, f in ipairs(ALL_FRAMES) do
        if f.__kind == "Button" and f.__text == "Clear" then return f end
    end
end)())
check(#Loot.drops == 0, "cleared")
check(not GearShareLootFrame:IsShown(), "and the empty window closed")
SlashCmdList.GEARSHARE("test")
RunTimers(1)
check(#Loot.drops == 1 and Loot.drops[1].demo and Loot.drops[1].results.Alex, "a test drop with my own verdict")
check(AllText(GearShareLootFrame):find("Thrall", 1, true), "and made-up members")
SlashCmdList.GEARSHARE("auto off")
check(ns.db.autoShow == false and logHas("only opens"), "auto off")
SlashCmdList.GEARSHARE("help")
check(logHas("/gs check"), "help lists the commands")
SlashCmdList.GEARSHARE("")
check(not GearShareLootFrame:IsShown(), "/gs closes the window")

---------------------------------------------------------------------------
STEP("settings, minimap button")
check(GearShareMinimapButton and GearShareMinimapButton:IsShown(), "the minimap button is there")
check(#SETTINGS_CATEGORIES == 1 and SETTINGS_CATEGORIES[1].name == "GearShare", "listed in the game's AddOns settings")
Click(GearShareMinimapButton, "LeftButton")
check(GearShareLootFrame:IsShown(), "left click: loot window")
Click(GearShareMinimapButton, "RightButton")
check(GearShareGroupFrame:IsShown() == false, "right click: group gear (was open, now closed)")
SHIFT = true
Click(GearShareMinimapButton, "LeftButton")
SHIFT = false
check(GearShareOptionsFrame and GearShareOptionsFrame:IsShown(), "shift click: settings")
Click(GearShareMinimapButton, "MiddleButton")
check(not GearShareOptionsFrame:IsShown(), "middle click: settings (closed again)")
Click(GearShareMinimapButton, "MiddleButton")
check(GearShareOptionsFrame:IsShown(), "and open again")
local opts = AllText(GearShareOptionsFrame)
check(opts:find("100 %", 1, true) and opts:find("15 min", 1, true), "sliders show their values")
-- find the controls by their label
local function control(label)
    for _, f in ipairs(ALL_FRAMES) do
        local l = rawget(f, "label"); if l and l.__text == label then return f end
    end
end
Click(control("Minimap button"))
check(ns.db.minimapButton == false and not GearShareMinimapButton:IsShown(), "minimap button off")
SlashCmdList.GEARSHARE("minimap on")
check(GearShareMinimapButton:IsShown(), "and on again with /gs minimap on")
Click(control("Lock windows (no dragging)"))
check(ns.db.locked == true, "windows locked")
local sliders = {}
for _, f in ipairs(ALL_FRAMES) do if f.__kind == "Slider" then sliders[#sliders + 1] = f end end
sliders[1]:SetValue(1.25)
check(near(ns.db.lootScale, 1.25) and near(GearShareLootFrame.__scale, 1.25), "loot window size")
sliders[4]:SetValue(0.8)
check(near(ns.db.groupScale, 0.8) and near(GearShareGroupFrame.__scale, 0.8), "group window size")
check(AllText(GearShareOptionsFrame):find("125 %", 1, true), "shown in percent")
local naowhBtn
for _, f in ipairs(ALL_FRAMES) do if f.__kind == "Button" and f.__text == "Naowh" then naowhBtn = f end end
Click(naowhBtn)
check(ns.db.source == "naowh", "rating source: Naowh")
check(AllText(GearShareOptionsFrame):find("Naowh Stat Weights:", 1, true), "it says what is installed")

---------------------------------------------------------------------------
STEP("German")
LOCALE = "deDE"
local before = #ALL_FRAMES
local nsDE = LoadAddon(".")
check(nsDE.L["Head"] == "Kopf" and nsDE.L["empty slot"] == "leerer Platz", "German words")
LOCALE = nil

LOG[#LOG + 1] = "ALL TESTS PASSED"
