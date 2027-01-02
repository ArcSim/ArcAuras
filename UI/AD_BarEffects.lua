-- AD_BarEffects: the bar editor's Effects tab. A list of triggers down the left (the page's lead
-- column), the picked trigger's head and its blocks on the right, + Add a trigger under the list.
-- A trigger is a sub-tab of the Effects tab: its rows stay the bar editor's own blocks.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end
local AT, Store = NS.AT, NS.Store
local COL = AT.COL
local Tr = AT.Tr

local BX = {}
Options.BarEffects = BX

-- the icon Effects tab's measures (the board's px / 1.17): the list, a row at
-- its least, + Add a trigger, a trigger's small bar and the text after it
BX.SIDE_W, BX.GAP = 224, 10
BX.ROW_H, BX.ADD_H, BX.CELLS_W, BX.CELLS_H = 48, 26, 44, 12
BX.TEXT_X = 10 + BX.CELLS_W + 9
-- a row's name line, chip line, the gap between chip lines, its top and bottom padding
BX.NAME_LH, BX.CHIP_LH, BX.CHIP_GAP_Y, BX.ROW_PAD_Y = 15, 14, 2, 7
-- title strip, the head at its least, folder tabs (idle, open), a card's
-- strip, the panel's inset, the room under a card's last row
BX.STRIP_H, BX.HEAD_H, BX.TAB_H, BX.TAB_ON_H, BX.CARD_STRIP, BX.PAD, BX.CARD_FOOT = 22, 38, 23, 26, 26, 10, 6
-- a resource bar's state: its head with a line under the name, its strip's first height
BX.HEAD_H2, BX.STATE_H = 45, 60
-- the page's 18 between sections: 10 under the head, none under the tab
BX.GAP_FIX, BX.GAP_TAB = 8, 18
BX.TAB = "Effects"

local function R(r, section, field) return Store.Resolve(r, section, field) end
local function On(r, section, field) return R(r, section, field) == true end
-- each stack has a colour of its own: no steps
local function EachOn(r)
    local S = NS.Schema
    return S ~= nil and S.EachStackOn ~= nil and S.EachStackOn(r) and On(r, "stackcolors", "scEnabled")
end
-- stack i's colour then, the fill's while it has none
local function EachColor(r, i)
    return NS.Schema.StackList(R(r, "stackcolors", "scEachColors"))[i] or R(r, "fill", "color")
end

