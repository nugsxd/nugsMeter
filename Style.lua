--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Style.lua
-- The look: media lists, the default style, the three presets, and the list of
-- views a window can show.
--
-- One style table drives every window. A window can be given its own copy, which
-- is the whole of "per-window look" - there is no inheritance chain to reason
-- about, a window either follows the shared look or owns all of its own.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

--------------------------------------------------------------------------------
-- Views
-- In the order the view menu lists them. `perSecondPrimary` means the big number
-- is the per-second one; `noPerSecond` means a per-second figure is meaningless.
-- `targets`: the hover card lists who was hit. `namesOther`: a spell line is about
-- somebody else's hit, so it names them. `enemies`: the rows are the enemies.
-- The labels prefer the game's own strings so they read the same as its meter.
--------------------------------------------------------------------------------
local T = (Enum and Enum.DamageMeterType) or {}

local function L(globalName, fallback)
    local s = _G[globalName]
    return (type(s) == "string" and s ~= "") and s or fallback
end

NM.VIEWS = {
    { type = T.DamageDone or 0,  label = L("DAMAGE_METER_TYPE_DAMAGE_DONE", "Damage Done"), short = "Damage", group = "Damage", targets = true },
    { type = T.Dps or 1,         label = L("DAMAGE_METER_TYPE_DPS", "DPS"), short = "DPS", group = "Damage", perSecondPrimary = true, targets = true },
    { type = T.DamageTaken or 7, label = L("DAMAGE_METER_TYPE_DAMAGE_TAKEN", "Damage Taken"), short = "Taken", group = "Damage", namesOther = true },
    { type = T.AvoidableDamageTaken or 8, label = L("DAMAGE_METER_TYPE_AVOIDABLE_DAMAGE_TAKEN", "Avoidable Damage Taken"), short = "Avoidable", group = "Damage", namesOther = true },
    { type = T.EnemyDamageTaken or 10, label = L("DAMAGE_METER_TYPE_ENEMY_DAMAGE_TAKEN", "Enemy Damage Taken"), short = "Enemies", group = "Damage", noIcon = true, namesOther = true, enemies = true },
    { type = T.HealingDone or 2, label = L("DAMAGE_METER_TYPE_HEALING_DONE", "Healing Done"), short = "Healing", group = "Healing" },
    { type = T.Hps or 3,         label = L("DAMAGE_METER_TYPE_HPS", "HPS"), short = "HPS", group = "Healing", perSecondPrimary = true },
    { type = T.Absorbs or 4,     label = L("DAMAGE_METER_TYPE_ABSORBS", "Absorbs"), short = "Absorbs", group = "Healing" },
    { type = T.Interrupts or 5,  label = L("DAMAGE_METER_TYPE_INTERRUPTS", "Interrupts"), short = "Interrupts", group = "Actions", noPerSecond = true },
    { type = T.Dispels or 6,     label = L("DAMAGE_METER_TYPE_DISPELS", "Dispels"), short = "Dispels", group = "Actions", noPerSecond = true },
    { type = T.Deaths or 9,      label = L("DAMAGE_METER_TYPE_DEATHS", "Deaths"), short = "Deaths", group = "Actions", noPerSecond = true, deaths = true },
}

function NM.ViewInfo(viewType)
    for _, v in ipairs(NM.VIEWS) do
        if v.type == viewType then return v end
    end
    return NM.VIEWS[1]
end

