-- Layouts on screen. A layout is a positioned container; its groups, free
-- icons and bar holders are our own frames placed by grid math. Membership is
-- the ordered id array on records, and a group icon's cell is its rec.gpos.
-- Rebuilds are coalesced to one pass per frame.

local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("LayoutEngine") or C_Timer   -- /arcperf times what they run
local CreateFrame = NS.Perf and NS.Perf.Frames("LayoutEngine") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local hooksecurefunc = NS.Perf and NS.Perf.Hooks("LayoutEngine") or hooksecurefunc
local Store = NS.Store
local Events = NS.Events
local Factory = NS.Factory

local Engine = {}
NS.LayoutEngine = Engine

-- the client's words; English while the theme is not loaded
local function Tr(s)
    local AT = NS.AT
    return AT and AT.Tr and AT.Tr(s) or s
end

local WHITE = "Interface\\Buttons\\WHITE8X8"

local layoutFrames = {}   -- [layoutId] = container
local groupFrames = {}    -- [groupId] = container
local barFrames = {}      -- [barId] = holder (the bars runtime fills it)
-- [iconId] = { row, col }: the cell a static grid drew each shown member in
-- last, its saved one or, while another loaded icon holds that, a free one
-- for that pass (PlaceGroup); drops and swaps go by it.
local drawnCell = {}
local function CellOf(rec)
    return drawnCell[rec.id] or rec.gpos
end
Engine.CellOf = CellOf

-- Core\AD_Anchor.lua does all anchoring; these tell it how to find frames.
if NS.Anchor then
    NS.Anchor.RegisterProvider("layout", function(id) return layoutFrames[id] end)
    NS.Anchor.RegisterProvider("group",  function(id) return groupFrames[id] end)
    NS.Anchor.RegisterProvider("bar",    function(id) return barFrames[id] end)
    NS.Anchor.RegisterProvider("icon",   function(id) return Factory.frames[id] end)
    NS.Anchor.RegisterProvider("groupIcons", function(id) return Engine.IconsArea(id) end)
    -- While the options window is open, a bar pinned to the target's nameplate
    -- hides (the editor shows a stand-in), so anchoring needs the edit-mode check.
    if NS.Anchor.SetEditModeCheck then
        NS.Anchor.SetEditModeCheck(function() return Engine.IsEditMode() end)
    end
end

-- Half a pixel is a tie that a float rect read tips either way, so rounding
-- leans up by a sliver no common pixel fraction lands on: one spot always
-- snaps to one pixel. Core\AD_Anchor.lua rounds the same way.
local TIE = 0.0058

-- v rounded to whole physical pixels, px frame units each.
local function PixRound(v, px)
    return math.floor(v / px + 0.5 + TIE) * px
end

-- A left edge leans the other way at the tie, so a centred frame's spare
-- pixel falls on its right and below (the bottom leans up), as FloorPx and
-- the aura rows' lean put a centred row's: every centred thing agrees.
local function PixRoundLeft(v, px)
    return math.floor(v / px + 0.5 - TIE) * px
end

-- The layout scale pixel math runs at: a number, or any record (a layout, or
-- what sits in one). A layout's container carries its scale, so every frame
-- inside it counts in units that many times UIParent's. 1 outside a layout.
local function ScaleOf(x)
    if type(x) == "number" then return (x > 0) and x or 1 end
    if type(x) ~= "table" then return 1 end
    local lay = (x.type == "layout") and x or Store.LayoutOf(x)
    return lay and Store.LayoutScale(lay) or 1
end
Engine.ScaleOf = ScaleOf

-- One physical pixel in the units of a frame inside a layout of scale k (a
-- number or a record, ScaleOf); no k is UIParent's own units.
local function UIPx(k)
    local _, screenH = GetPhysicalScreenSize()
    local ppu = (screenH / 768) * (UIParent:GetEffectiveScale() or 1) * ScaleOf(k)
    if ppu <= 0 then return nil end
    return 1 / ppu
end

-- Pixel snap for the whole addon; slot sizes and steps are snapped separately.
-- k: the layout the value is laid in (ScaleOf), so a scaled layout's sizes
-- and gaps land on whole pixels too.
local function Snap(v, k)
    local px = UIPx(k)
    if not px then return v end
    return PixRound(v, px)
end

-- A whole or half pixel count floored to whole pixels, toward the top-left;
-- the sliver only absorbs float error.
local function FloorPx(v, k)
    local px = UIPx(k)
    if not px then return v end
    return math.floor(v / px + TIE) * px
end
Engine.Snap, Engine.FloorPx, Engine.PixRound = Snap, FloorPx, PixRound
Engine.UIPx = UIPx

-- Pixel-exact placement. A CENTER anchor puts the edges on half pixels when the
-- frame is an odd number of pixels across, and a whole-unit offset is a whole
-- pixel only at UI scale 1, so 1px lines blur. Place, read the bottom-left and
-- shift by its sub-pixel remainder, so every edge lands on a physical pixel.
local function SnapPlacement(f, container, x, y)
    f:ClearAllPoints()
    f:SetPoint("CENTER", container, "CENTER", x, y)
    f._adSnapDX = nil
    local left, bottom = f:GetLeft(), f:GetBottom()
    if not (left and bottom) then return end
    -- A secret rect (a bar that was on a nameplate) gets no snap math.
    if issecretvalue and (issecretvalue(left) or issecretvalue(bottom)) then return end
    local _, physH = GetPhysicalScreenSize()
    local s = f:GetEffectiveScale() or 1
    if not physH or physH <= 0 or s <= 0 then return end
    local px = (768 / physH) / s           -- one physical pixel in frame units
    local dx = left - PixRoundLeft(left, px)
    local dy = bottom - PixRound(bottom, px)
    if dx ~= 0 or dy ~= 0 then
        f:SetPoint("CENTER", container, "CENTER", x - dx, y - dy)
    end
    -- the shift taken and the size it was taken at (CenterLean)
    f._adSnapDX, f._adSnapDY, f._adSnapW, f._adSnapH = dx, dy, f:GetWidth(), f:GetHeight()
end

-- How far a group frame's snap moved it off the spot it was meant for, while
-- that snap was taken at w x h (else nil). A centred row inside adds it back,
-- or the frame's half-pixel lean and the row's own add up to a whole pixel
-- whenever the frame is an odd number of pixels across.
local function CenterLean(f, w, h)
    local sw, sh = f._adSnapW, f._adSnapH
    if not (f._adSnapDX and sw and sh) then return nil end
    if math.abs(sw - w) > 0.01 or math.abs(sh - h) > 0.01 then return nil end
    return f._adSnapDX, f._adSnapDY
end

local moveMode = false
local panelOpen = false
local editMode = false   -- true while the options panel is open or move mode is on
local screenEditing = false   -- the on-screen layout mode draws its own names and handles

-- With the panel open, a record failing its load conditions is still drawn,
-- tagged, when its eye in the panel is on or, for an eye never clicked, when
-- "Show unloaded items while editing" is on, and not while the sidebar lists
-- only this character's items (Store.UnloadedDrawn). A loaded
-- one whose eye hid it (Store.EditHidden) is not drawn while the panel is
-- open. Every load check that decides what the engine draws goes through here.
local function ShowsRec(rec)
    -- an import still bringing it in draws it a group at a time (Engine.HoldBack)
    if Engine.Held(rec) then return false end
    if Store.IsLoaded(rec) then
        return not (editMode and Store.EditHidden(rec))
    end
    return editMode and Store.UnloadedDrawn(rec)
end

-- A record drawn here along with the group and layout it sits in.
local function DrawnHere(rec)
    if not ShowsRec(rec) then return false end
    local g = (rec.groupId and Store.Get(rec.groupId)) or (rec.type == "bar" and Store.BarGroupOf(rec.id))
    if g and not ShowsRec(g) then return false end
    local lay = Store.Get((g and g.layoutId) or rec.layoutId)
    return not (lay and not ShowsRec(lay))
end

-- The "unloaded" tag on a previewed record's frame, edit mode only. It sits
-- above the top-left corner (the Edit chip owns the bottom edge); dy lifts it
-- clear of a group's border. Re-anchored every call: frames are pooled.
local function GhostTag(f, rec, dy)
    local on = editMode and not Store.IsLoaded(rec) and Store.GetSetting("hideGhostMark") ~= true
    local tag = f._adGhostTag
    if not on then
        if tag then tag:Hide() end
        return
    end
    if not tag then
        -- the sidebar's slashed eye, small and amber, on a dark square
        tag = CreateFrame("Frame", nil, f)
        tag:SetSize(14, 14)
        tag.bg = tag:CreateTexture(nil, "BACKGROUND")
        tag.bg:SetAllPoints()
        tag.bg:SetColorTexture(0, 0, 0, 0.75)
        tag.eye = tag:CreateTexture(nil, "OVERLAY")
        tag.eye:SetSize(12, 12)
        tag.eye:SetPoint("CENTER", 0, 0)
        tag.eye:SetTexture(Engine.GHOST_TEX)
        tag.eye:SetVertexColor(0.95, 0.76, 0.31, 1)
        f._adGhostTag = tag
    end
    tag:ClearAllPoints()
    if dy then
        -- a group or layout: just above its corner, clear of its border
        tag:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, dy)
    elseif rec.type == "bar" then
        -- a bar: inside its left end, centred on a thin bar too
        tag:SetPoint("LEFT", f, "LEFT", 1, 0)
    else
        -- an icon: inside its own corner, so a grid of them never stacks
        tag:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    end
    tag:SetFrameLevel(f:GetFrameLevel() + 101)
    tag:Show()
end
Engine.GHOST_TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\AD_EyeOff"

-- While the panel is open, chrome goes to HIGH and no display sits above
-- MEDIUM: a bar anchored to a group's top covers its name tab, and one set
-- to DIALOG would out-strata the chrome. Displays are only clamped down, and
-- their own strata come back when the panel closes.
local STRATA_RANK = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5 }
local CHROME_STRATA = "HIGH"

local function EditStrata(want)
    want = want or "MEDIUM"
    if not editMode then return want end
    if (STRATA_RANK[want] or 3) > STRATA_RANK.MEDIUM then return "MEDIUM" end
    return want
end

-- The strata a layout sets for everything in it (Store.LayoutStrata), held
-- at MEDIUM like any display's while the panel is open; nil when unset.
local function LayoutStrataOf(rec)
    local lay = rec and ((rec.type == "layout") and rec or Store.LayoutOf(rec))
    local s = lay and Store.LayoutStrata(lay)
    return s and EditStrata(s) or nil
end

-- The steps a layout moves every element's own strata (Store.LayoutStrataShift),
-- or nil for none.
local function LayoutShiftOf(rec)
    local lay = rec and ((rec.type == "layout") and rec or Store.LayoutOf(rec))
    return lay and Store.LayoutStrataShift and Store.LayoutStrataShift(lay) or nil
end

local STRATA_BY_RANK = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }

