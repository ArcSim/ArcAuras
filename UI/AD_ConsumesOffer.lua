-- AD_ConsumesOffer: the Try it card at the top of What's New (WoW Forever only). It offers the Consume Planner module
-- once to a player who has it off, with the list this character would start on; Turn it on, Not now, or closing the
-- window answers it for good. Fills the window's top-card slot (NS.Changelog.top); reads NS.Consumes at call time.
local ADDON, NS = ...
local CL, AT = NS.Changelog, NS.AT
if not (CL and AT and NS.Consumes) then return end
local COL = AT.COL
local Tr = AT.Tr

local O = {}
NS.ConsumesOffer = O

local PAD_X, PAD_Y, ICON, CELL, GAP = 12, 10, 41, 27, 3
-- the done card's edge and fill: the Modules page's colours for a module in use
local DONE_EDGE, DONE_FILL = { 0.176, 0.353, 0.227 }, { 0.075, 0.149, 0.102 }

local function CS() return NS.Consumes end

local function Text(parent, size, col)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, size, "")
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    fs:SetTextColor(col[1], col[2], col[3])
    return fs
end

local function ItemIcon(id)
    local I = C_Item
    local icon = I and I.GetItemInfoInstant and select(5, I.GetItemInfoInstant(id))
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local card, cells

local function Desc()
    local MOD = NS.Options and NS.Options.Modules
    local spec = MOD and MOD.byKey and MOD.byKey.consumes
    return spec and spec.desc or ""
end

local function Build(content)
    card = CreateFrame("Frame", nil, content, "BackdropTemplate")
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(ICON, ICON)
    card.icon:SetPoint("TOPLEFT", PAD_X, -PAD_Y)
    card.icon:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\Modules\\consumes")
    card.cap = Text(card, 10, COL.arc)
    card.name = Text(card, 15, COL.ink)
    card.desc = Text(card, 11, COL.dim)
    card.starts = Text(card, 11, COL.word)
    card.later = AT.MakeSmallButton(card, "Not now", 80)
    card.later:SetScript("OnClick", function() O.Later() end)
    card.turnOn = AT.MakeGoButton(card, "Turn it on", 100)
    card.turnOn:SetScript("OnClick", function() O.TurnOn() end)
    card.check = card:CreateTexture(nil, "ARTWORK")
    card.check:SetSize(22, 22)
    card.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    card.doneTitle = Text(card, 13, COL.goEdge)
    card.doneLine = Text(card, 11, COL.dim)
    card.open = AT.MakeGoButton(card, "Open it", 80)
    card.open:SetScript("OnClick", function() O.OpenIt() end)
    cells = {}
end

