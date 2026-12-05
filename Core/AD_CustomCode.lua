-- AD_CustomCode: the Custom Code load rule (rec.c.code): the player's own Lua that answers yes or no.
-- NS.Conditions asks it in the WHEN layer (Holds); it runs only for live records, on the events the code lists or one shared timer, and those arm only while a live record uses them.
-- An answer the game hides (a secret) keeps the last readable one, so it never takes part in a test; an error stops that code alone until it is turned back on.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("CustomCode") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames
local C_Timer = NS.Perf and NS.Perf.Timers("CustomCode") or C_Timer   -- /arcperf times what they run

local CC = {}
NS.CustomCode = CC

CC.TEXT_MAX = 4000
CC.USES = { load = true, never = true }
CC.RUNS = { events = 0, ["0.1"] = 0.1, ["0.25"] = 0.25, ["0.5"] = 0.5 }
CC.TICK = 0.1
CC.KEEP = { text = true, use = true, run = true, events = true, armed = true }
-- what the code cannot reach: money, mail, trade, auctions, and the ways out of its sandbox
CC.BLOCKED = {
    getfenv = true, setfenv = true, loadstring = true, load = true, dofile = true, loadfile = true, RunScript = true,
    rawset = true, rawget = true, debug = true, setmetatable = true, getmetatable = true, hooksecurefunc = true,
    SendMail = true, SetSendMailMoney = true, SetSendMailCOD = true, TakeInboxMoney = true, AutoLootMailItem = true,
    DeleteInboxItem = true, ReturnInboxItem = true, C_Mail = true,
    PickupPlayerMoney = true, PickupTradeMoney = true, SetTradeMoney = true, AcceptTrade = true, AddTradeMoney = true,
    PlaceAuctionBid = true, PostAuction = true, StartAuction = true, CancelAuction = true, C_AuctionHouse = true,
    BuyMerchantItem = true, BuybackItem = true, RepairAllItems = true, PickupGuildBankMoney = true,
    WithdrawGuildBankMoney = true, DepositGuildBankMoney = true, SetGuildBankWithdrawGoldLimit = true,
    DeleteCursorItem = true, GuildDisband = true, GuildUninvite = true, C_GuildInfo = true,
}
-- events the game will not hand an addon frame
CC.EVENT_BLOCKED = { COMBAT_LOG_EVENT_UNFILTERED = true, COMBAT_LOG_EVENT = true }

-- per record id: { text, fn, co, err, yes, hidden, ran, acc }
CC.state = {}
-- this pass: the live ids whose code runs, and what they listen to
CC.live, CC.byEvent, CC.timed = {}, {}, {}
CC.armedEvents = {}

local function Secret(v) return issecretvalue ~= nil and issecretvalue(v) end

-- Saved shape (Store.Normalize): text, use, run, events, armed; anything else goes.
function CC.Clean(c)
    local k = c and c.code
    if k == nil then return end
    if type(k) ~= "table" or type(k.text) ~= "string" then c.code = nil return end
    if #k.text > CC.TEXT_MAX then k.text = k.text:sub(1, CC.TEXT_MAX) end
    if not CC.USES[k.use] then k.use = "load" end
    if CC.RUNS[k.run] == nil then k.run = "events" end
    if type(k.events) ~= "string" or k.events == "" then k.events = nil end
    if k.armed ~= true then k.armed = nil end
    for key in pairs(k) do
        if not CC.KEEP[key] then k[key] = nil end
    end
end

-- A new code made here: armed, since its maker typed it.
function CC.New(rec, use)
    if not (rec and rec.c and CC.USES[use]) then return end
    rec.c.code = { text = "", use = use, run = "events", armed = true }
    CC.Forget(rec)
    NS.Store.Dirty("load", rec.id)
end

function CC.Remove(rec)
    if not (rec and rec.c and rec.c.code) then return end
    rec.c.code = nil
    CC.Forget(rec)
    NS.Store.Dirty("load", rec.id)
