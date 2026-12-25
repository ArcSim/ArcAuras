-- A spell icon's Tracking tab in two steps: the spells its cooldown follows,
-- then the aura on it. Each step lists what it tracks (click one for its own
-- settings, x to drop it) over one field that adds another by name or ID.
local ADDON, NS = ...

local Store = NS.Store
local AT = NS.AT
local COL = AT.COL
local Options = NS.Options

local TL = {}
Options.TrackList = TL

local function Tr(s) return AT.Tr(s) end

TL.ITEM_H, TL.ITEM_GAP = 22, 3
TL.FIELD_W = 170
-- a long list fills rows across its column, at most this wide, before it goes down
TL.LIST_W = 420
-- a list that only shows its spells turns to bare squares past this many lines
TL.SHOW_LINES = 3
TL.LIST_ROWS, TL.LIST_ROW_H = 10, 22
TL.POP_W = 260
TL.SPELL_COLOR = { 0.95, 0.76, 0.31 }
TL.AURA_COLOR = { 0.71, 0.55, 0.95 }

local function SpellName(sid)
    sid = tonumber(sid)
    if not sid then return nil end
    local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(sid) -- raw-id: a listed ID's own name in the panel
    if issecretvalue and issecretvalue(n) then n = nil end
    return (type(n) == "string" and n ~= "") and n or nil
end
local function SpellTex(sid)
    local t = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(sid) -- raw-id: a listed ID's own art in the panel
    if issecretvalue and issecretvalue(t) then t = nil end
    return t or 134400
end
TL.SpellName = SpellName

-- a typed name or ID: the spell's ID, or nil
function TL.Resolve(text)
    if type(text) ~= "string" then return nil end
    text = text:match("^%s*(.-)%s*$")
    if text == "" then return nil end
    local n = tonumber(text)
    if n then
        n = math.floor(n)
        return n > 0 and n or nil
    end
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(text) -- raw-id: a typed name to its ID
    local id = type(info) == "table" and info.spellID or nil
    if issecretvalue and issecretvalue(id) then return nil end
    return tonumber(id)
end

-- Data

-- which item of each list is open, per icon
TL.sel = {}
local function Sel(r, which)
    local t = r and TL.sel[r.id]
    return (t and t[which]) or 1
end
local function SetSel(r, which, i)
    if not r then return end
    TL.sel[r.id] = TL.sel[r.id] or {}
    TL.sel[r.id][which] = i
end
TL.Sel, TL.SetSel = Sel, SetSel

function TL.Spells(r)
    return (r and r.driver) and Store.SpellChoices(r.driver) or {}
end

