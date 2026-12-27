-- AD_LayoutQuickEdit: Edit on screen's row of chips and its small editor.
-- Owns the band's chips (one per group, free icon and the bars, their arrows
-- dropping down what is inside) and the editor that opens beside whatever is
-- picked; AD_LayoutOnScreen builds the band and calls in, AD_LayoutEditTools
-- syncs it on every redraw. Every change is one undo step through LOS.Change.
-- An options-time tool: the mode ends in combat, and LOS.Teardown hides all
-- of it on every exit, twice safe.
local ADDON, NS = ...
local Options = NS.Options
local LOS = Options and Options.LayoutOnScreen
if not LOS then return end
local AT, Store = NS.AT, NS.Store
local COL, WHITE = AT.COL, AT.WHITE
local Tr = AT.Tr
local UIK = LOS.UI

local QE = { chips = {}, rows = {}, secs = {}, listRows = {}, boxes = {} }
Options.LayoutQuickEdit = QE
LOS.Quick = QE

-- Sizes are the board's px as UI units, at the band's scale.
local HEAD_H, CHIPS_H = 36, 50
local CHIP_H, CHIP_GAP, CHIP_PAD, CHIP_IN = 32, 6, 14, 10
local GLYPH, GLYPH_GAP, DROP_W = 18, 6, 26
local LIST_W, LIST_ROW, LIST_MAX, LIST_PAD, LIST_DROP = 260, 24, 14, 7, 2
local ED_W, ED_GAP, ED_LIFT, ED_EDGE = 300, 16, 10, 10
local ART, HEAD_PAD, BODY_PAD, SEC_GAP = 40, 10, 10, 8
local SEC_HEAD, ROW_H, ROW_GAP, ROW_PAD = 24, 26, 3, 8
local BTN, BOX_W, CHECK, DD_W, INPUT_W, SWATCH = 24, 46, 18, 130, 160, 20
local FOOT_H, HEAD_GAP = 42, 8
local DIM = 0.5   -- a member that does not load here
-- the board's fill colours
local SWATCHES = {
    { "Blue", { 0.357, 0.616, 0.941, 1 } }, { "Purple", { 0.710, 0.549, 0.949, 1 } },
    { "Gold", { 0.949, 0.757, 0.306, 1 } }, { "Teal", { 0.310, 0.820, 0.773, 1 } },
}

local function Num(v)
    return type(v) == "number" and not (issecretvalue and issecretvalue(v))
end

local function Round(v) return math.floor(v + 0.5) end

local function Tools() return LOS.Tools end

local function Ops() return NS.EditOps end

local function W(fs)
    local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
    return math.ceil(w)
end

-- what the band and the editor show of a record

function QE.Name(id)
    local rec = id ~= nil and Store.Get(id) or nil
    return rec and rec.name or ""
end

function QE.Art(rec)
    local LP = NS.LayoutPreview
    if rec and rec.type == "icon" and LP and LP.IconArt then return LP.IconArt(rec) end
    return nil
end

-- the kind's words and colour, as the sidebar's pills show them
function QE.Kind(rec)
    if rec and rec.type == "layout" then return "Layout", COL.dim end
    local LT = Tools()
    if LT and LT.KindOf and rec then return LT.KindOf(rec.id) end
    return "Element", COL.dim
end

-- the elements the mode draws, by id
function QE.Drawn()
    local LT = Tools()
    return (LT and LT.ctx and LT.ctx.byId) or {}
end

