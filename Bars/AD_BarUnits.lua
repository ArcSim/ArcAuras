-- Arc Auras, all rights reserved: do not copy or adapt this code into another addon without permission.
-- AD_BarUnits: one aura bar on several units, or on a buff and a debuff at once (Bars.Units).
-- Owns which lanes a bar has and the two layers they draw in; Bars\AD_Bars.lua builds each lane.
-- The first unit that has the aura covers the rest. Aura presence is never read.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("BarUnits") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Bars = NS.Bars
local Store = NS.Store
local Events = NS.Events

local U = {}
Bars.Units = U

-- how far past the bar a lane's fill layer covers the lanes under it (borders)
U.REACH = 64
-- room for a long name past its own place
U.TEXT_REACH = 400
-- levels one lane takes in a layer above its top fill: the border and a spare
U.SPARE = 3
-- levels one lane takes in the text layer: marks, texts, the name
U.TEXT_RUNG = 5

-- the units a bar watches, first one first; a raid's and a group's pets stay
-- with the icons, since every unit here is a whole bar of the game's buttons
function U.UnitsOf(d)
    local DA = NS.DriverAura
    if type(d) ~= "table" or not DA then return {} end
    if DA.TwoUnits(d) then return { "player", "target" } end
    local out = {}
    for _, u in ipairs(DA.UnitList(d) or {}) do
        if DA.AURA_UNITS[u] then out[#out + 1] = u end
    end
    if #out == 0 then out[1] = (DA.ShapeOf(d)) end
    return out
end

-- The game matches a debuff by its spell ID on enemies only, unless the ID is
-- never secret.
function U.DebuffOK(d, unit)
    if unit == "target" or unit == "focus" then return true end
    local DA = NS.DriverAura
    return DA.IDsNeverSecret ~= nil and DA.IDsNeverSecret(d) == true
end

-- What a bar asks the game for: { unit, harmful } per lane, the first on top.
function U.Want(d)
    local DA = NS.DriverAura
    if type(d) ~= "table" or not DA then return {} end
    local out = {}
    local both = d.auraType == "both"
    local _, harmful = DA.ShapeOf(d)
    local two = DA.TwoUnits(d)
    for _, u in ipairs(U.UnitsOf(d)) do
        if both then
            out[#out + 1] = { unit = u, harmful = false }
            if U.DebuffOK(d, u) then out[#out + 1] = { unit = u, harmful = true } end
        else
            -- "You, then your target": yours is always a buff, as on the icons
            out[#out + 1] = { unit = u, harmful = harmful and not (two and u == "player") }
        end
    end
    return out
end

-- several lanes need layers of their own; without them only the first runs
function U.Room(n, held)
    local DA, F = NS.DriverAura, NS.Factory
    if not (DA and DA.EraserAvailable and DA.EraserAvailable() and F and F.BufferRoom) then return false end
    return held == true or F.BufferRoom(n) == true
end

-- the bar's lanes, nil when one is enough (or all there is room for)
function U.Lanes(entry)
    local list = U.Want(entry.rec.driver)
    if #list < 2 or not U.Room(2, entry.unitHeld == true) then return nil end
    return list
end

function U.Sig(list)
    local t = {}
    for i, l in ipairs(list) do t[i] = l.unit .. (l.harmful and ":h" or ":b") end
    return table.concat(t, ",")
end

-- The layers: the fills (and, with Hide when inactive, the background and
-- border) in one, the texts and marks in the other, since the bar's own border
-- and glows draw between them. Each is a picture of its own; the bar's opacity
-- goes on the frame inside it, never on the layer.
local function Layer(entry)
    local s = CreateFrame("Frame", nil, entry.shell)
    s:SetFlattensRenderLayers(true)
    s:SetIgnoreParentAlpha(true)
    s:EnableMouse(false)
    s:SetAllPoints(entry.shell)
    s:Hide()
    local dim = CreateFrame("Frame", nil, s)
    dim:EnableMouse(false)
    dim:SetAllPoints(s)
    s._adDim = dim
    -- what a lane's covering piece spans, ours to size at any time
    local reach = CreateFrame("Frame", nil, entry.shell)
    reach:EnableMouse(false)
    s._adReach = reach
    return s
end

-- Both layers made, held and shown (false: refused, nothing is kept).
function U.Hold(entry)
    local F = NS.Factory
    entry.unitFill = entry.unitFill or Layer(entry)
    entry.unitText = entry.unitText or Layer(entry)
    if not (F.HoldPicture(entry.unitFill, true) and F.HoldPicture(entry.unitText, true)) then
        U.Release(entry)
        return false
    end
    entry.unitHeld = true
    U.Place(entry)
    U.Fade(entry)
    entry.unitFill:Show()
    entry.unitText:Show()
    return true
end

-- the bar went, or runs on one lane now: hidden first, then given back
function U.Release(entry)
    entry.unitHeld = nil
    for _, s in ipairs({ entry.unitFill or false, entry.unitText or false }) do
        if s then NS.Factory.HoldPicture(s, false) end
    end
end

-- The layers' levels and the covering pieces' reach. The fill layer sits over a
-- segmented bar's cells; the text layer where the bar's texts sit.
function U.Place(entry)
    local sh, rec = entry.shell, entry.rec
    local fl, tl = entry.unitFill, entry.unitText
    if not (fl and tl) then return end
    local function Level(s, want)
        if s:GetFrameLevel() ~= want then
            s:SetFrameLevel(want)
            s._adDim:SetFrameLevel(want)
        end
    end
    Level(fl, sh.fill:GetFrameLevel() + Bars.CELL_RUNG)
    Level(tl, sh.overlay:GetFrameLevel() + 1)
    local function Reach(r, m)
        if r._adM == m then return end
        r._adM = m
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", sh, "TOPLEFT", -m, m)
        r:SetPoint("BOTTOMRIGHT", sh, "BOTTOMRIGHT", m, -m)
    end
    Reach(fl._adReach, U.REACH)
    local far = 0
    for _, k in ipairs({ "dur", "stk", "name" }) do
        for _, ax in ipairs({ "OffsetX", "OffsetY" }) do
            far = math.max(far, math.abs(tonumber(Store.Resolve(rec, "text", k .. ax)) or 0))
        end
    end
    for _, ax in ipairs({ "iconSize", "iconOffsetX", "iconOffsetY" }) do
        far = far + math.abs(tonumber(Store.Resolve(rec, "icon", ax)) or 0)
    end
    Reach(tl._adReach, math.ceil(far) + U.TEXT_REACH)
end

-- the bar's opacity: the layers leave their parents' out, so it is set inside
function U.Fade(entry)
    if entry.unitHeld ~= true then return end
    local a = entry.shell:GetEffectiveAlpha()
    if issecretvalue and issecretvalue(a) then a = entry.holder and entry.holder:GetAlpha() or 1 end
    if entry.unitAlpha == a then return end
    entry.unitAlpha = a
    entry.unitFill._adDim:SetAlpha(a)
    entry.unitText._adDim:SetAlpha(a)
end

-- Lane n of `total`: its levels in both layers, the first on top. rungs = what
-- one lane's fills take.
function U.Levels(entry, n, total, rungs)
    local under = total - n
    return entry.unitFill:GetFrameLevel() + under * (rungs + U.SPARE),
        entry.unitText:GetFrameLevel() + 1 + under * U.TEXT_RUNG
end

-- The piece at the bottom of a lane's button that covers every lane under it.
function U.Cover(b, layer)
    local t = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    t:SetColorTexture(0, 0, 0, 0)
    t:SetBlendMode("DISABLE")
    t:SetAllPoints(layer._adReach)
    return t
end

-- the conditions' word that an opacity moved (as the bar glows take it)
Events.OnMessage("AD_VISIBILITY", "adbarunits", function()
    if Bars.EachLive then Bars.EachLive(function(e) if e.unitHeld then U.Fade(e) end end) end
end)
