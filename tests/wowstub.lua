-- A small fake of the game's API: enough to load GearShare outside the game
-- and drive it. Frames take any method; the ones the tests look at remember
-- what they were given. (Same idea as Gatherline's tests/wowstub.lua.)

LOG = {}
local realPrint = print
function print(...)
    local t = {}
    for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
    LOG[#LOG + 1] = table.concat(t, " ")
end
REAL_PRINT = realPrint

ALL_FRAMES = {}
local Methods = {}
local ADDON_METHODS = { SetHover = true, SetPrimary = true, Restyle = true, SetEdgeColor = true, RestorePosition = true }
local MT = {
    __index = function(obj, k)
        if Methods[k] then return Methods[k] end
        if type(k) == "string" and k:sub(1, 2) == "__" then return nil end
        if ADDON_METHODS[k] then return nil end
        return function() end
    end,
}
local function newObj(kind, name, parent)
    local o = setmetatable({ __kind = kind, __name = name, __parent = parent, __scripts = {}, __children = {},
        __shown = true, __text = "", __w = 100, __h = 20 }, MT)
    if parent and parent.__children then table.insert(parent.__children, o) end
    if name then _G[name] = o end
    ALL_FRAMES[#ALL_FRAMES + 1] = o
    return o
end

function Methods:CreateTexture() return newObj("Texture", nil, self) end
function Methods:CreateFontString() return newObj("FontString", nil, self) end
function Methods:Show()
    local was = self.__shown
    self.__shown = true
    if not was and self.__scripts.OnShow then self.__scripts.OnShow(self) end
end
function Methods:Hide()
    local was = self.__shown
    self.__shown = false
    if was and self.__scripts.OnHide then self.__scripts.OnHide(self) end
end
function Methods:SetShown(v) if v then self:Show() else self:Hide() end end
function Methods:IsShown() return self.__shown end
function Methods:IsVisible()
    local o = self
    while o do
        if not o.__shown then return false end
        o = o.__parent
    end
    return true
end
function Methods:SetScript(k, fn) self.__scripts[k] = fn end
function Methods:GetScript(k) return self.__scripts[k] end
function Methods:SetText(t) self.__text = t == nil and "" or tostring(t) end
function Methods:GetText() return self.__text end
function Methods:SetFontString(fs) self.__fs = fs end
function Methods:GetStringWidth() return #(self.__text or "") * 6 end
function Methods:SetSize(w, h) self.__w, self.__h = w, h end
function Methods:SetWidth(w) self.__w = w end
function Methods:SetHeight(h) self.__h = h end
function Methods:GetWidth() return self.__w end
function Methods:GetHeight() return self.__h end
function Methods:SetPoint(...) self.__points = self.__points or {} table.insert(self.__points, { ... }) end
function Methods:GetPoint() local p = (self.__points or {})[1] or { "CENTER" } return p[1], nil, p[3] or p[1], p[4] or 0, p[5] or 0 end
function Methods:ClearAllPoints() self.__points = {} end
function Methods:GetName() return self.__name end
function Methods:RegisterEvent(e) self.__events = self.__events or {} self.__events[e] = true end
function Methods:SetColorTexture(r, g, b, a) self.__color = { r, g, b, a } end
function Methods:SetTextColor(r, g, b) self.__textColor = { r, g, b } end
function Methods:SetAlpha(a) self.__alpha = a end

function CreateFrame(kind, name, parent) return newObj(kind, name, parent) end
function Click(b, which)
    assert(b.__scripts.OnClick, "nothing to click")
    b.__scripts.OnClick(b, which or "LeftButton")
end
-- All font strings under a frame, as text (to look for words in a window)
function AllText(f, out)
    out = out or {}
    if f.__kind == "FontString" and f.__shown then out[#out + 1] = f.__text end
    for _, c in ipairs(f.__children) do if c.__shown then AllText(c, out) end end
    return table.concat(out, "\n")
end

UIParent = newObj("Frame", "UIParent")
GameTooltip = newObj("GameTooltip", "GameTooltip")
Minimap = newObj("Frame", "Minimap")
Minimap.__w, Minimap.__h = 140, 140
function Methods:GetCenter() return 500, 400 end
function Methods:GetEffectiveScale() return 1 end
function Methods:SetScale(s) self.__scale = s end
function Methods:SetValue(v)
    self.__value = v
    if self.__scripts.OnValueChanged then self.__scripts.OnValueChanged(self, v) end
end
function GetCursorPosition() return 600, 400 end
SHIFT = false
function IsShiftKeyDown() return SHIFT end
SETTINGS_CATEGORIES = {}
Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return { panel = panel, name = name } end,
    RegisterAddOnCategory = function(c) SETTINGS_CATEGORIES[#SETTINGS_CATEGORIES + 1] = c end,
}
UISpecialFrames = {}
SlashCmdList = {}
RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
UNKNOWNOBJECT = "Unknown"
LE_PARTY_CATEGORY_INSTANCE = 2

function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function geterrorhandler() return function(e) error(e, 0) end end
SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
function issecretvalue(v) return v == SECRET end
function GetLocale() return LOCALE or "enUS" end

FAKE_TIME = 1000
function GetTime() return FAKE_TIME end

-- Timers run when the test says so
TIMERS = {}
C_Timer = { After = function(s, fn) TIMERS[#TIMERS + 1] = { at = FAKE_TIME + s, fn = fn } end }
function RunTimers(seconds)
    local stop = FAKE_TIME + (seconds or 60)
    while true do
        table.sort(TIMERS, function(a, b) return a.at < b.at end)
        local t = TIMERS[1]
        if not t or t.at > stop then break end
        table.remove(TIMERS, 1)
        FAKE_TIME = math.max(FAKE_TIME, t.at)
        t.fn()
    end
    FAKE_TIME = stop
end

IN_COMBAT = false
function InCombatLockdown() return IN_COMBAT end

---------------------------------------------------------------------------
-- Group
---------------------------------------------------------------------------
PLAYER = { name = "Alex", class = "WARRIOR" }
GROUP = {}   -- party1.. = { name, class }
function GetUnitName(unit, withRealm)
    if unit == "player" then return PLAYER.name end
    local i = tonumber(unit:match("^party(%d+)$"))
    return i and GROUP[i] and GROUP[i].name
end
function UnitClass(unit)
    if unit == "player" then return PLAYER.class, PLAYER.class end
    local i = tonumber(unit:match("^party(%d+)$"))
    local m = i and GROUP[i]
    if m then return m.class, m.class end
end
function IsInRaid() return false end
function IsInGroup(cat) if cat then return false end return #GROUP > 0 end
function GetNumGroupMembers() return #GROUP > 0 and #GROUP + 1 or 0 end
function Ambiguate(name) return (name:gsub("%-MyRealm$", "")) end

SENT = {}           -- addon messages that went out
SEND_RESULT = 0     -- what SendAddonMessage answers (0 = sent)
CHAT = {}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, text, channel)
        assert(#text <= 255, "addon message too long: " .. #text)
        if SEND_RESULT ~= 0 then return SEND_RESULT end
        SENT[#SENT + 1] = { prefix = prefix, text = text, channel = channel }
        return 0
    end,
}
function SendChatMessage(text, channel) CHAT[#CHAT + 1] = { text = text, channel = channel } end

---------------------------------------------------------------------------
-- Items and what I wear
---------------------------------------------------------------------------
-- ITEMS[id] = { name, equipLoc, ilvl, values = { [scale] = v }, armorOK = bool }
ITEMS = {}
NOT_LOADED = {}     -- [id] = true: the game hasn't sent this item yet
WORN = {}           -- [slot] = item string
DUAL_WIELD = false
function CanDualWield() return DUAL_WIELD end

local function IdOf(link)
    if type(link) == "number" then return link end
    return link and tonumber(tostring(link):match("item:(%d+)"))
end
function MakeLink(itemString)
    local id = IdOf(itemString)
    return "|cffa335ee|H" .. itemString .. "|h[" .. (ITEMS[id] and ITEMS[id].name or "?") .. "]|h|r"
end
C_Item = {
    GetItemInfoInstant = function(link)
        local it = ITEMS[IdOf(link)]
        if not it then return nil end
        return IdOf(link), "Armor", "Misc", it.equipLoc, 1
    end,
    GetItemInfo = function(link)
        local id = IdOf(link)
        local it = ITEMS[id]
        if not it or NOT_LOADED[id] then return nil end
        local itemString = type(link) == "number" and ("item:" .. link) or tostring(link):match("(item:[%-%d:]+)")
        return it.name, MakeLink(itemString), it.quality or 4, it.ilvl
    end,
    GetDetailedItemLevelInfo = function(link)
        local id = IdOf(link)
        if NOT_LOADED[id] then return nil end
        return ITEMS[id] and ITEMS[id].ilvl
    end,
    GetItemIconByID = function() return 134400 end,
}
function GetInventoryItemLink(unit, slot)
    local s = WORN[slot]
    if not s then return nil end
    if NOT_LOADED[IdOf(s)] then return nil end
    return MakeLink(s)
end
function GetInventoryItemID(unit, slot) return IdOf(WORN[slot]) end

ROLLS = {}   -- [rollID] = { itemString, canNeed }
function GetLootRollItemLink(id) return ROLLS[id] and MakeLink(ROLLS[id][1]) end
function GetLootRollItemInfo(id)
    local r = ROLLS[id]
    local it = r and ITEMS[IdOf(r[1])]
    return 134400, "x", 1, it and it.quality or 4, true, r and r.canNeed ~= false
end

---------------------------------------------------------------------------
-- A fake Pawn: values per scale come from ITEMS
---------------------------------------------------------------------------
function InstallPawn(scales)
    -- like the real Pawn: "initialized" is local, PawnIsReady() says it
    PAWN_READY = true
    function PawnIsReady() return PAWN_READY end
    PawnCommon = { Scales = {} }
    for _, s in ipairs(scales) do PawnCommon.Scales[s] = { visible = true } end
    function PawnIsScaleVisible(name) return PawnCommon.Scales[name] and PawnCommon.Scales[name].visible end
    function PawnGetScaleLocalizedName(name) return "Scale " .. name end
    function PawnGetItemData(link)
        local id = IdOf(link)
        if NOT_LOADED[id] or not ITEMS[id] then return nil end
        return { ID = id, Link = link }
    end
    function PawnGetSingleValueFromItem(item, scale)
        local it = ITEMS[item.ID]
        return it.values and it.values[scale] or 0
    end
    function PawnIsArmorBestTypeForPlayer(item) return ITEMS[item.ID].armorOK ~= false end
end
function RemovePawn()
    PawnIsReady, PawnCommon, PawnGetItemData, PawnGetSingleValueFromItem = nil, nil, nil, nil
    PawnIsScaleVisible, PawnIsArmorBestTypeForPlayer = nil, nil
end

---------------------------------------------------------------------------
-- A fake Naowh Forever (BiS List and Stat Weights)
---------------------------------------------------------------------------
BIS = {}   -- [itemID] = rank on my BiS list
function InstallNaowh()
    NAOWH_LIST = NAOWH_LIST or { slots = {}, extra = {} }
    NaowhForever = {
        IsBisItem = function(id) return BIS[id] end,
        BiS = { On = function() return NAOWH_BIS_ON ~= false end, Lists = { List = function() return NAOWH_LIST end } },
        StatWeights = {
            For = function(key) return { str = 1 } end,
            ActiveSpec = function() return "arms-warrior" end,
            Spec = function(key) return { name = "Arms" } end,
            Stats = function(link)
                local id = IdOf(link)
                if NOT_LOADED[id] or not ITEMS[id] then return nil end
                return { id = id }
            end,
            Worth = function(stats, weights, share)
                local it = ITEMS[stats.id]
                local v = it.naowh or (it.values and it.values.A) or 0
                if it.equipLoc == "INVTYPE_WEAPON" then v = v * (share > 0 and share or 1) end
                return v
            end,
            DpsShare = function(slot) return slot == 17 and 0.5 or (slot == 16 and 1 or 0) end,
            Usable = function(id) return ITEMS[id].armorOK ~= false end,
        },
    }
end
function RemoveNaowh() NaowhForever = nil end

---------------------------------------------------------------------------
-- Clicks, tooltips, instances, the journal (for the wishlist)
---------------------------------------------------------------------------
function hooksecurefunc(name, fn)
    local orig = _G[name]
    _G[name] = function(...) local r = { orig(...) } fn(...) return unpack(r) end
end
function HandleModifiedItemClick(link) return false end
CTRL, ALT = false, false
function IsControlKeyDown() return CTRL end
function IsAltKeyDown() return ALT end
Enum = { TooltipDataType = { Item = 0 } }
TOOLTIP_CALLS = {}
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) TOOLTIP_CALLS[#TOOLTIP_CALLS + 1] = fn end }
TOOLTIP_ITEM = nil
TOOLTIP_LINES = {}
function Methods:GetItem() if self == GameTooltip and TOOLTIP_ITEM then return "x", TOOLTIP_ITEM end end
function Methods:AddLine(text) if self == GameTooltip then TOOLTIP_LINES[#TOOLTIP_LINES + 1] = text end end
function ShowTooltipFor(link)
    TOOLTIP_ITEM, TOOLTIP_LINES = link, {}
    GameTooltip.__shown = true
    for _, fn in ipairs(TOOLTIP_CALLS) do fn(GameTooltip) end
    return table.concat(TOOLTIP_LINES, "\n")
end
IN_INSTANCE = nil   -- instance name when inside one
function IsInInstance() return IN_INSTANCE ~= nil, IN_INSTANCE and "party" or "none" end
IN_INSTANCE_ID = 33
function GetInstanceInfo() return IN_INSTANCE, "party", 1, "Normal", 5, 0, false, IN_INSTANCE and IN_INSTANCE_ID end
function UnitName(unit) if unit == "player" then return PLAYER.name end end
function GetRealmName() return "MyRealm" end
function UnitFactionGroup() return "Horde" end
JOURNAL = nil       -- { instance =, boss = } when the game's journal is open
function EJ_GetInstanceInfo() return JOURNAL and JOURNAL.instance end
function EJ_GetEncounterInfo() return JOURNAL and JOURNAL.boss end
C_Item.GetItemCount = function(id) return HAVE and HAVE[id] or 0 end
function time() return 1000 end

---------------------------------------------------------------------------
-- The game's dungeon journal: EJ_DATA = { tiers = { { dungeons = { inst }, raids = { inst } } } },
-- inst = { jid, name, map, bosses = { { jeid, eid, name, items = { ids } } } }
---------------------------------------------------------------------------
EJ_DATA = { tiers = {} }
local ejTier, ejInst, ejBoss
function EJ_GetNumTiers() return #EJ_DATA.tiers end
function EJ_SelectTier(i) ejTier = EJ_DATA.tiers[i] end
function EJ_GetInstanceByIndex(i, raid)
    local list = ejTier and (raid and ejTier.raids or ejTier.dungeons) or {}
    local inst = list[i]
    if inst then return inst.jid, inst.name end
end
local function FindInst(jid)
    for _, t in ipairs(EJ_DATA.tiers) do
        for _, l in ipairs({ t.dungeons or {}, t.raids or {} }) do
            for _, inst in ipairs(l) do if inst.jid == jid then return inst end end
        end
    end
end
function EJ_SelectInstance(jid) ejInst = FindInst(jid) end
function EJ_GetInstanceInfo(jid)
    local inst = FindInst(jid)
    if not inst then return JOURNAL and JOURNAL.instance end
    return inst.name, "", 0, 0, 0, 0, 0, "", false, inst.map
end
function EJ_GetEncounterInfoByIndex(i, jid)
    local inst = FindInst(jid)
    local b = inst and inst.bosses[i]
    if b then return b.name, "", b.jeid, 0, "", jid, b.eid, 0 end
end
function EJ_SelectEncounter(jeid)
    ejBoss = nil
    for _, b in ipairs(ejInst and ejInst.bosses or {}) do if b.jeid == jeid then ejBoss = b end end
end
EJ_LOOT_FILTER = nil
function EJ_SetLootFilter(a, b) EJ_LOOT_FILTER = { a, b } end
C_EncounterJournal = {
    GetNumLoot = function() return ejBoss and #ejBoss.items or 0 end,
    GetLootInfoByIndex = function(i) local id = ejBoss and ejBoss.items[i]; return id and { itemID = id } end,
}

-- The game's tooltip data: TOOLTIP_DATA[itemID] = { lines }
TOOLTIP_DATA = {}
C_TooltipInfo = {
    GetItemByID = function(id)
        local it = ITEMS[id]
        if not it or NOT_LOADED[id] then return { lines = { { leftText = "Retrieving item information", leftColor = { r = 1, g = 0, b = 0 } } } } end
        local lines = TOOLTIP_DATA[id] or {
            { leftText = it.name, leftColor = { GetRGB = function() return 0, 0.439, 0.867 end } },
            { leftText = "Head", leftColor = { r = 1, g = 1, b = 1 }, rightText = "Plate", rightColor = { r = 1, g = 1, b = 1 } },
            { leftText = "" },
            { leftText = "Equip: something " .. string.rep("x", 200), leftColor = { r = 0.118, g = 1, b = 0 } },
        }
        return { lines = lines }
    end,
}

function FireEvent(event, ...)
    for _, f in ipairs(ALL_FRAMES) do
        if f.__events and f.__events[event] and f.__scripts.OnEvent then f.__scripts.OnEvent(f, event, ...) end
    end
end

-- Loads the addon's files in .toc order
function LoadAddon(dir)
    local ns = {}
    for line in io.lines(dir .. "/GearShare.toc") do
        if line:match("%.lua%s*$") then
            local chunk = assert(loadfile(dir .. "/" .. line:gsub("%s+$", "")))
            chunk("GearShare", ns)
        end
    end
    return ns
end
