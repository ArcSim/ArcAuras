-- AD_AndParts: a joined trigger's parts on an icon's Effects tab ("Ready and aura missing"): reads a trigger's parts, joins and removes them, draws them in the open trigger's list row and ticks several at once in the + Add a trigger picker.
-- UI\AD_CombinedTriggers.lua, Core\AD_OwnLooks.lua and Core\AD_ExtTriggers.lua save them; UI\AD_EffectsTab.lua owns the list, the picker and the card's WHEN row, which all write through here.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end
local AT, Store = NS.AT, NS.Store
local COL, Tr = AT.COL, AT.Tr

local AP = {}
Options.AndParts = AP

local EMPTY = {}
local RED = { 0.95, 0.38, 0.38 }
-- how far a list keeps from the options window's edges
AP.EDGE = 8

local function EF() return Options.EffectsTab end
local function ET() return Options.EditorTabs end

local rulers = {}
-- a text's width in the panel's font at a size
local function TextW(size, text)
    local fs = rulers[size]
    if not fs then
        fs = UIParent:CreateFontString(nil, "ARTWORK")
        fs:SetFont(AT.FONT, size, "")
        fs:Hide()
        rulers[size] = fs
    end
    fs:SetText(text or "")
    return math.ceil((fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0)
end
AP.TextW = TextW
local function W11(t) return TextW(11, t) end
local function W12(t) return TextW(12, t) end

-- one icon's own triggers: not several icons, a layout's looks or a kind's defaults
local function One(r)
    return r ~= nil and r.type == "icon" and not (r._adMulti or r._adDefaults or r._adLayoutTier)
end

-- A trigger's parts

-- a trigger other parts can join: a joined one, an own look, or a state that starts one
function AP.Takes(r, c)
    local CT, OL = NS.CombinedTriggers, NS.OwnLooks
    if not (One(r) and c and c.st and CT) then return false end
    if c.st.combo then return CT.Takes(r) end
    if c.i then return OL ~= nil end
    if c.isCount or c.isWhile then return false end
    return (CT.On(r) and CT.GLOW_PRE[c.st.key] ~= nil)
        or (OL ~= nil and OL.Offered ~= nil and OL.Offered(r, OL.StateKey(r.kind, c.st.key)) == true)
end

-- { text, key, part }: the first is what the trigger is, with no part to take off
function AP.PartsOf(r, c)
    local CT, out = NS.CombinedTriggers, {}
    if c.st.combo then
        for i, p in ipairs(CT.PartList(r, c.st.combo)) do
            out[i] = { text = CT.PartWord(r, p), key = p, part = i > 1 and p or nil }
        end
        return out
    end
    out[1] = { text = CT.StateWord(r, c.st.key), key = c.st.key }
    if c.i then
        local _, look = ET().LookAt(c.entry)
        for _, p in ipairs((look and look.when) or EMPTY) do
            out[#out + 1] = { text = CT.PartWord(r, p), key = p, part = p }
        end
    end
    return out
end

-- Any of: one part is enough
function AP.Any(r, c)
    local CT = NS.CombinedTriggers
    return c ~= nil and c.st ~= nil and c.st.combo ~= nil and CT ~= nil and CT.Any(r, c.st.combo)
end

-- its and / or can be picked: there is something joined and Any of can be drawn
function AP.HasMode(r, c, parts)
    local CT = NS.CombinedTriggers
    return #parts > 1 and (c.st.combo ~= nil or (c.i ~= nil and CT.CanAny(r, c.st.key, c.look)))
end

function AP.SetAny(r, c, any)
    local CT = NS.CombinedTriggers
    if not (r and c and c.st and CT) or AP.Any(r, c) == any then return end
    if c.st.combo then
        -- with no aura part, All of is an own look of its state again
        local open = not any and CT.BackToLook(r, c.st.combo)
        if open then
            EF().Pick(r, type(open) == "table" and EF().LookKey(open.state, open.n) or open)
        else
            CT.SetAny(r, c.st.combo, any)
        end
    elseif c.i and any then
        -- an own look always needs its state: Any of makes it a joined trigger
        local idx, look = ET().LookAt(c.entry)
        local k = idx and CT.FromLookAny(r, c.st.key, idx, look)
        if k then EF().Pick(r, "combo" .. k) end
    end
end

-- a part taken off
function AP.Drop(r, c, part)
    local CT = NS.CombinedTriggers
    if not (r and c and c.st and CT and part) then return end
    local k = c.st.combo
    if k and CT.AURA_WHEN[part] then
        local open = CT.DropAura(r, k)
        if type(open) == "table" then
            EF().Pick(r, EF().LookKey(open.state, open.n))
        elseif open then
            EF().Pick(r, open)
        end
    elseif k then
        CT.RemovePart(r, k, part)
        local home = CT.ToAura(r, k)
        if home then EF().Pick(r, home) end
    elseif c.i then
        -- an own look: its last part off, its look goes back to the state
        local OL = NS.OwnLooks
        local idx, look = ET().LookAt(c.entry)
        if not (idx and look and OL) then return end
        local rest = {}
        for _, p in ipairs(look.when or EMPTY) do
            if p ~= part then rest[#rest + 1] = p end
        end
        if rest[1] then
            OL.Set(r, idx, "when", rest)
        else
            CT.LookToState(r, c.st.key, look)
            OL.Remove(r, idx)
            EF().Pick(r, c.st.key)
        end
    end
end

-- A part joined: on a state's card the aura makes a joined trigger and a
-- condition an own look; on either of those the part is added.
function AP.Join(r, c, part)
    local CT, E, F = NS.CombinedTriggers, ET(), EF()
    if not (r and c and c.st and CT and part) then return end
    if c.st.combo then
        CT.AddPart(r, c.st.combo, part)
    elseif c.i then
        local idx, look = E.LookAt(c.entry)
        if not (idx and look) then return end
        if CT.AURA_WHEN[part] then
            local k = CT.FromLook(r, c.st.key, idx, look, part)
            if k then F.Pick(r, "combo" .. k) end
        else
            local when = {}
            for _, p in ipairs(look.when or EMPTY) do when[#when + 1] = p end
            when[#when + 1] = part
            NS.OwnLooks.Set(r, idx, "when", when)
        end
    elseif CT.AURA_WHEN[part] then
        local k = CT.Make(r, c.st.key, part)
        if k then
            -- the state stays listed only while something is left on it
            F.SetShown(r, c.st.key, nil)
            F.Pick(r, "combo" .. k)
        end
    elseif E.LookAddFor then
        -- the state's look and glow move onto a look of it that waits on the part
        local n = E.LookAddFor(r, c.st, part)
        if n then
            for _, fx in ipairs({ "look", "glow" }) do
                if F.Has(r, c, fx) then F.RemoveFx(r, c, fx) end
            end
            F.SetShown(r, c.st.key, nil)
            F.Pick(r, F.LookKey(c.st.key, n))
        end
    end
end

-- the lists of parts that can still join it: { title, items = { key, text, on } }
function AP.Offer(r, c)
    local CT, look = NS.CombinedTriggers, nil
    local k = c.st.combo
    if c.i then _, look = ET().LookAt(c.entry) end
    return CT.Offer(r, k, k and CT.Home(r, k) or c.st.key, look)
end

-- The menus

local LINE = 22

-- Places a list by the button that opened it, inside the options window:
-- further left where it would pass the right edge, over the button where there
-- is no room under it.
function AP.Place(m, owner, at, gap)
    local w, h = m:GetWidth() or 0, m:GetHeight() or 0
    local dx, dy, over = 0, 0, false
    local l, b, t = at:GetLeft(), at:GetBottom(), at:GetTop()
    local ol, wr, ob, ot = owner:GetLeft(), owner:GetRight(), owner:GetBottom(), owner:GetTop()
    if l and b and t and ol and wr and ob and ot then
        if l + w > wr - AP.EDGE then dx = math.floor(wr - AP.EDGE - w - l) end
        if l + dx < ol + AP.EDGE then dx = math.ceil(ol + AP.EDGE - l) end
        local under, above = b - gap - ob - AP.EDGE, ot - AP.EDGE - t - gap
        if h > under then
            if h <= above then over = true else dy = math.ceil(h - under) end
        end
    end
    m:ClearAllPoints()
    if over then
        m:SetPoint("BOTTOMLEFT", at, "TOPLEFT", dx, gap)
    else
        m:SetPoint("TOPLEFT", at, "BOTTOMLEFT", dx, dy - gap)
    end
end

-- Opens list m by a button. cols: { w, { title } or { key, text, on }, ... };
-- a column grows to its longest words.
function AP.Open(m, owner, at, cols, gap, Pick)
    local mid = EF().Kit.MidInk()
    local n, tall, x = 0, 0, 0
    for _, col in ipairs(cols) do
        local w = col.w
        for _, it in ipairs(col) do w = math.max(w, W12(it.text or it.title) + 16 + 11) end
        local y = -3
        for _, it in ipairs(col) do
            n = n + 1
            local b = m:Item(n, LINE)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", m, "TOPLEFT", x + 1, y)
            b:SetSize(w - 2, LINE)
            b._fs:ClearAllPoints()
            b._fs:SetPoint("LEFT", it.title and 9 or 16, 0)
            b._fs:SetText(it.title or it.text)
            local ink = (it.on and not it.title) and mid or COL.faint
            b._fs:SetTextColor(ink[1], ink[2], ink[3])
            b:EnableMouse(it.on == true and not it.title)
            b._part = it.key
            b:SetScript("OnClick", function(self) Pick(self._part) end)
            b:Show()
            y = y - LINE
        end
        x, tall = x + w, math.max(tall, -y)
    end
    for i = n + 1, #m._items do m._items[i]:Hide() end
    m:SetSize(x, tall + 3)
    AP.Place(m, owner, at, gap)
    m:Show()
    AT.openDropdown = m
end

-- the groups as columns: the aura and the spell, then the conditions (halves
-- of them side by side when split)
function AP.Columns(groups, w1, w2, split)
    local cols = {}
    for gi, g in ipairs(groups) do
        local last = gi == #groups and #groups > 1
        local col = cols[1]
        if not col or last then
            col = { w = last and w2 or w1 }
            cols[#cols + 1] = col
        end
        col[#col + 1] = { title = g.title }
        local half = split and #g.items > 8 and math.ceil(#g.items / 2) or nil
        for i, it in ipairs(g.items) do
            if half and i == half + 1 then
                col = { w = w2, { title = "" } }
                cols[#cols + 1] = col
            end
            col[#col + 1] = it
        end
    end
    return cols
end

-- a small field that opens a list: sunken, its word and a chevron
local function Field(parent, w)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    AT.Skin(b, COL.well, COL.line2)
    b:SetSize(w, 20)
    b.fs = EF().Kit.Font(b, 11, COL.ink)
    b.fs:SetPoint("LEFT", 7, 0)
    b.chev = AT.MakeChevron(b)
    b.chev:SetPoint("RIGHT", -4, 0)
    b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1) end)
    b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(COL.line2[1], COL.line2[2], COL.line2[3], 1) end)
    function b:SetWord(t, least)
        self.fs:SetText(t)
        self:SetWidth(math.max(least, 7 + W11(t) + 4 + 12 + 4))
    end
    return b
end

-- a second click on a list's button shuts it
local function Toggle(m, fn)
    return function()
        local was = AT.openDropdown == m
        AT.CloseDropdown()
        if not was then fn() end
    end
end

-- The open trigger's row in the list: a line per joined part, then the add

local PART_H, ADD_H, BOX_X, WRAP_H = 23, 25, 61, 12

-- the lines at a row's width (strip: the scroll bar's room) and their height, or nil
function AP.ListLines(r, c, rowW, strip)
    if not AP.Takes(r, c) then return nil, 0 end
    local parts, h = AP.PartsOf(r, c), ADD_H
    local out = { parts = parts, mode = AP.HasMode(r, c, parts), any = AP.Any(r, c), rowW = rowW, strip = strip }
    out.xAt = rowW - strip - 4 - 20
    out.boxW = out.xAt - 3 - BOX_X
    for i = 2, #parts do
        local nl = EF().WrapLines(parts[i].text, out.boxW - 14, W11)
        out[#out + 1] = { text = parts[i].text, part = parts[i].part, nl = nl, h = PART_H + (nl - 1) * WRAP_H }
        h = h + out[#out].h
    end
    return out, h
end

local function MakeList(host, owner, Rec, Relay)
    local K = EF().Kit
    local f = CreateFrame("Frame", nil, host)
    -- over the rows and their arrows, set before it has children
    f:SetFrameLevel(host:GetFrameLevel() + 3)
    f.rows = {}
    f.modeMenu, f.menu = K.Menu(f, owner), K.Menu(f, owner)
    f:SetScript("OnHide", function()
        f.modeMenu:Hide()
        f.menu:Hide()
    end)
    f.mode = Field(f, 48)
    AT.Tooltip(f.mode, "All of or Any of", "and: every part must hold. or: any one is enough, its state too.")
    f.mode:SetScript("OnClick", Toggle(f.modeMenu, function()
        AP.Open(f.modeMenu, owner, f.mode, { { w = 150, { key = "all", text = Tr("and: all of these hold"), on = true },
            { key = "any", text = Tr("or: any one holds"), on = true } } }, 2, function(v)
            AT.CloseDropdown()
            AP.SetAny(Rec(), f._card, v == "any")
            Relay()
        end)
    end))
    local add = CreateFrame("Button", nil, f)
    add:SetHeight(20)
    add.fs = K.Font(add, 11, K.GREEN)
    add.fs:SetPoint("CENTER", 0, 0)
    add.fs:SetText(Tr("+ And another condition"))
    add.dash = K.DashEdge(add)
    f.menu:HookScript("OnHide", function() add.dash:Color(K.GREEN_EDGE) end)
    add:SetScript("OnEnter", function() add.dash:Color(K.GREEN) end)
    add:SetScript("OnLeave", function() add.dash:Color(f.menu:IsShown() and K.GREEN or K.GREEN_EDGE) end)
    AT.Tooltip(add, "And another condition", "Another part this trigger waits for.")
    add:SetScript("OnClick", Toggle(f.menu, function()
        local r = Rec()
        if not (r and f._card) then return end
        AP.Open(f.menu, owner, add, AP.Columns(AP.Offer(r, f._card), 150, 122, true), 2, function(part)
            AT.CloseDropdown()
            AP.Join(Rec(), f._card, part)
            Relay()
        end)
        add.dash:Color(K.GREEN)
    end))
    f.add = add
    f.Row = function(i)
        local p = f.rows[i]
        if p then return p end
        p = { word = K.Font(f, 11, COL.dim), box = CreateFrame("Frame", nil, f, "BackdropTemplate"), x = K.RedX(f, 20) }
        AT.Skin(p.box, COL.btn, COL.line2)
        p.fs = K.Font(p.box, 11, COL.ink)
        p.fs:SetPoint("LEFT", 7, 0)
        p.fs:SetWordWrap(true)
        p.x:SetScript("OnClick", function(self)
            AT.CloseDropdown()
            AP.Drop(Rec(), f._card, self._part)
            Relay()
        end)
        AT.Tooltip(p.x, "Remove this part", "The trigger no longer waits for it.")
        f.rows[i] = p
        return p
    end
    AP.list = f
    return f
end

-- Draws the lines under row rw's own words (base high); lines nil: none.
function AP.PaintList(host, owner, Rec, Relay, rw, c, lines, base)
    local f = AP.list
    if not lines then
        if f then f:Hide() end
        return
    end
    f = f or MakeList(host, owner, Rec, Relay)
    f._card = c
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", rw, "TOPLEFT", 0, -base)
    local word = lines.any and Tr("or") or Tr("and")
    local y = 0
    for i, L in ipairs(lines) do
        local p = f.Row(i)
        p.word:SetText(word)
        p.word:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(y + 4))
        p.word:SetShown(i > 1 or not lines.mode)
        p.box:SetPoint("TOPLEFT", f, "TOPLEFT", BOX_X, -y)
        p.box:SetSize(lines.boxW, 20 + (L.nl - 1) * WRAP_H)
        p.fs:SetWidth(lines.boxW - 14)
        p.fs:SetText(L.text)
        p.x:SetPoint("TOPLEFT", f, "TOPLEFT", lines.xAt, -y)
        p.x._part = L.part
        p.box:Show()
        p.x:Show()
        y = y + L.h
    end
    for i = #lines + 1, #f.rows do
        f.rows[i].word:Hide()
        f.rows[i].box:Hide()
        f.rows[i].x:Hide()
    end
    f.mode:SetShown(lines.mode == true)
    if lines.mode then
        f.mode:SetWord(word, 48)
        f.mode:SetPoint("TOPLEFT", f, "TOPLEFT", 8, 0)
    end
    -- from the name's left edge, further left where a longer language needs it
    local right = lines.rowW - lines.strip - 8
    local w = math.min(math.max(154, EF().Kit.Measure(f.add.fs) + 14), right - 8)
    f.add:SetWidth(w)
    f.add.dash:Lay(w, 20, f.menu:IsShown() and EF().Kit.GREEN or EF().Kit.GREEN_EDGE)
    f.add:SetPoint("TOPLEFT", f, "TOPLEFT", math.max(8, math.min(41, right - w)), -y)
    f:SetSize(lines.rowW, y + ADD_H)
    f:Show()
end

-- Several at once: ticks on + Add a trigger's tiles

-- the aura's cards as parts
local AURA = { overlay = "auraUp", overlayMissing = "auraMissing" }

-- What a tile's key can be joined with: "state" (one of each family, more under
-- Any of), "base" (a state that takes conditions only), "aura", "cond"; nil: it
-- stands alone.
function AP.KindOf(r, key)
    local CT, OL = NS.CombinedTriggers, NS.OwnLooks
    if not (CT and OL) then return nil end
    if AURA[key] then return CT.On(r) and "aura" or nil end
    if OL.CONDITION_OK[key] then return "cond" end
    if OL.Offered(r, OL.StateKey(r.kind, key)) ~= true then return nil end
    return (CT.FAMILY[key] and CT.Takes(r)) and "state" or "base"
end

-- two keys can be ticked together
function AP.Fits(r, a, b, any)
    local ka, kb = AP.KindOf(r, a), AP.KindOf(r, b)
    if not (ka and kb) then return false end
    if ka == "cond" or kb == "cond" then return true end
    if ka == "base" or kb == "base" or (ka == "aura" and kb == "aura") then return false end
    if ka == "state" and kb == "state" then
        local CT = NS.CombinedTriggers
        return CT.Plain(r) and (any == true or CT.FAMILY[a] ~= CT.FAMILY[b])
    end
    return true
end

-- this icon's ticks, for as long as its picker is open
local function Sel(r)
    local s = AP.sel
    if not s or s.id ~= r.id then
        s = { id = r.id, on = {} }
        AP.sel = s
    end
    return s
end
function AP.Reset() AP.sel = nil end
function AP.Ticked(r, key) return Sel(r).on[key] == true end

-- a tile that would take others' ticks off
function AP.Clashes(r, key)
    local s = Sel(r)
    for k in pairs(s.on) do
        if k ~= key and not AP.Fits(r, k, key, s.any) then return true end
    end
    return false
end

-- The ticks in a trigger's order: its states (one with a glow of its own
-- first), the aura, the conditions. parts: every key as a part, in its name's order.
function AP.Picks(r)
    local CT, OL, s = NS.CombinedTriggers, NS.OwnLooks, Sel(r)
    local p = { states = {}, conds = {}, any = s.any == true, n = 0, parts = {} }
    for k in pairs(s.on) do
        p.n = p.n + 1
        local kind = AP.KindOf(r, k)
        if kind == "aura" then p.aura = AURA[k]
        elseif kind == "base" then p.base = k
        elseif not kind then p.alone = k end
        p.key = k
    end
    for _, glows in ipairs({ true, false }) do
        for _, k in ipairs(CT.STATE_ORDER) do
            if s.on[k] and (CT.GLOW_PRE[k] ~= nil) == glows and k ~= p.base and k ~= p.alone then p.states[#p.states + 1] = k end
        end
    end
    for _, c in ipairs(OL.CONDITIONS) do
        if s.on[c.key] then p.conds[#p.conds + 1] = c.key end
    end
    local function Add(k) if k then p.parts[#p.parts + 1] = k end end
    Add(p.alone or p.base or p.states[1])
    Add(p.aura)
    for i = 2, #p.states do Add(p.states[i]) end
    for _, c in ipairs(p.conds) do Add(c) end
    return p
end

-- Any of can be drawn for these: conditions alone, or states and the aura on a glow
function AP.CanAny(r, p)
    if p.n < 2 or p.base or p.alone then return false end
    return (p.states[1] == nil and p.aura == nil) or NS.CombinedTriggers.Takes(r)
end

function AP.SetTicksAny(r, any)
    local s = Sel(r)
    s.any = any or nil
    if any then return end
    -- All of: one state of each family stays
    local had = {}
    for _, k in ipairs(AP.Picks(r).states) do
        local fam = NS.CombinedTriggers.FAMILY[k]
        if had[fam] then s.on[k] = nil end
        had[fam] = true
    end
end

-- a tile clicked: its tick turns; the ones it cannot be joined with go
function AP.Tick(r, key)
    local s = Sel(r)
    if s.on[key] then
        s.on[key] = nil
    else
        for k in pairs(s.on) do
            if not AP.Fits(r, k, key, s.any) then s.on[k] = nil end
        end
        s.on[key] = true
    end
    if next(s.on) == nil or (s.any and AP.Picks(r).base) then s.any = nil end
end

-- "Ready and aura missing"
function AP.PickName(r, p)
    local CT, out = NS.CombinedTriggers, {}
    for i, k in ipairs(p.parts) do
        local lone = k == p.alone or k == p.base
        local w = lone and CT.StateWord(r, k) or CT.PartWord(r, k)
        out[i] = i == 1 and w or CT.Lower(w)
    end
    return table.concat(out, " " .. (p.any and Tr("or") or Tr("and")) .. " ")
end

local function SameSet(a, b)
    if #a ~= #b then return false end
    local has = {}
    for _, k in ipairs(a) do has[k] = true end
    for _, k in ipairs(b) do if not has[k] then return false end end
    return true
end

-- the card already on the icon that is these ticks, or nil
function AP.Existing(r, p)
    local CT, XT = NS.CombinedTriggers, NS.ExtTriggers
    local lone = p.n == 1 and not p.conds[1] and p.key or nil
    for _, c in ipairs(EF().Cards(r)) do
        local st = c.st
        if lone then
            if c.key == lone then return c.key end
        elseif st and st.combo then
            if CT.Any(r, st.combo) == p.any and SameSet(CT.PartList(r, st.combo), p.parts) then return c.key end
        elseif c.i then
            local when = { st.key }
            for _, k in ipairs(c.look.when or EMPTY) do when[#when + 1] = k end
            if not p.any and SameSet(when, p.parts) then return c.key end
        elseif st and st.ext and XT and XT.Kind(r, st.ext) == "while" and #p.conds == p.n then
            local _, list = XT.Conds(r, st.ext)
            local all = Store.Resolve(r, "states", "xt" .. st.ext .. "All") == true
            if SameSet(list, p.conds) and (p.n == 1 or all == not p.any) then return c.key end
        end
    end
    return nil
end

-- why these cannot be added, in the panel's words, or nil
function AP.Blocked(r, p)
    if p.n == 0 or AP.Existing(r, p) or (p.n == 1 and not p.conds[1]) then return nil end
    if #p.conds == p.n then
        local XT = NS.ExtTriggers
        if XT and XT.Takes(r) and #XT.Order(r) < XT.SLOTS then return nil end
        return Tr("Every trigger slot is in use")
    end
    if (p.aura or p.any) and not NS.CombinedTriggers.FreeSlot(r) then return Tr("Every extra glow is in use") end
    return nil
end

-- an own look of the first state that waits on the rest; its card's key
local function NewLook(r, p)
    local E = ET()
    local st = NS.CombinedTriggers.StateEntry(r, p.parts[1])
    if not (st and E.LookAddFor and p.parts[2]) then return nil end
    local rest = {}
    for i = 2, #p.parts do rest[i - 1] = p.parts[i] end
    local n = E.LookAddFor(r, st, rest[1])
    if not n then return nil end
    NS.OwnLooks.Set(r, (E.LookAt(E.LooksOf(r, st)[n])), "when", rest)
    return EF().LookKey(st.key, n)
end

-- a trigger on conditions alone; its card's key
local function NewWhile(r, p)
    local XT = NS.ExtTriggers
    local key = XT and XT.Add(r, "while")
    if not key then return nil end
    Store.SetOverride(r, "states", key .. "Conds", table.concat(p.conds, ","))
    if p.n > 1 and not p.any then Store.SetOverride(r, "states", key .. "All", true) end
    return key
end

-- The ticks as a trigger: the one already on the icon, else a new one that
-- leaves what its states and its aura already do alone. Opens it; its card's key.
function AP.Add(r)
    local CT, p = NS.CombinedTriggers, AP.Picks(r)
    if p.n == 0 then return nil end
    local key = AP.Existing(r, p)
    if key then
        -- open it
    elseif p.n == 1 and not p.conds[1] then
        key = p.key
    elseif #p.conds == p.n then
        key = NewWhile(r, p)
    elseif p.aura or p.any then
        local k = CT.New(r, p.states, p.aura, p.conds, p.any)
        key = k and ("combo" .. k)
    else
        key = NewLook(r, p)
    end
    if key then EF().Pick(r, key) end
    return key
end

-- The picker's groups with ticks: the states, the aura and the conditions
-- take them; what stands on a spell, an aura or a list of its own is one click.
-- nil: an icon whose parts cannot all be joined keeps its one click tiles.
function AP.Groups(r, groups)
    local CT, OL, XT = NS.CombinedTriggers, NS.OwnLooks, NS.ExtTriggers
    if not (One(r) and CT and OL and XT and CT.Takes(r) and XT.Takes(r)) then return nil end
    local out, more = {}, { title = "MORE TRIGGERS", tiles = {} }
    for _, g in ipairs(groups) do
        if g.title:find("^WHEN") or g.title == "AURA ON THE ICON" then
            for _, t in ipairs(g.tiles) do t.tick, t.added = true, nil end
            g.side = nil
            out[#out + 1] = g
        else
            for _, t in ipairs(g.tiles) do
                -- the usual conditions stand over it as ticks
                if t.key == "xt:while" then
                    t.name = Tr("Another condition")
                    if not t.blocked then t.line = Tr("One from the full list") end
                end
                more.tiles[#more.tiles + 1] = t
            end
        end
    end
    out[#out + 1] = { title = "WHILE", conds = OL.CONDITIONS }
    if more.tiles[1] then out[#out + 1] = more end
    return out
end

-- a tick box drawn on a tile: the tile takes the click
function AP.Box(parent, size)
    local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    b:SetSize(size, size)
    AT.Skin(b, COL.well, COL.steel)
    function b:SetOn(on)
        local e = on and COL.arc or COL.steel
        self:SetBackdropBorderColor(e[1], e[2], e[3], 1)
        if on and not self.check then
            self.check = self:CreateTexture(nil, "OVERLAY")
            self.check:SetAtlas("checkmark-minimal")
            self.check:SetDesaturated(true)
            self.check:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
            self.check:SetSize(size + 2, size + 2)
            self.check:SetPoint("CENTER")
        end
        if self.check then self.check:SetShown(on == true) end
    end
    return b
end

local COND_H, COND_STEP = 22, 25
AP.conds = {}
local function PaintCond(b, hot)
    local on = b._on
    local bg, e = on and COL.sel or (hot and COL.btn or COL.well), (on or hot) and COL.arc or COL.line
    b:SetBackdropColor(bg[1], bg[2], bg[3], 1)
    b:SetBackdropBorderColor(e[1], e[2], e[3], 1)
    local ink = (b._dim and not hot) and COL.faint or COL.ink
    b.fs:SetTextColor(ink[1], ink[2], ink[3])
end
local function CondBox(i, picker, Rec, Relay)
    local b = AP.conds[i]
    if b then return b end
    b = CreateFrame("Button", nil, picker, "BackdropTemplate")
    AT.Skin(b, COL.well, COL.line)
    b.fs = EF().Kit.Font(b, 11, COL.ink)
    b.fs:SetPoint("LEFT", 7, 0)
    b.box = AP.Box(b, 14)
    b.box:SetPoint("TOPRIGHT", -5, -4)
    b:SetScript("OnEnter", function(self) PaintCond(self, true) end)
    b:SetScript("OnLeave", function(self) PaintCond(self, false) end)
    b:SetScript("OnClick", function(self)
        local r = Rec()
        if not r then return end
        AT.CloseDropdown()
        AP.Tick(r, self._key)
        Relay()
    end)
    AP.conds[i] = b
    return b
end

-- The conditions as small boxes from (x, y) in the picker, w wide: as many to a
-- row as their words leave room for; returns their bottom.
function AP.LayConds(r, picker, list, x, y, w, Rec, Relay)
    local CT, wide = NS.CombinedTriggers, 0
    for _, c in ipairs(list) do wide = math.max(wide, W11(CT.CondWord(c.key))) end
    local need = 7 + wide + 4 + 14 + 5
    local cols = w >= 684 and 6 or 3
    while cols > 1 and math.floor((w - 3 * (cols - 1)) / cols) < need do cols = cols - 1 end
    local bw = math.floor((w - 3 * (cols - 1)) / cols)
    AP.condCols = cols
    for i, c in ipairs(list) do
        local b = CondBox(i, picker, Rec, Relay)
        b._key, b._on, b._dim = c.key, AP.Ticked(r, c.key), AP.Clashes(r, c.key)
        b.fs:SetText(CT.CondWord(c.key))
        b.box:SetOn(b._on)
        b:SetSize(bw, COND_H)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", picker, "TOPLEFT", x + ((i - 1) % cols) * (bw + 3), y - math.floor((i - 1) / cols) * COND_STEP)
        PaintCond(b, false)
        b:Show()
    end
    for i = #list + 1, #AP.conds do AP.conds[i]:Hide() end
    return y - (math.ceil(#list / cols) - 1) * COND_STEP - COND_H
end
function AP.HideConds()
    for _, b in ipairs(AP.conds) do b:Hide() end
end

-- The bar under the picker: the trigger so far, All of / Any of, + Add trigger

AP.BAR_H = 36
local function MakeBar(pg, owner, Rec, Relay)
    local K = EF().Kit
    local f = CreateFrame("Frame", nil, pg, "BackdropTemplate")
    -- over the page's rows, which it covers while they scroll
    f:SetFrameLevel(pg:GetFrameLevel() + 24)
    AT.Skin(f, COL.head, COL.steel)
    f:EnableMouse(true)
    f.name = K.Font(f, 12, COL.ink)
    f.name:SetWordWrap(true)
    f.menu = K.Menu(f, owner)
    f:SetScript("OnHide", function() f.menu:Hide() end)
    f.mode = Field(f, 72)
    AT.Tooltip(f.mode, "All of or Any of", "All of: every one must hold. Any of: any one is enough.")
    f.mode:SetScript("OnClick", Toggle(f.menu, function()
        AP.Open(f.menu, owner, f.mode, { { w = 110, { key = "all", text = Tr("All of these"), on = true },
            { key = "any", text = Tr("Any of these"), on = true } } }, 2, function(v)
            AT.CloseDropdown()
            AP.SetTicksAny(Rec(), v == "any")
            Relay()
        end)
    end))
    f.go = AT.MakeGoButton(f, "+ Add trigger", 96)
    f.go:SetHeight(22)
    f.go:SetScript("OnClick", function()
        local r = Rec()
        if not r or f._quiet then return end
        AT.CloseDropdown()
        local key = AP.Add(r)
        if not key then return end
        -- its preview plays; one with none only opens
        if not (Options.PlayPreview and Options.PlayPreview(r, key)) then Relay() end
    end)
    AP.bar = f
    return f
end

-- Paints the bar pw wide; its height. AP.PlaceBar puts it.
function AP.LayBar(pg, owner, Rec, Relay, r, pw)
    local f = AP.bar or MakeBar(pg, owner, Rec, Relay)
    local p = AP.Picks(r)
    local why = AP.Blocked(r, p)
    local open = p.n > 0 and AP.Existing(r, p) ~= nil
    f._quiet = p.n == 0 or why ~= nil
    f.go:SetLabel(open and Tr("Open it") or Tr("+ Add trigger"), 96)
    AT.PaintGo(f.go, not f._quiet)
    local gx = pw - 8 - f.go:GetWidth()
    f.go:ClearAllPoints()
    f.go:SetPoint("TOPLEFT", f, "TOPLEFT", gx, -7)
    local room = gx - 8
    local mode = AP.CanAny(r, p)
    f.mode:SetShown(mode)
    if mode then
        f.mode:SetWord(p.any and Tr("Any of") or Tr("All of"), 72)
        local mx = gx - (pw >= 400 and 34 or 8) - f.mode:GetWidth()
        f.mode:ClearAllPoints()
        f.mode:SetPoint("TOPLEFT", f, "TOPLEFT", mx, -8)
        room = mx - 8
    end
    local words = why or (p.n == 0 and Tr("Tick one or more")) or AP.PickName(r, p)
    local ink = why and RED or (p.n == 0 and COL.faint) or COL.ink
    f.name:SetTextColor(ink[1], ink[2], ink[3])
    f.name:SetText(words)
    f.name:SetWidth(room - 10)
    local nl = EF().WrapLines(words, room - 10, W12)
    local h = math.max(AP.BAR_H, 8 + nl * 14)
    f.name:ClearAllPoints()
    f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -math.floor((h - nl * 14) / 2))
    f:SetSize(pw, h)
    return h
end

-- The bar at the picker's foot (foot: its bottom under the row's top), or at
-- the page's while the picker runs on below it. row, x: the row and the card's
-- left in it; viewB: how far under the row's top the page ends, or nil.
function AP.PlaceBar(row, x, foot, viewB)
    local f = AP.bar
    local b = (viewB and viewB < foot) and viewB or foot
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", row, "TOPLEFT", x, -(b - f:GetHeight()))
    f:Show()
end
function AP.HideBar()
    if AP.bar then AP.bar:Hide() end
end
