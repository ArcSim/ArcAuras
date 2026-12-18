-- AD_ModulesNav: the rail's Layouts / Modules switch, the module list the rail
-- becomes on Modules (the modules in use by what they do, then the rest), and
-- the pins: shortcuts over the rail's ADDON rows on Layouts and entries in the
-- game's addon menu. AD_Options builds the rail and hands its parts to Build;
-- every rail paint calls Sync.
local ADDON, NS = ...
local Options = NS.Options
if not (Options and Options.Modules) then return end
local AT = NS.AT
local COL = AT.COL
local Tr = AT.Tr
local Store = NS.Store
local MOD = Options.Modules

local NAV = { rows = {}, caps = {}, pinRows = {}, menu = {} }
MOD.Nav = NAV

NAV.TOP = 34        -- the switch's top, under the search box
NAV.SEG_H = 30
NAV.LIST_TOP = 70   -- the module list's top, where Home sits on Layouts
NAV.FOOT_H = 130    -- the ADDON foot: its caption and four rows
NAV.PIN_H = 26      -- a PINNED shortcut row
NAV.PIN_CAP = 18
NAV.OPEN_GAP = 3    -- the open button to the pin, or to a PINNED row's edge
NAV.ROW_H, NAV.CAP_H, NAV.ALL_H = 38, 26, 34

function NAV.Mode()
    local ui = Options.ui or {}
    return (ui.selType == "modules") and "modules" or "layouts"
end

-- The panes of the Layouts side a return can land on without a record.
NAV.PANES = { home = true, ie = true, settings = true, skins = true, defaults = true, newlayout = true }

-- Back to the Layouts side: the pick it had when Modules opened, while it
-- still exists, else Home.
function NAV.Back()
    local last = NAV.last
    local t, id = last and last[1], last and last[2]
    if t and NAV.PANES[t] then
        Options.Select(t, id)
    elseif (t == "layout" or t == "free" or t == "group" or t == "bar") and id and Store.Get(id) then
        Options.Select(t, id)
    else
        Options.Select("home")
    end
end

function NAV.Pick(mode)
    AT.CloseDropdown()
    if mode == "modules" then
        Options.Select("modules")
    elseif NAV.Mode() == "modules" then
        NAV.Back()
    end
end

-- The switch