-- a record of this layout that loads here but is not drawn, or does not load
function QE.Away(layout)
    local out, drawn = {}, QE.Drawn()
    for _, rec in ipairs(layout and Store.MembersOf and Store.MembersOf(layout) or {}) do
        if not drawn[rec.id] and Store.IsLoaded and not Store.IsLoaded(rec) then out[#out + 1] = rec end
    end
    return out
end

-- Picks

-- What the editor holds: a drawn element, one icon of a drawn group (the
-- group stays the pick that drags), the layout, or a member not drawn here.
-- A pick waiting on an anchor's target takes the clicked one as its target.
function QE.PickId(id)
    local rec = id ~= nil and Store.Get(id) or nil
    if not (LOS.open and rec) or InCombatLockdown() then return end
    local LT, drawn = Tools(), QE.Drawn()
    if LT and LT.pickFor ~= nil then
        if drawn[id] and LT.PickTarget then LT.PickTarget(id) end
        return
    end
    LOS.PutBack()
    if not LOS.open then return end
    if drawn[id] then
        LOS.SetPicks(id, {})
    elseif rec.groupId and drawn[rec.groupId] then
        LOS.SetPicks(rec.groupId, {})
    else
        LOS.SetPicks(nil, {})
    end
    QE.target, QE.spot = id, nil
    QE.CloseList()
    LOS.Redraw()
end

function QE.PickLayout()
    local LT = Tools()
    if not LOS.open or InCombatLockdown() or (LT and (LT.pickFor ~= nil or LT.drag)) then return end
    LOS.PutBack()
    if not LOS.open then return end
    LOS.SetPicks(nil, {})
    QE.target, QE.spot = LOS.layoutId, nil
    QE.CloseList()
    LOS.Redraw()
end

-- the shown icon of group under the cursor, or nil
function QE.IconUnder(group)
    local F = NS.Factory
    if not (F and F.frames and Store.GroupMembers) then return nil end
    for _, m in ipairs(Store.GroupMembers(group)) do
        local f = F.frames[m.id]
        if f and f:IsVisible() then
            local over = f:IsMouseOver()
            if over == true and not (issecretvalue and issecretvalue(over)) then return m.id end
        end
    end
    return nil
end

-- A press on an element: one icon of a group goes to the editor, else the
-- element. Ctrl or Shift picks several, which the editor shows as a set.
function QE.NotePress(f, button)
    local LT = Tools()
    if button ~= "LeftButton" or not LOS.open or InCombatLockdown() or (LT and (LT.pickFor ~= nil or LT.drag)) then
        return
    end
    if (IsControlKeyDown and IsControlKeyDown()) or IsShiftKeyDown() then return end
    local id = f and f.recId
    local rec = id ~= nil and Store.Get(id) or nil
    if not rec then return end
    local want = (rec.type == "group" and QE.IconUnder(rec)) or id
    if want ~= QE.target then QE.target, QE.spot = want, nil end
end

-- the editor's record after the picks moved, nil for none
function QE.Settle()
    local picks = LOS.Picked()
    local t = QE.target
    local rec = t ~= nil and Store.Get(t) or nil
    if #picks > 1 then return nil end
    if #picks == 1 then
        local p = picks[1]
        if rec and (t == p or rec.groupId == p) then return t end
        return p
    end
    if not rec then return nil end
    if t == LOS.layoutId then return t end
    local drawn = QE.Drawn()
    local lay = Store.LayoutOf and Store.LayoutOf(rec)
    if lay and lay.id == LOS.layoutId and not drawn[t] and not (rec.groupId and drawn[rec.groupId]) then return t end
    return nil
end

function QE.Escape()
    if QE.target ~= nil then
        QE.target, QE.spot = nil, nil
        LOS.Redraw()
        return true
    end
    return false
end

-- the header's words while the band is folded
function QE.EditingName()
    local t = QE.Settle()
    if t ~= nil then return QE.Name(t) end
    local lay = LOS.Layout()
    return lay and lay.name or nil
end

-- Widgets

local function Text(parent, size, col, words)
    local fs = UIK.Text(parent, size, col)
    if words then fs:SetText(Tr(words)) end
    return fs
end

local function Skinned(parent, bg, edge)
    local f = CreateFrame("Frame", nil, parent)
    AT.Skin(f, bg, edge)
    return f
end

local function Button(parent, words, onClick)
    local b = UIK.Button(parent, words, BTN, 13, onClick)
    return b
end

-- a group's mark: three filled squares and an open one, in its kind's colour
local function GroupGlyph(parent)
    local g = CreateFrame("Frame", nil, parent)
    g:SetSize(16, 16)
    g.parts = {}
    local function put(x, y, w, h)
        local t = g:CreateTexture(nil, "ARTWORK")
        t:SetTexture(WHITE)
        t:SetPoint("TOPLEFT", g, "TOPLEFT", x, -y)
        t:SetSize(w, h)
        g.parts[#g.parts + 1] = t
    end
    put(1, 1, 6, 6)
    put(9, 1, 6, 6)
    put(1, 9, 6, 6)
    put(9, 9, 6, 1)
    put(9, 14, 6, 1)
    put(9, 10, 1, 4)
    put(14, 10, 1, 4)
    function g:SetColor(c)
        for _, t in ipairs(self.parts) do t:SetVertexColor(c[1], c[2], c[3], 1) end
    end
    return g
end

-- a bar's mark: a dark bar with a black edge, part filled
local function BarGlyph(parent, w, h, fillW)
    local b = Skinned(parent, COL.btn, { 0, 0, 0 })
    b:SetSize(w, h)
    b.fill = b:CreateTexture(nil, "ARTWORK")
    b.fill:SetTexture(WHITE)
    b.fill:SetPoint("TOPLEFT", 1, -1)
    b.fill:SetSize(fillW, h - 2)
    function b:SetColor(c) self.fill:SetVertexColor(c[1], c[2], c[3], 1) end
    b:SetColor(COL.arc)
    return b
end

-- a picture with a black edge, or a letter in a box when there is none
local function Pic(parent, size)
    local p = Skinned(parent, COL.btn, { 0, 0, 0 })
    p:SetSize(size, size)
    p.tex = p:CreateTexture(nil, "ARTWORK")
    p.tex:SetPoint("TOPLEFT", 1, -1)
    p.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    p.fs = Text(p, size >= 30 and 18 or 10, COL.dim)
    p.fs:SetPoint("CENTER")
    function p:Show2(art, letter, alpha)
        if art then
            self.tex:SetTexture(art)
            self.tex:Show()
            self.fs:SetText("")
            self:SetBackdropBorderColor(0, 0, 0, 1)
        else
            self.tex:Hide()
            self.fs:SetText(letter or "")
            self:SetBackdropBorderColor(COL.line2[1], COL.line2[2], COL.line2[3], 1)
        end
        self:SetAlpha(alpha or 1)
    end
    return p
end

-- The chips

function QE.BuildChips(tb)
    local row = CreateFrame("Frame", nil, tb)
    row:SetPoint("TOPLEFT", tb, "TOPLEFT", 0, -HEAD_H)
    row:SetPoint("TOPRIGHT", tb, "TOPRIGHT", 0, -HEAD_H)
    row:SetHeight(CHIPS_H)
    tb.chipRow = row
    QE.row = row
end

-- A chip: its own edge round a pick button (the mark and the name) and,
-- when it holds others, an arrow behind a rule that drops them down.
function QE.Chip(i)
    local c = QE.chips[i]
    if c then return c end
    c = Skinned(QE.row, COL.box, COL.line2)
    c:SetHeight(CHIP_H)
    c.pick = CreateFrame("Button", nil, c)
    c.pick:SetPoint("TOPLEFT", 1, -1)
    c.pick:SetPoint("BOTTOMLEFT", 1, 1)
    c.pick:SetScript("OnClick", function(self) QE.ChipClick(self:GetParent()) end)
    c.pick:SetScript("OnEnter", function(self) QE.SetHot(self:GetParent().def.hot) end)
    c.pick:SetScript("OnLeave", function() QE.SetHot(nil) end)
    c.group = GroupGlyph(c.pick)
    c.bar = BarGlyph(c.pick, GLYPH, 8, 11)
    c.art = Pic(c.pick, GLYPH)
    c.fs = Text(c.pick, 14, COL.ink)
    c.drop = CreateFrame("Button", nil, c)
    c.drop:SetPoint("TOPRIGHT", -1, -1)
    c.drop:SetPoint("BOTTOMRIGHT", -1, 1)
    c.drop:SetWidth(DROP_W)
    c.drop.rule = c.drop:CreateTexture(nil, "ARTWORK")
    c.drop.rule:SetColorTexture(COL.line2[1], COL.line2[2], COL.line2[3], 1)
    c.drop.rule:SetPoint("TOPLEFT")
    c.drop.rule:SetPoint("BOTTOMLEFT")
    c.drop.chev = AT.MakeChevron(c.drop)
    c.drop.chev:SetPoint("CENTER", 1, 0)
    c.drop:SetScript("OnClick", function(self) QE.ToggleList(self:GetParent().def.drop) end)
    if AT.Tooltip then AT.Tooltip(c.drop, "Show what is inside") end
    QE.chips[i] = c
    return c
end

-- one chip per drawn group, then each drawn free icon, the bars, and the
-- members that do not load here; nothing for an empty kind
function QE.ChipDefs(layout)
    local drawn, groups, icons, bars, defs = QE.Drawn(), {}, {}, {}, {}
    for _, rec in ipairs(Store.MembersOf and Store.MembersOf(layout) or {}) do
        if drawn[rec.id] then
            if rec.type == "group" then
                groups[#groups + 1] = rec
            elseif rec.type == "icon" then
                icons[#icons + 1] = rec
            elseif rec.type == "bar" then
                bars[#bars + 1] = rec
            end
        end
    end
    for _, g in ipairs(groups) do
        defs[#defs + 1] = { id = g.id, text = g.name or "", kind = "group", drop = g.id, hot = g.id, recs = { g } }
    end
    for _, r in ipairs(icons) do
        defs[#defs + 1] = { id = r.id, text = r.name or "", kind = "icon", art = QE.Art(r), hot = r.id, recs = { r } }
    end
    if #bars > 0 then
        defs[#defs + 1] = { id = "bars", text = Tr("Bars (%d)"):format(#bars), kind = "bars", drop = "bars", recs = bars }
    end
    local away = QE.Away(layout)
    if #away > 0 then
        defs[#defs + 1] = { id = "away", text = Tr("+%d not loaded here"):format(#away), drop = "away", faint = true,
            recs = away }
    end
    return defs
end

function QE.ChipClick(c)
    local d = c.def
    if not d then return end
    if type(d.id) == "number" then return QE.PickId(d.id) end
    QE.ToggleList(d.drop)
end

-- the chip lit for what the editor holds or the mode has picked
function QE.ChipOn(d, t)
    local rec = t ~= nil and Store.Get(t) or nil
    if type(d.id) == "number" then
        return LOS.IsPicked(d.id) or t == d.id or (rec ~= nil and rec.groupId == d.id)
    end
    if d.id == "bars" then
        for _, r in ipairs(d.recs) do
            if LOS.IsPicked(r.id) or t == r.id then return true end
        end
    end
    return false
end

function QE.ChipWidth(c, d)
    c.fs:SetText(d.text)
    local w = 2 + 2 * CHIP_IN + W(c.fs)
    if d.kind then w = w + GLYPH + GLYPH_GAP end
    if d.drop then w = w + DROP_W end
    return w
end

-- Left to right from the row's padding, on its middle; what will not fit
-- goes into a "+N more" chip before the not-loaded one.
function QE.SyncChips(layout, open)
    local row = QE.row
    if not row then return end
    row:SetShown(open)
    if not open then
        QE.CloseList()
        return
    end
    local defs = QE.ChipDefs(layout)
    local tb = LOS.toolbar
    local room = (tb:GetWidth() or 0) - 2 * CHIP_PAD
    local away
    if defs[#defs] and defs[#defs].id == "away" then away = table.remove(defs) end
    local probe = QE.Chip(1)
    local widths, total = {}, 0
    for i, d in ipairs(defs) do
        widths[i] = QE.ChipWidth(probe, d)
        total = total + widths[i] + (i > 1 and CHIP_GAP or 0)
    end
    local awayW = away and (QE.ChipWidth(probe, away) + CHIP_GAP) or 0
    local shown = defs
    if total + awayW > room then
        local more, keep, x = { id = "more", drop = "more", recs = {} }, {}, 0
        for i = #defs, 1, -1 do
            more.text = Tr("+%d more"):format(#defs - i + 1)
            local moreW = QE.ChipWidth(probe, more) + CHIP_GAP
            x = 0
            for k = 1, i - 1 do x = x + widths[k] + (k > 1 and CHIP_GAP or 0) end
            if x + moreW + awayW <= room or i == 1 then
                for k = 1, i - 1 do keep[#keep + 1] = defs[k] end
                for k = i, #defs do
                    for _, r in ipairs(defs[k].recs) do more.recs[#more.recs + 1] = r end
                end
                break
            end
        end
        keep[#keep + 1] = more
        shown = keep
    end
    if away then shown[#shown + 1] = away end
    QE.listDefs = {}
    local t, x = QE.Settle(), CHIP_PAD
    for i, d in ipairs(shown) do
        local c = QE.Chip(i)
        c.def = d
        QE.listDefs[d.drop or d.id] = d
        local w = QE.ChipWidth(c, d)
        local on = QE.ChipOn(d, t)
        local edge = on and COL.arc or COL.line2
        local fill = on and COL.sel or COL.box
        c:SetBackdropColor(fill[1], fill[2], fill[3], 1)
        c:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
        local ink = d.faint and COL.faint or COL.ink
        c.fs:SetTextColor(ink[1], ink[2], ink[3])
        c.group:SetShown(d.kind == "group")
        c.bar:SetShown(d.kind == "bars")
        c.art:SetShown(d.kind == "icon")
        local gx = CHIP_IN
        for _, g in ipairs({ c.group, c.bar, c.art }) do
            g:ClearAllPoints()
            g:SetPoint("LEFT", c.pick, "LEFT", gx + math.floor((GLYPH - g:GetWidth()) / 2), 0)
        end
        if d.kind == "group" then
            local _, kc = QE.Kind(d.recs[1])
            c.group:SetColor(kc)
        elseif d.kind == "icon" then
            c.art:Show2(d.art, (d.text or ""):sub(1, 1))
        end
        c.fs:ClearAllPoints()
        c.fs:SetPoint("LEFT", c.pick, "LEFT", gx + (d.kind and (GLYPH + GLYPH_GAP) or 0), 0)
        c.pick:SetWidth(w - 2 - (d.drop and DROP_W or 0))
        c.drop:SetShown(d.drop ~= nil)
        c.drop.rule:SetWidth((AT.Hairline or AT.Px)(c))
        c.drop.chev:SetDir((QE.dd ~= nil and QE.dd == d.drop) and "up" or "down")
        c.drop.chev:SetColor(COL.dim)
        c:SetWidth(w)
        c:ClearAllPoints()
        c:SetPoint("LEFT", row, "TOPLEFT", x, -CHIPS_H / 2)
        c.at = x
        c:Show()
        x = x + w + CHIP_GAP
    end
    for i = #shown + 1, #QE.chips do QE.chips[i]:Hide() end
    if QE.dd ~= nil then
        if QE.listDefs[QE.dd] then QE.LayList() else QE.CloseList() end
    end
end

-- The drop-down: what a chip holds, a row each, the editor's own first
-- lit; a member that does not load here is dimmed. A click edits it.

function QE.ToggleList(key)
    if QE.dd ~= nil and QE.dd == key then return QE.CloseList() end
    AT.CloseDropdown()
    QE.dd = key
    LOS.Redraw()
end

function QE.CloseList()
    local open = QE.dd ~= nil
    QE.dd = nil
    if QE.list then QE.list:Hide() end
    if AT.openDropdown and AT.openDropdown == QE.list then AT.openDropdown = nil end
    return open
end

-- the rows a chip's list holds: a group's members, loaded first
function QE.ListRecs(key)
    local d = QE.listDefs and QE.listDefs[key]
    if not d then return {} end
    if d.kind ~= "group" then return d.recs end
    local on, off = {}, {}
    for _, m in ipairs(Store.GroupMembers and Store.GroupMembers(d.recs[1]) or {}) do
        if Store.IsLoaded and not Store.IsLoaded(m) then off[#off + 1] = m else on[#on + 1] = m end
    end
    for _, m in ipairs(off) do on[#on + 1] = m end
    return on
end

function QE.ListRow(i)
    local r = QE.listRows[i]
    if r then return r end
    r = CreateFrame("Button", nil, QE.list)
    r:SetHeight(LIST_ROW)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetTexture(WHITE)
    r.edge = r:CreateTexture(nil, "ARTWORK")
    r.edge:SetTexture(WHITE)
    r.edge:SetPoint("TOPLEFT")
    r.edge:SetPoint("BOTTOMLEFT")
    r.edge:SetWidth(2)
    r.pic = Pic(r, 16)
    r.pic:SetPoint("LEFT", 14, 0)
    r.group = GroupGlyph(r)
    r.group:SetPoint("LEFT", 14, 0)
    r.bar = BarGlyph(r, 16, 8, 10)
    r.bar:SetPoint("LEFT", 14, 0)
    r.fs = Text(r, 14, COL.word)
    r.fs:SetPoint("LEFT", 35, 0)
    r.fs:SetPoint("RIGHT", -4, 0)
    r.fs:SetJustifyH("LEFT")
    if r.fs.SetWordWrap then r.fs:SetWordWrap(false) end
    r:SetScript("OnClick", function(self) if self.recId then QE.PickId(self.recId) end end)
    r:SetScript("OnEnter", function(self)
        self.hot = true
        QE.PaintRow(self)
        local rec = Store.Get(self.recId)
        QE.SetHot(rec and (rec.groupId or rec.id))
    end)
    r:SetScript("OnLeave", function(self)
        self.hot = nil
        QE.PaintRow(self)
        QE.SetHot(nil)
    end)
    QE.listRows[i] = r
    return r
end

function QE.PaintRow(r)
    local on = r.recId ~= nil and r.recId == QE.Settle()
    local c = on and COL.sel or (r.hot and COL.btn) or nil
    if c then r.bg:SetVertexColor(c[1], c[2], c[3], 1) else r.bg:SetVertexColor(0, 0, 0, 0) end
    r.edge:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], on and 1 or 0)
end

function QE.LayList()
    local tb, key = LOS.toolbar, QE.dd
    local recs = QE.ListRecs(key)
    local list = QE.list
    if not list then
        list = Skinned(tb, COL.bg, COL.line2)
        list:SetFrameLevel(tb:GetFrameLevel() + 30)
        list:EnableMouse(true)
        list:EnableMouseWheel(true)
        list:SetClampedToScreen(true)
        list:SetScript("OnMouseWheel", function(_, d)
            QE.off = math.max(0, math.min(QE.offMax or 0, (QE.off or 0) - d * 3))
            QE.LayList()
        end)
        QE.listBar = AT.ListBar(list, function()
            return QE.off or 0, QE.offMax or 0, LIST_MAX, LIST_ROW
        end, function(n)
            QE.off = math.max(0, math.min(QE.offMax or 0, n))
            QE.LayList()
        end)
        -- another pullout opening closes this one
        list:SetScript("OnHide", function()
            if QE.dd ~= nil and LOS.open then
                QE.dd = nil
                LOS.Redraw()
            end
        end)
        QE.list = list
    end
    if QE.listKey ~= key then QE.listKey, QE.off = key, 0 end
    local vis = math.min(#recs, LIST_MAX)
    QE.offMax = math.max(0, #recs - vis)
    QE.off = math.min(QE.off or 0, QE.offMax)
    local d = QE.listDefs[key]
    local at = 0
    for _, c in ipairs(QE.chips) do
        if c:IsShown() and c.def == d then at = c.at or 0 end
    end
    local maxX = (tb:GetWidth() or 0) - LIST_W - 10
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", tb, "TOPLEFT", math.max(0, math.min(at, maxX)), -(HEAD_H + CHIPS_H + LIST_DROP))
    list:SetSize(LIST_W, vis * LIST_ROW + 2 * LIST_PAD)
    for i = 1, vis do
        local rec = recs[i + QE.off]
        local r = QE.ListRow(i)
        r.recId = rec.id
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", list, "TOPLEFT", 1, -(LIST_PAD + (i - 1) * LIST_ROW))
        r:SetPoint("TOPRIGHT", list, "TOPRIGHT", -1, -(LIST_PAD + (i - 1) * LIST_ROW))
        local off = Store.IsLoaded ~= nil and not Store.IsLoaded(rec)
        local a = off and DIM or 1
        r.group:SetShown(rec.type == "group")
        r.bar:SetShown(rec.type == "bar")
        r.pic:SetShown(rec.type ~= "group" and rec.type ~= "bar")
        local _, kc = QE.Kind(rec)
        if rec.type == "group" then r.group:SetColor(kc) r.group:SetAlpha(a)
        elseif rec.type == "bar" then r.bar:SetColor(kc) r.bar:SetAlpha(a)
        else r.pic:Show2(QE.Art(rec), (rec.name or ""):sub(1, 1), a) end
        r.fs:SetPoint("RIGHT", (QE.offMax > 0) and -(AT.ScrollW + 6) or -4, 0)
        r.fs:SetText(rec.name or "")
        local ink = off and COL.faint or COL.word
        r.fs:SetTextColor(ink[1], ink[2], ink[3])
        QE.PaintRow(r)
        r:Show()
    end
    for i = vis + 1, #QE.listRows do QE.listRows[i]:Hide() end
    QE.listBar.Paint()
    AT.SnapWindow(list)
    list:Show()
    if AT.openDropdown ~= list then
        AT.CloseDropdown()
        AT.openDropdown = list
    end
end

-- A dashed outline on the element a chip or a list row stands for.
function QE.SetHot(id)
    QE.hotId = id
    local hot = QE.hot
    local f
    for _, e in ipairs(id ~= nil and LOS.pool or {}) do
        if e:IsShown() and e.recId == id then f = e end
    end
    if not (f and f.px and LOS.root) then
        if hot then hot:Hide() end
        return
    end
    if not hot then
        hot = CreateFrame("Frame", nil, LOS.root)
        QE.hot = hot
    end
    hot:ClearAllPoints()
    hot:SetAllPoints(f)
    hot:SetFrameLevel(f:GetFrameLevel() + 2)
    UIK.Dashes(hot, f.px[3], f.px[4], AT.Px(LOS.root), COL.arc, 2)
    hot:Show()
end

-- The small editor

local function Section(i)
    local s = QE.secs[i]
    if s then return s end
    s = Skinned(QE.ed, COL.bg, COL.line)
    s.head = Skinned(s, COL.head, COL.line)
    s.head:SetPoint("TOPLEFT", 0, 0)
    s.head:SetPoint("TOPRIGHT", 0, 0)
    s.head:SetHeight(SEC_HEAD)
    s.title = Text(s.head, 13, COL.dim)
    s.title:SetPoint("LEFT", 8, 0)
    QE.secs[i] = s
    return s
end

-- A held - or +: one undo step for the whole hold, the editor staying under
-- the mouse while the item grows beside it.
local function Hold(r, b, dir)
    AT.HoldRepeat(b, function(n) if r.step then r.step(dir * n) end end, {
        top = function() return r.top end,
        begin = function()
            QE.holding = true
            LOS.Begin("hold")
        end,
        done = function(gone)
            QE.holding = nil
            LOS.End("hold")
            if not gone then LOS.Redraw() end
        end,
    })
end

-- One row per key, built on first use and kept; Lay puts each in its
-- section. Every kind of row: a label on the left, its control on the right.
local function Row(key, kind)
    local r = QE.rows[key]
    if r then return r end
    r = CreateFrame("Frame", nil, QE.ed)
    r.kind = kind
    r.label = Text(r, 14, COL.ink)
    r.label:SetPoint("LEFT", 0, 0)
    if kind == "step" then
        r.plus = UIK.Square(r, "+")
        Hold(r, r.plus, 1)
        r.plus:SetSize(BTN, BTN)
        r.plus:SetPoint("RIGHT", 0, 0)
        r.box = Skinned(r, COL.well, COL.line2)
        r.box:SetSize(BOX_W, BTN)
        r.box:SetPoint("RIGHT", r.plus, "LEFT", -6, 0)
        r.box.fs = Text(r.box, 14, COL.ink)
        r.box.fs:SetPoint("CENTER")
        r.minus = UIK.Square(r, "-")
        Hold(r, r.minus, -1)
        r.minus:SetSize(BTN, BTN)
        r.minus:SetPoint("RIGHT", r.box, "LEFT", -6, 0)
    elseif kind == "check" then
        r.check = AT.MakeCheckbox(r)
        r.check:SetSize(CHECK, CHECK)
        r.check:SetPoint("RIGHT", 0, 0)
        r.check:SetScript("OnClick", function() if r.flip then r.flip() end end)
        r.check:SetScript("OnEnter", function(self) self:SetHover(true) end)
        r.check:SetScript("OnLeave", function(self) self:SetHover(false) end)
    elseif kind == "dd" then
        r.dd = AT.MakeDropdown(QE.ed, r, DD_W, function() return r.items and r.items() or {} end,
            function() return r.get and r.get() end, function(v) if r.set then r.set(v) end end)
        r.dd:SetHeight(BTN)
        r.dd:SetPoint("RIGHT", 0, 0)
    elseif kind == "input" then
        r.box = Skinned(r, COL.well, COL.line2)
        r.box:SetSize(INPUT_W, BTN)
        r.box:SetPoint("RIGHT", 0, 0)
        r.box.fs = Text(r.box, 14, COL.ink)
        r.box.fs:SetPoint("LEFT", 6, 0)
        r.box.fs:SetPoint("RIGHT", -6, 0)
        r.box.fs:SetJustifyH("LEFT")
        if r.box.fs.SetWordWrap then r.box.fs:SetWordWrap(false) end
    elseif kind == "swatch" then
        r.sw = {}
        for i = #SWATCHES, 1, -1 do
            local s = CreateFrame("Button", nil, r)
            s:SetSize(SWATCH, SWATCH)
            s.ring = s:CreateTexture(nil, "BACKGROUND")
            s.ring:SetAllPoints()
            s.ring:SetTexture(WHITE)
            s.fill = s:CreateTexture(nil, "ARTWORK")
            s.fill:SetTexture(WHITE)
            s.fill:SetPoint("TOPLEFT", 2, -2)
            s.fill:SetPoint("BOTTOMRIGHT", -2, 2)
            local c = SWATCHES[i][2]
            s.fill:SetVertexColor(c[1], c[2], c[3], 1)
            s.col = c
            s:SetScript("OnClick", function(self) if r.pick then r.pick(self.col) end end)
            if AT.Tooltip then AT.Tooltip(s, SWATCHES[i][1]) end
            if i == #SWATCHES then s:SetPoint("RIGHT", 0, 0) else s:SetPoint("RIGHT", r.sw[i + 1], "LEFT", -6, 0) end
            r.sw[i] = s
        end
    elseif kind == "pos" then
        -- X then Y, each - value + as a size step is
        local prev
        for _, axis in ipairs({ "x", "y" }) do
            local a = {}
            a.l = Text(r, 14, COL.faint, axis == "x" and "X" or "Y")
            if prev then a.l:SetPoint("LEFT", prev, "RIGHT", 12, 0) else a.l:SetPoint("LEFT", 0, 0) end
            a.minus = UIK.Square(r, "-")
            Hold(a, a.minus, -1)
            a.minus:SetSize(BTN, BTN)
            a.minus:SetPoint("LEFT", a.l, "RIGHT", 6, 0)
            a.box = Skinned(r, COL.well, COL.line2)
            a.box:SetSize(BOX_W, BTN)
            a.box:SetPoint("LEFT", a.minus, "RIGHT", 6, 0)
            a.box.fs = Text(a.box, 14, COL.ink)
            a.box.fs:SetPoint("CENTER")
            a.plus = UIK.Square(r, "+")
            Hold(a, a.plus, 1)
            a.plus:SetSize(BTN, BTN)
            a.plus:SetPoint("LEFT", a.box, "RIGHT", 6, 0)
            r[axis] = a
            prev = a.plus
        end
    elseif kind == "laypos" then
        r.xL = Text(r, 14, COL.faint, "X")
        r.xL:SetPoint("LEFT", 0, 0)
        r.x = LOS.NumBox(r, "x")
        r.x:SetSize(BOX_W, BTN)
        r.x:SetPoint("LEFT", r.xL, "RIGHT", 6, 0)
        r.yL = Text(r, 14, COL.faint, "Y")
        r.yL:SetPoint("LEFT", r.x, "RIGHT", 8, 0)
        r.y = LOS.NumBox(r, "y")
        r.y:SetSize(BOX_W, BTN)
        r.y:SetPoint("LEFT", r.yL, "RIGHT", 6, 0)
        QE.boxes[#QE.boxes + 1] = r.x
        QE.boxes[#QE.boxes + 1] = r.y
    elseif kind == "words" then
        r.label:SetFont(AT.FONT, 13, "")
        r.label:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        r.label:ClearAllPoints()
        r.label:SetPoint("TOPLEFT", 0, -4)
        r.label:SetJustifyH("LEFT")
        if r.label.SetWordWrap then r.label:SetWordWrap(true) end
    elseif kind == "buttons" then
        r.btns = {}
    end
    QE.rows[key] = r
    return r
end

-- a buttons row's button for words, built once per row and words
local function RowButton(r, words, onClick)
    for _, b in ipairs(r.btns) do
        if b.words == words then
            b.onClick = onClick
            return b
        end
    end
    local b = Button(r, words, function(self) if self.onClick then self.onClick() end end)
    b.words, b.onClick = words, onClick
    r.btns[#r.btns + 1] = b
    return b
end

-- Values and writes

-- a schema field this record's editor draws: its family's, for its kind,
-- its gates and deps holding; the def, or nil
function QE.Field(rec, section, field)
    local Schema = NS.Schema
    local fam = Store.FamilyOf and Store.FamilyOf(rec)
    local sec = fam and Schema and Schema[fam] and Schema[fam][section]
    local def = sec and sec.fields and sec.fields[field]
    if not def or def.hidden then return nil end
    if Options.FieldShows and not Options.FieldShows(rec, fam, section, def) then return nil end
    local dep = def.dep
    if dep and Options.DepOK then
        if dep.field then
            if not Options.DepOK(rec, fam, section, dep) then return nil end
        else
            for _, d in ipairs(dep) do
                if not Options.DepOK(rec, fam, section, d) then return nil end
            end
        end
    end
    return def
end

function QE.Get(rec, section, field)
    return Store.Resolve(rec, section, field)
end

-- One write as the panel's rows make it, held in the field's range, as one
-- undo step; the engine's rebuild redraws the mode.
function QE.Write(rec, section, field, v)
    local def = QE.Field(rec, section, field)
    if not def or InCombatLockdown() then return end
    if type(v) == "number" and (def.t == "int" or def.t == "num") then
        if def.min then v = math.max(def.min, v) end
        if def.max then v = math.min(def.max, v) end
        if def.t == "int" then v = Round(v) end
    end
    LOS.Change(function()
        Store.SetOverride(rec, section, field, v)
        if def.onSet then def.onSet(rec, v) end
    end)
    LOS.Redraw()
end

-- An element's size one setting at a time, its top left fixed (as the
-- handles size it); one not drawn here writes its setting.
function QE.Size(rec, what, delta)
    local LT, EO = Tools(), Ops()
    if InCombatLockdown() then return end
    local s = LT and LT.SizeOf and QE.Drawn()[rec.id] and LT.SizeOf(rec.id)
    if s and EO then
        local u = LT.Units(rec.id)
        if not (u and u > 0) then u = 1 end
        if what == "icon" and s.icon and EO.SetGroupIcon then
            LOS.Change(EO.SetGroupIcon, rec.id, math.max(u, s.icon + delta * u), "TOPLEFT")
        elseif what ~= "icon" and s.w and EO.Resize then
            local w, h = s.w, s.h
            if what == "w" then w = math.max(u, w + delta * u) else h = math.max(u, h + delta * u) end
            LOS.Change(EO.Resize, rec.id, w, h, "TOPLEFT")
        end
        return LOS.Redraw()
    end
    if what == "icon" then
        QE.Write(rec, "arrangement", "iconWidth", (tonumber(QE.Get(rec, "arrangement", "iconWidth")) or 36) + delta)
    else
        local f = (what == "w") and "width" or "height"
        QE.Write(rec, "size", f, (tonumber(QE.Get(rec, "size", f)) or 0) + delta)
    end
end

-- the size a stepper shows, in the panel's settings
function QE.SizeShown(rec, what)
    local LT = Tools()
    local s = LT and LT.SizeOf and QE.Drawn()[rec.id] and LT.SizeOf(rec.id)
    if s then
        local _, show = LT.Units(rec.id)
        if not (show and show > 0) then show = 1 end
        if what == "icon" then return s.icon and Round(s.icon / show) end
        return Round(((what == "w") and s.w or s.h) / show)
    end
    if what == "icon" then return tonumber(QE.Get(rec, "arrangement", "iconWidth")) end
    return tonumber(QE.Get(rec, "size", (what == "w") and "width" or "height"))
end

function QE.SetLock(rec, on)
    if not rec or InCombatLockdown() or not Store.SetLocked then return end
    Store.SetLocked(rec, on)
    LOS.Redraw()
end

-- the spell, aura or item an icon reads, as words and its number
function QE.Tracks(rec)
    local d = rec.driver or {}
    if d.itemID then return "Item", d.itemID end
    if rec.kind == "aura" or rec.kind == "groupbuff" then
        local ids = Store.TrackedAuraIDs and Store.TrackedAuraIDs(d)
        return "Aura", ids and ids[1]
    end
    return "Spell", Store.RecordSpellID and Store.RecordSpellID(d)
end

-- Show as one pick: a cooldown icon's ready and cooldown opacities (both
-- full, one of them), an aura icon's Show while missing.
function QE.ShowPick(rec)
    if QE.Field(rec, "states", "readyAlpha") and QE.Field(rec, "states", "cooldownAlpha") then
        local function get()
            local r, c = tonumber(QE.Get(rec, "states", "readyAlpha")), tonumber(QE.Get(rec, "states", "cooldownAlpha"))
            if r == 1 and c == 1 then return "always" end
            if r == 1 and c == 0 then return "ready" end
            if r == 0 and c == 1 then return "cooldown" end
            return "own"
        end
        local function items()
            local out = { { value = "always", text = Tr("Always") }, { value = "ready", text = Tr("When ready") },
                { value = "cooldown", text = Tr("On cooldown") } }
            if get() == "own" then out[#out + 1] = { value = "own", text = Tr("Your own") } end
            return out
        end
        local function set(v)
            if v == "own" or InCombatLockdown() then return end
            local r = (v == "always" or v == "ready") and 1 or 0
            local c = (v == "always" or v == "cooldown") and 1 or 0
            LOS.Change(function()
                Store.SetOverride(rec, "states", "readyAlpha", r)
                Store.SetOverride(rec, "states", "cooldownAlpha", c)
            end)
            LOS.Redraw()
        end
        return get, set, items
    end
    if QE.Field(rec, "auraMissing", "showWhileMissing") then
        local function get() return QE.Get(rec, "auraMissing", "showWhileMissing") == true and "always" or "active" end
        local function items()
            return { { value = "active", text = Tr("While active") }, { value = "always", text = Tr("Always") } }
        end
        local function set(v) QE.Write(rec, "auraMissing", "showWhileMissing", v == "always") end
        return get, set, items
    end
    return nil
end

-- The rows. Each spec: key, kind, label and its callbacks; a section with
-- no rows drops out.

-- top: a held button's steps a second at most
local function Step(key, label, value, fn, top)
    return { key = key, kind = "step", label = label, value = value, step = fn, top = top }
end

local function Check(key, label, on, fn)
    return { key = key, kind = "check", label = label, on = on, flip = fn }
end

local function FieldCheck(rec, key, label, section, field)
    if not QE.Field(rec, section, field) then return nil end
    local on = QE.Get(rec, section, field) == true
    return Check(key, label, on, function() QE.Write(rec, section, field, not on) end)
end

local function FieldStep(rec, key, label, section, field, by)
    local def = QE.Field(rec, section, field)
    if not def then return nil end
    local v = tonumber(QE.Get(rec, section, field)) or 0
    local top = def.min and def.max and AT.HoldTop((def.max - def.min) / by) or nil
    return Step(key, label, v, function(d) QE.Write(rec, section, field, v + d * by) end, top)
end

local function Words(key, text)
    return { key = key, kind = "words", text = text }
end

local function Add(list, row)
    if row then list[#list + 1] = row end
end

-- Where an element sits: X and Y with Anchor to...; anchored, its target,
-- side and line-up, and Free it; a group's pinned frames. Not drawn here,
-- or inside a group, it says so.
function QE.PlaceRows(rec, rows)
    local LT, EO, drawn, id = Tools(), Ops(), QE.Drawn(), rec.id
    if rec.groupId and drawn[rec.groupId] then
        return Add(rows, Words("sitsIn", Tr("Sits in %s. Move the group to move it."):format(QE.Name(rec.groupId))))
    end
    if not drawn[id] or not LT then
        return Add(rows, Words("away", Tr("Not loaded here, so it is not on screen.")))
    end
    local info = LT.AnchorInfo(id)
    local u = Store.UI()
    local from = "From the center point"
    if info then
        from = "From its anchor"
    elseif u and u.posFrom == "screen" then
        from = "From the middle of your screen"
    end
    Add(rows, Words("from", Tr(from)))
    local mx, my = LT.Measure(id)
    -- each - and + moves it as the arrow keys do, one step a press
    rows[#rows + 1] = { key = "pos", kind = "pos", x = mx and tostring(Round(mx)) or "", y = my and tostring(Round(my)) or "",
        stepX = function(d) QE.Nudge(rec, d, 0) end, stepY = function(d) QE.Nudge(rec, 0, d) end }
    local btns = {}
    if info and info.to ~= "other" then
        local side, align = LT.SideOf(info.src, info.dst)
        local word = (info.to == "point") and Tr("the center point") or (info.name or LT.Name(info.to))
        if side then
            Add(rows, Words("target", Tr("Anchored to %s."):format(word)))
            rows[#rows + 1] = { key = "side", kind = "dd", label = Tr("Side"), get = function() return side end,
                set = function(v) LT.Sit(v, nil) end,
                items = function()
                    local out = {}
                    for _, s in ipairs(LT.SIDE_ORDER) do out[#out + 1] = { value = s, text = Tr(LT.SIDE_WORD[s]) } end
                    return out
                end }
            if side ~= "ontop" then
                rows[#rows + 1] = { key = "line", kind = "dd", label = Tr("Lined up by"), get = function() return align end,
                    set = function(v) LT.Sit(nil, v) end,
                    items = function()
                        local out = {}
                        for _, a in ipairs(LT.LineUps(side)) do out[#out + 1] = { value = a, text = Tr(LT.LINE_LABEL[a]) } end
                        return out
                    end }
            end
        else
            Add(rows, Words("target", Tr("Anchored to %s by its own points (Position > Anchor)."):format(word)))
        end
        btns[#btns + 1] = { "Free it", function() LT.Free() end }
    elseif info then
        Add(rows, Words("target", Tr("Anchored to %s."):format(info.name or Tr("another frame"))))
        btns[#btns + 1] = { "Free it", function() LT.Free() end }
    end
    local pins = LT.PinsOf and LT.PinsOf(id) or {}
    if #pins > 0 then
        local names = {}
        for i, e in ipairs(pins) do
            if i <= 3 then names[#names + 1] = e.pin.frame end
        end
        local text = table.concat(names, ", ")
        if #pins > 3 then text = text .. "  " .. Tr("+%d more"):format(#pins - 3) end
        Add(rows, Words("pins", Tr("Moves with it: %s"):format(text)))
        btns[#btns + 1] = { "Edit frames", function() LT.EditFrames(id) end }
    end
    if EO and EO.Anchor and LT.StartPick then btns[#btns + 1] = { "Anchor to...", function() LT.StartPick() end } end
    if #btns > 0 then rows[#rows + 1] = { key = "placeBtns", kind = "buttons", btns = btns } end
end

-- the X / Y steps: the item moves by whole steps, one undo step a press or hold
function QE.Nudge(rec, dx, dy)
    local EO = Ops()
    if not (EO and EO.Move) or InCombatLockdown() then return end
    LOS.Change(EO.Move, (EO.Movers and EO.Movers({ rec.id })) or { rec.id }, dx, dy)
    LOS.Redraw()
end

function QE.LockRow(rec, rows)
    local on = Store.LockedSelf and Store.LockedSelf(rec) == true
    Add(rows, Check("lock", Tr("Lock in place"), on, function() QE.SetLock(rec, not on) end))
end

-- the sections for a record, the board's per kind
function QE.Content(rec)
    local secs, drawn = {}, QE.Drawn()
    if rec.type == "layout" then
        local rows = {}
        local v = LOS.GetScale(rec)
        Add(rows, Step("scale", Tr("Scale"), math.floor(v * 100 + 0.5) .. "%", function(d)
            LOS.Change(LOS.SetScale, v + d * 0.05)
            LOS.Redraw()
        end, 10))
        local x, y = LOS.GetPos(rec)
        rows[#rows + 1] = { key = "laypos", kind = "laypos", x = tostring(Round(x)), y = tostring(Round(y)) }
        QE.LockRow(rec, rows)
        rows[#rows + 1] = { key = "layBtns", kind = "buttons", btns = { { "Center", function() LOS.Center() end },
            { "Clear anchors", function() LOS.FreeAll() end } } }
        secs[#secs + 1] = { title = Tr("Layout"), rows = rows }
        return secs
    end
    if rec.type == "group" then
        local grid = {}
        Add(grid, FieldStep(rec, "cols", Tr("Columns"), "arrangement", "cols", 1))
        if QE.Field(rec, "arrangement", "iconWidth") then
            Add(grid, Step("icon", Tr("Icon size"), QE.SizeShown(rec, "icon") or "", function(d) QE.Size(rec, "icon", 2 * d) end))
        end
        if QE.Get(rec, "arrangement", "separateSpacing") ~= true then
            Add(grid, FieldStep(rec, "spacing", Tr("Spacing"), "arrangement", "spacing", 1))
        end
        Add(grid, FieldCheck(rec, "gaps", Tr("Close gaps"), "arrangement", "dynamicLayout"))
        secs[#secs + 1] = { title = Tr("Grid"), rows = grid }
        local place = {}
        QE.PlaceRows(rec, place)
        QE.LockRow(rec, place)
        secs[#secs + 1] = { title = Tr("Place"), rows = place }
        return secs
    end
    if rec.type == "bar" then
        local size = {}
        if (drawn[rec.id] and Tools().SizeOf(rec.id)) or QE.Field(rec, "size", "width") then
            Add(size, Step("w", Tr("Width"), QE.SizeShown(rec, "w") or "", function(d) QE.Size(rec, "w", 10 * d) end))
            Add(size, Step("h", Tr("Height"), QE.SizeShown(rec, "h") or "", function(d) QE.Size(rec, "h", d) end, 40))
        end
        secs[#secs + 1] = { title = Tr("Size"), rows = size }
        local look = {}
        Add(look, FieldCheck(rec, "name", Tr("Show its name"), "text", "nameShow"))
        if QE.Field(rec, "fill", "color") then
            local cur = QE.Get(rec, "fill", "color")
            look[#look + 1] = { key = "fill", kind = "swatch", label = Tr("Fill color"), cur = cur,
                pick = function(c) QE.Write(rec, "fill", "color", { c[1], c[2], c[3], (type(cur) == "table" and cur[4]) or 1 }) end }
        end
        secs[#secs + 1] = { title = Tr("Look"), rows = look }
        local place = {}
        QE.PlaceRows(rec, place)
        if drawn[rec.id] then QE.LockRow(rec, place) end
        secs[#secs + 1] = { title = Tr("Place"), rows = place }
        return secs
    end
    -- an icon, free or in a group
    local track = {}
    local word, num = QE.Tracks(rec)
    track[#track + 1] = { key = "track", kind = "input", label = Tr(word),
        text = (rec.name or "") .. ((Num(num) and num > 0) and ("  " .. num) or "") }
    local get, set, items = QE.ShowPick(rec)
    if get then track[#track + 1] = { key = "show", kind = "dd", label = Tr("Show"), get = get, set = set, items = items } end
    secs[#secs + 1] = { title = Tr("Tracking"), rows = track }
    local look = {}
    Add(look, FieldCheck(rec, "glow", Tr("Glow when ready"), "states", "readyGlow")
        or FieldCheck(rec, "glow", Tr("Glow while active"), "auraActive", "activeGlow"))
    Add(look, FieldCheck(rec, "grey", Tr("Grey while on cooldown"), "states", "cooldownDesaturate"))
    Add(look, FieldStep(rec, "tsize", Tr("Timer text size"), "text", "durationSize", 1))
    secs[#secs + 1] = { title = Tr("Look"), rows = look }
    local place = {}
    QE.PlaceRows(rec, place)
    if drawn[rec.id] then QE.LockRow(rec, place) end
    secs[#secs + 1] = { title = Tr("Place"), rows = place }
    return secs
end

-- the set the mode has picked: how many, their names, the hint, Delete N
function QE.MultiContent(picks)
    local names = {}
    for _, id in ipairs(picks) do names[#names + 1] = QE.Name(id) end
    local LT = Tools()
    return { { title = Tr("%d picked"):format(#picks), rows = {
        Words("multiNames", table.concat(names, ", ")),
        Words("multiHint", Tr(LT and LT.MULTI_HINT or "")),
    } } }
end

function QE.BuildEditor()
    if QE.ed then return end
    local ed = CreateFrame("Frame", nil, UIParent)
    ed:SetFrameStrata("FULLSCREEN_DIALOG")
    ed:SetFrameLevel(20)
    ed:EnableMouse(true)
    ed:SetClampedToScreen(true)
    AT.Skin(ed, COL.box, COL.line2)
    ed:Hide()
    QE.ed = ed
    ed.up = AT.MakeSmallButton(ed, "", BTN)
    ed.up:SetSize(BTN, ART)
    ed.up.chev = AT.MakeChevron(ed.up)
    ed.up.chev:SetPoint("CENTER")
    ed.up.chev:SetDir("left")
    ed.up:SetScript("OnClick", function()
        local rec = Store.Get(QE.target)
        if rec and rec.groupId then QE.PickId(rec.groupId) end
    end)
    ed.pic = Pic(ed, ART)
    ed.name = Text(ed, 16, COL.ink)
    ed.name:SetJustifyH("LEFT")
    if ed.name.SetWordWrap then ed.name:SetWordWrap(false) end
    ed.pill = Skinned(ed, { 0, 0, 0, 0 }, COL.dim)
    ed.pill:SetHeight(16)
    ed.pill.fs = Text(ed.pill, 10, COL.dim)
    ed.pill.fs:SetPoint("CENTER")
    ed.where = Text(ed, 12, COL.dim)
    ed.where:SetJustifyH("LEFT")
    if ed.where.SetWordWrap then ed.where:SetWordWrap(false) end
    ed.close = UIK.Square(ed, "x", function()
        local LT = Tools()
        if LT and LT.Unpick then LT.Unpick() else QE.Escape() end
    end)
    ed.close:SetSize(BTN, BTN)
    ed.hair = ed:CreateTexture(nil, "ARTWORK")
    ed.hair:SetColorTexture(COL.line[1], COL.line[2], COL.line[3], 1)
    ed.foot = ed:CreateTexture(nil, "ARTWORK")
    ed.foot:SetColorTexture(COL.line[1], COL.line[2], COL.line[3], 1)
    local LT = Tools()
    ed.del = LT and LT.DeleteButton and LT.DeleteButton(ed, function() QE.Delete() end)
        or AT.MakeDangerButton(ed, "Delete")
    ed.del:SetHeight(26)
    ed.all = UIK.Button(ed, "All options", 26, 13, function() QE.Full() end)
    ed.all:SetBackdropColor(COL.sel[1], COL.sel[2], COL.sel[3], 1)
    ed.all:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    ed.all:HookScript("OnLeave", function(self)
        self:SetBackdropColor(COL.sel[1], COL.sel[2], COL.sel[3], 1)
        self:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    end)
    ed:SetMovable(true)
    ed:RegisterForDrag("LeftButton")
    ed:SetScript("OnDragStart", function(self, button)
        AT.CloseDropdownOutside(UIParent)
        QE.dragging = button or "LeftButton"
        AT.StartDrag(self, button)
    end)
    ed:SetScript("OnDragStop", function()
        QE.EndDrag()
        QE.Sync()
    end)
    -- a dropdown's pullout inside it closes when the editor hides
    ed:SetScript("OnHide", function()
        AT.CloseDropdownOutside(UIParent)
        QE.EndDrag()
    end)
end

-- The drag ends and where the editor was dropped becomes its place.
function QE.EndDrag()
    if not QE.dragging then return end
    local ed = QE.ed
    AT.StopDrag(ed)
    QE.dragging = nil
    local l, t, s = ed:GetLeft(), ed:GetTop(), ed:GetScale()
    if Num(l) and Num(t) then QE.place = { x = l * s, t = t * s } end
end

-- Lays the editor for rec (or the picked set) top to bottom and returns its
-- height. Rows: a label left, the control right, ROW_H tall unless words.
function QE.Fill(rec, picks)
    local ed = QE.ed
    local LT = Tools()
    local secs = rec and QE.Content(rec) or QE.MultiContent(picks)
    local inner = ED_W - 2 * BODY_PAD
    local y = HEAD_PAD
    -- the header: back to the group, the picture, the name over the kind and
    -- where it sits, x
    local x = HEAD_PAD
    local inGroup = rec ~= nil and rec.groupId ~= nil and QE.Drawn()[rec.groupId] ~= nil
    ed.up:SetShown(inGroup)
    if inGroup then
        ed.up:ClearAllPoints()
        ed.up:SetPoint("TOPLEFT", ed, "TOPLEFT", x, -y)
        x = x + BTN + HEAD_GAP
        if AT.Tooltip and not ed.up._tip then
            ed.up._tip = true
            AT.Tooltip(ed.up, "Back to the group")
        end
    end
    if rec then
        local art = QE.Art(rec)
        local letter = (rec.type == "group" and "G") or (rec.type == "bar" and "=") or (rec.type == "layout" and "L")
            or (rec.name or ""):sub(1, 1)
        ed.pic:Show2(art, letter)
        ed.pic:ClearAllPoints()
        ed.pic:SetPoint("TOPLEFT", ed, "TOPLEFT", x, -y)
        ed.pic:Show()
        x = x + ART + HEAD_GAP
        ed.name:SetText(rec.name or "")
        local text, kc = QE.Kind(rec)
        ed.pill.fs:SetText(Tr(text))
        ed.pill:SetWidth(W(ed.pill.fs) + 10)
        AT.PaintPill(ed.pill, ed.pill.fs, kc)
        local where
        if rec.type == "layout" then
            where = Tr("%s elements"):format(LOS.Count(rec))
        elseif inGroup then
            where = Tr("in %s"):format(QE.Name(rec.groupId))
        elseif not QE.Drawn()[rec.id] then
            where = Tr("Not loaded here")
        else
            local lay = LOS.Layout()
            where = Tr("in %s"):format(lay and lay.name or "")
        end
        ed.where:SetText(where)
        ed.pill:Show()
    else
        ed.pic:Hide()
        ed.pill:Hide()
        ed.name:SetText(Tr("%d picked"):format(#picks))
        ed.where:SetText("")
    end
    local textW = ED_W - x - HEAD_PAD - BTN - HEAD_GAP
    ed.name:ClearAllPoints()
    ed.name:SetPoint("TOPLEFT", ed, "TOPLEFT", x, -(y + 2))
    ed.name:SetWidth(textW)
    ed.pill:ClearAllPoints()
    ed.pill:SetPoint("TOPLEFT", ed, "TOPLEFT", x, -(y + 22))
    ed.where:ClearAllPoints()
    if ed.pill:IsShown() then
        ed.where:SetPoint("LEFT", ed.pill, "RIGHT", 6, 0)
        ed.where:SetWidth(math.max(0, textW - ed.pill:GetWidth() - 6))
    else
        ed.where:SetPoint("TOPLEFT", ed, "TOPLEFT", x, -(y + 22))
        ed.where:SetWidth(textW)
    end
    ed.close:ClearAllPoints()
    ed.close:SetPoint("TOPRIGHT", ed, "TOPRIGHT", -HEAD_PAD, -y)
    y = y + ART + 8
    ed.hair:ClearAllPoints()
    ed.hair:SetPoint("TOPLEFT", ed, "TOPLEFT", BODY_PAD, -y)
    ed.hair:SetSize(inner, (AT.Hairline or AT.Px)(ed))
    y = y + 1 + BODY_PAD

    -- the sections
    -- A row that stays is never hidden, not even for a moment: that would end
    -- the hold of a button in it.
    local used, n = {}, 0
    for _, sd in ipairs(secs) do
        if #sd.rows > 0 then
            n = n + 1
            local s = Section(n)
            s.title:SetText(sd.title)
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", ed, "TOPLEFT", BODY_PAD, -y)
            s:SetWidth(inner)
            local ry = SEC_HEAD + 6
            local rw = inner - 2 * ROW_PAD
            for i, spec in ipairs(sd.rows) do
                local r = QE.LayRow(spec, rw)
                used[r] = true
                if r:GetParent() ~= s then r:SetParent(s) end
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", s, "TOPLEFT", ROW_PAD, -ry)
                r:SetWidth(rw)
                r:Show()
                ry = ry + r:GetHeight() + (i < #sd.rows and ROW_GAP or 0)
            end
            ry = ry + 6
            s:SetHeight(ry)
            s:Show()
            y = y + ry + SEC_GAP
        end
    end
    for _, r in pairs(QE.rows) do
        if not used[r] then r:Hide() end
    end
    for i = n + 1, #QE.secs do QE.secs[i]:Hide() end
    y = y - SEC_GAP + BODY_PAD

    -- the footer: Delete on the left, All options on the right
    ed.foot:ClearAllPoints()
    ed.foot:SetPoint("TOPLEFT", ed, "TOPLEFT", 1, -y)
    ed.foot:SetSize(ED_W - 2, (AT.Hairline or AT.Px)(ed))
    local ids = rec and { rec.id } or picks
    local canDel = not (rec and rec.type == "layout")
    ed.del:SetShown(canDel)
    if canDel then
        local words = rec and Options.DeleteLabel and Options.DeleteLabel(rec) or (rec and "Delete")
            or Tr("Delete %d"):format(#picks)
        ed.del.fs:SetText(Tr(words))
        ed.del:SetWidth(W(ed.del.fs) + 26)
        if LT and LT.PaintDelete then LT.PaintDelete(ed.del, ids) end
        ed.del:ClearAllPoints()
        ed.del:SetPoint("LEFT", ed, "TOPLEFT", HEAD_PAD, -(y + FOOT_H / 2))
    end
    ed.all:SetShown(rec ~= nil)
    ed.all:SetWidth(W(ed.all.fs) + 24)
    ed.all:ClearAllPoints()
    ed.all:SetPoint("RIGHT", ed, "TOPRIGHT", -HEAD_PAD, -(y + FOOT_H / 2))
    return y + FOOT_H
end


-- one row from its spec, sized; returns the row
function QE.LayRow(spec, rw)
    local r = Row(spec.key, spec.kind)
    r:SetHeight(ROW_H)
    if spec.kind ~= "words" then r.label:SetText(spec.label or "") end
    if spec.kind == "step" then
        r.box.fs:SetText(tostring(spec.value or ""))
        r.step, r.top = spec.step, spec.top
    elseif spec.kind == "check" then
        r.check:SetOn(spec.on)
        r.flip = spec.flip
    elseif spec.kind == "dd" then
        r.get, r.set, r.items = spec.get, spec.set, spec.items
        r.dd.Refresh()
    elseif spec.kind == "input" then
        r.box.fs:SetText(spec.text or "")
    elseif spec.kind == "swatch" then
        r.pick = spec.pick
        local cur = spec.cur
        for _, s in ipairs(r.sw) do
            local same = type(cur) == "table" and math.abs((cur[1] or 0) - s.col[1]) < 0.01
                and math.abs((cur[2] or 0) - s.col[2]) < 0.01 and math.abs((cur[3] or 0) - s.col[3]) < 0.01
            local c = same and COL.ink or { 0, 0, 0 }
            s.ring:SetVertexColor(c[1], c[2], c[3], 1)
        end
    elseif spec.kind == "pos" then
        r.x.box.fs:SetText(spec.x)
        r.y.box.fs:SetText(spec.y)
        r.x.step, r.y.step = spec.stepX, spec.stepY
    elseif spec.kind == "laypos" then
        if not r.x:HasFocus() then r.x:SetText(spec.x) end
        if not r.y:HasFocus() then r.y:SetText(spec.y) end
    elseif spec.kind == "words" then
        r.label:SetWidth(rw)
        r.label:SetText(spec.text or "")
        local h = math.ceil(r.label:GetStringHeight() or 0)
        r:SetHeight(math.max(18, h + 6))
    elseif spec.kind == "buttons" then
        for _, b in ipairs(r.btns) do b:Hide() end
        -- in reading order, right-aligned; one that does not fit starts a new
        -- line (long translations, or an anchored item that carries frames)
        local lines, cur, cw = {}, {}, 0
        for i = 1, #spec.btns do
            local b = RowButton(r, spec.btns[i][1], spec.btns[i][2])
            local bw = math.min(W(b.fs) + 20, rw)
            b:SetWidth(bw)
            if #cur > 0 and cw + 6 + bw > rw then
                lines[#lines + 1] = cur
                cur, cw = {}, 0
            end
            cw = cw + (#cur > 0 and 6 or 0) + bw
            cur[#cur + 1] = b
        end
        lines[#lines + 1] = cur
        for l, line in ipairs(lines) do
            local prev
            for i = #line, 1, -1 do
                local b = line[i]
                b:ClearAllPoints()
                if prev then
                    b:SetPoint("RIGHT", prev, "LEFT", -6, 0)
                else
                    b:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -(ROW_H - BTN) / 2 - (l - 1) * (BTN + 4))
                end
                b:Show()
                prev = b
            end
        end
        r:SetHeight(ROW_H + (#lines - 1) * (BTN + 4))
    end
    return r
end

-- Where the editor goes, in UIParent units: right of the item when it fits,
-- else left; its top a little over the item's, kept under the band and on
-- the screen. It stays where it opened while the same thing is edited,
-- unless the item grows under it. Once dragged it opens where it was dropped,
-- until a reload.
function QE.ItemRect(rec)
    local LT = Tools()
    if rec.type == "layout" then
        local bf = LOS.bounds
        local k = (bf:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        local l, b = bf:GetLeft(), bf:GetBottom()
        if Num(l) and Num(b) then
            return { left = l * k, bottom = b * k, width = bf:GetWidth() * k, height = bf:GetHeight() * k }
        end
        return nil
    end
    local F = NS.Factory
    local f = rec.groupId and QE.Drawn()[rec.groupId] and F and F.frames and F.frames[rec.id]
    if f and f:IsVisible() then
        local k = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        local l, b, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
        if Num(l) and Num(b) and Num(w) and Num(h) then return { left = l * k, bottom = b * k, width = w * k, height = h * k } end
    end
    local id = (rec.groupId and QE.Drawn()[rec.groupId]) and rec.groupId or rec.id
    return QE.Drawn()[id] and LT and LT.Rect(id) or nil
end

local function Overlaps(a, b)
    return a.left < b.left + b.width and b.left < a.left + a.width
        and a.bottom < b.bottom + b.height and b.bottom < a.bottom + a.height
end

function QE.Spot(rec, h, s)
    local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    local tb = LOS.toolbar
    local band = sh - ((tb and tb:IsShown() and tb:GetHeight() or 0) * s)
    local ew, eh, gap, edge = ED_W * s, h * s, ED_GAP * s, ED_EDGE * s
    local at = QE.place
    if at then
        return math.max(0, math.min(at.x, sw - ew)), math.max(math.min(at.t, band), eh)
    end
    local r = rec and QE.ItemRect(rec)
    local function clampTop(t) return math.max(math.min(t, band - edge), eh + edge) end
    local spot = QE.spot
    if spot and spot.id == (rec and rec.id or "multi") then
        local box = { left = spot.x, bottom = clampTop(spot.t) - eh, width = ew, height = eh }
        if not (r and Overlaps(box, r)) then return spot.x, clampTop(spot.t) end
    end
    local x, t
    if r then
        x = r.left + r.width + gap
        if x + ew > sw - edge then x = math.max(edge, r.left - gap - ew) end
        t = r.bottom + r.height + ED_LIFT * s
    else
        x, t = (sw - ew) / 2, band - edge
    end
    t = clampTop(t)
    QE.spot = { id = rec and rec.id or "multi", x = x, t = t }
    return x, t
end

-- The ring round the one icon of a group the editor holds.
function QE.SyncRing(rec)
    local ring = QE.ring
    local LT = Tools()
    local ctx = LT and LT.ctx
    local F = NS.Factory
    local f = rec and rec.groupId and ctx and ctx.byId[rec.groupId] and F and F.frames and F.frames[rec.id]
    local r = f and f:IsVisible() and QE.ItemRect(rec)
    if not r then
        if ring then ring:Hide() end
        return
    end
    if not ring then
        ring = CreateFrame("Frame", nil, LOS.root)
        ring.t = {}
        for i = 1, 4 do
            ring.t[i] = ring:CreateTexture(nil, "OVERLAY")
            ring.t[i]:SetTexture(WHITE)
        end
        QE.ring = ring
    end
    local P = ctx.P
    local function S(v) return math.floor(v / P + 0.5) end
    local l, b = S(r.left) - 3, S(r.bottom) - 3
    local w, h = S(r.left + r.width) + 3 - l, S(r.bottom + r.height) + 3 - b
    ring:ClearAllPoints()
    ring:SetPoint("BOTTOMLEFT", LOS.root, "CENTER", l * P - ctx.ox, b * P - ctx.oy)
    ring:SetSize(w * P, h * P)
    ring:SetFrameLevel(ctx.base + 12)
    local c = COL.arc
    local function put(t, x, y, tw, th)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", ring, "TOPLEFT", x * P, -y * P)
        t:SetSize(tw * P, th * P)
        t:SetVertexColor(c[1], c[2], c[3], 1)
    end
    put(ring.t[1], 0, 0, w, 2)
    put(ring.t[2], 0, h - 2, w, 2)
    put(ring.t[3], 0, 2, 2, h - 4)
    put(ring.t[4], w - 2, 2, 2, h - 4)
    ring:Show()
end

-- Every redraw: the editor follows the picks; an anchor pick in progress
-- puts it aside until the target is clicked.
function QE.Sync()
    local ed = QE.ed
    local LT = Tools()
    if not LOS.open then return QE.Teardown() end
    QE.target = QE.Settle()
    local rec = QE.target ~= nil and Store.Get(QE.target) or nil
    local picks = LOS.Picked()
    QE.SyncRing(rec)
    if QE.hotId ~= nil then QE.SetHot(QE.hotId) end
    if (LT and LT.pickFor ~= nil) or (not rec and #picks < 2) then
        if ed then ed:Hide() end
        return
    end
    QE.BuildEditor()
    ed = QE.ed
    local tb = LOS.toolbar
    local s = (tb and tb:GetScale()) or LOS.ChromeScale(ED_W)
    ed:SetScale(s)
    local h = QE.Fill(rec, picks)
    ed:SetSize(ED_W, h)
    -- a drag whose release never reached the editor
    if QE.dragging and not IsMouseButtonDown(QE.dragging) then QE.EndDrag() end
    if not QE.dragging and not QE.holding then
        local x, t = QE.Spot(rec, h, s)
        ed:ClearAllPoints()
        ed:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, t / s)
        AT.SnapWindow(ed)
    end
    ed:Show()
end

-- a corner being dragged: the layout's Scale reads the step it is at
function QE.SyncScale(layout)
    local r = QE.rows.scale
    if not (layout and r and r:IsVisible() and QE.target == layout.id) then return end
    r.box.fs:SetText(math.floor(LOS.GetScale(layout) * 100 + 0.5) .. "%")
end

-- Delete: the panel's question for what the editor holds; several picked,
-- the mode's own.
function QE.Delete()
    local LT = Tools()
    if not LT then return end
    local picks = LOS.Picked()
    if #picks > 1 then return LT.DeleteMany() end
    if QE.target ~= nil and LT.DeleteId then LT.DeleteId(QE.target) end
end

-- All options: the mode ends and the window opens on what the editor holds;
-- the window's Edit on screen button brings it back here.
function QE.Full()
    local rec = QE.target ~= nil and Store.Get(QE.target) or nil
    if not rec then return end
    QE.back = { lid = LOS.layoutId, id = rec.id }
    if rec.type == "layout" then
        LOS.Close()
        Options.Select("layout", rec.id)
    else
        LOS.Edit(rec.id)
    end
end

-- the window is still on the record All options opened
function QE.BackShown(id)
    local b = QE.back
    return b ~= nil and id ~= nil and b.id == id
end

-- Edit on screen opened from the window: the editor takes its record
function QE.Resume(id)
    QE.back = nil
    if id ~= nil and LOS.open then QE.PickId(id) end
end

function QE.DropBoxes()
    for _, box in ipairs(QE.boxes) do
        if box:HasFocus() then
            box._revert = true
            box:ClearFocus()
        end
    end
end

-- The one teardown's part: the list, the hover, the ring and the editor go.
function QE.Teardown()
    QE.DropBoxes()
    QE.CloseList()
    QE.target, QE.spot, QE.hotId = nil, nil, nil
    if QE.hot then QE.hot:Hide() end
    if QE.ring then QE.ring:Hide() end
    if QE.ed then QE.ed:Hide() end
end
