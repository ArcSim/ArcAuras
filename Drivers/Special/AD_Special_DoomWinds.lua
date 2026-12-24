-- AD_Special_DoomWinds: the Doom Winds tracker, a 600-card deck of Maelstrom Weapon stacks holding 3 procs (12.2: a chance rising with the Maelstrom spent since the last Doom Winds), read off a Nature wolf's arrival (the wolf path) or the Cooldown Manager's Doom Winds item frame (the CDM path).
-- Registers "dw" on the Special hub; the shared MSW engine's consumes draw; a record's driver.forceCDM picks the CDM path while a wolf talent is taken. Every branch, window and order is ProcTracker's deck file.
-- frame.auraInstanceID is secret even in the open world, so the CDM path keys off which callback fires plus a plain nil-check; it reads Blizzard fields only and hooks frames.
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("Special_DoomWinds") or C_Timer   -- /arcperf times what they run
local hooksecurefunc = NS.Perf and NS.Perf.Hooks("Special_DoomWinds") or hooksecurefunc
if NS.IsForever == true then return end
local SP = NS.Special
if not SP then return end
local Tr = SP.Tr

local DW_CDM_ID = 82621
local DW_CAST_ID = 384352
local DW_ICON = 1035054
local DECK_SIZE = 600
local DECK_PROCS = 3
-- Crackling Surge, the Nature wolf's own buff: a Sundering fire wolf never carries it
local WOLF_MARKER_ID = 224127
local RT_NODE_ID = 94889     -- Rolling Thunder
local FS_NODE_ID = 109194    -- Feral Spirit
-- measured wolf arrivals land 85 to 138 ms after the spend; never shrink this
local WOLF_WINDOW = 0.25
-- a re-set this soon after a clear is the Cooldown Manager rebuilding, not a proc
local FLAP_WINDOW = 0.5
local ASC_NODE_ID = 92219
local ASC_ENTRY_ID = 114291
-- the two IDs an Ascendance press can report, as the Maelstrom engine reads them
local ASC_SPELL_ID = 114051
local ASC_BUFF_ID = 114049
local CDM_VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer", "EssentialCooldownViewer", "UtilityCooldownViewer" }
local CDM_OWNER = "ArcAurasSpecialDW"

local dwTotalStacks = 0
local dwDeckNumber = 1
local dwDeckProcs = 0
local dwPrevProcs = 0
local dwViolations = 0
local dwGainCount = 0
local dwSnapTotal = 0
local dwLastAuraInstID = nil
local dwAuraActive = false
local dwLastClearedAt = 0
local dwCDMFrame = nil
local dwProcThisConsume = false
local dwLastProcTime = 0
local hardCastBuf = {}
local dwEnabled = false
-- talented once this session: ProcTracker's deck registration, sticky from then on
local registered = false
local armed = false
local wolfMode = false
local wolfWatchUntil = 0
local wolfFired = false
local rehookPending = false
local MSW = nil

-- 12.2 has no deck: a spender rolls once, at RISE_CAST % per stack it uses plus RISE_SPENT % per
-- stack spent since the last Doom Winds (s). A proc and pressing Ascendance both start s again.
-- Doom Winds lasts RISE_UP s from the proc (the wolves): a spend inside it never procs and adds
-- nothing. n (spends since) is shown, exp (procs the rule expected) is for the probe.
local IS_122 = ((select(4, GetBuildInfo()) or 0) >= 120200)
local RISE_CAST, RISE_SPENT, RISE_BAR, RISE_UP = 2, 1, 20, 4
local rise = { s = 0, n = 0, procs = 0, exp = 0, last = nil }

-- the chance (0 to 100) that a spend of k stacks procs now
local function RiseChance(k)
    if k <= 0 then return 0 end
    return math.min(100, RISE_CAST * k + RISE_SPENT * rise.s)
end

local function RiseAdvance(n)
    if not IS_122 then return end
    if not (rise.last and GetTime() - rise.last < RISE_UP) then
        rise.n = rise.n + 1
        rise.exp = rise.exp + RiseChance(n) / 100
        rise.s = rise.s + n
    end
    -- a dev probe logs the tracker's own spends and procs, never its own guesses
    if EventRegistry and EventRegistry.TriggerEvent then EventRegistry:TriggerEvent("ArcAuras.DWSpend", n, rise.s) end
end

-- no spend can proc now: Doom Winds or Ascendance is up
local function RiseLocked()
    if rise.last and GetTime() - rise.last < RISE_UP then return true end
    return MSW ~= nil and MSW.IsAscActive() == true
