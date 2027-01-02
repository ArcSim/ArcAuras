-- Arc Auras, all rights reserved: do not copy or adapt this code into another addon without permission.
-- One trigger's glow hides the glows of the triggers under it (NS.GlowOrder):
-- <trigger>GlowHideLower, off by default, ranked by the Effects tab's list.
--   A trigger Lua can read: the lanes under it stay off while it glows
--   (Factory.Hush and Factory.Hushed ask here).
--   A trigger on an aura is never read: each glow under it is drawn on a layer
--   of its own that goes and comes with the game's button for that aura.
-- An icon with no such switch on has no plan, and no lane asks anything.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("GlowOrder") or function(...) return CreateFrame(...) end
local C_Timer = NS.Perf and NS.Perf.Timers("GlowOrder") or C_Timer
local Events, Store = NS.Events, NS.Store

local GO = {}
NS.GlowOrder = GO
GO.attached = {}   -- [iconId] = { rec, frame }: icons with a glow on a layer of its own
GO.built = {}      -- [iconId] = { [lane .. "|" .. needs] = layer }, kept once made
GO.loadOwns = {}   -- [iconId] = { [slot] = true }: aura triggers drawn here, before the first attach
GO.inCombat = InCombatLockdown() and true or false
GO.HOLD = 0.05     -- a layer waits this long for the game to fill its buttons
GO.REACH = 64      -- how far past the icon a glow can sit, its largest size and sparkles
GO.OVER = 10       -- the buttons over the layer's highest glow

-- Each kind's list as its Effects tab shows it: state key, or key:glow where they differ.
GO.KINDS = {
    spell = "ready,usable,recharge,cooldown,unusable,nomana,range,toggle,proc,assist,warn,overlay,overlayMissing",
    item = "ready,usable,cooldown,unusable,out,warn,overlay,overlayMissing",
    trinket = "ready,cooldown,out,warn,overlay,overlayMissing",
    timer = "overlay,active:ready,inactive:cooldown,idle,warn",
    totem = "active:ready,missing:cooldown,range:totemRange,warn",
    enchant = "active:ready,missing:cooldown,noweapon:noWeapon,warn",
    ammo = "ready:stock,out,warn",
    special = "ready,cooldown,warn",
    stance = "active:ready,inactive:cooldown,warn",
}
GO.ORDERED = { spell = true, item = true, trinket = true }
GO.LANE = { ready = "ad", usable = "adu", recharge = "adrc", idle = "adidle", range = "adr", cooldown = "adcdg",
    proc = "adproc", assist = "ads", toggle = "adt", warn = "adw" }
GO.STOP = { ready = "StopReadyGlow", usable = "StopUsableGlow", recharge = "StopRechargeGlow",
    idle = "StopIdleGlow", range = "StopRangeGlow", cooldown = "StopCooldownGlow", proc = "StopProcGlow" }
