-- AD_BarTriggersUI: a bar's triggers on another spell or an aura on the bar
-- editor's Effects tab (Bars\AD_BarTriggers.lua): one block per slot, its
-- sub-tab the slot's key ("xt<k>"); each effect's rows show under its folder
-- tab (Opacity, Fill color, Glow). UI\AD_BarEffects.lua lists the slots, adds
-- them from its two tiles and lays their source rows under the head.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end
local AT = NS.AT
local Store = NS.Store

local BTU = {}
Options.BarTriggersUI = BTU

BTU.STYLES = { { value = "pixel", text = "Pixel" }, { value = "autocast", text = "Autocast" } }

local function R(r, k, part) return Store.Resolve(r, "states", "xt" .. k .. part) end
local function Set(r, k, part, v)
    Store.SetOverride(r, "states", "xt" .. k .. part, v)
    Store.Dirty("style", r.id)
end

-- AD_Options calls this while it builds the bar pane, with its block kit.
function Options.BarTriggerRows(pg, ctx, win, c)
    local XT = NS.ExtTriggers
    local BX = Options.BarEffects
    if not (XT and BX) then return end
    for k = 1, XT.SLOTS do
        if Options.BuildYield then Options.BuildYield() end
        local sub = "xt" .. k
        local pre = "xt" .. k
        local fields = { pre .. "AlphaOn", pre .. "Alpha", pre .. "FillOn", pre .. "FillColor", pre .. "Glow",
            pre .. "GlowType", pre .. "GlowColor" }
        c.BarBlock("Trigger " .. k, "states", "Effects", fields,
            function(r) return XT.Kind(r, k) ~= nil end, sub, true, { noTitle = true, rows = function(vis)
                local function Open(fx)
                    return function()
                        local r = ctx()
                        -- the settings search walks every effect's rows
                        local S = Options.Search
                        return vis() and r ~= nil and (BX.FxOpen(r, sub) == fx or (S ~= nil and S.indexing == true))
                    end
                end
                AT.RowSlider(pg, "Opacity",
                    function() local r = ctx() return r and (tonumber(R(r, k, "Alpha")) or 0) or 0 end,
                    function(v) local r = ctx() if r then Set(r, k, "Alpha", v) end end,
                    0, 1, 0.05, true, Open("alpha"))
                AT.RowColor(pg, "Fill color",
                    function() local r = ctx() return r and R(r, k, "FillColor") or { 0.85, 0.2, 0.2, 1 } end,
                    function(v) local r = ctx() if r then Set(r, k, "FillColor", v) end end,
                    Open("fill"), { alpha = true })
                AT.RowDropdown(pg, win, "Style",
                    function() local r = ctx() return r and R(r, k, "GlowType") or "pixel" end,
                    function(v) local r = ctx() if r then Set(r, k, "GlowType", v) end end,
                    function() return BTU.STYLES end, Open("glow"))
                AT.RowColor(pg, "Color",
                    function() local r = ctx() return r and R(r, k, "GlowColor") or { 0.95, 0.95, 0.32, 1 } end,
                    function(v) local r = ctx() if r then Set(r, k, "GlowColor", v) end end,
                    Open("glow"), { alpha = true })
            end })
    end
end
