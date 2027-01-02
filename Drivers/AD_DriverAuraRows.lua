-- Arc Auras, all rights reserved: do not copy or adapt this code into another addon without permission.
-- AD_DriverAuraRows: Dynamic aura groups in play. Every icon is its own piece
-- (one AuraContainer with one aura group), and each grid row (or column) lines
-- its pieces up in the editor's order, packed and aligned. The editor's grid is
-- unchanged: with the options window open the layout engine draws it.
-- The game reads the auras and sizes every piece, so it works in combat:
-- nothing here reads an aura, a rect or a size. Pieces anchor only to pieces
-- or to the group frame (a container with aura groups refuses other frames).
-- An icon set to Show while missing wears its Missing look in the row too:
-- its piece is born in a stage of ours, made with the opt-in template so it
-- may anchor to pieces, and the row steps past it by what it shows
-- (AR.Step).
-- Order Time left: one flow per unit holds every member's spells and the
-- game sorts it, so the order holds in combat with no duration read
-- (AR.PlaceFlows).
-- A member that shows its totem first cannot keep a spot in the game's packed
-- rows: its totem shows in a row of ours over the group (AR.PlaceTotems).
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("DriverAuraRows") or C_Timer   -- /arcperf times what they run
local CreateFrame = NS.Perf and NS.Perf.Frames("DriverAuraRows") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Store, Events = NS.Store, NS.Events
local AR = {
    -- [groupId] = { pieces = { [recId] = piece }, copies = { [recId] = piece },
    --   lanes = { ["recId:slot"] = lane }, flows = { ["unit|filter"] = piece } }
    runtimes = {},
    looks = {},      -- [groupId] = { [unit] = the record its flow's buttons wear }
    pool = { player = {}, target = {}, pet = {} },   -- pieces no group uses, by unit
    spool = { player = {}, target = {}, pet = {} },  -- the same, born in a stage
    lpool = { player = {}, target = {}, pet = {} },  -- glow lanes no group uses
    placed = {},     -- [groupId] = its group frame while the engine draws it
    -- [groupId] = { slots = { [recId] = frame }, list = { { rec, s, w, h } }, gf, grid, align }
    totems = {},
    pending = false, -- a piece, a filter or a restyle waits for the settle edge
    loadWindowOver = false,
}
NS.DriverAuraRows = AR

-- Frames of ours that anchor to a piece need it from birth (the aura group's
-- forbidden aspect, Blizzard_CustomAuraContainer AddAuraGroup).
AR.OPT_IN = "DisableUntrustedLayoutScriptsTemplate"

AR.KEY = "adPiece"
-- What a piece is born with on each unit the rows draw, those whose swaps they
-- follow (raid tokens are too many pieces); each member's filter comes with it.
AR.BASE = { player = "HELPFUL", target = "HARMFUL", focus = "HARMFUL", pet = "HELPFUL",
    party1 = "HARMFUL", party2 = "HARMFUL", party3 = "HARMFUL", party4 = "HARMFUL" }

-- A pool's list for a unit, made on first use (party units join on demand).
function AR.ListOf(pool, unit)
    local list = pool[unit]
    if not list then
        list = {}
        pool[unit] = list
    end
    return list
end
-- A centered row's copy runs at this scale, so on screen it is half as wide
-- as the real row: the real row starts at the copy's left edge.
AR.COPY_SCALE = 0.5

-- Whole pixels, rounded as the engine's grid rounds them. k: the group's
-- layout scale (a number or a record), whose units its rows count in.
function AR.Snap(v, k)
    local E = NS.LayoutEngine
    return (E and E.Snap) and E.Snap(v, k) or v
end

function AR.FloorPx(v, k)
    local E = NS.LayoutEngine
    return (E and E.FloorPx) and E.FloorPx(v, k) or math.floor(v)
end

-- A quarter of a physical pixel in the group's units (k as AR.Snap's). A
-- centered line's start is (box - shown) / 2, a half pixel whenever that is
-- odd, and the shown count is the game's: leaning by a quarter rounds a half
-- toward the top-left, as the engine floors a centered cooldown row, and
-- leaves a whole pixel put, so float noise can never split one line's icons
-- across two pixels.
function AR.Lean(k)
    local _, physH = GetPhysicalScreenSize()
    local s = UIParent and UIParent:GetEffectiveScale() or 1
    if not physH or physH <= 0 or s <= 0 then return 0 end
    local E = NS.LayoutEngine
    local ks = (E and E.ScaleOf) and E.ScaleOf(k) or 1
    return (768 / physH) / s / ks / 4
end

-- The layout scale a group's rows count in (1 with no engine).
function AR.ScaleOf(g)
    local E = NS.LayoutEngine
    return (E and E.ScaleOf) and E.ScaleOf(g) or 1
end

-- Every Dynamic aura group, except one showing every aura on a unit (its own
-- file draws it).
function AR.On(g)
    return g ~= nil and g.groupKind == "aura"
        and Store.Resolve(g, "arrangement", "dynamicLayout") == true
        and not (Store.ShowsAll and Store.ShowsAll(g))
end

function AR.Available()
    local G = NS.DriverAuraGroups
    return G ~= nil and G.IsAvailable()
end

-- In play only: with the window open the grid draws the group for editing.
function AR.Claims(g)
    local E = NS.LayoutEngine
    return AR.Available() and AR.On(g) and not (E and E.IsEditMode and E.IsEditMode())
end

-- Its rows' full box while it plays, asked with the window open too, so what is
-- pinned by its icons stays put (Engine.IconsBox); nil for another's group.
function AR.Box(g)
    if not (AR.Available() and AR.On(g)) then return nil end
    local grid = AR.Grid(g, AR.Members(g))
    return grid.boxW, grid.boxH, grid.pad
end

-- Containers are made in the load window, else only out of combat with auras
-- plain: the game blocks creation otherwise.
function AR.CanMake()
    return not (AR.loadWindowOver and (InCombatLockdown() or NS.DriverAuraGroups.AurasSecretNow()))
end

-- How a member wears its Missing look in a row: nil (none: it shows only while
-- its aura is up), "both" (always, a spot of its own) or "missing" (only while
-- the aura is not up). nil where the client cannot draw it.
function AR.MissMode(rec)
    local DA = NS.DriverAura
    if not (DA and DA.EraserAvailable and DA.EraserAvailable()) then return nil end
    local R = function(s, k) return Store.Resolve(rec, s, k) end
    -- not learned yet: no missing piece (Store.AuraDormant)
    if Store.AuraDormant and Store.AuraDormant(rec) then return nil end
    -- an own Missing look that shows it takes its stage whatever holds now:
    -- the row can't be rebuilt in combat when a condition moves
    local OL = NS.OwnLooks
    if not (OL and OL.ShowsMissing(rec)) then
        if R("auraMissing", "showWhileMissing") ~= true then return nil end
        if (R("auraMissing", "missingAlpha") or 1) <= 0 then return nil end
    end
    if (R("auraActive", "activeAlpha") or 1) <= 0 then return "missing" end
    return "both"
end

-- The Missing look a member wears now, as Factory.SetState's aura path paints
-- it: its alpha and grey, and the own look in play (Core\AD_OwnLooks.lua) or nil.
function AR.MissLook(rec)
    local R = function(s, k) return Store.Resolve(rec, s, k) end
    local dormant = Store.AuraDormant ~= nil and Store.AuraDormant(rec)
    local a = (dormant or R("auraMissing", "showWhileMissing") == false) and 0 or (R("auraMissing", "missingAlpha") or 1)
    local desat = R("auraMissing", "missingDesaturate") ~= false
    local OL = NS.OwnLooks
    local LM = (OL ~= nil and not dormant) and OL.Active(rec, "missing") or nil
    if LM then
        if LM.alpha ~= nil then a = LM.alpha end
        if LM.grey ~= nil then desat = LM.grey end
    end
    return a, desat, LM
end