for kind, list in pairs(GO.KINDS) do
    local t = {}
    for w in list:gmatch("[^,]+") do
        local key, pre = w:match("^(%w+):(%w+)$")
        t[#t + 1] = { key = key or w, pre = pre or w }
    end
    GO.KINDS[kind] = t
end

local function R(rec, k) return Store.Resolve(rec, "states", k) end
local function A(rec, k) return Store.Resolve(rec, "auraActive", k) end

-- The switch on lane L's own glow.
local function Hides(rec, L)
    if L.kind == "own" or L.kind == "phase" then return A(rec, "activeGlowHideLower") == true end
    return (L.kind == "plain" or L.kind == "xa") and R(rec, L.pre .. "GlowHideLower") == true
end

-- An aura trigger whose glow is on and whose aura is picked.
local function AuraTrig(rec, k)
    local XT = NS.ExtTriggers
    return XT.Kind(rec, k) == "aura" and XT.TakesAura(rec) and XT.AuraIDs(rec, k) ~= nil
end

-- Any switch saved on, without building anything: every restyle of every icon
-- asks. Off is the default, so only saved values are looked at.
local HIDE_FIELDS
local function AnyIn(t)
    if t == nil then return false end
    for i = 1, #HIDE_FIELDS do
        if t[HIDE_FIELDS[i]] == true then return true end
    end
    return false
end
function GO.Any(rec)
    if not GO.KINDS[rec.kind or ""] then return false end
    if not HIDE_FIELDS then
        HIDE_FIELDS = {}
        for pre in pairs(NS.Schema.GLOW_HIDES) do HIDE_FIELDS[#HIDE_FIELDS + 1] = pre .. "GlowHideLower" end
        for k = 1, NS.ExtTriggers and NS.ExtTriggers.SLOTS or 0 do
            HIDE_FIELDS[#HIDE_FIELDS + 1] = "xt" .. k .. "GlowHideLower"
        end
    end
    local own, layout, kind = Store.SavedTables(rec, "states")
    if AnyIn(own) or AnyIn(layout) or AnyIn(kind) then return true end
    return A(rec, "activeGlowHideLower") == true
end

-- The icon's glows, top first: { key (what Hushed is asked), pre, kind, k }.
-- kind: "plain", "xa" (an aura trigger), "own" (its aura's Active glow),
-- "phase" (the same while its totem or set time runs), "slot" (its aura
-- missing, a combined trigger), "stacks", "charges", "totem", "health".
function GO.Lanes(rec)
    local list = GO.KINDS[rec.kind or ""]
    if not list then return nil end
    local out = {}
    local function Add(key, pre, kind, k, miss)
        out[#out + 1] = { key = key, pre = pre, kind = kind, k = k, miss = miss }
    end
    local XT, DA = NS.ExtTriggers, NS.DriverAura
    if XT then
        for _, k in ipairs(XT.Order(rec)) do
            local kd = XT.Kind(rec, k)
            if kd == "spell" then
                Add("xt" .. k, "xt" .. k, "plain", k)
            elseif kd == "aura" and AuraTrig(rec, k) then
                Add("xt" .. k, "xt" .. k, "xa", k)
            end
        end
    end
    local over = DA ~= nil and DA.ButtonOver ~= nil and DA.ButtonOver(rec) == true
    -- a combined trigger sits under its first part's state, else under the aura's
    local slots = {}
    for k = 1, (NS.Schema.AURA_GLOW_SLOTS or 1) do
        local suf = k > 1 and tostring(k) or ""
        if A(rec, "activeGlow" .. suf) == true then
            local when = A(rec, "activeGlowWhen" .. suf)
            local st = k > 1 and A(rec, "activeGlowState" .. suf)
            local first = type(st) == "string" and st:match("[^,]+") or nil
            local conds = k > 1 and (A(rec, "activeGlowAnd" .. suf) or "") ~= ""
            if when == "parts" or (over and (when == "missing" or (when == "always" and (first or conds)))) then
                slots[#slots + 1] = { k = k, under = first or (when == "always" and "overlay" or "overlayMissing"),
                    miss = when == "missing" }
            end
        end
    end
    local byKey, done = {}, {}
    for _, w in ipairs(list) do byKey[w.key] = w end
    local function Slots(key)
        for _, s in ipairs(slots) do
            if s.under == key and not s.done then
                s.done = true
                Add("slot" .. s.k, "slot" .. s.k, "slot", s.k, s.miss)
            end
        end
    end
    local function State(key)
        if done[key] then return end
        done[key] = true
        local w = byKey[key]
        if w then
            if key == "overlay" then
                Add("overlay", "overlay", over and "own" or "phase")
            elseif w.pre == "totemRange" then
                Add("totemRange", "totemRange", "totem")
            elseif w.pre == "warn" then
                Add("warn", "warn", R(rec, "warnGlowWhen") == "petHealth" and "health" or "plain")
            elseif key ~= "overlayMissing" then
                Add(w.pre, w.pre, "plain")
            end
        elseif key:find("^stacks") then
            Add(key, key, "stacks")
        end
        Slots(key)
    end
    if GO.ORDERED[rec.kind] or over then
        local have = {}
        for _, w in ipairs(list) do
            if NS.Factory.ORDER_SPELL_KEYS[w.key] or w.key == "overlay" then have[w.key] = true end
        end
        if over then
            for n = 1, (NS.Schema.STACK_SLOTS or 1) do have["stacks" .. (n > 1 and n or "")] = true end
        end
        for _, key in ipairs(NS.Factory.OrderSeq(rec, have)) do State(key) end
    end
    for _, w in ipairs(list) do State(w.key) end
    for n = 1, (NS.Schema.CHARGE_SLOTS or 1) do
        local key = "charges" .. (n > 1 and n or "")
        Add(key, key, "charges")
    end
    for _, s in ipairs(slots) do
        if not s.done then Add("slot" .. s.k, "slot" .. s.k, "slot", s.k, s.miss) end
    end
    return out
end

-- Lane L has a glow switched on (whatever its state is now).
local function GlowOn(rec, L)
    if L.kind == "slot" then return true end
    if L.kind == "own" or L.kind == "phase" then
        return A(rec, "activeGlow") == true and A(rec, "activeGlowWhen") ~= "missing"
    end
    if L.kind == "stacks" then
        local DA = NS.DriverAura
        return A(rec, L.pre .. "Glow") == true and DA.CountGateOK ~= nil and DA.CountGateOK(rec) == true
    end
    if L.kind == "charges" then return R(rec, L.pre .. "Glow") == true and (R(rec, L.pre .. "Rule") or "any") ~= "any" end
    return R(rec, L.pre .. "Glow") == true
end

-- What lane L asks of an aura trigger T above it: true when both can be told apart in combat.
local function Covers(rec, T, L)
    local XT = NS.ExtTriggers
    -- its own aura's glow: what waits for that aura to go is never up with it
    if T.kind == "own" then return L.kind == "plain" or L.miss == true end
    if T.kind == "plain" or T.kind == "phase" then
        -- a spell's state over the aura makes the aura step aside; a trigger on another spell does not
        return not (T.k and (L.kind == "own" or L.kind == "stacks"))
    end
    if L.kind == "plain" then return true end
    if L.kind ~= "xa" then return false end
    -- two auras would have to be up at once
    if XT.AuraState(rec, T.k) == "missing" then return XT.AuraState(rec, L.k) == "missing" end
    return true
end

-- The trigger that keeps lane i from hiding the glows under it (a lane), or nil.
function GO.BlockedBy(rec, lanes, i)
    local T = lanes[i]
    -- its aura's glow in the last seconds, or for one of its auras, can't be told apart
    if T.kind == "own" and (A(rec, "activeGlowWhen") ~= "always" or (A(rec, "activeGlowFor") or 0) ~= 0) then
        return T
    end
    if T.kind == "slot" or T.kind == "stacks" or T.kind == "charges" or T.kind == "totem" or T.kind == "health" then
        return T
    end
    local XT = NS.ExtTriggers
    local miss = T.kind == "xa" and XT.AuraState(rec, T.k) == "missing"
    for j = 1, i - 1 do
        local U = lanes[j]
        if miss and U.kind == "xa" and XT.AuraState(rec, U.k) == "missing" and R(rec, U.pre .. "GlowHideLower") == true
            and GlowOn(rec, U) and not GO.BlockedBy(rec, lanes, j) then
            return U
        end
    end
    for j = i + 1, #lanes do
        if GlowOn(rec, lanes[j]) and not Covers(rec, T, lanes[j]) then return lanes[j] end
    end
    return nil
end

-- The panel's question for one trigger's switch (its glow field's prefix): the
-- key of the trigger under it whose glow it could not hide, or nil.
function GO.BlockedKey(rec, pre)
    local lanes = rec and GO.Lanes(rec)
    if not lanes then return nil end
    for i, L in ipairs(lanes) do
        if L.pre == pre then
            local b = GO.BlockedBy(rec, lanes, i)
            return b and b.key or nil
        end
    end
    return nil
end

-- The icon's own aura clears the glows on its stage: a layer of theirs has to go with it too.
local function OwnClears(rec)
    local DA = NS.DriverAura
    return DA ~= nil and DA.ButtonOver ~= nil and DA.ButtonOver(rec) == true
        and DA.NeedsEraser ~= nil and DA.NeedsEraser(rec) == true
end

-- What each switch on this icon comes to, or nil with none on (or none that can work).
function GO.Plan(rec)
    if not GO.Any(rec) then return nil end
    local lanes = GO.Lanes(rec)
    if not lanes then return nil end
    local XT = NS.ExtTriggers
    local P = { rec = rec, lanes = lanes, pos = {}, tops = {}, hide = {}, auras = {}, lit = {}, want = {},
        needs = {}, g = {} }
    for i, L in ipairs(lanes) do
        L.pos = i
        P.pos[L.key] = i
        if Hides(rec, L) and not GO.BlockedBy(rec, lanes, i) then
            if L.kind == "plain" or L.kind == "phase" then
                P.tops[L.pre] = true
                P.hide[#P.hide + 1] = L
            elseif L.kind == "own" then
                -- an aura that covers the icon hides them already
                if GlowOn(rec, L) and not NS.Factory.AuraCovers(rec) then
                    P.auras[#P.auras + 1] = { own = true, pos = i, combat = A(rec, "activeGlowCombatOnly") == true }
                end
            elseif GlowOn(rec, L) then
                P.auras[#P.auras + 1] = { k = L.k, pos = i, missing = XT.AuraState(rec, L.k) == "missing",
                    unit = XT.Unit(rec, L.k) }
            end
        end
    end
    if #P.hide == 0 and #P.auras == 0 then return nil end
    local own = #P.auras > 0 and OwnClears(rec)
    for _, L in ipairs(lanes) do
        if (L.kind == "plain" or L.kind == "xa") and GlowOn(rec, L) then
            local need, sig = nil, {}
            for _, T in ipairs(P.auras) do
                if T.pos < L.pos then
                    need = need or { lane = L, clear = {} }
                    if T.own then
                        need.own = true
                        need.ownCombat = T.combat and not own
                    elseif T.missing then
                        need.up = { k = T.k, unit = T.unit }
                    else
                        need.clear[#need.clear + 1] = { k = T.k, unit = T.unit }
                    end
                end
            end
            if need then
                if L.kind == "xa" then
                    local me = { k = L.k, unit = XT.Unit(rec, L.k) }
                    if XT.AuraState(rec, L.k) == "missing" then
                        need.clear[#need.clear + 1] = me
                    else
                        need.up = me
                    end
                elseif own then
                    need.own = true
                end
                for _, c in ipairs(need.clear) do sig[#sig + 1] = "c" .. c.unit end
                if need.up then sig[#sig + 1] = "u" .. need.up.unit end
                if need.own then
                    local DA = NS.DriverAura
                    for _, s in ipairs(DA.LaneSpecs(rec)) do
                        sig[#sig + 1] = "o" .. s.unit .. s.filter .. DA.FilterSig(s.ids)
                    end
                end
                need.sig = table.concat(sig, ";")
                P.needs[L.pre] = need
            end
        end
    end
    return P
end

local function Allowed(P, key)
    local pos = P.pos[key]
    if not pos then return true end
    for _, T in ipairs(P.hide) do
        if T.pos >= pos then break end
        if P.lit[T.pre] then return false end
    end
    return true
end
function GO.Hushed(P, key) return not Allowed(P, key) end

-- A lane's own answer in, what it draws on the icon out. A top that turned
-- re-runs every lane at once, so both glows change in the same frame.
function GO.Want(f, rec, pre, want)
    local P = f._adHush
    if f._adGlowLaneOnly ~= nil then return want end
    want = want == true
    local on = want and Allowed(P, pre)
    if P.tops[pre] and (P.lit[pre] == true) ~= on then
        P.lit[pre] = on or nil
        GO.Turn(f, rec)
        on = want and Allowed(P, pre)
    end
    if not P.g[pre] then return on end
    P.want[pre] = on
    GO.SyncLayer(f, P, pre)
    -- the game's button carries it (GO.Dress)
    if P.needs[pre].up then return false end
    return on
end

-- Every lane of the icon again, with the inputs its driver gave last.
function GO.Relight(f, rec)
    local F, P = NS.Factory, f._adHush
    if f._adOnCooldown ~= nil then
        F.UpdateGlow(f, rec, not f._adOnCooldown)
        F.UpdateUsableGlow(f, rec)
        F.UpdateCooldownGlow(f, rec)
        F.UpdateRangeGlow(f, rec)
        F.UpdateRechargeGlow(f, rec)
        F.UpdateIdleGlow(f, rec)
    end
    if f._adProcLit ~= nil then F.SetProcGlow(f, rec, f._adProcLit) end
    if NS.StateFx then NS.StateFx.Glows(f, rec) end
    for pre, D in pairs({ assist = NS.DriverAssist or false, toggle = NS.DriverToggle or false,
        warn = NS.DriverWarn or false }) do
        if D and D.frames and D.frames[f] then
            D.Apply(f, rec)
        else
            P.lit[pre] = nil
        end
    end
end

-- The looks that are no lane of the icon's.
function GO.Others(f, rec)
    local P = f._adHush
    if P then
        for pre, need in pairs(P.needs) do
            if need.lane.kind == "xa" then GO.SyncLayer(f, P, pre) end
        end
    end
    local XA, TR, DA = NS.ExtAuraTrig, NS.TotemRange, NS.DriverAura
    local a = XA and XA.attached[rec.id]
    if a and a.frame == f then XA.Sync(a) end
    a = TR and TR.attached and TR.attached[rec.id]
    if a and a.frame == f then TR.Sync(a) end
    if DA then
        if DA.MissLaneSync then DA.MissLaneSync(f, rec, DA.GlowsForCombat()) end
        if DA.GateSync then DA.GateSync(f, rec) end
    end
    if f._adPhaseGlow or f._adPhaseUp then NS.Factory.PhaseGlows(f, rec, f._adPhaseUp == true) end
    NS.Factory.ChargeGlowHush(f)
end

function GO.Turn(f, rec)
    local P = f._adHush
    if not P then return end
    if P.turning then
        P.again = true
        return
    end
    P.turning = true
    local n = 0
    repeat
        P.again = nil
        n = n + 1
        GO.Relight(f, rec)
    until not P.again or n > #P.lanes
    P.turning = nil
    GO.Others(f, rec)
end

local function Accessible(b)
    local DA = NS.DriverAura
    return DA.IsAccessible(b) == true
end

-- A glow only in combat shows with the options window open too.
function GO.Fighting()
    local E = NS.LayoutEngine
    return GO.inCombat or (E ~= nil and E.IsEditMode ~= nil and E.IsEditMode() == true)
end

local function LayerLevel(rec, pre)
    return (tonumber(R(rec, pre .. "GlowLevel")) or 7) + NS.Factory.Rise(rec)
end

-- A game button of layer g: the glow it carries, or the piece over the layer's glow.
function GO.Dress(g, lane, b)
    if not Accessible(b) then
        g.stylePending = true
        return false
    end
    b:EnableMouse(false)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", g.base, "TOPLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", g.base, "BOTTOMRIGHT", 0, 0)
    b:SetFrameStrata(g.strata)
    if lane.clears then
        b:SetFrameLevel(g.level + g.rung + GO.OVER)
        local e = b._adGoPiece
        if not e then
            e = b:CreateTexture(nil, "BACKGROUND", nil, -8)
            e:SetColorTexture(0, 0, 0, 0)
            e:SetBlendMode("DISABLE")
            b._adGoPiece = e
        end
        e:ClearAllPoints()
        e:SetAllPoints(g.reach)
        return true
    end
    b:SetFrameLevel(g.level + 1)
    b._adFlat = g.flat
    NS.Factory.SetAuraButtonGlow(b, g.rec, true, g.w, g.h, 1, nil, g.level + 1, nil, g.src)
    return true
end

local function MakeLane(g, name, unit, specs, map, clears, own)
    local DA = NS.DriverAura
    local c = DA.CreateIconContainer(unit, g.dim)
    if not c then return nil end
    local lane = { unit = unit, container = c, keys = {}, buttons = {}, lit = {}, auraMap = map,
        sig = DA.FilterSig(map), clears = clears, own = own }
    for i, s in ipairs(specs) do
        local key = name .. "_" .. i
        lane.keys[i] = { key = key, harmful = s.harmful }
        c:AddAuraSlot(key, s.filter, {
            maxFrameCount = 1,
            initializeFrame = function(b)
                lane.buttons[key] = b
                GO.Dress(g, lane, b)
            end,
            candidateFilters = DA.Cand(map),
        })
        DA.SlotOn(c, key, false)
        lane.lit[key] = false
    end
    g.lanes[#g.lanes + 1] = lane
    return lane
end

-- Its slots listen only while the layer shows (a slot switch is legal in combat).
local function Switch(lane, on)
    local DA = NS.DriverAura
    for _, s in ipairs(lane.keys) do
        if lane.lit[s.key] ~= on then
            lane.lit[s.key] = on
            DA.SlotOn(lane.container, s.key, on, s.harmful, lane.auraMap, lane.unit)
        end
    end
end

-- The layer for one lane's glow, its buttons born on it; nil while nothing can be built.
function GO.Build(rec, pre, need)
    local XA, XT, DA = NS.ExtAuraTrig, NS.ExtTriggers, NS.DriverAura
    if not (XA and DA and DA.EraserAvailable and DA.EraserAvailable() and XA.CanBuild()) then return nil end
    local flat = #need.clear > 0 or need.own == true
    local st = CreateFrame("Frame", nil, UIParent)
    st:SetSize(1, 1)
    st:SetPoint("TOP", UIParent, "TOP", 0, -80)
    if flat then st:SetFlattensRenderLayers(true) end
    st:Hide()
    st:SetAlpha(0)
    local g = { id = rec.id, pre = pre, rec = rec, need = need, stage = st, flat = flat, lanes = {},
        strata = "MEDIUM", level = 1, rung = LayerLevel(rec, pre), w = 36, h = 36,
        src = { sec = "states", pre = pre, key = "go" .. pre } }
    -- the layer itself only shows or hides; the icon's fade goes on this one
    g.dim = CreateFrame("Frame", nil, st)
    g.dim:SetAllPoints(st)
    g.base = CreateFrame("Frame", nil, g.dim)
    g.base:SetAllPoints(st)
    g.base._adFlat = flat
    g.reach = CreateFrame("Frame", nil, g.dim)
    g.reach:SetPoint("TOPLEFT", st, "TOPLEFT", -GO.REACH, GO.REACH)
    g.reach:SetPoint("BOTTOMRIGHT", st, "BOTTOMRIGHT", GO.REACH, -GO.REACH)
    GO.serial = (GO.serial or 0) + 1
    local name = "adgo" .. tostring(rec.id) .. "_" .. pre .. GO.serial
    local ok = true
    for i, c in ipairs(need.clear) do
        ok = MakeLane(g, name .. "c" .. i, c.unit, XA.FILTERS, XA.IDMap(XT.AuraIDs(rec, c.k)), true) ~= nil and ok
    end
    if need.up then
        ok = MakeLane(g, name .. "u", need.up.unit, XA.FILTERS, XA.IDMap(XT.AuraIDs(rec, need.up.k)), false) ~= nil
            and ok
    end
    if need.own then
        for i, s in ipairs(DA.LaneSpecs(rec)) do
            ok = MakeLane(g, name .. "o" .. i, s.unit, { s }, s.ids, true, true) ~= nil and ok
        end
    end
    if not ok then return nil end
    return g
end

-- The layer over its holder at the glow's own strata and level: moved only
-- while every button can follow, so the glow never ends up over them.
local function Place(g, f)
    local st, rec, pre = g.stage, g.rec, g.pre
    local XA, LE = NS.ExtAuraTrig, NS.LayoutEngine
    st:ClearAllPoints()
    st:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    st:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    if LE and LE.FollowScale then LE.FollowScale(st, f) end
    local strata = Store.GlowStrata(rec, "states", pre .. "GlowStrata")
    if strata == nil or strata == "inherit" then strata = f:GetFrameStrata() or "MEDIUM" end
    local lvl = f:GetFrameLevel()
    if type(lvl) ~= "number" or not XA.Plain(lvl) then lvl = 1 end
    local rung = LayerLevel(rec, pre)
    if g.strata == strata and g.level == lvl + rung and g.rung == rung then return end
    for _, lane in ipairs(g.lanes) do
        for _, b in pairs(lane.buttons) do
            if not Accessible(b) then
                g.stylePending = true
                return
            end
        end
    end
    g.strata, g.level, g.rung = strata, lvl + rung, rung
    st:SetFrameStrata(strata)
    st:SetFrameLevel(g.level)
    g.dim:SetFrameLevel(g.level)
    g.base:SetFrameLevel(g.level)
    g.redress = true
end

-- A restyle: the glow's look, the ids each button waits for, every button dressed.
local function Restyle(g, f)
    local XA, XT = NS.ExtAuraTrig, NS.ExtTriggers
    local rec, need = g.rec, g.need
    g.w, g.h = XA.HolderSize(f)
    g.stylePending = nil
    Place(g, f)
    local n = 0
    for _, lane in ipairs(g.lanes) do
        if not lane.own then
            n = n + 1
            local src = need.clear[n] or need.up
            local ids = src and XT.AuraIDs(rec, src.k)
            XA.Aim(lane, ids)
            if lane.aimPending == nil then lane.auraMap = XA.IDMap(ids) end
        end
        for _, b in pairs(lane.buttons) do GO.Dress(g, lane, b) end
    end
    -- an aura trigger waiting for its aura to go: its glow is ours
    if need.lane.kind == "xa" and not need.up then
        NS.Factory.SetAuraButtonGlow(g.base, rec, true, g.w, g.h, 1, nil, g.level, nil, g.src)
    end
    g.redress = nil
end

local function Reveal(g)
    g.holding = nil
    g.stage:SetAlpha(g.on and 1 or 0)
end

-- One layer to what its lane wants now.
function GO.SyncLayer(f, P, pre)
    local g = P.g[pre]
    if not g then return end
    local need, F = P.needs[pre], NS.Factory
    local want = P.want[pre] == true
    local fade = 1
    if need.lane.kind == "xa" then
        want = Allowed(P, pre)
        fade = NS.ExtAuraTrig.ShownAlpha(f)
    end
    local on = want and f:IsVisible() == true and (not g.flat or F.HoldsPicture(g.stage))
    Place(g, f)
    if g.redress then Restyle(g, f) end
    local ea = f:GetEffectiveAlpha()
    if type(ea) ~= "number" or not NS.ExtAuraTrig.Plain(ea) then ea = 1 end
    g.dim:SetAlpha(ea * fade)
    -- its own aura steps aside for a state ranked over it, or its totem
    local own = on and not (f._adAuraAside or f._adPhaseUp or (need.ownCombat and not GO.Fighting()))
    for _, lane in ipairs(g.lanes) do
        if lane.own then Switch(lane, own) else Switch(lane, on) end
    end
    if on ~= (g.on == true) then
        g.on = on
        if on and g.flat then
            g.holding = true
            C_Timer.After(GO.HOLD, function() Reveal(g) end)
        end
        g.stage:SetShown(on)
    end
    g.stage:SetAlpha(on and not g.holding and 1 or 0)
end

local function ParkLayer(g)
    g.on = false
    for _, lane in ipairs(g.lanes) do Switch(lane, false) end
    g.stage:SetAlpha(0)
    g.stage:Hide()
    NS.Factory.HoldPicture(g.stage, false)
end

-- A lane's glow off wherever it draws now, so its next start picks its new home.
local function StopLane(f, pre)
    local F = NS.Factory
    if GO.STOP[pre] then
        F[GO.STOP[pre]](f)
    elseif pre == "assist" then
        if NS.DriverAssist then NS.DriverAssist.Stop(f) end
    elseif pre == "toggle" then
        if NS.DriverToggle then NS.DriverToggle.Stop(f) end
    elseif pre == "warn" then
        if NS.DriverWarn then NS.DriverWarn.Stop(f) end
    elseif f._adSfGlow and f._adSfGlow[pre] then
        F.StopGlowLane(f, "adsf_" .. pre)
        f._adSfGlow[pre] = nil
    end
end

-- The frame's layers: what left parks, what came takes its picture and its lane.
local function Wear(f, use)
    local was = f._adGlowLayers or {}
    for pre, g in pairs(was) do
        if not (use and use[pre] == g) then
            StopLane(f, pre)
            ParkLayer(g)
        end
    end
    local faces
    if use then
        for pre, g in pairs(use) do
            if was[pre] ~= g then StopLane(f, pre) end
            if g.need.lane.kind == "plain" and not g.need.up then
                faces = faces or {}
                faces[GO.LANE[pre] or ("adsf_" .. pre)] = g.base
            end
        end
    end
    f._adGlowFaces = faces
    f._adGlowLayers = use
end

-- The layers this icon's plan needs, built out of combat only; one that can't
-- be (combat, no room) leaves its glow where it was.
function GO.Ensure(a)
    local f, rec = a.frame, a.rec
    local P = f._adHush
    a.pending = nil
    local use
    if P then
        for pre, need in pairs(P.needs) do
            GO.built[rec.id] = GO.built[rec.id] or {}
            local store, sig = GO.built[rec.id], pre .. "|" .. need.sig
            local g = store[sig]
            if not g then
                g = GO.Build(rec, pre, need)
                store[sig] = g
                if not g then a.pending = true end
            end
            if g then
                g.rec, g.need = rec, need
                if not g.flat or NS.Factory.HoldPicture(g.stage, true) then
                    use = use or {}
                    use[pre] = g
                end
            end
        end
    end
    Wear(f, use)
    if P then P.g = use or {} end
    if use then
        for _, g in pairs(use) do
            Restyle(g, f)
            if g.stylePending then a.pending = true end
        end
    end
end

-- Aura trigger k's own glow is drawn here (Drivers\AD_ExtAuraTrig.lua leaves it out).
function GO.Owns(rec, k)
    local a = GO.attached[rec.id]
    if a then
        local P = a.frame._adHush
        return P and P.g["xt" .. k] ~= nil
    end
    local L = GO.loadOwns[rec.id]
    return L ~= nil and L[k] == true
end

-- A restyle reads the settings again; what glowed keeps counting through it.
function GO.Style(f, rec)
    local old = f._adHush
    local P = GO.Plan(rec)
    if not (P or old) then return end
    if P and old and old.rec == rec then
        for pre in pairs(P.tops) do P.lit[pre] = old.lit[pre] end
        for pre in pairs(P.needs) do P.want[pre] = old.want[pre] end
    end
    f._adHush = P or false
    local a = GO.attached[rec.id]
    if a and a.frame == f then
        if P and next(P.needs) then
            a.rec = rec
            GO.Ensure(a)
        else
            GO.Detach(rec.id)
        end
    end
    f._adHushTurned = true
end

-- The end of a restyle, once every lane was painted by its own driver.
function GO.Settle(f, rec)
    if not f._adHushTurned then return end
    f._adHushTurned = false
    if f._adHush then GO.Turn(f, rec) else GO.Others(f, rec) end
end

local function HookHolder(f)
    if f._adGOHooked then return end
    f._adGOHooked = true
    local function sync(self)
        local a = GO.attached[self._adRecId]
        if a and a.frame == self then GO.SyncAll(a) end
    end
    f:HookScript("OnHide", sync)
    f:HookScript("OnShow", sync)
end

function GO.SyncAll(a)
    local P = a.frame._adHush
    if not P then return end
    for pre in pairs(P.g) do GO.SyncLayer(a.frame, P, pre) end
end

function GO.OnEvent(ev)
    GO.inCombat = ev == "PLAYER_REGEN_DISABLED"
    if GO.inCombat then
        for _, a in pairs(GO.attached) do GO.SyncAll(a) end
        return
    end
    -- what waited on combat or secrecy: builds, ids, buttons
    for _, a in pairs(GO.attached) do
        GO.Ensure(a)
        GO.Turn(a.frame, a.rec)
    end
end

function GO.EnsureEvents()
    if GO.live then return end
    GO.live = true
    GO.inCombat = InCombatLockdown() and true or false
    for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
        Events.On(e, "adgloworder", GO.OnEvent)
    end
    if not GO.heard then
        GO.heard = true
        -- a group, layout or condition fade reaches the layers
        Events.OnMessage("AD_VISIBILITY", "adgloworder", function()
            for _, a in pairs(GO.attached) do GO.SyncAll(a) end
        end)
    end
end

-- After the icon's own driver, before its aura triggers (Drivers\AD_DriverCooldown.lua).
function GO.Attach(rec, f)
    local P = f._adHush
    GO.loadOwns[rec.id] = nil
    if not (P and next(P.needs)) then
        if GO.attached[rec.id] then GO.Detach(rec.id) end
        return
    end
    local a = GO.attached[rec.id] or {}
    if a.frame and a.frame ~= f then Wear(a.frame, nil) end
    GO.attached[rec.id] = a
    a.rec, a.frame = rec, f
    GO.EnsureEvents()
    HookHolder(f)
    GO.Ensure(a)
    GO.Turn(f, rec)
end

function GO.Detach(id)
    local a = GO.attached[id]
    if not a then return end
    GO.attached[id] = nil
    Wear(a.frame, nil)
    if a.frame._adHush then a.frame._adHush.g = {} end
    if next(GO.attached) or not GO.live then return end
    GO.live = false
    for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
        Events.Off(e, "adgloworder")
    end
end

-- A frame back in the pool.
function GO.Drop(f)
    if f._adGlowLayers then Wear(f, nil) end
    f._adHush, f._adHushTurned = false, false
end

-- Load-window prebuild (AD_Init): the layers of every saved icon that can load
-- here, parked, legal even on a reload into combat or an instance.
function GO.PreBuild()
    local XA, DA = NS.ExtAuraTrig, NS.DriverAura
    if not (XA and DA and DA.IsAvailable and DA.IsAvailable() and Store.EachRecord) then return end
    XA.inLoad = true
    Store.EachRecord(function(id, rec)
        if rec.type ~= "icon" or rec.kind == "aura" or Store.NeverLoadsHere(rec) then return end
        local P = GO.Plan(rec)
        if not P then return end
        for pre, need in pairs(P.needs) do
            GO.built[id] = GO.built[id] or {}
            local sig = pre .. "|" .. need.sig
            GO.built[id][sig] = GO.built[id][sig] or GO.Build(rec, pre, need)
            if need.lane.kind == "xa" and GO.built[id][sig] then
                GO.loadOwns[id] = GO.loadOwns[id] or {}
                GO.loadOwns[id][need.lane.k] = true
            end
        end
    end)
    XA.inLoad = false
end
