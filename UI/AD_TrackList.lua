-- What a record tracks, as tiles: a field that adds one by name, ID or a pasted
-- list, and under it the list itself (drag a tile to reorder, x to drop it).
-- A spell icon's Tracking tab in two steps is built here too: the spells its
-- cooldown follows, then the aura on it, each tile with its own settings.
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
TL.LIST_W = 452
-- past this many lines its tiles drop their IDs; what is still longer shows
-- FOLD_LINES of them over a button for the rest
TL.SHOW_LINES, TL.FOLD_LINES = 3, 4
TL.FOLD_H = 22
-- a tile's number, its x
TL.NUM_W, TL.X_W = 14, 20
TL.COPY_W = 290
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

-- A record wears its first spell's name until it is given one of its own.
local function Rename(r, was, now)
    if was == now then return end
    if was and r.name and r.name ~= "" and r.name ~= SpellName(was) then return end
    local n = SpellName(now)
    if n then r.name = n end
end

function TL.Spells(r)
    return (r and r.driver) and Store.SpellChoices(r.driver) or {}
end

-- Writes a spell icon's list: every spell keeps its own settings wherever it
-- goes, the first one's kept as the icon's own fields.
function TL.SetSpells(r, list)
    local d = r and r.driver
    if not (d and list[1]) then return false end
    local was, own = tonumber(d.spellID), {}
    for _, id in ipairs(list) do
        own[id] = {}
        for key in pairs(Store.SPELL_OPT_FIELDS) do own[id][key] = Store.SpellOpt(d, id, key) end
    end
    local alts = {}
    for i = 2, #list do alts[i - 1] = list[i] end
    d.spellID, d.spellAlts, d.spellOpts = list[1], alts[1] and alts or nil, nil
    for key, field in pairs(Store.SPELL_OPT_FIELDS) do
        d[field] = own[list[1]][key]
        for _, id in ipairs(alts) do Store.SetSpellOpt(d, id, key, own[id][key]) end
    end
    Rename(r, was, list[1])
    return true
end

-- Writes an aura list into its shape d. Where the auras have settings of their
-- own (d.per) each keeps them, the first one's as the shape's. named: the first
-- one also names the record.
function TL.SetAuras(r, d, list, named)
    if not (r and d and list[1]) then return false end
    local was, own = Store.AuraIDList(d)[1], nil
    if type(d.per) == "table" and next(d.per) then
        own = {}
        for _, id in ipairs(list) do
            own[id] = {}
            for key in pairs(Store.AURA_OPT_KEYS) do own[id][key] = Store.AuraOpt(d, id, key) end
        end
    end
    Options.SetAuraSpellIDs(d, list)
    if own then
        d.per = nil
        local first = own[list[1]]
        -- the type before the unit: a shape without a unit takes its type's
        if Store.AuraOpt(d, 0, "auraType") ~= first.auraType then d.auraType = first.auraType end
        if Store.AuraOpt(d, 0, "unit") ~= first.unit then d.unit, d.unit2, d.units = first.unit, nil, nil end
        if Store.AuraOpt(d, 0, "caster") ~= first.caster then
            d.caster, d.ownOnly = (first.caster ~= "any") and first.caster or nil, nil
        end
        for i = 2, #list do
            for key, v in pairs(own[list[i]]) do Store.SetAuraOpt(d, list[i], key, v) end
        end
    end
    if named then Rename(r, was, list[1]) end
    return true
end

function TL.Auras(r)
    local ov = Options.OverlayOf(r)
    return ov and Store.AuraIDList(ov) or {}
end

-- A list: read(r) gives its IDs, set(r, ids) writes them, dirty(r) follows a change.
-- which: its tiles open one at a time, each with its own settings under it.
-- order(r): its order decides which one shows. ranks: on WoW Forever the ranks
-- of one aura share a tile. source / search: what its add field offers.
TL.SPELLS = { which = "spell", read = TL.Spells, set = TL.SetSpells,
    dirty = function() Store.Dirty("tree") end,
    source = function(...) return TL.SpellSource(...) end, one = "+ Add 1 spell", many = "+ Add %d spells" }
function TL.AuraList(shapeOf, o)
    o = o or {}
    return { which = o.which, ranks = not o.which,
        read = function(r)
            local d = r and shapeOf(r)
            return d and Store.AuraIDList(d) or {}
        end,
        set = function(r, ids) return TL.SetAuras(r, shapeOf(r), ids, o.named) end,
        dirty = o.dirty or function(r) Store.Dirty(o.named and "tree" or "style", r.id) end,
        order = o.sorts and function(r)
            local DA, d = NS.DriverAura, shapeOf(r)
            return d ~= nil and DA.SortOf(d) == "list" and DA.SortOK(r)
        end or nil,
        source = function(...) return TL.AuraSource(...) end, search = true,
        one = "+ Add 1 aura", many = "+ Add %d auras" }
end
TL.AURAS = TL.AuraList(Options.OverlayOf, { which = "aura", sorts = true })

-- a tile of ranks opened into one tile each, per record
TL.split = {}

