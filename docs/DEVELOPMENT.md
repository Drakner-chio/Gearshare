# GearShare – development notes

## Files

| File | |
|---|---|
| `Core.lua` | settings (`GearShareDB`), events, roster and names, slash commands |
| `Gear.lua` | what I wear, Pawn scores, `Evaluate(link)`: how much a drop improves my gear |
| `Comm.lua` | addon messages (queue that waits for the end of combat and retries) |
| `Loot.lua` | drops, verdicts, the ranking, posting to chat, `/gs test` |
| `LootWindow.lua`, `GroupWindow.lua` | the two windows |
| `Wishlist.lua` | the wishlist (`GearShareCharDB.wish`), Ctrl+Alt+click, key binding, tooltip line, OneForAll's wishlist, where items come from |
| `WishWindow.lua` | the wishlist window |
| `Bindings.xml` | the key binding "item under the mouse" |
| `Options.lua` | settings window, minimap button, entry in the game's AddOns settings |
| `Theme.lua` | the look (same style as Gatherline, violet accent) |
| `Locale*.lua` | English keys, German translations |

## Protocol (prefix `GearShare`, fields split by `^`)

| Message | Meaning |
|---|---|
| `H^<protocol>^<version>` | hello. Everyone answers with their gear |
| `G^<slot>:<itemID>:<ilvl>:<score>;…` | (part of) the sender's gear. `score` = best Pawn score, empty without Pawn |
| `E^<item>^<status>^<pct>^<ilvl>^<scale>^<reason>^<bis>^<wish>` | the sender's verdict on a drop; `bis` = rank on their Naowh BiS list, `wish` = 1 when on their wishlist (both since 0.2.0, older versions send 7 fields) |
| `C^<item>` | please rate this item (`/gs check`) |

`<item>` is an item string with unique ID, level and spec removed, so it's the
same in every client. Drops are keyed by item ID, random suffix and bonus IDs.
Status: `U` upgrade, `E` empty slot, `S` no upgrade, `X` can't use (`reason`
`need` or `armor`).

## Pawn functions used

`PawnGetItemData`, `PawnGetSingleValueFromItem`, `PawnIsScaleVisible`,
`PawnGetScaleLocalizedName`, `PawnIsArmorBestTypeForPlayer`, `PawnCommon.Scales`,
`PawnIsInitialized` (all from Pawn 2.14, which declares interface 16001).

## Naowh Forever functions used

From the global `NaowhForever` (addon NaowhForever_BiS): `IsBisItem(itemID)` (rank on the
BiS list, nil when off or not on it) and `StatWeights.For`, `.ActiveSpec`, `.Spec`, `.Stats`,
`.Worth`, `.DpsShare`, `.Usable`. Naowh's own upgrade percent (`StatWeights.Gain`) is over the
whole character, so GearShare doesn't use it: it takes `Worth` of the new item and of what is
worn in the slot, like Pawn's values.

## Foreverline (0.4.0, Foreverline.lua)

- Addons can't go online: GearShare writes `GearShareDB.foreverline` (account-wide file
  `WTF/Account/<ACCOUNT>/SavedVariables/GearShare.lua`) on every wishlist change, every drop seen,
  login and logout; nil when there is nothing to share. Format 1 is described at the top of
  `Foreverline.lua`: `drops[itemID] = { iid, eid, instance, boss, n, t }` (only drops really seen,
  `db.sources[id].seen`; `iid` = GetInstanceInfo's 8th value, `eid` = ENCOUNTER_END's encounter ID,
  both language-free) and `wishlists["<name>-<realm>"] = { name, realm, class, faction, updated,
  items[itemID] = { slot, from = "gs"|"ofa", iid, eid, instance, boss | profession, added, have } }`.
  Each character writes only its own entry; the others stay.
