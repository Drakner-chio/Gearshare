-- GearShare: the game's own dungeon journal as a source of "where it drops".
--
-- /gs journal goes once through every instance in the journal (tier by tier,
-- dungeons and raids), every boss and its loot, and keeps the result in
-- GearShareDB.journal. Wishes and drops of unknown origin then find their
-- instance and boss there, and the list goes to Foreverline with the rest.
-- The game's data, read in the game: nothing taken from other addons or sites.
--
-- GearShareDB.journal = {
--   scanned = time(), locale = "deDE", build = "<client build>",
--   instances = { { jid = journal instance ID, iid = instance map ID, name, raid = true|nil,
--                   bosses = { { jeid = journal encounter ID, eid = encounter ID (as in ENCOUNTER_END),
--                                name, items = { itemID, ... } } } } },
-- }
-- One instance is read per step, so the game doesn't stall.

local ADDON, ns = ...
local L = ns.L
local Plain = ns.Plain
local J = {}
ns.Journal = J

local index   -- [itemID] = { instance, boss, iid, eid, journal = true }

function J.Available()
    return EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex and EJ_SelectInstance
        and EJ_GetEncounterInfoByIndex and EJ_SelectEncounter and C_EncounterJournal
        and C_EncounterJournal.GetLootInfoByIndex and true or false
end

local function Data()
    local j = ns.db and ns.db.journal
    return type(j) == "table" and type(j.instances) == "table" and j or nil
end
J.Data = Data

function J.Rebuild()
    index = {}
    local j = Data()
    if not j then return end
    for _, inst in ipairs(j.instances) do
        for _, boss in ipairs(inst.bosses or {}) do
            for _, id in ipairs(boss.items or {}) do
                if not index[id] then
                    index[id] = { instance = inst.name, boss = boss.name, iid = inst.iid, eid = boss.eid, journal = true }
                end
            end
        end
    end
end

-- Where the journal says an item drops (nil when it doesn't know)
function J.Source(itemID)
    if not index then J.Rebuild() end
    return index[tonumber(itemID or 0)]
end

-- Every item the journal knows: { [itemID] = { instance, boss, iid, eid } }
function J.Index()
    if not index then J.Rebuild() end
    return index
end

local function NumLoot()
    if C_EncounterJournal.GetNumLoot then return C_EncounterJournal.GetNumLoot() end
    return EJ_GetNumLoot and EJ_GetNumLoot() or 0
end

-- Reads one instance: { jid, iid, name, raid, bosses }
local function ReadInstance(jid, name, raid)
    EJ_SelectInstance(jid)
    local info = {}
    if EJ_GetInstanceInfo then info = { EJ_GetInstanceInfo(jid) } end
    local inst = { jid = jid, iid = tonumber(Plain(info[10])), name = Plain(info[1]) or name, raid = raid or nil, bosses = {} }
    for e = 1, 60 do
        local bname, _, jeid, _, _, _, eid = EJ_GetEncounterInfoByIndex(e, jid)
        if not jeid then break end
        EJ_SelectEncounter(jeid)
        local items = {}
        for k = 1, NumLoot() do
            local ok, loot = pcall(C_EncounterJournal.GetLootInfoByIndex, k)
            local id = ok and type(loot) == "table" and tonumber(Plain(loot.itemID))
            if id then items[#items + 1] = id end
        end
        inst.bosses[#inst.bosses + 1] = { jeid = jeid, eid = tonumber(Plain(eid)), name = Plain(bname), items = items }
    end
    return inst
end

local scanning = false
function J.Scan()
    if scanning then return end
    if not J.Available() then
        ns.Print("This game client has no dungeon journal to read.")
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("Not in combat - try again afterwards.")
        return
    end
    local ej = rawget(_G, "EncounterJournal")
    if ej and ej.IsShown and ej:IsShown() then
        ns.Print("Close the dungeon journal first, then /gs journal again.")
        return
    end
    scanning = true
    -- The journal's data may only be there once the game's journal addon is loaded
    local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if load then pcall(load, "Blizzard_EncounterJournal") end
    -- Loot for every class and slot, not only mine
    if EJ_SetLootFilter then pcall(EJ_SetLootFilter, 0, 0) end
    if C_EncounterJournal.SetSlotFilter and Enum and Enum.ItemSlotFilterType then
        pcall(C_EncounterJournal.SetSlotFilter, Enum.ItemSlotFilterType.NoFilter)
    end
    -- All instances, tier by tier
    local todo, seen = {}, {}
    for tier = 1, EJ_GetNumTiers() or 0 do
        EJ_SelectTier(tier)
        for _, raid in ipairs({ false, true }) do
            for i = 1, 200 do
                local jid, name = EJ_GetInstanceByIndex(i, raid)
                if not jid then break end
                if not seen[jid] then
                    seen[jid] = true
                    todo[#todo + 1] = { jid, Plain(name), raid }
                end
            end
        end
    end
    ns.Print("Reading the dungeon journal: %d expansions, %d instances ...", EJ_GetNumTiers() or 0, #todo)
    local out = {}
    local step = 0
    local function Next()
        step = step + 1
        local t = todo[step]
        if not t then
            local bosses, items = 0, 0
            for _, inst in ipairs(out) do
                bosses = bosses + #inst.bosses
                for _, b in ipairs(inst.bosses) do items = items + #b.items end
            end
            ns.db.journal = {
                scanned = time and time() or 0, locale = GetLocale and GetLocale() or "enUS",
                build = GetBuildInfo and select(2, GetBuildInfo()) or nil, instances = out,
            }
            index = nil
            scanning = false
            ns.Print("Journal read: %d instances, %d bosses, %d items.", #out, bosses, items)
            local names = {}
            for _, inst in ipairs(out) do
                if #inst.bosses > 0 then names[#names + 1] = inst.name end
            end
            if #names > 0 then print("  " .. table.concat(names, ", ")) end
            if items == 0 then ns.Print("The journal has no loot for these instances: \"where from\" stays with what the group sees drop.") end
            if ns.Wish then ns.Wish.Changed() end
            return
        end
        local ok, inst = pcall(ReadInstance, t[1], t[2], t[3])
        if ok and inst then out[#out + 1] = inst end
        ns.After(0.05, Next)
    end
    Next()
end
