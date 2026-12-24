--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Window.lua
-- The meter windows.
--
-- One window shows one view of one fight. The header carries both choices:
-- click the view name for the view list, click the fight name (or roll the mouse
-- wheel over the header) to change fight. Everything else is on the small menu
-- button at the right of the header, or a right-click anywhere on the window.
--
-- GROUPING. Drag a window's edge onto another's and it snaps there and stays
-- attached: below/above match the other's width, left/right match its height,
-- and the whole group shares one scale. Dragging the top window moves the group;
-- dragging any other window pulls it off. That is the entire model - no "group"
-- objects, just a window remembering which window it hangs off and on which side.
--
-- The same renderer draws the live preview in the settings window, from the sample
-- fight, so the preview is the real thing and not a lookalike.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

NM.meters = NM.meters or {}

local HEADER_H   = 20
local MIN_W, MIN_H = 140, 60
local MAX_W, MAX_H = 900, 900
local SNAP_PX    = 14
local GRIP_TEX   = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up"
local GRIP_HI    = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight"
local CLASS_ICONS = "Interface\\WorldStateFrame\\ICONS-CLASSES"

local INTERP = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut

--------------------------------------------------------------------------------
-- Number formatting
--
-- Two settings: whether to shorten big numbers (never / from thousands / from
-- millions) and whether full numbers get thousands separators.
--
-- "Shorten from X" is a comparison, and a secret number cannot be compared. So the
-- threshold is not decided here: it is handed to the game's own formatter as a
-- breakpoint table (AbbreviateNumbers with a CreateAbbreviateConfig), which does
-- the comparison on its side and accepts secrets from addon code. Once the numbers
-- are plain the same rules run here instead, which is also what lets a number under
-- the threshold get its separators.
--
-- Breakpoints come in pairs per the API docs: at 1,000 show one decimal (1.2K), at
-- 10,000 show none (12K) - the same rhythm for M and B.
--------------------------------------------------------------------------------
local ORDERS = {
    { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" },
}
local THRESHOLD = { thousands = 1e3, millions = 1e6 }
local configs = {}

local function Config(mode)
    if configs[mode] ~= nil then return configs[mode] end
    local data = {}
    local floor = THRESHOLD[mode]
    if floor then
        for _, o in ipairs(ORDERS) do
            local n, abbr = o[1], o[2]
            if n >= floor then
                data[#data + 1] = { breakpoint = n * 10, abbreviation = abbr, significandDivisor = n,
                                    fractionDivisor = 1, abbreviationIsGlobal = false }
                data[#data + 1] = { breakpoint = n, abbreviation = abbr, significandDivisor = n / 10,
                                    fractionDivisor = 10, abbreviationIsGlobal = false }
            end
        end
    end
    -- Everything below the lowest breakpoint: a whole number, no letter.
    data[#data + 1] = { breakpoint = 0.000001, abbreviation = "", significandDivisor = 1,
                        fractionDivisor = 1, abbreviationIsGlobal = false }
    local options = false
    if type(CreateAbbreviateConfig) == "function" then
        local ok, cfg = pcall(CreateAbbreviateConfig, data)
        if ok and cfg then options = { config = cfg } end
    end
    configs[mode] = options
    return options
end

local function Whole(v)
    return math.floor(v + 0.5)
end

local function Full(style, v)
    if NM.IsSecret(v) then
        if style.separators then return BreakUpLargeNumbers(v) end
        local options = Config("none")
        if options then return AbbreviateNumbers(v, options) end
        return BreakUpLargeNumbers(v)
    end
    if style.separators then return BreakUpLargeNumbers(Whole(v)) end
    return tostring(Whole(v))
end

local function Num(style, v)
    if v == nil then return "0" end
    local mode = style.abbreviate or "thousands"
    if not THRESHOLD[mode] then return Full(style, v) end
    if not NM.IsSecret(v) and v < THRESHOLD[mode] then return Full(style, v) end
    local options = Config(mode)
    if options then return AbbreviateNumbers(v, options) end
    -- No configurable formatter on this client: the stock one shortens from 1,000.
    return AbbreviateLargeNumbers(v)
end
NM.FormatNumber = Num
NM.NumberConfig = Config

-- Writes "main (paren)  pct%" into a FontString with whichever parts are switched
-- on. SetFormattedText is the one sink that both accepts secrets and composes, so
-- the format string is built here and the values go in as arguments - never
-- concatenated, which a secret refuses.
local fmtParts, fmtArgs = {}, {}
local function SetValueText(fs, style, view, src, plainTotal)
    wipe(fmtParts); wipe(fmtArgs)

    if view.deaths then
        local t = src.deathTimeSeconds
        if NM.IsSecret(t) then
            fs:SetFormattedText("%ds", t)
        elseif t and t >= 0 then
            fs:SetText(NM.Data.Clock(t))
        else
            fs:SetText("")
        end
        return
    end

    local main, paren
    if view.perSecondPrimary then
        main, paren = src.amountPerSecond, src.totalAmount
    else
        main = src.totalAmount
        if not view.noPerSecond then paren = src.amountPerSecond end
    end

    if style.showTotal and main ~= nil then
        fmtParts[#fmtParts + 1] = "%s"
        fmtArgs[#fmtArgs + 1] = Num(style, main)
    end
    if style.showPerSecond and paren ~= nil then
        fmtParts[#fmtParts + 1] = (#fmtParts > 0) and "(%s)" or "%s"
        fmtArgs[#fmtArgs + 1] = Num(style, paren)
    end
    if style.showPercent and plainTotal and plainTotal > 0 then
        local amount = NM.Plain(src.totalAmount)
        if amount then
            fmtParts[#fmtParts + 1] = "%d%%"
            fmtArgs[#fmtArgs + 1] = math.floor(amount / plainTotal * 100 + 0.5)
        end
    end

    if #fmtParts == 0 then
        fs:SetText("")
    else
        fs:SetFormattedText(table.concat(fmtParts, "  "), unpack(fmtArgs, 1, #fmtArgs))
    end
end
NM.SetValueText = SetValueText

-- The bar. Secrets are accepted by SetValue on 12.1; on the 12.2 PTR a StatusBar
-- only takes secrets "tagged a quantity", which meter amounts are not - so the
-- call is pcall'd, and a refused value draws a full bar with the number in the
-- text instead of a dead row.
local function SetBar(bar, smooth, maxV, v)
    local ok = pcall(bar.SetMinMaxValues, bar, 0, maxV or 1)
    if ok then
        if smooth and INTERP then
            ok = pcall(bar.SetValue, bar, v or 0, INTERP)
        else
            ok = pcall(bar.SetValue, bar, v or 0)
        end
    end
    if not ok then
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
    end
end
NM.SetBar = SetBar

local function SetIcon(tex, mode, src, view)
    if mode == "none" or view.noIcon then
        tex:Hide()
        return false
    end
    tex:Show()
    local class = NM.Plain(src.classFilename)
    if mode == "spec" then
        local id = src.specIconID
        if NM.IsSecret(id) or (id and id ~= 0) then
            tex:SetTexture(id)
            tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            return true
        end
    end
    local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if coords then
        tex:SetTexture(CLASS_ICONS)
        tex:SetTexCoord(coords[1] + 0.015, coords[2] - 0.015, coords[3] + 0.015, coords[4] - 0.015)
        return true
    end
    tex:Hide()
    return false
end
NM.SetIcon = SetIcon

-- `font` is a font name; the bar text passes nothing and gets style.font, the title
-- bar passes style.headerFont.
local function ApplyFont(fs, style, size, font)
    local ok = pcall(fs.SetFont, fs, NM.FontPath(font or style.font), size or style.fontSize, style.outline or "")
    if not ok then fs:SetFontObject("GameFontHighlightSmall") end
    if style.shadow then
        fs:SetShadowColor(0, 0, 0, 0.9)
        fs:SetShadowOffset(1, -1)
    else
        fs:SetShadowOffset(0, 0)
    end
end
NM.ApplyFont = ApplyFont

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------
local function CreateRow(m)
    local row = CreateFrame("Button", nil, m.body)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    row.track = row:CreateTexture(nil, "BACKGROUND")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT")
    row.icon:SetPoint("BOTTOMLEFT")

    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetPoint("TOPRIGHT")
    row.bar:SetPoint("BOTTOMRIGHT")
    row.track:SetAllPoints(row.bar)

    row.hl = row.bar:CreateTexture(nil, "OVERLAY")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.10)
    row.hl:Hide()

    row.value = row.bar:CreateFontString(nil, "OVERLAY")
    row.value:SetPoint("RIGHT", -4, 0)
    row.value:SetJustifyH("RIGHT")
    row.name = row.bar:CreateFontString(nil, "OVERLAY")
    row.name:SetPoint("LEFT", 4, 0)
    -- Anchored to the value rather than measured against it: once a FontString
    -- holds secret text its width is secret too, but the layout engine can still
    -- place one against the other.
    row.name:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row:SetScript("OnEnter", function(self)
        self.hl:Show()
        if m.preview then return end
        if NM.db.hoverDetails then return NM.ShowHover(m, self) end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Click for spell breakdown", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Right-click for the window menu", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        self.hl:Hide()
        GameTooltip:Hide()
        NM.HideHover(self)
    end)
    -- A row can go away under a still mouse: the meter hides, or the data is reset.
    row:SetScript("OnHide", function(self) NM.HideHover(self) end)
    row:SetScript("OnClick", function(self, button)
        if m.preview then return end
        NM.HideHover(self)
        if button == "RightButton" then
            NM.OpenWindowMenu(m, self)
        elseif self.who then
            NM.OpenBreakdown(m, self.who)
        end
    end)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta) m:Scroll(delta) end)
    return row
end

local function StyleRow(row, style)
    local h = style.barHeight
    row:SetHeight(h)
    row.icon:SetWidth(h)
    row.bar:SetStatusBarTexture(NM.TexturePath(style.barTexture))
    local tc = style.trackColor
    row.track:SetColorTexture(tc[1], tc[2], tc[3], tc[4] or 1)
    ApplyFont(row.name, style)
    ApplyFont(row.value, style)
end

-- The name as it is written on screen: without the realm, when that is the setting.
function NM.DisplayName(style, name)
    name = name or "?"
    if style.shortNames then
        local ok, short = pcall(Ambiguate, name, "short")
        if ok and short ~= nil then return short end
    end
    return name
end

local function FillRow(row, m, src, rank, session, style, view, plainTotal)
    local hasIcon = SetIcon(row.icon, style.icon, src, view)
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPRIGHT")
    row.bar:SetPoint("BOTTOMRIGHT")
    if hasIcon then
        row.bar:SetPoint("LEFT", row.icon, "RIGHT", 1, 0)
    else
        row.bar:SetPoint("LEFT", row, "LEFT", 0, 0)
    end

    local r, g, b = NM.ClassColor(NM.Plain(src.classFilename))
    if style.barColorMode == "custom" then
        local c = style.barColor
        row.bar:SetStatusBarColor(c[1], c[2], c[3], style.barAlpha)
    else
        row.bar:SetStatusBarColor(r, g, b, style.barAlpha)
    end
    if view.deaths then
        SetBar(row.bar, false, 1, 1)
    else
        SetBar(row.bar, style.smooth and not session.sample, session.maxAmount, src.totalAmount)
    end

    local name = NM.DisplayName(style, src.name)
    if style.showRank then
        row.name:SetFormattedText("%d. %s", rank, name)
    else
        row.name:SetText(name)
    end
    if style.nameColorMode == "class" then
        row.name:SetTextColor(r, g, b)
    else
        row.name:SetTextColor(1, 1, 1)
    end

    SetValueText(row.value, style, view, src, plainTotal)
    row.who = (not m.preview) and NM.Data.Identify(src, rank) or nil
    row.src, row.plainTotal = src, plainTotal    -- for the hover card's heading
    row:Show()
end

--------------------------------------------------------------------------------
-- Meter object
--------------------------------------------------------------------------------
local Meter = {}

function Meter:Style() return self.styleOverride or NM.StyleFor(self.cfg) end

function Meter:VisibleRows()
    local style = self:Style()
    local h = self.body:GetHeight() or 0
    -- The body is sized by anchors and measures 0 until the first layout pass; the
    -- window's own height is already right by then.
    if h <= 0 then
        h = (self:GetHeight() or 0) - (self.header:IsShown() and HEADER_H or 0) - 2 * NM.BorderSize(style)
    end
    local step = style.barHeight + style.barSpacing
    return math.max(0, math.floor((h + style.barSpacing) / step))
end

function Meter:ApplyStyle()
    local style = self:Style()
    local c = style.bgColor
    self.bg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    NM.ApplyBorder(self.edges, style)
    NM.ApplyBackgroundImage(self.bgImage, style)

    local hc = style.headerColor
    self.header.bg:SetColorTexture(hc[1], hc[2], hc[3], hc[4] or 1)
    local a = style.accent
    self.header.accent:SetColorTexture(a[1], a[2], a[3], 0.9)
    ApplyFont(self.header.view.text, style, style.headerFontSize, style.headerFont)
    ApplyFont(self.header.seg.text, style, style.headerFontSize, style.headerFont)
    ApplyFont(self.header.timer, style, style.headerFontSize, style.headerFont)
    self.header.view.text:SetTextColor(1, 0.84, 0.42)
    self.header.seg.text:SetTextColor(0.80, 0.80, 0.80)
    self.header.timer:SetTextColor(0.55, 0.55, 0.55)
    self.header.reset:SetShown(style.showReset)
    self.header.timer:ClearAllPoints()
    self.header.timer:SetPoint("RIGHT", style.showReset and self.header.reset or self.header.menu, "LEFT", -5, 0)
    ApplyFont(self.empty, style)

    self:UpdateChrome()
    for _, row in ipairs(self.rows) do StyleRow(row, style) end
    self:LayoutRows()
end

-- Header and grip, which depend on the lock as well as the style.
function Meter:UpdateChrome()
    local style = self:Style()
    local unlocked = not self.preview and not NM.db.locked
    local showHeader = style.header or unlocked or self.preview
    self.header:SetShown(showHeader)
    -- Everything sits inside the border, so a thick one never covers a bar or the
    -- title. (Drawn outside, it would land on a window snapped alongside.)
    local b = NM.BorderSize(style)
    self.header:ClearAllPoints()
    self.header:SetPoint("TOPLEFT", b, -b)
    self.header:SetPoint("TOPRIGHT", -b, -b)
    self.bgImage:ClearAllPoints()
    self.bgImage:SetPoint("TOPLEFT", b, -b)
    self.bgImage:SetPoint("BOTTOMRIGHT", -b, b)
    self.body:ClearAllPoints()
    self.body:SetPoint("TOPLEFT", b, -b - (showHeader and HEADER_H or 0))
    self.body:SetPoint("BOTTOMRIGHT", -b, b)
    if self.grip then self.grip:SetShown(unlocked) end
    if self.unlockEdge then
        for _, e in ipairs(self.unlockEdge) do e:SetShown(unlocked) end
    end
end

function Meter:LayoutRows()
    local style = self:Style()
    local n = self:VisibleRows()
    for i = #self.rows + 1, n do
        local row = CreateRow(self)
        StyleRow(row, style)
        self.rows[i] = row
    end
    local step = style.barHeight + style.barSpacing
    for i, row in ipairs(self.rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.body, "TOPLEFT", 1, -((i - 1) * step) - 1)
        row:SetPoint("TOPRIGHT", self.body, "TOPRIGHT", -1, -((i - 1) * step) - 1)
        if i > n then row:Hide() end
    end
end

function Meter:Scroll(delta)
    self.offset = math.max(0, (self.offset or 0) - delta * (IsShiftKeyDown() and 5 or 1))
    self:Refresh()
end

function Meter:SetHeaderText(view, segLabel, seconds)
    self.header.view.text:SetText(view.short or view.label)
    self.header.seg.text:SetText(segLabel)
    self.header.timer:SetText(seconds and NM.Data.Clock(seconds) or "")
end

-- Draws a session. `session` is nil when there is nothing to show.
function Meter:Render(session, view, emptyText)
    local style = self:Style()
    local n = self:VisibleRows()
    local sources = session and session.combatSources or {}
    local count = #sources

    if count == 0 then
        for _, row in ipairs(self.rows) do row:Hide() end
        self.empty:SetText(emptyText or "")
        self.empty:Show()
        return
    end
    self.empty:Hide()

    local plainTotal = NM.Data.IsPlain(session) and NM.Plain(session.totalAmount) or nil
    local offset = math.max(0, math.min(self.offset or 0, count - n))
    self.offset = offset

    -- Your own row, pinned into the last slot when you are ranked below the fold.
    local mine
    if NM.db.alwaysShowMe and not session.sample then
        for i, src in ipairs(sources) do
            if NM.Plain(src.isLocalPlayer) then mine = i break end
        end
    end
    local pinMine = mine and n > 0 and (mine <= offset or mine > offset + n)

    for slot = 1, #self.rows do
        local row = self.rows[slot]
        local index = offset + slot
        if pinMine and slot == n then index = mine end
        local src = (slot <= n) and sources[index]
        if src then
            FillRow(row, self, src, index, session, style, view, plainTotal)
        else
            row:Hide()
            row.who = nil
        end
    end
end

-- Reads its own data and draws it. The preview never calls this.
function Meter:Refresh()
    if self.preview or not self:IsShown() then return end
    local cfg = self.cfg
    if type(cfg.segment) == "number" and not NM.Data.SegmentExists(cfg.segment) then
        cfg.segment = "current"
    end
    local view = NM.ViewInfo(cfg.view)
    self:SetHeaderText(view, NM.Data.SegmentLabel(cfg.segment), NM.Data.Duration(cfg.segment))

    local ok, reason = NM.Data.Available()
    if not ok then
        self:Render(nil, view, reason)
        return
    end
    local session = NM.Data.Read(cfg.segment, cfg.view)
    local empty = (cfg.segment == "current") and "Waiting for combat" or "Nothing recorded"
    self:Render(session, view, empty)
    NM.RefreshHover(self)
end

--------------------------------------------------------------------------------
-- Building a window
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Border and background image, shared with the breakdown window
--------------------------------------------------------------------------------
local MAX_BORDER = 8
function NM.BorderSize(style)
    local n = tonumber(style.borderSize) or 0
    return math.max(0, math.min(MAX_BORDER, math.floor(n + 0.5)))
end
NM.MAX_BORDER = MAX_BORDER

-- `edges` is the four textures from Edge(): top, bottom, left, right.
function NM.ApplyBorder(edges, style)
    local n = NM.BorderSize(style)
    local c = style.borderColor or { 0, 0, 0, 1 }
    for i, e in ipairs(edges) do
        e:SetShown(n > 0)
        if n > 0 then
            if i <= 2 then e:SetHeight(n) else e:SetWidth(n) end
            e:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        end
    end
end

-- A typed file name is looked for in Interface\nugsMeter\ - outside the addon's own
-- folder, so an update (which replaces that folder) never deletes the player's
-- picture. A full path starting "Interface" is used as it is.
function NM.BackgroundPath(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("^%s+", ""):gsub("%s+$", ""):gsub("/", "\\")
    if name == "" then return nil end
    if name:lower():find("^interface\\") then return name end
    return "Interface\\nugsMeter\\" .. name
end

-- Returns what SetTexture answered (true, false, or nil when there is no image).
function NM.ApplyBackgroundImage(tex, style)
    local path = NM.BackgroundPath(style.bgImage)
    if not path then
        tex:SetTexture(nil)
        tex:Hide()
        return nil
    end
    local ok, loaded = pcall(tex.SetTexture, tex, path)
    tex:SetAlpha(style.bgImageAlpha or 1)
    tex:Show()
    if not ok then loaded = false end
    return loaded
end

local function Edge(f, a, b, horizontal, layer)
    local t = f:CreateTexture(nil, layer or "BORDER")
    t:SetPoint(a); t:SetPoint(b)
    if horizontal then t:SetHeight(1) else t:SetWidth(1) end
    return t
end

local function HeaderButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(HEADER_H)
    b.text = b:CreateFontString(nil, "OVERLAY")
    b.text:SetPoint("LEFT", 0, 0)
    b.text:SetPoint("RIGHT", 0, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", function(self) self.text:SetAlpha(0.75) end)
    b:SetScript("OnLeave", function(self) self.text:SetAlpha(1) end)
    return b
end

function NM.CreateMeter(parent, cfg, preview)
    local name = (not preview) and ("nugsMeterWindow" .. cfg.id) or nil
    local m = CreateFrame("Frame", name, parent or UIParent)
    for k, fn in pairs(Meter) do m[k] = fn end
    m.cfg, m.preview, m.rows, m.offset = cfg, preview, {}, 0
    m:SetSize(cfg.w, cfg.h)
    -- The preview shares its window's strata, below the game's colour picker (DIALOG).
    m:SetFrameStrata(preview and "HIGH" or "MEDIUM")
    if not preview then
        m:SetClampedToScreen(true)
        m:SetResizable(true)
        if m.SetResizeBounds then m:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H) end
    end

    m.bg = m:CreateTexture(nil, "BACKGROUND")
    m.bg:SetAllPoints()
    -- Over the colour, under everything else: the colour still tints a see-through
    -- picture and fills the window when there is none.
    m.bgImage = m:CreateTexture(nil, "BACKGROUND", nil, 1)
    m.bgImage:Hide()
    m.edges = {
        Edge(m, "TOPLEFT", "TOPRIGHT", true), Edge(m, "BOTTOMLEFT", "BOTTOMRIGHT", true),
        Edge(m, "TOPLEFT", "BOTTOMLEFT", false), Edge(m, "TOPRIGHT", "BOTTOMRIGHT", false),
    }
    for _, e in ipairs(m.edges) do e:SetColorTexture(0, 0, 0, 1) end

    -- Header -------------------------------------------------------------------
    local header = CreateFrame("Frame", nil, m)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER_H)
    header:EnableMouse(true)
    header.bg = header:CreateTexture(nil, "BACKGROUND")
    header.bg:SetAllPoints()
    header.accent = header:CreateTexture(nil, "BORDER")
    header.accent:SetPoint("BOTTOMLEFT")
    header.accent:SetPoint("BOTTOMRIGHT")
    header.accent:SetHeight(1)
    m.header = header

    header.menu = CreateFrame("Button", nil, header)
    header.menu:SetSize(16, HEADER_H)
    header.menu:SetPoint("RIGHT", -3, 0)
    for i = 1, 3 do
        local line = header.menu:CreateTexture(nil, "OVERLAY")
        line:SetSize(10, 1.5)
        line:SetPoint("CENTER", 0, (2 - i) * 3.5)
        line:SetColorTexture(0.8, 0.8, 0.8, 0.9)
    end

    header.reset = CreateFrame("Button", nil, header)
    header.reset:SetSize(16, HEADER_H)
    header.reset:SetPoint("RIGHT", header.menu, "LEFT", -3, 0)
    header.reset.icon = header.reset:CreateTexture(nil, "OVERLAY")
    header.reset.icon:SetSize(13, 13)
    header.reset.icon:SetPoint("CENTER")
    header.reset.icon:SetTexture("Interface\\Buttons\\UI-RefreshButton")
    header.reset.icon:SetDesaturated(true)
    header.reset.icon:SetVertexColor(0.8, 0.8, 0.8)

    -- Anchored in ApplyStyle: beside the reset button, or the menu without one.
    header.timer = header:CreateFontString(nil, "OVERLAY")
    header.timer:SetJustifyH("RIGHT")

    header.view = HeaderButton(header)
    header.view:SetPoint("LEFT", 6, 0)
    header.view:SetWidth(90)

    header.seg = HeaderButton(header)
    header.seg:SetPoint("LEFT", header.view, "RIGHT", 4, 0)
    header.seg:SetPoint("RIGHT", header.timer, "LEFT", -6, 0)

    -- Body ---------------------------------------------------------------------
    m.body = CreateFrame("Frame", nil, m)
    m.body:EnableMouseWheel(true)
    m.body:SetScript("OnMouseWheel", function(_, delta) m:Scroll(delta) end)
    m.empty = m.body:CreateFontString(nil, "OVERLAY")
    m.empty:SetPoint("CENTER")
    m.empty:SetTextColor(0.5, 0.5, 0.5)

    -- No SetText before ApplyStyle below: a FontString made without a template has
    -- no font until ApplyStyle gives it one, and SetText on it throws "Font not set".
    if not preview then NM.WireMeter(m) end

    m:SetScript("OnSizeChanged", function(self)
        self:LayoutRows()
        if self.preview then
            if self.onResize then self.onResize() end
        else
            NM.OnMeterSized(self)
        end
    end)

    m:ApplyStyle()
    return m
end

--------------------------------------------------------------------------------
-- Live windows: interaction, menus, placement
--------------------------------------------------------------------------------
local function ChildrenOf(id)
    local out = {}
    for _, cfg in ipairs(NM.db.windows) do
        if cfg.anchor and cfg.anchor.to == id then out[#out + 1] = cfg end
    end
    return out
end

local function RootOf(cfg)
    local seen = {}
    while cfg.anchor and not seen[cfg.id] do
        seen[cfg.id] = true
        local parent = NM.WindowConfig(cfg.anchor.to)
        if not parent then break end
        cfg = parent
    end
    return cfg
end
NM.RootOf = RootOf

-- True when `cfg` hangs (directly or further down) off `ancestorId`.
local function DescendsFrom(cfg, ancestorId)
    local seen = {}
    while cfg and cfg.anchor and not seen[cfg.id] do
        seen[cfg.id] = true
        if cfg.anchor.to == ancestorId then return true end
        cfg = NM.WindowConfig(cfg.anchor.to)
    end
    return false
end

local SIDES = {
    below = { "TOPLEFT", "BOTTOMLEFT" },
    above = { "BOTTOMLEFT", "TOPLEFT" },
    right = { "TOPLEFT", "TOPRIGHT" },
    left  = { "TOPRIGHT", "TOPLEFT" },
}

-- Puts a window where its config says, and its size where its group says.
local function Place(m)
    local cfg = m.cfg
    local parentCfg = cfg.anchor and NM.WindowConfig(cfg.anchor.to)
    local parent = parentCfg and NM.meters[parentCfg.id]
    if cfg.anchor and not (parent and SIDES[cfg.anchor.side]) then
        cfg.anchor = nil
    end

    cfg.scale = RootOf(cfg).scale or 1
    m:SetScale(cfg.scale)

    local w, h = cfg.w, cfg.h
    if cfg.anchor then
        local side = cfg.anchor.side
        if side == "below" or side == "above" then w = parentCfg.w else h = parentCfg.h end
        cfg.w, cfg.h = w, h
    end
    m:SetSize(w, h)

    if m.SetResizeBounds then
        local side = cfg.anchor and cfg.anchor.side
        if side == "below" or side == "above" then
            m:SetResizeBounds(w, MIN_H, w, MAX_H)
        elseif side == "left" or side == "right" then
            m:SetResizeBounds(MIN_W, h, MAX_W, h)
        else
            m:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
        end
    end

    m:ClearAllPoints()
    if cfg.anchor then
        local pts = SIDES[cfg.anchor.side]
        m:SetPoint(pts[1], parent, pts[2], 0, 0)
    elseif cfg.left and cfg.top then
        m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cfg.left, cfg.top)
    else
        -- First run: right side of the screen, stepping down for each new window.
        local i = 0
        for idx, c in ipairs(NM.db.windows) do if c == cfg then i = idx - 1 end end
        m:SetPoint("TOPRIGHT", UIParent, "RIGHT", -60, 120 - i * 40)
    end
end

-- Re-places a window and everything hanging off it.
local function PlaceTree(cfg, seen)
    seen = seen or {}
    if seen[cfg.id] then return end
    seen[cfg.id] = true
    local m = NM.meters[cfg.id]
    if m then Place(m) end
    for _, child in ipairs(ChildrenOf(cfg.id)) do PlaceTree(child, seen) end
end
NM.PlaceTree = PlaceTree

-- Detaches a window, keeping it exactly where it is on screen.
local function Detach(m)
    local cfg = m.cfg
    if not cfg.anchor then return end
    local left, top = m:GetLeft(), m:GetTop()
    cfg.anchor = nil
    if left and top then cfg.left, cfg.top = left, top end
    Place(m)
end

local function ScreenRect(m)
    local s = m:GetEffectiveScale()
    local l, r, t, b = m:GetLeft(), m:GetRight(), m:GetTop(), m:GetBottom()
    if not (l and r and t and b) then return nil end
    return l * s, r * s, t * s, b * s
end

-- After a drop: attach to the nearest free edge within reach, if any.
local function TrySnap(m)
    local l, r, t, b = ScreenRect(m)
    if not l then return end
    local best, bestD, bestSide
    for id, other in pairs(NM.meters) do
        if id ~= m.cfg.id and other:IsShown() and not DescendsFrom(other.cfg, m.cfg.id) then
            local ol, or_, ot, ob = ScreenRect(other)
            if ol then
                local taken = {}
                for _, c in ipairs(ChildrenOf(id)) do taken[c.anchor.side] = true end
                local overlapX = l < or_ and r > ol
                local overlapY = b < ot and t > ob
                local cands = {
                    below = overlapX and math.abs(t - ob) + math.abs(l - ol) * 0.25,
                    above = overlapX and math.abs(b - ot) + math.abs(l - ol) * 0.25,
                    right = overlapY and math.abs(l - or_) + math.abs(t - ot) * 0.25,
                    left  = overlapY and math.abs(r - ol) + math.abs(t - ot) * 0.25,
                }
                for side, d in pairs(cands) do
                    -- The edge itself must be within reach; the alignment term only
                    -- breaks ties between two edges that both are.
                    local edge = (side == "below" and math.abs(t - ob)) or (side == "above" and math.abs(b - ot))
                              or (side == "right" and math.abs(l - or_)) or math.abs(r - ol)
                    if d and not taken[side] and edge <= SNAP_PX and (not bestD or d < bestD) then
                        best, bestD, bestSide = other, d, side
                    end
                end
            end
        end
    end
    if best then
        m.cfg.anchor = { to = best.cfg.id, side = bestSide }
        PlaceTree(RootOf(m.cfg))
        return true
    end
end

function NM.OnMeterSized(m)
    if m.sizing then
        local w, h = m:GetSize()
        m.cfg.w, m.cfg.h = math.floor(w + 0.5), math.floor(h + 0.5)
        -- Windows attached to this one follow its size as it changes.
        for _, child in ipairs(ChildrenOf(m.cfg.id)) do PlaceTree(child) end
    end
    m:Refresh()
end

local function StopSizing(m)
    if not m.sizing then return end
    m.sizing = false
    pcall(m.StopMovingOrSizing, m)
    local w, h = m:GetSize()
    m.cfg.w, m.cfg.h = math.floor(w + 0.5), math.floor(h + 0.5)
    if not m.cfg.anchor then
        m.cfg.left, m.cfg.top = m:GetLeft(), m:GetTop()
    end
    PlaceTree(m.cfg)
    if NM.RefreshOptions then NM.RefreshOptions() end
end

-- The sizing twin of nugsMove's invariant: a window nobody is holding is not
-- being sized. Run from the driver every frame.
function NM.WatchSizing()
    for _, m in pairs(NM.meters) do
        if m.sizing and not IsMouseButtonDown("LeftButton") then StopSizing(m) end
    end
end

local function ViewMenu(m)
    local items, group = {}, nil
    for _, v in ipairs(NM.VIEWS) do
        if v.group ~= group then
            if group then items[#items + 1] = { divider = true } end
            items[#items + 1] = { text = v.group, title = true }
            group = v.group
        end
        items[#items + 1] = {
            text = v.label, checked = (m.cfg.view == v.type),
            func = function()
                m.cfg.view = v.type
                m.offset = 0
                m:Refresh()
                NM.RefreshBreakdownFor(m)
                if NM.RefreshOptions then NM.RefreshOptions() end
            end,
        }
    end
    return items
end

local function SegmentMenu(m)
    local items = {}
    for _, e in ipairs(NM.Data.SegmentMenu()) do
        if e.divider then
            items[#items + 1] = { divider = true }
        else
            items[#items + 1] = {
                text = e.label, checked = (m.cfg.segment == e.key),
                func = function() NM.SetSegment(m, e.key) end,
            }
        end
    end
    return items
end

function NM.SetSegment(m, seg)
    m.cfg.segment = seg
    m.offset = 0
    m:Refresh()
    NM.RefreshBreakdownFor(m)
end

local function StepSegment(m, delta)
    local order = NM.Data.SegmentOrder()
    local at = 1
    for i, key in ipairs(order) do if key == m.cfg.segment then at = i end end
    local nextAt = math.max(1, math.min(#order, at - delta))
    if nextAt ~= at then NM.SetSegment(m, order[nextAt]) end
end

function NM.OpenWindowMenu(m, owner)
    local db = NM.db
    local count = #db.windows
    NM.Menu.Open(owner or m.header.menu, {
        { text = "nugsMeter", title = true },
        { text = InCombatLockdown() and "Compare players (after the fight)" or "Compare players...",
          disabled = InCombatLockdown(),
          func = function() NM.OpenCompare(m.cfg.segment, owner and owner.who) end },
        { divider = true },
        { text = "New window", func = function() NM.AddWindow(m) end },
        { text = db.locked and "Unlock windows" or "Lock windows", func = function() NM.SetLocked(not db.locked) end },
        { text = "Settings...", func = function() NM.ToggleOptions(true, m.cfg.id) end },
        { divider = true },
        { text = "Pull off its group", disabled = not m.cfg.anchor,
          func = function() Detach(m); NM.RefreshOptions() end },
        { text = "Reset meter data...", func = NM.ConfirmReset },
        { text = "Close this window", disabled = count <= 1,
          func = function() NM.RemoveWindow(m.cfg.id) end },
    })
end

function NM.WireMeter(m)
    local header = m.header

    header.view:SetScript("OnClick", function(self, button)
        if button == "RightButton" then return NM.OpenWindowMenu(m) end
        NM.Menu.Open(self, ViewMenu(m))
    end)
    header.seg:SetScript("OnClick", function(self, button)
        if button == "RightButton" then return NM.OpenWindowMenu(m) end
        NM.Menu.Open(self, SegmentMenu(m))
    end)
    header.menu:SetScript("OnClick", function() NM.OpenWindowMenu(m) end)
    header.reset:SetScript("OnClick", NM.ConfirmReset)
    header.reset:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(1, 1, 1)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Reset meter data", 0.85, 0.85, 0.85)
        GameTooltip:Show()
    end)
    header.reset:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(0.8, 0.8, 0.8)
        GameTooltip:Hide()
    end)
    header:EnableMouseWheel(true)
    header:SetScript("OnMouseWheel", function(_, delta) StepSegment(m, delta) end)
    header:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then NM.OpenWindowMenu(m) end
    end)
    m.body:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then NM.OpenWindowMenu(m) end
    end)

    -- Dragging, from the shared nugsMove.lua. The header is the handle; the view
    -- and fight buttons sit on it and pass drags through to it.
    NM.InstallMove(m, {
        label   = "the meter window",
        handle  = header,
        canMove = function() return not NM.db.locked end,
        onBegin = function(f) Detach(f) end,
        onEnd   = function(f)
            f.cfg.left, f.cfg.top = f:GetLeft(), f:GetTop()
            TrySnap(f)
            PlaceTree(f.cfg)
            if NM.RefreshOptions then NM.RefreshOptions() end
        end,
    })
    for _, b in ipairs({ header.view, header.seg }) do
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", function() m.nugsBeginMove() end)
        b:SetScript("OnDragStop",  function() m.nugsEndMove() end)
    end

    -- Resize grip and the unlocked outline.
    local grip = CreateFrame("Button", nil, m)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(m:GetFrameLevel() + 10)
    grip:SetNormalTexture(GRIP_TEX)
    grip:SetHighlightTexture(GRIP_HI)
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or NM.db.locked then return end
        m.sizing = true
        m:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function() StopSizing(m) end)
    m.grip = grip

    m.unlockEdge = {
        Edge(m, "TOPLEFT", "TOPRIGHT", true, "OVERLAY"), Edge(m, "BOTTOMLEFT", "BOTTOMRIGHT", true, "OVERLAY"),
        Edge(m, "TOPLEFT", "BOTTOMLEFT", false, "OVERLAY"), Edge(m, "TOPRIGHT", "BOTTOMRIGHT", false, "OVERLAY"),
    }
    for _, e in ipairs(m.unlockEdge) do e:SetColorTexture(0.35, 0.72, 1.00, 0.7) end

    m:HookScript("OnHide", function(self) StopSizing(self) end)
end

--------------------------------------------------------------------------------
-- Window manager
--------------------------------------------------------------------------------
local function ShouldShow()
    local db = NM.db
    if not db.shown then return false end
    if NM.HideReason(db.hideWhen) then return false end
    if db.showWhen == "group" then
        return IsInGroup() or IsInRaid()
    elseif db.showWhen == "instance" then
        local inInstance, kind = IsInInstance()
        return inInstance and kind ~= "none"
    end
    return true
end
NM.ShouldShow = ShouldShow

function NM.UpdateVisibility()
    local show = ShouldShow()
    for _, m in pairs(NM.meters) do
        -- Nothing is drawn while hidden, so a window coming back has old numbers in it.
        if show and not m:IsShown() then NM.MarkDirty() end
        m:SetShown(show)
    end
    if not show and NM.HideBreakdown then NM.HideBreakdown() end
end

function NM.BuildWindows()
    for _, cfg in ipairs(NM.db.windows) do
        if not NM.meters[cfg.id] then
            NM.meters[cfg.id] = NM.CreateMeter(UIParent, cfg, false)
        end
    end
    for _, cfg in ipairs(NM.db.windows) do
        if not cfg.anchor then PlaceTree(cfg) end
    end
    for _, cfg in ipairs(NM.db.windows) do Place(NM.meters[cfg.id]) end
    NM.UpdateVisibility()
end

function NM.RefreshAll()
    for _, m in pairs(NM.meters) do m:Refresh() end
    if NM.RefreshBreakdown then NM.RefreshBreakdown() end
    NM.RefreshCompare()
    NM.Probe()
end

function NM.ApplyAllStyles()
    for _, m in pairs(NM.meters) do
        m:ApplyStyle()
        m:Refresh()
    end
    NM.HideHover()
    NM.StyleCompare()
    if NM.StyleBreakdown then NM.StyleBreakdown() end
end

function NM.AddWindow(near)
    local cfg = NM.NewWindowConfig()
    if near then
        cfg.view, cfg.w, cfg.h = near.cfg.view, near.cfg.w, near.cfg.h
        local left, top = near:GetLeft(), near:GetTop()
        if left and top then cfg.left, cfg.top = left - 24, top - 24 end
    end
    table.insert(NM.db.windows, cfg)
    local m = NM.CreateMeter(UIParent, cfg, false)
    NM.meters[cfg.id] = m
    Place(m)
    m:SetShown(ShouldShow())
    m:Refresh()
    if NM.RefreshOptions then NM.RefreshOptions() end
    return m
end

function NM.RemoveWindow(id)
    local db = NM.db
    if #db.windows <= 1 then return end
    local m = NM.meters[id]
    if m then
        for _, child in ipairs(ChildrenOf(id)) do
            local cm = NM.meters[child.id]
            if cm then Detach(cm) end
        end
        m:Hide()
        NM.meters[id] = nil
    end
    for i, cfg in ipairs(db.windows) do
        if cfg.id == id then table.remove(db.windows, i) break end
    end
    if NM.CloseBreakdownFor then NM.CloseBreakdownFor(m) end
    if NM.RefreshOptions then NM.RefreshOptions() end
end

function NM.DetachWindow(id)
    local m = NM.meters[id]
    if m then Detach(m) end
end

function NM.SetScale(cfg, scale)
    local root = RootOf(cfg)
    -- The position is kept in the window's own scale, so it has to be converted or
    -- the window slides across the screen as it grows.
    local ratio = (root.scale or 1) / scale
    if root.left and root.top then
        root.left, root.top = root.left * ratio, root.top * ratio
    end
    root.scale = scale
    PlaceTree(root)
end

function NM.SetLocked(locked)
    NM.db.locked = locked and true or false
    for _, m in pairs(NM.meters) do m:UpdateChrome(); m:LayoutRows(); m:Refresh() end
    if NM.RefreshOptions then NM.RefreshOptions() end
end

-- A pull starts: lock (no half-finished drags into a fight), and bring any window
-- parked on an old fight back to the one that is happening.
function NM.OnCombatStart()
    if not NM.db.locked then NM.SetLocked(true) end
    if NM.OnCombatStartOptions then NM.OnCombatStartOptions() end
    NM.CloseCompare()
    if NM.db.switchToCurrent then
        for _, m in pairs(NM.meters) do
            if m.cfg.segment ~= "current" and m.cfg.segment ~= "overall" then
                m.cfg.segment = "current"
                m.offset = 0
            end
        end
    end
end
