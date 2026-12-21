-- AD_AuraSounds: an aura icon's sounds (the aura appears, gains a stack,
-- drops), a cooldown icon's for the aura on it, and a Sound item's aura
-- rules (Bars\AD_SoundItem.lua says which).
-- The game plays them itself (C_UnitAuras.AddAuraSound), so they
-- sound in combat with nothing read; this file only registers them: one per
-- tracked spell ID, moment and unit of the icon, while the icon is attached.
-- The game takes sound files only (no built-in kit) and has no caster filter,
-- so any caster's copy of the aura counts. Registering waits for the end of
-- combat (in an instance the game blocks it) and of an encounter; removing
-- never waits. The game keeps registrations through a /reload, so ours all go
-- at logout.
local ADDON, NS = ...
local Store = NS.Store
local Events = NS.Events

local AS = {}
NS.AuraSounds = AS

AS.KEY = "adaurasnd"
AS.live = {}      -- [recId] = rec, the attached aura icons
AS.reg = {}       -- [recId] = { [slot] = { id = auraSoundID, sig = file and channel } }
AS.pending = false
AS.armed = false

-- one card per moment: the sound field and the game's trigger
AS.MOMENTS = {
    { field = "auraGainSound", trigger = "Added" },
    { field = "auraStackSound", trigger = "ApplicationsIncreased" },
    { field = "auraLostSound", trigger = "Removed" },
}
-- Enum.AddOnRestrictionType's values, for a client without the table
AS.RESTRICT = { Combat = 0, Encounter = 1, ChallengeMode = 2 }

local function Valid(e)
    local EU = C_EventUtils
    return not (EU and EU.IsEventValid) or EU.IsEventValid(e) == true
end

function AS.Available()
    local U = C_UnitAuras
    return U ~= nil and U.AddAuraSound ~= nil and U.RemoveAuraSound ~= nil
        and Enum ~= nil and Enum.UnitAuraSoundTrigger ~= nil
end

local function Active(name)
    local R = C_RestrictedActions
    if not (R and R.IsAddOnRestrictionActive) then return false end
    local E = Enum and Enum.AddOnRestrictionType
    local v = R.IsAddOnRestrictionActive((E and E[name]) or AS.RESTRICT[name])
    if issecretvalue and issecretvalue(v) then return true end
    return v == true
end

function AS.CanAdd()
    if InCombatLockdown() then return false end
    return not (Active("Encounter") or (Active("Combat") and Active("ChallengeMode")))
end

-- A stored sound's file: a path or a file ID; nil for none or a built-in kit.
function AS.File(name)
    local S = NS.Sounds
    if not (S and S.PathFor) then return nil end
    return S.PathFor(name)
end

