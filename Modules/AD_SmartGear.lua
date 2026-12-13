-- AD_SmartGear: the Smart Gear module, both games. Smart Gear itself is the load-on-demand addon ArcAuras_SmartGear;
-- this holds the switch and loads it. It keeps its events and frames for the session, so switching off takes effect
-- after a reload.
-- Settings: ArcAurasDB.smartGear, account-wide; on = true or false once the player picks, else the default.
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("SmartGear") or C_Timer   -- /arcperf times what they run
local M = {}
NS.SmartGear = M

-- The card's name, one line to rename: embed_smartgear.js reads it for the copy's toc title too. Then the copy's
-- folder, the slash command key its window registers, and the standalone's folder.
M.NAME = "Smart Gear"
M.SUB, M.SLASH = "ArcAuras_SmartGear", "SMARTGEAR"
M.STANDALONE = { "SmartGear" }
M.DEFAULT_ON = false

local BOOT, WAIT = "adsmartgear_boot", "adsmartgear_wait"

local function Loaded(name)
    local A = C_AddOns
    return A ~= nil and A.IsAddOnLoaded ~= nil and A.IsAddOnLoaded(name) == true
end

-- Asked at call time: the standalone loads after this addon.
function M.Standalone()
    for _, folder in ipairs(M.STANDALONE) do
        if Loaded(folder) then return true end
    end
    return false
end
function M.Available() return not M.Standalone() end
function M.Running() return Loaded(M.SUB) end

local function DB(create)
    local root = ArcAurasDB
    if type(root) ~= "table" then return nil end
    local t = root.smartGear
    if type(t) ~= "table" then
        if not create then return nil end
        t = {}
        root.smartGear = t
    end
    return t
end

-- The player's own pick is kept both ways, so a later default never flips it.
function M.IsOn()
    local db = DB()
    if db ~= nil and db.on ~= nil then return db.on == true end
    return M.DEFAULT_ON == true
end

function M.NeedsReload() return M.Running() and not M.IsOn() end

local Events = NS.Events

-- Smart Gear reads the swap engine through this LibStub name; Drivers\AD_TrinketGroup.lua publishes it.
M.LIB = "SmartGearEngine-1"

function M.Start()
    if not (M.Available() and M.IsOn()) or M.Running() then return end
    -- loading builds Smart Gear's frames and hooks the character sheet, which waits for combat to end
    if InCombatLockdown() then
        Events.On("PLAYER_REGEN_ENABLED", WAIT, function()
            Events.Off("PLAYER_REGEN_ENABLED", WAIT)
            C_Timer.After(0, M.Start)
        end)
        return
    end
    local A = C_AddOns
    if A and A.LoadAddOn then A.LoadAddOn(M.SUB) end
end

-- what else follows the switch (the groups, icons and swapping) registers here, in any load order
local switched = {}
function M.OnSwitch(fn) switched[#switched + 1] = fn end

function M.SetOn(v)
    local db = DB(true)
    if not db then return end
    db.on = v and true or false
    if v then M.Start() end
    if M.notify then M.notify() end
    for _, fn in ipairs(switched) do fn(db.on) end
end

-- Smart Gear's own slash command toggles, so a window already up is only raised.
function M.OpenWindow()
    if not M.Running() then return end
    local win = _G[M.SUB .. "Window"]
    if win and win:IsShown() then
        win:Raise()
        return
    end
    local f = SlashCmdList[M.SLASH]
    if f then f("") end
end

-- Smart Gear's window laid into a frame of this addon's page: embed(host, maxW, maxH) returns the height it takes.
-- The copy publishes it as a global named after its folder; nil until the copy is loaded.
function M.Embed()
    if not M.Running() then return nil end
    local f = _G[M.SUB .. "_Embed"]
    return type(f) == "function" and f or nil
end

-- At login the saved settings are in; on WoW Forever the client can hand them over a moment later, so the world's
-- first entry looks again.
Events.On("PLAYER_LOGIN", BOOT, function()
    Events.Off("PLAYER_LOGIN", BOOT)
    M.Start()
end)
Events.On("PLAYER_ENTERING_WORLD", BOOT, function()
    Events.Off("PLAYER_ENTERING_WORLD", BOOT)
    Events.Off("PLAYER_LOGIN", BOOT)
    -- not mid-dispatch: loading adds to the event being dispatched
    C_Timer.After(0, M.Start)
end)
