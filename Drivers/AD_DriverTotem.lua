-- Totem tracking: which of your totems sits in which slot, and the pulse bar.
-- The totem icon feed in AD_DriverCooldown asks SlotFor which slot to show and
-- hands every fed icon to Pulse; this file owns the pairing and the bars.
-- In combat a slot's totem info is secret, so a slot is named by your own cast
-- (its spell ID stays plain) landing with the slot's update, and every time is
-- our own GetTime stamp, never a totem number.

local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("DriverTotem") or C_Timer   -- /arcperf times what they run
local CreateFrame = NS.Perf and NS.Perf.Frames("DriverTotem") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local hooksecurefunc = NS.Perf and NS.Perf.Hooks("DriverTotem") or hooksecurefunc
local Store = NS.Store
local Events = NS.Events

local DT = {}
NS.DriverTotem = DT

-- retail has 8 slots (a Demonology warlock fills more than 4); Forever's shaman 4
DT.SLOTS = (not NS.IsForever and GetNumTotemSlots and math.max(4, tonumber(GetNumTotemSlots()) or 4)) or 4
-- A cast and the slot update it causes land together (a few milliseconds
-- apart at most), so they pair within this many seconds: room for a slow
-- frame, no more. A spell that lands later has its own wait (DT.SPELL_WAIT),
-- or the one an icon following it picks (driver.slotWait, DT.Window).
DT.PAIR_WINDOW = 0.25
-- Out of combat a slot is plain, so a cast this many seconds old still pairs
-- it: one of its own spell, or the one totem spell cast in that time (a
-- guardian's slot names the guardian, not the spell).
DT.PLAIN_MAX = 5
DT.WAIT_MAX = 5
-- A summon's cast lands in its slot's own frame, a slow one at most.
DT.SAME_MOMENT = 0.1
-- A slot's plain start within this many seconds of when its update came is
-- the same totem: every new one lighting the slot moves litAt again.
DT.SAME_LIT = 1
-- Updates of one cast's slots land together: a lower slot lighting this close
-- after a higher one took the cast takes it over (DT.TakeBurst). Frame times,
-- so a slow frame splits one burst; two casts are a global cooldown apart.
DT.SAME_BURST = 0.25
-- the longer waits a player may pick (driver.slotWait), in seconds
DT.WAITS = { 0.5, 1, 1.5, 2, 3, 4, 5 }
DT.QUEUE_MAX = 8
-- An icon can follow a spell that summons nothing (a buff's cast with its
-- totem ticked). While another cast waits too, one that has lit nothing gives
-- way. A cast waiting alone always pairs. Per session.
DT.missed = {}     -- [spell name] = casts in a row that lit no slot
-- how many of one spell an icon can tell apart (driver.which: First to Fourth)
DT.WHICH_MAX = 4
-- Seconds between pulses, keyed by the rank 1 spell ID; other ranks match by
-- name, and a pulse setting on the icon wins. Forever's classic totems only:
-- the retail totems' periods are not in the spell data at hand, so retail
-- starts empty and only a typed interval draws the bar there.
DT.PULSE_EVERY = NS.IsForever == true and {
    [8143] = 3,    -- Tremor Totem
    [2484] = 3,    -- Earthbind Totem
    [16190] = 3,   -- Mana Tide Totem
    [8190] = 2,    -- Magma Totem
    [5675] = 2,    -- Mana Spring Totem
    [5394] = 2,    -- Healing Stream Totem
    [8166] = 5,    -- Poison Cleansing Totem
    [8170] = 5,    -- Disease Cleansing Totem
} or {}
-- What a shaman's totem slots hold on Forever (FIRE_TOTEM_SLOT .. AIR_TOTEM_SLOT),
-- for hints only: a slot is a slot, whatever the game puts in it.
DT.ELEMENTS = { "Fire", "Earth", "Water", "Air" }

DT.slot = {}       -- [slot] = { name = totem name or nil, id = its spell ID or nil,
                   --   castId = the cast that put it down or nil, litAt = GetTime(),
                   --   moved = the game changed its time since (an update with no cast of its own) }
DT.pending = {}    -- [slot] = when it lit with no cast to name it yet
DT.waiting = {}    -- [slot] = when it lit, named, with no cast paired yet
DT.refresh = {}    -- [slot] = when a lit secret slot updated with no cast (a recast refreshing it)
DT.queue = {}      -- { name, id, at }: totem casts still waiting for their slot, oldest first
DT.shadow = {}     -- [slot] = hidden Cooldown that says a totem is down (NS.Shadows.Shown)
DT.recs = {}       -- [iconId] = rec, the attached totem icons
DT.tracked = {}    -- [spell name] = true, the totems icons follow by spell

function DT.SlotName(slot) return "Slot " .. tostring(slot) end

-- "1 Fire, 2 Earth, 3 Water, 4 Air" on Forever, for a tooltip; nil elsewhere.
function DT.ElementHint()
    if not NS.IsForever then return nil end
    local parts = {}
    for i, el in ipairs(DT.ELEMENTS) do parts[i] = i .. " " .. el end
    return table.concat(parts, ", ")
end

function DT.SpellName(id)
    if not id or (issecretvalue and issecretvalue(id)) then return nil end
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
end

-- Totem names seen in a plain read: they let a cast in combat count as a totem.
function DT.Known()
    local u = Store.UI()
    u.totemNames = u.totemNames or {}
    return u.totemNames
end

-- A slot read plain: its name and its spell's (a guardian's differ) are totems.
function DT.Meet(name, sid)
    DT.Known()[name] = true
    local spell = sid and DT.SpellName(sid) -- raw-id: the spell the slot names
    if spell then DT.Known()[spell] = true end
end