end

function CC.Get(rec) return rec and rec.c and rec.c.code end

function CC.SetText(rec, text)
    local k = CC.Get(rec)
    if not k or type(text) ~= "string" then return end
    text = text:sub(1, CC.TEXT_MAX)
    if k.text == text then return end
    k.text = text
    CC.Forget(rec)
    NS.Store.Dirty("load", rec.id)
end

function CC.SetRun(rec, run)
    local k = CC.Get(rec)
    if not k or CC.RUNS[run] == nil or k.run == run then return end
    k.run = run
    NS.Store.Dirty("load", rec.id)
end

function CC.SetEvents(rec, text)
    local k = CC.Get(rec)
    if not k then return end
    text = type(text) == "string" and text:gsub("^%s+", ""):gsub("%s+$", "") or ""
    text = (text ~= "") and text or nil
    if k.events == text then return end
    k.events = text
    NS.Store.Dirty("load", rec.id)
end

-- Imported code arrives off; its owner reads it and turns it on.
function CC.SetArmed(rec, on)
    local k = CC.Get(rec)
    if not k then return end
    on = (on == true) or nil
    if k.armed == on then return end
    k.armed = on
    CC.Forget(rec)
    NS.Store.Dirty("load", rec.id)
end

-- the listed event names: { valid }, { left out }
function CC.Events(k)
    local ok, bad = {}, {}
    for e in tostring(k and k.events or ""):gmatch("[%w_]+") do
        e = e:upper()
        local valid = not CC.EVENT_BLOCKED[e]
        if valid and C_EventUtils and C_EventUtils.IsEventValid then valid = C_EventUtils.IsEventValid(e) == true end
        if valid then ok[#ok + 1] = e else bad[#bad + 1] = e end
    end
    return ok, bad
end

-- Compiling

function CC.Env()
    local env = {}
    return setmetatable(env, { __index = function(_, key)
        if key == "_G" then return env end
        if CC.BLOCKED[key] then return nil end
        return _G[key]
    end })
end

-- A plain expression needs no return: "return " is tried first.
function CC.Compile(text, name)
    local env = CC.Env()
    local function Try(src)
        if type(loadstring) == "function" and type(setfenv) == "function" then
            local fn, err = loadstring(src, name)
            if fn then setfenv(fn, env) end
            return fn, err
        end
        return load(src, name, "t", env)
    end
    local fn = Try("return " .. text)
    if fn then return fn end
    return Try(text)
end

-- One coroutine per code, resumed for each run: an error ends it with the
-- game's message instead of reaching the error window every tick.
local function Body(fn)
    return function()
        while true do coroutine.yield(fn()) end
    end
end

function CC.Forget(rec)
    if rec then CC.state[rec.id] = nil end
end

function CC.Ready(rec)
    local k = CC.Get(rec)
    if not (k and k.armed and k.text:find("%S")) then return nil end
    local s = CC.state[rec.id]
    if s and s.text == k.text then return s end
    s = { text = k.text, ran = 0, acc = 0 }
    CC.state[rec.id] = s
    local fn, err = CC.Compile(k.text, tostring(rec.name or rec.id))
    if fn then
        s.fn = fn
        s.co = coroutine.create(Body(fn))
    else
        s.err = tostring(err)
    end
    return s
end

-- Runs once. Returns true when the answer changed.
function CC.Run(rec)
    local s = CC.Ready(rec)
    if not (s and s.co) then return false end
    local ok, res = coroutine.resume(s.co)
    s.ran = s.ran + 1
    if not ok then
        if type(res) == "string" and res:find("secret", 1, true) then
            -- it tested a value the game hides right now: the last answer stays
            s.hidden = true
            s.co = coroutine.create(Body(s.fn))
            return false
        end
        s.err = tostring(res)
        s.co = nil
        return true
    end
    if Secret(res) then
        s.hidden = true
        return false
    end
    s.hidden = false
    local yes = res and true or false
    if yes == s.yes then return false end
    s.yes = yes
    return true
end

-- The WHEN layer's question: does the code let it load? A code that has not
-- answered (empty, off, stopped) decides nothing.
function CC.Holds(rec)
    local k = CC.Get(rec)
    if not k then return true end
    local s = CC.Ready(rec)
    if not s then return true end
    if s.yes == nil and not s.err and s.ran == 0 then CC.Run(rec) end
    if s.err or s.yes == nil then return true end
    if k.use == "never" then return not s.yes end
    return s.yes
end

-- what the panel shows: kind ("off", "empty", "error", "hidden", "yes", "no", "wait"), the error
function CC.Answer(rec)
    local k = CC.Get(rec)
    if not k then return "off" end
    if not k.armed then return "off" end
    if not k.text:find("%S") then return "empty" end
    local s = CC.Ready(rec)
    if not s then return "off" end
    if s.err then return "error", s.err end
    if s.hidden and s.yes == nil then return "hidden" end
    if s.yes == nil then return "wait" end
    return s.yes and "yes" or "no", nil, s.hidden
end

-- Test now: one run, the pass queued when it changed anything.
function CC.Test(rec)
    if CC.Run(rec) and NS.Conditions then NS.Conditions.Queue() end
    return CC.Answer(rec)
end

-- Turn back on: a fresh compile and run.
function CC.Restart(rec)
    CC.Forget(rec)
    if NS.Conditions then NS.Conditions.Queue() end
end

-- The pass (Conditions.Pass): which live records run code, then the events
-- and the timer they need.

function CC.BeginPass()
    wipe(CC.live)
end

function CC.Collect(rec)
    local k = CC.Get(rec)
    if k and k.armed and k.text:find("%S") then CC.live[rec.id] = true end
end

local frame = CreateFrame("Frame")
CC.frame = frame
local ticker

local function RunAll(ids)
    local Store, changed = NS.Store, false
    for id in pairs(ids) do
        local rec = Store.Get(id)
        if rec and CC.Run(rec) then changed = true end
    end
    if changed and NS.Conditions then NS.Conditions.Queue() end
end

function CC.OnEvent(_, e)
    local ids = CC.byEvent[e]
    if ids then RunAll(ids) end
end
frame:SetScript("OnEvent", CC.OnEvent)

function CC.Tick()
    local Store, changed = NS.Store, false
    for id, every in pairs(CC.timed) do
        local rec = Store.Get(id)
        local s = rec and CC.Ready(rec)
        if s then
            s.acc = s.acc + CC.TICK
            if s.acc + 1e-6 >= every then
                s.acc = 0
                if CC.Run(rec) then changed = true end
            end
        end
    end
    if changed and NS.Conditions then NS.Conditions.Queue() end
end

function CC.Arm()
    local Store = NS.Store
    local want = {}
    wipe(CC.timed)
    for id in pairs(CC.live) do
        local rec = Store.Get(id)
        local k = CC.Get(rec)
        if k then
            local every = CC.RUNS[k.run]
            if every and every > 0 then
                CC.timed[id] = every
            else
                for _, e in ipairs((CC.Events(k))) do
                    want[e] = want[e] or {}
                    want[e][id] = true
                end
            end
        end
    end
    for e in pairs(want) do
        if not CC.armedEvents[e] then
            frame:RegisterEvent(e)
            CC.armedEvents[e] = true
        end
    end
    for e in pairs(CC.armedEvents) do
        if not want[e] then
            frame:UnregisterEvent(e)
            CC.armedEvents[e] = nil
        end
    end
    CC.byEvent = want
    if next(CC.timed) then
        if not ticker then ticker = C_Timer.NewTicker(CC.TICK, CC.Tick) end
    elseif ticker then
        ticker:Cancel()
        ticker = nil
    end
    -- states of records no longer live go, so a returning one compiles fresh
    for id in pairs(CC.state) do
        if not CC.live[id] then CC.state[id] = nil end
    end
end