end

local function Repaint() SP.Update("dw") end

local function RiseGain()
    if not IS_122 then return end
    local at = rise.s
    rise.s, rise.n, rise.procs, rise.last = 0, 0, rise.procs + 1, GetTime()
    -- a beat past the end, so the display never reads the last moment of it
    C_Timer.After(RISE_UP + 0.05, Repaint)
    if EventRegistry and EventRegistry.TriggerEvent then EventRegistry:TriggerEvent("ArcAuras.DWProc", at, rise.procs, rise.exp) end
end

-- Ascendance brings its own Doom Winds: the count starts again, and no proc is counted
local function RiseAscended()
    if not IS_122 then return end
    rise.s, rise.n = 0, 0
    SP.Update("dw")
end

-- no deck on 12.2: the Riptide counter's shape (the chance in the middle, spends since
-- the last proc above it), never spent, no violations
local function RiseRead(drv)
    local spend = SP.SpendOf(drv)
    local n = rise.n
    local whole = math.floor(n)
    return {
        pos = whole, size = RISE_BAR, left = RISE_BAR - math.min(whole, RISE_BAR), drawn = math.min(n, RISE_BAR),
        procs = 0, max = 1, procsLeft = 1, count = whole, totalProcs = rise.procs,
        chance = RiseChance(spend), noProc = RiseLocked(), viol = 0, deck = 1,
        exp = ("%.1f"):format(rise.exp), expN = rise.exp, nRaw = n,
    }
end

-- An icon or bar made for the 12.1 deck takes the counter's texts on 12.2: only the
-- deck's own templates change, a text the player wrote stays.
local DECK_COUNT = { ["{procsLeft}"] = true, ["{procs}"] = true, ["{procsLeft}/{max}"] = true, ["{procs}/{max}"] = true }
local DECK_POS = { ["{left}"] = true, ["{drawn}"] = true, ["{pos}"] = true, ["{left}/{size}"] = true,
    ["{drawn}/{size}"] = true }
local function ConvertTexts(rec)
    local Store = NS.Store
    local function Swap(sec, key, set, to)
        local v = Store.Resolve(rec, sec, key)
        if type(v) == "string" and set[v] then Store.SetOverride(rec, sec, key, to) end
    end
    if rec.barKind == "special" then
        Swap("deck", "posTemplate", DECK_POS, "")
        Swap("deck", "procTemplate", DECK_COUNT, "")
        return
    end
    Swap("label", "labelText4", DECK_COUNT, "{count}")
    Swap("special", "stackTemplate", DECK_POS, "")
    -- the chance now sits in the middle: never twice
    local st = Store.Resolve(rec, "special", "stackTemplate")
    if st == nil or st == "" then Swap("label", "labelText5", { ["{chance}"] = true }, "") end
    Swap("label", "labelText6", { ["{viol}"] = true }, "")
end

