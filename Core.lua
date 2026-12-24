--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Core.lua
-- Saved settings, the event hub, the refresh driver and the slash command.
--
-- WHAT THIS ADDON CAN AND CANNOT DO, AND WHY
--
-- Since 12.0 no addon can count damage itself: the combat log is closed. Every
-- meter on retail is a view onto C_DamageMeter, the game's own tally. What decides
-- how good a meter can be is therefore not the maths but the display, and mid-fight
-- that display is working with SECRET values - numbers the addon may hand to a
-- widget but may not read, compare or compute with. From the 12.1.7 API docs:
--
--   * AbbreviateLargeNumbers / BreakUpLargeNumbers, FontString:SetText and
--     SetFormattedText, StatusBar:SetMinMaxValues / SetValue, Texture:SetTexture
--     and Ambiguate all accept secrets from addon code. So names, amounts,
--     per-second numbers, bars and spec icons are all live in combat.
--   * Anything needing arithmetic is not. The one trick for a live percentage (a
--     colour curve) is AllowedWhenUntainted, so percentages appear once the fight
--     ends and the values turn plain - Blizzard's own meter is the only one that
--     can show them mid-pull.
--   * Rows can't be sorted (that needs comparison), so they come in the game's
--     order, which is already ranked for the view being shown.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

NM.name    = ADDON_NAME
NM.Menu    = NM.Kit.Menu   -- the popup list every menu here uses, from nugsUI.lua
NM.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version"))
             or "0.1.0"

-- The install folder this client runs from. Forever's interface number is 16001,
-- retail's 120000+, so the major version tells them apart.
function NM.ClientFolder()
    local toc = GetBuildInfo and select(4, GetBuildInfo())
    if type(toc) == "number" and toc < 20000 then return "_forever_" end
    return "_retail_"
end

local PREFIX = "|cff6fc2ffnugsMeter|r: "
function NM.Print(msg)
    print(PREFIX .. tostring(msg))
end

--------------------------------------------------------------------------------
-- Secret values
--------------------------------------------------------------------------------
local issecretvalue = _G.issecretvalue

function NM.IsSecret(v)
    if v == nil or not issecretvalue then return false end
    return issecretvalue(v) and true or false
end

