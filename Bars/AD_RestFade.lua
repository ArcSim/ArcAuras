-- AD_RestFade: a resource bar faded while its power is at rest, full or empty.
-- Owns the bar shell's opacity on resource bars and the combat edge that brings the bar back; the bars runtime calls in through Bars.Rest when it sets up, refreshes or releases one.
-- Power that reads secret is never compared: a curve gives the opacity at rest, and the layers over the bar that sit outside its shell take their own answer through Rest.Of.
local ADDON, NS = ...
local Bars = NS.Bars
local K = Bars and Bars.Kit
if not (K and K.CurveValue and K.ResourceCurrent and NS.Events) then return end
local Events = NS.Events

local RF = {}
Bars.Rest = RF

RF.KEY = "adbarsrest"
RF.EPS = 0.0005       -- this near full or empty counts as there, on a curve
RF.curves = {}
RF.inCombat = (InCombatLockdown and InCombatLockdown()) == true

local function Plain(v)
    return type(v) == "number" and not (issecretvalue and issecretvalue(v))
end

-- where the bar's power rests: "full" or "empty"
function RF.End(e)
    local w = K.R(e.rec, "behavior", "restWhen")
    if w == "full" or w == "empty" then return w end
    return NS.Schema.REST_FULL[e.powerType] and "full" or "empty"
end

-- The opacity over the power's share: `a` off rest, that times `lo` at rest.
-- `a` in whole percent, so a gliding fade can only ask for so many curves.
function RF.Curve(fin, lo, a)
    a = math.floor(a * 100 + 0.5) / 100
    local key = fin .. ":" .. lo .. ":" .. a
    local c = RF.curves[key]
    if c then return c end
    c = NS.Caps and NS.Caps.AlphaCurve() or C_CurveUtil.CreateCurve()
    local E = RF.EPS
    if fin == "full" then
        c:AddPoint(0, a)
        c:AddPoint(1 - 2 * E, a)
        c:AddPoint(1 - E, a * lo)
        c:AddPoint(1, a * lo)
    else
        c:AddPoint(0, a * lo)
        c:AddPoint(E, a * lo)
        c:AddPoint(2 * E, a)
        c:AddPoint(1, a)
    end
    RF.curves[key] = c
    return c
end

-- the layers over the bar that hang off UIParent copy its opacity
local function Layers(e)
    if Bars.Glow then Bars.Glow.Visible(e) end
    if Bars.ResColor then Bars.ResColor.Visible(e) end
end

local function Put(e, v)
    if e.restHid == nil and (e.restV or 1) == v then return end
    e.restV, e.restHid = v, nil
    e.shell:SetAlpha(v)
    Layers(e)
end

-- A layer's opacity `a` under this bar's fade while the power reads secret.
function RF.Of(e, a)
    local h = e.restHid
    if not h or a <= 0 then return a end
    local v = K.CurveValue(e, RF.Curve(h.fin, h.lo, a))
    if v == nil then return a end
    return v
end

-- 1 at rest, 0 off it, nil where the game keeps the power to itself
function RF.At(e, fin)
    local pt = e.powerType
    local RP = Bars.ResPowers
    local cur = K.ResourceCurrent(pt)
    if cur == nil then return 0 end
    local max = RP and RP.Max(pt) or UnitPowerMax("player", pt)
    if not (Plain(cur) and Plain(max)) then return nil end
    if max <= 0 then return 0 end
    if fin == "empty" then return cur <= 0 and 1 or 0 end
    return cur >= max * (RP and RP.Scale(pt) or 1) and 1 or 0
end

-- Every power event of a bar with the fade on.
function RF.Feed(e)
    if K.IsEditMode() or (RF.inCombat and K.R(e.rec, "behavior", "restCombat") ~= true) then
        Put(e, 1)
        return
    end
    local fin = RF.End(e)
    local lo = K.R(e.rec, "behavior", "restAlpha") or 0.3
    local at = RF.At(e, fin)
    if at ~= nil then
        Put(e, at == 1 and lo or 1)
        return
    end
    local v = K.CurveValue(e, RF.Curve(fin, lo, 1))
    if v == nil then
        Put(e, 1)
        return
    end
    e.restV = nil
    e.restHid = e.restHid or {}
    e.restHid.fin, e.restHid.lo = fin, lo
    e.shell:SetAlpha(v)
    Layers(e)
end

local function Combat(on)
    RF.inCombat = on
    for _, e in pairs(K.live) do
        if e.restOn then RF.Feed(e) end
    end
end

-- the combat edges are heard only while a bar on screen uses the fade
function RF.Arm()
    local any = false
    for _, e in pairs(K.live) do
        if e.restOn then any = true end
    end
    if any == (RF.armed == true) then return end
    RF.armed = any
    if any then
        RF.inCombat = (InCombatLockdown and InCombatLockdown()) == true
        Events.On("PLAYER_REGEN_DISABLED", RF.KEY, function() Combat(true) end)
        Events.On("PLAYER_REGEN_ENABLED", RF.KEY, function() Combat(false) end)
    else
        Events.Off("PLAYER_REGEN_DISABLED", RF.KEY)
        Events.Off("PLAYER_REGEN_ENABLED", RF.KEY)
    end
end

-- A bar is set up again: its own refresh right after this feeds it.
function RF.Sync(e)
    local on = not e.isPreview and K.R(e.rec, "behavior", "restFade") == true
    if on or e.restOn then
        e.restOn = on
        RF.Arm()
        if not on then Put(e, 1) end
    end
end

function RF.Release(e)
    if not e.restOn then return end
    e.restOn = false
    e.restV, e.restHid = nil, nil
    e.shell:SetAlpha(1)
    RF.Arm()
end
