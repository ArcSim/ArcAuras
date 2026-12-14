-- The bank's own controls wherever the bank shows: a side tab of ours on the game's bank frame when that frame is the
-- one on screen, else a small bar at a spot of its own, for a player whose bag addon shows the bank instead. Nothing
-- here depends on another addon: the game's frame is only read, anchored to and hooked.
local ADDON, NS = ...

local AT, C = NS.AT, NS.Core
local COL, LAY = AT.COL, AT.LAY
local floor, max, min = math.floor, math.max, math.min

local U = {}
NS.BankUI = U

-- the tab's and the bar's name, and the tab's icon: here only
U.NAME = "Raid consumes"
U.ICON = "Interface\\Icons\\INV_Potion_41"

-- the view over the bank's content, below the game's portrait (it hangs about 55 below the frame's top): its rows,
-- and the fewest that show before the box scrolls (the box grows to fill a taller bank frame)
local VIEW_TOP, ROW_H, SHOWN = 60, 24, 4
-- the item's icon and name from the left of a row in the box; the numbers from its right edge (gap from the right,
-- width), clear of the scroll bar, so the last column fits however wide the bank frame is
local COLS = { icon = 6, name = 32 }
local NUM_W = 36
local NUMS = { take = 12, bank = 50, bags = 88, need = 126 }
local NAME_END = NUMS.need + NUM_W + 6
-- the bar: its width, header and height; the word below the buttons has two lines of its own
local BAR_W, HDR_H, WORD_H = 280, 22, 28
local BAR_H = 1 + HDR_H + 8 + 22 + 6 + WORD_H + 8

local holder, tab, view, page, lb, bar
local hooked, viewing, dragging = false, false, false
-- rows: what the box shows, in tag order, each a heading ({ head, count }) or a line ({ r })
local st = { rows = {} }
U.state = st

-- the player's switch: while it is off nothing of ours is made or shown on the bank
local function On() return C.ShowOn == nil or C.ShowOn("bank") end

local function BF()
    local f = rawget(_G, "BankFrame")
    return type(f) == "table" and f or nil
end

-- what the night still needs from the bank, in a few words
local function NeedText()
    local B, list = NS.Bank, C.Active()
    if not (B and list) then return "No list yet.", COL.dim end
    local n = B.ToTake(list) or 0
    if n > 0 then return ("%s to take for tonight."):format(NS.W.Items(n)), COL.ink end
    local s = C.Summary(C.Rows(list))
    if s.inBags == s.total then return "Your bags already hold the night.", NS.TableUI.ROLE.go end
    return "The bank holds none of what your bags are short of.", COL.dim
end

