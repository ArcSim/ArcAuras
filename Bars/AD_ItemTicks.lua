-- AD_ItemTicks: item marks on resource bars, a tick where an item's gain just fits under the max, with the item's icon on it when asked.
-- Owns the bag and item cooldown reads, their events and the cooldown-end timer; the bars runtime asks for the marks through ResourceCostFractions.
-- Bag counts and item cooldowns read plain on both games; a secret answer keeps the last plain one.
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("ItemTicks") or C_Timer   -- /arcperf times what they run
local Bars = NS.Bars
if not Bars then return end

local IT = {}
Bars.ItemTicks = IT

IT.KEY = "aditemticks"
IT.GCD = 1.5          -- an item cooldown this short is the global cooldown, not the item's
IT.SLACK = 0.05       -- the end timer fires this long after the cooldown's end
IT.EVENTS = { "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN" }
IT.count = {}         -- [itemID] = the last plain bag count
IT.cd = {}            -- [itemID] = { start, duration, held } from the last plain cooldown read
IT.armed = false
IT.gen = 0            -- bumped by every new end timer, so a stale one does nothing
IT.timerAt = nil

local function Secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end

-- The item IDs of a comma list, in order.
function IT.ParseItems(s)
    local out = {}
    if type(s) == "number" then s = tostring(s) end
    if type(s) ~= "string" then return out end
    for n in s:gmatch("%d+") do
        local id = tonumber(n)
        if id and id > 0 then out[#out + 1] = id end
    end
    return out
end

-- The bar's marks as { items, amount }, only the ones with an item and an amount.
function IT.MarksOf(rec)
    local Store, S = NS.Store, NS.Schema
    if not (rec and Store and S and rec.barKind == "resource") then return nil end
    local n = math.min(tonumber(Store.Resolve(rec, "ticks", "itemMarkCount")) or 0, S.ITEM_MARK_SLOTS or 4)
    local out
    for k = 1, n do
        local suf = (k == 1) and "" or tostring(k)
        local items = IT.ParseItems(Store.Resolve(rec, "ticks", "itemMarkItems" .. suf))
        local amount = tonumber(Store.Resolve(rec, "ticks", "itemMarkAmount" .. suf)) or 0
        if #items > 0 and amount > 0 then
            out = out or {}
            out[#out + 1] = { items = items, amount = amount,
                icon = Store.Resolve(rec, "ticks", "itemMarkIcon" .. suf) == true,
                always = Store.Resolve(rec, "ticks", "itemMarkAlways" .. suf) == true }
        end
    end
    return out
end

-- Marks draw inside the Ticks section, so they follow its switch.
function IT.Wants(rec)
    local Store = NS.Store
    if not (Store and rec and Store.Resolve(rec, "ticks", "ticksShow") == true) then return false end
    return IT.MarksOf(rec) ~= nil
end

function IT.Count(id)
    local c = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, false, true)
    if not Secret(c) and type(c) == "number" then IT.count[id] = c end
    return IT.count[id] or 0
end