function NAV.SegHalf(seg, label, mode)
    local b = CreateFrame("Button", nil, seg)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetPoint("BOTTOMLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMRIGHT", 0, 0)
    b.bar:SetHeight(2)
    b.bar:SetColorTexture(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    b.fs = b:CreateFontString(nil, "OVERLAY")
    b.fs:SetFont(AT.FONT, 12, "")
    b.fs:SetPoint("CENTER", 0, 0)
    b.fs:SetText(Tr(label))
    b._mode = mode
    b:SetScript("OnClick", function() NAV.Pick(mode) end)
    b:SetScript("OnEnter", function(s) s._hot = true NAV.PaintSeg() end)
    b:SetScript("OnLeave", function(s) s._hot = nil NAV.PaintSeg() end)
    return b
end

function NAV.MakeSeg(rail)
    local seg = CreateFrame("Frame", nil, rail, "BackdropTemplate")
    seg:SetHeight(NAV.SEG_H)
    seg:SetPoint("TOPLEFT", 6, -NAV.TOP)
    seg:SetPoint("TOPRIGHT", -6, -NAV.TOP)
    AT.Skin(seg, COL.well, COL.line2)
    seg.lay = NAV.SegHalf(seg, "Layouts", "layouts")
    seg.mod = NAV.SegHalf(seg, "Modules", "modules")
    seg.lay:SetPoint("TOPLEFT", 1, -1)
    seg.lay:SetPoint("BOTTOMLEFT", 1, 1)
    seg.mod:SetPoint("TOPLEFT", seg.lay, "TOPRIGHT", 0, 0)
    seg.mod:SetPoint("BOTTOMRIGHT", -1, 1)
    -- each half a whole number of units wide
    local function fit(_, w)
        if w and w > 2 then seg.lay:SetWidth(math.floor((w - 2) / 2)) end
    end
    seg:SetScript("OnSizeChanged", fit)
    fit(seg, seg:GetWidth())
    NAV.seg = seg
    return seg
end

function NAV.PaintSeg()
    local seg = NAV.seg
    if not seg then return end
    local mode = NAV.Mode()
    for _, b in ipairs({ seg.lay, seg.mod }) do
        local on = b._mode == mode
        local fill, ink = COL.well, COL.dim
        if on then fill, ink = COL.sel, COL.ink
        elseif b._hot then fill, ink = COL.btnHover, COL.ink end
        b.bg:SetColorTexture(fill[1], fill[2], fill[3], 1)
        b.fs:SetTextColor(ink[1], ink[2], ink[3])
        b.bar:SetShown(on)
    end
end

-- The module list

-- A rail row's fill and left accent, the way the layouts tree paints a pick.
function NAV.Chrome(b)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.accent = b:CreateTexture(nil, "ARTWORK")
    b.accent:SetPoint("TOPLEFT", 0, 0)
    b.accent:SetPoint("BOTTOMLEFT", 0, 0)
    b.accent:SetWidth(2)
    b.accent:SetColorTexture(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    b:SetScript("OnEnter", function(s) s._hot = true NAV.PaintRow(s) end)
    b:SetScript("OnLeave", NAV.Leave)
end

-- Leaving onto the row's own pin keeps the row lit.
function NAV.Leave(b)
    b._hot = (b.IsMouseOver and b:IsMouseOver()) or nil
    NAV.PaintRow(b)
end

-- The "All modules" row: four small squares, the shelves' sign.
function NAV.MakeAll(list)
    local b = CreateFrame("Button", nil, list)
    b:SetHeight(NAV.ALL_H)
    NAV.Chrome(b)
    b.squares = {}
    for i = 0, 3 do
        local x, y = 10 + (i % 2) * 8, -(10 + math.floor(i / 2) * 8)
        for _, e in ipairs({ { 0, 0, 6, 1 }, { 0, -5, 6, 1 }, { 0, 0, 1, 6 }, { 5, 0, 1, 6 } }) do
            local t = b:CreateTexture(nil, "ARTWORK")
            t:SetPoint("TOPLEFT", x + e[1], y + e[2])
            t:SetSize(e[3], e[4])
            b.squares[#b.squares + 1] = t
        end
    end
    b.name = b:CreateFontString(nil, "OVERLAY")
    b.name:SetFont(AT.FONT, 12, "")
    b.name:SetPoint("LEFT", 34, 0)
    b.name:SetText(Tr("All modules"))
    b:SetScript("OnClick", function()
        AT.CloseDropdown()
        Options.Select("modules")
    end)
    NAV.all = b
    return b
end

function NAV.MakeRow(list, m)
    local b = CreateFrame("Button", nil, list)
    b:SetHeight(NAV.ROW_H)
    b._mod = m
    NAV.Chrome(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(26, 26)
    b.icon:SetPoint("LEFT", 10, 0)
    b.icon:SetTexture(MOD.Icon(m))
    b.name = b:CreateFontString(nil, "OVERLAY")
    b.name:SetFont(AT.FONT, 12, "")
    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 10, 1)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    if b.name.SetMaxLines then b.name:SetMaxLines(2) end
    b.name:SetText(Tr(m.name))
    b.tag = b:CreateFontString(nil, "OVERLAY")
    b.tag:SetFont(AT.FONT, 10, "")
    b.tag:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 10, 0)
    b.tag:SetJustifyH("LEFT")
    b.tag:SetWordWrap(false)
    b.pin = MOD.MakePin(b, 22)
    b.pin:SetPoint("RIGHT", -8, 0)
    MOD.WirePin(b.pin, m)
    b.pin:HookScript("OnLeave", function() NAV.Leave(b) end)
    -- beside the pin's place, which stays its own while the pin hides: a hover never moves it
    b.open = MOD.MakeOpen(b, 22)
    b.open:SetPoint("RIGHT", -(8 + 22 + NAV.OPEN_GAP), 0)
    MOD.WirePin(b.open, m)
    b.open:HookScript("OnLeave", function() NAV.Leave(b) end)
    b:SetScript("OnClick", function()
        AT.CloseDropdown()
        Options.Select("modules", m.key)
    end)
    NAV.rows[m.key] = b
    return b
end

function NAV.PaintRow(b)
    local ui = Options.ui or {}
    local m = b._mod
    local here
    if m then here = ui.selType == "modules" and ui.selId == m.key
    else here = ui.selType == "modules" and not (ui.selId and MOD.byKey[ui.selId]) end
    local fill, a = COL.sel, 0
    if here then a = 1 elseif b._hot then fill, a = COL.btn, 1 end
    b.bg:SetColorTexture(fill[1], fill[2], fill[3], a)
    b.accent:SetShown(here and true or false)
    local used = (not m) or MOD.InUse(m)
    local ink = here and COL.ink or (used and COL.word or COL.dim)
    b.name:SetTextColor(ink[1], ink[2], ink[3])
    if not m then
        for _, t in ipairs(b.squares) do t:SetColorTexture(ink[1], ink[2], ink[3], 1) end
        return
    end
    b.icon:SetAlpha(used and 1 or 0.55)
    if b.icon.SetDesaturated then b.icon:SetDesaturated(not used) end
    -- the captions say enabled or disabled; a row's own line only says what
    -- they do not: its own addon runs, or why it cannot work here
    local st = MOD.State(m)
    local tag, tc = MOD.Tag(m)
    local say = st == "own" or st == "na"
    b.tag:SetShown(say)
    b.tag:SetText(say and Tr(tag) or "")
    b.tag:SetTextColor(tc[1], tc[2], tc[3])
    b.name:ClearAllPoints()
    if say then b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 10, 1)
    else b.name:SetPoint("LEFT", b.icon, "RIGHT", 10, 0) end
    -- the pin shows on a hovered row of a module in use, and stays while pinned
    local pinned = MOD.IsPinned(m.key)
    local pinOn = pinned or (used and b._hot == true)
    b.pin:SetShown(pinOn)
    if pinOn then MOD.PaintPin(b.pin) end
    local opens = MOD.CanOpen(m)
    b.open:SetShown(opens)
    -- a name the two buttons leave too little room for takes a second line
    b.name:SetWordWrap(opens)
    local w = (b:GetWidth() or 0) - 10 - 26 - 10 - ((used or pinned) and (22 + 8 + 6) or 8)
        - (opens and (22 + NAV.OPEN_GAP) or 0)
    if w > 20 then
        b.name:SetWidth(w)
        b.tag:SetWidth(w)
    end
end

function NAV.Cap(i)
    local fs = NAV.caps[i]
    if not fs then
        fs = NAV.list:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 9, "")
        fs:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
        NAV.caps[i] = fs
    end
    return fs
