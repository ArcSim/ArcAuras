-- AD_ResColorOptions: a resource bar's saved states as triggers of the bar editor's Effects list, one per
-- row in the saved order, with Normal under them: what sets each off, its effects (fill, texts, cost mark,
-- glow) and Preview as. AD_BarEffects draws the list and the tabs and asks here; AD_Options calls
-- Options.ResStateRows while it builds the bar pane. Every edit goes through NS.Bars.ResColor.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end
local Tr = NS.AT.Tr

local RSO = {}
Options.ResStateOptions = RSO

-- Capitals only for plain Latin words: string.upper would split a multibyte
-- letter, and other scripts have no capitals.
local function Upper(s)
    if type(s) ~= "string" or s:find("[\128-\255]") then return s end
    return s:upper()
end
RSO.Upper = Upper

-- The states, a spell's, an aura's, the power's, a condition's.
-- The aura ones need the aura engine (missing: the client that can draw a
-- look only while it is gone).
RSO.KINDS = {
    { value = "enough", text = "Enough power for a spell" },
    { value = "usable", text = "A spell is usable" },
    { value = "ready", text = "A spell is ready" },
    { value = "recharging", text = "A spell is recharging" },
    { value = "cooldown", text = "A spell is on cooldown" },
    { value = "up", text = "An aura is up" },
    { value = "missing", text = "An aura is missing" },
    { value = "below", text = "Power at or below a value" },
    { value = "above", text = "Power at or above a value" },
    { value = "full", text = "Full power" },
    { value = "while", text = "A condition is true" },
}
-- a power row's rule, on the row itself
RSO.RULES = { { value = "below", text = "At or below" }, { value = "above", text = "At or above" },
    { value = "full", text = "Full power" } }
RSO.GLOWS = { { value = "pixel", text = "Pixel" }, { value = "autocast", text = "Autocast" } }
RSO.AURA_IDS = "Aura name or spell IDs"
-- a power row's value steps by this, and stays in 1 to 99 as a percent
RSO.VALUE_STEP = 5
-- the open trigger's place per bar, 0 for Normal
RSO.sel = {}
-- an Automatic bar's row for every power, and the look of a row for another
-- power than the one previewed: still there and still clickable
RSO.FOR_ALL = "All powers"
RSO.DIM = 0.42
-- page -> what runs after each layout of it
RSO.after = RSO.after or {}

local function CRm() return NS.Bars and NS.Bars.ResColor end

-- An Automatic power bar: each row can be for one power.
local function ForPower(rec)
    local C = CRm()
    return rec ~= nil and C ~= nil and C.ForPower ~= nil and C.ForPower(rec) == true
end

-- the powers a row can be for: { value, text, color }
local function Powers(rec)
    local C = CRm()
    return (rec and C and C.PowersFor and C.PowersFor(rec)) or {}
end

-- the power the table and the preview show: the picked one, else the one in use
local function PreviewPower()
    local C = CRm()
    local pt = C and C.previewPower
    if pt == nil and UnitPowerType then pt = UnitPowerType("player") end
    return pt
end

-- a power's name and colour, the bar's own list first
local function PowerInfo(rec, pt)
    for _, it in ipairs(Powers(rec)) do
        if it.value == pt then return it.text, it.color end
    end
    local info = NS.Bars and NS.Bars.POWER_ALL and NS.Bars.POWER_ALL[pt]
    if info then return info.name, info.color end
    return tostring(pt), nil
end