-- the lines the bank can fill tonight, under the shown tags' headings
local function BankRows()
    return NS.TableUI.Grouped(C.Rows(), function(rows)
        local out = {}
        for _, r in ipairs(rows) do
            if (r.fromBank or 0) > 0 then out[#out + 1] = { r = r } end
        end
        return out
    end, function(n) return ("%d to take"):format(n) end)
end

local function Lines()
    local n = 0
    for _, x in ipairs(st.rows) do if x.r then n = n + 1 end end
    return n
end

-- Whether the game's own bank frame is the one on screen: shown, seen and on the screen. A bag addon hides it, fades
-- it out or moves it away.
local function GameFrameOn()
    local bf = BF()
    if not (bf and bf:IsVisible()) then return false end
    if (bf:GetEffectiveAlpha() or 1) < 0.05 then return false end
    local l, r, t, b = bf:GetLeft(), bf:GetRight(), bf:GetTop(), bf:GetBottom()
    if not (l and r and t and b) then return false end
    local k = bf:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return r * k > 0 and l * k < UIParent:GetWidth() and t * k > 0 and b * k < UIParent:GetHeight()
end
U.GameFrameOn = GameFrameOn

-- ── the bar ─────────────────────────────────────────────────────────────────

local function SyncBar()
    if not (bar and bar:IsShown()) then return end
    local W = NS.W
    local on = W.BankReady()
    W.Able(bar.take, on)
    W.Able(bar.deposit, on)
    local t, c = W.BankMessage()
    if not t then t, c = NeedText() end
    bar.word:SetText(t)
    W.Paint(bar.word, c or COL.ink)
end

local function Spot()
    local db = NS.db
    if not db then return nil end
    if type(db.bankBar) ~= "table" then db.bankBar = {} end
    return db.bankBar
end

-- The saved spot (UI units from the screen's bottom left) on the theme's biased pixel grid and on the screen. A drag
-- releases through the same grid, so a release moves nothing.
local function PlaceBar()
    local px = AT.Px(bar)
    if px <= 0 then return end
    local spot = Spot()
    local x, y = spot and spot.x, spot and spot.y
    if not (x and y) then
        x = (UIParent:GetWidth() - BAR_W) / 2
        y = UIParent:GetHeight() * 0.75
    end
    -- whole pixels wide and tall first, so the clamp below knows the size it keeps on the screen
    bar:SetSize(AT.PixelSize(bar, BAR_W), AT.PixelSize(bar, BAR_H))
    local B = AT.GRID_BIAS
    local nl, nt = floor(x / px - B + 0.5), floor(y / px - B + 0.5)
    local sw, sh = GetPhysicalScreenSize()
    if sw and sh and sw > 0 and sh > 0 then
        nl = max(0, min(nl, sw - floor(bar:GetWidth() / px + 0.5)))
        nt = min(sh, max(nt, floor(bar:GetHeight() / px + 0.5)))
    end
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (nl + B) * px, (nt + B) * px)
    AT.SnapWindow(bar)
end
U.PlaceBar = PlaceBar

local function SaveSpot()
    local spot = Spot()
    local l, t = bar:GetLeft(), bar:GetTop()
    if not (spot and l and t) then return end
    local s = bar:GetScale()
    spot.x, spot.y = l * s, t * s
end

local function BuildBar()
    if bar then return end
    local W = NS.W
    -- unnamed: the client would put a named, moved frame back from its layout cache over the saved spot
    bar = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    bar:SetFrameStrata("HIGH")
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:SetSize(BAR_W, BAR_H)
    AT.Skin(bar, COL.bg, COL.line2)
    bar:Hide()
    local head = CreateFrame("Button", nil, bar)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(HDR_H)
    head:RegisterForDrag("LeftButton")
    local fill = head:CreateTexture(nil, "BACKGROUND")
    fill:SetTexture(AT.WHITE)
    fill:SetVertexColor(COL.panel[1], COL.panel[2], COL.panel[3], 1)
    fill:SetAllPoints()
    head.title = W.Text(head, 12, COL.ink)
    head.title:SetPoint("LEFT", 8, 0)
    head.title:SetText(U.NAME)
    head:SetScript("OnDragStart", function(_, button)
        dragging = true
        AT.StartDrag(bar, button)
    end)
    head:SetScript("OnDragStop", function()
        if not dragging then return end
        dragging = false
        AT.StopDrag(bar)
        SaveSpot()
        PlaceBar()
    end)
    AT.Tooltip(head, U.NAME, "Shows while your bank is open. Drag to move.")
    bar.head = head
    bar.deposit = W.BankButton(bar, "deposit")
    bar.deposit:SetPoint("TOPLEFT", 8, -(1 + HDR_H + 8))
    bar.take = W.BankButton(bar, "take")
    bar.take:SetPoint("LEFT", bar.deposit, "RIGHT", 8, 0)
    bar.word = W.Text(bar, 11, COL.ink)
    bar.word:SetWordWrap(true)
    bar.word:SetJustifyV("TOP")
    bar.word:SetPoint("TOPLEFT", 8, -(1 + HDR_H + 8 + 22 + 6))
    bar.word:SetSize(BAR_W - 16, WORD_H)
    -- the pixel factor changed (UI scale, screen): the same spot on the new grid
    bar:RegisterEvent("UI_SCALE_CHANGED")
    bar:RegisterEvent("DISPLAY_SIZE_CHANGED")
    bar:SetScript("OnEvent", function(self) if self:IsShown() then PlaceBar() end end)
    U.bar = bar
end

local function ShowBar()
    BuildBar()
    if not bar:IsShown() then
        bar:Show()
        PlaceBar()
    end
    SyncBar()
end

-- ── the side tab and its view ───────────────────────────────────────────────

local function SyncView()
    if viewing and page then page:Refresh() end
end

-- the game takes its content back (one of its side tabs), or the bank closes: our view goes
local function GiveBack()
    if not viewing then return end
    viewing = false
    if view then view:Hide() end
    if tab then tab:SetChecked(false) end
end
U.GiveBack = GiveBack

local function MakeRow(sub, i)
    local W = NS.W
    local row = AT.AddRow(sub, ROW_H, function() return i <= #st.rows end)
    row:EnableMouse(true)
    row.icon = W.MakeIcon(row, 20)
    row.icon:SetPoint("LEFT", COLS.icon, 0)
    local function Cell(gap)
        local fs = W.Text(row, 12, COL.ink, "RIGHT")
        fs:SetPoint("RIGHT", row, "RIGHT", -gap, 0)
        fs:SetWidth(NUM_W)
        return fs
    end
    row.name = W.Text(row, 12, COL.ink, "LEFT")
    row.name:SetPoint("LEFT", COLS.name, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -NAME_END, 0)
    row.need, row.bags = Cell(NUMS.need), Cell(NUMS.bags)
    row.bank, row.take = Cell(NUMS.bank), Cell(NUMS.take)
    local TU = NS.TableUI
    local parts = { row.icon, row.name, row.need, row.bags, row.bank, row.take, TU.RowLine(row) }
    TU.HeadParts(row)
    row._sync = function()
        local x = st.rows[i]
        row.r = x and x.r
        if not x then return end
        local isHead = x.head ~= nil
        row.head:SetShown(isHead)
        for _, p in ipairs(parts) do p:SetShown(not isHead) end
        row.sep:SetHeight(AT.Px(row))
        if isHead then
            TU.PaintHead(row, x.head, x.count)
            return
        end
        local r = x.r
        W.SetIcon(row.icon, C.Icon(r.line))
        row.name:SetText(C.Name(r.line))
        W.Paint(row.name, TU.NameColor(r.line))
        row.need:SetText(tostring(r.need))
        row.bags:SetText(tostring(r.bags))
        row.bank:SetText(tostring(r.bank or 0))
        row.take:SetText(tostring(r.fromBank))
        W.Paint(row.take, TU.ROLE.info)
    end
    row:SetScript("OnEnter", function(self)
        if not self.r then return end
        local text = C.Charges(self.r.line) and "Take %d for tonight, partly used ones first." or "Take %d for tonight."
        W.ItemTip(self, self.r.line.item, { { text:format(self.r.fromBank), NS.TableUI.TIP.arc } })
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function BuildView(bf)
    local W = NS.W
    view = CreateFrame("Frame", nil, holder)
    view:SetPoint("TOPLEFT", bf, "TOPLEFT", 6, -VIEW_TOP)
    view:SetPoint("BOTTOMRIGHT", bf, "BOTTOMRIGHT", -6, 30)
    view:SetFrameLevel(bf:GetFrameLevel() + 50)
    -- it covers the bank's slots: they get no clicks through it
    view:EnableMouse(true)
    view:EnableMouseWheel(true)
    AT.Skin(view, COL.bg, COL.line2)
    page = AT.NewPage(view)
    page:SetPoint("TOPLEFT", 8, -8)
    page:SetPoint("BOTTOMRIGHT", -8, 8)
    page._boxes = {}
    -- the box takes the height left under the rows above it: lay out, size the box, lay out again, in one go
    page.Refresh = function(pg)
        W.PageRefresh(pg)
        if U.Fit() then W.PageRefresh(pg) end
    end
    page._before = function() st.rows = BankRows() end
    page:Show()
    AT.Section(page, U.NAME)
    local function Line(size)
        local row = AT.AddRow(page, LAY.rowH)
        row.fs = W.Text(row, size or 12)
        row.fs:SetPoint("LEFT", 10, 0)
        row.fs:SetPoint("RIGHT", -10, 0)
        return row
    end
    -- the list to take and deposit for: the active one, switched here as anywhere
    local list = AT.RowDropdown(page, view, "List", function()
        local a = C.Active()
        return a and a.id
    end, function(id) C.SetActive(id) end, function()
        local items = {}
        for _, l in ipairs(C.Lists()) do items[#items + 1] = { value = l.id, text = l.name, raw = true } end
        return items
    end)
    local need = Line()
    need._sync = function()
        local t, c = NeedText()
        need.fs:SetText(t)
        W.Paint(need.fs, c)
    end
    local act = AT.AddRow(page, LAY.rowH + 4)
    act.deposit = W.BankButton(act, "deposit")
    act.deposit:SetPoint("LEFT", 10, 0)
    act.take = W.BankButton(act, "take")
    act.take:SetPoint("LEFT", act.deposit, "RIGHT", 8, 0)
    act._sync = function()
        local on = W.BankReady()
        W.Able(act.take, on)
        W.Able(act.deposit, on)
    end
    -- the mover's word has a row of its own, empty while there is none, so nothing moves when it comes
    local word = Line(11)
    word._sync = function()
        local t, c = W.BankMessage()
        word.fs:SetText(t or "")
        W.Paint(word.fs, c or COL.ink)
    end
    AT.Section(page, "From the bank tonight")
    local chips = NS.TableUI.ChipRow(page, { inset = 0, gap = 5, pad = 9 })
    local head = AT.AddRow(page, 18)
    head.cells = {}
    -- a box row starts 3 in: the box's edge and the row's own inset
    -- and ends 3 plus the scroll bar's extra room in from the head row's right
    local inR = 3 + AT.ScrollExtra()
    local function Head(gap, text)
        local fs = W.Text(head, 11, COL.dim, "RIGHT")
        fs:SetPoint("RIGHT", head, "RIGHT", -(gap + inR), 0)
        fs:SetWidth(NUM_W)
        fs:SetText(text)
        head.cells[#head.cells + 1] = fs
    end
    local item = W.Text(head, 11, COL.dim, "LEFT")
    item:SetPoint("LEFT", COLS.icon + 3, 0)
    item:SetPoint("RIGHT", head, "RIGHT", -(NAME_END + inR), 0)
    item:SetText("Item")
    head.cells[1] = item
    Head(NUMS.need, "Need")
    Head(NUMS.bags, "Bags")
    Head(NUMS.bank, "Bank")
    Head(NUMS.take, "Take")
    lb = W.ListBox(page, SHOWN, ROW_H, MakeRow)
    lb.holder._sync = function()
        lb.Need(#st.rows)
        lb.empty:SetShown(Lines() == 0)
        lb.empty:SetText((NeedText()))
    end
    view:HookScript("OnHide", function()
        local owner = GameTooltip:GetOwner()
        if owner and owner.r then GameTooltip:Hide() end
        local open = AT.openDropdown
        if open and open:GetParent() == view then AT.CloseDropdown() end
    end)
    view:Hide()
    U.view, U.page, U.box, U.head = view, page, lb, head
    U.list, U.need, U.act, U.word, U.chips = list, need, act, word, chips
end

-- the box shows as many rows as the page has room for, never fewer than SHOWN; true when it changed. The room is the
-- page's own height less what its last layout measured, so its section padding counts too.
function U.Fit()
    if not (lb and page and page._contentH) then return false end
    local ph = page:GetHeight()
    if not ph or ph <= 0 then return false end
    local cur = floor((lb.holder._h - 14) / ROW_H + 0.5)
    local rows = max(SHOWN, cur + floor((ph - page._contentH) / ROW_H))
    local h = rows * ROW_H + 14
    if lb.holder._h == h then return false end
    lb.holder._h = h
    lb.holder:SetHeight(h)
    st.shown = rows
    return true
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

-- The lowest side tab on the bank frame's right edge, whoever made it: the game's page tabs and any other addon's,
-- one or two levels under the frame. Read only.
local function LastSideTab(bf)
    local edge = bf:GetRight()
    if not edge then return nil end
    local best, bestB
    local function Consider(f)
        if f == tab or f == holder or not (f.IsShown and f:IsShown()) then return end
        local l, b, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
        if not (l and b) or math.abs(l - edge) > 3 or (w or 0) > 100 or (h or 0) > 100 or HangsOn(f, 0) then return end
        if not bestB or b < bestB then best, bestB = f, b end
    end
    for _, c in ipairs({ bf:GetChildren() }) do
        Consider(c)
        if c ~= holder then
            for _, g in ipairs({ c:GetChildren() }) do Consider(g) end
        end
    end
    return best
end

-- below the last side tab of anyone, as the game spaces its own; the game's first spot when there is none
local function Place()
    local bf = BF()
    if not (bf and tab) then return end
    local last = LastSideTab(bf)
    tab:ClearAllPoints()
    if last then
        tab:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -2)
    else
        tab:SetPoint("TOPLEFT", bf, "TOPRIGHT", 0, -60)
    end
end
U.Place = Place

local function BuildTab(bf)
    if tab then return true end
    holder = CreateFrame("Frame", nil, bf)
    holder:SetSize(1, 1)
    holder:SetPoint("TOPLEFT", bf, "TOPRIGHT", 0, 0)
    -- the game's own side tab template, so ours looks like the bank's
    tab = CreateFrame("Frame", nil, holder, "LargeSideTabButtonTemplate")
    tab.Icon:SetTexture(U.ICON)
    tab:SetFillToInterior(true)
    tab:SetChecked(false)
    tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
        if button ~= "LeftButton" or not upInside then return end
        if viewing then GiveBack() else U.Show() end
    end)
    AT.Tooltip(tab, U.NAME, "What the night needs from the bank: take it, or put this list back.")
    BuildView(bf)
    U.tab, U.holder = tab, holder
    Place()
    return true
end

-- our tab picked: our view over the bank's content
function U.Show()
    if not (C.bankOpen and tab and On()) then return end
    viewing = true
    view:Show()
    tab:SetChecked(true)
    SyncView()
end

function U.Viewing() return viewing end

-- ── which one shows ─────────────────────────────────────────────────────────

local Soon

-- The game's frame is only followed: its show and hide, its side tabs remade, a page picked on its own tabs. Its
-- show and hide are looked at a frame later: the game hides it as the bank closes before our close event comes.
local function Hook(bf)
    if hooked then return end
    hooked = true
    bf:HookScript("OnShow", function() C_Timer.After(0, U.Update) end)
    bf:HookScript("OnHide", function() C_Timer.After(0, U.Update) end)
    if type(bf.RefreshPageTabs) == "function" then hooksecurefunc(bf, "RefreshPageTabs", Place) end
    local reg = rawget(_G, "EventRegistry")
    if type(reg) == "table" and type(reg.RegisterCallback) == "function" then
        reg:RegisterCallback("BankPanelMixin.PageSelected", GiveBack, U)
    end
end

-- The bank open: our tab on the game's frame when that frame is on screen, else the bar; closed, or the switch off:
-- neither, and our view gives the bank back its own.
function U.Update()
    if not (C.bankOpen and On()) then
        GiveBack()
        if bar then bar:Hide() end
        if holder then holder:Hide() end
        return
    end
    if holder then holder:Show() end
    local bf = BF()
    if bf then Hook(bf) end
    if bf and GameFrameOn() then
        if bar then bar:Hide() end
        if BuildTab(bf) then Place() end
    else
        GiveBack()
        ShowBar()
    end
end

-- a bag addon may hide, fade or move the game's frame as the bank opens, in any order: look again then and a
-- moment after
Soon = function()
    U.Update()
    C_Timer.After(0, U.Update)
    C_Timer.After(0.5, U.Update)
end

-- the words and buttons follow the mover, the bags and the list
function U.Sync()
    SyncBar()
    SyncView()
end

local wasOpen = false
NS.OnChange(function(what)
    if what == "bank" and C.bankOpen ~= wasOpen then
        wasOpen = C.bankOpen
        Soon()
    end
    if what == "show" then U.Update() end
    if what == "bank" or what == "bags" or what == "move" or what == "list" or what == "active" or what == "night"
        or what == "items" or what == "mail" or what == "tag" then
        U.Sync()
    end
end)
