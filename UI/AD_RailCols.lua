-- AD_RailCols: the sidebar's fixed columns (board A of "Sidebar Rows"): the eye and lock columns' header, why a
-- row does not load here, and the sidebar's floor width (its widest row, capped), which also tells a row whose
-- name needs more than one line. AD_Options owns the rows and calls RC.Fit / RC.Extra / RC.Why behind nil checks.
-- Panel layout only: nothing here reads a secret value or touches the game's frames.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end
local AT, Store = NS.AT, NS.Store
local COL = AT.COL

local RC = {}
Options.RailCols = RC

RC.MIN = 200       -- the narrowest the sidebar ever was
RC.CAP = 340       -- the floor never asks for more; a longer name takes another line
RC.MAX = 600       -- the widest a saved width opens at
RC.SLACK = 2       -- whole-pixel rounding of the pieces never cuts a name that just fits
RC.LINE_H = 14     -- one more line of a 12 high name
RC.HEAD_Y = -125   -- the header, under the LAYOUTS / View line
RC.HEAD_H = 16
-- why a row does not load here, in amber: a reason, not an error
RC.AMBER = { 0.851, 0.655, 0.400 }

local function Tr(s) return AT.Tr(s) end

-- Why rec does not load on this character, in a word or two: the specs, classes, roles, hero trees or factions
-- it loads for ("Elemental"), else the kind of rule it misses ("Talent"). nil while it loads, and for its own
-- Never load, which the Off tag says.
local LEG = { class = "classes", spec = "specs", role = "roles", hero = "heroes", faction = "factions" }
function RC.Why(rec)
    local miss = Store.LoadMiss and Store.LoadMiss(rec)
    if not miss or miss == "never" then return nil end
    local leg = LEG[miss]
    -- the conditions badge's words for that one rule
    if leg then return (Store.BadgeText({ c = { [leg] = rec.c[leg] } })) end
    if miss == "char" then return Tr("Character") end
    if miss == "talent" then return Tr("Talent") end
    if miss == "learned" then return Tr("Not learned") end
    if miss == "weapon" then return Tr("No weapon") end
    if miss == "known" then return Tr("Known Spell") end
    return nil
end

-- Text widths, measured once per font by hidden strings, one per size so a font is set only when it changes.
local widths, widthFont = {}, nil
function RC.Meter(size)
    if not RC.box then
        RC.box = CreateFrame("Frame", nil, UIParent)
        RC.box:Hide()
        RC.meters = {}
    end
    local m = RC.meters[size]
    if not m then
        m = RC.box:CreateFontString(nil, "OVERLAY")
        RC.meters[size] = m
    end
    if m._font ~= AT.FONT then
        m:SetFont(AT.FONT, size, "")
        m._font = AT.FONT
    end
    return m
end

function RC.Width(text, size)
    if widthFont ~= AT.FONT then widths, widthFont = {}, AT.FONT end
    local key = size .. "\0" .. text
    local w = widths[key]
    if w then return w end
    local m = RC.Meter(size)
    m:SetText(text)
    w = (m.GetUnboundedStringWidth and m:GetUnboundedStringWidth()) or m:GetStringWidth() or 0
    -- a string can measure 0 while its font file still loads: a generous guess, measured again next time
    if type(w) ~= "number" or (w <= 0 and text ~= "") then return #text * size * 0.62 end
    widths[key] = w
    return w
end

-- How many lines a 12 high name takes in `room`: at least its width over the room, more where words break early.
function RC.Lines(text, room)
    local least = math.ceil(RC.Width(text, 12) / room)
    if not RC.wrap then
        RC.Meter(12)
        RC.wrap = RC.box:CreateFontString(nil, "OVERLAY")
    end
    local m = RC.wrap
    m:SetFont(AT.FONT, 12, "")
    m:SetWidth(room)
    m:SetWordWrap(true)
    m:SetText(text)
    local n = m.GetNumLines and m:GetNumLines()
    if type(n) == "number" and n > least then return n end
    return least
end

-- A row's natural width (nothing cut, one line) and, on a record row, its name's width. The pieces and their
-- places are AD_Options' own (Options.RailNameX / RailPieces / RailLabel / RAIL_COL), so this never drifts
-- from what the row draws.
function RC.Need(item, packUpd)
    local K = Options.RAIL_COL
    local x = Options.RailNameX(item)
    if x and item.rec then
        local nw = RC.Width(item.label or item.rec.name or "", 12)
        local w = x + nw + K.text
        local off, pe, why = Options.RailPieces(item, packUpd)
        if off then w = w + RC.Width(Tr(off), 8) + 12 + K.gap end
        if pe then w = w + math.ceil(RC.Width(Tr("Update"), 9)) + 18 + K.gap end
        if why then w = w + RC.Width(Tr(why), 8) + 12 + K.gap end
        return w, nw
    end
    local text, lx, size = Options.RailLabel(item)
    if not text then return 0, 0 end
    -- + New Layout is centred: its words and 8 a side
    if item.kind == "newlayout" then return RC.Width(text, size) + 16, 0 end
    return lx + RC.Width(text, size) + 8, 0
