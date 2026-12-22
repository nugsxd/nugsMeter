--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Menu.lua
-- One small popup list used by every menu in the addon: the view list, the fight
-- list and the window menu.
--
-- Hand-rolled rather than Blizzard's menu system so it matches the skin and does
-- not change shape under us between expansions. It closes on a pick, on a click
-- anywhere else, and on Escape - and Escape only closes the menu, not whatever
-- window is behind it.
--
-- Items: { text, func, checked, disabled, title = true, divider = true,
--          texture = path  (row shows a filled bar in that texture),
--          font = path     (row text is drawn in that font) }
--
-- Media lists preview themselves because picking a bar texture or a font from its
-- name alone is guesswork - nugsCastBars and nugsComboBar learned that first. A
-- LibSharedMedia pack can put dozens of entries in one list, so past MAX_H the list
-- scrolls with the mouse wheel and opens scrolled to the current choice.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

local Menu = {}
NM.Menu = Menu

local ROW_H, PAD, MIN_W, MAX_H = 20, 4, 150, 340
local MEDIA_ROW_H, PREVIEW_W = 22, 70
local menu, catcher, scroll, content, thumb
-- Heights are kept here rather than read back with GetHeight: on the first open the
-- scroll frame was created a moment ago, has had no layout pass, and measures 0.
local viewH, listH = 0, 0
local rows = {}

-- See the long note in nugsCastBars' Options.lua: SetPropagateKeyboardInput is
-- protected in combat, and a blocked call taints rather than erroring.
local function SafePropagate(frame, value)
    if InCombatLockdown() then return end
    frame:SetPropagateKeyboardInput(value)
end

local function Build()
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetFrameLevel(100)
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", function() Menu.Close() end)
    catcher:Hide()

    menu = CreateFrame("Frame", "nugsMeterMenu", UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(120)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    local bg = menu:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.10, 0.10, 0.12, 0.98)
    for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
                         { "TOPLEFT", "BOTTOMLEFT", "v" }, { "TOPRIGHT", "BOTTOMRIGHT", "v" } }) do
        local edge = menu:CreateTexture(nil, "BORDER")
        edge:SetPoint(p[1]); edge:SetPoint(p[2])
        if p[3] == "h" then edge:SetHeight(1) else edge:SetWidth(1) end
        edge:SetColorTexture(0.35, 0.72, 1.00, 0.55)
    end

    -- Rows live in a scroll child; short lists simply never scroll.
    scroll = CreateFrame("ScrollFrame", nil, menu)
    scroll:SetPoint("TOPLEFT", 0, -PAD)
    scroll:SetPoint("BOTTOMRIGHT", 0, PAD)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(MIN_W, 1)
    scroll:SetScrollChild(content)
    thumb = menu:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(3)
    thumb:SetColorTexture(0.35, 0.72, 1.00, 0.7)
    thumb:Hide()
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", function(_, delta) Menu.Scroll(-delta * ROW_H * 3) end)

    menu:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" and not InCombatLockdown() then
            SafePropagate(self, false)
            Menu.Close()
        else
            SafePropagate(self, true)
        end
    end)
    menu:SetScript("OnShow", function(self)
        -- Restored on show as well as hide: an Escape landing just as combat starts
        -- skips the hide-time reset, and the next menu would swallow every key.
        SafePropagate(self, true)
        catcher:Show()
    end)
    menu:SetScript("OnHide", function(self)
        SafePropagate(self, true)
        catcher:Hide()
        self.owner = nil
    end)
    -- Escape, but never at the price of the keyboard: a frame that listens without
    -- passing keys on swallows all of them, and passing them on cannot be switched on
    -- in combat. A menu first opened mid-fight stays deaf until it is opened again.
    menu:EnableKeyboard(false)
    menu:HookScript("OnShow", function(self)
        if self.listening or InCombatLockdown() then return end
        self.listening = true
        self:EnableKeyboard(true)
    end)
    -- Closes with whatever opened it.
    menu:SetScript("OnUpdate", function(self)
        if self.owner and not self.owner:IsVisible() then Menu.Close() end
    end)
    menu:Hide()
end

