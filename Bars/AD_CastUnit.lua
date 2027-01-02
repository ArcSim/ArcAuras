-- AD_CastUnit: what only a target's or focus's castbar shows: your interrupt's cooldown, important casts, the caster's name, who it casts at, its raid marker; and every castbar's border on a cast that can't be interrupted.
-- Owns those widgets, the shared watch on your interrupt's cooldown, and UNIT_TARGET / RAID_TARGET_UPDATE; Bars\AD_Castbar.lua calls in as a cast starts, changes and ends.
-- Everything a target or focus casts is secret in combat: each value is only nil-tested and handed to the game. Your own interrupt's state reads plain.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("CastUnit") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Bars = NS.Bars
local CB = NS.Castbars
local K = Bars and Bars.Kit
if not (CB and K) then return end
local R = K.R

local CU = {}
NS.CastUnit = CU
CU.KEY = "adcastunit"
CU.UNITS = { "target", "focus" }
-- the unit each one targets
CU.AT = { target = "targettarget", focus = "focustarget" }
CU.MARKS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"   -- 4 x 4 markers
CU.MARK_GAP = 4          -- between the bar and its marker
CU.MARK_PX = 2           -- the interrupt mark's width in pixels
-- the edit-mode sample: the marker, and a 3 s cast 1.8 s in with the interrupt back in 0.6 s
CU.SAMPLE_MARK = 8
CU.SAMPLE_KICK = { len = 3, at = 1.8, left = 0.6 }
CU.EDGES = { "top", "bottom", "left", "right" }
CU.PIECES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge" }

-- "target" or "focus" for a castbar on one, else nil
function CU.Of(e)
    local u = CB.Unit(e)
    return CU.AT[u] and u or nil
end

local function Words(s)
    local T = NS.AT and NS.AT.Tr
    return T and T(s) or s
end

local function Each(fn)
    for _, e in pairs(K.live) do
        if e.kind == "cast" and CU.Of(e) then fn(e) end
    end
end

-- Important casts: retail only
function CU.HasImportant()
    return NS.IsForever ~= true and C_Spell ~= nil and C_Spell.IsSpellImportant ~= nil
end
function CU.WantsImportant(rec)
    return CU.HasImportant() and (R(rec, "fill", "castImpOn") == true or R(rec, "cast", "importantOnly") == true)
end

-- Your interrupt

function CU.WantsKick(rec)
    return R(rec, "fill", "castKickOn") == true or R(rec, "ticks", "castKickMark") == true
end

-- The shared spell watch runs only while a cast that asks for it shows.
function CU.Arm()
    local want = false
    for _, e in pairs(K.live) do
        if e.kind == "cast" and e.castOn and CU.Of(e) and CU.WantsKick(e.rec) then want = true break end
    end
    local DC, IT = NS.DriverCooldown, NS.Interrupts
    local sid = want and DC and IT and IT.Mine() or nil
    if sid then
        CU.watch = DC.WatchSpell(CU.KEY, sid, nil, CU.KickTurn)
        NS.Events.On("SPELL_UPDATE_COOLDOWN", CU.KEY, CU.CooldownMoved)
    elseif CU.watch then
        CU.watch = nil
        DC.UnwatchSpell(CU.KEY)
        NS.Events.Off("SPELL_UPDATE_COOLDOWN", CU.KEY)
    end
end

-- False with no interrupt known: the bar keeps its normal look.
function CU.KickDown()
    if not CU.watch then return false end
    local _, _, down = NS.DriverCooldown.SpellState(CU.KEY)
    return down == true
end

local function KickTurnOne(e)
    if not (e.castOn and CU.WantsKick(e.rec)) then return end
    local down = CU.KickDown()
    if e.castKick == down then return end
    e.castKick = down
    CB.Repaint(e)
    CU.KickMark(e)
end
-- it went on cooldown or came back while a cast runs
function CU.KickTurn() Each(KickTurnOne) end

local function KickMoveOne(e)
    if e.castOn and e.castKick then CU.KickMark(e) end
end
function CU.MoveMarks() Each(KickMoveOne) end
-- its cooldown may have been shortened or reset
function CU.CooldownMoved() NS.Events.Coalesce(CU.KEY, CU.MoveMarks) end