-- a For pick's items: each power, the saved one even off the list, then all
local function ForItems(rec, keep)
    local out, has = {}, false
    for _, it in ipairs(Powers(rec)) do
        out[#out + 1] = { value = it.value, text = it.text }
        if it.value == keep then has = true end
    end
    if keep ~= nil and not has then out[#out + 1] = { value = keep, text = (PowerInfo(rec, keep)) } end
    out[#out + 1] = { value = "all", text = RSO.FOR_ALL }
    return out
end

local function StrW(fs)
    return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
end

-- The picked power is let go: the preview follows the power in use again.
function RSO.ClearPreview()
    RSO.pvId = nil
    local C = CRm()
    if not (C and C.previewPower ~= nil) then return end
    C.previewPower = nil
    if NS.Bars.PreviewRepaint then NS.Bars.PreviewRepaint() end
end

-- the words a spell ID is shown by
local function SpellName(id)
    local nm = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) -- raw-id: the typed ID, for the row's words
    return (type(nm) == "string" and nm ~= "") and nm or Tr("spell %s"):format(tostring(id))
end

-- A spell state's line, with the spells' names or without: one whole line each.
RSO.SPELL_WORDS = {
    usable = { "%s is usable", "A spell is usable" }, ready = { "%s is ready", "A spell is ready" },
    recharging = { "%s is recharging", "A spell is recharging" },
    cooldown = { "%s is on cooldown", "A spell is on cooldown" },
}

-- A condition's words, from the conditions module's list
function RSO.CondName(key)
    local C = NS.Conditions
    if not (key and C and C.VOCAB) then return nil end
    for _, d in ipairs(C.VOCAB) do
        if d.key == key then return Tr(d.text or key) end
    end
    return key
end

-- A condition row's choices: every condition this client offers, in the
-- module's groups' order; the saved one even if not offered here.
function RSO.CondItems(rec, keep)
    local C = NS.Conditions
    local out = {}
    if not (C and C.VOCAB) then return out end
    local catRank = {}
    for i, c in ipairs(C.CATEGORIES or {}) do catRank[c.id] = i end
    for i, d in ipairs(C.VOCAB) do
        if d.key == keep or not C.Offered or C.Offered(d, rec, "showWhen") then
            out[#out + 1] = { value = d.key, text = Tr(d.text or d.key), cat = d.cat, rank = (catRank[d.cat] or 99) * 1000 + i }
        end
    end
    table.sort(out, function(a, b) return a.rank < b.rank end)
    return out
end

-- A row in words, as drawn: what holds it.
function RSO.Label(r)
    local w = r and r.when or "enough"
    local function Names()
        local n
        for _, sid in ipairs(r.rowSpells or {}) do
            n = n and Tr("%s or %s"):format(n, SpellName(sid)) or SpellName(sid)
        end
        return n
    end
    if w == "enough" then
        local n = Names()
        return n and Tr("Enough for %s"):format(n) or Tr("Enough power for a spell")
    end
    local sw = RSO.SPELL_WORDS[w]
    if sw then
        local n = Names()
        return n and Tr(sw[1]):format(n) or Tr(sw[2])
    end
    if w == "up" or w == "missing" then
        local ids = NS.Store.AuraIDList(r)
        if not ids[1] then return Tr((w == "up") and "An aura is up" or "An aura is missing") end
        local nm = SpellName(ids[1])
        if #ids > 1 then nm = nm .. " (+" .. (#ids - 1) .. ")" end
        return ((w == "up") and Tr("%s is up") or Tr("%s is missing")):format(nm)
    end
    if w == "below" or w == "above" then
        local v = tostring(r.value or 0) .. (r.units and "" or "%")
        return ((w == "below") and Tr("Power at or below %s") or Tr("Power at or above %s")):format(v)
    end
    if w == "while" then
        local nm = RSO.CondName(r.cond)
        return nm and Tr("While %s"):format(nm) or Tr("A condition is true")
    end
    return Tr("Full power")
end

-- The colour picker on a cell: a pick writes, a cancel puts back what was
-- there (nil: the bar's own). from: the colour a first pick starts at.
local function PickColor(c, alpha, set, from)
    local AT = NS.AT
    AT.CloseDropdown()
    if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then return end
    local had = type(c) == "table"
    if not had then c = from or (NS.Schema and NS.Schema.RES_COLOR_DEFAULT) or { 0.66, 0.42, 1, 1 } end
    local was = { c[1], c[2], c[3], c[4] or 1 }
    local ready, last = false, nil
    local function pick()
        if not ready then return end
        local r, g, b = ColorPickerFrame:GetColorRGB()
        local v = { r, g, b, alpha and (ColorPickerFrame:GetColorAlpha() or was[4]) or 1 }
        if last and last[1] == v[1] and last[2] == v[2] and last[3] == v[3] and last[4] == v[4] then return end
        last = v
        set(v)
    end
    ColorPickerFrame:SetupColorPickerAndShow({
        r = c[1], g = c[2], b = c[3], hasOpacity = alpha, opacity = alpha and was[4] or nil,
        swatchFunc = pick, opacityFunc = alpha and pick or nil,
        cancelFunc = function() set(had and was or false) end,
    })
    ready = true
    if not had then pick() end
end

-- How many aura rows above row i colour the fill: four lanes at most.
function RSO.AuraFills(rows, i)
    local n = 0
    for k = 1, i - 1 do
        local r = rows[k]
        if r and (r.when == "up" or r.when == "missing") and type(r.fill) == "table" then n = n + 1 end
    end
    return n
end

-- The Effects tab lists every saved row as a trigger of its own, in the saved
-- order, and Normal under them. They share one sub-tab; the open one is named
-- by its place, "rs1" the top row, and "rsn" Normal.
RSO.SUB, RSO.NORMAL = "States", "rsn"
-- what sets a row off: a power level, a spell, an aura, a condition
RSO.GROUP = { below = "power", above = "power", full = "power",
    enough = "spell", usable = "spell", ready = "spell", recharging = "spell", cooldown = "spell",
    up = "aura", missing = "aura", ["while"] = "cond" }
-- + Add a trigger's tiles and the state each one starts at
RSO.TILES = { ["rs:power"] = "below", ["rs:spell"] = "enough", ["rs:aura"] = "up", ["rs:cond"] = "while" }
RSO.TILE_ORDER = { "rs:power", "rs:spell", "rs:aura", "rs:cond" }
RSO.NEW_VALUE = 50
-- a trigger's effects in tab order, and the words on their strips
RSO.FX = { "fill", "text", "mark", "glow" }
RSO.STRIP = { fill = "Fill color while it holds", text = "Text color while it holds",
    mark = "Marks what its spells cost on the bar", glow = "Glow while it holds" }
RSO.OWN_STRIP = { fill = "The bar's own fill color", text = "The texts' own color" }
-- a level's small bar past the level
RSO.EMPTY_CELL = { 0.106, 0.137, 0.2 }

local function List(rec)
    local C = CRm()
    return (rec and C and C.List(rec)) or {}
end

-- a trigger key's place in the list, 0 for Normal, nil for any other trigger
function RSO.At(key)
    if key == RSO.NORMAL then return 0 end
    local n = type(key) == "string" and key:match("^rs(%d+)$")
    return n and tonumber(n) or nil
end
function RSO.Key(at) return (at and at > 0) and ("rs" .. at) or RSO.NORMAL end

function RSO.Keys(rec)
    local out = {}
    for i = 1, #List(rec) do out[i] = RSO.Key(i) end
    out[#out + 1] = RSO.NORMAL
    return out
end

-- the row a key names (none for Normal) and its place
function RSO.RowOf(rec, key)
    local i = RSO.At(key)
    return i and List(rec)[i] or nil, i
end
function RSO.Live(rec, key)
    local g, i = RSO.RowOf(rec, key)
    return i ~= nil and (i == 0 or g ~= nil)
end

-- the trigger this bar had open last, else its top one, else Normal
function RSO.Home(rec)
    local n, at = #List(rec), RSO.sel[rec.id] or 1
    if n == 0 or at == 0 then return RSO.NORMAL end
    return RSO.Key(math.max(1, math.min(n, at)))
end

local function GroupOf(g) return RSO.GROUP[g and g.when or "enough"] or "spell" end

-- a fill on an aura: one continuous straight bar only, the first four such rows
local function FillOK(rec)
    local S = NS.Schema
    return S.ResAuraFillOK == nil or S.ResAuraFillOK(rec) == true
end
local function MaxAuraFills()
    local C = CRm()
    return (C and C.MaxAuraFills and C.MaxAuraFills()) or 4
end

-- An effect the row has and the bar can show.
local function HasFx(rec, i, fx)
    local rows = List(rec)
    local g = rows[i]
    if not g then return false end
    local group = GroupOf(g)
    if fx == "glow" then return type(g.glow) == "table" end
    if fx == "mark" then return g.mark == true and group == "spell" end
    if type(g[fx]) ~= "table" then return false end
    if group ~= "aura" then return true end
    return fx == "fill" and FillOK(rec) and RSO.AuraFills(rows, i) < MaxAuraFills()
end

function RSO.Effects(rec, key)
    local i = RSO.At(key)
    if i == 0 then return { "fill", "text" } end
    local out = {}
    for _, fx in ipairs(RSO.FX) do
        if HasFx(rec, i, fx) then out[#out + 1] = fx end
    end
    return out
end

-- what + Add effect offers: what the row can take, has not, and the caps leave
function RSO.Missing(rec, key)
    local out = {}
    local rows, i = List(rec), RSO.At(key)
    local g = i and rows[i]
    if not g then return out end
    local C, group = CRm(), GroupOf(g)
    local aura = group == "aura"
    for _, fx in ipairs(RSO.FX) do
        local ok = not HasFx(rec, i, fx)
        if ok and fx == "fill" and aura then
            ok = FillOK(rec) and type(g.fill) ~= "table" and RSO.AuraFills(rows, #rows + 1) < MaxAuraFills()
        elseif ok and fx == "text" then
            ok = not aura
        elseif ok and fx == "mark" then
            ok = group == "spell"
        elseif ok and fx == "glow" then
            ok = C.GlowCount(rec) < (NS.Schema.BAR_GLOW_SLOTS or 3)
        end
        if ok then out[#out + 1] = fx end
    end
    return out
end

-- the open effect tab: by the row itself, so an order change keeps it
local picks = setmetatable({}, { __mode = "k" })
local ownPick = {}
-- A layout look's first edit copies the bar's rows, which are new tables then:
-- the open tabs go over to the copies.
local function Keep(rec, fn)
    local was = {}
    for i, g in ipairs(List(rec)) do was[i] = picks[g] or false end
    fn()
    for i, g in ipairs(List(rec)) do
        if was[i] and picks[g] == nil then picks[g] = was[i] end
    end
end
-- ... made before an edit that moves rows about
local function Own(rec)
    if #List(rec) > 0 then Keep(rec, function() CRm().MutRow(rec, 1) end) end
end

function RSO.TakesText(rec, key)
    local g = RSO.RowOf(rec, key)
    return g == nil or GroupOf(g) ~= "aura"
end

function RSO.AddEffect(rec, key, fx)
    local C, i = CRm(), RSO.At(key)
    if not (C and i and i > 0) then return end
    Own(rec)
    if fx == "fill" then
        C.SetRow(rec, i, "fill", NS.Schema.RES_COLOR_DEFAULT or { 0.66, 0.42, 1, 1 })
    elseif fx == "text" then
        C.SetRow(rec, i, "text", { 1, 1, 1, 1 })
    elseif fx == "mark" then
        C.SetRow(rec, i, "mark", true)
    elseif fx == "glow" then
        C.SetGlow(rec, i, "on", true)
    end
end

function RSO.RemoveEffect(rec, key, fx)
    local C, i = CRm(), RSO.At(key)
    if not (C and i and i > 0) then return end
    Own(rec)
    if fx == "glow" then C.SetGlow(rec, i, "on", false) else C.SetRow(rec, i, fx, false) end
end

function RSO.PickOf(rec, key)
    local g, i = RSO.RowOf(rec, key)
    if i == 0 then return ownPick[rec.id or rec] end
    return g and picks[g] or nil
end
function RSO.PickFx(rec, key, fx)
    local g, i = RSO.RowOf(rec, key)
    if i == 0 then ownPick[rec.id or rec] = fx elseif g then picks[g] = fx end
end

-- A new trigger goes on top, open, with nothing on it yet.
function RSO.Add(rec, tile)
    local C, when = CRm(), RSO.TILES[tile]
    if not (C and when) then return nil end
    if when == "up" and not NS.Schema.BarGlowAuraOK(false) then when = "missing" end
    Own(rec)
    local i = C.AddRow(rec, when)
    if not i then return nil end
    C.SetRow(rec, i, "fill", false)
    if when == "below" then C.SetRow(rec, i, "value", RSO.NEW_VALUE) end
    while i > 1 do
        C.MoveRow(rec, i, -1)
        i = i - 1
    end
    RSO.sel[rec.id] = 1
    return RSO.Key(1)
end

-- The tiles + Add a trigger offers: none at the row cap, no aura where the
-- client can draw neither kind.
function RSO.Offered(rec)
    local out = {}
    local C, S = CRm(), NS.Schema
    if not C or #List(rec) >= C.MaxRows() then return out end
    for _, t in ipairs(RSO.TILE_ORDER) do
        if t ~= "rs:aura" or S.BarGlowAuraOK(false) or S.BarGlowAuraOK(true) then out[#out + 1] = t end
    end
    return out
end

function RSO.CanMove(rec, key, d)
    local i = RSO.At(key)
    return i ~= nil and i > 0 and List(rec)[i + d] ~= nil
end
-- One place up (-1) or down (1) in the saved list. Returns the open trigger's
-- key after it: the open row stays open wherever it went.
function RSO.Move(rec, key, d, open)
    local C, i = CRm(), RSO.At(key)
    if not (C and RSO.CanMove(rec, key, d)) then return open end
    Own(rec)
    if not C.MoveRow(rec, i, d) then return open end
    local at = RSO.At(open)
    if at == i then at = i + d elseif at == i + d then at = i end
    if not at then return open end
    RSO.sel[rec.id] = at
    return RSO.Key(at)
end

-- Takes the row off the list; the first one left opens.
function RSO.Remove(rec, key)
    local C, i = CRm(), RSO.At(key)
    if C and i and i > 0 then
        Own(rec)
        C.RemoveRow(rec, i)
    end
    RSO.sel[rec.id] = 1
    return RSO.Home(rec)
end

function RSO.Dimmed(rec, key)
    local g = RSO.RowOf(rec, key)
    return g ~= nil and g.power ~= nil and ForPower(rec) and g.power ~= PreviewPower()
end

function RSO.Name(rec, key)
    local g, i = RSO.RowOf(rec, key)
    if i == 0 then return Tr("Normal") end
    return g and RSO.Label(g) or ""
end
function RSO.When(key) return key == RSO.NORMAL and Tr("When none above holds") or "" end

local function GlowColor(g)
    return type(g.glow) == "table" and g.glow.color or NS.Schema.bar.glows.fields.barGlowColor.d
end

-- A row's line of chips: each effect in its colour, then the one power it is for.
function RSO.Chips(rec, key)
    local g, i = RSO.RowOf(rec, key)
    if i == 0 then return { { text = Tr("When none above holds"), bare = true } } end
    local out = {}
    if not g then return out end
    local words = Options.BarEffects.FX_WORD
    for _, fx in ipairs(RSO.Effects(rec, key)) do
        local c = { text = Tr(words[fx]) }
        if fx == "mark" then c.fx = "mark" else c.color = (fx == "glow") and GlowColor(g) or g[fx] end
        out[#out + 1] = c
    end
    if #out == 0 then out[1] = { text = Tr("No effect yet"), bare = true, faint = true } end
    if g.power ~= nil and ForPower(rec) then
        local name, color = PowerInfo(rec, g.power)
        out[#out + 1] = { text = Tr("%s only"):format(Tr(name)), edge = color or { 1, 1, 1 } }
    end
    return out
end

-- The bar's own fill, the previewed power's on an Automatic bar.
local function OwnFill(rec)
    local r, g, b, a
    local pt
    if ForPower(rec) then pt = PreviewPower() end
    if NS.Bars.FillColorOf then r, g, b, a = NS.Bars.FillColorOf(rec, pt) end
    if r == nil and pt ~= nil then
        local _, c = PowerInfo(rec, pt)
        if c then r, g, b, a = c[1], c[2], c[3], 1 end
    end
    if r == nil then
        local c = NS.Store.Resolve(rec, "fill", "color") or NS.AT.COL.arc
        r, g, b, a = c[1], c[2], c[3], c[4]
    end
    return { r, g, b, a or 1 }
end

-- the bar's maximum when the game says it plainly
local function PlainMax(rec)
    local K = NS.Bars and NS.Bars.Kit
    local e = rec and K and K.live and K.live[rec.id]
    local mx = e and NS.Bars.PlainMax and NS.Bars.PlainMax(e)
    return (mx and mx > 1) and math.floor(mx) or nil
end

-- A trigger's small bar: At or below fills up to its level, any other paints
-- the whole bar in its colour, or the bar's own while it has none.
function RSO.Cells(rec, key)
    local g, i = RSO.RowOf(rec, key)
    local c, n = OwnFill(rec), 10
    if g then
        if HasFx(rec, i, "fill") then c = g.fill end
        if g.when == "below" then
            local share = (tonumber(g.value) or 0) / (g.units and (PlainMax(rec) or 100) or 100)
            n = math.max(1, math.min(10, math.floor(share * 10 + 0.5)))
        end
    end
    local out = {}
    for k = 1, 10 do out[k] = (k <= n) and c or RSO.EMPTY_CELL end
    return out
end

do
    local BX = Options.BarEffects
    if BX then
        BX.TRIGGERS["rs:power"] = { line = "At or below a value, at or above it, or full" }
        BX.TRIGGERS["rs:spell"] = { line = "While it is ready, usable, affordable or on cooldown" }
        BX.TRIGGERS["rs:aura"] = { line = "While an aura is up or missing" }
        BX.TRIGGERS["rs:cond"] = { line = "While a condition is true" }
        BX.TILE_NAME["rs:power"], BX.TILE_NAME["rs:spell"] = "Power", "A spell"
        BX.TILE_NAME["rs:aura"], BX.TILE_NAME["rs:cond"] = "An aura", "A condition"
    end
end

-- One of these triggers is open on a resource bar: the preview wears the open
-- row then, and Preview as shows.
function RSO.Open()
    local ui = Options.ui
    if not (ui and ui.barTab == "Effects" and ui.selType == "bar") then return false end
    local r = NS.Store.Get(ui.selId)
    if not (r and r.barKind == "resource" and not r._adMulti) then return false end
    local s = ui.barSec and ui.barSec.Effects
    return s == RSO.SUB or RSO.At(s) ~= nil
end

-- the largest value a power row takes, in its own units
function RSO.TopValue(rec, g)
    if g and g.units then return math.max(2, (PlainMax(rec) or 200) - 1) end
    return 99
end
function RSO.SetValue(rec, i, v)
    local C = CRm()
    local g = List(rec)[i]
    v = tonumber(v)
    if not (C and g and v) then return end
    C.SetRow(rec, i, "value", math.max(1, math.min(RSO.TopValue(rec, g), math.floor(v + 0.5))))
end

-- the states of a row's own kind; an aura's only where the client can draw it,
-- the row's own always
function RSO.KindItems(g)
    local out = {}
    local w = g and g.when or "enough"
    local group, S = GroupOf(g), NS.Schema
    if group == "power" then return RSO.RULES end
    for _, it in ipairs(RSO.KINDS) do
        local ok = RSO.GROUP[it.value] == group
        if ok and it.value ~= w and group == "aura" then ok = S.BarGlowAuraOK(it.value == "missing") end
        if ok then out[#out + 1] = it end
    end
    return out
end

-- What sets the open trigger off, under its head: WHILE [its state], SPELLS
-- [its spells], AURA [its auras] on [unit], FOR [one power], Follow my rank.
-- Rec(): the bar; Relay(): the page again after an edit.
function RSO.MakeStrip(row, owner, Rec, Relay)
    local AT, Store, DA = NS.AT, NS.Store, NS.DriverAura
    local COL = AT.COL
    local XU = Options.ExtTriggersUI
    local Kit = Options.EffectsTab and Options.EffectsTab.Kit
    local H, CAP_X = 30, 10
    local GREEN, GREEN_EDGE = (Kit and Kit.GREEN) or COL.arc, (Kit and Kit.GREEN_EDGE) or COL.line
    local RED = { 0.94, 0.54, 0.59 }
    local w = CreateFrame("Frame", nil, row)
    w:Hide()
    local fill = w:CreateTexture(nil, "BACKGROUND")
    fill:SetTexture(AT.WHITE)
    fill:SetAllPoints()
    fill:SetVertexColor(COL.well[1], COL.well[2], COL.well[3], 1)
    local edge = Kit and Kit.Edges(w)
    local function Pause() if Options.BuildYield then Options.BuildYield() end end
    local function Words(parent, size, c)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, size, "")
        fs:SetTextColor(c[1], c[2], c[3])
        fs:SetWordWrap(false)
        return fs
    end
    local function W(fs) return math.ceil(StrW(fs)) end
    local m11 = Words(w, 11, COL.ink)
    m11:Hide()

    -- the open row: the bar, its place, the row
    local function Cur()
        local r = Rec()
        if not (r and w._key) then return nil end
        local g, i = RSO.RowOf(r, w._key)
        if not g then return nil end
        return r, i, g
    end
    local function Edit(fn)
        local r, i, g = Cur()
        if not r then return end
        Keep(r, function() fn(CRm(), r, i, g) end)
        Relay()
    end
    -- the aura pick lives on the row itself (a look's own copy of it)
    local function RowEdit(fn)
        local r, i = Cur()
        if not r then return end
        Own(r)
        local g = CRm().MutRow(r, i)
        if not g then return end
        fn(g)
        CRm().Touched(r)
        Relay()
    end

    local parts = {}
    local function Part(f)
        parts[#parts + 1] = f
        f:Hide()
        return f
    end
    -- captions down the left
    local caps, capN = {}, 0
    local function Cap(i)
        if not caps[i] then caps[i] = Part(Words(w, 10, COL.faint)) end
        return caps[i]
    end
    -- a dropdown as wide as its widest choice, min at least
    local function Pick(min, items, get, set, title, tip)
        Pause()
        local d = AT.MakeDropdown(owner, w, min, items, get, function(v) if v ~= get() then set(v) end end)
        d._min, d._items = min, items
        if title then AT.Tooltip(d, title, tip) end
        return Part(d)
    end
    local function Fit(d, room)
        local wide = d._min
        for _, it in ipairs(d._items() or {}) do
            m11:SetText(it.raw and it.text or Tr(it.text or ""))
            wide = math.max(wide, W(m11) + 31)
        end
        d:SetWidth(math.min(wide, room))
        d.Refresh()
        return d:GetWidth()
    end
    -- a pick with its x: a click takes it off
    local chips = {}
    local function Chip(i)
        local ch = chips[i]
        if ch then return ch end
        ch = CreateFrame("Button", nil, w, "BackdropTemplate")
        AT.Skin(ch, COL.box, COL.arc)
        ch:SetHeight(22)
        ch.fs = Words(ch, 12, COL.ink)
        ch.fs:SetPoint("LEFT", 9, 0)
        ch.fs:SetJustifyH("LEFT")
        ch.x = Words(ch, 12, RED)
        ch.x:SetText("x")
        ch.x:SetPoint("RIGHT", -7, 0)
        ch:SetScript("OnClick", function(self)
            AT.CloseDropdown()
            if self._off then self._off() end
        end)
        AT.Tooltip(ch, function() return ch.fs:GetText() end, "Takes it off this trigger.")
        chips[i] = Part(ch)
        return ch
    end
    local joins = {}
    local function Join(i)
        if not joins[i] then joins[i] = Part(Words(w, 12, COL.dim)) end
        return joins[i]
    end
    -- + Or... / + Pick a spell
    local add = CreateFrame("Button", nil, w, "BackdropTemplate")
    AT.Skin(add, { 0, 0, 0 }, GREEN_EDGE)
    add:SetBackdropColor(0, 0, 0, 0)
    add:SetHeight(22)
    add.fs = Words(add, 12, GREEN)
    add.fs:SetPoint("CENTER")
    add:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(GREEN[1], GREEN[2], GREEN[3], 1) end)
    add:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(GREEN_EDGE[1], GREEN_EDGE[2], GREEN_EDGE[3], 1) end)
    add:SetScript("OnClick", function(self) if self._open then self._open(self) end end)
    AT.Tooltip(add, function() return add._title end, "It holds while any one of them does.")
    Part(add)

    -- a power level's rule, value and units
    local power = Part(Words(w, 12, Kit and Kit.MidInk() or COL.dim))
    power:SetText(Tr("Power is"))
    local rule = Pick(94, function() return RSO.RULES end,
        function() local _, _, g = Cur() return g and g.when end,
        function(v) Edit(function(C, r, i) C.SetRow(r, i, "when", v) end) end)
    local val = Part(CreateFrame("Frame", nil, w))
    val:SetSize(84, 22)
    do
        local eb = CreateFrame("EditBox", nil, val, "BackdropTemplate")
        AT.Skin(eb, COL.well, COL.line2)
        eb:SetFont(AT.FONT, 11, "")
        eb:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        eb:SetJustifyH("CENTER")
        eb:SetAutoFocus(false)
        eb:SetSize(40, 20)
        eb:SetPoint("LEFT", 22, 0)
        -- the number goes to the row it was typed for, wherever that is by now
        eb:SetScript("OnEditFocusGained", function(self)
            local r, _, g = Cur()
            self._g, self._bar = g, r and r.id
        end)
        eb:SetScript("OnEditFocusLost", function(self)
            local r, g = Rec(), self._g
            self._g = nil
            local v = tonumber((self:GetText() or ""):match("%d+"))
            if g and r and r.id == self._bar and v and v ~= g.value then
                for i, x in ipairs(List(r)) do
                    if x == g then
                        Keep(r, function() RSO.SetValue(r, i, v) end)
                        break
                    end
                end
            end
            local _, _, now = Cur()
            self:SetText(now and tostring(now.value or 0) or "")
            if not w._laying then Relay() end
        end)
        eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        eb:SetScript("OnEscapePressed", function(self)
            local _, _, g = Cur()
            self._g = nil
            self:SetText(g and tostring(g.value or 0) or "")
            self:ClearFocus()
        end)
        val.eb = eb
        for _, d in ipairs({ -1, 1 }) do
            local b = AT.MakeSmallButton(val, d < 0 and "-" or "+", 20)
            b:SetHeight(22)
            b:SetPoint("LEFT", d < 0 and 0 or 64, 0)
            b:SetScript("OnClick", function()
                AT.CloseDropdown()
                eb:ClearFocus()
                Edit(function(_, r, i, g) RSO.SetValue(r, i, (tonumber(g.value) or 0) + d * RSO.VALUE_STEP) end)
            end)
            val[d < 0 and "less" or "more"] = b
        end
    end
    local units = Pick(56, function()
            return { { value = "%", text = "%", raw = true },
                { value = "pts", text = Tr("pts"), raw = true } }
        end,
        function() local _, _, g = Cur() return (g and g.units) and "pts" or "%" end,
        function(v) Edit(function(C, r, i) C.SetRow(r, i, "units", v == "pts") end) end,
        "In power units", "The value counts power (45 energy, 2000 mana) instead of a percent of the bar.")

    -- a spell's or an aura's state
    local kind = Pick(210, function() local _, _, g = Cur() return RSO.KindItems(g) end,
        function() local _, _, g = Cur() return g and (g.when or "enough") end,
        function(v) Edit(function(C, r, i) C.SetRow(r, i, "when", v) end) end,
        "State", function()
            local _, _, g = Cur()
            if GroupOf(g) == "aura" then return nil end
            return "Enough power: you could pay its cost now. Usable: the game would let you cast it. Ready: off cooldown."
        end)

    -- one aura: its field; more of them are chips
    local dd = CreateFrame("Button", nil, w, "BackdropTemplate")
    AT.Skin(dd, COL.well, COL.line)
    dd:SetSize(170, 20)
    dd.art = dd:CreateTexture(nil, "ARTWORK")
    dd.art:SetSize(14, 14)
    dd.art:SetPoint("LEFT", 5, 0)
    dd.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    dd.chev = AT.MakeChevron(dd)
    dd.chev:SetPoint("RIGHT", -5, 0)
    dd.name = Words(dd, 11, COL.ink)
    dd.name:SetJustifyH("LEFT")
    dd:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1) end)
    dd:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1) end)
    dd:SetScript("OnClick", function(self) if self._open then self._open(self) end end)
    AT.Tooltip(dd, function() return dd._full or RSO.AURA_IDS end,
        "The aura it watches. Pick one of the layout's icons, or type a name or its spell ID.")
    Part(dd)
    local on, castBy = Part(Words(w, 12, COL.dim)), Part(Words(w, 12, COL.dim))
    on:SetText(Tr("on"))
    castBy:SetText(Tr("Cast by"))
    local function Shape()
        local _, _, g = Cur()
        return DA.ShapeOf(g or {})
    end
    local unit = Pick(90, function()
            local _, _, g = Cur()
            return Options.AuraUnitItems(g or {}, nil, (Shape()))
        end,
        function() return (Shape()) end,
        function(v) RowEdit(function(g) g.unit = v end) end,
        "On unit", "Who carries the aura: a buff on you, a debuff on your target, or another unit.")
    local auraType = Pick(90, function() return { { value = "buff", text = "Buff" }, { value = "debuff", text = "Debuff" } } end,
        function() local _, _, g = Cur() return (g and g.auraType) or "buff" end,
        function(v)
            RowEdit(function(g)
                -- keep the unit it watches now, moved off one this type cannot match on
                local u = DA.ShapeOf(g)
                g.auraType = v
                if not Options.AuraUnitAllowed(g, u, v) then u = "target" end
                g.unit = u
            end)
        end)
    local caster = Pick(110, function() return Options.AURA_CASTER_ITEMS end,
        function()
            local _, _, c = Shape()
            return c or "any"
        end,
        function(v)
            RowEdit(function(g)
                g.caster = (v ~= "any") and v or nil
                g.ownOnly = nil
            end)
        end)

    -- an Automatic bar: the one power it is for
    local forDD = Pick(120, function()
            local r, _, g = Cur()
            return r and ForItems(r, g.power) or {}
        end,
        function()
            local _, _, g = Cur()
            return (g and g.power ~= nil) and g.power or "all"
        end,
        function(v) Edit(function(C, r, i) C.SetRow(r, i, "power", (v ~= "all") and v or nil) end) end,
        "For", "The power this trigger holds on. All powers: whatever power the bar shows.")

    -- Follow my rank (ranked realms)
    local fol = Part(AT.MakeCheckbox(w))
    local folFs = Part(Words(w, 12, COL.ink))
    folFs:SetText(Tr("Follow my rank"))
    folFs:SetPoint("LEFT", fol, "RIGHT", 6, 0)
    local function Follows()
        local _, _, g = Cur()
        if not g then return true end
        if GroupOf(g) == "aura" then return g.followRank ~= false end
        return g.follow ~= false
    end
    fol:SetScript("OnClick", function()
        local _, _, g = Cur()
        if not g then return end
        AT.CloseDropdown()
        local v = not Follows()
        if GroupOf(g) == "aura" then
            RowEdit(function(x) if v then x.followRank = nil else x.followRank = false end end)
        else
            Edit(function(C, r, i) C.SetRow(r, i, "follow", v) end)
        end
    end)
    fol:SetScript("OnEnter", function(self) self:SetHover(true) end)
    fol:SetScript("OnLeave", function(self) self:SetHover(false) end)
    AT.Tooltip(fol, "Follow my rank", function()
        local _, _, g = Cur()
        return GroupOf(g) == "aura" and Options.FOLLOW_RANK_DESC
            or "Follows the rank of each spell you know, so a newly trained rank keeps working."
    end)

    -- where a row is now: a list or a value box can outlive an order change
    local function Place(r, g)
        for i, x in ipairs(List(r)) do if x == g then return i end end
        return nil
    end
    -- the list a field or a green button opens; a pick goes to the row it was
    -- opened for
    local function OpenSpells(b)
        local r, _, g = Cur()
        if not (r and XU) then return end
        local have = {}
        for _, sid in ipairs(g.rowSpells or {}) do have[sid] = true end
        XU.OpenSpellList(owner, b, r, w._key .. ":spell", have, function(sid)
            local i = Place(r, g)
            if i then Keep(r, function() CRm().AddSpell(r, i, sid) end) end
        end, Relay)
    end
    local function OpenAuras(b, replace)
        local r, _, g = Cur()
        if not (r and XU) then return end
        local have = {}
        for _, sid in ipairs(Store.AuraIDList(g)) do have[sid] = true end
        XU.OpenAuraList(owner, b, r, w._key .. (replace and ":aura" or ":auras"), have, function(ids)
            local i = Place(r, g)
            if i then Own(r) end
            local cur = i and CRm().MutRow(r, i)
            if not cur then return end
            if replace then
                Options.SetAuraSpellIDs(cur, ids)
            else
                for _, id in ipairs(ids) do Options.AddAuraSpellID(cur, id) end
            end
            CRm().Touched(r)
        end, Relay)
    end
    local function OpenConds(b)
        local r, _, g = Cur()
        if not (r and XU) then return end
        local cats, list = {}, {}
        for _, c in ipairs(NS.Conditions and NS.Conditions.CATEGORIES or {}) do cats[c.id] = c.text end
        for _, it in ipairs(RSO.CondItems(r, g.cond)) do
            list[#list + 1] = { sid = it.value, name = it.text, cat = Tr(cats[it.cat] or "") }
        end
        XU.OpenCondList(owner, b, r, w._key .. ":cond", list, function(key)
            local i = Place(r, g)
            if i then Keep(r, function() CRm().SetRow(r, i, "cond", key) end) end
        end, Relay)
    end

    -- handles for the tests
    w.parts, w.rule, w.val, w.units, w.kind, w.dd = parts, rule, val, units, kind, dd
    w.unit, w.auraType, w.caster, w.forDD, w.fol = unit, auraType, caster, forDD, fol
    w.chips, w.add, w.caps, w.Follows = chips, add, caps, Follows

    -- Lays the open row's lines pw wide; returns their height, 0 with no row.
    function w:Lay(r, key, pw)
        if self._key ~= key or self._rid ~= (r and r.id) then
            -- an open value box belongs to the row it was typed for
            if val.eb:HasFocus() then
                self._laying = true
                val.eb:ClearFocus()
                self._laying = nil
            end
            self._key, self._rid = key, r and r.id
        end
        local g = r and RSO.RowOf(r, key)
        for _, f in ipairs(parts) do f:Hide() end
        if not g then
            self:Hide()
            return 0
        end
        local group = GroupOf(g)
        local spells = g.rowSpells or {}
        local auras = (group == "aura") and Store.AuraIDList(g) or {}
        local forPower = ForPower(r)
        local ranked = NS.IsForever == true and (group == "spell" or group == "aura")
        -- the captions the row needs, one column for all
        local words = { state = Tr("WHILE"), forP = Upper(Tr("For")), named = Upper(Tr(#spells > 1 and "Spells" or "Spell")),
            aura = Tr("AURA"), kind = Upper(Tr("Aura type")) }
        local capW = 60
        local capFs = Cap(1)
        for k, t in pairs(words) do
            if (k ~= "forP" or forPower) and (k ~= "named" or group == "spell")
                and ((k ~= "aura" and k ~= "kind") or group == "aura") then
                capFs:SetText(t)
                capW = math.max(capW, W(capFs) + 10)
            end
        end
        local X0, limit = CAP_X + capW, pw - 4
        local x, y, line = X0, 0, 0
        capN = 0
        local function Line(cap)
            line = line + 1
            x, y = X0, (line == 1) and 0 or (y + H)
            capN = capN + 1
            local fs = Cap(capN)
            fs:SetText(cap)
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", self, "TOPLEFT", CAP_X, -(y + H / 2))
            fs:Show()
        end
        -- the next control on this line, on a new one where it would pass the end
        local function At(f, cw, gap)
            if x > X0 and x + cw > limit then x, y = X0, y + H end
            f:ClearAllPoints()
            f:SetPoint("LEFT", self, "TOPLEFT", x, -(y + H / 2))
            f:Show()
            x = x + cw + gap
        end
        local room = limit - X0
        -- picks joined by "or", then the green button
        local function Picks(list, off)
            for j, name in ipairs(list) do
                local ch = Chip(j)
                ch.fs:SetText(name)
                ch._off = function() off(j) end
                local cw = math.min(W(ch.fs) + 31, room)
                ch.fs:SetWidth(cw - 31 + 1)
                ch:SetWidth(cw)
                At(ch, cw, 6)
                if j < #list then
                    local jn = Join(j)
                    jn:SetText(Tr("or"))
                    At(jn, W(jn), 6)
                end
            end
        end
        local function Add(text, title, open)
            add.fs:SetText(Tr(text))
            add._title, add._open = title, open
            local cw = W(add.fs) + 20
            add:SetWidth(cw)
            At(add, cw, 6)
        end
        local function Tick(gap)
            if not ranked then return end
            x = x + gap
            fol:SetOn(Follows())
            local fw = 18 + 6 + W(folFs)
            At(fol, fw, 0)
            folFs:Show()
        end

        Line(words.state)
        if group == "power" then
            At(power, W(power), 5)
            At(rule, Fit(rule, room), 8)
            if g.when ~= "full" then
                At(val, 84, 8)
                if not val.eb:HasFocus() then val.eb:SetText(tostring(g.value or 0)) end
                At(units, Fit(units, room), 0)
            end
        elseif group == "cond" then
            if g.cond then
                Picks({ RSO.CondName(g.cond) }, function()
                    RowEdit(function(cur) cur.cond = nil end)
                end)
            else
                Add("+ Pick a condition", "Add a condition", OpenConds)
            end
        else
            At(kind, Fit(kind, room), 0)
        end
        if group == "spell" then
            Line(words.named)
            local names = {}
            for j, sid in ipairs(spells) do names[j] = SpellName(sid) end
            Picks(names, function(j) Edit(function(C, rr, i) C.RemoveSpell(rr, i, j) end) end)
            if #spells < CRm().MaxSpells() then
                Add(#spells > 0 and "+ Or..." or "+ Pick a spell", "Add a spell", OpenSpells)
            end
            if not forPower then Tick(10) end
        elseif group == "aura" then
            Line(words.aura)
            if #auras <= 1 then
                dd._open = function(b) OpenAuras(b, true) end
                dd._full = auras[1] and SpellName(auras[1]) or nil
                dd.name:SetText(auras[1] and SpellName(auras[1]) or Tr("Pick an aura"))
                local ink = auras[1] and COL.ink or COL.faint
                dd.name:SetTextColor(ink[1], ink[2], ink[3])
                dd.art:SetShown(auras[1] ~= nil)
                if auras[1] and XU then dd.art:SetTexture(XU.SpellTex(auras[1])) end
                dd.name:ClearAllPoints()
                dd.name:SetPoint("LEFT", auras[1] and 24 or 8, 0)
                dd.name:SetPoint("RIGHT", -20, 0)
                local dw = math.min(math.max(170, W(dd.name) + (auras[1] and 44 or 28)), room)
                dd:SetWidth(dw)
                At(dd, dw, 8)
            else
                local names = {}
                for j, sid in ipairs(auras) do names[j] = SpellName(sid) end
                Picks(names, function(j)
                    local ids = {}
                    for k, sid in ipairs(auras) do if k ~= j then ids[#ids + 1] = sid end end
                    RowEdit(function(cur) Options.SetAuraSpellIDs(cur, ids) end)
                end)
            end
            -- "on" and its unit stay together
            local uw = Fit(unit, room)
            local ow = W(on)
            if x > X0 and x + ow + 6 + uw > limit then x, y = X0, y + H end
            At(on, ow, 6)
            At(unit, uw, 8)
            if #auras > 0 then Add("+ Or...", "Add an aura", function(b) OpenAuras(b, false) end) end
            Line(words.kind)
            At(auraType, Fit(auraType, room), 10)
            local cw, tw = Fit(caster, room), W(castBy)
            if x > X0 and x + tw + 6 + cw > limit then x, y = X0, y + H end
            At(castBy, tw, 6)
            At(caster, cw, 0)
            if not forPower then Tick(10) end
        end
        if forPower then
            Line(words.forP)
            At(forDD, Fit(forDD, room), 0)
            Tick(16)
        end
        local h = y + H
        self:SetSize(pw, h)
        if edge then
            edge:Lay()
            edge:Color(COL.line, { b = true, l = true, r = true })
        end
        self:Show()
        return h
    end

    -- the search: what the strip can hold, whichever trigger is open
    row._adSearch = function()
        local out = { "State", "Value", "In power units", "Add a spell", "Condition", RSO.AURA_IDS, "Aura type", "On unit", "Cast by" }
        if ForPower(Rec()) then out[#out + 1] = "For" end
        if NS.IsForever == true then out[#out + 1] = "Follow my rank" end
        return out
    end
    local NEEDS = { ["Value"] = "power", ["In power units"] = "power", ["Add a spell"] = "spell", ["Condition"] = "cond",
        [RSO.AURA_IDS] = "aura", ["Aura type"] = "aura", ["On unit"] = "aura", ["Cast by"] = "aura",
        ["Follow my rank"] = "spell" }
    -- a hit opens the first trigger that has it, or + Add a trigger
    row._adRevealFor = function(label)
        local r = Rec()
        if not r then return end
        local secs = Options.ui.barSec
        local open = RSO.RowOf(r, secs.Effects)
        local need = NEEDS[label]
        if open and (need == nil or GroupOf(open) == need) then return end
        for i, g in ipairs(List(r)) do
            if (need == nil or GroupOf(g) == need) and (need ~= "power" or g.when ~= "full") then
                secs.Effects = RSO.Key(i)
                RSO.sel[r.id] = i
                return
            end
        end
        Options.BarEffects.picking = true
    end
    return w
end

-- Preview as, on the preview's own line at the left: the power an Automatic
-- bar's preview and list show. Made by the bar preview (UI\AD_Options.lua).
-- Lay places it from x on, without its words where they would pass room;
-- returns where it ends, nil while it is not shown.
function RSO.MakePreviewAs(band, owner, ctx, Relay)
    local AT = NS.AT
    local COL = AT.COL
    local p = {}
    local lbl = band:CreateFontString(nil, "OVERLAY")
    lbl:SetFont(AT.FONT, 11, "")
    lbl:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    lbl:SetText(Tr("Preview as"))
    lbl:Hide()
    local function Items()
        local r = ctx()
        local out = {}
        for _, it in ipairs((r and ForPower(r)) and Powers(r) or {}) do
            out[#out + 1] = { value = it.value, text = it.text }
        end
        return out
    end
    local dd = AT.MakeDropdown(owner, band, nil, Items, PreviewPower, function(v)
        local C, r = CRm(), ctx()
        if not (C and r) then return end
        C.previewPower, RSO.pvId = v, r.id
        if NS.Bars.PreviewRepaint then NS.Bars.PreviewRepaint() end
        Relay()
    end)
    AT.Tooltip(dd, "Preview as", "The power the preview and the list show. A trigger for another power is dimmed.")
    dd:Hide()
    p.label, p.dd = lbl, dd
    function p:Shown()
        local r = ctx()
        return RSO.Open() and ForPower(r) and #Powers(r) > 0
    end
    function p:Lay(x, y, room)
        local on = self:Shown() == true
        dd:SetShown(on)
        lbl:Hide()
        if not on then return nil end
        dd.Refresh()
        dd:SetWidth(math.max(92, dd:GetWidth() or 0))
        local dx = x + math.ceil(StrW(lbl)) + 5
        if room and dx + (dd:GetWidth() or 92) > room then
            dx = x
        else
            lbl:ClearAllPoints()
            lbl:SetPoint("LEFT", band, "TOPLEFT", x, y)
            lbl:Show()
        end
        dd:ClearAllPoints()
        dd:SetPoint("LEFT", band, "TOPLEFT", dx, y)
        return dx + (dd:GetWidth() or 92)
    end
    RSO.previewAs = p
    return p
end

-- The open trigger's effect pages: Fill color, Text color, Cost mark and Glow,
-- and Normal's own two. One set of rows, each shown on its effect's tab.
-- vis: the block's own gate. owner: the window the dropdown lists open on.
function Options.ResStateRows(pg, ctx, vis, owner)
    local AT = NS.AT
    local COL = AT.COL
    local Store = NS.Store
    local BX = Options.BarEffects
    local ET = Options.EditorTabs
    local function Rec()
        local r = ctx()
        return (r and r.barKind == "resource" and not r._adMulti and CRm()) and r or nil
    end
    local function Key()
        local ui = Options.ui
        return ui and ui.barSec and ui.barSec.Effects
    end
    -- the open row and its place
    local function Sel()
        local r = Rec()
        if not r then return nil end
        return RSO.RowOf(r, Key())
    end
    local function Edit(fn)
        local r = Rec()
        local _, i = Sel()
        if r and i and i > 0 then Keep(r, function() fn(CRm(), r, i) end) end
        AT.LayoutPage(pg)
    end
    local function Indexing()
        local S = Options.Search
        return S ~= nil and S.indexing == true
    end
    -- the open trigger (Normal when own) is on effect fx's tab; the search
    -- walks every one
    local function On(fx, own)
        return function()
            local r = Rec()
            if not (r and vis()) then return false end
            if Indexing() then return true end
            local at = RSO.At(Key())
            if at == nil or (at == 0) ~= (own == true) then return false end
            return BX.FxOpen(r, Key()) == fx
        end
    end
    -- Found by the search under its own name. A hit opens the first trigger
    -- that has the effect; with none, the tabs' row flashes: + Add effect is there.
    local function Stamp(row, field, label, gate, fx, own)
        row._adMeta = { family = "bar", section = "rescolors", field = field, def = { label = label }, baseVis = gate,
            reveal = function()
                local r = Rec()
                if not r then return end
                local secs = Options.ui.barSec
                local key = own and RSO.NORMAL or nil
                if not own then
                    local list = List(r)
                    local _, at = Sel()
                    if at and at > 0 and HasFx(r, at, fx) then key = Key() end
                    for i = 1, #list do
                        if not key and HasFx(r, i, fx) then key = RSO.Key(i) end
                    end
                end
                BX.picking = false
                if key then
                    secs.Effects = key
                    RSO.sel[r.id] = RSO.At(key)
                    RSO.PickFx(r, key, fx)
                    return
                end
                if #List(r) == 0 then BX.picking = true return end
                if RSO.At(Key()) == 0 then secs.Effects = RSO.Key(1) end
                C_Timer.After(0, function()
                    if BX.fxRow and BX.fxRow:IsVisible() then Options.Search.Flash(BX.fxRow) end
                end)
            end }
    end
    -- a pause point between rows: the window builds in slices
    local function Pause() if Options.BuildYield then Options.BuildYield() end end

    -- a colour of the open row. keep: unset shows "keep" (the bar's own stays);
    -- from: the colour a first pick starts at
    local function Swatch(label, key, gate, tip, keep, from)
        Pause()
        local row = AT.AddRow(pg, AT.LAY.rowH, gate)
        local lbl = AT.RowLabel(row, label)
        local sw = AT.MakeSwatch(row, 40, 16)
        sw:SetPoint("LEFT", row._ctrlX, 0)
        local none = sw:CreateFontString(nil, "OVERLAY")
        none:SetFont(AT.FONT, 9, "")
        none:SetPoint("CENTER", 0, 0)
        none:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
        none:SetText(keep and Tr("keep") or "")
        sw:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        sw:SetScript("OnClick", function(_, btn)
            local g = Sel()
            if not g then return end
            AT.CloseDropdown()
            local function set(v) Edit(function(C, r, i) C.SetRow(r, i, key, v) end) end
            if btn == "RightButton" then set(false) return end
            PickColor(g[key], true, set, from and g[from] or nil)
        end)
        AT.Tooltip(sw, label, tip)
        row._sync = function()
            local g = Sel()
            local c = g and g[key]
            local has = type(c) == "table"
            if has then sw:SetColor(c, c[4] or 1) end
            sw.tex:SetShown(has)
            none:SetShown(not has)
            -- a longer word for "keep" widens its box
            sw:SetWidth((keep and not has) and math.max(40, math.ceil(none:GetStringWidth()) + 10) or 40)
        end
        row._colLabel, row._colCtrl = lbl, sw
        return row
    end

    -- Fill color
    local fillOn = On("fill")
    local fillRow = Swatch("Color", "fill", fillOn,
        "Click to pick the fill color while it holds. Right-click takes it off this trigger.")
    Stamp(fillRow, "resStateFill", "Fill color", fillOn, "fill")
    local endOn = function()
        local r = Rec()
        return fillOn() and (Indexing() or CRm().EndsOK(r))
    end
    local endRow = Swatch("Gradient end color", "grad", endOn,
        "Click to pick the gradient's end color while it holds. Right-click to keep the bar's own.", true, "fill")
    Stamp(endRow, "resStateEnd", "Gradient end color", endOn, "fill")

    -- Text color
    local textOn = On("text")
    local textRow = Swatch("Color", "text", textOn,
        "Click to pick the text color while it holds. Right-click takes it off this trigger.")
    Stamp(textRow, "resStateText", "Text color", textOn, "text")

    -- Cost mark
    Pause()
    local markOn = On("mark")
    local markRow = AT.RowDesc(pg, "Icon, size and side: Appearance > Ticks.", 24, markOn)
    AT.Tooltip(markRow, "Cost mark", "A mark where each spell's cost is met. It shows with Tick marks on (Appearance > Ticks).")
    Stamp(markRow, "resStateMark", "Cost mark", markOn, "mark")

    -- Glow: its style, colour and gate, then the tuning in a fold
    local glowOn = On("glow")
    local function GlowGet(key, dflt)
        local g = Sel()
        local v = g and type(g.glow) == "table" and g.glow[key]
        if v == nil then
            local f = NS.Schema.RES_GLOW_KEYS[key]
            v = f and NS.Schema.bar.glows.fields[f].d
        end
        if v == nil then v = dflt end
        return v
    end
    local function GlowSet(key, v) Edit(function(C, r, i) C.SetGlow(r, i, key, v) end) end
    local function Style()
        local g = Sel()
        return (g and type(g.glow) == "table" and g.glow.style) or "pixel"
    end
    Pause()
    local styleRow = AT.RowDropdown(pg, owner, "Style", Style,
        function(v) if v ~= Style() then GlowSet("style", v) end end,
        function() return RSO.GLOWS end, glowOn)
    Stamp(styleRow, "resStateGlow", "Glow", glowOn, "glow")
    Pause()
    local gcol = AT.RowColor(pg, "Color",
        function()
            local g = Sel()
            return g and GlowColor(g) or NS.Schema.bar.glows.fields.barGlowColor.d
        end,
        function(c) GlowSet("color", { c[1], c[2], c[3], c[4] or 1 }) end,
        glowOn, { alpha = true })
    Stamp(gcol, "resStateGlowColor", "Glow color", glowOn, "glow")
    Pause()
    AT.RowToggle(pg, "Glow only in combat",
        function() return GlowGet("combat", false) == true end,
        function(v) GlowSet("combat", v) end,
        glowOn, "The glow waits for combat; out of combat the bar shows without it.")
    Pause()
    local fold = ET and ET.NewFold(pg, "resStateGlow", "glow", ctx)
    local function Tuning(label, key, lo, hi, step, fmt, when)
        Pause()
        local gate = function()
            return glowOn() and (when == nil or Indexing() or when == Style())
        end
        local rowVis = fold and fold:Add(glowOn, gate, function()
            local g = Sel()
            return g ~= nil and type(g.glow) == "table" and g.glow[key] ~= nil
        end) or gate
        AT.RowSlider(pg, label, function() return GlowGet(key, lo) end,
            function(v) GlowSet(key, v) end, lo, hi, step, fmt or false, rowVis)
    end
    local gf = NS.Schema.bar.glows.fields
    Tuning("Speed", "speed", gf.barGlowSpeed.min, gf.barGlowSpeed.max, 0.05, "%.2f")
    Tuning("Lines", "lines", gf.barGlowLines.min, gf.barGlowLines.max, 1, nil, "pixel")
    Tuning("Thickness", "th", gf.barGlowThickness.min, gf.barGlowThickness.max, 1, nil, "pixel")
    Tuning("Line length (0 = auto)", "len", gf.barGlowLength.min, gf.barGlowLength.max, 1, nil, "pixel")
    Tuning("Particles", "parts", gf.barGlowParticles.min, gf.barGlowParticles.max, 1, nil, "autocast")
    Tuning("Size", "scale", gf.barGlowScale.min, gf.barGlowScale.max, 0.05, "%.2f", "autocast")
    Tuning("Intensity", "intensity", gf.barGlowIntensity.min, gf.barGlowIntensity.max, 0.05, "%.2f")
    Tuning("X offset", "xo", gf.barGlowXOffset.min, gf.barGlowXOffset.max, 1)
    Tuning("Y offset", "yo", gf.barGlowYOffset.min, gf.barGlowYOffset.max, 1)

    -- Normal: the bar's own fill, set with its other colours, and what its
    -- texts wear
    Pause()
    local own = AT.AddRow(pg, AT.LAY.rowH, On("fill", true))
    do
        local lbl = AT.RowLabel(own, "Color")
        local sw = AT.MakeSwatch(own, 40, 16)
        sw:SetPoint("LEFT", own._ctrlX, 0)
        local where = own:CreateFontString(nil, "OVERLAY")
        where:SetFont(AT.FONT, 11, "")
        where:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
        where:SetPoint("LEFT", sw, "RIGHT", 10, 0)
        where:SetText(Tr("set on Appearance > Fill & Colors"))
        sw:SetScript("OnClick", function()
            local ui = Options.ui
            AT.CloseDropdown()
            ui.barTab, ui.barSec.Appearance = "Appearance", "Fill & Colors"
            AT.LayoutPage(pg)
            if NS.Bars.PreviewRepaint then NS.Bars.PreviewRepaint() end
        end)
        AT.Tooltip(sw, "Fill color", "Click to go to it.")
        own._colLabel, own._colCtrl = lbl, sw
        own._sync = function()
            local r = Rec()
            if not r then return end
            local c = OwnFill(r)
            sw:SetColor(c, c[4])
            -- the words wrap where the pane is too narrow for them, the row as tall
            local room, _, _, _, x = AT.RowRoom(own), sw:GetPoint(1)
            room = (room or 0) - (tonumber(x) or 0) - 40 - 10 - 4
            where:SetWidth(0)
            local wrap = room > 40 and StrW(where) > room
            where:SetWordWrap(wrap)
            where:SetJustifyH("LEFT")
            if wrap then where:SetWidth(room) end
            local h = AT.LAY.rowH
            if wrap then h = math.max(h, math.ceil(where:GetStringHeight() or 0) + 8) end
            if own._h ~= h then
                own._h = h
                own:SetHeight(h)
            end
        end
        own._adSearch = function() return {} end
    end
    Pause()
    local followOn = On("text", true)
    local follow = AT.RowToggle(pg, "Texts take the bar's color",
        function()
            local r = Rec()
            return r ~= nil and Store.Resolve(r, "rescolors", "resTextFill") == true
        end,
        function(v)
            local r = Rec()
            if r then Store.SetOverride(r, "rescolors", "resTextFill", v and true or false) end
        end,
        followOn, "The resource texts wear the fill's color, the bar's own or a trigger's. A trigger's own text color wins.")
    Stamp(follow, "resTextFill", "Texts take the bar's color", followOn, "text", true)
    follow._adMeta.def = NS.Schema.bar.rescolors.fields.resTextFill

    -- the open trigger follows into the preview, which wears its look
    local function SyncPreview()
        local C = CRm()
        if not C then return end
        local r = Rec()
        local _, at = Sel()
        local want = (r and RSO.Open() and at and at > 0) and at or nil
        local wantId = want and r.id or nil
        if C.previewSel ~= want or C.previewSelId ~= wantId then
            C.previewSel, C.previewSelId = want, wantId
            if NS.Bars.PreviewRepaint then NS.Bars.PreviewRepaint() end
        end
    end
    -- the picked power belongs to the bar it was picked on, while its triggers show
    local function KeepPick()
        local C = CRm()
        if not (C and C.previewPower ~= nil) then return end
        local r = Rec()
        if not (r and RSO.pvId == r.id and RSO.Open() and ForPower(r)) then RSO.ClearPreview() end
    end
    RSO.after[pg] = function()
        KeepPick()
        SyncPreview()
        local p = RSO.previewAs
        if p and p.shown ~= p:Shown() then
            p.shown = p:Shown()
            if Options.PaintBarPreview then Options.PaintBarPreview() end
        end
    end

    -- the preview follows the triggers as they open and close
    local G = NS.Bars and NS.Bars.Glow
    if G and not RSO.wrapped then
        RSO.wrapped = true
        local was = G.PreviewOpen
        G.PreviewOpen = function()
            return (was ~= nil and was() == true) or RSO.Open()
        end
    end
    if hooksecurefunc and not RSO.hooked then
        RSO.hooked = true
        hooksecurefunc(AT, "LayoutPage", function(p)
            local after = RSO.after[p]
            if after then after() end
            if p ~= pg then return end
            local open = RSO.Open()
            if open ~= RSO.lastOpen then
                RSO.lastOpen = open
                if not open then RSO.ClearPreview() end
                if G and G.PreviewSync then G.PreviewSync() end
            end
        end)
    end
    -- the window shut or another editor: the picked power goes too
    if pg.HookScript then pg:HookScript("OnHide", function() RSO.ClearPreview() end) end
end
