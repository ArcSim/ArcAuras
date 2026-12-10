-- The auction house tab: what to buy for the night, how many, what it costs, a price cap per item and a buy queue.
local ADDON, NS = ...

local AT, C, D = NS.AT, NS.Core, NS.Data
local COL, LAY = AT.COL, AT.LAY

local S = {}
NS.Shop = S

-- the tab's name: here only, so a rename is this one line
S.NAME = "Buy Consumes"

-- ── table pieces, shared with the bank view (ACS_BankUI.lua loads after this file) ─────────────────────────────
local TU = {}
NS.TableUI = TU

-- The standalone wears a look file's tokens (NS.Look: the game window, or Parchment); a bundled copy keeps the theme's
-- look. Words on our pages by role come from the tokens, which read on that look's page; a look's palette may give
-- the theme's own roles one colour. The game's tooltip stays dark, so its lines keep the theme's own colours.
-- Read once the look is settled: the player's own pick (the Arc look or the game window) is known only after the
-- addon's saves load, and NS.OnLook runs this again then.
local Look = NS.Look or {}
local CLASSIC = AT.PALETTES and AT.PALETTES.classic and AT.PALETTES.classic.col
local function Classic(k) return (CLASSIC and CLASSIC[k] and AT.RGB(CLASSIC[k])) or COL[k] end
local function ReadLook()
    if Look.go ~= nil then
        TU.ROLE = { go = Look.go, bad = Look.bad, info = Look.info, hover = COL.sel,
            tags = Look.tags }
        TU.TIP = { arc = Classic("arc"), ink = Classic("ink"), dim = Classic("dim"), bad = Classic("dangerEdge") }
    else
        TU.ROLE = { go = COL.goEdge, bad = COL.dangerEdge, info = COL.arc, hover = COL.btnHover }
        TU.TIP = { arc = COL.arc, ink = COL.ink, dim = COL.dim, bad = COL.dangerEdge }
    end
end
if NS.OnLook then NS.OnLook(ReadLook) else ReadLook() end

-- a tag's colour in this look
function TU.TagInk(tag) return (TU.ROLE.tags and TU.ROLE.tags[tag.key]) or tag.color end

-- an item's name colour in this look: the window's quality colours, which carry the paper's shades there
function TU.NameColor(line)
    return NS.W.QualityColor(C.Quality(line)) or COL.ink
end

-- An item row's line and a tag's heading are the window's own (`W.RowLine`, `W.MakeHead`), so every table draws
-- them alike; the window's box snaps each row's `sep` to whole physical pixels after every layout and scroll. A
-- heading here fills its whole row.
function TU.RowLine(row)
    row.sep = NS.W.RowLine(row)
    return row.sep
end

function TU.HeadParts(row)
    row.head = NS.W.MakeHead(row)
    return row.head
end

function TU.PaintHead(row, tag, count)
    NS.W.SetHead(row.head, { label = tag.name, count = count, color = TU.TagInk(tag) })
end

