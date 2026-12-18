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
--     name = "...", i = 133071, q = 3, the item's name in `locale`, icon file ID, quality (when known)
--   } },
--   journal = { scanned = time(), locale, items = { [itemID] = { iid, eid, instance, boss } } },
--                                      what the game's dungeon journal says drops where (/gs journal)
--   wishlists = { ["<name>-<realm>"] = {   one per character that shares its wishlist
--     name, realm, class = "WARRIOR", faction = "Horde", updated = time(),
--     items = { [itemID] = {
--       slot = 1,                      inventory slot it goes into
--       from = "gs" | "naowh",         GearShare's list or Naowh's BiS list
--       rank = 1,                      for "naowh": 1 = BiS, 2 = second pick ...
--       iid, eid, instance, boss,      where from, when known
--       profession = "...",            or the profession that makes it
--       added = time(), have = true,   when it went on the list; already owned
--       name, i, q                     as in drops
--       ah = 12345,                    auction price in copper (Auctionator, TSM, ...), when known
--       tt = { { left, "rrggbb" [, right, "rrggbb"] }, ... }   the item's tooltip in `locale`
--                                      (also on drops), up to 40 lines of 160 characters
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
F.LIVE = true    -- the Foreverline app and the GearShare pages on the site are out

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

-- Item name (in my language), icon file ID and quality, for the site. The name
-- may not be there yet: then the game is asked for it and the file is written
-- again once it comes.
local pendingNames = false
-- The item's tooltip as the game shows it, for the site's hover tooltips:
-- { { left, "rrggbb" }, { left, "rrggbb", right, "rrggbb" }, ... }; nil until
-- the game has the item. Kept per session (the text doesn't change).
local tooltips = {}
local scanTip
local MAX_LINES, MAX_TEXT = 40, 160

local function Hex(r, g, b)
    r, g, b = tonumber(Plain(r)), tonumber(Plain(g)), tonumber(Plain(b))
    if not (r and g and b) then return "ffffff" end
    local function c(v) return math.max(0, math.min(255, math.floor(v * 255 + 0.5))) end
    return ("%02x%02x%02x"):format(c(r), c(g), c(b))
end

local function ColorHex(color)
    if type(color) ~= "table" then return "ffffff" end
    if color.GetRGB then return Hex(color:GetRGB()) end
    return Hex(color.r, color.g, color.b)
end

local function Clip(text)
    text = Plain(text)
    if type(text) ~= "string" or text == "" then return nil end
    if #text > MAX_TEXT then text = text:sub(1, MAX_TEXT) end
    return text
end

local function TooltipLines(id)
    local lines = {}
    -- The game's tooltip data (no frame needed)
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for _, line in ipairs(data.lines) do
                local left = Clip(line.leftText)
                if left then
                    local row = { left, ColorHex(line.leftColor) }
                    local right = Clip(line.rightText)
                    if right then row[3], row[4] = right, ColorHex(line.rightColor) end
                    lines[#lines + 1] = row
                    if #lines >= MAX_LINES then break end
                end
            end
            return lines
        end
    end
    -- Older clients: a hidden tooltip, read line by line
    if not (CreateFrame and WorldFrame) then return lines end
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "GearShareScanTip", nil, "GameTooltipTemplate")
    end
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    pcall(scanTip.SetHyperlink, scanTip, "item:" .. id)
    for i = 1, math.min(scanTip:NumLines() or 0, MAX_LINES) do
        local l, r = _G["GearShareScanTipTextLeft" .. i], _G["GearShareScanTipTextRight" .. i]
        local left = l and Clip(l:GetText())
        if left then
            local row = { left, Hex(l:GetTextColor()) }
            local right = r and r:IsShown() and Clip(r:GetText())
            if right then row[3], row[4] = right, Hex(r:GetTextColor()) end
            lines[#lines + 1] = row
        end
    end
    scanTip:Hide()
    return lines
end

local function Tooltip(id, name)
    if tooltips[id] then return tooltips[id] end
    if not name then return nil end   -- the game hasn't sent the item yet
    local ok, lines = pcall(TooltipLines, id)
    if not ok or type(lines) ~= "table" or #lines == 0 then return nil end
    -- Still loading: the first line isn't the item's name yet
    if lines[1][1] ~= name and not lines[1][1]:find(name, 1, true) then
        pendingNames = true
        return nil
    end
    tooltips[id] = lines
    return lines
end
F.Tooltip = Tooltip

local function ItemFields(e, id)
    local name, icon, quality
    if C_Item and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(id) end
    if C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id) end
    if C_Item and C_Item.GetItemQualityByID then quality = C_Item.GetItemQualityByID(id) end
    if not name or not quality then
        local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if info then
            local n, _, q, _, _, _, _, _, _, tex = info(id)
            name, quality, icon = name or n, quality or q, icon or tex
        end
    end
    name, icon, quality = Plain(name), tonumber(Plain(icon)), tonumber(Plain(quality))
    if type(name) == "string" and name ~= "" then e.name = name else
        pendingNames = true
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    e.i, e.q = icon, quality
    e.tt = Tooltip(id, e.name)
    return e
end

-- Auction price in copper from whichever auction addon is there (the same ones
-- Craftline asks); nil without one or without a price
function F.Price(id)
    local link = "item:" .. id
    local function try(fn, ...)
        local ok, v = pcall(fn, ...)
        v = ok and tonumber(Plain(v))
        return v and v > 0 and math.floor(v + 0.5) or nil
    end
    local A = rawget(_G, "Auctionator")
    if A and A.API and A.API.v1 and A.API.v1.GetAuctionPriceByItemID then
        local p = try(A.API.v1.GetAuctionPriceByItemID, "GearShare", id)
        if p then return p end
    end
    local TSM = rawget(_G, "TSM_API")
    if TSM and TSM.GetCustomPriceValue then
        local p = try(TSM.GetCustomPriceValue, "DBMinBuyout", "i:" .. id) or try(TSM.GetCustomPriceValue, "DBMarket", "i:" .. id)
        if p then return p end
    end
    local Auc = rawget(_G, "AucAdvanced")
    if Auc and Auc.API and Auc.API.GetMarketValue then
        local p = try(Auc.API.GetMarketValue, link)
        if p then return p end
    end
    local atlas = rawget(_G, "AHAtlas_GetPrice")
    if atlas then
        local p = try(atlas, id)
        if p then return p end
    end
    local H = rawget(_G, "Hammerprice")
    if H and H.GetPrice then
        local p = try(H.GetPrice, id)
        if p then return p end
    end
    return nil
end

local function SourceFields(e, src)
    -- what came from Foreverline doesn't go back up
    if not src or src.foreverline then return e end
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
        items[id] = ItemFields(SourceFields({ slot = entry.slot, from = "gs", added = entry.added, have = Have(id), ah = F.Price(id) },
            entry.source or ns.Wish.SourceOf(id)), id)
    end
    for id, e in pairs(ns.Wish.Others()) do
        if not items[id] then
            local slot = e.slot
            if not slot then
                local _, _, _, equipLoc = ((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant)(id)
                local slots = ns.Gear.SlotsFor(equipLoc)
                slot = slots and slots[1]
            end
            items[id] = ItemFields(SourceFields({ slot = slot, from = e.from, rank = e.rank, have = Have(id), ah = F.Price(id) },
                ns.Wish.SourceOf(id)), id)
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
    pendingNames = false
    local out = { format = F.FORMAT, version = F.Version(), locale = GetLocale and GetLocale() or "enUS" }

    if F.SharesDrops() then
        local drops = {}
        for id, s in pairs(db.sources or {}) do
            if type(s) == "table" and s.seen and s.iid then
                drops[id] = ItemFields({ iid = s.iid, eid = s.eid, instance = s.instance, boss = s.boss, n = s.n or 1, t = s.t }, id)
            end
        end
        if next(drops) then out.drops = drops end
        local j = ns.Journal and ns.Journal.Data()
        if j then
            local items = {}
            for id, s in pairs(ns.Journal.Index()) do
                items[id] = { iid = s.iid, eid = s.eid, instance = s.instance, boss = s.boss }
            end
            if next(items) then out.journal = { scanned = j.scanned, locale = j.locale, items = items } end
        end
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

    if out.drops or out.wishlists or out.journal then db.foreverline = out else db.foreverline = nil end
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
    if d.world then
        -- a world drop: "instance" is the zone it drops in
        return { zone = instance, world = true, foreverline = true }
    end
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

-- Names that were missing came in: write once more (a moment later, all at once)
local rewriting = false
ns.On("GET_ITEM_INFO_RECEIVED", function()
    if not pendingNames or rewriting then return end
    rewriting = true
    ns.After(2, function() rewriting = false; F.Write() end)
end)

ns.On("PLAYER_LOGIN", function() F.Write() end)
ns.On("PLAYER_LOGOUT", function() F.Write() end)
