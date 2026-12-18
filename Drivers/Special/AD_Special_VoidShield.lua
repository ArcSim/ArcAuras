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
local ringAt, ringId, ringN = {}, {}, 0
-- what each signal saw, and which spell updates ride in a Penance's frame
local stats = { casts = 0, byUpdate = 0, byTurn = 0, both = 0, mbFrames = 0, unsure = 0 }
local marks = { pos = 0, neg = 0, ids = {}, n = 0 }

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

-- every spell update while armed, newest over oldest: a Penance's frame may carry
-- the buff's update before or after the cast event
local function OnSUC(sid)
    if not armed then return end
    local id = SP.SpellID(sid)
    if not id then return end
    ringN = ringN % RING + 1
    ringAt[ringN], ringId[ringN] = GetTime(), id
end

local function CountIn(t, id)
    local n = 0
    for i = 1, RING do
        if ringAt[i] == t and ringId[i] == id then n = n + 1 end
    end
    return n
end

local function Learn(t, hit)
    if hit then marks.pos = marks.pos + 1 else marks.neg = marks.neg + 1 end
    local seen = {}
    for i = 1, RING do
        local id = ringId[i]
        if ringAt[i] == t and id and not seen[id] then
            seen[id] = true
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

local function Resolve(w)
    if w.epoch ~= epoch then return end
    local n = CountIn(w.t, BUFF_ID)
    local post = OverrideUp()
    local turned = (not w.pre) and post
    local hit, unsure
    -- a queued cast shares the frame: Mind Blast's event may come after the Penance's
    w.mb = w.mb or lastMBAt == w.t
    if w.mb and MBForces() then
        stats.mbFrames = stats.mbFrames + 1
        hit = n >= 2
        unsure = not hit and (n == 1 or turned)
        if unsure then stats.unsure = stats.unsure + 1 end
    else
        hit = n >= 1 or turned
        if n >= 1 then stats.byUpdate = stats.byUpdate + 1 end
        if turned then stats.byTurn = stats.byTurn + 1 end
        if n >= 1 and turned then stats.both = stats.both + 1 end
        -- the turn labels a frame that started with no stack up, independent of any spell update
        if not w.pre then Learn(w.t, turned) end
    end
    Draw(hit, unsure)
end

local function OnCast(unit, _, spellArg)
    if not armed then return end
    if SP.Plain(unit) ~= "player" then return end
    local id = SP.SpellID(spellArg)
    if id == MIND_BLAST_ID then
        lastMBAt = GetTime()
        return
    end
    if id ~= PENANCE_ID then return end
    stats.casts = stats.casts + 1
    local t = GetTime()
    local w = { t = t, pre = OverrideUp(), mb = lastMBAt == t, epoch = epoch }
    C_Timer.After(WINDOW, function() Resolve(w) end)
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

-- for /arcauras special and the why report: what each signal saw, then every
-- spell update met in a Penance's frame, ranked by how well it follows the turn
local function Diag()
    local out = {}
    out[#out + 1] = string.format(
        "voidshield diag: %d Penances, procs by the buff's update %d, by the turn %d, both %d, Mind Blast frames %d (unsure %d)",
        stats.casts, stats.byUpdate, stats.byTurn, stats.both, stats.mbFrames, stats.unsure)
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
    Save = Save, Load = Load, Status = Status, Diag = Diag,
})