-- The chips that show one tag or every line: "All 9", "Damage 6", ... One choice for the character, shared by the
-- window, the bank view, this tab and the Raid night box. o: inset (the first chip from the row's left), gap
-- (between chips) and pad (inside a chip, each side).
local CHIP_H = 19
local function ChipKeys()
    local keys = { "all" }
    for _, t in ipairs(C.TAGS or {}) do keys[#keys + 1] = t.key end
    return keys
end

local function TextW(fs, size)
    local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
    if w <= 0 then w = AT.TextLen(fs:GetText() or "") * size * 0.55 end
    return math.ceil(w)
end

function TU.ChipRow(pg, o)
    local W = NS.W
    local row = AT.AddRow(pg, CHIP_H + 5)
    row.chips = {}
    local prev
    for i, key in ipairs(ChipKeys()) do
        local b = CreateFrame("Button", nil, row, "BackdropTemplate")
        b:SetHeight(CHIP_H)
        AT.Skin(b, COL.well, COL.line2)
        b.fs = W.Text(b, 11, COL.dim, "CENTER")
        b.fs:SetPoint("CENTER", 0, 0)
        b.key = key
        b:RegisterForClicks("LeftButtonUp")
        b:SetScript("OnClick", function()
            AT.CloseDropdown()
            if C.SetTagShown then C.SetTagShown(key) end
        end)
        if prev then
            b:SetPoint("LEFT", prev, "RIGHT", o.gap, 0)
        else
            b:SetPoint("LEFT", row, "LEFT", o.inset, 0)
        end
        prev = b
        row.chips[i] = b
    end
    row._sync = function()
        local n = C.TagCounts and C.TagCounts(C.Rows()) or { all = 0 }
        local cur = C.TagShown and C.TagShown() or "all"
        for _, b in ipairs(row.chips) do
            local t = C.Tag and C.Tag(b.key)
            b.fs:SetText(("%s %d"):format(t and t.name or "All", n[b.key] or 0))
            b:SetWidth(TextW(b.fs, 11) + 2 * o.pad)
            local on = cur == b.key
            local c = t and TU.TagInk(t) or COL.arc
            if on then
                b:SetBackdropColor(c[1], c[2], c[3], 0.2)
                b:SetBackdropBorderColor(c[1], c[2], c[3], 1)
                W.Paint(b.fs, COL.ink)
            else
                b:SetBackdropColor(COL.well[1], COL.well[2], COL.well[3], 1)
                b:SetBackdropBorderColor(COL.line2[1], COL.line2[2], COL.line2[3], 1)
                W.Paint(b.fs, COL.dim)
            end
        end
    end
    return row
end

-- what a heading counts for its tag; the shown entries in heading order, each a heading or a row
function TU.Grouped(rows, each, countText)
    local out = {}
    for _, g in ipairs(C.ByTag and C.ByTag(rows) or { { tag = nil, rows = rows } }) do
        local items = each(g.rows)
        if #items > 0 then
            if g.tag then out[#out + 1] = { head = g.tag, count = countText(#items) } end
            for _, x in ipairs(items) do out[#out + 1] = x end
        end
    end
    return out
end

local ROW_H, SHOWN = 24, 11
-- The view covers the auction house's content area (792 wide), so its widths are known. x and width of each column,
-- from the left of a row in the box.
local COLS = { icon = 6, name = { 32, 250 }, forWhat = { 290, 200 }, n = { 498, 40 }, each = { 546, 60 },
    cap = { 614, 56 }, total = { 678, 56 } }

local view, page, lb, holder, tab, nextB
local hooked, viewing = false, false
-- list: what to buy now; cur / curIndex: the item searched last and where it stood; want: the count for the buy box
-- once that commodity's results come, once only; pos / total: the queue's place
-- entries: what the box shows, in tag order, each a heading ({ head, count }) or an item to buy ({ e, idx })
local st = { list = {}, entries = {}, cur = nil, curIndex = 0, want = nil, waitKey = nil, pos = nil, total = 0 }
S.state = st

local function AH()
    local ah = rawget(_G, "AuctionHouseFrame")
    return type(ah) == "table" and ah or nil
end

local function Index(id)
    for i, e in ipairs(st.list) do
        if e.item == id then return i end
    end
    return nil
end

-- the rows the queue walks, in order: all but those over their cap
local function Queue()
    local out = {}
    for i, e in ipairs(st.list) do
        if not e.overCap then out[#out + 1] = i end
    end
    return out
end

-- Our own tab's look through the game's own helpers. The game's tabs keep the look the game gives them: never
-- touched.
local function Look(t, on)
    local f = rawget(_G, on and "PanelTemplates_SelectTab" or "PanelTemplates_DeselectTab")
    if t and type(t.Left) == "table" and type(f) == "function" then f(t) end
end

-- a shopping-list addon that searches every name at once: the Raid consumes button goes through it with the counts,
-- so neither our tab nor Buy next is wanted
local function CanSearchAll() return C.CanSearchAll ~= nil and C.CanSearchAll() == true end

-- the game's own tabs, read only
local function GameTabs()
    local ah = AH()
    local tabs = ah and ah.Tabs
    return type(tabs) == "table" and tabs or {}
end

-- the buy box takes the count the way the game's own list sets it
local function SetCount(n)
    local ah = AH()
    local mixin = rawget(_G, "AuctionHouseFrameMixin")
    local ev = mixin and mixin.Event and mixin.Event.CommoditiesQuantitySelectionChanged
    if ah and ev and ah.TriggerEvent then ah:TriggerEvent(ev, n) end
end

-- The queue's place on its own button ("Buy next: 3 of 7"); what it holds now in the button's tooltip.
local function QueueLabel()
    local q = Queue()
    st.total = #q
    if #q == 0 or not st.pos then return "Buy next" end
    return ("Buy next: %d of %d"):format(math.min(st.pos, #q), #q)
end

local function QueueTip()
    local q = Queue()
    if #q == 0 then
        return #st.list > 0 and "Everything left is over your cap." or "Nothing to buy for tonight."
    end
    local e = st.pos and st.cur and st.list[Index(st.cur) or 0]
    local now = e and ("Now: %s, buy %d. "):format(e.name, e.n) or ""
    return now .. "Searches the next item to buy with its count; you press the game's Buy. Items over your cap are "
        .. "skipped."
end

local function Sync()
    if nextB then
        nextB:SetLabel(QueueLabel())
        NS.W.Able(nextB, #Queue() > 0)
    end
end

-- What to buy now, under the shown tags' headings: the queue walks them in the order the box shows them.
local function Fill()
    local list = {}
    st.entries = TU.Grouped(C.Rows(), function(rows)
        local out = {}
        for _, e in ipairs(C.ShopList(rows)) do
            list[#list + 1] = e
            out[#out + 1] = { e = e, idx = #list }
        end
        return out
    end, function(n) return ("%d to buy"):format(n) end)
    st.list = list
end

local function Refresh()
    Fill()
    if view and view:IsShown() then page:Refresh() end
    Sync()
end
S.Refresh = Refresh

-- One item in the game's own auction house: its buy view and search (the game's view takes the content area back);
-- a commodity gets the count in its buy box once its results are in. Buying stays the player's own click.
local function Search(e)
    local ah = AH()
    local A = rawget(_G, "C_AuctionHouse")
    if not (e and C.ahOpen and ah and ah.SelectBrowseResult and A) then return end
    st.cur = e.item
    st.curIndex = Index(e.item) or st.curIndex
    local key = A.MakeItemKey(e.item)
    local info = A.GetItemKeyInfo(key)
    if not info then
        -- the item is not known to the auction house yet: ask again when it is
        st.waitKey, st.want = e.item, nil
        return
    end
    st.waitKey = nil
    st.want = info.isCommodity and { item = e.item, n = e.n } or nil
    ah:SelectBrowseResult({ itemKey = key, minPrice = e.price or 0, totalQuantity = 0 })
end

local function Pick(i)
    local q = Queue()
    st.pos = nil
    for k, idx in ipairs(q) do
        if idx == i then st.pos = k end
    end
    Search(st.list[i])
    Sync()
end

-- The queue: the next row after the one searched last that is not over its cap, round to the first. A row bought
-- since has left the list, so its old place holds the next one.
function S.Next()
    Fill()
    local q = Queue()
    if #q == 0 then
        Sync()
        return
    end
    local cur = st.cur and Index(st.cur)
    local after = cur or (st.cur and st.curIndex - 1) or 0
    local pick = q[1]
    for _, i in ipairs(q) do
        if i > after then
            pick = i
            break
        end
    end
    Pick(pick)
end

local function TipLines(e)
    local out = {}
    local tip = TU.TIP
    if #e.forWhat > 0 then out[#out + 1] = { "For " .. table.concat(e.forWhat, ", ") .. ".", tip.arc } end
    if e.overCap then
        out[#out + 1] = { ("%s each is over your cap of %s: Buy next skips it."):format(C.Gold(e.price), C.Gold(e.cap)),
            tip.bad }
    elseif e.price then
        out[#out + 1] = { ("%s each, %s."):format(C.Gold(e.price), e.live and "auction house now" or D.PRICE_FROM),
            tip.ink }
    end
    out[#out + 1] = { "Click to search it, with the count in the buy box.", tip.dim }
    return out
end

local function MakeRow(sub, i)
    local W = NS.W
    local row = AT.AddRow(sub, ROW_H, function() return i <= #st.entries end)
    row:EnableMouse(true)
    local sel = row:CreateTexture(nil, "BACKGROUND")
    sel:SetTexture(AT.WHITE)
    sel:SetAllPoints()
    sel:SetVertexColor(COL.sel[1], COL.sel[2], COL.sel[3], 1)
    local hl = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    hl:SetTexture(AT.WHITE)
    hl:SetAllPoints()
    hl:SetVertexColor(TU.ROLE.hover[1], TU.ROLE.hover[2], TU.ROLE.hover[3], 0.6)
    hl:Hide()
    row.icon = W.MakeIcon(row, 20)
    row.icon:SetPoint("LEFT", COLS.icon, 0)
    local function Cell(col, justify, size)
        local fs = W.Text(row, size or 12, COL.ink, justify)
        fs:SetPoint("LEFT", col[1], 0)
        fs:SetWidth(col[2])
        return fs
    end
    row.name = Cell(COLS.name, "LEFT")
    row.forWhat = Cell(COLS.forWhat, "LEFT", 11)
    row.n, row.each = Cell(COLS.n, "RIGHT"), Cell(COLS.each, "RIGHT")
    row.cap, row.total = Cell(COLS.cap, "RIGHT"), Cell(COLS.total, "RIGHT")
    local parts = { row.icon, row.name, row.forWhat, row.n, row.each, row.cap, row.total, TU.RowLine(row) }
    TU.HeadParts(row)
    row._sync = function()
        local x = st.entries[i]
        row.e, row.idx = x and x.e, x and x.idx
        if not x then return end
        local isHead = x.head ~= nil
        row.head:SetShown(isHead)
        for _, p in ipairs(parts) do p:SetShown(not isHead) end
        row.sep:SetHeight(AT.Px(row))
        if isHead then
            sel:Hide()
            TU.PaintHead(row, x.head, x.count)
            return
        end
        local e = x.e
        local line = { item = e.item }
        W.SetIcon(row.icon, C.Icon(line))
        row.name:SetText(e.name)
        W.Paint(row.name, TU.NameColor(line))
        row.forWhat:SetText(table.concat(e.forWhat, ", "))
        W.Paint(row.forWhat, COL.dim)
        row.n:SetText(tostring(e.n))
        row.each:SetText(e.price and C.Gold(e.price) or "-")
        W.Paint(row.each, (e.overCap and TU.ROLE.bad) or (e.live and COL.ink) or COL.dim)
        row.cap:SetText(e.cap and C.Gold(e.cap) or "-")
        W.Paint(row.cap, e.overCap and TU.ROLE.bad or COL.dim)
        row.total:SetText(e.price and C.Gold(e.price * e.n) or "-")
        sel:SetShown(e.item == st.cur)
    end
    row:SetScript("OnEnter", function(self)
        if not self.e then return end
        hl:Show()
        W.ItemTip(self, self.e.item, TipLines(self.e))
    end)
    row:SetScript("OnLeave", function()
        hl:Hide()
        GameTooltip:Hide()
    end)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and self.idx then Pick(self.idx) end
    end)
    return row
end

-- the game takes its content area back (one of its tabs, a buy view, a search): our view goes
local function GiveBack()
    if not viewing then return end
    viewing = false
    if view then view:Hide() end
    Look(tab, false)
end

local function BuildView(ah)
    local W = NS.W
    view = CreateFrame("Frame", nil, ah)
    view:SetPoint("TOPLEFT", ah, "TOPLEFT", 4, -58)
    view:SetPoint("BOTTOMRIGHT", ah, "BOTTOMRIGHT", -4, 29)
    view:SetFrameLevel(ah:GetFrameLevel() + 50)
    -- it covers the game's frames under it: they get no clicks through it
    view:EnableMouse(true)
    view:EnableMouseWheel(true)
    AT.Skin(view, COL.bg, COL.line2)
    page = AT.NewPage(view)
    page:SetPoint("TOPLEFT", 8, -8)
    page:SetPoint("BOTTOMRIGHT", -8, 8)
    page._boxes = {}
    page.Refresh = W.PageRefresh
    page:Show()
    AT.Section(page, "Buy for tonight")
    -- the list to buy for: the active one, switched here as anywhere
    S.listRow = AT.RowDropdown(page, view, "List", function()
        local a = C.Active()
        return a and a.id
    end, function(id) C.SetActive(id) end, function()
        local items = {}
        for _, l in ipairs(C.Lists()) do items[#items + 1] = { value = l.id, text = l.name, raw = true } end
        return items
    end)
    local sum = AT.AddRow(page, LAY.rowH)
    sum.fs = W.Text(sum, 12)
    sum.fs:SetPoint("LEFT", 10, 0)
    -- the right end is kept for Buy next, when the tabs' line has no room for it
    sum.fs:SetPoint("RIGHT", -150, 0)
    sum._sync = function()
        local n, gold, unpriced, over = #st.list, 0, 0, 0
        for _, e in ipairs(st.list) do
            if e.price then gold = gold + e.price * e.n else unpriced = unpriced + 1 end
            if e.overCap then over = over + 1 end
        end
        if n == 0 then
            sum.fs:SetText("Nothing to buy for tonight.")
            W.Paint(sum.fs, TU.ROLE.go)
            return
        end
        local t = ("%d to buy, %s"):format(n, C.Gold(gold))
        if over > 0 then t = t .. (", %d over your cap"):format(over) end
        if unpriced > 0 then t = t .. (", %d without a price"):format(unpriced) end
        sum.fs:SetText(t)
        W.Paint(sum.fs, COL.ink)
    end
    S.chips = TU.ChipRow(page, { inset = 9, gap = 7, pad = 10 })
    local head = AT.AddRow(page, 18)
    head.cells = {}
    -- a box row starts 3 in: the box's edge and the row's own inset
    local function Head(col, text, justify)
        local fs = W.Text(head, 11, COL.dim, justify)
        fs:SetPoint("LEFT", col[1] + 3, 0)
        fs:SetWidth(col[2])
        fs:SetText(text)
        head.cells[#head.cells + 1] = fs
    end
    Head({ COLS.icon, COLS.name[1] + COLS.name[2] - COLS.icon }, "Item", "LEFT")
    Head(COLS.forWhat, "For", "LEFT")
    Head(COLS.n, "Buy", "RIGHT")
    Head(COLS.each, "Each", "RIGHT")
    Head(COLS.cap, "Most", "RIGHT")
    Head(COLS.total, "Total", "RIGHT")
    lb = W.ListBox(page, SHOWN, ROW_H, MakeRow)
    lb.holder._sync = function()
        lb.Need(#st.entries)
        lb.empty:SetShown(#st.list == 0)
        lb.empty:SetText("Your bags and bank hold the night.")
    end
    -- a row's tooltip goes with the view
    view:HookScript("OnHide", function()
        local owner = GameTooltip:GetOwner()
        if owner and owner.e then GameTooltip:Hide() end
        local open = AT.openDropdown
        if open and open:GetParent() == view then AT.CloseDropdown() end
    end)
    view:Hide()
    S.view, S.page, S.box, S.sum, S.head = view, page, lb, sum, head
end

-- whether f hangs, through its points, on our tab: anchoring ours to it would close a loop
local function HangsOn(f, depth)
    if f == tab then return true end
    if not f or depth > 6 or not f.GetNumPoints then return false end
    for i = 1, f:GetNumPoints() do
        local _, rel = f:GetPoint(i)
        if type(rel) == "table" and rel ~= f and HangsOn(rel, depth + 1) then return true end
    end
    return false
end

-- The rightmost tab under the auction house, whoever made it: the game's list (other addons file theirs there too)
-- and any button one or two levels under the frame lined up with the game's tabs. Read only.
local function LastTab(ah)
    local tabs = GameTabs()
    local top = tabs[1] and tabs[1]:GetTop()
    if not top then return tabs[#tabs] end
    local best, bestR
    local function Consider(f)
        if f == tab or f == nextB or not (f.IsObjectType and f:IsObjectType("Button") and f:IsShown()) then return end
        local t, r = f:GetTop(), f:GetRight()
        if not (t and r and math.abs(t - top) < 2) or HangsOn(f, 0) then return end
        if not bestR or r > bestR then best, bestR = f, r end
    end
    for _, t in ipairs(tabs) do Consider(t) end
    for _, c in ipairs({ ah:GetChildren() }) do
        Consider(c)
        if c ~= holder then
            for _, g in ipairs({ c:GetChildren() }) do Consider(g) end
        end
    end
    return best
end

-- Buy next after our tab on the tabs' line while it fits inside the frame's width; with the line full, at the right
-- end of our view's summary row instead, never out past the frame
local function PlaceNext()
    local ah = AH()
    if not (ah and nextB and S.sum) then return end
    nextB:ClearAllPoints()
    local r, edge = tab:GetRight(), ah:GetRight()
    if r and edge and r + 10 + nextB:GetWidth() <= edge then
        nextB:SetParent(holder)
        nextB:SetPoint("TOPLEFT", tab, "TOPRIGHT", 10, 0)
    else
        nextB:SetParent(S.sum)
        nextB:SetPoint("RIGHT", S.sum, "RIGHT", -10, 0)
    end
    nextB:SetFrameLevel(nextB:GetParent():GetFrameLevel() + 2)
end

-- after the last tab of anyone: a tab from the game's template overlaps it by 15, as the game spaces its own; any
-- other button gets a small gap
local function Place()
    local ah = AH()
    if not (ah and tab) then return end
    local last = LastTab(ah)
    tab:ClearAllPoints()
    if last then
        tab:SetPoint("TOPLEFT", last, "TOPRIGHT", type(last.Left) == "table" and -15 or 4, 0)
    else
        tab:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", 280, 4)
    end
    PlaceNext()
end
S.Place = Place

-- other addons make their tabs as the auction house opens, in any order: place again then and a moment after
local function PlaceSoon()
    Place()
    C_Timer.After(0, Place)
    C_Timer.After(0.5, Place)
end

-- the tab, and the queue's button after it, its top on the tabs' line so a tab another addon puts after "the last"
-- lands after it, not on it
local function BuildTabs(ah)
    -- our own holder: the tab template files a new tab into its parent's Tabs, and that must never be the auction
    -- house's own list
    holder = CreateFrame("Frame", nil, ah)
    holder:SetSize(1, 1)
    holder:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", 0, 0)
    tab = CreateFrame("Button", nil, holder, "AuctionHouseFrameTabTemplate")
    tab:SetText(S.NAME)
    tab:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
        S.Show()
    end)
    nextB = AT.MakeGoButton(holder, "Buy next", 130)
    nextB:SetScript("OnClick", function()
        AT.CloseDropdown()
        S.Next()
    end)
    AT.Tooltip(nextB, "Buy next", QueueTip)
    S.tab, S.next, S.holder = tab, nextB, holder
    Place()
end

-- built once the auction house frame exists, and only without a shopping-list addon; its own methods are only ever
-- followed, never replaced
-- the player's switch: while it is off nothing of ours is made or shown on the auction house
local function On() return C.ShowOn == nil or C.ShowOn("ah") end

local function Build()
    local ah = AH()
    if not (ah and NS.W) or CanSearchAll() or not On() then return false end
    if view then return true end
    BuildView(ah)
    BuildTabs(ah)
    if not hooked then
        hooked = true
        if type(ah.SetDisplayMode) == "function" then hooksecurefunc(ah, "SetDisplayMode", GiveBack) end
        if type(ah.SendBrowseQuery) == "function" then hooksecurefunc(ah, "SendBrowseQuery", GiveBack) end
        -- a tab set made or changed for the auction house: ours goes after it again
        if type(rawget(_G, "PanelTemplates_SetNumTabs")) == "function" then
            hooksecurefunc("PanelTemplates_SetNumTabs", function(frame)
                if frame == AH() then C_Timer.After(0, Place) end
            end)
        end
    end
    Refresh()
    return true
end

-- our tab picked: our view over the content area, our tab the selected one
function S.Show()
    if not (C.ahOpen and Build()) then return end
    viewing = true
    view:Show()
    Refresh()
    Look(tab, true)
end

function S.Viewing() return viewing end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ITEM_KEY_ITEM_INFO_RECEIVED")
ev:RegisterEvent("COMMODITY_SEARCH_RESULTS_RECEIVED")
ev:SetScript("OnEvent", function(_, event, itemID)
    if event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        if st.waitKey and st.waitKey == itemID then
            local i = Index(itemID)
            st.waitKey = nil
            if i then Pick(i) end
        end
    elseif event == "COMMODITY_SEARCH_RESULTS_RECEIVED" then
        -- the first results of the item just searched: its count, once (after the buy box has taken the results)
        local w = st.want
        if w and w.item == itemID then
            st.want = nil
            C_Timer.After(0, function() SetCount(w.n) end)
        end
    end
end)

-- The switch turned off: our tab and Buy next go, and our view gives the content area back to the game's Browse tab
-- (the game's own display mode, which selects its own tab). On again: back at once, the auction house open or not.
local function Switched()
    local on = On() and not CanSearchAll()
    if holder then holder:SetShown(on) end
    if on then
        if C.ahOpen and Build() then PlaceSoon() end
        return
    end
    if viewing then
        GiveBack()
        local ah = AH()
        local modes = rawget(_G, "AuctionHouseFrameDisplayMode")
        if ah and modes and modes.Buy ~= nil and type(ah.SetDisplayMode) == "function" then
            ah:SetDisplayMode(modes.Buy)
        end
    end
end

NS.OnChange(function(what)
    if what == "show" then
        Switched()
        return
    end
    if what == "ah" then
        if C.ahOpen then
            -- a shopping-list addon there, or the switch off: none of ours on the auction house (one built before goes)
            if holder then holder:SetShown(On() and not CanSearchAll()) end
            if Build() then PlaceSoon() end
        else
            viewing = false
            st.want, st.waitKey = nil, nil
            if view then view:Hide() end
        end
        return
    end
    if what == "bags" or what == "bank" or what == "list" or what == "active" or what == "night" or what == "items"
        or what == "mail" or what == "tag" then
        Refresh()
    end
end)