--------------------------------------------------------------------------------
-- Media
-- Stock entries always work. LibSharedMedia is borrowed when some other addon has
-- loaded it, never required.
--------------------------------------------------------------------------------
local STOCK_TEXTURES = {
    { name = "Flat",               path = "Interface\\Buttons\\WHITE8X8" },
    { name = "Blizzard Raid Bar",  path = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
    { name = "Blizzard",           path = "Interface\\TargetingFrame\\UI-StatusBar" },
    { name = "Blizzard Character", path = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar" },
    { name = "Cast Bar",           path = "Interface\\CastingBar\\UI-CastingBar-Fill" },
    { name = "Otravi",             path = "Interface\\PVPFrame\\UI-PVP-Progress-Bar" },
}

local STOCK_FONTS = {
    { name = "Friz Quadrata TT", path = "Fonts\\FRIZQT__.TTF" },
    { name = "Arial Narrow",     path = "Fonts\\ARIALN.TTF"   },
    { name = "Skurri",           path = "Fonts\\SKURRI.TTF"   },
    { name = "Morpheus",         path = "Fonts\\MORPHEUS.TTF" },
}

local function MediaList(stock, lsmKind)
    local list, seen = {}, {}
    for _, entry in ipairs(stock) do
        list[#list + 1] = entry
        seen[entry.name] = true
    end
    local LSM = _G.LibStub and _G.LibStub("LibSharedMedia-3.0", true)
    if LSM then
        local ok, names = pcall(LSM.List, LSM, lsmKind)
        if ok and type(names) == "table" then
            for _, name in ipairs(names) do
                if not seen[name] then
                    local ok2, path = pcall(LSM.Fetch, LSM, lsmKind, name)
                    if ok2 and type(path) == "string" then
                        list[#list + 1] = { name = name, path = path }
                        seen[name] = true
                    end
                end
            end
        end
    end
    return list
end

function NM.TextureList() return MediaList(STOCK_TEXTURES, "statusbar") end
function NM.FontList()    return MediaList(STOCK_FONTS, "font") end

-- One name to one path. Asked for directly rather than looked up in the lists above:
-- those fetch every texture and font you have installed, and this runs for every row.
local function MediaPath(stock, lsmKind, name)
    for _, e in ipairs(stock) do
        if e.name == name then return e.path end
    end
    local LSM = _G.LibStub and _G.LibStub("LibSharedMedia-3.0", true)
    if LSM and name then
        local ok, path = pcall(LSM.Fetch, LSM, lsmKind, name, true)
        if ok and type(path) == "string" then return path end
    end
    return stock[1].path
end

function NM.TexturePath(name) return MediaPath(STOCK_TEXTURES, "statusbar", name) end
function NM.FontPath(name)    return MediaPath(STOCK_FONTS, "font", name) end

--------------------------------------------------------------------------------
-- Style
--------------------------------------------------------------------------------
NM.STYLE_DEFAULTS = {
    -- Bars
    barHeight   = 18,
    barSpacing  = 1,
    barTexture  = "Flat",
    barColorMode = "class",                  -- class | custom
    barColor    = { 0.35, 0.72, 1.00, 1 },
    barAlpha    = 0.85,
    trackColor  = { 1, 1, 1, 0.05 },         -- the empty lane behind each bar
    icon        = "spec",                    -- spec | class | none
    smooth      = true,

    -- Text
    font        = "Friz Quadrata TT",
    fontSize    = 11,
    outline     = "",                        -- "" | OUTLINE | THICKOUTLINE
    shadow      = true,
    nameColorMode = "white",                 -- white | class
    showRank    = true,
    shortNames  = true,                      -- drop the realm
    showTotal   = true,
    showPerSecond = true,
    showPercent = true,
    abbreviate  = "thousands",              -- off | thousands (1.2K) | millions (1.2M)
    separators  = true,                      -- 1,234,567 rather than 1234567

    -- Window
    bgColor     = { 0.04, 0.04, 0.05, 0.72 },
    bgImage     = "",                        -- a file the player drops in; "" = none
    bgImageAlpha = 1,
    borderSize  = 1,                         -- pixels; 0 = no border
    borderColor = { 0, 0, 0, 1 },
    header      = true,                      -- the title strip; always shown while unlocked
    showReset   = true,                      -- the reset button on the title strip
    headerColor = { 0.08, 0.08, 0.09, 0.95 },
    accent     = { 0.35, 0.72, 1.00, 1 },
    headerFont  = "Friz Quadrata TT",       -- the title bar has its own font
    headerFontSize = 11,
}

-- A preset only writes the keys it names, so it changes the look without touching
-- choices that are about content (which numbers, ranks, names).
NM.PRESETS = {
    {
        key = "clean", label = "Clean",
        hint = "Flat bars, soft background, spec icons.",
        style = {
            barHeight = 18, barSpacing = 1, barTexture = "Flat", barAlpha = 0.85,
            barColorMode = "class", trackColor = { 1, 1, 1, 0.05 }, icon = "spec",
            font = "Friz Quadrata TT", fontSize = 11, outline = "", shadow = true,
            headerFont = "Friz Quadrata TT",
            bgColor = { 0.04, 0.04, 0.05, 0.72 }, borderSize = 1,
            borderColor = { 0, 0, 0, 1 },
            headerColor = { 0.08, 0.08, 0.09, 0.95 },
        },
    },
    {
        key = "compact", label = "Compact",
        hint = "Thin bars, no icons, more players in less space.",
        style = {
            barHeight = 14, barSpacing = 0, barTexture = "Flat", barAlpha = 0.75,
            barColorMode = "class", trackColor = { 1, 1, 1, 0.03 }, icon = "none",
            font = "Arial Narrow", fontSize = 11, outline = "OUTLINE", shadow = false,
            headerFont = "Arial Narrow",
            bgColor = { 0, 0, 0, 0.55 }, borderSize = 0,
            borderColor = { 0, 0, 0, 1 },
            headerColor = { 0, 0, 0, 0.85 },
        },
    },
    {
        key = "classic", label = "Classic",
        hint = "Textured bars and class icons, the look meters have always had.",
        style = {
            barHeight = 20, barSpacing = 1, barTexture = "Blizzard Raid Bar", barAlpha = 1,
            barColorMode = "class", trackColor = { 0, 0, 0, 0.35 }, icon = "class",
            font = "Friz Quadrata TT", fontSize = 12, outline = "", shadow = true,
            headerFont = "Friz Quadrata TT",
            bgColor = { 0, 0, 0, 0.6 }, borderSize = 1,
            borderColor = { 0, 0, 0, 1 },
            headerColor = { 0.12, 0.10, 0.06, 0.95 },
        },
    },
}

local function Copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = Copy(x) end
    return out
end
NM.Copy = Copy

function NM.ApplyPreset(style, key)
    for _, p in ipairs(NM.PRESETS) do
        if p.key == key then
            for k, v in pairs(p.style) do style[k] = Copy(v) end
            return true
        end
    end
end

-- 0.1.x had one "short | full" setting; it is now two (when to shorten, and
-- separators), and "full" meant never shortening.
-- 0.1.3 and earlier: an on/off "border" (always 1 px black) and one font for the
-- whole window. The title bar keeps the font it was already drawn in.
function NM.MigrateStyle(style)
    if style.numberFormat == "full" and style.abbreviate == nil then style.abbreviate = "off" end
    style.numberFormat = nil
    if style.border ~= nil then
        if style.borderSize == nil then style.borderSize = style.border and 1 or 0 end
        style.border = nil
    end
    if style.headerFont == nil and style.font ~= nil then style.headerFont = style.font end
end

-- The style a window draws with.
function NM.StyleFor(cfg)
    if cfg and cfg.style then return cfg.style end
    return NM.db.style
end

-- Gives a window its own look (a copy of the shared one), or takes it away.
function NM.SetOwnStyle(cfg, own)
    if own and not cfg.style then
        cfg.style = Copy(NM.db.style)
    elseif not own then
        cfg.style = nil
    end
end

function NM.ClassColor(classFilename)
    if classFilename and classFilename ~= "" then
        local c = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[classFilename])
               or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFilename])
        if c then return c.r, c.g, c.b end
    end
    return 0.6, 0.6, 0.6
end