- Switches: `GearShareDB.shareDrops` (account), `GearShareCharDB.shareWish` (character).
- Back in: `ForeverlineData.gearshare = { drops = { [itemID] = { iid, eid, instance = {<locale> = name},
  boss = {…} } }, wishes = { [itemID] = { names } } }` from the data addon the app writes. Drops fill
  `Wish.SourceOf` after own sources; wishes go on the tooltip.
- Each drop and wished item also carries `name` (in `locale`), `i` (icon file ID) and `q` (quality)
  when the game has them; a missing name is asked for and written once GET_ITEM_INFO_RECEIVED comes (0.4.1).
- `ns.Foreverline.LIVE = true` since 0.4.1 (the app and the pages are out; only the wording changes).
  Change the format → bump `F.FORMAT` and tell the Foreverline side (project doc
  `claude/foreverline-gearshare.md`).

## Naowh's BiS list as wishes (0.5.0)

`Wish.Naowh()` reads `NaowhForever.BiS.Lists.List()` (the active list: `slots[slot] = itemID` = BiS,
`extra[slot] = { itemID, ... }` = backups) while `NaowhForever.BiS.On()`; cached 2 s. `Wish.Others()`
merges it with OneForAll's list for the window and Foreverline (`from = "naowh"`, `rank`).
Switch `GearShareDB.useNaowh`. Naowh picks don't set `wish` in verdicts (they show as BiS already).

## Dungeon journal (0.6.0, Journal.lua)

`/gs journal`: `EJ_GetNumTiers`/`EJ_SelectTier`/`EJ_GetInstanceByIndex(i, raid)` → every instance once
(by journal ID), `EJ_SelectInstance`, `EJ_GetInstanceInfo` (10th value = instance map ID, as
GetInstanceInfo's 8th), `EJ_GetEncounterInfoByIndex` (3rd = journal encounter ID, 7th = encounter ID as
in ENCOUNTER_END), `EJ_SelectEncounter`, `C_EncounterJournal.GetLootInfoByIndex(k).itemID`. Loot filter
set to all classes and slots first. One instance per 0.05 s. Result in `GearShareDB.journal`
(`instances = { { jid, iid, name, raid, bosses = { { jeid, eid, name, items } } } }`), indexed by item
(`Journal.Source`), used by `Wish.SourceOf` after own drops and before Foreverline. Goes to Foreverline
as `journal = { scanned, locale, items = { [itemID] = { iid, eid, instance, boss } } }`.

Drops and wished items also carry `tt` (0.6.1): the item's tooltip lines `{ left, "rrggbb", right, "rrggbb" }`
from `C_TooltipInfo.GetItemByID` (fallback: hidden `GearShareScanTip`), at most 40 lines of 160 characters,
empty lines left out, cached per session, only once the first line is the item's name.

Wished items also carry `ah` (copper) from `Foreverline.Price` (Auctionator, TSM DBMinBuyout/DBMarket,
Auctioneer, AHAtlas, Hammerprice – Craftline's order).

## OneForAll

OneForAll keeps its namespace private and handles its own item clicks, so GearShare reads
only its saved wishlist (`OneForAllCharDB.wishlist`, `[itemID] = true`) and never writes it.
The key binding works in its windows because they show normal item tooltips.

## Releasing

The same as Gatherline: **Actions → Release → Run workflow** with a version like
`0.1.0` or `0.1.0-beta1`. Before the first CurseForge upload, put
`## X-Curse-Project-ID: …` into `GearShare.toc` and the `CF_API_KEY` secret into
the repo. The optional dependencies on CurseForge (Pawn, Naowh Forever, OneForAll) come from
`.pkgmeta` with every release; GearShare has no required ones.

## Tests

```bash
lua5.1 tests/run.lua    # everything, with a fake game API and a fake Pawn
```

## Testing in the game

- `/gs test` shows a made-up drop with made-up members.
- `/gs check [item]` with a friend in the group shows the whole round trip.
- New files are only picked up after restarting WoW, not after `/reload`.