-- a spell joins the list; the first one also names the icon
function TL.AddSpell(r, sid)
    sid = tonumber(sid)
    if not (r and r.driver and sid and sid > 0) then return false end
    local d = r.driver
    for _, id in ipairs(Store.SpellChoices(d)) do
        if id == sid then return false end
    end
    if not tonumber(d.spellID) then
        d.spellID = sid
        local n = SpellName(sid)
        if n then r.name = n end
    else
        local alts = type(d.spellAlts) == "table" and d.spellAlts or {}
        alts[#alts + 1] = sid
        d.spellAlts = alts
    end
    return true
end

-- a spell leaves; the next one takes the icon's place when the first goes
function TL.RemoveSpell(r, i)
    local d = r and r.driver
    if not d then return false end
    local list = Store.SpellChoices(d)
    if #list < 2 or not list[i] then return false end
    local gone = list[i]
    table.remove(list, i)
    d.spellID = list[1]
    table.remove(list, 1)
    d.spellAlts = (#list > 0) and list or nil
    if i == 1 then
        local n = SpellName(d.spellID)
        if n then r.name = n end
        -- the new first spell carries its own settings as the icon's
        local p = type(d.spellOpts) == "table" and d.spellOpts[d.spellID]
        if p then
            for key, field in pairs(Store.SPELL_OPT_FIELDS) do
                if p[key] ~= nil then d[field] = p[key] end
            end
            d.spellOpts[d.spellID] = nil
        end
    end
    if type(d.spellOpts) == "table" then d.spellOpts[gone] = nil end
    if not Store.HasSpellAlts(d) then d.spellOpts = nil end
    local s = Sel(r, "spell")
    if s >= i and s > 1 then SetSel(r, "spell", s - 1) end
    return true
end

function TL.Auras(r)
    local ov = Options.OverlayOf(r)
    return ov and Store.AuraIDList(ov) or {}
end

function TL.AddAura(r, sid)
    sid = tonumber(sid)
    local ov = Options.OverlayOf(r)
    if not (ov and sid and sid > 0) then return false end
    local ids = Store.AuraIDList(ov)
    for _, id in ipairs(ids) do
        if id == sid then return false end
    end
    ids[#ids + 1] = sid
    Options.SetAuraSpellIDs(ov, ids)
    return true
end

function TL.RemoveAura(r, i)
    local ov = Options.OverlayOf(r)
    if not ov then return false end
    local ids = Store.AuraIDList(ov)
    if #ids < 2 or not ids[i] then return false end
    local gone = ids[i]
    if i == 1 then
        -- the next aura's own settings become the shape's
        local nxt = ids[2]
        local p = type(ov.per) == "table" and ov.per[nxt]
        if p then
            if p.auraType then ov.auraType = p.auraType end
            if p.unit then ov.unit, ov.unit2, ov.units = p.unit, nil, nil end
            if p.caster then ov.caster = (p.caster ~= "any") and p.caster or nil; ov.ownOnly = nil end
            ov.per[nxt] = nil
        end
    end
    table.remove(ids, i)
    Options.SetAuraSpellIDs(ov, ids)
    if type(ov.per) == "table" then
        ov.per[gone] = nil
        if not next(ov.per) then ov.per = nil end
    end
    local s = Sel(r, "aura")
    if s >= i and s > 1 then SetSel(r, "aura", s - 1) end
    return true
end

-- The add list's rows: { head = text } or { sid, name }; what is tracked is left out.
function TL.SpellSource(r, query)
    local out, have = {}, {}
    for _, id in ipairs(TL.Spells(r)) do
        have[id] = true
        local n = SpellName(id)
        if n then have[n] = true end
    end
    local Cat = NS.SpellCatalog
    local hits = Cat and Cat.Search and Cat.Search(query, 60) or {}
    local rows = {}
    for _, e in ipairs(hits) do
        if not have[e.spellID] and not have[e.name] then
            have[e.name] = true
            rows[#rows + 1] = { sid = e.spellID, name = e.name }
        end
    end
    if #rows > 0 then
        out[1] = { head = "YOUR SPELLS" }
        for _, x in ipairs(rows) do out[#out + 1] = x end
    end
    return out
end

function TL.AuraSource(r, query)
    local out, have = {}, {}
    for _, id in ipairs(TL.Auras(r)) do
        have[id] = true
        local n = SpellName(id)
        if n then have[n] = true end
    end
    local q = (query or ""):lower():match("^%s*(.-)%s*$")
    local function fits(sid, name)
        if q == "" then return true end
        if q:match("^%d+$") then return tostring(sid):find(q, 1, true) == 1 end
        return name:lower():find(q, 1, true) ~= nil
    end
    local own = r and r.driver and Store.ShownSpell(r.driver)
    local ownName = own and SpellName(own)
    if own and ownName and not have[own] and not have[ownName] and fits(own, ownName) then
        out[#out + 1] = { head = "THIS SPELL'S OWN BUFF" }
        out[#out + 1] = { sid = own, name = ownName }
        have[ownName] = true
    end
    local XU = Options.ExtTriggersUI
    local lay = XU and XU.LayoutAuras and XU.LayoutAuras(r) or {}
    local rows = {}
    for _, e in ipairs(lay) do
        if not have[e.sid] and not have[e.name] and fits(e.sid, e.name) then rows[#rows + 1] = e end
    end
    if #rows > 0 then
        out[#out + 1] = { head = "AURAS IN THIS LAYOUT" }
        for _, x in ipairs(rows) do out[#out + 1] = x end
    end
    return out
end

-- Widgets

-- the section's band: a coloured edge and tag before its title, a line after
-- it, and a button at its end
function TL.Decorate(pg, tag, color, sub, button)
    local sec = pg._curSection
    local band = sec and sec.band
    if not band then return nil end
    local edge = band:CreateTexture(nil, "OVERLAY")
    edge:SetTexture(AT.WHITE)
    edge:SetVertexColor(color[1], color[2], color[3], 1)
    edge:SetPoint("TOPLEFT", 0, 0)
    edge:SetPoint("BOTTOMLEFT", 0, 0)
    edge:SetWidth(3)
    local chip = CreateFrame("Frame", nil, band, "BackdropTemplate")
    AT.Skin(chip, COL.head, { color[1], color[2], color[3], 0.55 })
    local tfs = chip:CreateFontString(nil, "OVERLAY")
    tfs:SetFont(AT.FONT, 10, "")
    tfs:SetTextColor(color[1], color[2], color[3])
    tfs:SetText(Tr(tag))
    tfs:SetPoint("CENTER", 0, 0)
    chip:SetSize(math.ceil((tfs:GetStringWidth() or 30) + 12), 14)
    chip:SetPoint("LEFT", band, "LEFT", 10, 0)
    sec.title:ClearAllPoints()
    sec.title:SetPoint("LEFT", chip, "RIGHT", 8, 0)
    local sfs = band:CreateFontString(nil, "OVERLAY")
    sfs:SetFont(AT.FONT, 10, "")
    sfs:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    sfs:SetText(Tr(sub))
    sfs:SetPoint("LEFT", sec.title, "RIGHT", 8, 0)
    local b
    if button then
        b = TL.RemoveButton(band, button.text, button.onClick)
        b:SetPoint("RIGHT", band, "RIGHT", -6, 0)
    end
    sec.tlChip, sec.tlSub, sec.tlButton = chip, sfs, b
    return sec
end

-- a small red "x  Remove ..." button
function TL.RemoveButton(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    AT.Skin(b, COL.box, COL.dangerEdge)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 11, "")
    fs:SetTextColor(COL.dangerInk[1], COL.dangerInk[2], COL.dangerInk[3])
    fs:SetText(text and ("x  " .. Tr(text)) or "x")
    fs:SetPoint("CENTER", 0, 0)
    b:SetSize(text and math.ceil((fs:GetStringWidth() or 60) + 16) or 18, text and 18 or 18)
    b:SetScript("OnEnter", function(self) self:SetBackdropColor(COL.dangerHover[1], COL.dangerHover[2], COL.dangerHover[3], 1) end)
    b:SetScript("OnLeave", function(self) self:SetBackdropColor(COL.box[1], COL.box[2], COL.box[3], 1) end)
    b:SetScript("OnClick", function() if onClick then onClick() end end)
    b.fs = fs
    return b
end

-- The room right of the section's label column, measured the way
-- AT.LayoutPage places that column (the page's width before the first layout).
function TL.ListRoom(row)
    local sec, pg = row._tlSec, row._tlPage
    local col = 0
    for _, r in ipairs(sec and sec.rows or {}) do
        local fs = r._colLabel
        if fs and ((not r._visibleFn) or r._visibleFn()) then
            local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
            if 10 + w + 16 > col then col = 10 + w + 16 end
        end
    end
    local bw = sec and sec.box and sec.box:GetWidth() or 0
    if bw <= 60 and pg then bw = (pg:GetWidth() or 0) - (pg._leadX or 0) - 12 end
    local room = bw - 12 - col - 12
    if room <= 60 then return TL.LIST_W end
    return math.min(TL.LIST_W, room)
end

-- the game's tooltip for a listed spell; no sid, or an ID no spell has: none
function TL.SpellTip(owner, sid, withID)
    if sid and SpellName(sid) then
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(sid) -- raw-id: a listed ID's own tooltip
        if withID then
            GameTooltip:AddLine(Tr("Spell ID: %s"):format(tostring(sid)), COL.arc[1], COL.arc[2], COL.arc[3])
        end
        GameTooltip:Show()
    elseif GameTooltip:IsOwned(owner) then
        GameTooltip:Hide()
    end
end

-- The list of what a step tracks: one small item each, all as wide as the
-- longest, filling rows across before going down.
-- getList() -> { sid, ... }; the open one is drawn selected. No `which`: the
-- list only shows its spells (nothing to open, no x).
function TL.ListRow(pg, label, vis, Rec, which, getList, onRemove, Relay)
    local row = AT.AddRow(pg, 26, vis)
    row._tlSec, row._tlPage = pg._curSection, pg
    local lbl = AT.RowLabel(row, label)
    local host = CreateFrame("Frame", nil, row)
    host:SetSize(TL.FIELD_W, 24)
    row._colLabel, row._colCtrl = lbl, host
    row.items = {}
    local function Item(i)
        local it = row.items[i]
        if it then return it end
        it = CreateFrame("Frame", nil, host, "BackdropTemplate")
        AT.Skin(it, COL.well, COL.line2)
        it:SetHeight(TL.ITEM_H)
        local b = CreateFrame("Button", nil, it)
        b:SetPoint("TOPLEFT", 0, 0)
        b:SetPoint("BOTTOMLEFT", 0, 0)
        it.art = b:CreateTexture(nil, "ARTWORK")
        it.art:SetSize(16, 16)
        it.art:SetPoint("LEFT", b, "LEFT", 3, 0)
        it.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        it.name = b:CreateFontString(nil, "OVERLAY")
        it.name:SetFont(AT.FONT, 12, "")
        it.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        it.name:SetPoint("LEFT", it.art, "RIGHT", 6, 0)
        it.name:SetWordWrap(false)
        it.id = b:CreateFontString(nil, "OVERLAY")
        it.id:SetFont(AT.FONT, 11, "")
        it.id:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
        it.id:SetPoint("LEFT", it.name, "RIGHT", 6, 0)
        b:SetScript("OnClick", function()
            local r = Rec()
            if not (r and which) then return end
            SetSel(r, which, it.i)
            if Relay then Relay() end
        end)
        b:SetScript("OnEnter", function() TL.SpellTip(b, it.sid, row.bare) end)
        b:SetScript("OnLeave", function() TL.SpellTip(b) end)
        it.btn = b
        if onRemove then
            it.x = TL.RemoveButton(it, nil, function()
                local r = Rec()
                if r and onRemove(r, it.i) and Relay then Relay() end
            end)
            it.x:SetPoint("RIGHT", it, "RIGHT", -2, 0)
        end
        row.items[i] = it
        return it
    end
    row._sync = function()
        local r = Rec()
        local list = r and getList(r) or {}
        local sel = 0
        if which then
            sel = r and Sel(r, which) or 1
            if sel > #list then sel = math.max(1, #list) end
        end
        local widest = 0
        for i, sid in ipairs(list) do
            local it = Item(i)
            it.i, it.sid = i, sid
            it.art:SetTexture(SpellTex(sid))
            it.name:SetText(SpellName(sid) or (Tr("Spell") .. " " .. sid))
            it.id:SetText(tostring(sid))
            local can = it.x ~= nil and #list > 1
            if it.x then it.x:SetShown(can) end
            local w = 3 + 16 + 6 + (it.name:GetStringWidth() or 0) + 6 + (it.id:GetStringWidth() or 0) + 6
            it.btn:SetWidth(math.ceil(w))
            w = math.ceil(w + (can and 20 or 0))
            if w > widest then widest = w end
            local on = i == sel
            local e = on and COL.focus or COL.line2
            local f = on and COL.sel or COL.well
            it:SetBackdropBorderColor(e[1], e[2], e[3], 1)
            it:SetBackdropColor(f[1], f[2], f[3], 1)
            it:Show()
        end
        for i = #list + 1, #row.items do row.items[i]:Hide() end
        -- as many across as the column holds, then the next row
        local room = TL.ListRoom(row)
        local function Across(w)
            return math.max(1, math.min(#list, math.floor((room + TL.ITEM_GAP) / (w + TL.ITEM_GAP))))
        end
        local cols = Across(widest)
        row.bare = not which and math.ceil(#list / cols) > TL.SHOW_LINES
        if row.bare then
            widest = TL.ITEM_H
            cols = Across(widest)
        end
        for i = 1, #list do
            local it = row.items[i]
            it.name:SetShown(not row.bare)
            it.id:SetShown(not row.bare)
            if row.bare then it.btn:SetWidth(widest) end
            local c, l = (i - 1) % cols, math.floor((i - 1) / cols)
            it:SetWidth(widest)
            it:ClearAllPoints()
            it:SetPoint("TOPLEFT", host, "TOPLEFT", c * (widest + TL.ITEM_GAP), -l * (TL.ITEM_H + TL.ITEM_GAP))
        end
        row.cols = cols
        local n = math.max(1, math.ceil(#list / cols))
        local h = n * TL.ITEM_H + (n - 1) * TL.ITEM_GAP
        host:SetSize(math.max(cols * widest + (cols - 1) * TL.ITEM_GAP, 40), h)
        local want = h + 4
        if row._h ~= want then row._h = want; row:SetHeight(want) end
        lbl:ClearAllPoints()
        lbl:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -6)
    end
    return row
end

-- The add list under a field: heads and rows, ten rows before it scrolls.
local pop
local function Pop()
    if pop then return pop end
    pop = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    AT.Skin(pop, COL.panel, COL.line2)
    pop:SetFrameStrata("DIALOG")
    pop:SetToplevel(true)
    pop:EnableMouse(true)
    pop:SetClampedToScreen(true)
    -- the wheel over its edges stays here: the page behind would scroll and close it
    pop:EnableMouseWheel(true)
    pop:SetScript("OnMouseWheel", function() end)
    pop:Hide()
    local host, content = AT.MakeScroll(pop)
    host:SetPoint("TOPLEFT", pop, "TOPLEFT", 4, -4)
    host:SetPoint("RIGHT", pop, "RIGHT", -4, 0)
    pop.host, pop.content, pop.rows = host, content, {}
    local none = pop:CreateFontString(nil, "OVERLAY")
    none:SetFont(AT.FONT, 11, "")
    none:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    none:SetPoint("TOPLEFT", pop, "TOPLEFT", 10, -8)
    pop.none = none
    pop:SetScript("OnHide", function() if AT.openDropdown == pop then AT.openDropdown = nil end end)
    return pop
end
TL.Pop = function() return pop end

local function PopRow(i)
    local rw = pop.rows[i]
    if rw then return rw end
    rw = CreateFrame("Button", nil, pop.content)
    rw:SetHeight(TL.LIST_ROW_H)
    rw.hot = rw:CreateTexture(nil, "BACKGROUND")
    rw.hot:SetTexture(AT.WHITE)
    rw.hot:SetAllPoints()
    rw.hot:SetVertexColor(COL.btnHover[1], COL.btnHover[2], COL.btnHover[3], 1)
    rw.hot:Hide()
    rw.art = rw:CreateTexture(nil, "ARTWORK")
    rw.art:SetSize(14, 14)
    rw.art:SetPoint("LEFT", rw, "LEFT", 10, 0)
    rw.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    rw.name = rw:CreateFontString(nil, "OVERLAY")
    rw.name:SetFont(AT.FONT, 12, "")
    rw.name:SetWordWrap(false)
    rw.name:SetJustifyH("LEFT")
    rw.id = rw:CreateFontString(nil, "OVERLAY")
    rw.id:SetFont(AT.FONT, 11, "")
    rw.id:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    rw.id:SetPoint("RIGHT", rw, "RIGHT", -8, 0)
    rw:SetScript("OnEnter", function(self) if self.sid then self.hot:Show() end end)
    rw:SetScript("OnLeave", function(self) self.hot:Hide() end)
    rw:SetScript("OnClick", function(self) if self.sid and pop.onPick then pop.onPick(self.sid) end end)
    pop.rows[i] = rw
    return rw
end

-- fills the list for the field's text: the source's rows, else a typed ID
function TL.FillPop(box, source, r)
    local text = box:GetText() or ""
    local rows = source(r, text)
    local q = text:match("^%s*(.-)%s*$")
    if #rows == 0 and q:match("^%d+$") then
        local sid = tonumber(q)
        rows = { { head = "BY ID" }, { sid = sid, name = SpellName(sid) or (Tr("Spell") .. " " .. sid) } }
    end
    TL.FillRows(rows)
end

-- rows: { head = text } | { sid, name } | { sid = value, name = words, plain = true }
function TL.FillRows(rows)
    local w = TL.POP_W - 8
    local sb = #rows > TL.LIST_ROWS
    for i, e in ipairs(rows) do
        local rw = PopRow(i)
        rw.sid = e.sid
        if e.head then
            rw.art:Hide()
            rw.id:SetText("")
            rw.name:ClearAllPoints()
            rw.name:SetPoint("LEFT", rw, "LEFT", 8, -2)
            rw.name:SetFont(AT.FONT, 10, "")
            rw.name:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
            rw.name:SetText(Tr(e.head))
        else
            rw.art:SetShown(not e.plain)
            if not e.plain then rw.art:SetTexture(SpellTex(e.sid)) end
            rw.name:ClearAllPoints()
            if e.plain then
                rw.name:SetPoint("LEFT", rw, "LEFT", 10, 0)
            else
                rw.name:SetPoint("LEFT", rw.art, "RIGHT", 8, 0)
            end
            rw.name:SetPoint("RIGHT", rw.id, "LEFT", -6, 0)
            rw.name:SetFont(AT.FONT, 12, "")
            rw.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
            rw.name:SetText(e.plain and Tr(e.name) or e.name)
            rw.id:SetText(e.plain and "" or tostring(e.sid))
        end
        rw:ClearAllPoints()
        rw:SetPoint("TOPLEFT", pop.content, "TOPLEFT", 0, -(i - 1) * TL.LIST_ROW_H)
        rw:SetWidth(w - (sb and (AT.ScrollW + 4) or 0))
        rw:Show()
    end
    for i = #rows + 1, #pop.rows do pop.rows[i]:Hide() end
    local shown = math.min(#rows, TL.LIST_ROWS)
    pop.content:SetSize(w, math.max(1, #rows * TL.LIST_ROW_H))
    pop.host:SetHeight(math.max(1, shown * TL.LIST_ROW_H))
    pop.host:SetShown(shown > 0)
    pop.none:SetShown(shown == 0)
    pop.none:SetText(Tr("Nothing matches"))
    pop:SetHeight((shown > 0 and shown * TL.LIST_ROW_H or 18) + 8)
    pop.host:UpdateScroll()
    pop.shown = rows
end

-- One field that adds to a list: type a name or ID, pick from the list under
-- it or press Enter; the field then clears.
function TL.AddRow(pg, label, hint, vis, Rec, source, onAdd, Relay)
    local row = AT.AddRow(pg, 26, vis)
    local lbl = AT.RowLabel(row, label)
    local box = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    box:SetSize(TL.FIELD_W, 20)
    AT.Skin(box, COL.well, COL.line)
    box:SetFont(AT.FONT, 11, "")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    box:SetAutoFocus(false)
    local hfs = box:CreateFontString(nil, "OVERLAY")
    hfs:SetFont(AT.FONT, 11, "")
    hfs:SetPoint("LEFT", 6, 0)
    hfs:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    hfs:SetText(Tr(hint))
    row._colLabel, row._colCtrl = lbl, box
    local function add(sid)
        local r = Rec()
        if not (r and sid) then return end
        box:SetText("")
        box:ClearFocus()
        if pop then pop:Hide() end
        if onAdd(r, sid) and Relay then Relay() end
    end
    local function open()
        local p = Pop()
        if AT.openDropdown and AT.openDropdown ~= p then AT.CloseDropdown() end
        p.onPick = add
        p.box = box
        p:SetParent(UIParent)
        p:SetFrameStrata("DIALOG")
        p:SetWidth(TL.POP_W)
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
        TL.FillPop(box, source, Rec())
        p.host:SetVerticalScroll(0)
        p:Show()
        AT.openDropdown = p
    end
    box:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1)
        open()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1)
    end)
    box:SetScript("OnTextChanged", function(self)
        hfs:SetShown((self:GetText() or "") == "")
        if pop and pop:IsShown() and pop.box == self then TL.FillPop(self, source, Rec()) end
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        if pop and pop.box == self then pop:Hide() end
    end)
    box:SetScript("OnEnterPressed", function(self)
        -- the list's first row, else the typed name or ID
        local first
        for _, e in ipairs((pop and pop.box == self and pop.shown) or {}) do
            if e.sid then first = e.sid break end
        end
        add(first or TL.Resolve(self:GetText()))
    end)
    row.box, row.open = box, open
    row._sync = function() hfs:SetShown((box:GetText() or "") == "") end
    return row
end

-- the form replacing the open spell right now, or nil (Store.PinnedReplacedBy for one spell)
function TL.ReplacedBy(r)
    local d = r and r.driver
    if not d then return nil end
    local list = Store.SpellChoices(d)
    local sid = list[math.min(Sel(r, "spell"), #list)]
    if not sid or Store.SpellOpt(d, sid, "noOverride") ~= true then return nil end
    local rid = Store.RecordSpellID(d, sid)
    local cur = rid and C_Spell and C_Spell.GetOverrideSpell and C_Spell.GetOverrideSpell(rid) -- raw-id: the pinned spell's live form, for the note
    if issecretvalue and issecretvalue(cur) then return nil end
    if cur and cur ~= rid then return cur end
    return nil
end

-- The two steps

-- Builds the spell icon's Tracking rows. SelIcon: the record being edited;
-- vis: the Tracking tab shows; win: the dropdowns' owner; Relay: repaint;
-- iconRows(vis): the icon's own schema rows that sit in the first step.
function TL.Build(pg, win, SelIcon, vis, Relay, iconRows)
    local function spellVis()
        local r = SelIcon()
        return vis() and r ~= nil and r.kind == "spell"
    end
    local function Changed(what)
        local r = SelIcon()
        if not r then return end
        Store.Dirty(what or "tree", r.id)
        if Relay then Relay() end
    end
    local function SelSpell()
        local r = SelIcon()
        local list = TL.Spells(r)
        return list[math.min(Sel(r, "spell"), #list)]
    end

    -- 1  The cooldown
    AT.Section(pg, "1  The cooldown", { visibleFn = spellVis })
    TL.Decorate(pg, "SPELL", TL.SPELL_COLOR, "what the icon counts down")
    TL.spellList = TL.ListRow(pg, "Tracking", spellVis, SelIcon, "spell", TL.Spells,
        function(r, i)
            local ok = TL.RemoveSpell(r, i)
            if ok then Store.Dirty("tree") end
            return ok
        end, Relay)
    AT.RowToggle(pg, "Auto rank (follow my known rank)",
        function() local r = SelIcon() return r ~= nil and Store.AutoRankOn(r.driver, SelSpell()) end,
        function(v)
            local r = SelIcon()
            if not r then return end
            -- on by default: only off is stored
            local val = false
            if v then val = nil end
            Store.SetSpellOpt(r.driver, SelSpell(), "autoRank", val)
            Changed("style")
        end,
        function() return spellVis() and NS.IsForever == true end,
        "WoW Forever: follows the rank you currently know, by name, so a new rank needs no new ID. Off: tracks the exact ID.")
    AT.RowToggle(pg, "Ignore spell overrides",
        function() local r = SelIcon() return r ~= nil and Store.SpellOpt(r.driver, SelSpell(), "noOverride") == true end,
        function(v)
            local r = SelIcon()
            if not r then return end
            Store.SetSpellOpt(r.driver, SelSpell(), "noOverride", v and true or nil)
            Changed("style")
        end,
        spellVis,
        "Replacement forms (Windstrike, proc spells) normally drive this icon's cooldown and art. On = pin the BASE spell instead.")
    AT.RowToggle(pg, "Only load once learned",
        function() local r = SelIcon() return r ~= nil and Store.SpellOpt(r.driver, SelSpell(), "learned") == true end,
        function(v)
            local r = SelIcon()
            if not r then return end
            Store.SetSpellOpt(r.driver, SelSpell(), "learned", v and true or nil)
            Store.Dirty("load")
            if Relay then Relay() end
        end,
        spellVis,
        "Doesn't load until your character knows this spell (any rank), and loads by itself the moment you learn it.")
    AT.RowToggle(pg, "Only this rank",
        function() local r = SelIcon() return r ~= nil and Store.SpellOpt(r.driver, SelSpell(), "exact") == true end,
        function(v)
            local r = SelIcon()
            if not r then return end
            Store.SetSpellOpt(r.driver, SelSpell(), "exact", v and true or nil)
            Store.Dirty("load")
            if Relay then Relay() end
        end,
        function()
            local r = SelIcon()
            return spellVis() and NS.IsForever == true and Store.SpellOpt(r.driver, SelSpell(), "learned") == true
        end,
        "Waits for this exact rank, not any rank of the spell.")
    -- one line while the open spell is pinned and replaced (Shimmer for Blink)
    do
        local row = AT.AddRow(pg, 20, function()
            local r = SelIcon()
            return spellVis() and Store.SpellOpt(r.driver, SelSpell(), "noOverride") == true and TL.ReplacedBy(r) ~= nil
        end)
        local fs = row:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 11, "")
        fs:SetPoint("LEFT", 10, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        row._adText = fs
        row._sync = function()
            local r = SelIcon()
            local ov = r and TL.ReplacedBy(r)
            if not ov then return end
            fs:SetText(Tr("%s is replaced by %s right now, so this icon tracks a spell you can't cast."):format(
                SpellName(Store.RecordSpellID(r.driver, SelSpell())) or "?", SpellName(ov) or "?"))
        end
    end
    TL.spellAdd = TL.AddRow(pg, "Add a spell", "Spell name or ID", spellVis, SelIcon, TL.SpellSource,
        function(r, sid)
            local ok = TL.AddSpell(r, sid)
            if ok then Store.Dirty("tree") end
            return ok
        end, Relay)
    if iconRows then iconRows(spellVis) end

    -- 2  An aura on it (the aura's own rows); nothing yet: one button that adds
    local function OvPick() return Options.OverlayPick(SelIcon()) end
    local function auraVis() return spellVis() and NS.DriverAura ~= nil and NS.DriverAura.IsAvailable() == true and OvPick() == "aura" end
    local function noneVis() return spellVis() and NS.DriverAura ~= nil and NS.DriverAura.IsAvailable() == true and OvPick() == "none" end
    local function SelAura()
        local r = SelIcon()
        local list = TL.Auras(r)
        return list[math.min(Sel(r, "aura"), #list)]
    end
    local function FirstAura() return SelAura() == TL.Auras(SelIcon())[1] end
    AT.Section(pg, "2  An aura on it", { visibleFn = auraVis })
    local function RemoveAura()
        local r = SelIcon()
        if not r then return end
        Options.SetOverlayPick(r, "none")
        if Relay then Relay() end
    end
    -- a theme without bands: the button is the step's first row
    local banded = TL.Decorate(pg, "AURA", TL.AURA_COLOR, "shows over it while up", { text = "Remove aura", onClick = RemoveAura }) ~= nil
    AT.RowButton(pg, "Remove aura", RemoveAura, function() return auraVis() and not banded end)
    TL.auraList = TL.ListRow(pg, "Tracking", auraVis, SelIcon, "aura", TL.Auras,
        function(r, i)
            local ok = TL.RemoveAura(r, i)
            if ok then Store.Dirty("style", r.id) end
            return ok
        end, Relay)
    AT.RowDropdown(pg, win, "Aura type",
        function()
            local ov = Options.OverlayOf(SelIcon())
            return ov and Store.AuraOpt(ov, SelAura(), "auraType") or "buff"
        end,
        function(v)
            local r = SelIcon()
            local ov = Options.OverlayOf(r)
            if not ov then return end
            if FirstAura() then
                local unit = NS.DriverAura.ShapeOf(ov)
                ov.auraType = v
                if not NS.DriverAura.TwoUnits(ov) and not Options.AuraUnitAllowed(ov, unit, v) then unit = "target" end
                ov.unit = unit
            else
                Store.SetAuraOpt(ov, SelAura(), "auraType", v)
                local unit = Store.AuraOpt(ov, SelAura(), "unit")
                if not Options.AuraUnitAllowed(ov, unit, v) then Store.SetAuraOpt(ov, SelAura(), "unit", "target") end
            end
            Changed("style")
        end,
        function() return { { value = "buff", text = "Buff" }, { value = "debuff", text = "Debuff" } } end,
        auraVis)
    AT.RowDropdown(pg, win, "On unit",
        function()
            local ov = Options.OverlayOf(SelIcon())
            if not ov then return "player" end
            if FirstAura() then return Options.UnitPick(ov) end
            return Store.AuraOpt(ov, SelAura(), "unit")
        end,
        function(v)
            local r = SelIcon()
            local ov = Options.OverlayOf(r)
            if not ov then return end
            if FirstAura() then Options.SetUnitPick(ov, v) else Store.SetAuraOpt(ov, SelAura(), "unit", v) end
            Changed("style")
        end,
        function()
            local r = SelIcon()
            local ov = Options.OverlayOf(r)
            if not ov then return { { value = "player", text = Options.HealthUnitLabel("player") } } end
            local items = Options.UnitPickItems(r, ov)
            if FirstAura() then return items end
            -- a later aura: one unit each
            local out = {}
            for _, it in ipairs(items) do
                if it.value ~= Options.TWO_UNITS then out[#out + 1] = it end
            end
            return out
        end,
        auraVis)
    AT.RowDropdown(pg, win, "Cast by",
        function()
            local ov = Options.OverlayOf(SelIcon())
            return ov and Store.AuraOpt(ov, SelAura(), "caster") or "any"
        end,
        function(v)
            local r = SelIcon()
            local ov = Options.OverlayOf(r)
            if not ov then return end
            Store.SetAuraOpt(ov, SelAura(), "caster", v)
            Changed("style")
        end,
        function() return Options.AURA_CASTER_ITEMS end,
        auraVis)
    AT.RowToggle(pg, "Follow my rank",
        function()
            local ov = Options.OverlayOf(SelIcon())
            return ov ~= nil and ov.followRank ~= false
        end,
        function(v)
            local r = SelIcon()
            local ov = Options.OverlayOf(r)
            if not ov then return end
            if v then ov.followRank = nil else ov.followRank = false end
            Changed("style")
        end,
        function() return auraVis() and NS.IsForever == true end,
        Options.FOLLOW_RANK_DESC)
    -- several auras of one shape: which one the game shows
    Options.AuraSortRow(pg, win, Options.OverlayOf, function()
        local ov = Options.OverlayOf(SelIcon())
        return auraVis() and ov ~= nil and #Store.AuraIDList(ov) >= 2 and #Store.AuraGroups(ov) == 1
    end)
    TL.auraAdd = TL.AddRow(pg, "Add an aura", "Aura name or ID", auraVis, SelIcon, TL.AuraSource,
        function(r, sid)
            local ok = TL.AddAura(r, sid)
            if ok then Store.Dirty("style", r.id) end
            return ok
        end, Relay)

    AT.Section(pg, "2  On it", { visibleFn = noneVis })
    TL.Decorate(pg, "ON IT", { COL.faint[1], COL.faint[2], COL.faint[3] }, "nothing yet")
    TL.addOn = TL.AddButtonRow(pg, "+ Show an aura, its totem or a set time on it", noneVis, function()
        local rows = {}
        for _, p in ipairs(Options.OVERLAY_PICKS) do
            if p.value ~= "none" then rows[#rows + 1] = { sid = p.value, name = p.text, plain = true } end
        end
        return rows
    end, function(v)
        local r = SelIcon()
        if not r then return end
        Options.SetOverlayPick(r, v)
        SetSel(r, "aura", 1)
        if Relay then Relay() end
    end)
end

-- A dashed green button the width of the section that opens a short menu.
TL.GREEN, TL.GREEN_EDGE = { 0.435, 0.796, 0.498 }, { 0.243, 0.478, 0.267 }
function TL.AddButtonRow(pg, text, vis, rowsFn, onPick)
    local row = AT.AddRow(pg, 34, vis)
    local b = CreateFrame("Button", nil, row)
    b:SetHeight(28)
    b:SetPoint("LEFT", row, "LEFT", 4, 0)
    b:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    b._fill = b:CreateTexture(nil, "BACKGROUND")
    b._fill:SetTexture(AT.WHITE)
    b._fill:SetAllPoints()
    local EF = Options.EffectsTab
    b._dash = EF and EF.DashEdge and EF.DashEdge(b)
    b.fs = b:CreateFontString(nil, "OVERLAY")
    b.fs:SetFont(AT.FONT, 12, "")
    b.fs:SetTextColor(TL.GREEN[1], TL.GREEN[2], TL.GREEN[3])
    b.fs:SetPoint("LEFT", 10, 0)
    b.fs:SetText(Tr(text))
    local function Paint(hot)
        b._fill:SetVertexColor(COL.btn[1], COL.btn[2], COL.btn[3], hot and 1 or 0)
        if b._dash then b._dash:Lay(b:GetWidth(), 28, hot and TL.GREEN or TL.GREEN_EDGE) end
    end
    b:SetScript("OnEnter", function() Paint(true) end)
    b:SetScript("OnLeave", function() Paint(false) end)
    b:SetScript("OnSizeChanged", function() Paint(false) end)
    b:SetScript("OnClick", function()
        local p = Pop()
        if p:IsShown() and p.box == b then p:Hide() return end
        AT.CloseDropdown()
        p.box = b
        p.onPick = function(v)
            p:Hide()
            onPick(v)
        end
        p:SetWidth(TL.POP_W)
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
        TL.FillRows(rowsFn())
        p:Show()
        AT.openDropdown = p
    end)
    row.button = b
    return row
end
