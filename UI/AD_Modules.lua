-- AD_Modules: the Modules page (two shelves of tiles: in use, more modules) and
-- each module's own page under one header row with its one switch and its pin;
-- the module registry, the pins and the one-version "new" marks
-- (Options.NewBadge) live here. AD_Options owns the pane and its header: it
-- calls Fill as the window builds and Refresh whenever the pane shows. The
-- rail's side (Layouts / Modules, the module list) is UI\AD_ModulesNav.lua.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end
local AT = NS.AT
local COL = AT.COL
local Tr = AT.Tr
local Store = NS.Store

local MOD = { list = {}, byKey = {}, pages = {}, cards = {} }
Options.Modules = MOD

-- the status word while a module is on: the Import / Export page's ok green
MOD.ON = { 0.35, 0.85, 0.45 }

-- spec = { key, name, desc, isOn(), setOn(v), build(pg, spec), available(),
-- unavailable, switch, win }. Its icon is Textures\Modules\<key>. unavailable: the
-- tile's line while available() says no. switch: the setting key of the page's
-- first row, the header's switch. win: the window it opens (MOD.CanOpen). foreverOnly: a module retail has no use for never registers
-- there. The page reads the list once as the window builds, so a module
-- registers at load.
function MOD.Register(spec)
    if type(spec) ~= "table" or not spec.key or MOD.byKey[spec.key] then return end
    if spec.foreverOnly and NS.IsForever ~= true then return end
    MOD.list[#MOD.list + 1] = spec
    MOD.byKey[spec.key] = spec
end

function MOD.Available(m)
    return (not m.available) or m.available() == true
end

function MOD.Always() return true end

-- A module with a window of its own: win = { open(), ready(), slash = its SlashCmdList key, or word = the words to
-- type }. Open only while the module is on here and its window is loaded.
function MOD.CanOpen(m)
    local w = m and m.win
    return w ~= nil and MOD.State(m) == "on" and (not w.ready or w.ready() == true)
end

-- The words a player types for it, read off the running copy; nil while nothing answers them.
function MOD.Word(m)
    if not MOD.CanOpen(m) then return nil end
    local w = m.win
    local s = w.word or (w.slash and rawget(_G, "SLASH_" .. w.slash .. "1"))
    return type(s) == "string" and s or nil
end

-- An Open row's words beside its button: "or type /consumes".
function MOD.OpenWords(row, m)
    local fs = row:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 11, "")
    fs:SetPoint("LEFT", row.button, "RIGHT", 10, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    local sync = row._sync
    row._sync = function(...)
        if sync then sync(...) end
        local word = MOD.Word(m)
        local c = COL.arc
        fs:SetText(word and AT.Tr("or type %s"):format(("|cff%02x%02x%02x%s|r"):format(
            math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5), word)) or "")
    end
    row.openWords = fs
end

