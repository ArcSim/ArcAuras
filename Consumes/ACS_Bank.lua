local ADDON, NS = ...

local C = NS.Core
local M = {}
NS.Bank = M

-- the bags a take fills and a deposit empties: backpack and the four bag slots
local BAGS = { 0, 1, 2, 3, 4 }
local MAX_STEPS = 400
-- a move the server never answers ends the run instead of hanging it
local WAIT = 2

local run
local status = ""

local function Changed(what)
    if NS.Changed then NS.Changed(what) end
end

local function Info(bag, slot)
    return C_Container.GetContainerItemInfo(bag, slot)
end

local function Slots(bag)
    return C_Container.GetContainerNumSlots(bag) or 0
end

local function ListIds(list)
    local set = {}
    for _, line in ipairs(list and list.lines or {}) do
        for _, id in ipairs(C.Ids(line)) do set[id] = true end
    end
    return set
end

-- how many of these IDs sit in the bank or the bags right now, read from the slots
local function Held(bags, ids)
    local n = 0
    for _, bag in ipairs(bags) do
        for slot = 1, Slots(bag) do
            local info = Info(bag, slot)
            if info and ids[info.itemID] then n = n + (info.stackCount or 1) end
        end
    end
    return n
end

-- what each row of the night is short in the bags (charges, for an item that has them)
local function Wants(list)
    local out = {}
    for _, r in ipairs(C.Rows(list)) do
        local short = r.need - r.bags
        if short > 0 then out[#out + 1] = { line = r.line, short = short } end
    end
    return out
end

function M.ToTake(list)
    if not C.bankOpen then return 0 end
    local n, bank = 0, C.ReadBags(C.BANK)
    for _, w in ipairs(Wants(list)) do n = n + select(2, C.Draw({ bank }, w.line, w.short)) end
    return n
end

function M.ToDeposit(list)
    if not list then return 0 end
    return Held(BAGS, ListIds(list))
end

function M.Busy() return run and run.kind or nil end
function M.Status() return status end

local function MaxStack(id)
    local f = C_Item and C_Item.GetItemMaxStackCount
    local n = f and f(id)
    return type(n) == "number" and n or 1
end

-- a bag slot that takes n more of this item: a stack of it with room, else an empty slot in a plain bag
local function Target(id, n)
    local max = MaxStack(id)
    for _, bag in ipairs(BAGS) do
        for slot = 1, Slots(bag) do
            local info = Info(bag, slot)
            if info and info.itemID == id and not info.isLocked and (info.stackCount or 1) + n <= max then
                return bag, slot
            end
        end
    end
    for _, bag in ipairs(BAGS) do
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        if (family or 0) == 0 then
            for slot = 1, Slots(bag) do
                if not Info(bag, slot) then return bag, slot end
            end
        end
    end
    return nil
end

-- the bank slot of this item with the fewest charges left, so partly used ones go first
local function LeastUsed(id)
    local best, inBag, inSlot
    for _, bag in ipairs(C.BANK) do
        for slot = 1, Slots(bag) do
            local info = Info(bag, slot)
            if info and info.itemID == id and not info.isLocked then
                local n = C.SlotCharges(bag, slot, id)
                if not best or n < best then best, inBag, inSlot = n, bag, slot end
            end
        end
    end
    return inBag, inSlot
end

-- one move toward the night: a whole bank stack when it fits the shortfall, else a split of just what is short
local function TakeOne(list)
    for _, w in ipairs(Wants(list)) do
        for _, id in ipairs(C.Ids(w.line)) do
            if NS.Data.CHARGES[id] then
                local bag, slot = LeastUsed(id)
                if bag then
                    C_Container.UseContainerItem(bag, slot)
                    return true
                end
            end
            for _, bag in ipairs(C.BANK) do
                for slot = 1, Slots(bag) do
                    local info = Info(bag, slot)
                    if info and info.itemID == id and not info.isLocked then
                        local count = info.stackCount or 1
                        if count <= w.short then
                            C_Container.UseContainerItem(bag, slot)
                            return true
                        end
                        local tb, ts = Target(id, w.short)
                        if not tb then return false, "full" end
                        C_Container.SplitContainerItem(bag, slot, w.short)
                        C_Container.PickupContainerItem(tb, ts)
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function CharacterBank()
    local E = rawget(_G, "Enum")
    return E and E.BankType and E.BankType.Character or nil
end

local function DepositOne(list)
    local ids = ListIds(list)
    for _, bag in ipairs(BAGS) do
        for slot = 1, Slots(bag) do
            local info = Info(bag, slot)
            if info and ids[info.itemID] and not info.isLocked then
                C_Container.UseContainerItem(bag, slot, nil, CharacterBank())
                return true
            end
        end
    end
    return false
end

local function InBags(list) return Held(BAGS, ListIds(list)) end

local function FreeSlots()
    local n = 0
    for _, bag in ipairs(BAGS) do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if (family or 0) == 0 then n = n + (free or 0) end
    end
    return n
end

local function Result(why)
    local now = InBags(run.list)
    if run.kind == "take" then
        local left = M.ToTake(run.list)
        if why == "closed" then return ("The bank closed: %d still to take."):format(left) end
        if (why == "full" or why == "wait") and FreeSlots() == 0 then
            return ("Bags are full: %d still to take."):format(left)
        end
        if why == "wait" then return ("Stopped: %d still to take. Press again."):format(left) end
        return ("Took %d from the bank."):format(now - run.start)
    end
    if why == "closed" then return ("The bank closed: %d still in your bags."):format(now) end
    if why == "wait" then return ("Stopped: %d still in your bags. The bank may be full."):format(now) end
    return ("Deposited %d into the bank."):format(run.start - now)
end

local function Stop(why)
    if not run then return end
    status = Result(why)
    run = nil
    Changed("move")
end

-- One move, then wait: the next move comes only after the bags show the last one landed. A move the server refuses
-- (a full bag or bank) changes nothing, and the wait ends the run.
local function Step()
    if not run then return end
    if not C.bankOpen then return Stop("closed") end
    if run.steps >= MAX_STEPS then return Stop() end
    local did, why
    if run.kind == "take" then did, why = TakeOne(run.list) else did = DepositOne(run.list) end
    if not did then return Stop(why) end
    run.steps, run.last, run.waiting = run.steps + 1, InBags(run.list), true
    run.token = run.token + 1
    local token = run.token
    Changed("move")
    C_Timer.After(WAIT, function()
        if run and run.token == token then Stop("wait") end
    end)
end

local function Start(kind, list)
    if not C.bankOpen then return nil, "Open your bank first." end
    if run then return nil, "Already moving." end
    if not list then return nil, "No list." end
    if kind == "take" and M.ToTake(list) == 0 then
        if #Wants(list) == 0 then return nil, "Your bags already hold the night." end
        return nil, "Nothing for the night is in the bank."
    end
    if kind == "deposit" and M.ToDeposit(list) == 0 then return nil, "Nothing on this list is in your bags." end
    run = { kind = kind, list = list, start = InBags(list), steps = 0, token = 0 }
    Step()
    return true
end

function M.Take(list) return Start("take", list) end
function M.Deposit(list) return Start("deposit", list) end

NS.OnChange(function(what)
    if not run then return end
    if what == "bags" and run.waiting and InBags(run.list) ~= run.last then
        run.waiting = false
        C_Timer.After(0, Step)
    elseif what == "bank" and not C.bankOpen then
        Stop("closed")
    end
end)