-- s moved n steps along the five, held at both ends.
local function ShiftStrata(s, n)
    if not n then return s end
    local r = (STRATA_RANK[s] or STRATA_RANK.MEDIUM) + n
    return STRATA_BY_RANK[math.max(1, math.min(#STRATA_BY_RANK, r))]
end
Engine.ShiftStrata = ShiftStrata

-- A group's or bar's strata: its layout's while that is set, else its own,
-- moved by the layout's shift; the panel's hold comes after the shift.
local function ElementStrata(rec)
    return LayoutStrataOf(rec)
        or EditStrata(ShiftStrata(Store.Resolve(rec, "frame", "strata") or "MEDIUM", LayoutShiftOf(rec)))
end
Engine.ElementStrata = ElementStrata

-- A bar riding a spell's action button or Cooldown Manager icon goes back to
-- its own spot, strata and level when that target leaves the screen between
-- two rebuilds (Core\AD_Anchor.lua calls it).
if NS.Anchor and NS.Anchor.SetFreePlacer then
    NS.Anchor.SetFreePlacer(function(rec, f)
        local c = f:GetParent()
        if not (c and rec.pos) then return end
        f:SetFrameStrata(ElementStrata(rec))
        f:SetFrameLevel(Store.Resolve(rec, "frame", "level") or 10)
        if NS.TextAnchor then NS.TextAnchor.Restrata(f) end
        SnapPlacement(f, c, rec.pos.x or 0, rec.pos.y or 0)
    end)
end

-- An icon's own size: the group's slot unless Use group scale is off; a free
-- icon uses its width and height (0 = the base) times its scale. Placement,
-- ApplyIconPosition and PlaceCell share it. Position offsets are visual only.
-- Place before ApplyStyle: the border host takes the frame level.
local function MemberSize(rec, baseW, baseH)
    local Rp = function(k) return Store.Resolve(rec, "position", k) end
    local w, h = baseW, baseH
    if not rec.groupId or Rp("useGroupScale") == false then
        local pw, ph = Rp("iconWidth") or 0, Rp("iconHeight") or 0
        if pw > 0 then w = pw end
        if ph > 0 then h = ph end
        local sc = Rp("iconScale") or 1
        w, h = w * sc, h * sc
    end
    return w, h
end

-- The size the engine gives an icon, from the records alone (a group's slot
-- with the same Snap math as PlaceGroup, a free icon's own): the options
-- preview draws the icon at it.
function Engine.IconSize(rec)
    local bw, bh = 36, 36
    local g = rec and rec.groupId and Store.Get(rec.groupId)
    local k = ScaleOf(rec)
    if g and g.groupKind == "reminder" then
        -- an aura reminder: the row's size (Drivers\AD_DriverReminders.lua)
        bw = Snap(math.floor((Store.Resolve(g, "pulse", "auraSize") or 40) + 0.5), k)
        bh = bw
    elseif g and g.groupKind == "trinket" and NS.TrinketGroup then
        -- a worn slot or a bag trinket (Drivers\AD_TrinketGroup.lua)
        bw = NS.TrinketGroup.IconUnits(g, rec)
        bh = bw
    elseif g then
        local R = function(field) return Store.Resolve(g, "arrangement", field) end
        local scale = math.floor((R("iconSize") or 36) + 0.5) / 36
        bw = Snap(math.floor((R("iconWidth") or 36) * scale + 0.5), k)
        bh = Snap(math.floor((R("iconHeight") or 36) * scale + 0.5), k)
    end
    local w, h = MemberSize(rec, bw, bh)
    return Snap(w, k), Snap(h, k)
end

-- Play on screen draws a copy over the icon (UI\AD_IconScreen), so the live
-- frame stays hidden under it through every rebuild.
local function ShowIcon(f, rec)
    local scr = NS.IconScreen
    if scr and scr.Follow(rec, f) then
        f:Hide()
    else
        f:Show()
    end
end

-- An icon's strata and level, from its own settings over its parent's; a
-- layout's strata wins over both while it is set. A layout's shift moves an
-- icon's own strata; AUTO takes the parent's, which the shift already moved.
local function IconLayer(f, rec, parent)
    local Rp = function(k) return Store.Resolve(rec, "position", k) end
    local strata = Rp("strata")
    local ls = LayoutStrataOf(rec)
    if NS.Stacks and NS.Stacks.Of(rec) then strata = "AUTO" end
    if ls then
        f:SetFrameStrata(ls)
    elseif strata and strata ~= "AUTO" then
        local n = LayoutShiftOf(rec)
        f:SetFrameStrata(n and EditStrata(ShiftStrata(strata, n)) or strata)
    else
        f:SetFrameStrata(parent:GetFrameStrata())
    end
    -- a stacked icon's layer is its place in the stack, over all of the ones under it
    f._adStackLift = NS.Stacks and NS.Stacks.Lift(rec) or nil
    f:SetFrameLevel(parent:GetFrameLevel() + 2 + (f._adStackLift or Rp("frameLevel") or 0))
    -- a Dynamic reflow comes here with no restyle: texts with their own strata
    if NS.TextAnchor then NS.TextAnchor.Restrata(f) end
end

-- A free icon: a root, placed by its centre and snapped by measuring.
local function ApplyIconPosition(f, rec, parent, cx, cy, baseW, baseH)
    local Rp = function(k) return Store.Resolve(rec, "position", k) end
    local w, h = MemberSize(rec, baseW, baseH)
    local k = ScaleOf(rec)
    f:SetSize(Snap(w, k), Snap(h, k))
    -- Size first, so SnapPlacement measures the final rect.
    SnapPlacement(f, parent, cx + (Rp("offsetX") or 0), cy + (Rp("offsetY") or 0))
    IconLayer(f, rec, parent)
end

-- A group's icon: a whole-pixel size at a corner counted in whole pixels from
-- the parent's top-left (left, top; y down) and never read back, so it rides
-- its group by whole pixels and every pass lands it on the same pixels. A
-- member sized off its slot centres on it. Returns the corner it took.
local function PlaceCell(f, rec, parent, left, top, slotW, slotH)
    local Rp = function(k) return Store.Resolve(rec, "position", k) end
    local w, h = MemberSize(rec, slotW, slotH)
    local k = ScaleOf(rec)
    w, h = Snap(w, k), Snap(h, k)
    f:SetSize(w, h)
    local x = Snap(left + FloorPx((slotW - w) / 2, k) + Snap(Rp("offsetX") or 0, k), k)
    local y = Snap(top + FloorPx((slotH - h) / 2, k) - Snap(Rp("offsetY") or 0, k), k)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    IconLayer(f, rec, parent)
    return x, y
end

-- A group frame is a root: it takes its spot once its size is final and snaps
-- by measuring, so the corner its icons count from sits on a pixel. The anchor
-- post-pass places an anchored one. ox, oy move a shrunk box off the spot.
local function PlaceGroupRoot(group, gf, ox, oy)
    -- its icons' box counts from the size and shift given here (SyncIconsArea)
    gf._adRootX, gf._adRootY, gf._adRootW, gf._adRootH = ox or 0, oy or 0, gf:GetWidth(), gf:GetHeight()
    if not (NS.Anchor and NS.Anchor.ResolveTarget(group)) then
        local c = gf:GetParent()
        if not c then return end
        local pos = group.pos or {}
        SnapPlacement(gf, c, (pos.x or 0) + (ox or 0), (pos.y or 0) + (oy or 0))
    end
    if gf._adIcons then Engine.SyncIconsArea(group, gf) end
end
Engine.PlaceGroupRoot = PlaceGroupRoot

-- The anchor and glide code below must stay above its users: a closure only
-- binds locals declared before it.

-- Group anchoring: anchors are relative, so only a cycle is a hazard.

local function PointXY(f, point)
    local l, b, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
    if not l then return end
    local x = (point:find("LEFT") and l) or (point:find("RIGHT") and (l + w))
        or (l + w / 2)
    local y = (point:find("BOTTOM") and b) or (point:find("TOP") and (b + h))
        or (b + h / 2)
    return x, y
end

-- Thin wrappers; the cycle guard, resolver and offset writer are in AD_Anchor.
local function ResolveAnchorTarget(grec)
    return NS.Anchor and NS.Anchor.ResolveTarget(grec) or nil
end

-- Post-pass, once every live frame exists (cross-layout too); hence not inline.
local function ApplyAnchors()
    if NS.Anchor then NS.Anchor.ApplyAll() end
end

-- Dragging an anchored group edits its anchor offsets, not pos.
local function SaveAnchoredOffsets(gf, grec)
    if not (NS.Anchor and NS.Anchor.SaveOffsets(grec, gf)) then return false end
    NS.Anchor.Apply(grec, gf)   -- re-place now so the drag reads live
    return true
end

-- Dynamic placement: with the panel closed a dynamic group compacts; with it
-- open every icon is back in its static cell. The inputs are combat-legal on
-- Forever: icon state comes from the factory's state writer, fed by shadow
-- Cooldowns read through NS.Shadows (plain answers in combat), and only our
-- own frames move.

-- Smooth-move glide: a frame-rate-independent exponential ease on one shared
-- driver whose OnUpdate turns off when the last glide lands. A running glide
-- is retargeted from where the icon is now, not from its previous target.
local dynAnims = {}
local dynAnimFrame

local function DynAnimTick(_, dt)
    for fr, a in pairs(dynAnims) do
        if not fr:IsShown() then
            dynAnims[fr] = nil
        else
            local k = 1 - math.exp(-a.rate * (dt or 0))
            if k > 1 then k = 1 elseif k < 0 then k = 0 end
            a.x = a.x + (a.tx - a.x) * k
            a.y = a.y + (a.ty - a.y) * k
            if math.abs(a.tx - a.x) < 0.5 and math.abs(a.ty - a.y) < 0.5 then
                a.x, a.y = a.tx, a.ty
                dynAnims[fr] = nil
            end
            fr:SetPoint("TOPLEFT", a.p, "TOPLEFT", a.x, -a.y)
        end
    end
    if not next(dynAnims) then dynAnimFrame:SetScript("OnUpdate", nil) end
end

-- Glide f from corner (fx, fy) to corner (tx, ty), top-left offsets on p with
-- y down, landing on the target exactly. dur is the time to get about 95% of
-- the way there (rate = 3 / dur).
local function StartDynAnim(f, p, fx, fy, tx, ty, dur)
    local a = dynAnims[f]
    if not a then
        a = {}
        dynAnims[f] = a
    end
    a.p, a.x, a.y, a.tx, a.ty = p, fx, fy, tx, ty
    a.rate = 3 / math.max(0.05, dur or 0.18)
    f:SetPoint("TOPLEFT", p, "TOPLEFT", fx, -fy)
    if not dynAnimFrame then dynAnimFrame = CreateFrame("Frame") end
    dynAnimFrame:SetScript("OnUpdate", DynAnimTick)
end

local fcfsOrders = {}   -- [groupId] = { recId, ... } arrival order, runtime only
local dynCtx = {}       -- [groupId] = what the last full rebuild measured
local dynOf = {}        -- [iconId] = the dynamic group that placed it last

local function GridShape(rows, cols)
    if rows <= 1 then return "horizontal" end
    if cols <= 1 then return "vertical" end
    return "multi"
end
Engine.GridShape = GridShape

local ALIGN_VALID = {
    horizontal = { left = true, center = true, right = true },
    vertical = { top = true, center = true, bottom = true },
    multi = { top = true, bottom = true, left = true, right = true,
        center_h = true, center_v = true },
}
-- Applied when read, so nothing is rewritten: a one-row "center" reads as
-- center_h once a second row appears, and as "center" again when it goes.
local ALIGN_REMAP = {
    horizontal = { center_h = "center", center_v = "center", top = "left", bottom = "right" },
    vertical = { center_h = "center", center_v = "center", left = "top", right = "bottom" },
    multi = { center = "center_h" },
}

-- Effective alignment and shape. rows and cols default to the configured grid;
-- placement passes the grid it drew; the aura-group pin and options use it too.
function Engine.EffectiveAlignment(group, rows, cols)
    rows = rows or math.max(1, Store.Resolve(group, "arrangement", "rows") or 1)
    cols = cols or math.max(1, Store.Resolve(group, "arrangement", "cols") or 6)
    local shape = GridShape(rows, cols)
    local a = Store.Resolve(group, "arrangement", "alignment") or "center"
    if not ALIGN_VALID[shape][a] then
        a = ALIGN_REMAP[shape][a] or ((shape == "multi") and "center_h" or "center")
    end
    return a, shape
end

-- Busy means the swipe is running: a cooldown, or a totem that is down. A live
-- totem sits in the factory's ready state (it wears the ready glows), so
-- totems invert: "show only what is running" must show the live ones.
local function DynBusy(rec, f)
    if rec.kind == "totem" then return f._adOnCooldown ~= true end
    return f._adOnCooldown == true
end

local function DynDropsOut(rec, f, collapse)
    -- Items, trinkets and ammo their stock hides always close their cell, and
    -- so does a passive trinket in an on-use-only slot.
    if NS.Factory.StockHidden(f, rec) then return true end
    if rec.kind == "trinket" and f._adPassive then return true end
    -- An inert icon gives up its cell under any drop-out rule, aura icons too
    -- (conditions are plain reads). A faded icon keeps its cell.
    if NS.Conditions and NS.Conditions.IsOwnInert(rec) then return true end
    -- Aura holders are occlusion-only: whether the aura is up can't be read in
    -- combat on Forever, so they always keep one cell. Auras that come and go
    -- belong in an Aura Group.
    if rec.kind == "aura" or collapse == "none" then return false end
    if collapse == "ready" then return not DynBusy(rec, f) end
    if collapse == "cooldown" then return DynBusy(rec, f) end
    if collapse == "hidden" then return (f._adStateAlpha or 1) <= 0 end
    return false
end

-- Top-left corner of visual cell (vr, vc), from the full grid's top-left with
-- y down: whole pixels, as every term is.
local function CellXY(ctx, vr, vc)
    return ctx.pad + vc * ctx.stepX, ctx.pad + vr * ctx.stepY
end

-- A one-row (or one-column) group's line widens its steps for a member wider
-- (taller) than the slot by the static grid's cascade terms, so a full line
-- lands on the static cells and a short one never overlaps. sizes, the steps'
-- extras (cum) and each member's overhang (over); nil when nothing is bigger.
local function LineCascade(ctx, items, horiz)
    local slot = horiz and ctx.slotW or ctx.slotH
    local sizes, any = {}, false
    for i, it in ipairs(items) do
        local sz = slot
        if it.rec then
            local w, h = MemberSize(it.rec, ctx.slotW, ctx.slotH)
            sz = math.max(slot, Snap(horiz and w or h, ctx.k))
        end
        sizes[i] = sz
        if sz > slot then any = true end
    end
    if not any then return nil end
    local function Over(sz) return Snap(math.max(0, (sz - slot) / 2), ctx.k) end
    local cum, c = { 0 }, 0
    for i = 2, #items do
        local extra = (sizes[i - 1] + sizes[i]) / 2 - slot
        if extra > 0 then c = c + Snap(extra, ctx.k) end
        cum[i] = c
    end
    return { sizes = sizes, cum = cum, total = c, over = Over,
        lo = Over(sizes[1]), hi = Over(sizes[#items]) }
end

-- Packs items along one visual row, left to right, against the aligned edge or
-- centered. A full row lands on the static cells, so Dynamic never nudges it.
-- Corners, as CellXY; centred, a block lands where a frame its size centred
-- on the group's spot would (ctx.leanX / leanY, CenterLean): a spare pixel
-- falls right and below, as SnapPlacement's. line: the group is this one row,
-- so its members' own widths and the static grid's row overhangs count. Each
-- target is { x, y, overhang left, right, up, down }.
local function PackRow(ctx, items, align, vr, out, line)
    local n = #items
    if n == 0 then return end
    local lc = line and LineCascade(ctx, items, true)
    local span = n * ctx.stepX - ctx.spacingX + (lc and lc.total or 0)
    local lo, hi = lc and lc.lo or 0, lc and lc.hi or 0
    local x0
    if align == "left" then
        x0 = ctx.pad + lo
    elseif align == "right" then
        x0 = ctx.contentW - ctx.pad - hi - span
    else
        local ext = lo + span + hi
        local px = UIPx(ctx.k)
        local v = (ctx.contentW - ext) / 2 + (ctx.leanX or 0)
        x0 = (px and PixRoundLeft(v, px) or FloorPx((ctx.contentW - ext) / 2, ctx.k)) + lo
    end
    local _, y = CellXY(ctx, vr, 0)
    local up, down = 0, 0
    if line and ctx.cascade then
        up, down = ctx.cascade.topOver or 0, ctx.cascade.bottomOver or 0
        y = y + up
    end
    for i, it in ipairs(items) do
        local o = lc and lc.over(lc.sizes[i]) or 0
        out[it] = { x0 + (i - 1) * ctx.stepX + (lc and lc.cum[i] or 0), y, o, o, up, down }
    end
end

local function PackCol(ctx, items, align, vc, out, line)
    local n = #items
    if n == 0 then return end
    local lc = line and LineCascade(ctx, items, false)
    local span = n * ctx.stepY - ctx.spacingY + (lc and lc.total or 0)
    local lo, hi = lc and lc.lo or 0, lc and lc.hi or 0
    local y0   -- the first slot's top edge
    if align == "top" then
        y0 = ctx.pad + lo
    elseif align == "bottom" then
        y0 = ctx.contentH - ctx.pad - hi - span
    else
        -- measured from the bottom, where the lean is: the frame's sat dy low
        local ext = lo + span + hi
        local px = UIPx(ctx.k)
        local rest = ctx.contentH - ext
        y0 = (px and (rest - PixRound(rest / 2 + (ctx.leanY or 0), px)) or FloorPx(rest / 2, ctx.k)) + lo
    end
    local x = CellXY(ctx, 0, vc)
    local left, right = 0, 0
    if line and ctx.cascade then
        left, right = ctx.cascade.leftOver or 0, ctx.cascade.rightOver or 0
        x = x + left
    end
    for i, it in ipairs(items) do
        local o = lc and lc.over(lc.sizes[i]) or 0
        out[it] = { x, y0 + (i - 1) * ctx.stepY + (lc and lc.cum[i] or 0), left, right, o, o }
    end
end

-- First come, first served: survivors keep their order, newcomers join at the
-- end in cell order, so a batch arriving together gets a stable order.
local function FcfsList(gid, active)
    local byId, seen, out = {}, {}, {}
    for _, m in ipairs(active) do byId[m.rec.id] = m end
    for _, id in ipairs(fcfsOrders[gid] or {}) do
        local m = byId[id]
        if m and not seen[id] then
            out[#out + 1] = m
            seen[id] = true
        end
    end
    for _, m in ipairs(active) do
        if not seen[m.rec.id] then
            out[#out + 1] = m
            seen[m.rec.id] = true
        end
    end
    local ids = {}
    for i, m in ipairs(out) do ids[i] = m.rec.id end
    fcfsOrders[gid] = ids
    return out
end

-- Where each surviving member goes, as corners on the full grid. One row
-- or column: the order list along the fill direction, aligned. Multi-row: each
-- icon keeps its visual row or column and slides toward the aligned edge.
local function DynTargets(group, ctx, align, shape)
    local collapse = Store.Resolve(group, "arrangement", "dynamicCollapse") or "none"
    local active = {}
    for _, m in ipairs(ctx.members) do
        m.out = DynDropsOut(m.rec, m.f, collapse)
        local stays = not m.out
        for _, x in ipairs(m.mates or {}) do
            x.out = DynDropsOut(x.rec, x.f, collapse)
            if not x.out then stays = true end
        end
        if stays then active[#active + 1] = m end
    end
    local out = {}
    if shape == "multi" then
        local colGravity = align == "top" or align == "bottom" or align == "center_v"
        local lines = {}
        for _, m in ipairs(active) do
            local r = math.floor(m.key / ctx.cols)
            local c = m.key % ctx.cols
            m.vc = (ctx.growthH == "LEFT") and (ctx.cols - 1 - c) or c
            m.vr = (ctx.growthV == "UP") and (ctx.needRows - 1 - r) or r
            local li = colGravity and m.vc or m.vr
            local L = lines[li]
            if not L then
                L = {}
                lines[li] = L
            end
            L[#L + 1] = m
        end
        for li, L in pairs(lines) do
            if colGravity then
                table.sort(L, function(a, b) return a.vr < b.vr end)
                PackCol(ctx, L, (align == "center_v") and "center" or align, li, out)
            else
                table.sort(L, function(a, b) return a.vc < b.vc end)
                PackRow(ctx, L, (align == "center_h") and "center" or align, li, out)
            end
        end
    else
        local list = active   -- already in cell order = priority
        if collapse ~= "none"
            and Store.Resolve(group, "arrangement", "dynamicOrder") == "fcfs" then
            list = FcfsList(group.id, active)
        end
        local rev = (shape == "horizontal" and ctx.growthH == "LEFT")
            or (shape == "vertical" and ctx.growthV == "UP")
        local vis = {}
        for i, m in ipairs(list) do vis[rev and (#list - i + 1) or i] = m end
        if shape == "horizontal" then
            PackRow(ctx, vis, align, 0, out, true)
        else
            PackCol(ctx, vis, align, 0, out, true)
        end
    end
    return out
end

-- A group with nothing up: one slot, where the first icon will appear.
local function DynEmptyXY(ctx, align, shape)
    local tmp, lone = {}, {}
    if shape == "horizontal" then
        PackRow(ctx, { lone }, align, 0, tmp, true)
    elseif shape == "vertical" then
        PackCol(ctx, { lone }, align, 0, tmp, true)
    else
        local vc = (ctx.growthH == "LEFT") and (ctx.cols - 1) or 0
        local vr = (ctx.growthV == "UP") and (ctx.needRows - 1) or 0
        if align == "top" or align == "bottom" or align == "center_v" then
            PackCol(ctx, { lone }, (align == "center_v") and "center" or align, vc, tmp)
        else
            PackRow(ctx, { lone }, (align == "center_h") and "center" or align, vr, tmp)
        end
    end
    return tmp[lone][1], tmp[lone][2]
end

-- Shrink to content: the survivors' box, its top-left corner on the full grid
-- and its size. A member bigger than its slot reaches past it by its overhangs.
local function DynBox(ctx, targets, align, shape)
    local x1, x2, y1, y2
    for _, t in pairs(targets) do
        local l, r = t[1] - (t[3] or 0), t[1] + ctx.slotW + (t[4] or 0)
        local u, d = t[2] - (t[5] or 0), t[2] + ctx.slotH + (t[6] or 0)
        if not x1 then
            x1, x2, y1, y2 = l, r, u, d
        else
            if l < x1 then x1 = l end
            if r > x2 then x2 = r end
            if u < y1 then y1 = u end
            if d > y2 then y2 = d end
        end
    end
    if not x1 then
        x1, y1 = DynEmptyXY(ctx, align, shape)
        x2, y2 = x1 + ctx.slotW, y1 + ctx.slotH
    end
    return x1 - ctx.pad, y1 - ctx.pad, (x2 - x1) + 2 * ctx.pad, (y2 - y1) + 2 * ctx.pad
end

-- Places a dynamic group's members, for the full rebuild and the state-edge
-- re-place (ctx is what the last full rebuild measured). Returns true when the
-- container's size changed, so the caller can re-anchor what is pinned to it.
local function DynApply(group, gf, ctx)
    local align, shape = Engine.EffectiveAlignment(group, ctx.needRows, ctx.cols)
    -- the full grid's lean: off the frame when it was last snapped at full
    -- size (the rebuild's snap, an anchored group's own); a shrunk box keeps
    -- the one its first pass read
    local lx, ly = CenterLean(gf, math.max(ctx.contentW, Snap(4, ctx.k)), math.max(ctx.contentH, Snap(4, ctx.k)))
    if lx then ctx.leanX, ctx.leanY = lx, ly end
    ctx.usedLeanX, ctx.usedLeanY = ctx.leanX or 0, ctx.leanY or 0
    local targets = DynTargets(group, ctx, align, shape)
    -- the box's top-left corner on the full grid, and its size
    local bx, by, w, h = 0, 0, ctx.contentW, ctx.contentH
    if Store.Resolve(group, "arrangement", "dynamicShrink") == true then
        bx, by, w, h = DynBox(ctx, targets, align, shape)
    end
    w, h = math.max(w, Snap(4, ctx.k)), math.max(h, Snap(4, ctx.k))
    local sizeChanged = gf._adDynW ~= w or gf._adDynH ~= h
    gf._adDynW, gf._adDynH = w, h
    gf:SetSize(w, h)
    -- A free group moves by the box's offset, so icons keep their screen spots.
    -- An anchored group keeps its anchor point; the icons sit inside the box.
    PlaceGroupRoot(group, gf, bx + w / 2 - ctx.contentW / 2, ctx.contentH / 2 - by - h / 2)
    local smooth = Store.Resolve(group, "arrangement", "smoothMovement") == true
    local dur = Store.Resolve(group, "arrangement", "smoothDuration") or 0.18
    local function Put(m, t)
        local f, rec = m.f, m.rec
        if Factory.frames[rec.id] == f then
            -- one icon of a stack out on its own: the others hold the spot
            if t and not m.out then
                -- Where the icon is now, relative to this pass's box, so a
                -- box that moved doesn't make a standing icon jump.
                local sx, sy = (f._adDynOX or 0) - bx, (f._adDynOY or 0) - by
                local a = dynAnims[f]
                local fromX, fromY
                if a and a.p == gf then
                    fromX, fromY = a.x + sx, a.y + sy
                elseif f._adDynParent == gf and f:IsShown() then
                    fromX, fromY = f._adDynX + sx, f._adDynY + sy
                end
                -- Target corner, computed rather than read back off the frame.
                local tx, ty = PlaceCell(f, rec, gf, t[1] - bx, t[2] - by, ctx.slotW, ctx.slotH)
                if smooth and fromX
                    and (math.abs(fromX - tx) > 0.5 or math.abs(fromY - ty) > 0.5) then
                    StartDynAnim(f, gf, fromX, fromY, tx, ty, dur)
                else
                    dynAnims[f] = nil
                end
                f._adDynParent, f._adDynX, f._adDynY = gf, tx, ty
                f._adDynOX, f._adDynOY = bx, by
                f:Show()
            else
                -- Dropped out: stays attached, so its state edges bring it back.
                dynAnims[f] = nil
                f._adDynParent = nil
                f:Hide()
            end
        end
    end
    for _, m in ipairs(ctx.members) do
        local t = targets[m]
        Put(m, t)
        for _, x in ipairs(m.mates or {}) do Put(x, t) end
    end
    return sizeChanged
end

-- An anchored group's frame snaps after its icons were placed (the anchors
-- post-pass, a target that resized): a new lean places them again at once,
-- so nothing shifts a pixel on the next state edge.
if NS.Anchor then
    NS.Anchor.onSnap = function(rec, frame)
        if frame._adIcons and groupFrames[rec.id] == frame then Engine.SyncIconsArea(rec, frame) end
        local ctx = rec and rec.type == "group" and dynCtx[rec.id]
        if not ctx or editMode or groupFrames[rec.id] ~= frame or not frame:IsShown() then return end
        local lx, ly = CenterLean(frame, math.max(ctx.contentW, Snap(4, ctx.k)), math.max(ctx.contentH, Snap(4, ctx.k)))
        if lx and (math.abs(lx - (ctx.usedLeanX or 0)) > 0.001 or math.abs(ly - (ctx.usedLeanY or 0)) > 0.001) then
            DynApply(rec, frame, ctx)
        end
    end
end

-- The spot a layout is pinned to as an offset from the screen's middle, in
-- UIParent units; the middle (nil) reads nothing, so it stays exactly 0, 0.
local function PinSpot(pin)
    if not pin then return 0, 0 end
    local w, h = tonumber(UIParent:GetWidth()) or 0, tonumber(UIParent:GetHeight()) or 0
    local x = (pin:find("LEFT") and -w / 2) or (pin:find("RIGHT") and w / 2) or 0
    local y = (pin:find("BOTTOM") and -h / 2) or (pin:find("TOP") and h / 2) or 0
    return x, y
end

local function EnsureLayoutFrame(rec)
    local f = layoutFrames[rec.id]
    if not f then
        f = CreateFrame("Frame", "ArcUIv2Layout" .. rec.id, UIParent, "BackdropTemplate")
        f:SetSize(2, 2)
        f:SetMovable(true)
        f:SetClampedToScreen(true)
        f.drag = CreateFrame("Frame", nil, f, "BackdropTemplate")
        f.drag:SetPoint("TOPLEFT", -60, 20)
        f.drag:SetPoint("BOTTOMRIGHT", 60, -20)
        f.drag:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        f.drag:SetBackdropColor(0.247, 0.788, 0.949, 0.10)
        f.drag:SetBackdropBorderColor(0.247, 0.788, 0.949, 0.9)
        f.drag:EnableMouse(true)
        f.drag:RegisterForDrag("LeftButton")
        -- behind the items it wraps: they keep their own clicks and drags
        f.drag:SetFrameStrata("BACKGROUND")
        f.drag:Hide()
        f.dragLabel = f.drag:CreateFontString(nil, "OVERLAY")
        f.dragLabel:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        f.dragLabel:SetPoint("TOP", 0, -3)
        f.drag:SetScript("OnDragStart", function()
            if Store.Locked(rec) then return end
            f:StartMoving()
            if NS.Pins then NS.Pins.DragStart() end
        end)
        f.drag:SetScript("OnDragStop", function()
            if Store.Locked(rec) then return end
            f:StopMovingOrSizing()
            if NS.Pins then NS.Pins.DragStop() end
            -- pos is in UIParent units from the pinned spot; the frame's
            -- centre is in its own, which the layout's scale multiplies. An
            -- axis whose whole number holds keeps a fraction a pin change left.
            local cx, cy = f:GetCenter()
            local ux, uy = UIParent:GetCenter()
            if cx and ux then
                local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
                local ax, ay = PinSpot(Store.LayoutPin(rec))
                local ox, oy = Store.LayoutPos(rec)
                local nx = math.floor(cx * k - ux - ax + 0.5)
                local ny = math.floor(cy * k - uy - ay + 0.5)
                Store.SetLayoutPos(rec, (nx ~= math.floor(ox + 0.5)) and nx or nil,
                    (ny ~= math.floor(oy + 0.5)) and ny or nil)
            end
            Engine.Rebuild()
        end)
        layoutFrames[rec.id] = f
    end
    return f
end

-- A layout's container: its scale first, so every snap of what it holds
-- measures at it, then its spot, whose offset counts in the frame's own
-- scaled units (pos / scale keeps the layout's point where pos puts it, and
-- the layout grows from there). The strata it sets goes on the container;
-- each element takes it in its own pass. Scale and strata are written only
-- on a change, so a layout never set never has either written.
local function PlaceLayoutFrame(layout, container)
    local k = Store.LayoutScale(layout)
    if (container._adScale or 1) ~= k then
        container:SetScale(k)
        container._adScale = k
    end
    -- a shift moves the container's MEDIUM: a free icon on AUTO moves once
    local n = LayoutShiftOf(layout)
    local ls = LayoutStrataOf(layout) or (n and EditStrata(ShiftStrata("MEDIUM", n))) or nil
    if container._adStrata ~= ls then
        container:SetFrameStrata(ls or "MEDIUM")
        container._adStrata = ls
        -- the move box stays behind every item, whatever the layout's strata
        if container.drag then container.drag:SetFrameStrata("BACKGROUND") end
    end
    -- on the spot it is pinned to, so a new resolution or UI scale keeps
    -- its distance from that spot
    local x, y = Store.LayoutPos(layout)
    container:ClearAllPoints()
    container:SetPoint("CENTER", UIParent, Store.LayoutPin(layout) or "CENTER", x / k, y / k)
end

local function EnsureGroupFrame(rec)
    local f = groupFrames[rec.id]
    if not f then
        f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        groupFrames[rec.id] = f
    end
    return f
end

-- Dragged on screen only while editing, never under a lock (on the record or
-- its layout; a group's lock leaves its icons free).
local function CanMove(rec)
    return editMode and not Store.Locked(rec)
end

-- Saves a drop: round the offset, store it, then re-place from the stored
-- value so the live anchor and the saved one can't disagree.
local function SaveRelativePosition(f, rec)
    local parent = f:GetParent()
    if not (rec and parent) then return end
    local cx, cy = f:GetCenter()
    local px, py = parent:GetCenter()
    if not (cx and px) then return end
    rec.pos = rec.pos or {}
    -- An icon's saved pos excludes its visual offset, or a drag would bake the
    -- offset in and the rebuild would add it again.
    local offX, offY = 0, 0
    if rec.type == "icon" then
        offX = Store.Resolve(rec, "position", "offsetX") or 0
        offY = Store.Resolve(rec, "position", "offsetY") or 0
    end
    rec.pos.x = math.floor(cx - px - offX + 0.5)
    rec.pos.y = math.floor(cy - py - offY + 0.5)
    SnapPlacement(f, parent, rec.pos.x + offX, rec.pos.y + offY)
end

-- Group edit chrome: a green border and a title bar with the group's name.
-- Click the bar to open the group's options, drag it to move the group. The
-- container stays click-through so gaps between icons never eat clicks.
local GROUP_GREEN = { 0.2, 0.9, 0.2 }
local GROUP_TEXT = { 0.85, 1, 0.85 }
-- The item the editor has open: its Edit chip reads Editing in this yellow,
-- and a group, which has no chip, turns its name this yellow.
local EDIT_YELLOW = { 1, 0.82, 0 }

-- Settings "Group frames while editing", its one reader: nil draws the
-- outline and its fill, "border" the outline alone, "none" neither.
function Engine.GroupEditFrames()
    local v = Store.GetSetting("groupEditFrames")
    if v == "border" or v == "none" then return v end
    return nil
end

-- The outline's resting colour. Under "none", and while the on-screen mode
-- draws its own outlines, it turns clear rather than hidden, so nothing
-- anchored to it moves and a drag's drop highlight still lands on it.
local function RestGroupEdge(border)
    local a = (screenEditing or Engine.GroupEditFrames() == "none") and 0 or 0.9
    border:SetBackdropBorderColor(GROUP_GREEN[1], GROUP_GREEN[2], GROUP_GREEN[3], a)
end
Engine.RestGroupEdge = RestGroupEdge

-- The fill inside the outline: the colour WireGroupEdit picked, clear while
-- the on-screen mode runs.
local function PaintGroupFill(ch)
    local c = ch.fillRGBA
    if not c then return end
    ch.border:SetBackdropColor(c[1], c[2], c[3], screenEditing and 0 or c[4])
end

local function EnsureGroupChrome(gf)
    if gf._adChrome then return gf._adChrome end
    local ch = {}
    local o = CreateFrame("Frame", nil, gf, "BackdropTemplate")
    o:SetPoint("TOPLEFT", -3, 3)
    o:SetPoint("BOTTOMRIGHT", 3, -3)
    o:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    o:SetBackdropColor(0, 0, 0, 0.5)
    o:SetBackdropBorderColor(GROUP_GREEN[1], GROUP_GREEN[2], GROUP_GREEN[3], 0.9)
    o:EnableMouse(false)
    ch.border = o

    -- The group's name as bare text on its own top edge, no box, only as wide
    -- as the name (WireGroupEdit sizes it), so whatever is placed just above
    -- the group stays in view. It is the drag handle; with names off a small
    -- green grip (bar.grip) marks where to grab.
    local bar = CreateFrame("Button", nil, gf)
    bar:SetHeight(12)
    bar:SetPoint("CENTER", o, "TOP", 0, -3)
    bar.grip = bar:CreateTexture(nil, "ARTWORK")
    bar.grip:SetPoint("LEFT", 0, 0)
    bar.grip:SetPoint("RIGHT", 0, 0)
    bar.grip:SetHeight(4)
    bar.grip:SetColorTexture(GROUP_GREEN[1], GROUP_GREEN[2], GROUP_GREEN[3], 0.9)
    bar.grip:Hide()
    bar:RegisterForDrag("LeftButton")
    bar.fs = bar:CreateFontString(nil, "OVERLAY")
    bar.fs:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
    bar.fs:SetPoint("CENTER", 0, 0)
    bar.fs:SetTextColor(GROUP_TEXT[1], GROUP_TEXT[2], GROUP_TEXT[3])
    -- with names off the tab is a blank grip: its tooltip names the group
    bar:SetScript("OnEnter", function()
        bar.fs:SetTextColor(1, 1, 0.5)
        -- a locked group says why it does not move
        if (bar.fs:GetText() == "" or bar._adLocked) and bar._adName then
            GameTooltip:SetOwner(bar, "ANCHOR_TOP")
            GameTooltip:SetText(bar._adName, 1, 1, 1)
            if bar._adLocked then
                GameTooltip:AddLine(Tr("Locked: it stays where it is. Unlock it beside its eye in the list."),
                    0.8, 0.8, 0.8, true)
            end
            GameTooltip:Show()
        end
    end)
    bar:SetScript("OnLeave", function()
        local c = bar._adEditing and EDIT_YELLOW or GROUP_TEXT
        bar.fs:SetTextColor(c[1], c[2], c[3])
        if GameTooltip:IsOwned(bar) then GameTooltip:Hide() end
    end)
    bar:SetScript("OnDragStart", function()
        if gf:IsMovable() then
            gf._adMoving = true
            gf:StartMoving()
            -- game frames pinned to it follow the drag
            if NS.Pins then NS.Pins.DragStart() end
        end
    end)
    bar:SetScript("OnDragStop", function()
        -- a drag that never started (a locked group) saves nothing
        if not gf._adMoving then return end
        gf._adMoving = nil
        gf:StopMovingOrSizing()
        if NS.Pins then NS.Pins.DragStop() end
        local grec = Store.Get(gf._adRecId)
        if grec and Store.Resolve(grec, "anchor", "anchorEnabled") == true
            and SaveAnchoredOffsets(gf, grec) then
            return
        end
        SaveRelativePosition(gf, grec)
    end)
    bar:SetScript("OnClick", function()
        local r = Store.Get(gf._adRecId)
        if r and NS.Options and NS.Options.Select then
            NS.Options.Select("group", r.id)
        end
    end)
    ch.bar = bar
    gf._adChrome = ch
    return ch
end

-- Bars: the engine creates, sizes, places and drags the holder, and
-- NS.Bars.EnsureBar(rec, f) owns everything inside it, alpha included (forced
-- visible in edit mode). The bars runtime loads first; the guard in PlaceBar
-- only covers a missing file.

local BAR_CYAN = { 0.247, 0.788, 0.949 }

-- A bar holder's size, the one path for everything sized from it: scale
-- multiplies width and height rather than calling SetScale, one unit is the
-- floor (a one-pixel line is a legal bar). With the holder, each axis an
-- anchor's Match width / height gave (Core\AD_Anchor.lua keeps it on the frame)
-- replaces the setting, so the bar glows draw around the matched rect.
function Engine.BarSize(rec, f)
    local w = Store.Resolve(rec, "size", "width") or 220
    local h = Store.Resolve(rec, "size", "height") or 16
    local sc = Store.Resolve(rec, "size", "scale") or 1
    w, h = Snap(math.max(1, w * sc), rec), Snap(math.max(1, h * sc), rec)
    if f then return f._adMatchW or w, f._adMatchH or h end
    return w, h
end

-- A match on the holder changed (gained, followed a resized target, or lost):
-- it takes that size, and the glows, drawn from numbers, follow now rather than
-- on a size callback that may not come.
local function BarMatched(f)
    local rec = Store.Get(f._adRecId)
    if not rec then return end
    f:SetSize(Engine.BarSize(rec, f))
    local G = NS.Bars and NS.Bars.Glow
    if G and G.Sized then G.Sized(rec.id) end
end

local function EnsureBarFrame(rec)
    local f = barFrames[rec.id]
    if not f then
        f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        f:SetMovable(true)
        f:SetClampedToScreen(true)
        f._adOnMatch = BarMatched
        barFrames[rec.id] = f
    end
    return f
end

local function EnsureBarChrome(f)
    if f._adBarChrome then return f._adBarChrome end
    local ch = {}
    local chip = CreateFrame("Button", nil, f, "BackdropTemplate")
    -- Inside the bar's top-right corner: above the bar it covered whatever
    -- was placed there.
    chip:SetSize(Snap(24), Snap(10))
    chip:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Snap(2), -Snap(2))
    chip:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    chip:SetBackdropColor(0.05, 0.10, 0.13, 0.95)
    chip:SetBackdropBorderColor(BAR_CYAN[1], BAR_CYAN[2], BAR_CYAN[3], 0.9)
    chip.fs = chip:CreateFontString(nil, "OVERLAY")
    chip.fs:SetPoint("CENTER", 0, 0)
    if Factory and Factory.ChipText then
        -- the client's word; a longer word or a bigger letter grows the chip
        local need, cjk = Factory.ChipText(chip.fs, "EDIT", 7)
        if need then chip:SetSize(Snap(math.max(24, need + 6)), Snap(cjk and 14 or 10)) end
    else
        chip.fs:SetFont(STANDARD_TEXT_FONT, 7, "OUTLINE")
        chip.fs:SetText("EDIT")
    end
    chip.fs:SetTextColor(BAR_CYAN[1], BAR_CYAN[2], BAR_CYAN[3])
    chip:SetScript("OnClick", function()
        local r = Store.Get(f._adRecId)
        if r and NS.Options and NS.Options.Select then
            NS.Options.Select("bar", r.id)
        end
    end)
    ch.chip = chip
    f._adBarChrome = ch
    return ch
end

-- Widened for the longer word; it grows left from the corner it is pinned to.
-- rec: the bar, whose layout's scale its pixels are counted at.
local function PaintBarChip(chip, on, rec)
    local k = ScaleOf(rec)
    if (chip._adEditing or false) == on and chip._adK == k then return end
    chip._adEditing, chip._adK = on, k
    local c = on and EDIT_YELLOW or BAR_CYAN
    local word = on and "EDITING" or "EDIT"
    local need, cjk
    if Factory and Factory.ChipText then
        need, cjk = Factory.ChipText(chip.fs, word, 7)
    else
        chip.fs:SetText(word)
    end
    chip:SetSize(Snap(math.max(on and 36 or 24, need and (need + 6) or 0), k), Snap(cjk and 14 or 10, k))
    chip:ClearAllPoints()
    chip:SetPoint("TOPRIGHT", chip:GetParent(), "TOPRIGHT", -Snap(2, k), -Snap(2, k))
    chip:SetBackdropBorderColor(c[1], c[2], c[3], 0.9)
    chip.fs:SetTextColor(c[1], c[2], c[3])
end

local function WireBarDrag(f)
    if f._adBarDragHooked then return end
    f._adBarDragHooked = true
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        -- Pinned to the target's nameplate: the offset sliders place it, since
        -- its rect can be secret and a drag reads it.
        if self._adPlatePin then return end
        if self:IsMovable() and self:IsMouseEnabled() then
            self._adMoving = true
            self:StartMoving()
            -- a group anchored to it carries its pinned frames along
            if NS.Pins then NS.Pins.DragStart() end
            -- over everything while it travels; a Bar Group under it shows where it lands
            self._adOldStrata = self:GetFrameStrata()
            self:SetFrameStrata("TOOLTIP")
            if NS.BarGroups then NS.BarGroups.DragStart(self) end
        end
    end)
    f:SetScript("OnDragStop", function(self)
        -- a drag that never started (a locked bar, a nameplate pin) saves nothing
        if not self._adMoving then return end
        self._adMoving = nil
        self:StopMovingOrSizing()
        if NS.Pins then NS.Pins.DragStop() end
        local BG = NS.BarGroups
        local drop = BG and BG.DragStop(self)
        if self._adOldStrata then
            self:SetFrameStrata(self._adOldStrata)
            self._adOldStrata = nil
        end
        if self._adPlatePin then return end
        local rec = Store.Get(self._adRecId)
        -- onto a Bar Group: into it at that spot (or to that spot inside its own); the group
        -- places it from now on, so an anchor of its own goes
        if rec and drop then
            if NS.Anchor and NS.Anchor.IsEnabled(rec) then NS.Anchor.PickSet(rec, "none") end
            if not Store.MoveBar(rec.id, drop.group.id, drop.index) then Engine.QueueRebuild() end
            return
        end
        -- out of its Bar Group: a free bar where it was let go
        if rec and BG and Store.BarGroupOf(rec.id) then
            local lf = layoutFrames[rec.layoutId]
            if lf then
                self:SetParent(lf)
                SaveRelativePosition(self, rec)
            end
            if not Store.MoveBar(rec.id, nil) then Engine.QueueRebuild() end
            return
        end
        if rec and NS.Anchor and NS.Anchor.IsEnabled(rec)
            and NS.Anchor.SaveOffsets(rec, self) then
            NS.Anchor.Apply(rec, self)
            return
        end
        SaveRelativePosition(self, rec)
    end)
end

local function PlaceBar(rec, container)
    local f = EnsureBarFrame(rec)
    f._adRecId = rec.id
    f:SetParent(container)
    f:SetFrameStrata(ElementStrata(rec))
    f:SetFrameLevel(Store.Resolve(rec, "frame", "level") or 10)
    -- Its own size, which the free spot below is snapped for; the anchor
    -- post-pass gives a match back in this same rebuild. The glows draw at the
    -- kept match meanwhile, so an unchanged match never redraws them.
    f:SetSize(Engine.BarSize(rec))
    -- A kind with no place on screen (a wheel opens at the cursor): its
    -- runtime still gets the record, the holder stays hidden and anchors nothing.
    local KH = NS.Bars and NS.Bars.KINDS and NS.Bars.KINDS[rec.barKind]
    if KH and KH.noHolder then
        if NS.Anchor then NS.Anchor.Unregister(rec.id) end
        f:EnableMouse(false)
        f:Hide()
        NS.Bars.EnsureBar(rec, f)
        return
    end
    -- A bar in a drawn Bar Group sits in the group's frame, where the group
    -- puts it (Drivers\AD_BarGroups.lua); it anchors nothing, and a drag moves it
    -- to another spot in the group or out of it.
    local BG = NS.BarGroups
    local gf = BG and BG.FrameFor(rec)
    if gf then
        if NS.Anchor then NS.Anchor.Unregister(rec.id) end
        f:SetParent(gf)
        f:SetFrameStrata(gf:GetFrameStrata())
        f:SetFrameLevel(gf:GetFrameLevel() + 2)
        BG.PlaceMember(rec, f)
    else
        -- Place it free now and register it as an anchor source; the post-pass
        -- re-places it once every frame exists, so a bar can target a group,
        -- another bar, a layout or a named frame regardless of build order.
        if NS.Anchor then NS.Anchor.Register(rec, f) end
        SnapPlacement(f, container, rec.pos.x or 0, rec.pos.y or 0)
    end
    WireBarDrag(f)
    -- An anchored bar stays draggable: the drag edits its offsets, so it never
    -- detaches from its target.
    f:SetMovable(CanMove(rec))
    f:EnableMouse(editMode)
    local ch = EnsureBarChrome(f)
    -- Settings "Edit buttons on screen" can keep the bars' chips away; the
    -- harness's stand-in factory has no reader, so it counts as on.
    ch.chip:SetShown(editMode and (Factory.EditChipsOn == nil or Factory.EditChipsOn("bar")))
    if editMode then
        ch.chip:SetFrameStrata(CHROME_STRATA)
        ch.chip:SetFrameLevel(150)   -- under the group handle's 200
    else
        ch.chip:SetFrameStrata(f:GetFrameStrata())
    end
    if NS.Bars and NS.Bars.EnsureBar then
        NS.Bars.EnsureBar(rec, f)
        f:Show()
    else
        f:Hide()
    end
end

local function ReleaseBar(id)
    if NS.Anchor then NS.Anchor.Unregister(id) end
    if NS.Bars and NS.Bars.Release then NS.Bars.Release(id) end
    local f = barFrames[id]
    if f then f:Hide() end
end
Engine.ReleaseBar = ReleaseBar

-- Icon drag and drop: into, out of and between groups

-- The group under the dragged icon's center; a group ignores icons it does not
-- take (Store.GroupTakes).
-- The dragged icon's centre (its own units) in a group frame's units: the two
-- may sit in layouts of different scales.
local dropFrom   -- a frame that stands in for the dragged icon's own (the stack tray's)
local dropSkip   -- [iconId] = true: a whole stack being dragged
local function InGroupUnits(gf, cx, cy, iconId)
    local f = dropFrom or (iconId and Factory.frames[iconId])
    if not f then return cx, cy end
    local fs, gs = f:GetEffectiveScale(), gf:GetEffectiveScale()
    if not (fs and gs) or gs <= 0 then return cx, cy end
    return cx * fs / gs, cy * fs / gs
end

local function FindDropGroup(cx, cy, iconId)
    local rec = Store.Get(iconId)
    for gid, gf in pairs(groupFrames) do
        local grec = Store.Get(gid)
        -- a lock, the group's or its layout's, holds only the group's spot
        if grec and gf:IsShown()
            and not (rec and not Store.GroupTakes(grec, rec.kind)) then
            local l, r, t, b = gf:GetLeft(), gf:GetRight(), gf:GetTop(), gf:GetBottom()
            local gx, gy = InGroupUnits(gf, cx, cy, iconId)
            if l and gx >= l - 16 and gx <= r + 16 and gy >= b - 16 and gy <= t + 16 then
                return grec, gf
            end
        end
    end
end

-- Drop indicators: orange square = swap with the occupant, green square =
-- empty cell, green (same group) or cyan (other group) line = insert between
-- slots. TOOLTIP strata, so they draw over everything.
local DropSquare = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
DropSquare:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
DropSquare:SetFrameStrata("TOOLTIP")
DropSquare:SetFrameLevel(9999)
DropSquare:Hide()

local InsertLine = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
InsertLine:SetBackdrop({ bgFile = WHITE })
InsertLine:SetFrameStrata("TOOLTIP")
InsertLine:SetFrameLevel(9999)
InsertLine:Hide()

local function HideDropIndicators()
    DropSquare:Hide()
    InsertLine:Hide()
end

-- A grid group's slot, steps, spacings and padding, each rounded to whole
-- pixels on its own, so every step is the same pixel count at any scale.
-- Placement, the drop mapping and the grow arrows all read these.
local function GridMetrics(group)
    local R = function(field) return Store.Resolve(group, "arrangement", field) end
    -- iconSize is a scale where 36 = 1, applied to the base width and height;
    -- each term rounds to an integer first.
    local scale = math.floor((R("iconSize") or 36) + 0.5) / 36
    -- on the pixel grid of the group's layout, whose scale its frames carry
    local k = ScaleOf(group)
    local slotW = Snap(math.floor((R("iconWidth") or 36) * scale + 0.5), k)
    local slotH = Snap(math.floor((R("iconHeight") or 36) * scale + 0.5), k)
    local spBase = R("spacing") or 2
    local sep = R("separateSpacing") == true
    local spacingX = Snap(sep and (R("spacingX") or spBase) or spBase, k)
    local spacingY = Snap(sep and (R("spacingY") or spBase) or spBase, k)
    return slotW, slotH, slotW + spacingX, slotH + spacingY, spacingX, spacingY,
        Snap(R("containerPadding") or 0, k)
end
Engine.GridMetrics = GridMetrics

-- Oversized members (Use group scale off) widen their column and heighten
-- their row; later columns and rows shift so spacing stays between edges, and
-- the container grows to fit. cells = { [row * cols + col] = rec } in logical
-- cells; results are keyed by visual column and row. Placement and the drop
-- mapping share this, so a drop target always matches a drawn cell. k: the
-- group's layout scale (ScaleOf).
local function GroupCascade(cells, cols, needRows, slotW, slotH, growthH, growthV, k)
    local colW, rowH = {}, {}
    for key, rec in pairs(cells) do
        local row = math.floor(key / cols)
        local col = key % cols
        if growthH == "LEFT" then col = (cols - 1) - col end
        if growthV == "UP" then row = (needRows - 1) - row end
        local mw, mh = MemberSize(rec, slotW, slotH)
        mw, mh = Snap(mw, k), Snap(mh, k)
        if mw > (colW[col] or slotW) then colW[col] = mw end
        if mh > (rowH[row] or slotH) then rowH[row] = mh end
    end
    local cas = { colW = colW, rowH = rowH, colCum = {}, rowCum = {} }
    local cum = 0
    for c = 0, cols - 1 do
        cas.colCum[c] = cum
        if c < cols - 1 then
            local extra = ((colW[c] or slotW) + (colW[c + 1] or slotW)) / 2 - slotW
            if extra > 0 then cum = cum + Snap(extra, k) end
        end
    end
    cas.totalExtraW = cum
    cum = 0
    for r = 0, needRows - 1 do
        cas.rowCum[r] = cum
        if r < needRows - 1 then
            local extra = ((rowH[r] or slotH) + (rowH[r + 1] or slotH)) / 2 - slotH
            if extra > 0 then cum = cum + Snap(extra, k) end
        end
    end
    cas.totalExtraH = cum
    cas.leftOver = Snap(math.max(0, ((colW[0] or slotW) - slotW) / 2), k)
    cas.rightOver = Snap(math.max(0, ((colW[cols - 1] or slotW) - slotW) / 2), k)
    cas.topOver = Snap(math.max(0, ((rowH[0] or slotH) - slotH) / 2), k)
    cas.bottomOver = Snap(math.max(0, ((rowH[needRows - 1] or slotH) - slotH) / 2), k)
    return cas
end

-- A visual cell's slot corner from the container's TOPLEFT (x right, y down):
-- whole pixels, as every term is.
local function CascadeCorner(cas, col, row, stepX, stepY, pad)
    return pad + cas.leftOver + col * stepX + (cas.colCum[col] or 0),
        pad + cas.topOver + row * stepY + (cas.rowCum[row] or 0)
end

-- A visual cell's centre from the container's TOPLEFT (x right, y down), and
-- the cell's own width and height.
local function CascadeCell(cas, col, row, slotW, slotH, stepX, stepY, pad)
    local x, y = CascadeCorner(cas, col, row, stepX, stepY, pad)
    return x + slotW / 2, y + slotH / 2, cas.colW[col] or slotW, cas.rowH[row] or slotH
end

local function GroupDropInfo(grec, gf, cx, cy, skipId)
    if not (grec and gf) then return nil end
    local R = function(field) return Store.Resolve(grec, "arrangement", field) end
    local slotW, slotH, stepX, stepY, _, _, pad = GridMetrics(grec)
    local gl, gt = gf:GetLeft(), gf:GetTop()
    if not (gl and gt and stepX > 0 and stepY > 0) then return nil end
    cx, cy = InGroupUnits(gf, cx, cy, skipId)

    local cols = math.max(1, R("cols") or 6)
    local rows = math.max(1, R("rows") or 1)

    -- Occupancy without the dragged icon: cell -> member
    local byCell = {}
    local maxRow = rows - 1
    for _, r in ipairs(Store.IconsOf(grec)) do
        local gp = CellOf(r)
        if r.id ~= skipId and not (dropSkip and dropSkip[r.id]) and gp and ShowsRec(r) then
            byCell[(gp.row or 0) * cols + (gp.col or 0)] = r
            if (gp.row or 0) > maxRow then maxRow = gp.row end
        end
    end
    local needRows = math.max(rows, maxRow + 1)
    -- Lock Grid Size: drops may not target cells beyond the configured grid
    if R("lockGridSize") == true then needRows = rows end

    -- The drawn cells: every shown member, the dragged one included, since
    -- its old cell is still drawn.
    local growthH = R("growthH") or "RIGHT"
    local growthV = R("growthV") or "DOWN"
    local allCells = {}
    for _, r in ipairs(Store.IconsOf(grec)) do
        local gp = CellOf(r)
        if gp and ShowsRec(r) and (gp.col or 0) < cols then
            allCells[(gp.row or 0) * cols + (gp.col or 0)] = r
        end
    end
    local cas = GroupCascade(allCells, cols, needRows, slotW, slotH, growthH, growthV, ScaleOf(grec))

    -- Visual cell under the cursor: the nearest drawn cell centre.
    local relX = cx - gl
    local relY = gt - cy
    local col, row, bestX, bestY = 0, 0, math.huge, math.huge
    for c = 0, cols - 1 do
        local ccx = CascadeCell(cas, c, 0, slotW, slotH, stepX, stepY, pad)
        local d = math.abs(relX - ccx)
        if d < bestX then bestX, col = d, c end
    end
    for r = 0, needRows - 1 do
        local _, ccy = CascadeCell(cas, 0, r, slotW, slotH, stepX, stepY, pad)
        local d = math.abs(relY - ccy)
        if d < bestY then bestY, row = d, r end
    end

    -- Visual cell to logical cell (undo the growth flips)
    local lCol, lRow = col, row
    if growthH == "LEFT" then lCol = cols - 1 - lCol end
    if growthV == "UP" then lRow = needRows - 1 - lRow end

    local ccx, ccy, cw, ch = CascadeCell(cas, col, row, slotW, slotH, stepX, stepY, pad)
    local cell = { gf = gf, col = col, row = row, slotW = slotW, slotH = slotH,
        stepX = stepX, stepY = stepY, pad = pad,
        x = ccx, y = ccy, w = cw, h = ch }
    local occ = byCell[lRow * cols + lCol]
    if occ then
        return { mode = "swap", row = lRow, col = lCol, occupantId = occ.id,
            frame = Factory.frames[occ.id], cell = cell }
    end
    -- Empty cell: the icon lands here and stays (no packing).
    return { mode = "empty", row = lRow, col = lCol, cell = cell }
end

local function ShowDropIndicator(info, sameGroup)
    if not info then
        HideDropIndicators()
        return
    end
    if info.mode == "empty" and info.cell then
        local cl = info.cell
        -- the cell's numbers are in the group's units
        Engine.FollowScale(DropSquare, cl.gf)
        DropSquare:ClearAllPoints()
        DropSquare:SetSize(cl.w or cl.slotW, cl.h or cl.slotH)
        DropSquare:SetPoint("CENTER", cl.gf, "TOPLEFT", cl.x, -cl.y)
        DropSquare:SetBackdropColor(0, 1, 0, 0.3)
        DropSquare:SetBackdropBorderColor(0, 1, 0, 0.9)
        DropSquare:Show()
        InsertLine:Hide()
        return
    end
    if not info.frame then
        HideDropIndicators()
        return
    end
    Engine.FollowScale(DropSquare, info.frame)
    Engine.FollowScale(InsertLine, info.frame)
    if info.mode == "swap" then
        DropSquare:ClearAllPoints()
        DropSquare:SetPoint("TOPLEFT", info.frame, "TOPLEFT", 0, 0)
        DropSquare:SetPoint("BOTTOMRIGHT", info.frame, "BOTTOMRIGHT", 0, 0)
        DropSquare:SetBackdropColor(1, 0.5, 0, 0.3)
        DropSquare:SetBackdropBorderColor(1, 0.5, 0, 0.9)
        DropSquare:Show()
        InsertLine:Hide()
    else
        local r, g, b
        if sameGroup then r, g, b = 0, 1, 0 else r, g, b = 0, 1, 1 end
        InsertLine:ClearAllPoints()
        InsertLine:SetSize(4, (info.frame:GetHeight() or 36) + 8)
        if info.side == "left" then
            InsertLine:SetPoint("CENTER", info.frame, "LEFT", -1, 0)
        else
            InsertLine:SetPoint("CENTER", info.frame, "RIGHT", 1, 0)
        end
        InsertLine:SetBackdropColor(r, g, b, 0.9)
        InsertLine:Show()
        DropSquare:Hide()
    end
end

local dragState

-- The group and cell under any frame of ours, for an icon pulled out of a
-- stack's tray (UI\AD_StackHUD.lua).
function Engine.FindDrop(f, iconId)
    local cx, cy = f:GetCenter()
    if not cx then return nil end
    dropFrom = f
    local grec, gf = FindDropGroup(cx, cy, iconId)
    local info = grec and GroupDropInfo(grec, gf, cx, cy, iconId) or nil
    dropFrom = nil
    return grec, info
end
function Engine.ShowDrop(info, grec) ShowDropIndicator(info, grec ~= nil) end

-- A free icon's spot on its layout under that frame.
function Engine.FreeSpot(f, rec)
    local layout = Store.LayoutOf(rec)
    local lf = layout and layoutFrames[layout.id]
    local cx, cy = f:GetCenter()
    if not (lf and cx) then return nil end
    local px, py = lf:GetCenter()
    local fs, ls = f:GetEffectiveScale(), lf:GetEffectiveScale()
    if not (px and fs and ls) or ls <= 0 then return nil end
    return { layoutId = layout.id, x = cx * fs / ls - px, y = cy * fs / ls - py }
end

-- Escape, or the options closing: the dragged icon goes back where it was.
function Engine.CancelDrag()
    local st = dragState
    if not st then return end
    dragState, dropSkip = nil, nil
    local f = Factory.frames[st.id]
    if f then
        f:StopMovingOrSizing()
        f:SetScript("OnUpdate", nil)
        if f._adOldStrata then
            f:SetFrameStrata(f._adOldStrata)
            if NS.TextAnchor then NS.TextAnchor.Restrata(f) end
        end
    end
    if NS.Pins then NS.Pins.DragStop() end
    HideDropIndicators()
    if st.lastGF and st.lastGF._adChrome then RestGroupEdge(st.lastGF._adChrome.border) end
    Engine.QueueRebuild()
end

-- whole pixels on an icon's own layout scale
function Engine.SnapFor(rec, v) return math.max(Snap(1, ScaleOf(rec)), Snap(v, ScaleOf(rec))) end

-- a stack's icon in front, as the grid shows it
function Engine.ShowMember(f, rec) ShowIcon(f, rec) end

local function WireIconDrag(f)
    if f._adIconDragHooked then return end
    f._adIconDragHooked = true
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not (self:IsMovable() and self:IsMouseEnabled()) then return end
        -- A hover tooltip must not ride along with the dragged icon.
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        self:StartMoving()
        if NS.Pins then NS.Pins.DragStart() end
        dragState = { id = self._adRecId }
        local H = NS.StackHUD
        if H then
            dropSkip = {}
            for _, id in ipairs(NS.Stacks.Units(Store.Get(self._adRecId))) do dropSkip[id] = true end
            H.DragBegan()
        end
        self._adOldStrata = self:GetFrameStrata()
        self:SetFrameStrata("TOOLTIP")
        -- Live drop-target highlight while dragging.
        self:SetScript("OnUpdate", function(s)
            local cx, cy = s:GetCenter()
            if not (cx and dragState) then return end
            dragState.place = H and H.DragOver(s, Store.Get(dragState.id))
            if dragState.place ~= nil then
                dragState.grec, dragState.info = nil, nil
                HideDropIndicators()
                return
            end
            local grec, gf = FindDropGroup(cx, cy, dragState.id)
            if dragState.lastGF and dragState.lastGF ~= gf and dragState.lastGF._adChrome then
                RestGroupEdge(dragState.lastGF._adChrome.border)
            end
            if gf and gf._adChrome then
                gf._adChrome.border:SetBackdropBorderColor(1, 0.95, 0.3, 1)
            end
            dragState.lastGF, dragState.grec = gf, grec
            if grec then
                local drec = Store.Get(dragState.id)
                dragState.info = GroupDropInfo(grec, gf, cx, cy, dragState.id)
                ShowDropIndicator(dragState.info, drec and drec.groupId == grec.id)
            else
                dragState.info = nil
                HideDropIndicators()
            end
        end)
    end)
    f:SetScript("OnDragStop", function(self)
        -- a drag that never started (a locked icon) leaves it where it is
        if not (dragState and dragState.id == self._adRecId) then return end
        self:StopMovingOrSizing()
        if NS.Pins then NS.Pins.DragStop() end
        self:SetScript("OnUpdate", nil)
        HideDropIndicators()
        if self._adOldStrata then
            self:SetFrameStrata(self._adOldStrata)
            if NS.TextAnchor then NS.TextAnchor.Restrata(self) end
        end
        local st = dragState
        dragState = nil
        if st and st.lastGF and st.lastGF._adChrome then
            RestGroupEdge(st.lastGF._adChrome.border)
        end
        local rec = Store.Get(self._adRecId)
        if not rec then Engine.QueueRebuild() return end
        local cx, cy = self:GetCenter()
        local grec = st and st.grec
        -- a stack, a spot that can take this icon too, or the open tray
        if NS.StackHUD and cx then
            local info = grec and (st.info or GroupDropInfo(grec, groupFrames[grec.id], cx, cy, rec.id))
            dropSkip = nil
            if NS.StackHUD.Dropped(rec, grec, info, st.place) then return end
        end
        -- A group takes over the icon's placement, so it lets go of its anchor
        -- rather than keep one to snap back to once it leaves the group.
        if grec and cx and NS.Anchor and NS.Anchor.IsEnabled(rec) then
            NS.Anchor.PickSet(rec, "none")
        end
        if grec and cx then
            -- Onto an occupied cell of the same group: swap. Otherwise the icon
            -- moves to that cell. An illegal drop snaps back.
            local info = (st and st.info) or GroupDropInfo(grec, groupFrames[grec.id], cx, cy, rec.id)
            local ok
            if not info then
                Engine.QueueRebuild()
                return
            end
            if info.mode == "swap" and info.occupantId then
                if rec.groupId == grec.id then
                    -- the cells they are drawn in: either may be in a free
                    -- cell for now, its own held by another loaded icon
                    local occ = Store.Get(info.occupantId)
                    ok = occ ~= nil and Store.SwapCells(grec.id, rec.id, info.occupantId,
                        CellOf(rec), CellOf(occ))
                else
                    -- The occupant moves to the group's first free cell.
                    local occ = Store.Get(info.occupantId)
                    if occ then occ.gpos = nil end
                    ok = Store.MoveIcon(rec.id, grec.id, nil, nil,
                        { row = info.row, col = info.col })
                end
            else
                ok = Store.MoveIcon(rec.id, grec.id, nil, nil,
                    { row = info.row, col = info.col })
            end
            if not ok then
                Engine.QueueRebuild()
            end
        elseif cx then
            -- An anchored free icon keeps its anchor: the drag edits its offsets.
            if NS.Anchor and NS.Anchor.IsEnabled(rec)
                and NS.Anchor.SaveOffsets(rec, self) then
                NS.Anchor.Apply(rec, self)
                return
            end
            -- Outside any group: a free position on the icon's own layout.
            local layoutId = rec.layoutId
            if not layoutId and rec.groupId then
                local g = Store.Get(rec.groupId)
                layoutId = g and g.layoutId
            end
            local lf = layoutId and layoutFrames[layoutId]
            -- `a and f()` keeps only the first return, so py needs a real call.
            local px, py
            if lf then px, py = lf:GetCenter() end
            if px and py then
                Store.MoveIcon(rec.id, nil, layoutId, { x = cx - px, y = cy - py })
            else
                Engine.QueueRebuild()
            end
        else
            Engine.QueueRebuild()
        end
    end)
end

-- Grow arrows round the group open in the editor: bottom adds or removes a
-- row, left and right a column (the title bar holds the top). The clicked edge
-- moves while every icon stays put on screen. They are children of the group
-- at chrome strata, so they hide with it and an anchored bar can't take the
-- click. Every grid group gets all three pairs, aura groups included.
local ARROW_SIZE, ARROW_GAP, ARROW_PAD = 14, 2, 3
local ARROW_ADD = { 0.35, 0.90, 0.35 }
local ARROW_REMOVE = { 0.95, 0.40, 0.40 }
-- x and y: which side of the pair's center line the button sits on
local ARROW_SPECS = {
    { edge = "bottom", add = false, dir = "up",    point = "TOP",   rel = "BOTTOM", x = -1, y = 0 },
    { edge = "bottom", add = true,  dir = "down",  point = "TOP",   rel = "BOTTOM", x = 1,  y = 0 },
    { edge = "left",   add = true,  dir = "left",  point = "RIGHT", rel = "LEFT",   x = 0,  y = 1 },
    { edge = "left",   add = false, dir = "right", point = "RIGHT", rel = "LEFT",   x = 0,  y = -1 },
    { edge = "right",  add = true,  dir = "right", point = "LEFT",  rel = "RIGHT",  x = 0,  y = 1 },
    { edge = "right",  add = false, dir = "left",  point = "LEFT",  rel = "RIGHT",  x = 0,  y = -1 },
}
local ARROW_TIP = {
    bottom = { [true] = "Add a row at the bottom", [false] = "Remove the bottom row" },
    left = { [true] = "Add a column on the left", [false] = "Remove the left column" },
    right = { [true] = "Add a column on the right", [false] = "Remove the right column" },
}

local function ArrowTooltip(b)
    local s = b._adSpec
    GameTooltip:SetOwner(b, "ANCHOR_CURSOR")
    GameTooltip:SetText(Tr(ARROW_TIP[s.edge][s.add]), 1, 1, 1)
    if not b._adOK then
        local rows = s.edge == "bottom"
        local why
        if b._adWhy == "max" then
            why = Tr(rows and "Groups stop at %d rows." or "Groups stop at %d columns."):format(b._adCount or 20)
        elseif b._adWhy == "cap" then
            why = Tr("This group shows up to %d auras already."):format(b._adCount or 40)
        elseif b._adWhy == "min" then
            why = Tr(rows and "A group needs at least one row." or "A group needs at least one column.")
        elseif b._adWhy == "full" then
            why = Tr("This group holds %d icons, and they would not fit. Move one out first."):format(b._adCount or 0)
        end
        if why then GameTooltip:AddLine(why, 1, 0.5, 0.5, true) end
    end
    GameTooltip:Show()
end

-- One grid step, with the same Snap math as PlaceGroup.
local function GroupStep(g)
    local _, _, stepX, stepY = GridMetrics(g)
    return stepX, stepY
end

-- Rows the static grid actually draws; an overfull grid grows by rows.
local function DrawnRows(g)
    local rows = math.max(1, Store.Resolve(g, "arrangement", "rows") or 1)
    local cols = math.max(1, Store.Resolve(g, "arrangement", "cols") or 6)
    local maxRow = rows - 1
    for _, r in ipairs(Store.IconsOf(g)) do
        local gp = CellOf(r)
        if gp and gp.row and gp.col and gp.col < cols and gp.row > maxRow
            and ShowsRec(r) then
            maxRow = gp.row
        end
    end
    return maxRow + 1
end

local function ArrowClick(gf, spec)
    local g = Store.Get(gf._adRecId)
    if not (g and Store.GridEdgeCheck(g.id, spec.edge, spec.add)) then return end
    local stepX, stepY = GroupStep(g)
    local rowsBefore = DrawnRows(g)
    local colsBefore = math.max(1, Store.Resolve(g, "arrangement", "cols") or 6)
    -- a group showing every aura on a unit sizes its own box
    local UA = Store.ShowsAll(g) and NS.DriverUnitAuras or nil
    local box = UA and UA.Plan(g)
    -- An anchored group's position belongs to its anchor.
    local free = not (NS.Anchor and NS.Anchor.ResolveTarget(g))
    if not Store.GridEdge(g.id, spec.edge, spec.add) then return end
    if free and box then
        g.pos = g.pos or {}
        local after = UA.Plan(g)
        if spec.edge == "bottom" then
            g.pos.y = (g.pos.y or 0) - (after.boxH - box.boxH) / 2
        else
            local dx = (after.boxW - box.boxW) / 2
            g.pos.x = (g.pos.x or 0) + ((spec.edge == "left") and -dx or dx)
        end
    elseif free then
        g.pos = g.pos or {}
        if spec.edge == "bottom" then
            -- The box changed at the bottom: hold the top edge.
            g.pos.y = (g.pos.y or 0) - (DrawnRows(g) - rowsBefore) * stepY / 2
        else
            -- Hold the opposite edge: left grows leftward, right rightward.
            local cols = math.max(1, Store.Resolve(g, "arrangement", "cols") or 6)
            local dx = (cols - colsBefore) * stepX / 2
            g.pos.x = (g.pos.x or 0) + ((spec.edge == "left") and -dx or dx)
        end
    end
end

local function EnsureGroupArrows(gf)
    if gf._adArrows then return gf._adArrows end
    local anchor = EnsureGroupChrome(gf).border
    local half = ARROW_SIZE / 2 + ARROW_GAP / 2
    local list = {}
    for i, spec in ipairs(ARROW_SPECS) do
        local b = CreateFrame("Button", nil, gf, "BackdropTemplate")
        b:SetSize(ARROW_SIZE, ARROW_SIZE)
        b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        local c = spec.add and ARROW_ADD or ARROW_REMOVE
        b._adSpec, b._adColor = spec, c
        b:SetBackdropColor(c[1] * 0.22, c[2] * 0.22, c[3] * 0.22, 0.95)
        b:SetBackdropBorderColor(c[1], c[2], c[3], 0.9)
        local ox = (spec.edge == "left" and -ARROW_PAD)
            or (spec.edge == "right" and ARROW_PAD) or spec.x * half
        local oy = (spec.edge == "bottom" and -ARROW_PAD) or spec.y * half
        b:SetPoint(spec.point, anchor, spec.rel, ox, oy)
        -- Arrows use AT.MakeChevron, never a text glyph.
        b.chev = NS.AT.MakeChevron(b)
        b.chev:SetPoint("CENTER", 0, 0)
        b.chev:SetDir(spec.dir)
        b.chev:SetColor(c)
        b:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(1, 1, 1, 1)
            ArrowTooltip(self)
        end)
        b:SetScript("OnLeave", function(self)
            local cc = self._adColor
            self:SetBackdropBorderColor(cc[1], cc[2], cc[3], 0.9)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        b:SetScript("OnClick", function(self) ArrowClick(gf, self._adSpec) end)
        b:Hide()
        list[i] = b
    end
    gf._adArrows = list
    return list
end

local function UpdateGroupArrows(gf, rec)
    -- a group that places itself (Engine.HandlerFor) has no grid to grow, but
    -- one showing every aura on a unit grows its Rows and Columns (off plates)
    local grows = not Engine.HandlerFor(rec)
        or (Store.ShowsAll(rec) and Store.Resolve(rec, "unitAuras", "unit") ~= "nameplate")
    -- a lock keeps the grid's size as it is too
    local want = editMode and Store.GetSetting("showLayoutArrows") ~= false
        and not Store.Locked(rec)
        and NS.Options ~= nil and NS.Options.SelectedGroupId ~= nil
        and NS.Options.SelectedGroupId() == rec.id
        and grows
    if not (want or gf._adArrows) then return end
    for _, b in ipairs(EnsureGroupArrows(gf)) do
        local s = b._adSpec
        if want then
            b._adOK, b._adWhy, b._adCount = Store.GridEdgeCheck(rec.id, s.edge, s.add)
            b:SetAlpha(b._adOK and 1 or 0.35)
            b:SetFrameStrata(CHROME_STRATA)
            b:SetFrameLevel(200)
            b:Show()
            if GameTooltip:IsOwned(b) then ArrowTooltip(b) end
        else
            b:Hide()
        end
    end
end

-- Selection changed or the setting flipped: move the arrows without a rebuild.
function Engine.RefreshArrows()
    for gid, gf in pairs(groupFrames) do
        local rec = Store.Get(gid)
        if rec and gf:IsShown() then
            UpdateGroupArrows(gf, rec)
        elseif gf._adArrows then
            for _, b in ipairs(gf._adArrows) do b:Hide() end
        end
    end
end

-- A group has no Edit chip, so its name (with names off, its grip) turns
-- yellow while the editor has it open.
local function PaintGroupTab(bar, on)
    if (bar._adEditing or false) == on then return end
    bar._adEditing = on
    local c = on and EDIT_YELLOW or GROUP_TEXT
    bar.fs:SetTextColor(c[1], c[2], c[3])
    local g = on and EDIT_YELLOW or GROUP_GREEN
    bar.grip:SetColorTexture(g[1], g[2], g[3], 0.9)
end

-- The editor's pane refresh calls this on every selection change. Every
-- rebuild does too: it builds the chips of new items, and closing the window
-- ends edit mode through one.
function Engine.RefreshEditing()
    local O = NS.Options
    local id = editMode and O and O.EditingId and O.EditingId() or nil
    for bid, bf in pairs(barFrames) do
        local ch = bf._adBarChrome
        if ch then PaintBarChip(ch.chip, bid == id, Store.Get(bid)) end
    end
    for gid, gf in pairs(groupFrames) do
        local ch = gf._adChrome
        if ch then PaintGroupTab(ch.bar, gid == id) end
    end
    if Factory.SetEditing then
        for iid, f in pairs(Factory.frames) do Factory.SetEditing(f, iid == id) end
    end
    -- the text drag boxes follow the item being edited
    if NS.TextDrag then NS.TextDrag.Refresh() end
    if NS.StackHUD then NS.StackHUD.Refresh() end
end

local function WireGroupEdit(gf, rec)
    gf._adRecId = rec.id
    local ch = EnsureGroupChrome(gf)
    -- Settings "Show group names" (on until switched off); off leaves a small
    -- green grip, which still drags the group.
    local named = Store.GetSetting("groupNames") ~= false
    ch.bar._adName = rec.name
    ch.bar.fs:SetText(named and rec.name or "")
    ch.bar.grip:SetShown(not named)
    if named then
        -- a width read of 0 (a first frame) falls back to a width from the name
        local tw = ch.bar.fs:GetStringWidth() or 0
        if tw <= 0 then tw = #(rec.name or "") * 4 end
        ch.bar:SetSize(math.max(36, math.ceil(tw) + 10), 12)
    else
        ch.bar:SetSize(24, 8)
    end
    ch.border:SetFrameLevel(gf:GetFrameLevel())
    -- "Background while editing" (look.editFill): the fill inside the outline.
    -- Settings "Group frames while editing" clears the fill, or the fill and
    -- the outline: colours only, so nothing moves or resizes.
    local fill = Store.Resolve(rec, "look", "editFill")
    local c = ch.fillRGBA or {}
    ch.fillRGBA = c
    if Engine.GroupEditFrames() then
        c[1], c[2], c[3], c[4] = 0, 0, 0, 0
    elseif type(fill) == "table" then
        c[1], c[2], c[3], c[4] = fill[1] or 0, fill[2] or 0, fill[3] or 0, fill[4] or 1
    else
        c[1], c[2], c[3], c[4] = 0, 0, 0, 0.5
    end
    PaintGroupFill(ch)
    RestGroupEdge(ch.border)
    ch.border:SetShown(editMode)
    ch.bar:SetShown(editMode)
    -- While the panel is open the handle outranks every display, so a bar
    -- anchored on top of the group can't steal the drag.
    if editMode then
        ch.bar:SetFrameStrata(CHROME_STRATA)
        ch.bar:SetFrameLevel(200)
    else
        ch.bar:SetFrameStrata(gf:GetFrameStrata())
        ch.bar:SetFrameLevel(gf:GetFrameLevel() + 1)
    end
    -- The title bar is the drag handle; the container never takes the mouse.
    gf:SetMovable(CanMove(rec))
    gf:EnableMouse(false)
    ch.bar._adLocked = Store.Locked(rec)
    UpdateGroupArrows(gf, rec)
end

-- Group kinds that are not grids place themselves: the Reminder group
-- (Drivers\AD_DriverReminders.lua) is its pulse window. The engine keeps the
-- group's frame, spot, anchor, chrome and load; the handler owns what is
-- inside: place(group, gf, editMode) sizes the frame and fills it on every
-- rebuild, release(group) stops it while the group is not drawn.
Engine.GROUP_KINDS = {}
function Engine.RegisterGroupKind(kind, handler)
    Engine.GROUP_KINDS[kind] = handler
end

-- A grid group a handler takes over whole while claims(group) is true (an aura
-- group showing every aura on a unit, Drivers\AD_DriverUnitAuras.lua). Asked on
-- every rebuild, so a group moves between the grid and the handler with its
-- setting; the same place / release contract as a group kind.
Engine.GROUP_CLAIMS = {}
function Engine.RegisterGroupClaim(handler)
    Engine.GROUP_CLAIMS[#Engine.GROUP_CLAIMS + 1] = handler
end

-- The handler that places this group itself, or nil for the grid.
function Engine.HandlerFor(group)
    local gk = Engine.GROUP_KINDS[group.groupKind]
    if gk then return gk end
    for _, h in ipairs(Engine.GROUP_CLAIMS) do
        if h.claims(group) then return h end
    end
end

-- Drawn by this rebuild: loaded, or previewed while editing (ShowsRec).
Engine.Shows = ShowsRec

-- An icon a group kind places itself (the Reminder group's aura reminders):
-- a grid member's wiring at the handler's spot (a w x h cell whose top-left
-- corner is left, top from parent's top-left, y down, in whole pixels), never
-- dragged, as the handler owns the layout. Returns the frame, or nil
-- (released) when it is not drawn here.
function Engine.PlaceKindIcon(rec, parent, left, top, w, h)
    if not ShowsRec(rec) then
        Factory.Release(rec.id)
        NS.DriverCooldown.Detach(rec.id)
        return nil
    end
    local f = Factory.Ensure(rec)
    f:SetParent(parent)
    f:ClearAllPoints()
    dynAnims[f] = nil
    f._adDynParent = nil
    PlaceCell(f, rec, parent, left, top, w, h)
    Factory.ApplyStyle(f, rec)
    NS.DriverCooldown.Attach(rec, f)
    f:SetMovable(false)
    Factory.ApplyMouse(f, editMode, rec)
    Factory.SetEditMode(f, rec, editMode)
    GhostTag(f, rec)
    ShowIcon(f, rec)
    return f
end

-- The container's own look (Arrangement > Container), off by default; the
-- kinds that place themselves have it too.
local function ContainerLook(group, container)
    local showBorder = Store.Resolve(group, "look", "showBorder")
    local showBg = Store.Resolve(group, "look", "showBackground")
    if showBorder or showBg then
        -- a thicker edge lands on whole pixels; 1 stays the unit it always was
        local n = showBorder and tonumber(Store.Resolve(group, "look", "borderSize")) or 1
        container:SetBackdrop({
            bgFile = showBg and WHITE or nil,
            edgeFile = showBorder and WHITE or nil,
            edgeSize = (n > 1) and Snap(n, group) or 1,
        })
        if showBg then
            local c = Store.Resolve(group, "look", "bgColor") or { 0, 0, 0, 0.6 }
            container:SetBackdropColor(c[1], c[2], c[3], c[4] or 0.6)
        end
        if showBorder then
            local c = Store.Resolve(group, "look", "borderColor") or { 0.11, 0.16, 0.25, 1 }
            container:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
        end
    else
        container:SetBackdrop(nil)
    end
end

-- Grid placement: cols x rows of snapped slots, centered on the container.
local function PlaceGroup(group, container, flowMode)
    local icons = Store.IconsOf(group)
    -- In engine-flow mode the AuraContainer rows render the members, so shown
    -- stays empty and the release loop below frees every holder.
    local shown = {}
    if not flowMode then
        -- an aura not learned yet (Store.AuraDormant) comes last, so a learned
        -- icon sharing its cell keeps the cell
        local later = {}
        for _, rec in ipairs(icons) do
            if ShowsRec(rec) then
                if Store.AuraDormant and Store.AuraDormant(rec) then later[#later + 1] = rec else shown[#shown + 1] = rec end
            end
        end
        for _, rec in ipairs(later) do shown[#shown + 1] = rec end
    end

    local R = function(field) return Store.Resolve(group, "arrangement", field) end
    local slotW, slotH, stepX, stepY, spacingX, spacingY, pad = GridMetrics(group)
    local cols = math.max(1, R("cols") or 6)
    local rows = math.max(1, R("rows") or 1)

    -- Static grid: each member keeps a cell (rec.gpos), holes are legal and
    -- nothing packs. A member without one (new, imported) takes the first
    -- free cell in member order and keeps it. One whose cell another loaded
    -- icon holds, or past the columns, is drawn in the first free cell for
    -- this pass only and keeps its own: icons of other specs or talent builds
    -- share cells and load together only for a moment (a login, before the
    -- game answers known spells and talents), and a moved spot would stay
    -- moved. A drag gives it a new one. Overfull grids grow by rows.
    for _, rec in ipairs(icons) do drawnCell[rec.id] = nil end
    -- a stack is one member of the grid (Core\AD_Stacks.lua)
    local plan = NS.Stacks and NS.Stacks.Plan(group, shown, function(r) return MemberSize(r, slotW, slotH) end) or nil
    local placed = shown
    if plan then
        placed = {}
        for _, rec in ipairs(shown) do
            if not plan.skip[rec.id] then placed[#placed + 1] = rec end
        end
    end
    local occupied = {}
    local pending = {}
    local maxRow = rows - 1
    for _, rec in ipairs(placed) do
        local gp = rec.gpos
        if plan and plan.at[rec.id] then gp = plan.cell[rec.id] end
        local key = gp and gp.row and gp.col and gp.col < cols
            and (gp.row * cols + gp.col) or nil
        if key and not occupied[key] then
            occupied[key] = rec
            if gp.row > maxRow then maxRow = gp.row end
        else
            pending[#pending + 1] = rec
        end
    end
    for _, rec in ipairs(pending) do
        local k = 0
        while occupied[k] do k = k + 1 end
        occupied[k] = rec
        local cell = { row = math.floor(k / cols), col = k % cols }
        local owner = plan and plan.at[rec.id] or rec
        if owner.gpos == nil then owner.gpos = cell end
        drawnCell[rec.id] = cell
        if cell.row > maxRow then maxRow = cell.row end
    end

    -- Closed panel: DynApply places dynamic cooldown groups. Edit sessions draw
    -- the static grid for drag and drop; dynamic aura groups use flowMode.
    local dynamic = (not flowMode) and (not editMode) and group.groupKind ~= "aura"
        and R("dynamicLayout") == true

    -- A packing group keeps the rows it is set to while its members fit: a
    -- saved cell past them (left from a full row, or from more rows) is drawn
    -- in the last free cells, in order, for this pass; a drag moves it for good.
    if dynamic and #placed <= rows * cols then
        local cap, strays, free = rows * cols, {}, {}
        for key in pairs(occupied) do
            if key >= cap then strays[#strays + 1] = key end
        end
        if strays[1] then
            table.sort(strays)
            for c = 0, cap - 1 do
                if not occupied[c] then free[#free + 1] = c end
            end
            local base = #free - #strays
            for i, key in ipairs(strays) do
                local c = free[base + i]
                local rec = occupied[key]
                occupied[key], occupied[c] = nil, rec
                drawnCell[rec.id] = { row = math.floor(c / cols), col = c % cols }
            end
            maxRow = rows - 1
        end
    end
    local needRows = math.max(rows, maxRow + 1)
    -- every icon of a stack answers with the stack's cell
    if plan then
        for key, rec in pairs(occupied) do
            if plan.mates[rec.id] then
                local cell = { row = math.floor(key / cols), col = key % cols }
                drawnCell[rec.id] = cell
                for _, m in ipairs(plan.mates[rec.id]) do drawnCell[m.id] = cell end
            end
        end
    end

    local growthH = R("growthH") or "RIGHT"
    local growthV = R("growthV") or "DOWN"

    local k = ScaleOf(group)
    local cas = GroupCascade(occupied, cols, needRows, slotW, slotH, growthH, growthV, k)

    local contentW = Snap(cols * slotW + (cols - 1) * spacingX + pad * 2
        + cas.totalExtraW + cas.leftOver + cas.rightOver, k)
    local contentH = Snap(needRows * slotH + (needRows - 1) * spacingY + pad * 2
        + cas.totalExtraH + cas.topOver + cas.bottomOver, k)
    container:SetSize(math.max(contentW, Snap(4, k)), math.max(contentH, Snap(4, k)))
    container._adGridW, container._adGridH, container._adGridPad = contentW, contentH, pad
    ContainerLook(group, container)
    PlaceGroupRoot(group, container, 0, 0)

    if dynamic then
        -- Every member, dropped-out ones too, is sized at its static cell,
        -- styled and attached before DynApply places anything: ApplyStyle
        -- scales texts off the frame's height, the drop-out rule reads the
        -- state the drivers just fed, and state edges bring dropped icons back.
        local members = {}
        for key, rec in pairs(occupied) do
            local row = math.floor(key / cols)
            local col = key % cols
            if growthH == "LEFT" then col = (cols - 1) - col end
            if growthV == "UP" then row = (needRows - 1) - row end
            local cl, ct = CascadeCorner(cas, col, row, stepX, stepY, pad)
            local function Make(r)
                local f = Factory.Ensure(r)
                f:SetParent(container)
                f:ClearAllPoints()
                PlaceCell(f, r, container, cl, ct, slotW, slotH)
                Factory.ApplyStyle(f, r)
                NS.DriverCooldown.Attach(r, f)
                WireIconDrag(f)
                f:SetMovable(false)
                Factory.ApplyMouse(f, false, r)
                Factory.SetEditMode(f, r, false)
                dynOf[r.id] = group.id
                return { rec = r, f = f, key = key }
            end
            local m = Make(rec)
            for i, r in ipairs(plan and plan.mates[rec.id] or {}) do
                m.mates = m.mates or {}
                m.mates[i] = Make(r)
            end
            members[#members + 1] = m
        end
        table.sort(members, function(a, b) return a.key < b.key end)
        local ctx = { members = members, cols = cols, needRows = needRows,
            slotW = slotW, slotH = slotH, stepX = stepX, stepY = stepY,
            spacingX = spacingX, spacingY = spacingY, pad = pad,
            contentW = contentW, contentH = contentH,
            growthH = growthH, growthV = growthV,
            -- Oversized-member cascade: a one-row or one-column group packs
            -- by it (LineCascade); a multi-row grid steps uniformly.
            cascade = cas,
            -- the layout scale the pixel math of every later pass runs at
            k = k }
        dynCtx[group.id] = ctx
        -- The full grid size was just set above; DynApply may shrink it.
        container._adDynW, container._adDynH = nil, nil
        DynApply(group, container, ctx)
    else
    dynCtx[group.id] = nil
    container._adDynW, container._adDynH = nil, nil
    for key, rec in pairs(occupied) do
        local row = math.floor(key / cols)
        local col = key % cols
        if growthH == "LEFT" then col = (cols - 1) - col end
        if growthV == "UP" then row = (needRows - 1) - row end
        local cl, ct = CascadeCorner(cas, col, row, stepX, stepY, pad)
        local function Draw(rec)
            local f = Factory.Ensure(rec)
            f:SetParent(container)
            f:ClearAllPoints()
            -- Stop any glide left from play mode, or it would walk the icon off
            -- its static cell after the panel opened.
            dynAnims[f] = nil
            f._adDynParent = nil
            PlaceCell(f, rec, container, cl, ct, slotW, slotH)
            Factory.ApplyStyle(f, rec)
            NS.DriverCooldown.Attach(rec, f)
            -- In edit mode grid icons drag into other groups, within this one, or
            -- out to a free position; otherwise they are click-through.
            WireIconDrag(f)
            f:SetMovable(CanMove(rec))
            Factory.ApplyMouse(f, editMode, rec)
            Factory.SetEditMode(f, rec, editMode)
            GhostTag(f, rec)
            ShowIcon(f, rec)
        end
        Draw(rec)
        for _, r in ipairs(plan and plan.mates[rec.id] or {}) do Draw(r) end
    end
    end

    for _, rec in ipairs(icons) do
        local isShown = false
        for _, s in ipairs(shown) do
            if s == rec then isShown = true break end
        end
        if not isShown then
            Factory.Release(rec.id)
            NS.DriverCooldown.Detach(rec.id)
            -- the group's rows draw a packing member, but its sounds are its own
            if flowMode and NS.AuraSounds and ShowsRec(rec) then NS.AuraSounds.Attach(rec) end
        end
    end
end


-- Conditions subjects, registered below every local they read. Layouts and
-- groups take the alpha on their container, which children inherit (aura
-- drivers copy it to their UIParent engines on AD_VISIBILITY). Icons use
-- Factory.ApplyFrameAlpha and redo the mouse only when the blocked answer flips.
if NS.Conditions then
    local C = NS.Conditions
    C.RegisterSubject("layout", {
        each = function(fn)
            for id, lf in pairs(layoutFrames) do
                if lf:IsShown() then fn(id) end
            end
        end,
        apply = function(rec)
            local lf = layoutFrames[rec.id]
            if lf then lf:SetAlpha(C.AlphaFor(rec)) end
        end,
    })
    C.RegisterSubject("group", {
        -- A handler that hides the frame it places still draws the group
        -- (an aura group on enemy nameplates), so its conditions run too.
        each = function(fn)
            for id, gf in pairs(groupFrames) do
                if gf:IsShown() or gf._adPlacer then fn(id) end
            end
        end,
        apply = function(rec)
            local gf = groupFrames[rec.id]
            if gf then gf:SetAlpha(C.AlphaFor(rec)) end
        end,
    })
    C.RegisterSubject("icon", {
        -- Shown icons plus a dynamic group's dropped-out members: those stay
        -- attached while hidden, and an inert one must keep being asked or it
        -- could never come back.
        each = function(fn)
            local seen = {}
            for id, f in pairs(Factory.frames) do
                if f:IsShown() then
                    seen[id] = true
                    fn(id)
                end
            end
            for gid, ctx in pairs(dynCtx) do
                local gf = groupFrames[gid]
                if gf and gf:IsShown() then
                    local function Ask(m)
                        local id = m.rec.id
                        if not seen[id] and Factory.frames[id] == m.f then
                            seen[id] = true
                            fn(id)
                        end
                    end
                    for _, m in ipairs(ctx.members) do
                        Ask(m)
                        for _, x in ipairs(m.mates or {}) do Ask(x) end
                    end
                end
            end
        end,
        apply = function(rec)
            local f = Factory.frames[rec.id]
            if not f then return end
            Factory.ApplyFrameAlpha(f, rec)
            if (f._adCondBlocked == true) ~= C.MouseBlocked(rec) then
                Factory.ApplyMouse(f, editMode, rec)
            end
        end,
    })
end

-- The on-screen layout mode draws its own names, handles and outlines, so
-- each group's name tab, its edit outline and fill, the Edit chips and the
-- layout move handles hide while it runs: visibility and colours only,
-- nothing moves. Every rebuild shows them again, so it runs after each one.
local function HideEditChrome()
    for _, gf in pairs(groupFrames) do
        local ch = gf._adChrome
        if ch then
            ch.bar:Hide()
            PaintGroupFill(ch)
            RestGroupEdge(ch.border)
        end
    end
    for _, bf in pairs(barFrames) do
        if bf._adBarChrome then bf._adBarChrome.chip:Hide() end
    end
    for _, f in pairs(Factory.frames) do
        if f._adEditBtn then f._adEditBtn:Hide() end
    end
    for _, lf in pairs(layoutFrames) do
        if lf.drag then lf.drag:Hide() end
    end
end

-- What a rebuild would show, put back without one.
local function ShowEditChrome()
    for _, gf in pairs(groupFrames) do
        local ch = gf._adChrome
        if ch then
            ch.bar:SetShown(editMode)
            PaintGroupFill(ch)
            RestGroupEdge(ch.border)
        end
    end
    for _, bf in pairs(barFrames) do
        if bf._adBarChrome then
            bf._adBarChrome.chip:SetShown(editMode and (Factory.EditChipsOn == nil or Factory.EditChipsOn("bar")))
        end
    end
    for id, f in pairs(Factory.frames) do
        local rec = f._adEditBtn and Store.Get(id)
        if rec then Factory.SetEditMode(f, rec, editMode) end
    end
    for _, lf in pairs(layoutFrames) do
        if lf.drag then lf.drag:SetShown(moveMode) end
    end
end

-- What the next pass draws: everything, or the records changes named since
-- the last one (Engine.OnDirty). A full pass covers whatever was named.
local want = { full = false, ids = {}, why = nil }

-- One group of a shown layout: drawn, or its icons released while it does not
-- show. The full pass and the partial one draw a group through here.
local function DrawGroup(group, container)
    local gf = EnsureGroupFrame(group)
    if ShowsRec(group) then
        gf:SetParent(container)
        gf:SetFrameStrata(ElementStrata(group))
        gf:SetFrameLevel(Store.Resolve(group, "frame", "level") or 1)
        gf:ClearAllPoints()
        gf:SetPoint("CENTER", container, "CENTER", group.pos.x or 0, group.pos.y or 0)
        -- The post-pass re-places it if it is anchored.
        if NS.Anchor then NS.Anchor.Register(group, gf) end
        gf:Show()
        local gk = Engine.HandlerFor(group)
        -- a group a handler lets go of (an aura group back on its
        -- icons) is released by it before the grid draws
        local was = gf._adPlacer
        if was and was ~= gk and was.release then was.release(group) end
        gf._adPlacer = gk
        if gk then
            -- a claimed grid group keeps its icons, undrawn
            if was ~= gk then
                for _, rec in ipairs(Store.IconsOf(group)) do
                    Factory.Release(rec.id)
                    NS.DriverCooldown.Detach(rec.id)
                end
            end
            gk.place(group, gf, editMode)
            -- undrawn here, but each member's aura sounds are still its own
            if NS.AuraSounds then
                for _, rec in ipairs(Store.IconsOf(group)) do
                    if ShowsRec(rec) then NS.AuraSounds.Attach(rec) else NS.AuraSounds.Detach(rec.id) end
                end
            end
            -- a kind showing nothing on screen draws no container either
            if gk.bare and gk.bare(group) then gf:SetBackdrop(nil) else ContainerLook(group, gf) end
            -- the handler sized it: now the spot, on a pixel
            PlaceGroupRoot(group, gf, 0, 0)
        else
            -- Panel closed and a dynamic aura group: engine-flow
            -- mode. Holders release and the AuraContainer rows
            -- show only the auras that are up. With Dynamic off
            -- the static grid stays in play too, each member
            -- keeping its cell and missing look.
            local flowMode = group.groupKind == "aura" and not editMode
                and NS.DriverAuraGroups ~= nil
                and NS.DriverAuraGroups.IsAvailable()
                and Store.Resolve(group, "arrangement", "dynamicLayout") == true
            PlaceGroup(group, gf, flowMode)
        end
        WireGroupEdit(gf, group)
        GhostTag(gf, group, 4)
    else
        gf:Hide()
        local gk = gf._adPlacer or Engine.HandlerFor(group)
        gf._adPlacer = nil
        if gk and gk.release then gk.release(group) end
        for _, rec in ipairs(Store.IconsOf(group)) do
            Factory.Release(rec.id)
            NS.DriverCooldown.Detach(rec.id)
        end
    end
end

-- One free icon of a shown layout.
local function DrawFree(rec, container)
    if ShowsRec(rec) then
        local f = Factory.Ensure(rec)
        f:SetParent(container)
        f:ClearAllPoints()
        ApplyIconPosition(f, rec, container,
            rec.pos.x or 0, rec.pos.y or 0, 36, 36)
        -- The post-pass re-places it if it is anchored.
        if NS.Anchor then NS.Anchor.Register(rec, f) end
        Factory.ApplyStyle(f, rec)
        NS.DriverCooldown.Attach(rec, f)
        WireIconDrag(f)
        f:SetMovable(CanMove(rec))
        Factory.ApplyMouse(f, editMode, rec)
        Factory.SetEditMode(f, rec, editMode)
        GhostTag(f, rec)
        ShowIcon(f, rec)
    else
        if NS.Anchor then NS.Anchor.Unregister(rec.id) end
        Factory.Release(rec.id)
        NS.DriverCooldown.Detach(rec.id)
    end
end

-- One bar of a shown layout.
local function DrawBar(rec, container)
    -- a bar whose Bar Group is not drawn goes with it
    local BG = NS.BarGroups
    if ShowsRec(rec) and not (BG and BG.Blocks(rec)) then
        PlaceBar(rec, container)
        local bf = barFrames[rec.id]
        if bf then GhostTag(bf, rec) end
    else
        ReleaseBar(rec.id)
    end
end

-- The last word: whichever path drew it, nothing that does not load here
-- (itself, its group or its layout) stays on screen. The release only
-- touches our frames and parks the aura slots, so it holds in combat too.
local function LastWord()
    for iconId, f in pairs(Factory.frames) do
        local rec = f:IsShown() and Store.Get(iconId)
        if rec and not DrawnHere(rec) then
            if NS.Anchor then NS.Anchor.Unregister(iconId) end
            Factory.Release(iconId)
            NS.DriverCooldown.Detach(iconId)
        end
    end
    for bid, bf in pairs(barFrames) do
        local rec = bf:IsShown() and Store.Get(bid)
        if rec and not DrawnHere(rec) then ReleaseBar(bid) end
    end
end

-- Each layout's move box wraps everything the layout shows, with room for its
-- name above, on whole pixels; a layout with nothing on screen keeps the small
-- box on its point. Sizes are UIParent units, so every scale looks the same.
local MOVE_PAD, MOVE_NAME, MOVE_MIN_W, MOVE_MIN_H = 6, 18, 120, 40
local function FitMoveBoxes()
    for lid, f in pairs(layoutFrames) do
        local d = f.drag
        local l, b, w, h
        if d and f:IsShown() then l, b, w, h = Engine.LayoutBounds(lid) end
        local cl, cb = f:GetLeft(), f:GetBottom()
        local us = UIParent:GetEffectiveScale()
        local kc = (us and us > 0) and (f:GetEffectiveScale() / us) or 1
        local px = UIPx(kc)
        if d and l and cl and cb and px and kc > 0 then
            local r, t = l + w, b + h
            if w < MOVE_MIN_W then l, r = l - (MOVE_MIN_W - w) / 2, r + (MOVE_MIN_W - w) / 2 end
            if h < MOVE_MIN_H then b, t = b - (MOVE_MIN_H - h) / 2, t + (MOVE_MIN_H - h) / 2 end
            l, r = (l - MOVE_PAD) / kc, (r + MOVE_PAD) / kc
            b, t = (b - MOVE_PAD) / kc, (t + MOVE_NAME) / kc
            d:ClearAllPoints()
            d:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PixRoundLeft(l, px) - cl, PixRound(b, px) - cb)
            d:SetPoint("TOPRIGHT", f, "BOTTOMLEFT", PixRound(r, px) - cl, PixRound(t, px) - cb)
        elseif d then
            d:ClearAllPoints()
            d:SetPoint("TOPLEFT", -60, 20)
            d:SetPoint("BOTTOMRIGHT", 60, -20)
        end
    end
end

-- Post-passes: anchors need every live frame (cross-layout too), and game
-- frames pinned to a group need its anchored spot; then the conditions
-- pass paints alphas this same frame, so none render stale.
local function PostPasses()
    -- Bar Groups lay their bars out now that every bar is drawn, before
    -- anything anchored to them is placed
    if NS.BarGroups then NS.BarGroups.Flush() end
    ApplyAnchors()
    -- texts riding our own items: their frames may be new this pass
    if NS.TextAnchor and NS.TextAnchor.ReapplyItems then NS.TextAnchor.ReapplyItems() end
    if NS.Pins then NS.Pins.ApplyAll() end
    if NS.Conditions then NS.Conditions.Pass() end
    Engine.RefreshEditing()
    if moveMode then FitMoveBoxes() end
    if screenEditing then HideEditChrome() end
end

-- The pixel grid the full pass rounded every size and corner to; a screen
-- event that leaves it as it was redraws nothing (a graphics restart sends
-- them with the screen unchanged).
local function Plain(v)
    return type(v) == "number" and not (issecretvalue and issecretvalue(v))
end
local function GridSig()
    local w, h = GetPhysicalScreenSize()
    local s = UIParent:GetEffectiveScale()
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Plain(w) and Plain(h) and Plain(s) and Plain(uw) and Plain(uh)) then return nil end
    return ("%d:%d:%.6f:%.4f:%.4f"):format(w, h, s, uw, uh)
end
local placedOn

function Engine.Rebuild()
    want.full, want.ids, want.why = false, {}, nil
    placedOn = GridSig()
    -- One fresh world read for the whole rebuild: placement asks the
    -- conditions (dynamic drop-outs) before their pass runs at the end.
    if NS.Conditions then NS.Conditions.Refresh() end
    local liveLayouts = {}
    for _, layout in ipairs(Store.Layouts()) do
        local container = EnsureLayoutFrame(layout)
        liveLayouts[layout.id] = true
        if ShowsRec(layout) then
            PlaceLayoutFrame(layout, container)
            container:Show()
            container.dragLabel:SetText(Store.LockedSelf(layout) and (layout.name .. "  (locked)") or layout.name)
            container.drag:SetShown(moveMode)
            GhostTag(container, layout, 1)

            local groups, freeIcons, bars = Store.ChildrenOf(layout)
            local liveGroups = {}
            for _, group in ipairs(groups) do
                liveGroups[group.id] = true
                DrawGroup(group, container)
            end
            for gid, gf in pairs(groupFrames) do
                local grec = Store.Get(gid)
                if grec and grec.layoutId == layout.id and not liveGroups[gid] then
                    gf:Hide()
                end
            end

            for _, rec in ipairs(freeIcons) do DrawFree(rec, container) end

            -- Bars place after groups so group anchoring reads live frames.
            for _, rec in ipairs(bars) do DrawBar(rec, container) end
        else
            container:Hide()
            local groups, freeIcons, bars = Store.ChildrenOf(layout)
            for _, group in ipairs(groups) do
                local gf = groupFrames[group.id]
                local gk = (gf and gf._adPlacer) or Engine.HandlerFor(group)
                if gf then gf._adPlacer = nil end
                if gk and gk.release then gk.release(group) end
                for _, rec in ipairs(Store.IconsOf(group)) do
                    Factory.Release(rec.id)
                    NS.DriverCooldown.Detach(rec.id)
                end
            end
            for _, rec in ipairs(freeIcons) do
                if NS.Anchor then NS.Anchor.Unregister(rec.id) end
                Factory.Release(rec.id)
                NS.DriverCooldown.Detach(rec.id)
            end
            for _, rec in ipairs(bars) do
                ReleaseBar(rec.id)
            end
        end
    end
    -- Orphan sweep for frames whose records are gone. It runs even when no
    -- layouts remain, or deleting the last layout strands its child frames.
    for lid, f in pairs(layoutFrames) do
        if not Store.Get(lid) then f:Hide() end
    end
    for gid, gf in pairs(groupFrames) do
        if not Store.Get(gid) then gf:Hide() end
    end
    for bid in pairs(barFrames) do
        if not Store.Get(bid) then ReleaseBar(bid) end
    end
    for iconId in pairs(Factory.frames) do
        if not Store.Get(iconId) then
            if NS.Anchor then NS.Anchor.Unregister(iconId) end
            Factory.Release(iconId)
            NS.DriverCooldown.Detach(iconId)
        end
    end
    LastWord()
    PostPasses()
end

-- A change that names its records redraws only what holds them: an icon's
-- group (a free icon itself), a group, a bar, each in its layout while that
-- shows; then the same last word and post-passes. Anything else (a layout, a
-- record gone, another type) is the full pass, which redraws every icon of
-- every layout in one frame.
function Engine.RebuildSome(ids)
    if NS.Conditions then NS.Conditions.Refresh() end
    local groups, frees, bars = {}, {}, {}
    for id in pairs(ids) do
        local rec = Store.Get(id)
        local t = rec and rec.type
        if t == "icon" and rec.groupId then
            if not Store.Get(rec.groupId) then return Engine.Rebuild() end
            groups[rec.groupId] = true
        elseif t == "icon" then
            frees[#frees + 1] = rec
        elseif t == "group" then
            groups[id] = true
        elseif t == "bar" then
            bars[#bars + 1] = rec
        else
            return Engine.Rebuild()
        end
    end
    -- Whatever pins to a piece redrawn is redrawn too, down the chain: a full
    -- pass places it again, and a group gone hidden sends what rode it home.
    local touched = {}
    local function Touch(rec) touched[rec.id] = true end
    local function TouchGroup(gid)
        local g = Store.Get(gid)
        if not g then return end
        Touch(g)
        for _, r in ipairs(Store.IconsOf(g)) do Touch(r) end
    end
    for gid in pairs(groups) do TouchGroup(gid) end
    for _, r in ipairs(frees) do Touch(r) end
    for _, r in ipairs(bars) do Touch(r) end
    local A = NS.Anchor
    local grew, whole = A ~= nil and A.CandidateIds ~= nil, false
    while grew and not whole do
        grew = false
        Store.EachRecord(function(id, rec)
            if touched[id] or whole then return end
            for _, tid in ipairs(A.CandidateIds(rec)) do
                if touched[tid] then
                    grew = true
                    if rec.type == "group" then
                        groups[id] = true
                        TouchGroup(id)
                    elseif rec.type == "icon" and not rec.groupId then
                        frees[#frees + 1] = rec
                        Touch(rec)
                    elseif rec.type == "bar" then
                        bars[#bars + 1] = rec
                        Touch(rec)
                    else
                        -- a layout riding it: the full pass places layouts
                        whole = true
                    end
                    return
                end
            end
        end)
    end
    if whole then return Engine.Rebuild() end
    -- its layout's frame while the layout shows; a hidden layout keeps
    -- nothing drawn, so there is nothing to redraw
    local function Container(rec)
        local lay = rec.layoutId and Store.Get(rec.layoutId)
        local c = lay and layoutFrames[lay.id]
        if not (c and ShowsRec(lay) and c:IsShown()) then return nil end
        return c
    end
    for gid in pairs(groups) do
        local group = Store.Get(gid)
        local c = group and Container(group)
        if c then DrawGroup(group, c) end
    end
    for _, rec in ipairs(frees) do
        local c = Container(rec)
        if c then DrawFree(rec, c) end
    end
    -- bars after groups: group anchoring reads live frames
    for _, rec in ipairs(bars) do
        local c = Container(rec)
        if c then DrawBar(rec, c) end
    end
    LastWord()
    PostPasses()
end

-- While /arcperf records, a full pass says who asked for it.
local NAMED = { style = true, load = true }
local PIECES = { icon = true, group = true, bar = true }
local function RunWanted()
    local full, ids, why = want.full, want.ids, want.why
    want.full, want.ids, want.why = false, {}, nil
    -- a direct full pass this frame already drew it all
    if not full and next(ids) == nil then return end
    local P = NS.Perf
    if full then
        if P and P.on and P.NoteRebuild then P.NoteRebuild(true, why) end
        return Engine.Rebuild()
    end
    if P and P.on and P.NoteRebuild then P.NoteRebuild(false) end
    Engine.RebuildSome(ids)
end
local ASKERS = { ["Core/AD_LayoutEngine.lua"] = true, ["Core/AD_Store.lua"] = true, ["Core/AD_Events.lua"] = true }
local function AskFull(why)
    want.full = true
    local P = NS.Perf
    if P and P.on and not want.why then
        local at = P.Caller and P.Caller(ASKERS)
        want.why = (why or "a full pass") .. (at and (" from " .. at) or "")
    end
    Events.Coalesce("ad_rebuild", RunWanted)
end
Engine.AskFull = AskFull

function Engine.QueueRebuild()
    AskFull()
end

-- A change ("style" or "load") naming an icon, a group or a bar queues that
-- record's piece; one naming none, a layout, a structure change ("tree") or a
-- record gone, the full pass.
function Engine.OnDirty(what, id)
    local rec = id ~= nil and Store.Get(id)
    if not (rec and NAMED[what] and PIECES[rec.type]) then
        local on = (id == nil and " naming no record") or (not rec and " naming a record gone")
            or (" on a " .. tostring(rec.type))
        AskFull(tostring(what or "change") .. on)
        return
    end
    want.ids[id] = true
    Events.Coalesce("ad_rebuild", RunWanted)
end

-- Records an import is still bringing in (Options.RunImport): not drawn until
-- it lets them go, a group a frame, so a big layout never builds all its icons
-- in one frame. Runtime only. Whatever happens to the import, a held record
-- shows on its own HOLD_MAX seconds later, never in the middle of a fight.
Engine.held = {}
Engine.HOLD_MAX = 30
function Engine.Held(rec)
    local t = rec and Engine.held[rec.id]
    if not t then return false end
    if GetTime() >= t and not InCombatLockdown() then
        Engine.held[rec.id] = nil
        return false
    end
    return true
end
function Engine.HoldBack(recs)
    local t = GetTime() + Engine.HOLD_MAX
    for _, r in ipairs(recs) do Engine.held[r.id] = t end
    C_Timer.After(Engine.HOLD_MAX + 0.5, Engine.CheckHeld)
end
-- recs = nil lets every held record go
function Engine.LetGo(recs)
    if not recs then
        for id in pairs(Engine.held) do Engine.held[id] = nil end
        return
    end
    for _, r in ipairs(recs) do Engine.held[r.id] = nil end
end
-- the safety net: past their time, out of combat, held records are drawn
function Engine.CheckHeld()
    if next(Engine.held) == nil then return end
    if InCombatLockdown() then
        C_Timer.After(5, Engine.CheckHeld)
        return
    end
    Engine.QueueRebuild()
end

-- A new resolution or UI scale moves the physical pixel grid: every size and
-- corner was rounded to the old one, so the whole layout is placed again,
-- each from the screen spot it is pinned to. The same grid: nothing to redo.
function Engine.OnScreenChanged()
    local sig = GridSig()
    if sig and sig == placedOn then return end
    Engine.QueueRebuild()
end

-- Edit mode (every item drawn in its spot) is on while the panel is open or
-- move mode is; both only start out of combat and end as combat starts.
local function ApplyEditMode()
    editMode = panelOpen or moveMode
    -- what an eye hid shows again on the next open
    if not editMode then
        Store.ClearEditHidden()
        if NS.StackHUD then NS.StackHUD.Cancel() end
    end
    -- First-come order resets on every panel open and close, so a closed panel
    -- builds the dynamic layout from the grid, not the last fight's arrivals.
    wipe(fcfsOrders)
    -- the rebuild also hands Dynamic aura groups between the grid and their
    -- pieces (Drivers\AD_DriverAuraRows.lua claims them in play only)
    Engine.QueueRebuild()
end

-- Move mode shows every item of each layout, so a layout of hidden bars is not
-- an empty box to drag.
function Engine.SetMoveMode(on)
    on = on and true or false
    if on and InCombatLockdown and InCombatLockdown() then return end
    moveMode = on
    ApplyEditMode()
end

function Engine.IsMoveMode() return moveMode end

-- On while the on-screen layout mode runs (UI\AD_LayoutOnScreen.lua); it
-- holds through rebuilds. Works in combat too, so the mode's teardown always
-- puts the chrome back.
function Engine.SetScreenEditing(on)
    on = on and true or false
    if screenEditing == on then return end
    screenEditing = on
    if on then HideEditChrome() else ShowEditChrome() end
    if NS.StackHUD then NS.StackHUD.Refresh() end
end

function Engine.IsScreenEditing() return screenEditing end

-- A frame born on UIParent that draws over one of ours (an aura container's
-- stage, a glow lane) takes that frame's layout scale, times mult, so its
-- sizes, texts and gaps grow with the layout as a child's would. Written only
-- on a change: a frame over an unscaled layout never has it written.
function Engine.FollowScale(f, target, mult)
    if not (f and target) then return end
    local ts, us = target:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(ts) ~= "number" or type(us) ~= "number" then return end
    if issecretvalue and (issecretvalue(ts) or issecretvalue(us)) then return end
    if ts <= 0 or us <= 0 then return end
    -- the ratio's float noise rounded off, so one scale reads as one value
    local k = math.floor(ts / us * (mult or 1) * 1e6 + 0.5) / 1e6
    if (f._adFollowK or 1) == k then return end
    f:SetScale(k)
    f._adFollowK = k
end

-- Frame getters for sibling modules (the bars engine anchors to layouts).
function Engine.GetLayoutFrame(id) return layoutFrames[id] end
function Engine.GetGroupFrame(id) return groupFrames[id] end
function Engine.GetBarFrame(id) return barFrames[id] end

-- A group's full grid box (left, bottom, width, height in its frame's units):
-- the box the options window shows, placed and pixel-snapped as the rebuild
-- places it there. A dynamic group that shrank to its icons keeps it, so a
-- game frame pinned to the group (Core\AD_Pins.lua) never moves as icons come
-- and go, in combat or out. nil while the frame is hidden or reads secret.
function Engine.GroupBox(gid)
    local gf = groupFrames[gid]
    if not (gf and gf:IsShown()) then return nil end
    local l, b, w, h = gf:GetLeft(), gf:GetBottom(), gf:GetWidth(), gf:GetHeight()
    if not (l and b and w and h) then return nil end
    if issecretvalue and (issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h)) then
        return nil
    end
    local ctx, grec = dynCtx[gid], Store.Get(gid)
    if not (ctx and grec and gf._adDynW) then return l, b, w, h end
    local fw, fh = math.max(ctx.contentW, Snap(4, ctx.k)), math.max(ctx.contentH, Snap(4, ctx.k))
    if math.abs(fw - w) < 0.01 and math.abs(fh - h) < 0.01 then return l, b, w, h end
    local s = gf:GetEffectiveScale()
    local _, physH = GetPhysicalScreenSize()
    if not (s and s > 0 and physH and physH > 0) then return l, b, w, h end
    local px = (768 / physH) / s
    local point, sx, sy
    if NS.Anchor and NS.Anchor.ResolveTarget(grec) then
        -- an anchored box keeps its anchor point; its snap moved it off the spot
        point = Store.Resolve(grec, "anchor", "anchorSrcPoint") or "TOP"
        sx, sy = PointXY(gf, point)
        if not sx then return l, b, w, h end
        local lx, ly = CenterLean(gf, w, h)
        sx, sy = sx + (lx or 0), sy + (ly or 0)
    else
        -- a free box is centred on its layout's centre plus its spot
        local c = gf:GetParent()
        local cx, cy
        if c then cx, cy = c:GetCenter() end
        if not cx then return l, b, w, h end
        local k = (c:GetEffectiveScale() or 1) / s
        local pos = grec.pos or {}
        point, sx, sy = "CENTER", cx * k + (pos.x or 0), cy * k + (pos.y or 0)
    end
    local fl = sx - ((point:find("LEFT") and 0) or (point:find("RIGHT") and fw) or fw / 2)
    local fb = sy - ((point:find("BOTTOM") and 0) or (point:find("TOP") and fh) or fh / 2)
    return PixRoundLeft(fl, px), PixRound(fb, px), fw, fh
end

-- A group's full box (width, height, padding), whatever shows in it now: its
-- handler's own count (`box`, asked while editing too, when the grid draws a
-- group the handler draws in play), else the grid's last pass.
function Engine.IconsBox(g, gf)
    local gk = Engine.GROUP_KINDS[g.groupKind]
    if gk and gk.box then return gk.box(g) end
    for _, h in ipairs(Engine.GROUP_CLAIMS) do
        if h.box then
            local w, hh, pad = h.box(g)
            if w then return w, hh, pad end
        end
    end
    if not gk and gf._adGridW then return gf._adGridW, gf._adGridH, gf._adGridPad end
    return gf._adRootW or gf:GetWidth(), gf._adRootH or gf:GetHeight(), 0
end

-- The box of a group's icons, first slot's outer edge to the last one's, for
-- what is pinned by them (Core\AD_Anchor.lua ByIcons). Worked out from the
-- layout's numbers at the group's full size, on the spot the full-size frame
-- has, so icons that come and go, a frame that shrinks to them and the options
-- window leave it on the same pixels. nil while the group has no frame.
function Engine.IconsArea(gid)
    local gf, g = groupFrames[gid], Store.Get(gid)
    if not (gf and g) then return nil end
    if not gf._adIcons then
        gf._adIcons = CreateFrame("Frame", nil, gf)
        Engine.SyncIconsArea(g, gf)
    end
    return gf._adIcons
end

-- On every pass that sizes, places or snaps the group's frame.
function Engine.SyncIconsArea(g, gf)
    local a = gf._adIcons
    local px = UIPx(g)
    if not (a and px) then return end
    local fw, fh, pad = Engine.IconsBox(g, gf)
    local iw, ih = math.max(px, fw - 2 * pad), math.max(px, fh - 2 * pad)
    fw, fh = math.max(fw, Snap(4, g)), math.max(fh, Snap(4, g))
    local w, h = gf._adRootW or fw, gf._adRootH or fh
    -- the full-size frame's corner seen from this one's: a free frame is
    -- centred on its spot (ox, oy: how far a shrunk one was moved off it), an
    -- anchored one holds its anchor point; both lean as their snap did
    local fx, fy, ox, oy = 0.5, 0.5, gf._adRootX or 0, gf._adRootY or 0
    if NS.Anchor and NS.Anchor.ResolveTarget(g) then
        local p = Store.Resolve(g, "anchor", "anchorSrcPoint") or "TOP"
        fx = (p:find("LEFT") and 0) or (p:find("RIGHT") and 1) or 0.5
        fy = (p:find("BOTTOM") and 0) or (p:find("TOP") and 1) or 0.5
        ox, oy = 0, 0
    end
    local x, y = 0, 0
    -- a side the group matches to its own target keeps its icons at that corner
    if gf._adMatchW == nil and (w ~= fw or ox ~= 0) then
        x = PixRoundLeft((gf._adSnapDX or 0) - ox + fx * (w - fw), px)
    end
    if gf._adMatchH == nil and (h ~= fh or oy ~= 0) then
        y = h - fh - PixRound((gf._adSnapDY or 0) - oy + fy * (h - fh), px)
    end
    a._adIconsW, a._adIconsH = iw, ih
    a:ClearAllPoints()
    a:SetPoint("TOPLEFT", gf, "TOPLEFT", x + pad, -(y + pad))
    a:SetSize(iw, ih)
end

-- The short word the panel's map and the on-screen outlines name an element by.
local GROUP_WORD = { cooldown = "Icon Group", aura = "Aura Group", reminder = "Reminders" }
local BAR_WORD = { cooldown = "CD Bar", aura = "Aura Bar", swing = "Swing Bar", resource = "Resource",
    health = "Health", cast = "Castbar", enchant = "Enchant", range = "Range", text = "Text",
    texture = "Texture", wheel = "Wheel", special = "Proc Bar", sound = "Sound", timer = "Timer",
    stack = "Stack Bar" }

-- A frame's rect read plain, in UIParent units; nil while it has none or any
-- part reads secret (a bar on a nameplate).
local function RectInUI(f, l, b, w, h)
    if not (l and b and w and h) then return nil end
    if issecretvalue and (issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h)) then
        return nil
    end
    local fs, us = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (fs and us) or us <= 0 then return nil end
    local k = fs / us
    return l * k, b * k, w * k, h * k
end

-- Every top-level element of a layout that is on screen now (its groups, free
-- icons and bars), in UIParent units: { id, name, kind, left, bottom, width,
-- height }, in the layout's member order. A group gives its full grid box, so
-- a dynamic one never jumps as icons come and go; a bar riding a nameplate is
-- not at the layout's spot and stays out. Plain reads: out of combat.
function Engine.LayoutElementRects(layoutId)
    local out = {}
    local layout = Store.Get(layoutId)
    local container = layoutFrames[layoutId]
    if not (layout and layout.type == "layout" and container and container:IsShown()) then return out end
    for _, mid in ipairs(layout.members or {}) do
        local rec = Store.Get(mid)
        local f, kind, l, b, w, h
        if rec and rec.type == "group" then
            f, kind = groupFrames[mid], GROUP_WORD[rec.groupKind] or "Group"
            l, b, w, h = Engine.GroupBox(mid)
        elseif rec and rec.type == "icon" then
            f, kind = Factory.frames[mid], "Icon"
        elseif rec and rec.type == "bar" then
            f, kind = barFrames[mid], BAR_WORD[rec.barKind] or "Bar"
        end
        if f and f:IsShown() and f:GetParent() == container and not f._adPlatePin then
            if rec.type ~= "group" then l, b, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight() end
            l, b, w, h = RectInUI(f, l, b, w, h)
            if l then
                out[#out + 1] = { id = mid, name = rec.name, kind = kind,
                    left = l, bottom = b, width = w, height = h }
            end
        end
    end
    return out
end

-- The union of a layout's element rects (left, bottom, width, height in
-- UIParent units), or nil while none is on screen.
function Engine.LayoutBounds(layoutId)
    local l, b, r, t
    for _, e in ipairs(Engine.LayoutElementRects(layoutId)) do
        local er, et = e.left + e.width, e.bottom + e.height
        if not l then
            l, b, r, t = e.left, e.bottom, er, et
        else
            if e.left < l then l = e.left end
            if e.bottom < b then b = e.bottom end
            if er > r then r = er end
            if et > t then t = et end
        end
    end
    if not l then return nil end
    return l, b, r - l, t - b
end

-- The layout's point: the spot its container sits on and its scale grows
-- from, as an offset from the screen's middle in UIParent units whatever it
-- is pinned to (Store.LayoutPos counts from the pinned spot); nil for an
-- unknown id.
function Engine.LayoutPoint(id)
    local lay = Store.Get(id)
    if not (lay and lay.type == "layout") then return nil end
    local x, y = Store.LayoutPos(lay)
    local ax, ay = PinSpot(Store.LayoutPin(lay))
    return x + ax, y + ay
end

-- Adds dx, dy (UIParent units) to every element's offset from the point, as
-- the scale divides them: the point moving -dx, -dy then leaves all in place.
-- Offsets may end fractional (a whole unit is a whole pixel at one scale only);
-- placement snaps from the stored value. An anchored element follows its
-- target; the spot it falls back to moves with the rest.
local function ReRoot(lay, dx, dy)
    local k = Store.LayoutScale(lay)
    local ox, oy = dx / k, dy / k
    for _, rec in ipairs(Store.MembersOf(lay)) do
        if type(rec.pos) ~= "table" then rec.pos = {} end
        rec.pos.x = (tonumber(rec.pos.x) or 0) + ox
        rec.pos.y = (tonumber(rec.pos.y) or 0) + oy
    end
end

-- Store.SetLayoutPos's rounding: whole units, nothing usable keeps the axis.
local function WholeOr(v, keep)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return keep end
    return math.floor(v + 0.5)
end

-- Moves the point to x, y from the screen's middle (an axis given nothing
-- keeps its value) without moving anything on screen, in whole units from the
-- pinned spot; an axis put within half a unit of the point stays as stored,
-- so a fraction a pin change left is never rounded away. The point stays half
-- a container inside the screen: the container is clamped there, and a clamp
-- would carry the layout.
function Engine.SetLayoutPoint(id, x, y)
    local lay = Store.Get(id)
    if not (lay and lay.type == "layout") then return end
    local ox, oy = Store.LayoutPos(lay)
    local ax, ay = PinSpot(Store.LayoutPin(lay))
    local function Target(v, a, o)
        v = tonumber(v)
        if not v then return o end
        if math.abs(v - a - o) < 0.5 then return o end
        return WholeOr(v - a, o)
    end
    local nx, ny = Target(x, ax, ox), Target(y, ay, oy)
    local k = Store.LayoutScale(lay)
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    if type(uw) == "number" and type(uh) == "number" and uw > 2 * k and uh > 2 * k then
        -- the screen's edges, counted from the pinned spot
        local lx, hx = math.ceil(-uw / 2 + k - ax), math.floor(uw / 2 - k - ax)
        local ly, hy = math.ceil(-uh / 2 + k - ay), math.floor(uh / 2 - k - ay)
        if nx ~= ox then nx = math.max(lx, math.min(hx, nx)) end
        if ny ~= oy then ny = math.max(ly, math.min(hy, ny)) end
    end
    if nx == ox and ny == oy then return end
    -- offsets first, so a rebuild the spot's write sets off reads both; an
    -- axis that stays is not written, so its fraction is not rounded
    ReRoot(lay, ox - nx, oy - ny)
    Store.SetLayoutPos(lay, (nx ~= ox) and nx or nil, (ny ~= oy) and ny or nil)
    Engine.Rebuild()
end

-- The layout's members that ride its container: placed on it, or anchored
-- through any chain to one that is. One pinned to anything else (a game
-- frame, another layout, the cursor, a spell's button, the layout's point)
-- stays with that. Read off where each frame hangs now.
local function RidesContainer(lay, container)
    local byFrame, out, seen = {}, {}, {}
    local members = Store.MembersOf(lay)
    for _, rec in ipairs(members) do
        local f = (rec.type == "group" and groupFrames[rec.id]) or (rec.type == "bar" and barFrames[rec.id])
            or (rec.type == "icon" and Factory.frames[rec.id]) or nil
        if f then byFrame[f] = rec end
    end
    local function Rides(rec, f)
        if out[rec.id] ~= nil then return out[rec.id] end
        if seen[rec.id] then return false end
        seen[rec.id] = true
        local rel
        if f and not f._adPlatePin then
            local _, r = f:GetPoint(1)
            if not (issecretvalue and issecretvalue(r)) then rel = r end
            -- pinned by a group's icons: on the group
            if rel and rel._adIconsW then rel = rel:GetParent() end
        end
        -- one anchored to the point itself hangs on the container too
        local onPoint = rel == container and NS.Anchor ~= nil and NS.Anchor.ResolveTarget(rec) == container
        local rides = rel ~= nil and not onPoint
            and (rel == container or (byFrame[rel] ~= nil and Rides(byFrame[rel], rel)))
        out[rec.id] = rides
        return rides
    end
    for f, rec in pairs(byFrame) do Rides(rec, f) end
    return out
end

-- v as whole physical pixels of px units each; a half-pixel tie goes toward
-- zero, so a second Center moves nothing.
local function WholeSteps(v, px)
    local n = math.floor(math.abs(v) / px + 0.5 - TIE)
    return ((v < 0) and -n or n) * px
end

-- Center: the middle of what the layout shows goes to the screen's middle and
-- the point with it (0, 0), so its scale grows from the middle you see. All
-- of it moves by one whole number of physical pixels, so every gap holds;
-- what rides something else stays and is left out of the middle. Nothing on
-- screen: the point alone goes to 0, 0.
function Engine.CenterLayout(id)
    local lay = Store.Get(id)
    if not (lay and lay.type == "layout") then return end
    -- pinned, the middle is the whole unit from the pin nearest it
    local ax, ay = PinSpot(Store.LayoutPin(lay))
    local cx, cy = WholeOr(-ax, 0), WholeOr(-ay, 0)
    -- A center the player set goes to the middle itself, the layout with it:
    -- every element by the whole-pixel step nearest the point's move, so the
    -- point lands on the middle and shifts against them by under half a pixel.
    if Store.LayoutCenterSet and Store.LayoutCenterSet(lay) then
        local x, y = Store.LayoutPos(lay)
        local px = UIPx()
        local mx, my = cx - x, cy - y
        if px and (mx ~= 0 or my ~= 0) then
            ReRoot(lay, WholeSteps(mx, px) - mx, WholeSteps(my, px) - my)
        end
        Store.SetLayoutPos(lay, cx, cy)
        Engine.Rebuild()
        return
    end
    -- read what is drawn from the current records
    Engine.Rebuild()
    local container = layoutFrames[id]
    local rides = container and RidesContainer(lay, container) or {}
    local l, b, r, t
    for _, e in ipairs(Engine.LayoutElementRects(id)) do
        if rides[e.id] then
            local er, et = e.left + e.width, e.bottom + e.height
            l, b = math.min(l or e.left, e.left), math.min(b or e.bottom, e.bottom)
            r, t = math.max(r or er, er), math.max(t or et, et)
        end
    end
    local ux, uy = UIParent:GetCenter()
    local px = UIPx()
    local x, y = Store.LayoutPos(lay)
    if l and ux and uy and px then
        -- whole physical pixels, so each snap lands the same number further on
        local dx = WholeSteps(ux - (l + r) / 2, px)
        local dy = WholeSteps(uy - (b + t) / 2, px)
        -- the point moves mx, my; everything else moves dx, dy
        local mx, my = cx - x, cy - y
        if dx - mx ~= 0 or dy - my ~= 0 then
            ReRoot(lay, dx - mx, dy - my)
            -- a point already on its spot writes nothing, so tell the readers here
            if mx == 0 and my == 0 then Store.Dirty("style", lay.id) end
        end
    end
    Store.SetLayoutPos(lay, cx, cy)
    Engine.Rebuild()
end

-- Pins the layout to a screen spot (one of Store.LAYOUT_PINS, nil for the
-- middle) without moving it, not even what is anchored to its point: pos
-- becomes the point's exact offset from the new spot, a fraction where that
-- spot is no whole unit from the old one. Float dust under a millionth of a
-- unit is dropped, so a pin and back stores the whole number it had.
function Engine.SetLayoutPin(id, v)
    local lay = Store.Get(id)
    if not (lay and lay.type == "layout") then return end
    local old, new = Store.LayoutPin(lay), nil
    for _, p in ipairs(Store.LAYOUT_PINS) do
        if p == v then new = p end
    end
    if new == old then return end
    local ax, ay = PinSpot(old)
    local bx, by = PinSpot(new)
    local x, y = Store.LayoutPos(lay)
    local function Tidy(e)
        local n = math.floor(e + 0.5)
        return (math.abs(e - n) < 1e-6) and n or e
    end
    -- the spot first, so a rebuild the pin's write sets off reads both
    Store.SetLayoutPos(lay, Tidy(x + ax - bx), Tidy(y + ay - by), true)
    Store.SetLayoutPin(lay, new)
    Engine.Rebuild()
end

function Engine.SetEditMode(on)
    panelOpen = on and true or false
    ApplyEditMode()
end

function Engine.IsEditMode() return editMode end

-- The events that re-read toggle art. Retail's action buttons repaint their
-- icon only on a form change, a slot change and SPELL_UPDATE_ICON
-- (Blizzard_ActionBar ActionButton.lua), never on the player's auras or
-- ACTIONBAR_UPDATE_STATE, which come many times a second in combat; Forever's
-- toggle art (aspects, stances) flips on those two as well.
function Engine.WireArtEvents(pass)
    Events.On("UPDATE_SHAPESHIFT_FORM", "adeng_art", pass)
    if NS.IsForever ~= true then return end
    Events.On("ACTIONBAR_UPDATE_STATE", "adeng_art", pass)
    Events.On("UNIT_AURA", "adeng_art", function(_, unit)
        if unit == "player" then pass() end
    end, { "player" })
end

function Engine.Init()
    Events.OnMessage("AD_DIRTY", "engine", function(_, what, id) Engine.OnDirty(what, id) end)
    -- A combat edge restyles nothing: combat conditions run their own pass,
    -- so only the combat-only glows re-check, a frame later, as
    -- InCombatLockdown still reads false while PLAYER_REGEN_DISABLED runs.
    local function CombatEdge()
        Events.Coalesce("ad_combat_glows", function()
            for iconId, f in pairs(Factory.frames) do
                local rec = f:IsShown() and Store.Get(iconId)
                if rec then Factory.CombatGlows(f, rec) end
            end
            if NS.DriverWarn then NS.DriverWarn.ApplyAll() end
        end)
    end
    Events.On("PLAYER_REGEN_DISABLED", "adeng", CombatEdge)
    -- move mode ends as combat starts, as the panel closes
    Events.On("PLAYER_REGEN_DISABLED", "adeng_move", function()
        if moveMode then Engine.SetMoveMode(false) end
    end)
    Events.On("PLAYER_REGEN_ENABLED", "adeng", CombatEdge)
    Events.On("PLAYER_SPECIALIZATION_CHANGED", "adeng", function(_, unit)
        if unit == "player" or unit == nil then Engine.QueueRebuild() end
    end)
    Events.On("PLAYER_ENTERING_WORLD", "adeng", function() Engine.QueueRebuild() end)
    Events.On("UI_SCALE_CHANGED", "adeng", Engine.OnScreenChanged)
    Events.On("DISPLAY_SIZE_CHANGED", "adeng", Engine.OnScreenChanged)
    -- An addon may set UIParent's scale itself (a "pixel perfect" scale), which
    -- fires no event: the layout is placed again after that too.
    hooksecurefunc(UIParent, "SetScale", Engine.OnScreenChanged)
    -- Talent load conditions: on a spec-less client the talent build is the
    -- gate, so a talent change re-runs visibility like a spec swap. The catalog
    -- filters with IsEventValid: RegisterEvent throws on an unknown event, and
    -- several of these don't exist on every client.
    if NS.TalentCatalog then
        for _, e in ipairs(NS.TalentCatalog.ValidEvents()) do
            Events.On(e, "adeng", function() Engine.QueueRebuild() end)
        end
    end
    -- Content events: spell art and overrides change on SPELLS_CHANGED, item
    -- and trinket art on PLAYER_EQUIPMENT_CHANGED (restyling only those kinds).
    -- SPELLS_CHANGED restyles the spell icons below: it comes on every druid
    -- form change, and a full rebuild there dropped frames. A spell really
    -- learned or lost is the learned recheck's full pass (Core\AD_Conditions.lua).
    -- Toggle art (aspects, stances, auras) flips with no promised
    -- SPELL_UPDATE_ICON, so re-read only the art on every event the action bar
    -- repaints from, once a frame; Factory.RefreshArt paints only a change.
    local function ArtPass()
        Events.Coalesce("ad_icon_art", function()
            for iconId, f in pairs(Factory.frames) do
                local rec = Store.Get(iconId)
                if rec and rec.kind == "spell" and f.icon and f:IsShown() then
                    Factory.RefreshArt(f, rec)
                end
            end
        end)
    end
    Engine.WireArtEvents(ArtPass)
    -- Toggle art is read off the action button (Factory.LiveSpellArt), so the
    -- two events that change it on Forever join in, where the client has them.
    for _, e in ipairs({ "UPDATE_STEALTH", "ACTIONBAR_SLOT_CHANGED" }) do
        if (not (C_EventUtils and C_EventUtils.IsEventValid)) or C_EventUtils.IsEventValid(e) then
            Events.On(e, "adeng_art", ArtPass)
        end
    end
    -- Override-form art (Ascendance, proc forms) and a changed spellbook: the
    -- art pass, once a frame. Art is the one part of a restyle that reads the
    -- spellbook; the rest of a spell icon follows its driver's re-feed
    -- (SPELLS_CHANGED: Drivers\AD_DriverCooldown.lua Relearn), so a full
    -- restyle there (a raid fight: 732, up to 8 ms each) changed nothing.
    Events.On("SPELL_UPDATE_ICON", "adeng", ArtPass)
    Events.On("SPELLS_CHANGED", "adeng", ArtPass)
    -- Condition edges get the conditions module's alpha-only pass, no rebuild.
    if NS.Conditions then NS.Conditions.Init() end
    -- A state edge (Factory.SetState flipped an icon's drop-out state)
    -- re-places only that icon's group, and only when it is a live dynamic
    -- group; an edge naming no icon (a condition flip) re-places every one.
    -- From the last rebuild's geometry, once a frame. Edit sessions ignore
    -- edges: the panel shows the static grid.
    local dynDirty, dynAll = {}, false
    local function RunDynEdges()
        local all = dynAll
        dynAll = false
        if editMode then
            wipe(dynDirty)
            return
        end
        local resized = false
        for gid, ctx in pairs(dynCtx) do
            if all or dynDirty[gid] then
                local g, gf = Store.Get(gid), groupFrames[gid]
                -- Check the group and its layout container: an unloaded layout
                -- hides only the container, and its released icons must stay
                -- released. Not IsVisible, which is also false under Alt+Z.
                local lf = gf and gf:GetParent()
                if g and gf and gf:IsShown() and lf and lf:IsShown()
                    and Store.Resolve(g, "arrangement", "dynamicLayout") == true then
                    if DynApply(g, gf, ctx) then resized = true end
                else
                    dynCtx[gid] = nil
                end
            end
        end
        wipe(dynDirty)
        -- Re-anchor what is pinned to a resized box (Match width bars).
        if resized and NS.Anchor then NS.Anchor.ApplyAll() end
    end
    Events.OnMessage("AD_DYNEDGE", "engine", function(_, iconId, was, sig)
        if iconId == nil then
            dynAll = true
        else
            -- an icon outside a live dynamic group moves nothing
            local gid = dynOf[iconId]
            if not (gid and dynCtx[gid]) then return end
            -- Nothing else drops out (collapse none): only stock and a passive
            -- trinket move a member (the sig's 4 and 8), not busy or opacity.
            if was and sig and math.floor(was / 4) == math.floor(sig / 4) then
                local g = Store.Get(gid)
                if (g and Store.Resolve(g, "arrangement", "dynamicCollapse") or "none") == "none" then return end
            end
            dynDirty[gid] = true
        end
        Events.Coalesce("ad_dynedge", RunDynEdges)
    end)
    Events.On("PLAYER_EQUIPMENT_CHANGED", "adeng", function()
        -- an enchant icon that loads only with a weapon in its hand
        local armed = false
        Store.EachRecord(function(_, r)
            if r.kind == "enchant" and r.driver and r.driver.onlyArmed == true then armed = true end
        end)
        if armed then Engine.QueueRebuild() end
        Events.Coalesce("ad_equip_restyle", function()
            for iconId, f in pairs(Factory.frames) do
                local rec = Store.Get(iconId)
                -- Ammo too: swapping arrow types changes the icon art.
                if rec and (rec.kind == "trinket" or rec.kind == "item"
                    or rec.kind == "ammo") and f:IsShown() then
                    Factory.ApplyStyle(f, rec)
                end
            end
        end)
    end)
    -- game frames pinned to groups: Blizzard's Edit Mode and late addons
    if NS.Pins then NS.Pins.Init() end
end