end

-- The rail width around a row: the row's insets in the list (6 + 5), the list's right inset and the scroll lane.
function RC.Around()
    return 11 + 6 + AT.ScrollExtra()
end

-- The sidebar's floor: the widest row of everything the View can list (every fold open), capped at RC.CAP,
-- never under RC.MIN. Opening a fold never moves the edge.
function RC.Floor(packUpd)
    if packUpd == nil and Options.Home then packUpd = Options.Home.UpdateByLayout() end
    local most = 0
    for _, item in ipairs(Options.BuildRailList(true)) do
        local w = RC.Need(item, packUpd)
        if w > most then most = w end
    end
    local w = math.ceil(most) + RC.SLACK + RC.Around()
    return math.min(RC.CAP, math.max(RC.MIN, w))
end

-- The sidebar at its saved width, never under the floor (a drag keeps its own width); returns a row's width.
function RC.Fit(packUpd)
    local host = Options.railHost
    local rail = host and host:GetParent()
    if not rail then return nil end
    local w = rail:GetWidth() or 0
    if not Options.railDragging then
        local want = math.max(RC.MIN, math.min(tonumber(Store.GetSetting("railW")) or Options.RAIL_W or 232, RC.MAX))
        w = math.max(RC.Floor(packUpd), want)
        if rail:GetWidth() ~= w then rail:SetWidth(w) end
    end
    RC.LayHead()
    return w - RC.Around()
end

-- Extra height for a record row whose name needs more than one line at row width rowW; 0 when one will do.
function RC.Extra(item, rowW, packUpd)
    if not (item.rec and Options.RailNameX(item)) then return 0 end
    local need, nw = RC.Need(item, packUpd)
    if need + RC.SLACK <= rowW then return 0 end
    local room = math.max(24, rowW - RC.SLACK - (need - nw))
    local lines = RC.Lines(item.label or item.rec.name or "", room)
    return (lines > 1) and (lines - 1) * RC.LINE_H or 0
end

-- One header glyph: the column's picture, faint, with the column's tooltip.
function RC.Glyph(h, tex, title, body)
    local g = CreateFrame("Frame", nil, h)
    g:EnableMouse(true)
    g.tex = g:CreateTexture(nil, "OVERLAY")
    g.tex:SetSize(14, 14)
    g.tex:SetPoint("CENTER", 0, 0)
    g.tex:SetTexture(tex)
    g.tex:SetVertexColor(COL.faint[1], COL.faint[2], COL.faint[3], 1)
    AT.Tooltip(g, title, body)
    return g
end

-- The columns' header under the LAYOUTS / View line: the eye over the eye column, the lock over the lock
-- column, a hairline under them. Shown and hidden with the layouts list (AD_ModulesNav's parts).
function RC.MakeHead(rail)
    local h = CreateFrame("Frame", nil, rail)
    h:SetHeight(RC.HEAD_H)
    h:SetPoint("TOPLEFT", rail, "TOPLEFT", 6, RC.HEAD_Y)
    h:SetPoint("TOPRIGHT", rail, "TOPRIGHT", -6, RC.HEAD_Y)
    h.line = h:CreateTexture(nil, "ARTWORK")
    h.line:SetColorTexture(COL.line[1], COL.line[2], COL.line[3], 1)
    h.line:SetPoint("BOTTOMLEFT", 0, 0)
    h.line:SetPoint("BOTTOMRIGHT", 0, 0)
    h.eye = RC.Glyph(h, Options.EYE_TEX, "Show on screen while editing",
        "Each row's eye hides it on screen while this window is open, or shows one that does not load here.")
    h.lock = RC.Glyph(h, Options.LOCK_TEX, "Lock in place", "Stops it being dragged on screen.")
    RC.head = h
    RC.LayHead()
    return h
end

-- The glyphs over the rows' columns, to the pixel: a row ends 5 inside the list, the list ends the scroll lane
-- short of the host, the host 6 inside the rail, where the header ends too.
function RC.LayHead()
    local h = RC.head
    if not h then return end
    local K = Options.RAIL_COL
    h.line:SetHeight(AT.Hairline(h))
    local base = 5 + AT.ScrollExtra()
    for _, g in ipairs({ { h.eye, K.eye }, { h.lock, K.lock } }) do
        g[1]:ClearAllPoints()
        g[1]:SetSize(AT.PixelSize(h, K.w), RC.HEAD_H)
        g[1]:SetPoint("RIGHT", h, "RIGHT", -(base + AT.PixelSize(h, g[2])), 0)
    end
end
