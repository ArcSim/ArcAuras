-- Arc Auras, all rights reserved: do not copy or adapt this code into another addon without permission.
-- Aura icons on the engine-owned AuraContainer, and the aura overlay on spell
-- icons. The icon frame is a holder wearing the "missing" look; the engine
-- button anchored over it shows while the aura is up and carries every Aura
-- Active option (a gated glow rides a glow-only button, see Glow gates).
-- Presence can be secret, so it is never read.
local ADDON, NS = ...
local hooksecurefunc = NS.Perf and NS.Perf.Hooks("DriverAura") or hooksecurefunc   -- /arcperf times what they run
local CreateFrame = NS.Perf and NS.Perf.Frames("DriverAura") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local C_Timer = NS.Perf and NS.Perf.Timers("DriverAura") or C_Timer   -- /arcperf times what they run
local Store = NS.Store
local Events = NS.Events
local Factory = NS.Factory

local Driver = {}
NS.DriverAura = Driver

-- Capability probe as well as a version gate: Forever (1.60.x, branched from
-- retail 12.1.5) has the AuraContainer engine under a lower build number.
local IS_121 = ((select(4, GetBuildInfo()) or 0) >= 120100)
    or (C_Secrets and C_Secrets.ShouldAurasBeSecret ~= nil)
local FB_OK = UIParent.SetIsFrameBuffer ~= nil and UIParent.SetFlattensRenderLayers ~= nil

local entries = {}        -- [iconId] = { rec, holder, subs={ {unit,key,container,harmful,frame,inStage} }, glows={ same }, parked, gen, stage, staged, erase, fbOn }
local allContainers = {}  -- { {unit=, frame=} } for target-swap refresh
local pendingCreate = {}  -- [iconId] = true, deferred while auras are secret
local combatQueue = {}    -- [entry] = parked flag, filter edits queued in combat
local loadWindowOver = false
local MG = {}             -- Missing glows on a layer of their own (entry.mlanes)

-- A frame of ours born on UIParent (a stage, a container) takes the holder's
-- layout scale (Engine.FollowScale; written only on a change).
local function FollowScale(f, holder)
    local E = NS.LayoutEngine
    if E and E.FollowScale and f and holder then E.FollowScale(f, holder) end
end

-- For the combat-only glows. InCombatLockdown is still false while
-- PLAYER_REGEN_DISABLED runs, so the combat events carry it.
local inCombat = InCombatLockdown() and true or false

local function AurasSecretNow()
    if not (C_Secrets and C_Secrets.ShouldAurasBeSecret) then return false end
    local v = C_Secrets.ShouldAurasBeSecret()
    -- On Forever the probe can return a secret boolean, which throws on a test.
    -- A secret answer means restrictions are on.
    if issecretvalue and issecretvalue(v) then return true end
    return v == true
end

function Driver.IsAvailable() return IS_121 end

-- The holder's height as a plain number, for text scaling (base 36). The
-- holder is our frame; an engine button's size is never read. A button made in
-- the load window has no holder yet: the size its icon will get, from the
-- records, so its texts and glows are never drawn for another size.
local function HolderPx(entry)
    local h = entry and entry.holder
    local px = h and h.GetHeight and h:GetHeight()
    if type(px) ~= "number" or (issecretvalue and issecretvalue(px)) or px <= 0 then
        local E = NS.LayoutEngine
        if h or not (E and E.IconSize and entry and entry.rec) then return 36 end
        local w
        w, px = E.IconSize(entry.rec)
        return px, w
    end
    return px
end

-- True when a visible missing look sits under the button; raw settings, so no
-- preview alpha floor. An own Missing look that shows it counts, whatever holds now.
function Driver.GhostShown(rec)
    -- not learned yet: no missing look at all (Store.AuraDormant)
    if rec ~= nil and Store.AuraDormant and Store.AuraDormant(rec) then return false end
    if rec ~= nil and NS.OwnLooks and NS.OwnLooks.ShowsMissing(rec) then return true end
    return rec ~= nil and Store.Resolve(rec, "auraMissing", "showWhileMissing") ~= false
        and (Store.Resolve(rec, "auraMissing", "missingAlpha") or 1) > 0
end

function Driver.EraserAvailable() return FB_OK and IS_121 end

-- True when the icon needs its stage: only such an icon pays for one.
function Driver.NeedsEraser(rec)
    if not (FB_OK and IS_121 and rec) then return false end
    if rec.kind ~= "aura" then
        -- a cooldown icon's aura erases the cooldown's look while its own shows
        -- (none at Active 0: a glow-only aura keeps the cooldown), where the
        -- plate alone would not hide it: a look or countdown past the art, or a dimmed aura
        if not Driver.ShapeFor(rec) then return false end
        -- the stacks state's cut erases the icon under the aura's button too
        if Driver.CountCutsLook(rec) then return true end
        local aA = Store.Resolve(rec, "auraActive", "activeAlpha") or 1
        if aA <= 0 or Factory.AuraGlowOnly(rec) then return false end
        return aA < 1 or Factory.CooldownLookReaches(rec)
    end
    if Driver.TimeGateFrac(rec) then return true end
    -- the stacks state's cut needs its stage (a glow alone does not)
    if Driver.CountCutsLook(rec) then return true end
    if not Driver.GhostShown(rec) then return false end
    if Store.Resolve(rec, "appearance", "forceHideIcon") == true then return true end
    if (Store.Resolve(rec, "auraActive", "activeAlpha") or 1) < 1 then return true end
    -- a Missing glow or custom text can sit past the art, which covers only itself
    return Factory.HasMissingGlow(rec) or Factory.HasMissingText(rec)
end

local function AuraButtonOpts(entry)
    local px, planned = HolderPx(entry)
    local h = entry and entry.holder
    local w = planned or (h and h.GetWidth and h:GetWidth())
    if type(w) ~= "number" or (issecretvalue and issecretvalue(w)) or w <= 0 then w = px end
    local rec = entry and entry.rec
    -- a spell icon's overlay always has its cooldown under it: the plate
    -- keeps a dimmed aura look from showing the cooldown through
    local ghost = (rec ~= nil and rec.kind ~= "aura") or Driver.GhostShown(rec)
    return { w = w, h = px, ghost = ghost, erase = (entry and entry.erase) == true }
end

-- Tracking shape and filters
-- One button per icon: one unit and aura type, with every tracked spell ID in
-- its candidate filter; the engine picks which match to show. The shape:
--   driver.spellID   primary id (ghost art, name, tooltip)
--   driver.spellIDs  full list, primary first, when there is more than one
--   driver.auraType  "buff" | "debuff" ("petbuff" reads as a pet buff)
--   driver.unit      player | target | focus | pet | party1..party4
--   driver.caster    nil = anyone | "mine" | "others" (ownOnly reads as "mine")
--   driver.dispelType nil = the spell IDs | "Magic" | "Curse" | "Disease" | "Poison":
--                    any debuff of that type, the game's own dispel-type filter

local AURA_UNITS = { player = true, target = true, focus = true, pet = true,
    party1 = true, party2 = true, party3 = true, party4 = true }
Driver.AURA_UNITS = AURA_UNITS

