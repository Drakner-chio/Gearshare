-- GearShare: what goes to foreverline.de, and what comes back.
--
-- An addon can't reach the internet. So GearShare writes what it shares to
-- its saved variables (GearShareDB.foreverline), where the Foreverline app
-- picks it up when the file changes (logging out, /reload), and reads what
-- the app brought back from the data addon ForeverlineData.
--
-- Out: GearShareDB.foreverline (format 1) = {
--   format = 1, version = "<addon version>", locale = "deDE",
--   drops = { [itemID] = {            where this account SAW the item drop (no names)
--     iid = 36,                        the instance's map ID (GetInstanceInfo, same in every language)
--     eid = 1144,                      the boss's encounter ID (ENCOUNTER_END), nil when no boss died just before
--     instance = "...", boss = "...",  names in `locale`
--     n = 3, t = 1796680000,           times seen, time() last seen
--   } },
--   wishlists = { ["<name>-<realm>"] = {   one per character that shares its wishlist
--     name, realm, class = "WARRIOR", faction = "Horde", updated = time(),
--     items = { [itemID] = {
--       slot = 1,                      inventory slot it goes into
--       from = "gs" | "ofa",           GearShare's list or OneForAll's
--       iid, eid, instance, boss,      where from, when known
--       profession = "...",            or the profession that makes it
--       added = time(), have = true,   when it went on the list; already owned
--     } },
--   } },
-- }
-- Drops carry no names. Wishlists carry the character's name: the site shows
-- them only to members of the group's Discord.
--
-- In: ForeverlineData.gearshare = {
--   drops = { [itemID] = { iid, eid, instance = { deDE = "...", enUS = "..." }, boss = { ... } } },
--   wishes = { [itemID] = { "Name", ... } },   who in the group wants it
-- }

local ADDON, ns = ...
local L = ns.L
local Plain = ns.Plain
local F = {}
ns.Foreverline = F

F.FORMAT = 1
F.URL = "foreverline.de/gearshare"
F.LIVE = false   -- true once the Foreverline app and the GearShare pages on the site are out

local function Char()
    GearShareCharDB = GearShareCharDB or {}
    return GearShareCharDB
end

function F.Version()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = get and pcall(get, ADDON, "Version")
    return ok and type(v) == "string" and not v:find("@", 1, true) and v or "dev"
end

function F.CharKey()
    local name = Plain(UnitName and UnitName("player"))
    local realm = Plain(GetRealmName and GetRealmName())
    if not name then return nil end
    return name .. "-" .. (realm or ""), name, realm
end

function F.SharesDrops() return not (ns.db and ns.db.shareDrops == false) end
function F.SharesWishlist() return Char().shareWish ~= false end

local function Have(id)
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not count then return nil end
    local ok, n = pcall(count, id, true)
    return ok and (tonumber(n) or 0) > 0 or nil
end

local function SourceFields(e, src)
    if not src then return e end
    if src.instance then
        e.instance, e.boss, e.iid, e.eid = src.instance, src.boss, src.iid, src.eid
    elseif src.profession then
        e.profession = src.profession
    end
    return e
end

-- This character's wishlist, as it goes out
local function MyWishlist()
    local items = {}
    for id, entry in pairs(ns.Wish.List()) do
        items[id] = SourceFields({ slot = entry.slot, from = "gs", added = entry.added, have = Have(id) },
            entry.source or (ns.db.sources and ns.db.sources[id]))
    end
    local ofa = ns.Wish.OneForAll()
    if ofa then
        for id in pairs(ofa) do
            if type(id) == "number" and not items[id] then
                local _, _, _, equipLoc = ((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant)(id)
                local slots = ns.Gear.SlotsFor(equipLoc)
                items[id] = SourceFields({ slot = slots and slots[1], from = "ofa", have = Have(id) },
                    ns.db.sources and ns.db.sources[id])
            end
        end
    end
    local _, class = UnitClass("player")
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local key, name, realm = F.CharKey()
    return key, {
        name = name, realm = realm, class = Plain(class), faction = Plain(faction),
        items = items, updated = time and time() or 0,
    }
end

-- Writes GearShareDB.foreverline (nil when there is nothing to share)
function F.Write()
    local db = ns.db
    if not db then return nil end
    local old = type(db.foreverline) == "table" and db.foreverline or {}
    local out = { format = F.FORMAT, version = F.Version(), locale = GetLocale and GetLocale() or "enUS" }

    if F.SharesDrops() then
        local drops = {}
        for id, s in pairs(db.sources or {}) do
            if type(s) == "table" and s.seen and s.iid then
                drops[id] = { iid = s.iid, eid = s.eid, instance = s.instance, boss = s.boss, n = s.n or 1, t = s.t }
            end
        end
        if next(drops) then out.drops = drops end
    end

    -- Other characters' wishlists stay as they were written by them
    local lists = {}
    for k, v in pairs(type(old.wishlists) == "table" and old.wishlists or {}) do lists[k] = v end
    local key = F.CharKey()
    if key then
        if F.SharesWishlist() then
            local _, mine = MyWishlist()
            lists[key] = next(mine.items) and mine or nil
        else
            lists[key] = nil
        end
    end
    if next(lists) then out.wishlists = lists end

    if out.drops or out.wishlists then db.foreverline = out else db.foreverline = nil end
    return db.foreverline
end

---------------------------------------------------------------------------
-- What came back (ForeverlineData, written by the app)
---------------------------------------------------------------------------
local function Data()
    local d = rawget(_G, "ForeverlineData")
    local g = type(d) == "table" and d.gearshare
    return type(g) == "table" and g or nil
end

-- A name in my language: a string, or { deDE = "...", enUS = "..." }
local function Pick(t)
    if type(t) ~= "table" then return t end
    local loc = GetLocale and GetLocale() or "enUS"
    if t[loc] then return t[loc] end
    if t.enUS then return t.enUS end
    for _, v in pairs(t) do return v end
end

function F.Source(itemID)
    local g = Data()
    local d = g and type(g.drops) == "table" and g.drops[tonumber(itemID or 0)]
    if type(d) ~= "table" then return nil end
    local instance = Pick(d.instance)
    if not instance then return nil end
    return { instance = instance, boss = Pick(d.boss), iid = d.iid, eid = d.eid, foreverline = true }
end

-- Others in the group who want this item (not my own characters)
function F.Wishers(itemID)
    local g = Data()
    local list = g and type(g.wishes) == "table" and g.wishes[tonumber(itemID or 0)]
    if type(list) ~= "table" then return nil end
    local me = Plain(UnitName and UnitName("player"))
    local out = {}
    for _, name in ipairs(list) do
        if type(name) == "string" and name ~= me then out[#out + 1] = name end
    end
    return out
end

function F.HasData() return Data() ~= nil end

ns.On("PLAYER_LOGIN", function() F.Write() end)
ns.On("PLAYER_LOGOUT", function() F.Write() end)
