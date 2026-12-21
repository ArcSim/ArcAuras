-- AD_Special_VoidShield: the Discipline Void Shield tracker, a 4-card deck of Penance casts holding 1 Master the Darkness proc (the next Power Word: Shield turns into Void Shield).
-- Registers "voidshield" on the Special hub; every Penance cast draws, a stack already up or not; Mind Blast's own stack (the talent's 4th rank) never touches the deck.
-- A proc is the buff's SPELL_UPDATE_COOLDOWN in the Penance's client frame, or Power Word: Shield turning into Void Shield across it; nothing here reads an aura.
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("Special_VoidShield") or C_Timer   -- /arcperf times what they run
if NS.IsForever == true then return end
local SP = NS.Special
if not SP then return end
local Tr = SP.Tr

local PENANCE_ID = 47540
local MIND_BLAST_ID = 8092
local PWS_ID = 17
local VOID_SHIELD_ID = 1253593
local BUFF_ID = 1253591
-- the apex node: rank 1 gives Penance its chance, rank 4 gives every Mind Blast a stack
local NODE_ID = 110410
local MB_RANKS = 4
local DISC_SPEC = 256
local VS_ICON = 7514191
local DECK_SIZE = 4
local DECK_PROCS = 1
-- same-frame identity: the next frame is 16 ms away, the timer resolves in it
local WINDOW = 0.005
local RING = 16
local MARK_MAX = 40
-- a Penance per global cooldown keeps one window open at a time: four is headroom
local POOL = 4

local drawn = 0
local deckProcs = 0
local deckNumber = 1
local violations = 0
-- a card of this deck may hold the proc unseen: a Mind Blast landed in its frame
local maybe = false
local wanted = false
local armed = false
local epoch = 0
local lastMBAt = -1
-- the buff's updates only: detection never needs another id
local ringAt, ringN = {}, 0
-- the checks run only while listening (session only): every spell update in a
-- Penance's frame, what each signal saw, and which ids ride a frame that turned
local listening, heard = false, false
local diagAt, diagId, diagN = {}, {}, 0
local stats = { casts = 0, byUpdate = 0, byTurn = 0, both = 0, mbFrames = 0, unsure = 0,
    updates = 0, fight = 0, ms = 0, slow = 0 }
local marks = { pos = 0, neg = 0, ids = {}, n = 0 }
-- combat as the regen events tell it, kept only while listening
local fighting, fightAt = false, nil
-- open Penance windows reused in place, so a cast makes no table or closure
local wins = {}
for i = 1, POOL do wins[i] = { t = 0, pre = false, mb = false, epoch = 0 } end
local wHead, wOpen, wSkip = 1, 0, 0

local function Ranks()
    local ni = SP.NodeInfo(NODE_ID)
    if not ni then return nil end
    return tonumber(ni.activeRank) or tonumber(ni.ranksPurchased) or 0
end

local function Talented()
    local r = Ranks()
    return r ~= nil and r > 0
end

-- unknown ranks read as forcing, so a shared frame stays unsure rather than credited
local function MBForces()
    local r = Ranks()
    return r == nil or r >= MB_RANKS
end

local function IsDisc()
    return SP.SpecID() == DISC_SPEC
end

local function Gate()
    return IsDisc() and Talented()
end

local function OverrideUp()
    local CS = C_Spell
    local o = CS and CS.GetOverrideSpell and SP.SpellID(CS.GetOverrideSpell(PWS_ID)) -- raw-id: the tracker's own fixed spell
    return o == VOID_SHIELD_ID
end

-- test mode only: what this file's handlers cost, for the tester's paste
local function Took(t0)
    local d = debugprofilestop() - t0
    stats.ms = stats.ms + d
    if d > stats.slow then stats.slow = d end
end

-- combat seconds count while listening and armed, the span the updates are counted in
local function Clock()
    local on = listening and armed and fighting
    if on and not fightAt then
        fightAt = GetTime()
    elseif fightAt and not on then
        stats.fight = stats.fight + GetTime() - fightAt
        fightAt = nil
    end
