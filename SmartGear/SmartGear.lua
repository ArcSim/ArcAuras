-- Smart Gear: every gear slot swaps by its own rules; a swap icon on each slot of the character sheet.
local ADDON, ns = ...

-- the swap engine (next in the toc) reads this at load: WoW Forever's toc is 1.x
local toc = select(4, GetBuildInfo())
ns.IsForever = type(toc) == "number" and toc < 100000

-- the Tinker look: the theme's controls in brass, one palette for the whole addon
local BRASS = {
    bg = "1D1610", panel = "241A12", well = "150F0A", line = "6B4E2A", line2 = "8A6420", box = "2E2218",
    ink = "F3E6CC", dim = "D2BD95", faint = "A88F68", arc = "F0A93A", arcDeep = "8A6420", btn = "33251A",
    btnHover = "40301F", steel = "B8862B", title = "F0A93A", chev = "F0A93A", rule = "8A6420", hair = "6B4E2A",
    lead = "F0A93A", leadEdge = "F0A93A", focus = "B8862B", fill = "F0A93A", sel = "3A2A1A", head = "33251A",
    word = "F3E6CC",
}

-- ns.Ready(fn): runs fn once the saved table is loaded AND the player is in the world. Loaded at login or later on
-- demand (the Arc Auras module), so it never waits for a PLAYER_LOGIN that already passed.
local queue, loaded, ready = {}, false, false
function ns.Ready(fn)
    if ready then fn() else queue[#queue + 1] = fn end
end

local function Init()
    SmartGearDB = SmartGearDB or {}
    ns.db = SmartGearDB
    if ns.db.sheetIcons == nil then ns.db.sheetIcons = true end
    local AT = ns.AT
    if AT and AT.PALETTES then
        AT.PALETTES.brass = { col = BRASS, look = AT.PALETTES.classic.look }
        AT.UsePalette("brass")
    end
end

local function Go()
    if ready or not loaded or not IsLoggedIn() then return end
    ready = true
    Init()
    for _, fn in ipairs(queue) do fn() end
    wipe(queue)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == ADDON then loaded = true end
    Go()
end)