local function Cell(i)
    local c = cells[i]
    if c then return c end
    c = CreateFrame("Button", nil, card, "BackdropTemplate")
    c:SetSize(CELL, CELL)
    AT.Skin(c, COL.well, COL.line2)
    c.tex = c:CreateTexture(nil, "ARTWORK")
    c.tex:SetPoint("TOPLEFT", 1, -1)
    c.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    c.count = c:CreateFontString(nil, "OVERLAY")
    c.count:SetFont(AT.FONT, 10, "OUTLINE")
    c.count:SetPoint("BOTTOMRIGHT", -1, 1)
    c:SetScript("OnEnter", function(self)
        if not self.item then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cells[i] = c
    return c
end

local OPEN_PARTS = { "icon", "cap", "name", "desc", "starts", "later", "turnOn" }
local DONE_PARTS = { "check", "doneTitle", "doneLine", "open" }

local function ShowParts(parts, on)
    for _, k in ipairs(parts) do card[k]:SetShown(on) end
end

-- the open card: icon and words, the starting list, Not now on the left and Turn it on on the right
local function LayOpen(w, list)
    AT.Skin(card, COL.box, COL.arc)
    ShowParts(DONE_PARTS, false)
    ShowParts(OPEN_PARTS, true)
    local x = PAD_X + ICON + 10
    local tw = w - x - PAD_X
    card.cap:SetText(Tr("NEW IN %s: TRY IT"):format(CL.BaseVersion()))
    card.name:SetText(Tr(CS().NAME))
    card.desc:SetText(Tr(Desc()))
    local y = PAD_Y
    for _, fs in ipairs({ card.cap, card.name, card.desc }) do
        fs:ClearAllPoints()
        fs:SetWidth(tw)
        fs:SetPoint("TOPLEFT", x, -y)
        y = y + math.ceil(fs:GetStringHeight() or 0) + 2
    end
    y = math.max(y, PAD_Y + ICON) + 9
    local D = NS.ConsumesStart
    card.starts:SetText(Tr("Starts you on %s (%d h, %d pulls, %d deaths)"):format(list.name, D.hrs, D.pulls, D.deaths))
    card.starts:ClearAllPoints()
    card.starts:SetWidth(w - 2 * PAD_X)
    card.starts:SetPoint("TOPLEFT", PAD_X, -y)
    y = y + math.ceil(card.starts:GetStringHeight() or 0) + 5
    local perRow = math.max(1, math.floor((w - 2 * PAD_X + GAP) / (CELL + GAP)))
    for i, it in ipairs(list.items) do
        local c = Cell(i)
        local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", PAD_X + col * (CELL + GAP), -(y + row * (CELL + GAP)))
        c.item = it[1]
        c.tex:SetTexture(ItemIcon(it[1]))
        c.count:SetText(it[2])
        c:Show()
    end
    for i = #list.items + 1, #cells do cells[i]:Hide() end
    local rows = math.ceil(#list.items / perRow)
    y = y + rows * CELL + math.max(0, rows - 1) * GAP + 9
    card.later:ClearAllPoints()
    card.later:SetPoint("TOPLEFT", PAD_X, -y)
    card.turnOn:ClearAllPoints()
    card.turnOn:SetPoint("TOPRIGHT", -PAD_X, -y)
    return y + card.later:GetHeight() + PAD_Y
end

-- the done card: a check, it is on and where the list is, and Open it
local function LayDone(w, list)
    AT.Skin(card, DONE_FILL, DONE_EDGE)
    ShowParts(OPEN_PARTS, false)
    ShowParts(DONE_PARTS, true)
    for _, c in ipairs(cells) do c:Hide() end
    local x = PAD_X + 22 + 10
    local tw = w - x - PAD_X - card.open:GetWidth() - 10
    card.doneTitle:SetText(Tr("%s is on"):format(Tr(CS().NAME)))
    card.doneLine:SetText(Tr("Your list is ready: %s. Open it any time with %s, or from Arc Auras > Modules.")
        :format(list.name, CS().SlashWord()))
    local y = PAD_Y
    for _, fs in ipairs({ card.doneTitle, card.doneLine }) do
        fs:ClearAllPoints()
        fs:SetWidth(tw)
        fs:SetPoint("TOPLEFT", x, -y)
        y = y + math.ceil(fs:GetStringHeight() or 0) + 2
    end
    local h = math.max(y - 2, 22) + PAD_Y
    card.check:ClearAllPoints()
    card.check:SetPoint("LEFT", card, "TOPLEFT", PAD_X, -h / 2)
    card.open:ClearAllPoints()
    card.open:SetPoint("RIGHT", card, "TOPRIGHT", -PAD_X, -h / 2)
    return h
end

-- state: nil (decided at the window's next layout), "open", "done", "gone"
O.state = nil

-- The window's top-card slot: lays the card out at the content's width; the height it takes, gap included.
function O.Layout(content, w)
    local c = CS()
    if O.state == nil then O.state = c.OfferWanted() and "open" or "gone" end
    if O.state == "open" and not c.OfferWanted() then O.state = "gone" end
    local list = c.StartList()
    if (O.state ~= "open" and O.state ~= "done") or not list then
        if card then card:Hide() end
        return 0
    end
    if not card then Build(content) end
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    card:SetWidth(w)
    local h = (O.state == "done") and LayDone(w, list) or LayOpen(w, list)
    card:SetHeight(h)
    card:Show()
    return h + 10
end

function O.TurnOn()
    local c = CS()
    c.Answer("on")
    c.SetOn(true)
    O.state = "done"
    CL.Layout()
end

function O.Later()
    CS().Answer("no")
    O.state = "gone"
    CL.Layout()
end

-- Open it: What's New sits above other windows, so it closes first.
function O.OpenIt()
    CL.Hide()
    CS().OpenWindow()
end

-- Closing What's New while the card asks is a Not now.
function O.OnClose()
    if O.state == "open" then CS().Answer("no") end
    O.state = nil
end

function O.Card() return card, cells end

CL.top = O