end

-- A row matches the search box's words, or there are none.
function NAV.Match(m)
    local q = (Options.ui and Options.ui.search) or ""
    q = q:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if q == "" then return true end
    return Tr(m.name):lower():find(q, 1, true) ~= nil or m.name:lower():find(q, 1, true) ~= nil
end

-- Lays the list out: All modules, the modules in use, then the rest.
function NAV.SyncList()
    local list = NAV.list
    if not list then return end
    local w = list:GetWidth() or 0
    local y, nc = 0, 0
    local function place(b, h)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
        b:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -y)
        b:SetHeight(h)
        b:Show()
        if w > 0 then b:SetWidth(w) end
        NAV.PaintRow(b)
        y = y + h
    end
    local function cap(text)
        nc = nc + 1
        local fs = NAV.Cap(nc)
        fs:ClearAllPoints()
        fs:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 12, -y - NAV.CAP_H + 7)
        fs:SetText(text)
        fs:Show()
        y = y + NAV.CAP_H
    end
    place(NAV.all, NAV.ALL_H)
    for _, b in pairs(NAV.rows) do b:Hide() end
    local on, off = {}, {}
    for _, m in ipairs(MOD.list) do
        if NAV.Match(m) then
            if MOD.InUse(m) then on[#on + 1] = m else off[#off + 1] = m end
        end
    end
    if #on > 0 then
        cap(Tr("ENABLED (%d)"):format(#on))
        for _, m in ipairs(on) do place(NAV.rows[m.key], NAV.ROW_H) end
    end
    if #off > 0 then
        cap(Tr("DISABLED (%d)"):format(#off))
        for _, m in ipairs(off) do place(NAV.rows[m.key], NAV.ROW_H) end
    end
    for i = nc + 1, #NAV.caps do NAV.caps[i]:Hide() end
    list:SetHeight(math.max(1, y + 6))
    if NAV.host and NAV.host.UpdateScroll then NAV.host:UpdateScroll() end
end

-- The pins on the Layouts side

function NAV.PinRow(i)
    local r = NAV.pinRows[i]
    if r then return r end
    local p = NAV.parts
    r = CreateFrame("Button", nil, p.rail, "BackdropTemplate")
    r:SetHeight(24)
    r:SetFrameLevel(p.rail:GetFrameLevel() + 20)
    AT.Skin(r, COL.well, COL.well)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 8, 0)
    r.name = r:CreateFontString(nil, "OVERLAY")
    r.name:SetFont(AT.FONT, 12, "")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.name:SetPoint("RIGHT", -8, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    if p.chrome then p.chrome(r) end
    if p.paint then p.paint(r, false, "child") end
    r:SetScript("OnClick", function(s)
        AT.CloseDropdown()
        if s._key then Options.Select("modules", s._key) end
    end)
    r.open = MOD.MakeOpen(r, 20)
    r.open:SetPoint("RIGHT", -NAV.OPEN_GAP, 0)
    NAV.pinRows[i] = r
    return r
end

-- The foot grows by the PINNED block on the Layouts side; the tree and the
-- module list end at its top.
function NAV.SyncFoot(mode)
    local p = NAV.parts
    if not p then return end
    local pins = (mode == "layouts") and MOD.Pins() or {}
    local n = #pins
    local footH = NAV.FOOT_H + ((n > 0) and (NAV.PIN_CAP + n * NAV.PIN_H) or 0)
    if NAV.footH ~= footH then
        NAV.footH = footH
        p.foot:SetHeight(footH)
        p.railHost:SetPoint("BOTTOMRIGHT", -6, footH + 1)
        NAV.host:SetPoint("BOTTOMRIGHT", -6, footH + 1)
    end
    for i, key in ipairs(pins) do
        local r = NAV.PinRow(i)
        local m = MOD.byKey[key]
        r._key = key
        r.icon:SetTexture(MOD.Icon(m))
        r.name:SetText(Tr(m.name))
        MOD.WirePin(r.open, m)
        local opens = MOD.CanOpen(m)
        r.open:SetShown(opens)
        r.name:SetPoint("RIGHT", opens and -(NAV.OPEN_GAP + 20 + 6) or -8, 0)
        local y = NAV.FOOT_H + (n - i) * NAV.PIN_H
        r:ClearAllPoints()
        r:SetPoint("BOTTOMLEFT", 6, y)
        r:SetPoint("BOTTOMRIGHT", -6, y)
        r:Show()
    end
    for i = n + 1, #NAV.pinRows do NAV.pinRows[i]:Hide() end
    NAV.pinCap:ClearAllPoints()
    NAV.pinCap:SetPoint("BOTTOMLEFT", 9, NAV.FOOT_H + n * NAV.PIN_H + 3)
    NAV.pinCap:SetShown(n > 0)
end

-- The game's addon menu

-- From the game's addon menu: the module's own window, else Arc Auras on its page.
function NAV.OpenModule(key)
    local m = MOD.byKey[key]
    if MOD.CanOpen(m) then
        m.win.open()
        return
    end
    -- the window closes for combat and waits for it to end
    if Options.CombatBlocked and Options.CombatBlocked() then return end
    Options.Open()
    Options.Select("modules", key)
end

-- One entry per pin, in pin order after what the menu already lists. The menu
-- has no remove call: an entry no longer pinned is taken out of its list.
function NAV.SyncMenu()
    local F = AddonCompartmentFrame
    if not (F and F.RegisterAddon and type(F.registeredAddons) == "table") then return end
    local want, changed = {}, false
    for _, k in ipairs(MOD.Pins()) do want[k] = true end
    for k, entry in pairs(NAV.menu) do
        if not want[k] then
            for i = #F.registeredAddons, 1, -1 do
                if F.registeredAddons[i] == entry then table.remove(F.registeredAddons, i) end
            end
            NAV.menu[k] = nil
            changed = true
        end
    end
    for _, k in ipairs(MOD.Pins()) do
        if not NAV.menu[k] then
            local m = MOD.byKey[k]
            local entry = {
                text = Tr(m.name),
                icon = MOD.Icon(m),
                notCheckable = true,
                func = function() NAV.OpenModule(k) end,
            }
            NAV.menu[k] = entry
            F:RegisterAddon(entry)
        end
    end
    if changed and F.UpdateDisplay then F:UpdateDisplay() end
end

-- Build and sync

-- parts = { rail, foot, home, cat, viewDD, viewWord, railHost, colHead, paint, chrome }:
-- the rail AD_Options built (colHead: the eye and lock columns' header); paint and
-- chrome are its rail row painters.
function NAV.Build(parts)
    NAV.parts = parts
    local rail = parts.rail
    NAV.MakeSeg(rail)
    local host, list = AT.MakeScroll(rail)
    host:SetPoint("TOPLEFT", 0, -NAV.LIST_TOP)
    host:SetPoint("BOTTOMRIGHT", -6, NAV.FOOT_H + 1)
    host:HookScript("OnSizeChanged", function(_, w)
        if w and w > 0 then
            list:SetWidth(w - AT.ScrollExtra())
            if host:IsShown() then NAV.SyncList() end
        end
    end)
    host:Hide()
    NAV.host, NAV.list = host, list
    NAV.MakeAll(list)
    for _, m in ipairs(MOD.list) do NAV.MakeRow(list, m) end
    NAV.pinCap = parts.foot:CreateFontString(nil, "OVERLAY")
    NAV.pinCap:SetFont(AT.FONT, 9, "")
    NAV.pinCap:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    NAV.pinCap:SetText(Tr("PINNED"))
    NAV.pinCap:Hide()
    NAV.footH = NAV.FOOT_H
    -- the NEW dot rides the Modules half of the switch
    MOD.PaintRailDot(NAV.seg.mod)
end

-- Every rail paint: the switch, which side shows, the list, the foot.
function NAV.Sync()
    local p = NAV.parts
    if not p then return end
    local mode = NAV.Mode()
    local ui = Options.ui or {}
    if mode == "layouts" then NAV.last = { ui.selType, ui.selId } end
    local lay = mode == "layouts"
    for _, k in ipairs({ "home", "cat", "viewDD", "viewWord", "railHost", "colHead" }) do
        if p[k] then p[k]:SetShown(lay) end
    end
    NAV.host:SetShown(not lay)
    NAV.PaintSeg()
    NAV.SyncFoot(mode)
    if not lay then NAV.SyncList() end
    MOD.PaintRailDot(NAV.seg.mod)
end

NS.Events.On("PLAYER_LOGIN", "admodulesnav", function() NAV.SyncMenu() end)
