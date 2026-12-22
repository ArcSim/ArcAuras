-- AD_Shadows: the hidden shadow Cooldowns every spell state reads (icons, bars, texts, textures, reminders, the swing marks).
-- NS.DriverCooldown makes most of them and every user feeds and reads them through here; nothing here draws.
-- Retail 12.1.7 made a secret-fed Cooldown's IsShown secret and refuses secrets on one with scripts: the state falls back to the spell's never-secret isActive flags, and its scripts run from a check that ticks only while one runs.
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("Shadows") or C_Timer   -- /arcperf times what they run

local SH = {}
NS.Shadows = SH

-- Retail: a Cooldown fed a secret duration answers IsShown in secret, and one
-- that carries scripts refuses secret durations. So a spell shadow is fed
-- through FeedShadow, which notes its spell and side: while IsShown reads
-- secret, its state is the game's never-secret isActive. On retail a shadow's
-- scripts are kept here and run by a check that ticks only while one runs.
SH.PULSE = 0.1
SH.FORCE_SECS = 1
SH.EVENTS = { "OnShow", "OnHide", "OnCooldownDone" }

local function Secret(v) return issecretvalue ~= nil and issecretvalue(v) end

function SH.Scriptless() return NS.IsForever ~= true end

-- kind: "main" (its own cooldown, the GCD left out unless force), "charge",
-- "gcd" (the GCD spell itself: its cooldown IS the GCD), or "totem" (sid = the
-- slot; GetTotemDuration answers nil for an empty slot, so fed = lit)
function SH.Feed(sh, dur, sid, kind, force)
    sh._adUsed = true
    sh._adSid, sh._adKind, sh._adForce = sid, kind or "main", force == true or nil
    if force == true then sh._adForceAt = GetTime() end
    if dur then
        sh._adFed = true
        sh:SetCooldownFromDurationObject(dur, true)
    else
        sh._adFed = nil
        sh:Clear()
    end
    SH.Check(sh)
end

function SH.Clear(sh)
    sh._adUsed, sh._adFed = true, nil
    sh:Clear()
    SH.Check(sh)
end

-- The shadow runs: its own answer while plain, else the spell's flags.
function SH.Shown(sh)
    if not sh then return false end
    local v = sh:IsShown()
    if not Secret(v) then return v == true end
    local sid = sh._adSid
    if not (sh._adFed and sid) then return false end
    if sh._adKind == "totem" then return true end
    if sh._adKind == "charge" then
        local ci = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid) -- raw-id: the ID its feeder resolved and fed
        local on = ci and ci.isActive
        return not Secret(on) and on == true
    end
    local cd = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(sid) -- raw-id: the ID its feeder resolved and fed
    if not cd then return false end
    local on, en, gcd = cd.isActive, cd.isEnabled, cd.isOnGCD
    if Secret(on) or on ~= true then return false end
    if not Secret(en) and en == false then return false end
    if sh._adKind == "gcd" then return true end
    -- force (the cast that spent the last charge, which the game may still call the GCD)
    -- holds only for that moment: after it a GCD is a GCD, or the charge's return waits
    -- out every GCD pressed meanwhile
    if sh._adForce and GetTime() - (sh._adForceAt or 0) < SH.FORCE_SECS then return true end
    -- timeUntilEndOfStartRecovery is set through a real cooldown too: it never decides
    return Secret(gcd) or gcd ~= true
end

-- map = { OnShow = fn, OnHide = fn, OnCooldownDone = fn } or nil to drop them
local running, pulse = {}, nil
local pulseList = {}

-- A new Cooldown shows until its first feed, and only Feed and Clear move it: one never
-- fed (the charge side of a spell without charges) has no end to wait for and never ticks.
local function Run(sh, shown)
    running[sh] = (shown and sh._adUsed) and true or nil
end

function SH.Scripts(sh, map)
    if not SH.Scriptless() then
        for _, ev in ipairs(SH.EVENTS) do sh:SetScript(ev, map and map[ev] or nil) end
        return
    end
    for _, ev in ipairs(SH.EVENTS) do
        if sh:GetScript(ev) then sh:SetScript(ev, nil) end
    end
    sh._adOn = map
    if map then
        sh._adWas = SH.Shown(sh)
        Run(sh, sh._adWas)
    else
        running[sh], sh._adWas = nil, nil
    end
    SH.ArmPulse()
end

-- after a feed, and on each tick: the edges the scripts would have fired
function SH.Check(sh)
    local on = sh._adOn
    if not on then return end
    local now = SH.Shown(sh)
    local was = sh._adWas == true
    sh._adWas = now
    Run(sh, now)
    if now and not was then
        if on.OnShow then on.OnShow(sh) end
    elseif was and not now then
        if on.OnHide then on.OnHide(sh) end
        if on.OnCooldownDone then on.OnCooldownDone(sh) end
    end
    SH.ArmPulse()
end

function SH.Pulse()
    local n = 0
    for sh in pairs(running) do
        n = n + 1
        pulseList[n] = sh
    end
    for i = 1, n do
        local sh = pulseList[i]
        pulseList[i] = nil
        SH.Check(sh)
    end
    SH.ArmPulse()
end

function SH.ArmPulse()
    if next(running) then
        if not pulse then pulse = C_Timer.NewTicker(SH.PULSE, SH.Pulse) end
    elseif pulse then
        pulse:Cancel()
        pulse = nil
    end
end

function SH.Running() return running end
