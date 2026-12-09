-- AD_MySounds: the player's own sound files (Settings > My sounds), an account-wide list of names and files kept in Interface\ArcAurasSounds, outside the addon so an update never touches them.
-- Every entry is registered with LibSharedMedia under its name and Core\AD_Sounds.lua lists it in every sound dropdown, so a picked name is stored like any other sound name.
local ADDON, NS = ...

local MS = {}
NS.MySounds = MS

MS.FOLDER = "Interface\\ArcAurasSounds\\"
MS.MAX = 20
MS.NAME_MAX = 40
MS.FILE_MAX = 80
-- names whose last Play found no file this session; a restart may bring it
MS.missing = {}
MS.rev = 0

local function Trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- A name every list can show and a file can be named after: not empty, none
-- of ours or the game's keys, no escape codes or path marks. nil when it
-- cannot be one.
function MS.CleanName(s)
    if type(s) ~= "string" then return nil end
    local n = Trim(s)
    if n == "" or #n > MS.NAME_MAX then return nil end
    if n:find("[|:\\/]") or n:find("..", 1, true) or n:sub(1, 4) == "kit:" or n == "None" then return nil end
    return n
end

-- The file inside the folder: the name's own when left empty, .ogg added when
-- it has no sound ending. Never a path out of the folder.
function MS.CleanFile(s, name)
    local f = Trim(type(s) == "string" and s or ""):gsub("/", "\\")
    f = f:gsub("^[Ii][Nn][Tt][Ee][Rr][Ff][Aa][Cc][Ee]\\[Aa][Rr][Cc][Aa][Uu][Rr][Aa][Ss][Ss][Oo][Uu][Nn][Dd][Ss]\\", "")
    if f == "" and name then f = name end
    if f == "" or #f > MS.FILE_MAX or f:find("..", 1, true) or f:find(":", 1, true) or f:find("|", 1, true)
        or f:sub(1, 1) == "\\" then
        return nil
    end
    local tail = f:sub(-4):lower()
    if tail ~= ".ogg" and tail ~= ".mp3" then f = f .. ".ogg" end
    return f
end

local function Saved()
    local Store = NS.Store
    local t = Store and Store.GetSetting and Store.GetSetting("mySounds")
    return type(t) == "table" and t or nil
end

-- The saved list, cleaned: { name, file = as typed ("" = the name's own),
-- path }. Rebuilt only when the saved table or a write changes it.
local cache = { src = false, rev = -1, list = {}, byName = {} }
function MS.List()
    local src = Saved() or false
    if cache.src == src and cache.rev == MS.rev then return cache.list end
    local list, by = {}, {}
    for _, e in ipairs(src or {}) do
        local n = type(e) == "table" and MS.CleanName(e.name) or nil
        local typed = n and type(e.file) == "string" and Trim(e.file) or ""
        local f = n and MS.CleanFile(typed, n)
        if n and f and not by[n] and #list < MS.MAX then
            local it = { name = n, file = (typed ~= "") and f or "", path = MS.FOLDER .. f }
            list[#list + 1] = it
            by[n] = it
        end
    end
    cache.src, cache.rev, cache.list, cache.byName = src, MS.rev, list, by
    return list
end

function MS.Find(name)
    if type(name) ~= "string" or name == "" then return nil end
    MS.List()
    return cache.byName[name]
end

function MS.PathFor(name)
    local it = MS.Find(name)
    return it and it.path or nil
end

-- The file a name and a typed file would play, for the rows before a save.
function MS.FileFor(name, file)
    return MS.CleanFile(file, MS.CleanName(name))
end

-- Hands every entry to LibSharedMedia, so other addons' pickers list them too.
-- The library keeps the first file a name gets and has no way to take one
-- back: a renamed or removed entry stays in their lists until a reload.
MS.handed = {}
function MS.Register(lsm)
    if not lsm then
        local S = NS.Sounds
        lsm = S and S.Lib and S.Lib()
    end
    if not lsm then return end
    for _, it in ipairs(MS.List()) do
        if not lsm:IsValid("sound", it.name) then
            lsm:Register("sound", it.name, it.path)
            MS.handed[it.name] = true
        end
    end
end

-- A name this session handed to the library and then took off the list: the
-- library still has its file, but Arc Auras treats it as gone.
function MS.Gone(name)
    return MS.handed[name] == true and MS.Find(name) == nil
end

local function Write(list)
    local Store = NS.Store
    if not (Store and Store.SetSetting) then return false end
    local out = {}
    for _, e in ipairs(list) do
        out[#out + 1] = { name = e.name, file = (e.file ~= nil and e.file ~= "") and e.file or nil }
    end
    MS.rev = MS.rev + 1
    Store.SetSetting("mySounds", (#out > 0) and out or nil)
    MS.Register()
    return true
end

local function Copy()
    local out = {}
    for _, it in ipairs(MS.List()) do out[#out + 1] = { name = it.name, file = it.file } end
    return out
end

-- Saves a new entry. Returns its name, or nil and why ("name", "file",
-- "full"); a name already in the list is returned with "have" and kept as it is.
function MS.Add(name, file)
    local n = MS.CleanName(name)
    if not n then return nil, "name" end
    local typed = Trim(type(file) == "string" and file or "")
    local f = MS.CleanFile(typed, n)
    if not f then return nil, "file" end
    if MS.Find(n) then return n, "have" end
    local list = Copy()
    if #list >= MS.MAX then return nil, "full" end
    list[#list + 1] = { name = n, file = (typed ~= "") and f or "" }
    MS.missing[n] = nil
    Write(list)
    return n
end

-- Changes entry i's name or file (nil leaves it). A bad or taken name keeps
-- the old one. Returns true when something was saved.
function MS.Set(i, name, file)
    local list = Copy()
    local e = list[i]
    if not e then return false end
    local was = e.name
    if name ~= nil then
        local n = MS.CleanName(name)
        if n and (n == e.name or not MS.Find(n)) then e.name = n end
    end
    if file ~= nil then
        local typed = Trim(type(file) == "string" and file or "")
        local f = MS.CleanFile(typed, e.name)
        if f then e.file = (typed ~= "") and f or "" end
    end
    MS.missing[was] = nil
    MS.missing[e.name] = nil
    return Write(list)
end

function MS.Remove(i)
    local list = Copy()
    local e = list[i]
    if not e then return false end
    table.remove(list, i)
    MS.missing[e.name] = nil
    return Write(list)
end