-- One container following `unit` with one parked aura group. Its buttons are
-- sized and dressed as the game makes them, from what the piece holds then.
-- staged: the container is born in a stage of its own (it can never be moved
-- into one while auras are secret), its buttons set up for it from birth.
-- lane: a glow lane, whose unwired buttons carry one glow and nothing else.
function AR.Make(unit, staged, lane)
    if not AR.CanMake() then
        AR.pending = true
        return nil
    end
    if C_AddOns and C_AddOns.IsAddOnLoaded and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        C_AddOns.LoadAddOn("Blizzard_AuraContainer")
    end
    local st
    if staged then
        st = CreateFrame("Frame", nil, UIParent, AR.OPT_IN)
        st:SetSize(1, 1)
        st:SetFlattensRenderLayers(true)
        -- hidden until placed: its picture comes with its first show (AR.Mirror)
        st:Hide()
    end
    local c = CreateFrame("AuraContainer", nil, st or UIParent, "CustomAuraContainerTemplate")
    if not c or type(c.AddAuraGroup) ~= "function" then
        if c then c:Hide() end
        if st then
            st:Hide()
            NS.Factory.GiveBuffer(st)
        end
        return nil
    end
    local G, DA = NS.DriverAuraGroups, NS.DriverAura
    -- shaped like a member-row runtime, so the shared styler reads it as one
    local p = { c = c, unit = unit, buttons = {}, slotRecs = {}, slotDims = {},
        cfg = { iconW = 36, iconH = 36 }, engines = { c }, stage = st, erase = staged and true or nil,
        rowGlows = true, lane = lane and true or nil }
    c:SetSize(1, 1)
    c:SetUnit(unit)
    c:SetEnabled(true)
    c:EnableMouse(false)
    c:Hide()
    c:AddAuraGroup(AR.KEY, AR.BASE[unit], {
        maxFrameCount = 0,
        candidateFilters = { includeSpellIDs = G.ParkMap() },
        initializeFrame = function(b)
            if not p.lane and DA and DA.WireButton then DA.WireButton(b) end
            b:SetSize(p.cfg.iconW, p.cfg.iconH)
            b._adAppliedW, b._adAppliedH = p.cfg.iconW, p.cfg.iconH
            b._adSlotIndex = 1
            -- a staged piece's glows draw in its stage (Factory.GlowBlend)
            b._adFlat = p.erase
            b:EnableMouse(false)
            if not b._adCollected then
                b._adCollected = true
                p.buttons[#p.buttons + 1] = b
            end
            -- set at birth: in an instance the button is never restyled
            local er = p.erase and b._adEraser
            if er then
                local m = math.max(p.cfg.iconW, p.cfg.iconH)
                er:ClearAllPoints()
                er:SetPoint("TOPLEFT", b, "TOPLEFT", -m, m)
                er:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", m, -m)
                er:Show()
            end
            if p.lane then
                AR.StyleLane(p, b)
            elseif not p.copy then
                G.StyleSlotButton(b, p)
            end
        end,
        layout = { elementSpacing = 0, lineSpacing = 0, groupSpacing = 0, groupLineSpacing = 0 },
    })
    p.sent = { sig = DA.FilterSig(G.ParkMap()), filter = AR.BASE[unit], cap = 0, order = "default" }
    return p
end

function AR.Take(unit, staged, lane)
    local list = AR.ListOf((lane and AR.lpool) or (staged and AR.spool) or AR.pool, unit)
    local p = list[#list]
    if p then
        list[#list] = nil
        return p
    end
    return AR.Make(unit, staged, lane)
end

-- Back to the pool, hidden; its filter parks now, or at the settle edge.
function AR.Give(p)
    p.c:Hide()
    p.c:ClearAllPoints()
    p.c:SetScale(1)
    p.c._adFollowK = nil
    if p.stage then
        NS.Factory.HoldPicture(p.stage, false)
        p.stage:ClearAllPoints()
        AR.StopGlows(p)
    end
    p.rec, p.slotRecs[1], p.copy, p.shape, p.slot, p.rowLanes, p.piece = nil, nil, nil, nil, nil, nil, nil
    p.flow = nil
    if AR.Send(p, nil) then AR.pending = true end
    local list = AR.ListOf((p.lane and AR.lpool) or (p.stage and AR.spool) or AR.pool, p.unit)
    list[#list + 1] = p
end

-- The piece's filter, ids and frame cap for rec (nil parks it), out of combat
-- only. True when it has to wait.
function AR.Send(p, rec)
    local G = NS.DriverAuraGroups
    local ids, fstr, exempt = G.ParkMap(), AR.BASE[p.unit], false
    -- a type icon shows one debuff a unit
    p.one = rec ~= nil and NS.DriverAura.TypeOf ~= nil and NS.DriverAura.TypeOf(rec.driver) ~= nil
    if rec then
        local i, f, e = G.MemberMapFor(rec, p.unit)
        if i and i[0] == nil then
            ids, fstr, exempt = i, f or fstr, e
            if p.lane then ids = AR.LaneIDs(rec, p.slot, i) or G.ParkMap() end
        end
    end
    -- a parked piece shows nothing, so its order waits for its next use
    return AR.SendSet(p, ids, fstr, exempt, 1, rec and "default" or p.sent.order)
end

-- What a piece shows: the ids passing fstr, n members' worth of buttons, in
-- this order ("default", or "time": the game sorts by time left). Out of
-- combat only and never twice unchanged (each send restarts what the piece's
-- buttons show). True when it has to wait.
function AR.SendSet(p, ids, fstr, exempt, n, order)
    local G, DA = NS.DriverAuraGroups, NS.DriverAura
    local parked = ids[0] ~= nil
    p.harmful = fstr:find("HARMFUL", 1, true) ~= nil
    -- the cap while the unit's side gate is open (AR.Recap)
    p.capOpen = ((not p.one and p.harmful and G.SLOT_CAP[p.unit]) or 1) * n
    local cap = 0
    if not parked then
        cap = p.capOpen
        if G.SLOT_CAP[p.unit] and not exempt and G.FiltersHonored(p.unit, p.harmful) ~= true then cap = 0 end
    end
    p.exempt = exempt
    local sig = DA.FilterSig(ids)
    local s = p.sent
    if s.sig == sig and s.filter == fstr and s.cap == cap and s.order == order then return false end
    if InCombatLockdown() then return true end
    local c = p.c
    if parked then c:SetAuraGroupMaxFrameCount(AR.KEY, 0) end
    if s.filter ~= fstr then c:SetAuraGroupFilterString(AR.KEY, fstr) end
    if s.order ~= order and c.SetAuraGroupSortMethod then c:SetAuraGroupSortMethod(AR.KEY, AR.Sort(order)) end
    if s.sig ~= sig then c:SetAuraGroupCandidateFilters(AR.KEY, DA.Cand(ids)) end
    if not parked then c:SetAuraGroupMaxFrameCount(AR.KEY, cap) end
    -- parked, the piece stops listening too (Drivers\AD_DriverAura.lua SlotOn)
    if c.SetAuraGroupEnabled then c:SetAuraGroupEnabled(AR.KEY, not parked) end
    s.sig, s.filter, s.cap, s.order = sig, fstr, cap, order
    return false
end

-- The game's sort for an order: its own default, or the aura closest to
-- running out first (auras that never end last). Its values stand in for a
-- client that has not loaded the aura engine yet.
AR.SORT_IDS = { Default = 0, ExpirationOnly = 5 }
function AR.Sort(order)
    local name = (order == "time") and "ExpirationOnly" or "Default"
    local E, D = AuraContainerSortMethod, AuraContainerSortDirection
    return (E and E[name]) or AR.SORT_IDS[name], (D and D.Normal) or 0
end

-- Glow lanes: a glow the row's button cannot draw (one spell picked, or one
-- that waits for combat) gets a container of its own over the piece, which
-- shows its button exactly while that aura is up. Its ids: the piece's own,
-- narrowed to the picked spell and its ranks by name; nil = no lane.
function AR.LaneIDs(rec, slot, pieceIDs)
    if not (rec and slot and NS.DriverAura.RowGlowIDs(rec, slot)) then return nil end
    -- a type icon's glow follows its type: there is no spell to narrow to
    if NS.DriverAura.TypeOf(rec.driver) then return pieceIDs end
    local suf = (slot > 1) and tostring(slot) or ""
    local pick = tonumber(Store.Resolve(rec, "auraActive", "activeGlowFor" .. suf)) or 0
    if pick <= 0 then return pieceIDs end
    local m, n = {}, 0
    for id in pairs(pieceIDs) do
        if Store.SameAura(pick, id) then
            m[id] = true
            n = n + 1
        end
    end
    -- a pick the icon no longer tracks follows every id, as on a free icon
    if n == 0 then return pieceIDs end
    return m
end

-- A lane's button: its one glow, sized as the piece's. At birth, or on an
-- accessible pass (AR.RestyleLane).
function AR.StyleLane(L, b)
    local rec, DA = L.rec, NS.DriverAura
    if not (rec and L.slot) then return end
    local w, h = L.cfg.iconW, L.cfg.iconH
    if b._adAppliedW ~= w or b._adAppliedH ~= h then
        b:SetSize(w, h)
        b._adAppliedW, b._adAppliedH = w, h
    end
    NS.Factory.StyleAuraGlowButton(b, rec, h, { glowSlot = L.slot, w = w, h = h,
        glowOn = DA.RowGlowIDs(rec, L.slot) ~= nil })
end

-- True when a button was locked, so the caller retries at its settle edge.
function AR.RestyleLane(L)
    local locked = false
    for _, b in ipairs(L.buttons) do
        local ok
        if b.CanBeAccessedInContext then ok = b:CanBeAccessedInContext() else ok = not (b.IsForbidden and b:IsForbidden()) end
        if ok then AR.StyleLane(L, b) else locked = true end
    end
    return locked
end

-- A lane's opacity: its group's, and none out of combat for a glow that waits.
function AR.LaneAlpha(L, gf, on, combat)
    local a = 0
    if on and gf then
        a = gf.GetEffectiveAlpha and gf:GetEffectiveAlpha() or gf:GetAlpha() or 1
        if issecretvalue and issecretvalue(a) then a = 1 end
    end
    local suf = (L.slot and L.slot > 1) and tostring(L.slot) or ""
    if L.rec and Store.Resolve(L.rec, "auraActive", "activeGlowCombatOnly" .. suf) == true and not combat then
        a = 0
    end
    L.c:SetAlpha(a)
end

-- A cell is the icon plus the spacing after it (elementWidth in a row,
-- elementHeight in a column), so pieces touch. An empty piece is never under
-- one unit long (the flow layout's max(size, 1)), so cells are one unit longer
-- and each next piece hangs one unit back (AR.Step): empties take no room.
-- grow: "right" / "left" in a row, "down" / "up" in a column, the side its
-- buttons flow toward from the opposite corner.
AR.CORNER = { right = "TOPLEFT", left = "TOPRIGHT", down = "TOPLEFT", up = "BOTTOMLEFT" }
AR.EMPTY = 1

function AR.Shape(p, w, h, sx, sy, grow)
    -- its lanes copy the flow (AR.PlaceLanes)
    p.grow = grow
    local key = w .. ":" .. h .. ":" .. sx .. ":" .. sy .. ":" .. grow
    if p.shape == key then return end
    p.shape = key
    local c = p.c
    local vertical = grow == "down" or grow == "up"
    -- two buttons on one piece stand one cell apart, without that unit
    c:SetAuraGroupLayout(AR.KEY, { elementSpacing = -AR.EMPTY, lineSpacing = 0, groupSpacing = 0,
        groupLineSpacing = 0, elementWidth = vertical and w or (w + sx + AR.EMPTY),
        elementHeight = vertical and (h + sy + AR.EMPTY) or h })
    local AX = AnchorUtil and AnchorUtil.FlowLayoutAxis
    if AX and c.SetFlowLayoutAxis then c:SetFlowLayoutAxis(vertical and AX.Vertical or AX.Horizontal) end
    local FD = AnchorUtil and AnchorUtil.FlowDirection
    if FD and c.SetFlowLayoutGrowthDirection then
        c:SetFlowLayoutGrowthDirection(grow == "left" and FD.Left or FD.Right, grow == "up" and FD.Up or FD.Down)
    end
    if c.SetFlowLayoutAnchorPoint then c:SetFlowLayoutAnchorPoint(AR.CORNER[grow]) end
    if c.SetFlowLayoutPadding then c:SetFlowLayoutPadding(0, 0, 0, 0) end
    if c.SetFlowLayoutMaximumLineSize then c:SetFlowLayoutMaximumLineSize(nil) end
end

-- The loaded aura icons.
function AR.Members(g)
    local out = {}
    for _, rec in ipairs(Store.IconsOf(g)) do
        if rec.kind == "aura" and Store.IsLoaded(rec) then out[#out + 1] = rec end
    end
    return out
end

-- The unit a member's aura is drawn on in play; nil where the game never
-- matches it (a debuff's spell ID on a friend), or with no ID yet.
function AR.UnitOf(rec)
    local G = NS.DriverAuraGroups
    local unit = NS.DriverAura.LaneOf(rec.driver)
    if AR.BASE[unit] and G.MemberMapFor(rec, unit)[0] == nil then return unit end
    -- "You, then your target" draws on the one its aura type names
    if unit == "player" and G.MemberMapFor(rec, "target")[0] == nil then return "target" end
    return nil
end

-- Every unit a member draws on in play, in its order. A debuff type icon gets
-- a piece on each unit it lists, side by side in its spot: the game sizes
-- each, so a unit without one takes no room, in combat too; nothing here can
-- know which units have one (that read is secret), so a debuff on two
-- members shows twice. Any other member: its one unit, or none.
function AR.UnitsOf(rec)
    local DA = NS.DriverAura
    if DA.TypeOf(rec.driver) then
        local out = {}
        for _, l in ipairs(DA.UnitLanes(rec.driver)) do
            if AR.BASE[l.unit] then out[#out + 1] = l.unit end
        end
        return out
    end
    local unit = AR.UnitOf(rec)
    return unit and { unit } or {}
end

-- A member's piece key on one of its units: the first keeps the icon's id.
function AR.PieceKey(rec, i, unit)
    if i == 1 then return rec.id end
    return rec.id .. "@" .. unit
end

-- The grid as the editor draws it (PlaceGroup's cells, nothing written): its
-- box, each member's visual row and column, the steps.
function AR.Grid(g, members)
    local w, h, sx, sy, cols, growthH, growthV = NS.DriverAuraGroups.GroupDims(g)
    local ks = AR.ScaleOf(g)
    local pad = AR.Snap(math.max(0, Store.Resolve(g, "arrangement", "containerPadding") or 0), ks)
    local occupied, pending = {}, {}
    for _, rec in ipairs(members) do
        local gp = rec.gpos
        local key = gp and gp.row and gp.col and gp.col < cols and (gp.row * cols + gp.col) or nil
        if key and not occupied[key] then occupied[key] = rec else pending[#pending + 1] = rec end
    end
    for _, rec in ipairs(pending) do
        local k = 0
        while occupied[k] do k = k + 1 end
        occupied[k] = rec
    end
    local rows = math.max(1, Store.Resolve(g, "arrangement", "rows") or 1)
    for k in pairs(occupied) do rows = math.max(rows, math.floor(k / cols) + 1) end
    local cells = {}
    for k, rec in pairs(occupied) do
        local row, col = math.floor(k / cols), k % cols
        if growthH == "LEFT" then col = cols - 1 - col end
        if growthV == "UP" then row = rows - 1 - row end
        -- k: its cell in the editor's order, before the growth flips
        cells[#cells + 1] = { rec = rec, row = row, col = col, k = k }
    end
    return { w = w, h = h, sx = sx, sy = sy, cols = cols, rows = rows, pad = pad, cells = cells,
        right = growthH ~= "LEFT", down = growthV ~= "UP", k = ks,
        boxW = cols * w + (cols - 1) * sx + pad * 2, boxH = rows * h + (rows - 1) * sy + pad * 2 }
end

-- The direction and where each line's pieces sit: Horizontal packs every row
-- (left / center / right), Vertical every column (top / center / bottom). The
-- stored alignment is read per direction, so a value of the other one reads as
-- center. A single row or column needs no special case: each column of a row
-- holds one piece, and each row of a column one.
function AR.Pack(g)
    local a = Store.Resolve(g, "arrangement", "alignment") or "center"
    if Store.Resolve(g, "arrangement", "dynamicAxis") == "vertical" then
        return "vertical", (a == "top" or a == "bottom") and a or "center"
    end
    return "horizontal", (a == "left" or a == "right") and a or "center"
end

-- A member's size: the grid's cell, or its own once Use group scale is off.
function AR.Dims(rec, grid)
    local Rp = function(f) return Store.Resolve(rec, "position", f) end
    if Rp("useGroupScale") ~= false then return grid.w, grid.h end
    local w, h = grid.w, grid.h
    local iw, ih = Rp("iconWidth") or 0, Rp("iconHeight") or 0
    if iw > 0 then w = iw end
    if ih > 0 then h = ih end
    local sc = Rp("iconScale") or 1
    return AR.Snap(math.max(1, math.floor(w * sc + 0.5)), grid.k), AR.Snap(math.max(1, math.floor(h * sc + 0.5)), grid.k)
end

-- The piece for rec in `set` (a group's pieces or its copies), kept while its
-- unit and stage are the same, else taken from the pool; nil while none can be
-- made. staged: rec wears its Missing look in the row.
function AR.Piece(set, rec, unit, staged, key)
    key = key or rec.id
    local p = set[key]
    if p and (p.unit ~= unit or (p.stage ~= nil) ~= (staged == true)) then
        AR.Give(p)
        set[key] = nil
        p = nil
    end
    if not p then
        p = AR.Take(unit, staged)
        if not p then return nil end
        set[key] = p
    end
    p.rec, p.slotRecs[1] = rec, rec
    return p
end

-- How a line is chained, by the way it is built: the point a piece puts on
-- the running edge (near), the one the next hangs from (far), the step's axis
-- and sign, and the growth that hangs back. Columns keep to left-edge points,
-- so an empty piece (one unit wide) never pulls a column sideways.
AR.DIRS = {
    right = { near = "TOPLEFT", far = "TOPRIGHT", dx = 1, dy = 0, back = "left" },
    left = { near = "TOPRIGHT", far = "TOPLEFT", dx = -1, dy = 0, back = "right" },
    down = { near = "TOPLEFT", far = "BOTTOMLEFT", dx = 0, dy = -1, back = "up" },
    up = { near = "BOTTOMLEFT", far = "TOPLEFT", dx = 0, dy = 1, back = "down" },
}

-- One element on the running edge a = { f, pt, x, y }; returns the edge after
-- it. Plain (mode nil): its piece grows on, the next hanging one unit back, so
-- an empty piece takes nothing. "both": a cell always. "missing": its piece
-- hangs back from one unit past its cell's far side and takes the cell back
-- while the aura is up. q: the piece (none for a "both" copy); st: its stage,
-- on the cell's near side. cell: q's own units.
function AR.Step(q, st, mode, a, dir, cell, e, grid)
    local D = AR.DIRS[dir]
    if st then
        st:ClearAllPoints()
        st:SetPoint(D.near, a.f, a.pt, a.x, a.y)
    end
    if mode == "missing" then
        AR.Shape(q, e.w, e.h, grid.sx, grid.sy, D.back)
        q.c:ClearAllPoints()
        q.c:SetPoint(D.far, a.f, a.pt, a.x + D.dx * (cell + AR.EMPTY), a.y + D.dy * (cell + AR.EMPTY))
        return { f = q.c, pt = D.near, x = 0, y = 0 }
    end
    if q then
        AR.Shape(q, e.w, e.h, grid.sx, grid.sy, dir)
        q.c:ClearAllPoints()
        q.c:SetPoint(D.near, a.f, a.pt, a.x, a.y)
    end
    if mode == "both" then
        return { f = a.f, pt = a.pt, x = a.x + D.dx * cell, y = a.y + D.dy * cell }
    end
    return { f = q.c, pt = D.far, x = -D.dx * AR.EMPTY, y = -D.dy * AR.EMPTY }
end

-- The half-scale copy of a line (same units, filters, caps and cells; a "both"
-- element's step is constant, so it needs none), chained from `a` back across
-- the line in its own (half) scale. Its far end, or nil while a copy can't be
-- made yet (made at the settle edge).
function AR.CopyLine(rt, list, keepCopy, grid, dir, a, horizontal)
    -- the group frame the line starts on: a copy is half its layout's scale
    local gf = a.f
    local E = NS.LayoutEngine
    for i = #list, 1, -1 do
        local e = list[i]
        local q
        if e.mode ~= "both" then
            local key = e.key or e.rec.id
            q = AR.Piece(rt.copies, e.rec, e.unit, false, key)
            if not q then return nil end
            q.copy = true
            keepCopy[key] = true
            q.cfg.iconW, q.cfg.iconH = e.w, e.h
            local f, wait = e.flow, nil
            if f then
                -- only its length counts, so it keeps the order it has
                q.flow, q.one = f.key, f.one
                wait = AR.SendSet(q, f.ids, f.fstr, f.exempt, f.n, q.sent.order)
            else
                wait = AR.Send(q, e.rec)
            end
            if wait then AR.pending = true end
            if E and E.FollowScale then
                E.FollowScale(q.c, gf, AR.COPY_SCALE)
            else
                q.c:SetScale(AR.COPY_SCALE)
            end
        end
        a = AR.Step(q, nil, e.mode, a, dir, horizontal and (e.w + grid.sx) or (e.h + grid.sy), e, grid)
    end
    return a
end

-- One row, its elements in screen order (left to right). Right chains leftward
-- from the right edge; Left and Center rightward, Center from the far end of
-- the row's half-scale copy, which ends on the group's middle. The trailing
-- spacing in every cell is split off the center by sx / 2, and a half pixel
-- leans left (AR.Lean).
function AR.LayRow(rt, gf, grid, list, align, rowY, keepCopy)
    local sx, sy = grid.sx, grid.sy
    local n = #list
    if align == "right" then
        local a = { f = gf, pt = "TOPRIGHT", x = -grid.pad, y = rowY }
        for i = n, 1, -1 do
            local e = list[i]
            a = AR.Step(e.p, e.p.stage, e.mode, a, "left", e.w + sx, e, grid)
        end
        return
    end
    local a
    if align == "left" then
        a = { f = gf, pt = "TOPLEFT", x = grid.pad, y = rowY }
    elseif n == 1 then
        -- alone: on the middle, floored to a whole pixel, no copy (its cell's
        -- spacing and extra unit trail the icon)
        local e = list[1]
        local x0 = AR.FloorPx((grid.boxW - e.w) / 2, grid.k)
        AR.Shape(e.p, e.w, e.h, sx, sy, "right")
        e.p.c:ClearAllPoints()
        e.p.c:SetPoint("TOPLEFT", gf, "TOPLEFT", x0, rowY)
        if e.p.stage then
            e.p.stage:ClearAllPoints()
            e.p.stage:SetPoint("TOPLEFT", gf, "TOPLEFT", x0, rowY)
        end
        return
    else
        local c = AR.CopyLine(rt, list, keepCopy, grid, "left",
            { f = gf, pt = "TOP", x = 0, y = rowY / AR.COPY_SCALE }, true)
        if c then
            a = { f = c.f, pt = c.pt, x = c.x * AR.COPY_SCALE + sx / 2 - AR.Lean(grid.k), y = c.y * AR.COPY_SCALE }
        else
            a = { f = gf, pt = "TOP", x = 0, y = rowY }
        end
    end
    for _, e in ipairs(list) do
        a = AR.Step(e.p, e.p.stage, e.mode, a, "right", e.w + sx, e, grid)
    end
end

-- One column, its elements in screen order (top to bottom), at the column's
-- own x (colX = its left edge). Up chains downward from the top edge, Down
-- upward from the bottom edge; Center downward from the top of the column's
-- half-scale copy, which stands on the group's vertical middle. The trailing
-- spacing in every cell is split off the center by sy / 2, and a half pixel
-- leans up (AR.Lean).
function AR.LayCol(rt, gf, grid, list, align, colX, keepCopy)
    local sx, sy = grid.sx, grid.sy
    local n = #list
    if align == "bottom" then
        local a = { f = gf, pt = "BOTTOMLEFT", x = colX, y = grid.pad }
        for i = n, 1, -1 do
            local e = list[i]
            a = AR.Step(e.p, e.p.stage, e.mode, a, "up", e.h + sy, e, grid)
        end
        return
    end
    local a
    if align == "top" then
        a = { f = gf, pt = "TOPLEFT", x = colX, y = -grid.pad }
    elseif n == 1 then
        -- alone: on the middle, floored to a whole pixel, no copy
        local e = list[1]
        local y0 = AR.FloorPx((grid.boxH - e.h) / 2, grid.k)
        AR.Shape(e.p, e.w, e.h, sx, sy, "down")
        e.p.c:ClearAllPoints()
        e.p.c:SetPoint("TOPLEFT", gf, "TOPLEFT", colX, -y0)
        if e.p.stage then
            e.p.stage:ClearAllPoints()
            e.p.stage:SetPoint("TOPLEFT", gf, "TOPLEFT", colX, -y0)
        end
        return
    else
        local c = AR.CopyLine(rt, list, keepCopy, grid, "up",
            { f = gf, pt = "LEFT", x = colX / AR.COPY_SCALE, y = 0 }, false)
        if c then
            a = { f = c.f, pt = c.pt, x = c.x * AR.COPY_SCALE, y = c.y * AR.COPY_SCALE - sy / 2 + AR.Lean(grid.k) }
        else
            a = { f = gf, pt = "LEFT", x = colX, y = 0 }
        end
    end
    for _, e in ipairs(list) do
        a = AR.Step(e.p, e.p.stage, e.mode, a, "down", e.h + sy, e, grid)
    end
end

-- A member's Missing look on its stage, drawn as the icon draws its own: the
-- missing art (cropped, padded, greyed, at the Missing alpha), the border and
-- the custom texts kept to the aura's absence.
-- Its glows: AR.PaintGlows.
function AR.PaintLook(p, rec, w, h)
    local F = NS.Factory
    local st = p.stage
    local R = function(s, k) return Store.Resolve(rec, s, k) end
    st:SetSize(w, h)
    local look = p.look
    if not look then
        look = { art = st:CreateTexture(nil, "ARTWORK"), edges = {}, texts = {} }
        for _, k in ipairs({ "top", "bottom", "left", "right" }) do
            local t = st:CreateTexture(nil, "OVERLAY", nil, 7)
            t:SetColorTexture(1, 1, 1, 1)
            look.edges[k] = t
        end
        p.look = look
    end
    local kS = h / 36
    local ma, desat, LM = AR.MissLook(rec)
    local hide = R("appearance", "forceHideIcon") == true
    local art = look.art
    art:SetTexture(F.GetTexture(rec))
    local pad = (R("appearance", "padding") or 0) * kS
    art:SetTexCoord(F.IconTexCoords(rec, (w or 0) - 2 * pad, (h or 0) - 2 * pad))
    art:ClearAllPoints()
    art:SetPoint("TOPLEFT", st, "TOPLEFT", pad, -pad)
    art:SetPoint("BOTTOMRIGHT", st, "BOTTOMRIGHT", -pad, pad)
    if F.ShapeTex then F.ShapeTex(art, F.MaskOf(rec)) end
    -- a Masque skin's picture and layers (the border below stands aside)
    if F.SkinArt then
        local plan = F.SkinPlan(rec)
        F.SkinArt(art, rec, plan, st, w, h)
        F.SkinLayers(plan, st, st, st, art, w, h, ma, hide)
    end
    art:SetDesaturated(desat)
    art:SetAlpha(ma)
    -- an own look's tint; the vertex alpha carries the dim, and the art is
    -- white again once no look tints it
    if (LM and LM.tint ~= nil) or look.tinted then
        local c = LM and LM.tint and (LM.tintColor or R("auraMissing", "missingTintColor") or { 0.5, 0.5, 0.5, 1 })
        if c then
            art:SetVertexColor(c[1], c[2], c[3], ma)
        else
            art:SetVertexColor(1, 1, 1, ma)
        end
        look.tinted = c and true or nil
    end
    art:SetShown(not hide)
    if R("appearance", "borderEnabled") and not hide then
        F.PaintBorderEdges(look.edges, st, rec, ma)
    else
        for _, t in pairs(look.edges) do t:Hide() end
    end
    local ta = (R("auraMissing", "missingPreserveText") ~= false) and 1 or ma
    for i, suf in ipairs({ "", "2", "3" }) do
        local fs = look.texts[i]
        local words = R("label", "labelText" .. suf)
        -- every text but one kept to the aura's time: a row has no holder to
        -- carry an Always text, so its piece shows it here and on its button
        if R("label", "labelActiveOnly" .. suf) ~= true and words and words ~= "" then
            if not fs then
                fs = st:CreateFontString(nil, "OVERLAY")
                fs:SetDrawLayer("OVERLAY", 7)
                look.texts[i] = fs
            end
            F.StyleLabel(fs, rec, suf, kS, st)
            fs:SetAlpha(ta)
            fs:Show()
        elseif fs then
            fs:Hide()
        end
    end
    -- the count's "0" at no stacks
    local zf = look.zero
    if F.ZeroCountOn and F.ZeroCountOn(rec) then
        if not zf then
            zf = st:CreateFontString(nil, "OVERLAY")
            zf:SetDrawLayer("OVERLAY", 7)
            look.zero = zf
        end
        F.StyleZeroCount(zf, rec, kS, st)
        zf:SetAlpha(ta)
        zf:Show()
    elseif zf then
        zf:Hide()
    end
end

-- A member's Missing and Always glows on its stage, at its piece's level (the
-- button draws the rest). Frames anchored to the stage take its template.
function AR.PaintGlows(p, combat)
    local rec, look, F = p.rec, p.look, NS.Factory
    if not (rec and look and p.stage and p.lvl) then return end
    local hide = Store.Resolve(rec, "appearance", "forceHideIcon") == true
    local n = (NS.Schema and NS.Schema.AURA_GLOW_SLOTS) or 1
    local gh = look.glow
    if not gh then
        local any = false
        for k = 1, n do any = any or F.HolderGlowOn(rec, k) end
        if hide or not any then return end
        gh = CreateFrame("Frame", nil, p.stage, AR.OPT_IN)
        gh:SetAllPoints(p.stage)
        gh:EnableMouse(false)
        gh._adOptIn = AR.OPT_IN
        -- drawn in the stage (Factory.GlowBlend)
        gh._adFlat = true
        look.glow = gh
    end
    local ma, _, LM = AR.MissLook(rec)
    gh:SetAlpha(ma)
    -- an own look with no glow turns the While missing glows off (never on)
    local off = LM ~= nil and LM.glow == false
    for k = 1, n do
        local suf = (k > 1) and tostring(k) or ""
        local on = not hide and F.HolderGlowOn(rec, k) and not (off and not F.AlwaysGlowOn(rec, k))
            and (combat == true or Store.Resolve(rec, "auraActive", "activeGlowCombatOnly" .. suf) ~= true)
        F.SetAuraButtonGlow(gh, rec, on, p.cfg.iconW, p.cfg.iconH, 1, k, p.lvl + 1)
    end
end

-- An own look's conditions moved (Core\AD_OwnLooks.lua): the member's Missing
-- look and glows on its stage again. Our own layers only, so it runs in combat.
function AR.RepaintLook(id)
    local DA = NS.DriverAura
    local combat = DA ~= nil and DA.InCombat ~= nil and DA.InCombat()
    for _, rt in pairs(AR.runtimes) do
        local p = rt.pieces and rt.pieces[id]
        if p and p.stage and p.rec and p.cfg then
            AR.PaintLook(p, p.rec, p.cfg.iconW, p.cfg.iconH)
            AR.PaintGlows(p, combat)
        end
    end
end

-- A pooled piece's glows stop.
function AR.StopGlows(p)
    local gh = p.look and p.look.glow
    if not gh then return end
    for k = 1, (NS.Schema and NS.Schema.AURA_GLOW_SLOTS) or 1 do
        NS.Factory.SetAuraButtonGlow(gh, nil, false, nil, nil, nil, k)
    end
end

-- Combat edges: glows that wait for combat follow (the event carries the state).
function AR.OnCombatEdge(state)
    for gid, gf in pairs(AR.placed) do
        local rt = AR.runtimes[gid]
        if rt then
            for _, p in pairs(rt.pieces) do
                if p.stage then AR.PaintGlows(p, state) end
            end
            local g = Store.Get(gid)
            local on = g ~= nil and Store.IsLoaded(g) and gf:IsShown()
            for _, L in pairs(rt.lanes or {}) do AR.LaneAlpha(L, gf, on, state) end
        end
    end
end

-- Shown with the group frame, its fade and level carried over; copies never show.
function AR.Mirror(g, rt, gf)
    local G, DA = NS.DriverAuraGroups, NS.DriverAura
    local on = AR.placed[g.id] ~= nil and Store.IsLoaded(g) and gf ~= nil and gf:IsShown()
    for _, p in pairs(rt.pieces) do
        if p.stage then
            -- the stage carries the fade and level; its piece rides it, a level up.
            -- Placed, it keeps its picture while hidden; refused, it stays out.
            local held = NS.Factory.HoldsPicture(p.stage) or (on and NS.Factory.HoldPicture(p.stage, true))
            G.MirrorOnto(p.stage, gf, on and held)
            p.c:SetShown(on)
            p.c:SetFrameStrata(p.stage:GetFrameStrata())
            local lvl = p.stage:GetFrameLevel()
            if type(lvl) == "number" and not (issecretvalue and issecretvalue(lvl)) then
                p.c:SetFrameLevel(lvl + 1)
                p.lvl = lvl
            end
            AR.PaintGlows(p, DA ~= nil and DA.InCombat ~= nil and DA.InCombat())
        else
            G.MirrorOnto(p.c, gf, on)
        end
    end
    for _, q in pairs(rt.copies) do
        G.MirrorOnto(q.c, gf, on, AR.COPY_SCALE)
        q.c:SetAlpha(0)
    end
    for _, p in pairs(rt.flows or {}) do G.MirrorOnto(p.c, gf, on) end
    -- lanes sit over every piece's button
    local gl = gf and gf:GetFrameLevel()
    local combat = DA ~= nil and DA.InCombat ~= nil and DA.InCombat()
    for _, L in pairs(rt.lanes or {}) do
        G.MirrorOnto(L.c, gf, on)
        if type(gl) == "number" then L.c:SetFrameLevel(gl + 5) end
        AR.LaneAlpha(L, gf, on, combat)
    end
end

function AR.Place(g, gf, editMode)
    local G = NS.DriverAuraGroups
    local grid = AR.Grid(g, AR.Members(g))
    gf:SetSize(math.max(grid.boxW, AR.Snap(4, grid.k)), math.max(grid.boxH, AR.Snap(4, grid.k)))
    AR.placed[g.id] = gf
    local rt = AR.runtimes[g.id] or { pieces = {}, copies = {}, lanes = {}, flows = {} }
    rt.lanes = rt.lanes or {}
    rt.flows = rt.flows or {}
    AR.runtimes[g.id] = rt
    AR.PlaceTotems(g, gf, grid)
    if AR.TimeLeft(g) then
        AR.PlaceFlows(g, gf, rt, grid)
        AR.Mirror(g, rt, gf)
        return
    end
    for key, p in pairs(rt.flows) do
        AR.Give(p)
        rt.flows[key] = nil
    end
    local axis, align = AR.Pack(g)
    local vertical = axis == "vertical"
    -- a line is a row (Horizontal) or a column (Vertical)
    local rows, keep, keepLane = {}, {}, {}
    for _, cell in ipairs(grid.cells) do
        local units = AR.UnitsOf(cell.rec)
        -- a member on several units wears no Missing look: it has no one piece
        local mode = #units == 1 and AR.MissMode(cell.rec) or nil
        for i, unit in ipairs(units) do
            local key = AR.PieceKey(cell.rec, i, unit)
            local p = AR.Piece(rt.pieces, cell.rec, unit, mode ~= nil, key)
            if p then
                keep[key] = true
                local w, h = AR.Dims(cell.rec, grid)
                p.cfg.iconW, p.cfg.iconH = w, h
                p.slotDims[1] = { w = w, h = h }
                -- set before the piece's buttons style, so they leave these glows out
                p.rowLanes = AR.Lanes(rt, cell.rec, unit, p, w, h, keepLane, key)
                if AR.Send(p, cell.rec) then AR.pending = true end
                AR.NoteParty(p)
                if p.stage then AR.PaintLook(p, cell.rec, w, h) end
                local line = vertical and cell.col or cell.row
                rows[line] = rows[line] or {}
                -- i: a member's units keep their order inside its spot
                table.insert(rows[line], { p = p, rec = cell.rec, unit = unit, row = cell.row, col = cell.col,
                    w = w, h = h, mode = mode, key = key, i = i })
            end
        end
    end
    for id, p in pairs(rt.pieces) do
        if not keep[id] then
            AR.Give(p)
            rt.pieces[id] = nil
        end
    end
    for key, L in pairs(rt.lanes) do
        if not keepLane[key] then
            AR.Give(L)
            rt.lanes[key] = nil
        end
    end
    local keepCopy = {}
    for line, list in pairs(rows) do
        if vertical then
            table.sort(list, function(a, b) return a.row < b.row or (a.row == b.row and a.i < b.i) end)
            AR.LayCol(rt, gf, grid, list, align, grid.pad + line * (grid.w + grid.sx), keepCopy)
        else
            table.sort(list, function(a, b) return a.col < b.col or (a.col == b.col and a.i < b.i) end)
            AR.LayRow(rt, gf, grid, list, align, -(grid.pad + line * (grid.h + grid.sy)), keepCopy)
        end
    end
    for id, q in pairs(rt.copies) do
        if not keepCopy[id] then
            AR.Give(q)
            rt.copies[id] = nil
        end
    end
    AR.PlaceLanes(rt, grid)
    for _, p in pairs(rt.pieces) do
        if G.StyleButtons(p) then AR.pending = true end
    end
    for _, L in pairs(rt.lanes) do
        if AR.RestyleLane(L) then AR.pending = true end
    end
    AR.Mirror(g, rt, gf)
end

-- The lanes rec wants on piece p (kept, swapped or taken from the pool and
-- sent their ids), marked in keepLane; returns the slots they carry, or nil.
function AR.Lanes(rt, rec, unit, p, w, h, keepLane, pkey)
    local DA, slots = NS.DriverAura, nil
    for k = 1, (NS.Schema and NS.Schema.AURA_GLOW_SLOTS) or 1 do
        if DA.RowGlowIDs(rec, k) then
            local key = (pkey or rec.id) .. ":" .. k
            local L = rt.lanes[key]
            if L and L.unit ~= unit then
                AR.Give(L)
                rt.lanes[key] = nil
                L = nil
            end
            L = L or AR.Take(unit, false, true)
            if L then
                rt.lanes[key] = L
                keepLane[key] = true
                L.rec, L.slot, L.piece = rec, k, p
                L.cfg.iconW, L.cfg.iconH = w, h
                if AR.Send(L, rec) then AR.pending = true end
                slots = slots or {}
                slots[k] = true
            end
        end
    end
    return slots
end

-- Each lane copies its piece's flow from the same corner, so its button lands
-- on the piece's.
function AR.PlaceLanes(rt, grid)
    for _, L in pairs(rt.lanes) do
        local p = L.piece
        if p and p.grow then
            AR.Shape(L, L.cfg.iconW, L.cfg.iconH, grid.sx, grid.sy, p.grow)
            local corner = AR.CORNER[p.grow]
            L.c:ClearAllPoints()
            L.c:SetPoint(corner, p.c, corner, 0, 0)
        end
    end
end

-- Order Time left. A piece is one icon's own aura group, and the game sorts
-- only inside one aura group, so here each unit's members share one flow: a
-- piece holding all their spells, sorted by the game, which works in combat
-- and reads nothing. The trade: no piece per icon, so no own look and no
-- Missing look; only auras that are up show, all in its first member's look.
function AR.TimeLeft(g)
    return Store.Resolve(g, "arrangement", "dynamicSort") == "time"
end

-- What a flow takes from its first member: the look its buttons can share.
-- Never what belongs to that one aura (its art, a glow for one of its spells,
-- its custom texts): every member's aura wears these.
AR.LOOK_SECTIONS = { "text", "auraSwipe", "appearance", "auraActive" }
AR.LOOK_OWN = { customIcon = true, customIconFrom = true, activeIcon = true, activeIconFrom = true }
function AR.LookOwn(field)
    return AR.LOOK_OWN[field] == true or field:find("^activeGlowFor") ~= nil
end

local function CopyValue(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = CopyValue(x) end
    return t
end

-- An aura icon of the group, never saved: what a flow's buttons wear, its
-- first member's look on top (src), one per flow.
function AR.LookRec(g, key, unit, src, harmful)
    local t = AR.looks[g.id] or {}
    AR.looks[g.id] = t
    local r = t[key]
    if not r then
        r = { type = "icon", kind = "aura", o = {}, c = {}, driver = {} }
        t[key] = r
    end
    r.groupId = g.id
    r.driver.unit = unit
    r.driver.auraType = harmful and "debuff" or "buff"
    local o = {}
    local so = src and type(src.o) == "table" and src.o or {}
    for _, sec in ipairs(AR.LOOK_SECTIONS) do
        local s = so[sec]
        if type(s) == "table" then
            local c = {}
            for field, v in pairs(s) do
                if not AR.LookOwn(field) then c[field] = CopyValue(v) end
            end
            o[sec] = c
        end
    end
    r.o = o
    return r
end

-- The group's flows, one per unit and Cast by (a flow has one filter string),
-- in the order their first member sits in the editor (by rows, or by columns
-- when packing Vertical): each with its members' spell IDs, how many members,
-- and whether every ID is spared the side gate. A filter holds spell IDs or
-- debuff types, never both, so a unit's debuff type icons share one of their
-- own: as many debuffs as it has icons, of any of their types.
function AR.FlowList(g, grid, axis)
    local G = NS.DriverAuraGroups
    local cells, cols = {}, grid.cols
    for _, cell in ipairs(grid.cells) do cells[#cells + 1] = cell end
    local function Rank(cell)
        if axis == "vertical" then return (cell.k % cols) * 100000 + math.floor(cell.k / cols) end
        return cell.k
    end
    table.sort(cells, function(a, b) return Rank(a) < Rank(b) end)
    local list, byKey = {}, {}
    for _, cell in ipairs(cells) do
        local typed = NS.DriverAura.TypeOf(cell.rec.driver) ~= nil
        for _, unit in ipairs(AR.UnitsOf(cell.rec)) do
            local ids, fstr, exempt = G.MemberMapFor(cell.rec, unit)
            local key = unit .. "|" .. fstr .. (typed and "|type" or "")
            local f = byKey[key]
            if not f then
                f = { key = key, unit = unit, fstr = fstr, ids = {}, n = 0, exempt = true, first = cell.rec, one = typed }
                byKey[key] = f
                list[#list + 1] = f
            end
            for id in pairs(ids) do f.ids[id] = true end
            f.n = f.n + 1
            f.exempt = f.exempt and exempt == true
        end
    end
    return list
end

-- A flow's layout: Columns icons a line (Rows a column when Vertical), each a
-- cell and its spacing on, lines wrapping as the grid's do. Every line is one
-- unit longer across and hangs that unit back (lineSpacing), so an empty flow
-- (one unit) takes no room and the next one starts exactly a line on.
function AR.ShapeFlow(p, grid, axis)
    local vertical = axis == "vertical"
    local w, h, sx, sy = grid.w, grid.h, grid.sx, grid.sy
    local per, pw, ps = grid.cols, w, sx
    if vertical then per, pw, ps = grid.rows, h, sy end
    local key = table.concat({ "flow", axis, w, h, sx, sy, per, tostring(grid.right), tostring(grid.down) }, ":")
    if p.shape == key then return end
    p.shape = key
    local c = p.c
    c:SetAuraGroupLayout(AR.KEY, { elementSpacing = ps, lineSpacing = -AR.EMPTY, groupSpacing = 0,
        groupLineSpacing = 0,
        elementWidth = vertical and math.max(0, w + sx + AR.EMPTY) or w,
        elementHeight = vertical and h or math.max(0, h + sy + AR.EMPTY) })
    local AX = AnchorUtil and AnchorUtil.FlowLayoutAxis
    if AX and c.SetFlowLayoutAxis then c:SetFlowLayoutAxis(vertical and AX.Vertical or AX.Horizontal) end
    local FD = AnchorUtil and AnchorUtil.FlowDirection
    if FD and c.SetFlowLayoutGrowthDirection then
        c:SetFlowLayoutGrowthDirection(grid.right and FD.Right or FD.Left, grid.down and FD.Down or FD.Up)
    end
    if c.SetFlowLayoutAnchorPoint then
        c:SetFlowLayoutAnchorPoint((grid.down and "TOP" or "BOTTOM") .. (grid.right and "LEFT" or "RIGHT"))
    end
    if c.SetFlowLayoutPadding then c:SetFlowLayoutPadding(0, 0, 0, 0) end
    -- past one line's last icon and short of the next one's end: exactly per fit
    local span = per * pw + (per - 1) * ps
    if c.SetFlowLayoutMaximumLineSize then c:SetFlowLayoutMaximumLineSize(span + math.max(0.5, (pw + ps) / 2)) end
end

-- Where a flow sits. The first: on the group's edge or middle that Alignment
-- picks, lines stacking from the growth's start edge; each next one hangs off
-- the last one's far side, one unit back. Fill direction is the reading order.
-- A centered flow leans a quarter pixel (AR.Lean), as a centered row does.
function AR.PinFlow(p, prev, gf, grid, axis, align)
    local c, E, pad = p.c, AR.EMPTY, grid.pad
    c:ClearAllPoints()
    if axis == "vertical" then
        local v = (align == "top" and "TOP") or (align == "bottom" and "BOTTOM") or ""
        local near, far = grid.right and "LEFT" or "RIGHT", grid.right and "RIGHT" or "LEFT"
        if prev then
            c:SetPoint(v .. near, prev.c, v .. far, grid.right and -E or E, 0)
        else
            local y = (v == "TOP" and -pad) or (v == "BOTTOM" and pad) or AR.Lean(grid.k)
            c:SetPoint(v .. near, gf, v .. near, grid.right and pad or -pad, y)
        end
        return
    end
    local hp = (align == "left" and "LEFT") or (align == "right" and "RIGHT") or ""
    local near, far = grid.down and "TOP" or "BOTTOM", grid.down and "BOTTOM" or "TOP"
    if prev then
        c:SetPoint(near .. hp, prev.c, far .. hp, 0, grid.down and E or -E)
    else
        local x = (hp == "LEFT" and pad) or (hp == "RIGHT" and -pad) or -AR.Lean(grid.k)
        c:SetPoint(near .. hp, gf, near .. hp, x, grid.down and -pad or pad)
    end
end

-- True when a group's flows share its one line: one row, or one column when
-- Vertical. With more lines the flows stack.
function AR.OneLine(grid, axis, flows)
    local lines = grid.rows
    if axis == "vertical" then lines = grid.cols end
    return #flows > 1 and lines == 1
end

-- The side a line starts from, by the way it reads.
AR.START = { right = "left", left = "right", down = "top", up = "bottom" }

-- Flows on one line in reading order, each as long as its shown icons and the
-- spacing after them, so an empty one takes no room. Aligned to the side the
-- line starts from, they chain like a row's pieces; to the other, they hang
-- back from that edge, last first; Center starts from the far end of their
-- half-scale copies.
function AR.LayFlows(rt, gf, grid, list, axis, align, keepCopy)
    local vertical = axis == "vertical"
    local read = vertical and (grid.down and "down" or "up") or (grid.right and "right" or "left")
    local D, E, pad, k = AR.DIRS[read], AR.EMPTY, grid.pad, AR.COPY_SCALE
    local gap = vertical and grid.sy or grid.sx
    local a
    if align == "center" then
        local lean = AR.Lean(grid.k)
        local c = AR.CopyLine(rt, list, keepCopy, grid, D.back, { f = gf, pt = vertical and "LEFT" or "TOP",
            x = vertical and pad / k or 0, y = vertical and 0 or -pad / k }, not vertical)
        if c then
            a = { f = c.f, pt = c.pt, x = c.x * k + D.dx * gap / 2 - (vertical and 0 or lean),
                y = c.y * k + D.dy * gap / 2 + (vertical and lean or 0) }
        else
            a = { f = gf, pt = vertical and "LEFT" or "TOP", x = vertical and pad or 0, y = vertical and 0 or -pad }
        end
    else
        local pt = (align == AR.START[read]) and D.near or D.far
        local x = pt:find("LEFT", 1, true) and pad or -pad
        local y = pt:find("TOP", 1, true) and -pad or pad
        if pt == D.far then
            -- the last icon stands on the edge, its cell's spacing and unit past it
            local f = gf
            x, y = x + D.dx * (gap + E), y + D.dy * (gap + E)
            for i = #list, 1, -1 do
                local e = list[i]
                AR.Shape(e.p, e.w, e.h, grid.sx, grid.sy, read)
                e.p.c:ClearAllPoints()
                e.p.c:SetPoint(D.far, f, pt, x, y)
                f, pt, x, y = e.p.c, D.near, D.dx * E, D.dy * E
            end
            return
        end
        a = { f = gf, pt = pt, x = x, y = y }
    end
    for _, e in ipairs(list) do
        a = AR.Step(e.p, nil, nil, a, read, 0, e, grid)
    end
end

-- Time left in play: the pieces, their copies and glow lanes go back to the
-- pool and each flow is taken from it, sent its members' spells, sorted,
-- shaped, pinned and styled (a flow too waits for the settle edge to be made
-- or sent).
function AR.PlaceFlows(g, gf, rt, grid)
    local G = NS.DriverAuraGroups
    for _, set in ipairs({ rt.pieces, rt.copies, rt.lanes }) do
        for k, p in pairs(set) do
            -- a flow's own copy stays
            if not p.flow then
                AR.Give(p)
                set[k] = nil
            end
        end
    end
    local axis, align = AR.Pack(g)
    local flows = AR.FlowList(g, grid, axis)
    local line = AR.OneLine(grid, axis, flows) and {} or nil
    local keep, keepCopy, prev = {}, {}, nil
    for _, f in ipairs(flows) do
        local p = rt.flows[f.key] or AR.Take(f.unit)
        if p then
            rt.flows[f.key] = p
            keep[f.key] = true
            local look = AR.LookRec(g, f.key, f.unit, f.first, f.fstr:find("HARMFUL", 1, true) ~= nil)
            p.rec, p.slotRecs[1], p.flow, p.rowLanes = look, look, f.key, nil
            p.one = f.one
            p.cfg.iconW, p.cfg.iconH = grid.w, grid.h
            p.slotDims[1] = { w = grid.w, h = grid.h }
            if AR.SendSet(p, f.ids, f.fstr, f.exempt, f.n, "time") then AR.pending = true end
            AR.NoteParty(p)
            if line then
                line[#line + 1] = { p = p, rec = look, unit = f.unit, key = f.key, w = grid.w, h = grid.h, flow = f }
            else
                AR.ShapeFlow(p, grid, axis)
                AR.PinFlow(p, prev, gf, grid, axis, align)
                prev = p
            end
        end
    end
    if line then AR.LayFlows(rt, gf, grid, line, axis, align, keepCopy) end
    for key, q in pairs(rt.copies) do
        if not keepCopy[key] then
            AR.Give(q)
            rt.copies[key] = nil
        end
    end
    for key, p in pairs(rt.flows) do
        if not keep[key] then
            AR.Give(p)
            rt.flows[key] = nil
        end
    end
    for _, p in pairs(rt.flows) do
        if G.StyleButtons(p) then AR.pending = true end
    end
end

-- Totems over the group. Each member that shows its totem first gets a
-- frame of ours on the group frame with its totem button on it
-- (Drivers\AD_DriverPhase.lua); the ones with a totem down line up in screen
-- order, aligned as the group's rows, one row spacing above it. Plain frames
-- of ours, so they move in combat; the group frame's fades reach them.
function AR.TotemCells(grid)
    local out = {}
    for _, cell in ipairs(grid.cells) do
        local d = cell.rec.driver
        if type(d) == "table" and d.totem == true then out[#out + 1] = cell end
    end
    table.sort(out, function(a, b) return a.row < b.row or (a.row == b.row and a.col < b.col) end)
    return out
end

function AR.PlaceTotems(g, gf, grid)
    local PH = NS.DriverPhase
    local t = AR.totems[g.id] or { slots = {}, list = {} }
    AR.totems[g.id] = t
    local axis, align = AR.Pack(g)
    t.gf, t.grid, t.align = gf, grid, (axis == "horizontal") and align or "center"
    local keep, list = {}, {}
    for _, cell in ipairs(AR.TotemCells(grid)) do
        local rec = cell.rec
        local s = t.slots[rec.id]
        if not s then
            s = CreateFrame("Frame", nil, gf)
            t.slots[rec.id] = s
        end
        if s:GetParent() ~= gf then s:SetParent(gf) end
        local w, h = AR.Dims(rec, grid)
        s:SetSize(w, h)
        s:Show()
        keep[rec.id] = true
        list[#list + 1] = { rec = rec, s = s, w = w, h = h }
        if PH then PH.Attach(rec, s) end
    end
    for id, s in pairs(t.slots) do
        if not keep[id] then AR.DropTotem(id, s) end
    end
    t.list = list
    AR.PackTotems(g.id)
end

-- A totem slot let go: its button leaves with it, unless the icon has moved
-- on to a holder of its own.
function AR.DropTotem(id, s)
    local PH = NS.DriverPhase
    local e = PH and PH.entries[id]
    if e and e.holder == s then PH.Detach(id) end
    s:Hide()
end

-- The slots whose totem is down, lined up from the alignment's edge on whole
-- pixels (a centred line on the floored middle, as the rows above).
function AR.PackTotems(gid)
    local t = AR.totems[gid]
    local PH = NS.DriverPhase
    if not (t and t.gf and PH) then return end
    local grid = t.grid
    local up, span = {}, 0
    for _, e in ipairs(t.list) do
        local b = PH.buttons[e.rec.id]
        if b and b:IsShown() then
            up[#up + 1] = e
            span = span + e.w
        end
    end
    if #up == 0 then return end
    span = span + grid.sx * (#up - 1)
    local x
    if t.align == "left" then
        x = grid.pad
    elseif t.align == "right" then
        x = grid.boxW - grid.pad - span
    else
        x = AR.FloorPx((grid.boxW - span) / 2, grid.k)
    end
    for _, e in ipairs(up) do
        e.s:ClearAllPoints()
        e.s:SetPoint("BOTTOMLEFT", t.gf, "TOPLEFT", x, grid.sy)
        x = x + e.w + grid.sx
    end
end

-- Every totem row, after the totem driver's slots change.
function AR.PackAllTotems()
    for gid in pairs(AR.totems) do AR.PackTotems(gid) end
end

function AR.ReleaseTotems(gid)
    local t = AR.totems[gid]
    if not t then return end
    for id, s in pairs(t.slots) do AR.DropTotem(id, s) end
    t.list, t.gf = {}, nil
end

function AR.Release(g)
    local gid = g.id
    AR.placed[gid] = nil
    AR.ReleaseTotems(gid)
    local rt = AR.runtimes[gid]
    if not rt then return end
    for id, p in pairs(rt.pieces) do
        AR.Give(p)
        rt.pieces[id] = nil
    end
    for id, q in pairs(rt.copies) do
        AR.Give(q)
        rt.copies[id] = nil
    end
    for key, L in pairs(rt.lanes or {}) do
        AR.Give(L)
        rt.lanes[key] = nil
    end
    for key, p in pairs(rt.flows or {}) do
        AR.Give(p)
        rt.flows[key] = nil
    end
    AR.runtimes[gid] = nil
    AR.looks[gid] = nil
end

-- Target and focus swaps: re-cap the side gate on the unit's every piece, copy
-- and flow, then rescan. An unknown (secret) answer keeps the caps the last
-- plain one set; false when one was. No unit: both.
function AR.Recap(rescan, unit)
    if not unit then
        local target, focus = AR.Recap(rescan, "target"), AR.Recap(rescan, "focus")
        return target and focus
    end
    local G = NS.DriverAuraGroups
    local asked, known, onHarm, onHelp = false, true, nil, nil
    for _, rt in pairs(AR.runtimes) do
        for _, set in ipairs({ rt.pieces, rt.copies, rt.lanes or {}, rt.flows or {} }) do
            for _, p in pairs(set) do
                if p.unit == unit and p.rec then
                    if not asked then
                        asked, onHarm, onHelp = true, G.FiltersHonored(unit, true), G.FiltersHonored(unit, false)
                    end
                    local honored = onHelp
                    if p.harmful then honored = onHarm end
                    if honored == nil then known = false end
                    if honored ~= nil and p.sent.sig ~= NS.DriverAura.FilterSig(G.ParkMap()) then
                        local cap = (p.exempt or honored) and (p.capOpen or 1) or 0
                        if p.sent.cap ~= cap then
                            p.c:SetAuraGroupMaxFrameCount(AR.KEY, cap)
                            p.sent.cap = cap
                        end
                    end
                    if rescan and p.c:IsShown() and p.c.UpdateAllAuras then p.c:UpdateAllAuras() end
                end
            end
        end
    end
    return known
end

function AR.OnPet(_, unit)
    if unit ~= nil and not (issecretvalue and issecretvalue(unit)) and unit ~= "player" then return end
    for _, rt in pairs(AR.runtimes) do
        for _, set in ipairs({ rt.pieces, rt.copies, rt.lanes or {}, rt.flows or {} }) do
            for _, p in pairs(set) do
                if p.unit == "pet" and p.c:IsShown() and p.c.UpdateAllAuras then p.c:UpdateAllAuras() end
            end
        end
    end
end

-- A party token names someone new after a roster change, and a piece reads
-- only on its own unit's aura events: a party piece whose token now names
-- another character (a secret answer always counts) reads again, the rest
-- not, so a raid's roster bursts cost nothing. With no party piece left it
-- stops listening.
function AR.OnRoster()
    local any = false
    for _, rt in pairs(AR.runtimes) do
        for _, set in ipairs({ rt.pieces, rt.copies, rt.lanes or {}, rt.flows or {} }) do
            for _, p in pairs(set) do
                if p.rec and p.unit:find("^party%d") then
                    any = true
                    local guid = UnitGUID(p.unit)
                    if issecretvalue and issecretvalue(guid) then guid = false else guid = guid or "" end
                    if guid == false or guid ~= p.guid then
                        p.guid = guid
                        if p.c:IsShown() and p.c.UpdateAllAuras then p.c:UpdateAllAuras() end
                    end
                end
            end
        end
    end
    if not any then
        AR.rosterArmed = false
        Events.Off("GROUP_ROSTER_UPDATE", "adar_roster")
    end
end

-- A placed party piece: the roster is heard from the first one on, and who it
-- reads now is noted, so the next change re-reads it only if that moved.
function AR.NoteParty(p)
    if not p.unit:find("^party%d") then return end
    if not AR.rosterArmed then
        AR.rosterArmed = true
        Events.On("GROUP_ROSTER_UPDATE", "adar_roster", AR.OnRoster)
    end
    if p.guid == nil then
        local guid = UnitGUID(p.unit)
        if not (issecretvalue and issecretvalue(guid)) then p.guid = guid or "" end
    end
end

-- Combat end and loading screens: pool pieces still holding a filter park, and
-- a rebuild lands what waited (pieces to make, filters to send, restyles).
function AR.Settle()
    if not InCombatLockdown() then
        for _, pool in ipairs({ AR.pool, AR.spool, AR.lpool }) do
            for _, list in pairs(pool) do
                for _, p in ipairs(list) do AR.Send(p, nil) end
            end
        end
    end
    -- secrecy can lift a beat late: an unknown side gets two more tries, then
    -- waits for a target or focus change
    if not AR.Recap(false) then
        C_Timer.After(0.3, function()
            if not AR.Recap(false) then C_Timer.After(1, function() AR.Recap(false) end) end
        end)
    end
    if not AR.pending then return end
    AR.pending = false
    local E = NS.LayoutEngine
    if E and E.QueueRebuild then E.QueueRebuild() end
end

-- A deleted group, or one let go of without a rebuild (Dynamic off), is
-- released here.
function AR.Sweep()
    for gid in pairs(AR.runtimes) do
        local g = Store.Get(gid)
        if not (g and AR.On(g) and AR.placed[gid]) then AR.Release(g or { id = gid }) end
    end
end

-- The load window's members: every aura icon of the group, loaded here or
-- not. A fresh login (an alt's, or any after a logout) knows no spec or
-- talents yet at ADDON_LOADED, so a load condition would leave out members it
-- cannot judge; a spare parked piece costs nothing, a missing one cannot be
-- made in combat or an instance.
function AR.PreMembers(g)
    local out = {}
    for _, rec in ipairs(Store.IconsOf(g)) do
        if rec.kind == "aura" then out[#out + 1] = rec end
    end
    return out
end

-- Load window: the pool gets a piece for every icon of every Dynamic aura group,
-- plus the copies a centered row needs (a group ordered by Time left: one per
-- flow), the one time creation is legal in combat or an instance.
function AR.PreBuild()
    if not AR.Available() then return end
    local need = { player = 0, target = 0, pet = 0 }
    -- the pieces born in a stage, for the members wearing a Missing look
    local staged = { player = 0, target = 0, pet = 0 }
    -- and the glow lanes, one per glow its row's button cannot draw
    local lanes = { player = 0, target = 0, pet = 0 }
    local DA = NS.DriverAura
    for _, layout in ipairs(Store.Layouts()) do
        for _, g in ipairs((Store.ChildrenOf(layout))) do
            if Store.NeverLoadsHere(g) then
                -- another character's or class's group: nothing to make here
            elseif AR.On(g) and AR.TimeLeft(g) then
                -- Time left: a flow per unit and Cast by, nothing per icon, and
                -- a copy of each when they share a centered line
                local grid, axis, align = AR.Grid(g, AR.PreMembers(g)), AR.Pack(g)
                local flows = AR.FlowList(g, grid, axis)
                local each = (align == "center" and AR.OneLine(grid, axis, flows)) and 2 or 1
                for _, f in ipairs(flows) do
                    need[f.unit] = (need[f.unit] or 0) + each
                end
            elseif AR.On(g) then
                local grid = AR.Grid(g, AR.PreMembers(g))
                local rows = {}
                for _, cell in ipairs(grid.cells) do
                    local units = AR.UnitsOf(cell.rec)
                    local mode = #units == 1 and AR.MissMode(cell.rec) or nil
                    for _, unit in ipairs(units) do
                        for k = 1, (NS.Schema and NS.Schema.AURA_GLOW_SLOTS) or 1 do
                            if DA.RowGlowIDs(cell.rec, k) then lanes[unit] = (lanes[unit] or 0) + 1 end
                        end
                        local t = mode and staged or need
                        t[unit] = (t[unit] or 0) + 1
                        local line = AR.Pack(g) == "vertical" and cell.col or cell.row
                        rows[line] = rows[line] or {}
                        table.insert(rows[line], { unit = unit, mode = mode })
                    end
                end
                if select(2, AR.Pack(g)) == "center" then
                    for _, items in pairs(rows) do
                        if #items > 1 then
                            for _, it in ipairs(items) do
                                -- a "both" element's step is constant: no copy
                                if it.mode ~= "both" then need[it.unit] = (need[it.unit] or 0) + 1 end
                            end
                        end
                    end
                end
            end
        end
    end
    for _, set in ipairs({ { need, AR.pool, false }, { staged, AR.spool, true }, { lanes, AR.lpool, false, true } }) do
        for unit, n in pairs(set[1]) do
            local list = AR.ListOf(set[2], unit)
            while #list < n do
                local p = AR.Make(unit, set[3], set[4])
                if not p then break end
                table.insert(list, p)
            end
        end
    end
end

Events.On("PLAYER_LOGIN", "adar_lw", function() AR.loadWindowOver = true end)
Events.On("PLAYER_REGEN_ENABLED", "adar", AR.Settle)
Events.On("PLAYER_REGEN_DISABLED", "adar_glow", function() AR.OnCombatEdge(true) end)
Events.On("PLAYER_REGEN_ENABLED", "adar_glow", function() AR.OnCombatEdge(false) end)
Events.On("PLAYER_ENTERING_WORLD", "adar", AR.Settle)
Events.On("PLAYER_TARGET_CHANGED", "adar", function() AR.Recap(true, "target") end)
if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid("PLAYER_FOCUS_CHANGED") then
    Events.On("PLAYER_FOCUS_CHANGED", "adar", function() AR.Recap(true, "focus") end)
end
Events.On("UNIT_PET", "adar", AR.OnPet, { "player" })
Events.OnMessage("AD_DIRTY", "adar", function() Events.Coalesce("adar_sweep", AR.Sweep) end)
-- after every visibility pass: the pieces follow their group frame's alpha
Events.OnMessage("AD_VISIBILITY", "adar", function()
    for gid, gf in pairs(AR.placed) do
        local rt, g = AR.runtimes[gid], Store.Get(gid)
        if rt and g then AR.Mirror(g, rt, gf) end
    end
end)

if NS.LayoutEngine and NS.LayoutEngine.RegisterGroupClaim then
    NS.LayoutEngine.RegisterGroupClaim({ claims = AR.Claims, place = AR.Place, release = AR.Release, box = AR.Box })
end