end

local function OnRegenOff()
    fighting = true
    Clock()
end

local function OnRegenOn()
    fighting = false
    Clock()
end

-- the buff's updates while armed, newest over oldest: a Penance's frame may carry
-- one before or after the cast event
local function TakeSUC(sid)
    local id = SP.SpellID(sid)
    if not id then return end
    if id == BUFF_ID then
        ringN = ringN % RING + 1
        ringAt[ringN] = GetTime()
    end
    if listening then
        diagN = diagN % RING + 1
        diagAt[diagN], diagId[diagN] = GetTime(), id
    end
end

local function OnSUC(sid)
    if not armed then return end
    if not listening then return TakeSUC(sid) end
    local t0 = debugprofilestop()
    if fighting then stats.updates = stats.updates + 1 end
    TakeSUC(sid)
    Took(t0)
end

local function CountIn(t)
    local n = 0
    for i = 1, RING do
        if ringAt[i] == t then n = n + 1 end
    end
    return n
end

-- an id met earlier in the same frame was counted there; a scan, so no table per Penance
local function SeenBefore(i, t, id)
    for j = 1, i - 1 do
        if diagAt[j] == t and diagId[j] == id then return true end
    end
    return false
end

local function Learn(t, hit)
    if hit then marks.pos = marks.pos + 1 else marks.neg = marks.neg + 1 end
    for i = 1, RING do
        local id = diagId[i]
        if diagAt[i] == t and id and not SeenBefore(i, t, id) then
            local m = marks.ids[id]
            if not m and marks.n < MARK_MAX then
                m = { pos = 0, neg = 0 }
                marks.ids[id] = m
                marks.n = marks.n + 1
            end
            if m then
                if hit then m.pos = m.pos + 1 else m.neg = m.neg + 1 end
            end
        end
    end
end

-- a deck that closes with no proc seen keeps it when an unsure card was in it
local function CloseDeck()
    if deckProcs == 0 and maybe then
        deckProcs = DECK_PROCS
    elseif deckProcs ~= DECK_PROCS then
        violations = violations + 1
    end
    deckProcs = 0
    maybe = false
    deckNumber = deckNumber + 1
end

local function Draw(hit, unsure)
    local edge = false
    if hit then
        if deckProcs < DECK_PROCS then
            deckProcs = deckProcs + 1
            edge = true
        else
            violations = violations + 1
        end
    elseif unsure and deckProcs < DECK_PROCS then
        maybe = true
    end
    drawn = drawn + 1
    if drawn % DECK_SIZE == 0 then CloseDeck() end
    if edge then SP.Proc("voidshield") end
    SP.Update("voidshield")
end

-- the checks' tally of one resolved Penance
local function Note(w, n, turned, forced, unsure)
    if forced then
        stats.mbFrames = stats.mbFrames + 1
        if unsure then stats.unsure = stats.unsure + 1 end
        return
    end
    if n >= 1 then stats.byUpdate = stats.byUpdate + 1 end
    if turned then stats.byTurn = stats.byTurn + 1 end
    if n >= 1 and turned then stats.both = stats.both + 1 end
    -- the turn labels a frame that started with no stack up, independent of any spell update
    if not w.pre then Learn(w.t, turned) end
end

local function Resolve(w)
    if w.epoch ~= epoch then return end
    local n = CountIn(w.t)
    local post = OverrideUp()
    local turned = (not w.pre) and post
    local hit, unsure
    -- a queued cast shares the frame: Mind Blast's event may come after the Penance's
    w.mb = w.mb or lastMBAt == w.t
    local forced = w.mb and MBForces()
    if forced then
        hit = n >= 2
        unsure = not hit and (n == 1 or turned)
    else
        hit = n >= 1 or turned
    end
    if listening then Note(w, n, turned, forced, unsure) end
    Draw(hit, unsure)
end

