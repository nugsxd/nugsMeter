--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Options.lua
-- One settings window: four pages down the left, the settings in the middle, and a
-- live preview on the right.
--
-- The preview is a real meter window drawn from a sample fight with the look being
-- edited, so every change is seen the moment it is made - and on the real windows too,
-- which change along with it.
--
-- Four pages, no more: Windows (which windows, what each shows, where), Bars (the
-- look), Text (the words and numbers), Behaviour (when things happen). If a setting
-- does not obviously belong in one of those, it is probably not needed.
--
-- This file says WHAT the settings are. How a row, a switch or a slider looks and works
-- is nugsUI.lua's business, shared with the rest of the nugs addons.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...
local Kit = NM.Kit

-- The family's own colours, for the few things drawn here by hand.
local C = {
    accent = { 0.35, 0.72, 1.00, 1.00 },
    text   = { 0.82, 0.82, 0.82 },
    faint  = { 0.50, 0.50, 0.50 },
    gold   = { 1.00, 0.84, 0.42 },
}

local WIDTH, HEIGHT, SIDE_W = 1010, 650, 324
local PREVIEW_MAX_W, PREVIEW_MAX_H = SIDE_W - 28, 430

local window
local selectedId
local preview, editingLabel, lockBtn

--------------------------------------------------------------------------------
-- What is being edited
--------------------------------------------------------------------------------
local function SelectedConfig()
    local cfg = selectedId and NM.WindowConfig(selectedId)
    if not cfg then
        cfg = NM.db.windows[1]
        selectedId = cfg and cfg.id
    end
    return cfg
end

-- The style the Bars and Text pages write into: the selected window's own look if it
-- has one, otherwise the shared look every other window follows.
local function EditStyle()
    local cfg = SelectedConfig()
    return (cfg and cfg.style) or NM.db.style
end

local function WindowName(cfg)
    local i = 0
    for idx, c in ipairs(NM.db.windows) do if c == cfg then i = idx end end
    return "Window " .. i
end

--------------------------------------------------------------------------------
-- Short ways to say "this style setting" and "this general setting"
--------------------------------------------------------------------------------
local function Style(key, row)
    row.get = function() return EditStyle()[key] end
    row.set = function(v) EditStyle()[key] = v end
    row.default = function() return NM.STYLE_DEFAULTS[key] end
    return row
end

-- `after` runs once the setting is stored.
local function General(key, row, after)
    row.get = function() return NM.db[key] end
    row.set = function(v)
        NM.db[key] = v
        if after then after() end
    end
    row.default = function() return NM.DEFAULTS[key] end
    return row
end

-- A dropdown of textures or fonts, showing the one chosen.
local function Media(kind, key, row)
    row = Style(key, row)
    row.text = function() return tostring(row.get()) end
    if kind == "font" then
        row.font = function() return NM.FontPath(row.get()) end
    else
        row.texture = function() return NM.TexturePath(row.get()) end
    end
    row.items = function()
        local out = {}
        for _, e in ipairs(kind == "font" and NM.FontList() or NM.TextureList()) do
            out[#out + 1] = {
                text = e.name, checked = (e.name == row.get()),
                texture = (kind ~= "font") and e.path or nil,
                font = (kind == "font") and e.path or nil,
                func = function() row.set(e.name); window:Changed() end,
            }
        end
        return out
    end
    return row
end

--------------------------------------------------------------------------------
-- Windows page
--------------------------------------------------------------------------------
local LIST_ROW = 34
local listRows = {}

local function AnchorText(cfg)
    local parent = cfg.anchor and NM.WindowConfig(cfg.anchor.to)
    if not parent then return nil end
    local where = { below = "below", above = "above", left = "left of", right = "right of" }
    return (where[cfg.anchor.side] or "on") .. " " .. WindowName(parent):lower()
end

