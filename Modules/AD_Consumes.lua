-- AD_Consumes: the Consume Planner module on WoW Forever. The checklist is the load-on-demand addon
-- ArcAuras_Consumes; this holds the switch and loads it. It keeps its events and boxes for the session, so switching
-- off takes effect after a reload.
-- Settings: ArcAurasDB.consumes, account-wide; on = true or false once the player picks, else the default.
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("Consumes") or C_Timer   -- /arcperf times what they run
local M = {}
NS.Consumes = M

-- The card's name, one line to rename: embed_consumes.js reads it for the copy's toc title too. Then the copy's
-- folder and the slash command key its code registers, and the standalone's folders, its current name first (an
-- older install keeps the old one).
M.NAME = "Consume Planner"
M.SUB, M.SLASH = "ArcAuras_Consumes", "CONSUMEPLANNER"
M.STANDALONE = { "ConsumePlanner", "ArcConsumes" }
M.DEFAULT_ON = false

local BOOT, WAIT = "adconsumes_boot", "adconsumes_wait"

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
function M.Available() return NS.IsForever == true and not M.Standalone() end
function M.Running() return Loaded(M.SUB) end

local function DB(create)
    local root = ArcAurasDB
    if type(root) ~= "table" then return nil end
    local t = root.consumes
    if type(t) ~= "table" then
        if not create then return nil end
        t = {}
        root.consumes = t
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

function M.Start()
    if not (M.Available() and M.IsOn()) or M.Running() then return end
    -- loading builds the checklist's frames, which waits for combat to end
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

function M.SetOn(v)
    local db = DB(true)
    if not db then return end
    db.on = v and true or false
    if v then M.Start() end
    if M.notify then M.notify() end
end

-- The checklist's own slash command toggles, so a window already up is only raised.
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

-- The loaded copy's look switch { IsOn, SetOn, NeedsReload }, or nil. The pick lives in the copy's own saved data.
function M.Look()
    local l = M.Running() and rawget(_G, M.SUB .. "Look")
    return type(l) == "table" and l or nil
end

-- The words players type for it, from the loaded copy.
function M.SlashWord()
    local w = _G["SLASH_" .. M.SLASH .. "1"]
    return type(w) == "string" and w or "/consumes"
end

-- The ready-made list this character would start on, the checklist's own pick redone on its generated data
-- (Modules\AD_ConsumesStart.lua): the talent tree with the most points (a tie goes to the first), else the class's
-- first list. Returns { name, items = { { item, n } } } or nil.
function M.StartList()
    local D = NS.ConsumesStart
    local token = UnitClass and select(2, UnitClass("player"))
    local byTree = D and type(token) == "string" and D.start[token]
    if not byTree then return nil end
    local best, most = 0, 0
    local S = C_SpecializationInfo
    if S and S.GetSpecializationInfo then
        for i = 1, 3 do
            local id, _, _, _, _, _, points = S.GetSpecializationInfo(i)
            if D.trees[id] and type(points) == "number" and points > most then best, most = id, points end
        end
    end
    return D.lists[byTree[best] or byTree[0]]
end

-- The What's New offer, answered once: "on" or "no".
function M.Answered()
    local db = DB()
    return db ~= nil and db.offer ~= nil
end

function M.Answer(v)
    local db = DB(true)
    if db and db.offer == nil then db.offer = v end
end

-- Offered while it could run here, is off, has a list for this character and was never answered.
function M.OfferWanted()
    return M.Available() and not M.IsOn() and not M.Answered() and M.StartList() ~= nil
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