-- every sync: cheap (talent edges only) and it catches a deck icon imported since
-- The 12.2 test trackers are gone: an icon or bar still naming one can never show anything.
local RETIRED = { dw90 = true, dw135 = true, dw180 = true, dwrise = true }
local function DropRetired()
    local Store = NS.Store
    if not (Store and Store.EachRecord and Store.Delete) then return end
    local gone = {}
    Store.EachRecord(function(id, rec)
        local d = type(rec) == "table" and rec.driver
        if type(d) == "table" and RETIRED[d.tracker or d.special or ""] then gone[#gone + 1] = id end
    end)
    for _, id in ipairs(gone) do Store.Delete(id) end
end

local function ConvertRecords()
    DropRetired()
    if not IS_122 then return end
    local Store = NS.Store
    if not (Store and Store.EachRecord and Store.Resolve and Store.SetOverride) then return end
    Store.EachRecord(function(_, rec)
        local d = type(rec) == "table" and rec.driver
        if type(d) == "table" and (d.tracker or d.special) == "dw" then ConvertTexts(rec) end
    end)
end

local function BufPush(buf)
    buf[#buf + 1] = GetTime()
    if #buf > 10 then table.remove(buf, 1) end
end

local function BufCheck(buf, window)
    local now = GetTime()
    for i = #buf, 1, -1 do
        if (now - buf[i]) <= window then return true end
        if (now - buf[i]) > window then table.remove(buf, i) end
    end
    return false
end

-- true (same), false (different, or nothing stored) or nil (a side secret); with
-- nothing stored the flap test never runs, exactly as in ProcTracker
local function SameAuraID(a, b)
    if a == nil or b == nil then return false end
    if issecretvalue and (issecretvalue(a) or issecretvalue(b)) then return nil end
    return a == b
end

-- a stored secret would poison every later compare into unknowable
local function StorableAID(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function AdvanceDeck(n)
    local before = dwTotalStacks
    dwTotalStacks = dwTotalStacks + n
    local db = math.floor(before / DECK_SIZE)
    local da = math.floor(dwTotalStacks / DECK_SIZE)
    if da > db then
        dwPrevProcs = dwDeckProcs
        dwDeckProcs = 0
        dwDeckNumber = da + 1
        if dwPrevProcs ~= DECK_PROCS then dwViolations = dwViolations + 1 end
    end
    RiseAdvance(n)
end

local function OnDWGain()
    if not dwEnabled then return end
    local now = GetTime()
    if now == dwLastProcTime then return end
    if dwProcThisConsume then return end
    dwProcThisConsume = true
    dwGainCount = dwGainCount + 1
    dwLastProcTime = now
    local snapDeck = math.floor(dwSnapTotal / DECK_SIZE)
    local currDeck = math.floor(dwTotalStacks / DECK_SIZE)
    local rolledOver = currDeck > snapDeck
    if rolledOver and dwDeckNumber > 1 and dwPrevProcs < DECK_PROCS then
        -- the spend that crossed the boundary procced: the closed deck gets it
        dwPrevProcs = dwPrevProcs + 1
        if dwPrevProcs == DECK_PROCS and dwViolations > 0 then
            dwViolations = dwViolations - 1
        end
    else
        dwDeckProcs = dwDeckProcs + 1
    end
    RiseGain()
    SP.Proc("dw")
    SP.Update("dw")
end

-- the hard-cast buffer is pruned on every check, so it runs first
local function GateGain()
    if BufCheck(hardCastBuf, 0.5) then return end
    if NS.SpecialMSW.IsAscActive() then return end
    OnDWGain()
end

local function OnWolfSUC(sid)
    if GetTime() > wolfWatchUntil then return end
    if wolfFired then return end
    if SP.SpellID(sid) ~= WOLF_MARKER_ID then return end
    wolfFired = true
end

-- Opened by a spend, the only thing that rolls the deck. Ascendance's own
-- Doom Winds never opens one, a hard cast is filtered by GateGain, and a
-- Sundering wolf carries the wrong buff. The event listens while a window is
-- open, and a window outlives a stop, as ProcTracker's always-on watcher did.
local function WolfWindowOpen()
    if not wolfMode then return end
    wolfFired = false
    wolfWatchUntil = GetTime() + WOLF_WINDOW
    SP.Listen("SPELL_UPDATE_COOLDOWN", "dw_wolf", OnWolfSUC)
    C_Timer.After(WOLF_WINDOW, function()
        wolfWatchUntil = 0
        SP.Unlisten("SPELL_UPDATE_COOLDOWN", "dw_wolf")
        if not (dwEnabled and wolfMode) then return end
        if wolfFired then GateGain() end
    end)
end

-- From 12.2 the Cooldown Manager's frames refuse addon code while auras are
-- secret: asked first, as the aura driver asks its buttons (the path then
-- counts nothing until they open).
local function Open(f)
    if type(f) ~= "table" then return false end
    local can = f.CanBeAccessedInContext
    if type(can) ~= "function" then return true end
    return can(f) ~= false
end

-- Which callback fires is the signal: Blizzard calls OnAuraInstanceInfoSet
-- only when its own compare saw a different instance; OnUnitAuraAddedEvent
-- fires on every active frame for any added batch and only resyncs here.
local function HookDWFrame(frame)
    if frame._arcSpecialDWHooked then return end
    frame._arcSpecialDWHooked = true

    hooksecurefunc(frame, "OnAuraInstanceInfoSet", function(self)
        if self ~= dwCDMFrame or not Open(self) then return end
        local instID = self.auraInstanceID
        if not instID then return end
        local same = SameAuraID(instID, dwLastAuraInstID)
        if same == true then return end
        if same == nil and (GetTime() - dwLastClearedAt) <= FLAP_WINDOW then return end
        dwAuraActive = true
        dwLastAuraInstID = StorableAID(instID)
        if wolfMode then return end
        GateGain()
    end)

    hooksecurefunc(frame, "OnAuraInstanceInfoCleared", function(self)
        if self ~= dwCDMFrame or not Open(self) then return end
        dwAuraActive = false
        dwLastClearedAt = GetTime()
        -- the last id stays: a flap is a clear then a set of the same instance
    end)

    hooksecurefunc(frame, "OnUnitAuraAddedEvent", function(self)
        if self ~= dwCDMFrame or not Open(self) then return end
        local instID = self.auraInstanceID
        if not instID then return end
        if dwAuraActive then return end
        dwAuraActive = true
        dwLastAuraInstID = StorableAID(instID)
    end)

    hooksecurefunc(frame, "OnUnitAuraUpdatedEvent", function(self)
        if self ~= dwCDMFrame or not Open(self) then return end
        local instID = self.auraInstanceID
        if not instID then return end
        if not dwAuraActive then
            dwAuraActive = true
            dwLastAuraInstID = StorableAID(instID)
            return
        end
        -- the buff's own instance refreshed while up: a back-to-back proc
        local same = SameAuraID(instID, dwLastAuraInstID)
        if same == false then dwLastAuraInstID = StorableAID(instID) end
        if wolfMode then return end
        GateGain()
    end)
end

-- Every viewer's item frames share the aura callbacks, and the player may
-- keep Doom Winds in any of them.
local function FindDWCDMFrame()
    for _, viewerName in ipairs(CDM_VIEWERS) do
        local viewer = _G[viewerName]
        if viewer and viewer.itemFramePool then
            for frame in viewer.itemFramePool:EnumerateActive() do
                if Open(frame) and frame.cooldownID == DW_CDM_ID then return frame end
            end
        end
    end
    return nil
end

local function RehookDWCDMFrame()
    if dwCDMFrame and Open(dwCDMFrame) and dwCDMFrame.cooldownID ~= DW_CDM_ID then
        dwCDMFrame = nil
    end
    local frame = FindDWCDMFrame()
    if frame then
        if frame ~= dwCDMFrame then
            dwCDMFrame = frame
            frame._arcSpecialDWHooked = nil
            -- a rebind is not a gain: resync the state without counting
            dwAuraActive = Open(frame) and frame.auraInstanceID ~= nil
        end
        HookDWFrame(frame)
    end
end

-- a Cooldown Manager settings change re-deals its frames: rebind now and once
-- more a second later, while this deck reads the Cooldown Manager
local function ScheduleRehook()
    if not registered or rehookPending then return end
    rehookPending = true
    if not wolfMode then RehookDWCDMFrame() end
    SP.Update("dw")
    C_Timer.After(1.0, function()
        rehookPending = false
        if not wolfMode then RehookDWCDMFrame() end
        SP.Update("dw")
    end)
end

local function OnMSWConsumed(stacksSpent, spenderID, ascActive)
    if not dwEnabled then return end
    -- the deck is frozen while Ascendance runs
    if ascActive then return end
    dwSnapTotal = dwTotalStacks
    AdvanceDeck(stacksSpent)
    dwProcThisConsume = false
    WolfWindowOpen()
    SP.Update("dw")
end

local function OnCast(unit, _, spellArg)
    if SP.Plain(unit) ~= "player" then return end
    local sid = SP.SpellID(spellArg)
    if not sid then return end
    if sid == DW_CAST_ID then BufPush(hardCastBuf) end
    if sid == ASC_SPELL_ID or sid == ASC_BUFF_ID then RiseAscended() end
end

local function OnOverrideUpdated()
    RehookDWCDMFrame()
end

-- the Cooldown Manager's icon only while the game's Cooldown Manager is on
local function ForceCDM()
    local A = NS.Anchor
    if A and A.CDMOff and A.CDMOff() then return false end
    return SP.Flag("dw", "forceCDM")
end

local WOLF_TALENTS = {
    { node = RT_NODE_ID, name = "Rolling Thunder" },
    { node = FS_NODE_ID, name = "Feral Spirit" },
}

-- the name of the talent supplying the wolf, or nil
local function ActiveWolfTalent()
    for _, t in ipairs(WOLF_TALENTS) do
        local ni = SP.NodeInfo(t.node)
        if ni and (ni.activeRank or 0) > 0 then
            if ni.subTreeID == nil or ni.subTreeActive == true then return t.name end
        end
    end
    return nil
end

local function HasWolfTalent()
    return ActiveWolfTalent() ~= nil
end

-- the choice node shared with Deeply Rooted Elements: Ascendance's entry only
local function IsDWTalented()
    local ni = SP.NodeInfo(ASC_NODE_ID)
    if not ni or (ni.activeRank or 0) == 0 then return false end
    local activeEntryID = ni.activeEntry and ni.activeEntry.entryID
    return activeEntryID == ASC_ENTRY_ID
end

local function OnEnable()
    dwEnabled = true
    wolfMode = HasWolfTalent() and not ForceCDM()
    MSW.Subscribe("OnConsumed", OnMSWConsumed)
    if IS_122 then MSW.Subscribe("OnAscendance", Repaint) end
    RehookDWCDMFrame()
    C_Timer.After(1, function() RehookDWCDMFrame(); SP.Update("dw") end)
    C_Timer.After(3, function() RehookDWCDMFrame(); SP.Update("dw") end)
    MSW.InitFromLive()
end

local function TryRegister()
    if registered or not IsDWTalented() then return end
    registered = true
    OnEnable()
end

-- the talent API is not ready on a zone change: leave the state alone then
local function ApplyTalentVisibility()
    if not registered then return end
    if not SP.ConfigID() then return end
    local talented = IsDWTalented()
    local wantWolf = talented and HasWolfTalent() and not ForceCDM()
    if wantWolf ~= wolfMode then wolfMode = wantWolf end
    if not wolfMode then RehookDWCDMFrame() end
    local track = talented and SP.Wanted("dw")
    if not track then
        dwEnabled = false
        MSW.Unsubscribe("OnConsumed", OnMSWConsumed)
        MSW.Unsubscribe("OnAscendance", Repaint)
    else
        dwEnabled = true
        MSW.Subscribe("OnConsumed", OnMSWConsumed)
        if IS_122 then MSW.Subscribe("OnAscendance", Repaint) end
        MSW.InitFromLive()
    end
end

local function Sync()
    MSW = NS.SpecialMSW
    ConvertRecords()
    TryRegister()
    ApplyTalentVisibility()
end

-- ProcTracker listens for these from load whether the deck counts or not; from
-- the first start on, so a stop and a start never lose a hard cast or a rebind
local function Start()
    MSW = NS.SpecialMSW
    if armed then return end
    armed = true
    SP.Listen("UNIT_SPELLCAST_SUCCEEDED", "dw", OnCast)
    SP.Listen("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", "dw", OnOverrideUpdated)
    local ER = EventRegistry
    if ER and ER.RegisterCallback then
        ER:RegisterCallback("CooldownViewerSettings.OnDataChanged", ScheduleRehook, CDM_OWNER)
    end
end

-- nothing reads the deck any more: it stops drawing, its open windows run out
local function Stop()
    dwEnabled = false
    if MSW then
        MSW.Unsubscribe("OnConsumed", OnMSWConsumed)
        MSW.Unsubscribe("OnAscendance", Repaint)
    end
end

local function Read(drv)
    if IS_122 then
        local r = RiseRead(drv)
        r.cdmWarn = false
        return r
    end
    local pos = dwTotalStacks % DECK_SIZE
    return {
        pos = pos, size = DECK_SIZE, left = DECK_SIZE - pos, drawn = pos,
        procs = dwDeckProcs, max = DECK_PROCS, procsLeft = DECK_PROCS - dwDeckProcs,
        chance = SP.SpendChance(DECK_SIZE, DECK_PROCS, pos, dwDeckProcs, drv),
        viol = dwViolations, deck = dwDeckNumber,
        -- on the Cooldown Manager path with no Doom Winds icon bound, no proc counts
        cdmWarn = dwEnabled and not wolfMode and not (dwCDMFrame ~= nil
            and (not Open(dwCDMFrame) or dwCDMFrame.cooldownID == DW_CDM_ID)),
    }
end

local function Reset()
    dwTotalStacks = 0
    dwDeckNumber = 1
    dwDeckProcs = 0
    dwPrevProcs = 0
    dwViolations = 0
    dwGainCount = 0
    dwSnapTotal = 0
    dwLastAuraInstID = nil
    dwAuraActive = dwCDMFrame ~= nil and Open(dwCDMFrame) and dwCDMFrame.auraInstanceID ~= nil
    dwProcThisConsume = false
    dwLastProcTime = 0
    rise.s, rise.n, rise.procs, rise.exp, rise.last = 0, 0, 0, 0, nil
    hardCastBuf = {}
    wolfFired = false
    wolfWatchUntil = 0
    SP.Unlisten("SPELL_UPDATE_COOLDOWN", "dw_wolf")
    SP.Update("dw")
end

local function Save()
    if IS_122 then
        if rise.s == 0 and rise.procs == 0 then return nil end
        return { rise = { s = rise.s, n = rise.n, procs = rise.procs, exp = rise.exp } }
    end
    if dwTotalStacks == 0 and dwDeckProcs == 0 and dwViolations == 0 and dwGainCount == 0 then return nil end
    return { total = dwTotalStacks, deck = dwDeckNumber, procs = dwDeckProcs, prev = dwPrevProcs,
        viol = dwViolations, gains = dwGainCount }
end

local function Load(t)
    if type(t) ~= "table" then return end
    if IS_122 then
        -- a 12.1 deck saved before the patch means nothing to the 12.2 rule
        local v = type(t.rise) == "table" and t.rise or {}
        rise.s, rise.n, rise.procs, rise.exp = tonumber(v.s) or 0, tonumber(v.n) or 0, tonumber(v.procs) or 0,
            tonumber(v.exp) or 0
        return
    end
    dwTotalStacks = tonumber(t.total) or 0
    dwDeckNumber = tonumber(t.deck) or 1
    dwDeckProcs = tonumber(t.procs) or 0
    dwPrevProcs = tonumber(t.prev) or 0
    dwViolations = tonumber(t.viol) or 0
    dwGainCount = tonumber(t.gains) or 0
    dwSnapTotal = dwTotalStacks
end

local function CDMTracking()
    if not dwCDMFrame then return false end
    if not Open(dwCDMFrame) then return true end
    return dwCDMFrame.cooldownID == DW_CDM_ID
end

local function Status()
    if not dwEnabled then return Tr("not talented") end
    if wolfMode then
        local wolf = ActiveWolfTalent()
        return Tr("wolf path (%s)"):format(wolf and Tr(wolf) or Tr("wolf talent"))
    end
    return CDMTracking() and Tr("Cooldown Manager path, bound") or Tr("Cooldown Manager path, no Doom Winds icon found")
end

SP.Register({
    id = "dw", name = "Doom Winds", class = "SHAMAN", specs = { 263 },
    talentGate = { node = ASC_NODE_ID, entry = ASC_ENTRY_ID },
    icon = DW_ICON, size = IS_122 and RISE_BAR or DECK_SIZE, procs = (not IS_122) and DECK_PROCS or nil,
    cap = IS_122 and RISE_BAR or nil,
    -- its reads say when nothing can proc (noProc): the editors offer what the chance shows then
    noProcWindow = IS_122 or nil,
    isTimer = false, bar = true, sound = true, chanceSpend = true, chanceForecast = false, viol = not IS_122,
    words = IS_122 and { pos = "Proc chance", procs = "Spends since last proc" }
        or { pos = "Deck position", procs = "Proc count" },
    tokens = IS_122 and { "chance", "count", "pos", "size" } or SP.DECK_TOKENS,
    labels = IS_122 and { "{count}" } or { "{procsLeft}", "{chance}", "{viol}" },
    stack = IS_122 and "{chance}" or "{left}",
    -- the 12.2 rule is fitted to PTR logs, not read from the game: the editors say so
    note = IS_122 and "Experimental, 12.2: the chance climbs with each Maelstrom Weapon spend since the last proc." or nil,
    anchorPresets = {
        cdm = {
            { id = 12821, name = "Ascendance (cooldown icon)" },
            { id = 13163, name = "Ascendance (buff icon)" },
            { id = 82621, name = "Doom Winds (buff icon)" },
        },
        action = { { name = "Ascendance", ids = { 114051, 384352 } } },
    },
    driverFlags = { "forceCDM" },
    -- ProcTracker's talent frame for this deck, plus its login pass
    syncEvents = { TRAIT_CONFIG_UPDATED = true, PLAYER_TALENT_UPDATE = true, ACTIVE_COMBAT_CONFIG_CHANGED = true,
        ACTIVE_TALENT_GROUP_CHANGED = true, PLAYER_LOGIN = true },
    Gate = IsDWTalented, Read = Read, Start = Start, Stop = Stop, Sync = Sync, Reset = Reset,
    Save = Save, Load = Load, Status = Status,
    CDMTracking = CDMTracking, CanSkipCDM = HasWolfTalent, SkipCDMReason = ActiveWolfTalent,
    Reverify = RehookDWCDMFrame,
})
