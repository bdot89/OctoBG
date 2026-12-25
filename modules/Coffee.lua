-- OctoBG :: the coffee button in the window's title row (24 Dec 2026).
-- Same icon (media\coffee.tga, tools\MakeCoffee.py), place (left of the X), words and link in OctoBG, UpsiUI and DMorph:
-- change them together. A click opens a small box with a short text and the link. Nothing opens or prints by itself.
-- The game can't open a browser, so the link is copied (ClassicAPI's CopyToClipboard) or marked for Ctrl+C.
local B = OctoBG
local W = B.W
local Coffee = {}
B.Coffee = Coffee

Coffee.LINK = "https://buymeacoffee.com/bdot89"
Coffee.ICON = "Interface\\AddOns\\OctoBG\\media\\coffee"
Coffee.TITLE = "Enjoying OctoBG?"
Coffee.TEXT = "I make my add-ons in my free time, and they are free and will stay free. If they make your game better, "
  .. "a coffee helps me keep building and fixing them. Thank you for your support!"

local function Mark(eb)
  eb:SetFocus()
  eb:HighlightText()
end

-- Puts the link on the clipboard; without ClassicAPI it is marked instead.
function Coffee:Copy()
  local box = self.box
  local ok, n = false, nil
  if CopyToClipboard then ok, n = pcall(CopyToClipboard, self.LINK) end
  Mark(box.link)
  if ok and n and n ~= 0 then
    box.said:SetText("|cff66dd66Copied.|r Paste it in your browser with Ctrl+V.")
  else
    box.said:SetText("Press Ctrl+C, then paste it in your browser.")
  end
end

function Coffee:BuildBox(f, anchor)
  local K = W.C
  local box = CreateFrame("Frame", nil, f)
  box:SetFrameStrata("FULLSCREEN_DIALOG")
  box:SetWidth(330)
  box:SetHeight(160)
  box:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
  box:EnableMouse(true)
  W.Flat(box, K.panel, 1, K.lineHi)
  box:Hide()
  local icon = box:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(self.ICON)
  icon:SetWidth(32)
  icon:SetHeight(32)
  icon:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -10)
  local head = W.Font(box:CreateFontString(nil, "OVERLAY"), 14, K.text[1], K.text[2], K.text[3])
  head:SetPoint("LEFT", icon, "RIGHT", 8, -2)
  head:SetText(self.TITLE)
  local text = W.Font(box:CreateFontString(nil, "OVERLAY"), 11, K.text[1], K.text[2], K.text[3])
  text:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -48)
  text:SetWidth(306)
  text:SetJustifyH("LEFT")
  text:SetText(self.TEXT)
  local link = W.EditBox(box, 220)
  link:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 12, 30)
  link:SetText(self.LINK)
  link:SetScript("OnTextChanged", function()   -- to copy from, not to type in
    if this:GetText() ~= Coffee.LINK then
      this:SetText(Coffee.LINK)
      this:HighlightText()
    end
  end)
  link:SetScript("OnEscapePressed", function() box:Hide() end)
  box.link = link
  local copy = W.Button(box, "Copy link", 78, 20)
  copy:SetPoint("LEFT", link, "RIGHT", 8, 0)
  copy:SetScript("OnClick", function() Coffee:Copy() end)
  box.copy = copy
  local said = W.Font(box:CreateFontString(nil, "OVERLAY"), 11, K.dim[1], K.dim[2], K.dim[3])
  said:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 12, 11)
  box.said = said
  box:SetScript("OnHide", function()
    link:ClearFocus()
    this:Hide()   -- closed with the window: not open again with it
  end)
  self.box = box
end

-- What the mouse-over says: text, size, colour. An own panel, because the game's tooltip has one small size.
Coffee.HOVER = {
  { "Support our projects!", 22, 1, 0.87, 0 },
  { "Support your future!", 18, 1, 1, 1 },
  { "Highly active!", 15, 0.55, 0.9, 0.55 },
  { "Fast response to requests!", 15, 0.55, 0.9, 0.55 },
  { "Even faster bug fixing!", 15, 0.55, 0.9, 0.55 },
  { "Look at our page for future projects!", 15, 1, 0.87, 0 },
  { "OctoBG is free and stays free.", 12, 0.75, 0.77, 0.82 },
  { "Click if you would like to support it.", 12, 0.75, 0.77, 0.82 },
}

function Coffee:BuildHover(f, anchor)
  local h = CreateFrame("Frame", nil, f)
  h:SetFrameStrata("TOOLTIP")
  h:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
  W.Flat(h, W.C.panel, 1, W.C.lineHi)
  h:Hide()
  local icon = h:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(self.ICON)
  icon:SetWidth(56)
  icon:SetHeight(56)
  icon:SetPoint("TOPLEFT", h, "TOPLEFT", 14, -14)
  h.lines = {}
  local y, wide = -14, 0
  for i = 1, table.getn(self.HOVER) do
    local l = self.HOVER[i]
    if i == 3 or i == 6 or i == 7 then y = y - 8 end
    local fs = W.Font(h:CreateFontString(nil, "OVERLAY"), l[2], l[3], l[4], l[5])
    fs:SetPoint("TOPLEFT", h, "TOPLEFT", (i <= 2) and 82 or 14, y)
    fs:SetText(l[1])
    local wd = (fs:GetStringWidth() or 0) + ((i <= 2) and 82 or 14)
    if wd > wide then wide = wd end
    y = y - l[2] - 7
    if i == 2 and y > -76 then y = -76 end      -- below the icon
    h.lines[i] = fs
  end
  h:SetWidth(math.max(330, wide + 14))
  h:SetHeight(8 - y)
  self.hover = h
end

function Coffee:Toggle()
  local box = self.box
  if box:IsShown() then box:Hide() return end
  self.hover:Hide()
  box.said:SetText("Copy the link and open it in your browser.")
  box:Show()
end

-- The button in window f's title row, left of its close button.
function Coffee:Attach(f, close)
  local b = CreateFrame("Button", nil, f)
  b:SetWidth(22)
  b:SetHeight(22)
  b:SetFrameLevel(close:GetFrameLevel() + 1)
  b:SetPoint("RIGHT", close, "LEFT", -8, 0)
  local t = b:CreateTexture(nil, "ARTWORK")
  t:SetTexture(self.ICON)
  t:SetAllPoints(b)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture(self.ICON)
  hl:SetAllPoints(b)
  hl:SetBlendMode("ADD")
  hl:SetAlpha(0.35)
  b:SetScript("OnEnter", function() if not Coffee.box:IsShown() then Coffee.hover:Show() end end)
  b:SetScript("OnLeave", function() Coffee.hover:Hide() end)
  b:SetScript("OnHide", function() Coffee.hover:Hide() end)
  b:SetScript("OnClick", function() Coffee:Toggle() end)
  self.button = b
  self:BuildBox(f, b)
  self:BuildHover(f, b)
end