-- every timer runs this one function: windows close in the order they opened;
-- the slot is freed first, so an error further on never wedges the pool
local function NextWindow()
    if wSkip > 0 then
        wSkip = wSkip - 1
        return
    end
    if wOpen == 0 then return end
    local w = wins[wHead]
    wHead = wHead % POOL + 1
    wOpen = wOpen - 1
    Resolve(w)
end

local function ResolveNext()
    if not listening then return NextWindow() end
    local t0 = debugprofilestop()
    NextWindow()
    Took(t0)
end

local function CastBody(unit, spellArg)
    if SP.Plain(unit) ~= "player" then return end
    local id = SP.SpellID(spellArg)
    if id == MIND_BLAST_ID then
        lastMBAt = GetTime()
        return
    end
    if id ~= PENANCE_ID then return end
    if listening then stats.casts = stats.casts + 1 end
    local t = GetTime()
    -- a full pool takes more Penances than slots in one frame: the oldest resolves now, its timer skips
    if wOpen == POOL then
        local old = wins[wHead]
        wHead = wHead % POOL + 1
        wOpen = wOpen - 1
        wSkip = wSkip + 1
        Resolve(old)
    end
    local w = wins[(wHead + wOpen - 1) % POOL + 1]
    w.t, w.pre, w.mb, w.epoch = t, OverrideUp(), lastMBAt == t, epoch
    wOpen = wOpen + 1
    C_Timer.After(WINDOW, ResolveNext)
end

local function OnCast(unit, _, spellArg)
    if not armed then return end
    if not listening then return CastBody(unit, spellArg) end
    local t0 = debugprofilestop()
    CastBody(unit, spellArg)
    Took(t0)
end

local function Arm(on)
    if on == armed then return end
    armed = on
    if on then
        SP.Listen("UNIT_SPELLCAST_SUCCEEDED", "voidshield", OnCast)
        SP.Listen("SPELL_UPDATE_COOLDOWN", "voidshield", OnSUC)
    else
        SP.Unlisten("UNIT_SPELLCAST_SUCCEEDED", "voidshield")
        SP.Unlisten("SPELL_UPDATE_COOLDOWN", "voidshield")
    end
    if listening then Clock() end
end

-- the talent API is not ready on a zone change: leave the state alone then
local function Sync()
    if not wanted then return end
    if not SP.ConfigID() then return end
    Arm(Gate())
    SP.Update("voidshield")
end

local function Start()
    wanted = true
end

-- nothing reads the deck any more: it stops drawing, a window already open runs out
local function Stop()
    wanted = false
    Arm(false)
end

local function Read()
    local pos = drawn % DECK_SIZE
    local left = DECK_SIZE - pos
    local chance
    if deckProcs >= DECK_PROCS then
        chance = 0
    elseif maybe then
        -- the unsure card is one more place the proc may already have been
        chance = 100 / (left + 1)
    else
        chance = SP.DeckChance(DECK_SIZE, DECK_PROCS, pos, deckProcs, 1)
    end
    return {
        pos = pos, size = DECK_SIZE, left = left, drawn = pos,
        procs = deckProcs, max = DECK_PROCS, procsLeft = DECK_PROCS - deckProcs,
        chance = chance, viol = violations, deck = deckNumber,
    }
end

local function Reset()
    drawn, deckProcs, deckNumber, violations = 0, 0, 1, 0
    maybe = false
    epoch = epoch + 1
    SP.Update("voidshield")
end

local function Save()
    if drawn == 0 and deckProcs == 0 and violations == 0 then return nil end
    return { drawn = drawn, procs = deckProcs, deck = deckNumber, viol = violations, maybe = maybe or nil }
end

local function Load(t)
    if type(t) ~= "table" then return end
    drawn = tonumber(t.drawn) or 0
    deckProcs = tonumber(t.procs) or 0
    deckNumber = tonumber(t.deck) or 1
    violations = tonumber(t.viol) or 0
    maybe = t.maybe == true
end

local function Status()
    if not IsDisc() then return Tr("needs Discipline") end
    return Talented() and Tr("tracking") or Tr("not talented")
end