-- start, duration, held (a cooldown that waits for something, such as combat's end)
function IT.Cooldown(id)
    local s, d, en
    if C_Container and C_Container.GetItemCooldown then
        s, d, en = C_Container.GetItemCooldown(id)
    elseif GetItemCooldown then
        s, d, en = GetItemCooldown(id)
    end
    if Secret(s) or Secret(d) or Secret(en) then
        local c = IT.cd[id]
        if c then return c[1], c[2], c[3] end
        return 0, 0, false
    end
    s, d = tonumber(s) or 0, tonumber(d) or 0
    local held = (en == 0 or en == false)
    if d <= IT.GCD then s, d = 0, 0 end
    IT.cd[id] = { s, d, held }
    return s, d, held
end

-- Ready when one of its items is in the bags and off cooldown (the third
-- return: the first such item); else the soonest end among the owned ones
-- still cooling down.
function IT.MarkReady(mark, now)
    local soon
    for _, id in ipairs(mark.items) do
        if IT.Count(id) > 0 then
            local s, d, held = IT.Cooldown(id)
            if not held then
                if d <= 0 or s + d <= now then return true, nil, id end
                local e = s + d
                if not soon or e < soon then soon = e end
            end
        end
    end
    return false, soon
end

-- The picture of a mark that is not ready: the first of its items in the
-- bags, else the first one listed.
function IT.ShownItem(mark)
    for _, id in ipairs(mark.items) do
        if IT.Count(id) > 0 then return id end
    end
    return mark.items[1]
end

-- which marks of the bar are up ("1,0" = first up, second down; one with an
-- icon names its item, so a swap to the next item draws again) and the soonest end.
-- An Always show mark that is not ready names its grey item too ("0:id").
function IT.State(rec, now)
    local marks = IT.MarksOf(rec)
    if not marks then return nil, "", nil end
    local sig, soon = {}, nil
    for i, m in ipairs(marks) do
        local ok, e, id = IT.MarkReady(m, now)
        if not ok and m.always then id = IT.ShownItem(m) end
        m.ready, m.id = ok, id
        if ok then
            sig[i] = m.icon and tostring(id) or "1"
        else
            sig[i] = (m.always and m.icon) and ("0:" .. tostring(id)) or "0"
        end
        if e and (not soon or e < soon) then soon = e end
    end
    return marks, table.concat(sig, ","), soon
end

-- One timer for the soonest cooldown end; a later end waits for the next pass.
function IT.WantTimer(at, now)
    if not at then return end
    if IT.timerAt and IT.timerAt > now and IT.timerAt <= at + 0.01 then return end
    IT.gen = IT.gen + 1
    local g = IT.gen
    IT.timerAt = at
    C_Timer.After(math.max(IT.SLACK, at - now + IT.SLACK), function()
        if g ~= IT.gen then return end
        IT.timerAt = nil
        IT.Relay()
    end)
end

function IT.Arm()
    if IT.armed then return end
    local K = Bars.Kit
    if not (K and K.SafeOn) then return end
    IT.armed = true
    for _, ev in ipairs(IT.EVENTS) do
        K.SafeOn(ev, IT.KEY, function() NS.Events.Coalesce(IT.KEY, IT.Relay) end)
    end
end

function IT.Disarm()
    if not IT.armed then return end
    IT.armed = false
    for _, ev in ipairs(IT.EVENTS) do NS.Events.Off(ev, IT.KEY) end
    IT.gen = IT.gen + 1
    IT.timerAt = nil
end

-- Appends the bar's ready marks (and Always show ones) to out as fractions of
-- range: (max - amount) / max.
function IT.Fractions(entry, range, out)
    local rec = entry and entry.rec
    if not IT.Wants(rec) then
        if IT.armed then IT.Sync() end
        return out
    end
    IT.Arm()
    local now = GetTime()
    local marks, sig, soon = IT.State(rec, now)
    entry.itemSig = sig
    IT.WantTimer(soon, now)
    if not (marks and type(range) == "number" and range > 0) then return out end
    for _, m in ipairs(marks) do
        if (m.ready or m.always) and m.amount < range then out[#out + 1] = (range - m.amount) / range end
    end
    return out
end

-- The ready marks with Show its icon on, appended to the bar's cost icons
-- (AD_Bars LayoutCostIcons draws both): the item's picture, its mark's place
-- and the share of the power it stays lit up to. An Always show mark that is
-- not ready comes as off = true: its grey copy alone, never fed the power.
function IT.Icons(entry, range, out)
    local rec = entry and entry.rec
    if not (type(range) == "number" and range > 0 and IT.Wants(rec)) then return out end
    local marks = IT.State(rec, GetTime())
    for _, m in ipairs(marks) do
        if m.icon and (m.ready or m.always) and m.amount < range then
            local frac = (range - m.amount) / range
            local tex = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(m.id)
            out = out or {}
            if m.ready then
                out[#out + 1] = { tex = tex or 134400, frac = frac, litTo = frac }
            else
                out[#out + 1] = { tex = tex or 134400, frac = frac, off = true }
            end
        end
    end
    return out
end

-- Events stay armed only while a live resource bar shows item marks.
function IT.Sync()
    local K = Bars.Kit
    local any = false
    if K and K.ForEach then
        K.ForEach("resource", function(e) if IT.Wants(e.rec) then any = true end end)
    end
    if not any then IT.Disarm() end
    return any
end

-- A bag or cooldown change: the bars whose marks came or went lay their ticks again.
function IT.Relay()
    local K = Bars.Kit
    if not (K and K.ForEach and K.LayoutTicks) then return end
    local any, now = false, GetTime()
    K.ForEach("resource", function(e)
        if not IT.Wants(e.rec) then return end
        any = true
        local _, sig, soon = IT.State(e.rec, now)
        IT.WantTimer(soon, now)
        if e.itemSig ~= sig then
            e.itemSig = sig
            K.LayoutTicks(e)
        end
    end)
    if not any then IT.Disarm() end
end