function DT.PulseByName()
    local map = DT.pulseNames
    if map and next(map) then return map end
    map = {}
    for id, every in pairs(DT.PULSE_EVERY) do
        local nm = DT.SpellName(id)
        if nm then map[nm] = every end
    end
    DT.pulseNames = map
    return map
end

function DT.IsTotemName(name)
    if not name then return false end
    if DT.Known()[name] == true or DT.tracked[name] == true or DT.PulseByName()[name] ~= nil then return true end
    local bar = DT.BarSpellNames()
    return bar ~= nil and bar[name] == true
end

-- The totem spells the client lists for its elements (Forever's totem bar
-- flyouts), by name so every rank counts; nil where it has no such list.
function DT.BarSpellNames()
    if type(GetMultiCastTotemSpells) ~= "function" then return nil end
    local out = {}
    for slot = 1, DT.SLOTS do
        local list = { GetMultiCastTotemSpells(slot) }
        for i = 1, #list do
            local nm = DT.SpellName(list[i]) -- raw-id: the client's own totem list
            if nm then out[nm] = true end
        end
    end
    return out
end



function DT.Shadow(slot)
    local w = DT.shadow[slot]
    local D = NS.DriverCooldown
    if not w and D and D.MakeShadow then
        w = D.MakeShadow()
        DT.shadow[slot] = w
    end
    return w
end

-- The duration object is the one totem read that stays usable in combat.
function DT.Active(slot)
    local w = DT.Shadow(slot)
    if not w then return false end
    local dur = GetTotemDuration and GetTotemDuration(slot)
    NS.Shadows.Feed(w, dur, slot, "totem")
    return NS.Shadows.Shown(w)
end

-- The slot's totem name and spell ID when the game lets them be read, false
-- for a plain empty slot, nil when the answer is secret. A guardian's name is
-- not its spell's, so its spell ID is what a spell is matched by.
function DT.ReadSlot(slot)
    if not GetTotemInfo then return nil end
    local have, name, _, _, _, _, sid = GetTotemInfo(slot)
    if issecretvalue and (issecretvalue(have) or issecretvalue(name)) then return nil end
    if have ~= true or type(name) ~= "string" or name == "" then return false end
    if issecretvalue and issecretvalue(sid) then sid = nil end
    return name, (type(sid) == "number" and sid > 0) and sid or nil
end

-- A totem's time, per spell name and per cast spell, learned from a plain
-- read out of combat (DT.LenFor).
function DT.Durations()
    local u = Store.UI()
    u.totemDurs = u.totemDurs or {}
    return u.totemDurs
end

function DT.Duration(name)
    local d = name and DT.Durations()[name]
    return (type(d) == "number" and d > 0) and d or nil
end

function DT.Learn(name, slot, castId)
    if not (name and GetTotemInfo) then return end
    local _, _, _, len = GetTotemInfo(slot)
    if type(len) == "number" and not (issecretvalue and issecretvalue(len)) and len > 0 then
        DT.Durations()[name] = len
        -- per cast spell too: ranks of one name can last differently
        if type(castId) == "number" then DT.Durations()["#" .. castId] = len end
    end
end

-- Forever's totem lengths per spell, from the client's data (Summon Hawk's
-- comes from the server only, as a summon reads it), for a totem whose first
-- summon is in combat with nothing learned yet. What a summon reads wins.
DT.SEED_LEN = {
    [2484] = 45, [3599] = 30, [5394] = 300, [5675] = 300, [5730] = 15, [6363] = 35, [6364] = 40,
    [6365] = 45, [6375] = 300, [6377] = 300, [6390] = 15, [6391] = 15, [6392] = 15, [6495] = 300,
    [8071] = 300, [8075] = 300, [8143] = 300, [8154] = 300, [8155] = 300, [8160] = 300, [8161] = 300,
    [8166] = 300, [8170] = 300, [8177] = 45, [8181] = 300, [8184] = 300, [8190] = 20, [8227] = 300,
    [8249] = 300, [8262] = 30, [8264] = 20, [8376] = 30, [8512] = 300, [8835] = 300, [10406] = 300,
    [10407] = 300, [10408] = 300, [10427] = 15, [10428] = 15, [10437] = 50, [10438] = 55,
    [10442] = 300, [10462] = 300, [10463] = 300, [10478] = 300, [10479] = 300, [10495] = 300,
    [10496] = 300, [10497] = 300, [10526] = 300, [10537] = 300, [10538] = 300, [10585] = 20,
    [10586] = 20, [10587] = 20, [10595] = 300, [10600] = 300, [10601] = 300, [10613] = 300,
    [10614] = 300, [10627] = 300, [12506] = 60, [15038] = 35, [15107] = 300, [15111] = 300,
    [15112] = 300, [15786] = 45, [15787] = 5, [15867] = 35, [16190] = 13, [16387] = 300, [17354] = 13,
    [17359] = 13, [18975] = 60, [22047] = 30, [23419] = 5, [23420] = 60, [23422] = 60, [23423] = 90,
    [23726] = 20, [24262] = 240, [24854] = 24, [25000] = 3, [25359] = 300, [25361] = 300, [27621] = 90,
    [27623] = 5, [28294] = 60, [78156] = 300, [78159] = 300, [79429] = 300, [79431] = 300,
    [414791] = 30, [425874] = 10, [425876] = 10, [436391] = 10, [446339] = 60, [467511] = 20,
    [1213480] = 45, [1293241] = 18, [1293525] = 18, [1302352] = 20, [1325256] = 13,
}

-- The length of a totem your cast put down: learned for that spell, else the
-- seed for that rank, else learned for its name; nil when none is known.
function DT.LenFor(castId)
    if type(castId) ~= "number" then return nil end
    local d = DT.Durations()["#" .. castId]
    if type(d) == "number" and d > 0 then return d end
    d = NS.IsForever and DT.SEED_LEN[castId]
    if d then return d end
    return DT.Duration(DT.SpellName(castId)) -- raw-id: the cast the game reported, its name is the learned key
