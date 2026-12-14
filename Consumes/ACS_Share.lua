local ADDON, NS = ...

local D = NS.Data
local S = {}
NS.Share = S

-- A list as one line of plain text, short enough to paste anywhere:
--   ACS1:Kill night|13512:t120;250343:t30d;13452,250337:t30d;250937:p2;6948:f1
-- Each item: its ID, then the IDs that count for it, then the amount: tN lasts N minutes (d: again after a death,
-- xN: N at a time, cN: carry N for the night), pN so many a pull, fN carry N, gN carry N charges (fN on an item with
-- charges is N whole ones). Last, only when the line's tag is not its item's own: :d Damage, :u Utility, :f Defensive.
local HEAD = "ACS1:"
local TAG_OUT = { damage = "d", utility = "u", defensive = "f" }
local TAG_IN = { d = "damage", u = "utility", f = "defensive" }

local function Amount(l)
    if l.rule == "time" then
        return "t" .. (l.mins or 60) .. (l.death and "d" or "") .. ((l.each or 1) > 1 and ("x" .. l.each) or "")
            .. (l.carry and ("c" .. l.carry) or "")
    end
    if l.rule == "pull" then return "p" .. (l.n or 0) end
    return (D.CHARGES[l.item] and "g" or "f") .. (l.n or 0)
end
S.Amount = Amount

function S.Export(list)
    if not list then return "" end
    local parts = {}
    for _, l in ipairs(list.lines) do
        local ids = { tostring(l.item) }
        for _, a in ipairs(l.also or {}) do ids[#ids + 1] = tostring(a) end
        parts[#parts + 1] = table.concat(ids, ",") .. ":" .. Amount(l) .. (TAG_OUT[l.tag] and (":" .. TAG_OUT[l.tag]) or "")
    end
    local name = list.name:gsub("[|:;\r\n]", " ")
    return HEAD .. name .. "|" .. table.concat(parts, ";")
end

local function Whole(s, lo, hi)
    local v = tonumber(s)
    if not v or v ~= math.floor(v) or v < lo or v > hi then return nil end
    return v
end

-- the list a string holds, not yet saved: { name, lines }, or nil and why not
function S.Decode(text)
    if type(text) ~= "string" then return nil, "Paste a list first." end
    -- the game's text boxes double every bar a player types or pastes
    local s = text:gsub("%s*[\r\n]+%s*", ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("||", "|")
    if s == "" then return nil, "Paste a list first." end
    if s:sub(1, #HEAD) ~= HEAD then return nil, "That is not a Consume Planner list." end
    local name, body = s:sub(#HEAD + 1):match("^([^|]*)|(.*)$")
    if not name then return nil, "The list is cut short." end
    local lines, seen = {}, {}
    for part in body:gmatch("[^;]+") do
        local ids, amount = part:match("^([%d,]+):(%a%d+d?[xc%d]*)$")
        local tag = ""
        if not ids then ids, amount, tag = part:match("^([%d,]+):(%a%d+d?[xc%d]*):(%a)$") end
        if not ids or (tag ~= "" and not TAG_IN[tag]) then return nil, ("Item %d is not readable."):format(#lines + 1) end
        local line, also = { tag = TAG_IN[tag] }, {}
        for id in ids:gmatch("%d+") do
            local v = Whole(id, 1, 9999999)
            if not v then return nil, ("Item %d has a bad item ID."):format(#lines + 1) end
            if not line.item then line.item = v elseif v ~= line.item and #also < D.LIMITS.also then also[#also + 1] = v end
        end
        if seen[line.item] then return nil, ("Item %d is on the list twice."):format(#lines + 1) end
        seen[line.item] = true
        if #also > 0 then line.also = also end
        local kind, num, d, rest = amount:match("^(%a)(%d+)(d?)(.*)$")
        local each, carry
        if kind == "t" and rest ~= "" then
            each = rest:match("x(%d+)")
            carry = rest:match("c(%d+)")
            local again = (each and ("x" .. each) or "") .. (carry and ("c" .. carry) or "")
            if again ~= rest then return nil, ("Item %d has an unknown amount."):format(#lines + 1) end
        end
        if kind == "t" then
            line.rule, line.mins, line.death = "time", Whole(num, 1, D.LIMITS.mins), d == "d"
            if not line.mins then return nil, ("Item %d lasts too long."):format(#lines + 1) end
            if each then
                line.each = Whole(each, 2, D.LIMITS.each)
                if not line.each then return nil, ("Item %d has too many at a time."):format(#lines + 1) end
            end
            if carry then
                line.carry = Whole(carry, 1, D.LIMITS.n)
                if not line.carry then return nil, ("Item %d has too large a count."):format(#lines + 1) end
            end
        elseif (kind == "p" or kind == "f" or kind == "g") and d == "" and rest == "" then
            line.rule, line.n = kind == "p" and "pull" or "fixed", Whole(num, 0, D.LIMITS.n)
            if kind == "f" and line.n then line.n = line.n * (D.CHARGES[line.item] or 1) end
            if not line.n then return nil, ("Item %d has too large a count."):format(#lines + 1) end
        else
            return nil, ("Item %d has an unknown amount."):format(#lines + 1)
        end
        lines[#lines + 1] = line
        if #lines > D.LIMITS.lines then return nil, ("At most %d items on a list."):format(D.LIMITS.lines) end
    end
    return { name = name, lines = lines }
end

-- a new list from a string: the list, or nil and why not
function S.Import(text)
    local t, why = S.Decode(text)
    if not t then return nil, why end
    return NS.Core.NewList(t.name, t.lines)
end