-- The mark where the interrupt comes back, with no number of the cast read: a
-- see-through bar fills to the time already cast, a second one starts at its
-- edge and fills to the interrupt's time left, and the mark stands on that
-- one's edge. Both times move together, so it stands still. The frame around
-- them cuts off a mark past the cast's end.
function CU.BuildMark(e)
    local m = CreateFrame("Frame", nil, e.shell)
    m:EnableMouse(false)
    m:SetClipsChildren(true)
    m:Hide()
    local function Bar()
        local b = CreateFrame("StatusBar", nil, m)
        b:EnableMouse(false)
        b:SetStatusBarTexture(K.WHITE)
        b:SetStatusBarColor(1, 1, 1, 0)
        local t = b:GetStatusBarTexture()
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        return b, t
    end
    m.past, m.pastTex = Bar()
    m.left, m.leftTex = Bar()
    m.past:SetAllPoints(m)
    m.tick = m.left:CreateTexture(nil, "OVERLAY")
    e.castKickF = m
    return m
end

-- f's start on tex's moving edge: to = the edge a fill runs toward
local function Chain(f, tex, to)
    f:ClearAllPoints()
    if to == "RIGHT" or to == "LEFT" then
        local from = to == "RIGHT" and "LEFT" or "RIGHT"
        f:SetPoint("TOP" .. from, tex, "TOP" .. to, 0, 0)
        f:SetPoint("BOTTOM" .. from, tex, "BOTTOM" .. to, 0, 0)
    else
        local from = to == "TOP" and "BOTTOM" or "TOP"
        f:SetPoint(from .. "LEFT", tex, to .. "LEFT", 0, 0)
        f:SetPoint(from .. "RIGHT", tex, to .. "RIGHT", 0, 0)
    end
end

-- The cast's length, the time already cast and the interrupt's time left; any
-- may be secret, nil = nothing to mark.
local function KickTimes(e)
    local p = e.castKickPv
    if p then return p.len, p.at, p.left end
    local d, w = e.castDur, CU.watch
    if not (e.castOn and e.castKick == true and d and w and d.GetElapsedDuration) then return nil end
    local cd = C_Spell.GetSpellCooldownDuration(w.eff or w.sid, true) -- raw-id: the shared watch resolved it
    if cd == nil then return nil end
    return d:GetTotalDuration(), d:GetElapsedDuration(), cd:GetRemainingDuration()
end

function CU.KickMark(e)
    local m, rec, shell = e.castKickF, e.rec, e.shell
    local len, at, left
    if CU.Of(e) and R(rec, "ticks", "castKickMark") == true then len, at, left = KickTimes(e) end
    local OK = NS.SinkOK
    if len == nil or at == nil or left == nil or (OK and not (OK(len) and OK(at) and OK(left))) then
        if m then m:Hide() end
        return
    end
    local fill, vertical = shell.fill, CB.Vertical(rec)
    if not Bars.RectHidden(fill) then
        local n = (vertical and fill:GetHeight() or fill:GetWidth()) or 0
        if n > 1 then e.castKickLen = n end
    end
    if not e.castKickLen then
        if m then m:Hide() end
        return
    end
    m = m or CU.BuildMark(e)
    m:SetFrameLevel(fill:GetFrameLevel() + Bars.LADDER.marks)
    m:ClearAllPoints()
    m:SetAllPoints(fill)
    -- time runs from the fill's start, or from its end on a fill that drains
    local far = CB.Drains(e) ~= (R(rec, "fill", "reverseFill") == true)
    local way = vertical and "VERTICAL" or "HORIZONTAL"
    local to = vertical and (far and "BOTTOM" or "TOP") or (far and "LEFT" or "RIGHT")
    m.past:SetOrientation(way)
    m.past:SetReverseFill(far)
    m.left:SetOrientation(way)
    m.left:SetReverseFill(far)
    Chain(m.left, m.pastTex, to)
    Chain(m.tick, m.leftTex, to)
    local thick = Bars.StripPx(shell, CU.MARK_PX)
    if vertical then
        m.left:SetHeight(e.castKickLen)
        m.tick:SetHeight(thick)
    else
        m.left:SetWidth(e.castKickLen)
        m.tick:SetWidth(thick)
    end
    local c = R(rec, "ticks", "castKickMarkColor") or { 1, 1, 1, 1 }
    m.tick:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    m.past:SetMinMaxValues(0, len)
    m.past:SetValue(at)
    m.left:SetMinMaxValues(0, len)
    m.left:SetValue(left)
    -- never on a cast that can't be interrupted
    Bars.FadeBy(m, 1, e.castNotInt)
    m:Show()
end

-- Names

-- a run that is off has no string to write
local function Put(e, key, name)
    if name == nil then name = "" end
    K.SetRunText(e.shell, key, name)
end

-- The spell's own target where the game names one, else whoever the caster targets.
function CU.CastAt(e, unit)
    if R(e.rec, "text", "castAtShow") ~= true then return end
    local n
    if UnitSpellTargetName then n = UnitSpellTargetName(unit) end
    if n == nil then n = UnitName(CU.AT[unit]) end
    Put(e, "castAt", n)