-- What a list draws: { ids, sid, name }, one per ID. Ranks of one name share a
-- tile; where the order counts only neighbours do, so it reads true.
function TL.Tiles(r, list)
    local out, byName, seen = {}, {}, {}
    local join = list.ranks and NS.IsForever == true
    local near = join and list.order ~= nil and list.order(r) == true
    local split = r and TL.split[r.id] or {}
    for _, id in ipairs(r and list.read(r) or {}) do
        local n = SpellName(id)
        local t = join and n and not split[n] and byName[n]
        if t then
            t.all[#t.all + 1] = id
        else
            t = { all = { id }, sid = id, name = n or (Tr("Spell") .. " " .. id), split = join and n ~= nil and split[n] or nil }
            if near then byName = {} end
            if n then byName[n] = t end
            out[#out + 1] = t
        end
    end
    for _, t in ipairs(out) do seen[t.name] = (seen[t.name] or 0) + 1 end
    -- told apart by its ID where the names alone would not
    for _, t in ipairs(out) do t.twin = seen[t.name] > 1 end
    return out
end

-- Tile i moved to place `to`, or gone (no `to`): the open tile stays the open one.
local function Rewrite(r, list, i, to)
    local tiles, ids = TL.Tiles(r, list), {}
    if #tiles < 2 or not tiles[i] then return false end
    local t = table.remove(tiles, i)
    if to then table.insert(tiles, to, t) end
    for _, x in ipairs(tiles) do
        for _, id in ipairs(x.all) do ids[#ids + 1] = id end
    end
    if not list.set(r, ids) then return false end
    if list.which then
        local s = Sel(r, list.which)
        if not to then
            if s >= i and s > 1 then s = s - 1 end
        elseif s == i then s = to
        elseif i < s and to >= s then s = s - 1
        elseif i > s and to <= s then s = s + 1 end
        SetSel(r, list.which, s)
    end
    return true
end
function TL.Remove(r, list, i) return Rewrite(r, list, i) end
function TL.Move(r, list, i, to)
    if i == to then return false end
    return Rewrite(r, list, i, to)
end

-- IDs join the end of a list, the ones already there left out; the first new
-- one opens. Returns how many joined.
function TL.Add(r, list, ids)
    if not (r and r.driver) then return 0 end
    local all, have, n = list.read(r), {}, 0
    for _, id in ipairs(all) do have[id] = true end
    local at = #all + 1
    for _, id in ipairs(ids) do
        id = tonumber(id)
        if id and id > 0 and not have[id] then
            have[id] = true
            all[#all + 1] = id
            n = n + 1
        end
    end
    if n == 0 or not list.set(r, all) then return 0 end
    if list.which then SetSel(r, list.which, at) end
    return n
end

-- The add list's sections: { head, rows }; what is tracked is left out.
local function Have(r, list)
    local have = {}
    for _, id in ipairs(list.read(r)) do
        have[id] = true
        local n = SpellName(id)
        if n then have[n] = true end
    end
    return have
end
function TL.SpellSource(r, list, query)
    local have, rows = Have(r, list), {}
    local Cat = NS.SpellCatalog
    for _, e in ipairs(Cat and Cat.Search and Cat.Search(query, 60) or {}) do
        if not have[e.spellID] and not have[e.name] then
            have[e.name] = true
            rows[#rows + 1] = { sid = e.spellID, name = e.name }
        end
    end
    return { { head = "YOUR SPELLS", rows = rows } }
end

function TL.AuraSource(r, list, query)
    local have, own, rows = Have(r, list), {}, {}
    local q = (query or ""):lower():match("^%s*(.-)%s*$")
    local function fits(sid, name)
        if q == "" then return true end
        if q:match("^%d+$") then return tostring(sid):find(q, 1, true) == 1 end
        return name:lower():find(q, 1, true) ~= nil
    end
    local sid = r and r.kind == "spell" and r.driver and Store.ShownSpell(r.driver)
    local name = sid and SpellName(sid)
    if name and not have[sid] and not have[name] and fits(sid, name) then
        own[1] = { sid = sid, name = name }
        have[name] = true
    end
    local XU = Options.ExtTriggersUI
    for _, e in ipairs(XU and XU.LayoutAuras and XU.LayoutAuras(r) or {}) do
        if not have[e.sid] and not have[e.name] and fits(e.sid, e.name) then
            rows[#rows + 1] = { sid = e.sid, name = e.name, go = list.ranks and NS.IsForever == true and e.all or nil }
        end
    end
    return { { head = "THIS SPELL'S OWN BUFF", rows = own }, { head = "AURAS IN THIS LAYOUT", rows = rows } }
end

-- The add list's rows for a typed text: { head } | { sid, name, go } | { go, name,
-- add } | { note }, and the words shown when there is none. found: the game's
-- own spells of that name (NS.SpellNames), say: what the name search is doing.
TL.FOUND = 40
function TL.PopRows(r, list, text, found, say)
    text = (text or ""):match("^%s*(.-)%s*$")
    local have, out, listed = {}, {}, false
    for _, id in ipairs(list.read(r)) do have[id] = true end
    local function Section(head, rows, raw)
        if #rows == 0 then return end
        out[#out + 1] = { head = head, raw = raw }
        for _, e in ipairs(rows) do out[#out + 1] = e end
    end
    local nums = Options.ParseSpellIDs(text)
    local worded = text:find("[%a\128-\255]") ~= nil
    local source, known = list.source(r, list, text), false
    for _, s in ipairs(source) do known = known or #s.rows > 0 end
    -- a pasted list, or a link with its ID inside that is no spell's name
    if (#nums > 1 and not worded)
        or (worded and #nums > 0 and not known and (not list.search or (found and #found == 0))) then
        local more, rows = {}, {}
        for _, id in ipairs(nums) do
            if not have[id] then
                more[#more + 1] = id
                rows[#rows + 1] = { sid = id, name = SpellName(id) or (Tr("Spell") .. " " .. id) }
            end
        end
        if #more == 0 then return out, "Already in the list" end
        if #nums > 1 then
            table.insert(rows, 1, { go = more, add = true, name = #more == 1 and Tr(list.one) or Tr(list.many):format(#more) })
        end
        Section(#nums > 1 and "YOUR LIST" or "BY ID", rows)
        return out
    end
    local typed = not worded and nums[1] or nil
    if typed then
        if have[typed] then
            listed = true
        else
            Section("BY ID", { { sid = typed, name = SpellName(typed) or (Tr("Spell") .. " " .. typed) } })
        end
    end
    local shown = {}
    for _, s in ipairs(source) do
        local rows = {}
        for _, e in ipairs(s.rows) do
            if e.sid ~= typed then
                rows[#rows + 1] = e
                shown[e.name] = true
            end
        end
        Section(s.head, rows)
    end
    local rows = {}
    for _, g in ipairs(found or {}) do
        if #rows >= TL.FOUND then break end
        local go = {}
        for _, id in ipairs((list.ranks and NS.IsForever == true) and g.ids or { g.pick }) do
            if not have[id] then go[#go + 1] = id end
        end
        if #go == 0 then
            listed = true
        elseif not shown[g.name] then
            rows[#rows + 1] = { sid = g.pick, name = g.name, go = go, all = g.ids, mine = g.knownID ~= nil }
        end
    end
    Section(Options.ResStateOptions and Options.ResStateOptions.Upper(Tr("Auras")) or "AURAS", rows, true)
    if say and #out > 0 then out[#out + 1] = { note = say } end
    return out, say or (listed and "Already in the list") or "Nothing matches"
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

-- the game's tooltip for a tile, with the IDs it does not show and what a drag
-- or a click does; no tile, or an ID no spell has: none
function TL.SpellTip(owner, t, more)
    if t and SpellName(t.sid) then
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(t.sid) -- raw-id: a listed ID's own tooltip
        local ids = t.all or t.go or { t.sid }
        local n = #ids
        if n > 1 then
            GameTooltip:AddLine(Tr("Spell IDs: %s"):format(table.concat(ids, ", ", 1, math.min(n, 12)) .. (n > 12 and ", ..." or "")),
                COL.arc[1], COL.arc[2], COL.arc[3], true)
        elseif not (more and more.id) then
            GameTooltip:AddLine(Tr("Spell ID: %s"):format(tostring(t.sid)), COL.arc[1], COL.arc[2], COL.arc[3])
        end
        for _, s in ipairs(more or {}) do
            GameTooltip:AddLine(Tr(s), COL.dim[1], COL.dim[2], COL.dim[3], true)
        end
        GameTooltip:Show()
    elseif GameTooltip:IsOwned(owner) then
        GameTooltip:Hide()
    end
end

-- One tile: its number, art, name and ID, and (in a list) its x.
local function MakeTile(parent)
    local it = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    AT.Skin(it, COL.well, COL.line2)
    it:SetHeight(TL.ITEM_H)
    local b = CreateFrame("Button", nil, it)
    b:SetPoint("TOPLEFT", 0, 0)
    b:SetPoint("BOTTOMLEFT", 0, 0)
    it.num = b:CreateFontString(nil, "OVERLAY")
    it.num:SetFont(AT.FONT, 11, "")
    it.num:SetTextColor(COL.arc[1], COL.arc[2], COL.arc[3])
    it.num:SetPoint("RIGHT", b, "LEFT", TL.NUM_W, 0)
    it.art = b:CreateTexture(nil, "ARTWORK")
    it.art:SetSize(16, 16)
    it.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    it.name = b:CreateFontString(nil, "OVERLAY")
    it.name:SetFont(AT.FONT, 12, "")
    it.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    it.name:SetPoint("LEFT", it.art, "RIGHT", 6, 0)
    it.name:SetJustifyH("LEFT")
    it.name:SetWordWrap(false)
    it.id = b:CreateFontString(nil, "OVERLAY")
    it.id:SetFont(AT.FONT, 11, "")
    it.id:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    it.id:SetPoint("LEFT", it.name, "RIGHT", 6, 0)
    it.btn = b
    return it
end

local function TextW(fs)
    return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
end

-- what a tile says; its words' widths are kept for the shape
local function Say(it, t, num)
    it.t = t
    it.num:SetText(num and tostring(num) or "")
    it.art:SetTexture(SpellTex(t.sid))
    it.name:SetText(t.name)
    it.id:SetText(#t.all > 1 and Tr("%d ranks"):format(#t.all) or tostring(t.sid))
    t.nameW, t.idW = math.ceil(TextW(it.name)), math.ceil(TextW(it.id))
end

-- The shape of a list in a column `room` wide: whole tiles while they fit
-- SHOW_LINES, else names alone (an ID only where a name needs it). num and x:
-- the tiles carry a number, an x.
function TL.Shape(tiles, room, num, x)
    local n = #tiles
    local head = 3 + (num and TL.NUM_W or 0) + 16 + 6
    local function Fit(ids)
        local w = TL.ITEM_H
        for _, t in ipairs(tiles) do
            local tw = head + t.nameW + ((ids or t.twin or #t.all > 1) and 6 + t.idW or 0) + 6 + (x and TL.X_W or 0)
            if tw > w then w = tw end
        end
        w = math.min(w, math.floor(room))
        local cols = math.max(1, math.min(n, math.floor((room + TL.ITEM_GAP) / (w + TL.ITEM_GAP))))
        return { w = w, cols = cols, lines = math.ceil(n / cols), names = not ids, head = head }
    end
    local s = Fit(true)
    if s.lines > TL.SHOW_LINES then s = Fit(false) end
    return s
end

-- a tile drawn in its list's shape
local function Draw(it, s, num, x, on)
    local t = it.t
    it:SetWidth(s.w)
    it.btn:SetWidth(s.w - (x and TL.X_W + 1 or 0))
    it.num:SetShown(num)
    it.art:ClearAllPoints()
    it.art:SetPoint("LEFT", it.btn, "LEFT", 3 + (num and TL.NUM_W or 0), 0)
    local id = not s.names or t.twin or #t.all > 1
    it.id:SetShown(id)
    it.showsID = id and #t.all == 1
    -- a name longer than its tile gives way, its tooltip has it whole
    it.name:SetWidth(math.min(t.nameW + 1, math.max(1, s.w - s.head - (id and 6 + t.idW or 0) - 6 - (x and TL.X_W or 0) + 1)))
    local e, f = on and COL.focus or COL.line2, on and COL.sel or COL.well
    it:SetBackdropBorderColor(e[1], e[2], e[3], 1)
    it:SetBackdropColor(f[1], f[2], f[3], 1)
end

-- Dragging a tile: a copy of it follows the mouse and a bar marks the gap it
-- would land in. TL.drag = { row, id, i, n, dx, dy, to }.
local ghost
local function Cursor(f)
    local s = f:GetEffectiveScale()
    local x, y = GetCursorPosition()
    return x / s, y / s
end

-- the gap nearest a point of a list (from its top left corner, y down), on the
-- line under it: how many tiles stand before it, then its column and line
function TL.GapAt(row, x, y)
    local lines = math.ceil(row.shown / row.cols)
    local l = math.max(0, math.min(lines - 1, math.floor((y + 1) / (TL.ITEM_H + TL.ITEM_GAP))))
    local c = math.floor(x / (row.w + TL.ITEM_GAP) + 0.5)
    c = math.max(0, math.min(row.cols, row.shown - l * row.cols, c))
    return l * row.cols + c, c, l
end

function TL.DragTick()
    local d = TL.drag
    if not d then return end
    local host, mark = d.row.host, d.row.mark
    local x, y = Cursor(host)
    ghost:ClearAllPoints()
    ghost:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x - d.dx, y + d.dy)
    -- off the page: nothing would move
    local pg = d.row._tlPage
    local l, r, b, t = pg:GetLeft(), pg:GetRight(), pg:GetBottom(), pg:GetTop()
    if not (l and r and b and t) or x < l or x > r or y < b or y > t then
        d.to = nil
        mark:Hide()
        return
    end
    local g, c, line = TL.GapAt(d.row, x - (host:GetLeft() or 0), (host:GetTop() or 0) - y)
    d.to = g
    mark:ClearAllPoints()
    mark:SetPoint("TOPLEFT", host, "TOPLEFT", c * (d.row.w + TL.ITEM_GAP) - TL.ITEM_GAP, 1 - line * (TL.ITEM_H + TL.ITEM_GAP))
    mark:Show()
end

function TL.BeginDrag(row, it)
    local r = row.rec()
    if not r or #row.tiles < 2 then return end
    local left, top = it:GetLeft(), it:GetTop()
    if not (left and top) then return end
    AT.CloseDropdown()
    GameTooltip:Hide()
    if not ghost then
        ghost = MakeTile(UIParent)
        ghost:SetFrameStrata("TOOLTIP")
        ghost.btn:EnableMouse(false)
        TL.ghost = ghost
    end
    local x, y = Cursor(row.host)
    TL.drag = { row = row, id = r.id, i = it.i, n = #row.tiles, dx = x - left, dy = top - y }
    ghost:SetScale(row.host:GetEffectiveScale() / UIParent:GetEffectiveScale())
    Say(ghost, it.t, it.i)
    Draw(ghost, row.shape, row.numbered, true, true)
    ghost:SetAlpha(0.92)
    it:SetAlpha(0.3)
    -- it follows the mouse only while a drag is on
    ghost:SetScript("OnUpdate", TL.DragTick)
    TL.DragTick()
    ghost:Show()
end

-- drop: move the tile to the marked gap; without it nothing moves
function TL.EndDrag(drop)
    local d = TL.drag
    if not d then return end
    if drop then TL.DragTick() end
    TL.drag = nil
    ghost:SetScript("OnUpdate", nil)
    ghost:Hide()
    d.row.mark:Hide()
    local it = d.row.items[d.i]
    if it then it:SetAlpha(1) end
    if not (drop and d.to) then return end
    local r = d.row.rec()
    if r and r.id == d.id and TL.Move(r, d.row.list, d.i, d.to >= d.i and d.to or d.to + 1) then d.row.changed(r) end
end

-- a long list opened past its first lines, per record and list
TL.unfold = {}
local function FoldKey(r, list) return tostring(r.id) .. ":" .. (list.which or "") end

-- The list of what a record tracks: one tile each, all as wide as the longest,
-- filling lines across before going down.
function TL.ListRow(pg, label, vis, Rec, list, Relay)
    local row = AT.AddRow(pg, 26, function()
        return vis() and #list.read(Rec()) > 0
    end)
    row._tlSec, row._tlPage = pg._curSection, pg
    local lbl = AT.RowLabel(row, label)
    local host = CreateFrame("Frame", nil, row)
    host:SetSize(TL.FIELD_W, 24)
    row._colLabel, row._colCtrl = lbl, host
    row.host, row.list, row.rec = host, list, Rec
    row.items, row.tiles = {}, {}
    list.row = row
    row.changed = function(r)
        list.dirty(r)
        if Relay then Relay() end
    end
    local over = CreateFrame("Frame", nil, host)
    over:SetAllPoints()
    over:SetFrameLevel(host:GetFrameLevel() + 20)
    local mark = over:CreateTexture(nil, "OVERLAY")
    mark:SetTexture(AT.WHITE)
    mark:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    mark:SetSize(3, TL.ITEM_H + 2)
    mark:Hide()
    row.mark = mark
    host:SetScript("OnHide", function()
        if TL.drag and TL.drag.row == row then TL.EndDrag() end
    end)
    local function Item(i)
        local it = row.items[i]
        if it then return it end
        it = MakeTile(host)
        local b = it.btn
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnMouseDown", function() b.dragged = nil end)
        b:SetScript("OnDragStart", function()
            b.dragged = true
            TL.BeginDrag(row, it)
        end)
        b:SetScript("OnDragStop", function() TL.EndDrag(true) end)
        b:SetScript("OnClick", function()
            local r = Rec()
            if b.dragged or not r then return end
            if list.which then
                SetSel(r, list.which, it.i)
            elseif it.t.split or #it.t.all > 1 then
                TL.split[r.id] = TL.split[r.id] or {}
                TL.split[r.id][it.t.name] = not it.t.split or nil
            else
                return
            end
            if Relay then Relay() end
        end)
        b:SetScript("OnEnter", function()
            if TL.drag then return end
            local more = { id = it.showsID }
            if #row.tiles > 1 then more[1] = "Drag to change the order." end
            if it.t.split then more[#more + 1] = "Click to make it one tile again."
            elseif #it.t.all > 1 then more[#more + 1] = "Click to see each rank." end
            TL.SpellTip(b, it.t, more)
        end)
        b:SetScript("OnLeave", function() TL.SpellTip(b) end)
        it.x = TL.RemoveButton(it, nil, function()
            local r = Rec()
            if r and TL.Remove(r, list, it.i) then row.changed(r) end
        end)
        it.x:SetPoint("RIGHT", it, "RIGHT", -2, 0)
        row.items[i] = it
        return it
    end
    -- "Show 8 more" under a long list
    local fold = CreateFrame("Button", nil, host)
    fold:SetHeight(20)
    fold.fs = fold:CreateFontString(nil, "OVERLAY")
    fold.fs:SetFont(AT.FONT, 11, "")
    fold.fs:SetTextColor(COL.arc[1], COL.arc[2], COL.arc[3])
    fold.fs:SetPoint("LEFT", 2, 0)
    fold.arrow = AT.MakeChevron(fold)
    fold.arrow:SetPoint("LEFT", fold.fs, "RIGHT", 6, 0)
    fold.arrow:SetColor(COL.arc)
    fold:SetScript("OnEnter", function() fold.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3]) end)
    fold:SetScript("OnLeave", function() fold.fs:SetTextColor(COL.arc[1], COL.arc[2], COL.arc[3]) end)
    fold:SetScript("OnClick", function()
        local r = Rec()
        if not r then return end
        TL.unfold[FoldKey(r, list)] = row.hidden > 0 or nil
        if row.hidden == 0 and list.which and Sel(r, list.which) > TL.FOLD_LINES * row.cols then SetSel(r, list.which, 1) end
        if Relay then Relay() else AT.LayoutPage(pg) end
    end)
    row.fold = fold
    row._sync = function()
        local r = Rec()
        local tiles = r and TL.Tiles(r, list) or {}
        local n = #tiles
        if TL.drag and TL.drag.row == row and (TL.drag.id ~= (r and r.id) or TL.drag.n ~= n) then TL.EndDrag() end
        local x = n > 1
        local num = x and list.order ~= nil and list.order(r) == true
        for i, t in ipairs(tiles) do
            local it = Item(i)
            it.i = i
            Say(it, t, i)
        end
        local s = TL.Shape(tiles, TL.ListRoom(row), num, x)
        local long = s.names and s.lines > TL.FOLD_LINES
        local sel = (list.which and x) and math.min(Sel(r, list.which), n) or 0
        -- the open tile is never one of the hidden ones
        local open = long and (TL.unfold[FoldKey(r, list)] == true or sel > TL.FOLD_LINES * s.cols)
        local shown = (long and not open) and TL.FOLD_LINES * s.cols or n
        row.tiles, row.shape, row.numbered = tiles, s, num
        row.w, row.cols, row.shown, row.hidden = s.w, s.cols, shown, n - shown
        for i = 1, shown do
            local it = row.items[i]
            Draw(it, s, num, x, i == sel)
            it.x:SetShown(x)
            it:SetAlpha((TL.drag and TL.drag.row == row and TL.drag.i == i) and 0.3 or 1)
            it:ClearAllPoints()
            it:SetPoint("TOPLEFT", host, "TOPLEFT", ((i - 1) % s.cols) * (s.w + TL.ITEM_GAP),
                -math.floor((i - 1) / s.cols) * (TL.ITEM_H + TL.ITEM_GAP))
            it:Show()
        end
        for i = shown + 1, #row.items do row.items[i]:Hide() end
        local lines = math.max(1, math.ceil(shown / s.cols))
        local h = lines * TL.ITEM_H + (lines - 1) * TL.ITEM_GAP
        fold:SetShown(long)
        if long then
            fold.fs:SetText(open and Tr("Show fewer") or Tr("Show %d more"):format(row.hidden))
            fold.arrow:SetDir(open and "up" or "down")
            fold:SetWidth(math.ceil(2 + TextW(fold.fs) + 6 + 12))
            fold:ClearAllPoints()
            fold:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -(h + 2))
            h = h + TL.FOLD_H
        end
        host:SetSize(math.max(s.cols * s.w + (s.cols - 1) * TL.ITEM_GAP, 40), h)
        local want = h + 4
        if row._h ~= want then row._h = want; row:SetHeight(want) end
        lbl:ClearAllPoints()
        lbl:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -6)
    end
    return row
end

-- A line right of a dropdown row's pick; words() gives it, nil none. It steps
-- aside where the column has no room for it.
function TL.SideNote(row, pg, words)
    row._tlSec, row._tlPage = row._sec, pg
    local dd = row._colCtrl
    local fs = row:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 11, "")
    fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    fs:SetWordWrap(false)
    fs:SetPoint("LEFT", dd, "RIGHT", 10, 0)
    local was = row._sync
    row._sync = function()
        if was then was() end
        local t = words()
        fs:SetText(t and Tr(t) or "")
        fs:SetShown(t ~= nil and (dd:GetWidth() or 0) + 10 + TextW(fs) <= TL.ListRoom(row))
    end
    row.note = fs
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
    none:SetWidth(TL.POP_W - 20)
    none:SetJustifyH("LEFT")
    pop.none = none
    pop:SetScript("OnHide", function()
        if AT.openDropdown == pop then AT.openDropdown = nil end
        pop.text, pop.found, pop.say = nil, nil, nil
        if pop.ask then
            pop.ask = nil
            NS.SpellNames.Cancel()
        end
    end)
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
    rw:SetScript("OnEnter", function(self)
        local e = self.e
        if not (e.sid or e.go) then return end
        self.hot:Show()
        if e.sid and not e.plain then TL.SpellTip(self, e, { id = true }) end
    end)
    rw:SetScript("OnLeave", function(self)
        self.hot:Hide()
        TL.SpellTip(self)
    end)
    rw:SetScript("OnClick", function(self)
        if (self.e.sid or self.e.go) and pop.onPick then pop.onPick(self.e.sid, self.e) end
    end)
    pop.rows[i] = rw
    return rw
end

-- rows: { head, raw } | { sid, name, go } | { go, name, add = true } | { note } |
-- { sid = value, name = words, plain = true }; none: the words for no rows
function TL.FillRows(rows, none)
    local w = TL.POP_W - 8
    local sb = #rows > TL.LIST_ROWS
    for i, e in ipairs(rows) do
        local rw = PopRow(i)
        rw.e, rw.sid = e, e.sid
        rw.hot:Hide()
        local art = e.sid ~= nil and not e.plain
        local small = e.head ~= nil
        rw.art:SetShown(art)
        if art then rw.art:SetTexture(SpellTex(e.sid)) end
        rw.id:SetText(not art and "" or (e.go and #e.go > 1 and Tr("%d ranks"):format(#e.go)) or tostring(e.sid))
        rw.name:ClearAllPoints()
        if art then rw.name:SetPoint("LEFT", rw.art, "RIGHT", 8, 0)
        else rw.name:SetPoint("LEFT", rw, "LEFT", small and 8 or 10, small and -2 or 0) end
        rw.name:SetPoint("RIGHT", rw.id, "LEFT", art and -6 or 0, 0)
        rw.name:SetFont(AT.FONT, small and 10 or e.note and 11 or 12, "")
        local c = (small or e.note) and COL.faint or e.add and TL.GREEN or COL.ink
        rw.name:SetTextColor(c[1], c[2], c[3])
        rw.name:SetText(small and (e.raw and e.head or Tr(e.head)) or e.note or (e.plain and Tr(e.name))
            or (e.mine and e.name .. "  |cff" .. AT.Hex(COL.arc) .. Tr("(yours)") .. "|r") or e.name)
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
    pop.none:SetText(none or Tr("Nothing matches"))
    pop:SetHeight(shown > 0 and shown * TL.LIST_ROW_H + 8 or math.max(18, math.ceil(pop.none:GetStringHeight() or 0) + 8) + 8)
    pop.host:UpdateScroll()
    pop.shown = rows
end

-- Fills the list for the field's text. A name is also looked up in the game's
-- own spell list, which answers a moment later.
function TL.FillPop(box, list, r)
    local text = (box:GetText() or ""):match("^%s*(.-)%s*$")
    local SN = NS.SpellNames
    local function Fill()
        local rows, none = TL.PopRows(r, list, text, pop.found, pop.say)
        TL.FillRows(rows, none and (none == pop.say and none or Tr(none)))
    end
    if pop.text ~= text then
        pop.text, pop.found, pop.say = text, nil, nil
        if pop.ask then
            pop.ask = nil
            SN.Cancel()
        end
        if list.search and SN and text:find("[%a\128-\255]") then
            local mine, late = {}, false
            pop.ask = mine
            SN.Search(text, function(state, results, pct)
                if pop.ask ~= mine then return end
                pop.found, pop.say = nil, nil
                if state == "short" then pop.say = Tr("Keep typing: at least 3 letters of the name")
                elseif state == "loading" then pop.say = Tr("Reading the game's spell list (once): %d%%"):format(pct or 0)
                else pop.found = results end
                if late and pop:IsShown() and pop.box == box then Fill() end
            end)
            late = true
        end
    end
    Fill()
end

-- Every ID of a list as selected text under its field, to copy out.
local copy
function TL.CopyBox(field, b, text)
    if not copy then
        copy = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        AT.Skin(copy, COL.panel, COL.line2)
        copy:SetFrameStrata("DIALOG")
        copy:SetToplevel(true)
        copy:EnableMouse(true)
        copy:SetClampedToScreen(true)
        copy:EnableMouseWheel(true)
        copy:SetScript("OnMouseWheel", function() end)
        copy:SetWidth(TL.COPY_W)
        copy:Hide()
        local bg = CreateFrame("Frame", nil, copy, "BackdropTemplate")
        AT.Skin(bg, COL.sel, COL.focus)
        bg:SetPoint("TOPLEFT", 7, -7)
        bg:SetPoint("TOPRIGHT", -7, -7)
        -- the text's height at its width, before the box shows
        local size = bg:CreateFontString(nil, "ARTWORK")
        size:SetFont(AT.FONT, 11, "")
        size:SetWidth(TL.COPY_W - 26)
        size:SetJustifyH("LEFT")
        size:SetPoint("TOPLEFT", 6, -4)
        size:SetAlpha(0)
        local eb = CreateFrame("EditBox", nil, bg)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFont(AT.FONT, 11, "")
        eb:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        eb:SetPoint("TOPLEFT", 6, -4)
        eb:SetWidth(TL.COPY_W - 26)
        eb:SetScript("OnTextChanged", function(self, user)
            if not user then return end
            self:SetText(copy.text)
            self:HighlightText()
        end)
        eb:SetScript("OnEscapePressed", function() copy:Hide() end)
        eb:SetScript("OnEnterPressed", function() copy:Hide() end)
        eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        local fs = copy:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 11, "")
        fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        fs:SetPoint("BOTTOMLEFT", 9, 11)
        fs:SetText(Tr("Selected. Press Ctrl+C."))
        local done = AT.MakeSmallButton(copy, "Done", 50)
        done:SetHeight(20)
        done:SetPoint("BOTTOMRIGHT", -7, 7)
        done:SetScript("OnClick", function() copy:Hide() end)
        copy:SetScript("OnHide", function()
            eb:ClearFocus()
            if AT.openDropdown == copy then AT.openDropdown = nil end
        end)
        copy.bg, copy.size, copy.eb, copy.done, copy.note = bg, size, eb, done, fs
        TL.copy = copy
    end
    if copy:IsShown() and copy.by == b then copy:Hide() return end
    AT.CloseDropdown()
    copy.by, copy.text = b, text
    copy.size:SetText(text)
    local h = math.ceil(copy.size:GetStringHeight() or 14)
    copy.bg:SetHeight(h + 8)
    copy:SetHeight(h + 46)
    copy.eb:SetHeight(h)
    copy.eb:SetText(text)
    copy:ClearAllPoints()
    copy:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -2)
    if Options.ExtTriggersUI then Options.ExtTriggersUI.Lift(copy, nil, b) end
    copy:Show()
    AT.openDropdown = copy
    copy.eb:SetFocus()
    copy.eb:HighlightText()
end

-- One field that adds to a list: a name, an ID or a pasted list of IDs. Pick
-- from the list under it or press Enter; the field then clears.
-- o: copy = a Copy IDs button after it, desc = its tooltip, words = what the
-- settings search also finds it by
function TL.AddRow(pg, label, hint, vis, Rec, list, Relay, o)
    o = o or {}
    local row = AT.AddRow(pg, nil, vis)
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
    hfs:SetPoint("RIGHT", -6, 0)
    hfs:SetJustifyH("LEFT")
    hfs:SetWordWrap(false)
    hfs:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    hfs:SetText(Tr(hint))
    row._colLabel, row._colCtrl = lbl, box
    row._colMin = 90
    row._tlSec, row._tlPage = row._sec, pg
    if o.desc then AT.Tooltip(row, label, o.desc) end
    if o.words then row._adWordsFor = function() return nil, o.words end end
    if o.copy then
        local b = AT.MakeSmallButton(row, "Copy IDs", 62)
        b:SetHeight(20)
        b:SetScript("OnClick", function()
            local r = Rec()
            if r then TL.CopyBox(box, b, table.concat(list.read(r), ", ")) end
        end)
        AT.Tooltip(b, "Copy IDs", "Every ID as text")
        AT.RowTrail(row, b, 6)
        row.copyBtn = b
    end
    local function add(ids)
        local r = Rec()
        if not (r and ids and ids[1]) then return end
        box:SetText("")
        box:ClearFocus()
        if pop then pop:Hide() end
        if TL.Add(r, list, ids) == 0 then return end
        -- a new tile under the fold would not be seen
        if list.row and (list.row.hidden or 0) > 0 then TL.unfold[FoldKey(r, list)] = true end
        list.dirty(r)
        if Relay then Relay() end
    end
    local function open()
        local p = Pop()
        if AT.openDropdown and AT.openDropdown ~= p then AT.CloseDropdown() end
        p.onPick = function(sid, e) add(e.go or { sid }) end
        p.box = box
        p:SetParent(UIParent)
        p:SetFrameStrata("DIALOG")
        p:SetWidth(TL.POP_W)
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
        if Options.ExtTriggersUI then Options.ExtTriggersUI.Lift(p, nil, box) end
        TL.FillPop(box, list, Rec())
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
        if pop and pop:IsShown() and pop.box == self then TL.FillPop(self, list, Rec()) end
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        if pop and pop.box == self then pop:Hide() end
    end)
    box:SetScript("OnEnterPressed", function(self)
        -- the list's first row, else the typed name
        for _, e in ipairs((pop and pop:IsShown() and pop.box == self and pop.shown) or {}) do
            if e.go or e.sid then add(e.go or { e.sid }) return end
        end
        local id = TL.Resolve(self:GetText())
        if id then add({ id }) end
    end)
    row.box, row.open = box, open
    row._sync = function()
        hfs:SetShown((box:GetText() or "") == "")
        -- in a narrow column the labels need its room more
        if row.copyBtn then
            row.copyBtn:SetShown(#list.read(Rec()) > 0 and TL.ListRoom(row) >= row._colMin + 6 + row.copyBtn:GetWidth())
        end
    end
    return row
end

-- The two rows of an aura list: the field that adds, then the tiles.
-- shapeOf(r): the table its IDs live in. o: named = the first one names the
-- record, sorts = it can show them in list order, dirty(r), Relay, desc, words.
TL.ADD_DESC = "Type a name or an ID, or paste a list of IDs. Enter adds what the list under it shows first."
function TL.AuraRows(pg, vis, Rec, shapeOf, o)
    local list = TL.AuraList(shapeOf, o)
    local add = TL.AddRow(pg, "Add an aura", "Aura name, ID or a list", vis, Rec, list, o.Relay,
        { copy = true, desc = o.desc or TL.ADD_DESC, words = o.words })
    if Options.BuildYield then Options.BuildYield() end
    return TL.ListRow(pg, "Auras", vis, Rec, list, o.Relay), add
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
    TL.spellAdd = TL.AddRow(pg, "Add a spell", "Spell name, ID or a list", spellVis, SelIcon, TL.SPELLS, Relay,
        { desc = TL.ADD_DESC, words = { "Spell name or ID" } })
    TL.spellList = TL.ListRow(pg, "Tracking", spellVis, SelIcon, TL.SPELLS, Relay)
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
    TL.auraAdd = TL.AddRow(pg, "Add an aura", "Aura name, ID or a list", auraVis, SelIcon, TL.AURAS, Relay,
        { copy = true, desc = TL.ADD_DESC, words = { "Aura name or ID", "Aura spell IDs" } })
    TL.auraList = TL.ListRow(pg, "Tracking", auraVis, SelIcon, TL.AURAS, Relay)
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