end

-- A summon that lands after its cast lights its slot later than the short
-- default, so its casts wait longer with nothing picked: Forever's Summon
-- Hawk flies in for a second, retail's Force of Nature takes up to a third.
DT.SPELL_WAIT = NS.IsForever and { [1293241] = 1.5, [1293525] = 1.5 } or { [205636] = 0.5 }
function DT.DefaultWait(name)
    local map, left = DT.waitNames, DT.waitLeft
    if not map then
        map, left = {}, {}
        for id in pairs(DT.SPELL_WAIT) do left[id] = true end
        DT.waitNames, DT.waitLeft = map, left
    end
    -- a name not loaded yet is asked again until the client has it
    for id in pairs(left) do
        local nm = DT.SpellName(id) -- raw-id: the table's own spell
        if nm then
            map[nm] = math.max(map[nm] or 0, DT.SPELL_WAIT[id])
            left[id] = nil
        end
    end
    return math.max(DT.PAIR_WINDOW, (name and map[name]) or 0)
end

-- How long a cast of this spell waits for its slot: the longest wait an icon
-- or bar following it picks, else the short default. rec: one more record
-- counted (the one being edited, loaded or not).
function DT.Window(name, rec)
    local hand
    local function Hand(r)
        local d = r and r.driver
        local w = d and tonumber(d.slotWait)
        if w and w > 0 and d.spellID and DT.SpellName(Store.RecordSpellID(d)) == name then
            hand = math.max(hand or 0, math.min(DT.WAIT_MAX, w))
        end
    end
    for _, r in pairs(DT.recs) do Hand(r) end
    Hand(rec)
    return math.max(DT.DefaultWait(name), hand or 0)
end

-- A spell the player set to wait for its slot is a summon by their word: it
-- never counts as lighting nothing.
function DT.NoteMiss(name)
    if DT.Window(name) > DT.PAIR_WINDOW then return end
    DT.missed[name] = (DT.missed[name] or 0) + 1
end