local function Row(i)
    local row = rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, content)
    row:SetHeight(ROW_H)
    row.hl = row:CreateTexture(nil, "BACKGROUND")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.08)
    row.hl:Hide()
    row.check = row:CreateTexture(nil, "ARTWORK")
    row.check:SetSize(6, 6)
    row.check:SetPoint("LEFT", 8, 0)
    row.check:SetColorTexture(0.35, 0.72, 1.00, 1)
    row.preview = CreateFrame("StatusBar", nil, row)
    row.preview:SetPoint("LEFT", 20, 0)
    row.preview:SetSize(PREVIEW_W, 14)
    row.preview:SetMinMaxValues(0, 1)
    row.preview:SetValue(1)
    row.preview:SetStatusBarColor(0.35, 0.72, 1.00, 1)
    row.preview:Hide()
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetJustifyH("LEFT")
    row.line = row:CreateTexture(nil, "ARTWORK")
    row.line:SetPoint("LEFT", 6, 0)
    row.line:SetPoint("RIGHT", -6, 0)
    row.line:SetHeight(1)
    row.line:SetColorTexture(1, 1, 1, 0.12)
    row:SetScript("OnEnter", function(self) if self.item and self.item.func and not self.item.disabled then self.hl:Show() end end)
    row:SetScript("OnLeave", function(self) self.hl:Hide() end)
    row:SetScript("OnClick", function(self)
        local item = self.item
        if not item or item.disabled or not item.func then return end
        Menu.Close()
        item.func()
    end)
    rows[i] = row
    return row
end

function Menu.Scroll(by)
    if not scroll then return end
    local max = math.max(0, listH - viewH)
    local v = math.max(0, math.min(max, (scroll:GetVerticalScroll() or 0) + by))
    scroll:SetVerticalScroll(v)
    if max > 0 then
        local h = math.max(16, viewH * viewH / listH)
        thumb:ClearAllPoints()
        thumb:SetHeight(h)
        thumb:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -2, -PAD - (viewH - h) * v / max)
        thumb:Show()
    else
        thumb:Hide()
    end
end

-- Draws a row's text in its own font, or says plainly that the font will not load.
local function SetRowFont(row, item)
    -- Open has already put the default font back; only a media row changes it.
    if not item.font then return end
    local ok, applied = pcall(row.text.SetFont, row.text, item.font, 13, "")
    if not ok or applied == false then
        row.text:SetFontObject("GameFontHighlightSmall")
        row.text:SetText((item.text or "") .. " |cff888888(unavailable)|r")
    end
end


function Menu.IsOpen() return menu and menu:IsShown() end

function Menu.Close()
    if menu then menu:Hide() end
end

function Menu.Open(owner, items, point)
    if not menu then Build() end
    if menu:IsShown() and menu.owner == owner then
        Menu.Close()
        return
    end

    local y, width, checkedY = 0, MIN_W, nil
    for i, item in ipairs(items) do
        local row = Row(i)
        row.item = item
        row:ClearAllPoints()
        local h = item.divider and 7 or ((item.texture or item.font) and MEDIA_ROW_H or ROW_H)
        row:SetHeight(h)
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", 0, -y)
        row.line:SetShown(item.divider and true or false)
        row.check:SetShown(item.checked and true or false)
        row.hl:Hide()
        if item.checked and not checkedY then checkedY = y end
        row.text:ClearAllPoints()
        row.text:SetPoint("RIGHT", -8, 0)
        if item.texture then
            row.preview:SetStatusBarTexture(item.texture)
            row.preview:Show()
            row.text:SetPoint("LEFT", row.preview, "RIGHT", 8, 0)
        else
            row.preview:Hide()
            row.text:SetPoint("LEFT", 20, 0)
        end
        if item.divider then
            row.text:SetFontObject("GameFontHighlightSmall")
            row.text:SetText("")
        else
            row.text:SetFontObject("GameFontHighlightSmall")
            row.text:SetText(item.text or "")
            SetRowFont(row, item)
            if item.title then
                row.text:SetTextColor(0.35, 0.72, 1.00)
            elseif item.disabled then
                row.text:SetTextColor(0.45, 0.45, 0.45)
            else
                row.text:SetTextColor(0.86, 0.86, 0.86)
            end
            local w = (row.text:GetStringWidth() or 0) + 34 + (item.texture and PREVIEW_W + 8 or 0)
            if w > width then width = w end
        end
        row:Show()
        y = y + h
    end
    for i = #items + 1, #rows do rows[i]:Hide() end

    width = math.min(width, 320)
    viewH, listH = math.min(y, MAX_H), y
    content:SetSize(width, math.max(1, y))
    menu:SetSize(width, viewH + PAD * 2)
    scroll:SetVerticalScroll(0)
    menu:ClearAllPoints()
    point = point or "below"
    local below = (owner:GetBottom() or 0) * owner:GetEffectiveScale() / UIParent:GetEffectiveScale() - menu:GetHeight()
    if point == "below" and below > 10 then
        menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    else
        menu:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 2)
    end
    menu.owner = owner
    menu:Show()
    menu:Raise()
    -- Open on the current choice: in a long list it may be far down.
    Menu.Scroll(checkedY and math.max(0, checkedY - viewH / 2) or 0)
end
