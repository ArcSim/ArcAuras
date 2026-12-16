-- The main window: Stock, Raid night, Lists, Share and Tracker tabs, the auction house button and the bank buttons.
-- See design\REWORK.md.
local ADDON, NS = ...

local AT = NS.AT
local D, C = NS.Data, NS.Core
local COL, LAY = AT.COL, AT.LAY

-- The standalone's look (a look file: ACS_GameLook.lua or ACS_Parchment.lua) sets tokens in NS.Look; a token it
-- leaves out is the theme's own colour table, so the Arc look draws with no token set.
local Look = NS.Look or {}
local ARC_WARN = { 0.910, 0.690, 0.294 }
-- GO: what you have; BAD: what is missing or to buy; INFO: what comes from the bank, the night's amounts. BOX_BG,
-- BOX_EDGE and RULE: a list's box and its row rules; MARK_EDGE: a mark's edge when the game's data proves it;
-- ROW_ART: the art of a row under the mouse, a row picked and the stripe every other row (else HOVER, a fill).
-- DARK: on a light page, the Arc colour of each role for words on the game's dark tooltip or an item's picture.
local GO, BAD, INFO, WARN_INK, BOX_BG, BOX_EDGE, RULE, MARK_EDGE, ROW_ART, HOVER
local DARK = {}
-- read once the look is settled: the player's own pick is known only after the addon's saves load
local function ReadLook()
    GO, BAD, INFO = Look.go or COL.goEdge, Look.bad or COL.dangerEdge, Look.info or COL.arc
    WARN_INK = Look.warn or ARC_WARN
    BOX_BG, BOX_EDGE, RULE = Look.listBg or COL.well, Look.listEdge or COL.line, Look.rowRule or COL.line
    MARK_EDGE = Look.markEdge or COL.steel
    ROW_ART, HOVER = Look.rowArt, Look.hoverFill or COL.btnHover
    for k in pairs(DARK) do DARK[k] = nil end
    if Look.lightPage then
        local classic = AT.PALETTES.classic.col
        for k, c in pairs(COL) do if classic[k] then DARK[c] = classic[k] end end
        DARK[GO], DARK[BAD], DARK[INFO] = classic.goEdge, classic.dangerEdge, classic.arc
        DARK[WARN_INK] = ARC_WARN
    end
end
if NS.OnLook then NS.OnLook(ReadLook) else ReadLook() end
-- a tag's colour where its words sit on the page
local function TagInk(t) return t and (Look.tags and Look.tags[t.key] or t.color) end
-- a chip picked: a wash of its colour behind words that read on it (a light page), else a dark tint of it
local function ChipOn(c)
    if Look.chipWash then
        local w, k = COL.well, 0.16
        return { c[1] * k + w[1] * (1 - k), c[2] * k + w[2] * (1 - k), c[3] * k + w[3] * (1 - k) }, c
    end
    return { c[1] * 0.25, c[2] * 0.25, c[3] * 0.25 }, COL.ink
end
-- On a look with row art: a texture becomes that art (hover or select), and every other row of a box takes the
-- stripe under it. Elsewhere it keeps its fill.
local function RowArt(t, key)
    if not ROW_ART then return end
    t:SetAtlas(ROW_ART[key])
    t:SetVertexColor(1, 1, 1, 1)
end
local function Stripe(row, i)
    if not (ROW_ART and i % 2 == 0) then return end
    local t = row:CreateTexture(nil, "BACKGROUND", nil, -1)
    t:SetAtlas(ROW_ART.stripe)
    t:SetAllPoints()
    row.stripe = t
end

-- The window is not resizable, so every width below is known from its size.
local WIN_W, WIN_H = 760, 620
-- two checklists: Stock (what the bags and bank hold for the night) and Raid night (what the bags hold). An old
-- saved tab and the tracker still say Checklist: that is Raid night.
local STOCK, RAID = "Stock", "Raid night"
local TABS = { STOCK, RAID, "Lists", "Share", "Tracker", "Settings" }
local ALIAS = { Checklist = RAID }
local CHECK_H, CHECK_SHOWN = 24, 10     -- a checklist row, and how many show before the box scrolls
local ITEM_H, ITEM_SHOWN = 34, 8        -- a row of the list editor (the picked line's Tag and Stacks with sit under)
local BAG_ICON, BAG_GAP, BAG_LINES = 24, 4, 2
local HALF_ROW = (WIN_W - 20) / 2 - 24  -- a row in one of two side by side sections
local FULL_ROW = WIN_W - 20 - 24        -- a row in a full width section
local RIGHT_PAD = 14                    -- what a scrolling box keeps clear of its bar
local BOX_H = 140                       -- the export and import text boxes

-- x and width of each checklist column, from the left of a row in the box; Need and Bags stand in the same place
-- on both checklists
local CK = { box = 6, icon = 30, name = { 56, 246 } }
-- Cost (what buying the rest of a line costs) stands before To do
local COLUMNS = {
    [STOCK] = { { 306, 44, key = "need", title = "Need" }, { 354, 44, key = "bags", title = "Bags" },
        { 402, 44, key = "bank", title = "Bank" }, { 450, 52, key = "cost", title = "Cost" },
        { 510, 180, key = "todo", title = "To do" } },
    [RAID] = { { 306, 44, key = "need", title = "Need" }, { 354, 44, key = "bags", title = "Bags" },
        { 402, 52, key = "cost", title = "Cost" }, { 462, 228, key = "todo", title = "To do" } },
}
-- with the buff check loaded, Raid night shows what is on you after Bags. On you holds a check or "Missing", so To do
-- takes the rest: "Take NN from the bank, buy NN", the longest a night can ask, fits whole.
local ONYOU_COLUMNS = { { 306, 44, key = "need", title = "Need" }, { 354, 44, key = "bags", title = "Bags" },
    { 402, 50, key = "onyou", title = "On you" }, { 456, 52, key = "cost", title = "Cost" },
    { 516, 178, key = "todo", title = "To do" } }
local function Columns(name)
    if name == RAID and NS.Buffs and NS.Buffs.State then return ONYOU_COLUMNS end
    return COLUMNS[name]
end

local win, pages, ahButton
local ui = {}
NS.ui = ui
-- sel: the line picked on the Lists tab; otherMins: the Lasts dropdown is on Other; bankMsg: why the bank mover
-- refused the last press
local st = { rows = {}, sum = nil, sel = nil, otherMins = false, delArmed = false, bag = {}, status = nil,
    importStatus = nil, export = "", bankMsg = nil }
ui.state = st

-- small helpers

local function Paint(fs, c) fs:SetTextColor(c[1], c[2], c[3], 1) end

local function Text(parent, size, c, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, size or 12, "")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    Paint(fs, c or COL.ink)
    return fs
end

local function Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- a size or step on whole device pixels at the frame's scale
local function Snap(f, v)
    local px = AT.Px(f)
    return math.floor(v / px + 0.5) * px
end

local function When(at) return (date("%b %d, %I:%M %p", at):gsub(" 0", " ")) end

local function Minutes(m)
    if m % 60 == 0 then
        local h = math.floor(m / 60)
        return h == 1 and "1 hour" or (h .. " hours")
    end
    return m .. " min"
end

local function Whole(v)
    if type(v) ~= "number" then return "" end
    if v == math.floor(v) then return ("%d"):format(v) end
    return tostring(v)
end

-- the game's item quality colours, for when the client has none to give
local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 }, [7] = { 0, 0.8, 1 } }
local qcache = {}
local function QualityColor(q)
    if type(q) ~= "number" then return nil end
    if Look.quality then return Look.quality[q] end
    if qcache[q] then return qcache[q] end
    local f = C_Item and C_Item.GetItemQualityColor
    local r, g, b
    if type(f) == "function" then r, g, b = f(q) end
    local c = QUALITY[q]
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then c = { r, g, b } end
    qcache[q] = c
    return c
end

-- an item's icon on its own, no frame: the name's colour already tells the quality. The crop drops the icon art's
-- own edge.
local function MakeIcon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return f
end

local function SetIcon(f, icon) f.tex:SetTexture(icon) end

-- The game's tooltip stays dark, and so does an item's picture: words on them keep a colour that reads there.
local function OnDark(c) return DARK[c] or c end