local function ListRow(holder, i)
    local row = CreateFrame("Button", nil, holder)
    row:SetHeight(LIST_ROW - 2)
    row:SetPoint("TOPLEFT", -8, -(i - 1) * LIST_ROW)
    row:SetPoint("TOPRIGHT", 8, -(i - 1) * LIST_ROW)
    row.box = Kit.Round(row, 6, Kit.C.control)
    row.dot = Kit.Glyph(row, "disc", 7, C.accent)
    row.dot:SetPoint("LEFT", 12, 0)
    row.name = Kit.Text(row, "", 12.5)
    row.name:SetPoint("LEFT", 28, 0)
    row.view = Kit.Text(row, "", 11.5, Kit.C.sub)
    row.view:SetPoint("LEFT", row.name, "RIGHT", 10, 0)
    row.note = Kit.Text(row, "", 11, Kit.C.sub)
    row.note:SetPoint("RIGHT", -12, 0)
    row.note:SetJustifyH("RIGHT")
    row.view:SetPoint("RIGHT", row.note, "LEFT", -10, 0)   -- a long fight name is cut short
    row.view:SetWordWrap(false)
    function row:Paint()
        local c = self.selected and Kit.C.hover or Kit.C.control
        self.box:SetColor(c[1], c[2], c[3], self.selected and 1 or self.over and 0.6 or 0)
        self.dot:SetVertexColor(unpack(self.selected and C.accent or Kit.C.faint))
    end
    row:SetScript("OnEnter", function(self) self.over = true; self:Paint() end)
    row:SetScript("OnLeave", function(self) self.over = false; self:Paint() end)
    row:SetScript("OnClick", function(self)
        selectedId = self.cfgId
        NM.RefreshOptions()
    end)
    listRows[i] = row
    return row
end

