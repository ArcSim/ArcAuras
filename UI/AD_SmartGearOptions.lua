-- AD_SmartGearOptions: the Smart Gear card on the Modules page and its page. The page holds Smart Gear's window itself
-- (its rules and settings), laid in through NS.SmartGear.Embed. Reads NS.SmartGear at call time.
local ADDON, NS = ...
local Options = NS.Options
if not (Options and Options.Modules and NS.SmartGear) then return end
local AT = NS.AT
local MOD = Options.Modules
local NAME = NS.SmartGear.NAME

local function SG() return NS.SmartGear end
local function Avail() local s = SG() return s ~= nil and s.Available() end
local function Running() local s = SG() return Avail() and s.IsOn() and s.Running() end

local ALONE = "Its own addon is installed: set it up there."

local function Build(pg, m)
    -- no title: the page's header names it, and Smart Gear takes all the room below
    AT.Section(pg, nil)
    local row = AT.RowToggle(pg, "Use Smart Gear", m.isOn, function(v)
        m.setOn(v)
    end, Avail, "Gear that swaps by your rules, slot by slot, with its icons, groups and character sheet swap icons.")
    MOD.Stamp(row, m, m.switch, "bool", Avail, true)
    AT.RowDesc(pg, ALONE, 20, function() local s = SG() return s ~= nil and s.Standalone() end)
    AT.RowDesc(pg, "Takes effect after a reload.", 20,
        function() local s = SG() return s ~= nil and s.NeedsReload() end)
    -- Smart Gear itself, the whole page under the module header, edge to edge: its stage covers the page, outside the
    -- section boxes that clip; the row only says when it shows
    local stage = CreateFrame("Frame", nil, pg)
    stage:SetAllPoints(pg)
    stage:Hide()
    -- the page asks every layout whether the row shows: the stage follows that answer
    local host = AT.AddRow(pg, 1, function()
        local s = SG()
        local on = Running() and s.Embed() ~= nil
        stage:SetShown(on)
        return on
    end)
    host._sync = function()
        local s = SG()
        local embed = s and s.Embed()
        if not embed then return end
        local w = math.floor((pg:GetWidth() or 0) + 0.5)
        local h = math.floor((pg:GetHeight() or 0) + 0.5)
        -- not laid out yet: the page lays out again; a known width alone keeps Smart Gear at its own size
        if w < 300 or h < 240 then pg._sizeUnresolved = true end
        if w < 300 then return end
        embed(stage, w, h >= 240 and h or nil)
        host._h = 1
        host:SetHeight(1)
    end
    pg.sgStage = stage
    pg.sgHost = host
    local s = SG()
    if s then
        s.notify = function()
            if pg:IsVisible() then AT.LayoutPage(pg) end
        end
    end
end

local spec
spec = {
    key = "smartgear",
    switch = "on",
    name = NAME,
    desc = "Each gear slot swaps by its own rules, with its on-screen icons and groups.",
    win = { slash = NS.SmartGear.SLASH, open = function() NS.SmartGear.OpenWindow() end,
        ready = function() return NS.SmartGear.Running() end },
    available = function()
        local ok = Avail()
        spec.unavailable = (not ok) and ALONE or nil
        return ok
    end,
    isOn = function() local s = SG() return s ~= nil and s.IsOn() end,
    setOn = function(v)
        local s = SG()
        if s then s.SetOn(v) end
    end,
    build = function(pg, m) Build(pg, m) end,
}
MOD.Register(spec)