-- the item's own tooltip, then a few lines of ours: { text, colour } each
local function ItemTip(owner, id, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(id)
    for _, l in ipairs(lines) do
        local c = OnDark(l[2])
        GameTooltip:AddLine(l[1], c[1], c[2], c[3], true)
    end
    GameTooltip:Show()
end

-- a button that cannot act now: it stays where it is, faded
local function Able(b, on)
    b:SetEnabled(on and true or false)
    -- a button in the game's art shows its own greyed art and words; fading it as well loses the words
    b:SetAlpha((on or b._art) and 1 or 0.45)
end

-- refresh

-- the shown page, its scrolling boxes after it: they read the widths the page gave them
local function PageRefresh(pg)
    if pg._before then pg._before() end
    AT.LayoutPage(pg)
    for _, lb in ipairs(pg._boxes) do AT.LayoutPage(lb.sub) end
end

local function Refresh()
    if not (win and win:IsShown()) then return end
    if ui.badge then ui.badge:SetShown(C.AnyUpdate() == true) end
    local pg = win._activeTab and pages[win._activeTab]
    if pg then pg:Refresh() end
end
ui.Refresh = Refresh

-- the line picked on the Lists tab, while it is still on the active list
local function SelLine()
    local list = C.Active()
    if st.sel and list then
        for _, l in ipairs(list.lines) do
            if l == st.sel then return l end
        end
    end
    st.sel, st.otherMins = nil, false
    return nil
end

local function Select(line)
    st.sel, st.otherMins = line, false
    Refresh()
end

-- A row's line under it: exactly one physical pixel, the theme's line colour, default sampling. Where it lands is
-- set after every layout (SnapLines), never by the row's own place, which can fall between pixels.
local function RowLine(frame)
    local t = frame:CreateTexture(nil, "BORDER")
    t:SetTexture(AT.WHITE)
    t:SetVertexColor(RULE[1], RULE[2], RULE[3], RULE[4] or 1)
    t:SetPoint("BOTTOMLEFT", 0, 0)
    t:SetPoint("BOTTOMRIGHT", 0, 0)
    t:SetHeight(AT.Px(frame))
    return t
end

-- every shown row's line on whole physical pixels: its spot snapped first, then one pixel up from it, its ends
-- snapped too, so all lines match at any scale and any scroll position
local function SnapLines(rows)
    for _, row in ipairs(rows) do
        local sep = row.sep
        if sep and row:IsShown() then
            local px = AT.Px(row)
            local b, l, r = row:GetBottom(), row:GetLeft(), row:GetRight()
            if b and l and r and px > 0 then
                local dy = (math.floor(b / px + 0.5) - b / px) * px
                local dl = (math.floor(l / px + 0.5) - l / px) * px
                local dr = (math.floor(r / px + 0.5) - r / px) * px
                sep:ClearAllPoints()
                sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", dl, dy)
                sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", dr, dy)
                sep:SetHeight(px)
            end
        end
    end
end

-- A box's last, empty row: the page lays rows out in order, so when this one is reached every row has its place
-- (after a scroll too) and the lines are snapped. Kept last as rows are added.
local function LineKeeper(lb)
    local k = AT.AddRow(lb.sub, 0)
    k._sync = function() SnapLines(lb.rows) end
    lb.keeper = k
end
local function KeepLast(lb)
    local rows, k = lb.sub._rows, lb.keeper
    if not k or rows[#rows] == k then return end
    for i, r in ipairs(rows) do
        if r == k then
            table.remove(rows, i)
            break
        end
    end
    rows[#rows + 1] = k
end

-- A sunken box whose rows scroll inside it, so a long list never makes the page longer. make(sub, i) builds row i
-- with AT.AddRow(sub, h, visibleFn) and sets its _sync.
local function ListBox(pg, shown, rowH, make)
    local holder = AT.AddRow(pg, shown * rowH + 14)
    local box = CreateFrame("Frame", nil, holder, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 0, 0)
    box:SetPoint("BOTTOMRIGHT", 0, 0)
    AT.Skin(box, BOX_BG, BOX_EDGE)
    -- a click between rows never drags the window
    box:EnableMouse(true)
    local sub = AT.NewPage(box)
    sub._bg:SetVertexColor(BOX_BG[1], BOX_BG[2], BOX_BG[3], BOX_BG[4] or 1)
    sub:SetPoint("TOPLEFT", 1, -1)
    sub:SetPoint("BOTTOMRIGHT", -1, 1)
    sub:Show()
    AT.MakeScrollable(sub)
    if Look.ListFrame then Look.ListFrame(box, sub) end
    local lb = { holder = holder, box = box, sub = sub, rows = {}, n = 0, rowH = rowH }
    LineKeeper(lb)
    -- rows come as the list needs them and are kept: a bag change makes none
    function lb.Need(n)
        lb.n = n
        for i = #lb.rows + 1, n do
            local row = make(sub, i)
            row:SetHeight(rowH)
            lb.rows[i] = row
        end
        KeepLast(lb)
        local h = Snap(sub, rowH)
        for _, row in ipairs(lb.rows) do
            if row._h ~= h then
                row._h = h
                row:SetHeight(h)
            end
        end
    end
    lb.empty = Text(box, 12, COL.dim, "CENTER")
    lb.empty:SetPoint("CENTER", 0, 14)
    pg._boxes[#pg._boxes + 1] = lb
    return lb
end

-- tags, marks and row lines

-- the item list's looks, as the Look dropdown names them
local LOOKS = { { value = "table", text = "Table" }, { value = "progress", text = "Progress rows" },
    { value = "grouped", text = "Grouped" }, { value = "grid", text = "Icon grid" } }
-- What the item list may take under the progress strip: the table's header and box as they always were, so no look,
-- chip row or warning ever makes the page taller. The rest of the sizes are each look's own.
local LIST_ROOM = 18 + 10 * 24 + 14
local CHIP_H, WARN_H, HEAD_H = 26, 19, 20
local PROG_H, GROUP_H, GROUP_HEAD_H, COMPACT_H = 34, 24, 22, 19
local PROG_WHERE = 291  -- where an item is, after its "12 of 12"
-- six cards end before the scroll bar's grab strip; a card's name takes up to three lines
local CARD_W, CARD_H, CARD_GAP, CARDS, CARD_NAME_H = 107, 126, 10, 6, 40


-- What an item shares, as a small mark after its name: a slot, or a shared cooldown. One nothing proves is faint.
local function MakeMark(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(14)
    AT.Skin(f, COL.well, MARK_EDGE)
    f.fs = Text(f, 10, COL.dim, "CENTER")
    f.fs:SetPoint("CENTER", 0, 0)
    f:Hide()
    return f
end

-- the line's mark on f (its own choice, else its item's data), short drops the word "assumed" (the faint look keeps
-- it); the width it takes, 0 for none
local function SetMark(f, line, short)
    local m = C.Mark and C.Mark(line)
    if not m then
        f:Hide()
        return 0
    end
    f.fs:SetText(short and m.text:match("^(.-) %S+ assumed$") or m.text)
    f.assumed = m.assumed
    Paint(f.fs, m.assumed and COL.faint or COL.dim)
    local e = m.assumed and COL.line or MARK_EDGE
    f:SetBackdropBorderColor(e[1], e[2], e[3], 1)
    local w = Snap(f, f.fs:GetStringWidth() + 8)
    f:SetWidth(w)
    f:Show()
    return w
end

-- A name and its mark in maxW. Short of room the mark drops "assumed" (its faint look keeps it); still short, the
-- mark goes to the tooltip: the name is never cut for it.
local function NameMark(name, mark, line, maxW)
    local mw = SetMark(mark, line)
    name:SetWidth(maxW)
    local tw = (name.GetUnboundedStringWidth and name:GetUnboundedStringWidth()) or name:GetStringWidth() or 0
    if mw == 0 then return end
    if tw + 6 + mw > maxW and mark.assumed then mw = SetMark(mark, line, true) end
    if tw + 6 + mw > maxW then
        mark:Hide()
        return
    end
    name:SetWidth(tw)
    mark:ClearAllPoints()
    mark:SetPoint("LEFT", name, "LEFT", Snap(name, tw + 6), 0)
end

-- A box of rows of their own heights (tag headings among the items), scrolling inside one row. make(sub, i, lb)
-- builds row i; it reads lb.entries[i]. Rows are made up to reserve and kept, so a bag change makes none.
local function EntryBox(pg, make, visibleFn)
    local holder = AT.AddRow(pg, 100, visibleFn)
    local box = CreateFrame("Frame", nil, holder, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 0, 0)
    box:SetPoint("BOTTOMRIGHT", 0, 0)
    AT.Skin(box, BOX_BG, BOX_EDGE)
    box:EnableMouse(true)
    local sub = AT.NewPage(box)
    sub._bg:SetVertexColor(BOX_BG[1], BOX_BG[2], BOX_BG[3], BOX_BG[4] or 1)
    sub:SetPoint("TOPLEFT", 1, -1)
    sub:SetPoint("BOTTOMRIGHT", -1, 1)
    sub:Show()
    AT.MakeScrollable(sub)
    if Look.ListFrame then Look.ListFrame(box, sub) end
    local lb = { holder = holder, box = box, sub = sub, rows = {}, n = 0, entries = {} }
    LineKeeper(lb)
    function lb.Show(entries, reserve)
        lb.entries, lb.n = entries, #entries
        for i = #lb.rows + 1, math.max(#entries, reserve or 0) do lb.rows[i] = make(sub, i, lb) end
        KeepLast(lb)
        for i, row in ipairs(lb.rows) do
            local e = entries[i]
            if e then
                local h = Snap(sub, e.h)
                if row._h ~= h then
                    row._h = h
                    row:SetHeight(h)
                end
            end
        end
    end
    -- the box's own height in units, as the list box always had: every look then totals the same, so nothing
    -- under the list moves when the look changes (the rows inside step whole pixels)
    function lb.Height(h)
        if holder._h ~= h then
            holder._h = h
            holder:SetHeight(h)
        end
    end
    lb.empty = Text(box, 12, COL.dim, "CENTER")
    lb.empty:SetPoint("CENTER", 0, 14)
    pg._boxes[#pg._boxes + 1] = lb
    return lb
end

-- a tag's heading in a box: a bar in the tag's colour, its name, and a count
local function MakeHead(row)
    local h = CreateFrame("Frame", nil, row)
    h:SetAllPoints()
    local fill = h:CreateTexture(nil, "BACKGROUND", nil, 2)
    fill:SetTexture(AT.WHITE)
    fill:SetAllPoints()
    fill:SetVertexColor(COL.panel[1], COL.panel[2], COL.panel[3], 1)
    h.bar = h:CreateTexture(nil, "ARTWORK")
    h.bar:SetTexture(AT.WHITE)
    h.bar:SetPoint("TOPLEFT", 0, 0)
    h.bar:SetPoint("BOTTOMLEFT", 0, 0)
    h.bar:SetWidth(3)
    h.label = Text(h, 11, COL.ink)
    h.label:SetPoint("LEFT", 10, 0)
    h.count = Text(h, 11, COL.dim)
    h.count:SetPoint("LEFT", h.label, "RIGHT", 8, 0)
    h:Hide()
    return h
end

local function SetHead(h, e)
    local c = e.color or COL.ink
    h.bar:SetVertexColor(c[1], c[2], c[3], 1)
    h.bar:SetShown(e.color ~= nil)
    h.label:SetText(e.label)
    Paint(h.label, e.labelInk or c)
    h.count:SetText(e.count or "")
    h:Show()
end

-- the checklist

local function ListItems()
    local items = {}
    for _, l in ipairs(C.Lists()) do items[#items + 1] = { value = l.id, text = l.name, raw = true } end
    return items
end

-- your lists, then "+ <name>" for each ready-made list still offered: a pick makes it
local READY = "tpl:"
local function ListItemsReady()
    local items = ListItems()
    for k, l in ipairs(C.Lists()) do items[k].text = ui.Mark(items[k].text, l) end
    for _, t in ipairs(C.ReadyLists(C.PlayerClass() or "")) do
        items[#items + 1] = { value = READY .. t.id, text = "+ " .. (t.base.list or t.name), raw = true }
    end
    return items
end

local function ListPicker(pg, label, ready)
    return AT.RowDropdown(pg, win, label, function()
        local a = C.Active()
        return a and a.id
    end, function(id)
        local tid = id:sub(1, #READY) == READY and id:sub(#READY + 1)
        if tid then
            local list, why = C.FromTemplate(tid)
            if not list then st.status = { why, BAD } return end
            id = list.id
        end
        if C.SetActive(id) then st.sel = nil end
    end, ready and ListItemsReady or ListItems)
end

local function NightRow(pg, label, key, desc)
    return AT.RowInput(pg, label, function() return Whole(C.Night()[key]) end, function(text)
        if Trim(text) ~= Whole(C.Night()[key]) then C.SetNight(key, text) end
    end, nil, desc)
end

local function ToDoColor(r)
    if r.inBags then return GO end
    if r.bank == nil then return COL.dim end
    if r.buy > 0 then return BAD end
    return INFO
end

-- what each checklist ticks, says to do and counts
local MODE = {
    [STOCK] = {
        title = "In your bags or bank",
        where = "in your bags or bank",
        ticked = function(r) return r.covered end,
        count = function(s) return s.covered end,
        -- the core's words; red while anything is to be bought, made or farmed, the accent when the other
        -- characters cover it
        todo = function(r)
            local c = BAD
            if r.covered then c = GO
            elseif r.bank == nil then c = COL.dim
            elseif r.buy == 0 then c = INFO end
            return C.StockToDo(r), c
        end,
        right = function(s)
            local parts = {}
            if (s.alts or 0) > 0 then parts[#parts + 1] = ("%d from your other characters"):format(s.alts) end
            if s.buy > 0 then parts[#parts + 1] = ("%d to buy"):format(s.buy) end
            if s.make > 0 then parts[#parts + 1] = ("%d to have made"):format(s.make) end
            if s.farm > 0 then parts[#parts + 1] = ("%d to farm"):format(s.farm) end
            if #parts == 0 then return "" end
            return table.concat(parts, ", ") .. (s.gold > 0 and (" (" .. C.Gold(s.gold) .. ")") or "")
        end,
    },
    [RAID] = {
        title = "In your bags",
        where = "in your bags",
        ticked = function(r) return r.inBags end,
        count = function(s) return s.inBags end,
        todo = function(r) return C.ToDo(r), ToDoColor(r) end,
        right = function(s)
            local parts = {}
            if s.take > 0 then parts[#parts + 1] = ("%d to take from the bank"):format(s.take) end
            if (s.mail or 0) > 0 then parts[#parts + 1] = ("%d from the mail"):format(s.mail) end
            if (s.alts or 0) > 0 then parts[#parts + 1] = ("%d from your other characters"):format(s.alts) end
            return table.concat(parts, ", ")
        end,
    },
}

local KIND_DO = { buy = "buy it", craft = "have it made", turnin = "turn in for it", farm = "farm it" }

-- A row's tooltip after the item's own: its amount, its note, then how it is got. Bought: the price. Made or turned
-- in: where, and the materials for what is short. Farmed: where. Last, the items that count for it and how those are
-- got. Four lines at most.
-- where else this character has it, and which other characters hold how many: "6 in your mail, Bigalt has 7."
local function Holdings(r)
    local parts = {}
    if (r.mail or 0) > 0 then parts[#parts + 1] = ("%s in your mail"):format(C.CountText(r.line, r.mail)) end
    local by = C.Alts and select(2, C.Alts(r.line))
    for _, a in ipairs(by or {}) do parts[#parts + 1] = ("%s has %s"):format(a.name, C.CountText(r.line, a.n)) end
    if #parts == 0 then return nil end
    local s = table.concat(parts, ", ") .. "."
    return s:sub(1, 1):upper() .. s:sub(2)
end

-- whole: the to-do in full when its cell cuts it
local function CheckTipLines(r, whole)
    local line = r.line
    local kind, how = C.How(line)
    local out = {}
    if whole then out[1] = { "To do: " .. whole .. ".", COL.ink } end
    local each = C.Charges(line)
    out[#out + 1] = { ("%s: %s for the night%s."):format(C.RuleText(line), C.CountText(line, r.need),
        each and (", %d in a new one"):format(each) or ""), INFO }
    local held = Holdings(r)
    if held then out[#out + 1] = { held, COL.ink } end
    if line.note then out[#out + 1] = { line.note, COL.dim } end
    if kind == "buy" then
        local last = {}
        if r.price then
            last[#last + 1] = ("%s each, %s."):format(C.Gold(r.price), r.live and "auction house now" or D.PRICE_FROM)
        end
        if C.ahOpen then last[#last + 1] = "Click to search it." end
        if #last > 0 then out[#out + 1] = { table.concat(last, " "), COL.ink } end
    else
        if how then out[#out + 1] = { how, COL.ink } end
        if (kind == "craft" or kind == "turnin") and r.buy > 0 then
            local mats = {}
            for _, m in ipairs(C.Mats(line, r.buy)) do mats[#mats + 1] = m.n .. " " .. m.name end
            local t = ("For %d: %s"):format(r.buy, table.concat(mats, ", "))
            if r.price then t = t .. (" (%s)"):format(C.Gold(r.price * r.buy)) end
            if C.ahOpen then t = t .. ". Click to search them." end
            out[#out + 1] = { t, COL.ink }
        end
    end
    local alt = {}
    for _, a in ipairs(C.AlsoHow(line)) do
        alt[#alt + 1] = ("%s: %s"):format(C.Name({ item = a.item }), KIND_DO[a.kind] or "buy it")
    end
    if #alt > 0 then out[#out + 1] = { "Or " .. table.concat(alt, "; or ") .. ".", COL.dim } end
    -- past four: the last two share a line
    while #out > 4 do
        local b = table.remove(out)
        out[#out][1] = out[#out][1] .. " " .. b[1]
    end
    return out
end

-- what a row sends to the auction house: the item, the materials of a made or turned-in one, nothing for a farmed one
local function SearchRow(r)
    if r.get == "buy" or r.get == nil then
        C.SearchOne(r.line)
        return
    end
    local names, qty = C.SearchList({ r })
    if #names > 0 then C.Search(names, qty) end
end

local function Cell(row, col, justify, size)
    local fs = Text(row, size or 12, COL.ink, justify or "RIGHT")
    fs:SetPoint("LEFT", col[1], 0)
    fs:SetWidth(col[2])
    return fs
end

-- On you: a quiet check when the buff is on, a clear Missing when it is not, nothing when it cannot be told
local function OnYouCell(row, col)
    local f = CreateFrame("Frame", nil, row)
    f:SetSize(col[2], 18)
    f:SetPoint("LEFT", col[1], 0)
    f.check = f:CreateTexture(nil, "OVERLAY")
    f.check:SetAtlas("checkmark-minimal")
    f.check:SetDesaturated(true)
    f.check:SetVertexColor(COL.dim[1], COL.dim[2], COL.dim[3], 1)
    f.check:SetSize(16, 16)
    f.check:SetPoint("CENTER", 0, 0)
    f.miss = Text(f, 11, BAD, "CENTER")
    f.miss:SetPoint("CENTER", 0, 0)
    f.miss:SetText("Missing")
    return f
end

local function SetOnYou(f, line)
    local s = NS.Buffs and NS.Buffs.State(line)
    f.state = s
    f.check:SetShown(s == "on")
    f.miss:SetShown(s == "off")
end

-- the clash a row's item is in, as the tooltip's last line
local function ClashLine(item)
    local c = st.clash and st.clash.byItem[item]
    if not c then return nil end
    return { c.text, c.soft and COL.faint or WARN_INK }
end

-- A row's tooltip: the item's own, then the row's lines. The mark joins the amount line when the row had no room
-- for it; a clash is the last line. Still four lines at most.
local function RowTip(owner, r, whole, extra, markShown)
    local base = CheckTipLines(r, whole)
    local mk = not markShown and not extra and C.Mark and C.Mark(r.line)
    if mk and base[1] then base[1] = { base[1][1] .. " Stacks as: " .. mk.text .. ".", base[1][2] } end
    local cl = ClashLine(r.line.item)
    if cl then
        base[#base + 1] = cl
        while #base > 4 do
            local b = table.remove(base)
            base[#base] = { base[#base][1] .. " " .. b[1], b[2] }
        end
    end
    local lines = {}
    for _, l in ipairs(extra or {}) do lines[#lines + 1] = l end
    for _, l in ipairs(base) do lines[#lines + 1] = l end
    ItemTip(owner, r.line.item, lines)
end

-- a text's words when its place cuts them, for the tooltip to give whole
local function CutWords(fs)
    local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
    local cut = (fs.IsTruncated and fs:IsTruncated()) or w > fs:GetWidth() + 0.01
    return cut and fs:GetText() or nil
end

-- Table: a tag's heading, or an item's row: box, icon, name and its mark, the columns, the to-do. lb.entries[i]
-- is { head = true, label, count, color } or { r = row }.
local function MakeCheckRow(sub, i, name, lb)
    local m = MODE[name]
    local row = AT.AddRow(sub, CHECK_H, function() return i <= lb.n end)
    row:EnableMouse(true)
    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetTexture(AT.WHITE)
    hl:SetAllPoints()
    hl:SetVertexColor(COL.sel[1], COL.sel[2], COL.sel[3], 1)
    RowArt(hl, "hover")
    Stripe(row, i)
    hl:Hide()
    row.head = MakeHead(row)
    local item = CreateFrame("Frame", nil, row)
    item:SetAllPoints()
    row.item = item
    row.box = AT.MakeCheckbox(item)
    row.box:SetPoint("LEFT", CK.box, 0)
    row.box:EnableMouse(false)
    row.icon = MakeIcon(item, 20)
    row.icon:SetPoint("LEFT", CK.icon, 0)
    row.name = Cell(item, CK.name, "LEFT")
    row.mark = MakeMark(item)
    for _, c in ipairs(Columns(name)) do
        if c.key == "onyou" then
            row.onyou = OnYouCell(item, c)
        else
            -- To do at 11: "Take 12 from the bank, turn in for 14" fits beside the On you column
            row[c.key] = c.key == "todo" and Cell(item, c, "LEFT", 11) or Cell(item, c, "RIGHT")
        end
    end
    row.sep = RowLine(item)
    row._sync = function()
        local e = lb.entries[i]
        row.r = e and e.r
        row._kind = e and (e.head and "head" or "row")
        if not e then return end
        row.sep:SetHeight(AT.Px(row))
        if e.head then
            item:Hide()
            SetHead(row.head, e)
            return
        end
        row.head:Hide()
        item:Show()
        local r = e.r
        local line = r.line
        local done = m.ticked(r)
        row.box:SetOn(done)
        item:SetAlpha(done and Look.doneAlpha or 1)
        SetIcon(row.icon, C.Icon(line))
        row.name:SetText(C.Name(line))
        Paint(row.name, done and Look.doneInk or QualityColor(C.Quality(line)) or COL.ink)
        NameMark(row.name, row.mark, line, CK.name[2])
        row.need:SetText(tostring(r.need))
        row.bags:SetText(tostring(r.bags))
        if row.bank then row.bank:SetText(r.bank and tostring(r.bank) or "-") end
        if row.onyou then SetOnYou(row.onyou, line) end
        row.cost:SetText((r.cost or 0) > 0 and C.GoldCell(r.cost) or "")
        local text, c = m.todo(r)
        row.todo:SetText(text)
        Paint(row.todo, c)
    end
    row:SetScript("OnEnter", function(self)
        if not self.r then return end
        hl:Show()
        RowTip(self, self.r, CutWords(self.todo), nil, self.mark:IsShown())
    end)
    row:SetScript("OnLeave", function()
        hl:Hide()
        GameTooltip:Hide()
    end)
    -- at the auction house a click searches this item
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and C.ahOpen and self.r then SearchRow(self.r) end
    end)
    return row
end

local function ProgressRow(pg, m)
    local row = AT.AddRow(pg, 30)
    local left = Text(row, 12)
    left:SetPoint("TOPLEFT", 10, -3)
    local right = Text(row, 11, COL.dim, "RIGHT")
    right:SetPoint("TOPRIGHT", -12, -4)
    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetPoint("BOTTOMLEFT", 10, 5)
    bar:SetPoint("BOTTOMRIGHT", -12, 5)
    bar:SetHeight(Look.barH or 4)
    bar:SetStatusBarTexture(Look.barTex or AT.WHITE)
    local fill = Look.bar or COL.fill
    bar:SetStatusBarColor(fill[1], fill[2], fill[3], 1)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(AT.WHITE)
    track:SetAllPoints()
    local tc = Look.track or COL.well
    track:SetVertexColor(tc[1], tc[2], tc[3], 1)
    row._sync = function()
        local s = st.sum
        local n = m.count(s)
        bar:SetMinMaxValues(0, math.max(1, s.total))
        bar:SetValue(n)
        if s.total == 0 then
            left:SetText("Nothing to carry tonight.")
            Paint(left, COL.dim)
        elseif n == s.total then
            left:SetText(("All %d %s."):format(s.total, m.where))
            Paint(left, GO)
        else
            left:SetText(("%d of %d %s"):format(n, s.total, m.where))
            Paint(left, COL.ink)
        end
        right:SetText(m.right(s))
    end
    row.left, row.right, row.bar = left, right, bar
    return row
end

local function HeaderRow(pg, name)
    local row = AT.AddRow(pg, 18, function() return C.Look() == "table" end)
    row.cells = {}
    -- a box row starts 3 in: the box's edge and the row's own inset
    local function Head(col, text, justify)
        local fs = Text(row, 11, COL.dim, justify or "RIGHT")
        fs:SetPoint("LEFT", col[1] + 3, 0)
        fs:SetWidth(col[2])
        fs:SetText(text)
        row.cells[#row.cells + 1] = fs
    end
    Head({ CK.box, CK.name[1] + CK.name[2] - CK.box }, "Item", "LEFT")
    for _, c in ipairs(Columns(name)) do
        Head(c, c.title, (c.key == "todo" and "LEFT") or (c.key == "onyou" and "CENTER") or nil)
    end
    return row
end

-- when the bank and the mailbox were last counted, or that they wait to be opened once
local function BankLine()
    local at = C.BankAt()
    local bank = at and ("Bank counted " .. When(at) .. ".") or "Open your bank once to count it."
    local mat = C.MailAt and C.MailAt()
    local mail = mat and ("Mail counted " .. When(mat) .. ".") or "Open your mailbox once to count it."
    return bank .. " " .. mail
end

-- the bank mover: what to say, whether it can act, and the press itself

local function Items(n) return n == 1 and "1 item" or (n .. " items") end

-- the word from the bank: what is moving now (the mover's status is the last finished run's), else while the bank
-- is open a refusal in red or how the last run ended
local function BankMessage()
    local B = NS.Bank
    if not B then return nil end
    local busy = B.Busy()
    if busy then
        return busy == "take" and "Taking from the bank." or "Depositing into your character bank.", INFO
    end
    if not C.bankOpen then return nil end
    if st.bankMsg then return st.bankMsg, BAD end
    local s = B.Status() or ""
    if s == "" then return nil end
    return s, COL.ink
end

local function BankReady()
    local B = NS.Bank
    return B ~= nil and C.bankOpen and not B.Busy()
end

local function BankTip(kind)
    local B = NS.Bank
    if not B then return nil end
    if not C.bankOpen then
        if kind == "take" then return "Open your bank to take what the night needs." end
        return "Open your bank to put this list's items into your character bank."
    end
    if B.Busy() then return "Moving items: wait for it to finish." end
    local list = C.Active()
    if kind == "take" then
        local n = B.ToTake(list) or 0
        if n > 0 then return ("Takes %s from the bank: what your bags are short of tonight."):format(Items(n)) end
        local s = C.Summary(C.Rows(list))
        if s.inBags == s.total then return "Your bags already hold the night." end
        return "The bank holds none of what your bags are short of."
    end
    local n = B.ToDeposit(list) or 0
    if n > 0 then return ("Puts %s of this list from your bags into your character bank."):format(Items(n)) end
    return "Nothing on this list is in your bags."
end

-- the bank's own tab and bar (ACS_BankUI.lua) follow the mover too
local function BankUISync()
    if NS.BankUI then NS.BankUI.Sync() end
end

local function BankAct(kind)
    AT.CloseDropdown()
    if not BankReady() then return end
    local B, list = NS.Bank, C.Active()
    local ok, why
    if kind == "take" then ok, why = B.Take(list) else ok, why = B.Deposit(list) end
    st.bankMsg = (not ok) and why or nil
    Refresh()
    BankUISync()
end

local function BankButton(parent, kind)
    local take = kind == "take"
    local b = AT.MakeSmallButton(parent, take and "Take for the night" or "Deposit all", take and 140 or 100)
    b:SetScript("OnClick", function() BankAct(kind) end)
    AT.Tooltip(b, take and "Take for the night" or "Deposit all", function() return BankTip(kind) end)
    return b
end

-- Stock: the bank line or the mover's word, Deposit all and the auction house search
local function StockFooter(pg)
    local row = AT.AddRow(pg, LAY.rowH + 4)
    local b = AT.MakeSmallButton(row, "Search missing", 130)
    b:SetPoint("RIGHT", -12, 0)
    local dep = BankButton(row, "deposit")
    dep:SetPoint("RIGHT", b, "LEFT", -8, 0)
    local bank = Text(row, 11, COL.dim)
    bank:SetPoint("LEFT", 10, 0)
    bank:SetPoint("RIGHT", dep, "LEFT", -10, 0)
    b:SetScript("OnClick", function()
        AT.CloseDropdown()
        C.Search(C.SearchList(st.rows))
    end)
    AT.Tooltip(b, "Auction house", function()
        if not C.ahOpen then return "Open the auction house to search what you still need." end
        return "Searches the auction house for what you still need."
    end)
    row._sync = function()
        local text, c = BankMessage()
        bank:SetText(text or BankLine())
        Paint(bank, c or COL.dim)
        Able(dep, BankReady())
        local any = false
        for _, r in ipairs(st.rows) do
            if r.missing > 0 then any = true break end
        end
        b:SetLabel(any and "Search missing" or "Search the list")
        Able(b, C.ahOpen and #st.rows > 0)
    end
    row.bank, row.button, row.deposit = bank, b, dep
    return row
end

-- Raid night: the bank line or the mover's word, Deposit all and Take for the night
local function RaidFooter(pg)
    local row = AT.AddRow(pg, LAY.rowH + 4)
    local take = BankButton(row, "take")
    take:SetPoint("RIGHT", -12, 0)
    local dep = BankButton(row, "deposit")
    dep:SetPoint("RIGHT", take, "LEFT", -8, 0)
    local bank = Text(row, 11, COL.dim)
    bank:SetPoint("LEFT", 10, 0)
    bank:SetPoint("RIGHT", dep, "LEFT", -10, 0)
    row._sync = function()
        local text, c = BankMessage()
        bank:SetText(text or BankLine())
        Paint(bank, c or COL.dim)
        local on = BankReady()
        Able(take, on)
        Able(dep, on)
    end
    row.bank, row.take, row.deposit = bank, take, dep
    return row
end

-- one checklist page: the same top sections on both, the table below its own
-- where an item is now, in one line: "6 in your bags, 12 in the bank"
local function Where(r)
    local parts = {}
    if r.bags > 0 then parts[#parts + 1] = C.CountText(r.line, r.bags) .. " in your bags" end
    if r.bank == nil then parts[#parts + 1] = "bank not counted"
    elseif r.bank > 0 then parts[#parts + 1] = C.CountText(r.line, r.bank) .. " in the bank" end
    if #parts == 0 then return "None in your bags or bank" end
    local w = table.concat(parts, ", ")
    return w:sub(1, 1):upper() .. w:sub(2)
end

-- beside a count of items: what it is out of, or the charges it is for
local function OfNeed(r)
    return (C.Charges(r.line) and "for " or "of ") .. C.CountText(r.line, r.need)
end

-- how many the page counts as had: the night's need once ticked
local function Have(r, name)
    if MODE[name].ticked(r) then return r.need end
    return math.min(name == STOCK and (r.bags + (r.bank or 0)) or r.bags, r.need)
end

-- a to-do's colour as a chip: its edge, fill and words
local function ChipLook(c)
    if Look.chipWash and (c == GO or c == BAD or c == INFO) then
        local fill, ink = ChipOn(c)
        return c, fill, ink
    end
    if c == GO then return GO, COL.go, COL.ink end
    if c == BAD then return BAD, COL.dangerFill, COL.dangerInk end
    if c == INFO then return INFO, COL.arcDeep, INFO end
    return COL.line2, COL.well, COL.dim
end

-- Progress rows: a bigger picture and the name with its mark, a have / need bar under it, where it is in one dim
-- line, and one chip for what to do. Tag headings as in the table.
local function MakeProgRow(sub, i, name, lb)
    local m = MODE[name]
    local row = AT.AddRow(sub, PROG_H, function() return i <= lb.n end)
    row:EnableMouse(true)
    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetTexture(AT.WHITE)
    hl:SetAllPoints()
    hl:SetVertexColor(COL.sel[1], COL.sel[2], COL.sel[3], 1)
    RowArt(hl, "hover")
    Stripe(row, i)
    hl:Hide()
    row.head = MakeHead(row)
    local item = CreateFrame("Frame", nil, row)
    item:SetAllPoints()
    row.item = item
    row.icon = MakeIcon(item, 26)
    row.icon:SetPoint("LEFT", 8, 0)
    row.name = Text(item, 12)
    row.name:SetPoint("TOPLEFT", 43, -3)
    row.mark = MakeMark(item)
    row.track = item:CreateTexture(nil, "ARTWORK")
    row.track:SetTexture(AT.WHITE)
    local tc = Look.track or COL.line
    row.track:SetVertexColor(tc[1], tc[2], tc[3], 1)
    row.track:SetPoint("TOPLEFT", 43, -22)
    row.track:SetSize(171, 4)
    row.fill = item:CreateTexture(nil, "ARTWORK", nil, 1)
    row.fill:SetTexture(AT.WHITE)
    row.fill:SetPoint("TOPLEFT", row.track, "TOPLEFT", 0, 0)
    row.fill:SetHeight(4)
    row.of = Text(item, 11)
    row.of:SetPoint("TOPLEFT", 222, -17)
    row.where = Text(item, 11, COL.dim)
    row.where:SetPoint("TOPLEFT", PROG_WHERE, -17)
    row.chip = CreateFrame("Frame", nil, item)
    row.chip:SetHeight(19)
    row.chip:SetPoint("RIGHT", -10, 0)
    AT.Skin(row.chip, COL.well, COL.line2)
    row.todo = Text(row.chip, 11, COL.ink, "CENTER")
    row.todo:SetPoint("CENTER", 0, 0)
    row.sep = RowLine(item)
    row._sync = function()
        local e = lb.entries[i]
        row.r = e and e.r
        row._kind = e and (e.head and "head" or "row")
        if not e then return end
        row.sep:SetHeight(AT.Px(row))
        if e.head then
            item:Hide()
            SetHead(row.head, e)
            return
        end
        row.head:Hide()
        item:Show()
        local r = e.r
        local have = Have(r, name)
        local done = m.ticked(r)
        item:SetAlpha(done and Look.doneAlpha or 1)
        SetIcon(row.icon, C.Icon(r.line))
        row.name:SetText(C.Name(r.line))
        Paint(row.name, done and Look.doneInk or QualityColor(C.Quality(r.line)) or COL.ink)
        NameMark(row.name, row.mark, r.line, 300)
        local c = done and GO or COL.arc
        row.fill:SetVertexColor(c[1], c[2], c[3], 1)
        local w = Snap(row.track, 171 * have / math.max(1, r.need))
        row.fill:SetWidth(math.max(w, 0.001))
        row.fill:SetShown(w > 0)
        row.of:SetText(("%d of %d"):format(have, r.need))
        row.where:SetText(Where(r))
        local at = math.max(PROG_WHERE, 222 + row.of:GetStringWidth() + 8)
        row.where:SetPoint("TOPLEFT", at, -17)
        local text, tc = m.todo(r)
        row.todo:SetText(text)
        local edge, fill, ink = ChipLook(tc)
        row.chip:SetBackdropColor(fill[1], fill[2], fill[3], 1)
        row.chip:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
        Paint(row.todo, ink)
        -- the chip ends before the words on its left; what it has no room for is in the tooltip
        row.todo:SetWidth(0)
        local want = math.ceil((row.todo.GetUnboundedStringWidth and row.todo:GetUnboundedStringWidth())
            or row.todo:GetStringWidth())
        local room = FULL_ROW - 2 - 4 - AT.ScrollExtra() - 10 - (at + row.where:GetStringWidth() + 8)
        local w2 = math.min(Snap(row.chip, want + 18), math.floor(room))
        row.chip:SetWidth(w2)
        if w2 < want + 18 then row.todo:SetWidth(w2 - 18) end
    end
    row:SetScript("OnEnter", function(self)
        if not self.r then return end
        hl:Show()
        RowTip(self, self.r, CutWords(self.todo), nil, self.mark:IsShown())
    end)
    row:SetScript("OnLeave", function()
        hl:Hide()
        GameTooltip:Hide()
    end)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and C.ahOpen and self.r then SearchRow(self.r) end
    end)
    return row
end

-- the groups by what to do, per page: the heading says the job, so a row shows only its amount
local GROUPS = {
    [STOCK] = { { key = "buy", title = "To buy", empty = "Nothing to buy." },
        { key = "bank", title = "In your bank", empty = "Nothing that only the bank covers." },
        { key = "bags", title = "In your bags", empty = "Nothing in your bags yet." } },
    [RAID] = { { key = "buy", title = "To buy", empty = "Nothing to buy." },
        { key = "bank", title = "Take from the bank", empty = "Nothing to take from the bank." },
        { key = "bags", title = "In your bags", empty = "Nothing in your bags yet." } },
}
local GROUP_INK = { buy = BAD, bank = INFO, bags = GO }

local function GroupOf(r, name)
    if not MODE[name].ticked(r) then return r.buy > 0 and "buy" or "bank" end
    return (name == STOCK and r.bags < r.need) and "bank" or "bags"
end

-- Grouped: a group's heading, an empty group's words, or a row: its amount and a few words (a done row compact)
local function MakeGroupRow(sub, i, name, lb)
    local row = AT.AddRow(sub, GROUP_H, function() return i <= lb.n end)
    row:EnableMouse(true)
    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetTexture(AT.WHITE)
    hl:SetAllPoints()
    hl:SetVertexColor(COL.sel[1], COL.sel[2], COL.sel[3], 1)
    RowArt(hl, "hover")
    Stripe(row, i)
    hl:Hide()
    row.head = MakeHead(row)
    row.emptyText = Text(row, 11, COL.faint)
    row.emptyText:SetPoint("LEFT", 32, 0)
    local item = CreateFrame("Frame", nil, row)
    item:SetAllPoints()
    row.item = item
    row.icon = MakeIcon(item, 19)
    row.name = Text(item, 12)
    row.amount = Text(item, 13, COL.ink, "RIGHT")
    row.amount:SetPoint("RIGHT", -12, 0)
    row.check = item:CreateTexture(nil, "OVERLAY")
    row.check:SetAtlas("checkmark-minimal")
    row.check:SetDesaturated(true)
    row.check:SetVertexColor(GO[1], GO[2], GO[3], 1)
    row.check:SetSize(12, 12)
    row.note = Text(item, 10, COL.dim, "RIGHT")
    row.note:SetPoint("RIGHT", row.amount, "LEFT", -7, 0)
    row.sep = RowLine(item)
    row._sync = function()
        local e = lb.entries[i]
        row.r = e and e.r
        row._kind = e and (e.head and "head" or (e.empty and "empty" or "row"))
        if not e then return end
        row.sep:SetHeight(AT.Px(row))
        row.head:SetShown(e.head == true)
        row.emptyText:SetShown(e.empty ~= nil)
        if e.head then
            item:Hide()
            SetHead(row.head, e)
            return
        end
        if e.empty then
            item:Hide()
            row.emptyText:SetText(e.empty)
            return
        end
        item:Show()
        local r, compact = e.r, e.compact
        local s = compact and 14 or 19
        row.icon:SetSize(s, s)
        row.icon.tex:SetAllPoints()
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", compact and 14 or 10, 0)
        row.icon:SetAlpha(compact and 0.7 or 1)
        SetIcon(row.icon, C.Icon(r.line))
        row.name:SetFont(AT.FONT, compact and 11 or 12, "")
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", compact and 36 or 38, 0)
        row.name:SetText(C.Name(r.line))
        Paint(row.name, compact and COL.dim or (QualityColor(C.Quality(r.line)) or COL.ink))
        row.amount:SetFont(AT.FONT, compact and 11 or 13, "")
        row.amount:ClearAllPoints()
        row.amount:SetPoint("RIGHT", compact and -30 or -12, 0)
        row.amount:SetText(e.amount)
        Paint(row.amount, e.amountInk)
        row.note:SetText(e.note or "")
        row.check:ClearAllPoints()
        row.check:SetPoint("RIGHT", -12, 0)
        row.check:SetShown(compact == true)
    end
    row:SetScript("OnEnter", function(self)
        if not self.r then return end
        hl:Show()
        RowTip(self, self.r)
    end)
    row:SetScript("OnLeave", function()
        hl:Hide()
        GameTooltip:Hide()
    end)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and C.ahOpen and self.r then SearchRow(self.r) end
    end)
    return row
end

-- Icon grid: a row of up to six cards, each the picture with its count over it and the name, a green edge once
-- covered and red until then. The tooltip carries what the card leaves out: what to do, where it is, its mark.
local function MakeGridRow(sub, i, name, lb)
    local m = MODE[name]
    local row = AT.AddRow(sub, CARD_H + CARD_GAP, function() return i <= lb.n end)
    row.cards = {}
    for k = 1, CARDS do
        local card = CreateFrame("Button", nil, row)
        local w = Snap(sub, CARD_W)
        card:SetSize(w, CARD_H)
        card:SetPoint("TOPLEFT", 3 + (k - 1) * (w + Snap(sub, CARD_GAP)), 0)
        AT.Skin(card, COL.box, BAD)
        card.icon = MakeIcon(card, 51)
        card.icon:SetPoint("TOP", 0, -10)
        card.count = card:CreateFontString(nil, "OVERLAY")
        card.count:SetFont(AT.FONT, 12, "OUTLINE")
        card.count:SetPoint("BOTTOMRIGHT", card.icon, "BOTTOMRIGHT", -2, 2)
        card.name = Text(card, 11, COL.ink, "CENTER")
        card.name:SetWordWrap(true)
        card.name:SetPoint("TOPLEFT", 5, -72)
        card.name:SetPoint("TOPRIGHT", -5, -72)
        card.name:SetHeight(CARD_NAME_H)
        card.name:SetJustifyV("TOP")
        card:SetScript("OnEnter", function(self)
            local r = self.r
            if not r then return end
            card:SetBackdropColor(COL.sel[1], COL.sel[2], COL.sel[3], 1)
            local text, c = m.todo(r)
            local extra = { { text, c }, { ("Need %s. %s."):format(C.CountText(r.line, r.need), Where(r)), COL.ink } }
            local mk = C.Mark and C.Mark(r.line)
            if mk then extra[#extra + 1] = { "Stacks as: " .. mk.text, mk.assumed and COL.faint or COL.dim } end
            RowTip(self, r, nil, extra)
        end)
        card:SetScript("OnLeave", function()
            card:SetBackdropColor(COL.box[1], COL.box[2], COL.box[3], 1)
            GameTooltip:Hide()
        end)
        card:SetScript("OnClick", function(self)
            if C.ahOpen and self.r then SearchRow(self.r) end
        end)
        row.cards[k] = card
    end
    row._sync = function()
        local e = lb.entries[i]
        for k, card in ipairs(row.cards) do
            local r = e and e.rows[k]
            card.r = r
            card:SetShown(r ~= nil)
            if r then
                local done = m.ticked(r)
                SetIcon(card.icon, C.Icon(r.line))
                card.count:SetText(("%d/%d"):format(Have(r, name), r.need))
                -- the count sits on the picture
                Paint(card.count, OnDark(done and GO or COL.ink))
                card.name:SetText(C.Name(r.line))
                local edge = done and GO or BAD
                card:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
            end
        end
    end
    return row
end

-- the tag chips over the list: all, or one tag; one choice shared by every surface
local function ChipRow(pg)
    local row = AT.AddRow(pg, CHIP_H)
    row.chips = {}
    local keys = { "all" }
    for _, t in ipairs(C.TAGS) do keys[#keys + 1] = t.key end
    for k, key in ipairs(keys) do
        local b = CreateFrame("Button", nil, row)
        b:SetHeight(18)
        AT.Skin(b, COL.well, COL.line2)
        b.fs = Text(b, 11, COL.dim, "CENTER")
        b.fs:SetPoint("CENTER", 0, 0)
        b.key = key
        b:SetScript("OnClick", function()
            AT.CloseDropdown()
            C.SetTagShown(key)
        end)
        row.chips[k] = b
    end
    row._sync = function()
        local n = C.TagCounts(st.rows)
        local shown = C.TagShown()
        local x = 10
        for _, b in ipairs(row.chips) do
            local t = b.key ~= "all" and C.Tag(b.key) or nil
            b.fs:SetText(("%s %d"):format(t and t.name or "All", n[b.key] or 0))
            local w = Snap(b, b.fs:GetStringWidth() + 18)
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("LEFT", x, 0)
            x = x + w + 6
            local on = shown == b.key
            local c = t and TagInk(t) or COL.arc
            local fill, ink = ChipOn(c)
            local f = on and fill or COL.well
            local e = on and c or COL.line2
            b:SetBackdropColor(f[1], f[2], f[3], 1)
            b:SetBackdropBorderColor(e[1], e[2], e[3], 1)
            Paint(b.fs, on and ink or COL.dim)
        end
    end
    return row
end

-- one line of the clashes over the list: two asked of one slot, or of one cooldown every pull
local function WarnRow(pg, k)
    local row = AT.AddRow(pg, WARN_H, function() return st.clash ~= nil and st.clash.shown[k] ~= nil end)
    row.bang = Text(row, 12, WARN_INK, "CENTER")
    row.bang:SetPoint("LEFT", 12, 0)
    row.bang:SetWidth(10)
    row.bang:SetText("!")
    row.fs = Text(row, 11, WARN_INK)
    row.fs:SetPoint("LEFT", 28, 0)
    row.fs:SetPoint("RIGHT", -10, 0)
    -- many items in one clash: the line ends in dots and its tooltip gives it whole
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        local whole = CutWords(self.fs)
        if not whole then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(whole, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row._sync = function()
        local c = st.clash and st.clash.shown[k]
        if not c then return end
        row.fs:SetText(c.text)
        local ink = c.soft and COL.faint or WARN_INK
        Paint(row.fs, ink)
        Paint(row.bang, ink)
    end
    return row
end

-- what each look's box shows, built before the page lays out: headings and rows, groups, or rows of cards
local function Entries(name, look, groups, shown)
    local m = MODE[name]
    local out = {}
    if look == "table" or look == "progress" then
        local h = look == "table" and CHECK_H or PROG_H
        for _, g in ipairs(groups) do
            local n = 0
            for _, r in ipairs(g.rows) do if m.ticked(r) then n = n + 1 end end
            out[#out + 1] = { head = true, h = HEAD_H, label = g.tag.name, color = TagInk(g.tag),
                count = ("%d of %d"):format(n, #g.rows) }
            for _, r in ipairs(g.rows) do out[#out + 1] = { r = r, h = h } end
        end
        return out, #shown + #C.TAGS
    end
    if look == "grouped" then
        for _, g in ipairs(GROUPS[name]) do
            local mine = {}
            for _, r in ipairs(shown) do if GroupOf(r, name) == g.key then mine[#mine + 1] = r end end
            out[#out + 1] = { head = true, h = GROUP_HEAD_H, label = g.title, labelInk = COL.ink,
                color = GROUP_INK[g.key], count = ("(%d)"):format(#mine) }
            if #mine == 0 then out[#out + 1] = { empty = g.empty, h = COMPACT_H } end
            for _, r in ipairs(mine) do
                local done = m.ticked(r)
                local e = { r = r, compact = done, h = done and COMPACT_H or GROUP_H }
                if done then
                    e.amount = ("%d/%d"):format(Have(r, name), r.need)
                    e.amountInk = COL.dim
                    if name == STOCK and g.key == "bank" then e.note = Where(r) end
                elseif g.key == "buy" then
                    e.amount, e.amountInk = tostring(r.buy), BAD
                    local notes = { OfNeed(r) }
                    if name == RAID and (r.fromBank or 0) > 0 then notes[#notes + 1] = r.fromBank .. " from the bank first" end
                    if r.price then notes[#notes + 1] = C.Gold(r.price * r.buy) end
                    e.note = table.concat(notes, ", ")
                else
                    e.amount, e.amountInk = tostring(r.fromBank or 0), INFO
                    e.note = OfNeed(r)
                end
                out[#out + 1] = e
            end
        end
        return out, #shown + 2 * #GROUPS[name]
    end
    for k = 1, #shown, CARDS do
        local rows = {}
        for j = k, math.min(k + CARDS - 1, #shown) do rows[#rows + 1] = shown[j] end
        out[#out + 1] = { rows = rows, h = CARD_H + CARD_GAP }
    end
    return out, #out
end

-- one checklist page: the same top sections on both, the list in the look picked below its own strip
local function BuildChecklist(pg, name)
    local v = {}
    ui[name == STOCK and "stock" or "raid"] = v
    v.boxes = {}
    pg._before = function()
        st.rows = C.Rows()
        local groups = C.ByTag(st.rows)
        local shown = {}
        for _, g in ipairs(groups) do for _, r in ipairs(g.rows) do shown[#shown + 1] = r end end
        st.shown = shown
        st.sum = C.Summary(shown)
        st.clash = C.Clashes and C.Clashes(C.Active()) or nil
        local look = C.Look()
        local lb = v.boxes[look]
        local entries, reserve = Entries(name, look, groups, shown)
        lb.Show(entries, reserve)
        local warns = st.clash and #st.clash.shown or 0
        lb.Height(LIST_ROOM - CHIP_H - warns * WARN_H - (look == "table" and 18 or 0))
    end
    AT.Section(pg, "Your list", { side = "L" })
    v.list = ListPicker(pg, "List")
    v.edit = AT.RowButton(pg, "Edit list", function() NS.Open("Lists") end, nil, 90, "Items")
    v.look = AT.RowDropdown(pg, win, "Look", C.Look, function(key) C.SetLook(key) end, function() return LOOKS end)
    AT.Section(pg, "The night", { side = "R" })
    v.hrs = NightRow(pg, "Hours", "hrs", "How long the raid night runs, in hours.")
    v.pulls = NightRow(pg, "Pulls", "pulls", "Boss pulls in the night, wipes included.")
    v.deaths = NightRow(pg, "Deaths", "deaths", "Deaths in the night: each takes another of what a death takes off.")

    AT.Section(pg, MODE[name].title)
    v.progress = ProgressRow(pg, MODE[name])
    v.chips = ChipRow(pg)
    v.warns = { WarnRow(pg, 1), WarnRow(pg, 2), WarnRow(pg, 3) }
    v.header = HeaderRow(pg, name)
    local MAKE = { table = MakeCheckRow, progress = MakeProgRow, grouped = MakeGroupRow, grid = MakeGridRow }
    for _, l in ipairs(LOOKS) do
        local key = l.value
        local lb = EntryBox(pg, function(sub, i, box) return MAKE[key](sub, i, name, box) end,
            function() return C.Look() == key end)
        v.boxes[key] = lb
        if key == "grid" then
            -- the cards stand on the page: no well behind them
            -- where the page has art under it, the art shows through
            local a = Look.pageShows and 0 or 1
            lb.box:SetBackdropColor(COL.bg[1], COL.bg[2], COL.bg[3], a)
            lb.box:SetBackdropBorderColor(COL.bg[1], COL.bg[2], COL.bg[3], a)
            lb.sub._bg:SetVertexColor(COL.bg[1], COL.bg[2], COL.bg[3], a)
            if lb.box.artBg then
                lb.box.artBg:Hide()
                lb.box.artEdge:Hide()
            end
        end
        local go = AT.MakeSmallButton(lb.box, "Add items", 100)
        go:SetPoint("TOP", lb.empty, "BOTTOM", 0, -10)
        go:SetFrameLevel(lb.sub:GetFrameLevel() + 5)
        go:SetScript("OnClick", function() NS.Open("Lists") end)
        lb.emptyButton = go
        lb.holder._sync = function()
            local list = C.Active()
            local none = #st.rows == 0
            local hidden = not none and #st.shown == 0
            lb.empty:SetShown(none or hidden)
            go:SetShown(none and (list == nil or #list.lines == 0))
            if hidden then
                local t = C.Tag(C.TagShown())
                lb.empty:SetText(("Nothing tagged %s on this list."):format(t and t.name or ""))
            elseif list and #list.lines > 0 then
                lb.empty:SetText("Nothing on this list is needed for this night.")
            else
                lb.empty:SetText("This list has no items yet.")
            end
        end
    end
    -- the table's box keeps its old name: the tests and the tooltip code reach its rows there
    v.check = v.boxes.table
    v.footer = name == STOCK and StockFooter(pg) or RaidFooter(pg)
end

-- the list editor

-- A template's words in its class's dropdown: the class is picked already, so it goes; the spec stays only when the
-- class has templates for more than one.
-- "Elemental: Kill night": the picker lists only the 4 minute counts, so the boss length goes; the + Add list tooltip
-- has the whole name
local function TemplateText(t, specs)
    if t.class == "Any" then return t.name end
    local list = t.base and t.base.list
    local rest = list or (t.name:match("^[^:]+:%s*(.+)$") or t.name)
    if specs > 1 and t.spec then
        -- "Enhancement: Raid night", never "Enhancement: Enh Raid night"; a list named with the whole spec keeps
        -- its name: "Elemental: Elemental bosses"
        local short, after = rest:match("^(%a+)%s+(.+)$")
        if short and #short >= 3 and #short < #t.spec and t.spec:lower():sub(1, #short) == short:lower() then
            rest = after
        end
        return t.spec .. ": " .. rest
    end
    return rest
end

local function ClassItems()
    local items = {}
    for _, c in ipairs(C.TemplateClasses()) do items[#items + 1] = { value = c, text = c, raw = true } end
    return items
end

local function TemplateItems()
    local items, specs, seen = {}, 0, {}
    local list = C.ClassTemplates(st.tplClass)
    for _, t in ipairs(list) do
        if t.spec and not seen[t.spec] then
            seen[t.spec] = true
            specs = specs + 1
        end
    end
    for _, t in ipairs(list) do items[#items + 1] = { value = t.id, text = TemplateText(t, specs), raw = true } end
    return items
end

-- a class picked: its first template
local function PickClass(class)
    st.tplClass = class
    local first = C.ClassTemplates(class)[1]
    st.tpl = first and first.id
end

local function SetStatus(text, c)
    st.status = text and { text, c or COL.dim } or nil
end

local function AddItem(v)
    local list = C.Active()
    if not list then return end
    local line, why = C.AddItem(list, v)
    if line then
        st.sel, st.otherMins = line, false
        SetStatus("Added " .. C.Name(line) .. ".", GO)
        if ui.addBox then
            ui.addBox:SetText("")
            ui.addBox:ClearFocus()
        end
    else
        SetStatus(why or "Not an item ID.", BAD)
    end
    Refresh()
end
ui.AddItem = AddItem

-- an item held on the cursor, dropped on the slot or clicked onto it
local function TakeCursor()
    local kind, id = GetCursorInfo()
    if kind ~= "item" or not id then return end
    ClearCursor()
    AddItem(id)
end

-- IDs typed, and the IDs of item links pasted or shift-clicked in, in the order they stand
local function ParseIds(text)
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|Hitem:(%d+)[^|]*|h.-|h", " %1 "):gsub("|H.-|h.-|h", " ")
    local ids = {}
    for id in text:gmatch("%d+") do ids[#ids + 1] = id end
    return ids
end

local function IsConsumable(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(f) ~= "function" then return false end
    local _, _, _, _, _, class, sub = f(id)
    return class == 0 or (class == 7 and sub == 2)
end

-- the backpack, the four bags and the reagent bag
local BAGS = { 0, 1, 2, 3, 4, 5 }

-- consumables in the bags that the list does not hold yet, in bag order
local function BagCandidates(list)
    local out, seen = {}, {}
    for _, bag in ipairs(BAGS) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not seen[id] then
                seen[id] = true
                if IsConsumable(id) and not (list and C.LineOf(list, id)) then
                    out[#out + 1] = { id = id, icon = info.iconFileID, quality = info.quality }
                end
            end
        end
    end
    return out
end

local function MoveButton(row, dir)
    local b = AT.MakeQuietButton(row, "", 18)
    b:SetSize(18, 18)
    local chev = AT.MakeChevron(b)
    chev:SetPoint("CENTER", 0, 0)
    chev:SetDir(dir)
    return b
end

-- A line of the list being edited, under its tag's heading: icon, name and its mark, how many it takes, a ! when it
-- clashes with another line, then move and remove. lb.entries[i] is a heading or { line, index, prev, next }:
-- up and down move a line past the next one of its own tag.
local function MakeItemRow(sub, i, lb)
    local row = AT.AddRow(sub, ITEM_H, function() return i <= lb.n end)
    row:EnableMouse(true)
    local selBg = row:CreateTexture(nil, "BACKGROUND")
    selBg:SetTexture(AT.WHITE)
    selBg:SetAllPoints()
    selBg:SetVertexColor(COL.sel[1], COL.sel[2], COL.sel[3], 1)
    RowArt(selBg, "select")
    local hl = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    hl:SetTexture(AT.WHITE)
    hl:SetAllPoints()
    hl:SetVertexColor(HOVER[1], HOVER[2], HOVER[3], 0.6)
    RowArt(hl, "hover")
    Stripe(row, i)
    hl:Hide()
    row.head = MakeHead(row)
    local item = CreateFrame("Frame", nil, row)
    item:SetAllPoints()
    row.item = item
    local mark = item:CreateTexture(nil, "ARTWORK")
    mark:SetTexture(AT.WHITE)
    mark:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    mark:SetPoint("TOPLEFT", 0, 0)
    mark:SetPoint("BOTTOMLEFT", 0, 0)
    mark:SetWidth(2)
    row.icon = MakeIcon(item, 28)
    row.icon:SetPoint("LEFT", 6, 0)
    row.remove = AT.MakeQuietButton(item, "x", 18)
    row.remove:SetSize(18, 18)
    row.remove:SetPoint("RIGHT", -RIGHT_PAD, 0)
    row.down = MoveButton(item, "down")
    row.down:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
    row.up = MoveButton(item, "up")
    row.up:SetPoint("RIGHT", row.down, "LEFT", -4, 0)
    -- on the name's line, so the amount line keeps its width
    row.clash = CreateFrame("Frame", nil, item)
    row.clash:SetSize(12, 14)
    row.clash:SetPoint("TOPRIGHT", row.up, "TOPLEFT", -4, 6)
    row.clash.fs = Text(row.clash, 12, WARN_INK, "CENTER")
    row.clash.fs:SetAllPoints()
    row.clash.fs:SetText("!")
    row.clash:EnableMouse(true)
    row.clash:SetScript("OnEnter", function(self)
        local c = row.line and st.listClash and st.listClash.byItem[row.line.item]
        if not c then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(c.text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row.clash:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- the row: the box's edges, the page's row insets and the scroll bar's extra width
    local rowW = HALF_ROW - 2 - 4 - AT.ScrollExtra()
    local textW = rowW - 42 - (RIGHT_PAD + 3 * 18 + 2 * 4 + 8)
    -- the name leaves room for the clash mark on its line
    local nameW = textW - 16
    row.name = Text(item, 12)
    row.name:SetPoint("TOPLEFT", 42, -5)
    row.name:SetWidth(nameW)
    row.mark = MakeMark(item)
    row.rule = Text(item, 11, COL.dim)
    row.rule:SetPoint("BOTTOMLEFT", 42, 5)
    row.rule:SetWidth(textW)
    row.sep = RowLine(item)
    row._sync = function()
        local e = lb.entries[i]
        row.line = e and e.line
        row._kind = e and (e.head and "head" or "row")
        if not e then return end
        row.sep:SetHeight(AT.Px(row))
        if e.head then
            item:Hide()
            selBg:Hide()
            SetHead(row.head, e)
            return
        end
        row.head:Hide()
        item:Show()
        local line = e.line
        SetIcon(row.icon, C.Icon(line))
        row.name:SetText(C.Name(line))
        Paint(row.name, QualityColor(C.Quality(line)) or COL.ink)
        NameMark(row.name, row.mark, line, nameW)
        row.rule:SetText(C.RuleText(line))
        local on = line == st.sel
        selBg:SetShown(on)
        mark:SetShown(on)
        local c = st.listClash and st.listClash.byItem[line.item]
        row.clash:SetShown(c ~= nil)
        if c then Paint(row.clash.fs, c.soft and COL.faint or WARN_INK) end
        Able(row.up, e.prev ~= nil)
        Able(row.down, e.next ~= nil)
    end
    row.up:SetScript("OnClick", function()
        local e = lb.entries[i]
        if e and e.prev then C.MoveLine(C.Active(), e.index, e.prev) end
    end)
    row.down:SetScript("OnClick", function()
        local e = lb.entries[i]
        if e and e.next then C.MoveLine(C.Active(), e.index, e.next) end
    end)
    row.remove:SetScript("OnClick", function()
        local list, e = C.Active(), lb.entries[i]
        if not (list and e and e.index) then return end
        if list.lines[e.index] == st.sel then st.sel = nil end
        C.RemoveLine(list, e.index)
    end)
    AT.Tooltip(row.remove, "Remove", "Takes this item off the list.")
    row:SetScript("OnEnter", function(self)
        if not self.line then return end
        hl:Show()
        ItemTip(self, self.line.item, { { "Click to set how many a night takes.", COL.arc } })
    end)
    row:SetScript("OnLeave", function()
        hl:Hide()
        GameTooltip:Hide()
    end)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and self.line then Select(self.line) end
    end)
    return row
end

-- the edited list's lines under their tags' headings, each with the lines of its own tag before and after it
local function ItemEntries(list)
    local out, pseudo = {}, {}
    for k, l in ipairs(list and list.lines or {}) do pseudo[#pseudo + 1] = { line = l, index = k, tag = C.LineTag(l) } end
    for _, g in ipairs(C.ByTag(pseudo, "all")) do
        out[#out + 1] = { head = true, h = HEAD_H, label = g.tag.name, color = TagInk(g.tag), count = tostring(#g.rows) }
        for k, x in ipairs(g.rows) do
            out[#out + 1] = { line = x.line, index = x.index, h = ITEM_H,
                prev = g.rows[k - 1] and g.rows[k - 1].index, next = g.rows[k + 1] and g.rows[k + 1].index }
        end
    end
    return out, #pseudo + #C.TAGS
end

-- the slot an item is dropped on, the ID box and its Add button
local function AddRow(pg)
    local row = AT.AddRow(pg, 32)
    local slot = CreateFrame("Button", nil, row, "BackdropTemplate")
    slot:SetSize(30, 30)
    slot:SetPoint("LEFT", 10, 0)
    AT.Skin(slot, COL.well, COL.line2)
    local plus = Text(slot, 16, COL.faint, "CENTER")
    plus:SetPoint("CENTER", 0, 0)
    plus:SetText("+")
    slot:SetScript("OnReceiveDrag", TakeCursor)
    slot:SetScript("OnClick", TakeCursor)
    slot:SetScript("OnEnter", function() slot:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1) end)
    slot:SetScript("OnLeave", function() slot:SetBackdropBorderColor(COL.line2[1], COL.line2[2], COL.line2[3], 1) end)
    AT.Tooltip(slot, "Drop an item here", "Drag a consumable from your bags onto this box to add it.")
    local box = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    box:SetSize(180, 20)
    box:SetPoint("LEFT", slot, "RIGHT", 8, 0)
    AT.Skin(box, COL.well)
    if Look.Field then Look.Field(box) end
    box:SetFont(AT.FONT, 11, "")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    box:SetAutoFocus(false)
    local hint = Text(box, 11, COL.faint)
    hint:SetPoint("LEFT", 6, 0)
    hint:SetText("Item ID or shift-click")
    box:SetScript("OnTextChanged", function(self) hint:SetShown((self:GetText() or "") == "") end)
    box:SetScript("OnEnterPressed", function(self) AddItem(self:GetText()) end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function()
        box:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1)
    end)
    box:SetScript("OnEditFocusLost", function()
        box:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1)
    end)
    AT.Tooltip(box, "Add by item ID", "Type an item ID, or click here and shift-click an item in your bags.")
    local add = AT.MakeGoButton(row, "+ Add", 60)
    add:SetPoint("LEFT", box, "RIGHT", 8, 0)
    add:SetScript("OnClick", function() AddItem(box:GetText()) end)
    ui.slot, ui.addBox, ui.addButton = slot, box, add
    return row
end

-- consumables in the bags that are not on the list, as icons to click
local function BagRow(pg)
    local size, gap = Snap(pg, BAG_ICON), Snap(pg, BAG_GAP)
    local step = size + gap
    local per = math.max(1, math.floor((HALF_ROW - 20 + gap) / step))
    local row = AT.AddRow(pg, 16 + BAG_LINES * step)
    local label = Text(row, 11, COL.dim)
    label:SetPoint("TOPLEFT", 10, -2)
    label:SetText("In your bags: click one to add it")
    local empty = Text(row, 11, COL.faint)
    empty:SetPoint("TOPLEFT", 10, -20)
    empty:SetText("Nothing new in your bags to add.")
    local icons = {}
    local function Icon(k)
        local b = icons[k]
        if b then return b end
        b = CreateFrame("Button", nil, row)
        b:SetSize(size, size)
        b:SetPoint("TOPLEFT", 10 + ((k - 1) % per) * step, -16 - math.floor((k - 1) / per) * step)
        b.icon = MakeIcon(b, size)
        b.icon:SetPoint("TOPLEFT", 0, 0)
        b:SetScript("OnClick", function(self) if self.id then AddItem(self.id) end end)
        b:SetScript("OnEnter", function(self)
            if self.id then ItemTip(self, self.id, { { "Click to add it to this list.", COL.arc } }) end
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        icons[k] = b
        return b
    end
    row._sync = function()
        local n = math.min(#st.bag, per * BAG_LINES)
        for k = 1, n do
            local c, b = st.bag[k], Icon(k)
            b.id = c.id
            SetIcon(b.icon, c.icon)
            b:Show()
        end
        for k = n + 1, #icons do
            icons[k].id = nil
            icons[k]:Hide()
        end
        empty:SetShown(n == 0)
    end
    row.icons, row.empty, row.per = icons, empty, per
    return row
end

local function StatusRow(pg)
    local row = AT.AddRow(pg, 18)
    local fs = Text(row, 11, COL.dim)
    fs:SetPoint("LEFT", 10, 0)
    row._sync = function()
        local s = st.status
        fs:SetText(s and s[1] or "")
        if s then Paint(fs, s[2]) end
    end
    row.fs = fs
    return row
end

-- List updates: what a list's template, or a pasted list string, has for the list, ticked and taken in a dialog of
-- its own over the main window, the main window dimmed behind it.
local Upd = {}
do
    local DLG_W, DLG_H = 548, 428
    local ROW_H, CTRL_X = 34, 43
    local BOX_TPL, BOX_IMPORT = 246, 214
    -- from the left of a row in the box: the tick, the icon, the name with its kind under it, Now and Update
    local TICK_X, ICON_X, NAME_X, NAME_W, NOW_X, NOW_W, NEW_X = 3, 25, 59, 180, 245, 128, 382
    local MARK = "  |cffffd100!|r"
    local S = {}
    local dlg, body, lb

    -- a kind's words and edge: the look's own, else its role's colour on a darker edge
    local function KindInk(key)
        local k = Look.kinds and Look.kinds[key]
        if k then return k[1], k[2] end
        local c = (key == "New" and GO) or (key == "Removed" and BAD) or (key == "yours" and INFO) or WARN_INK
        return c, { c[1] * 0.55, c[2] * 0.55, c[3] * 0.55 }
    end

    local function FromItems()
        local items = {}
        local t = S.list and C.UpdateSource(S.list)
        if t then items[1] = { value = "tpl", text = t, raw = true } end
        items[#items + 1] = { value = "import", text = "An import string" }
        return items
    end

    function Upd.Refresh()
        if not (dlg and dlg:IsShown() and S.rows) then return end
        local entries = {}
        for i = 1, #S.rows do entries[i] = { h = ROW_H, i = i } end
        lb.Show(entries)
        lb.Height(S.src == "import" and BOX_IMPORT or BOX_TPL)
        local text, ink = nil, COL.dim
        if #S.rows == 0 then
            if S.src ~= "import" then text = "Your list has everything its template has."
            elseif S.why then text, ink = S.why, BAD
            elseif Trim(S.text) == "" then text = "Paste a list's string above."
            else text = "This list already matches that string." end
        end
        lb.empty:SetText(text or "")
        Paint(lb.empty, ink)
        lb.empty:SetShown(text ~= nil)
        Able(S.take, #S.rows > 0)
        PageRefresh(body)
        SnapLines({ S.band })
    end

    -- the rows again, each with its own first tick: from the template, or from the pasted string on every change
    function Upd.Reload()
        if S.loading or not (dlg and S.list) then return end
        S.text = S.src == "import" and (S.paste:GetText() or "") or nil
        local rows, why
        if S.text and Trim(S.text) == "" then rows = {}
        else rows, why = C.UpdateRows(S.list, S.text) end
        S.rows, S.why, S.ticks = rows or {}, why, {}
        for i, r in ipairs(S.rows) do S.ticks[i] = r.tick and true or false end
        Upd.Refresh()
    end

    local function TickAll(onlyNew)
        for i, r in ipairs(S.rows or {}) do S.ticks[i] = (not onlyNew) or r.kind == "New" end
        Upd.Refresh()
    end

    local function MakeRow(sub, i)
        local row = AT.AddRow(sub, ROW_H, function() return i <= lb.n end)
        row:EnableMouse(true)
        Stripe(row, i)
        local hl = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        hl:SetTexture(AT.WHITE)
        hl:SetAllPoints()
        hl:SetVertexColor(HOVER[1], HOVER[2], HOVER[3], 0.6)
        RowArt(hl, "hover")
        hl:Hide()
        row.tick = AT.MakeCheckbox(row)
        row.tick:SetPoint("LEFT", TICK_X, 0)
        row.icon = MakeIcon(row, 28)
        row.icon:SetPoint("LEFT", ICON_X, 0)
        row.name = Text(row, 12)
        row.name:SetPoint("TOPLEFT", NAME_X, -4)
        row.name:SetWidth(NAME_W)
        row.kind = CreateFrame("Frame", nil, row, "BackdropTemplate")
        row.kind:SetHeight(14)
        row.kind:SetPoint("TOPLEFT", NAME_X, -18)
        AT.Skin(row.kind, COL.well, COL.line2)
        row.kind.fs = Text(row.kind, 10, COL.dim, "CENTER")
        row.kind.fs:SetPoint("CENTER", 0, 0)
        -- Now and Update wrap to two lines in their columns, as long names and rules need
        local function Column(x, w)
            local fs = Text(row, 11, COL.dim)
            fs:SetPoint("LEFT", x, 0)
            fs:SetWidth(w)
            fs:SetWordWrap(true)
            fs:SetMaxLines(2)
            return fs
        end
        row.now = Column(NOW_X, NOW_W)
        row.new = Column(NEW_X, S.newW)
        row.sep = RowLine(row)
        row._sync = function()
            local e = lb.entries[i]
            local r = e and S.rows and S.rows[e.i]
            row.r = r
            if not r then return end
            row.sep:SetHeight(AT.Px(row))
            local on = S.ticks[e.i] == true
            row.tick:SetOn(on)
            SetIcon(row.icon, C.Icon(r))
            row.name:SetText(r.name or "")
            Paint(row.name, QualityColor(C.Quality(r)) or COL.ink)
            local key = r.yours and "yours" or r.kind
            local ink, edge = KindInk(key)
            row.kind.fs:SetText(r.yours and "Your change" or r.kind)
            Paint(row.kind.fs, ink)
            row.kind:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
            row.kind:SetWidth(Snap(row.kind, row.kind.fs:GetStringWidth() + 10))
            row.now:SetText(r.now or "")
            Paint(row.now, r.yours and (KindInk("yours")) or COL.dim)
            row.new:SetText(r.update or "")
            Paint(row.new, on and COL.arc or COL.faint)
        end
        -- a click anywhere on the row flips its tick
        local function Flip()
            local e = lb.entries[i]
            if not (e and S.rows and S.rows[e.i]) then return end
            S.ticks[e.i] = not S.ticks[e.i]
            Upd.Refresh()
        end
        row.tick:SetScript("OnClick", Flip)
        row:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then Flip() end end)
        row:SetScript("OnEnter", function(self)
            hl:Show()
            if self.r and self.r.item then ItemTip(self, self.r.item, { { "Click to tick or untick it.", COL.arc } }) end
        end)
        row:SetScript("OnLeave", function()
            hl:Hide()
            GameTooltip:Hide()
        end)
        return row
    end

    local function BuildDialog()
        -- scaled as the main window is (fitted for its height), so the two keep the board's proportions
        dlg = AT.CreateWindow(ADDON .. "Update", {
            title = "", w = DLG_W, h = DLG_H, minW = DLG_W, minH = DLG_H, resizable = false, scaleH = WIN_H,
        })
        dlg:SetFrameStrata("FULLSCREEN_DIALOG")
        -- the dialog's rows sit on the window itself: no inset page
        if dlg._artInset then dlg._artInset:Hide() end
        local back = AT.NewPage(dlg)
        back:SetPoint("TOPLEFT", 1, -31)
        back:SetPoint("BOTTOMRIGHT", -1, 1)
        back:Show()
        body = AT.NewPage(dlg)
        body:SetPoint("TOPLEFT", 18, -35)
        body:SetPoint("BOTTOMRIGHT", -18, 1)
        body._bg:SetAlpha(0)
        body._boxes = {}
        body:Show()
        -- the row's width in the box: its edges, the row insets and the scroll bar; Update takes what is left
        S.newW = math.min(120, DLG_W - 40 - 6 - AT.ScrollExtra() - RIGHT_PAD - NEW_X)

        local fr = AT.AddRow(body, LAY.rowH)
        local fl = Text(fr, 12)
        fl:SetPoint("LEFT", 0, 0)
        fl:SetText("From")
        S.from = AT.MakeDropdown(dlg, fr, 308, FromItems, function() return S.src end,
            function(v) S.src = v end, function() Upd.Reload() end)
        S.from:SetPoint("LEFT", CTRL_X, 0)

        local pr = AT.AddRow(body, 41, function() return S.src == "import" end)
        local box = CreateFrame("Frame", nil, pr, "BackdropTemplate")
        box:SetPoint("TOPLEFT", CTRL_X, -2)
        box:SetPoint("TOPRIGHT", 0, -2)
        box:SetHeight(36)
        AT.Skin(box, COL.well, COL.line2)
        box:EnableMouse(true)
        box:SetClipsChildren(true)
        local edit = CreateFrame("EditBox", nil, box)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFont(AT.FONT, 10, "")
        edit:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        edit:SetTextInsets(6, 6, 4, 4)
        edit:SetPoint("TOPLEFT", 1, -1)
        edit:SetPoint("TOPRIGHT", -1, -1)
        edit:SetHeight(34)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        edit:SetScript("OnTextChanged", function() Upd.Reload() end)
        box:SetScript("OnMouseDown", function() edit:SetFocus() end)
        S.paste, S.pasteBox = edit, box

        local tr = AT.AddRow(body, LAY.rowH)
        local tl = Text(tr, 12)
        tl:SetPoint("LEFT", 0, 0)
        tl:SetText("Tick")
        S.all = AT.MakeQuietButton(tr, "All", 51)
        S.all:SetPoint("LEFT", CTRL_X, 0)
        S.all:SetScript("OnClick", function() TickAll(false) end)
        S.onlyNew = AT.MakeQuietButton(tr, "Only new", 77)
        S.onlyNew:SetPoint("LEFT", S.all, "RIGHT", 9, 0)
        S.onlyNew:SetScript("OnClick", function() TickAll(true) end)
        S.count = Text(tr, 11, COL.dim, "RIGHT")
        S.count:SetPoint("RIGHT", 0, 0)
        tr._sync = function()
            local n = 0
            for i = 1, #(S.rows or {}) do if S.ticks[i] then n = n + 1 end end
            S.count:SetText(#(S.rows or {}) > 0 and ("%d of %d ticked"):format(n, #S.rows) or "")
        end

        -- the columns' heads over the box, a hairline under them
        local hr = AT.AddRow(body, 25)
        local band = CreateFrame("Frame", nil, hr)
        band:SetPoint("TOPLEFT", 0, -3)
        band:SetPoint("TOPRIGHT", 0, -3)
        band:SetHeight(19)
        S.heads = {}
        for _, h in ipairs({ { "Item", NAME_X + 3 }, { "Now", NOW_X + 3 }, { "Update", NEW_X + 3 } }) do
            local fs = Text(band, 11, COL.arc)
            fs:SetPoint("BOTTOMLEFT", h[2], 3)
            fs:SetText(h[1])
            S.heads[#S.heads + 1] = fs
        end
        local hair = COL.hair or COL.line
        band.sep = band:CreateTexture(nil, "BORDER")
        band.sep:SetTexture(AT.WHITE)
        band.sep:SetVertexColor(hair[1], hair[2], hair[3], 1)
        band.sep:SetPoint("BOTTOMLEFT", 0, 0)
        band.sep:SetPoint("BOTTOMRIGHT", 0, 0)
        band.sep:SetHeight(AT.Px(band))
        S.band = band

        lb = EntryBox(body, MakeRow)
        lb.empty:SetFont(AT.FONT, 11, "")
        lb.empty:ClearAllPoints()
        lb.empty:SetPoint("TOPLEFT", 9, -10)
        lb.empty:SetPoint("TOPRIGHT", -9, -10)
        lb.empty:SetJustifyH("LEFT")
        lb.empty:SetWordWrap(true)

        local br = AT.AddRow(body, 38)
        local no = AT.MakeQuietButton(br, "Not now", 77)
        no:SetPoint("LEFT", 0, -3)
        no:SetScript("OnClick", function() dlg:Hide() end)
        S.take = AT.MakeGoButton(br, "Update list", 103)
        S.take:SetPoint("RIGHT", 0, -3)
        S.take:SetScript("OnClick", function()
            AT.CloseDropdown()
            if S.list and S.rows and #S.rows > 0 then C.ApplyUpdate(S.list, S.rows, S.ticks, S.text) end
            dlg:Hide()
        end)
        AT.Tooltip(S.take, "Update list", "Takes what is ticked. Lines you left unticked stay as they are.")
        AT.Tooltip(no, "Not now", "Closes this. The list stays as it is.")
        S.notNow = no

        -- the main window under a dimmer, which goes whenever the dialog goes
        local dim = CreateFrame("Frame", nil, dlg)
        dim:SetFrameStrata("FULLSCREEN")
        dim:SetAllPoints(win)
        dim:EnableMouse(true)
        dim:EnableMouseWheel(true)
        dim:SetScript("OnMouseWheel", function() end)
        local shade = dim:CreateTexture(nil, "BACKGROUND")
        shade:SetTexture(AT.WHITE)
        shade:SetAllPoints()
        shade:SetVertexColor(0, 0, 0, 0.55)
        S.dim = dim

        dlg:HookScript("OnHide", function()
            AT.CloseDropdown()
            edit:ClearFocus()
            local o = GameTooltip:GetOwner()
            while o do
                if o == dlg then
                    GameTooltip:Hide()
                    break
                end
                o = o:GetParent()
            end
            S.list, S.rows = nil, nil
            Refresh()
        end)
        -- Esc hides every shown window UISpecialFrames names. While the dialog shows, the main window's entry names
        -- the dialog instead, so Esc closes the dialog alone; that one value goes back a frame after the dialog
        -- hides, outside the game's walk over the list. The game's own Esc handler list is never written from here:
        -- its sort would taint every entry, and the game's own handlers would then run tainted and be refused.
        local winName, dlgName = ADDON .. "Window", ADDON .. "Update"
        dlg:HookScript("OnShow", function()
            if S.escSlot and UISpecialFrames[S.escSlot] == dlgName then return end
            for i, name in ipairs(UISpecialFrames) do
                if name == winName then
                    UISpecialFrames[i] = dlgName
                    S.escSlot = i
                    return
                end
            end
        end)
        local function GiveBack()
            local i = S.escSlot
            -- shown again before this ran: the main window stays out of the list until the next hide
            if not i or dlg:IsShown() then return end
            S.escSlot = nil
            if UISpecialFrames[i] == dlgName then
                UISpecialFrames[i] = winName
                return
            end
            -- another addon moved the entries meanwhile: of the two that name the dialog, the first is the main window's
            local first
            for k, name in ipairs(UISpecialFrames) do
                if name == dlgName then
                    if first then
                        UISpecialFrames[first] = winName
                        return
                    end
                    first = k
                end
            end
        end
        dlg:HookScript("OnHide", function() C_Timer.After(0, GiveBack) end)
        ui.update = { dlg = dlg, body = body, box = lb, from = S.from, paste = edit, pasteBox = box, all = S.all,
            onlyNew = S.onlyNew, count = S.count, heads = S.heads, band = band, take = S.take, notNow = no, dim = dim,
            state = S }
    end

    function Upd.Open()
        local list = C.Active()
        if not (list and win) then return end
        if not dlg then BuildDialog() end
        AT.CloseDropdown()
        S.list = list
        S.src = C.UpdateSource(list) and "tpl" or "import"
        S.loading = true
        S.paste:SetText("")
        S.loading = false
        dlg.titleText:SetText(AT.Brand("Update ", (list.name:gsub("|", "||"))))
        S.from.Refresh()
        dlg:ClearAllPoints()
        dlg:SetPoint("CENTER", win, "CENTER", 0, 0)
        dlg:Show()
        Upd.Reload()
        C_Timer.After(0, Upd.Refresh)
    end

    function Upd.Close()
        if dlg and dlg:IsShown() then dlg:Hide() end
    end

    -- the Lists tab's round gold "!" while any list has an update
    function Upd.Badge(chip)
        local b = CreateFrame("Frame", nil, chip)
        b:SetSize(13, 13)
        b:SetPoint("CENTER", chip, "TOPRIGHT", -2, -1)
        b:SetFrameLevel(chip:GetFrameLevel() + 5)
        local function Disc(inset, sub)
            local t = b:CreateTexture(nil, "ARTWORK", nil, sub)
            t:SetTexture(AT.WHITE)
            t:SetPoint("TOPLEFT", inset, -inset)
            t:SetPoint("BOTTOMRIGHT", -inset, inset)
            local m = b:CreateMaskTexture()
            m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            m:SetAllPoints(t)
            t:AddMaskTexture(m)
            return t
        end
        b.ring = Disc(0, 0)
        b.ring:SetVertexColor(0, 0, 0, 1)
        b.fill = Disc(1, 1)
        b.fill:SetGradient("VERTICAL", CreateColor(0.878, 0.659, 0, 1), CreateColor(1, 0.902, 0.416, 1))
        b.fs = b:CreateFontString(nil, "OVERLAY")
        b.fs:SetFont(AT.FONT, 9, "")
        b.fs:SetPoint("CENTER", 0, 0)
        b.fs:SetTextColor(0.165, 0.102, 0, 1)
        b.fs:SetText("!")
        b:Hide()
        return b
    end

    -- the List dropdown marks each list that has an update with the same gold "!"
    function Upd.Mark(text, list) return C.UpdateCount(list) > 0 and (text .. MARK) or text end
    ui.Mark = Upd.Mark
end

-- the four ways an item is got, as the Get it dropdown names them
local GET_ORDER = { "buy", "craft", "turnin", "farm" }
local GET_TEXT = { buy = "Buy at the auction house", craft = "Have it made", turnin = "Turn in", farm = "Farm" }
local GET_W = 250

local LASTS_OTHER = "other"
local function IsPreset(m)
    for _, v in ipairs(D.LASTS) do
        if v == m then return true end
    end
    return false
end

local function BuildLists(pg)
    pg._before = function()
        SelLine()
        st.bag = BagCandidates(C.Active())
    end
    -- the list, its name and what to do with it
    AT.Section(pg, "Your lists", { side = "L" })
    ui.editList = ListPicker(pg, "List", true)
    ui.name = AT.RowInput(pg, "Name", function()
        local a = C.Active()
        return a and a.name or ""
    end, function(text)
        local a = C.Active()
        if a and Trim(text) ~= a.name then C.RenameList(a.id, text) end
    end, nil, "Type a new name and press Enter.")
    local acts = AT.AddRow(pg, LAY.rowH + 4)
    local del = AT.MakeDangerButton(acts, "Delete", 70)
    del:SetPoint("LEFT", 12, 0)
    local new = AT.MakeGoButton(acts, "+ New list", 90)
    new:SetPoint("RIGHT", -12, 0)
    local copy = AT.MakeSmallButton(acts, "Copy", 70)
    copy:SetPoint("RIGHT", new, "LEFT", -8, 0)
    -- Update: "Update (N)" in the game's button glow while the list's template has N changes for it; it always acts,
    -- since a pasted list string can update any list. 68 wide keeps every gap on the row at 8. It steps aside while
    -- Delete asks "Really delete?", whose longer words take its room.
    local upd = AT.MakeSmallButton(acts, "Update", 68)
    upd:SetPoint("LEFT", del, "RIGHT", 8, 0)
    upd.glow = upd:CreateTexture(nil, "OVERLAY")
    upd.glow:SetTexture("Interface\\Buttons\\UI-Panel-Button-Glow")
    upd.glow:SetBlendMode("ADD")
    upd.glow:SetTexCoord(0, 0.75, 0, 0.609375)
    upd.glow:SetPoint("TOPLEFT", -11, 7)
    upd.glow:SetPoint("BOTTOMRIGHT", 11, -7)
    upd.glow:Hide()
    upd:SetScript("OnClick", function()
        AT.CloseDropdown()
        Upd.Open()
    end)
    AT.Tooltip(upd, "Update", function()
        local a = C.Active()
        local n = a and C.UpdateCount(a) or 0
        if n > 0 then return ("Its template has %d changes for this list. Pick what to take."):format(n) end
        return "Takes changes from its template or a pasted list string. You pick what to take."
    end)
    -- a delete takes a second press to be sure
    del:SetScript("OnClick", function()
        AT.CloseDropdown()
        if not st.delArmed then
            st.delArmed = true
            upd:Hide()
            del:SetLabel("Really delete?")
            return
        end
        st.delArmed = false
        del:SetLabel("Delete")
        local a = C.Active()
        if a then
            st.sel = nil
            C.DeleteList(a.id)
        end
    end)
    del:HookScript("OnLeave", function()
        if st.delArmed then
            st.delArmed = false
            del:SetLabel("Delete")
            upd:Show()
        end
    end)
    AT.Tooltip(del, "Delete", function()
        if #C.Lists() <= 1 then return "The last list stays." end
        return "Deletes this list. Press twice."
    end)
    new:SetScript("OnClick", function()
        AT.CloseDropdown()
        local l = C.NewList("New list")
        if not l then return end
        st.sel = nil
        C.SetActive(l.id)
        local box = ui.name._colCtrl
        box:SetFocus()
        box:HighlightText()
    end)
    copy:SetScript("OnClick", function()
        AT.CloseDropdown()
        local a = C.Active()
        local l = a and C.CopyList(a.id)
        if l then
            st.sel = nil
            C.SetActive(l.id)
        end
    end)
    AT.Tooltip(copy, "Copy", "Makes a copy of this list to change.")
    acts._sync = function()
        local n = #C.Lists()
        Able(del, n > 1)
        Able(new, n < D.LIMITS.lists)
        Able(copy, n < D.LIMITS.lists and C.Active() ~= nil)
        local a = C.Active()
        local u = a and C.UpdateCount(a) or 0
        upd:SetLabel(u > 0 and ("Update (%d)"):format(u) or "Update")
        upd.glow:SetShown(u > 0)
        Able(upd, a ~= nil)
        upd:SetShown(not st.delArmed)
    end
    ui.del, ui.new, ui.copy, ui.updateButton = del, new, copy, upd

    -- a ready list to start from: the class first, then that class's lists
    AT.Section(pg, "Start from a template", { side = "R" })
    PickClass(C.TemplateClasses()[1])
    ui.tplClass = AT.RowDropdown(pg, win, "Class", function() return st.tplClass end, function(v)
        if v ~= st.tplClass then PickClass(v) end
    end, ClassItems, nil, function() Refresh() end)
    local trow = AT.AddRow(pg, LAY.rowH)
    local tdd = AT.MakeDropdown(win, trow, HALF_ROW - 22, TemplateItems, function() return st.tpl end,
        function(v) st.tpl = v end, function() Refresh() end)
    tdd:SetPoint("LEFT", 10, 0)
    trow._sync = tdd.Refresh
    ui.tpl = tdd
    local tacts = AT.RowActions(pg, { { label = "+ Add list", w = 90, go = true, onClick = function()
        local l = st.tpl and C.FromTemplate(st.tpl)
        if l then
            st.sel = nil
            C.SetActive(l.id)
        end
    end } }, "right")
    ui.tplAdd = tacts
    -- the template's whole name and what it is for
    for _, r in ipairs({ tacts:GetChildren() }) do
        AT.Tooltip(r, function()
            local t = st.tpl and C.Template(st.tpl)
            return t and t.name or "+ Add list"
        end, function()
            local t = st.tpl and C.Template(st.tpl)
            return t and t.note or nil
        end)
    end

    -- the list's items
    AT.Section(pg, "Items on this list", { side = "L" })
    local lb = EntryBox(pg, MakeItemRow)
    lb.Height(ITEM_SHOWN * ITEM_H + 14)
    ui.items = lb
    lb.holder._sync = function()
        local list = C.Active()
        st.listClash = C.Clashes and list and C.Clashes(list) or nil
        local entries, reserve = ItemEntries(list)
        lb.Show(entries, reserve)
        local n = list and #list.lines or 0
        lb.empty:SetShown(n == 0)
        lb.empty:SetText("No items yet: add some on the right.")
    end
    -- the picked line's tag, under the box where it is lit: three chips, the one it carries lit
    local tagRow = AT.AddRow(pg, 20, function() return SelLine() ~= nil end)
    -- The chips are one control on the section's column: the page keeps a column's controls inside the section,
    -- which chips placed one by one would run out of.
    local tagSet = CreateFrame("Frame", nil, tagRow)
    tagSet:SetHeight(18)
    tagRow._colLabel, tagRow._colCtrl = AT.RowLabel(tagRow, "Tag"), tagSet
    tagRow.chips = {}
    for k, t in ipairs(C.TAGS) do
        local b = CreateFrame("Button", nil, tagSet)
        b:SetHeight(18)
        AT.Skin(b, COL.well, COL.line2)
        b.fs = Text(b, 11, COL.dim, "CENTER")
        b.fs:SetPoint("CENTER", 0, 0)
        b.fs:SetText(t.name)
        b.key = t.key
        b:SetScript("OnClick", function()
            AT.CloseDropdown()
            local l = SelLine()
            if l then C.SetLineTag(l, t.key) end
        end)
        AT.Tooltip(b, t.name, ("Puts this line under %s."):format(t.name))
        tagRow.chips[k] = b
    end
    tagRow._sync = function()
        local l = SelLine()
        local cur = l and C.LineTag(l)
        local x, gap = 0, Snap(tagSet, 6)
        for k, b in ipairs(tagRow.chips) do
            local w = Snap(b, b.fs:GetStringWidth() + 18)
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("LEFT", x, 0)
            x = x + w + (k < #tagRow.chips and gap or 0)
            local on = b.key == cur
            local c = TagInk(C.Tag(b.key))
            local fill, ink = ChipOn(c)
            local f = on and fill or COL.well
            local e = on and c or COL.line2
            b:SetBackdropColor(f[1], f[2], f[3], 1)
            b:SetBackdropBorderColor(e[1], e[2], e[3], 1)
            Paint(b.fs, on and ink or COL.dim)
        end
        tagSet:SetWidth(x)
    end
    ui.tagRow = tagRow
    -- what the picked line stacks with, for when the game's data is wrong
    ui.stackRow = AT.RowDropdown(pg, win, "Stacks with", function()
        local l = SelLine()
        return l and (l.stack or "auto")
    end, function(key)
        local l = SelLine()
        if l then C.SetLineStack(l, key) end
    end, function()
        local items = { { value = "auto", text = "From the game data" }, { value = "none", text = "Nothing" } }
        for _, g in ipairs(C.StackChoices()) do items[#items + 1] = { value = g.key, text = g.text, raw = true } end
        return items
    end, function() return SelLine() ~= nil end)

    -- adding: drop, type or click
    AT.Section(pg, "Add an item", { side = "R" })
    ui.adder = AddRow(pg)
    ui.bags = BagRow(pg)
    ui.status = StatusRow(pg)

    -- the picked item's amount
    AT.Section(pg, "Selected item", { side = "R" })
    local sec = pg._sections[#pg._sections]
    ui.selSection = sec
    local function Sel() return SelLine() ~= nil end
    local function Rule(r) return function() local l = SelLine() return l ~= nil and l.rule == r end end
    local isTime = Rule("time")
    local none = AT.AddRow(pg, LAY.rowH, function() return SelLine() == nil end)
    local hint = Text(none, 11, COL.dim)
    hint:SetPoint("LEFT", 10, 0)
    hint:SetText("Click an item on the left to set how many it takes.")
    -- the section is titled with the item's name, written the way the theme writes titles
    none._sync = function()
        local l = SelLine()
        local t = l and C.Name(l) or "Selected item"
        sec.title:SetText(sec.band and t or string.upper(t))
    end
    ui.amount = AT.RowDropdown(pg, win, "Amount", function()
        local l = SelLine()
        return l and l.rule
    end, function(v)
        local l = SelLine()
        if l then C.SetLine(l, { rule = v }) end
    end, function()
        return { { value = "time", text = "Lasts a while" }, { value = "pull", text = "Per boss pull" },
            { value = "fixed", text = "Carry a fixed count" } }
    end, Sel)
    -- How it is got, and below that each item that counts for it, to get that one instead. A fixed width: the
    -- field shows only the four ways; the longer item names live in the pullout.
    local grow = AT.AddRow(pg, LAY.rowH, Sel)
    grow._colLabel = AT.RowLabel(grow, "Get it")
    local gdd = AT.MakeDropdown(win, grow, GET_W, function()
        local l = SelLine()
        local items = {}
        for _, k in ipairs(GET_ORDER) do items[#items + 1] = { value = k, text = GET_TEXT[k] } end
        for _, id in ipairs(l and l.also or {}) do
            items[#items + 1] = { value = "main:" .. id, text = "Get " .. C.Name({ item = id }) .. " instead", raw = true }
        end
        return items
    end, function()
        local l = SelLine()
        return l and (C.How(l))
    end, function(v)
        local l = SelLine()
        if not l then return end
        local id = tonumber(tostring(v):match("^main:(%d+)$"))
        if id then C.SetMain(l, id) else C.SetGet(l, v) end
    end)
    gdd:SetPoint("LEFT", grow._ctrlX, 0)
    grow._colCtrl, grow._sync = gdd, gdd.Refresh
    AT.Tooltip(gdd, "Get it", function()
        local l = SelLine()
        local _, how = l and C.How(l)
        return how or "How you get it: the checklists and the auction house search follow it."
    end)
    ui.getIt = grow
    -- Lasts, and with Other a minutes box on the same row: the page has no room for a row of its own
    local lrow = AT.AddRow(pg, LAY.rowH, isTime)
    lrow._colLabel = AT.RowLabel(lrow, "Lasts")
    local ldd = AT.MakeDropdown(win, lrow, 100, function()
        local items = {}
        for _, m in ipairs(D.LASTS) do items[#items + 1] = { value = m, text = Minutes(m) } end
        items[#items + 1] = { value = LASTS_OTHER, text = "Other" }
        return items
    end, function()
        local l = SelLine()
        if not l then return nil end
        if st.otherMins or not IsPreset(l.mins) then return LASTS_OTHER end
        return l.mins
    end, function(v)
        local l = SelLine()
        if not l then return end
        if v == LASTS_OTHER then
            st.otherMins = true
            Refresh()
            return
        end
        st.otherMins = false
        C.SetLine(l, { mins = v })
    end)
    ldd:SetPoint("LEFT", lrow._ctrlX, 0)
    lrow._colCtrl = ldd
    local mbox = CreateFrame("EditBox", nil, lrow, "BackdropTemplate")
    mbox:SetSize(50, 20)
    mbox:SetPoint("LEFT", ldd, "RIGHT", 8, 0)
    AT.Skin(mbox, COL.well)
    if Look.Field then Look.Field(mbox) end
    mbox:SetFont(AT.FONT, 11, "")
    mbox:SetTextInsets(6, 6, 0, 0)
    mbox:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    mbox:SetAutoFocus(false)
    local unit = Text(lrow, 11, COL.dim)
    unit:SetPoint("LEFT", mbox, "RIGHT", 4, 0)
    unit:SetText("min")
    lrow._colTrail = 8 + 50 + 4 + 24
    local function MinsShown()
        local l = SelLine()
        return l ~= nil and l.rule == "time" and (st.otherMins or not IsPreset(l.mins))
    end
    local function CommitMins()
        local l = SelLine()
        local text = mbox:GetText() or ""
        if l and Trim(text) ~= Whole(l.mins) then C.SetLine(l, { mins = text }) end
        l = SelLine()
        AT.BoxText(mbox, l and Whole(l.mins) or "")
    end
    mbox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    mbox:SetScript("OnEscapePressed", function(self)
        local l = SelLine()
        AT.BoxText(self, l and Whole(l.mins) or "")
        self:ClearFocus()
    end)
    mbox:SetScript("OnEditFocusLost", CommitMins)
    AT.Tooltip(mbox, "Minutes", "How long one lasts, in minutes.")
    lrow._sync = function()
        ldd.Refresh()
        local show = MinsShown()
        mbox:SetShown(show)
        unit:SetShown(show)
        local l = SelLine()
        if show and l and not mbox:HasFocus() then AT.BoxText(mbox, Whole(l.mins)) end
    end
    mbox._colCtrl = mbox
    ui.lasts, ui.minutes = lrow, mbox
    ui.death = AT.RowDropdown(pg, win, "On death", function()
        local l = SelLine()
        return l and (l.death and true or false)
    end, function(v)
        local l = SelLine()
        if l then C.SetLine(l, { death = v }) end
    end, function()
        return { { value = true, text = "Lost, one more per death" }, { value = false, text = "Stays on" } }
    end, isTime)
    ui.count = AT.RowInput(pg, "Count", function()
        local l = SelLine()
        return l and Whole(l.n or 0) or ""
    end, function(text)
        local l = SelLine()
        if l and Trim(text) ~= Whole(l.n or 0) then C.SetLine(l, { n = text }) end
    end, function()
        local l = SelLine()
        return l ~= nil and l.rule ~= "time"
    end, function()
        local l = SelLine()
        if l and l.rule == "pull" then return "How many each boss pull takes." end
        local each = C.Charges(l)
        if each then return ("How many charges to carry, whatever the night. A new one has %d."):format(each) end
        return "How many to carry, whatever the night."
    end)
    -- the most to pay for one, typed in gold ("30", "30.5"); only for what is bought at the auction house
    ui.cap = AT.RowInput(pg, "Most I pay", function()
        local l = SelLine()
        if not (l and l.cap) then return "" end
        return (("%.4f"):format(l.cap / 10000):gsub("0+$", ""):gsub("%.$", ""))
    end, function(text)
        local l = SelLine()
        if not l then return end
        text = Trim(text):gsub("[gG]$", "")
        if text == "" then
            if l.cap then C.SetLine(l, { cap = "" }) end
            return
        end
        local g = tonumber(text)
        if g and g >= 0 then
            local copper = math.floor(g * 10000 + 0.5)
            if copper ~= l.cap then C.SetLine(l, { cap = copper }) end
        end
    end, function()
        local l = SelLine()
        return l ~= nil and C.How(l) == "buy"
    end, "The most you pay for one, in gold. Buy next on the auction house tab skips it when it costs more.",
        "No cap")
    ui.also = AT.RowInput(pg, "Also counts", function()
        local l = SelLine()
        if not (l and l.also) then return "" end
        local t = {}
        for k, id in ipairs(l.also) do t[k] = tostring(id) end
        return table.concat(t, ", ")
    end, function(text)
        local l = SelLine()
        if l then C.SetLine(l, { also = ParseIds(text) }) end
    end, Sel, "Items that count for this one too, by item ID. Click here and shift-click one to add it.", "Item IDs")
    ui.note = AT.RowInput(pg, "Note", function()
        local l = SelLine()
        return l and l.note or ""
    end, function(text)
        local l = SelLine()
        if l and Trim(text) ~= (l.note or "") then C.SetLine(l, { note = text }) end
    end, Sel, "Shown when you point at the item on the checklist.")
end

-- sharing

-- a box of text that scrolls, in a sunken frame across the row
local function TextBox(pg, readOnly)
    local row = AT.AddRow(pg, BOX_H)
    local frame = CreateFrame("Frame", nil, row, "BackdropTemplate")
    frame:SetPoint("TOPLEFT", 10, -2)
    frame:SetPoint("BOTTOMRIGHT", -12, 2)
    AT.Skin(frame, COL.well, COL.line)
    frame:EnableMouse(true)
    local edit = CreateFrame("EditBox", nil, frame)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFont(AT.FONT, 11, "")
    edit:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    edit:SetTextInsets(6, 6, 4, 4)
    edit:SetWidth(FULL_ROW - 22 - 2 - AT.ScrollW - 4)
    local host = AT.MakeScroll(frame, edit)
    host:SetPoint("TOPLEFT", 1, -1)
    host:SetPoint("BOTTOMRIGHT", -(AT.ScrollW + 4), 1)
    host:HookScript("OnSizeChanged", function(_, w) if w and w > 0 then edit:SetWidth(w) end end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnTextChanged", function(self, typed)
        -- the export box shows the list as it is: typing puts it back
        if readOnly and typed then
            self:SetText(st.export)
            self:HighlightText()
        end
        host:UpdateScroll()
    end)
    frame:SetScript("OnMouseDown", function() edit:SetFocus() end)
    row.edit, row.host, row.frame = edit, host, frame
    return row
end

local function BuildShare(pg)
    pg._before = function() st.export = NS.Share.Export(C.Active()) end
    AT.Section(pg, "Export a list")
    ui.shareList = ListPicker(pg, "List")
    local ex = TextBox(pg, true)
    ex._sync = function()
        if ex.edit:GetText() ~= st.export then ex.edit:SetText(st.export) end
    end
    ui.export = ex.edit
    local erow = AT.AddRow(pg, LAY.rowH + 4)
    local tip = Text(erow, 11, COL.dim)
    tip:SetPoint("LEFT", 10, 0)
    local sel = AT.MakeSmallButton(erow, "Select all", 90)
    sel:SetPoint("RIGHT", -12, 0)
    sel:SetScript("OnClick", function()
        AT.CloseDropdown()
        ex.edit:SetFocus()
        ex.edit:HighlightText()
        tip:SetText("Press Ctrl+C to copy it, then paste it anywhere.")
    end)
    erow._sync = function()
        if not ex.edit:HasFocus() then tip:SetText("Share the text: anyone with this addon can import it.") end
    end
    ui.selectAll, ui.exportTip = sel, tip

    AT.Section(pg, "Import a list")
    local im = TextBox(pg, false)
    ui.import = im.edit
    local irow = AT.AddRow(pg, LAY.rowH + 4)
    local result = Text(irow, 11, COL.dim)
    result:SetPoint("LEFT", 10, 0)
    local go = AT.MakeGoButton(irow, "Import", 80)
    go:SetPoint("RIGHT", -12, 0)
    local clear = AT.MakeQuietButton(irow, "Clear", 70)
    clear:SetPoint("RIGHT", go, "LEFT", -8, 0)
    go:SetScript("OnClick", function()
        AT.CloseDropdown()
        local l, why = NS.Share.Import(im.edit:GetText())
        if l then
            st.importStatus = { ('Imported "%s", %d items: it is your list now.'):format(l.name, #l.lines), GO }
            im.edit:SetText("")
            im.edit:ClearFocus()
            st.sel = nil
            C.SetActive(l.id)
        else
            st.importStatus = { why or "That is not a Consume Planner list.", BAD }
        end
        Refresh()
    end)
    clear:SetScript("OnClick", function()
        AT.CloseDropdown()
        im.edit:SetText("")
        st.importStatus = nil
        Refresh()
    end)
    irow._sync = function()
        local s = st.importStatus
        result:SetText(s and s[1] or "Paste a list above, then Import: it becomes a new list.")
        Paint(result, s and s[2] or COL.dim)
    end
    ui.importButton, ui.clearButton, ui.importResult = go, clear, result
end

local function BuildTracker(pg)
    local T = NS.Tracker
    if T and T.BuildOptions then
        T.BuildOptions(pg)
    else
        AT.Section(pg, "On-screen checklist")
        AT.RowDesc(pg, "The on-screen checklist is not loaded.")
    end
    -- when the track question comes, under the boxes its Track turns on: one dropdown naming the condition
    local Raid = NS.Raid
    if Raid then
        AT.Section(pg, "When to ask")
        local items = {}
        for _, w in ipairs(Raid.WHEN) do items[#items + 1] = { value = w, text = Raid.WHEN_TEXT[w] } end
        ui.raidAsk = AT.RowDropdown(pg, win, "Ask to track a list", Raid.When, Raid.SetWhen, function() return items end)
        AT.Tooltip(ui.raidAsk._colCtrl, "Ask to track a list",
            "Asks once each time, never in combat. Track picks the list and shows the Raid night box at the same times.")
    end
end

-- what the addon adds to the game's own auction house and bank frames, each one removable
local function BuildSettings(pg)
    -- the window's look: a pick takes effect after a reload, so the button beside it acts only while the pick differs
    -- from the look in use. A bundled copy's switch is on the page of the addon it ships in.
    local LC = NS.LookChoice
    if LC and not LC.hosted then
        AT.Section(pg, "Look")
        local row = AT.RowDropdown(pg, win, "Window look", LC.get, function(v) LC.set(v) end,
            function() return LC.items end, nil, function() AT.LayoutPage(pg) end)
        AT.Tooltip(row._colCtrl, "Window look", "Blizzard is the game's own window style. The pick shows after a reload.")
        local reload = AT.MakeSmallButton(row, "Reload now", 100)
        reload:SetPoint("LEFT", row._colCtrl, "RIGHT", 10, 0)
        reload:SetScript("OnClick", function() ReloadUI() end)
        AT.Tooltip(reload, "Reload now", "Reloads the interface to show the look you picked.")
        local sync = row._sync
        row._sync = function()
            if sync then sync() end
            Able(reload, LC.get() ~= LC.live())
        end
        ui.lookPick, ui.lookReload = row, reload
    end
    AT.Section(pg, "Auction house and bank")
    ui.showAH = AT.RowToggle(pg, "Auction house", function() return C.ShowOn("ah") end,
        function(v) C.SetShowOn("ah", v) end, nil,
        "The Raid consumes button or the Buy Consumes tab on the auction house.")
    ui.showBank = AT.RowToggle(pg, "Bank", function() return C.ShowOn("bank") end,
        function(v) C.SetShowOn("bank", v) end, nil,
        "The Raid consumes tab on the bank, or its bar beside a bag addon's bank.")
    AT.Section(pg, "Lists")
    ui.showReady = AT.RowToggle(pg, "Offer ready-made lists", function() return C.ShowOn("ready") end,
        function(v) C.SetShowOn("ready", v) end, nil,
        "The + lists for your class in the List menu. Start from a template has them either way.")
end

-- shift-clicked links

-- A shift-click puts an item's link in whichever of our boxes has the cursor.
local function InsertLink(link)
    if type(link) ~= "string" or not link:find("item:", 1, true) then return end
    if ui.addBox and ui.addBox:HasFocus() then
        ui.addBox:SetText(link)
        return
    end
    local also = ui.also and ui.also._colCtrl
    if also and also:HasFocus() then also:Insert(" " .. link) end
end

local linksHooked = false
local function HookLinks()
    if linksHooked then return end
    linksHooked = true
    local util = rawget(_G, "ChatFrameUtil")
    if type(util) == "table" and type(util.InsertLink) == "function" then hooksecurefunc(util, "InsertLink", InsertLink) end
    if type(rawget(_G, "ChatEdit_InsertLink")) == "function" then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
end

-- the window

-- Global names (Esc closes what UISpecialFrames names) come from the addon's folder, so a bundled copy never
-- takes the standalone addon's.
local function Build()
    win = AT.CreateWindow(ADDON .. "Window", {
        title = AT.Brand("Consume", " Planner"),
        version = C_AddOns.GetAddOnMetadata(ADDON, "Version"),
        w = WIN_W, h = WIN_H, minW = WIN_W, minH = WIN_H, resizable = false,
    })
    pages = {}
    for _, name in ipairs(TABS) do
        local pg = AT.NewPage(win)
        pg:SetPoint("TOPLEFT", 10, -61)
        pg:SetPoint("BOTTOMRIGHT", -10, 40)
        pg._boxes = {}
        pg.Refresh = PageRefresh
        pages[name] = pg
    end
    BuildChecklist(pages[STOCK], STOCK)
    BuildChecklist(pages[RAID], RAID)
    BuildLists(pages.Lists)
    BuildShare(pages.Share)
    BuildTracker(pages.Tracker)
    BuildSettings(pages.Settings)
    AT.AddTabs(win, TABS, pages)
    ui.badge = Upd.Badge(win._tabs.Lists.chip)
    AT.AddDiscordFooter(win, ADDON .. "DiscordCopy")
    for _, name in ipairs(TABS) do
        pages[name]:HookScript("OnShow", function()
            if NS.cdb then NS.cdb.tab = name end
        end)
    end
    win:HookScript("OnShow", function()
        Refresh()
        C_Timer.After(0, Refresh)
    end)
    win:HookScript("OnHide", function()
        st.delArmed = false
        GameTooltip:Hide()
        Upd.Close()
    end)
    HookLinks()
    ui.win, ui.pages = win, pages
end

function NS.Open(tab)
    if not NS.cdb then return end
    if not win then Build() end
    local want = ALIAS[tab] or tab
    if not (want and pages[want]) then
        want = win:IsShown() and win._activeTab or (ALIAS[NS.cdb.tab] or NS.cdb.tab)
    end
    if not (want and pages[want]) then want = RAID end
    win:Show()
    win.SelectTab(want)
end

function NS.Toggle()
    if win and win:IsShown() then
        win:Hide()
        return
    end
    NS.Open()
end

function NS.Window() return win, pages end

-- the auction house button

-- the pieces the shopping tab (ACS_Shop.lua) and the bank tab and bar (ACS_BankUI.lua), loaded after this file,
-- build with
NS.W = { Text = Text, Paint = Paint, MakeIcon = MakeIcon, SetIcon = SetIcon, QualityColor = QualityColor,
    ItemTip = ItemTip, Able = Able, ListBox = ListBox, PageRefresh = PageRefresh, Items = Items,
    -- one row line and one tag heading for every table: a row sets row.sep = W.RowLine(frame); a ListBox or EntryBox
    -- then snaps every line to whole physical pixels after each layout and scroll
    RowLine = RowLine, EntryBox = EntryBox, MakeHead = MakeHead, SetHead = SetHead, HEAD_H = HEAD_H,
    MakeMark = MakeMark, NameMark = NameMark,
    BankMessage = BankMessage, BankReady = BankReady, BankTip = BankTip, BankButton = BankButton }

-- a shopping-list addon that searches every name at once, asked of the core so no name of it appears here
local function CanSearchAll() return C.CanSearchAll ~= nil and C.CanSearchAll() == true end

-- the rows the shopping-list search takes: the list's, or only the tag shown
local function SearchRows()
    local rows = C.Rows()
    if C.TagShown() == "all" then return rows end
    local out = {}
    for _, g in ipairs(C.ByTag(rows)) do for _, r in ipairs(g.rows) do out[#out + 1] = r end end
    return out
end

local function AHTip()
    if CanSearchAll() then
        local t = C.Tag(C.TagShown())
        if t then return ("Searches your %s lines at once. The arrow picks the list and the tag."):format(t.name) end
        return "Searches everything you still need at once. The arrow picks the list and the tag."
    end
    return "Opens the " .. (NS.Shop and NS.Shop.NAME or "shopping") .. " tab: what to buy for tonight."
end

-- The arrow's pullout: the lists, then the tags with how many lines each, then how many items the search takes.
-- A pick switches the list or the tag everywhere and leaves it open.
local rc = { rows = {} }
local function RcRow(menu, k)
    local b = CreateFrame("Button", nil, menu)
    b:SetHeight(20)
    b.hl = b:CreateTexture(nil, "BACKGROUND")
    b.hl:SetTexture(AT.WHITE)
    b.hl:SetAllPoints()
    b.hl:SetVertexColor(COL.sel[1], COL.sel[2], COL.sel[3], 1)
    b.dot = CreateFrame("Frame", nil, b)
    b.dot:SetSize(12, 12)
    b.dot:SetPoint("LEFT", 10, 0)
    AT.Skin(b.dot, COL.well, COL.line2)
    b.tick = b.dot:CreateTexture(nil, "OVERLAY")
    b.tick:SetAtlas("checkmark-minimal")
    b.tick:SetDesaturated(true)
    b.tick:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    b.tick:SetSize(12, 12)
    b.tick:SetPoint("CENTER", 0, 0)
    b.fs = Text(b, 11, COL.ink)
    b.fs:SetPoint("LEFT", 30, 0)
    b.note = Text(b, 11, COL.faint, "RIGHT")
    b.note:SetPoint("RIGHT", -10, 0)
    b.head = Text(b, 10, COL.dim)
    b.head:SetPoint("BOTTOMLEFT", 10, 3)
    b:SetScript("OnClick", function(self) if self.pick then self.pick() end end)
    menu.rows[k] = b
    return b
end

local function RcSync()
    local menu = rc.menu
    if not (menu and menu:IsShown()) then return end
    local entries = { { head = "LIST" } }
    local active = C.Active()
    for _, l in ipairs(C.Lists()) do
        local id = l.id
        entries[#entries + 1] = { text = l.name, on = active == l, pick = function() C.SetActive(id) end }
    end
    entries[#entries + 1] = { head = "SHOW" }
    local n = C.TagCounts(C.Rows())
    local shown = C.TagShown()
    entries[#entries + 1] = { text = "All tags", note = tostring(n.all), on = shown == "all",
        pick = function() C.SetTagShown("all") end }
    for _, t in ipairs(C.TAGS) do
        local key = t.key
        entries[#entries + 1] = { text = t.name, note = tostring(n[key] or 0), on = shown == key, color = TagInk(t),
            pick = function() C.SetTagShown(key) end }
    end
    local names = C.SearchList(SearchRows())
    entries[#entries + 1] = { foot = ("Searches %d items with how many to buy"):format(#names) }
    local y = -4
    for k, e in ipairs(entries) do
        local b = menu.rows[k] or RcRow(menu, k)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 1, y)
        b:SetPoint("TOPRIGHT", -1, y)
        local h = e.head and 18 or (e.foot and 24 or 20)
        b:SetHeight(h)
        y = y - h
        b.pick = e.pick
        b:EnableMouse(e.pick ~= nil)
        b.head:SetShown(e.head ~= nil)
        b.dot:SetShown(e.text ~= nil)
        b.fs:SetShown(e.text ~= nil or e.foot ~= nil)
        b.note:SetShown(e.note ~= nil)
        b.hl:SetShown(e.on == true)
        if e.head then b.head:SetText(e.head) end
        if e.text then
            b.fs:ClearAllPoints()
            b.fs:SetPoint("LEFT", 30, 0)
            b.fs:SetText(e.text)
            Paint(b.fs, e.color or COL.ink)
            b.tick:SetShown(e.on == true)
        end
        if e.foot then
            b.fs:ClearAllPoints()
            b.fs:SetPoint("LEFT", 10, 0)
            b.fs:SetText(e.foot)
            Paint(b.fs, COL.dim)
        end
        if e.note then b.note:SetText(e.note) end
        b:Show()
    end
    for k = #entries + 1, #menu.rows do menu.rows[k]:Hide() end
    menu:SetHeight(Snap(menu, -y + 4))
    rc.entries = entries
end

local function RcToggle()
    local menu = rc.menu
    if not menu then return end
    if menu:IsShown() then
        menu:Hide()
        return
    end
    menu:Show()
    RcSync()
end

-- the player's switch: while it is off the button is neither made nor shown
local function AHOn() return C.ShowOn("ah") end

-- With a shopping-list addon: its all-at-once search. Without one: our own auction house tab (ACS_Shop.lua).
local function AHButton()
    if ahButton or not C.ahOpen or not AHOn() then return end
    local ah = rawget(_G, "AuctionHouseFrame")
    if type(ah) ~= "table" then return end
    -- on the game's search bar, in the room left of Filter: it shows and hides with the bar (the buy views)
    local bar = ah.SearchBar
    local filter = type(bar) == "table" and bar.FilterButton
    if type(filter) == "table" then
        ahButton = AT.MakeSmallButton(bar, "Raid consumes", 96)
        ahButton:SetPoint("RIGHT", filter, "LEFT", -8, 0)
        -- With a shopping-list addon there is no tab of ours: the button's right end is an arrow that picks the list
        -- and the tag it searches. The button keeps its size and place.
        local arrow = AT.MakeSmallButton(ahButton, "", 18)
        arrow:SetPoint("TOPRIGHT", 0, 0)
        arrow:SetPoint("BOTTOMRIGHT", 0, 0)
        arrow:SetWidth(18)
        arrow:SetFrameLevel(ahButton:GetFrameLevel() + 2)
        local chev = AT.MakeChevron(arrow)
        chev:SetPoint("CENTER", 0, 0)
        chev:SetDir("down")
        arrow:SetScript("OnClick", function()
            AT.CloseDropdown()
            RcToggle()
        end)
        AT.Tooltip(arrow, "Raid consumes", "Pick the list and the tag Raid consumes searches.")
        local menu = CreateFrame("Frame", nil, bar)
        menu:SetWidth(240)
        menu:SetPoint("TOPRIGHT", arrow, "BOTTOMRIGHT", 0, -2)
        menu:SetFrameStrata("DIALOG")
        AT.Skin(menu, COL.panel, COL.arc)
        menu.rows = {}
        menu:EnableMouse(true)
        menu:Hide()
        rc.menu, rc.arrow = menu, arrow
        ui.rcArrow, ui.rcMenu = arrow, menu
    else
        ahButton = AT.MakeSmallButton(ah, "Raid consumes", 120)
        ahButton:SetPoint("BOTTOMRIGHT", ah, "TOPRIGHT", 0, 4)
    end
    ahButton:SetScript("OnClick", function()
        if rc.menu then rc.menu:Hide() end
        if CanSearchAll() then
            C.Search(C.SearchList(SearchRows()))
        elseif NS.Shop then
            NS.Shop.Show()
        else
            NS.Open(STOCK)
        end
    end)
    AT.Tooltip(ahButton, "Raid consumes", AHTip)
    ui.ahButton = ahButton
end

-- the arrow only with a shopping-list addon; the label then centres in the room left of it
local function ArrowSync()
    local arrow = rc.arrow
    if not (arrow and ahButton) then return end
    local on = CanSearchAll()
    arrow:SetShown(on)
    ahButton.fs:ClearAllPoints()
    ahButton.fs:SetPoint("CENTER", on and -9 or 0, 0)
    -- a size smaller beside the arrow: at its own the label fills that room to the pixel
    ahButton.fs:SetFont(AT.FONT, on and 10 or 11, "")
    if not on then rc.menu:Hide() end
end

-- the switch turned off hides the button with its arrow and pullout; on again, back at once
local function AHShown()
    if not ahButton then return end
    local on = AHOn()
    ahButton:SetShown(on)
    if not on and rc.menu then rc.menu:Hide() end
end

-- a buff came or went: only the On you cells of the rows on screen, no new layout (auras change often in a fight)
local function BuffsSync()
    local v = ui.raid
    if not (v and win and win:IsShown() and win._activeTab == RAID) then return end
    for _, row in ipairs(v.check.rows) do
        if row.onyou and row.r and row:IsShown() then SetOnYou(row.onyou, row.r.line) end
    end
end

NS.OnChange(function(what)
    if what == "buffs" then
        BuffsSync()
        return
    end
    if what == "ah" or what == "show" then
        AHButton()
        ArrowSync()
        AHShown()
    end
    RcSync()
    if what == "move" or what == "bank" then st.bankMsg = nil end
    if what == "list" or what == "active" then st.delArmed = false end
    Refresh()
end)
