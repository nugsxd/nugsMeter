--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Options.lua
-- One settings window: four tabs on the left, a live preview on the right.
--
-- The preview is a real meter window drawn from a sample fight with the look
-- being edited, so every change is seen the moment it is made - and on the real
-- windows too, which change along with it.
--
-- Four tabs, no more: Windows (which windows, what each shows, where), Bars (the
-- look), Text (the words and numbers), Behaviour (when things happen). If a
-- setting does not obviously belong in one of those, it is probably not needed.
--
-- Widgets are the nugs family's own hand-rolled set (from nugsCastBars), not
-- Blizzard templates, which get renamed between expansions.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

local C = {
    bg     = { 0.07, 0.07, 0.07, 0.96 },
    header = { 0.10, 0.10, 0.10, 1.00 },
    panel  = { 0.05, 0.05, 0.05, 0.90 },
    input  = { 0.14, 0.14, 0.14, 1.00 },
    btn    = { 0.16, 0.16, 0.16, 1.00 },
    btnHi  = { 0.24, 0.24, 0.24, 1.00 },
    accent = { 0.35, 0.72, 1.00, 1.00 },
    rowB   = { 1, 1, 1, 0.055 },
    text   = { 0.82, 0.82, 0.82 },
    faint  = { 0.50, 0.50, 0.50 },
    gold   = { 1.00, 0.84, 0.42 },
}

local ADDON_ICON = "Interface\\AddOns\\nugsMeter\\icon"
local ARROW_TEX  = "Interface\\AddOns\\nugsMeter\\arrow"

local WIDTH, HEIGHT = 860, 580
local LEFT_W  = 480                  -- tab panels
local COL_W   = LEFT_W - 46          -- one column inside the scroll
local ROW_H   = 22
local PREVIEW_MAX_W, PREVIEW_MAX_H = 320, 400

local window
local panels, widgets, cols, scrolls = {}, {}, {}, {}
local currentTab = "windows"
local selectedId
local sink                           -- the list newly built widgets register into
local preview, previewHolder, editingLabel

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

-- The style the Bars and Text tabs write into: the selected window's own look if
-- it has one, otherwise the shared look every other window follows.
local function EditStyle()
    local cfg = SelectedConfig()
    return (cfg and cfg.style) or NM.db.style
end

local function WindowName(cfg)
    local i = 0
    for idx, c in ipairs(NM.db.windows) do if c == cfg then i = idx end end
    return "Window " .. i
end

-- After any change: restyle the real windows, then redraw this one.
local function Changed()
    NM.ApplyAllStyles()
    NM.RefreshOptions()
end

--------------------------------------------------------------------------------
-- Widgets
--------------------------------------------------------------------------------
local function Backdrop(frame, color, borderAlpha)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(color))
    frame.bgTex = bg
    if borderAlpha then
        for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
                             { "TOPLEFT", "BOTTOMLEFT", "v" }, { "TOPRIGHT", "BOTTOMRIGHT", "v" } }) do
            local t = frame:CreateTexture(nil, "BORDER")
            t:SetPoint(p[1]); t:SetPoint(p[2])
            if p[3] == "h" then t:SetHeight(1) else t:SetWidth(1) end
            t:SetColorTexture(0, 0, 0, borderAlpha)
        end
    end
    return bg
end