-- The game filters dispel types on every unit (only spell IDs are refused on
-- a friendly unit's debuffs), so a type icon reads its party's debuffs.
Driver.DISPEL_TYPES = { Magic = true, Curse = true, Disease = true, Poison = true }
function Driver.TypeOf(d)
    local t = type(d) == "table" and d.dispelType or nil
    return Driver.DISPEL_TYPES[t] and t or nil
end

local function ShapeOf(d)
    d = d or {}
    local t = d.auraType or "buff"
    -- a debuff type (Driver.TypeOf) is a debuff; spelled out so the bars' lift of this function stands alone
    local dt = d.dispelType
    if dt == "Magic" or dt == "Curse" or dt == "Disease" or dt == "Poison" then t = "debuff" end
    local unit = d.unit
    if not AURA_UNITS[unit] then
        unit = (t == "debuff" and "target") or (t == "petbuff" and "pet") or "player"
    end
    local caster = d.caster
    if caster ~= "mine" and caster ~= "others" then
        caster = d.ownOnly and "mine" or nil
    end
    return unit, t == "debuff", caster
end
Driver.ShapeOf = ShapeOf

local function LaneOf(d)
    local unit, harmful = ShapeOf(d)
    return unit, harmful
end
Driver.LaneOf = LaneOf

-- "You, then your target", the Cooldown Manager's rule: your buff on you, and
-- while you have none, the aura on your target. Your button sits RISE levels
-- above the target's (one over its whole stack: Factory.BUTTON_STACK.gate + 1),
-- so it covers it whenever both are up; presence is never read.
local RISE = 11
Driver.RISE = RISE

-- A cooldown icon's look rides its aura's stage: the aura's buttons sit over
-- the highest level a cooldown glow can take (30, plus RISE), so their eraser
-- reaches every glow under them.
local STAGE_LIFT = 37
Driver.STAGE_LIFT = STAGE_LIFT

local function TwoUnits(d)
    return type(d) == "table" and d.unit == "player" and d.unit2 == "target"
end
Driver.TwoUnits = TwoUnits

-- Several units (driver.units, in order, the first also driver.unit): one
-- button per unit with the icon's aura type, each a RISE over the next, so the
-- first unit that has the aura covers the rest; presence is never read.
-- "raid" in the list stands for raid1..raid40, one button each; "group" (Any
-- group member) for you, party1..4 and raid1..raid40, the roster switching on
-- only the ones that name a member now (UnitAbsent), so it works solo, in a
-- party and in a raid; "pets" for the group's pets (partypet1..4, and
-- raidpet1..40 when the raid or the group is listed): a jumping heal lands on
-- pets too.
local RAID_UNITS = {}
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end
Driver.RAID_UNITS = RAID_UNITS
local GROUP_UNITS = { "player", "party1", "party2", "party3", "party4" }
for i = 1, 40 do GROUP_UNITS[#GROUP_UNITS + 1] = RAID_UNITS[i] end
Driver.GROUP_UNITS = GROUP_UNITS
local PARTY_PETS, RAID_PETS = {}, {}
for i = 1, 4 do PARTY_PETS[i] = "partypet" .. i end
for i = 1, 40 do RAID_PETS[i] = "raidpet" .. i end
Driver.PARTY_PETS, Driver.RAID_PETS = PARTY_PETS, RAID_PETS
local function Listed(d, word)
    for _, u in ipairs(d.units) do
        if u == word then return true end
    end
    return false
end
-- the icon watches the raid's members: Raid or Any group member listed
local function HasRaid(d)
    if type(d) ~= "table" or type(d.units) ~= "table" then return false end
    return Listed(d, "raid") or Listed(d, "group")
end
Driver.HasRaid = HasRaid
-- How its player and party slots follow the roster: nil without Any group
-- member; "self" when you are in the list only through it (in a raid your raid
-- token stands for you); "group" when You is listed on its own as well.
local function GroupMode(d)
    if type(d) ~= "table" or type(d.units) ~= "table" or not Listed(d, "group") then return nil end
    return Listed(d, "player") and "group" or "self"
end
Driver.GroupMode = GroupMode
local function UnitList(d)
    if type(d) ~= "table" or type(d.units) ~= "table" then return nil end
    local out, seen = {}, {}
    local function Add(set)
        for _, r in ipairs(set) do
            if not seen[r] then
                seen[r] = true
                out[#out + 1] = r
            end
        end
    end
    for _, u in ipairs(d.units) do
        if u == "raid" then
            Add(RAID_UNITS)
        elseif u == "group" then
            Add(GROUP_UNITS)
        elseif u == "pets" then
            Add(PARTY_PETS)
            if HasRaid(d) then Add(RAID_PETS) end
        elseif AURA_UNITS[u] and not seen[u] then
            seen[u] = true
            out[#out + 1] = u
        end
    end
    return #out >= 2 and out or nil
end
Driver.UnitList = UnitList

-- the list as saved (player, party1, raid ...), nil for one unit
function Driver.UnitTokens(d)
    if type(d) ~= "table" or type(d.units) ~= "table" then return nil end
    local out = {}
    for _, u in ipairs(d.units) do
        if u == "raid" or u == "group" or u == "pets" or AURA_UNITS[u] then out[#out + 1] = u end
    end
    return out
end

local function HasPets(d)
    if type(d) ~= "table" or type(d.units) ~= "table" then return false end
    return Listed(d, "pets")
end
Driver.HasPets = HasPets

-- A group button whose token names nobody it should watch now: a raid slot
-- outside a raid or past the roster, a party pet slot outside a party or past
-- its members, and on an icon that watches the raid, the party slots while in
-- a raid (the raid slots cover your group). With Any group member (group, from
-- GroupMode) also a party slot past the party's members, and in a raid your
-- own player slot when the list has you only through it. Its slot is switched
-- off so it reads no auras; the roster is plain in combat.
function Driver.UnitAbsent(unit, raidIcon, group)
    if type(unit) ~= "string" then return false end
    local n = unit:match("^raid(%d+)$") or unit:match("^raidpet(%d+)$")
    if n then
        if not (IsInRaid and IsInRaid()) then return true end
        local m = GetNumGroupMembers and GetNumGroupMembers()
        if type(m) ~= "number" or (issecretvalue and issecretvalue(m)) then return false end
        return tonumber(n) > m
    end
    local inRaid = IsInRaid ~= nil and IsInRaid() == true
    n = unit:match("^partypet(%d)$")
    if n then
        if inRaid then return raidIcon == true end
        local m = GetNumGroupMembers and GetNumGroupMembers()
        if type(m) ~= "number" or (issecretvalue and issecretvalue(m)) then return false end
        return tonumber(n) > m - 1
    end
    n = unit:match("^party(%d)$")
    if n and raidIcon then
        if inRaid then return true end
        if not group then return false end
        local m = GetNumGroupMembers and GetNumGroupMembers()
        if type(m) ~= "number" or (issecretvalue and issecretvalue(m)) then return false end
        return tonumber(n) > m - 1
    end
    if unit == "player" and group == "self" then return inRaid end
    return false
end

-- In list order (d.sort "list"): one button per listed aura, the first over
-- the rest, so it covers them whenever it is up; presence is never read. The
-- ranks: one aura each, the last of LIST_MAX taking any left over; nil
-- unless two or more.
Driver.LIST_MAX = 6
local function ListRanks(d)
    if type(d) ~= "table" or d.sort ~= "list" or Driver.TypeOf(d) then return nil end
    local ids = Store.AuraIDList(d)
    if #ids < 2 then return nil end
    local out = {}
    for i, id in ipairs(ids) do
        if i < Driver.LIST_MAX then
            out[i] = { id }
        else
            out[Driver.LIST_MAX] = out[Driver.LIST_MAX] or {}
            table.insert(out[Driver.LIST_MAX], id)
        end
    end
    return out
end
Driver.ListRanks = ListRanks

-- A spell icon's auras with their own type, unit or caster (Store.AuraGroups):
-- one button per group, in list order, the first over the rest; nil unless two
-- or more.
local function AuraGroups(d)
    if type(d) ~= "table" or type(d.per) ~= "table" then return nil end
    local g = Store.AuraGroups(d)
    return #g >= 2 and g or nil
end
Driver.AuraGroups = AuraGroups

-- more than one button: you, then your target, several units, list order, or
-- auras of their own shapes
local function MultiUnit(d)
    return TwoUnits(d) or UnitList(d) ~= nil or ListRanks(d) ~= nil or AuraGroups(d) ~= nil
end
Driver.MultiUnit = MultiUnit

-- When several of its auras are up, which one the game shows (d.sort): its
-- own order (nil), the newest, or by time left. Set when the slot is made, so
-- a new pick is a lane change. The numbers stand in for a client that has
-- not loaded the aura engine yet.
Driver.SORTS = { newest = { "AuraInstanceIDOnly", "Reverse" }, soonest = { "ExpirationOnly", "Normal" },
    last = { "ExpirationOnly", "Reverse" } }
Driver.SORT_IDS = { AuraInstanceIDOnly = 8, ExpirationOnly = 5, Normal = 0, Reverse = 1 }
function Driver.SortOf(d)
    if type(d) ~= "table" then return nil end
    if d.sort == "list" or Driver.SORTS[d.sort] then return d.sort end
    return nil
end
function Driver.SortArgs(sort)
    local p = sort and Driver.SORTS[sort]
    if not p then return nil end
    local E, D = AuraContainerSortMethod, AuraContainerSortDirection
    return (E and E[p[1]]) or Driver.SORT_IDS[p[1]], (D and D[p[2]]) or Driver.SORT_IDS[p[2]]
end
-- Offered where the icon has its own slot and lists two or more auras: a
-- Dynamic aura group's rows place every member from one flow.
function Driver.SortOK(rec)
    if not rec then return false end
    if rec.kind == "aura" then
        local g = rec.groupId and Store.Get(rec.groupId)
        if g and g.groupKind == "aura" and Store.Resolve(g, "arrangement", "dynamicLayout") == true then
            return false
        end
    end
    local d = Driver.ShapeFor and Driver.ShapeFor(rec)
    return d ~= nil and Driver.SpellIDList ~= nil and #Driver.SpellIDList(d) >= 2
end
-- a slot's options with its lane's pick
local function SlotSort(opts, lane)
    local m, dir = Driver.SortArgs(lane.sort)
    if m then opts.sortMethod, opts.sortDirection = m, dir end
    return opts
end

-- One lane per unit (the glow lanes' set).
local function UnitLanes(d)
    local unit, harmful = LaneOf(d)
    local sort = Driver.SortOf(d)
    if TwoUnits(d) then
        return { { unit = "player", harmful = false, rise = RISE, sort = sort },
            { unit = "target", harmful = harmful, sort = sort } }
    end
    local list = UnitList(d)
    if list then
        local out = {}
        for i, u in ipairs(list) do
            out[i] = { unit = u, harmful = harmful, rise = (#list - i) * RISE, sort = sort }
        end
        return out
    end
    return { { unit = unit, harmful = harmful, sort = sort } }
end
Driver.UnitLanes = UnitLanes

-- The icon's buttons: one per unit, or in list order one per unit and rank,
-- yours over the target's, each unit's first rank highest.
local function LanesFor(d)
    local groups = AuraGroups(d)
    if groups then
        local out = {}
        for i, g in ipairs(groups) do
            out[i] = { unit = g.unit, harmful = g.harmful, caster = g.caster, rank = i, rankIDs = g.ids }
        end
        for i, l in ipairs(out) do l.rise = (#out - i) * RISE end
        return out
    end
    local base = UnitLanes(d)
    local ranks = ListRanks(d)
    if not ranks then return base end
    local out = {}
    for _, l in ipairs(base) do
        for r, ids in ipairs(ranks) do
            out[#out + 1] = { unit = l.unit, harmful = l.harmful, sort = "list", rank = r, rankIDs = ids }
        end
    end
    for i, l in ipairs(out) do l.rise = (#out - i) * RISE end
    return out
end
Driver.LanesFor = LanesFor

-- one string per lane set, so a switch between one and two units (or a new
-- pick of which aura shows) rewires
local function LaneSig(list)
    local t = {}
    for i, l in ipairs(list) do
        t[i] = l.unit .. (l.harmful and ":h" or ":b") .. ":" .. (l.sort or "")
            .. (l.rankIDs and (":" .. table.concat(l.rankIDs, "+")) or "") .. (l.caster and (":" .. l.caster) or "")
    end
    return table.concat(t, ",")
end

-- lane: anything with .harmful (a lane or a live sub). Caster goes in the
-- filter string (PLAYER: you, your pet or vehicle; !PLAYER: anyone else) and
-- narrows every unit. It is read from the record, so an edit needs no rewire.
local function FilterForLane(d, lane)
    local _, _, caster = ShapeOf(d)
    -- a group of auras with their own caster ("any": anyone)
    if lane.caster then caster = lane.caster ~= "any" and lane.caster or nil end
    local f = lane.harmful and "HARMFUL" or "HELPFUL"
    if caster == "mine" then return f .. "|PLAYER" end
    if caster == "others" then return f .. "|!PLAYER" end
    return f
end
Driver.FilterForLane = FilterForLane

-- The aura entry point lives in the Store (ONE RESOLVE PER QUESTION) so every
-- aura reader shares it: the typed IDs (AuraIDList), and with Follow my rank
-- your rank of each (AuraRank), never an override.
local SpellIDList = Store.AuraIDList
Driver.SpellIDList = SpellIDList
Driver.KnownRank = Store.AuraRank
local TrackedIDs = Store.TrackedAuraIDs
Driver.TrackedIDs = TrackedIDs

-- Every tracked id on the one button. No ids gets the never-matching id 0,
-- never an empty set: a HELPFUL slot with no id filter shows an arbitrary buff.
-- A type icon's map holds its type's name instead, which Driver.Cand turns
-- into the type filter, so its slot is never left open either.
local function IncludeMap(d)
    local t = Driver.TypeOf(d)
    if t then return { [t] = true } end
    return Store.AuraIncludeMap(d)
end
Driver.IncludeMap = IncludeMap

-- The candidate filters for a map: a type's name filters by dispel type, the
-- never-matching id 0 parks, anything else filters by spell ID.
function Driver.Cand(ids)
    local types
    for k in pairs(ids) do
        if Driver.DISPEL_TYPES[k] then
            types = types or {}
            types[k] = true
        end
    end
    if types and ids[0] == nil then return { includeDispelTypes = types } end
    return { includeSpellIDs = ids }
end
-- A lane's own ids: its rank's in list order, else every tracked id.
local function LaneMap(d, lane)
    if lane.rankIDs then
        return IncludeMap({ spellID = lane.rankIDs[1], spellIDs = lane.rankIDs, followRank = d.followRank })
    end
    return IncludeMap(d)
end

-- The icon's own aura as plain facts, one per lane: its unit, side, filter and ids.
function Driver.LaneSpecs(rec)
    local out = {}
    local d = Driver.ShapeFor(rec)
    if type(d) ~= "table" then return out end
    for _, lane in ipairs(LanesFor(d)) do
        out[#out + 1] = { unit = lane.unit, harmful = lane.harmful == true, filter = FilterForLane(d, lane),
            ids = LaneMap(d, lane) }
    end
    return out
end

-- An id map as a comparable string. A container rebuilds on every candidate
-- filter it is sent, changed or not, and each rebuild restarts what its
-- buttons show, so a set equal to the last one sent is never sent again.
local function FilterSig(ids)
    local t = {}
    for id in pairs(ids) do t[#t + 1] = tostring(id) end
    table.sort(t)
    return table.concat(t, ",")
end
Driver.FilterSig = FilterSig

-- Glow lanes: in combat the icon's button can't be restyled and never says
-- which id it shows, so a gated glow 1 ("Glow for", "Glow only in combat") and
-- every glow 2-4 ride their own engine button whose filter holds just that
-- glow's ids, in a container we own. Its alpha is the combat switch; a
-- container Show / Hide rebuilds it.

-- "Glow for" choices: one per spell name (its ranks together), in the icon's
-- order, each keyed by its first id.
local function GlowSpellGroups(d)
    local out, byName = {}, {}
    for _, id in ipairs(SpellIDList(d)) do
        local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) -- raw-id: the typed aura's own name, a pick's label
        local key = name or ("#" .. id)
        local g = byName[key]
        if g then
            g.n = g.n + 1
        else
            g = { id = id, name = name or ("Spell " .. id), n = 1 }
            byName[key] = g
            out[#out + 1] = g
        end
    end
    return out
end
Driver.GlowSpellGroups = GlowSpellGroups

-- A gate needs the icon's own button: an aura icon, and not a member of a
-- Dynamic aura group, whose rows draw it in play, nor a type's look on a group
-- showing every aura (_adNoHolder), which has no lane either.
function Driver.GlowLaneOK(rec)
    if not (IS_121 and rec and rec.kind == "aura") or rec._adNoHolder then return false end
    local g = rec.groupId and Store.Get(rec.groupId)
    if g and g.groupKind == "aura"
        and Store.Resolve(g, "arrangement", "dynamicLayout") == true then
        return false
    end
    return true
end

-- The icons that can show something over their cooldown ("On this icon"):
-- spells, and items and trinkets (their use spell stands in for the spell),
-- and a Custom Icon's "Aura on this icon".
local OVERLAY_KINDS = { spell = true, item = true, trinket = true, timer = true }
Driver.OVERLAY_KINDS = OVERLAY_KINDS

-- A spell icon's aura overlay draws glow 1 alone, on the overlay's button;
-- Glow only in combat moves it onto a lane of its own.
function Driver.OverlayGlowLaneOK(rec)
    return IS_121 and rec ~= nil and OVERLAY_KINDS[rec.kind] == true and Driver.ShapeFor(rec) ~= nil
end

-- Missing and Always glows: an aura icon's holder draws them, or its Dynamic
-- group's row, so a group member takes them too.
function Driver.HolderGlowOK(rec)
    return IS_121 and rec ~= nil and rec.kind == "aura"
end

-- A type's look on a group showing every aura (_adNoHolder: its button draws
-- every glow, as a row's does) has nothing under the button for a Missing one.
-- A cooldown icon's aura has them too, each on a layer of its own (MG): the
-- icon's stage holds the cooldown's look.
function Driver.MissingGlowOK(rec)
    if rec ~= nil and rec.kind ~= "aura" then return FB_OK and IS_121 and Driver.ButtonOver(rec) == true end
    return FB_OK and Driver.HolderGlowOK(rec) and not rec._adNoHolder
end

-- Glow for and Glow only in combat: a lane of the icon's own, or of its
-- Dynamic group's row.
function Driver.GlowGateOK(rec)
    return Driver.HolderGlowOK(rec)
end

-- Show only when little time is left: an aura icon outside a Dynamic group,
-- on one unit (a several-unit icon's ladder has no rung for it).
function Driver.TimeGateOK(rec)
    return FB_OK and Driver.GlowLaneOK(rec) and not MultiUnit(rec.driver)
end

-- The share of time left the live look shows under, or nil: off, or seconds
-- with no length typed in (the icon then shows the whole time).
function Driver.TimeGateFrac(rec)
    if not (Driver.TimeGateOK(rec)
        and Store.Resolve(rec, "auraActive", "activeTimeOnly") == true) then
        return nil
    end
    local R = function(k) return Store.Resolve(rec, "auraActive", k) end
    local frac
    if (R("activeTimeUnit") or "pct") == "sec" then
        local len = R("activeTimeLen") or 0
        if len <= 0 then return nil end
        frac = (R("activeTimeSec") or 3) / len
    else
        frac = (R("activeTimePct") or 30) / 100
    end
    if frac >= 1 then return nil end
    return frac
end

-- The stacks state: the same icons as the time gate.
function Driver.CountGateOK(rec)
    -- a cooldown icon's aura: the aura's button covers the icon in its stage,
    -- so the cut inside that button takes the whole icon with it
    if rec and rec.kind ~= "aura" then
        local sh = FB_OK and Driver.ButtonOver(rec) and Driver.ShapeFor(rec)
        return type(sh) == "table" and not MultiUnit(sh)
    end
    return Driver.TimeGateOK(rec)
end

-- Why an icon cannot have the stacks state, so the picker can say it:
-- "dynamic" (its Close gaps aura group draws it in the group's rows) or
-- "units" (several units); nil when it can, or has no aura to count.
function Driver.CountGateBlock(rec)
    if not (FB_OK and IS_121 and rec) or rec._adNoHolder then return nil end
    if rec.kind ~= "aura" then
        local sh = Driver.ButtonOver(rec) and Driver.ShapeFor(rec)
        return (type(sh) == "table" and MultiUnit(sh)) and "units" or nil
    end
    if Driver.CountGateOK(rec) then return nil end
    local g = rec.groupId and Store.Get(rec.groupId)
    if g and g.groupKind == "aura" and Store.Resolve(g, "arrangement", "dynamicLayout") == true then
        return "dynamic"
    end
    if MultiUnit(rec.driver) then return "units" end
    return nil
end

-- The look order (the Effects tab's list, higher wins) on a cooldown icon its
-- aura covers: auraActive.lookOrder holds the keys top first. Returns the
-- spell states ranked over the aura and the stacks states ranked under it
-- (key sets), or nil while the order is today's (none set, or no aura).
Driver.ORDER_SPELL_KEYS = Factory.ORDER_SPELL_KEYS
function Driver.OrderMarks(rec)
    if not (rec and rec.kind ~= "aura" and Driver.ButtonOver(rec)) then return nil end
    local s = Store.Resolve(rec, "auraActive", "lookOrder")
    if type(s) ~= "string" or s == "" then return nil end
    if rec._adOrderStr == s then return rec._adOrderAbove, rec._adOrderUnder end
    local above, under, seen = {}, {}, false
    for k in s:gmatch("[^,]+") do
        if k == "overlay" then
            seen = true
        elseif not seen and Driver.ORDER_SPELL_KEYS[k] then
            above[k] = true
        elseif seen and k:find("^stacks") then
            under[k] = true
        end
    end
    if not seen then above, under = {}, {} end
    rec._adOrderStr, rec._adOrderAbove, rec._adOrderUnder = s, above, under
    return above, under
end

-- A count state's rules (Schema.COUNT_RULES but "any").
Driver.COUNT_KINDS = { least = true, most = true, exactly = true, between = true }
Driver.COUNT_KEEPS = { labels = "labels", texts = "texts", rest = "rest" }

-- Whether a plain count c meets state s's rule.
function Driver.CountMeets(s, c)
    if s.kind == "least" then return c >= s.a end
    if s.kind == "most" then return c <= s.a end
    return c >= s.a and c <= s.b
end

-- A count state's look: its opacity, grey, tint (a colour, or nil), glow and
-- what stays at opacity 0 (Schema.COUNT_KEEP_LABELS; nil: nothing does).
function Driver.CountLook(rec, sec, pre)
    local R = function(k) return Store.Resolve(rec, sec, pre .. k) end
    local a = tonumber(R("Alpha")) or 1
    if a < 0 then a = 0 elseif a > 1 then a = 1 end
    return { alpha = a, grey = R("Desaturate") == true,
        tint = (R("TintEnabled") == true) and (R("TintColor") or { 1, 0.3, 0.3, 1 }) or nil,
        glow = R("Glow") == true, keep = Driver.COUNT_KEEPS[R("Keep") or "none"] }
end

-- What a state's look asks of its count's window (inside: it covers the look
-- while the rule holds): whole = opacity 0 cuts everything away, or all under
-- what `keep` leaves; copy = the art and border redrawn at its opacity, grey or
-- tint over a cut; glow = its glow shown only there; swipe = an aura button's
-- swipe and countdown cut there (look.noSwipe; a charges state's go another
-- way, Driver.SwipeRuns). nil when the look changes nothing.
function Driver.CountCut(s)
    if not s then return nil end
    local L = s.look
    s.inside = true
    s.whole = L.alpha <= 0
    s.copy = not s.whole and (L.alpha < 1 or L.grey or L.tint ~= nil or L.show == true)
    s.keep = s.whole and L.keep or nil
    s.glow = (not s.whole or s.keep == "rest") and L.glow
    s.swipe = (L.noSwipe == true and (not s.whole or s.keep == "rest" or s.keep == "texts")) or nil
    if not (s.whole or s.copy or s.glow or s.swipe) then return nil end
    return s
end

-- Stacks state n (1 by default; Schema.STACK_SLOTS of them), or nil (any
-- count, or not offered): when it holds (kind least / most / exactly /
-- between, a and b), the bar's top count, and its look (Driver.CountLook).
local function StackPre(n) return (n and n > 1) and ("stacks" .. n) or "stacks" end

-- Stacks state m is set, and hides the swipe and countdown / keeps every text at 0%.
local function StackSet(rec, m, what)
    local R = function(k) return Store.Resolve(rec, "auraActive", StackPre(m) .. k) end
    if not Driver.COUNT_KINDS[R("Rule") or "any"] then return false end
    if what == "swipe" then return R("HideSwipe") == true end
    return (tonumber(R("Alpha")) or 1) <= 0 and R("Keep") == "texts"
end

-- Whether stacks state n can hide the swipe and countdown. Its look is redrawn
-- without them, so not where the game draws a piece of it (the dispel border,
-- a countdown with its colors in percent), nor under Before that, nor on an
-- icon of several units (their buttons sit closer than it needs), nor while
-- another state keeps every text: that one's countdown draws over the glows,
-- this one's under them.
function Driver.StackSwipeOK(rec, n)
    if not (rec and rec.kind == "aura") then return false end
    if Store.Resolve(rec, "appearance", "forceHideIcon") == true
        or Store.Resolve(rec, "appearance", "dispelBorder") == true
        or Factory.PercentTimeText(rec) or Factory.TimeGateBefore(rec) > 0 or Driver.Rise(rec) > 0 then
        return false
    end
    for m = 1, (NS.Schema and NS.Schema.STACK_SLOTS) or 1 do
        if m ~= (n or 1) and StackSet(rec, m, "texts") and not StackSet(rec, m, "swipe") then return false end
    end
    return true
end

-- Whether stacks state n can keep every text at 0%: see above.
function Driver.StackTextsOK(rec, n)
    if not (rec and rec.kind == "aura") or StackSet(rec, n or 1, "swipe") then return true end
    for m = 1, (NS.Schema and NS.Schema.STACK_SLOTS) or 1 do
        if m ~= (n or 1) and StackSet(rec, m, "swipe") then return false end
    end
    return true
end

function Driver.StacksState(rec, n)
    if not Driver.CountGateOK(rec) then return nil end
    local pre = StackPre(n)
    local R = function(k) return Store.Resolve(rec, "auraActive", pre .. k) end
    local kind = R("Rule") or "any"
    if not Driver.COUNT_KINDS[kind] then return nil end
    local a = math.max(1, math.floor(tonumber(R("A")) or 3))
    local b = (kind == "between") and math.max(a, math.floor(tonumber(R("B")) or 5)) or a
    -- one past the rule's high end at least, so a count over it reads as over
    local top = math.max(a, b) + 1
    local id = TrackedIDs(Driver.ShapeFor(rec) or {})[1]
    local Max = C_Spell and C_Spell.GetSpellMaxCumulativeAuraApplications
    local m = (id and Max) and Max(id)
    if type(m) == "number" and not (issecretvalue and issecretvalue(m)) and m > top then top = m end
    local look = Driver.CountLook(rec, "auraActive", pre)
    look.show = R("ShowArt") == true and Factory.AuraGlowOnly(rec) == true
    look.noSwipe = R("HideSwipe") == true and Driver.StackSwipeOK(rec, n)
    -- ranked under Aura active (which holds whenever it does): only its glow
    local _, under = Driver.OrderMarks(rec)
    if under and under[pre] then look = { alpha = 1, grey = false, tint = nil, glow = look.glow } end
    return { kind = kind, a = a, b = b, max = top, slot = n or 1, pre = pre, look = look }
end

-- What the icon's button carries for stacks state n (Driver.CountCut), or nil.
function Driver.CountGate(rec, n)
    return Driver.CountCut(Driver.StacksState(rec, n))
end

-- A stacks state cuts the look (opacity 0) or redraws it (a copy): the stage it needs.
function Driver.CountCutsLook(rec)
    for _, g in ipairs(Driver.CountGates(rec) or {}) do
        if g.whole or g.copy or g.swipe then return true end
    end
    return false
end

-- The charges state: spell icons whose spell has charges, and a totem icon
-- set to Any, whose count is how many of its totems are out.
function Driver.TotemCountOK(rec)
    local S = NS.Schema
    if not (rec and rec.kind == "totem" and S and S.TotemBySpell and S.TotemBySpell(rec)) then return false end
    local DT = NS.DriverTotem
    return DT ~= nil and DT.Which(rec.driver) == nil
end
function Driver.ChargeGateOK(rec)
    if not (FB_OK and IS_121 and rec) then return false end
    if rec.kind == "totem" then return Driver.TotemCountOK(rec) end
    if rec.kind ~= "spell" then return false end
    local DC = NS.DriverCooldown
    return DC ~= nil and DC.IsCharge ~= nil and DC.IsCharge(rec) == true
end

-- Charges state n (1 by default; Schema.CHARGE_SLOTS of them), or nil: as a
-- stacks state, its top from the spell's plain charge cap (one past the rule's
-- high end at least).
local function ChargePre(n) return (n and n > 1) and ("charges" .. n) or "charges" end
function Driver.ChargesState(rec, n)
    if not Driver.ChargeGateOK(rec) then return nil end
    local pre = ChargePre(n)
    local R = function(k) return Store.Resolve(rec, "states", pre .. k) end
    local kind = R("Rule") or "any"
    if not Driver.COUNT_KINDS[kind] then return nil end
    local a = math.max(0, math.floor(tonumber(R("A")) or 2))
    local b = (kind == "between") and math.max(a, math.floor(tonumber(R("B")) or 3)) or a
    local DC = NS.DriverCooldown
    local cap
    if rec.kind == "totem" then
        -- every slot could hold one of them
        cap = NS.DriverTotem and NS.DriverTotem.SLOTS
    else
        cap = DC and DC.ChargeMax and DC.ChargeMax(rec)
    end
    if not cap or cap < 2 then return nil end
    local look = Driver.CountLook(rec, "states", pre)
    -- its countdown sits under an aura drawn over the icon: no cut keeps both
    if look.keep == "texts" and Driver.ButtonOver(rec) then look.keep = "labels" end
    return { kind = kind, a = a, b = b, max = math.max(cap, math.max(a, b) + 1), slot = n or 1, pre = pre, look = look }
end

-- An aura trigger wants the icon's look cut on its stage (Drivers\AD_ExtAuraTrig.lua).
local function XCut(rec)
    local XA = NS.ExtAuraTrig
    return XA ~= nil and XA.WantsCut ~= nil and XA.WantsCut(rec) == true
end

-- What the icon's stage carries for charges state n (DriverAura.SyncGate), or nil.
function Driver.ChargeGate(rec, n)
    return Driver.CountCut(Driver.ChargesState(rec, n))
end

-- The count states of one family that do something, in slot order, all on one
-- top (one bar serves them all); nil when none.
local function GatesOf(rec, one, section, pre, slots)
    local out, top
    for _, n in ipairs(Store.SlotsSaved(rec, section, pre, "Rule", slots)) do
        local g = one(rec, n)
        if g then
            out = out or {}
            out[#out + 1] = g
            if not top or g.max > top then top = g.max end
        end
    end
    if out then for _, g in ipairs(out) do g.max = top end end
    return out
end

-- Whether a charges state can hide the swipe and countdown: not a countdown
-- riding another frame, which the icon's own window never covers.
function Driver.SwipeHideOK(rec)
    if not rec then return false end
    local TA = NS.TextAnchor
    return Store.Resolve(rec, "text", "durationText") == false
        or not (TA ~= nil and TA.Pinned(Store.Resolve(rec, "text", "durationPinTo")))
end

-- The counts at which a charges state hides the swipe, its edge and the
-- countdown, as runs { low, high } in rising order, and the top count (one past
-- it stands for every count over it); nil when none does.
function Driver.SwipeRuns(rec)
    if not (rec and (rec.kind == "spell" or rec.kind == "totem")) then return nil end
    local hit, top
    for _, n in ipairs(Store.SlotsSaved(rec, "states", "charges", "HideSwipe", NS.Schema and NS.Schema.CHARGE_SLOTS)) do
        if Store.Resolve(rec, "states", ChargePre(n) .. "HideSwipe") == true then
            local s = Driver.SwipeHideOK(rec) and Driver.ChargesState(rec, n)
            if s then
                hit = hit or {}
                hit[#hit + 1] = s
                top = math.max(top or 0, s.max)
            end
        end
    end
    if not hit then return nil end
    local runs = {}
    for c = 0, top + 1 do
        for _, s in ipairs(hit) do
            if Driver.CountMeets(s, c) then
                local last = runs[#runs]
                if last and last[2] == c - 1 then last[2] = c else runs[#runs + 1] = { c, c } end
                break
            end
        end
    end
    return runs, top
end

-- Every stacks state that does something, for the button's one bar.
function Driver.CountGates(rec)
    return GatesOf(rec, Driver.CountGate, "auraActive", "stacks", NS.Schema and NS.Schema.STACK_SLOTS)
end

-- Every charges state that does something, for the stage's one bar.
function Driver.ChargeGates(rec)
    if not rec then return nil end
    return GatesOf(rec, Driver.ChargeGate, "states", "charges", NS.Schema and NS.Schema.CHARGE_SLOTS)
end

function Driver.InCombat() return inCombat end

-- With the options window open, glows that wait for combat show, as the
-- preview does, so they can be seen while editing.
local function GlowsForCombat()
    if inCombat then return true end
    local E = NS.LayoutEngine
    return E ~= nil and E.IsEditMode ~= nil and E.IsEditMode() == true
end
Driver.GlowsForCombat = GlowsForCombat

-- How many glows an aura icon has (glow 1 plus the numbered ones).
local function GlowSlots()
    return (NS.Schema and NS.Schema.AURA_GLOW_SLOTS) or 1
end

-- Combined triggers ("Ready and aura missing"): a numbered Missing glow on a
-- cooldown icon that also waits for the spell's states and for conditions.
-- The aura part is its layer's (the aura's button wipes it while up); the
-- other parts are plain reads that show or hide our own layer.
local GATE_LISTS = {}
local function GateList(s)
    if type(s) ~= "string" or s == "" then return nil end
    local l = GATE_LISTS[s]
    if not l then
        l = {}
        for k in s:gmatch("[^,]+") do l[#l + 1] = k end
        GATE_LISTS[s] = l
    end
    return l
end
Driver.GateList = GateList

-- The slots of a cooldown icon whose glow waits on parts ([k] = true), or nil:
-- a Missing glow (its layer) or one while the aura is up (its lane).
function Driver.GatedSlots(rec)
    if not rec or rec.kind == "aura" then return nil end
    local out
    for k = 2, GlowSlots() do
        local suf = tostring(k)
        if GateList(Store.Resolve(rec, "auraActive", "activeGlowState" .. suf))
            or GateList(Store.Resolve(rec, "auraActive", "activeGlowAnd" .. suf)) then
            out = out or {}
            out[k] = true
        end
    end
    return out
end

-- Slot k's glow may show now: every state and condition it names holds. f:
-- the icon's frame, whose state the cooldown driver keeps. With the options
-- window open a glow that waits for combat shows, as Glow only in combat does.
function Driver.GlowGateHolds(rec, k, f)
    if not rec or not k or k < 2 then return true end
    local suf = tostring(k)
    local states = GateList(Store.Resolve(rec, "auraActive", "activeGlowState" .. suf))
    local conds = GateList(Store.Resolve(rec, "auraActive", "activeGlowAnd" .. suf))
    if not (states or conds) then return true end
    if states then
        local now, use, also = Factory.StateNow(f)
        for i = 1, #states do
            if states[i] ~= now and states[i] ~= use and states[i] ~= also then return false end
        end
    end
    if conds then
        local C = NS.Conditions
        if not (C and C.Read) then return false end
        for i = 1, #conds do
            local key = conds[i]
            if not (key == "inCombat" and GlowsForCombat()) and C.Read(key) ~= true then return false end
        end
    end
    return true
end

-- Any of (activeGlowAny<k>): any one of the plain parts holds now (the
-- spell's states, the conditions); nil when it names none.
function Driver.GatePlainAny(rec, k, f)
    if not rec or not k or k < 2 then return nil end
    local suf = tostring(k)
    local states = GateList(Store.Resolve(rec, "auraActive", "activeGlowState" .. suf))
    local conds = GateList(Store.Resolve(rec, "auraActive", "activeGlowAnd" .. suf))
    if not (states or conds) then return nil end
    if states then
        local now, use, also = Factory.StateNow(f)
        for i = 1, #states do
            if states[i] == now or states[i] == use or states[i] == also then return true end
        end
    end
    if conds then
        local C = NS.Conditions
        for i = 1, #conds do
            local key = conds[i]
            if (key == "inCombat" and GlowsForCombat()) or (C and C.Read and C.Read(key) == true) then return true end
        end
    end
    return false
end

local function SlotAny(rec, k)
    return Store.Resolve(rec, "auraActive", "activeGlowAny" .. k) == true
end

-- The aura part's layer or lane may draw slot k now. All of: every part
-- holds. Any of: none of the plain parts does (the holder draws it then, so
-- the glow never shows twice) and the aura part decides.
local function GateOK(entry, k)
    -- a higher trigger hides the glows under it (Drivers\AD_GlowOrder.lua)
    local hf = entry.holder
    if hf and hf._adHush and Factory.Hushed(hf, "slot" .. k) then return false end
    if not (entry.gated and entry.gated[k]) then return true end
    if SlotAny(entry.rec, k) then return Driver.GatePlainAny(entry.rec, k, entry.holder) ~= true end
    return Driver.GlowGateHolds(entry.rec, k, entry.holder)
end

-- Slot k's glow on the holder itself (no aura part, or Any of while a plain
-- part holds): our own frame, never wiped by the aura's button.
function Driver.HolderGateOn(rec, k, f)
    if not (rec and k and k > 1) or rec.kind == "aura" then return false end
    if f and f._adHush and Factory.Hushed(f, "slot" .. k) then return false end
    local suf = tostring(k)
    if Store.Resolve(rec, "auraActive", "activeGlow" .. suf) ~= true then return false end
    local when = Store.Resolve(rec, "auraActive", "activeGlowWhen" .. suf)
    if when == "parts" and Store.Resolve(rec, "auraActive", "activeGlowCombatOnly" .. suf) == true
        and not GlowsForCombat() then
        return false
    end
    if SlotAny(rec, k) then return Driver.GatePlainAny(rec, k, f) == true end
    if when ~= "parts" then return false end
    return Driver.GlowGateHolds(rec, k, f) == true
end

-- A glow with a strata of its own takes a lane: the icon's button is born in
-- its stage (a Dynamic row's missing piece in one too), which draws everything
-- in it at the stage's strata, so a glow set above its icon would stay with
-- the icon under whatever covers it. Lanes are born outside any stage.
local function OwnGlowStrata(rec, suf)
    local s = Store.GlowStrata(rec, "auraActive", "activeGlowStrata" .. (suf or ""))
    return s ~= nil and s ~= "inherit"
end

-- The ids glow `slot` (default 1) follows on its own button, or nil: the glow
-- is off, or it is glow 1 with no gate (a pick of every id counts as none)
-- and no strata of its own, which stays on the icon's button. row: a Dynamic
-- row's lane instead, whose button keeps every glow with no gate or strata.
local function LaneIDs(rec, slot, row)
    slot = slot or 1
    local overlay = false
    local suf = (slot > 1) and tostring(slot) or ""
    local R = function(k) return Store.Resolve(rec, "auraActive", k .. suf) end
    -- a combined trigger's glow while the aura is up ("Ready and aura active")
    -- waits on plain parts, which the aura's button cannot: a lane of its own
    local gated = not row and slot > 1 and rec ~= nil and rec.kind ~= "aura"
        and (GateList(R("activeGlowState")) or GateList(R("activeGlowAnd"))) ~= nil
    if row then
        if not Driver.HolderGlowOK(rec) then return nil end
    elseif not Driver.GlowLaneOK(rec) then
        if (slot ~= 1 and not gated) or not Driver.OverlayGlowLaneOK(rec) then return nil end
        overlay = true
    end
    if R("activeGlow") ~= true then return nil end
    -- With "Show only when little time is left", glow 1 leaves the icon's
    -- button and an Always glow's live half rides a lane.
    local timed = not row and Driver.TimeGateFrac(rec) ~= nil
    -- a Missing or Always glow is the holder's, not a button's
    local when = R("activeGlowWhen")
    if when == "missing" or when == "parts" or (when == "both" and not timed) then return nil end
    local d = Driver.ShapeFor(rec) or {}
    local ids = TrackedIDs(d)
    local m, n = {}, 0
    local listed = not row and ListRanks(d) ~= nil
    -- an overlay has Glow for only in list order: else its glow follows every id it tracks
    local pick = (overlay and not listed) and 0 or (tonumber(R("activeGlowFor")) or 0)
    -- a type icon has no spell to pick: its glow follows the type
    if Driver.TypeOf(d) then pick = 0 end
    -- in list order each aura's own button draws its glow (RankOpts); a lane
    -- only for what a button cannot do: wait for combat, or its own strata
    if listed and R("activeGlowCombatOnly") ~= true and not timed and not OwnGlowStrata(rec, suf) and not gated then
        return nil
    end
    if pick > 0 then
        for _, id in ipairs(ids) do
            if Store.SameAura(pick, id) then
                m[id] = true
                n = n + 1
            end
        end
    end
    if n == 0 or n == #ids then
        -- no pick, one the icon no longer tracks, or all of them
        if (slot == 1 or row) and R("activeGlowCombatOnly") ~= true and not timed
            and (overlay or not OwnGlowStrata(rec, suf)) then
            return nil
        end
        m = IncludeMap(d)
    end
    return m
end
local function GlowIDs(rec, slot) return LaneIDs(rec, slot, false) end
Driver.GlowIDs = GlowIDs
function Driver.RowGlowIDs(rec, slot) return LaneIDs(rec, slot, true) end

-- True when any glow wants a lane.
local function AnyGlowWanted(rec)
    for k = 1, GlowSlots() do
        if GlowIDs(rec, k) then return true end
        -- a Missing glow on a layer of its own (MG below)
        if MG.Want(rec, k) then return true end
    end
    return false
end

local function HasGlowLane(entry, slot)
    for _, g in ipairs(entry.glows or {}) do
        if g.slot == slot then return true end
    end
    return false
end

-- True when glow 1's lane carries it, so the icon's button drops it.
local function GlowMoved(entry)
    return HasGlowLane(entry, 1) and GlowIDs(entry.rec, 1) ~= nil
end

-- A button in list order draws the glows set for its own aura (Glow for) or
-- for any, save those riding a lane.
local function RankOpts(entry, opts, sub)
    if not sub.rankIDs then return opts end
    local o = {}
    for k, v in pairs(opts) do o[k] = v end
    o.rankIDs = sub.rankIDs
    o.rankLanes = {}
    for k = 1, GlowSlots() do
        if HasGlowLane(entry, k) and GlowIDs(entry.rec, k) ~= nil then o.rankLanes[k] = true end
    end
    return o
end

-- The glow button's style options for one lane.
local function GlowOpts(entry, base, g)
    local o = {}
    for k, v in pairs(base) do o[k] = v end
    o.glowSlot = g.slot
    o.glowOn = GlowIDs(entry.rec, g.slot) ~= nil
    -- a lane glows no sooner than its time-gated icon shows
    o.glowCap = Driver.TimeGateFrac(entry.rec)
    return o
end

-- Aura on a spell icon
-- With rec.driver.overlay.on, a spell icon gets an entry like an aura icon's:
-- its button covers the cooldown while the aura is up, styled from the spell
-- icon's record. The overlay table has the aura shape above.

-- What a spell icon's overlay shows: the aura (the engine's), its totem or a
-- set duration on cast (both Drivers\AD_DriverPhase.lua).
local function OverlaySource(ov)
    local s = type(ov) == "table" and ov.source
    if s == "totem" or s == "cast" then return s end
    return "aura"
end
Driver.OverlaySource = OverlaySource

-- the aura shape an entry tracks: an aura icon's driver, a spell, item or
-- trinket icon's overlay while it is on and shows an aura, else nil
local function ShapeFor(rec)
    if not rec then return nil end
    if rec.kind == "aura" then return rec.driver or {} end
    local ov = OVERLAY_KINDS[rec.kind] and rec.driver and rec.driver.overlay
    if type(ov) == "table" and ov.on == true and OverlaySource(ov) == "aura" then return ov end
    return nil
end
Driver.ShapeFor = ShapeFor

-- an icon whose overlay is on (any source) and can run on this client
function Driver.OverlayOn(rec)
    local ov = IS_121 and rec ~= nil and OVERLAY_KINDS[rec.kind] and rec.driver and rec.driver.overlay
    return type(ov) == "table" and ov.on == true
end

-- an icon the aura's button covers while the aura is up; a totem or a set
-- duration runs on the icon's own cooldown instead (Drivers\AD_DriverPhase.lua)
function Driver.ButtonOver(rec)
    return Driver.OverlayOn(rec) and ShapeFor(rec) ~= nil
end

-- How far the holder's texts and glows sit up to stay over a several-unit icon's top button.
function Driver.Rise(rec)
    if not IS_121 then return 0 end
    local top = 0
    for _, l in ipairs(LanesFor(ShapeFor(rec))) do
        if (l.rise or 0) > top then top = l.rise end
    end
    return top
end

-- True when every tracked id is never-secret, the one case a spell-ID filter
-- works on a debuff on a friendly unit. Such filters cover buffs on friendly
-- units and players and debuffs on enemies. Forever rejects any aura it cannot
-- filter by ID (showing nothing); retail 12.1.0 shows the unfiltered aura.
function Driver.IDsNeverSecret(d)
    if not (C_Secrets and C_Secrets.GetSpellAuraSecrecy and Enum and Enum.SecrecyLevel) then
        return false
    end
    local ids = TrackedIDs(d)
    if #ids == 0 then return false end
    for _, id in ipairs(ids) do
        if C_Secrets.GetSpellAuraSecrecy(id) ~= Enum.SecrecyLevel.NeverSecret then
            return false
        end
    end
    return true
end

-- Containers
-- A container refreshes only on UNIT_AURA for its unit, so a target, focus,
-- pet or roster change needs a nudge. Events are probed: unknown names throw.

-- Each container's slot switches as last set, so a swap nudge skips a
-- container with every slot off (switched on, the game rebuilds it anyway).
-- A container whose switches we never set counts as on.
local slotState = setmetatable({}, { __mode = "k" })   -- [container] = { [key] = on }
local function NoteSlot(c, key, on)
    local t = slotState[c]
    if not t then
        t = {}
        slotState[c] = t
    end
    t[key] = on
end
local function AnySlotOn(c)
    local t = slotState[c]
    if not t then return true end
    for _, on in pairs(t) do
        if on then return true end
    end
    return false
end
Driver.AnySlotOn = AnySlotOn

local function OnIfValid(event, key, fn, units)
    if C_EventUtils and C_EventUtils.IsEventValid
        and not C_EventUtils.IsEventValid(event) then return end
    Events.On(event, key, fn, units)
end

local swapArmed = false
local function ArmTargetSwapRefresh()
    if swapArmed then return end
    swapArmed = true
    local function Refresh(unit)
        for _, rc in ipairs(allContainers) do
            -- a hidden or all-off container rebuilds when it shows or a slot turns on
            if rc.unit == unit and type(rc.frame.UpdateAllAuras) == "function"
                and rc.frame:IsShown() and AnySlotOn(rc.frame) then
                rc.frame:UpdateAllAuras()
            end
        end
        Driver.SyncUnitAlpha(unit)
        -- the bar glows' lanes on that unit (Bars\AD_BarGlow.lua)
        local BG = NS.Bars and NS.Bars.Glow
        if BG and BG.SyncUnit then BG.SyncUnit(unit) end
        local RCm = NS.Bars and NS.Bars.ResColor
        if RCm and RCm.SyncUnit then RCm.SyncUnit(unit) end
    end
    OnIfValid("PLAYER_TARGET_CHANGED", "adaura_swap", function() Refresh("target") end)
    OnIfValid("PLAYER_FOCUS_CHANGED", "adaura_swap", function() Refresh("focus") end)
    if NS.AuraEngine1210 then
        -- 12.1.0 containers never re-read a side change (a duel, mind control) themselves
        local function Turned(_, unit)
            if unit == "target" or unit == "focus" then Refresh(unit) end
        end
        -- every unit's flags change all fight long; only these two refresh a lane
        local sides = { "target", "focus" }
        OnIfValid("UNIT_FACTION", "adaura_swap", Turned, sides)
        OnIfValid("UNIT_FLAGS", "adaura_swap", Turned, sides)
    end
    -- a pet token names a new pet: its owner's UNIT_PET
    OnIfValid("UNIT_PET", "adaura_swap", function(_, unit)
        if unit == nil or unit == "player" then Refresh("pet") return end
        local pet = Driver.PetOf(unit)
        if pet then Refresh(pet) end
    end)
    OnIfValid("GROUP_ROSTER_UPDATE", "adaura_swap", function()
        for i = 1, 4 do
            Refresh("party" .. i)
            Refresh("partypet" .. i)
        end
        Driver.RaidRoster()
    end)
end

-- Side parks
-- The game's spell-ID check (Blizzard_AuraContainerUtil
-- CanApplyIdentityCandidateFilters) never passes a buff on a unit neither
-- yours nor one you can assist, nor a debuff on one you can assist; a
-- never-secret id is exempt. A target or focus slot in that spot shows nothing
-- yet still works through every aura change on the unit, so it is switched off
-- while the side holds and back on, with the game's full pass, when it turns.
-- Only the container's own slot switch is used: its events cannot be touched
-- (icon-kinds skill, THE MUTE IS IMPOSSIBLE). 12.1.0 shows such auras
-- unfiltered, so it never side-parks.

local SIDE_UNITS = { target = true, focus = true }
local SIDE_UNKNOWN = -1
local sideOf = {}                                       -- [unit] = side last seen
local sideSlots = setmetatable({}, { __mode = "k" })   -- [container] = { [key] = { unit, want, harmful, ids, on } }

-- The two reads that check makes on a unit.
local function SideOf(unit)
    local own = UnitIsPlayerControlledOrGroupMember and UnitIsPlayerControlledOrGroupMember(unit)
    local assist = UnitCanAssist("player", unit, true, true)
    if issecretvalue and (issecretvalue(own) or issecretvalue(assist)) then return SIDE_UNKNOWN end
    return (own and 2 or 0) + (assist and 1 or 0)
end

local function SideBlind(side, harmful, ids)
    if side == SIDE_UNKNOWN then return false end
    -- the dispel-type filter is honoured on every side
    if Driver.Cand(ids).includeDispelTypes then return false end
    local own, assist = side >= 2, side % 2 == 1
    if harmful then
        if not assist then return false end
    elseif own or assist then
        return false
    end
    local CS, SL = C_Secrets, Enum and Enum.SecrecyLevel
    if CS and CS.GetSpellAuraSecrecy and SL then
        for id in pairs(ids) do
            if type(id) == "number" and id > 0 and CS.GetSpellAuraSecrecy(id) == SL.NeverSecret then return false end
        end
    end
    return true
end

-- On a flag or faction change, and when the token names another unit.
function Driver.SideCheck(unit)
    local side = SideOf(unit)
    if side ~= SIDE_UNKNOWN and side == sideOf[unit] then return end
    sideOf[unit] = side
    for c, slots in pairs(sideSlots) do
        for key, r in pairs(slots) do
            if r.unit == unit then
                local on = r.want and not SideBlind(side, r.harmful, r.ids)
                if on ~= r.on then
                    r.on = on
                    c:SetAuraSlotEnabled(key, on)
                    NoteSlot(c, key, on)
                end
            end
        end
    end
end

local sideArmed = false
local function ArmSides()
    if sideArmed then return end
    sideArmed = true
    local function Turned(_, unit)
        if unit == "player" then
            -- the player's own side moves every unit's
            for u in pairs(SIDE_UNITS) do Driver.SideCheck(u) end
        elseif SIDE_UNITS[unit] then
            Driver.SideCheck(unit)
        end
    end
    local units = { "player", "target", "focus" }
    OnIfValid("UNIT_FLAGS", "adaura_side", Turned, units)
    OnIfValid("UNIT_FACTION", "adaura_side", Turned, units)
    OnIfValid("PLAYER_TARGET_CHANGED", "adaura_side", function() Driver.SideCheck("target") end)
    OnIfValid("PLAYER_FOCUS_CHANGED", "adaura_side", function() Driver.SideCheck("focus") end)
end

-- The slot's switch with its side folded in. Returns the switch to set.
local function SideSlot(c, key, unit, want, harmful, ids)
    if not SIDE_UNITS[unit] or NS.AuraEngine1210 then return want end
    ArmSides()
    local slots = sideSlots[c]
    if not slots then
        slots = {}
        sideSlots[c] = slots
    end
    local r = slots[key]
    if not r then
        r = {}
        slots[key] = r
    end
    local side = SideOf(unit)
    if sideOf[unit] == nil then sideOf[unit] = side end
    r.unit, r.want, r.harmful, r.ids = unit, want, harmful == true, ids
    r.on = want and not SideBlind(side, r.harmful, ids)
    return r.on
end

-- For /arcperf: target and focus slots tracked, and how many sit off for the side.
function Driver.SideCensus()
    local n, off = 0, 0
    for _, slots in pairs(sideSlots) do
        for _, r in pairs(slots) do
            n = n + 1
            if r.want and not r.on then off = off + 1 end
        end
    end
    return n, off
end

-- The icons' containers listening now (shown, a slot on) of all made.
function Driver.SlotCensus()
    local live = 0
    for _, rc in ipairs(allContainers) do
        if rc.frame:IsShown() and AnySlotOn(rc.frame) then live = live + 1 end
    end
    return live, #allContainers
end

local function CreateIconContainer(unit, parent)
    if not IS_121 then return nil end
    if C_AddOns and C_AddOns.IsAddOnLoaded and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        C_AddOns.LoadAddOn("Blizzard_AuraContainer")
    end
    local c = CreateFrame("AuraContainer", nil, parent or UIParent, "CustomAuraContainerTemplate")
    if not c or type(c.AddAuraSlot) ~= "function" then return nil end
    c:SetSize(1, 1)
    c:SetPoint("TOP", UIParent, "TOP", 0, -80)
    c:SetUnit(unit)
    c:SetEnabled(true)
    c:Show()
    allContainers[#allContainers + 1] = { unit = unit, frame = c }
    if unit ~= "player" then ArmTargetSwapRefresh() end
    return c
end
-- Exported: a group buff's layers hold one per member (Drivers\AD_DriverGroupBuff.lua).
Driver.CreateIconContainer = CreateIconContainer

-- A container of ours watching another unit (SetUnit, a legal lever; the
-- swap refresh follows the new token).
local function RepointContainer(c, unit)
    c:SetUnit(unit)
    for _, rc in ipairs(allContainers) do
        if rc.frame == c then rc.unit = unit break end
    end
    if unit ~= "player" then ArmTargetSwapRefresh() end
end

-- A slot this icon retired at a lane change, to take the place of a new one:
-- its sort was set at its birth, so only one with the lane's sort, and only
-- one under the same parent (the icon's stage or not); one on the lane's unit
-- first, then one whose unit no lane of the new set wants (`wanted`), so no
-- container is pointed elsewhere for nothing.
local function TakeSpare(entry, lane, inStage, wanted)
    local spare = entry.spare
    if not spare then return nil end
    local free, any
    for i, s in ipairs(spare) do
        if s.sort == lane.sort and (s.inStage == true) == (inStage == true) then
            if s.unit == lane.unit then return table.remove(spare, i) end
            if not (wanted and wanted[s.unit]) then free = free or i end
            any = any or i
        end
    end
    local pick = free or any
    if pick then return table.remove(spare, pick) end
    return nil
end

-- Button wiring. Runs from initializeFrame, the always-legal write window.
-- The engine creates a slot's button once and keeps it, so an edit made while
-- the button is locked lands on a later pass.

local function WireButton(btn)
    if btn._adWired then return end
    btn._adWired = true

    -- StyleAuraButton shows it (opts.erase).
    local eraser = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
    eraser:SetColorTexture(0, 0, 0, 0)
    eraser:SetBlendMode("DISABLE")
    eraser:Hide()
    btn._adEraser = eraser

    -- Opaque plate: a dimmed active icon reads dimmed, not blended with the
    -- ghost. It follows parent alpha, since the container carries the icon's
    -- fades; an ignore-parent plate would stay black on a faded icon.
    -- StyleAuraButton decides whether it exists.
    local plate = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
    plate:SetAllPoints()
    plate:SetColorTexture(0, 0, 0, 1)
    btn._adPlate = plate

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn._adIcon = icon

    -- Reversed swipe, on the template's own colour swipe as the icon's cooldown
    -- is: an 8x8 swipe file cuts the wedge's edge into steps.
    local swipe = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    swipe:SetAllPoints()
    swipe:SetReverse(true)
    swipe:SetHideCountdownNumbers(false)
    -- Countdown numbers draw only for a total duration above this minimum, and
    -- the default hides a 2s aura; auras never carry the GCD, so 0. Set here in
    -- the init window: the button is forbidden later, in combat and instances.
    if swipe.SetMinimumCountdownDuration then swipe:SetMinimumCountdownDuration(0) end
    swipe:SetDrawEdge(false)
    swipe:SetDrawBling(false)
    swipe:SetSwipeColor(0, 0, 0, 0.8)
    swipe:Show()
    btn._adSwipe = swipe

    -- Factory.BUTTON_STACK from the swipe's level: the border's own layer over
    -- the swipe, the button's glows over that, its texts over the glows. A
    -- button no holder anchors (aura group rows, a unit's auras) is born right.
    local S = Factory.BUTTON_STACK
    local edge = CreateFrame("Frame", nil, btn)
    edge:SetAllPoints()
    edge:SetFrameLevel(swipe:GetFrameLevel() + S.edge - S.swipe)
    btn._adEdgeHost = edge
    -- The dispel-type border's own frame on the border's rung: a texture
    -- handed to the engine has its alpha taken over, so the icon's opacity
    -- rides this frame instead (Factory ApplyAuraButtonDispel).
    local dispel = CreateFrame("Frame", nil, edge)
    dispel:SetAllPoints()
    dispel:SetFrameLevel(edge:GetFrameLevel())
    btn._adDispelHost = dispel

    local overlay = CreateFrame("Frame", nil, btn)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(swipe:GetFrameLevel() + S.text - S.swipe)
    btn.TextOverlay = overlay

    local stacks = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    stacks:SetDrawLayer("OVERLAY", 7)
    stacks:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    btn._adStacks = stacks

    -- The countdown number goes on a child of its swipe at the overlay's level,
    -- over the glows. Only the swipe hides it: the game clears the swipe for an
    -- aura without a duration and leaves the last number in the text.
    if swipe.GetCountdownFontString then
        local cfs = swipe:GetCountdownFontString()
        if cfs then
            local home = CreateFrame("Frame", nil, swipe)
            home:SetAllPoints()
            home:EnableMouse(false)
            home:SetFrameLevel(overlay:GetFrameLevel())
            btn._adCdText = home
            cfs:SetParent(home)
            cfs:SetDrawLayer("OVERLAY", 7)
        end
    end

    -- The engine drives these from secret aura data. Factory.StyleAuraButton
    -- hands over the stack text, with its count formatter.
    btn:SetIcon(icon)
    btn:SetDurationCooldown(swipe)
    btn:EnableMouse(false)
end

-- Exported: aura group rows wire their engine buttons with the same recipe.
Driver.WireButton = WireButton

-- Ladder over the holder (Factory.AURA_LADDER: the missing look's border +1,
-- glows +2, texts +3): the button +4, then its stack (Factory.BUTTON_STACK):
-- swipe, its border, its glows, texts over them, the time-left bar over those.
-- Anchored two-point, never reparented; re-asserted because holder levels move
-- on reparenting and children do not follow a parent's SetFrameLevel. `lift`
-- adds one for a spell overlay, leaving +3 for the spell's charge count.
local function AnchorButton(b, holder, lift)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
    local lvl = holder:GetFrameLevel() + Factory.AURA_LADDER.button + (lift or 0)
    b:SetFrameStrata(holder:GetFrameStrata())
    b:SetFrameLevel(lvl)
    -- A plain copy for the glow host's level: a read off the button can be
    -- secret inside the create window.
    b._adLevel = lvl
    -- the low stack while a Before that copy is on (Factory.ButtonStack)
    local S = Factory.ButtonStack(b)
    if b._adSwipe then b._adSwipe:SetFrameLevel(lvl + S.swipe) end
    if b._adEdgeHost then b._adEdgeHost:SetFrameLevel(lvl + S.edge) end
    if b.TextOverlay then b.TextOverlay:SetFrameLevel(lvl + S.text) end
    if b._adCdText then b._adCdText:SetFrameLevel(lvl + (S.count or S.text)) end
    if b._adTimeGate then b._adTimeGate:SetFrameLevel(lvl + S.gate) end
    if b._adBeforeCopy then b._adBeforeCopy:SetFrameLevel(lvl + Factory.BUTTON_STACK_LOW.copy) end
end
-- Exported: the editor preview's stand-in button takes the same ladder.
Driver.AnchorButton = AnchorButton

-- A button's lift on its holder: a cooldown icon's aura one up, and in its
-- stage over every cooldown glow too.
local function SubLift(e, sub)
    local lift = e.lift or 0
    if lift > 0 and sub.inStage then lift = lift + STAGE_LIFT end
    return lift + (sub.rise or 0)
end

-- How far a holder's texts go up for a staged aura's buttons (Factory.TextRise).
function Driver.TextLift(rec)
    local e = rec and entries[rec.id]
    if not (e and rec.kind ~= "aura" and e.stage and not e.off) then return 0 end
    for _, sub in ipairs(e.subs) do
        if sub.inStage then return STAGE_LIFT end
    end
    return 0
end

-- The stage
-- Containers are born in the stage: the game will not move one while auras are secret.

local function StageLocked(st)
    if not InCombatLockdown() then return false end
    local prot = st.IsProtected and st:IsProtected()
    if issecretvalue and issecretvalue(prot) then return true end
    return prot == true
end

local function EnsureStage(entry, rec)
    if entry.stage then return entry.stage end
    -- an aura icon, an aura over a cooldown, or a charges state's cut
    if not (FB_OK and rec and (rec.kind == "aura" or ShapeFor(rec) or entry.gate or entry.xcut)) then return nil end
    local st = CreateFrame("Frame", nil, UIParent)
    st:SetSize(1, 1)
    st:SetPoint("TOP", UIParent, "TOP", 0, -80)
    st:SetFlattensRenderLayers(true)
    -- empty until an attach puts the missing look on it
    st:SetAlpha(0)
    -- What the stage holds hangs off this inner frame, which carries the
    -- icon's alpha: a frame buffer draws its children already faded by its own
    -- alpha and then pastes the picture at that alpha again, so the stage
    -- itself only shows (1) or hides (0).
    local dim = CreateFrame("Frame", nil, st)
    dim:SetAllPoints(st)
    st._adDim = dim
    entry.stage = st
    return st
end

local function AnchorStage(entry)
    local st, holder = entry.stage, entry.holder
    if not (st and holder) then return true end
    if StageLocked(st) then return false end
    st:ClearAllPoints()
    st:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    st:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
    st:SetFrameStrata(holder:GetFrameStrata())
    st:SetFrameLevel(holder:GetFrameLevel())
    -- born on UIParent: the holder's layout scale, so the button's texts and
    -- edges count in the holder's units
    FollowScale(st, holder)
    return true
end

-- Attached, the missing look rides the stage; detached, it goes home for the
-- editor preview. A cooldown icon's look does the same under its aura.
local function StageLook(entry, on)
    local f = entry.holder
    if not (f and entry.stage and entry.rec) then return end
    local aura = entry.rec.kind == "aura"
    local move = aura and Factory.StageMissingLook or Factory.StageCooldownLook
    -- a cooldown's move runs again: a piece made since (a shadow switched on)
    -- follows, and its texts with a charges state's cut
    if on and (not entry.staged or not aura) then
        move(f, entry.stage._adDim, entry.gate ~= nil or entry.xcut == true)
        entry.staged = true
    elseif not on and entry.staged then
        move(f, nil)
        entry.staged = false
    end
end

-- The stage keeps its holder's strata and level when they change outside a
-- restyle (a raise, a drag, a new layer); locked in combat, the next restyle does it.
function Driver.FollowHolder(f)
    local e = f and f._adRecId and entries[f._adRecId]
    -- a Missing glow's own layer counts from its holder's too
    if e and e.holder == f and e.mlanes then
        for _, ml in pairs(e.mlanes) do
            if not MG.Place(e, ml) then e.stylePending = true end
        end
    end
    if not (e and e.stage and e.holder == f and e.staged) or StageLocked(e.stage) then return end
    local s, l = f:GetFrameStrata(), f:GetFrameLevel()
    if issecretvalue and (issecretvalue(s) or issecretvalue(l)) then return end
    if e.stage:GetFrameStrata() ~= s then e.stage:SetFrameStrata(s) end
    if e.stage:GetFrameLevel() ~= l then e.stage:SetFrameLevel(l) end
end

-- On before any button needs it, off only after every button dropped it
-- (DropBuffer). A charges state's cut needs it too; the aura's button keeps its own setting.
local function GateCuts(entry)
    for _, g in ipairs(entry.gate or {}) do
        if g.whole or g.copy then return true end
    end
    return entry.xcut == true
end

-- A stage whose buttons carry the piece shows only while it holds its picture;
-- hidden, the look it would hold stays home. A refused one keeps its aura out.
local function Present(entry)
    local st = entry.stage
    if not st then return end
    local ok = entry.fbOn == true or not entry.inked
    if not ok and entry.staged then
        entry.inkHome = true
        StageLook(entry, false)
    end
    st:SetShown(ok)
end

-- Held only while the look rides the stage (an attached icon), so the cost is
-- the icons in view; a parked one's buttons are still born with their piece.
local function BufferFor(entry, want)
    local st = entry.stage
    if (want or GateCuts(entry)) and entry.staged and not entry.fbOn and not StageLocked(st) then
        entry.fbOn = Factory.TakeBuffer(st)
    end
    entry.erase = want and (entry.fbOn == true or not entry.staged)
    Present(entry)
end

-- A stage leaving the screen gives its picture back, hidden first.
local function ReleaseBuffer(entry)
    local st = entry.stage
    if not (st and entry.fbOn) or entry.staged or StageLocked(st) then return end
    st:Hide()
    Factory.GiveBuffer(st)
    entry.fbOn = false
    Present(entry)
end

-- The charges states' cuts over the whole look (Factory.ApplyChargeGate): only
-- on a stage set up for it (BufferFor), never while the options window is open.
local function SyncChargeGate(entry)
    local st, f, g = entry.stage, entry.holder, entry.gate
    -- nothing to cut and nothing built: most stages
    if not st or (not g and not st._adChargeBar) then return end
    local E = NS.LayoutEngine
    local edit = E ~= nil and E.IsEditMode ~= nil and E.IsEditMode() == true
    if not (g and f and entry.staged and not edit) then
        Factory.ApplyChargeGate(st, nil)
        if f and f._adChargeBar == st._adChargeBar then f._adChargeBar = nil end
        return
    end
    local o = AuraButtonOpts(entry)
    local lvl = f:GetFrameLevel()
    if type(lvl) ~= "number" or (issecretvalue and issecretvalue(lvl)) then lvl = nil end
    f._adChargeBar = Factory.ApplyChargeGate(st, g, o.w, o.h, Factory.SpellLookReach(entry.rec, o.h / 36, o.w),
        lvl, entry.rec, f, entry.fbOn == true)
    -- the count now; the cooldown driver's charge updates feed it from here
    Factory.FeedChargeGate(f)
end

local function SyncEraser(entry)
    if not (entry.stage and entry.staged) then
        entry.erase = false
        SyncChargeGate(entry)
        return
    end
    BufferFor(entry, Driver.NeedsEraser(entry.rec))
    SyncChargeGate(entry)
end

local function DropBuffer(entry)
    if entry.fbOn and not entry.erase and not entry.inked and not GateCuts(entry)
        and entry.stage and not StageLocked(entry.stage) then
        Factory.GiveBuffer(entry.stage)
        entry.fbOn = false
    end
    Present(entry)
end

-- Slots
-- One container per icon and lane, each given one AddAuraSlot at creation,
-- while its pool is empty: the provider then makes a fresh button, legal from
-- any context. Re-slotting a used container fails. While auras are secret,
-- creation after the load window is blocked, so it waits for a settle edge.

-- A parked slot is switched off too: the game's container listens to its
-- unit's aura events while any of its slots is on, and a parked one (the
-- never-matching id) still worked through every change on that unit. Data
-- only, as the filters are. A slot's one button stays its own while off.
-- unit, harmful, ids: the slot's own, given so a target or focus slot side-parks
local function SlotOn(c, key, on, harmful, ids, unit)
    if c and c.SetAuraSlotEnabled then
        local want = on == true
        if unit and ids then want = SideSlot(c, key, unit, want, harmful, ids) end
        c:SetAuraSlotEnabled(key, want)
        NoteSlot(c, key, want)
    end
end
Driver.SlotOn = SlotOn

-- Missing glows on a layer of their own
-- A glow set to "While the aura is missing" with a strata or level of its own
-- leaves the icon's stage for one of its own at that layer: the glow, and one
-- button per lane over it carrying the piece that covers it while the aura is
-- up. Its layer moves only while every one of its buttons can be written, so
-- the glow never ends up over its buttons. Kept once made: a glow back on the
-- icon's layer parks it, and the icon's stage draws the glow again.
local MG_LEVEL_D = 7   -- the level field's own default

-- This glow (`k`) asks for a layer of its own.
function Driver.MissGlowLayered(rec, k)
    local suf = (k and k > 1) and tostring(k) or ""
    local s = Store.GlowStrata(rec, "auraActive", "activeGlowStrata" .. suf)
    local l = Store.Resolve(rec, "auraActive", "activeGlowLevel" .. suf)
    return (s ~= nil and s ~= "inherit") or (l ~= nil and l ~= MG_LEVEL_D)
end

function MG.Want(rec, k)
    if not (FB_OK and rec ~= nil) then return false end
    -- a cooldown icon's always takes one (Driver.MissingGlowOK)
    if rec.kind ~= "aura" then return Driver.MissingGlowOK(rec) and Factory.MissingGlowOn(rec, k) == true end
    return Driver.MissGlowLayered(rec, k) and Driver.GlowLaneOK(rec) and Driver.MissingGlowOK(rec)
        and Factory.MissingGlowOn(rec, k) == true
end

-- The piece: as far as the glow can reach (MG.Paint sizes its frame), so a
-- glow restyled in combat needs no write to the button.
function MG.Piece(b, ml)
    if b._adMGPiece then return end
    local t = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    t:SetColorTexture(0, 0, 0, 0)
    t:SetBlendMode("DISABLE")
    t:SetAllPoints(ml.reach)
    b._adMGPiece = t
end

-- A button over its glow: the stage's strata, two rungs over the glow's host.
function MG.Rung(b, ml)
    b:ClearAllPoints()
    b:SetAllPoints(ml.base)
    b:SetFrameStrata(ml.strata)
    b:SetFrameLevel(ml.level + 3)
end

function MG.Make(iconId, entry, k, startParked)
    local d = ShapeFor(entry.rec) or {}
    local st = CreateFrame("Frame", nil, UIParent)
    st:SetSize(1, 1)
    st:SetPoint("TOP", UIParent, "TOP", 0, -80)
    st:SetFlattensRenderLayers(true)
    st:SetAlpha(0)
    st:Hide()
    -- the layer kept as plain copies: a read inside the create window can be secret
    local ml = { slot = k, stage = st, subs = {}, strata = "MEDIUM", level = 1 }
    st:SetFrameStrata(ml.strata)
    st:SetFrameLevel(ml.level)
    -- the fade rides this inner frame; the stage only shows or hides
    ml.dim = CreateFrame("Frame", nil, st)
    ml.dim:SetAllPoints(st)
    ml.base = CreateFrame("Frame", nil, ml.dim)
    ml.base:SetAllPoints(st)
    ml.base:EnableMouse(false)
    -- drawn in its stage (Factory.GlowBlend)
    ml.base._adFlat = true
    ml.reach = CreateFrame("Frame", nil, ml.dim)
    ml.reach:SetAllPoints(st)
    entry.mlanes = entry.mlanes or {}
    entry.mlanes[k] = ml
    local ids = startParked and { [0] = true } or IncludeMap(d)
    for _, lane in ipairs(UnitLanes(d)) do
        local c = CreateIconContainer(lane.unit, ml.dim)
        if c then
            local key = "admg" .. k .. "_" .. tostring(iconId) .. "_" .. lane.unit
                .. (lane.harmful and "_h" or "_b") .. "_g" .. (entry.gen or 0)
            local s = { unit = lane.unit, key = key, container = c, harmful = lane.harmful,
                filterSig = FilterSig(ids), ids = ids, off = true }
            ml.subs[#ml.subs + 1] = s
            c:AddAuraSlot(key, FilterForLane(d, lane), {
                maxFrameCount = 1,
                initializeFrame = function(b)
                    b:EnableMouse(false)
                    s.frame = b
                    MG.Piece(b, ml)
                    MG.Rung(b, ml)
                end,
                candidateFilters = Driver.Cand(ids),
            })
            -- off until its stage holds its picture (MG.Alpha)
            SlotOn(c, key, false, lane.harmful, ids, lane.unit)
        end
    end
    return ml
end

-- Every Missing glow that wants a layer of its own and has none yet.
function MG.Wanted(entry)
    local out = {}
    for k = 1, ((NS.Schema and NS.Schema.AURA_GLOW_SLOTS) or 1) do
        if MG.Want(entry.rec, k) and not (entry.mlanes and entry.mlanes[k]) then out[#out + 1] = k end
    end
    return out
end

-- The glow lanes, made the same way, one per glow that wants one and has none
-- yet (a lane is kept once made: a glow switched off parks it). Their buttons
-- are never wired: the game draws nothing on them, and the glow is all we add.
-- They start at alpha 0; SyncEntryAlpha lets them in. True when every wanted
-- glow has its lanes.
local function EnsureGlowSlots(iconId, entry, startParked)
    if not IS_121 then return false end
    local rec = entry.rec
    local want = {}
    for k = 1, GlowSlots() do
        if GlowIDs(rec, k) and not HasGlowLane(entry, k) then want[#want + 1] = k end
    end
    local miss = MG.Wanted(entry)
    if #want == 0 and #miss == 0 then return true end
    if loadWindowOver and AurasSecretNow() then
        entry.glowPending = true
        return false
    end
    entry.glowPending = nil
    for _, k in ipairs(miss) do MG.Make(iconId, entry, k, startParked) end
    entry.glows = entry.glows or {}
    local d = ShapeFor(rec) or {}
    -- one lane per unit; in list order over the top button
    local listTop = ListRanks(d) and ((#LanesFor(d) - 1) * RISE) or nil
    for _, slot in ipairs(want) do
        local gids = GlowIDs(rec, slot)
        for _, lane in ipairs(UnitLanes(d)) do
            local c = CreateIconContainer(lane.unit)
            if c then
                c:SetAlpha(0)
                FollowScale(c, entry.holder)
                local key = "adglow" .. slot .. "_" .. tostring(iconId) .. "_" .. lane.unit
                    .. (lane.harmful and "_h" or "_b") .. "_g" .. (entry.gen or 0)
                local ids = (startParked or not gids) and { [0] = true } or gids
                local g = { slot = slot, unit = lane.unit, key = key, container = c,
                    harmful = lane.harmful, rise = listTop or lane.rise, filterSig = FilterSig(ids), ids = ids }
                entry.glows[#entry.glows + 1] = g
                c:AddAuraSlot(key, FilterForLane(d, lane), {
                    maxFrameCount = 1,
                    initializeFrame = function(b)
                        b:EnableMouse(false)
                        local e = entries[iconId]
                        if not e then return end
                        g.frame = b
                        if e.holder then AnchorButton(b, e.holder, (e.lift or 0) + (g.rise or 0)) end
                        if e.rec then
                            Factory.StyleAuraGlowButton(b, e.rec, HolderPx(e),
                                GlowOpts(e, AuraButtonOpts(e), g))
                        end
                    end,
                    candidateFilters = Driver.Cand(ids),
                })
                SlotOn(c, key, not (startParked or not gids), lane.harmful, ids, lane.unit)
            end
        end
    end
    return true
end

local function EnsureSlots(iconId, rec, startParked)
    local entry = entries[iconId]
    if entry and #entry.subs > 0 then return true end
    if not IS_121 then return false end
    if loadWindowOver and AurasSecretNow() then
        pendingCreate[iconId] = true
        return false
    end

    entry = entry or { subs = {}, gen = 0 }
    entry.rec = rec
    entry.gen = entry.gen or 0
    entry.parked = startParked and true or false
    entries[iconId] = entry

    -- Glow lanes first, so the icon's button is born knowing its glow moved.
    if AnyGlowWanted(rec) then EnsureGlowSlots(iconId, entry, startParked) end

    local d = ShapeFor(rec) or {}
    -- Buttons are set at birth: in an instance they are never restyled.
    local stage = EnsureStage(entry, rec)
    if stage then BufferFor(entry, Driver.NeedsEraser(rec)) end
    local lanes = LanesFor(d)
    local wanted = {}
    for _, lane in ipairs(lanes) do wanted[lane.unit] = true end
    for _, lane in ipairs(lanes) do
        local s = TakeSpare(entry, lane, stage ~= nil, wanted)
        local c = not s and CreateIconContainer(lane.unit, stage and stage._adDim)
        if s then
            -- a retired slot of this icon, re-pointed: no new frame
            local ids = startParked and { [0] = true } or LaneMap(d, lane)
            c = s.container
            if sideSlots[c] then sideSlots[c][s.key] = nil end
            RepointContainer(c, lane.unit)
            if not stage then FollowScale(c, entry.holder) end
            c:SetAuraSlotFilterString(s.key, FilterForLane(d, lane))
            c:SetAuraSlotCandidateFilters(s.key, Driver.Cand(ids))
            s.unit, s.harmful, s.rise, s.rank, s.rankIDs = lane.unit, lane.harmful, lane.rise, lane.rank, lane.rankIDs
            s.ids, s.filterSig, s.quiet = ids, FilterSig(ids), nil
            c:Show()
            entry.subs[#entry.subs + 1] = s
            entry.reused = true
            SlotOn(c, s.key, not startParked, lane.harmful, ids, lane.unit)
        elseif c then
            -- in a stage it rides the stage's scale; on UIParent it takes its own
            if not stage then FollowScale(c, entry.holder) end
            -- generation-suffixed key: slots can never be removed; a rewire
            -- re-points retired ones first and adds fresh ones only for the rest
            local key = "ad" .. tostring(iconId) .. "_" .. lane.unit
                .. (lane.harmful and "_h" or "_b") .. (lane.rank and ("_r" .. lane.rank) or "") .. "_g" .. entry.gen
            -- Parked creation bakes in the never-matching id.
            local ids = startParked and { [0] = true } or LaneMap(d, lane)
            local sub = { unit = lane.unit, key = key, container = c, harmful = lane.harmful,
                rise = lane.rise, filterSig = FilterSig(ids), ids = ids, inStage = stage ~= nil, sort = lane.sort,
                rank = lane.rank, rankIDs = lane.rankIDs }
            entry.subs[#entry.subs + 1] = sub
            c:AddAuraSlot(key, FilterForLane(d, lane), SlotSort({
                maxFrameCount = 1,
                initializeFrame = function(b)
                    WireButton(b)
                    -- its glows draw in the stage (Factory.GlowBlend)
                    b._adFlat = sub.inStage or nil
                    local e = entries[iconId]
                    if not e then return end
                    sub.frame = b
                    if e.holder then AnchorButton(b, e.holder, SubLift(e, sub)) end
                    -- Style the button as it is created; StyleAuraButton (shared with the group
                    -- driver) draws every option on it.
                    local r = e.rec
                    if r then
                        local opts = AuraButtonOpts(e)
                        opts.glowElsewhere = GlowMoved(e)
                        Factory.StyleAuraButton(b, r, HolderPx(e), RankOpts(e, opts, sub))
                        if opts.erase then
                            e.inked = true
                            if e.stage and not e.fbOn then e.stage:Hide() end
                        end
                    end
                    Factory.AuraButtonMouse(b, r)
                end,
                candidateFilters = Driver.Cand(ids),
            }, lane))
            SlotOn(c, key, not startParked, lane.harmful, ids, lane.unit)
        end
    end
    entry.own = entry.subs
    return #entry.subs > 0
end

-- Shared containers
-- Every live container on a unit re-reads each aura change there, so icons that
-- ask nothing of a container of their own share one per group (or a layout's
-- free icons) and unit: a slot each, its button pinned onto its own icon, as
-- the own one is. A shared button takes its container's opacity, which follows
-- the group's, so a member may only hide (its slot off), never dim alone; an
-- icon that fades on its own, needs its own stage or has glow lanes
-- keeps its own containers. Both sets are made in the load window: the own, as
-- ever, and a slot in its group's shared ones, all at that container's birth (a
-- container that has lived takes no new slot). The set in use is entry.subs;
-- the other sits parked. An icon made later keeps its own until a reload.

local domains = {}   -- [key] = { key, byUnit = { [unit] = container }, members = { [entry] = true }, parent, alpha }

-- True when an aura icon may ride its group's shared containers.
local function ShareOK(rec)
    if not (IS_121 and rec and rec.kind == "aura") then return false end
    -- a stacked icon's buttons sit on a layer of its own
    if NS.Stacks and NS.Stacks.Of(rec) then return false end
    -- Dynamic group rows and type looks draw their own
    if not Driver.GlowLaneOK(rec) then return false end
    if Driver.NeedsEraser(rec) or AnyGlowWanted(rec) or Driver.CountGates(rec) then return false end
    -- in list order its buttons stack on their own containers
    if ListRanks(rec.driver) then return false end
    local a = Store.Resolve(rec, "appearance", "alpha") or 1
    if a ~= 1 and a ~= 0 then return false end
    local C = NS.Conditions
    return not (C and C.OwnFadeBinary) or C.OwnFadeBinary(rec)
end
Driver.ShareOK = ShareOK

-- One key per frame its members' holders ride: the group, or a layout's free icons.
local function DomainKey(rec)
    if rec.groupId then return "g" .. tostring(rec.groupId) end
    local lay = Store.LayoutOf and Store.LayoutOf(rec)
    return "l" .. tostring(lay and lay.id or "none")
end
Driver.DomainKey = DomainKey

-- The icon's slots in its group's shared containers, parked: load window only.
local function AddSharedSlots(iconId, entry, rec)
    local dk = DomainKey(rec)
    local dom = domains[dk]
    if dom and dom.sealed then return end
    if not dom then
        dom = { key = dk, byUnit = {}, members = {} }
        domains[dk] = dom
    end
    local d = ShapeFor(rec) or {}
    local never = { [0] = true }
    local share = {}
    for _, lane in ipairs(LanesFor(d)) do
        local c = dom.byUnit[lane.unit]
        if not c then
            c = CreateIconContainer(lane.unit)
            if not c then return end
            dom.byUnit[lane.unit] = c
        end
        local key = "ads" .. tostring(iconId) .. "_" .. lane.unit
            .. (lane.harmful and "_h" or "_b") .. "_g" .. (entry.gen or 0)
        local sub = { unit = lane.unit, key = key, container = c, harmful = lane.harmful,
            rise = lane.rise, filterSig = FilterSig(never), ids = never, dom = dom, sort = lane.sort }
        share[#share + 1] = sub
        c:AddAuraSlot(key, FilterForLane(d, lane), SlotSort({
            maxFrameCount = 1,
            initializeFrame = function(b)
                WireButton(b)
                local e = entries[iconId]
                if not e then return end
                sub.frame = b
                if e.holder then AnchorButton(b, e.holder, SubLift(e, sub)) end
                local r = e.rec
                if r then
                    local opts = AuraButtonOpts(e)
                    opts.glowElsewhere = GlowMoved(e)
                    opts.erase = false
                    Factory.StyleAuraButton(b, r, HolderPx(e), opts)
                end
                Factory.AuraButtonMouse(b, r)
            end,
            candidateFilters = { includeSpellIDs = never },
        }, lane))
        SlotOn(c, key, false, lane.harmful, never, lane.unit)
    end
    entry.share = share
end

-- The members' holders all ride one frame: the first to join names it.
local function DomainFits(dom, entry)
    local p = entry.holder and entry.holder:GetParent()
    if not p then return false end
    if dom.parent == nil or next(dom.members) == nil or (next(dom.members) == entry and next(dom.members, entry) == nil) then
        dom.parent = p
        return true
    end
    return dom.parent == p
end

-- The shared containers' opacity is their frame's: written on a change.
local function SyncDomain(dom, holder)
    local p = dom.parent
    local pa = p and (p.GetEffectiveAlpha and p:GetEffectiveAlpha() or p:GetAlpha()) or 1
    if type(pa) ~= "number" or (issecretvalue and issecretvalue(pa)) then pa = 1 end
    if dom.alpha ~= pa then
        dom.alpha = pa
        for _, c in pairs(dom.byUnit) do c:SetAlpha(pa) end
    end
    for _, c in pairs(dom.byUnit) do FollowScale(c, holder) end
    return pa
end

-- For /arcperf and the tests: shared containers, members riding them, slots made.
function Driver.ShareCensus()
    local nc, nm = 0, 0
    for _, dom in pairs(domains) do
        for _ in pairs(dom.byUnit) do nc = nc + 1 end
        for _ in pairs(dom.members) do nm = nm + 1 end
    end
    return nc, nm
end

-- Park and unpark. Filter edits are data-only and legal anywhere, but are
-- queued through combat anyway.

-- One set of an icon's slots; a quiet one (its icon hidden) stays off.
local function ApplySubs(entry, list, parked)
    -- a switched-off overlay reads as no ids: the never-matching sentinel
    local d = (entry.rec and ShapeFor(entry.rec)) or {}
    for _, sub in ipairs(list) do
        local c = sub.container
        -- Re-push the filter string so a Cast by edit reaches a live icon; an
        -- unchanged one is a no-op. The string goes first (unpark order).
        if not parked and c.SetAuraSlotFilterString then
            c:SetAuraSlotFilterString(sub.key, FilterForLane(d, sub))
        end
        local ids = parked and { [0] = true } or LaneMap(d, sub)
        local sig = FilterSig(ids)
        if sub.filterSig ~= sig then
            sub.filterSig = sig
            c:SetAuraSlotCandidateFilters(sub.key, Driver.Cand(ids))
        end
        sub.ids = ids
        SlotOn(c, sub.key, not parked and not sub.quiet, sub.harmful, ids, sub.unit)
    end
end

local function ApplySlotFilters(entry, parked)
    local d = (entry.rec and ShapeFor(entry.rec)) or {}
    ApplySubs(entry, entry.subs, parked)
    -- glow lanes: each glow's ids while it wants its lane, else parked
    for _, g in ipairs(entry.glows or {}) do
        local c = g.container
        local gids = (not parked) and GlowIDs(entry.rec, g.slot) or nil
        if gids and c.SetAuraSlotFilterString then
            c:SetAuraSlotFilterString(g.key, FilterForLane(d, g))
        end
        local ids = gids or { [0] = true }
        local sig = FilterSig(ids)
        if g.filterSig ~= sig then
            g.filterSig = sig
            c:SetAuraSlotCandidateFilters(g.key, Driver.Cand(ids))
        end
        g.ids = ids
        SlotOn(c, g.key, gids ~= nil and not g.quiet, g.harmful, ids, g.unit)
    end
    -- Missing glow lanes: the icon's ids while their glow wants its layer
    for _, ml in pairs(entry.mlanes or {}) do
        local on = not parked and MG.Want(entry.rec, ml.slot)
        for _, s in ipairs(ml.subs) do
            local c = s.container
            if on and c.SetAuraSlotFilterString then
                c:SetAuraSlotFilterString(s.key, FilterForLane(d, s))
            end
            local ids = on and IncludeMap(d) or { [0] = true }
            local sig = FilterSig(ids)
            if s.filterSig ~= sig then
                s.filterSig = sig
                c:SetAuraSlotCandidateFilters(s.key, Driver.Cand(ids))
            end
            s.ids = ids
            SlotOn(c, s.key, on and not s.off, s.harmful, ids, s.unit)
        end
    end
    entry.parked = parked and true or false
end

local function SetParked(entry, parked)
    if InCombatLockdown() then
        combatQueue[entry] = parked
        return
    end
    ApplySlotFilters(entry, parked)
end

-- Which set carries the icon: its group's shared slots while it qualifies,
-- tracks the lanes they were made for and rides that group's frame; else its
-- own. Switched out of combat only (the next settle edge otherwise); the set
-- leaving is parked, the one arriving takes the icon's park state.
local function SyncShare(entry)
    local sh = entry.share
    if not (sh and entry.own) then return end
    local onShare = entry.subs == sh
    local want = not entry.shareBad and ShareOK(entry.rec)
        and LaneSig(sh) == LaneSig(LanesFor(ShapeFor(entry.rec) or {}))
        and DomainFits(sh[1].dom, entry)
    if want == onShare then
        if onShare then sh[1].dom.members[entry] = true end
        return
    end
    if InCombatLockdown() then
        entry.sharePending = true
        return
    end
    entry.sharePending = nil
    ApplySubs(entry, entry.subs, true)
    if onShare then
        sh[1].dom.members[entry] = nil
        entry.subs = entry.own
    else
        entry.subs = sh
        sh[1].dom.members[entry] = true
    end
    ApplySlotFilters(entry, entry.parked)
end
Driver.SyncShare = SyncShare

-- Whether this engine button may be written to in the current context.
local function IsAccessible(b)
    if not b then return false end
    if b.CanBeAccessedInContext then return b:CanBeAccessedInContext() == true end
    return not (b.IsForbidden and b:IsForbidden())
end
Driver.IsAccessible = IsAccessible

-- 12.1.0 skips the spell-ID filter on a debuff of a unit you can assist and on
-- a buff of one you cannot, then shows whatever aura comes first (12.1.5 shows
-- nothing there). Such a target or focus lane stays hidden until the unit turns.
-- d: the aura shape the lane tracks (a bar glow's own, Bars\AD_BarGlow.lua).
function Driver.LaneBlindFor(unit, harmful, d)
    if not NS.AuraEngine1210 or (unit ~= "target" and unit ~= "focus") then return false end
    if Driver.TypeOf(d) then return false end
    if not (UnitExists and UnitCanAssist) then return false end
    local on = UnitExists(unit)
    if (issecretvalue and issecretvalue(on)) or on ~= true then return false end
    local assist = UnitCanAssist("player", unit, true, true)
    if issecretvalue and issecretvalue(assist) then return false end
    if (assist == true) ~= (harmful == true) then return false end
    return not Driver.IDsNeverSecret(d or {})
end
local function LaneBlind(unit, harmful, rec)
    return Driver.LaneBlindFor(unit, harmful, ShapeFor(rec))
end
Driver.LaneBlind = LaneBlind

local SyncEntryAlpha

-- An icon coming back: its button fills on the container's next pass, so the
-- missing look under it waits that long instead of showing for a frame.
local function HoldReveal(entry)
    if not entry.stage or entry.revealHold then return end
    entry.revealHold = true
    entry.stage:SetAlpha(0)
    C_Timer.After(0.05, function()
        entry.revealHold = nil
        if entry.holder and not entry.off then SyncEntryAlpha(entry) end
    end)
end

-- A slot that can show nothing (its icon hidden or at 0) is switched off, so
-- it stops reading its unit's auras; on again, the game reads them afresh.
-- lit: the missing look was on screen already (a spell state stepped the aura
-- aside), so holding it back would blank the icon instead of hiding a flash.
local function SetQuiet(entry, sub, quiet, lit)
    quiet = quiet == true
    -- never set reads as not quiet: a first pass that keeps it on changes nothing
    if (sub.quiet == true) == quiet then return end
    sub.quiet = quiet
    -- parked: its slot is off already, and the unpark reads sub.quiet
    if entry.parked then return end
    SlotOn(sub.container, sub.key, not quiet, sub.harmful, sub.ids, sub.unit)
    if not quiet and not sub.slot and not lit then HoldReveal(entry) end
end

-- Missing glow lanes at run time (MG above)

-- The layer glow `k` asks for: its strata (the icon's while it inherits) and
-- its level over the icon's button, as a live glow counts it.
local function MGTarget(entry, k)
    local h, rec = entry.holder, entry.rec
    local suf = (k > 1) and tostring(k) or ""
    local s = Store.GlowStrata(rec, "auraActive", "activeGlowStrata" .. suf)
    if s == "inherit" then s = h:GetFrameStrata() end
    local hl = h:GetFrameLevel()
    if issecretvalue and (issecretvalue(s) or issecretvalue(hl)) then return nil end
    if type(s) ~= "string" or type(hl) ~= "number" then return nil end
    local lvl = Store.Resolve(rec, "auraActive", "activeGlowLevel" .. suf) or MG_LEVEL_D
    return s, math.max(1, math.min(9990, hl + Factory.AURA_LADDER.button + lvl))
end

-- On its holder, at its layer. False when something waits (a locked stage,
-- a button that cannot be written): the old layer stays whole meanwhile.
function MG.Place(entry, ml)
    local st, h = ml.stage, entry.holder
    if not h or StageLocked(st) then return false end
    st:ClearAllPoints()
    st:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
    st:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    FollowScale(st, h)
    local s, l = MGTarget(entry, ml.slot)
    if not s then return false end
    if s == ml.strata and l == ml.level then return true end
    for _, sub in ipairs(ml.subs) do
        if sub.frame and not IsAccessible(sub.frame) then return false end
    end
    ml.strata, ml.level = s, l
    st:SetFrameStrata(s)
    st:SetFrameLevel(l)
    for _, f in ipairs({ ml.dim, ml.base, ml.reach }) do f:SetFrameLevel(l) end
    for _, sub in ipairs(ml.subs) do
        if sub.frame then MG.Rung(sub.frame, ml) end
    end
    return true
end

-- The glow on its stage, a rung under the buttons; the piece's reach with it.
function MG.Paint(entry, ml, combat)
    local f, rec, k = entry.holder, entry.rec, ml.slot
    local suf = (k > 1) and tostring(k) or ""
    local want = f ~= nil and not entry.off and MG.Want(rec, k)
        and Factory.LookGlow(f, "missing", true)
        and Store.Resolve(rec, "appearance", "forceHideIcon") ~= true
        and (combat == true or Store.Resolve(rec, "auraActive", "activeGlowCombatOnly" .. suf) ~= true)
        and GateOK(entry, k)
    ml.want = want == true
    if not f then return end
    local o = AuraButtonOpts(entry)
    -- a glow at its largest size, offset and move, with its sparkles
    local m = math.max(o.w or 36, o.h or 36) + 64
    ml.reach:ClearAllPoints()
    ml.reach:SetPoint("TOPLEFT", ml.stage, "TOPLEFT", -m, m)
    ml.reach:SetPoint("BOTTOMRIGHT", ml.stage, "BOTTOMRIGHT", m, -m)
    -- an aura icon's rides its missing look's opacity; a cooldown icon's is
    -- at full, as its other glows are
    ml.base:SetAlpha(rec.kind == "aura" and (f._adShownAlpha or f._adStateAlpha or 1) or 1)
    Factory.SetAuraButtonGlow(ml.base, rec, ml.want, o.w, o.h, 1, k, ml.level + 1)
end

-- Its picture while its glow shows, given back (hidden first) when not.
function MG.Buffer(entry, ml)
    local st = ml.stage
    if StageLocked(st) then return end
    local use = ml.want == true and entry.holder ~= nil and not entry.off and not entry.parked
    if use and not ml.fbOn then
        ml.fbOn = Factory.TakeBuffer(st)
    elseif not use and ml.fbOn then
        st:SetAlpha(0)
        st:Hide()
        Factory.GiveBuffer(st)
        ml.fbOn = false
    end
    st:SetShown(ml.fbOn == true)
end

-- A slot coming on fills on its container's next pass: the glow waits as long.
function MG.Hold(entry, ml)
    if ml.hold then return end
    ml.hold = true
    ml.stage:SetAlpha(0)
    C_Timer.After(0.05, function()
        ml.hold = nil
        if entry.holder and not entry.off then SyncEntryAlpha(entry) end
    end)
end

function MG.Quiet(entry, ml, s, quiet)
    quiet = quiet == true
    if s.off == quiet then return end
    s.off = quiet
    if entry.parked then return end
    SlotOn(s.container, s.key, not quiet and MG.Want(entry.rec, ml.slot), s.harmful, s.ids, s.unit)
    if not quiet then MG.Hold(entry, ml) end
end

-- The stage shows while it holds its picture and its glow is wanted; its
-- slots listen only then.
function MG.Alpha(entry, ea, a, vis)
    for _, ml in pairs(entry.mlanes or {}) do
        local live = ml.fbOn == true and ml.want == true and not entry.off and not entry.parked
        ml.stage:SetAlpha((live and vis and not ml.hold) and 1 or 0)
        ml.dim:SetAlpha(ea)
        for _, s in ipairs(ml.subs) do
            -- a cooldown icon's aura stepping aside is still up: its button
            -- keeps covering the glow
            local sa = (entry.rec and entry.rec.kind ~= "aura") and ea or a
            if LaneBlind(s.unit, s.harmful, entry.rec) then sa = 0 end
            s.container:SetAlpha(sa > 0 and 1 or 0)
            MG.Quiet(entry, ml, s, not (live and vis) or sa <= 0)
        end
    end
end

-- Detached or its holder hidden: nothing shows, nothing listens.
function MG.Park(entry, give)
    for _, ml in pairs(entry.mlanes or {}) do
        ml.stage:SetAlpha(0)
        for _, s in ipairs(ml.subs) do MG.Quiet(entry, ml, s, true) end
        if give and ml.fbOn and not StageLocked(ml.stage) then
            ml.stage:Hide()
            Factory.GiveBuffer(ml.stage)
            ml.fbOn = false
        end
    end
end

-- The Missing glows' painter asks first (Factory.ApplyMissingGlows): each lane
-- of this holder paints and takes or gives its picture.
function Driver.MissLaneSync(f, rec, combat)
    local e = rec and entries[rec.id]
    if not (e and e.mlanes and e.holder == f) then return end
    for _, ml in pairs(e.mlanes) do
        MG.Paint(e, ml, combat)
        MG.Buffer(e, ml)
    end
    if SyncEntryAlpha then SyncEntryAlpha(e) end
end

-- The holder's own glows of the gated slots, a host each; gated: the slots, or
-- none; rise: their base level over the holder's; force: shown whatever holds.
local function PaintGates(f, rec, gated, w, h, rise, force)
    local hosts = f._adGateGlows
    local lvl = f:GetFrameLevel()
    if type(lvl) ~= "number" or (issecretvalue and issecretvalue(lvl)) then lvl = nil end
    for k = 2, GlowSlots() do
        local want = gated and gated[k] == true and (force or Driver.HolderGateOn(rec, k, f))
        local host = hosts and hosts[k]
        if want and not host then
            hosts = hosts or {}
            f._adGateGlows = hosts
            host = CreateFrame("Frame", nil, f)
            host:SetAllPoints(f)
            host:EnableMouse(false)
            hosts[k] = host
        end
        if host then
            host._adLevel = lvl and (lvl + rise)
            Factory.SetAuraButtonGlow(host, rec, want == true, w, h, 1, k)
        end
    end
end

-- Those glows (Driver.HolderGateOn) at the level an aura icon's Always glows
-- take, over the aura's button.
function Driver.ApplyGateGlows(e)
    local f, rec = e and e.holder, e and e.rec
    if not (f and rec) then return end
    -- its aura switched off: the icon draws them alone
    if e.off then return Driver.GateSync(f, rec) end
    if not (e.gated or f._adGateGlows) then return end
    local o = AuraButtonOpts(e)
    PaintGates(f, rec, not e.parked and e.gated or nil, o.w, o.h,
        Factory.AURA_LADDER.button + (e.lift or 0) + 1 + Factory.Rise(rec))
end

-- The same on an icon with no aura on it: its own repaints drive them, at the
-- level its state glows take. Its slots are read once per restyle
-- (Factory.ApplyStyle clears f._adGated).
Driver.plainGated = {}
local function PlainSize(f)
    local w, h = f:GetWidth(), f:GetHeight()
    if type(w) ~= "number" or (issecretvalue and issecretvalue(w)) or w <= 0 then w = 36 end
    if type(h) ~= "number" or (issecretvalue and issecretvalue(h)) or h <= 0 then h = w end
    return w, h
end
function Driver.PlainGates(f, rec)
    local gated = f._adGated
    if gated == nil then
        gated = false
        -- one that waits on an aura has nothing to follow without it
        for k in pairs(Driver.GatedSlots(rec) or {}) do
            if Store.Resolve(rec, "auraActive", "activeGlowWhen" .. k) == "parts" then
                gated = gated or {}
                gated[k] = true
            end
        end
        f._adGated = gated
        f._adGateSig = nil
        -- a combat edge walks these (Glow only in combat)
        Driver.plainGated[f] = gated and rec or nil
        if not gated and f._adGateGlows then
            local w, h = PlainSize(f)
            PaintGates(f, rec, nil, w, h, 0)
        end
    end
    if not gated then return end
    local sig = 0
    if not Factory.GlowHidden(f) then
        for k in pairs(gated) do
            if Driver.HolderGateOn(rec, k, f) then sig = sig + 2 ^ k end
        end
    end
    if sig == f._adGateSig then return end
    f._adGateSig = sig
    local w, h = PlainSize(f)
    PaintGates(f, rec, sig > 0 and gated or nil, w, h, Factory.Rise(rec))
end

-- The options preview: the open trigger's glow (slot k) while it is on, or none.
function Driver.PreviewGate(f, rec, k)
    if k and Store.Resolve(rec, "auraActive", "activeGlow" .. k) ~= true then k = nil end
    if not (k or f._adGateGlows) then return end
    local w, h = PlainSize(f)
    PaintGates(f, rec, k and { [k] = true } or nil, w, h, Factory.AURA_LADDER.button + 1 + Factory.Rise(rec), true)
end

-- After the icon's state was written (Factory.SetState) or a condition its
-- gates name moved: repaint its waiting Missing glows when their answer turned.
function Driver.GateSync(f, rec)
    local e = rec and entries[rec.id]
    if not (e and e.holder == f) or e.off then return Driver.PlainGates(f, rec) end
    if not e.gated then return end
    local sig = 0
    for k in pairs(e.gated) do
        if GateOK(e, k) then sig = sig + 2 ^ k end
        if Driver.HolderGateOn(rec, k, f) then sig = sig + 2 ^ (k + 8) end
    end
    if sig == e.gateSig then return end
    e.gateSig = sig
    if e.mlanes then
        Driver.MissLaneSync(f, rec, GlowsForCombat())
    elseif SyncEntryAlpha then
        SyncEntryAlpha(e)
    end
    Driver.ApplyGateGlows(e)
end

-- Glow `k` of this holder is drawn by its own lane, so its stage leaves it out.
function Driver.MissLaneDraws(rec, k, f)
    local e = rec and entries[rec.id]
    local ml = e and e.mlanes and e.mlanes[k]
    return ml ~= nil and e.holder == f and not e.off and ml.fbOn == true and ml.want == true
end

-- Every lane placed, then the Missing glows painted again (they choose the lane or the stage).
function MG.Sync(entry)
    if not (entry.mlanes and entry.holder and entry.rec) then return true end
    local ok = true
    for _, ml in pairs(entry.mlanes) do
        if not MG.Place(entry, ml) then ok = false end
    end
    local o = AuraButtonOpts(entry)
    Factory.ApplyMissingGlows(entry.holder, entry.rec, o.w, o.h, GlowsForCombat())
    return ok
end

-- A shared member at an opacity of its own: back to its own containers.
local function ShareMismatch(entry)
    if entry.shareBad then return end
    entry.shareBad = true
    if InCombatLockdown() then
        entry.sharePending = true
    else
        C_Timer.After(0, function()
            SyncShare(entry)
            if entry.holder and not entry.off then SyncEntryAlpha(entry) end
        end)
    end
end

-- The button hangs off its container, not the holder, so the container mirrors
-- the holder's alpha; a shared container its group's.
SyncEntryAlpha = function(entry)
    local holder = entry.holder
    if not holder then return end
    local ea = holder.GetEffectiveAlpha and holder:GetEffectiveAlpha() or holder:GetAlpha() or 1
    -- A secret alpha reads as 1: Detach zeroes the container, so skipping here
    -- would strand it invisible.
    if issecretvalue and issecretvalue(ea) then ea = 1 end
    -- Play on screen draws a copy over this icon; the real button stays out.
    local a = ea
    local scr = NS.IconScreen
    if scr and entry.rec and scr.On(entry.rec.id) then a = 0 end
    -- its totem shows first, on the icon itself (Drivers\AD_DriverPhase.lua), or
    -- a spell state ranked over the aura holds (Factory.SetState): the aura steps aside
    if holder._adPhaseUp or holder._adAuraAside then a = 0 end
    -- not a holder child: a hidden holder hides its missing look here, and
    -- quiets a shared slot (its container stays up for the rest)
    local vis = true
    if holder.IsVisible then
        vis = holder:IsVisible()
        if issecretvalue and issecretvalue(vis) then vis = true end
    end
    -- read before this pass writes it: was the missing look on screen
    local lit = false
    if entry.stage then
        local st = entry.stage
        lit = st:IsShown() and (st:GetAlpha() or 0) > 0 and (st._adDim:GetAlpha() or 0) > 0
    end
    if entry.stage then
        entry.stage:SetAlpha((vis and entry.staged and not entry.revealHold) and 1 or 0)
        entry.stage._adDim:SetAlpha(ea)
    end
    -- a switched-off overlay keeps its containers at 0: only a cut's stage follows
    if entry.off then return end
    local raidIcon, group = HasRaid(entry.rec.driver), GroupMode(entry.rec.driver)
    for _, sub in ipairs(entry.subs) do
        local sa = a
        if LaneBlind(sub.unit, sub.harmful, entry.rec) then sa = 0 end
        if Driver.UnitAbsent(sub.unit, raidIcon, group) then sa = 0 end
        if sub.dom then
            local pa = SyncDomain(sub.dom, holder)
            if sa > 0 and math.abs(sa - pa) > 0.01 then ShareMismatch(entry) end
        elseif sub.inStage then
            sub.container:SetAlpha(sa > 0 and 1 or 0)
        else
            sub.container:SetAlpha(sa)
        end
        SetQuiet(entry, sub, sa <= 0 or not vis, lit and vis)
    end
    -- the glow lanes: the icon's alpha while their glow wants them, and a
    -- combat-only glow also waits for combat
    for _, g in ipairs(entry.glows or {}) do
        local rec = entry.rec
        local suf = (g.slot > 1) and tostring(g.slot) or ""
        local ga = a
        if not GlowIDs(rec, g.slot) or LaneBlind(g.unit, g.harmful, rec)
            or Driver.UnitAbsent(g.unit, raidIcon, group) then
            ga = 0
        elseif not GlowsForCombat()
            and Store.Resolve(rec, "auraActive", "activeGlowCombatOnly" .. suf) == true then
            ga = 0
        elseif not GateOK(entry, g.slot) then
            ga = 0
        end
        g.container:SetAlpha(ga)
        SetQuiet(entry, g, ga <= 0 or not vis)
    end
    if entry.mlanes then MG.Alpha(entry, ea, a, vis) end
end

-- The icon's aura again after its holder's step-aside mark changed.
function Driver.SyncHolder(f)
    local e = f and f._adRecId and entries[f._adRecId]
    if e and e.holder == f then SyncEntryAlpha(e) end
end

-- A target or focus swap, or its side turning, on 12.1.0: re-judge its lanes.
function Driver.SyncUnitAlpha(unit)
    if not NS.AuraEngine1210 then return end
    for _, entry in pairs(entries) do
        if entry.holder and not entry.off then
            for _, sub in ipairs(entry.subs) do
                if sub.unit == unit then
                    SyncEntryAlpha(entry)
                    break
                end
            end
        end
    end
end

-- The pet token of a group member's token, nil for any other unit.
function Driver.PetOf(unit)
    if type(unit) ~= "string" then return nil end
    local n = unit:match("^party(%d)$")
    if n then return "partypet" .. n end
    n = unit:match("^raid(%d+)$")
    if n then return "raidpet" .. n end
    return nil
end

-- The roster moved: raid and group pet slots (and Any group member's own and
-- party slots) switch on and off with who is there, and a raid token that now
-- names someone else reads its auras afresh.
-- Only the tokens whose member changed are rebuilt (an unreadable one always is).
local raidSeen = {}
function Driver.RaidRoster()
    local any, pets = false, false
    for _, entry in pairs(entries) do
        local d = entry.rec.driver
        if entry.holder and not entry.off and (HasRaid(d) or HasPets(d)) then
            any = true
            pets = pets or (HasRaid(d) and HasPets(d))
            SyncEntryAlpha(entry)
        end
    end
    if not any then return end
    local changed
    local function Seen(u)
        local g = UnitGUID and UnitGUID(u)
        if issecretvalue and issecretvalue(g) then g = false end
        if g == false or g ~= raidSeen[u] then
            raidSeen[u] = g
            changed = changed or {}
            changed[u] = true
        end
    end
    for _, u in ipairs(RAID_UNITS) do Seen(u) end
    if pets then
        for _, u in ipairs(RAID_PETS) do Seen(u) end
    end
    if not changed then return end
    for _, rc in ipairs(allContainers) do
        if changed[rc.unit] and type(rc.frame.UpdateAllAuras) == "function"
            and rc.frame:IsShown() and AnySlotOn(rc.frame) then
            rc.frame:UpdateAllAuras()
        end
    end
end

-- Play on screen starting or stopping on this icon: its container follows.
function Driver.SyncAlpha(id)
    local entry = entries[id]
    if entry and entry.holder and ((#entry.subs > 0 and not entry.off) or entry.gate or entry.xcut) then
        SyncEntryAlpha(entry)
    end
end

-- Re-style live buttons where accessible; new ones style in initializeFrame.
local function RestyleEntry(entry)
    -- locked: something this pass could not reach, so it stays on
    local locked = false
    if entry.stage then
        if AnchorStage(entry) then
            -- a switched-off overlay leaves the cooldown's look home
            StageLook(entry, not entry.off)
        else
            entry.stylePending = true
            locked = true
        end
        SyncEraser(entry)
    end
    local px = HolderPx(entry)
    local opts = AuraButtonOpts(entry)
    opts.glowElsewhere = GlowMoved(entry)
    -- Missing glows on a layer of their own: placed before they are painted
    for _, ml in pairs(entry.mlanes or {}) do
        if not MG.Place(entry, ml) then entry.stylePending = true end
    end
    -- the Missing and Always glows are the holder's: our frames, never locked
    if entry.holder and entry.rec and entry.rec.kind == "aura" then
        Factory.ApplyMissingGlows(entry.holder, entry.rec, opts.w, opts.h, GlowsForCombat())
        Factory.ApplyAlwaysGlows(entry.holder, entry.rec, opts.w, opts.h, GlowsForCombat())
    elseif entry.holder and entry.rec and entry.mlanes then
        -- a cooldown icon's: on their layers only
        Factory.ApplyMissingGlows(entry.holder, entry.rec, opts.w, opts.h, GlowsForCombat())
    end
    -- a combined trigger's glow on the holder
    Driver.ApplyGateGlows(entry)
    -- both sets, so a switch between them finds its buttons ready
    local other = entry.share and ((entry.subs == entry.share) and entry.own or entry.share) or nil
    -- a button left unstyled keeps what it carried
    if opts.erase then entry.inked = true end
    local inkLeft = false
    for _, list in ipairs({ entry.subs, other }) do
        for _, sub in ipairs(list) do
            local b = sub.frame
            if b then
                if not (sub.dom or IsAccessible(b)) then inkLeft = true end
                if IsAccessible(b) then
                    if not (sub.inStage or sub.dom) then FollowScale(sub.container, entry.holder) end
                    AnchorButton(b, entry.holder, SubLift(entry, sub))
                    local so = opts
                    if sub.dom and opts.erase then
                        so = {}
                        for k, v in pairs(opts) do so[k] = v end
                        so.erase = false
                    end
                    Factory.StyleAuraButton(b, entry.rec, px, RankOpts(entry, so, sub))
                    Factory.AuraButtonMouse(b, entry.rec)
                elseif list == entry.subs then
                    entry.stylePending = true
                    locked = true
                end
            end
        end
    end
    for _, g in ipairs(entry.glows or {}) do
        local b = g.frame
        if b then
            if IsAccessible(b) then
                FollowScale(g.container, entry.holder)
                AnchorButton(b, entry.holder, (entry.lift or 0) + (g.rise or 0))
                Factory.StyleAuraGlowButton(b, entry.rec, px, GlowOpts(entry, opts, g))
            else
                entry.stylePending = true
            end
        end
    end
    if not (opts.erase or inkLeft) then entry.inked = nil end
    if not locked then DropBuffer(entry) else Present(entry) end
    -- a look sent home for its buttons' piece rides the stage again once they are clean
    if entry.inkHome and not entry.inked and not entry.off and entry.stage and AnchorStage(entry) then
        entry.inkHome = nil
        StageLook(entry, true)
        SyncEraser(entry)
    end
end

-- A hidden holder hides the missing look it lent the stage; shown again, it takes its fade back.
local function HookHolder(f)
    if f._adStageHooked then return end
    f._adStageHooked = true
    f:HookScript("OnHide", function(self)
        local e = entries[self._adRecId]
        if e and e.stage and e.holder == self then
            e.stage:SetAlpha(0)
            -- a shared container stays up for the rest: this icon's slots go quiet
            for _, sub in ipairs(e.subs) do SetQuiet(e, sub, true) end
            for _, g in ipairs(e.glows or {}) do SetQuiet(e, g, true) end
            MG.Park(e, false)
        end
    end)
    f:HookScript("OnShow", function(self)
        local e = entries[self._adRecId]
        if e and e.stage and e.holder == self and (not e.off or e.gate or e.xcut) then SyncEntryAlpha(e) end
    end)
    hooksecurefunc(f, "SetFrameStrata", Driver.FollowHolder)
    hooksecurefunc(f, "SetFrameLevel", Driver.FollowHolder)
end

-- A strata set on a holder's parent reaches the holder without its setter.
function Driver.FollowUnder(frame)
    if not frame then return end
    for _, e in pairs(entries) do
        local h = e.staged and e.holder
        local p = h
        while p and p ~= frame do p = p:GetParent() end
        if p then Driver.FollowHolder(h) end
    end
end

-- The charges state with no aura shown over the icon: its whole look rides a
-- stage of its own (the overlay's, parked, when it has one), made only once a
-- cut is wanted. With the overlay's aura showing, AttachEntry does this.
local function SyncGate(rec, f)
    local entry = entries[rec.id]
    local g = Driver.ChargeGates(rec)
    local xc = XCut(rec)
    if not g and not xc and not (entry and (entry.gate or entry.xcut)) then return end
    if not entry then
        entry = { rec = rec, subs = {}, parked = false, gen = 0 }
        entries[rec.id] = entry
    end
    entry.gate = g
    entry.xcut = xc or nil
    if #entry.subs > 0 and not entry.off then
        -- the overlay's stage: the texts follow the cut there, or come home
        if entry.holder == f and entry.stage then
            if entry.staged and AnchorStage(entry) then StageLook(entry, true) end
            SyncEraser(entry)
            if not (g or xc) then DropBuffer(entry) end
        end
        return
    end
    if not (g or xc) then
        SyncChargeGate(entry)
        StageLook(entry, false)
        if entry.stage then entry.stage:SetAlpha(0) end
        DropBuffer(entry)
        return
    end
    if entry.holder and entry.holder ~= f then StageLook(entry, false) end
    entry.rec, entry.holder = rec, f
    if not EnsureStage(entry, rec) then return end
    HookHolder(f)
    if AnchorStage(entry) then StageLook(entry, true) end
    SyncEraser(entry)
    SyncEntryAlpha(entry)
end

-- An aura trigger's Active opacity (Drivers\AD_ExtAuraTrig.lua): the icon's
-- whole look rides its stage, as for a charges state's cut.
function Driver.SyncCut(rec, f)
    if not (IS_121 and rec and f) or rec.kind == "aura" then return end
    SyncGate(rec, f)
end

-- The stage's inner frame for a cut's container, made with the stage when
-- missing (the prebuild: no holder yet).
function Driver.XCutPrep(rec)
    if not (IS_121 and FB_OK and rec) or rec.kind == "aura" then return nil end
    local entry = entries[rec.id]
    if not entry then
        entry = { rec = rec, subs = {}, parked = false, gen = 0 }
        entries[rec.id] = entry
    end
    entry.xcut = true
    local st = EnsureStage(entry, rec)
    return st and st._adDim or nil
end

-- The cut's stage now: its inner frame, the stage, and whether the look rides
-- it inside its own picture (an eraser shows only then).
function Driver.XCutStage(rec)
    local entry = rec and entries[rec.id]
    local st = entry and entry.stage
    if not st then return nil, nil, false end
    return st._adDim, st, entry.staged == true and entry.fbOn == true and Factory.HoldsPicture(st)
end

-- An aura trigger's Active glow on a cooldown icon whose aura's buttons ride
-- its stage (Drivers\AD_ExtAuraTrig.lua): the stage's inner frame and the top
-- aura button's level. The stage draws as one picture at its own level, so a
-- glow on a layer of its own would cover the aura's time and stacks; born in
-- here at that level, it sits over the aura's art and under its texts.
function Driver.XGlowStage(rec)
    local entry = rec and rec.kind ~= "aura" and entries[rec.id]
    local st = entry and entry.stage
    if not st then return nil end
    local base = st:GetFrameLevel()
    if type(base) ~= "number" or (issecretvalue and issecretvalue(base)) then return nil end
    local top
    for _, sub in ipairs(entry.subs) do
        if sub.inStage then
            local lvl = base + Factory.AURA_LADDER.button + SubLift(entry, sub)
            if not top or lvl > top then top = lvl end
        end
    end
    if not top then return nil end
    return st._adDim, top
end

-- A totem icon's count look (Totems at a count): built, moved or dropped at its attach.
function Driver.SyncCountGate(rec, f)
    if not (IS_121 and rec and f) then return end
    SyncGate(rec, f)
    Factory.ApplySwipeGate(f, rec)
end

-- A spell's charge cap moved (a talent): the cut's range and pieces follow.
function Driver.ChargeCapMoved(rec, f)
    if not (IS_121 and rec and f) then return end
    local e = entries[rec.id]
    if (e and e.gate) or Driver.ChargeGates(rec) then SyncGate(rec, f) end
    Factory.ApplySwipeGate(f, rec)
end

-- Driver API, reached through NS.DriverCooldown's Attach and Detach

-- Shared attach for an aura icon and a spell icon's overlay.
local function AttachEntry(rec, f, d)
    local entry = entries[rec.id]
    if not entry then
        entry = { rec = rec, subs = {}, parked = false, gen = 0 }
        entries[rec.id] = entry
    end
    -- a new holder for this record: the old one takes its missing look back
    if entry.holder and entry.holder ~= f then StageLook(entry, false) end
    entry.rec = rec
    entry.holder = f
    entry.off = nil
    -- each attach judges the shared set afresh (an opacity of its own may be gone)
    entry.shareBad = nil
    entry.lift = (rec.kind ~= "aura") and 1 or nil
    -- a spell's charges state cuts the whole look on this stage, the aura's with it
    entry.gate = (rec.kind ~= "aura") and Driver.ChargeGates(rec) or nil
    -- an aura trigger's Active opacity cuts it too (Drivers\AD_ExtAuraTrig.lua)
    entry.xcut = (rec.kind ~= "aura") and XCut(rec) or nil
    -- the Missing glows that wait on the spell's states or conditions
    entry.gated = Driver.GatedSlots(rec)
    entry.gateSig = nil
    local unit = LaneOf(d)
    entry.laneUnit = unit

    -- A lane change (new unit, buff to debuff, one unit to two) parks and
    -- retires the old slots, which cannot be removed; the new set re-points
    -- them (EnsureSlots, TakeSpare) and makes fresh ones only for what is left,
    -- under the next generation key. Not combat-safe, so in combat this waits for
    -- a settle edge. Shared slots are never retired (their containers carry
    -- other icons): the icon goes back to its own set, which retires.
    if #entry.subs > 0 and LaneSig(entry.subs) ~= LaneSig(LanesFor(d)) then
        if InCombatLockdown() then
            entry.lanePending = true
        else
            if entry.share and entry.subs == entry.share then
                ApplySubs(entry, entry.share, true)
                entry.share[1].dom.members[entry] = nil
                entry.subs = entry.own or {}
            end
        end
    end
    if #entry.subs > 0 and LaneSig(entry.subs) ~= LaneSig(LanesFor(d)) then
        if not InCombatLockdown() then
            ApplySlotFilters(entry, true)
            entry.retired = entry.retired or {}
            for _, sub in ipairs(entry.subs) do
                sub.container:Hide()
                entry.retired[#entry.retired + 1] = sub
            end
            for _, g in ipairs(entry.glows or {}) do
                g.container:SetAlpha(0)
                g.container:Hide()
                entry.retired[#entry.retired + 1] = g
            end
            -- Missing glow lanes: parked above; their stages give their pictures back
            MG.Park(entry, true)
            for _, ml in pairs(entry.mlanes or {}) do
                ml.stage:Hide()
                for _, s in ipairs(ml.subs) do
                    s.container:Hide()
                    entry.retired[#entry.retired + 1] = s
                end
            end
            entry.mlanes = nil
            -- the icon's own slots wait to be re-pointed by the next set
            entry.spare = entry.spare or {}
            for _, sub in ipairs(entry.subs) do entry.spare[#entry.spare + 1] = sub end
            entry.subs = {}
            entry.glows = {}
            entry.gen = (entry.gen or 0) + 1
        end
    end

    local fresh = #entry.subs == 0
    if fresh then EnsureSlots(rec.id, rec, false) end
    -- Our own frames, so this runs in combat too.
    if entry.stage then
        HookHolder(f)
        if AnchorStage(entry) then
            StageLook(entry, true)
        else
            entry.stylePending = true
        end
        SyncEraser(entry)
    elseif entry.staged then
        StageLook(entry, false)
    end
    -- its group's shared slots, or its own (Shared containers above)
    SyncShare(entry)

    if not fresh then
        -- a glow set after the slots were made gets its lane now
        if AnyGlowWanted(rec) then EnsureGlowSlots(rec.id, entry, false) end
        -- retarget/reuse: re-push filters (spell ID and caster edits are pure
        -- data) and re-assert anchor + ladder + style on accessible buttons
        SetParked(entry, false)
        if AurasSecretNow() then entry.stylePending = true else RestyleEntry(entry) end
    end
    -- re-pointed slots keep their old buttons: anchor, ladder and style anew
    if entry.reused then
        entry.reused = nil
        if AurasSecretNow() then entry.stylePending = true else RestyleEntry(entry) end
    end
    -- our own frames: a Missing glow's layer and paint, in combat too
    if entry.mlanes and not MG.Sync(entry) then entry.stylePending = true end
    SyncEntryAlpha(entry)
end

function Driver.Attach(rec, f)
    -- The holder always wears the missing look; the engine button covers it
    -- while the aura is up. No presence read: an aura fetch by name fails
    -- closed while auras are secret (all of combat on Forever).
    Factory.SetState(f, rec, true)
    if not IS_121 then return end
    -- The active glow belongs to the engine button: stop any on the holder.
    Factory.StopAuraGlow(f)
    AttachEntry(rec, f, rec.driver or {})
end

-- A spell, item or trinket icon's aura overlay, called after the cooldown
-- driver's attach; it never sets the holder's state. Off: park the entry and
-- zero its container.
function Driver.AttachOverlay(rec, f)
    if not IS_121 then return end
    local d = ShapeFor(rec)
    if d and OVERLAY_KINDS[rec.kind] then
        AttachEntry(rec, f, d)
        Factory.ApplySwipeGate(f, rec)
        return
    end
    local entry = entries[rec.id]
    if entry and #entry.subs > 0 and not entry.off then
        -- the cooldown's look goes home first, from the holder it rode
        StageLook(entry, false)
        entry.rec, entry.holder, entry.off = rec, f, true
        SetParked(entry, true)
        for _, sub in ipairs(entry.subs) do
            SetQuiet(entry, sub, true)
            sub.container:SetAlpha(0)
        end
        for _, g in ipairs(entry.glows or {}) do
            SetQuiet(entry, g, true)
            g.container:SetAlpha(0)
        end
        if entry.stage then entry.stage:SetAlpha(0) end
        ReleaseBuffer(entry)
    end
    -- no aura over it: a charges state's cut keeps a stage of its own
    if rec.kind == "spell" then SyncGate(rec, f) end
    -- the charge cap may be known only since the attach
    Factory.ApplySwipeGate(f, rec)
end

-- The timer text on an icon's button: the font and size it was given, and what
-- it has. Read only while the game allows it.
local function TimerText(entry)
    local b = entry.subs and entry.subs[1] and entry.subs[1].frame
    if not b then return nil end
    if AurasSecretNow() or not IsAccessible(b) then return { locked = true } end
    local fs = b._adSwipe and b._adSwipe.GetCountdownFontString and b._adSwipe:GetCountdownFontString()
    if not (fs and fs.GetFont) then return nil end
    local font, size = fs:GetFont()
    return { icon = HolderPx(entry), askedFont = fs._adAskedFont, askedSize = fs._adAskedSize, font = font, size = size }
end

-- /arcauras why (UI\AD_WhyReport.lua words it): this driver's hold on an icon.
-- Nothing on a button is read but its timer text's font.
function Driver.Report(id)
    local e = entries[id]
    if not e then return { attached = false } end
    local slots = {}
    for _, s in ipairs(e.subs or {}) do
        slots[#slots + 1] = { unit = s.unit, harmful = s.harmful == true, quiet = s.quiet == true }
    end
    return { attached = true, parked = e.parked == true, slots = slots,
        shared = e.share ~= nil and e.subs == e.share, text = TimerText(e) }
end

function Driver.Detach(id)
    local entry = entries[id]
    if not entry then return end
    if #entry.subs > 0 then
        SetParked(entry, true)
        -- The park can wait out combat and the button is its container's
        -- child, not the holder's: zero the container (legal in combat), or
        -- for a shared one switch this icon's slot off, which is legal too.
        -- SyncEntryAlpha restores either on attach.
        for _, sub in ipairs(entry.subs) do
            SetQuiet(entry, sub, true)
            if not sub.dom then sub.container:SetAlpha(0) end
        end
        for _, g in ipairs(entry.glows or {}) do
            SetQuiet(entry, g, true)
            g.container:SetAlpha(0)
        end
        if entry.share and entry.subs == entry.share then entry.share[1].dom.members[entry] = nil end
    end
    MG.Park(entry, true)
    -- the missing look goes home for the editor preview; the stage empties
    StageLook(entry, false)
    SyncChargeGate(entry)
    if entry.stage then entry.stage:SetAlpha(0) end
    ReleaseBuffer(entry)
    if entry.holder then Factory.StopAuraGlow(entry.holder) end
end

function Driver.Refeed(id)
    local entry = entries[id]
    if entry and #entry.subs > 0 then
        SetParked(entry, entry.parked)
    end
end

-- Load-window prebuild, called by AD_Init right after Store.Init: every saved
-- aura icon that can load on this character gets its slots made parked at
-- ADDON_LOADED, legal even on a reload into combat or an instance, and a
-- qualifying icon's slots in its group's shared containers with them. The
-- first Attach unparks them. Other characters' and classes' icons wait for an
-- attach of their own.
function Driver.PreBuild()
    if not IS_121 then return end
    if not (Store and Store.EachRecord) then return end
    Store.EachRecord(function(id, rec)
        if rec.type == "icon" and ShapeFor(rec) and not Store.NeverLoadsHere(rec) then
            EnsureSlots(id, rec, true)
            local entry = entries[id]
            if entry and #entry.subs > 0 and not entry.share and ShareOK(rec) then
                AddSharedSlots(id, entry, rec)
            end
        end
    end)
    -- from here on they have lived: no slot is ever added to them again
    for _, dom in pairs(domains) do dom.sealed = true end
end

local function Reattach(rec, holder)
    if rec.kind == "aura" then
        Driver.Attach(rec, holder)
    else
        Driver.AttachOverlay(rec, holder)
    end
end

-- Settle edges: leaving combat and loading screens

local function OnSettleEdge()
    -- flush combat-queued filter edits
    for entry, parked in pairs(combatQueue) do
        ApplySlotFilters(entry, parked)
    end
    wipe(combatQueue)
    -- create slots deferred by secrecy
    if not AurasSecretNow() then
        for iconId in pairs(pendingCreate) do
            pendingCreate[iconId] = nil
            local rec = Store.Get(iconId)
            local entry = entries[iconId]
            if rec and ShapeFor(rec) then
                EnsureSlots(iconId, rec, not (entry and entry.holder))
            end
        end
    end
    -- Work that combat or secrecy deferred: lane swaps and button re-styles.
    for id, entry in pairs(entries) do
        if entry.holder and entry.holder:IsShown() and not entry.off then
            -- a shared / own switch combat held back
            if entry.sharePending and not entry.lanePending then
                SyncShare(entry)
                entry.stylePending = true
                SyncEntryAlpha(entry)
            end
            if entry.lanePending then
                entry.lanePending = nil
                local rec = Store.Get(id)
                if rec then Reattach(rec, entry.holder) end
            elseif #entry.subs > 0 and not AurasSecretNow() then
                -- glow lanes a gate asked for while auras were secret
                if entry.glowPending then
                    local rec = Store.Get(id)
                    if not (rec and AnyGlowWanted(rec)) then
                        entry.glowPending = nil
                    elseif EnsureGlowSlots(id, entry, entry.parked) then
                        ApplySlotFilters(entry, entry.parked)
                        entry.stylePending = true
                        SyncEntryAlpha(entry)
                    end
                end
                if entry.stylePending then
                    entry.stylePending = nil
                    RestyleEntry(entry)
                end
            end
        end
    end
end

-- Combat edges: combat-only glows follow on their containers' alpha.
local function OnCombatEdge(state)
    inCombat = state
    for _, entry in pairs(entries) do
        if entry.glows and #entry.glows > 0 and entry.holder and not entry.off
            and entry.holder:IsShown() then
            SyncEntryAlpha(entry)
        end
        -- the holder's glows are our own frames: they follow here directly
        if entry.holder and not entry.off and entry.rec and (entry.rec.kind == "aura" or entry.mlanes) then
            local o = AuraButtonOpts(entry)
            Factory.ApplyMissingGlows(entry.holder, entry.rec, o.w, o.h, GlowsForCombat())
            Factory.ApplyAlwaysGlows(entry.holder, entry.rec, o.w, o.h, GlowsForCombat())
        end
        Driver.ApplyGateGlows(entry)
    end
    for f, rec in pairs(Driver.plainGated) do Driver.GateSync(f, rec) end
end

Events.On("PLAYER_REGEN_DISABLED", "adaura_glow", function() OnCombatEdge(true) end)
Events.On("PLAYER_REGEN_ENABLED", "adaura_glow", function() OnCombatEdge(false) end)
Events.On("PLAYER_REGEN_ENABLED", "adaura", OnSettleEdge)
Events.On("PLAYER_ENTERING_WORLD", "adaura", OnSettleEdge)
Events.On("PLAYER_LOGIN", "adaura_lw", function()
    loadWindowOver = true
end)
-- Follow my rank: a rank learned (or the spellbook loaded) sends a record's
-- filters again when the ids it follows changed: aura icons, the aura on a
-- spell icon, and aura, text and texture bars. The send waits out combat.
local followSig = {}   -- [record id] = the followed ids last seen
local FOLLOW_BARS = { aura = true, text = true, texture = true }
OnIfValid("SPELLS_CHANGED", "adaura_rank", function()
    wipe(Store.auraRankOf)
    if NS.IsForever ~= true then return end
    Store.EachRecord(function(id, rec)
        local d
        if rec.type == "icon" then
            d = ShapeFor(rec)
        elseif rec.type == "bar" and FOLLOW_BARS[rec.barKind] then
            d = rec.driver
        end
        if d and d.followRank ~= false then
            local sig = table.concat(TrackedIDs(d), ",")
            if followSig[id] ~= sig then
                followSig[id] = sig
                Store.Dirty("style", id)
            end
        end
    end)
end)
-- the engine's visibility pass (conditions -> alpha) fires this after every
-- paint: mirror the holders' effective alpha onto the containers
Events.OnMessage("AD_VISIBILITY", "adaura", function()
    for _, entry in pairs(entries) do
        -- a switched-off overlay keeps its container at 0; a charges state's stage follows
        if entry.holder and ((#entry.subs > 0 and not entry.off) or entry.gate or entry.xcut) and entry.holder:IsShown() then
            SyncEntryAlpha(entry)
        end
    end
end)