-- /arcauras listen voidshield: a start clears the last run, a stop keeps it for the report
local function Listen(on)
    on = on == true
    if on == listening then return end
    listening = on
    if not on then
        -- a fight still running lands in the report the stop keeps
        Clock()
        SP.Unlisten("PLAYER_REGEN_DISABLED", "voidshield")
        SP.Unlisten("PLAYER_REGEN_ENABLED", "voidshield")
        return
    end
    heard = true
    for k in pairs(stats) do stats[k] = 0 end
    marks.pos, marks.neg, marks.ids, marks.n = 0, 0, {}, 0
    for i = 1, RING do diagAt[i], diagId[i] = nil, nil end
    diagN = 0
    fighting, fightAt = InCombatLockdown() == true, nil
    SP.Listen("PLAYER_REGEN_DISABLED", "voidshield", OnRegenOff)
    SP.Listen("PLAYER_REGEN_ENABLED", "voidshield", OnRegenOn)
    Clock()
end

local function Listening()
    return listening
end

-- for /arcauras special and the why report, built only when asked: what each signal
-- saw and what the checks cost, then every spell update met in a Penance's frame,
-- ranked by how well it follows the turn
local function Diag()
    if not listening and not heard then
        return { "voidshield diag: checks off, type /arcauras listen voidshield to start them" }
    end
    local out = {}
    local fight = stats.fight + (fightAt and (GetTime() - fightAt) or 0)
    out[#out + 1] = string.format(
        "voidshield diag: %d Penances, procs by the buff's update %d, by the turn %d, both %d, Mind Blast frames %d (unsure %d), %s",
        stats.casts, stats.byUpdate, stats.byTurn, stats.both, stats.mbFrames, stats.unsure,
        listening and "listening" or "stopped listening")
    out[#out + 1] = string.format(
        "voidshield diag, cost: %d spell updates in %.0f s of combat (%.1f a second), %.2f ms in our code (slowest call %.3f ms)",
        stats.updates, fight, fight > 0 and stats.updates / fight or 0, stats.ms, stats.slow)
    local list = {}
    for id, m in pairs(marks.ids) do
        local a = marks.pos > 0 and m.pos / marks.pos or 0
        local b = marks.neg > 0 and m.neg / marks.neg or 0
        list[#list + 1] = { id = id, m = m, score = a - b }
    end
    table.sort(list, function(x, y)
        if x.score ~= y.score then return x.score > y.score end
        return x.id < y.id
    end)
    out[#out + 1] = string.format("voidshield diag, frames with no stack up: %d turned, %d did not", marks.pos, marks.neg)
    for i = 1, math.min(#list, 6) do
        local e = list[i]
        out[#out + 1] = string.format("  spell %d: in %d of %d turned, %d of %d not", e.id, e.m.pos, marks.pos,
            e.m.neg, marks.neg)
    end
    return out
end

SP.Register({
    id = "voidshield", name = "Void Shield", class = "PRIEST", specs = { DISC_SPEC },
    icon = VS_ICON, size = DECK_SIZE, procs = DECK_PROCS,
    isTimer = false, bar = true, sound = false, chanceSpend = false, chanceForecast = false, chanceText = true,
    viol = true,
    words = { pos = "Deck position", procs = "Proc count" },
    tokens = SP.DECK_TOKENS,
    labels = { "{procsLeft}", "{chance}", "{viol}" },
    stack = "{left}",
    talentGate = { node = NODE_ID },
    -- the login pass too: the talent API may not answer when the record attaches
    syncEvents = { TRAIT_CONFIG_UPDATED = true, PLAYER_TALENT_UPDATE = true, ACTIVE_COMBAT_CONFIG_CHANGED = true,
        ACTIVE_TALENT_GROUP_CHANGED = true, PLAYER_SPECIALIZATION_CHANGED = true, PLAYER_LOGIN = true },
    Gate = Gate, Talented = Talented, Read = Read, Start = Start, Stop = Stop, Sync = Sync, Reset = Reset,
    Save = Save, Load = Load, Status = Status, Diag = Diag, Listen = Listen, Listening = Listening,
})