local function Label(parent, text, template, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
    fs:SetText(text)
    fs:SetJustifyH("LEFT")
    fs:SetTextColor(unpack(color or C.text))
    return fs
end

local ARROW_COORDS = {
    down  = { 1, 1, 1, 0, 0, 1, 0, 0 },
    left  = { 1, 0, 0, 0, 1, 1, 0, 1 },
    right = { 0, 1, 1, 1, 0, 0, 1, 0 },
}

local function Arrow(owner, facing, point, x)
    local a = owner:CreateTexture(nil, "OVERLAY")
    a:SetTexture(ARROW_TEX)
    a:SetTexCoord(unpack(ARROW_COORDS[facing]))
    a:SetSize(8, 8)
    a:SetPoint(point, x, 0)
    a:SetAlpha(0.8)
    return a
end

local function Button(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    Backdrop(b, C.btn, 1)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.text:SetPoint("CENTER")
    b.text:SetText(text)
    b.text:SetTextColor(unpack(C.text))
    b:SetScript("OnEnter", function(self)
        if self:IsEnabled() then self.bgTex:SetColorTexture(unpack(C.btnHi)) end
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self.tip, 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.bgTex:SetColorTexture(unpack(C.btn))
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", onClick)
    b.SetLabel = function(self, t) self.text:SetText(t) end
    b.SetGrey = function(self, grey)
        self.text:SetTextColor(unpack(grey and C.faint or C.text))
        if grey then self:Disable() else self:Enable() end
    end
    -- Arrows each side: this steps through values. One chevron: a list opens.
    b.MarkAsCycle = function(self)
        Arrow(self, "left", "LEFT", 5)
        Arrow(self, "right", "RIGHT", -5)
        self.text:ClearAllPoints()
        self.text:SetPoint("LEFT", 16, 0)
        self.text:SetPoint("RIGHT", -16, 0)
        return self
    end
    b.MarkAsDropdown = function(self)
        Arrow(self, "down", "RIGHT", -6)
        self.text:ClearAllPoints()
        self.text:SetPoint("LEFT", 6, 0)
        self.text:SetPoint("RIGHT", -18, 0)
        self.text:SetJustifyH("LEFT")
        return self
    end
    return b
end

local function Check(parent, text, getter, setter, tooltip)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(ROW_H)
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", 0, 0)
    Backdrop(box, C.input, 1)
    local fill = box:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", -3, 3)
    fill:SetColorTexture(unpack(C.accent))
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", box, "RIGHT", 6, 0)
    fs:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    fs:SetTextColor(unpack(C.text))
    b:SetScript("OnClick", function()
        setter(not getter())
        Changed()
    end)
    b:SetScript("OnEnter", function(self)
        fs:SetTextColor(1, 1, 1)
        if tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(text)
            GameTooltip:AddLine(tooltip, 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        fs:SetTextColor(unpack(C.text))
        GameTooltip:Hide()
    end)
    b.Refresh = function() fill:SetShown(getter() and true or false) end
    sink[#sink + 1] = b
    return b
end

-- Title on the left, typeable value on the right, bar underneath. Typing commits
-- on Enter and on losing focus, clamped to the slider's own range.
local sliderIndex = 0
local function Slider(parent, title, minV, maxV, step, getter, setter, fmt)
    sliderIndex = sliderIndex + 1
    local name = "nugsMeterSlider" .. sliderIndex
    fmt = fmt or "%.2f"
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(40)

    local titleFS = Label(holder, title, "GameFontNormalSmall")
    titleFS:SetPoint("TOPLEFT", 0, 0)

    local valueBox = CreateFrame("EditBox", nil, holder)
    valueBox:SetPoint("TOPRIGHT", 0, 2)
    valueBox:SetSize(56, 18)
    valueBox:SetAutoFocus(false)
    valueBox:SetFontObject("GameFontHighlightSmall")
    valueBox:SetJustifyH("RIGHT")
    valueBox:SetTextInsets(4, 4, 0, 0)
    valueBox:SetTextColor(unpack(C.accent))
    Backdrop(valueBox, C.input, 1)

    local function Round(v)
        return tonumber(string.format("%.4f", math.floor(v / step + 0.5) * step))
    end

    local sl
    local ok = pcall(function() sl = CreateFrame("Slider", name, holder, "OptionsSliderTemplate") end)
    if not ok or not sl then
        sl = CreateFrame("Slider", name, holder)
        sl:SetOrientation("HORIZONTAL")
        local track = sl:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("LEFT"); track:SetPoint("RIGHT")
        track:SetHeight(4)
        track:SetColorTexture(0.25, 0.25, 0.25, 1)
        sl:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    end
    sl:SetPoint("TOPLEFT", 2, -18)
    sl:SetPoint("TOPRIGHT", -2, -18)
    sl:SetHeight(16)
    sl:SetMinMaxValues(minV, maxV)
    sl:SetValueStep(step)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    for _, suffix in ipairs({ "Low", "High", "Text" }) do
        local fs = sl[suffix] or _G[name .. suffix]
        if type(fs) == "table" and fs.SetText then fs:SetText("") end
    end

    local applying = false
    local function ShowValue(v)
        if not valueBox:HasFocus() then
            valueBox:SetText(string.format(fmt, v))
            valueBox:SetCursorPosition(0)
        end
    end

    sl:SetScript("OnValueChanged", function(_, value)
        if applying then return end
        value = Round(value)
        setter(value)
        ShowValue(value)
        Changed()
    end)

    local function CommitTyped(text)
        -- The box shows its unit, so a number typed in front of one counts.
        local n = tonumber(text) or tonumber(text:match("^%s*(-?%d*%.?%d+)"))
        if text == string.format(fmt, getter() or 0) then n = nil end
        -- Nothing to do when it already matches: losing focus fires this too, and
        -- re-applying the box over a value just dragged would undo the drag.
        if n and math.abs(n - (getter() or 0)) < 1e-6 then n = nil end
        if n then
            if n < minV then n = minV elseif n > maxV then n = maxV end
            setter(Round(n))
            Changed()
        end
        valueBox:SetText(string.format(fmt, getter()))
        valueBox:SetCursorPosition(0)
    end
    valueBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    valueBox:SetScript("OnEscapePressed", function(self)
        self:SetText(string.format(fmt, getter()))
        self:ClearFocus()
    end)
    valueBox:SetScript("OnEditFocusLost", function(self) CommitTyped(self:GetText()) end)

    holder.Refresh = function()
        applying = true
        local v = getter()
        sl:SetValue(v)
        ShowValue(v)
        applying = false
    end
    holder.SetGrey = function(_, grey)
        titleFS:SetTextColor(unpack(grey and C.faint or C.text))
        if grey then sl:Disable(); valueBox:Disable() else sl:Enable(); valueBox:Enable() end
        sl:SetAlpha(grey and 0.4 or 1)
    end
    sink[#sink + 1] = holder
    return holder
end

-- Click to step through a few values. Options are { key, label }.
local function Choice(parent, prefix, options, getter, setter)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(ROW_H + 2)
    local btn = Button(holder, "", 100, ROW_H, function()
        local index = 1
        for i, o in ipairs(options) do if o.key == getter() then index = i end end
        setter(options[(index % #options) + 1].key)
        Changed()
    end)
    btn:MarkAsCycle()
    btn:SetPoint("LEFT", 0, 0)
    btn:SetPoint("RIGHT", 0, 0)
    holder.Refresh = function()
        local text = tostring(getter())
        for _, o in ipairs(options) do if o.key == getter() then text = o.label end end
        btn:SetLabel(prefix .. ": " .. text)
    end
    sink[#sink + 1] = holder
    return holder
end

-- A button that opens a list. `items()` returns menu items for NM.Menu.
local function Dropdown(parent, labelFn, items)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(ROW_H + 2)
    local btn
    btn = Button(holder, "", 100, ROW_H, function() NM.Menu.Open(btn, items()) end)
    btn:MarkAsDropdown()
    btn:SetPoint("LEFT", 0, 0)
    btn:SetPoint("RIGHT", 0, 0)
    holder.Refresh = function() btn:SetLabel(labelFn()) end
    sink[#sink + 1] = holder
    return holder
end

local function MediaDropdown(parent, kind, prefix, getter, setter)
    return Dropdown(parent,
        function() return prefix .. ": " .. tostring(getter()) end,
        function()
            local list = (kind == "font") and NM.FontList() or NM.TextureList()
            local out = {}
            for _, e in ipairs(list) do
                out[#out + 1] = {
                    text = e.name, checked = (e.name == getter()),
                    texture = (kind ~= "font") and e.path or nil,
                    font = (kind == "font") and e.path or nil,
                    func = function() setter(e.name); Changed() end,
                }
            end
            return out
        end)
end

-- The picker calls these from its own OK and Cancel buttons and only closes itself
-- AFTER they return. An error in one would leave the picker stuck open with OK and
-- Cancel doing nothing, so the error is reported and the picker still closes.
local function Safely(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(err) end
    end
end

local function ShowColorPicker(r, g, b, a, hasAlpha, apply)
    local function currentAlpha()
        if ColorPickerFrame.GetColorAlpha then
            local ok, v = pcall(ColorPickerFrame.GetColorAlpha, ColorPickerFrame)
            if ok and type(v) == "number" then return v end
        end
        if _G.OpacitySliderFrame then return 1 - _G.OpacitySliderFrame:GetValue() end
        return a or 1
    end
    local function onChange()
        local nr, ng, nb = ColorPickerFrame:GetColorRGB()
        Safely(apply, nr, ng, nb, hasAlpha and currentAlpha() or a)
    end
    local info = {
        r = r, g = g, b = b,
        hasOpacity = hasAlpha,
        opacity    = hasAlpha and (a or 1) or nil,
        swatchFunc = onChange,
        opacityFunc = onChange,
        cancelFunc = function() Safely(apply, r, g, b, a) end,
    }
    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow(info)
    else
        ColorPickerFrame.func        = info.swatchFunc
        ColorPickerFrame.opacityFunc = info.opacityFunc
        ColorPickerFrame.cancelFunc  = info.cancelFunc
        ColorPickerFrame.hasOpacity  = hasAlpha
        ColorPickerFrame.opacity     = hasAlpha and (1 - (a or 1)) or nil
        ColorPickerFrame:SetColorRGB(r, g, b)
        ColorPickerFrame:Hide()
        ColorPickerFrame:Show()
    end
end

-- `getter` returns the colour table itself, which is edited in place.
local function Swatch(parent, text, getter, hasAlpha)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(ROW_H)
    -- A light frame around the colour, so a black or see-through colour still reads
    -- as a box you can click rather than a hole in the panel. Under the colour sits
    -- a half-light, half-dark backing, which is what makes transparency visible.
    local well = CreateFrame("Frame", nil, b)
    well:SetSize(34, 16)
    well:SetPoint("LEFT", 0, 0)
    local edges = {}
    for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
                         { "TOPLEFT", "BOTTOMLEFT", "v" }, { "TOPRIGHT", "BOTTOMRIGHT", "v" } }) do
        local t = well:CreateTexture(nil, "BORDER")
        t:SetPoint(p[1]); t:SetPoint(p[2])
        if p[3] == "h" then t:SetHeight(1) else t:SetWidth(1) end
        t:SetColorTexture(0.62, 0.62, 0.62, 1)
        edges[#edges + 1] = t
    end
    local gap = well:CreateTexture(nil, "BACKGROUND")
    gap:SetPoint("TOPLEFT", 1, -1)
    gap:SetPoint("BOTTOMRIGHT", -1, 1)
    gap:SetColorTexture(0, 0, 0, 1)
    local light = well:CreateTexture(nil, "BACKGROUND", nil, 1)
    light:SetPoint("TOPLEFT", 2, -2)
    light:SetPoint("BOTTOMRIGHT", well, "BOTTOM", 0, 2)
    light:SetColorTexture(0.78, 0.78, 0.78, 1)
    local dark = well:CreateTexture(nil, "BACKGROUND", nil, 1)
    dark:SetPoint("TOPLEFT", well, "TOP", 0, -2)
    dark:SetPoint("BOTTOMRIGHT", -2, 2)
    dark:SetColorTexture(0.30, 0.30, 0.30, 1)
    local fill = well:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    local function Edge(r, g, bl) for _, t in ipairs(edges) do t:SetColorTexture(r, g, bl, 1) end end
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", well, "RIGHT", 8, 0)
    fs:SetText(text)
    fs:SetTextColor(unpack(C.text))
    b:SetScript("OnClick", function()
        local c = getter()
        ShowColorPicker(c[1], c[2], c[3], c[4] or 1, hasAlpha, function(r, g, b2, a)
            local t = getter()
            t[1], t[2], t[3] = r, g, b2
            if hasAlpha then t[4] = a end
            Changed()
        end)
    end)
    b:SetScript("OnEnter", function(self)
        fs:SetTextColor(1, 1, 1)
        Edge(C.accent[1], C.accent[2], C.accent[3])
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(text)
        GameTooltip:AddLine("Click to choose a colour.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        fs:SetTextColor(unpack(C.text))
        Edge(0.62, 0.62, 0.62)
        GameTooltip:Hide()
    end)
    b.Refresh = function()
        local c = getter()
        fill:SetColorTexture(c[1], c[2], c[3], hasAlpha and (c[4] or 1) or 1)
    end
    sink[#sink + 1] = b
    return b
end

-- A picture behind the window. Addons cannot browse for files or upload them, so
-- the player puts the file in a folder and types its name here. The status line
-- under the box reports what the game answered when asked to load it.
local function ImageInput(parent, getter, setter)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(64)

    local title = Label(holder, "Background picture", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 0, 0)

    local box = CreateFrame("EditBox", nil, holder)
    box:SetPoint("TOPLEFT", 0, -16)
    box:SetPoint("TOPRIGHT", -58, -16)
    box:SetHeight(20)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(200)
    Backdrop(box, C.input, 1)

    local clear = Button(holder, "Clear", 52, 20, function()
        setter("")
        box:SetText("")
        box:ClearFocus()
        Changed()
    end)
    clear:SetPoint("LEFT", box, "RIGHT", 6, 0)

    local status = Label(holder, "", "GameFontDisableSmall", C.faint)
    status:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 2, -4)
    status:SetPoint("RIGHT", 0, 0)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)

    -- A hidden texture to ask the game about the file, so the answer does not depend
    -- on any window being on screen.
    local probe = holder:CreateTexture(nil, "BACKGROUND")
    probe:SetSize(1, 1)
    probe:Hide()

    local function Commit(text)
        if text ~= (getter() or "") then
            setter(text)
            Changed()
        end
    end
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(getter() or "")
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self) Commit(self:GetText()) end)
    box:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Background picture")
        GameTooltip:AddLine("1. Make a folder named nugsMeter inside World of Warcraft\\" .. NM.ClientFolder() .. "\\Interface\\", 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine("2. Save your picture there as a .tga or .blp file.", 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine("3. Type its name here, e.g. dragon.tga, and press Enter.", 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine("A picture added while the game is running may need a restart before it shows.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)

    holder.Refresh = function()
        local name = getter() or ""
        if not box:HasFocus() then box:SetText(name) end
        local style = EditStyle()
        local loaded = NM.ApplyBackgroundImage(probe, style)
        probe:Hide()
        if loaded == nil then
            status:SetText("None. Hover the box for how to add one.")
            status:SetTextColor(unpack(C.faint))
        elseif loaded == false then
            status:SetText("The game could not open " .. NM.BackgroundPath(name))
            status:SetTextColor(1, 0.45, 0.4)
        else
            status:SetText("Using " .. NM.BackgroundPath(name) .. ". If the preview stays empty, the game cannot read the file.")
            status:SetTextColor(unpack(C.faint))
        end
    end
    sink[#sink + 1] = holder
    return holder
end

-- A scroll frame whose content is given an explicit width at creation. Relying on
-- OnSizeChanged to copy the scroll's width over is NOT enough: it fires while the
-- scroll still measures 0, copies the 0, and the rows come out zero-wide - drawn,
-- but with no hit rectangle, so a list you can read and cannot click.
local function ScrollArea(parent, contentWidth)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(contentWidth, 1)
    scroll:SetScrollChild(content)
    scroll.content = content

    local thumb = scroll:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(3)
    thumb:SetColorTexture(unpack(C.accent))

    function scroll:UpdateBar()
        local viewH = self:GetHeight() or 1
        local totalH = content:GetHeight() or 1
        local maxS = math.max(0, totalH - viewH)
        if self:GetVerticalScroll() > maxS then self:SetVerticalScroll(maxS) end
        if maxS <= 0 then thumb:Hide() return end
        thumb:Show()
        local thumbH = math.max(20, viewH * math.min(1, viewH / totalH))
        local pos = (self:GetVerticalScroll() / maxS) * (viewH - thumbH)
        thumb:SetHeight(thumbH)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -pos)
    end

    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxS = math.max(0, (content:GetHeight() or 1) - (self:GetHeight() or 1))
        self:SetVerticalScroll(math.max(0, math.min(maxS, self:GetVerticalScroll() - delta * 34)))
        self:UpdateBar()
    end)
    scroll:SetScript("OnSizeChanged", function(self) self:UpdateBar() end)
    return scroll
end

--------------------------------------------------------------------------------
-- Column layout: widgets say when they apply (`show`) and the column re-flows
-- around whatever is hidden, so nothing leaves a hole.
--------------------------------------------------------------------------------
local function NewColumn(parent, width)
    local col = { parent = parent, width = width, items = {} }

    function col:Add(region, height, show)
        local isText = region.GetObjectType and region:GetObjectType() == "FontString"
        self.items[#self.items + 1] = { region = region, h = height, show = show, stretch = not isText }
        return region
    end
    function col:Gap(h, show) self.items[#self.items + 1] = { h = h, show = show } end
    function col:Header(text, show)
        self:Gap(8, show)
        local fs = Label(self.parent, text, "GameFontNormal", C.accent)
        return self:Add(fs, 22, show)
    end
    function col:Hint(text, show)
        local fs = Label(self.parent, text, "GameFontDisableSmall", C.faint)
        fs:SetWordWrap(true)
        local _, lines = text:gsub("\n", "")
        return self:Add(fs, 16 + lines * 12, show)
    end
    function col:Layout()
        local y = 0
        for _, item in ipairs(self.items) do
            local visible = (not item.show) or item.show()
            if item.region then
                if visible then
                    item.region:Show()
                    item.region:ClearAllPoints()
                    item.region:SetPoint("TOPLEFT", self.parent, "TOPLEFT", 0, -y)
                    if item.stretch then
                        item.region:SetPoint("TOPRIGHT", self.parent, "TOPLEFT", self.width, -y)
                    else
                        item.region:SetWidth(self.width)
                    end
                    y = y + item.h
                else
                    item.region:Hide()
                end
            elseif visible then
                y = y + item.h
            end
        end
        return y
    end
    return col
end

--------------------------------------------------------------------------------
-- Tabs
--------------------------------------------------------------------------------
local TABS = {
    { key = "windows",   label = "Windows" },
    { key = "bars",      label = "Bars" },
    { key = "text",      label = "Text" },
    { key = "behaviour", label = "Behaviour" },
}
local tabButtons = {}
local RefreshOptions   -- forward: SelectTab calls it, it is defined further down

local function SelectTab(key)
    currentTab = key
    for _, tab in ipairs(tabButtons) do
        local on = tab.key == key
        tab.underline:SetShown(on)
        tab.text:SetTextColor(unpack(on and C.gold or C.faint))
    end
    for k, p in pairs(panels) do p:SetShown(k == key) end
    RefreshOptions()
end

local function BuildTabs(parent)
    local x = 0
    for _, entry in ipairs(TABS) do
        local tab = CreateFrame("Button", nil, parent)
        tab.key = entry.key
        tab:SetSize(92, 24)
        tab:SetPoint("TOPLEFT", 10 + x, -36)
        tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        tab.text:SetPoint("CENTER", 0, 1)
        tab.text:SetText(entry.label)
        tab.underline = tab:CreateTexture(nil, "OVERLAY")
        tab.underline:SetPoint("BOTTOMLEFT", 6, 0)
        tab.underline:SetPoint("BOTTOMRIGHT", -6, 0)
        tab.underline:SetHeight(2)
        tab.underline:SetColorTexture(unpack(C.accent))
        tab:SetScript("OnClick", function() SelectTab(entry.key) end)
        tab:SetScript("OnEnter", function(self) if self.key ~= currentTab then self.text:SetTextColor(1, 1, 1) end end)
        tab:SetScript("OnLeave", function(self) self.text:SetTextColor(unpack(self.key == currentTab and C.gold or C.faint)) end)
        tabButtons[#tabButtons + 1] = tab
        x = x + 94
    end
end

--------------------------------------------------------------------------------
-- Windows tab
--------------------------------------------------------------------------------
local LIST_ROWS = 6
local listRows, listOffset = {}, 0

local function AnchorText(cfg)
    if not cfg.anchor then return "" end
    local parent = NM.WindowConfig(cfg.anchor.to)
    if not parent then return "" end
    local where = { below = "below", above = "above", left = "left of", right = "right of" }
    return "  |cff8cd2ff" .. (where[cfg.anchor.side] or "on") .. " " .. WindowName(parent) .. "|r"
end

local function BuildWindowList(content, col)
    local holder = CreateFrame("Frame", nil, content)
    holder:SetHeight(LIST_ROWS * 22 + 6)
    Backdrop(holder, { 0, 0, 0, 0.35 }, 1)
    for i = 1, LIST_ROWS do
        local row = CreateFrame("Button", nil, holder)
        row:SetHeight(22)
        row:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 22)
        row:SetPoint("TOPRIGHT", -3, -3 - (i - 1) * 22)
        row.sel = row:CreateTexture(nil, "BACKGROUND")
        row.sel:SetAllPoints()
        row.sel:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.18)
        row.hl = row:CreateTexture(nil, "BACKGROUND")
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(unpack(C.rowB))
        row.hl:Hide()
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetPoint("RIGHT", -8, 0)
        row.text:SetJustifyH("LEFT")
        row:SetScript("OnEnter", function(self) self.hl:Show() end)
        row:SetScript("OnLeave", function(self) self.hl:Hide() end)
        row:SetScript("OnClick", function(self)
            selectedId = self.cfgId
            NM.RefreshOptions()
        end)
        listRows[i] = row
    end
    -- More windows than rows: the wheel walks through the rest.
    local more = holder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    more:SetPoint("BOTTOMRIGHT", holder, "TOPRIGHT", 0, 3)
    holder:SetScript("OnMouseWheel", function(_, delta)
        listOffset = listOffset - delta
        holder.Refresh()
    end)

    holder.Refresh = function()
        local cfgSel = SelectedConfig()
        local extra = math.max(0, #NM.db.windows - LIST_ROWS)
        listOffset = math.max(0, math.min(listOffset, extra))
        holder:EnableMouseWheel(extra > 0)
        more:SetText(extra > 0 and (#NM.db.windows .. " windows - scroll for more") or "")
        for i, row in ipairs(listRows) do
            local cfg = NM.db.windows[i + listOffset]
            if cfg then
                row.cfgId = cfg.id
                local view = NM.ViewInfo(cfg.view)
                row.text:SetText(("%s  |cffffd56b%s|r  |cff888888%s|r%s%s"):format(
                    WindowName(cfg), view.label, NM.Data.SegmentLabel(cfg.segment),
                    AnchorText(cfg), cfg.style and "  |cff888888(own look)|r" or ""))
                row.sel:SetShown(cfg == cfgSel)
                row:Show()
            else
                row:Hide()
            end
        end
    end
    sink[#sink + 1] = holder
    col:Add(holder, LIST_ROWS * 22 + 12)
end

local function BuildWindowsPanel(content)
    local col = NewColumn(content, COL_W)
    cols.windows = col

    col:Header("Your windows")
    BuildWindowList(content, col)

    local buttons = CreateFrame("Frame", nil, content)
    buttons:SetHeight(26)
    local newBtn = Button(buttons, "New window", 110, 22, function()
        local m = NM.AddWindow(NM.meters[selectedId])
        selectedId = m.cfg.id
        NM.RefreshOptions()
    end)
    newBtn:SetPoint("LEFT", 0, 0)
    local pullBtn = Button(buttons, "Pull off its group", 130, 22, function()
        NM.DetachWindow(selectedId)
        NM.RefreshOptions()
    end)
    pullBtn:SetPoint("LEFT", newBtn, "RIGHT", 6, 0)
    local closeBtn = Button(buttons, "Close window", 110, 22, function()
        NM.RemoveWindow(selectedId)
        selectedId = nil
        NM.RefreshOptions()
    end)
    closeBtn:SetPoint("LEFT", pullBtn, "RIGHT", 6, 0)
    buttons.Refresh = function()
        local cfg = SelectedConfig()
        pullBtn:SetGrey(not (cfg and cfg.anchor))
        closeBtn:SetGrey(#NM.db.windows <= 1)
    end
    sink[#sink + 1] = buttons
    col:Add(buttons, 30)

    col:Header("Selected window")
    col:Add(Dropdown(content,
        function() return "Shows: " .. NM.ViewInfo(SelectedConfig().view).label end,
        function()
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
        end), ROW_H + 4)
    col:Add(Choice(content, "Fight", {
            { key = "current", label = "Current" }, { key = "overall", label = "Overall" } },
        function() local s = SelectedConfig().segment; return (s == "overall") and "overall" or "current" end,
        function(v)
            local m = NM.meters[SelectedConfig().id]
            if m then NM.SetSegment(m, v) else SelectedConfig().segment = v end
        end), ROW_H + 6)

    col:Add(Slider(content, "Scale (the whole group)", 0.5, 2, 0.05,
        function() return NM.RootOf(SelectedConfig()).scale or 1 end,
        function(v) NM.SetScale(SelectedConfig(), v) end, "%.2f"), 44)
    local widthSlider = Slider(content, "Width", 140, 900, 1,
        function() return SelectedConfig().w end,
        function(v)
            local cfg = SelectedConfig()
            cfg.w = v
            NM.PlaceTree(NM.RootOf(cfg))
        end, "%d")
    col:Add(widthSlider, 44)
    local heightSlider = Slider(content, "Height", 60, 900, 1,
        function() return SelectedConfig().h end,
        function(v)
            local cfg = SelectedConfig()
            cfg.h = v
            NM.PlaceTree(NM.RootOf(cfg))
        end, "%d")
    col:Add(heightSlider, 44)
    -- A window attached above or below follows its neighbour's width, one beside
    -- it follows the height. The slider for the size it does not own is greyed
    -- rather than hidden, so it is clear why it will not move.
    local sizeLock = CreateFrame("Frame", nil, content)
    sizeLock.Refresh = function()
        local side = SelectedConfig().anchor and SelectedConfig().anchor.side
        widthSlider:SetGrey(side == "below" or side == "above")
        heightSlider:SetGrey(side == "left" or side == "right")
    end
    sink[#sink + 1] = sizeLock

    col:Add(Check(content, "Give this window its own look",
        function() return SelectedConfig().style ~= nil end,
        function(v) NM.SetOwnStyle(SelectedConfig(), v) end,
        "Off: it follows the shared look every window uses. On: the Bars and Text tabs change this window only."), ROW_H)

    col:Header("Placing")
    col:Add(Check(content, "Lock windows",
        function() return NM.db.locked end,
        function(v) NM.SetLocked(v) end,
        "Unlocked windows show a resize grip and can be dragged by their title bar. Windows lock themselves when a fight starts."), ROW_H)
    col:Hint("Drag a window's title bar against another window's edge and it\n" ..
             "attaches there. Drag the top window to move the whole group;\n" ..
             "drag any other window to pull it off.")
end

--------------------------------------------------------------------------------
-- Bars tab
--------------------------------------------------------------------------------
local function StyleGet(key) return function() return EditStyle()[key] end end
local function StyleSet(key) return function(v) EditStyle()[key] = v end end
local function StyleColor(key) return function() return EditStyle()[key] end end

local function BuildBarsPanel(content)
    local col = NewColumn(content, COL_W)
    cols.bars = col

    col:Header("Start from a style")
    local presets = CreateFrame("Frame", nil, content)
    presets:SetHeight(26)
    local prev
    for _, p in ipairs(NM.PRESETS) do
        local b = Button(presets, p.label, 100, 22, function()
            NM.ApplyPreset(EditStyle(), p.key)
            Changed()
        end)
        b.tip = p.hint
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT", 0, 0) end
        prev = b
    end
    col:Add(presets, 28)
    col:Hint("A style sets the look only. Which numbers you show is kept.")

    col:Header("Bars")
    col:Add(Slider(content, "Bar height", 10, 40, 1, StyleGet("barHeight"), StyleSet("barHeight"), "%d"), 44)
    col:Add(Slider(content, "Space between bars", 0, 8, 1, StyleGet("barSpacing"), StyleSet("barSpacing"), "%d"), 44)
    col:Add(MediaDropdown(content, "texture", "Texture", StyleGet("barTexture"), StyleSet("barTexture")), ROW_H + 6)
    col:Add(Choice(content, "Colour", {
            { key = "class", label = "Class colour" }, { key = "custom", label = "One colour" } },
        StyleGet("barColorMode"), StyleSet("barColorMode")), ROW_H + 6)
    col:Add(Swatch(content, "Bar colour", StyleColor("barColor"), false), ROW_H + 2,
        function() return EditStyle().barColorMode == "custom" end)
    col:Add(Slider(content, "Bar opacity", 0.1, 1, 0.05, StyleGet("barAlpha"), StyleSet("barAlpha"), "%.2f"), 44)
    col:Add(Swatch(content, "Empty lane behind each bar", StyleColor("trackColor"), true), ROW_H + 2)
    col:Add(Choice(content, "Icon", {
            { key = "spec", label = "Spec" }, { key = "class", label = "Class" }, { key = "none", label = "None" } },
        StyleGet("icon"), StyleSet("icon")), ROW_H + 6)
    col:Add(Check(content, "Smooth bar movement", StyleGet("smooth"), StyleSet("smooth"),
        "Bars glide to their new length instead of jumping."), ROW_H)

    col:Header("Window")
    col:Add(Swatch(content, "Background colour", StyleColor("bgColor"), true), ROW_H + 2)
    col:Add(ImageInput(content, StyleGet("bgImage"), StyleSet("bgImage")), 66)
    col:Add(Slider(content, "Picture opacity", 0.05, 1, 0.05, StyleGet("bgImageAlpha"), StyleSet("bgImageAlpha"), "%.2f"), 44,
        function() return NM.BackgroundPath(EditStyle().bgImage) ~= nil end)
    col:Add(Slider(content, "Border size (0 = none)", 0, NM.MAX_BORDER, 1, StyleGet("borderSize"), StyleSet("borderSize"), "%d"), 44)
    col:Add(Swatch(content, "Border colour", StyleColor("borderColor"), true), ROW_H + 2,
        function() return (EditStyle().borderSize or 0) > 0 end)
    col:Add(Check(content, "Show the title bar", StyleGet("header"), StyleSet("header"),
        "Off hides it while the windows are locked. Right-click a window for its menu."), ROW_H)
    col:Add(Check(content, "Reset button on the title bar", StyleGet("showReset"), StyleSet("showReset"),
        "Clears every recorded fight. It asks before it does."), ROW_H)
    col:Add(Swatch(content, "Title bar", StyleColor("headerColor"), true), ROW_H + 2)
    col:Add(Swatch(content, "Accent line", StyleColor("accent"), false), ROW_H + 2)
end

--------------------------------------------------------------------------------
-- Text tab
--------------------------------------------------------------------------------
local function BuildTextPanel(content)
    local col = NewColumn(content, COL_W)
    cols.text = col

    col:Header("Bar text")
    col:Add(MediaDropdown(content, "font", "Font", StyleGet("font"), StyleSet("font")), ROW_H + 6)
    col:Add(Slider(content, "Size", 8, 20, 1, StyleGet("fontSize"), StyleSet("fontSize"), "%d"), 44)

    col:Header("Title bar text")
    col:Add(MediaDropdown(content, "font", "Font", StyleGet("headerFont"), StyleSet("headerFont")), ROW_H + 6)
    col:Add(Slider(content, "Size", 8, 18, 1, StyleGet("headerFontSize"), StyleSet("headerFontSize"), "%d"), 44)

    col:Header("Both")
    col:Add(Choice(content, "Outline", {
            { key = "", label = "None" }, { key = "OUTLINE", label = "Outline" }, { key = "THICKOUTLINE", label = "Thick" } },
        StyleGet("outline"), StyleSet("outline")), ROW_H + 6)
    col:Add(Check(content, "Drop shadow", StyleGet("shadow"), StyleSet("shadow")), ROW_H)

    col:Header("Names")
    col:Add(Choice(content, "Name colour", {
            { key = "white", label = "White" }, { key = "class", label = "Class colour" } },
        StyleGet("nameColorMode"), StyleSet("nameColorMode")), ROW_H + 6)
    col:Add(Check(content, "Rank number (1. 2. 3.)", StyleGet("showRank"), StyleSet("showRank")), ROW_H)
    col:Add(Check(content, "Leave off the realm", StyleGet("shortNames"), StyleSet("shortNames")), ROW_H)

    col:Header("Numbers")
    col:Add(Check(content, "Total", StyleGet("showTotal"), StyleSet("showTotal"),
        "The amount for the fight. On a DPS or HPS view, the per-second number comes first instead."), ROW_H)
    col:Add(Check(content, "Per second", StyleGet("showPerSecond"), StyleSet("showPerSecond")), ROW_H)
    col:Add(Check(content, "Percent of the group", StyleGet("showPercent"), StyleSet("showPercent")), ROW_H)
    col:Hint("Percentages appear as soon as a fight ends. While it runs the game\n" ..
             "does not let any addon work them out - only its own meter can.")
    col:Add(Choice(content, "Shorten big numbers", {
            { key = "thousands", label = "From thousands (1.2K)" },
            { key = "millions",  label = "From millions (1.2M)" },
            { key = "off",       label = "Never" } },
        StyleGet("abbreviate"), StyleSet("abbreviate")), ROW_H + 6)
    col:Add(Check(content, "Thousands separators (1,234,567)", StyleGet("separators"), StyleSet("separators"),
        "Applies to every number shown in full."), ROW_H)

    -- The settings read back as numbers, so nobody has to imagine what "from
    -- millions" does to a 56,789.
    local example = Label(content, "", "GameFontHighlightSmall", C.text)
    example.Refresh = function()
        local s = EditStyle()
        example:SetText("|cff888888Looks like:|r  " .. NM.FormatNumber(s, 1234) .. "   " ..
            NM.FormatNumber(s, 56789) .. "   " .. NM.FormatNumber(s, 1234567) .. "   " ..
            NM.FormatNumber(s, 98765432))
    end
    sink[#sink + 1] = example
    col:Add(example, 20)
end

--------------------------------------------------------------------------------
-- Behaviour tab
--------------------------------------------------------------------------------
local function BuildBehaviourPanel(content)
    local col = NewColumn(content, COL_W)
    cols.behaviour = col
    local db = function() return NM.db end

    col:Header("When to show")
    col:Add(Choice(content, "Show windows", {
            { key = "always", label = "Always" }, { key = "group", label = "In a group" },
            { key = "instance", label = "In a dungeon, raid or battleground" } },
        function() return db().showWhen end,
        function(v) db().showWhen = v; NM.UpdateVisibility() end), ROW_H + 6)
    for _, opt in ipairs(NM.HIDE_OPTIONS) do
        col:Add(Check(content, opt.label,
            function() return db().hideWhen[opt.key] end,
            function(v)
                db().hideWhen[opt.key] = v
                if NM.RecheckHide then NM.RecheckHide() end
                NM.UpdateVisibility()
            end, opt.tip), ROW_H)
    end

    col:Header("Player details")
    col:Add(Check(content, "Show spells and targets when pointing at a name",
        function() return db().hoverDetails end,
        function(v) db().hoverDetails = v; NM.HideHover() end,
        "Clicking opens the full list, which stays open and scrolls. During a fight the game keeps names from addons, so targets fill in when it ends."), ROW_H)
    col:Add(Slider(content, "Spells to list when pointing", 3, 12, 1,
        function() return db().hoverSpells end, function(v) db().hoverSpells = v end, "%d"), 44)
    col:Add(Slider(content, "Targets to list", 1, 10, 1,
        function() return db().hoverTargets end, function(v) db().hoverTargets = v; NM.StyleBreakdown() end, "%d"), 44)

    col:Header("During a fight")
    col:Add(Check(content, "Jump to the current fight when a pull starts",
        function() return db().switchToCurrent end, function(v) db().switchToCurrent = v end,
        "A window left on an older fight goes back to Current as soon as combat starts."), ROW_H)
    col:Add(Check(content, "Always show my own row",
        function() return db().alwaysShowMe end, function(v) db().alwaysShowMe = v end,
        "When you rank lower than the window has room for, your row takes the last line."), ROW_H)

    col:Header("Blizzard's meter")
    col:Add(Check(content, "Hide Blizzard's damage meter",
        function() return db().hideBlizzard end,
        function(v) db().hideBlizzard = v; NM.ApplyBlizzardMeter() end,
        "Only its window. The data keeps flowing - it is the same data nugsMeter shows."), ROW_H)
    col:Add(Check(content, "Clear the data when entering a new dungeon or raid",
        function() return NM.GetResetOnNewInstance() end,
        function(v) NM.SetResetOnNewInstance(v) end,
        "The game's own setting, shared with its meter."), ROW_H)
    local resetHolder = CreateFrame("Frame", nil, content)
    resetHolder:SetHeight(26)
    local reset = Button(resetHolder, "Reset meter data...", 150, 22, NM.ConfirmReset)
    reset:SetPoint("LEFT", 0, 0)
    col:Gap(6)
    col:Add(resetHolder, 28)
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

    local own = cfg.style ~= nil
    editingLabel:SetText(own and ("Editing the look of |cffffd56b" .. WindowName(cfg) .. "|r only")
                              or "Editing the look of |cffffd56bevery window|r")
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
local BUILDERS = {
    windows = BuildWindowsPanel, bars = BuildBarsPanel,
    text = BuildTextPanel, behaviour = BuildBehaviourPanel,
}

local lockBtn

local function BuildWindow()
    local f = CreateFrame("Frame", "nugsMeterOptions", UIParent)
    f:SetSize(WIDTH, HEIGHT)
    f:SetPoint("CENTER")
    -- HIGH, one below the game's colour picker (DIALOG): clicking this window must
    -- never raise it over the picker it opened.
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    Backdrop(f, C.bg, 1)
    tinsert(UISpecialFrames, "nugsMeterOptions")   -- Escape closes it
    window = f

    -- Header bar, matching the rest of the suite.
    local header = CreateFrame("Frame", nil, f)
    Backdrop(header, C.header, 1)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(30)
    NM.InstallMove(f, { label = "the settings window", handle = header })
    local accent = header:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("BOTTOMLEFT"); accent:SetPoint("BOTTOMRIGHT")
    accent:SetHeight(3)
    accent:SetColorTexture(unpack(C.accent))
    local icon = header:CreateTexture(nil, "OVERLAY")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 10, 0)
    icon:SetTexture(ADDON_ICON)
    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("nugsMeter |cff8cd2ffv" .. NM.version .. "|r")
    title:SetTextColor(unpack(C.gold))
    local close = Button(header, "x", 22, 18, function() f:Hide() end)
    close:SetPoint("RIGHT", -6, 0)
    if not _G.nugsSuite then
        local suite = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        suite:SetPoint("RIGHT", close, "LEFT", -10, 0)
        suite:SetText("Part of the |cff8cd2ffnugs suite|r")
        suite:SetTextColor(unpack(C.faint))
    end

    BuildTabs(f)

    for _, tab in ipairs(TABS) do
        local panel = CreateFrame("Frame", nil, f)
        Backdrop(panel, C.panel, 1)
        panel:SetPoint("TOPLEFT", 10, -64)
        panel:SetPoint("BOTTOMLEFT", 10, 44)
        panel:SetWidth(LEFT_W)
        local scroll = ScrollArea(panel, COL_W)
        scroll:SetPoint("TOPLEFT", 14, -8)
        scroll:SetPoint("BOTTOMRIGHT", -8, 8)
        panels[tab.key] = panel
        scrolls[tab.key] = scroll
        widgets[tab.key] = {}
        sink = widgets[tab.key]
        BUILDERS[tab.key](scroll.content)
    end

    -- Preview pane.
    previewHolder = CreateFrame("Frame", nil, f)
    Backdrop(previewHolder, { 0.02, 0.02, 0.02, 0.9 }, 1)
    previewHolder:SetPoint("TOPLEFT", 10 + LEFT_W + 10, -64)
    previewHolder:SetPoint("BOTTOMRIGHT", -10, 44)
    local pTitle = Label(previewHolder, "Preview", "GameFontNormal", C.accent)
    pTitle:SetPoint("TOPLEFT", 12, -10)
    local pHint = Label(previewHolder, "A sample fight, drawn exactly as your windows are.", "GameFontDisableSmall", C.faint)
    pHint:SetPoint("TOPLEFT", pTitle, "BOTTOMLEFT", 0, -3)
    editingLabel = Label(previewHolder, "", "GameFontHighlightSmall", C.text)
    editingLabel:SetPoint("BOTTOMLEFT", 12, 10)
    preview = NM.CreateMeter(previewHolder, previewCfg, true)
    preview:SetPoint("TOP", previewHolder, "TOP", 0, -52)
    preview:SetFrameLevel(previewHolder:GetFrameLevel() + 5)
    preview.onResize = function() RenderPreview() end

    -- Bottom bar.
    lockBtn = Button(f, "", 130, 22, function() NM.SetLocked(not NM.db.locked) end)
    lockBtn:SetPoint("BOTTOMLEFT", 10, 12)
    local newBtn = Button(f, "New window", 100, 22, function()
        local m = NM.AddWindow(NM.meters[selectedId])
        selectedId = m.cfg.id
        NM.RefreshOptions()
    end)
    newBtn:SetPoint("LEFT", lockBtn, "RIGHT", 6, 0)
    local hint = Label(f, "|cff8cd2ff/nmeter|r for commands", "GameFontDisableSmall", C.faint)
    hint:SetPoint("BOTTOMRIGHT", -12, 18)

    f:HookScript("OnShow", function() NM.RefreshOptions() end)
    f:HookScript("OnHide", function() NM.Menu.Close() end)

    SelectTab("windows")

    -- CreateFrame hands back a SHOWN frame. Without this the first /nmeter builds
    -- a visible window and then toggles it straight back off.
    f:Hide()
end

local function EnsureWindow()
    if not window then BuildWindow() end
end

RefreshOptions = function()
    if not window or not NM.db or not window:IsShown() then return end
    local list = widgets[currentTab] or {}
    for _, w in ipairs(list) do
        if w.Refresh then w.Refresh() end
    end
    local col, scroll = cols[currentTab], scrolls[currentTab]
    if col and scroll then
        scroll.content:SetHeight(col:Layout() + 12)
        scroll:UpdateBar()
    end
    if lockBtn then lockBtn:SetLabel(NM.db.locked and "Unlock windows" or "Lock windows") end
    RenderPreview()
end
NM.RefreshOptions = RefreshOptions

function NM.ToggleOptions(forceOpen, windowId)
    EnsureWindow()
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
    NM.Menu.Close()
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