-- nil when the value may not be computed with right now.
function NM.Plain(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

--------------------------------------------------------------------------------
-- Saved settings
--------------------------------------------------------------------------------
NM.DEFAULTS = {
    locked          = false,
    shown           = true,        -- the "hide every window" switch
    showWhen        = "always",    -- always | group | instance
    hoverDetails    = true,        -- pointing at a player shows their spells and targets
    hoverSpells     = 6,
    hoverTargets    = 5,
    switchToCurrent = true,        -- a pull moves windows showing an old fight to Current
    alwaysShowMe    = true,        -- your row stays visible even when you rank below the fold
    hideBlizzard    = true,        -- switch the game's own meter off (its data keeps flowing)
    hideWhen        = { flying = true, vehicle = true, petBattle = true },   -- see nugsHide.lua
    nextWindowId    = 1,
    windows         = {},
    -- style = filled from NM.STYLE_DEFAULTS in Style.lua
}

-- Copies what is missing, never what is there. Arrays of windows are the player's
-- own and are never seeded into, beyond the first window on a fresh install.
local function Fill(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            if type(v) == "table" then
                dst[k] = {}
                Fill(dst[k], v)
            else
                dst[k] = v
            end
        elseif type(v) == "table" and type(dst[k]) == "table" and k ~= "windows" then
            Fill(dst[k], v)
        end
    end
end
NM.Fill = Fill

function NM.NewWindowConfig()
    local db = NM.db
    local id = db.nextWindowId
    db.nextWindowId = id + 1
    return {
        id      = id,
        view    = 0,             -- Enum.DamageMeterType.DamageDone
        segment = "current",     -- "current" | "overall" | a sessionID
        w = 250, h = 172,
        scale   = 1,
        -- left/top  : absolute position, set on the first move
        -- anchor    : { to = id, side = "below"|"above"|"left"|"right" } when grouped
        -- style     : a full style table when this window has its own look
    }
end

local function InitDB()
    -- READ THE SAVED TABLE HERE, NOT AT FILE SCOPE. SavedVariables are filled in
    -- after the addon's files have run; a file-scope local would point at a table
    -- the game then replaces, and every write would be lost.
    nugsMeterDB = nugsMeterDB or {}
    local db = nugsMeterDB
    NM.db = db
    Fill(db, NM.DEFAULTS)
    db.style = db.style or {}
    NM.MigrateStyle(db.style)
    Fill(db.style, NM.STYLE_DEFAULTS)
    for _, cfg in ipairs(db.windows) do
        if cfg.style then
            NM.MigrateStyle(cfg.style)
            Fill(cfg.style, NM.STYLE_DEFAULTS)
        end
        cfg.scale = cfg.scale or 1
        cfg.w, cfg.h = cfg.w or 250, cfg.h or 172
        cfg.segment = cfg.segment or "current"
        cfg.view = cfg.view or 0
    end
    if #db.windows == 0 then
        db.windows[1] = NM.NewWindowConfig()
    end
end

function NM.WindowConfig(id)
    for _, cfg in ipairs(NM.db.windows) do
        if cfg.id == id then return cfg end
    end
end

--------------------------------------------------------------------------------
-- Blizzard's own meter
-- Its window is driven by a CVar. Turning it off hides the window only; the data
-- this addon reads keeps flowing (Details and EllesmereUI both rely on that).
-- Never changed in combat: a settings write mid-pull is the kind of thing that gets
-- an addon blamed for a blocked action, and it can wait.
--------------------------------------------------------------------------------
local function GetBoolCVar(name)
    if C_CVar and C_CVar.GetCVarBool then return C_CVar.GetCVarBool(name) end
    return GetCVarBool and GetCVarBool(name)
end

local function SetCVarValue(name, value)
    if InCombatLockdown() then return false end
    if C_CVar and C_CVar.SetCVar then
        return pcall(C_CVar.SetCVar, name, value)
    end
    return pcall(SetCVar, name, value)
end

function NM.ApplyBlizzardMeter()
    if not NM.db then return end
    local want = not NM.db.hideBlizzard
    if GetBoolCVar("damageMeterEnabled") ~= want then
        SetCVarValue("damageMeterEnabled", want and "1" or "0")
    end
end

function NM.GetResetOnNewInstance()
    return GetBoolCVar("damageMeterResetOnNewInstance") and true or false
end

function NM.SetResetOnNewInstance(on)
    SetCVarValue("damageMeterResetOnNewInstance", on and "1" or "0")
end

function NM.ResetData()
    if C_DamageMeter and C_DamageMeter.ResetAllCombatSessions then
        C_DamageMeter.ResetAllCombatSessions()
        NM.Data.ReleaseCurrent()   -- the leftover fight from before login is gone too
        NM.Data.TargetsChanged(true)
    end
    for _, m in pairs(NM.meters or {}) do
        if type(m.cfg.segment) == "number" then m.cfg.segment = "current" end
        m.offset = 0
    end
    NM.MarkDirty()
end

StaticPopupDialogs["NUGSMETER_RESET"] = {
    text = "Reset all damage meter data?\n\nThis clears every fight, for Blizzard's meter too.",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function() NM.ResetData() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function NM.ConfirmReset()
    StaticPopup_Show("NUGSMETER_RESET")
end

--------------------------------------------------------------------------------
-- Refresh driver
--
-- Data events can arrive dozens of times a second in a big pull. They only mark
-- the meters dirty; the driver redraws at most every UPDATE_COMBAT seconds, and
-- once a second regardless while fighting so the fight timer keeps moving.
--
-- After combat the values do not turn plain on the same frame as the regen event,
-- so for a few seconds the driver keeps redrawing until they do. That final redraw
-- is the one that brings the percentages in.
--------------------------------------------------------------------------------
local UPDATE_COMBAT = 0.3
local UPDATE_IDLE   = 0.1
local PLAIN_WAIT    = 10

local dirty, sinceDraw, sinceTick = true, 0, 0
local plainUntil = 0

function NM.MarkDirty() dirty = true end

local driver = CreateFrame("Frame")
NM.driver = driver

driver:SetScript("OnUpdate", function(_, elapsed)
    if not NM.db or not NM.ready then return end
    sinceDraw = sinceDraw + elapsed
    sinceTick = sinceTick + elapsed

    if NM.inCombat and sinceTick >= 1 then
        sinceTick = 0
        dirty = true
    end
    if plainUntil > 0 and sinceTick >= UPDATE_COMBAT then
        sinceTick = 0
        if GetTime() > plainUntil or NM.Data.ValuesArePlain() then
            plainUntil = 0
        end
        dirty = true
    end

    local interval = NM.inCombat and UPDATE_COMBAT or UPDATE_IDLE
    if dirty and sinceDraw >= interval then
        dirty, sinceDraw = false, 0
        NM.RefreshAll()
    end

    if NM.WatchSizing then NM.WatchSizing() end
end)

--------------------------------------------------------------------------------
-- Probe
-- The one thing the docs do not settle is what a TAINTED caller actually gets
-- away with on the live client. The first time this session sees secret meter
-- data, and the first time it sees plain data, it records what worked into
-- nugsMeterDB.probe - no command to remember mid-pull. /nmeter probe records on
-- demand.
--------------------------------------------------------------------------------
local probed = {}

function NM.Probe(force)
    if not force and probed.secret and probed.plain then return end
    if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromType) then return end
    local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, 1, 0)
    if not ok or type(session) ~= "table" then return end
    local src = session.combatSources and session.combatSources[1]
    if not src then return end

    local secret = NM.IsSecret(src.name) or NM.IsSecret(src.totalAmount)
    local key = secret and "secret" or "plain"
    if probed[key] and not force then return end
    probed[key] = true

    local r = {
        when       = date and date("%Y-%m-%d %H:%M:%S") or "?",
        build      = select(4, GetBuildInfo()),
        inCombat   = InCombatLockdown() and true or false,
        sources    = #session.combatSources,
        nameSecret = NM.IsSecret(src.name),
        totalSecret= NM.IsSecret(src.totalAmount),
        perSecSecret = NM.IsSecret(src.amountPerSecond),
        guidSecret = NM.IsSecret(src.sourceGUID),
        guidNil    = src.sourceGUID == nil,
        specSecret = NM.IsSecret(src.specIconID),
        maxSecret  = NM.IsSecret(session.maxAmount),
        deathSecret= NM.IsSecret(src.deathTimeSeconds),
    }

    local scratch = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    local bar = CreateFrame("StatusBar", nil, UIParent)
    local tex = UIParent:CreateTexture(nil, "OVERLAY")

    r.abbreviate   = pcall(AbbreviateLargeNumbers, src.totalAmount)
    r.breakUp      = pcall(BreakUpLargeNumbers, src.totalAmount)
    r.setText      = pcall(scratch.SetText, scratch, src.name)
    r.formatted    = pcall(scratch.SetFormattedText, scratch, "%d. %s", 1, src.name)
    r.ambiguate    = pcall(Ambiguate, src.name, "short")
    r.minMax       = pcall(bar.SetMinMaxValues, bar, 0, session.maxAmount)
    r.setValue     = pcall(bar.SetValue, bar, src.totalAmount)
    r.specTexture  = pcall(tex.SetTexture, tex, src.specIconID)
    r.concat       = pcall(function() return "x" .. src.name end)
    r.stringFormat = pcall(string.format, "%s", src.name)

    -- Breakdown for yourself, by your own (always plain) GUID.
    local mine = UnitGUID("player")
    r.ownBreakdown = pcall(C_DamageMeter.GetCombatSessionSourceFromType, 1, 0, mine, nil)
    if not NM.IsSecret(src.sourceGUID) and src.sourceGUID then
        r.srcBreakdown = pcall(C_DamageMeter.GetCombatSessionSourceFromType, 1, 0, src.sourceGUID, nil)
    end
    scratch:Hide(); bar:Hide(); tex:Hide()

    NM.db.probe = NM.db.probe or {}
    NM.db.probe[key] = r
    if force then
        NM.Print(("probe recorded (%s data, %d sources). Bars %s, spec icons %s, own breakdown %s.")
            :format(key, r.sources, r.setValue and "ok" or "BLOCKED",
                    r.specTexture and "ok" or "BLOCKED", r.ownBreakdown and "ok" or "BLOCKED"))
    end
end

-- What the game's number formatters actually print, for the settings' tooltips to
-- be written from fact: whether a whole-number tier gets separators, and what a
-- fractional amount looks like through BreakUpLargeNumbers. Plain inputs, so this
-- runs at login.
function NM.ProbeNumbers()
    local out = {}
    local function Try(key, fn, ...)
        local ok, v = pcall(fn, ...)
        out[key] = ok and tostring(v) or ("error: " .. tostring(v))
    end
    if BreakUpLargeNumbers then
        Try("breakUpFloat", BreakUpLargeNumbers, 1234567.891)
        Try("breakUpNatural", BreakUpLargeNumbers, 1234567.891, true)
    end
    if NM.NumberConfig and AbbreviateNumbers then
        local millions = NM.NumberConfig("millions")
        local thousands = NM.NumberConfig("thousands")
        if millions then Try("millionsBelow", AbbreviateNumbers, 123456.7, millions) end
        if millions then Try("millionsAbove", AbbreviateNumbers, 12345678, millions) end
        if thousands then Try("thousands", AbbreviateNumbers, 1234, thousands) end
        if thousands then Try("thousands10", AbbreviateNumbers, 56789, thousands) end
    end
    NM.db.probe = NM.db.probe or {}
    NM.db.probe.numbers = out

    -- Does SetTexture say false for a file that is not there? The background
    -- picture's "could not open" message is only as good as this answer.
    local tex = UIParent:CreateTexture(nil, "BACKGROUND")
    local okMissing, missing = pcall(tex.SetTexture, tex, "Interface\\nugsMeter\\no-such-file-probe.tga")
    local okReal, real = pcall(tex.SetTexture, tex, "Interface\\Buttons\\WHITE8X8")
    tex:SetTexture(nil)
    tex:Hide()
    NM.db.probe.textureMissing = okMissing and tostring(missing) or "error"
    NM.db.probe.textureReal = okReal and tostring(real) or "error"
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")

local METER_EVENTS = {
    "DAMAGE_METER_COMBAT_SESSION_UPDATED",
    "DAMAGE_METER_CURRENT_SESSION_UPDATED",
    "DAMAGE_METER_RESET",
}

local function RegisterSuite()
    _G.nugsSuiteRegistry = _G.nugsSuiteRegistry or {}
    _G.nugsSuiteRegistry[ADDON_NAME] = {
        title   = "nugsMeter",
        version = NM.version,
        icon    = "Interface\\AddOns\\nugsMeter\\icon",
        slash   = "/nmeter",
        Open    = function() NM.ToggleOptions(true) end,
        GetDB   = function() return NM.db, NM.DEFAULTS end,
        exclude = { probe = true, nextWindowId = true },
    }
end

events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        InitDB()
        RegisterSuite()
        events:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_LOGIN" then
        for _, e in ipairs(METER_EVENTS) do
            pcall(events.RegisterEvent, events, e)
        end
        NM.inCombat = InCombatLockdown() and true or false
        NM.BuildWindows()
        NM.WatchHide(function() return NM.db.hideWhen end, function() NM.UpdateVisibility() end)
        NM.ready = true
        NM.ApplyBlizzardMeter()
        if NM.InitOptions then NM.InitOptions() end
        pcall(NM.ProbeNumbers)
        NM.MarkDirty()

    elseif event == "PLAYER_ENTERING_WORLD" or event == "GROUP_ROSTER_UPDATE" then
        if NM.ready then
            -- arg1 is isInitialLogin: true for a login, false for a /reload or a
            -- loading screen. Logging back into a running fight keeps that fight.
            if event == "PLAYER_ENTERING_WORLD" and arg1 and not InCombatLockdown() then
                NM.Data.HoldCurrent()
            end
            NM.UpdateVisibility()
            NM.MarkDirty()
        end

    elseif event == "PLAYER_REGEN_DISABLED" then
        NM.inCombat = true
        NM.Data.OnCombatStart()
        NM.Data.TargetsChanged(true)
        if NM.OnCombatStart then NM.OnCombatStart() end
        NM.MarkDirty()

    elseif event == "PLAYER_REGEN_ENABLED" then
        NM.inCombat = false
        plainUntil = GetTime() + PLAIN_WAIT
        NM.Data.TargetsChanged(true)
        NM.ApplyBlizzardMeter()   -- in case a change was asked for mid-fight
        NM.MarkDirty()

    else
        -- One of the meter events.
        NM.Data.TargetsChanged(event == "DAMAGE_METER_RESET",
            event == "DAMAGE_METER_CURRENT_SESSION_UPDATED" and 0 or NM.Plain(arg2))
        NM.MarkDirty()
    end
end)

--------------------------------------------------------------------------------
-- Slash command
--------------------------------------------------------------------------------
SLASH_NUGSMETER1 = "/nmeter"
SLASH_NUGSMETER2 = "/nugsmeter"
SlashCmdList.NUGSMETER = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if not NM.db then return end
    if msg == "" or msg == "config" or msg == "options" then
        NM.ToggleOptions()
    elseif msg == "lock" then
        NM.SetLocked(true)
    elseif msg == "unlock" then
        NM.SetLocked(false)
    elseif msg == "new" then
        NM.AddWindow()
    elseif msg == "reset" then
        NM.ConfirmReset()
    elseif msg == "toggle" or msg == "show" or msg == "hide" then
        if msg == "toggle" then NM.db.shown = not NM.db.shown else NM.db.shown = (msg == "show") end
        NM.UpdateVisibility()
    elseif msg == "compare" then
        NM.OpenCompare("current")
    elseif msg == "probe" then
        NM.Probe(true)
    else
        NM.Print("|cffffd479/nmeter|r settings, |cffffd479lock|r / |cffffd479unlock|r, " ..
                 "|cffffd479new|r window, |cffffd479compare|r, |cffffd479toggle|r, |cffffd479reset|r data.")
    end
end
