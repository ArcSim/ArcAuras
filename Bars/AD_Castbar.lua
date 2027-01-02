-- Castbars (barKind "cast") for the player, target and focus, plugged into the
-- bars runtime through Bars.RegisterKind and Bars.Kit. A target's or focus's
-- cast is secret in combat: its duration object only feeds SetTimerDuration and
-- SetFormattedText, and "cannot be interrupted" only the *FromBoolean setters.
-- A cast of yours the game starts with no START event (Forever's Multi-Shot)
-- is drawn from its press, UNIT_SPELLCAST_SENT, for the spell's cast time.

-- Like Blizzard's bar, a cast is what UnitCastingInfo / UnitChannelInfo name:
-- one the game hands no duration object for runs from its plain times, and an
-- empowered cast fills up to its hold with a mark where each stage is reached.

local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("Castbar") or C_Timer   -- /arcperf times what they run
local CreateFrame = NS.Perf and NS.Perf.Frames("Castbar") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Bars = NS.Bars
local K = Bars and Bars.Kit
if not (Bars and K and Bars.RegisterKind) then return end
local R = K.R

local CB = {}
NS.Castbars = CB
CB.KEY = "adbarscast"
CB.UNITS = { player = true, target = true, focus = true }
CB.SHIELD_ATLAS = "ui-castingbar-shield"
CB.SHIELD_FILE = "Interface\\CastingBar\\UI-CastingBar-Small-Shield"
-- The edit-mode sample: a name per unit and a spell for its icon.
CB.SAMPLE_NAMES = { player = "Your casts", target = "Target's casts", focus = "Focus's casts" }
CB.SAMPLE_SPELL = 133            -- Fireball
CB.PV_SPELLS = { 133, 116, 5143 } -- Fireball, Frostbolt, Arcane Missiles
CB.PV_LATENCY = 0.08             -- latency zone as a fraction of the bar
-- Seconds between ticks for the channels slower than one tick a second.
-- Rank 1 IDs; other ranks match by spell name.
CB.TICK_SLOW = {
    [1120] = 3,    -- Drain Soul
    [5740] = 2,    -- Rain of Fire
    [740] = 2,     -- Tranquility
    [12051] = 2,   -- Evocation
    [20577] = 2,   -- Cannibalize
}
-- Longer channels (Mind Control, Eagle Eye, fishing) have no ticks to mark.
CB.TICK_MAX_LEN = 15
CB.SAMPLE_TICKS = { 0.2, 0.4, 0.6, 0.8 }   -- the edit-mode sample: a five-tick channel
CB.EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP" }
-- Your castbars also hear the press and how it went, for casts drawn from it.
CB.PLAYER_EVENTS = { "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED_QUIET" }
-- A START answers a press after the round trip, so a press waits that long
-- (the connection's delay) before it is drawn; the bounds in seconds.
CB.SENT_SETTLE = 0.05
CB.SENT_SETTLE_MAX = 0.25
-- a press queued behind a cast of yours still counts this long after it
CB.SENT_QUEUED = 1
-- a cast drawn from its press ends this long past its time if nothing ends it
CB.SENT_GRACE = 1
-- the edit-mode sample's cast: 3 s long, 1.2 s left, read the way a cast's
-- duration object is
CB.SAMPLE_LEN = 3
CB.STILL = {
    GetRemainingDuration = function() return 1.2 end,
    GetRemainingPercent = function() return 0.4 end,
    GetElapsedDuration = function() return 1.8 end,
    GetTotalDuration = function() return 3 end,
    EvaluateRemainingDuration = function(_, curve) return curve:Evaluate(1.2) end,
    EvaluateRemainingPercent = function(_, curve) return curve:Evaluate(0.4) end,
}
CB.QUEUE_COLOR = { 0.35, 0.85, 1, 1 }
-- An empowered cast's stage colors in stage order; a stage past the last
-- wears the last.
CB.STAGE_COLOR_KEYS = { { "fill", "castStageColor1" }, { "fill", "castStageColor2" }, { "fill", "castStageColor3" },
    { "fill", "castStageColor4" }, { "fill", "castStageColor5" }, { "fill", "castStageColor6" },
    { "fill", "castStageColor7" }, { "fill", "castStageColor8" } }
CB.STAGE_MASK = "Interface\\Buttons\\WHITE8X8"
-- The events CastingBarMixin:SetUnit registers on the player castbar;
-- registered again to undo hiding it.
CB.BLIZZ_EVENTS = { "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED" }

function CB.Unit(e)
    local d = e.rec.driver
    local u = d and d.unit
    return CB.UNITS[u] and u or "player"
end

-- A name typed in the Text block replaces the spell's name.
function CB.CustomName(rec)
    local v = R(rec, "text", "nameText")
    return type(v) == "string" and v ~= ""
end

-- A plain value, or nil when it is secret.
function CB.Plain(v)
    if v == nil or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

function CB.Vertical(rec)
    return (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
end

-- Whether what shows now empties the fill: channels do and casts fill it, or
-- the other way round (Fill direction). An empowered cast runs like a cast.
function CB.Drains(e)
    return (e.castChannel == true) ~= (R(e.rec, "fill", "castFill") == "drain")
end

-- Whether the unit casts, channels or empowers now: a duration object or a
-- name, each only nil-tested (either may be secret).
function CB.CastingNow(u)
    if UnitCastingDuration and UnitCastingDuration(u) ~= nil then return true end
    if UnitChannelDuration and UnitChannelDuration(u) ~= nil then return true end
    if UnitEmpoweredChannelDuration and UnitEmpoweredChannelDuration(u, true) ~= nil then return true end
    if UnitCastingInfo and UnitCastingInfo(u) ~= nil then return true end
    return UnitChannelInfo ~= nil and UnitChannelInfo(u) ~= nil
end

function CB.StillCasting(e)
    return CB.CastingNow(e.castUnit or CB.Unit(e))
end

-- A duration object from plain start / end times in ms (plus extra ms), or
-- nil when any reads secret.
function CB.Built(sMs, eMs, extraMs)
    sMs, eMs, extraMs = CB.Plain(sMs), CB.Plain(eMs), CB.Plain(extraMs or 0)
    if type(sMs) ~= "number" or type(eMs) ~= "number" or type(extraMs) ~= "number" or eMs <= sMs then
        return nil
    end
    return CB.FakeDuration(sMs / 1000, (eMs - sMs + math.max(0, extraMs)) / 1000)
end

-- Where an empowered cast reaches each of its n stages, as fractions of the
-- whole cast with its hold at the top, where Blizzard's bar puts its pips:
-- the game's stage shares added up, else the stage times. Nil without stages
-- or when a value reads secret.
function CB.StageFracs(unit, n)
    if type(n) ~= "number" or n < 1 then return nil end
    local pc = UnitEmpoweredStagePercentages and CB.Plain(UnitEmpoweredStagePercentages(unit, true))
    local out = type(pc) == "table" and CB.StageMarks(pc, n, #pc) or nil
    if out or not (GetUnitEmpowerStageDuration and GetUnitEmpowerHoldAtMaxTime) then return out end
    local parts = {}
    for i = 1, n do parts[i] = GetUnitEmpowerStageDuration(unit, i - 1) end
    parts[n + 1] = GetUnitEmpowerHoldAtMaxTime(unit)
    return CB.StageMarks(parts, n, n + 1)
end

-- parts[1..count] = the stages' shares or times, the hold last; the marks
-- stand where the first n end, over the sum of all. -1 is the game's "no time".
function CB.StageMarks(parts, n, count)
    if count < n then return nil end
    local total = 0
    for i = 1, count do
        local v = CB.Plain(parts[i])
        if type(v) ~= "number" or v < 0 then return nil end
        total = total + v
    end
    if total <= 0 then return nil end
    local out, sum = {}, 0
    for i = 1, n do
        sum = sum + parts[i]
        local f = sum / total
        if f > 0.0005 and f < 0.9995 then out[#out + 1] = f end
    end
    return #out > 0 and out or nil
end

-- What the unit casts now. A channel or an empowered cast first, then a cast,
-- as Blizzard's bar reads them: the game's duration object, else, for one
-- UnitChannelInfo / UnitCastingInfo names, one built from its plain times.
-- Returns kind ("cast", "channel" or "empower"), the duration object and
-- whether it was built.
function CB.Read(unit)
    local cn, sMs, eMs, emp, stages
    if UnitChannelInfo then
        local _
        cn, _, _, sMs, eMs, _, _, _, emp, stages = UnitChannelInfo(unit)
    end
    if CB.Plain(emp) == true then
        -- the hold at the top counts only when there are stages
        stages = CB.Plain(stages)
        local d = UnitEmpoweredChannelDuration and UnitEmpoweredChannelDuration(unit, true)
        if d then return "empower", d, false end
        local hold = 0
        if type(stages) == "number" and stages > 0 then
            hold = GetUnitEmpowerHoldAtMaxTime and GetUnitEmpowerHoldAtMaxTime(unit)
        end
        d = CB.Built(sMs, eMs, hold)
        if d then return "empower", d, true end
        d = UnitChannelDuration and UnitChannelDuration(unit)
        if d then return "empower", d, false end
        return nil
    end
    local d = UnitChannelDuration and UnitChannelDuration(unit)
    if d then return "channel", d, false end
    if cn ~= nil then
        d = CB.Built(sMs, eMs)
        if d then return "channel", d, true end
    end
    d = UnitCastingDuration and UnitCastingDuration(unit)
    if d then return "cast", d, false end
    if UnitCastingInfo then
        local n, _, _, s, en = UnitCastingInfo(unit)
        if n ~= nil then
            d = CB.Built(s, en)
            if d then return "cast", d, true end
        end
    end
    return nil
end

-- Widgets, built once per entry
function CB.Build(e)
    local shell = e.shell
    if not e.castTick then
        -- Drives the time text; its OnUpdate is set only while a cast shows.
        e.castTick = CreateFrame("Frame", nil, shell)
    end
    if not e.castSpark then
        local sp = shell.overlay:CreateTexture(nil, "OVERLAY", nil, 2)
        sp:SetTexture(K.WHITE)
        sp:SetBlendMode("ADD")
        sp:Hide()
        e.castSpark = sp
    end
    if not e.castLat then
        -- Over the fill's far end, under the texts.
        local lt = shell.overlay:CreateTexture(nil, "ARTWORK", nil, 3)
        lt:SetTexture(K.WHITE)
        lt:Hide()
        e.castLat = lt
    end
    if not e.castQueue then
        -- the spell queue tick, over the latency zone, under the texts
        local qt = shell.overlay:CreateTexture(nil, "ARTWORK", nil, 4)
        qt:Hide()
        e.castQueue = qt
    end
    if not e.castShield then
        local sh = shell.overlay:CreateTexture(nil, "OVERLAY", nil, 3)
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(CB.SHIELD_ATLAS) then
            sh:SetAtlas(CB.SHIELD_ATLAS)
        else
            sh:SetTexture(CB.SHIELD_FILE)
        end
        sh:Hide()
        e.castShield = sh
    end
    if not e.castFade then
        local ag = shell:CreateAnimationGroup()
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(0)
        a:SetDuration(0.3)
        ag.alpha = a
        ag:SetScript("OnFinished", function(self)
            if e.castGen == self.gen and not e.castOn then CB.Rest(e) end
        end)
        e.castFade = ag
    end
end

-- Styling from settings
function CB.PlaceSpark(e)
    local rec, shell, sp = e.rec, e.shell, e.castSpark
    if not sp then return end
    local c = R(rec, "cast", "sparkColor") or { 1, 1, 1, 0.9 }
    sp:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    local w = K.Px(shell) * (R(rec, "cast", "sparkWidth") or 3)
    local rev = R(rec, "fill", "reverseFill") == true
    -- The fill texture's leading edge moves with the timer, so the spark follows
    -- it without per-frame Lua.
    local ft = shell.fillTex or shell.fill:GetStatusBarTexture()
    sp:ClearAllPoints()
    if CB.Vertical(rec) then
        local edge = rev and "BOTTOM" or "TOP"
        sp:SetPoint("LEFT", ft, edge .. "LEFT", 0, 0)
        sp:SetPoint("RIGHT", ft, edge .. "RIGHT", 0, 0)
        sp:SetHeight(w)
    else
        local edge = rev and "LEFT" or "RIGHT"
        sp:SetPoint("TOP", ft, "TOP" .. edge, 0, 0)
        sp:SetPoint("BOTTOM", ft, "BOTTOM" .. edge, 0, 0)
        sp:SetWidth(w)
    end
end

-- On the icon when it shows, else at the bar's start. Size 0 = from the bar's
-- thickness.
function CB.PlaceShield(e)
    local sh, shell = e.castShield, e.shell
    if not sh then return end
    local H = K.R(e.rec, "size", "height") or 20
    local W = K.R(e.rec, "size", "width") or 220
    local s = K.R(e.rec, "icon", "iconShieldSize") or 0
    if s <= 0 then s = math.max(12, math.min(H, W) * 1.6) end
    sh:ClearAllPoints()
    sh:SetSize(s, s)
    local icon = e.iconF
    if icon and icon:IsShown() then
        sh:SetPoint("CENTER", icon, "CENTER", 0, 0)
    elseif CB.Vertical(e.rec) then
        sh:SetPoint("CENTER", shell, "BOTTOM", 0, 0)
    else
        sh:SetPoint("CENTER", shell, "LEFT", 0, 0)
    end
end

function CB.Style(e)
    e.castUnit = CB.Unit(e)
    CB.PlaceSpark(e)
    CB.PlaceShield(e)
    local c = R(e.rec, "cast", "latencyColor") or { 1, 0.25, 0.2, 0.55 }
    if e.castLat then e.castLat:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
end

-- Painting a cast

-- The fill colors of a cast bar in its Effects order: [name] = place, 1 on top.
function CB.FxRanks(rec)
    local F, names = NS.Store.CAST_FX, {}
    if R(rec, "fill", "castLockOn") == true then names[1] = F.lock end
    local XT = NS.ExtTriggers
    if XT and XT.Takes(rec) then
        for _, k in ipairs(XT.Order(rec)) do names[#names + 1] = XT.Key(k) end
    end
    if R(rec, "fill", "castKickOn") == true then names[#names + 1] = F.kick end
    if R(rec, "fill", "castImpOn") == true then names[#names + 1] = F.important end
    if R(rec, "fill", "castStageColors") == true then names[#names + 1] = F.stages end
    if CB.TimeFill(rec) then names[#names + 1] = F.time end
    if R(rec, "fill", "castChannelOn") == true then names[#names + 1] = F.channel end
    local out = {}
    for i, n in ipairs(NS.Store.CastFxSeq(rec, names)) do out[n] = i end
    return out
end

-- Is this color under another that holds on this cast: true when it is, then
-- the can't-interrupt and the important flag, maybe secret, each when its
-- color sits over this one.
function CB.Under(e, name)
    local o = e.castOver
    local at = o and o.rank[name]
    if not at then return false end
    if (o.channel and o.channel < at) or (o.kick and o.kick < at) or (o.stages and o.stages < at) then return true end
    local lock, imp
    if o.lock and o.lock < at then lock = e.castNotInt end
    if o.important and o.important < at then imp = e.castImp end
    return false, lock, imp
end

-- What the fill itself wears on this cast, for the looks drawn over it; the
-- bar's triggers follow at once when nothing else repaints them.
function CB.SetOver(e, o, now)
    local had = e.castOver ~= nil
    e.castOver = o
    if now and had and Bars.Triggers then Bars.Triggers.Visible(e) end
end

-- The not-interruptible and important flags can be secret, so their colours
-- are picked C-side: the upper one by SetVertexColorFromBoolean, one under it
-- by the color it hands over when the upper does not hold.
function CB.Paint(e)
    local rec, shell = e.rec, e.shell
    local stages = R(rec, "fill", "castStageColors") == true
    -- a spell's own color wins over the channel and can't-interrupt colors
    local suf = e.castLook
    if suf and R(rec, "cast", "castSpellColorOn" .. suf) == true then
        local c = R(rec, "cast", "castSpellColor" .. suf) or { 1, 0.82, 0.2, 1 }
        shell.fill:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
        CB.SetOver(e, stages and { rank = CB.FxRanks(rec) } or nil)
        return
    end
    local tex, F = shell.fillTex, NS.Store.CAST_FX
    local flags = tex and tex.SetVertexColorFromBoolean and CreateColor
    local channel = e.castChannel and R(rec, "fill", "castChannelOn") == true
    local kick = e.castKick == true and R(rec, "fill", "castKickOn") == true
    local lock = flags and e.castNotInt ~= nil and R(rec, "fill", "castLockOn") == true
        and R(rec, "fill", "castLockFill") ~= false
    local imp = flags and e.castImp ~= nil and R(rec, "fill", "castImpOn") == true
        and R(rec, "fill", "castImpFill") ~= false
    local over, plain
    if channel or kick or lock or imp or stages then
        local rank = CB.FxRanks(rec)
        over = { rank = rank }
        -- the upper plain color hides whatever is under it
        plain = (channel and kick and (rank[F.kick] < rank[F.channel] and F.kick or F.channel))
            or (kick and F.kick) or (channel and F.channel) or nil
        if plain and lock and rank[plain] < rank[F.lock] then lock = nil end
        if plain and imp and rank[plain] < rank[F.important] then imp = nil end
        over.channel = channel and rank[F.channel] or nil
        over.kick = kick and rank[F.kick] or nil
        over.lock = lock and rank[F.lock] or nil
        over.important = imp and rank[F.important] or nil
    end
    CB.SetOver(e, over)
    local r, g, b, a = K.BarColorOf(rec)
    if plain then
        local c = plain == F.kick and (R(rec, "fill", "castKickColor") or { 0.55, 0.55, 0.55, 1 })
            or R(rec, "fill", "castChannelColor") or { 0.36, 0.85, 0.46, 1 }
        r, g, b, a = c[1], c[2], c[3], c[4] or 1
    end
    if not (lock or imp) then
        shell.fill:SetStatusBarColor(r, g, b, a)
        return
    end
    local lc = lock and (R(rec, "fill", "castLockColor") or { 0.62, 0.64, 0.68, 1 })
    local ic = imp and (R(rec, "fill", "castImpColor") or { 1, 0.3, 0.3, 1 })
    local c1 = lc and CreateColor(lc[1], lc[2], lc[3], lc[4] or 1)
    local c2 = ic and CreateColor(ic[1], ic[2], ic[3], ic[4] or 1)
    local rest = CreateColor(r, g, b, a)
    local pick = C_CurveUtil and C_CurveUtil.EvaluateColorFromBoolean
    if not c2 then
        tex:SetVertexColorFromBoolean(e.castNotInt, c1, rest)
    elseif not c1 then
        tex:SetVertexColorFromBoolean(e.castImp, c2, rest)
    elseif over.lock < over.important then
        tex:SetVertexColorFromBoolean(e.castNotInt, c1, pick and pick(e.castImp, c2, rest) or rest)
    else
        tex:SetVertexColorFromBoolean(e.castImp, c2, pick and pick(e.castNotInt, c1, rest) or rest)
    end
end

-- What a cast wears changed while it runs (your interrupt went on cooldown or
-- came back): the fill, the stage colors and the bar's triggers follow.
function CB.Repaint(e)
    if not e.castOn then return end
    CB.Paint(e)
    CB.StageSegs(e, e.castStageFracs)
    CB.TimeSync(e)
    if Bars.Triggers then Bars.Triggers.Visible(e) end
end

-- The shield and lockHide read the same, possibly secret, flag.
function CB.LockLook(e)
    local rec, ni, sh = e.rec, e.castNotInt, e.castShield
    if sh then
        if e.castOn and ni ~= nil and R(rec, "icon", "iconShield") == true then
            CB.PlaceShield(e)
            sh:Show()
            if sh.SetAlphaFromBoolean then sh:SetAlphaFromBoolean(ni, 1, 0) end
        else
            sh:Hide()
        end
    end
    CB.Unseen(e)
end

-- Hides a cast the player asked not to see, by flags that may be secret: from
-- its start through its hold and fade. Skipped in edit mode so a bar being
-- placed stays visible. Through the kit, which keeps the flags for what hangs
-- off UIParent for this bar.
function CB.Unseen(e)
    local rec, gate, show = e.rec, nil, nil
    if (e.castOn or e.castHold) and not (K.IsEditMode() and not e.isPreview) then
        if e.castNotInt ~= nil and R(rec, "cast", "lockHide") == true then gate = e.castNotInt end
        if e.castImp ~= nil and R(rec, "cast", "importantOnly") == true then show = e.castImp end
    end
    K.ShellAlpha(e, gate, show)
end

-- LayoutTicks honours e.ticksOff when it lays the marks out again. An
-- empowered cast's stage dividers show whatever the ticks do.
function CB.TicksFor(e)
    e.ticksOff = (not CB.PerTick(e) and R(e.rec, "ticks", "tickChannelOnly") == true
        and not e.castChannel and not CB.StageMarksOn(e) and CB.SpellTicks(e) == nil) or nil
    local ticks = e.shell.ticks
    for i = 1, e.tickCount or 0 do
        if ticks[i] then ticks[i]:SetShown(not e.ticksOff) end
    end
end

-- One mark per channel tick

-- Player castbars only: a target's or focus's channel spell and length are
-- secret in combat.
function CB.PerTick(e)
    return R(e.rec, "ticks", "ticksShow") == true and R(e.rec, "ticks", "tickMode") == "pertick"
        and (e.castUnit or CB.Unit(e)) == "player"
end

-- The name table is kept only once every rank 1 name resolves.
function CB.TickEvery(spellID)
    local byName = CB.tickByName
    if not byName then
        byName = {}
        local all = true
        for id, every in pairs(CB.TICK_SLOW) do
            local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
            if n then byName[n] = every else all = false end
        end
        if all then CB.tickByName = byName end
    end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID) -- raw-id: the cast the game reports
    return (name and byName[name]) or CB.TICK_SLOW[spellID] or 1
end

-- Takes a plain spell ID and length in seconds. Tick k lands where the fill's
-- edge is as it goes off: 1 - k * every / len, or that far in on a channel that
-- fills.
function CB.ChannelTicks(spellID, len, fills)
    if not (spellID and len and len > 0 and len <= CB.TICK_MAX_LEN) then return nil end
    local every = CB.TickEvery(spellID)
    local out, k = {}, 1
    while k * every < len - 0.05 and #out < 30 do
        local at = k * every / len
        out[#out + 1] = fills and at or 1 - at
        k = k + 1
    end
    return #out > 0 and out or nil
end

-- Returned as the extra fractions TickFractions adds; the mode itself adds none.
function CB.TickUnit(e)
    if not CB.PerTick(e) then return nil, false end
    return nil, false, e.castTickFracs
end

-- Whether an empowered cast's stage dividers stand on the bar now.
function CB.StageMarksOn(e)
    return e.castStageFracs ~= nil and R(e.rec, "ticks", "castStageMarks") == true
end

-- The stage marks as places from the fill's start. A cast that drains meets its
-- first stage at the far end: turned around, and then their count too.
function CB.StagePlaces(e, fracs)
    if not CB.Drains(e) then return fracs end
    local out, n = {}, #fracs
    for i = 1, n do out[i] = 1 - fracs[n + 1 - i] end
    return out, n
end

-- The castbar's marks: an empowered cast's stage dividers whatever the Ticks
-- block says, as Blizzard's bar always shows its pips, each in its stage's
-- color if asked; else the block's own.
function CB.TickFractions(e)
    if not CB.StageMarksOn(e) then
        -- a spell's own ticks stand in for the bar's (false: none at all)
        local own = CB.SpellTicks(e)
        if own ~= nil then return own or nil end
        return Bars.TickFractions(e.rec, CB.TickUnit(e))
    end
    local fr, turned = CB.StagePlaces(e, e.castStageFracs)
    if R(e.rec, "ticks", "castStageMarkColors") ~= true then return fr end
    local cols = {}
    for i = 1, #fr do cols[i] = CB.StageColor(e.rec, turned and turned + 1 - i or i) end
    return fr, nil, cols
end

-- Per Spell: one of your spells wearing its own look on this castbar
-- (rec.cast castSpell<k>), picked as the cast starts. Returns the slot's
-- field suffix ("" for spell 1), or nil when no switched-on slot lists it.
function CB.SpellLook(rec, sid)
    local S = NS.Schema
    if not (sid and S and S.PlayerCast and S.PlayerCast(rec)) then return nil end
    local n = math.min(R(rec, "cast", "castSpellCount") or 1, S.CAST_SPELL_SLOTS or 1)
    for k = 1, n do
        local suf = (k > 1) and tostring(k) or ""
        local id = tonumber(R(rec, "cast", "castSpellID" .. suf))
        if R(rec, "cast", "castSpell" .. suf) == true and id and id > 0
            and NS.Store.SpellMatch(id, sid) then
            return suf
        end
    end
    return nil
end

-- The cast's spell look's ticks: a list of fractions, false for none, nil
-- for the bar's own.
function CB.SpellTicks(e)
    local suf = e.castLook
    if not suf then return nil end
    local rec = e.rec
    local mode = R(rec, "cast", "castSpellTicks" .. suf)
    if mode == "even" then
        local n = math.floor(tonumber(R(rec, "cast", "castSpellTickCount" .. suf)) or 0)
        if n < 2 then return false end
        local out = {}
        for i = 1, n - 1 do out[i] = i / n end
        return out
    elseif mode == "custom" then
        local out = {}
        for _, v in ipairs(NS.Schema.TickValues(R(rec, "cast", "castSpellTickPos" .. suf))) do
            if v > 0 and v < 100 then out[#out + 1] = v / 100 end
        end
        table.sort(out)
        return #out > 0 and out or false
    end
    return nil
end

-- The fill's texture: the cast's spell look's, else the bar's own. Swapped
-- as the style pass does it (a new texture object, its sampling, the sheen).
function CB.SpellTex(e)
    local rec, shell = e.rec, e.shell
    if NS.Schema.BarRing(rec) or not shell.fill then return end
    local key = e.castLook and R(rec, "cast", "castSpellTex" .. e.castLook)
    if type(key) ~= "string" or key == "" then key = R(rec, "fill", "texture") end
    local path = K.ResolveBarTexture(key)
    if e.texApplied == path then return end
    e.texApplied = path
    shell.fill:SetStatusBarTexture(path)
    local t = shell.fill:GetStatusBarTexture()
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    shell.fillTex = t
    if shell.sheen then
        shell.sheen:ClearAllPoints()
        shell.sheen:SetAllPoints(t)
        if K.ApplySheen then K.ApplySheen(shell.sheen, rec, path) end
    end
end

function CB.StageColor(rec, i)
    local keys = CB.STAGE_COLOR_KEYS
    local k = keys[math.min(math.max(i, 1), #keys)]
    return R(rec, k[1], k[2]) or { 1, 1, 1, 1 }
end

-- One stage's stretch, a to b physical pixels from the fill's origin (b nil:
-- on to the far end), its texture sampled where the whole bar's would be.
function CB.PlaceSeg(t, fill, a, b, len, vertical, rev, rot)
    t:ClearAllPoints()
    local fa, fb = a / len, (b or len) / len
    if not vertical then
        if rev then
            t:SetPoint("TOPRIGHT", fill, "TOPRIGHT", -a, 0)
            if b then t:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT", -b, 0)
            else t:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0) end
            t:SetTexCoord(1 - fb, 1 - fa, 0, 1)
        else
            t:SetPoint("TOPLEFT", fill, "TOPLEFT", a, 0)
            if b then t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT", b, 0)
            else t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0) end
            t:SetTexCoord(fa, fb, 0, 1)
        end
        return
    end
    -- t0 / t1: the stretch's top and bottom as shares of the bar from its top
    local t0, t1
    if rev then
        t:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, -a)
        if b then t:SetPoint("BOTTOMRIGHT", fill, "TOPRIGHT", 0, -b)
        else t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0) end
        t0, t1 = fa, fb
    else
        t:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, a)
        if b then t:SetPoint("TOPRIGHT", fill, "BOTTOMRIGHT", 0, b)
        else t:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0) end
        t0, t1 = 1 - fb, 1 - fa
    end
    if rot then t:SetTexCoord(t0, 1, t1, 1, t0, 0, t1, 0) else t:SetTexCoord(0, 1, t0, t1) end
end

-- A frame over the fill for colors laid on it, kept as e[key], cut to the
-- fill's reach by a mask on the fill texture, so the engine moves the cut with
-- no Lua per frame, a target's secret timer too.
function CB.FillHost(e, key, rung)
    local host, shell = e[key], e.shell
    local fill = shell.fill
    if not host then
        host = CreateFrame("Frame", nil, shell)
        host:EnableMouse(false)
        host.mask = host:CreateMaskTexture()
        host.mask:SetTexture(CB.STAGE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
        host.tex = {}
        e[key] = host
    end
    host:SetFrameLevel(fill:GetFrameLevel() + rung)
    host:ClearAllPoints()
    host:SetAllPoints(fill)
    -- a texture swap hands the fill a new texture object
    local ft = shell.fillTex or fill:GetStatusBarTexture()
    if host.maskOf ~= ft then
        host.maskOf = ft
        host.mask:ClearAllPoints()
        host.mask:SetPoint("TOPLEFT", ft, "TOPLEFT", 0, 0)
        host.mask:SetPoint("BOTTOMRIGHT", ft, "BOTTOMRIGHT", 0, 0)
    end
    return host
end

-- the i'th texture of such a frame
function CB.HostTex(host, i)
    local t = host.tex[i]
    if not t then
        t = host:CreateTexture(nil, "ARTWORK")
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        t:AddMaskTexture(host.mask)
        host.tex[i] = t
    end
    return t
end

-- Each stage of an empowered cast in its own color: the bar's texture over
-- the stage's stretch. fracs = the stage marks (nil hides them); each edge on a
-- whole pixel where the dividers stand.
function CB.StageSegs(e, fracs)
    local rec, shell = e.rec, e.shell
    e.castSegFracs = fracs
    local host = e.castSegHost
    local fill = shell.fill
    local len = 0
    local o, stages = e.castOver, NS.Store.CAST_FX.stages
    if o then o.stages = nil end
    -- under a plain color they stay away, under can't be interrupted or important they go by its flag
    local under, gate, imp = CB.Under(e, stages)
    if fracs and not under and R(rec, "fill", "castStageColors") == true and not Bars.RectHidden(fill) then
        len = (CB.Vertical(rec) and fill:GetHeight() or fill:GetWidth()) or 0
    end
    if len <= 1 then
        if host then host:Hide() end
        return
    end
    host = CB.FillHost(e, "castSegHost", Bars.LADDER.stages)
    local vertical = CB.Vertical(rec)
    local rev = R(rec, "fill", "reverseFill") == true
    local rot = vertical and R(rec, "fill", "rotateTexture") == true
    local path = K.ResolveBarTexture(R(rec, "fill", "texture"))
    local px = K.Px(shell)
    local at, turned = CB.StagePlaces(e, fracs)
    local n, a = #at + 1, 0
    for i = 1, n do
        local t = CB.HostTex(host, i)
        local b = (i < n) and math.floor(len * at[i] / px + 0.5) * px or nil
        t:SetTexture(path)
        local c = CB.StageColor(rec, turned and n + 1 - i or i)
        t:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        CB.PlaceSeg(t, fill, a, b, len, vertical, rev, rot)
        t:Show()
        a = b or len
    end
    for i = n + 1, #host.tex do host.tex[i]:Hide() end
    if o then o.stages = o.rank[stages] end
    Bars.FadeBy(host, 1, gate, imp)
    host:Show()
end

-- Time left: the bar's steps under so many seconds, or so much of the cast,
-- left. That time may be secret, so each color is the game's own answer from a
-- curve (NS.Caps): a layer over the fill, see-through past the steps, and the
-- time text, in its own color there.

function CB.TimeFill(rec)
    return R(rec, "thresholds", "threshEnabled") == true and Bars.TimeFillOn(rec)
end

-- Each step's color up to its value, then the next one's, past the last `rest`.
-- bands = lowest first; the smallest step the time fits wins. key: "color", or
-- the time text's "text"; blend: one fades into the next (Bars.BlendPoints).
function CB.StepCurve(bands, sec, rest, key, blend)
    local curve, was = C_CurveUtil.CreateColorCurve(), nil
    if blend then
        local at = {}
        for i, b in ipairs(bands) do at[i] = { value = sec and b.value or b.value / 100, [key] = b[key] } end
        Bars.BlendPoints(curve, at, key, rest, not sec and 1 or nil)
        return curve
    end
    local function Put(x, c) curve:AddPoint(x, CreateColor(c[1], c[2], c[3], c[4] or 1)) end
    Put(0, bands[1][key])
    for i, b in ipairs(bands) do
        local x = sec and b.value or b.value / 100
        if x ~= was then
            if was then Put(was + CB.STEP_EPS, b[key]) end
            Put(x, b[key])
            was = x
        end
    end
    Put(was + CB.STEP_EPS, rest)
    Put(was + 1e6, rest)
    return curve
end
CB.STEP_EPS = 0.0001

-- Made by the style pass, so a cast only asks the curves.
function CB.TimePlan(rec)
    local b = K.BuildPlainBands(rec)
    if not (b and C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
    local top = b.bands[#b.bands].color
    return { sec = b.asSeconds,
        fill = b.fill and CB.StepCurve(b.bands, b.asSeconds, { top[1], top[2], top[3], 0 }, "color", b.blend) or nil,
        text = b.text and CB.StepCurve(b.bands, b.asSeconds, b.textBase, "text", b.blend) or nil,
        rung = b.fill and Bars.LADDER.rule + (NS.ExtTriggers and NS.ExtTriggers.SLOTS or 6) - CB.FillLift(rec) }
end

-- How many of the bar's spell and aura triggers sit over Time left: each draws
-- a step higher, which leaves the layer its own place under them.
function CB.FillLift(rec)
    if not CB.TimeFill(rec) then return 0 end
    local rank, n = CB.FxRanks(rec), 0
    local time = rank[NS.Store.CAST_FX.time]
    for name, at in pairs(rank) do
        if at < time and name:find("^xt%d+$") then n = n + 1 end
    end
    return n
end

function CB.TimerOf(e)
    local fill = e.shell.fill
    return (fill.GetTimerDuration and fill:GetTimerDuration()) or e.castDur
end

local function StepColor(T, curve, d)
    if T.sec then return NS.Caps.Left(d, curve) end
    return NS.Caps.LeftShare(d, curve)
end
function CB.TimePaint(e, d)
    local T, host = e.castSteps, e.castTimeF
    if not (T and d) then return end
    if T.fill and host and host:IsShown() then
        local c = StepColor(T, T.fill, d)
        if c then host.tex[1]:SetVertexColor(c:GetRGBA()) else host.tex[1]:SetVertexColor(0, 0, 0, 0) end
    end
    local fs = T.text and e.shell.texts.dur
    if fs and fs:IsShown() then
        local c = StepColor(T, T.text, d)
        if c then fs:SetTextColor(c:GetRGBA()) end
    end
end

-- Lays the layer out for what shows and paints it; the ticker repaints it while
-- the cast runs. sample = the still bar's time (CB.STILL).
function CB.TimeSync(e, sample)
    local rec, T, host = e.rec, e.castSteps, e.castTimeF
    if not T then
        if host then host:Hide() end
        return
    end
    local suf = e.castLook
    local under, lock, imp = CB.Under(e, NS.Store.CAST_FX.time)
    if T.fill and not under and (sample or e.castOn or CB.Fading(e))
        -- a spell's own color stays
        and not (suf and R(rec, "cast", "castSpellColorOn" .. suf) == true) then
        host = CB.FillHost(e, "castTimeF", T.rung)
        local t = CB.HostTex(host, 1)
        t:SetAllPoints(host)
        t:SetTexture(e.texApplied or K.ResolveBarTexture(R(rec, "fill", "texture")))
        if CB.Vertical(rec) and R(rec, "fill", "rotateTexture") == true then t:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
        else t:SetTexCoord(0, 1, 0, 1) end
        Bars.FadeBy(host, 1, lock, imp)
        host:Show()
    elseif host then
        host:Hide()
    end
    CB.TimePaint(e, sample or ((e.castOn or CB.Fading(e)) and CB.TimerOf(e)) or nil)
end

-- Player casts only, never channels. frac = the share of the cast the
-- connection delay covers, at the edge the cast ends on.
function CB.Latency(e, frac)
    local lt, rec, shell = e.castLat, e.rec, e.shell
    if not lt then return end
    if not (frac and frac > 0 and e.castOn and not e.castChannel and e.castUnit == "player"
        and R(rec, "cast", "latencyOn") == true) or Bars.RectHidden(shell.fill) then
        lt:Hide()
        return
    end
    local fill, vertical = shell.fill, CB.Vertical(rec)
    local len = (vertical and fill:GetHeight() or fill:GetWidth()) or 0
    if len <= 1 then lt:Hide() return end
    local px = K.Px(shell)
    local size = math.max(px, math.floor(len * math.min(1, frac) / px + 0.5) * px)
    local rev = (R(rec, "fill", "reverseFill") == true) ~= CB.Drains(e)
    lt:ClearAllPoints()
    if vertical then
        local edge = rev and "BOTTOM" or "TOP"
        lt:SetPoint(edge .. "LEFT", fill, edge .. "LEFT", 0, 0)
        lt:SetPoint(edge .. "RIGHT", fill, edge .. "RIGHT", 0, 0)
        lt:SetHeight(size)
    else
        local edge = rev and "LEFT" or "RIGHT"
        lt:SetPoint("TOP" .. edge, fill, "TOP" .. edge, 0, 0)
        lt:SetPoint("BOTTOM" .. edge, fill, "BOTTOM" .. edge, 0, 0)
        lt:SetWidth(size)
    end
    lt:Show()
end

-- The player's own cast times read plain; nil when they do not. The delay is
-- the one typed, else the connection's.
function CB.LiveLatency(rec)
    if not (UnitCastingInfo and GetNetStats) then return nil end
    local _, _, _, sMs, eMs = UnitCastingInfo("player")
    sMs, eMs = CB.Plain(sMs), CB.Plain(eMs)
    local ms = R(rec, "cast", "latencyMs") or 0
    if ms <= 0 then ms = CB.Plain((select(4, GetNetStats()))) end
    if not (sMs and eMs and ms) or eMs <= sMs then return nil end
    return ms / (eMs - sMs)
end

-- The game's spell queue window in seconds (the SpellQueueWindow setting, a
-- plain string), or nil when it is off.
function CB.QueueWindow()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    local v = get and tonumber(get("SpellQueueWindow"))
    if not v or v <= 0 then return nil end
    return v / 1000
end

-- Your casts, never channels: a tick where the queue window opens, so a
-- spell pressed past it goes off as this cast ends. len = the cast's plain
-- length in seconds. A whole number of pixels with whole-pixel edges, the
-- way LayoutTicks places a mark.
function CB.QueueTick(e, len)
    local qt, rec, shell = e.castQueue, e.rec, e.shell
    if not qt then return end
    local win = CB.QueueWindow()
    if not (len and win and win < len and not e.castChannel and e.castUnit == "player"
        and R(rec, "cast", "queueTickOn") == true) or Bars.RectHidden(shell.fill) then
        qt:Hide()
        return
    end
    local fill, vertical = shell.fill, CB.Vertical(rec)
    local size = (vertical and fill:GetHeight() or fill:GetWidth()) or 0
    if size <= 1 then qt:Hide() return end
    local px = K.Px(shell)
    local n = math.max(1, math.floor((R(rec, "cast", "queueTickWidth") or 2) + 0.5))
    local thick = Bars.StripPx(shell, n)
    -- pixels before the spot, from the fill origin: an odd width's spare
    -- pixel goes right of it (below on a standing bar), either direction
    local rev = R(rec, "fill", "reverseFill") == true
    local lead = (vertical == rev) and math.floor(n / 2) or (n - math.floor(n / 2))
    local at = CB.Drains(e) and win / len or 1 - win / len
    local pos = (math.floor(size * at / px + 0.5) - lead) * px
    local c = R(rec, "cast", "queueTickColor") or CB.QUEUE_COLOR
    qt:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    qt:ClearAllPoints()
    if vertical then
        local edge = rev and "TOP" or "BOTTOM"
        local y = rev and -pos or pos
        qt:SetPoint(edge .. "LEFT", fill, edge .. "LEFT", 0, y)
        qt:SetPoint(edge .. "RIGHT", fill, edge .. "RIGHT", 0, y)
        qt:SetHeight(thick)
    else
        local edge = rev and "RIGHT" or "LEFT"
        local x = rev and -pos or pos
        qt:SetPoint("TOP" .. edge, fill, "TOP" .. edge, x, 0)
        qt:SetPoint("BOTTOM" .. edge, fill, "BOTTOM" .. edge, x, 0)
        qt:SetWidth(thick)
    end
    qt:Show()
end

function CB.SparkShown(e, on)
    if e.castSpark then e.castSpark:SetShown(on and R(e.rec, "cast", "sparkOn") == true) end
end

function CB.TimeFmt(rec)
    return (R(rec, "text", "durDecimalsEnabled") == true) and "%.1f" or "%.0f"
end
CB.OF_TOTAL = { ["%.1f"] = "%.1f / %.1f", ["%.0f"] = "%.0f / %.0f" }

-- The time text, as Time shows asks. The times may be secret: they only reach
-- SetFormattedText. A cast drawn from its press may outlast its time, so its
-- own plain times are held to it.
function CB.TimeText(e, d)
    local fs = e.shell.texts.dur
    if not (fs and fs:IsShown() and d) then return end
    local how, fmt = R(e.rec, "text", "castTime") or "left", CB.TimeFmt(e.rec)
    if how == "left" then
        local rem = d.GetRemainingDuration and d:GetRemainingDuration()
        if rem then fs:SetFormattedText(fmt, rem) end
        return
    end
    local spent, total
    if e.castSent then
        total = e.castLen
        spent = math.min(total, total - (e.castSentEnd - GetTime()))
    else
        spent, total = d:GetElapsedDuration(), d:GetTotalDuration()
    end
    if how == "spent" then fs:SetFormattedText(fmt, spent)
    else fs:SetFormattedText(CB.OF_TOTAL[fmt], spent, total) end
end

-- Runs 20 times a second while a cast shows. If the unit stops casting and no
-- ending event has matched within 0.15 s, the cast ends as finished. A cast
-- drawn from its press is not one the game reports: it ends on its own
-- events, else SENT_GRACE past its time.
function CB.StartTicker(e)
    local tk = e.castTick
    if not tk then return end
    tk.acc = 1
    e.castGoneAt = nil
    tk:SetScript("OnUpdate", function(self, elapsed)
        self.acc = self.acc + elapsed
        if self.acc < 0.05 then return end
        self.acc = 0
        if not e.castOn then
            self:SetScript("OnUpdate", nil)
            return
        end
        if not e.isPreview then
            if e.castSent then
                if GetTime() >= e.castSentEnd + CB.SENT_GRACE then
                    e.castLastEv, e.castLastID = "watchdog", nil
                    CB.Finish(e, "done")
                    return
                end
            elseif CB.StillCasting(e) then
                e.castGoneAt = nil
            else
                local now = GetTime()
                e.castGoneAt = e.castGoneAt or now
                if now - e.castGoneAt >= 0.15 then
                    e.castLastEv, e.castLastID = "watchdog", nil
                    CB.End(e, "done")
                    return
                end
            end
        end
        local d = CB.TimerOf(e)
        CB.TimePaint(e, d)
        CB.TimeText(e, d)
    end)
end

function CB.StopTicker(e)
    if e.castTick then e.castTick:SetScript("OnUpdate", nil) end
end

function CB.StopFade(e)
    if e.castFade and e.castFade:IsPlaying() then e.castFade:Stop() end
    if e.castFadeLeft then
        e.castFadeLeft = nil
        CB.StopTicker(e)
    end
end

function CB.Fading(e)
    return e.castFadeLeft ~= nil or (e.castFade ~= nil and e.castFade:IsPlaying())
end

-- The game's fade sets the alpha whatever hides the bar, so a cast that may be
-- hidden fades frame by frame, its flags in every step.
function CB.FadeStep(tick, elapsed)
    local e = tick.e
    local left = (e.castFadeLeft or 0) - elapsed
    if left <= 0 then return CB.Rest(e) end
    e.castFadeLeft = left
    Bars.FadeBy(e.shell, left / e.castFadeLen, e.shellGate, nil, e.shellShow)
end

-- info = { dur, channel, name, tex, notInt, barID, latency, spellID, len, sent,
-- empower, stages, built, rawID, important, kick }, from CB.Begin, CB.FromSent
-- or the editor preview (the last two). rawID = the cast's spell as the game
-- hands it, secret for a target in combat (Bars\AD_CastUnit.lua).
-- spellID and len are plain: spellID set for a player channel, len for any
-- cast or channel of yours. sent = the press a cast was drawn from (CB.sent),
-- copied. stages = an empowered cast's stage marks; built = the duration came
-- from plain times.
function CB.Show(e, info)
    local rec, shell = e.rec, e.shell
    CB.StopFade(e)
    e.castGen = (e.castGen or 0) + 1
    e.castOn, e.castHold, e.castHow = true, nil, nil
    e.castChannel, e.castBarID, e.castDur = info.channel and true or false, info.barID, info.dur
    e.castNotInt, e.castTex = info.notInt, info.tex
    local hadStages = e.castStageFracs ~= nil
    e.castEmpower, e.castStageFracs, e.castBuilt = info.empower == true, info.stages, info.built == true
    local s = info.sent
    e.castSent, e.castLen = s ~= nil, info.len
    if s then e.castSentGUID, e.castSentSpell, e.castSentEnd = s.guid, s.sid, s.start + s.len end
    local CU = NS.CastUnit
    if CU then CU.Read(e, info) end
    -- The fill runs from the cast's own timer.
    K.FeedStatusBarTimer(shell.fill, info.dur, false, CB.Drains(e))
    if not CB.CustomName(rec) then K.SetRunText(shell, "name", info.name) end
    -- castArt is what Styled puts back after a restyle; tex may be secret
    e.castArt = info.tex
    if e.iconF and e.iconF.tex then e.iconF.tex:SetTexture(info.tex) end
    e.castIdle = nil
    CB.IdleIcon(e)
    K.SetRunText(shell, "dur", "")
    local hadLook = e.castLook ~= nil
    e.castLook = CB.SpellLook(rec, info.spellID)
    CB.SpellTex(e)
    CB.Paint(e)
    CB.LockLook(e)
    e.castTickFracs = e.castChannel and CB.ChannelTicks(info.spellID, info.len, not CB.Drains(e)) or nil
    if CB.PerTick(e) or hadStages or e.castStageFracs or hadLook or e.castLook then K.LayoutTicks(e) end
    CB.TicksFor(e)
    CB.Latency(e, info.latency)
    CB.QueueTick(e, info.len)
    CB.StageSegs(e, e.castStageFracs)
    CB.TimeSync(e)
    CB.SparkShown(e, true)
    CB.StartTicker(e)
    if CU then CU.Show(e) end
    e.stateHidden = false
    K.ApplyVisibility(e)
end

-- A cast drawn from its press is not one the game reports: a re-read leaves
-- it running.
function CB.Sync(e)
    if e.isPreview then return end
    local unit = e.castUnit or CB.Unit(e)
    e.castUnit = unit
    local kind, dur, built = CB.Read(unit)
    if kind then return CB.Begin(e, kind, dur, built) end
    if not (e.castHold or e.castSent) then CB.Rest(e) end
end

-- kind = "cast", "channel" or "empower" (fills like a cast, never hidden as a
-- channel, no latency or queue tick: it ends when the key is let go).
function CB.Begin(e, kind, dur, built)
    local rec, unit = e.rec, e.castUnit
    local channel = kind == "channel"
    if channel and R(rec, "cast", "hideChannels") == true then
        e.castOn = false
        return CB.Rest(e)
    end
    local name, tex, ni, bid, sid, len, stages, raw
    if kind == "empower" then
        local n, _, t, _, _, _, x, id, _, st, b = UnitChannelInfo(unit)
        name, tex, ni, bid, raw = n, t, x, b, id
        stages = CB.StageFracs(unit, CB.Plain(st))
        if unit == "player" then sid = CB.Plain(id) end
    elseif channel then
        local n, _, t, sMs, eMs, _, x, id, _, _, b = UnitChannelInfo(unit)
        name, tex, ni, bid, raw = n, t, x, b, id
        -- the player's own channel reads plain; any other unit's may be secret
        if unit == "player" then
            sid, sMs, eMs = CB.Plain(id), CB.Plain(sMs), CB.Plain(eMs)
            if sMs and eMs and eMs > sMs then len = (eMs - sMs) / 1000 end
        end
    else
        local n, _, t, sMs, eMs, _, _, x, id, b = UnitCastingInfo(unit)
        name, tex, ni, bid, raw = n, t, x, b, id
        if unit == "player" then
            sid = CB.Plain(id)
            sMs, eMs = CB.Plain(sMs), CB.Plain(eMs)
            if sMs and eMs and eMs > sMs then len = (eMs - sMs) / 1000 end
        end
    end
    CB.Show(e, { dur = dur, channel = channel, name = name, tex = tex, notInt = ni,
        barID = CB.Plain(bid), spellID = sid, len = len, empower = kind == "empower", stages = stages, rawID = raw,
        built = built, latency = (kind == "cast" and unit == "player") and CB.LiveLatency(rec) or nil })
end

-- how = "done", "failed" or "interrupted". An end event whose cast bar id is
-- missing, secret or not ours may belong to another cast, so it waits while
-- the unit still casts; with nothing cast, the bar ends (else the watchdog).
-- A cast drawn from its press has no cast bar id: only its press's own
-- events end it.
function CB.End(e, how, barID)
    if not e.castOn then return end
    if e.castSent then
        if not CB.EventIs(e.castSentGUID, e.castSentSpell) then return end
    elseif (barID == nil or barID ~= e.castBarID) and CB.StillCasting(e) then
        return
    end
    CB.Finish(e, how)
end

function CB.Finish(e, how)
    -- your cast finished: a press queued behind it gets its turn
    local queued = how == "done" and not e.castSent and e.castUnit == "player"
    e.castOn = false
    e.castDur, e.castSent, e.castLen = nil, nil, nil
    CB.StopTicker(e)
    CB.SparkShown(e, false)
    if e.castLat then e.castLat:Hide() end
    if e.castQueue then e.castQueue:Hide() end
    if e.castShield then e.castShield:Hide() end
    K.SetRunText(e.shell, "dur", "")
    if NS.CastUnit then NS.CastUnit.Ended(e) end
    -- a finished cast never holds: the hold is for casts cut short
    if how ~= "done" and R(e.rec, "cast", "holdOn") == true then
        CB.HoldLook(e, how)
        local gen = e.castGen
        C_Timer.After(R(e.rec, "cast", "holdTime") or 0.6, function()
            if e.castGen ~= gen or not e.castHold then return end
            e.castHold = nil
            CB.FadeOrRest(e)
        end)
    else
        CB.FadeOrRest(e)
    end
    if queued then CB.Unblock() end
end

-- how = "interrupted" or "failed": a full bar in that colour, named for it
function CB.HoldLook(e, how)
    local rec, shell = e.rec, e.shell
    e.castHold, e.castHow = true, how
    shell.fill:SetMinMaxValues(0, 1)
    shell.fill:SetValue(1)
    CB.StageSegs(e, nil)
    CB.HoldColor(e)
    if not CB.CustomName(rec) then
        K.SetRunText(shell, "name", how == "interrupted" and (INTERRUPTED or "Interrupted")
            or (FAILED or "Failed"))
    end
end

function CB.HoldColor(e)
    local c
    if e.castHow == "interrupted" then
        c = R(e.rec, "cast", "holdIntColor") or { 0.9, 0.2, 0.2, 1 }
    else
        c = R(e.rec, "cast", "holdFailColor") or { 1, 0.55, 0.1, 1 }
    end
    e.shell.fill:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
    if NS.CastUnit then NS.CastUnit.Border(e) end
    CB.SetOver(e, nil, true)
    CB.TimeSync(e)
end

function CB.FadeOrRest(e)
    local f = R(e.rec, "cast", "fadeOut") or 0
    if f <= 0 or not e.castFade or K.IsEditMode() then
        CB.Rest(e)
    elseif e.shellGate ~= nil or e.shellShow ~= nil then
        e.castFadeLeft, e.castFadeLen = f, f
        e.castTick.e = e
        e.castTick:SetScript("OnUpdate", CB.FadeStep)
    else
        e.castFade.alpha:SetDuration(f)
        e.castFade.gen = e.castGen
        e.castFade:Play()
    end
end

-- Hidden while playing (Hidden opacity can show it faintly); the sample while
-- editing.
function CB.Rest(e)
    local hadStages = e.castStageFracs ~= nil
    local hadLook = e.castLook ~= nil
    e.castLook = nil
    if hadLook then CB.SpellTex(e) end
    e.castOn, e.castHold, e.castDur, e.castNotInt, e.castBarID = false, nil, nil, nil, nil
    e.castChannel, e.castTex, e.castGoneAt, e.castHow = false, nil, nil, nil
    e.castTickFracs, e.castSent, e.castLen = nil, nil, nil
    e.castEmpower, e.castStageFracs, e.castBuilt = nil, nil, nil
    if NS.CastUnit then NS.CastUnit.Rest(e) end
    CB.SetOver(e, nil)
    CB.StopFade(e)
    CB.StopTicker(e)
    if e.castLat then e.castLat:Hide() end
    if e.castQueue then e.castQueue:Hide() end
    if e.castShield then e.castShield:Hide() end
    local shell = e.shell
    K.ShellAlpha(e, nil)
    K.SetRunText(shell, "dur", "")
    CB.StageSegs(e, nil)
    CB.TimeSync(e)
    if K.IsEditMode() and not e.isPreview then
        CB.Sample(e)
        e.stateHidden = false
    else
        shell.fill:SetMinMaxValues(0, 1)
        shell.fill:SetValue(0)
        CB.SparkShown(e, false)
        if not CB.CustomName(e.rec) then K.SetRunText(shell, "name", "") end
        CB.IdleArt(e)
        e.stateHidden = true
    end
    if CB.PerTick(e) or hadStages or e.castStageFracs or hadLook then K.LayoutTicks(e) end
    e.ticksOff = nil
    CB.TicksFor(e)
    K.ApplyVisibility(e)
end

-- An empty icon box, not the "?", if Hidden opacity shows the idle bar.
function CB.IdleArt(e)
    e.castArt = nil
    if e.iconF and e.iconF.tex then e.iconF.tex:SetTexture(nil) end
    e.castIdle = true
    CB.IdleIcon(e)
end

-- With iconIdleBg on, the idle box wears the bar's own background (the look
-- ApplyStyle painted, kept on the entry), so bar and box read as one block.
-- Settings only: nothing of a cast is read.
function CB.IdleIcon(e)
    local f = e.iconF
    if not (f and f.tex) then return end
    local t = f.castIdleBg
    if not (e.castIdle == true and R(e.rec, "icon", "iconIdleBg") == true) then
        if t then t:Hide() end
        return
    end
    if not t then
        -- over the empty art, under the box's border
        t = f:CreateTexture(nil, "ARTWORK", nil, 1)
        f.castIdleBg = t
    end
    t:ClearAllPoints()
    t:SetAllPoints(f.tex)
    t:SetTexture(e.bgPath or K.WHITE)
    local c = e.bgRGBA or { 0, 0, 0, 0 }
    t:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    t:Show()
end

-- A still bar to style and place while editing.
function CB.Sample(e)
    local rec, shell = e.rec, e.shell
    e.castIdle = nil
    CB.IdleIcon(e)
    e.castChannel, e.castNotInt, e.castImp, e.castKick = false, nil, nil, nil
    shell.fill:SetMinMaxValues(0, 1)
    shell.fill:SetValue(CB.Drains(e) and 0.4 or 0.6)
    CB.Paint(e)
    if not CB.CustomName(rec) then
        K.SetRunText(shell, "name", CB.SAMPLE_NAMES[e.castUnit or CB.Unit(e)] or "Casts")
    end
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(CB.SAMPLE_SPELL)
    e.castArt = tex
    if e.iconF and e.iconF.tex and tex then e.iconF.tex:SetTexture(tex) end
    CB.TimeText(e, CB.STILL)
    CB.SparkShown(e, true)
    -- so "One per tick" marks and the spell queue tick can be styled while editing
    e.castTickFracs = CB.SAMPLE_TICKS
    e.castLen = CB.SAMPLE_LEN
    CB.QueueTick(e, CB.SAMPLE_LEN)
    -- with stage colors on, as many even stages as colors listed, so the
    -- colors and dividers can be styled
    e.castStageFracs = CB.SampleStages(rec)
    CB.StageSegs(e, e.castStageFracs)
    CB.TimeSync(e, CB.STILL)
    if NS.CastUnit then NS.CastUnit.Sample(e) end
end

function CB.SampleStages(rec)
    if R(rec, "fill", "castStageColors") ~= true then return nil end
    local n = math.max(1, math.min(#CB.STAGE_COLOR_KEYS, math.floor(R(rec, "fill", "castStageCount") or 4)))
    local out = {}
    for i = 1, n - 1 do out[i] = i / n end
    return out
end

-- Blizzard's player castbar is a managed frame: calling its Hide from addon
-- code would run its layout tainted, so it is silenced with UnregisterAllEvents.
function CB.WantBlizzHidden()
    for _, e in pairs(K.live) do
        if e.kind == "cast" and CB.Unit(e) == "player" and R(e.rec, "cast", "hideBlizzard") == true then
            return true
        end
    end
    return false
end

function CB.SyncBlizzard()
    local f = PlayerCastingBarFrame
    if not (f and f.UnregisterAllEvents and f.RegisterUnitEvent) then return end
    local want = CB.WantBlizzHidden()
    if want == (CB.blizzOff == true) then return end
    if want then
        f:UnregisterAllEvents()
        CB.blizzOff = true
    else
        -- Registers back what CastingBarMixin:SetUnit registered; only after our hide.
        for _, ev in ipairs(CB.BLIZZ_EVENTS) do
            if (not (C_EventUtils and C_EventUtils.IsEventValid)) or C_EventUtils.IsEventValid(ev) then
                f:RegisterUnitEvent(ev, "player")
            end
        end
        f:RegisterEvent("PLAYER_ENTERING_WORLD")
        CB.blizzOff = false
    end
end

-- Events

-- fn(e, a, b) for every castbar of the unit: arguments, not a new closure,
-- so a cast event makes no garbage.
function CB.ForUnit(unit, fn, a, b)
    if not CB.UNITS[unit] then return end
    for _, e in pairs(K.live) do
        if e.kind == "cast" and e.castUnit == unit then fn(e, a, b) end
    end
end

-- For /adbars diag: the raw event and id, turned into words only by CB.Diag.
function CB.Note(e, event, id)
    e.castLastEv, e.castLastID = event, id
end

function CB.SyncIfOn(e)
    if e.castOn then CB.Sync(e) end
end

-- The cast bar id is NeverSecret. INTERRUPTED and CHANNEL_STOP carry one extra
-- argument before it, EMPOWER_STOP two (complete, interruptedBy).
function CB.BarIDOf(event, ...)
    local id
    if event == "UNIT_SPELLCAST_EMPOWER_STOP" then
        id = select(6, ...)
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        id = select(5, ...)
    else
        id = select(4, ...)
    end
    return CB.Plain(id)
end

-- Casts drawn from the press. CB.sent is your latest press of a spell with a
-- cast time that no START has answered yet, one table reused: live, guid,
-- sid, len, name, tex, at (pressed), start (drawn from), due (its wait ends),
-- blocked (queued behind a cast of yours).
CB.sent = { live = false }

-- How long a press waits for its START: the connection's delay, bounded.
function CB.SettleTime()
    local world
    if GetNetStats then world = CB.Plain(select(4, GetNetStats())) end
    local t = type(world) == "number" and world > 0 and world / 1000 or 0
    return math.min(CB.SENT_SETTLE_MAX, CB.SENT_SETTLE + t)
end

-- Whether the event being handled is about this cast: its cast GUID when both
-- read plain, else its spell. CB.OnCast keeps the event's own two.
function CB.EventIs(guid, sid)
    local g, s = CB.evGUID, CB.evSpell
    if g ~= nil and guid ~= nil then return g == guid end
    return s ~= nil and s == sid
end

-- UNIT_SPELLCAST_SENT (target, castGUID, spellID), your castbars only. Your
-- own casts read plain; an auto-repeat shot or an instant draws nothing.
function CB.Sent(_, guid, sid)
    sid = CB.Plain(sid)
    if type(sid) ~= "number" then return end
    local DT = NS.DriverToggle
    if DT and DT.REPEAT and DT.REPEAT[sid] then return end
    local info = CB.Plain(C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(sid))
    if type(info) ~= "table" then return end
    local ms = CB.Plain(info.castTime)
    if type(ms) ~= "number" or ms <= 0 then return end
    local s, now, wait = CB.sent, GetTime(), CB.SettleTime()
    s.live, s.blocked = true, false
    s.guid, s.sid, s.len = CB.Plain(guid), sid, ms / 1000
    s.name, s.tex = CB.Plain(info.name), CB.Plain(info.iconID)
    s.at, s.start, s.due = now, now, now + wait
    C_Timer.After(wait, CB.Settle)
end

-- The press's wait is over and no START came. Behind a cast of yours it is
-- queued (CB.Unblock); else every castbar of yours draws it. An older press's
-- timer finds the newer one not due yet (a millisecond's slack for the clock).
function CB.Settle()
    local s = CB.sent
    if not s.live or GetTime() < s.due - 0.001 then return end
    if CB.CastingNow("player") then
        s.blocked = true
        return
    end
    s.live = false
    CB.ForUnit("player", CB.FromSent, s)
end

function CB.FromSent(e, s)
    if e.isPreview then return end
    local dur = CB.FakeDuration(s.start, s.len)
    if not dur then return end
    CB.Show(e, { dur = dur, channel = false, name = s.name, tex = s.tex, len = s.len, sent = s,
        spellID = CB.Plain(s.sid) })
end

-- Your cast finished: a press queued behind it waits once more for its own
-- START, then runs from now. One pressed long before is stale.
function CB.Unblock()
    local s = CB.sent
    if not (s.live and s.blocked) then return end
    s.blocked = false
    local now = GetTime()
    if now - s.at > CB.SENT_QUEUED then
        s.live = false
        return
    end
    local wait = CB.SettleTime()
    s.start, s.due = now, now + wait
    C_Timer.After(wait, CB.Settle)
end

-- An ending event of the pending press: it was answered with no bar.
function CB.Resolve()
    local s = CB.sent
    if s.live and CB.EventIs(s.guid, s.sid) then s.live = false end
end

-- SUCCEEDED or FAILED_QUIET end only a cast drawn from its press; a cast the
-- game reports ends on its STOP.
function CB.EndSent(e)
    if e.castOn and e.castSent and CB.EventIs(e.castSentGUID, e.castSentSpell) then
        CB.Finish(e, "done")
    end
end

-- An empowered cast's start ends a cast drawn from a press before it is read.
function CB.EndAnySent(e)
    if e.castOn and e.castSent then CB.Finish(e, "done") end
end

function CB.OnCast(event, unit, ...)
    if not CB.UNITS[unit] then return end
    if event == "UNIT_SPELLCAST_SENT" then
        CB.ForUnit(unit, CB.Note, event, nil)
        return CB.Sent(...)
    end
    local id = CB.BarIDOf(event, unit, ...)
    CB.ForUnit(unit, CB.Note, event, id)
    local guid, sid = ...
    CB.evGUID, CB.evSpell = CB.Plain(guid), CB.Plain(sid)
    local mine = unit == "player"
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_EMPOWER_START" or event == "UNIT_SPELLCAST_DELAYED"
        or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" or event == "UNIT_SPELLCAST_EMPOWER_UPDATE" then
        -- a START wins over a press still waiting or already drawn
        if mine and (event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
            or event == "UNIT_SPELLCAST_EMPOWER_START") then
            CB.sent.live = false
        end
        if mine and event == "UNIT_SPELLCAST_EMPOWER_START" then CB.ForUnit(unit, CB.EndAnySent) end
        CB.ForUnit(unit, CB.Sync)
    elseif event == "UNIT_SPELLCAST_INTERRUPTIBLE" or event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        CB.ForUnit(unit, CB.SyncIfOn)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_SPELLCAST_FAILED_QUIET" then
        CB.Resolve()
        CB.ForUnit(unit, CB.EndSent)
    else
        local how = (event == "UNIT_SPELLCAST_INTERRUPTED" and "interrupted")
            or (event == "UNIT_SPELLCAST_FAILED" and "failed") or "done"
        -- an empowered cast let go ends "done"; one that did not complete is
        -- shown interrupted, as Blizzard's bar does; a secret flag is not tested
        if event == "UNIT_SPELLCAST_EMPOWER_STOP" and CB.Plain((select(3, ...))) == false then
            how = "interrupted"
        end
        if mine then CB.Resolve() end
        CB.ForUnit(unit, CB.End, how, id)
    end
end

-- The token now points at another unit: show what it is casting.
function CB.Swap(unit)
    CB.ForUnit(unit, function(e)
        e.castHold = nil
        e.castOn = false
        CB.Sync(e)
    end)
end

function CB.SwapTarget() CB.Swap("target") end
function CB.SwapFocus() CB.Swap("focus") end

-- Each unit's cast events come to a frame of its own, registered only while a
-- castbar shows that unit, so the game drops every other unit's casts (raid
-- members, nameplates) before any Lua runs. Called on every Ensure and
-- Release; a released castbar has left K.live by then.
CB.frames = {}
function CB.Listen()
    local want = {}
    for _, e in pairs(K.live) do
        if e.kind == "cast" then want[CB.Unit(e)] = true end
    end
    for unit in pairs(CB.UNITS) do
        local f = CB.frames[unit]
        if want[unit] and not (f and f.adOn) then
            if not f then
                f = CreateFrame("Frame")
                -- through the table, so /arcperf times it
                f:SetScript("OnEvent", function(_, event, u, ...) CB.OnCast(event, u, ...) end)
                CB.frames[unit] = f
            end
            for _, ev in ipairs(CB.EVENTS) do
                if (not (C_EventUtils and C_EventUtils.IsEventValid)) or C_EventUtils.IsEventValid(ev) then
                    f:RegisterUnitEvent(ev, unit)
                end
            end
            if unit == "player" then
                for _, ev in ipairs(CB.PLAYER_EVENTS) do
                    if (not (C_EventUtils and C_EventUtils.IsEventValid)) or C_EventUtils.IsEventValid(ev) then
                        f:RegisterUnitEvent(ev, unit)
                    end
                end
            end
            f.adOn = true
        elseif not want[unit] and f and f.adOn then
            f:UnregisterAllEvents()
            f.adOn = false
        end
    end
    if want.target then K.SafeOn("PLAYER_TARGET_CHANGED", CB.KEY, CB.SwapTarget)
    else NS.Events.Off("PLAYER_TARGET_CHANGED", CB.KEY) end
    if want.focus then K.SafeOn("PLAYER_FOCUS_CHANGED", CB.KEY, CB.SwapFocus)
    else NS.Events.Off("PLAYER_FOCUS_CHANGED", CB.KEY) end
    if NS.CastUnit then NS.CastUnit.Listen() end
end

-- Kind registry hooks

function CB.Ensure(e)
    CB.Style(e)
    CB.Listen()
    CB.SyncBlizzard()
    CB.Refresh(e)
end

function CB.Refresh(e)
    if e.castHold then CB.Unseen(e) else CB.Sync(e) end
end

-- A new size moves the queue tick of the cast or sample on show; a fresh bar
-- has its first size only here.
function CB.Relayout(e)
    CB.Style(e)
    if e.castOn then CB.LockLook(e) end
    if e.castLen then CB.QueueTick(e, e.castLen) end
    if e.castSegFracs then CB.StageSegs(e, e.castSegFracs) end
    if NS.CastUnit then NS.CastUnit.Relayout(e) end
end

function CB.Release(e)
    e.castOn, e.castHold, e.castSent, e.castLen = false, nil, nil, nil
    e.castEmpower, e.castStageFracs, e.castBuilt = nil, nil, nil
    CB.StageSegs(e, nil)
    if NS.CastUnit then NS.CastUnit.Rest(e) end
    CB.StopTicker(e)
    CB.StopFade(e)
    CB.TimeSync(e)
    K.ShellAlpha(e, nil)
    CB.Listen()
    CB.SyncBlizzard()
end

-- ApplyStyle resets the icon to the bar's "?" and the fill to its base colour;
-- put back the art this castbar last showed and the colour of what is on screen,
-- and the stage colours in the bar's new texture.
function CB.Styled(e)
    CB.NameWidth(e)
    e.castSteps = CB.TimePlan(e.rec)
    if e.iconF and e.iconF.tex then e.iconF.tex:SetTexture(e.castArt) end
    if e.castLook then CB.SpellTex(e) end
    CB.IdleIcon(e)
    if e.castHold then
        CB.HoldColor(e)
    elseif e.castOn or CB.Fading(e) then
        CB.Paint(e)
    end
    CB.StageSegs(e, (not e.castHold) and e.castStageFracs or nil)
    CB.TimeSync(e)
    if NS.CastUnit then NS.CastUnit.Styled(e) end
end

-- The name's own width: the game cuts a longer one, a secret one too, and a cut
-- text lines up with the end it hangs by. 0 = no limit.
function CB.NameWidth(e)
    local fs, w = e.shell.texts.name, R(e.rec, "text", "nameWidth") or 0
    if not fs or (w <= 0 and not fs.adCut) then return end
    local an = R(e.rec, "text", "nameAnchor") or "CENTER"
    an = Bars.OUTER_POINTS[an] and Bars.OUTER_POINTS[an][1] or an
    fs.adCut = w > 0
    local px = K.Px(e.shell)
    fs:SetWidth(w > 0 and math.max(1, math.floor(w / px + 0.5)) * px or 0)
    fs:SetJustifyH(w > 0 and (an:match("LEFT") or an:match("RIGHT")) or "CENTER")
end

-- One /adbars diag line; plain values only (casting now is a nil test). The
-- last event reads as its short name and cast bar id, or "watchdog".
function CB.Diag(e)
    local last = e.castLastEv
    if last and last ~= "watchdog" then
        last = last:gsub("^UNIT_SPELLCAST_", "") .. "#" .. tostring(e.castLastID)
    end
    return ("%s [cast %s] on=%s channel=%s empower=%s stages=%d built=%s hold=%s barID=%s last=%s castingNow=%s fromPress=%s blizzardHidden=%s"):format(
        tostring(e.rec.name), tostring(e.castUnit), tostring(e.castOn == true),
        tostring(e.castChannel == true), tostring(e.castEmpower == true), e.castStageFracs and #e.castStageFracs or 0,
        tostring(e.castBuilt == true), tostring(e.castHold == true), tostring(e.castBarID),
        tostring(last), tostring(CB.StillCasting(e)), tostring(e.castSent == true),
        tostring(CB.blizzOff == true))
end

-- Editor preview

function CB.PreviewModes(rec)
    return {
        { key = "static", text = "Casting", tip = "The bar in the middle of a cast, standing still." },
        { key = "loop", text = "Cast loop",
          tip = "A cast that finishes, one that is interrupted, then a channel." },
    }
end

function CB.PreviewBuild(e)
    CB.Style(e)
end

-- A plain duration object: the preview's, a cast drawn from its press.
function CB.FakeDuration(start, len)
    if not (C_DurationUtil and C_DurationUtil.CreateDuration) then return nil end
    local d = C_DurationUtil.CreateDuration()
    if d and d.SetTimeFromStart then d:SetTimeFromStart(start, len) end
    return d
end

function CB.PreviewSpell(i)
    local sid = CB.PV_SPELLS[i]
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(sid)
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(sid)
    return name or "Spell", tex
end

-- The loop, 8.6 s: a 2.5 s cast that finishes and goes; a 2.6 s cast
-- interrupted halfway, then its hold; a 3 s channel that can't be
-- interrupted; rest. kick = seconds left on your interrupt as it starts; the
-- second cast is an important one.
CB.PV_PHASES = {
    { at = 0,   kind = "cast", len = 2.5, spell = 1, kick = 1.5 },
    { at = 2.5, kind = "rest" },
    { at = 3.1, kind = "cast", len = 2.6, spell = 2, important = true },
    { at = 4.4, kind = "hold", how = "interrupted" },
    { at = 5.0, kind = "chan", len = 3.0, spell = 3, lock = true },
    { at = 8.0, kind = "rest" },
}
CB.PV_CYCLE = 8.6

function CB.PreviewApply(e, loop, t, fresh)
    e.castUnit = CB.Unit(e)
    if not loop then
        if fresh or e.pvCastPhase ~= "static" then
            e.pvCastPhase = "static"
            CB.StopTicker(e)
            CB.StopFade(e)
            K.ShellAlpha(e, nil)
            if e.castShield then e.castShield:Hide() end
            e.castOn = false
            if NS.CastUnit then NS.CastUnit.Rest(e) end
            local had = e.castStageFracs ~= nil
            CB.Sample(e)
            if CB.PerTick(e) or had or e.castStageFracs then K.LayoutTicks(e) end
            if e.castLat then e.castLat:Hide() end
        end
        return
    end
    local x = t % CB.PV_CYCLE
    local idx = 1
    for i, p in ipairs(CB.PV_PHASES) do
        if x >= p.at then idx = i end
    end
    local p = CB.PV_PHASES[idx]
    local rec, CU = e.rec, NS.CastUnit
    if not fresh and e.pvCastPhase == idx then
        if CU and e.castKick and p.kick and x - p.at >= p.kick then CU.PreviewReady(e) end
        return
    end
    e.pvCastPhase = idx
    if p.kind == "cast" or p.kind == "chan" then
        local channel = p.kind == "chan"
        if channel and R(rec, "cast", "hideChannels") == true then
            e.castOn = false
            if CU then CU.Rest(e) end
            e.shell.fill:SetMinMaxValues(0, 1)
            e.shell.fill:SetValue(0)
            CB.TimeSync(e)
            return
        end
        local name, tex = CB.PreviewSpell(p.spell)
        local started = GetTime() - (x - p.at)
        local yours = e.castUnit == "player"
        local mine = channel and yours
        local ms = R(rec, "cast", "latencyMs") or 0
        CB.Show(e, { dur = CB.FakeDuration(started, p.len), channel = channel, name = name, tex = tex,
            notInt = p.lock and true or false, important = p.important == true,
            kick = p.kick and { left = p.kick - (x - p.at), at = x - p.at, len = p.len } or nil,
            spellID = mine and CB.PV_SPELLS[p.spell] or nil, len = yours and p.len or nil,
            latency = (not channel and yours) and (ms > 0 and ms / 1000 / p.len or CB.PV_LATENCY) or nil })
    elseif p.kind == "hold" then
        -- The previous cast ended: hold its colour, or rest.
        e.castOn, e.castBarID, e.castLen = false, nil, nil
        CB.StopTicker(e)
        CB.SparkShown(e, false)
        if e.castLat then e.castLat:Hide() end
        if e.castQueue then e.castQueue:Hide() end
        if e.castShield then e.castShield:Hide() end
        K.SetRunText(e.shell, "dur", "")
        -- the cast it ends, whatever phase was on screen last
        local was = CB.PV_PHASES[idx - 1]
        e.castNotInt = was.lock == true
        if CU then CU.Read(e, { important = was.important }) CU.Ended(e) end
        if R(rec, "cast", "holdOn") == true then
            CB.HoldLook(e, p.how)
        else
            e.shell.fill:SetMinMaxValues(0, 1)
            e.shell.fill:SetValue(0)
        end
        CB.Unseen(e)
    else
        e.castOn, e.castHold, e.castTickFracs, e.castLen = false, nil, nil, nil
        CB.StopTicker(e)
        CB.SparkShown(e, false)
        if e.castQueue then e.castQueue:Hide() end
        if e.castShield then e.castShield:Hide() end
        K.ShellAlpha(e, nil)
        e.shell.fill:SetMinMaxValues(0, 1)
        e.shell.fill:SetValue(0)
        CB.TimeSync(e)
        K.SetRunText(e.shell, "dur", "")
        if CU then CU.Rest(e) end
        if CB.PerTick(e) then K.LayoutTicks(e) end
        -- the idle box as play shows it, when it wears the bar's background
        if R(rec, "icon", "iconIdleBg") == true then CB.IdleArt(e) end
    end
end

Bars.RegisterKind("cast", {
    Build = CB.Build,
    Ensure = CB.Ensure,
    Refresh = CB.Refresh,
    Relayout = CB.Relayout,
    Release = CB.Release,
    Styled = CB.Styled,
    TickUnit = CB.TickUnit,
    TickFractions = CB.TickFractions,
    Diag = CB.Diag,
    ownsName = true,
    FillUnder = CB.Under,
    FillLift = CB.FillLift,
    PreviewModes = CB.PreviewModes,
    PreviewBuild = CB.PreviewBuild,
    PreviewApply = CB.PreviewApply,
})