end

function CU.Names(e, sample)
    local unit = CU.Of(e)
    if not unit then return end
    if sample or e.isPreview then
        Put(e, "caster", Words("Caster name"))
        Put(e, "castAt", Words("Caster's target"))
        return
    end
    if R(e.rec, "text", "casterShow") == true then Put(e, "caster", (UnitName(unit))) end
    CU.CastAt(e, unit)
end

-- Raid marker

function CU.PlaceMarker(e)
    local t, rec, shell = e.castMarker, e.rec, e.shell
    if not t then return end
    local px = K.Px(shell)
    local function Snap(v) return math.floor(v / px + 0.5) * px end
    local s = math.max(px, Snap(R(rec, "icon", "markerSize") or 32))
    local x, y = Snap(R(rec, "icon", "markerOffsetX") or 0), Snap(R(rec, "icon", "markerOffsetY") or 0)
    local box = shell.box or shell
    if not Bars.RectHidden(box) then
        local w, h = box:GetWidth() or 0, box:GetHeight() or 0
        if w > 1 then e.castMarkerW = w end
        if h > 1 then e.castMarkerH = h end
    end
    local W = e.castMarkerW or R(rec, "size", "width") or 220
    local H = e.castMarkerH or R(rec, "size", "height") or 20
    -- centred along the side it stands on, by a corner, so every edge is on a whole pixel
    local midX, midY, gap = Snap((W - s) / 2), -Snap((H - s) / 2), Snap(CU.MARK_GAP)
    local side = R(rec, "icon", "markerSide") or "LEFT"
    t:SetSize(s, s)
    t:ClearAllPoints()
    if side == "RIGHT" then t:SetPoint("TOPLEFT", box, "TOPRIGHT", gap + x, midY + y)
    elseif side == "TOP" then t:SetPoint("BOTTOMLEFT", box, "TOPLEFT", midX + x, gap + y)
    elseif side == "BOTTOM" then t:SetPoint("TOPLEFT", box, "BOTTOMLEFT", midX + x, -gap + y)
    elseif side == "CENTER" then t:SetPoint("TOPLEFT", box, "TOPLEFT", midX + x, midY + y)
    else t:SetPoint("TOPRIGHT", box, "TOPLEFT", -gap + x, midY + y) end
end

-- The marker's number is always secret: nil-tested, then the sheet's cell.
function CU.Marker(e, sample)
    local t, unit, idx = e.castMarker, CU.Of(e), nil
    if unit and R(e.rec, "icon", "markerShow") == true then
        if sample or e.isPreview then idx = CU.SAMPLE_MARK
        elseif GetRaidTargetIndex then idx = GetRaidTargetIndex(unit) end
    end
    if idx == nil then
        if t then t:Hide() end
        return
    end
    if not t then
        t = e.shell.overlay:CreateTexture(nil, "OVERLAY", nil, 4)
        t:SetTexture(CU.MARKS)
        e.castMarker = t
    end
    CU.PlaceMarker(e)
    t:SetSpriteSheetCell(idx, 4, 4)
    t:Show()
end

-- Border

-- The bar's own border in the can't-be-interrupted color, picked by the game
-- on each piece. off: back to its own color, the cast is over.
function CU.Border(e, off)
    local rec, shell, ni = e.rec, e.shell, e.castNotInt
    local want = not off and ni ~= nil and not e.castHold and R(rec, "fill", "castLockOn") == true
        and R(rec, "fill", "castLockBorder") == true and R(rec, "look", "borderEnabled") ~= false
        and CreateColor ~= nil and shell.edges.top.SetVertexColorFromBoolean ~= nil
    if not (want or e.castEdged) then return end
    e.castEdged = want
    local b = e.edgeRGBA or { 0, 0, 0, 1 }
    local lc = R(rec, "fill", "castLockBorderColor") or { 0.3, 0.3, 0.5, 1 }
    local lock = want and CreateColor(lc[1], lc[2], lc[3], lc[4] or 1)
    -- flat strips: a strip with no opacity is not the border this bar draws
    local flat = want and (b[4] or 1) > 0
    local own = flat and CreateColor(b[1], b[2], b[3], b[4] or 1)
    for _, k in ipairs(CU.EDGES) do
        local t = shell.edges[k]
        if flat then
            t:SetColorTexture(1, 1, 1, 1)
            t:SetVertexColorFromBoolean(ni, lock, own)
        else
            t:SetColorTexture(b[1], b[2], b[3], b[4] or 1)
            t:SetVertexColor(1, 1, 1, 1)
        end
    end
    local bf = shell.borderF
    if not (bf and e.borderFWanted) then return end
    -- an edge style's pieces; its opacity is not in edgeRGBA
    local bc = R(rec, "look", "borderColor")
    local a = R(rec, "look", "useClassColorBorder") ~= true and bc and bc[4] or 1
    own = want and CreateColor(b[1], b[2], b[3], a)
    for _, k in ipairs(CU.PIECES) do
        local t = bf[k]
        if t and want then t:SetVertexColorFromBoolean(ni, lock, own)
        elseif t then t:SetVertexColor(b[1], b[2], b[3], a) end
    end