-- True for a cast that started a global cooldown (you pressed it), false for
-- one that did not (a buff's pulse, a proc), nil when the game does not say.
function DT.Pressed(id)
    if not GetSpellBaseCooldown then return nil end
    local _, gcd = GetSpellBaseCooldown(id) -- raw-id: the cast the game reports
    if type(gcd) ~= "number" or (issecretvalue and issecretvalue(gcd)) then return nil end
    return gcd > 0
end

-- A spell that does fill slots: seen in one, on the client's lists, or set by
-- the player to wait for its slot.
function DT.Sure(name)
    if DT.Known()[name] == true or DT.PulseByName()[name] ~= nil then return true end
    local bar = DT.BarSpellNames()
    return (bar ~= nil and bar[name] == true) or DT.Window(name) > DT.PAIR_WINDOW
end

-- Whether a cast may own a slot that lit then. An icon can follow a buff whose
-- spell summons nothing yet casts (Doom Winds pulses once a second), so until
-- its spell is known to fill slots, a cast you did not press owns only a slot
-- of its own moment, and any gives way to a press that landed closer.
DT.press = nil     -- your last pressed cast, whatever its spell
function DT.Fits(c, lit)
    if DT.Sure(c.name) then return true end
    local gap = math.abs(lit - c.at)
    if c.pressed == false and gap > DT.SAME_MOMENT then return false end
    local p = DT.press
    if not p or p.name == c.name then return true end
    local wait, near = DT.DefaultWait(p.name), math.abs(lit - p.at)
    if near > (wait > DT.PAIR_WINDOW and wait or DT.SAME_MOMENT) then return true end
    return near > gap or (near == gap and not (c.missed or DT.missed[c.name]))
end

-- A press landing just after a slot another cast took: that cast gives the
-- slot back when the press fits it better, and the slot waits for its own.
function DT.GiveBack()
    local any = false
    for slot = 1, DT.SLOTS do
        local s = DT.slot[slot]
        local b = s and s.paired
        if b and not DT.Fits(b.cast, b.at) then
            for h = 1, DT.SLOTS do
                local o = DT.slot[h]
                if o and o.burstId == b.cast.id then o.burstId = nil end
            end
            s.castId, s.pos, s.paired = nil, nil, nil
            if b.secret then
                s.name, s.id = nil, nil
                DT.pending[slot] = b.at
            else
                DT.waiting[slot] = b.at
            end
            DT.NoteMiss(b.cast.name)
            any = true
        end
    end
    return any
end

-- casts too old to pair any slot drop out
function DT.Prune(now)
    local q, i = DT.queue, 1
    while q[i] do
        if now - q[i].at > math.max(DT.Window(q[i].name), DT.PLAIN_MAX) then
            DT.NoteMiss(q[i].name)
            table.remove(q, i)
        else
            i = i + 1
        end
    end
end

-- The cast that put a lit slot down: the oldest one waiting within its
-- spell's wait (several quick casts each pair their own slot). A plain slot
-- out of combat also takes a cast up to PLAIN_MAX old: one of the spell it
-- names, else the oldest when every cast waiting is of one spell.
function DT.TakeCast(now, name, sid, slot)
    DT.Prune(now)
    local q = DT.queue
    -- a cast that gives way goes, however old, or it would take the burst's
    -- next slot (out of combat a plain slot takes a cast seconds old)
    local function Take(i)
        local c = table.remove(q, i)
        if DT.missed[c.name] then
            c.missed, DT.missed[c.name] = true, nil
        else
            for j = #q, 1, -1 do
                if DT.missed[q[j].name] then table.remove(q, j) end
            end
        end
        return c
    end
    -- a plain slot takes its own spell's cast first: one cast dropping several
    -- totems reports their casts in another order than their slots light
    if name ~= nil then
        for i, c in ipairs(q) do
            if ((sid ~= nil and Store.SpellMatch(c.id, sid)) or c.name == name) and now - c.at <= DT.PLAIN_MAX then
                return Take(i)
            end
        end
    end
    -- Forever: a slot is one element, readable while the slot is secret, so a
    -- cast of another element's totem never pairs it
    local function Away(c)
        local h = slot and DT.HomeSlot(c.name)
        return h ~= nil and h ~= slot
    end
    local function Waiting(evenMissed)
        for i, c in ipairs(q) do
            local age = now - c.at
            local same = name ~= nil and ((sid ~= nil and Store.SpellMatch(c.id, sid)) or c.name == name)
            if (evenMissed or not DT.missed[c.name]) and not Away(c) and DT.Fits(c, now)
                and (age <= DT.Window(c.name) or (same and age <= DT.PLAIN_MAX)) then
                return i
            end
        end
    end
    local i = Waiting(false) or Waiting(true)
    if i then return Take(i) end
    if name == nil then return nil end
    local first
    for k, c in ipairs(q) do
        if DT.Fits(c, now) then
            first = first or k
            if c.name ~= q[first].name then return nil end
        end
    end
    if not first or now - q[first].at > DT.PLAIN_MAX or Away(q[first]) then return nil end
    return Take(first)
end

-- Whether a cast owns a lit slot: a recast of the spell it holds, or on
-- Forever a totem that replaces the one standing there (its element's slot;
-- any slot while the client's lists do not name its element yet).
function DT.Owns(c, s, slot)
    if s.name ~= nil and c.name == s.name then return true end
    if not NS.IsForever then return false end
    local h = DT.HomeSlot(c.name)
    return h == nil or h == slot
end

-- The oldest waiting cast that owns a lit slot, taken; any other cast keeps
-- waiting for the slot it lights itself.
function DT.TakeOwn(now, s, slot)
    DT.Prune(now)
    for i, c in ipairs(DT.queue) do
        if DT.Owns(c, s, slot) and now - c.at <= DT.Window(c.name) then
            DT.missed[c.name] = nil
            return table.remove(DT.queue, i)
        end
    end
    return nil
end

-- Forever: the slot an element totem drops into, by spell name, from the
-- client's own totem bar lists (only element totems are listed, so a hawk or
-- any other summon has none). nil elsewhere.
DT.homes = {}
function DT.HomeSlot(name)
    if not (NS.IsForever and name) then return nil end
    local h = DT.homes[name]
    if h then return h end
    -- only a hit is kept: the lists can be empty before the bar loads
    if type(GetMultiCastTotemSpells) ~= "function" then return nil end
    for slot = 1, DT.SLOTS do
        local list = { GetMultiCastTotemSpells(slot) }
        for i = 1, #list do
            if DT.SpellName(list[i]) == name then -- raw-id: the client's own totem list
                DT.homes[name] = slot
                return slot
            end
        end
    end
    return nil
end


-- The spell a slot belongs to: the cast that put it down, else its own name.
local function SlotMatches(d, sid, want, s)
    return s ~= nil and (DT.IdMatch(d, sid, s.id) or DT.IdMatch(d, sid, s.castId) or s.name == want)
end

-- Which of an icon's listed spells a slot holds; nil for its first one.
function DT.ListedOn(d, slot)
    local s = DT.slot[slot]
    if not (s and d and type(d.spellIDs) == "table") then return nil end
    local sid = Store.RecordSpellID(d)
    if not sid or Store.SpellMatch(sid, s.castId) or Store.SpellMatch(sid, s.id) then return nil end
    for _, id in ipairs({ s.castId or false, s.id or false }) do
        for _, v in ipairs(d.spellIDs) do
            if v == id then return v end -- raw-id: the icon's own list, matched as DT.IdMatch does
        end
    end
    return nil
end

-- Several of one spell out at once, in the slots they fill now, lowest first:
-- [1] = the First's slot, [2] = the Second's... When a lower one ends, the one
-- above it becomes the First.
function DT.InUse(d, sid, want)
    local out = {}
    for slot = 1, DT.SLOTS do
        if SlotMatches(d, sid, want, DT.slot[slot]) then out[#out + 1] = slot end
    end
    return out
end

-- The same counted by the order they came out (driver.whichBy "order"): a
-- newly lit one takes the lowest free place, in the order they lit, and keeps
-- it until its slot empties (s.pos), so its timer never moves to another icon.
-- [place] = slot; a place may be free with a higher one held.
function DT.Places(d, sid, want)
    local held, fresh = {}, {}
    for slot = 1, DT.SLOTS do
        local s = DT.slot[slot]
        if SlotMatches(d, sid, want, s) then
            if s.pos and not held[s.pos] then
                held[s.pos] = slot
            else
                fresh[#fresh + 1] = slot
            end
        end
    end
    table.sort(fresh, function(a, b) return (DT.slot[a].litAt or 0) < (DT.slot[b].litAt or 0) end)
    for _, slot in ipairs(fresh) do
        local p = 1
        while held[p] do p = p + 1 end
        held[p] = slot
        DT.slot[slot].pos = p
    end
    return held
end

function DT.ByOrder(d) return d ~= nil and d.whichBy == "order" end

function DT.Changed()
    local D = NS.DriverCooldown
    if D and D.FeedTotems then Events.Coalesce("adcd_feedtotems", D.FeedTotems) end
    -- a spell icon showing its totem (Drivers\AD_DriverPhase.lua)
    local P = NS.DriverPhase
    if P and P.OnTotems then Events.Coalesce("adphase_totems", P.OnTotems) end
    -- a totem bar's time (Bars\AD_TotemBar.lua)
    local TB = NS.TotemBars
    if TB and TB.OnTotems then Events.Coalesce("adtotembar_all", TB.OnTotems) end
end

-- One cast lighting several fresh slots in one burst: the cast is the lowest
-- slot's, the one the game filled first (Call Dreadstalkers in slot 1, the
-- Charhound with them in slot 2, whose update can land first). A higher slot
-- that took the cast in the same burst gives it back and keeps only its own name.
-- Either way the other slots of the burst keep the cast as s.burstId, for an
-- icon set to Last summoned.
function DT.TakeBurst(slot, now)
    for h = slot + 1, DT.SLOTS do
        local s = DT.slot[h]
        local b = s and s.paired
        local home = b and DT.HomeSlot(b.cast.name)
        -- Forever: another element's totem keeps its own cast
        if b and now - b.at <= DT.SAME_BURST and (home == nil or home == slot) then
            s.castId, s.pos, s.paired, s.burstId = nil, nil, nil, b.cast.id
            if b.secret then s.name, s.id = nil, nil end
            DT.pending[h], DT.waiting[h] = nil, nil
            return b.cast
        end
    end
    return nil
end

-- a lower slot that took a cast in this burst: that cast
function DT.BurstSibling(slot, now)
    for l = 1, slot - 1 do
        local b = DT.slot[l] and DT.slot[l].paired
        if b and now - b.at <= DT.SAME_BURST then return b.cast end
    end
    return nil
end

-- What an icon picks when one cast puts down several (driver.multiSlot):
-- nil = First summoned, "last" = Last summoned.
function DT.Multi(d)
    if d and d.multiSlot == "last" then return "last" end
    return "first"
end

-- Follow the newest (driver.newest): of several of its spell out at once,
-- the one summoned last, as the Cooldown Manager's icon shows. An icon saved
-- with the retired Cooldown Manager sync follows it too.
function DT.Newest(d)
    if not d then return false end
    return d.newest == true or d.multiSlot == "cdm"
end

local function PlainNum(v)
    if type(v) == "number" and not (issecretvalue and issecretvalue(v)) then return v end
    return nil
end

-- Every slot from scratch, from plain reads where the game allows them.
function DT.ReadAll()
    for slot = 1, DT.SLOTS do
        local s = DT.slot[slot] or {}
        DT.slot[slot] = s
        if not DT.Active(slot) then
            s.name, s.id, s.castId, s.litAt, s.pos, s.moved, s.paired, s.burstId = nil, nil, nil, nil, nil, nil, nil, nil
            DT.pending[slot], DT.waiting[slot] = nil, nil
        else
            local name, sid = DT.ReadSlot(slot)
            if name then
                local _, _, start = GetTotemInfo(slot)
                local plain = not (issecretvalue and issecretvalue(start)) and type(start) == "number"
                -- the same totem (lit when the slot says) keeps the cast that put it
                -- down: named by that cast while secret, its own name can differ
                -- (a summon's: Feral Spirit's slot says Spirit Wolf)
                local same = plain and s.litAt ~= nil and math.abs(start - s.litAt) < DT.SAME_LIT
                if s.name ~= name and not same then s.castId, s.pos = nil, nil end
                s.name, s.id = name, sid
                DT.Meet(name, sid)
                DT.pending[slot] = nil
                if plain then s.litAt = start end
                -- summoned in combat: the first plain read teaches its length
                -- (only a first, so a later extension never re-teaches it)
                if plain and type(s.castId) == "number" and not DT.Durations()["#" .. s.castId] then
                    DT.Learn(DT.SpellName(s.castId), slot, s.castId) -- raw-id: the cast that put it down
                end
            end
            s.litAt = s.litAt or GetTime()
        end
    end
    -- A slot paired while secret can hold another lit slot's cast (one cast
    -- dropping several, lit in another order): once both read plain, the cast
    -- of a spell another slot names goes back to that slot's own spell.
    for slot = 1, DT.SLOTS do
        local s = DT.slot[slot]
        if s and s.id and s.castId and not Store.SpellMatch(s.castId, s.id) then
            for o = 1, DT.SLOTS do
                local t = DT.slot[o]
                if o ~= slot and t and t.id and Store.SpellMatch(s.castId, t.id) then
                    s.castId = s.id
                    break
                end
            end
        end
    end
    DT.Changed()
end

function DT.OnSlotUpdate(slot)
    slot = tonumber(slot)
    if not slot or slot < 1 or slot > DT.SLOTS then return end
    local now = GetTime()
    local s = DT.slot[slot] or {}
    DT.slot[slot] = s
    if not DT.Active(slot) then
        s.name, s.id, s.castId, s.litAt, s.pos, s.moved, s.paired, s.burstId = nil, nil, nil, nil, nil, nil, nil, nil
        DT.pending[slot], DT.waiting[slot], DT.refresh[slot] = nil, nil, nil
        DT.Changed()
        return
    end
    local name, sid = DT.ReadSlot(slot)
    if name then
        -- the same totem lit when the slot says: refreshed (an extension), kept whole
        local _, _, start, len = GetTotemInfo(slot)
        if s.name == name and s.litAt and PlainNum(start) and math.abs(start - s.litAt) < DT.SAME_LIT then
            -- no longer the length its cast gives: the game changed its time
            local own = s.castId and DT.LenFor(s.castId)
            if own and PlainNum(len) and math.abs(len - own) > 0.5 then s.moved = true end
            DT.Changed()
            return
        end
    elseif s.litAt then
        -- secret, already lit: it stays what it is. Only a cast that owns the
        -- slot restarts it (DT.TakeOwn); any other update is the game changing
        -- its time (an extension), which the feeds re-read from the slot
        local c = DT.TakeOwn(now, s, slot)
        if c then
            s.name, s.id, s.castId, s.litAt, s.pos = c.name, c.id, c.id, now, (c.name == s.name) and s.pos or nil
            s.moved, DT.refresh[slot] = nil, nil
        else
            -- the recast's cast event may land just after: it restarts the slot then
            s.moved, DT.refresh[slot] = true, now
        end
        DT.Changed()
        return
    end
    s.litAt, s.paired, s.burstId, s.moved = now, nil, nil, nil
    local c = DT.TakeCast(now, name, sid, slot)
    if not c then c = DT.TakeBurst(slot, now) end
    if c then
        s.paired = { cast = c, at = now, secret = not name }
    else
        local sib = DT.BurstSibling(slot, now)
        s.burstId = sib and sib.id or nil
    end
    if name then
        -- plain: its name and spell, and the cast that put it down (a
        -- guardian's slot need not carry the spell you cast), now or next;
        -- the gap and the totem's time are learned for combat
        if s.name ~= name then s.castId, s.pos = nil, nil end
        s.name, s.id = name, sid
        DT.Meet(name, sid)
        DT.pending[slot] = nil
        if c then
            s.castId = c.id
            DT.waiting[slot] = nil
            DT.Learn(c.name, slot, c.id)
        else
            -- a burst's other slot waits for no cast of its own
            DT.waiting[slot] = not s.burstId and now or nil
        end
    else
        -- secret: the cast that landed within its wait names it, or the next one does
        DT.waiting[slot] = nil
        if c then
            if s.name ~= c.name then s.pos = nil end
            s.name, s.id, s.castId = c.name, c.id, c.id
            DT.pending[slot] = nil
        else
            s.name, s.id, s.castId, s.pos = nil, nil, nil, nil
            DT.pending[slot] = not s.burstId and now or nil
        end
    end
    DT.Changed()
end

-- A cast landing after its slots lit (list: DT.pending, secret, or DT.waiting,
-- plain): the lowest slot within the wait takes it, the others of its burst
-- keep it as s.burstId. Marked paired, so a lower slot lighting later in the
-- same burst still takes it over (DT.TakeBurst). Returns true when one took it.
function DT.LateCast(list, now, c, secret)
    local low, lit
    for slot, t in pairs(list) do
        if now - t > DT.PAIR_WINDOW then
            list[slot] = nil
        elseif (not low or slot < low) and DT.Fits(c, t) then
            low, lit = slot, t
        end
    end
    if not low then return false end
    -- Forever: the cast goes to its element's slot, or waits for it to light
    local home = DT.HomeSlot(c.name)
    if home then
        if not list[home] then return false end
        low, lit = home, list[home]
    end
    for slot, t in pairs(list) do
        if not home and slot ~= low and math.abs(t - lit) <= DT.SAME_BURST then
            list[slot] = nil
            local o = DT.slot[slot]
            if o then o.burstId = c.id end
        end
    end
    list[low] = nil
    local s = DT.slot[low]
    if s then
        if secret then s.name, s.id = c.name, c.id end
        s.castId = c.id
        s.paired, s.burstId = { cast = c, at = lit, secret = secret }, nil
    end
    return true
end

-- A recast landing after the lit slot it refreshed updated (in combat, where
-- the slot reads secret): that slot restarts from its update. Only a slot the
-- cast owns (DT.Owns), so another spell's cast never restarts it.
function DT.LateRefresh(now, c)
    local best, bestAt
    for slot, t in pairs(DT.refresh) do
        local s = DT.slot[slot]
        if now - t > DT.PAIR_WINDOW or not (s and s.litAt) then
            DT.refresh[slot] = nil
        elseif DT.Owns(c, s, slot) and (not bestAt or t > bestAt) then
            best, bestAt = slot, t
        end
    end
    if not best then return false end
    DT.refresh[best] = nil
    local s = DT.slot[best]
    if s.name ~= c.name then s.pos = nil end
    s.name, s.id, s.castId, s.litAt, s.moved = c.name, c.id, c.id, bestAt, nil
    return true
end

-- Only casts of known totems pair, so an unrelated spell landing in the same
-- half second can never name a slot.
function DT.OnCast(spellID)
    local name = DT.SpellName(spellID) -- raw-id: the cast the game reports
    local now = GetTime()
    DT.Prune(now)
    if not name then return end
    local c = { name = name, id = spellID, at = now, pressed = DT.Pressed(spellID) }
    if c.pressed then
        DT.press = c
        if DT.GiveBack() then DT.Changed() end
    end
    if not DT.IsTotemName(name) then return end
    if DT.LateCast(DT.pending, now, c, true) or DT.LateCast(DT.waiting, now, c, false)
        or DT.LateRefresh(now, c) then
        DT.missed[name] = nil
        DT.Changed()
        return
    end
    local q = DT.queue
    q[#q + 1] = c
    while #q > DT.QUEUE_MAX do table.remove(q, 1) end
end

-- A duration object running from the cast, kept on holder (one per icon or bar).
function DT.CastDuration(holder, at, len)
    if not (C_DurationUtil and C_DurationUtil.CreateDuration) then return nil end
    holder._adCastDur = holder._adCastDur or C_DurationUtil.CreateDuration()
    holder._adCastDur:SetTimeFromStart(at, len)
    return holder._adCastDur
end

-- A slot's spell (its own, or the cast that put it down) against the icon's:
-- the icon's spell in any form, or one it lists (the Cooldown Manager's
-- linked spells, which it matches a slot by too).
function DT.IdMatch(d, sid, id)
    if not id then return false end
    if Store.SpellMatch(sid, id) then return true end
    if type(d.spellIDs) == "table" then
        for _, v in ipairs(d.spellIDs) do
            if v == id then return true end -- raw-id: the Cooldown Manager's own list, matched as it matches
        end
    end
    return false
end

-- Which one of its spell a spell-tracked icon shows (driver.which: 1 = the
-- First, 2 = the Second...), or nil for any: two hawks out at once take one
-- icon each. Counted by the slots in use (the lowest first), or with
-- driver.whichBy "order" by the order they came out (DT.Places).
function DT.Which(d)
    local w = tonumber(d and d.which)
    if w and w >= 1 and w <= DT.WHICH_MAX then return math.floor(w) end
    return nil
end

-- How many of an Any icon's totems are out now (two hawks: 2), from our own
-- slot table, so plain in combat; nil for a First / Second pick or a fixed
-- slot, which show one totem each.
function DT.Count(rec)
    local d = rec and rec.driver
    if not (d and d.spellID) or DT.Which(d) then return nil end
    local sid = Store.RecordSpellID(d)
    local want = sid and DT.SpellName(sid)
    if not want then return nil end
    return #DT.InUse(d, sid, want)
end

-- The slot an icon shows: a spell-tracked icon follows its totem into
-- whichever slot holds it (with a Which pick, the slot of that rank among the
-- ones in use; nil while it is not down), else its own slot.
function DT.SlotFor(rec)
    local d = (rec and rec.driver) or {}
    -- the totem the icon's spell drops now (an override drops its own)
    local sid = d.spellID and Store.RecordSpellID(d)
    local want = sid and DT.SpellName(sid)
    if not want then return d.slot or 1, false end
    local which = DT.Which(d)
    if which then
        if DT.ByOrder(d) then return DT.Places(d, sid, want)[which], true end
        return DT.InUse(d, sid, want)[which], true
    end
    local multi, newest = DT.Multi(d), DT.Newest(d)
    local best, bestAt
    for slot = 1, DT.SLOTS do
        -- its spell first, as the Cooldown Manager matches; else its name
        if SlotMatches(d, sid, want, DT.slot[slot]) then
            local pick = slot
            if multi == "last" then
                -- Last summoned: the highest slot the same cast lit
                local cast = DT.slot[slot].castId
                for h = slot + 1, DT.SLOTS do
                    local s = DT.slot[h]
                    if cast and s and s.burstId == cast then pick = h end
                end
            end
            if not newest then return pick, true end
            -- Newest: the one lit last of every one out
            local at = DT.slot[slot].litAt or 0
            if not bestAt or at > bestAt then best, bestAt = pick, at end
        end
    end
    return best, true
end

function DT.Track(rec)
    local d = rec.driver or {}
    local nm = d.spellID and DT.SpellName(Store.RecordSpellID(d))
    if nm then DT.tracked[nm] = true end
end

-- The totem bar (Forever's shaman bar): each element's slot holds the totem
-- picked in its flyout, the one the bar drops. An icon following it
-- (driver.bar, its element in driver.slot) shows that totem while the slot
-- is empty, and a click or a key can drop it (Drivers\AD_TotemButton.lua).

function DT.IsBar(rec)
    return rec ~= nil and rec.kind == "totem" and type(rec.driver) == "table" and rec.driver.bar == true
end

-- Only Forever's client has one.
function DT.HasBar()
    return C_ActionBar ~= nil and C_ActionBar.GetMultiCastBarIndex ~= nil and MultiCastActionBarFrame ~= nil
end

-- The action slot of an element on the bar's current page: Blizzard's
-- totem bar button math (SecureActionButtonMixin:CalculateAction).
function DT.BarAction(slot)
    if not (slot and DT.HasBar()) then return nil end
    local idx = C_ActionBar.GetMultiCastBarIndex()
    if type(idx) ~= "number" or (issecretvalue and issecretvalue(idx)) or idx < 1 then return nil end
    local page = MultiCastActionBarFrame.currentPage
    if type(page) ~= "number" or page < 1 then page = 1 end
    return (idx - 1) * (NUM_ACTIONBAR_BUTTONS or 12) + (page - 1) * (NUM_MULTI_CAST_BUTTONS_PER_PAGE or 4) + slot
end

-- The totem the bar drops for an element: its spell ID, art and action slot,
-- or nil while the slot holds none.
function DT.BarPick(slot)
    local action = DT.BarAction(slot)
    if not (action and GetActionInfo) then return nil end
    local kind, id = GetActionInfo(action)
    if issecretvalue and (issecretvalue(kind) or issecretvalue(id)) then return nil end
    if kind ~= "spell" or type(id) ~= "number" then return nil end
    local tex = GetActionTexture and GetActionTexture(action)
    if issecretvalue and issecretvalue(tex) then tex = nil end
    return id, tex, action
end

-- What an icon following the bar shows while its slot is empty: the bar's
-- pick (spell ID, art). nil for any other icon, or while a totem is down.
function DT.BarShows(rec)
    if not DT.IsBar(rec) then return nil end
    local slot = rec.driver.slot or 1
    if DT.Active(slot) then return nil end
    return DT.BarPick(slot)
end

-- A new pick, a page change or a new bar: the icons re-art, the buttons re-aim.
function DT.BarChanged()
    DT.Changed()
    if NS.TotemButton then NS.TotemButton.SyncAll() end
end

-- The bar's own events, only while an icon follows it; a page change reaches
-- no event, so its function is hooked once.
function DT.ArmBar()
    if DT.barLive then return end
    DT.barLive = true
    Events.On("UPDATE_MULTI_CAST_ACTIONBAR", "adtotembar", DT.BarChanged)
    Events.On("ACTIONBAR_SLOT_CHANGED", "adtotembar", function(_, action)
        local idx = C_ActionBar and C_ActionBar.GetMultiCastBarIndex and C_ActionBar.GetMultiCastBarIndex()
        if type(action) ~= "number" or type(idx) ~= "number" then return end
        if issecretvalue and (issecretvalue(action) or issecretvalue(idx)) then return end
        local first = (idx - 1) * (NUM_ACTIONBAR_BUTTONS or 12) + 1
        if action >= first and action < first + (NUM_ACTIONBAR_BUTTONS or 12) then DT.BarChanged() end
    end)
    if not DT.pageHooked and type(ChangeMultiCastActionPage) == "function" then
        DT.pageHooked = true
        hooksecurefunc("ChangeMultiCastActionPage", function()
            if DT.barLive then DT.BarChanged() end
        end)
    end
end

function DT.DisarmBar()
    for _, r in pairs(DT.recs) do
        if DT.IsBar(r) then return end
    end
    if not DT.barLive then return end
    DT.barLive = false
    Events.Off("UPDATE_MULTI_CAST_ACTIONBAR", "adtotembar")
    Events.Off("ACTIONBAR_SLOT_CHANGED", "adtotembar")
end

function DT.Attach(rec)
    DT.recs[rec.id] = rec
    DT.Track(rec)
    if DT.IsBar(rec) and DT.HasBar() then DT.ArmBar() else DT.DisarmBar() end
    if DT.live then return end
    DT.live = true
    Events.On("PLAYER_TOTEM_UPDATE", "adtotem", function(_, slot) DT.OnSlotUpdate(slot) end)
    Events.On("UNIT_SPELLCAST_SUCCEEDED", "adtotem", function(_, unit, _, spellID)
        if unit == "player" then DT.OnCast(spellID) end
    end, { "player" })
    Events.On("PLAYER_REGEN_ENABLED", "adtotem", DT.ReadAll)
    -- a totem already down as combat starts switches to its cast's timer
    Events.On("PLAYER_REGEN_DISABLED", "adtotem", DT.Changed)
    Events.On("PLAYER_ENTERING_WORLD", "adtotem", DT.ReadAll)
    DT.ReadAll()
end

function DT.Detach(id, f)
    DT.recs[id] = nil
    if f then DT.StopPulse(f) end
    DT.DisarmBar()
    if next(DT.recs) or not DT.live then return end
    DT.live = false
    Events.Off("PLAYER_TOTEM_UPDATE", "adtotem")
    Events.Off("UNIT_SPELLCAST_SUCCEEDED", "adtotem")
    Events.Off("PLAYER_REGEN_ENABLED", "adtotem")
    Events.Off("PLAYER_REGEN_DISABLED", "adtotem")
    Events.Off("PLAYER_ENTERING_WORLD", "adtotem")
    wipe(DT.tracked)
    wipe(DT.queue)
    DT.press = nil
end

-- Pulse bar

-- Seconds between pulses for this icon: its own setting, else the totem's.
function DT.PulseEvery(rec, slot)
    local manual = tonumber(Store.Resolve(rec, "pulse", "pulseInterval"))
    if manual and manual > 0 then return manual end
    local d = rec.driver or {}
    local name = (d.spellID and DT.SpellName(Store.RecordSpellID(d)))
        or (slot and DT.slot[slot] and DT.slot[slot].name)
    return name and DT.PulseByName()[name]
end

function DT.StopPulse(f)
    f._adPulseToken = (f._adPulseToken or 0) + 1
    if f._adPulse then f._adPulse:Hide() end
end

function DT.PulseBar(f)
    local b = f._adPulse
    if b then return b end
    b = CreateFrame("StatusBar", nil, f)
    b:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    b:SetMinMaxValues(0, 1)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0, 0, 0, 0.55)
    b:Hide()
    f._adPulse = b
    return b
end

-- One timer per bar per pulse, alive only while the bar shows: the widget
-- draws the fill, so nothing runs per frame.
function DT.RunPulse(f, litAt, every)
    local b = f._adPulse
    if not (b and b:IsShown()) then return end
    local now = GetTime()
    local k = math.max(0, math.floor((now - litAt) / every))
    local last = litAt + k * every
    local K = NS.Bars and NS.Bars.Kit
    local fed = false
    if C_DurationUtil and C_DurationUtil.CreateDuration and K and K.FeedStatusBarTimer then
        b._adDur = b._adDur or C_DurationUtil.CreateDuration()
        b._adDur:SetTimeFromStart(last, every)
        fed = K.FeedStatusBarTimer(b, b._adDur, false, false)
    end
    if not fed then b:SetValue(math.min(1, (now - last) / every)) end
    local token = (f._adPulseToken or 0) + 1
    f._adPulseToken = token
    C_Timer.After(math.max(0.05, last + every - now + 0.01), function()
        if f._adPulseToken ~= token then return end
        DT.RunPulse(f, litAt, every)
    end)
end

function DT.Pulse(f, rec, slot, active)
    if not (f and rec) then return end
    local R = function(k) return Store.Resolve(rec, "pulse", k) end
    local s = slot and DT.slot[slot]
    local every = active and R("pulseShow") == true and DT.PulseEvery(rec, slot)
    if not (every and s and s.litAt) then
        DT.StopPulse(f)
        return
    end
    local b = DT.PulseBar(f)
    local px = (NS.AT and NS.AT.Px and NS.AT.Px(f)) or 1
    local h = math.max(2, math.floor((tonumber(R("pulseHeight")) or 3) + 0.5)) * px
    b:ClearAllPoints()
    b:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 0, 0)
    b:SetHeight(h)
    local c = R("pulseColor") or { 1, 0.82, 0.2, 1 }
    b:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
    if f.cooldown then b:SetFrameLevel(f.cooldown:GetFrameLevel() + 1) end
    b:Show()
    DT.RunPulse(f, s.litAt, every)
end