-- Every command that works now, for the minimap button: { { name, word }, ... }, this addon's own first.
function MOD.Commands()
    local out = { { "Arc Auras", NS.IsForever and "/arcui" or "/arcui2" } }
    for _, m in ipairs(MOD.list) do
        local word = MOD.Word(m)
        if word then out[#out + 1] = { AT.Tr(m.name), word } end
    end
    return out
end

-- The one-version marks

-- The version a mark lasts: the base version, so a hotfix (1.6.0.a) keeps its
-- release's marks, as What's New does.
function MOD.Version()
    local CL = NS.Changelog
    local v = CL and CL.BaseVersion and CL.BaseVersion()
    if type(v) == "string" and v ~= "" and v ~= "?" then return v end
    v = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")
    if type(v) == "string" and v ~= "" then return (v:gsub("%.%a+$", "")) end
end

-- The mark's text while it is up: from the version the player first sees it in
-- (Store.UI().newSeen[key]) until they open what it marks (Options.ClearNew) or
-- the addon updates, else nil. peek asks without marking it seen, for a hint
-- about marks nobody has drawn yet.
function Options.NewBadge(key, peek)
    local ver = MOD.Version()
    local u = Store.UI()
    if not (key and ver and u) then return nil end
    if u.newCleared and u.newCleared[key] then return nil end
    local seen = u.newSeen and u.newSeen[key]
    if seen == nil then
        if not peek then
            u.newSeen = u.newSeen or {}
            u.newSeen[key] = ver
        end
        return "NEW"
    end
    if seen == ver then return "NEW" end
    return nil
end

-- AT.TabRow's badges from { [tab name] = key }: the tabs whose mark is up, or nil.
function Options.NewBadges(map, peek)
    local out
    for name, key in pairs(map or {}) do
        local b = Options.NewBadge(key, peek)
        if b then
            out = out or {}
            out[name] = b
        end
    end
    return out
end

-- Opening what a mark marks takes it down for good: a tab, a sub-tab, a
-- module's page. The version it was first seen in stays on record.
function Options.ClearNew(key)
    local u = Store.UI()
    if not (key and u) then return end
    u.newCleared = u.newCleared or {}
    if u.newCleared[key] then return end
    u.newCleared[key] = true
    local ver = MOD.Version()
    if ver then
        u.newSeen = u.newSeen or {}
        u.newSeen[key] = u.newSeen[key] or ver
    end
end

function MOD.NewKey(m) return "module:" .. m.key end

-- A card whose mark is up and that the Modules page has not shown yet: the
-- rail's Modules row shows a dot until the page opens.
function MOD.AnyNew()
    local u = Store.UI()
    for _, m in ipairs(MOD.list) do
        local key = MOD.NewKey(m)
        if Options.NewBadge(key, true) and not (u and u.newSeen and u.newSeen[key]) then return true end
    end
    return false
end

-- The rail's dot

function MOD.Round(row, tex)
    local mask = row.CreateMaskTexture and row:CreateMaskTexture()
    if not mask then return end
    mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(tex)
    tex:AddMaskTexture(mask)
end

-- A round cyan dot at the row's right with a soft ring behind it, while a
-- module card still wears its mark.
function MOD.PaintRailDot(row)
    if not row then return end
    -- kept, so the page can take the dot down the moment it opens
    MOD.railRow = row
    if not row._adDot then
        local dot = row:CreateTexture(nil, "OVERLAY")
        dot:SetSize(6, 6)
        dot:SetPoint("RIGHT", -10, 0)
        dot:SetColorTexture(COL.arc[1], COL.arc[2], COL.arc[3], 1)
        local halo = row:CreateTexture(nil, "ARTWORK")
        halo:SetSize(12, 12)
        halo:SetPoint("CENTER", dot, "CENTER", 0, 0)
        halo:SetColorTexture(COL.arc[1], COL.arc[2], COL.arc[3], 0.18)
        MOD.Round(row, dot)
        MOD.Round(row, halo)
        row._adDot, row._adHalo = dot, halo
        AT.Tooltip(row, "Modules", function()
            if MOD.AnyNew() then return "Something here is new in this version." end
        end)
    end
    local on = MOD.AnyNew()
    row._adDot:SetShown(on)
    row._adHalo:SetShown(on)
end

-- Icons, groups, pins and the modules that are also addons of their own

MOD.ICON_DIR = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Modules\\"
MOD.PIN_TEX = MOD.ICON_DIR .. "pin"
MOD.GLOW_TEX = MOD.ICON_DIR .. "glow"
MOD.OPEN_TEX = MOD.ICON_DIR .. "open"

-- Modules that also come as an addon of their own: its title, the folders it
-- loads as (an older name too), its CurseForge project, and how it opens its
-- own options (a global function, or its slash command and words).
MOD.ALONE = {
    kickAssist = { title = "Kick Assist", folders = { "KickAssist", "SetMyKick" }, project = 1582317,
        slash = "KICKASSIST", msg = "options", tabs = true },
    pings = { title = "Arc Pings", folders = { "ArcPings", "ArcPingFeed" }, project = 1648853,
        fn = "ArcPings_ToggleOptions", tabs = true },
    lfgFilter = { title = "Arc LFG Filter", folders = { "ArcLFGFilter" }, project = 1706273,
        slash = "ARCLFG", msg = "" },
    itemFinds = { title = "Forever Item Finder", folders = { "ForeverItemFinder" }, project = 1773037,
        slash = "FOREVERITEMFINDER", msg = "options" },
}

MOD.GOLD = { 0.878, 0.722, 0.353 }
MOD.GOLD_EDGE = { 0.353, 0.290, 0.133 }
MOD.GOLD_HEAD = { 0.165, 0.141, 0.078 }
MOD.PIN_EDGE = { 0.949, 0.757, 0.306 }
MOD.PIN_FILL = { 0.227, 0.188, 0.078 }
MOD.PIN_INK = { 1, 0.847, 0.4 }
MOD.ON_EDGE = { 0.176, 0.353, 0.227 }
MOD.ON_FILL = { 0.075, 0.149, 0.102 }

function MOD.Icon(m) return MOD.ICON_DIR .. m.key end

-- Its own addon is loaded on this character.
function MOD.AloneLoaded(m)
    local a, A = MOD.ALONE[m.key], C_AddOns
    if not (a and A and A.IsAddOnLoaded) then return false end
    for _, f in ipairs(a.folders) do
        if A.IsAddOnLoaded(f) then return true end
    end
    return false
end

-- The first of its own addon's folders installed on this computer, or nil.
function MOD.AloneFolder(m)
    local a, A = MOD.ALONE[m.key], C_AddOns
    if not (a and A and A.DoesAddOnExist) then return nil end
    for _, f in ipairs(a.folders) do
        if A.DoesAddOnExist(f) then return f end
    end
end

function MOD.CharName()
    return UnitName and UnitName("player") or nil
end

-- A folder set to load for this character.
function MOD.FolderOn(folder)
    local A = C_AddOns
    if not (folder and A and A.GetAddOnEnableState) then return false end
    local s = A.GetAddOnEnableState(folder, MOD.CharName())
    return type(s) == "number" and s > 0
end

-- The opener of its own addon's options, while that addon runs here.
function MOD.AloneOpener(m)
    local a = MOD.ALONE[m.key]
    if not (a and MOD.AloneLoaded(m)) then return nil end
    if a.fn and type(_G[a.fn]) == "function" then return _G[a.fn] end
    local cmds = _G.SlashCmdList
    local f = a.slash and cmds and cmds[a.slash]
    if type(f) == "function" then return function() f(a.msg or "") end end
end

function MOD.OpenAlone(m)
    AT.CloseDropdown()
    local f = MOD.AloneOpener(m)
    if f then f() end
end

-- In use: on here, or running as its own addon.
function MOD.InUse(m)
    if MOD.AloneLoaded(m) then return true end
    return MOD.Available(m) and m.isOn() == true
end

-- What a module is here: "own" (its own addon runs), "on", "off", or "na"
-- (it cannot work here).
function MOD.State(m)
    if MOD.AloneLoaded(m) then return "own" end
    if not MOD.Available(m) then return "na" end
    return m.isOn() and "on" or "off"
end

-- The word for a module's state, and its color.
function MOD.Tag(m)
    local st = MOD.State(m)
    if st == "own" then return "Runs as its own addon", MOD.GOLD end
    if st == "na" then
        local why = Tr(m.unavailable or "Not available")
        return (why:gsub("%.$", "")), COL.faint
    end
    if st == "on" then return "Enabled", MOD.ON end
    return "Disabled", COL.faint
end

-- The pinned keys that name a registered module, in the order pinned.
function MOD.Pins()
    local u = Store.UI()
    local out = {}
    for _, k in ipairs((u and u.modulePins) or {}) do
        if MOD.byKey[k] then out[#out + 1] = k end
    end
    return out
end

function MOD.IsPinned(key)
    local u = Store.UI()
    for _, k in ipairs((u and u.modulePins) or {}) do
        if k == key then return true end
    end
    return false
end

-- A pin puts the module on the rail's Layouts side and in the game's addon menu.
function MOD.SetPinned(key, on)
    local u = Store.UI()
    if not (u and MOD.byKey[key]) then return end
    local list = u.modulePins or {}
    for i = #list, 1, -1 do
        if list[i] == key then table.remove(list, i) end
    end
    if on then list[#list + 1] = key end
    u.modulePins = (#list > 0) and list or nil
    if MOD.Nav then MOD.Nav.SyncMenu() end
    PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
                 or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF, "Master")
    Options.RefreshAll()
end

-- A square pin button; lit, it wears a soft yellow glow.
function MOD.MakePin(parent, size)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(size, size)
    AT.Skin(b, COL.well, COL.line2)
    b.glow = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    b.glow:SetTexture(MOD.GLOW_TEX)
    b.glow:SetPoint("CENTER", 0, 0)
    b.glow:SetSize(size * 2, size * 2)
    b.glow:SetVertexColor(MOD.PIN_EDGE[1], MOD.PIN_EDGE[2], MOD.PIN_EDGE[3], 0.65)
    b.glow:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(MOD.PIN_TEX)
    local s = math.floor(size * 0.5 + 0.5)
    b.icon:SetSize(s, s)
    b.icon:SetPoint("CENTER", 0, 0)
    b:SetScript("OnEnter", function(s2) s2._hot = true MOD.PaintPin(s2) end)
    b:SetScript("OnLeave", function(s2) s2._hot = nil MOD.PaintPin(s2) end)
    b:SetScript("OnClick", function(s2)
        AT.CloseDropdown()
        if s2._key then MOD.SetPinned(s2._key, not MOD.IsPinned(s2._key)) end
    end)
    AT.Tooltip(b, "Pin", function()
        if not b._key then return nil end
        if MOD.IsPinned(b._key) then return Tr("Unpin %s"):format(Tr(b._name)) end
        return Tr("Pin %s to the sidebar and the game's addon menu"):format(Tr(b._name))
    end)
    return b
end

function MOD.PaintPin(b)
    local pinned = b._key and MOD.IsPinned(b._key)
    local fill, edge, ink = COL.well, COL.line2, COL.faint
    if pinned then
        fill, edge, ink = MOD.PIN_FILL, MOD.PIN_EDGE, MOD.PIN_INK
    elseif b._hot then
        fill, edge, ink = COL.btnHover, COL.focus, COL.ink
    end
    b:SetBackdropColor(fill[1], fill[2], fill[3], 1)
    b:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
    b.icon:SetVertexColor(ink[1], ink[2], ink[3], 1)
    if b.fs then b.fs:SetTextColor(ink[1], ink[2], ink[3]) end
    b.glow:SetShown(pinned and true or false)
end

-- Points a pin at its module.
function MOD.WirePin(b, m)
    b._key, b._name = m.key, m.name
end

-- A small square button that opens the module's own window.
function MOD.MakeOpen(parent, size)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(size, size)
    AT.Skin(b, COL.btn, COL.steel)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(MOD.OPEN_TEX)
    local s = math.floor(size * 0.5 + 0.5)
    b.icon:SetSize(s, s)
    b.icon:SetPoint("CENTER", 0, 0)
    local function paint()
        local fill, ink = b._hot and COL.btnHover or COL.btn, b._hot and COL.ink or COL.arc
        b:SetBackdropColor(fill[1], fill[2], fill[3], 1)
        b.icon:SetVertexColor(ink[1], ink[2], ink[3], 1)
    end
    b:SetScript("OnEnter", function() b._hot = true paint() end)
    b:SetScript("OnLeave", function() b._hot = nil paint() end)
    b:SetScript("OnHide", function() b._hot = nil paint() end)
    b:SetScript("OnClick", function()
        AT.CloseDropdown()
        local m = MOD.byKey[b._key]
        if MOD.CanOpen(m) then m.win.open() end
    end)
    AT.Tooltip(b, function() return b._name end, function()
        return b._key and "Opens its window" or nil
    end)
    paint()
    return b
end

-- The shelves (the landing view)

MOD.TILE_H, MOD.GAP, MOD.TILE_MIN = 150, 12, 170
-- the icon and the name beside it: a 44 icon leaves a four-wide shelf's names
-- room for "Action Bars" on one line
MOD.TILE_ICON, MOD.TILE_NAME_X = 44, 68

-- The switch the page's header and a tile's Remove / + Add share.
function MOD.SetUse(m, v)
    AT.CloseDropdown()
    if not MOD.Available(m) then return end
    m.setOn(v)
    -- a switch flipped is the module seen to: its mark goes
    Options.ClearNew(MOD.NewKey(m))
    PlaySound(v and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
                 or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF, "Master")
end

function MOD.Flip(t)
    local m = t._mod
    MOD.SetUse(m, not m.isOn())
    Options.RefreshAll()
end

-- An accent-worded button of the shelf: Settings (cyan, raised) or + Add
-- (green, on the well).
function MOD.WordButton(parent, label, w, ink, edge, fill)
    local b = AT.MakeSmallButton(parent, label, w)
    local function paint(hot)
        local f = hot and COL.btnHover or fill or COL.btn
        local e = hot and COL.focus or edge
        b:SetBackdropColor(f[1], f[2], f[3], 1)
        b:SetBackdropBorderColor(e[1], e[2], e[3], 1)
        b.fs:SetTextColor(ink[1], ink[2], ink[3])
    end
    b:SetScript("OnEnter", function() paint(true) end)
    b:SetScript("OnLeave", function() paint(false) end)
    paint(false)
    return b
end

function MOD.MakeTile(parent, m)
    local t = CreateFrame("Button", nil, parent, "BackdropTemplate")
    t:SetHeight(MOD.TILE_H)
    t._mod = m
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(MOD.TILE_ICON, MOD.TILE_ICON)
    t.icon:SetPoint("TOPLEFT", 14, -14)
    t.icon:SetTexture(MOD.Icon(m))
    t.name = t:CreateFontString(nil, "OVERLAY")
    t.name:SetFont(AT.FONT, 13, "")
    t.name:SetPoint("TOPLEFT", MOD.TILE_NAME_X, -16)
    t.name:SetJustifyH("LEFT")
    -- a name never truncates: it wraps to a second line beside the icon
    t.name:SetWordWrap(true)
    if t.name.SetMaxLines then t.name:SetMaxLines(2) end
    t.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    t.name:SetText(Tr(m.name))
    -- the search reads a tile by its name
    t._colLabel = t.name
    t.new = AT.NewChip(t)
    t.new:SetPoint("LEFT", t.name, "RIGHT", 6, 0)
    -- the state: a dot and its word, in the state's color
    t.dot = t:CreateTexture(nil, "ARTWORK")
    t.dot:SetSize(6, 6)
    t.dot:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -9)
    MOD.Round(t, t.dot)
    t.sub = t:CreateFontString(nil, "OVERLAY")
    t.sub:SetFont(AT.FONT, 10, "")
    t.sub:SetPoint("LEFT", t.dot, "RIGHT", 6, 0)
    t.sub:SetPoint("RIGHT", -10, 0)
    t.sub:SetJustifyH("LEFT")
    t.sub:SetWordWrap(false)
    t.desc = t:CreateFontString(nil, "OVERLAY")
    t.desc:SetFont(AT.FONT, 10, "")
    t.desc:SetPoint("TOPLEFT", 14, -70)
    t.desc:SetPoint("TOPRIGHT", -14, -70)
    t.desc:SetHeight(40)
    t.desc:SetJustifyH("LEFT")
    t.desc:SetJustifyV("TOP")
    t.desc:SetWordWrap(true)
    if t.desc.SetMaxLines then t.desc:SetMaxLines(3) end
    t.desc:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    t.desc:SetText(Tr(m.desc or ""))
    local function open()
        AT.CloseDropdown()
        Options.Select("modules", m.key)
    end
    t:SetScript("OnClick", open)
    t:SetScript("OnEnter", function(s) s._hot = true MOD.PaintTile(s) end)
    t:SetScript("OnLeave", function(s) s._hot = nil MOD.PaintTile(s) end)
    -- forward on the right, Remove on the left
    t.set = MOD.WordButton(t, "Settings", 70, COL.arc, COL.steel)
    t.set:SetPoint("BOTTOMRIGHT", -14, 10)
    t.set:SetScript("OnClick", open)
    t.remove = AT.MakeDangerButton(t, "Remove", 70)
    t.remove:SetPoint("BOTTOMLEFT", 14, 10)
    t.remove:SetScript("OnClick", function() MOD.Flip(t) end)
    AT.Tooltip(t.remove, "Remove", "Turns this module off. Its settings stay for when you add it again.")
    -- a module running as its own addon: that addon's own options
    t.open = MOD.WordButton(t, "Addon options", 70, MOD.GOLD, MOD.GOLD_EDGE)
    t.open:SetPoint("BOTTOMRIGHT", -14, 10)
    t.open:SetScript("OnClick", function() MOD.OpenAlone(m) end)
    t.add = AT.MakeGoButton(t, "+ Add", 70)
    t.add:SetPoint("BOTTOMRIGHT", -14, 10)
    t.add:SetScript("OnClick", function()
        MOD.SetUse(m, true)
        Options.Select("modules", m.key)
    end)
    t.why = t:CreateFontString(nil, "OVERLAY")
    t.why:SetFont(AT.FONT, 10, "")
    t.why:SetPoint("BOTTOMLEFT", 14, 16)
    t.why:SetPoint("RIGHT", -14, 0)
    t.why:SetJustifyH("LEFT")
    t.why:SetWordWrap(false)
    t.pin = MOD.MakePin(t, 22)
    t.pin:SetPoint("TOPRIGHT", -8, -8)
    MOD.WirePin(t.pin, m)
    return t
end

-- seen: the shelves are on screen, so a mark drawn now counts as seen.
function MOD.PaintTile(t, seen)
    local m = t._mod
    local avail, own = MOD.Available(m), MOD.AloneLoaded(m)
    local used = MOD.InUse(m)
    t._used = used
    -- a pinned module keeps its pin while off, so it can be unpinned
    local pinOn = used or MOD.IsPinned(m.key)
    -- enabled tiles wear a green edge, its own addon's a gold one; the rest sit
    -- back, their icon grey
    local fill, edge, ink = COL.well, COL.line, COL.dim
    if own then fill, edge, ink = COL.panel, MOD.GOLD_EDGE, COL.ink
    elseif used then fill, edge, ink = COL.panel, MOD.ON_EDGE, COL.ink end
    if t._hot then edge = COL.focus end
    AT.Skin(t, fill, edge)
    t.icon:SetAlpha(used and 1 or 0.55)
    if t.icon.SetDesaturated then t.icon:SetDesaturated(not used) end
    t.name:SetTextColor(ink[1], ink[2], ink[3])
    local tag, tc = MOD.Tag(m)
    -- the reason itself is the line over the buttons
    if not (avail or own) then tag = "Unavailable" end
    t.sub:SetText(Tr(tag))
    t.sub:SetTextColor(tc[1], tc[2], tc[3])
    t.dot:SetColorTexture(tc[1], tc[2], tc[3], 1)
    if seen ~= nil then
        local badge = Options.NewBadge(MOD.NewKey(m), not seen)
        if badge then t.new:SetText(badge) end
        t.new:SetShown(badge ~= nil)
    end
    t._pinOn = pinOn
    MOD.FitTileName(t)
    t.set:SetShown(used)
    t.remove:SetShown(used and not own)
    local opens = own and MOD.AloneOpener(m) ~= nil
    t.open:SetShown(opens)
    -- its own addon's options take the right corner, Settings steps left of it
    t.set:ClearAllPoints()
    if opens then t.set:SetPoint("RIGHT", t.open, "LEFT", -8, 0)
    else t.set:SetPoint("BOTTOMRIGHT", -14, 10) end
    t.add:SetShown((not used) and avail)
    t.why:SetShown((not used) and not avail)
    t.why:SetText(Tr((not avail and m.unavailable) or ""))
    t.why:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    t.pin:SetShown(pinOn)
    if pinOn then MOD.PaintPin(t.pin) end
end

-- The two shelves' columns: up to four tiles to a line, at least TILE_MIN wide.
-- A row sits 12 inside the page and the tiles start on the label margin, so a
-- page w wide gives them w - 44.
-- The name's room beside the pin and the NEW mark, from the tile's width.
function MOD.FitTileName(t)
    t.name:SetWidth(math.max(40, (t:GetWidth() or 0) - MOD.TILE_NAME_X - (t._pinOn and 38 or 14)
        - (t.new:IsShown() and (6 + (t.new:GetWidth() or 0)) or 0)))
end

-- The width a painted tile needs so nothing on it spills or is cut: its shown
-- buttons in one line 14 from each edge, its unavailable line, its state line.
-- Whole units, from the words as drawn, so every language gets its own.
MOD.TILE_BTN_GAP = 8
function MOD.TileNeed(t)
    local function TW(fs)
        local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
        return math.ceil(w)
    end
    local btns, n = 0, 0
    for _, b in ipairs({ t.remove, t.set, t.open, t.add }) do
        if b:IsShown() then
            btns, n = btns + math.ceil(b:GetWidth() or 0), n + 1
        end
    end
    local need = 14 + btns + math.max(0, n - 1) * MOD.TILE_BTN_GAP + 14
    if t.why:IsShown() then need = math.max(need, 14 + TW(t.why) + 14) end
    -- the state line: the dot 6, 6 to its word, 10 to the edge
    return math.max(need, MOD.TILE_NAME_X + 6 + 6 + TW(t.sub) + 10)
end

-- need: the widest tile's need; columns drop before a tile would spill.
function MOD.Cols(usable, need)
    local w = math.max(MOD.TILE_MIN, need or 0)
    local cols = math.floor((usable + MOD.GAP) / (w + MOD.GAP))
    if cols < 1 then cols = 1 elseif cols > 4 then cols = 4 end
    return cols
end

function MOD.Shelves(row, pageW, seen)
    if pageW < 60 then row._pg._sizeUnresolved = true return end
    local usable = math.floor(pageW - 44)
    -- paint first, so the columns come from what every tile really shows
    local need = MOD.TILE_MIN
    for _, t in ipairs(row._tiles) do
        MOD.PaintTile(t, seen)
        need = math.max(need, MOD.TileNeed(t))
    end
    local cols = MOD.Cols(usable, need)
    local cw = math.floor((usable - (cols - 1) * MOD.GAP) / cols)
    local used, more = {}, {}
    for _, t in ipairs(row._tiles) do
        t:SetWidth(cw)
        MOD.FitTileName(t)
        if t._used then used[#used + 1] = t else more[#more + 1] = t end
    end
    local y = 4
    local function shelf(cap, note, noteText, list, empty, emptyText)
        cap:ClearAllPoints()
        cap:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -y - 8)
        note:SetText(noteText)
        y = y + 30
        empty:SetShown(#list == 0)
        if #list == 0 then
            empty:ClearAllPoints()
            empty:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -y)
            empty:SetWidth(usable)
            empty.fs:SetText(Tr(emptyText))
            y = y + 60
            return
        end
        for i, t in ipairs(list) do
            local col, r = (i - 1) % cols, math.floor((i - 1) / cols)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", row, "TOPLEFT", 10 + col * (cw + MOD.GAP), -y - r * (MOD.TILE_H + MOD.GAP))
        end
        local n = math.ceil(#list / cols)
        y = y + n * MOD.TILE_H + (n - 1) * MOD.GAP
    end
    row.cap1:SetText(Tr("ENABLED (%d)"):format(#used))
    row.cap2:SetText(Tr("DISABLED (%d)"):format(#more))
    shelf(row.cap1, row.note1, "", used, row.empty1, "Nothing enabled yet: add a module below.")
    y = y + 18
    shelf(row.cap2, row.note2, Tr("Add one to use it"), more, row.empty2, "Every module is enabled.")
    local want = y + 6
    if row._h ~= want then row._h = want row:SetHeight(want) end
    MOD.inUse, MOD.total = #used, #row._tiles
end

-- A shelf's caption and the quiet note beside it.
function MOD.Caption(row)
    local cap = row:CreateFontString(nil, "OVERLAY")
    cap:SetFont(AT.FONT, 10, "")
    cap:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    local note = row:CreateFontString(nil, "OVERLAY")
    note:SetFont(AT.FONT, 10, "")
    note:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    note:SetPoint("LEFT", cap, "RIGHT", 10, 0)
    return cap, note
end

function MOD.EmptyBox(row)
    local e = CreateFrame("Frame", nil, row, "BackdropTemplate")
    e:SetHeight(60)
    AT.Skin(e, COL.well, COL.line)
    e.fs = e:CreateFontString(nil, "OVERLAY")
    e.fs:SetFont(AT.FONT, 11, "")
    e.fs:SetPoint("LEFT", 14, 0)
    e.fs:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    e:Hide()
    return e
end

-- The pane

-- A module page's header row: a box over the pane's header bar, as wide as
-- what it holds, starting on the page's section edge and never past it
-- (AT.LayoutPage sets a section 6 in from the left and 6 plus the scroll
-- bar's extra in from the right). Pages start their first section 4 down, so
-- this puts it a section gap under the box.
MOD.BOX_TOP, MOD.BOX_H, MOD.BOX_INSET, MOD.PAD = 4, 32, 6, 10
MOD.PAGE_TOP = MOD.BOX_TOP + MOD.BOX_H + AT.LAY.gap - 4
-- the icon sits 10 either side of a one-unit divider after the back link
MOD.ICON_S, MOD.ICON_X = 20, 21
-- the switch and the pin: one pair, one height
MOD.PAIR_H, MOD.PAIR_GAP = 22, 6
-- between the name and the pair
MOD.NAME_GAP = 16

-- "< Modules", the first part of a module page's header row.
function MOD.MakeBack(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(20)
    b:SetPoint("TOPLEFT", MOD.PAD, -(MOD.BOX_H - 20) / 2)
    b.chev = AT.MakeChevron(b)
    b.chev:SetDir("left")
    b.chev:SetPoint("LEFT", 0, 0)
    b.fs = b:CreateFontString(nil, "OVERLAY")
    b.fs:SetFont(AT.FONT, 12, "")
    b.fs:SetPoint("LEFT", b.chev, "RIGHT", 2, 0)
    b.fs:SetText(Tr("Modules"))
    local function paint(hot)
        local c = hot and COL.ink or COL.arc
        b.fs:SetTextColor(c[1], c[2], c[3])
        b.chev:SetColor(c)
    end
    paint(false)
    b:SetScript("OnEnter", function() paint(true) end)
    b:SetScript("OnLeave", function() paint(false) end)
    b:SetScript("OnClick", function()
        AT.CloseDropdown()
        Options.Select("modules")
    end)
    b:Hide()
    MOD.back = b
    return b
end

-- m: the module whose page shows, nil for the shelves. A page's row is the
-- box (MakeTop / PaintTop), so the bar's own title stays empty there.
function MOD.SetHeader(m)
    local h = MOD.header
    if not h then return end
    -- the chips shown are decided here, so a narrow landing's hidden chip
    -- never comes back on a page
    if h._fitHid then wipe(h._fitHid) end
    h.name:ClearAllPoints()
    h.name:SetPoint("LEFT", 4, 0)
    if m then
        h.name:SetText("")
        h.chip1:Hide()
    else
        h.name:SetText(Tr("Modules"))
        if MOD.total then
            h.chip1:Set(Tr("%d of %d enabled"):format(MOD.inUse or 0, MOD.total), COL.dim)
        else
            h.chip1:Hide()
        end
    end
    h._btns = nil
    h.chip2:Hide()
    Options.FitHeader(h)
end

-- A module page's header row, boxed: on the left "< Modules", a divider, the
-- module's icon and name (its line is their tooltip); on the right its one
-- switch (or why it has none here) and its pin as one pair. Every part is an
-- even height centred in the box, so each sits on whole units.
function MOD.MakeTop(h)
    local B, P = MOD.BOX_H, MOD.PAIR_H
    local top = {}
    local box = CreateFrame("Frame", nil, h, "BackdropTemplate")
    box:SetHeight(B)
    box:SetPoint("TOPLEFT", MOD.BOX_INSET, -MOD.BOX_TOP)
    AT.Skin(box, COL.well, COL.line)
    -- a pane resize moves the edge a long name is cut at
    h:HookScript("OnSizeChanged", function() MOD.FitTop() end)
    top.box = box
    local b = MOD.MakeBack(box)
    top.div = box:CreateTexture(nil, "ARTWORK")
    top.div:SetTexture(AT.WHITE)
    top.div:SetVertexColor(COL.line[1], COL.line[2], COL.line[3], 1)
    top.div:SetHeight(16)
    top.div:SetPoint("TOPLEFT", b, "TOPRIGHT", 10, -(20 - 16) / 2)
    -- anchored past the divider, not to it: a hairline is not a whole unit
    top.icon = box:CreateTexture(nil, "ARTWORK")
    top.icon:SetSize(MOD.ICON_S, MOD.ICON_S)
    top.icon:SetPoint("TOPLEFT", b, "TOPRIGHT", MOD.ICON_X, -(20 - MOD.ICON_S) / 2)
    top.name = box:CreateFontString(nil, "OVERLAY")
    top.name:SetFont(AT.FONT, 15, "")
    top.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    top.name:SetWordWrap(false)
    -- a whole-unit name box keeps its words where they were
    top.name:SetJustifyH("LEFT")
    top.name:SetPoint("LEFT", top.icon, "RIGHT", 8, 0)
    top.hit = CreateFrame("Frame", nil, box)
    top.hit:EnableMouse(true)
    top.hit:SetPoint("TOPLEFT", top.icon, "TOPLEFT", 0, 0)
    top.hit:SetPoint("BOTTOMRIGHT", top.name, "RIGHT", 0, -MOD.ICON_S / 2)
    AT.Tooltip(top.hit, function() return top._mod and top._mod.name end,
        function() return top._mod and top._mod.desc end)
    -- the pin closes the row at the box's padding; its glow stays in the box
    top.pin = MOD.MakePin(box, P)
    top.pin:SetPoint("TOPRIGHT", -MOD.PAD, -(B - P) / 2)
    top.pin.glow:SetSize(B - 2, B - 2)
    -- the switch: a box and its word, on a green or a quiet pill. It keeps the
    -- pin's spot beside it while the pin hides, so a click never moves it.
    local sw = CreateFrame("Button", nil, box, "BackdropTemplate")
    sw:SetHeight(P)
    sw:SetPoint("TOPRIGHT", top.pin, "TOPLEFT", -MOD.PAIR_GAP, 0)
    sw.box = AT.MakeCheckbox(sw)
    sw.box:SetPoint("LEFT", 8, 0)
    sw.box:EnableMouse(false)
    sw.fs = sw:CreateFontString(nil, "OVERLAY")
    sw.fs:SetFont(AT.FONT, 12, "")
    sw.fs:SetPoint("LEFT", sw.box, "RIGHT", 8, 0)
    sw:SetScript("OnClick", function()
        local m = top._mod
        if not m then return end
        MOD.SetUse(m, not m.isOn())
        Options.RefreshAll()
    end)
    sw:SetScript("OnEnter", function(s) s._hot = true MOD.PaintTop(top._mod) end)
    sw:SetScript("OnLeave", function(s) s._hot = nil MOD.PaintTop(top._mod) end)
    top.sw = sw
    top.tag = CreateFrame("Frame", nil, box, "BackdropTemplate")
    top.tag:SetHeight(P)
    top.tag:SetPoint("TOPRIGHT", top.pin, "TOPLEFT", -MOD.PAIR_GAP, 0)
    top.tag.fs = top.tag:CreateFontString(nil, "OVERLAY")
    top.tag.fs:SetFont(AT.FONT, 10, "")
    top.tag.fs:SetPoint("CENTER", 0, 0)
    MOD.top = top
    MOD.PaintTop(nil)
    return top
end

-- A font string's width for the words w, its own text kept.
function MOD.TextW(fs, w)
    local keep = fs:GetText()
    fs:SetText(w)
    local tw = fs:GetStringWidth() or 0
    fs:SetText(keep)
    return tw
end

function MOD.PaintTop(m)
    local top = MOD.top
    if not top then return end
    top._mod = m
    top.box:SetShown(m ~= nil)
    MOD.back:SetShown(m ~= nil)
    if not m then return end
    local box, b = top.box, MOD.back
    top.div:SetWidth(AT.Hairline(box))
    local tw = (b.fs.GetUnboundedStringWidth and b.fs:GetUnboundedStringWidth())
        or b.fs:GetStringWidth() or 0
    if type(tw) ~= "number" or tw <= 0 then tw = 46 end
    b:SetWidth(14 + math.ceil(tw) + 4)
    local avail, own = MOD.Available(m), MOD.AloneLoaded(m)
    top.icon:SetTexture(MOD.Icon(m))
    top.icon:SetAlpha((avail or own) and 1 or 0.55)
    top.name:SetText(Tr(m.name))
    local sw = top.sw
    sw:SetShown(avail)
    top.tag:SetShown(not avail)
    if avail then
        local on = m.isOn() == true
        local fill, edge, ink = COL.well, COL.line2, COL.dim
        if on then fill, edge, ink = MOD.ON_FILL, MOD.ON_EDGE, MOD.ON end
        if sw._hot then edge = COL.focus end
        AT.Skin(sw, fill, edge)
        sw.box:SetOn(on)
        -- as wide as the longer word, so a click never resizes it
        local ww = math.max(MOD.TextW(sw.fs, Tr("On")), MOD.TextW(sw.fs, Tr("Off")))
        sw.fs:SetText(Tr(on and "On" or "Off"))
        sw.fs:SetTextColor(ink[1], ink[2], ink[3])
        sw:SetWidth(8 + 16 + 8 + math.ceil(ww > 0 and ww or 20) + 12)
    else
        local text, c = MOD.Tag(m)
        top.tag.fs:SetText(Tr(text))
        AT.PaintPill(top.tag, top.tag.fs, c)
        top.tag:SetWidth(math.ceil(top.tag.fs:GetStringWidth() or 40) + 14)
    end
    MOD.WirePin(top.pin, m)
    top.pin:SetShown(MOD.InUse(m) or MOD.IsPinned(m.key))
    MOD.PaintPin(top.pin)
    MOD.FitTop()
end

-- The box's width: its parts and the name's whole-unit box, set once per
-- paint from measured text. Only a box that would pass the section edge cuts
-- the name, never the pair.
function MOD.FitTop()
    local top = MOD.top
    if not (top and top._mod) then return end
    local name = top.name
    local nw = (name.GetUnboundedStringWidth and name:GetUnboundedStringWidth())
        or name:GetStringWidth() or 0
    local w = (nw > 0) and (math.floor(nw) + 1) or 0
    local pair = top.sw:IsShown() and top.sw or top.tag
    local fixed = MOD.PAD + (MOD.back:GetWidth() or 0) + MOD.ICON_X + MOD.ICON_S + 8
        + MOD.NAME_GAP + (pair:GetWidth() or 0) + MOD.PAIR_GAP + MOD.PAIR_H + MOD.PAD
    -- the section box's width: the pane less both insets and the scroll bar's extra
    local paneW = MOD.header:GetWidth() or 0
    if paneW > 0 then
        local maxW = paneW - 2 * MOD.BOX_INSET - AT.ScrollExtra()
        if fixed + w > maxW then w = math.max(40, math.floor(maxW - fixed)) end
    end
    name:SetWidth(w)
    top.box:SetWidth(fixed + w)
end

-- The "Its own addon" card

MOD.CARD_H = 118
-- shut, a card is its strip and the two edges
MOD.CARD_SHUT = 28
MOD.switched = {}

-- The card's fold and the promo's x, saved per module with the panel's state.
function MOD.AloneShut(m)
    local u = Store.UI()
    return (u and u.aloneShut and u.aloneShut[m.key]) == true
end

function MOD.SetAloneShut(m, shut)
    local u = Store.UI()
    if not u then return end
    u.aloneShut = u.aloneShut or {}
    u.aloneShut[m.key] = shut and true or nil
    if next(u.aloneShut) == nil then u.aloneShut = nil end
end

-- Put away only while it is the download promo: once its own addon is
-- installed the card holds which copy runs, so it shows again.
function MOD.AloneHidden(m)
    local u = Store.UI()
    return (u and u.aloneHidden and u.aloneHidden[m.key]) == true and MOD.AloneState(m) == "none"
end

function MOD.HideAlone(m)
    local u = Store.UI()
    if not u then return end
    u.aloneHidden = u.aloneHidden or {}
    u.aloneHidden[m.key] = true
end

-- Which copy runs, and the way to the other: "alone" (its own addon runs),
-- "rest" (it is turned off here, this copy runs after a reload), "back" (it is
-- set to run again after a reload), "off" (installed, turned off here: this
-- copy runs), "none" (not installed).
function MOD.AloneState(m)
    local s = MOD.switched[m.key]
    if s == "off" then return "rest" end
    if s == "on" then return "back" end
    if MOD.AloneLoaded(m) then return "alone" end
    local folder = MOD.AloneFolder(m)
    if folder then return MOD.FolderOn(folder) and "back" or "off" end
    return "none"
end

-- Turns its own addon off (or on) for this character; a reload applies it.
function MOD.SwitchAlone(m, on)
    local a, A = MOD.ALONE[m.key], C_AddOns
    if not (a and A and A.EnableAddOn and A.DisableAddOn) then return end
    local who = MOD.CharName()
    for _, f in ipairs(a.folders) do
        if not A.DoesAddOnExist or A.DoesAddOnExist(f) then
            if on then A.EnableAddOn(f, who) else A.DisableAddOn(f, who) end
        end
    end
    local loaded = MOD.AloneLoaded(m)
    if on then
        MOD.switched[m.key] = (not loaded) and "on" or nil
    else
        MOD.switched[m.key] = loaded and "off" or nil
    end
    Options.RefreshAll()
end

function MOD.DownloadURL(m)
    local a = MOD.ALONE[m.key]
    return a and ("https://www.curseforge.com/projects/" .. a.project) or ""
end

-- A small box to copy a link from: the game cannot open a browser.
function MOD.ShowCopy(text, anchor)
    local d = MOD.copy
    if not d then
        d = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        d:SetSize(340, 70)
        d:SetFrameStrata("FULLSCREEN_DIALOG")
        d:SetToplevel(true)
        AT.Skin(d, COL.panel, COL.arc)
        local t = d:CreateFontString(nil, "OVERLAY")
        t:SetFont(AT.FONT, 12, "")
        t:SetPoint("TOP", 0, -10)
        t:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        t:SetText(Tr("Press Ctrl+C to copy, then open it in your browser"))
        local eb = CreateFrame("EditBox", nil, d, "BackdropTemplate")
        eb:SetSize(312, 22)
        eb:SetPoint("TOP", 0, -32)
        AT.Skin(eb, COL.well)
        eb:SetFont(AT.FONT, 12, "")
        eb:SetTextInsets(6, 6, 0, 0)
        eb:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        eb:SetAutoFocus(false)
        eb:SetScript("OnEscapePressed", function() d:Hide() end)
        eb:SetScript("OnEnterPressed", function() d:Hide() end)
        eb:SetScript("OnEditFocusLost", function() d:Hide() end)
        d.box = eb
        MOD.copy = d
    end
    d:ClearAllPoints()
    d:SetPoint("BOTTOM", anchor, "TOP", 0, 6)
    d:Show()
    d:Raise()
    d.box:SetText(text)
    d.box:SetFocus()
    d.box:HighlightText()
end

-- The card: a gold box above the module's options, its icon and title on a
-- head strip, two lines and up to two buttons. The strip folds it the way the
-- theme's collapsible sections fold; the download promo also has an x.
function MOD.AloneCard(pg, m)
    local a = MOD.ALONE[m.key]
    -- over a page's tabs it stays in view with them
    AT.Section(pg, nil, { hold = a.tabs })
    local row = AT.AddRow(pg, MOD.CARD_H + 8, function() return not MOD.AloneHidden(m) end)
    local c = CreateFrame("Frame", nil, row, "BackdropTemplate")
    -- top edge only: the fold sets its height (a row's height comes from its sync)
    c:SetPoint("TOPLEFT", 10, -2)
    c:SetPoint("TOPRIGHT", -10, -2)
    c:SetHeight(MOD.CARD_H)
    AT.Skin(c, COL.box, MOD.GOLD_EDGE)
    local head = c:CreateTexture(nil, "BORDER")
    head:SetColorTexture(MOD.GOLD_HEAD[1], MOD.GOLD_HEAD[2], MOD.GOLD_HEAD[3], 1)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(26)
    local strip = CreateFrame("Button", nil, c)
    strip:SetPoint("TOPLEFT", 1, -1)
    strip:SetPoint("TOPRIGHT", -1, -1)
    strip:SetHeight(26)
    c.strip = strip
    c.arrow = AT.MakeChevron(strip)
    c.arrow:SetPoint("LEFT", 7, 0)
    local ic = c:CreateTexture(nil, "ARTWORK")
    ic:SetSize(18, 18)
    ic:SetPoint("LEFT", c.arrow, "RIGHT", 6, 0)
    ic:SetTexture(MOD.Icon(m))
    local title = c:CreateFontString(nil, "OVERLAY")
    title:SetFont(AT.FONT, 11, "")
    title:SetPoint("LEFT", ic, "RIGHT", 8, 0)
    title:SetText(Tr("Its own addon"))
    local function hot(on)
        local col = on and COL.ink or MOD.GOLD
        title:SetTextColor(col[1], col[2], col[3])
        c.arrow:SetColor(col)
    end
    hot(false)
    strip:SetScript("OnEnter", function() hot(true) end)
    strip:SetScript("OnLeave", function() hot(false) end)
    strip:SetScript("OnClick", function()
        AT.CloseDropdown()
        local shut = not MOD.AloneShut(m)
        MOD.SetAloneShut(m, shut)
        PlaySound(shut and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF
                       or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON, "Master")
        AT.LayoutPage(pg)
    end)
    -- the promo's x, drawn from two bars like the theme's arrow
    local x = CreateFrame("Button", nil, strip, "BackdropTemplate")
    x:SetSize(18, 18)
    x:SetPoint("RIGHT", -4, 0)
    AT.Skin(x, COL.well, COL.line2)
    x.bars = {}
    for i, deg in ipairs({ 45, -45 }) do
        local t = x:CreateTexture(nil, "OVERLAY")
        t:SetTexture(AT.WHITE)
        t:SetSize(9, 1.5)
        t:SetPoint("CENTER", 0, 0)
        t:SetRotation(math.rad(deg))
        x.bars[i] = t
    end
    local function tint(on)
        local col, edge = on and COL.arc or COL.dim, on and COL.arc or COL.line2
        for _, t in ipairs(x.bars) do t:SetVertexColor(col[1], col[2], col[3], 1) end
        x:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
    end
    tint(false)
    x:SetScript("OnEnter", function(s)
        tint(true)
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Tr("Hide this card for this module"), 1, 1, 1)
        GameTooltip:Show()
    end)
    x:SetScript("OnLeave", function()
        tint(false)
        GameTooltip:Hide()
    end)
    x:SetScript("OnClick", function()
        AT.CloseDropdown()
        MOD.HideAlone(m)
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF, "Master")
        AT.LayoutPage(pg)
    end)
    c.x = x
    -- everything under the strip, hidden as one while shut
    local body = CreateFrame("Frame", nil, c)
    body:SetAllPoints(c)
    c.body = body
    local function line(y)
        local fs = body:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 11, "")
        fs:SetPoint("TOPLEFT", 12, y)
        fs:SetPoint("RIGHT", -12, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        return fs
    end
    c.l1, c.l2 = line(-36), line(-56)
    -- while it runs: its own options first, then the switch to this copy
    c.open = MOD.WordButton(body, "Open", 100, MOD.GOLD, MOD.GOLD_EDGE)
    c.open:SetPoint("BOTTOMLEFT", 12, 10)
    c.open:SetScript("OnClick", function() MOD.OpenAlone(m) end)
    c.b1 = AT.MakeSmallButton(body, "Use this copy instead", 150)
    c.b1:SetPoint("BOTTOMLEFT", 12, 10)
    c.b2 = AT.MakeSmallButton(body, "Reload now", 100)
    c.b2:SetPoint("LEFT", c.b1, "RIGHT", 8, 0)
    c.b1:SetScript("OnClick", function()
        AT.CloseDropdown()
        local st = MOD.AloneState(m)
        if st == "alone" or st == "back" then MOD.SwitchAlone(m, false)
        elseif st == "rest" or st == "off" then MOD.SwitchAlone(m, true)
        else MOD.ShowCopy(MOD.DownloadURL(m), c.b1) end
    end)
    c.b2:SetScript("OnClick", function()
        AT.CloseDropdown()
        ReloadUI()
    end)
    c._mod, c._alone, c._row = m, a, row
    row._sync = function() MOD.PaintAlone(c) end
    -- found by its title; a jump into a shut card opens it before the flash
    row._adSearch = function() return { "Its own addon" } end
    row._adRevealFor = function() MOD.SetAloneShut(m, false) end
    MOD.cardsAlone = MOD.cardsAlone or {}
    MOD.cardsAlone[m.key] = c
    return c
end

function MOD.PaintAlone(c)
    local m, a = c._mod, c._alone
    local st = MOD.AloneState(m)
    local name, title = Tr(a.title), Tr(m.name)
    local dim, gold = COL.dim, MOD.GOLD
    local l1, l2, c1 = "", "", dim
    local b1, b2 = nil, false
    if st == "alone" then
        l1 = Tr("%s is installed and running on this character, so this copy rests."):format(name)
        l2 = Tr("Each copy keeps its own settings.")
        b1 = "Use this copy instead"
    elseif st == "rest" then
        l1 = Tr("%s is turned off for this character; this copy runs after a reload."):format(name)
        c1 = gold
        b1, b2 = Tr("Run %s again"):format(name), true
    elseif st == "back" then
        l1 = Tr("%s runs on this character after a reload; this copy rests then."):format(name)
        c1 = gold
        b1, b2 = "Use this copy instead", MOD.switched[m.key] == "on"
    elseif st == "off" then
        l1 = Tr("%s is installed but turned off for this character, so this copy runs."):format(name)
        b1 = Tr("Run %s again"):format(name)
    else
        l1 = Tr("Love %s? It also comes as its own addon, %s, without the rest of Arc Auras."):format(title, name)
        l2 = Tr("It keeps settings of its own.")
        b1 = "Copy the download link"
    end
    c.l1:SetText(l1)
    c.l1:SetTextColor(c1[1], c1[2], c1[3])
    c.l2:SetText(l2)
    c.l2:SetTextColor(dim[1], dim[2], dim[3])
    c.b1:SetLabel(b1)
    c.b2:SetShown(b2 and true or false)
    local canOpen = st == "alone" and MOD.AloneOpener(m) ~= nil
    c.open:SetShown(canOpen)
    if canOpen then c.open:SetLabel(Tr("Open %s options"):format(name)) end
    c.b1:ClearAllPoints()
    if canOpen then c.b1:SetPoint("LEFT", c.open, "RIGHT", 8, 0)
    else c.b1:SetPoint("BOTTOMLEFT", 12, 10) end
    -- the x only on the promo; the other states hold which copy runs
    c.x:SetShown(st == "none")
    local shut = MOD.AloneShut(m)
    c.body:SetShown(not shut)
    c.arrow:SetDown(not shut)
    local h = shut and MOD.CARD_SHUT or MOD.CARD_H
    c:SetHeight(h)
    c._row._h = h + 8
    c._row:SetHeight(h + 8)
end

-- Every module page: the card for a module that is also its own addon, then
-- its own rows. Its first switch row is the header's switch, so it stays out of
-- sight; the search's jump to it, or to a row hidden while the module is off,
-- flashes the header's switch.
function MOD.BuildPage(pane, m)
    local pg = AT.NewPage(pane)
    AT.MakeScrollable(pg)
    pg:SetPoint("TOPLEFT", 0, -MOD.PAGE_TOP)
    pg:SetPoint("BOTTOMRIGHT", 0, 0)
    MOD.pages[m.key] = pg
    if MOD.ALONE[m.key] then MOD.AloneCard(pg, m) end
    if m.build then m.build(pg, m) end
    local sw = MOD.switchRows[m.key]
    if sw then sw._visibleFn = function() return false end end
    local card = {
        On = function() return MOD.Available(m) and m.isOn() == true end,
    }
    local off = { On = function() return false end }
    for _, sec in ipairs(pg._sections or {}) do
        for _, r in ipairs(sec.rows) do
            if r._adMeta and r._adMeta.family == "modules" then
                r._adCard = (r == sw) and off or card
            end
        end
    end
    card.head, off.head = MOD.top and MOD.top.sw, MOD.top and MOD.top.sw
    return pg
end

-- The shelves and every module's page, built into the host's pane once.
function MOD.Fill(pane, header, win)
    MOD.pane, MOD.header, MOD.win = pane, header, win
    header.name:SetText(Tr("Modules"))
    header.chip1:Hide()
    header.chip2:Hide()
    MOD.MakeTop(header)
    local pg = AT.NewPage(pane)
    AT.MakeScrollable(pg)
    pg:SetPoint("TOPLEFT", 0, -36)
    pg:SetPoint("BOTTOMRIGHT", 0, 0)
    pg:Show()
    MOD.listPage = pg
    AT.Section(pg, nil)
    MOD.listSec = pg._sections[#pg._sections]
    local row = AT.AddRow(pg, MOD.TILE_H * 2 + 80)
    row._tiles = {}
    -- the shelves write their counts in
    row.cap1, row.note1 = MOD.Caption(row)
    row.cap2, row.note2 = MOD.Caption(row)
    row.empty1, row.empty2 = MOD.EmptyBox(row), MOD.EmptyBox(row)
    for i, m in ipairs(MOD.list) do
        Options.BuildYield()
        row._tiles[i] = MOD.MakeTile(row, m)
        MOD.cards[i] = row._tiles[i]
    end
    row._sync = function() MOD.Shelves(row, pg:GetWidth() or 0, pg:IsVisible()) end
    MOD.grid = row
    Options.SEARCH_SRC = Options.SEARCH_SRC or {}
    Options.SEARCH_SRC.modules = { page = pg }
    for _, m in ipairs(MOD.list) do
        Options.BuildYield()
        MOD.BuildPage(pane, m)
    end
end

-- The shelves, or the module page ui.selId names; a key no module has shows
-- the shelves.
function MOD.Refresh()
    local list = MOD.listPage
    if not list then return end
    local ui = Options.ui or {}
    local m = (ui.selType == "modules" and ui.selId and MOD.byKey[ui.selId]) or nil
    local show = (m and MOD.pages[m.key]) or list
    list:SetShown(show == list)
    for _, pg in pairs(MOD.pages) do pg:SetShown(pg == show) end
    if show == list then AT.LayoutPage(list) end
    MOD.PaintTop((show ~= list) and m or nil)
    MOD.SetHeader((show ~= list) and m or nil)
    -- a module's page opened takes its tile's mark down
    if show ~= list and show:IsVisible() then Options.ClearNew(MOD.NewKey(m)) end
    -- the search's jump flashes its row on the page shown now
    if Options.SEARCH_SRC and Options.SEARCH_SRC.modules then
        Options.SEARCH_SRC.modules.page = show
    end
    if show ~= list then AT.LayoutPage(show) end
    -- the tiles just drawn count as seen: the rail's dot goes with them
    if MOD.railRow then MOD.PaintRailDot(MOD.railRow) end
end

-- Search

MOD.switchRows = {}

-- Found by the search while the module is off; the jump then flashes the
-- module's switch in the page header. The label is the row's own; t is the
-- row's kind in schema words ("bool", "num", ...).
function MOD.Stamp(row, m, field, t, baseVis, isSwitch)
    local fs = row._colLabel or (row.button and row.button.fs)
    row._adMeta = { family = "modules", section = m.key, field = field,
        def = { label = fs and fs:GetText(), t = t,
            dep = (not isSwitch) and { field = m.switch, label = m.name } or nil },
        baseVis = baseVis or MOD.Always }
    if isSwitch then MOD.switchRows[m.key] = row end
end

-- Every tile (its words are its description), then each module's page the way
-- the index reads any page. fn(row, sec, sub, words, key).
function MOD.SearchWalk(fn)
    if not MOD.listPage then return end
    for _, c in ipairs(MOD.cards) do fn(c, MOD.listSec, nil, c._mod.desc, nil) end
    local walk = Options.Search and Options.Search.WalkPage
    if not walk then return end
    for _, m in ipairs(MOD.list) do
        local pg = MOD.pages[m.key]
        if pg then
            walk(pg, function(row, sec) fn(row, sec, m.name, nil, m.key) end)
            -- pages a module lays inside its own (Gear Value's columns)
            for _, sp in ipairs(m.searchPages or {}) do
                walk(sp, function(row, sec) fn(row, sec, m.name, nil, m.key) end)
            end
            -- a page done: the index may pause here
            fn(nil, nil, nil, nil, m.key, true)
        end
    end
end

-- The modules. Their rows moved here as they were: the same labels, tooltips,
-- setting keys and behaviour.

-- Core\AD_PressHighlight.lua reads these settings at every press.
function MOD.PressRows(pg, m)
    local PH = NS.PressHighlight
    local win = MOD.win
    local phOn = m.isOn
    AT.Section(pg, m.name)
    local row = AT.RowToggle(pg, "Highlight icons when you press their button", m.isOn, m.setOn, nil,
        "Icons of an ability flash when you press its button, cast it by macro or use the trinket. All ranks count as one.")
    MOD.Stamp(row, m, m.switch, "bool", nil, true)
    row = AT.RowDropdown(pg, win, "Highlight lasts",
        function() return Store.GetSetting("pressMode") or "flash" end,
        function(v) Store.SetSetting("pressMode", (v == "hold") and "hold" or nil) end,
        function()
            return {
                { value = "flash", text = "A short flash" },
                { value = "hold", text = "While the button is held" },
            }
        end,
        phOn)
    MOD.Stamp(row, m, "pressMode", "enum")
    row = AT.RowSlider(pg, "Flash length (s)",
        function() return Store.GetSetting("pressDuration") or (PH and PH.DEFAULT_DURATION) or 0.1 end,
        function(v) Store.SetSetting("pressDuration", v) end,
        0.05, 0.5, 0.05, "%g", phOn)
    AT.Tooltip(row, "Flash length (s)",
        "How long a flash shows. A held button keeps the highlight at least this long, so clicks that cast on release still show.")
    MOD.Stamp(row, m, "pressDuration", "num")
    row = AT.RowDropdown(pg, win, "Look",
        function() return Store.GetSetting("pressLook") or "fill" end,
        function(v)
            Store.SetSetting("pressLook", (v ~= "fill") and v or nil)
            Options.RefreshAll()
        end,
        function() return PH and PH.LOOKS or {} end,
        phOn)
    MOD.Stamp(row, m, "pressLook", "enum")
    row = AT.RowColor(pg, "Highlight color",
        function()
            local c = Store.GetSetting("pressColor") or (PH and PH.DEFAULT_COLOR) or { 1, 1, 0 }
            return { c[1], c[2], c[3] }
        end,
        function(c) Store.SetSetting("pressColor", { c[1], c[2], c[3] }) end,
        phOn)
    MOD.Stamp(row, m, "pressColor", "color")
    row = AT.RowSlider(pg, "Highlight opacity",
        function() return Store.GetSetting("pressAlpha") or (PH and PH.DEFAULT_ALPHA) or 0.45 end,
        function(v) Store.SetSetting("pressAlpha", v) end,
        0.05, 1, 0.05, true, phOn)
    MOD.Stamp(row, m, "pressAlpha", "num")
    local looked = function() return (Store.GetSetting("pressLook") or "fill") ~= "fill" end
    row = AT.RowToggle(pg, "Tint the look with the color",
        function() return Store.GetSetting("pressTint") == true end,
        function(v) Store.SetSetting("pressTint", v and true or nil) end,
        function() return phOn() and looked() end,
        "Colors the button-frame looks with the highlight color instead of their own gold and white.")
    -- found while the look is a fill too (the search lists what Look unlocks)
    MOD.Stamp(row, m, "pressTint", "bool")
end

-- Core\AD_TooltipIDs.lua reads these as each tooltip builds.
function MOD.TooltipRows(pg, m)
    AT.Section(pg, m.name)
    local row = AT.RowToggle(pg, "IDs in tooltips", m.isOn, m.setOn, nil,
        "Adds IDs to game tooltips everywhere: spell, aura, item, icon, quest, talent and Cooldown Manager IDs.")
    MOD.Stamp(row, m, m.switch, "bool", nil, true)
    -- The block's parts: each on unless switched off, stored only when off. An
    -- if, not `(not v) and false or nil`: that idiom always yields nil.
    for _, p in ipairs({
        { "Data", "Spell and item IDs", "The ID of what the tooltip shows: a spell, aura, item, toy, mount, currency, achievement or quest." },
        { "Icons", "Icon IDs", "The icon's file ID, the base icon when an override swapped the art, and the icon the button shows when that differs." },
        { "CDM", "Cooldown Manager IDs", "The Cooldown Manager's cooldown IDs for spells, auras and trinkets, one line per category. Runs of IDs show as ranges." },
        { "Talent", "Talent IDs", "Node, entry and definition IDs on talent tree buttons." },
    }) do
        local key = "tooltipIDs" .. p[1]
        row = AT.RowToggle(pg, p[2],
            function() return Store.GetSetting(key) ~= false end,
            function(v)
                if v then Store.SetSetting(key, nil) else Store.SetSetting(key, false) end
            end,
            m.isOn, p[3])
        MOD.Stamp(row, m, key, "bool")
    end
    -- Core\AD_TooltipIDs.lua: off unless picked
    row = AT.RowDropdown(pg, MOD.win, "Item level",
        function() return Store.GetSetting("tooltipItemLevel") or "off" end,
        function(v) Store.SetSetting("tooltipItemLevel", (v ~= "off") and v or nil) end,
        function()
            return {
                { value = "off", text = "Off" },
                { value = "name", text = "After the name" },
                { value = "under", text = "Under the name" },
                { value = "block", text = "In the IDs block" },
            }
        end,
        m.isOn)
    AT.Tooltip(row, "Item level", "Your gear's item level, as each game reports it. After the name reads Name (34); under the name adds an Item Level line.")
    MOD.Stamp(row, m, "tooltipItemLevel", "enum")
    row = AT.RowToggle(pg, "Only while holding Shift",
        function() return Store.GetSetting("tooltipIDsShift") == true end,
        function(v) Store.SetSetting("tooltipIDsShift", v and true or nil) end,
        m.isOn, "The ID block shows only when Shift is held as the tooltip opens.")
    MOD.Stamp(row, m, "tooltipIDsShift", "bool")
    -- QOL\AD_ImbueTooltip.lua: off unless switched on
    row = AT.RowToggle(pg, "Imbue damage with your weapon",
        function() return Store.GetSetting("tooltipImbueDamage") == true end,
        function(v) Store.SetSetting("tooltipImbueDamage", v and true or nil) end,
        m.isOn, "Compares what Rockbiter, Flametongue, Frostbrand, Windfury, sharpening stones and weightstones add per hit and per second, main hand.")
    MOD.Stamp(row, m, "tooltipImbueDamage", "bool")
end

-- QOL\AD_AutoRank.lua acts on the switch; the button is a one-time catch-up.
function MOD.RankRows(pg, m)
    local AR = NS.AutoRank
    local ranked = m.available
    AT.Section(pg, m.name)
    local row = AT.RowToggle(pg, "Auto-rank action bar spells", m.isOn, m.setOn, ranked,
        "When you learn a new rank, action bar buttons with the old top rank move up to it. Lower ranks and macros stay.")
    MOD.Stamp(row, m, m.switch, "bool", ranked, true)
    local upRow = AT.RowButton(pg, "Upgrade all bars now", function()
        if not AR then return end
        local n, why = AR.UpgradeAll()
        local b = pg._upBtn
        if not b then return end
        if n then b:SetLabel(n == 1 and "Upgraded 1 button" or Tr("Upgraded %d buttons"):format(n))
        elseif why == "combat" then b:SetLabel("Not in combat")
        elseif why == "cursor" then b:SetLabel("Empty your cursor first")
        else return end
        C_Timer.After(1.6, function() b:SetLabel("Upgrade all bars now") end)
    end, function() return ranked() and m.isOn() end, 170)
    pg._upBtn = upRow.button
    if pg._upBtn then
        AT.Tooltip(pg._upBtn, "Upgrade all bars now", "One-time catch-up: moves EVERY action bar spell to the top rank you know, including lower ranks you placed on purpose.")
    end
    MOD.Stamp(upRow, m, "autoRankUpgrade", nil, ranked)
    AT.RowDesc(pg, "Spell ranks only exist on WoW Forever.", 20, function() return not ranked() end)
end

-- Core\AD_Skins.lua reads the skins and the Factory paints them; this card
-- switches them and says where a skin is picked. On while Masque is
-- installed, until switched off.
function MOD.MasqueRows(pg, m)
    local has = m.available
    AT.Section(pg, m.name)
    local row = AT.RowToggle(pg, "Skin icons with Masque", m.isOn, m.setOn, has,
        "Each icon group, and your free icons, gets a skin you pick in Masque's options: picture size and crop, border, backdrop and gloss.")
    MOD.Stamp(row, m, m.switch, "bool", has, true)
    AT.RowDesc(pg, "Pick each group's skin in Masque's options: /msq.", 20,
        function() return has() and m.isOn() end)
    AT.RowDesc(pg, "Needs the Masque addon.", 20, function() return not has() end)
end

MOD.Register({
    key = "pressHighlight",
    switch = "pressHighlight",
    name = "Button Press Highlight",
    desc = "Lights up an icon the moment you press its button, cast it from a macro or use a trinket.",
    moved = "from Settings",
    isOn = function() return Store.GetSetting("pressHighlight") == true end,
    setOn = function(v)
        Store.SetSetting("pressHighlight", v and true or nil)
        local PH = NS.PressHighlight
        if not v and PH then PH.ReleaseAll() end
        Options.RefreshAll()
    end,
    build = function(pg, m) MOD.PressRows(pg, m) end,
})

MOD.Register({
    key = "tooltipIDs",
    switch = "tooltipIDs",
    name = "Tooltip IDs",
    desc = "Adds spell, item, icon and Cooldown Manager IDs to game tooltips.",
    moved = "from Settings",
    -- on until switched off: a fresh or unloaded SavedVariables file shows IDs
    isOn = function() return Store.GetSetting("tooltipIDs") ~= false end,
    setOn = function(v)
        Store.SetSetting("tooltipIDs", v and true or false)
        if v and NS.TooltipIDs then NS.TooltipIDs.Install() end
    end,
    build = function(pg, m) MOD.TooltipRows(pg, m) end,
})

MOD.Register({
    key = "autoRank",
    switch = "autoRankBars",
    name = "Auto-rank Action Bars",
    desc = "When you learn a new rank, your action bar buttons move up to it, out of combat.",
    unavailable = "Spell ranks only exist on WoW Forever.",
    foreverOnly = true,
    moved = "from QOL",
    available = function()
        local AR = NS.AutoRank
        return AR ~= nil and AR.Supported() == true
    end,
    isOn = function() return Store.GetSetting("autoRankBars") == true end,
    setOn = function(v)
        Store.SetSetting("autoRankBars", v and true or false)
        if NS.AutoRank then NS.AutoRank.Switched() end
    end,
    build = function(pg, m) MOD.RankRows(pg, m) end,
})

MOD.Register({
    key = "masque",
    switch = "masqueSkins",
    name = "Masque Skins",
    desc = "Your Masque skins on Arc Auras icons, aura icons included: pick one per icon group in Masque.",
    unavailable = "Needs the Masque addon.",
    available = function() return NS.Skins ~= nil and NS.Skins.Lib() ~= nil end,
    -- on until switched off: with Masque installed, its skins are what the player wants
    isOn = function() return Store.GetSetting("masqueSkins") ~= false end,
    setOn = function(v)
        if NS.Skins then NS.Skins.SetOn(v) end
        Options.RefreshAll()
    end,
    build = function(pg, m) MOD.MasqueRows(pg, m) end,
})
