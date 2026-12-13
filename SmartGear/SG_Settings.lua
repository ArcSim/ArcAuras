-- Smart Gear settings: the few switches of the addon itself, shown in the window's right panel. The rules of each
-- slot live in SG_Rules; these are about where Smart Gear shows up.
local ADDON, ns = ...
local SG = ns
local AT = ns.AT
local S = {}
SG.Settings = S

S.SCALE_MIN, S.SCALE_MAX, S.SCALE_STEP = 0.5, 1.5, 0.05

local function DB()
    SmartGearDB = SmartGearDB or {}
    return SmartGearDB
end

-- On unless the player switched it off: the one option that starts on.
function S.SheetIcons() return DB().sheetIcons ~= false end

function S.SetSheetIcons(v)
    DB().sheetIcons = v and true or false
    local sheet = SG.Sheet
    if sheet and sheet.Refresh then sheet:Refresh() end
end

function S.Scale() return DB().scale or AT.UI_SCALE_DEFAULT end

-- The window keeps its pixel grid: a new scale lays it out again through its one layout path.
function S.SetScale(v)
    v = tonumber(v) or AT.UI_SCALE_DEFAULT
    if v < S.SCALE_MIN then v = S.SCALE_MIN elseif v > S.SCALE_MAX then v = S.SCALE_MAX end
    DB().scale = v
    AT.SetUIScale(v)
    local win = SG.Window
    if win and win.Layout then win:Layout() end
end

-- The settings page, a page of the theme's rows filling parent. In a host's page (embedded) the window's scale is not
-- this body's: the host fits it, so the row is left out.
-- Smart Gear's own on-screen icons: only while Arc Auras' engine draws none (there the icons are Arc Auras' own)
local function OwnIcons()
    local I = SG.Icons
    return I ~= nil and not I.EngineDraws()
end

local function HasIcons()
    local I, R = SG.Icons, SG.Rules
    if not (I and R) then return false end
    for _, key in ipairs(R.SLOTS) do
        if I.Of(key) then return true end
    end
    return false
end

local pages = {}

local function IconSection(pg)
    local I, R = SG.Icons, SG.Rules
    if not (I and R) then return end
    AT.Section(pg, "On-screen icons", { visibleFn = OwnIcons })
    AT.RowToggle(pg, "Lock icons", I.Locked, I.SetLocked, nil, "Unlock to drag the icons into place.")
    AT.RowSlider(pg, "Icon size", I.Size, I.SetSize, I.SIZE_MIN, I.SIZE_MAX, 1, false)
    AT.RowDesc(pg, "No icons yet: \"+ Show on screen\" in a slot's rules adds one.", nil,
        function() return not HasIcons() end)
    for _, key in ipairs(R.SLOTS) do
        AT.RowButton(pg, "Remove", function() I.Remove(key) end, function() return I.Of(key) ~= nil end, 80,
            R.WORD[key], true)
    end
    pages[#pages + 1] = pg
end

function S.Build(parent, embedded)
    local pg = AT.NewPage(parent)
    pg:SetAllPoints()
    AT.Section(pg, "Character sheet")
    AT.RowToggle(pg, "Icons on the character sheet", S.SheetIcons, S.SetSheetIcons, nil,
        "A swap icon on each gear slot of your character sheet. A click opens that slot's rules.")
    IconSection(pg)
    if not embedded then
        AT.Section(pg, "Window")
        AT.RowSlider(pg, "Window scale", S.Scale, S.SetScale, S.SCALE_MIN, S.SCALE_MAX, S.SCALE_STEP, true)
    end
    return pg
end

-- The saved choices in place once the save is loaded (at login, or later when loaded on demand): the sheet switch
-- written out so a reader of the save sees it, the scale set before any window opens.
local function Init()
    local db = DB()
    if db.sheetIcons == nil then db.sheetIcons = true end
    if db.scale then AT.SetUIScale(db.scale) end
    -- an icon made or removed while a settings page shows: its rows follow
    local I = SG.Icons
    if I and I.OnChange then
        I.OnChange(function()
            for _, pg in ipairs(pages) do
                if pg:IsShown() then AT.LayoutPage(pg) end
            end
        end)
    end
end
if ns.Ready then ns.Ready(Init) end
