-- AD_ConsumesOptions: the Consume Planner card on the Modules page and its page (WoW Forever only). Reads
-- NS.Consumes at call time.
local ADDON, NS = ...
local Options = NS.Options
if not (Options and Options.Modules and NS.Consumes) then return end
local AT = NS.AT
local MOD = Options.Modules
local NAME = NS.Consumes.NAME

local function CS() return NS.Consumes end
local function Avail() local c = CS() return c ~= nil and c.Available() end

-- no name or slash command here: the standalone's rename arrives with a later tag
local ALONE = "Its own addon is installed: set it up there."

local function Build(pg, m)
    AT.Section(pg, m.name)
    local row = AT.RowToggle(pg, "Use the Consume Planner", m.isOn, m.setOn, Avail,
        "Adds the checklist window, the small on-screen checklist and a search for what is missing at the auction house.")
    MOD.Stamp(row, m, m.switch, "bool", Avail, true)
    AT.RowDesc(pg, ALONE, 20, function() local c = CS() return c ~= nil and c.Standalone() end)
    AT.RowDesc(pg, "Takes effect after a reload.", 20,
        function() local c = CS() return c ~= nil and c.NeedsReload() end)
    local function CanOpen() local c = CS() return Avail() and c.IsOn() and c.Running() end
    local open = AT.RowButton(pg, "Open", function() local c = CS() if c then c.OpenWindow() end end, CanOpen, 92,
        "The checklist window")
    -- found while the module is off: the stamp's dep is the switch, so a jump then flashes the switch
    MOD.Stamp(open, m, "consumesOpen", nil, Avail)
    local c = CS()
    if c then
        c.notify = function()
            if pg:IsVisible() then AT.LayoutPage(pg) end
        end
    end
end

local spec
spec = {
    key = "consumes",
    switch = "on",
    name = NAME,
    desc = "Plan raid consumables: bag and bank counts, what to carry, and a small on-screen checklist.",
    foreverOnly = true,
    available = function()
        local ok = Avail()
        spec.unavailable = (not ok) and ALONE or nil
        return ok
    end,
    isOn = function() local c = CS() return c ~= nil and c.IsOn() end,
    setOn = function(v)
        local c = CS()
        if c then c.SetOn(v) end
    end,
    build = function(pg, m) Build(pg, m) end,
}
MOD.Register(spec)