-- The units an icon's sounds go on: its one unit, or each unit of its list
-- that names someone now ("raid" as raid1..N while in a raid; "group" the same
-- in a raid, else you and party1..N; "pets" as the group's pets), a roster
-- change syncing again. In a raid the party tokens and your own raid token
-- name members the list already has.
function AS.Units(d)
    local D = NS.DriverAura
    local list = D.UnitTokens and D.UnitTokens(d)
    if not (list and list[1]) then return { (D.ShapeOf(d)) } end
    local raid = IsInRaid and IsInRaid() == true
    local n = raid and math.min(40, tonumber(GetNumGroupMembers and GetNumGroupMembers()) or 0) or 0
    local hasRaid, hasPlayer = D.HasRaid(d), false
    for _, u in ipairs(list) do if u == "player" then hasPlayer = true end end
    local out, seen = {}, {}
    local function Add(u)
        if not seen[u] then
            seen[u] = true
            out[#out + 1] = u
        end
    end
    local function RaidMembers()
        for i = 1, n do
            local tok = "raid" .. i
            local me = hasPlayer and UnitIsUnit and UnitIsUnit(tok, "player")
            if not (me == true and not (issecretvalue and issecretvalue(me))) then Add(tok) end
        end
    end
    for _, u in ipairs(list) do
        if u == "raid" then
            RaidMembers()
        elseif u == "group" then
            if raid then
                RaidMembers()
            else
                Add("player")
                -- an unreadable count keeps all four: a sound on nobody costs nothing
                local m = GetNumGroupMembers and GetNumGroupMembers()
                if type(m) ~= "number" or (issecretvalue and issecretvalue(m)) then m = 5 end
                for i = 1, math.min(4, m - 1) do Add("party" .. i) end
            end
        elseif u == "pets" then
            if raid and hasRaid then
                for i = 1, n do Add("raidpet" .. i) end
            else
                for _, p in ipairs(D.PARTY_PETS) do Add(p) end
            end
        elseif not (raid and hasRaid and u:find("^party%d")) then
            Add(u)
        end
    end
    if not out[1] then out[1] = (D.ShapeOf(d)) end
    return out, true
end

-- What an icon wants registered: [slot] = { trigger, info, sig }, a slot
-- per moment, spell ID and unit, its sig the file and channel. Empty = nothing.
function AS.Wanted(rec)
    -- a Sound item's aura rules say it in their own shape (Bars\AD_SoundItem.lua)
    local SN = NS.SoundItems
    if SN and SN.Is(rec) then return SN.AuraWanted(rec) end
    local out = {}
    local D = NS.DriverAura
    if not (D and D.ShapeOf) then return out end
    local d = rec.driver or {}
    -- a Custom Icon or a cooldown icon sounds for the aura on it, only while
    -- it shows one
    if rec.kind ~= "aura" then
        d = D.ShapeFor and D.ShapeFor(rec)
        if not d then return out end
    end
    -- the ids the icon watches: your rank of each while it follows your rank
    local ids = Store.TrackedAuraIDs(d)
    local units, roster = AS.Units(d)
    local ch = Store.Resolve(rec, "alerts", "soundChannel") or "Master"
    for _, m in ipairs(AS.MOMENTS) do
        -- a Custom Icon's aura sounds as it appears only (its Aura up)
        local takes = rec.kind ~= "timer" or m.field == "auraGainSound"
        if takes and Store.Resolve(rec, "alerts", m.field .. "Enabled") == true then
            local file = AS.File(Store.Resolve(rec, "alerts", m.field))
            local trig = Enum.UnitAuraSoundTrigger[m.trigger]
            if file ~= nil and trig ~= nil then
                for _, unit in ipairs(units) do
                    for _, id in ipairs(ids) do
                        local info = { unitToken = unit, spellID = id, outputChannel = ch }
                        if type(file) == "number" then info.soundFileID = file else info.soundFileName = file end
                        out[m.trigger .. ":" .. id .. ":" .. unit] = { trig, info, tostring(file) .. "|" .. ch }
                    end
                end
            end
        end
    end
    return out, roster and next(out) ~= nil
end

local function Remove(slots, slot)
    C_UnitAuras.RemoveAuraSound(slots[slot].id)
    slots[slot] = nil
end

-- One icon: what it no longer wants goes now (removing is never refused);
-- what is new or changed registers when allowed, a changed one keeping its
-- old sound until then. A refusal waits for the retry.
function AS.SyncOne(id, want, can)
    local slots = AS.reg[id] or {}
    for slot in pairs(slots) do
        if not want[slot] then Remove(slots, slot) end
    end
    for slot, w in pairs(want) do
        local have = slots[slot]
        if not (have and have.sig == w[3]) then
            if can then
                if have then Remove(slots, slot) end
                local sid = C_UnitAuras.AddAuraSound(w[1], w[2])
                if sid ~= nil then slots[slot] = { id = sid, sig = w[3] } else AS.pending = true end
            else
                AS.pending = true
            end
        end
    end
    AS.reg[id] = next(slots) and slots or nil
end

function AS.Retry()
    if AS.pending then AS.Queue() end
end

-- The retry events, only while a registration waits.
function AS.Arm(on)
    if AS.armed == on then return end
    AS.armed = on
    if on then
        Events.On("PLAYER_REGEN_ENABLED", AS.KEY, AS.Retry)
        if Valid("ADDON_RESTRICTION_STATE_CHANGED") then
            Events.On("ADDON_RESTRICTION_STATE_CHANGED", AS.KEY, AS.Retry)
        end
    else
        Events.Off("PLAYER_REGEN_ENABLED", AS.KEY)
        Events.Off("ADDON_RESTRICTION_STATE_CHANGED", AS.KEY)
    end
end

-- Registrations follow the attached icons: a released one goes quiet at once.
function AS.Sync()
    if not AS.Available() then return end
    local can = AS.CanAdd()
    AS.pending = false
    for id in pairs(AS.reg) do
        if not AS.live[id] then AS.SyncOne(id, {}, can) end
    end
    local roster = false
    for id, rec in pairs(AS.live) do
        local want, r = AS.Wanted(rec)
        roster = roster or r == true
        AS.SyncOne(id, want, can)
    end
    AS.Arm(AS.pending)
    AS.ArmRoster(roster)
end

-- the roster names who each listed unit is, only while a sound uses a list
AS.rosterArmed = false
function AS.ArmRoster(on)
    if AS.rosterArmed == on then return end
    AS.rosterArmed = on
    if on then
        Events.On("GROUP_ROSTER_UPDATE", AS.KEY .. "_roster", AS.Queue)
    else
        Events.Off("GROUP_ROSTER_UPDATE", AS.KEY .. "_roster")
    end
end

-- next frame: a rebuild detaches and re-attaches in one go, which changes nothing
function AS.Queue() Events.Coalesce("adaurasnd_sync", AS.Sync) end

-- the cooldown driver's attach and detach, for every aura icon and icon that
-- can show an aura; a Sound item's runtime the same for its aura rules
local TAKES = { aura = true, timer = true, spell = true, item = true, trinket = true }
function AS.Attach(rec)
    local SN = NS.SoundItems
    local takes = rec ~= nil and ((rec.type == "icon" and TAKES[rec.kind] == true)
        or (SN ~= nil and SN.Is(rec)))
    if not (takes and Store.Get(rec.id) == rec) then return end
    AS.live[rec.id] = rec
    AS.Queue()
end

function AS.Detach(id)
    if AS.live[id] == nil then return end
    AS.live[id] = nil
    AS.Queue()
end

Events.OnMessage("AD_DIRTY", AS.KEY, function()
    if next(AS.live) or next(AS.reg) then AS.Queue() end
end)

-- a reload fires this too, and would otherwise register every sound again
function AS.DropAll()
    for id in pairs(AS.reg) do AS.SyncOne(id, {}, false) end
end
Events.On("PLAYER_LOGOUT", AS.KEY, AS.DropAll)