local function BuildWindowsPage()
    local page = window:Page({
        key = "windows", label = "Windows", icon = "windows",
        subtitle = "Which windows you have, and what each one shows.",
    })

    local card = page:Card("Your windows")
    local holder = CreateFrame("Frame")
    local listRow
    holder.Refresh = function()
        local cfgSel = SelectedConfig()
        local windows = NM.db.windows
        for i, cfg in ipairs(windows) do
            local row = listRows[i] or ListRow(holder, i)
            row.cfgId = cfg.id
            row.selected = cfg == cfgSel
            row.name:SetText(WindowName(cfg))
            row.view:SetText(NM.ViewInfo(cfg.view).label .. ", " .. NM.Data.SegmentLabel(cfg.segment))
            local notes = {}
            if cfg.style then notes[1] = "own look" end
            notes[#notes + 1] = AnchorText(cfg)
            row.note:SetText((table.concat(notes, ", "):gsub("^%l", string.upper)))
            row:Paint()
            row:Show()
        end
        for i = #windows + 1, #listRows do listRows[i]:Hide() end
        listRow.controlH = #windows * LIST_ROW - 2
        holder:SetHeight(listRow.controlH)
    end
    listRow = card:Custom(holder, LIST_ROW)
    card:Buttons({
        { label = "New window", icon = "plus", kind = "primary", func = function()
            local m = NM.AddWindow(NM.meters[selectedId])
            selectedId = m.cfg.id
            NM.RefreshOptions()
        end },
        { label = "Pull off its group", grey = function() return not SelectedConfig().anchor end, func = function()
            NM.DetachWindow(selectedId)
            NM.RefreshOptions()
        end },
        { label = "Close window", kind = "danger", grey = function() return #NM.db.windows <= 1 end, func = function()
            NM.RemoveWindow(selectedId)
            selectedId = nil
            NM.RefreshOptions()
        end },
    })

    card = page:Card("Selected window")
    card:Dropdown({
        label = "Shows",
        text = function() return NM.ViewInfo(SelectedConfig().view).label end,
        items = function()
            local out, group = {}, nil
            for _, v in ipairs(NM.VIEWS) do
                if v.group ~= group then
                    if group then out[#out + 1] = { divider = true } end
                    out[#out + 1] = { text = v.group, title = true }
                    group = v.group
                end
                out[#out + 1] = {
                    text = v.label, checked = SelectedConfig().view == v.type,
                    func = function()
                        local cfg = SelectedConfig()
                        cfg.view = v.type
                        local m = NM.meters[cfg.id]
                        if m then m.offset = 0; m:Refresh() end
                        NM.RefreshOptions()
                    end,
                }
            end
            return out
        end,
    })
    card:Segment({
        label = "Fight",
        options = { { key = "current", label = "Current" }, { key = "overall", label = "Overall" } },
        get = function() return SelectedConfig().segment == "overall" and "overall" or "current" end,
        set = function(v)
            local m = NM.meters[SelectedConfig().id]
            if m then NM.SetSegment(m, v) else SelectedConfig().segment = v end
        end,
    })
    card:Slider({
        label = "Scale", desc = "Attached windows scale together.",
        min = 0.5, max = 2, step = 0.05, percent = true,
        get = function() return NM.RootOf(SelectedConfig()).scale or 1 end,
        set = function(v) NM.SetScale(SelectedConfig(), v) end,
        default = function() return 1 end,
    })
    -- A window attached above or below follows its neighbour's width, one beside it the
    -- height. The size it does not own is greyed rather than hidden, so it is clear why
    -- it will not move.
    local function Side() return SelectedConfig().anchor and SelectedConfig().anchor.side end
    local function SetSize(key, v)
        local cfg = SelectedConfig()
        cfg[key] = v
        NM.PlaceTree(NM.RootOf(cfg))
    end
    card:Slider({
        label = "Width", min = 140, max = 900, step = 1,
        get = function() return SelectedConfig().w end,
        set = function(v) SetSize("w", v) end,
        grey = function() return Side() == "below" or Side() == "above" end,
    })
    card:Slider({
        label = "Height", min = 60, max = 900, step = 1,
        get = function() return SelectedConfig().h end,
        set = function(v) SetSize("h", v) end,
        grey = function() return Side() == "left" or Side() == "right" end,
    })
    card:Switch({
        label = "Give this window its own look",
        desc = "The Bars and Text pages then change this window only.",
        get = function() return SelectedConfig().style ~= nil end,
        set = function(v) NM.SetOwnStyle(SelectedConfig(), v) end,
    })

    card = page:Card("Placing")
    card:Switch({
        label = "Lock windows",
        desc = "Unlocked, drag them by the title bar and resize them by the corner. They lock themselves when a fight starts.",
        get = function() return NM.db.locked end,
        set = function(v) NM.SetLocked(v) end,
    })
    card:Note("Drag a window against another's edge and it attaches there. The top window moves the whole group; dragging any other pulls it off.")
end

--------------------------------------------------------------------------------
-- Bars page
--------------------------------------------------------------------------------

-- The ready-made styles, each as a small picture of itself.
local TILE_H, TILE_GAP = 84, 10
local TILE_BARS = { { "ROGUE", 1 }, { "MAGE", 0.78 }, { "DRUID", 0.55 }, { "SHAMAN", 0.36 } }

local function MatchesPreset(style, preset)
    for k, v in pairs(preset.style) do
        local now = style[k]
        if type(v) == "table" then
            for i = 1, #v do
                if math.abs((now[i] or 1) - v[i]) > 0.001 then return false end
            end
        elseif now ~= v then
            return false
        end
    end
    return true
end

local function PresetTile(holder, preset, tileW)
    local s = preset.style
    local tile = CreateFrame("Button", nil, holder)
    tile.kitLabel = preset.label
    tile:SetSize(tileW, TILE_H)
    local box = Kit.Panel(tile, 8, Kit.C.well, Kit.C.cardRim)
    -- A little over half the real size, so a thin-barred style still looks thin.
    local y, h = 10, s.barHeight * 0.55
    for n = 1, math.min(#TILE_BARS, math.floor(46 / (h + s.barSpacing) + 0.01)) do
        local left = 10
        local r, g, b = NM.ClassColor(TILE_BARS[n][1])
        if s.icon ~= "none" then
            local dot = tile:CreateTexture(nil, "ARTWORK")
            dot:SetPoint("TOPLEFT", left, -y)
            dot:SetSize(h, h)
            dot:SetColorTexture(r * 0.6, g * 0.6, b * 0.6, 1)
            left = left + h + 1
        end
        local bar = tile:CreateTexture(nil, "ARTWORK")
        bar:SetTexture(NM.TexturePath(s.barTexture))
        bar:SetVertexColor(r, g, b, s.barAlpha)
        bar:SetPoint("TOPLEFT", left, -y)
        bar:SetSize((tileW - 10 - left) * TILE_BARS[n][2], h)
        y = y + h + s.barSpacing
    end
    local name = Kit.Text(tile, preset.label, 12, Kit.C.sub)
    name:SetPoint("BOTTOMLEFT", 11, 9)
    local tick = Kit.Glyph(tile, "check", 12, C.accent)
    tick:SetPoint("BOTTOMRIGHT", -10, 9)

    local function Paint()
        local lit = tile.chosen or tile.over
        box:SetRim(unpack(tile.chosen and C.accent or tile.over and Kit.C.hover or Kit.C.cardRim))
        name:SetTextColor(unpack(lit and Kit.C.text or Kit.C.sub))
        tick:SetShown(tile.chosen)
    end
    tile:SetScript("OnClick", function()
        NM.ApplyPreset(EditStyle(), preset.key)
        window:Changed()
    end)
    tile:SetScript("OnEnter", function(self)
        self.over = true
        Paint()
        Kit.ShowTip(self, preset.label, preset.hint)
    end)
    tile:SetScript("OnLeave", function(self)
        self.over = false
        Paint()
        GameTooltip:Hide()
    end)
    function tile.Refresh()
        tile.chosen = MatchesPreset(EditStyle(), preset)
        Paint()
    end
    return tile
end

local function BuildBarsPage()
    local page = window:Page({
        key = "bars", label = "Bars", icon = "bars",
        subtitle = "The look of the bars and the window behind them.",
    })

    local card = page:Card("Start from a style")
    local holder, tiles = CreateFrame("Frame"), {}
    local tileW = (page.width - 32 - TILE_GAP * (#NM.PRESETS - 1)) / #NM.PRESETS
    for i, preset in ipairs(NM.PRESETS) do
        tiles[i] = PresetTile(holder, preset, tileW)
        tiles[i]:SetPoint("TOPLEFT", (i - 1) * (tileW + TILE_GAP), 0)
    end
    holder.Refresh = function() for _, t in ipairs(tiles) do t.Refresh() end end
    card:Custom(holder, TILE_H)
    card:Note("Sets the look only. The numbers you chose to show are kept.")

    card = page:Card("Bars")
    card:Slider(Style("barHeight", { label = "Height", min = 10, max = 40, step = 1 }))
    card:Slider(Style("barSpacing", { label = "Space between", min = 0, max = 8, step = 1 }))
    card:Dropdown(Media("texture", "barTexture", { label = "Texture" }))
    card:Segment(Style("barColorMode", { label = "Colour", options = {
        { key = "class", label = "Class colour" }, { key = "custom", label = "One colour" } } }))
    card:Color(Style("barColor", { label = "Bar colour",
        show = function() return EditStyle().barColorMode == "custom" end }))
    card:Slider(Style("barAlpha", { label = "Opacity", min = 0.1, max = 1, step = 0.05, percent = true }))
    card:Color(Style("trackColor", { label = "Empty part of the bar", alpha = true }))
    card:Segment(Style("icon", { label = "Icon", options = {
        { key = "spec", label = "Spec" }, { key = "class", label = "Class" }, { key = "none", label = "None" } } }))
    card:Switch(Style("smooth", { label = "Smooth movement",
        desc = "Bars glide to their new length instead of jumping." }))

    card = page:Card("Background")
    card:Color(Style("bgColor", { label = "Colour", alpha = true }))
    card:Input({
        label = "Background picture", placeholder = "None",
        get = function() return EditStyle().bgImage or "" end,
        set = function(v) EditStyle().bgImage = v end,
        tip = {
            "1. Make a folder named nugsMeter inside World of Warcraft\\" .. NM.ClientFolder() .. "\\Interface\\",
            "2. Save your picture there as a .tga or .blp file.",
            "3. Type its name here, e.g. dragon.tga, and press Enter.",
            "A picture added while the game is running may need a restart before it shows.",
        },
        status = function()
            local style = EditStyle()
            local loaded = NM.ApplyBackgroundImage(window.probe, style)
            window.probe:Hide()
            if loaded == nil then return "Point at the box for how to add one." end
            if loaded == false then return "The game could not open " .. NM.BackgroundPath(style.bgImage), true end
            return "Using " .. NM.BackgroundPath(style.bgImage)
        end,
    })
    card:Slider(Style("bgImageAlpha", { label = "Picture opacity", min = 0.05, max = 1, step = 0.05, percent = true,
        show = function() return NM.BackgroundPath(EditStyle().bgImage) ~= nil end }))
    card:Slider(Style("borderSize", { label = "Border size", min = 0, max = NM.MAX_BORDER, step = 1 }))
    card:Color(Style("borderColor", { label = "Border colour", alpha = true,
        show = function() return (EditStyle().borderSize or 0) > 0 end }))

    card = page:Card("Title bar")
    card:Switch(Style("header", { label = "Show the title bar",
        desc = "When off, it still shows while windows are unlocked." }))
    card:Switch(Style("showReset", { label = "Reset button",
        desc = "Clears every recorded fight. It asks first." }))
    card:Color(Style("headerColor", { label = "Colour", alpha = true }))
    card:Color(Style("accent", { label = "Accent line" }))
end

--------------------------------------------------------------------------------
-- Text page
--------------------------------------------------------------------------------
local function BuildTextPage()
    local page = window:Page({
        key = "text", label = "Text", icon = "text",
        subtitle = "Fonts, names, and which numbers each row shows.",
    })

    local card = page:Card("Fonts")
    card:Dropdown(Media("font", "font", { label = "Bar font" }))
    card:Slider(Style("fontSize", { label = "Bar text size", min = 8, max = 20, step = 1 }))
    card:Dropdown(Media("font", "headerFont", { label = "Title font" }))
    card:Slider(Style("headerFontSize", { label = "Title text size", min = 8, max = 18, step = 1 }))
    card:Segment(Style("outline", { label = "Outline", options = {
        { key = "", label = "None" }, { key = "OUTLINE", label = "Thin" }, { key = "THICKOUTLINE", label = "Thick" } } }))
    card:Switch(Style("shadow", { label = "Drop shadow" }))

    card = page:Card("Names")
    card:Segment(Style("nameColorMode", { label = "Colour", options = {
        { key = "white", label = "White" }, { key = "class", label = "Class colour" } } }))
    card:Switch(Style("showRank", { label = "Rank number" }))
    card:Switch(Style("shortNames", { label = "Leave off the realm" }))

    card = page:Card("Numbers")
    card:Switch(Style("showTotal", { label = "Total",
        desc = "On a DPS or HPS view, the per-second number comes first." }))
    card:Switch(Style("showPerSecond", { label = "Per second" }))
    card:Switch(Style("showPercent", { label = "Percent of the group",
        desc = "Fills in when the fight ends. During one, the game keeps it from addons." }))
    card:Segment(Style("abbreviate", { label = "Shorten big numbers", options = {
        { key = "thousands", label = "From 1K" }, { key = "millions", label = "From 1M" },
        { key = "off", label = "Never" } } }))
    card:Switch(Style("separators", { label = "Thousands separators",
        desc = "Applies to every number shown in full." }))
    -- The settings read back as numbers, so nobody has to imagine what "From 1M" does
    -- to a 56,789.
    card:Note(function()
        local s, out = EditStyle(), {}
        for i, n in ipairs({ 1234, 56789, 1234567, 98765432 }) do out[i] = NM.FormatNumber(s, n) end
        return "Looks like:   |cffe6ebf2" .. table.concat(out, "     ") .. "|r"
    end)
end

--------------------------------------------------------------------------------
-- Behaviour page
--------------------------------------------------------------------------------
local function BuildBehaviourPage()
    local page = window:Page({
        key = "behaviour", label = "Behaviour", icon = "tune",
        subtitle = "When the windows show, and what they do in a fight.",
    })

    local card = page:Card("When to show")
    card:Segment(General("showWhen", { label = "Show windows", below = true, options = {
        { key = "always", label = "Always" }, { key = "group", label = "In a group" },
        { key = "instance", label = "In instances", tip = "Dungeons, raids and battlegrounds." } } },
        NM.UpdateVisibility))
    for _, opt in ipairs(NM.HIDE_OPTIONS) do
        card:Switch({
            label = opt.label, desc = opt.tip,
            get = function() return NM.db.hideWhen[opt.key] end,
            set = function(v)
                NM.db.hideWhen[opt.key] = v
                if NM.RecheckHide then NM.RecheckHide() end
                NM.UpdateVisibility()
            end,
            default = function() return NM.DEFAULTS.hideWhen[opt.key] end,
        })
    end

    card = page:Card("Player details")
    card:Switch(General("hoverDetails", { label = "Show when pointing at a name",
        desc = "Their spells and targets. Clicking opens the full list, which stays open." }, NM.HideHover))
    card:Slider(General("hoverSpells", { label = "Spells to list", min = 3, max = 12, step = 1,
        grey = function() return not NM.db.hoverDetails end }))
    card:Slider(General("hoverTargets", { label = "Targets to list", min = 1, max = 10, step = 1,
        desc = "When pointing, and in the full list." }, NM.StyleBreakdown))

    card = page:Card("During a fight")
    card:Switch(General("switchToCurrent", { label = "Jump to the current fight on a pull",
        desc = "A window left on an older fight goes back to Current." }))
    card:Switch(General("alwaysShowMe", { label = "Always show my own row",
        desc = "When you rank below the last line, your row takes it." }))

    card = page:Card("Meter data")
    card:Switch(General("hideBlizzard", { label = "Hide Blizzard's damage meter",
        desc = "Only its window. The data keeps flowing; nugsMeter shows the same data." }, NM.ApplyBlizzardMeter))
    card:Switch({
        label = "Start fresh in a new dungeon or raid",
        desc = "The game's own setting, shared with its meter.",
        get = NM.GetResetOnNewInstance, set = NM.SetResetOnNewInstance,
    })
    card:Buttons({ { label = "Reset meter data...", icon = "trash", kind = "danger", func = NM.ConfirmReset } })
end

--------------------------------------------------------------------------------
-- Preview
--------------------------------------------------------------------------------
local previewCfg = { id = 0, view = 0, segment = "current", w = 260, h = 200, scale = 1 }

local function RenderPreview()
    if not preview then return end
    local cfg = SelectedConfig()
    previewCfg.view = cfg.view
    preview.styleOverride = EditStyle()
    local w = math.min(cfg.w, PREVIEW_MAX_W)
    local h = math.min(cfg.h, PREVIEW_MAX_H)
    if math.abs((preview:GetWidth() or 0) - w) > 0.5 or math.abs((preview:GetHeight() or 0) - h) > 0.5 then
        preview:SetSize(w, h)
    end
    preview:ApplyStyle()
    local view = NM.ViewInfo(cfg.view)
    preview:SetHeaderText(view, "Current", 214)
    preview:Render(NM.Data.Sample(cfg.view), view)

    editingLabel:SetText("Editing the look of |cffffd56b"
        .. (cfg.style and WindowName(cfg) .. "|r only" or "every window|r"))
end

local function BuildPreview(side)
    local title = Kit.Text(side, "Live preview", 12.5)
    title:SetPoint("TOPLEFT", 15, -14)
    local hint = Kit.Text(side, "A sample fight, drawn as your windows are.", 11, Kit.C.sub)
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    local dot = Kit.Glyph(side, "disc", 7, C.gold)
    dot:SetPoint("BOTTOMLEFT", 16, 16)
    editingLabel = Kit.Text(side, "", 11.5)
    editingLabel:SetPoint("LEFT", dot, "RIGHT", 8, 0)
    preview = NM.CreateMeter(side, previewCfg, true)
    preview:SetPoint("TOP", side, "TOP", 0, -62)
    preview:SetFrameLevel(side:GetFrameLevel() + 5)
    preview.onResize = function() RenderPreview() end
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
local function BuildWindow()
    window = Kit.Window({
        name = "nugsMeterOptions", title = "nugsMeter", version = NM.version,
        icon = "Interface\\AddOns\\nugsMeter\\icon",
        width = WIDTH, height = HEIGHT, sideWidth = SIDE_W,
        changed = function() NM.ApplyAllStyles() end,
        refreshed = function()
            if lockBtn then
                lockBtn:SetLabel(NM.db.locked and "Unlock windows" or "Lock windows")
                lockBtn:SetIcon(NM.db.locked and "lock" or "unlock", 13)
            end
            RenderPreview()
        end,
    })
    -- A hidden texture to ask the game about a picture file, so the answer does not
    -- depend on any meter window being on screen.
    window.probe = window:CreateTexture(nil, "BACKGROUND")
    window.probe:SetSize(1, 1)
    window.probe:Hide()

    BuildWindowsPage()
    BuildBarsPage()
    BuildTextPage()
    BuildBehaviourPage()
    BuildPreview(window.side)

    local foot = CreateFrame("Frame", nil, window.rail)
    foot:SetSize(158, _G.nugsSuite and 14 or 30)
    local hint = Kit.Text(foot, "|cff8cd2ff/nmeter|r for commands", 10.5, Kit.C.sub)
    hint:SetPoint("BOTTOMLEFT", 4, 0)
    if not _G.nugsSuite then
        local suite = Kit.Text(foot, "Part of the |cff8cd2ffnugs suite|r", 10.5, Kit.C.sub)
        suite:SetPoint("BOTTOMLEFT", hint, "TOPLEFT", 0, 5)
    end
    window:Foot(foot, 12)
    lockBtn = Kit.Button(window.rail, "", 158, 30, function() NM.SetLocked(not NM.db.locked) end)
    window:Foot(lockBtn)

    window:Open("windows")
end

function NM.RefreshOptions()
    if window and NM.db then window:Refresh() end
end

function NM.ToggleOptions(forceOpen, windowId)
    if not window then BuildWindow() end
    if windowId then selectedId = windowId end
    if window:IsShown() and not forceOpen then
        window:Hide()
    else
        window:Show()
        window:Raise()
        NM.RefreshOptions()
    end
end

-- A pull closes the settings window: the preview is a fake fight, and fake numbers
-- on screen during a real one cannot be told apart from it. Nothing reopens when
-- the fight ends.
function NM.OnCombatStartOptions()
    if window and window:IsShown() then window:Hide() end
    Kit.Menu.Close()
end

--------------------------------------------------------------------------------
-- A stub in the game's settings list so the addon can be found there; the real
-- controls live in the window above.
--------------------------------------------------------------------------------
function NM.InitOptions()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local panel = CreateFrame("Frame")
    panel.name = "nugsMeter"
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("nugsMeter")
    local note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    note:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
    note:SetJustifyH("LEFT")
    note:SetText("A clean damage meter on the game's own combat data.\n\n" ..
        "All settings live in the nugsMeter window - open it with the button below or with |cffffd479/nmeter|r.")
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(220, 24)
    open:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -16)
    open:SetText("Open nugsMeter settings")
    open:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        NM.ToggleOptions(true)
    end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "nugsMeter")
    category.ID = "nugsMeter"
    Settings.RegisterAddOnCategory(category)
end