-- the steps of a saved band list, in their own colours; fmt words each value
local function Steps(r, section, prefix, count, unit, fmt)
    local out = {}
    local n = tonumber(R(r, section, count)) or 1
    for i = 2, 1 + n do
        local v = tonumber(R(r, section, prefix .. i .. "Value"))
        if v and v > 0 then
            local text = string.format("%g", v) .. (unit or "")
            if fmt then text = Tr(fmt):format(text) end
            out[#out + 1] = { text = text, color = R(r, section, prefix .. i .. "Color"), v = v }
        end
    end
    return out
end
BX.Steps = Steps

-- A trigger's small bar in the list: its last step's colour, else the bar's.
function BX.MiniColor(r, sub)
    local d = BX.Def(sub)
    local list = d.chips and d.chips(r)
    local last = type(list) == "table" and list[#list]
    return (last and last.color) or R(r, "fill", "color") or COL.arc
end

-- a glow that is on, or one with an aura or a spell picked
local function HasGlow(r)
    for k = 1, (NS.Schema and NS.Schema.BAR_GLOW_SLOTS) or 3 do
        if On(r, "glows", "barGlow" .. (k > 1 and k or "")) then return true end
    end
    local G = r.driver and r.driver.glows
    return type(G) == "table" and next(G) ~= nil
end
local function HasFade(r)
    local c = r.c or {}
    return next(c.fadeWhen or {}) ~= nil or next(c.showWhen or {}) ~= nil
        or c.rangeMode ~= nil or c.fadeTint ~= nil
end

-- A trigger: a sub-tab's words, whether it does something (it lists itself
-- then), its line of chips, and the fields Remove trigger turns off.
BX.TRIGGERS = {
    ["Stacks"] = { when = "Colors the bar at each stack count", line = "Colors the bar at each stack count",
        strip = "at each stack count", strips = { glow = "from a stack count on" },
        on = function(r) return On(r, "stackcolors", "scEnabled") or On(r, "stackcolors", "maxColorEnabled") end,
        chips = function(r)
            local out = EachOn(r) and { { text = Tr("Each stack"), color = EachColor(r, 1) } }
                or Steps(r, "stackcolors", "sc", "scCount", nil, "From %s")
            if On(r, "stackcolors", "maxColorEnabled") then
                out[#out + 1] = { text = Tr("Max stacks"), color = R(r, "stackcolors", "maxColor") }
            end
            return out
        end,
        off = { { "stackcolors", "scEnabled" }, { "stackcolors", "maxColorEnabled" } } },
    ["Points"] = { when = "Colors each point by its place", line = "Colors each point by its place",
        on = function(r) return On(r, "stackcolors", "scEnabled") end,
        chips = function(r)
            if EachOn(r) then return { { text = Tr("Each stack"), color = EachColor(r, 1) } } end
            return Steps(r, "stackcolors", "sc", "scCount")
        end,
        off = { { "stackcolors", "scEnabled" }, { "stackcolors", "maxColorEnabled" } } },
    ["Time left"] = { when = "Colors the bar at each time left", line = "Colors the bar at each time left",
        strip = "at each time left", strips = { glow = "under a time left" },
        on = function(r) return On(r, "thresholds", "threshEnabled") end,
        chips = function(r)
            return Steps(r, "thresholds", "thresh", "threshCount", On(r, "thresholds", "threshAsSeconds") and " s" or "%", "Under %s")
        end,
        off = { { "thresholds", "threshEnabled" } } },
    ["Health"] = { when = "Colors the bar at each health percent", line = "Colors the bar at each health percent",
        on = function(r) return On(r, "healththresholds", "hpthEnabled") end,
        chips = function(r) return Steps(r, "healththresholds", "hpth", "hpthCount", "%") end,
        off = { { "healththresholds", "hpthEnabled" } } },
    ["An ability"] = { when = "While an ability is queued or after its cast", line = "While it is queued, or after its cast",
        on = function(r) return On(r, "abilcolors", "abilColorsOn") end,
        off = { { "abilcolors", "abilColorsOn" } } },
    ["Charges"] = { when = "While it recharges or has full charges", line = "Only on a spell with charges",
        on = function(r)
            return On(r, "segments", "fullColorEnabled") or On(r, "segments", "rechargeColorEnabled")
                or On(r, "segments", "chargeColorsOn")
        end,
        off = { { "segments", "fullColorEnabled" }, { "segments", "rechargeColorEnabled" }, { "segments", "chargeColorsOn" } } },
    ["Ready"] = { when = "While the spell is ready", line = "While the spell is ready",
        on = function(r) return On(r, "behavior", "hideWhenReady") or On(r, "behavior", "hideWhenFullCharges") end,
        off = { { "behavior", "hideWhenReady" }, { "behavior", "hideWhenFullCharges" } } },
    ["Not active"] = { when = "While it is not running", line = "While it is not running",
        on = function(r) return On(r, "behavior", "hideWhenInactive") or On(r, "behavior", "rangeDim") end,
        off = { { "behavior", "hideWhenInactive" }, { "behavior", "rangeDim" } } },
    ["At rest"] = { when = "While the power is full or empty", line = "Fades it while full or empty",
        on = function(r) return On(r, "behavior", "restFade") end, off = { { "behavior", "restFade" } } },
    ["Glows"] = { when = "Glows by any aura or spell", line = "Glows by any aura or spell",
        on = HasGlow, remove = function(r) BX.ClearGlows(r) end },
    ["While"] = { when = "Fades it while a condition is true", line = "Fades or shows it while a condition is true",
        on = HasFade, remove = function(r) BX.ClearWhile(r) end, tab = "When" },
    ["Windup"] = { when = "While the shot winds up or waits to fire" },
    ["Channeling"] = { when = "While you channel", line = "While you channel",
        on = function(r) return On(r, "fill", "castChannelOn") end, off = { { "fill", "castChannelOn" } } },
    ["Can't be interrupted"] = { when = "While the cast can't be interrupted", line = "While the cast can't be interrupted",
        strip = "while it can't be interrupted",
        on = function(r) return On(r, "fill", "castLockOn") end, off = { { "fill", "castLockOn" } } },
    ["Your interrupt is on cooldown"] = { when = "While your interrupt is on cooldown", line = "While your interrupt is on cooldown",
        on = function(r) return On(r, "fill", "castKickOn") end, off = { { "fill", "castKickOn" } } },
    ["Important cast"] = { when = "While the cast is an important one", line = "While the cast is an important one",
        strip = "on an important cast",
        on = function(r) return On(r, "fill", "castImpOn") end, off = { { "fill", "castImpOn" } } },
    ["Cast ended"] = { when = "When a cast is interrupted or fails", line = "When a cast is interrupted or fails",
        on = function(r) return On(r, "cast", "holdOn") end, off = { { "cast", "holdOn" } } },
    ["Which casts"] = { when = "Hides some casts", line = "Hides the casts you don't want to see",
        on = function(r) return On(r, "cast", "hideChannels") or On(r, "cast", "lockHide") or On(r, "cast", "importantOnly") end,
        off = { { "cast", "hideChannels" }, { "cast", "lockHide" }, { "cast", "importantOnly" } } },
    ["Between casts"] = { when = "While you are not casting" },
    ["Empowered stages"] = { when = "Colors each stage of an empowered cast", line = "Colors each stage of an empowered cast",
        on = function(r) return On(r, "fill", "castStageColors") end, off = { { "fill", "castStageColors" } } },
    ["Procs used"] = { when = "Colors the bar by the procs used" },
    ["Stack Pictures"] = { when = "A picture per stack count", line = "A picture per stack count",
        on = function(r) return (tonumber(R(r, "texstate", "stackBands")) or 0) > 0 end, off = { { "texstate", "stackBands", 0 } } },
    ["Time Left"] = { when = "Look or text color by time left", line = "Look or text color by time left",
        strips = { look = "A look under a time left", text = "at each time left" },
        on = function(r)
            local S = NS.Schema
            return (On(r, "texstate", "timeOn") and S.TexTimeLook(r)) or (On(r, "texstate", "timeTextOn") and S.TexTimeText(r))
        end,
        chips = function(r)
            if not (On(r, "texstate", "timeTextOn") and NS.Schema.TexTimeText(r)) then return nil end
            return Steps(r, "texstate", "timeText", "timeTextCount", " s", "Under %s")
        end,
        off = { { "texstate", "timeOn" }, { "texstate", "timeTextOn" } } },
    ["By Value"] = { when = "Shown at or above a value, or below it", line = "Shown at or above a value, or below it",
        on = function(r) return R(r, "texstate", "valShow") ~= "any" end, off = { { "texstate", "valShow", "any" } } },
}
BX.TRIGGERS["Channeling"].add = { { "fill", "castChannelOn" } }
BX.TRIGGERS["Can't be interrupted"].add = { { "fill", "castLockOn" }, { "fill", "castLockFill" } }
BX.TRIGGERS["Your interrupt is on cooldown"].add = { { "fill", "castKickOn" } }
BX.TRIGGERS["Important cast"].add = { { "fill", "castImpOn" }, { "fill", "castImpFill" } }
BX.TRIGGERS["Cast ended"].add = { { "cast", "holdOn" } }
BX.TRIGGERS["Empowered stages"].add = { { "fill", "castStageColors" } }
BX.TRIGGERS["Stack Pictures"].add = { { "texstate", "stackBands", 1 } }
-- an aura's fill or ring has no look of its own there: its text color starts
BX.TRIGGERS["Time Left"].add = function(r)
    return { { "texstate", NS.Schema.TexTimeLook(r) and "timeOn" or "timeTextOn" } }
end
BX.TRIGGERS["By Value"].add = { { "texstate", "valShow", "above" } }

-- what adding a trigger switches on (a trigger with no switch of its own has none)
for name, fields in pairs({
    ["Stacks"] = { "stackcolors", "scEnabled" }, ["Points"] = { "stackcolors", "scEnabled" },
    ["Time left"] = { "thresholds", "threshEnabled" }, ["Health"] = { "healththresholds", "hpthEnabled" },
    ["An ability"] = { "abilcolors", "abilColorsOn" }, ["Ready"] = { "behavior", "hideWhenReady" },
    ["Not active"] = { "behavior", "hideWhenInactive" }, ["At rest"] = { "behavior", "restFade" },
}) do
    BX.TRIGGERS[name].add = { fields }
end
-- Time left comes back with its fill color, whatever was taken off it before
BX.TRIGGERS["Time left"].add[2] = { "thresholds", "threshFill" }
BX.TRIGGERS["Stacks"].add[2] = { "stackcolors", "scFill" }

-- the triggers added this session and not switched on yet, per bar
BX.shown = {}
-- what the session's picks are kept under: the bar, or the bars edited
-- together (their stand-in is one object for every selection)
local function KeyOf(r)
    if r._adMulti and r._adIds then return table.concat(r._adIds, ",") end
    return r.id or r
end
local function ShownOf(r)
    local key = KeyOf(r)
    BX.shown[key] = BX.shown[key] or {}
    return BX.shown[key]
end

-- A trigger on another spell or an aura (Core\AD_ExtTriggers.lua, Bars\AD_BarTriggers.lua):
-- its sub-tab is its slot's key, "xt<k>"; the tiles that add one, "xt:spell" / "xt:aura".
function BX.XtSlot(sub)
    local n = type(sub) == "string" and tonumber(sub:match("^xt(%d+)$"))
    return n
end
local XT_DEFS = {}
local function XtDef(sub, k)
    local d = XT_DEFS[sub]
    if d then return d end
    d = { remove = function(r)
        local XT = NS.ExtTriggers
        if XT then XT.Remove(r, k) end
    end }
    XT_DEFS[sub] = d
    return d
end
BX.TRIGGERS["xt:spell"] = { line = "While another spell is ready or on cooldown" }
BX.TRIGGERS["xt:aura"] = { line = "While an aura is up or missing" }
BX.TRIGGERS["xt:while"] = { line = "While a condition is true" }
BX.TILE_NAME = { ["xt:spell"] = "A spell's cooldown", ["xt:aura"] = "An aura", ["xt:while"] = "A condition" }

-- A resource bar's saved states are triggers of their own under one sub-tab
-- (UI\AD_ResColorOptions.lua): their keys, "rs<n>" and "rsn", are its to answer for.
local function RS(sub)
    local O = Options.ResStateOptions
    return O and O.At(sub) ~= nil and O or nil
end
local function HasStates(avail)
    local O = Options.ResStateOptions
    if not (O and avail) then return nil end
    for _, s in ipairs(avail) do if s == O.SUB then return O end end
    return nil
end
-- the sub-tab a trigger's sections are built under
function BX.SubOf(sub)
    local O = RS(sub)
    return O and O.SUB or sub
end

-- where triggers take Fade when (it folds into a While trigger), the old
-- While card keeps Full opacity when and the range rule as "Fade rules"
local function Folded(r)
    local XT = NS.ExtTriggers
    return XT ~= nil and r ~= nil and XT.Takes(r) == true
end

function BX.Def(sub)
    local k = BX.XtSlot(sub)
    if k then return XtDef(sub, k) end
    return BX.TRIGGERS[sub] or {}
end

-- a trigger's name and when as drawn: a slot's own words, else the sub-tab's
function BX.Name(r, sub)
    local O = RS(sub)
    if O and r then return O.Name(r, sub) end
    local k = BX.XtSlot(sub)
    local XT = NS.ExtTriggers
    if k and XT and r then return XT.Label(r, k) end
    if sub == "While" and Folded(r) then return Tr("Fade rules") end
    return Tr(BX.TILE_NAME[sub] or sub)
end
function BX.WhenWords(r, sub)
    if RS(sub) then return RS(sub).When(sub) end
    local k = BX.XtSlot(sub)
    local XT = NS.ExtTriggers
    if k and XT and r then return XT.When(r, k) end
    if sub == "While" and Folded(r) then return Tr("Full opacity when, or a target range rule") end
    return Tr(BX.Def(sub).when or "")
end

-- a tile's line, the old While card's as its folded words where triggers take Fade when
function BX.TileLine(r, sub)
    if sub == "While" and Folded(r) then return Tr("Full opacity when, or a target range rule") end
    return Tr(BX.Def(sub).line or "")
end

function BX.IsListed(r, sub)
    if ShownOf(r)[sub] then return true end
    local d = BX.Def(sub)
    if d.on then return d.on(r) == true end
    return true
end

-- The listed triggers, the ones that can move in the bar's saved order (the
-- others keep their places). A resource bar's states come first, as saved.
function BX.Listed(r, avail)
    local O = HasStates(avail)
    local out = O and O.Keys(r) or {}
    for _, s in ipairs(avail) do
        if not (O and s == O.SUB) and BX.IsListed(r, s) then out[#out + 1] = s end
    end
    local ord = BX.Orderable(r, avail)
    if #ord < 2 or O then return out end
    local moves = {}
    for _, s in ipairs(ord) do moves[s] = true end
    local seq, k = Store.BarFxSeq(r, ord), 0
    for i, s in ipairs(out) do
        if moves[s] then
            k = k + 1
            out[i] = seq[k]
        end
    end
    return out
end

-- Order: the triggers whose order changes the picture, top first in their
-- default order: an aura stack bar's Time left and Stacks (a time band and a
-- stack colour both paint its fill, the higher one wins), a cast bar's colors
-- (Store.CastFxSeq), and a resource bar's states, Normal always last.
function BX.Orderable(r, avail)
    local O = HasStates(avail)
    if O and r and not r._adMulti then
        local keys = O.Keys(r)
        keys[#keys] = nil
        return #keys > 1 and keys or {}
    end
    if not r or r._adMulti then return {} end
    local have = {}
    if avail then for _, s in ipairs(avail) do have[s] = true end end
    if r.barKind == "cast" then
        local F, XT, out = Store.CAST_FX, NS.ExtTriggers, {}
        local function Take(s)
            if (not avail or have[s]) and BX.IsListed(r, s) then out[#out + 1] = s end
        end
        Take(F.lock)
        if XT and XT.Takes(r) then for _, k in ipairs(XT.Order(r)) do Take(XT.Key(k)) end end
        Take(F.kick)
        Take(F.important)
        Take(F.stages)
        Take(F.time)
        Take(F.channel)
        return #out > 1 and out or {}
    end
    if r.barKind ~= "aura" or r.barMode ~= "stack" then return {} end
    for _, s in ipairs({ "Time left", "Stacks" }) do
        if (avail and not have[s]) or not BX.IsListed(r, s) then return {} end
    end
    return { "Time left", "Stacks" }
end

-- the order with sub moved one step (dir "up" / "down"), or nil where it cannot go
function BX.MoveSeq(r, sub, dir, avail)
    local ord = BX.Orderable(r, avail)
    if #ord < 2 then return nil end
    local seq = Store.BarFxSeq(r, ord)
    local i
    for n, s in ipairs(seq) do if s == sub then i = n end end
    if not i then return nil end
    local j = i + ((dir == "up") and -1 or 1)
    if not seq[j] then return nil end
    seq[i], seq[j] = seq[j], seq[i]
    return seq
end
function BX.CanMove(r, sub, dir, avail)
    if RS(sub) then return RS(sub).CanMove(r, sub, dir == "up" and -1 or 1) end
    return BX.MoveSeq(r, sub, dir, avail) ~= nil
end
-- one step up or down; the order is written whole. secs: the open trigger
-- stays the open one where its key is its place.
function BX.Move(r, sub, dir, avail, secs)
    local O = RS(sub)
    if O then
        if not BX.CanMove(r, sub, dir) then return false end
        local open = O.Move(r, sub, dir == "up" and -1 or 1, secs and secs[BX.TAB])
        if secs then secs[BX.TAB] = open end
        return true
    end
    local seq = BX.MoveSeq(r, sub, dir, avail)
    if not seq then return false end
    Store.SetOverride(r, "fill", "fxOrder", table.concat(seq, ","))
    -- the spell and aura triggers' own order moves with it
    local xts = {}
    for _, s in ipairs(seq) do xts[#xts + 1] = BX.XtSlot(s) end
    if #xts > 0 then NS.ExtTriggers.WriteOrder(r, xts) end
    Store.Dirty("style", r.id)
    return true
end

-- Effects: Time left, Stacks and two of a cast bar's triggers take the ones
-- BX.FX_OF lists. Every other trigger has one tab of its own and no effects to add.
BX.FX_WORD = { fill = "Fill color", text = "Text color", look = "Look", alpha = "Opacity", glow = "Glow",
    mark = "Cost mark", border = "Border color" }
-- a trigger slot's effects, their switches and the words on their strips
BX.XT_FX = { { fx = "alpha", on = "AlphaOn" }, { fx = "fill", on = "FillOn" }, { fx = "glow", on = "Glow" } }
BX.XT_STRIP = { alpha = "Opacity while it holds", fill = "Fill color while it holds", glow = "Glow while it holds" }
-- the effects slot k can take: no opacity on an aura (it would need the bar
-- inside the game's button), no fill colour without a fill of the bar's own
function BX.XtCan(r, k, fx)
    local XT = NS.ExtTriggers
    local BT = NS.Bars and NS.Bars.Triggers
    local kind = XT and XT.Kind(r, k)
    -- a While trigger's opacity is the conditions' fade
    if fx == "alpha" then return kind == "spell" or kind == "while" end
    if fx == "fill" then return BT ~= nil and BT.FillOK(r) end
    return true
end
-- those triggers' effects: the switch each one is, and the bars that take it
-- (Time left's glow rides the game's button, so an aura bar's alone; a bar
-- with no border has none to color)
BX.FX_OF = {
    ["Time left"] = { section = "thresholds", { fx = "fill", on = "threshFill" }, { fx = "text", on = "threshText" },
        { fx = "glow", on = "threshGlow", ok = function(r) return r.barKind == "aura" end } },
    ["Stacks"] = { section = "stackcolors", { fx = "fill", on = "scFill" }, { fx = "text", on = "scText" },
        { fx = "glow", on = "scGlow" } },
    ["Can't be interrupted"] = { section = "fill", { fx = "fill", on = "castLockFill" },
        { fx = "border", on = "castLockBorder", ok = function(r) return R(r, "look", "borderEnabled") ~= false end } },
    ["Important cast"] = { section = "fill", { fx = "fill", on = "castImpFill" }, { fx = "glow", on = "castImpGlow" } },
    ["Time Left"] = { section = "texstate", { fx = "look", on = "timeOn", ok = function(r) return NS.Schema.TexTimeLook(r) end },
        { fx = "text", on = "timeTextOn", ok = function(r) return NS.Schema.TexTimeText(r) end } },
}
local function FxOf(r, sub, fx)
    for _, d in ipairs(BX.FX_OF[sub] or {}) do
        if d.fx == fx and (not d.ok or d.ok(r)) then return d, BX.FX_OF[sub].section end
    end
end
-- the effects a trigger has, in tab order; nil for a trigger with one fixed tab
function BX.Effects(r, sub)
    if RS(sub) then return RS(sub).Effects(r, sub) end
    local k = BX.XtSlot(sub)
    if k then
        local out = {}
        for _, d in ipairs(BX.XT_FX) do
            if BX.XtCan(r, k, d.fx) and R(r, "states", "xt" .. k .. d.on) == true then out[#out + 1] = d.fx end
        end
        return out
    end
    local of = BX.FX_OF[sub]
    if not of then return nil end
    local out = {}
    for _, d in ipairs(of) do
        local v = R(r, of.section, d.on)
        -- the fill is on unless it was taken off
        if (v == true or (d.fx == "fill" and v ~= false)) and (not d.ok or d.ok(r)) then out[#out + 1] = d.fx end
    end
    return out
end
-- what + Add effect offers: the effects it can take and has not
function BX.Missing(r, sub)
    if RS(sub) then return RS(sub).Missing(r, sub) end
    local k = BX.XtSlot(sub)
    if k then
        local out, have = {}, {}
        for _, e in ipairs(BX.Effects(r, sub)) do have[e] = true end
        for _, d in ipairs(BX.XT_FX) do
            if not have[d.fx] and BX.XtCan(r, k, d.fx) then out[#out + 1] = d.fx end
        end
        return out
    end
    local out, have = {}, {}
    for _, e in ipairs(BX.Effects(r, sub) or {}) do have[e] = true end
    for _, d in ipairs(BX.FX_OF[sub] or {}) do
        if not have[d.fx] and (not d.ok or d.ok(r)) then out[#out + 1] = d.fx end
    end
    return out
end

-- the open effect tab per bar and trigger, for the session
BX.fxPick = {}
local function PickOf(r)
    local key = KeyOf(r)
    BX.fxPick[key] = BX.fxPick[key] or {}
    return BX.fxPick[key]
end
-- the open tab: the picked effect while it is there, else the first one;
-- "look" on a trigger with one tab, nil while it has none
function BX.FxOpen(r, sub)
    local list = BX.Effects(r, sub)
    if not list then return "look" end
    local O = RS(sub)
    local want
    if O then want = O.PickOf(r, sub) else want = PickOf(r)[sub] end
    for _, e in ipairs(list) do if e == want then return e end end
    return list[1]
end
function BX.PickFx(r, sub, fx)
    if RS(sub) then return RS(sub).PickFx(r, sub, fx) end
    PickOf(r)[sub] = fx
end

function BX.AddEffect(r, sub, fx)
    if RS(sub) then
        RS(sub).AddEffect(r, sub, fx)
        BX.PickFx(r, sub, fx)
        return
    end
    local k = BX.XtSlot(sub)
    if k then
        for _, d in ipairs(BX.XT_FX) do
            if d.fx == fx then Store.SetOverride(r, "states", "xt" .. k .. d.on, true) end
        end
        BX.PickFx(r, sub, fx)
        Store.Dirty("style", r.id)
        return
    end
    local d, section = FxOf(r, sub, fx)
    if d then
        Store.SetOverride(r, section, d.on, true)
        -- a new glow starts at the bar's own maximum
        local B = NS.Bars
        if d.on == "scGlow" and B and B.MaxStacksFor and not r._adMulti then
            Store.SetOverride(r, section, "scGlowFrom", math.max(1, math.min(99, tonumber(B.MaxStacksFor(r)) or 5)))
        end
    end
    BX.PickFx(r, sub, fx)
    Store.Dirty("style", r.id)
end

-- Takes an effect off a trigger; its last one takes the trigger off the list.
-- True when the trigger went.
function BX.RemoveEffect(r, sub, fx, secs, avail)
    if RS(sub) then
        RS(sub).RemoveEffect(r, sub, fx)
        return false
    end
    -- a trigger slot keeps its place with no effect left
    local k = BX.XtSlot(sub)
    if k then
        for _, d in ipairs(BX.XT_FX) do
            if d.fx == fx then Store.SetOverride(r, "states", "xt" .. k .. d.on, nil) end
        end
        Store.Dirty("style", r.id)
        return false
    end
    local list = BX.Effects(r, sub) or {}
    local others = 0
    for _, e in ipairs(list) do if e ~= fx then others = others + 1 end end
    if others == 0 then
        -- its own switch too: the trigger added again starts with its fill color
        local last, sec = FxOf(r, sub, fx)
        if last and fx ~= "fill" then Store.SetOverride(r, sec, last.on, false) end
        BX.Remove(r, sub, secs, avail)
        Store.Dirty("style", r.id)
        return true
    end
    local d, section = FxOf(r, sub, fx)
    if d then Store.SetOverride(r, section, d.on, false) end
    Store.Dirty("style", r.id)
    return false
end

function BX.Offered(r, avail)
    local O = HasStates(avail)
    local out = O and r and O.Offered(r) or {}
    for _, s in ipairs(avail) do
        if not (O and s == O.SUB) and not BX.IsListed(r, s) and not BX.XtSlot(s) then out[#out + 1] = s end
    end
    -- a trigger on another spell or an aura, while a slot is free
    local XT = NS.ExtTriggers
    if XT and r and XT.Takes(r) and #XT.Order(r) < XT.SLOTS then
        out[#out + 1] = "xt:spell"
        if XT.TakesAura(r) then out[#out + 1] = "xt:aura" end
        out[#out + 1] = "xt:while"
    end
    return out
end

BX.picking = false

local function Walking()
    local S = Options.Search
    return S ~= nil and S.indexing == true
end

-- A trigger listed for the session though it is off.
local function Keep(r, sub)
    if not BX.IsListed(r, sub) then ShownOf(r)[sub] = true end
end
-- A search jump to a trigger: it lists, and an open picker gives way to it.
function BX.Show(r, sub)
    Keep(r, sub)
    BX.picking = false
end

-- The open trigger follows what exists: one left open on another bar opens
-- here only if this bar has it; with nothing listed the picker opens.
function BX.Normalize(r, avail, secs)
    local walking = Walking()
    -- an open picker belongs to the bar it opened on
    local who = KeyOf(r)
    local other = BX.pickFor ~= who
    if other then BX.picking = false end
    -- the search's walk is no visit: the bar opened next is a new one
    BX.pickFor = nil
    if not walking then BX.pickFor = who end
    local cur = secs[BX.TAB]
    local known = false
    for _, s in ipairs(avail) do if s == cur then known = true end end
    if known and other and not walking and not BX.IsListed(r, cur) then known = false end
    local O = HasStates(avail)
    if O and (cur == O.SUB or not known) then
        -- the place open on another bar means nothing here
        if other or not O.Live(r, cur) then cur = O.Home(r) end
        O.sel[who] = O.At(cur)
        secs[BX.TAB] = cur
    elseif known then
        -- switched off by its own row, it stays listed while its bar is open
        if not walking then Keep(r, cur) end
    else
        cur = BX.Listed(r, avail)[1]
        secs[BX.TAB] = cur
    end
    if cur == nil then BX.picking = true end
    return cur
end

-- The blocks ask before the list is laid: the first one to ask settles the
-- open trigger, and asks again only for another bar or another pick.
function BX.Ensure(r, availFn, secs)
    local who = KeyOf(r)
    local cur = secs[BX.TAB]
    local walking = Walking()
    if cur ~= nil and BX.okFor == who and BX.okSub == cur and BX.okWalk == walking
        and (not RS(cur) or RS(cur).Live(r, cur)) then return end
    BX.Normalize(r, availFn(BX.TAB), secs)
    BX.okFor, BX.okSub, BX.okWalk = who, secs[BX.TAB], walking
end

function BX.Add(r, sub, secs)
    local O = Options.ResStateOptions
    if O and O.TILES[sub] then
        secs[BX.TAB] = O.Add(r, sub) or secs[BX.TAB]
        BX.picking = false
        return
    end
    local kind = type(sub) == "string" and sub:match("^xt:(%a+)$")
    if kind then
        -- on a free slot, on top, open, its list open
        local XT = NS.ExtTriggers
        local key = XT and XT.Add(r, kind)
        if key then
            secs[BX.TAB] = key
            local XU = Options.ExtTriggersUI
            if XU and XU.WantPicker then XU.WantPicker(r, key) end
        end
        BX.picking = false
        return
    end
    ShownOf(r)[sub] = true
    local add = BX.Def(sub).add or {}
    if type(add) == "function" then add = add(r) end
    for _, f in ipairs(add) do
        local v = f[3]
        if v == nil then v = true end
        Store.SetOverride(r, f[1], f[2], v)
    end
    secs[BX.TAB] = sub
    BX.picking = false
end

-- Takes a trigger off the list: its switches off, nothing else forgotten.
function BX.Remove(r, sub, secs, avail)
    if RS(sub) then
        secs[BX.TAB] = RS(sub).Remove(r, sub)
        return
    end
    ShownOf(r)[sub] = nil
    -- a trigger with rows and no switch: its own file clears them
    if BX.Def(sub).remove then BX.Def(sub).remove(r) end
    for _, f in ipairs(BX.Def(sub).off or {}) do
        local v = f[3]
        if v == nil then v = false end
        Store.SetOverride(r, f[1], f[2], v)
    end
    if r.barKind == "cast" then Store.DropBarFx(r, sub) end
    secs[BX.TAB] = nil
    secs[BX.TAB] = BX.Listed(r, avail)[1]
end

function BX.Removable(sub)
    if RS(sub) then return RS(sub).At(sub) > 0 end
    return BX.Def(sub).off ~= nil or BX.Def(sub).remove ~= nil
end

-- A trigger whose Remove deletes rows asks first; one that only switches off
-- can be added back as it was.
-- A section of a trigger's panel: titled, a card, or a block drawn with no title.
function BX.InPanel(sec, fxSec)
    return sec ~= fxSec and (sec.boxed or sec.fxBlock or sec.card) and true or false
end

-- ... of the open trigger's
function BX.IsBlock(sec, fxSec)
    if not BX.InPanel(sec, fxSec) then return false end
    return sec.box:IsShown() and (sec.visibleFn == nil or sec.visibleFn() == true)
end

BX.POPUP = "ARCAURAS_REMOVE_TRIGGER"
function BX.AskRemove(sub, done)
    if not BX.Def(sub).remove then
        done()
        return
    end
    StaticPopupDialogs[BX.POPUP] = StaticPopupDialogs[BX.POPUP] or {
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    local d = StaticPopupDialogs[BX.POPUP]
    d.text = Tr("Delete every row of %s? This can't be undone."):format(Tr(sub))
    d.button1, d.button2 = Tr("Delete"), CANCEL
    d.OnAccept = done
    StaticPopup_Show(BX.POPUP)
end

-- a fixed tab's glyph: While's rules are a When (the icon tab's funnel)
function BX.FixedGlyph(sub) return BX.Def(sub).tab == "When" and "when" or "look" end

-- A trigger's chips in the list: each effect's glyph and word, then its steps
-- with their colours. A trigger with one fixed tab shows that tab's word.
function BX.ChipsOf(r, sub)
    if RS(sub) then return RS(sub).Chips(r, sub) end
    local out = {}
    local list = BX.Effects(r, sub)
    if list then
        for _, e in ipairs(list) do out[#out + 1] = { fx = e, text = Tr(BX.FX_WORD[e]) } end
        if #list == 0 then return out end
    else
        out[1] = { fx = BX.FixedGlyph(sub), text = Tr(BX.Def(sub).tab or "Look") }
    end
    local d = BX.Def(sub)
    local steps = d.chips and d.chips(r)
    for _, c in ipairs(type(steps) == "table" and steps or {}) do out[#out + 1] = c end
    return out
end

-- A trigger's small bar: the bar as its last step paints it, whole, since a
-- step recolours the whole bar (Time left: the shortest step, Stacks: the
-- highest). A bar coloured by position keeps each cell's own colour.
function BX.Cells(r, sub)
    if RS(sub) then return RS(sub).Cells(r, sub) end
    local fill = R(r, "fill", "color") or COL.arc
    local out = {}
    if sub == "Time left" then
        local best
        if R(r, "thresholds", "threshFill") ~= false then
            for _, s in ipairs(Steps(r, "thresholds", "thresh", "threshCount")) do
                if not best or s.v < best.v then best = s end
            end
        end
        for i = 1, 10 do out[i] = (best and best.color) or fill end
        return out
    end
    -- its steps color the text alone
    if sub == "Time Left" then
        for i = 1, 10 do out[i] = fill end
        return out
    end
    if sub == "Stacks" then
        local B = NS.Bars
        local M = tonumber(B and B.MaxStacksFor and B.MaxStacksFor(r)) or 10
        if R(r, "stackcolors", "scFill") == false then
            for i = 1, 10 do out[i] = fill end
            return out
        end
        local steps = EachOn(r) and {} or Steps(r, "stackcolors", "sc", "scCount")
        local maxC = On(r, "stackcolors", "maxColorEnabled") and R(r, "stackcolors", "maxColor")
        if EachOn(r) then
            for i = 1, 10 do
                local s = math.max(1, math.floor(i * M / 10 + 0.5))
                out[i] = (maxC and s >= M and maxC) or EachColor(r, s) or fill
            end
            return out
        end
        if not (r.barKind == "aura" and B and B.StackSegmented and B.StackSegmented(r)) then
            local best
            for _, x in ipairs(steps) do
                if not best or x.v > best.v then best = x end
            end
            for i = 1, 10 do out[i] = maxC or (best and best.color) or fill end
            return out
        end
        for i = 1, 10 do
            local s, best = math.floor(i * M / 10 + 0.5), nil
            for _, x in ipairs(steps) do
                if s >= x.v and (not best or x.v > best.v) then best = x end
            end
            out[i] = (maxC and s >= M and maxC) or (best and best.color) or fill
        end
        return out
    end
    local c = BX.MiniColor(r, sub)
    local k = BX.XtSlot(sub)
    if k and R(r, "states", "xt" .. k .. "FillOn") == true then c = R(r, "states", "xt" .. k .. "FillColor") or c end
    for i = 1, 10 do out[i] = c end
    return out
end

local function Tex(parent, layer)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(AT.WHITE)
    return t
end
local function Font(parent, size, c)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, size, "")
    fs:SetJustifyH("LEFT")
    if c then fs:SetTextColor(c[1], c[2], c[3]) end
    return fs
end

-- Effect glyphs drawn from bars, as the editor's own: a bar with its fill
-- edge for Fill color, a letter T for Text color, a tick through a bar for
-- Cost mark; any other kind is the editor's.
local GLYPH = {
    fill = { { 12.4, 1.4, 0, 2.5 }, { 12.4, 1.4, 0, -2.5 }, { 1.4, 5, -5.5, 0 }, { 1.4, 5, 5.5, 0 }, { 1.4, 5, 1, 0 } },
    text = { { 8, 1.5, 0, 4 }, { 1.5, 8.5, 0, -0.25 } },
    mark = { { 12, 1.4, 0, -0.5 }, { 2, 11, 1, 0 } },
}
function BX.Glyph(parent, kind)
    local G = GLYPH[kind]
    if not G then return Options.EditorTabs.Glyph(parent, kind) end
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(14, 14)
    f._bars = {}
    for _, b in ipairs(G) do
        local t = Tex(f, "OVERLAY")
        t:SetSize(b[1], b[2])
        t:SetPoint("CENTER", b[3], b[4])
        f._bars[#f._bars + 1] = t
    end
    function f:SetColor(c, a)
        for _, t in ipairs(self._bars) do t:SetVertexColor(c[1], c[2], c[3], a or 1) end
    end
    f:SetColor(COL.ink)
    return f
end

-- A trigger's small bar: ten cells in a black frame, a pixel between them,
-- every edge on a whole pixel. Paint returns its height.
local function CellBar(parent)
    local f = CreateFrame("Frame", nil, parent)
    f._bg = Tex(f, "BORDER")
    f._bg:SetAllPoints()
    f._bg:SetVertexColor(0, 0, 0, 1)
    f._cells = {}
    for i = 1, 10 do f._cells[i] = Tex(f, "ARTWORK") end
    function f:Paint(colors)
        local px = AT.Px(self)
        local cw = math.max(1, math.floor((BX.CELLS_W / px - 13) / 10))
        local H = math.max(5, math.floor(BX.CELLS_H / px + 0.5))
        self:SetSize((13 + 10 * cw) * px, H * px)
        for i, t in ipairs(self._cells) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", self, "TOPLEFT", (2 + (i - 1) * (cw + 1)) * px, -2 * px)
            t:SetSize(cw * px, (H - 4) * px)
            local c = colors[i] or COL.arc
            t:SetVertexColor(c[1], c[2], c[3], 1)
        end
        return H * px
    end
    return f
end
BX.CellBar = CellBar

-- whole pixels down from a frame's top that centre bh in its h
local function MidY(f, h, bh)
    local px = AT.Px(f)
    return -math.floor((h - bh) / 2 / px + 0.5) * px
end

-- Builds the list, the head, the effect tabs and card, and the picker.
-- avail(): the Effects tab's sub-tabs for the open bar; secs(): the editor's
-- sub-tab picks; under: the editor's tab row; owner: the window (menus).
function BX.Build(pg, ctx, vis, avail, secs, under, owner)
    local function Relay() AT.LayoutPage(pg) end
    local EF = Options.EffectsTab
    local Kit = EF.Kit
    local GREEN, GREEN_EDGE = Kit.GREEN, Kit.GREEN_EDGE
    local fxSec
    -- the page under the tab row: the window's darker ground, as on an icon
    local ground
    if under then
        ground = pg:CreateTexture(nil, "BACKGROUND", nil, -7)
        ground:SetTexture(AT.WHITE)
        ground:SetVertexColor(COL.bg[1], COL.bg[2], COL.bg[3], 1)
        ground:SetPoint("TOPLEFT", under, "BOTTOMLEFT", -2, 2)
        ground:SetPoint("BOTTOMRIGHT", pg, "BOTTOMRIGHT", 0, 0)
        ground:Hide()
    end
    BX.ground = ground
    function BX.SyncGround()
        local on = ground ~= nil and vis() == true
        if ground then ground:SetShown(on) end
        return on
    end
    -- the title strip over both columns, one of the page's top rows
    local section = pg._curSection
    pg._curSection = nil
    local strip = AT.AddRow(pg, BX.STRIP_H + 9, vis)
    pg._curSection = section
    BX.strip = strip
    local stripBand = CreateFrame("Frame", nil, strip, "BackdropTemplate")
    AT.Skin(stripBand, COL.head, COL.line)
    stripBand:SetPoint("TOPLEFT", 4, 0)
    stripBand:SetPoint("TOPRIGHT", -4, 0)
    stripBand:SetHeight(BX.STRIP_H)
    local stripWords = Font(stripBand, 12, COL.title)
    stripWords:SetPoint("LEFT", 9, 0)
    stripWords:SetText(Tr("What it does, and when"))
    local home = AT.PageBody(pg)
    local col = CreateFrame("Frame", nil, home, "BackdropTemplate")
    AT.Skin(col, COL.well, COL.line)
    BX.col = col
    local rows = {}
    BX.rows = rows
    -- measuring only: a chip's words, the head's when, a name
    local m10, m11, m13 = Font(col, 10), Font(col, 11), Font(col, 13)
    m10:Hide()
    m11:Hide()
    m13:Hide()
    local function W10(t) m10:SetText(t) return Kit.Measure(m10) end
    local function W11(t) m11:SetText(t) return Kit.Measure(m11) end
    local function W13(t) m13:SetText(t) return Kit.Measure(m13) end

    -- + Add a trigger under the list: a dashed green edge, lit while hovered
    -- or while its picker is open
    local add = CreateFrame("Button", nil, col)
    add:SetSize(BX.SIDE_W - 20, BX.ADD_H)
    add._fill = Tex(add)
    add._fill:SetAllPoints()
    add._dash = Kit.DashEdge(add)
    add.fs = Font(add, 12, GREEN)
    add.fs:SetPoint("LEFT", 10, 0)
    add.fs:SetText(Tr("+ Add a trigger"))
    local function PaintAdd(hot)
        add._fill:SetVertexColor(COL.btn[1], COL.btn[2], COL.btn[3], hot and 1 or 0)
        add._dash:Lay(BX.SIDE_W - 20, BX.ADD_H, hot and GREEN or GREEN_EDGE)
    end
    PaintAdd(false)
    add:SetScript("OnEnter", function() PaintAdd(true) end)
    add:SetScript("OnLeave", function() PaintAdd(BX.picking) end)
    add:SetScript("OnClick", function()
        AT.CloseDropdown()
        BX.picking = not BX.picking
        pg._scrollOff = 0
        Relay()
    end)
    AT.Tooltip(add, "Add a trigger", "What else can change this bar's look or glow.")
    BX.add = add

    -- over the list while its order can change: which way wins
    local cap = Font(col, 10, COL.faint)
    cap:SetText(Tr("Higher wins"))
    local capChev = AT.MakeChevron(col)
    capChev:SetDir("up")
    capChev:SetColor(COL.faint)
    capChev:SetPoint("LEFT", col, "TOPLEFT", 8, -Kit.ORDER_CAP_H / 2)
    cap:SetPoint("LEFT", capChev, "RIGHT", 2, 0)
    BX.orderCap, BX.orderChev = cap, capChev

    local function NameInk(rw)
        local c = (rw._on or rw._hot) and COL.ink or Kit.MidInk()
        rw._name:SetTextColor(c[1], c[2], c[3])
    end
    local function Row(i)
        local rw = rows[i]
        if rw then return rw end
        rw = CreateFrame("Button", nil, col)
        rw._fill = Tex(rw)
        rw._fill:SetAllPoints()
        rw._e = Kit.Edges(rw)
        rw._bar = CellBar(rw)
        rw._name = Font(rw, 13)
        rw._name:SetWordWrap(false)
        rw._segs, rw._gl, rw._dots = {}, {}, {}
        -- the order's up and down (higher wins)
        for _, dir in ipairs({ "up", "down" }) do
            local b = Kit.OrderArrow(rw, dir)
            b:SetScript("OnClick", function(self)
                local r = ctx()
                if r and self._can and BX.Move(r, rw._sub, self._dir, avail(BX.TAB), secs()) then
                    AT.CloseDropdown()
                    Relay()
                end
            end)
            AT.Tooltip(b, dir == "up" and "Move up" or "Move down", "Higher wins: the higher trigger's look shows while both hold.")
            rw[dir == "up" and "_up" or "_dn"] = b
        end
        rw:SetScript("OnClick", function(self)
            AT.CloseDropdown()
            BX.picking = false
            secs()[BX.TAB] = self._sub
            pg._scrollOff = 0
            Relay()
        end)
        rw:SetScript("OnEnter", function(self)
            self._hot = true
            NameInk(self)
        end)
        rw:SetScript("OnLeave", function(self)
            self._hot = nil
            NameInk(self)
        end)
        rows[i] = rw
        return rw
    end

    -- a row's chips under its name, as the icon tab's: an effect's glyph and
    -- word, a step's colour and words
    local GLYPH_S = 9 / 14
    local function Seg(rw, i)
        local fs = rw._segs[i]
        if not fs then
            fs = Font(rw, 10)
            rw._segs[i] = fs
        end
        return fs
    end
    local function SegGlyph(rw, i, fx)
        rw._gl[i] = rw._gl[i] or {}
        local g = rw._gl[i][fx]
        if not g then
            g = BX.Glyph(rw, fx)
            g:SetScale(GLYPH_S)
            rw._gl[i][fx] = g
        end
        return g
    end
    local function Dot(rw, i)
        local d = rw._dots[i]
        if not d then
            d = { edge = Tex(rw, "BORDER"), fill = Tex(rw, "ARTWORK") }
            d.edge:SetVertexColor(0, 0, 0, 1)
            rw._dots[i] = d
        end
        return d
    end
    local function PaintChips(rw, pieces, x0, top)
        local function LineY(k)
            return -(top + BX.NAME_LH + 3 + (k - 1) * (BX.CHIP_LH + BX.CHIP_GAP_Y) + BX.CHIP_LH / 2)
        end
        local px = AT.Px(rw)
        local ds = math.floor(7 / px + 0.5) * px
        local dots, glyphs, boxes, n = {}, {}, {}, 0
        for i, p in ipairs(pieces) do
            n = i
            local yc = LineY(p.line)
            local fs = Seg(rw, i)
            fs:SetText(p.text)
            local ink = p.chip.faint and COL.faint or COL.dim
            fs:SetTextColor(ink[1], ink[2], ink[3])
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", rw, "TOPLEFT", x0 + p.x + p.lead, yc)
            fs:Show()
            if p.lead > 0 and p.chip.fx then
                local g = SegGlyph(rw, i, p.chip.fx)
                g:ClearAllPoints()
                g:SetPoint("LEFT", rw, "TOPLEFT", (x0 + p.x) / GLYPH_S, yc / GLYPH_S)
                g:SetColor(COL.title)
                glyphs[g] = true
            elseif p.lead > 0 and p.chip.color then
                local d, c = Dot(rw, i), p.chip.color
                d.fill:SetVertexColor(c[1], c[2], c[3], 1)
                d.fill:SetSize(ds, ds)
                d.fill:ClearAllPoints()
                d.fill:SetPoint("LEFT", rw, "TOPLEFT", x0 + p.x + px, yc)
                d.edge:SetSize(ds + 2 * px, ds + 2 * px)
                d.edge:ClearAllPoints()
                d.edge:SetPoint("CENTER", d.fill, "CENTER", 0, 0)
                d.fill:Show()
                d.edge:Show()
                dots[i] = true
            elseif p.chip.edge then
                -- its box, in the chip's own colour
                rw._boxes = rw._boxes or {}
                local b, c = rw._boxes[i], p.chip.edge
                if not b then
                    b = CreateFrame("Frame", nil, rw)
                    b._e = Kit.Edges(b)
                    rw._boxes[i] = b
                end
                b:ClearAllPoints()
                b:SetPoint("LEFT", rw, "TOPLEFT", x0 + p.x, yc)
                b:SetSize(p.lead + W10(p.text) + p.tail, BX.CHIP_LH)
                b._e:Lay()
                b._e:Color(c)
                b:Show()
                boxes[i] = true
            end
        end
        if #pieces == 0 then
            n = 1
            local fs = Seg(rw, 1)
            fs:SetText(Tr("No effect yet"))
            fs:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", rw, "TOPLEFT", x0, LineY(1))
            fs:Show()
        end
        for i = n + 1, #rw._segs do rw._segs[i]:Hide() end
        for i, d in pairs(rw._dots) do
            if not dots[i] then
                d.fill:Hide()
                d.edge:Hide()
            end
        end
        for i, b in pairs(rw._boxes or {}) do if not boxes[i] then b:Hide() end end
        for _, set in pairs(rw._gl) do
            for _, g in pairs(set) do g:SetShown(glyphs[g] == true) end
        end
    end

    AT.SetLead(pg, col, BX.SIDE_W, BX.GAP, vis, function()
        local r = ctx()
        if not r then return 0 end
        local a = avail(BX.TAB)
        local cur = BX.Normalize(r, a, secs())
        local list = BX.Listed(r, a)
        local movable = {}
        for _, s in ipairs(BX.Orderable(r, a)) do movable[s] = true end
        local order = next(movable) ~= nil
        cap:SetShown(order)
        capChev:SetShown(order)
        local px = AT.Hairline(col)
        local rowW = BX.SIDE_W - 2 * px
        local y = -(px + (order and Kit.ORDER_CAP_H or 0))
        for i, s in ipairs(list) do
            local rw = Row(i)
            local on = s == cur and not BX.picking
            rw._sub, rw._on = s, on
            local arrows = movable[s] == true
            local textW = rowW - BX.TEXT_X - (O and 4 or 9) - (arrows and Kit.ARROW_W or 0)
            -- a state's name says what holds it: it wraps, and all its effects show
            local O = RS(s)
            local name = BX.Name(r, s)
            local nl = O and EF.WrapLines(name, textW, W13) or 1
            local pieces, lines = EF.FlowChips(BX.ChipsOf(r, s), textW, W10, O and 5 or nil)
            local cl = math.max(1, lines)
            local block = nl * BX.NAME_LH + 3 + cl * BX.CHIP_LH + (cl - 1) * BX.CHIP_GAP_Y
            local h = math.max(BX.ROW_H, BX.ROW_PAD_Y + block + BX.ROW_PAD_Y)
            rw._h, rw._block = h, block
            rw:ClearAllPoints()
            rw:SetPoint("TOPLEFT", col, "TOPLEFT", px, y)
            rw:SetSize(rowW, h)
            -- the open one: an accent edge on its left, lines above and below
            local bg = on and COL.panel or COL.well
            rw._fill:SetVertexColor(bg[1], bg[2], bg[3], on and 1 or 0)
            rw._e:Lay()
            rw._e:Color(COL.line, { t = on, b = on, l = on })
            rw._e.l:SetWidth(2 * px)
            rw._e.l:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
            local bh = rw._bar:Paint(BX.Cells(r, s))
            rw._bar:ClearAllPoints()
            rw._bar:SetPoint("TOPLEFT", rw, "TOPLEFT", 10, MidY(rw, h, bh))
            -- the name and its chips as one block on the row's middle
            local top = math.floor((h - block) / 2)
            rw._name:ClearAllPoints()
            rw._name:SetPoint("TOPLEFT", rw, "TOPLEFT", BX.TEXT_X, -top)
            rw._name:SetWidth(textW)
            rw._name:SetHeight(nl * BX.NAME_LH)
            rw._name:SetWordWrap(nl > 1)
            rw._name:SetText(name)
            NameInk(rw)
            PaintChips(rw, pieces, BX.TEXT_X, top + (nl - 1) * BX.NAME_LH)
            -- dimmed while the preview shows another power than its own
            local a1 = (O and O.Dimmed(r, s)) and O.DIM or 1
            rw._dim = a1 < 1
            rw._bar:SetAlpha(a1)
            rw._name:SetAlpha(a1)
            for _, fs in ipairs(rw._segs) do fs:SetAlpha(a1) end
            for _, d in pairs(rw._dots) do
                d.fill:SetAlpha(a1)
                d.edge:SetAlpha(a1)
            end
            for _, b in pairs(rw._boxes or {}) do b:SetAlpha(a1) end
            for _, set in pairs(rw._gl) do for _, g in pairs(set) do g:SetAlpha(a1) end end
            for _, b in ipairs({ rw._up, rw._dn }) do
                b:SetShown(arrows)
                if arrows then
                    b._can = BX.CanMove(r, s, b._dir, a)
                    Kit.ArrowInk(b, b:IsMouseOver())
                    b:ClearAllPoints()
                    b:SetPoint("RIGHT", rw, "RIGHT", -4, (b._dir == "up") and 7 or -7)
                end
            end
            rw:Show()
            y = y - h
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        add:ClearAllPoints()
        add:SetPoint("TOPLEFT", col, "TOPLEFT", 10, y - 9)
        add:SetShown(#BX.Offered(r, a) > 0)
        PaintAdd(BX.picking)
        local h = -y + (add:IsShown() and (9 + BX.ADD_H + 9) or 1)
        col:SetHeight(h)
        if BX.LayBody then BX.LayBody() end
        return h
    end)

    -- the open trigger's head: its small bar, name, when it holds, Remove trigger
    local function HeadVis()
        if not vis() then return false end
        local r = ctx()
        if not r then return false end
        BX.Ensure(r, avail, secs())
        return not BX.picking and secs()[BX.TAB] ~= nil
    end
    AT.Section(pg, nil, { visibleFn = HeadVis })
    local head = AT.AddRow(pg, BX.HEAD_H, HeadVis)
    BX.head = head
    head._fill = Tex(head)
    head._fill:SetAllPoints()
    head._fill:SetVertexColor(COL.panel[1], COL.panel[2], COL.panel[3], 1)
    head._edge = Kit.Edges(head)
    head._bar = CellBar(head)
    head._name = Font(head, 13, COL.ink)
    head._name:SetWordWrap(false)
    head._when = Font(head, 11, COL.faint)
    head._when:SetWordWrap(true)
    head._rm = Kit.QuietX(head)
    head._rm:SetWords(Tr("Remove trigger"))
    head._rm:SetPoint("RIGHT", -9, 0)
    AT.Tooltip(head._rm, "Remove this trigger", function()
        if RS(secs()[BX.TAB]) then return "Deletes it and its effects." end
        return BX.Def(secs()[BX.TAB]).remove and "Deletes its rows and takes it off the list."
            or "Turns off everything on it and takes it off the list."
    end)
    head._rm:SetScript("OnClick", function()
        local r = ctx()
        if not r then return end
        local sub = secs()[BX.TAB]
        AT.CloseDropdown()
        BX.AskRemove(sub, function()
            -- the bar and trigger it was asked for, even if the panel moved on
            BX.Remove(r, sub, secs(), avail(BX.TAB))
            Store.Dirty("style", r.id)
            Relay()
        end)
    end)
    -- a trigger on another spell, an aura or a While: Copy to... (UI\AD_CopyTrigger.lua),
    -- then the last copy's line and its Undo
    local function CopyCard(r, s)
        local k = BX.XtSlot(s)
        return k and { key = s, st = { ext = k } } or nil
    end
    head._copy = AT.MakeSmallButton(head, "Copy to...", 72)
    AT.Tooltip(head._copy, "Copy to...", "Gives this trigger to bars you pick, in a free trigger slot. Their other triggers stay as they are.")
    head._copy:SetScript("OnClick", function()
        local CY, r = Options.CopyTrigger, ctx()
        local c = r and CopyCard(r, secs()[BX.TAB])
        if not (CY and c) then return end
        CY.last = nil
        CY.Open(r, c, Relay)
        Relay()
    end)
    head._done = Font(head, 11, GREEN)
    head._undo = AT.MakeQuietButton(head, "Undo", 48)
    AT.Tooltip(head._undo, "Undo", "Puts back what those bars had before the copy.")
    head._undo:SetScript("OnClick", function()
        local CY = Options.CopyTrigger
        if CY and CY.UndoLast() then Relay() end
    end)
    head._sync = function()
        local s, r = secs()[BX.TAB], ctx()
        if not (s and r) then return end
        local name, when = BX.Name(r, s), BX.WhenWords(r, s)
        head._name:SetText(name)
        head._when:SetText(when)
        head._rm:SetShown(BX.Removable(s))
        local w = head:GetWidth() or 0
        if w <= 60 then w = math.max(200, (pg:GetWidth() or 0) - (pg._leadX or 0) - 24) end
        local x0 = BX.TEXT_X
        -- a very narrow pane keeps the room for a state's name
        head._rm:SetWords(Tr("Remove trigger"))
        if RS(s) and w - x0 - 17 - (head._rm:GetWidth() or 0) < 60 then head._rm:SetWords(Tr("Remove")) end
        local right = w - 9 - (head._rm:IsShown() and (head._rm:GetWidth() + 8) or 0)
        local CY = Options.CopyTrigger
        local c = CopyCard(r, s)
        local canCopy = CY ~= nil and c ~= nil and CY.CardOK(r, c)
        local last = CY and c and CY.LastFor(r, c)
        local anchor = head._rm:IsShown() and head._rm or nil
        local function Place(f)
            f:ClearAllPoints()
            if anchor then f:SetPoint("RIGHT", anchor, "LEFT", -8, 0) else f:SetPoint("RIGHT", -9, 0) end
            anchor = f
        end
        head._copy:SetShown(canCopy)
        if canCopy then
            Place(head._copy)
            right = right - ((head._copy:GetWidth() or 72) + 8)
        end
        head._undo:SetShown(last ~= nil and not last.undone)
        head._done:SetShown(last ~= nil)
        if last then
            if not last.undone then
                Place(head._undo)
                right = right - ((head._undo:GetWidth() or 48) + 8)
            end
            local words = CY.DoneWords(last)
            head._done:SetText(words)
            Place(head._done)
            right = right - (W11(words) + 8)
        end
        local room = math.max(40, right - x0)
        local nw = W13(name)
        local ww = when ~= "" and W11(when) or 0
        -- the when beside the name while both fit, else under it, wrapping; a
        -- state's own name wraps, and Normal's when is always under it
        local O = RS(s)
        local stacked = when ~= "" and (O ~= nil or nw + 8 + ww > room)
        local wl = stacked and EF.WrapLines(when, room, W11) or 1
        local h = stacked and math.max(O and BX.HEAD_H2 or BX.HEAD_H, 5 + BX.NAME_LH + 2 + wl * 13 + 5) or BX.HEAD_H
        local nl = (O and not stacked) and EF.WrapLines(name, room, W13) or 1
        if nl > 1 then h = math.max(h, nl * BX.NAME_LH + 16) end
        head._name:SetWordWrap(nl > 1)
        if nl > 1 then head._name:SetWidth(room) else head._name:SetWidth(0) end
        head._name:ClearAllPoints()
        head._when:ClearAllPoints()
        if stacked then
            local top = math.floor((h - (BX.NAME_LH + 2 + wl * 13)) / 2)
            head._name:SetPoint("TOPLEFT", x0, -top)
            head._when:SetPoint("TOPLEFT", x0, -(top + BX.NAME_LH + 2))
            head._when:SetWidth(room)
        else
            head._name:SetPoint("LEFT", x0, 0)
            head._when:SetPoint("LEFT", x0 + nw + 8, 0)
            head._when:SetWidth(math.max(1, room - nw - 8))
        end
        head._stacked = stacked
        if head._h ~= h then
            head._h = h
            head:SetHeight(h)
        end
        local bh = head._bar:Paint(BX.Cells(r, s))
        head._bar:ClearAllPoints()
        head._bar:SetPoint("TOPLEFT", head, "TOPLEFT", 10, MidY(head, h, bh))
        head._edge:Lay()
        head._edge:Color(COL.line)
    end

    -- a trigger on another spell or an aura: its source rows under the head
    -- (UI\AD_ExtTriggersUI.lua), as on an icon
    local function SrcVis() return HeadVis() and BX.XtSlot(secs()[BX.TAB]) ~= nil end
    local srcRow = AT.AddRow(pg, 60, SrcVis)
    BX.srcRow = srcRow
    local XU = Options.ExtTriggersUI
    local src = XU and XU.MakeRow(srcRow, owner, ctx, Relay)
    BX.extRow = src
    srcRow._sync = function()
        local s, r = secs()[BX.TAB], ctx()
        local k = BX.XtSlot(s)
        if not (src and r and k) then return end
        local w = srcRow:GetWidth() or 0
        if w <= 60 then w = math.max(200, (pg:GetWidth() or 0) - (pg._leadX or 0) - 24) end
        local h = src:Lay(r, { key = s, st = { ext = k } }, w)
        src:ClearAllPoints()
        src:SetPoint("TOPLEFT", srcRow, "TOPLEFT", 0, 0)
        h = math.max(1, h or 0)
        if srcRow._h ~= h then
            srcRow._h = h
            srcRow:SetHeight(h)
        end
    end

    -- a resource bar's state: what sets it off, under the head
    -- (UI\AD_ResColorOptions.lua). The search walks it on Normal too.
    local RSO = Options.ResStateOptions
    local function StateVis()
        if not HeadVis() then return false end
        local at = RSO and RSO.At(secs()[BX.TAB])
        return at ~= nil and (at > 0 or (Options.Search ~= nil and Options.Search.indexing == true))
    end
    local stRow = AT.AddRow(pg, BX.STATE_H, StateVis)
    BX.stRow = stRow
    local stStrip = RSO and RSO.MakeStrip(stRow, owner, ctx, Relay)
    BX.stateStrip = stStrip
    stRow._sync = function()
        local s, r = secs()[BX.TAB], ctx()
        if not (stStrip and r and RS(s)) then return end
        local w = stRow:GetWidth() or 0
        if w <= 60 then w = math.max(200, (pg:GetWidth() or 0) - (pg._leadX or 0) - 24) end
        local h = math.max(1, stStrip:Lay(r, s, w) or 0)
        stStrip:ClearAllPoints()
        stStrip:SetPoint("TOPLEFT", stRow, "TOPLEFT", 0, 0)
        if stRow._h ~= h then
            stRow._h = h
            stRow:SetHeight(h)
        end
    end

    -- the trigger's effects: a folder tab each, + Add effect after them, and
    -- the open one's card strip (what it does, Remove), as on an icon
    local function FolderVis()
        if not HeadVis() then return false end
        return BX.Def(secs()[BX.TAB]).folder ~= false
    end
    AT.Section(pg, nil, { visibleFn = FolderVis })
    fxSec = pg._curSection
    BX.fxSec = fxSec
    -- LayBody draws the open trigger's sections inside the panel, a pad in on
    -- each side: their rows fit themselves to that
    pg._boxTrim = function(sec)
        return BX.InPanel(sec, fxSec) and FolderVis() and 2 * BX.PAD or 0
    end
    local fxRow = AT.AddRow(pg, BX.PAD + BX.TAB_ON_H + BX.CARD_STRIP, FolderVis)
    BX.fxRow = fxRow
    -- the card's left in the row: the panel's inset less the row's own
    local CARD_X = BX.PAD - 6
    -- the tabs' foot; a line lower while + Add effect stands on its own over them
    local TABS_Y = -(BX.PAD + BX.TAB_ON_H)
    local tabs = {}
    BX.fxTabs = tabs
    local function Tab(i)
        local t = tabs[i]
        if t then return t end
        t = CreateFrame("Button", nil, fxRow)
        t._fill = Tex(t)
        t._fill:SetAllPoints()
        t._edge = Kit.Edges(t)
        t._top = Tex(t, "ARTWORK")
        t._top:SetPoint("TOPLEFT", 1, -1)
        t._top:SetPoint("TOPRIGHT", -1, -1)
        t._fs = Font(t, 11)
        t._glyphs = {}
        t:SetScript("OnClick", function(self)
            local r, s = ctx(), secs()[BX.TAB]
            if not (r and s and self._fx) then return end
            AT.CloseDropdown()
            BX.PickFx(r, s, self._fx)
            Relay()
        end)
        tabs[i] = t
        return t
    end
    BX.fxTab = Tab(1)

    -- + Add effect: the effects this trigger can take and has not
    local addFx = CreateFrame("Button", nil, fxRow)
    addFx.fs = Font(addFx, 12, GREEN)
    addFx.fs:SetText(Tr("+ Add effect"))
    addFx.fs:SetPoint("CENTER", 0, 0)
    local addDash = Kit.DashEdge(addFx)
    local fxMenu = Kit.Menu(fxRow, owner)
    BX.addFx, BX.fxMenu = addFx, fxMenu
    local function PaintAddFx(hot)
        addDash:Lay(addFx:GetWidth() or 0, 23, hot and GREEN or GREEN_EDGE)
    end
    addFx:SetScript("OnEnter", function() PaintAddFx(true) end)
    addFx:SetScript("OnLeave", function() PaintAddFx(fxMenu:IsShown()) end)
    fxMenu:HookScript("OnHide", function() PaintAddFx(false) end)
    addFx:SetScript("OnClick", function()
        if AT.openDropdown == fxMenu then
            AT.CloseDropdown()
            return
        end
        AT.CloseDropdown()
        local r, s = ctx(), secs()[BX.TAB]
        if not (r and s) then return end
        local list = BX.Missing(r, s)
        for n, fx in ipairs(list) do
            local b = fxMenu:Item(n, 22)
            b._fx = fx
            b._fs:SetText(Tr(BX.FX_WORD[fx]))
            b._g = b._g or {}
            if not b._g[fx] then
                b._g[fx] = BX.Glyph(b, fx)
                b._g[fx]:SetScale(0.8)
                b._g[fx]:SetPoint("LEFT", 9 / 0.8, 0)
            end
            for k, g in pairs(b._g) do g:SetShown(k == fx) end
            b._g[fx]:SetColor(COL.title)
            b._fs:ClearAllPoints()
            b._fs:SetPoint("LEFT", 9 + 11 + 7, 0)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 1, -3 - (n - 1) * 22)
            b:SetPoint("TOPRIGHT", -1, -3 - (n - 1) * 22)
            b:SetScript("OnClick", function(self)
                local rr, ss = ctx(), secs()[BX.TAB]
                AT.CloseDropdown()
                if not (rr and ss) then return end
                BX.AddEffect(rr, ss, self._fx)
                Relay()
            end)
            b:Show()
        end
        for i = #list + 1, #fxMenu._items do fxMenu._items[i]:Hide() end
        fxMenu:SetSize(154, #list * 22 + 6)
        fxMenu:ClearAllPoints()
        fxMenu:SetPoint("TOPLEFT", addFx, "BOTTOMLEFT", 0, -4)
        fxMenu:Show()
        AT.openDropdown = fxMenu
        PaintAddFx(true)
    end)
    AT.Tooltip(addFx, "Add effect", function()
        return "What the bar shows while this trigger holds."
    end)

    -- the open effect's strip: its words, and Remove where it can go alone
    local band = Tex(fxRow)
    band:SetVertexColor(COL.head[1], COL.head[2], COL.head[3], 1)
    local bandLine = Tex(fxRow, "BORDER")
    bandLine:SetVertexColor(COL.line[1], COL.line[2], COL.line[3], 1)
    local cardWords = Font(fxRow, 11, COL.faint)
    cardWords:SetWordWrap(false)
    local cardRm = Kit.QuietX(fxRow)
    cardRm:SetScript("OnClick", function()
        local r, s = ctx(), secs()[BX.TAB]
        if not (r and s and cardRm._fx) then return end
        AT.CloseDropdown()
        BX.RemoveEffect(r, s, cardRm._fx, secs(), avail(BX.TAB))
        Relay()
    end)
    local empty = Font(fxRow, 11, COL.faint)
    empty:SetWordWrap(true)
    BX.cardWords, BX.cardRm, BX.emptyNote = cardWords, cardRm, empty
    local EMPTY = "Nothing on this trigger yet. + Add effect gives it a fill color or a text color."
    local XT_EMPTY = "Nothing on this trigger yet. + Add effect gives it an opacity, a fill color or a glow."
    local ST_EMPTY = "Nothing on this trigger yet. + Add effect gives it a fill color, a text color or a glow."
    local AURA_EMPTY = "Nothing on this trigger yet. + Add effect gives it a fill color or a glow."
    fxRow._sync = function()
        local r, s = ctx(), secs()[BX.TAB]
        if not (r and s and FolderVis()) then return end
        local O = RS(s)
        local hl = AT.Hairline(fxRow)
        local list = BX.Effects(r, s)
        local fixed = list == nil
        if fixed then list = { BX.FixedGlyph(s) } end
        local open = BX.FxOpen(r, s)
        local mid = Kit.MidInk()
        local x = CARD_X
        local miss = fixed and {} or BX.Missing(r, s)
        -- a trigger can have four tabs: where they pass the panel they lose their
        -- glyphs, and + Add effect goes on a line of its own over them
        local rowW = fxRow:GetWidth() or 0
        if rowW <= 60 then rowW = math.max(200, (pg:GetWidth() or 0) - (pg._leadX or 0) - 24) end
        local glyphW, own = 12 + 6, false
        if not fixed then
            local tw = 0
            for _, fx in ipairs(list) do tw = tw + math.ceil(9 + glyphW + W11(Tr(BX.FX_WORD[fx])) + 9) + 3 end
            local aw = #miss > 0 and (Kit.Measure(addFx.fs) + 20 + 5) or 0
            if tw + aw > rowW - 2 * CARD_X then
                tw, glyphW = tw - #list * glyphW, 0
                own = #miss > 0 and tw + aw > rowW - 2 * CARD_X
            end
        end
        -- tabs still wider than the panel stand in lines, the open one's line on
        -- the card
        local lineOf, lines, lineX = {}, 1, {}
        if not fixed then
            local lx, openLine = 0, 1
            for i, fx in ipairs(list) do
                local tw = math.ceil(9 + glyphW + W11(Tr(BX.FX_WORD[fx])) + 9)
                if lx > 0 and lx + tw > rowW - 2 * CARD_X then lines, lx = lines + 1, 0 end
                lineOf[i], lx = lines, lx + tw + 3
                if fx == open then openLine = lines end
            end
            for i, l in ipairs(lineOf) do
                lineOf[i] = (l == openLine and lines) or (l == lines and openLine) or l
            end
        end
        local LINE = BX.TAB_ON_H + 3
        TABS_Y = -(BX.PAD + BX.TAB_ON_H + (own and BX.TAB_ON_H + 4 or 0) + (lines - 1) * LINE)
        for i, fx in ipairs(list) do
            local t = Tab(i)
            local ln = lineOf[i] or 1
            x = lineX[ln] or CARD_X
            local on = fixed or fx == open
            t._fx = (not fixed) and fx or nil
            t._fs:SetText(Tr(fixed and (BX.Def(s).tab or "Look") or BX.FX_WORD[fx]))
            local ink = on and COL.ink or mid
            t._fs:SetTextColor(ink[1], ink[2], ink[3])
            local g = t._glyphs[fx]
            if not g then
                g = BX.Glyph(t, fx)
                g:SetScale(0.86)
                g:SetPoint("LEFT", 9 / 0.86, 0)
                t._glyphs[fx] = g
            end
            for k, gg in pairs(t._glyphs) do gg:SetShown(k == fx and glyphW > 0) end
            g:SetColor(on and COL.arc or mid)
            t._fs:ClearAllPoints()
            t._fs:SetPoint("LEFT", 9 + glyphW, 0)
            local tw = math.ceil(9 + glyphW + Kit.Measure(t._fs) + 9)
            -- the open tab reaches one line into the card, over its top edge
            t:SetSize(tw, on and (BX.TAB_ON_H + 1) or BX.TAB_H)
            t:ClearAllPoints()
            t:SetPoint("BOTTOMLEFT", fxRow, "TOPLEFT", x, TABS_Y + (lines - ln) * LINE - (on and 1 or 0))
            local fill = on and COL.box or COL.well
            t._fill:SetVertexColor(fill[1], fill[2], fill[3], 1)
            t._edge:Lay()
            t._edge:Color(COL.line, on and { t = true, l = true, r = true } or nil)
            t._top:SetHeight(2 * hl)
            t._top:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
            t._top:SetShown(on)
            t:SetFrameLevel(fxRow:GetFrameLevel() + (on and 2 or 1))
            t:Show()
            x = x + tw + 3
            lineX[ln] = x
        end
        for i = #list + 1, #tabs do tabs[i]:Hide() end
        addFx:SetShown(#miss > 0)
        if #miss > 0 then
            addFx:SetSize(Kit.Measure(addFx.fs) + 20, 23)
            PaintAddFx(fxMenu:IsShown())
            addFx:ClearAllPoints()
            if own then
                addFx:SetPoint("TOPLEFT", fxRow, "TOPLEFT", CARD_X, -BX.PAD)
            else
                addFx:SetPoint("BOTTOMLEFT", fxRow, "TOPLEFT", x + (#list > 0 and 5 or 0), TABS_Y + 3)
            end
        else
            fxMenu:Hide()
        end
        local has = #list > 0
        BX.hasCard = has
        band:SetShown(has)
        bandLine:SetShown(has)
        cardWords:SetShown(has)
        empty:SetShown(not has)
        local h
        if has then
            local accent = 3 * hl
            band:ClearAllPoints()
            band:SetPoint("TOPLEFT", fxRow, "TOPLEFT", CARD_X + accent, TABS_Y - hl)
            band:SetPoint("TOPRIGHT", fxRow, "TOPRIGHT", -CARD_X - hl, TABS_Y - hl)
            band:SetHeight(BX.CARD_STRIP - hl)
            bandLine:ClearAllPoints()
            bandLine:SetPoint("TOPLEFT", fxRow, "TOPLEFT", CARD_X + accent, TABS_Y - BX.CARD_STRIP)
            bandLine:SetPoint("TOPRIGHT", fxRow, "TOPRIGHT", -CARD_X - hl, TABS_Y - BX.CARD_STRIP)
            bandLine:SetHeight(hl)
            local d = BX.Def(s)
            if O then
                cardWords:SetText(Tr((O.At(s) == 0 and O.OWN_STRIP or O.STRIP)[open] or ""))
            elseif BX.XtSlot(s) then
                cardWords:SetText(Tr(BX.XT_STRIP[open] or ""))
            else
                cardWords:SetText(Tr((d.strips and d.strips[open]) or d.strip or d.when or ""))
            end
            cardWords:ClearAllPoints()
            cardWords:SetPoint("LEFT", fxRow, "TOPLEFT", CARD_X + 3 + 10, TABS_Y - BX.CARD_STRIP / 2)
            -- an effect goes on its own; a trigger's one fixed tab goes with it
            -- Normal's two are the bar's own and stay
            cardRm:SetShown(not fixed and open ~= nil and s ~= (O and O.NORMAL))
            if cardRm:IsShown() then
                cardRm._fx = open
                local rmw = (open == "text" and "Remove text color") or (open == "alpha" and "Remove opacity")
                    or (open == "glow" and "Remove glow") or (open == "mark" and "Remove cost mark")
                    or (open == "border" and "Remove border color") or (open == "look" and "Remove look") or "Remove fill color"
                cardRm:SetWords(Tr(rmw))
                -- where both sides' words would meet, the strip's say what goes
                if 13 + W11(cardWords:GetText()) + 8 + (cardRm:GetWidth() or 0) + 7 > rowW - 2 * CARD_X then
                    cardRm:SetWords(Tr("Remove"))
                    -- the open tab names the effect when neither fits
                    cardWords:SetShown(13 + W11(cardWords:GetText()) + 8 + (cardRm:GetWidth() or 0) + 7 <= rowW - 2 * CARD_X)
                end
                cardRm:ClearAllPoints()
                cardRm:SetPoint("RIGHT", fxRow, "TOPRIGHT", -CARD_X - 7, TABS_Y - BX.CARD_STRIP / 2)
            end
            h = -TABS_Y + BX.CARD_STRIP
        else
            cardRm:Hide()
            local w = fxRow:GetWidth() or 0
            if w <= 60 then w = math.max(200, (pg:GetWidth() or 0) - (pg._leadX or 0) - 24) end
            local say = BX.XtSlot(s) and XT_EMPTY or (FxOf(r, s, "glow") and ST_EMPTY) or EMPTY
            if O then say = O.TakesText(r, s) and ST_EMPTY or AURA_EMPTY end
            local words = Tr(say)
            empty:SetText(words)
            empty:SetWidth(w - 2 * CARD_X)
            empty:ClearAllPoints()
            empty:SetPoint("TOPLEFT", fxRow, "TOPLEFT", CARD_X, TABS_Y - 10)
            h = -TABS_Y + 10 + EF.WrapLines(words, w - 2 * CARD_X, W11) * 14 + 2
        end
        if fxRow._h ~= h then
            fxRow._h = h
            fxRow:SetHeight(h)
        end
    end

    -- the panel round the tabs and the card: the page lays its sections edge
    -- to edge, so the card's sections are set in here once it has placed them.
    -- It and its edge hang on the trigger column, so they leave with the tab:
    -- their own layout only runs while the tab shows.
    local body = CreateFrame("Frame", nil, col)
    BX.body = body
    body:SetFrameLevel(math.max(0, (home:GetFrameLevel() or 1)))
    body._fill = Tex(body)
    body._fill:SetAllPoints()
    body._fill:SetVertexColor(COL.panel[1], COL.panel[2], COL.panel[3], 1)
    body._edge = Kit.Edges(body)
    body:Hide()
    -- the card: its fill and edges on the panel's own frame, under the rows
    local cardRect = CreateFrame("Frame", nil, body)
    BX.card = cardRect
    -- the full width and the last block's bottom: a card stops at its own
    -- width on a wide pane, the panel round it does not
    local reach = CreateFrame("Frame", nil, body)
    BX.reach = reach
    local cardFill = Tex(body, "BORDER")
    cardFill:SetAllPoints(cardRect)
    cardFill:SetVertexColor(COL.box[1], COL.box[2], COL.box[3], 1)
    local cardEdge = { t = Tex(body, "ARTWORK"), b = Tex(body, "ARTWORK"), l = Tex(body, "ARTWORK"), r = Tex(body, "ARTWORK") }
    for _, t in pairs(cardEdge) do t:SetVertexColor(COL.line[1], COL.line[2], COL.line[3], 1) end
    BX.cardFill, BX.cardEdge = cardFill, cardEdge
    local accentF = CreateFrame("Frame", nil, col)
    accentF:SetFrameLevel((home:GetFrameLevel() or 1) + 8)
    accentF._tex = Tex(accentF, "ARTWORK")
    accentF._tex:SetAllPoints()
    accentF._tex:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    accentF:Hide()
    BX.accent = accentF
    -- a region on two points narrows by dx a side; one on a single point (a
    -- plain section title) moves in by dx; both move by dy
    local function Inset(f, dx, dy)
        local p1, rel1, rp1, x1, y1 = f:GetPoint(1)
        if type(y1) ~= "number" then return end
        local p2, rel2, rp2, x2, y2 = f:GetPoint(2)
        f:ClearAllPoints()
        f:SetPoint(p1, rel1, rp1, x1 + dx, y1 + dy)
        if type(y2) == "number" then f:SetPoint(p2, rel2, rp2, x2 - dx, y2 + dy) end
    end
    local function ShowCard(on)
        cardFill:SetShown(on)
        for _, t in pairs(cardEdge) do t:SetShown(on) end
        accentF:SetShown(on)
    end
    function BX.LayBody()
        local open = FolderVis()
        local first, last
        if open then
            for _, sec in ipairs(pg._sections) do
                if BX.IsBlock(sec, fxSec) then
                    first = first or sec
                    last = sec
                end
            end
        end
        body:SetShown(open)
        if not open then
            ShowCard(false)
            return
        end
        Inset(fxSec.box, 0, BX.GAP_FIX)
        for _, sec in ipairs(pg._sections) do
            if BX.IsBlock(sec, fxSec) then
                Inset(sec.box, BX.PAD, BX.GAP_FIX + BX.GAP_TAB)
                if sec.band then Inset(sec.band, BX.PAD, BX.GAP_FIX + BX.GAP_TAB) end
                -- a plain titled section (the default look): its title and the hairline under it
                if sec.title and not sec.band then Inset(sec.title, BX.PAD, BX.GAP_FIX + BX.GAP_TAB) end
                if sec.hr then Inset(sec.hr, BX.PAD, BX.GAP_FIX + BX.GAP_TAB) end
                -- a fold's header bar (While's condition lists) goes in with its box
                if sec.hit then Inset(sec.hit, BX.PAD, BX.GAP_FIX + BX.GAP_TAB) end
            end
        end
        body:ClearAllPoints()
        body:SetPoint("TOPLEFT", fxSec.box, "TOPLEFT", 0, 0)
        if last then
            reach:ClearAllPoints()
            reach:SetPoint("TOPRIGHT", fxSec.box, "TOPRIGHT", 0, 0)
            reach:SetPoint("BOTTOMLEFT", last.box, "BOTTOMLEFT", 0, 0)
            body:SetPoint("BOTTOMRIGHT", reach, "BOTTOMRIGHT", 0, -(BX.CARD_FOOT + BX.PAD))
        else
            body:SetPoint("BOTTOMRIGHT", fxSec.box, "BOTTOMRIGHT", 0, -BX.PAD)
        end
        body._edge:Lay()
        body._edge:Color(COL.line)
        local card = BX.hasCard == true
        ShowCard(card)
        if not card then return end
        local hl = AT.Hairline(body)
        cardRect:ClearAllPoints()
        cardRect:SetPoint("TOPLEFT", fxRow, "TOPLEFT", CARD_X, TABS_Y)
        if last then
            cardRect:SetPoint("BOTTOMRIGHT", reach, "BOTTOMRIGHT", -BX.PAD, -BX.CARD_FOOT)
        else
            cardRect:SetPoint("BOTTOMRIGHT", fxRow, "BOTTOMRIGHT", -CARD_X, 0)
        end
        local e = cardEdge
        e.t:ClearAllPoints()
        e.t:SetPoint("TOPLEFT", cardRect, "TOPLEFT", 0, 0)
        e.t:SetPoint("TOPRIGHT", cardRect, "TOPRIGHT", 0, 0)
        e.t:SetHeight(hl)
        e.b:ClearAllPoints()
        e.b:SetPoint("BOTTOMLEFT", cardRect, "BOTTOMLEFT", 0, 0)
        e.b:SetPoint("BOTTOMRIGHT", cardRect, "BOTTOMRIGHT", 0, 0)
        e.b:SetHeight(hl)
        e.l:ClearAllPoints()
        e.l:SetPoint("TOPLEFT", cardRect, "TOPLEFT", 0, 0)
        e.l:SetPoint("BOTTOMLEFT", cardRect, "BOTTOMLEFT", 0, 0)
        e.l:SetWidth(hl)
        e.r:ClearAllPoints()
        e.r:SetPoint("TOPRIGHT", cardRect, "TOPRIGHT", 0, 0)
        e.r:SetPoint("BOTTOMRIGHT", cardRect, "BOTTOMRIGHT", 0, 0)
        e.r:SetWidth(hl)
        accentF:ClearAllPoints()
        accentF:SetPoint("TOPLEFT", cardRect, "TOPLEFT", 0, 0)
        accentF:SetPoint("BOTTOMLEFT", cardRect, "BOTTOMLEFT", 0, 0)
        accentF:SetWidth(3 * hl)
    end

    -- + Add a trigger: a tile per trigger not listed yet
    local function PickVis() return vis() and BX.picking and ctx() ~= nil end
    AT.Section(pg, "Add a trigger", { visibleFn = PickVis })
    local picker = AT.AddRow(pg, 60, PickVis)
    BX.picker = picker
    local tiles = {}
    BX.tiles = tiles
    local function Tile(i)
        local t = tiles[i]
        if t then return t end
        t = CreateFrame("Button", nil, picker, "BackdropTemplate")
        AT.Skin(t, COL.well, COL.line)
        t._name = Font(t, 13, COL.ink)
        t._name:SetPoint("TOPLEFT", 9, -7)
        t._line = Font(t, 10, COL.faint)
        t._line:SetPoint("TOPLEFT", t._name, "BOTTOMLEFT", 0, -2)
        t._line:SetPoint("RIGHT", -6, 0)
        t._line:SetWordWrap(true)
        t:SetScript("OnClick", function(self)
            local r = ctx()
            if not r then return end
            BX.Add(r, self._sub, secs())
            Relay()
        end)
        tiles[i] = t
        return t
    end
    picker._sync = function()
        local r = ctx()
        if not (r and PickVis()) then return end
        local list = BX.Offered(r, avail(BX.TAB))
        local TW, TH, G = 224, 48, 8
        local W = picker:GetWidth() or 0
        local perRow = math.max(1, math.floor((W + G) / (TW + G)))
        if HasStates(avail(BX.TAB)) then
            -- one column of wider tiles: each line whole
            TW, perRow = W > 60 and math.min(300, W) or 300, 1
        end
        for i, s in ipairs(list) do
            local t = Tile(i)
            t._sub = s
            t:SetSize(TW, TH)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", (i - 1) % perRow * (TW + G), -math.floor((i - 1) / perRow) * (TH + G))
            t._name:SetText(BX.Name(r, s))
            t._line:SetText(BX.TileLine(r, s))
            t:Show()
        end
        for i = #list + 1, #tiles do tiles[i]:Hide() end
        local lines = math.ceil(#list / perRow)
        local h = math.max(1, lines * (TH + G))
        if picker._h ~= h then
            picker._h = h
            picker:SetHeight(h)
        end
    end
end

-- A colour step's swatch: a pick writes, a cancel puts back what was there.
-- undo: what a cancel does where putting the first color back is not it.
-- solid: no opacity to pick
local function PickColor(get, set, undo, solid)
    AT.CloseDropdown()
    if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then return end
    local c = get()
    local was = { c[1], c[2], c[3], c[4] or 1 }
    local ready, last = false, nil
    local function pick()
        if not ready then return end
        local r, g, b = ColorPickerFrame:GetColorRGB()
        local v = { r, g, b, solid and 1 or ColorPickerFrame:GetColorAlpha() or was[4] }
        if last and last[1] == v[1] and last[2] == v[2] and last[3] == v[3] and last[4] == v[4] then return end
        last = v
        set(v)
    end
    ColorPickerFrame:SetupColorPickerAndShow({
        r = c[1], g = c[2], b = c[3], hasOpacity = not solid, opacity = was[4],
        swatchFunc = pick, opacityFunc = pick,
        -- nothing picked, nothing to put back
        cancelFunc = function()
            if last then (undo or set)(was) end
        end,
    })
    ready = true
end

local function Count(r, cfg)
    local n = tonumber(R(r, cfg.section, cfg.count)) or 3
    return math.floor(math.max(1, math.min(cfg.max, n)))
end
BX.Count = Count
BX.PickColor = PickColor

-- A step's two fields; i counts from 1, the saved fields from 2 (1 is the fill).
local function ValueField(cfg, i) return cfg.prefix .. (i + 1) .. "Value" end
local function ColorField(cfg, i) return cfg.prefix .. (i + 1) .. "Color" end
local function EndField(cfg, i) return cfg.prefix .. (i + 1) .. "End" end
-- ... and its color on the text
local function TextField(cfg, i) return cfg.prefix .. (i + 1) .. "Text" end

-- Removing a step moves the later ones up, so the saved steps stay in a run.
function BX.RemoveStep(r, cfg, i)
    local n = Count(r, cfg)
    if n <= 1 then return false end
    for k = i, n - 1 do
        Store.SetOverride(r, cfg.section, ValueField(cfg, k), R(r, cfg.section, ValueField(cfg, k + 1)))
        Store.SetOverride(r, cfg.section, ColorField(cfg, k), R(r, cfg.section, ColorField(cfg, k + 1)))
        if cfg.fin then
            Store.SetOverride(r, cfg.section, EndField(cfg, k), BX.HasEnd(r, cfg, k + 1)
                and R(r, cfg.section, EndField(cfg, k + 1)) or nil)
        end
        if cfg.txt then
            Store.SetOverride(r, cfg.section, TextField(cfg, k), BX.HasOwn(r, cfg, TextField(cfg, k + 1))
                and R(r, cfg.section, TextField(cfg, k + 1)) or nil)
        end
    end
    -- the step that comes back later starts without an end or a text color of its own
    if cfg.fin then Store.SetOverride(r, cfg.section, EndField(cfg, n), nil) end
    if cfg.txt then Store.SetOverride(r, cfg.section, TextField(cfg, n), nil) end
    Store.SetOverride(r, cfg.section, cfg.count, n - 1)
    return true
end

-- The steps of one value in a small table: a row per step (its value, its
-- colour, a red x), the fill colour's row first where cfg.base, + Add.
-- copy: the same steps drawn again on another card (the search finds the first).
-- STEP_W: a step's pieces from its minus to its red x.
BX.STEP_W = 169
-- ... and its gradient end's box
BX.END_W = 46
-- a step's field f is set (else it follows another color)
function BX.HasOwn(r, cfg, f)
    if r._adMulti then r = Store.Get(r._adIds[1]) or r end
    local own, lay, kind = Store.SavedTables(r, cfg.section)
    return ((own and own[f] ~= nil) or (lay and lay[f] ~= nil) or (kind and kind[f] ~= nil)) and true or false
end
-- step i has an end of its own (else it keeps the bar's)
function BX.HasEnd(r, cfg, i) return BX.HasOwn(r, cfg, EndField(cfg, i)) end
-- onText: the card of the text color, whose swatches are the steps' colors on it
function BX.StepsRows(pg, ctx, vis, cfg, copy, onText)
    local Schema = NS.Schema
    local Kit = Options.EffectsTab.Kit
    local function Relay() AT.LayoutPage(pg) end
    -- no row here shows the trigger's switch: a change to a step of one that
    -- is off turns it on
    local function Wake(r)
        if not On(r, cfg.section, cfg.on) then Store.SetOverride(r, cfg.section, cfg.on, true) end
    end
    -- in a panel too narrow for the row its pieces start further left, never
    -- under the label
    local function Lead(row, lbl)
        local room = AT.RowRoom(row)
        if not room then return row._ctrlX end
        local w = BX.STEP_W + (cfg.fin and BX.END_W or 0)
        return math.min(row._ctrlX, math.max(18 + Kit.Measure(lbl), math.floor(room - w - 6)))
    end
    -- a step's gradient end shows on a bar that draws a gradient
    local function EndOn(r) return cfg.fin and R(r, "fill", "useGradient") ~= false end
    if cfg.base then
        local row = AT.AddRow(pg, 26, vis)
        local lbl = AT.RowLabel(row, Tr(cfg.base))
        local sw = AT.MakeSwatch(row)
        sw:SetPoint("LEFT", row._ctrlX, 0)
        sw:EnableMouse(false)
        row._sync = function()
            sw:SetPoint("LEFT", Lead(row, lbl), 0)
            local r = ctx()
            local c = r and R(r, "fill", "color")
            if c then sw:SetColor(c) end
        end
    end
    local defs = Schema.bar[cfg.section].fields
    for i = 1, cfg.max do
        if Options.BuildYield then Options.BuildYield() end
        local function Vis()
            if not vis() then return false end
            local r = ctx()
            return r ~= nil and i <= Count(r, cfg)
        end
        local vf, cf = ValueField(cfg, i), onText and TextField(cfg, i) or ColorField(cfg, i)
        local row = AT.AddRow(pg, 26, Vis)
        local lbl = AT.RowLabel(row, Tr(cfg.label))
        if not copy then
            row._adMeta = { family = "bar", section = cfg.section, field = vf, def = defs[vf], baseVis = vis,
                reveal = cfg.reveal and function() cfg.reveal(ctx()) end or nil }
        end
        local function Step(r) return (cfg.step and cfg.step(r)) or 1 end
        local function Max(r) return (cfg.top and cfg.top(r)) or defs[vf].max or 99 end
        local function Save(r, v)
            Wake(r)
            Store.SetOverride(r, cfg.section, vf, math.max(defs[vf].min or 0, math.min(Max(r), v)))
        end
        local function Put(r, v)
            Save(r, v)
            Relay()
        end
        local function Shown(r) return string.format("%g", tonumber(R(r, cfg.section, vf)) or 0) end
        local dec = AT.MakeSmallButton(row, "-", 20)
        dec:SetPoint("LEFT", row._ctrlX, 0)
        local box = CreateFrame("EditBox", nil, row, "BackdropTemplate")
        box:SetSize(44, 20)
        AT.Skin(box, COL.well)
        box:SetFont(AT.FONT, 11, "")
        box:SetJustifyH("CENTER")
        box:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        box:SetAutoFocus(false)
        box:SetPoint("LEFT", dec, "RIGHT", 2, 0)
        local inc = AT.MakeSmallButton(row, "+", 20)
        inc:SetPoint("LEFT", box, "RIGHT", 2, 0)
        local unit = Font(row, 11, COL.dim)
        unit:SetPoint("LEFT", inc, "RIGHT", 6, 0)
        unit:SetWidth(22)
        local sw = AT.MakeSwatch(row)
        sw:SetPoint("LEFT", inc, "RIGHT", 32, 0)
        local fin, keep = nil, nil
        if cfg.fin then
            fin = AT.MakeSwatch(row, 40, 16)
            fin:SetPoint("LEFT", sw, "RIGHT", 6, 0)
            keep = Font(fin, 9, COL.faint)
            keep:SetPoint("CENTER", 0, 0)
            keep:SetText(Tr("keep"))
            fin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            fin:SetScript("OnClick", function(_, btn)
                local r = ctx()
                if not r then return end
                local ef = EndField(cfg, i)
                if btn == "RightButton" then
                    Store.SetOverride(r, cfg.section, ef, nil)
                    Relay()
                    return
                end
                local own = BX.HasEnd(r, cfg, i)
                PickColor(function() return R(r, cfg.section, own and ef or cf) end, function(v)
                    Wake(r)
                    Store.SetOverride(r, cfg.section, ef, v)
                    Relay()
                end, not own and function()
                    Store.SetOverride(r, cfg.section, ef, nil)
                    Relay()
                end or nil)
            end)
            AT.Tooltip(fin, "Gradient end color",
                "Click to pick the gradient's end color while it holds. Right-click to keep the bar's own.")
        end
        local x = Kit.RedX(row, 17)
        x:SetPoint("LEFT", sw, "RIGHT", 8, 0)
        AT.Tooltip(x, "Remove this step")
        local function Nudge(n)
            local r = ctx()
            if r then Put(r, (tonumber(R(r, cfg.section, vf)) or 0) + n * Step(r)) end
        end
        local hold = { top = function()
            local r = ctx()
            return r and AT.HoldTop((Max(r) - (defs[vf].min or 0)) / Step(r))
        end }
        AT.HoldRepeat(dec, function(n) Nudge(-n) end, hold)
        AT.HoldRepeat(inc, Nudge, hold)
        -- Enter or a click away saves a typed number to the bar it was typed
        -- for; Escape puts the saved one back. A click away with nothing typed
        -- writes nothing, so bars edited together keep their own numbers.
        box:SetScript("OnEditFocusGained", function(self)
            self._bar, self._was = ctx(), self:GetText()
        end)
        box:SetScript("OnEditFocusLost", function(self)
            local r, txt = self._bar, self:GetText() or ""
            self._bar = nil
            local v = tonumber(txt:match("^%s*(%-?[%d%.]+)"))
            if r and v and txt ~= self._was then Save(r, v) end
            local now = ctx()
            if now then self:SetText(Shown(now)) end
        end)
        box:SetScript("OnEnterPressed", function(self)
            self._was = nil
            self:ClearFocus()
            Relay()
        end)
        box:SetScript("OnEscapePressed", function(self)
            self._bar = nil
            self:ClearFocus()
            Relay()
        end)
        local function Unset(r)
            Store.SetOverride(r, cfg.section, cf, nil)
            Relay()
        end
        if onText then
            sw:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            AT.Tooltip(sw, "Text color", "Right-click to use this step's fill color.")
        end
        sw:SetScript("OnClick", function(_, btn)
            local r = ctx()
            if not r then return end
            if onText and btn == "RightButton" then return Unset(r) end
            local follows = onText and not BX.HasOwn(r, cfg, cf)
            PickColor(function() return R(r, cfg.section, cf) end, function(v)
                Wake(r)
                Store.SetOverride(r, cfg.section, cf, v)
                Relay()
            end, follows and function() Unset(r) end or nil, onText)
        end)
        x:SetScript("OnClick", function()
            local r = ctx()
            if r and BX.RemoveStep(r, cfg, i) then
                Wake(r)
                Relay()
            end
        end)
        row._sync = function()
            local r = ctx()
            if not (r and Vis()) then return end
            dec:SetPoint("LEFT", Lead(row, lbl), 0)
            if not box:HasFocus() then box:SetText(Shown(r)) end
            unit:SetText(cfg.unit and cfg.unit(r) or "")
            sw:SetColor(R(r, cfg.section, cf) or { 1, 1, 1, 1 })
            if fin then
                local on, own = EndOn(r), BX.HasEnd(r, cfg, i)
                fin:SetShown(on)
                fin.tex:SetShown(own)
                keep:SetShown(not own)
                local c = own and R(r, cfg.section, EndField(cfg, i))
                if c then fin:SetColor(c, c[4] or 1) end
                -- a longer word for "keep" widens its box
                fin:SetWidth(own and 40 or math.max(40, math.ceil(keep:GetStringWidth()) + 10))
                x:SetPoint("LEFT", on and fin or sw, "RIGHT", 8, 0)
            end
            x:SetShown(Count(r, cfg) > 1)
        end
    end
    local function AddVis()
        if not vis() then return false end
        local r = ctx()
        return r ~= nil and Count(r, cfg) < cfg.max
    end
    local row = AT.AddRow(pg, 30, AddVis)
    -- the add in green on a green edge, as + Add a trigger
    local add = CreateFrame("Button", nil, row, "BackdropTemplate")
    AT.Skin(add, { 0, 0, 0 }, Kit.GREEN_EDGE)
    add:SetBackdropColor(0, 0, 0, 0)
    add.fs = Font(add, 12, Kit.GREEN)
    add.fs:SetPoint("CENTER", 0, 0)
    add.fs:SetText(Tr(cfg.addWord))
    add:SetSize(Kit.Measure(add.fs) + 24, 22)
    local function Edge(c) add:SetBackdropBorderColor(c[1], c[2], c[3], 1) end
    add:SetScript("OnEnter", function() Edge(Kit.GREEN) end)
    add:SetScript("OnLeave", function() Edge(Kit.GREEN_EDGE) end)
    add:SetPoint("LEFT", 10, 0)
    add:SetScript("OnClick", function()
        local r = ctx()
        if not r then return end
        Wake(r)
        Store.SetOverride(r, cfg.section, cfg.count, Count(r, cfg) + 1)
        Relay()
    end)
end

-- the three step tables the editor's blocks draw
BX.STEPS = {
    stacks = { section = "stackcolors", on = "scEnabled", prefix = "sc", count = "scCount", max = 5, label = "From stack",
        base = "From 1", addWord = "+ Add step", top = function(r)
            local n = NS.Bars and NS.Bars.MaxStacksFor and NS.Bars.MaxStacksFor(r)
            return tonumber(n) or 99
        end },
    time = { section = "thresholds", on = "threshEnabled", prefix = "thresh", count = "threshCount", max = 3, txt = true, label = "Time left under",
        addWord = "+ Add step",
        unit = function(r) return On(r, "thresholds", "threshAsSeconds") and "s" or "%" end,
        step = function(r)
            return (r.barKind == "swing" or (r.barKind == "cast" and On(r, "thresholds", "threshAsSeconds"))) and 0.1 or 1
        end },
    -- a texture's time text: its own colors, nothing else to follow
    texTime = { section = "texstate", on = "timeTextOn", prefix = "timeText", count = "timeTextCount", max = 4, label = "Time left under",
        addWord = "+ Add step", unit = function() return "s" end,
        reveal = function(r) if r then BX.PickFx(r, "Time Left", "text") end end },
    health = { section = "healththresholds", on = "hpthEnabled", prefix = "hpth", count = "hpthCount", max = 3, fin = true, label = "Threshold (%)",
        base = "Normal", addWord = "+ Add threshold" },
}

-- Stacks and Points: Color by where the bar draws a cell per stack, then the
-- steps, or a numbered colour per stack in lines as wide as the panel.
-- SectionRows: the editor's row builder; rows: what draws the steps.
BX.EACH_W, BX.EACH_H = 34, 34
function BX.StackRows(pg, ctx, vis, SectionRows, rows)
    SectionRows(pg, "bar", "stackcolors", ctx, vis, { "scBy" })
    local function Each()
        if not vis() then return false end
        local r = ctx()
        return r ~= nil and EachOn(r)
    end
    rows(function()
        if not vis() then return false end
        local r = ctx()
        return r ~= nil and not EachOn(r)
    end)
    BX.EachRow(pg, ctx, Each, { section = "stackcolors", field = "scEachColors", word = "Stack %s",
        count = function(r) return NS.Bars.StackCells(r) end })
end

-- Charges: the full and the recharging charges' colours, then one per charge.
function BX.ChargeRows(pg, ctx, vis, SectionRows)
    SectionRows(pg, "bar", "segments", ctx, vis,
        { "fullColorEnabled", "fullColor", "rechargeColorEnabled", "rechargeColor", "chargeColorsOn" })
    BX.EachRow(pg, ctx, function()
        if not vis() then return false end
        local r = ctx()
        return r ~= nil and On(r, "segments", "chargeColorsOn")
    end, { section = "segments", field = "chargeColors", word = "Charge %s",
        count = function(r) return NS.Bars.ChargeCells(r) end })
end

-- A numbered colour per part of a bar, saved as one list (Schema.StackList), in
-- lines as wide as the panel. cfg = { section, field, word, count(rec) }
function BX.EachRow(pg, ctx, Each, cfg)
    local row = AT.AddRow(pg, BX.EACH_H, Each)
    row._cells = {}
    local function ColorOf(r, i)
        return NS.Schema.StackList(R(r, cfg.section, cfg.field))[i] or R(r, "fill", "color")
    end
    local function Set(r, i, c)
        local list = {}
        for k, v in pairs(NS.Schema.StackList(R(r, cfg.section, cfg.field))) do list[k] = v end
        list[i] = c
        Store.SetOverride(r, cfg.section, cfg.field, NS.Schema.StackListText(list))
        AT.LayoutPage(pg)
    end
    local function Cell(i)
        local c = row._cells[i]
        if c then return c end
        c = CreateFrame("Frame", nil, row)
        c:SetSize(BX.EACH_W, BX.EACH_H)
        c.fs = Font(c, 10, COL.dim)
        c.fs:SetPoint("TOP", 0, -1)
        c.fs:SetText(tostring(i))
        c.sw = AT.MakeSwatch(c, 28, 16)
        c.sw:SetPoint("TOP", 0, -14)
        c.sw:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        c.sw:SetScript("OnClick", function(_, button)
            local r = ctx()
            if not r then return end
            if button == "RightButton" then Set(r, i, nil) return end
            PickColor(function() return ColorOf(r, i) end, function(v) Set(r, i, v) end)
        end)
        AT.Tooltip(c.sw, Tr(cfg.word):format(i), "Right-click: the bar's own color again.")
        row._cells[i] = c
        return c
    end
    row._sync = function()
        local r = ctx()
        if not (r and Each()) then return end
        local n = cfg.count(r)
        local perRow = math.max(1, math.floor(((AT.RowRoom(row) or 340) - 10) / BX.EACH_W))
        for i = 1, n do
            local c = Cell(i)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 7 + (i - 1) % perRow * BX.EACH_W, -math.floor((i - 1) / perRow) * BX.EACH_H)
            c.sw:SetColor(ColorOf(r, i) or COL.arc)
            c:Show()
        end
        for i = n + 1, #row._cells do row._cells[i]:Hide() end
        local h = math.ceil(n / perRow) * BX.EACH_H
        if row._h ~= h then
            row._h = h
            row:SetHeight(h)
        end
    end
end

-- Whether effect `fx` of trigger `sub` is the open card, and how a search hit
-- on one of its rows opens it. The search's walk sees every card.
local function CardOf(ctx, vis, sub)
    local function Card(fx, fx2)
        return function()
            if not vis() then return false end
            local r = ctx()
            if not r then return false end
            local open = BX.FxOpen(r, sub)
            return open == fx or (fx2 ~= nil and open == fx2) or Walking()
        end
    end
    local function Reveal(fx)
        return { reveal = function()
            local r = ctx()
            if r then BX.PickFx(r, sub, fx) end
        end }
    end
    return Card, Reveal
end

-- Time left's cards. Fill color: the steps. Text color: the same steps, with
-- colors of their own or the fill's. Glow:
-- the time it starts under. The aura's length and how the times count stand in
-- each. The card is the switch: no row for Color duration text too.
-- SectionRows: the editor's row builder.
function BX.TimeRows(pg, ctx, vis, SectionRows)
    local Card, Reveal = CardOf(ctx, vis, "Time left")
    local function Only(fx)
        return function()
            if not vis() then return false end
            local r = ctx()
            return r ~= nil and BX.FxOpen(r, "Time left") == fx
        end
    end
    SectionRows(pg, "bar", "thresholds", ctx, vis, { "threshRef" })
    BX.StepsRows(pg, ctx, Only("fill"), BX.STEPS.time)
    BX.StepsRows(pg, ctx, Only("text"), BX.STEPS.time, true, true)
    SectionRows(pg, "bar", "thresholds", ctx, Card("glow"), { "threshGlowAt" }, Reveal("glow"))
    SectionRows(pg, "bar", "thresholds", ctx, vis, { "threshAsSeconds", "threshCdSeconds", "threshBlend" })
    SectionRows(pg, "bar", "thresholds", ctx, Card("glow"), { "threshGlowType", "threshGlowColor" }, Reveal("glow"))
end

-- A texture's Time Left. Look: the picture's color and opacity under one time
-- left. Text color: the time text's steps, in seconds.
function BX.TexTimeRows(pg, ctx, vis, SectionRows)
    local Card, Reveal = CardOf(ctx, vis, "Time Left")
    SectionRows(pg, "bar", "texstate", ctx, Card("look"), { "timeUnit", "timePct", "timeSec", "timeLen", "timeColor" }, Reveal("look"))
    local text = Card("text")
    AT.RowDesc(pg, "Turn on Time left text on the Text tab to see these colors.", 20, function()
        if not text() then return false end
        local r = ctx()
        return r ~= nil and not On(r, "pictext", "ptTimeShow")
    end)
    BX.StepsRows(pg, ctx, text, BX.STEPS.texTime)
end

-- Stacks' cards. Fill color and Text color: the same colours by count, so one
-- set of rows stands in both. Glow: the count it starts from.
-- steps: what draws the steps (BX.StackRows' rows).
function BX.StackCards(pg, ctx, vis, SectionRows, steps)
    local Card, Reveal = CardOf(ctx, vis, "Stacks")
    local colors = Card("fill", "text")
    BX.StackRows(pg, ctx, colors, SectionRows, steps)
    SectionRows(pg, "bar", "stackcolors", ctx, colors, { "maxColorEnabled", "maxColor" })
    SectionRows(pg, "bar", "stackcolors", ctx, Card("glow"), { "scGlowFrom", "scGlowType", "scGlowColor" }, Reveal("glow"))
end

-- a cast bar's two triggers with more than one effect: a card per effect, the
-- card the switch. rows = { [effect] = its rows }
function BX.CastRows(pg, ctx, vis, SectionRows, sub, rows)
    local Card, Reveal = CardOf(ctx, vis, sub)
    for _, d in ipairs(BX.FX_OF[sub]) do
        SectionRows(pg, "bar", "fill", ctx, Card(d.fx), rows[d.fx], Reveal(d.fx))
    end
end

-- Remove trigger on While: its conditions, both lists' Any / All, the range
-- rule and the Fill color go; the fade's opacity and time stay as they were.
-- Remove trigger on Glows: every glow's rows and its aura and spell picks
function BX.ClearGlows(r)
    if not r then return end
    Store.ClearSection(r, "glows")
    if type(r.driver) == "table" then r.driver.glows = nil end
end

function BX.ClearWhile(r)
    local C = NS.Conditions
    if not (r and r.c) then return end
    for _, list in ipairs({ "showWhen", "fadeWhen" }) do
        if C and C.Clear then C.Clear(r, list) else r.c[list] = nil end
        r.c[list .. "All"] = nil
    end
    if C and C.SetRangeMode then C.SetRangeMode(r, "off") else r.c.rangeMode = nil end
    r.c.fadeTint = nil
    Store.Dirty("style", r.id)
    if C and C.Queue then C.Queue() end
end

-- While's Look: the bar's Fill color while the conditions hold (Bars\AD_BarTint.lua).
function BX.WhileTint(r) return r and r.c and r.c.fadeTint or nil end
function BX.SetWhileTint(r, color)
    r.c = r.c or {}
    r.c.fadeTint = color or nil
    Store.Dirty("style", r.id)
    local C = NS.Conditions
    if C and C.Queue then C.Queue() end
end

function BX.WhileRows(pg, ctx, vis)
    local function Vis()
        if not vis() then return false end
        local r = ctx()
        local T = NS.Bars and NS.Bars.Tint
        return r ~= nil and not r._adMulti and T ~= nil and T.Allowed(r)
    end
    AT.Section(pg, "Look while it holds", { visibleFn = Vis })
    AT.RowToggle(pg, "Fill color",
        function() local r = ctx() return r ~= nil and BX.WhileTint(r) ~= nil end,
        function(on)
            local r = ctx()
            if not r then return end
            BX.SetWhileTint(r, on and (BX.WhileTint(r) or { 0.357, 0.616, 0.941, 1 }) or nil)
            AT.LayoutPage(pg)
        end, Vis)
    AT.RowColor(pg, "Color",
        function() local r = ctx() return (r and BX.WhileTint(r)) or { 0.357, 0.616, 0.941, 1 } end,
        function(c) local r = ctx() if r then BX.SetWhileTint(r, c) end end,
        function()
            if not Vis() then return false end
            local r = ctx()
            return r ~= nil and BX.WhileTint(r) ~= nil
        end, { alpha = true })
end