end

-- The castbar's calls

-- Before a cast is painted: is it important, is your interrupt down.
function CU.Read(e, info)
    e.castImp, e.castKick, e.castKickPv = nil, nil, nil
    if not CU.Of(e) then return end
    if e.isPreview then
        if CU.HasImportant() then e.castImp = info.important == true end
        local k = info.kick
        if k and k.left > 0 then e.castKick, e.castKickPv = true, k end
        return
    end
    if CU.WantsImportant(e.rec) then
        if info.rawID ~= nil then e.castImp = C_Spell.IsSpellImportant(info.rawID) end -- raw-id: the cast the game reports
        if e.castImp == nil then e.castImp = false end
    end
    local kick = CU.WantsKick(e.rec)
    if kick or CU.watch then CU.Arm() end
    if kick then e.castKick = CU.KickDown() end
end

-- your own castbar's glows too
local function Glow(e)
    if Bars.Glow and Bars.Glow.CastTurn then Bars.Glow.CastTurn(e) end
end

function CU.Show(e)
    CU.Border(e)
    Glow(e)
    if not CU.Of(e) then return end
    CU.Names(e)
    CU.Marker(e)
    CU.KickMark(e)
end

-- The cast is over; its names and marker stay through a hold or a fade.
function CU.Ended(e)
    Glow(e)
    if not CU.Of(e) then return end
    e.castKickPv = nil
    CU.KickMark(e)
    if CU.watch then CU.Arm() end
end

function CU.Rest(e)
    CU.Border(e, true)
    e.castImp, e.castKick, e.castKickPv = nil, nil, nil
    if e.castMarker then e.castMarker:Hide() end
    if e.castKickF then e.castKickF:Hide() end
    Glow(e)
    if not CU.Of(e) then return end
    Put(e, "caster", "")
    Put(e, "castAt", "")
    if CU.watch then CU.Arm() end
end

-- the still bar of edit mode and the editor
function CU.Sample(e)
    if not CU.Of(e) then return end
    e.castKickPv = CU.SAMPLE_KICK
    CU.KickMark(e)
    CU.Names(e, true)
    CU.Marker(e, true)
end

function CU.PreviewReady(e)
    e.castKick, e.castKickPv = false, nil
    CB.Repaint(e)
    CU.KickMark(e)
end

function CU.Relayout(e)
    if e.castMarker and e.castMarker:IsShown() then CU.PlaceMarker(e) end
    if e.castKick or e.castKickPv then CU.KickMark(e) end
end

-- A restyle painted the border over and may have made the texts anew.
function CU.Styled(e)
    CU.Border(e)
    if (e.castOn or e.castHold) and CU.Of(e) then
        CU.Names(e)
        CU.Marker(e)
        CU.KickMark(e)
    end
end

-- Events, each only while a live castbar shows what it changes

local function AtOne(e)
    if e.castOn then CU.CastAt(e, CU.Of(e)) end
end
function CU.TargetMoved() Each(AtOne) end

local function MarkerOne(e)
    if e.castOn or e.castHold then CU.Marker(e) end
end
function CU.MarkersMoved() Each(MarkerOne) end

function CU.Listen()
    local at, mark = false, false
    for _, e in pairs(K.live) do
        if e.kind == "cast" and CU.Of(e) then
            if R(e.rec, "text", "castAtShow") == true then at = true end
            if R(e.rec, "icon", "markerShow") == true then mark = true end
        end
    end
    if at then K.SafeOn("UNIT_TARGET", CU.KEY, CU.TargetMoved, CU.UNITS)
    else NS.Events.Off("UNIT_TARGET", CU.KEY) end
    if mark then K.SafeOn("RAID_TARGET_UPDATE", CU.KEY, CU.MarkersMoved)
    else NS.Events.Off("RAID_TARGET_UPDATE", CU.KEY) end
    -- a castbar that left with its cast running
    if CU.watch then CU.Arm() end
end
