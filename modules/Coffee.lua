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
  box:SetWidth(440)
  box:SetHeight(210)
  box:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
  box:EnableMouse(true)
  W.Flat(box, K.panel, 1, K.lineHi)
  box:Hide()
  local icon = box:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(self.ICON)
  icon:SetWidth(40)
  icon:SetHeight(40)
  icon:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -10)
  local head = W.Font(box:CreateFontString(nil, "OVERLAY"), 20, K.text[1], K.text[2], K.text[3])
  head:SetPoint("LEFT", icon, "RIGHT", 8, -2)
  head:SetText(self.TITLE)
  local text = W.Font(box:CreateFontString(nil, "OVERLAY"), 14, K.text[1], K.text[2], K.text[3])
  text:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -60)
  text:SetWidth(412)
  text:SetJustifyH("LEFT")
  text:SetText(self.TEXT)
  local link = W.EditBox(box, 312)   -- the whole address has to fit: its start scrolled away at 220 px
  link:SetHeight(24)
  W.Font(link, 13)
  link:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 14, 34)
  link:SetText(self.LINK)
  link:SetScript("OnTextChanged", function()   -- to copy from, not to type in
    if this:GetText() ~= Coffee.LINK then
      this:SetText(Coffee.LINK)
      this:HighlightText()
    end
  end)
  link:SetScript("OnEscapePressed", function() box:Hide() end)
  box.link = link
  local copy = W.Button(box, "Copy link", 92, 24)
  W.Font(copy.label, 13)
  copy:SetPoint("LEFT", link, "RIGHT", 8, 0)
  copy:SetScript("OnClick", function() Coffee:Copy() end)
  box.copy = copy
  local said = W.Font(box:CreateFontString(nil, "OVERLAY"), 13, K.dim[1], K.dim[2], K.dim[3])
  said:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 14, 12)
  box.said = said
  box:SetScript("OnHide", function()
    link:ClearFocus()
    this:Hide()   -- closed with the window: not open again with it
  end)
  self.box = box
end

-- Hours on all add-ons since October 2026, from the save times and every work log of both accounts (checked 25 Dec 2026).
-- Not OctoBG alone: other add-ons' tests use its files, so a count by folder name comes out twice too high.
Coffee.WORK = "About 530 hours of work on all my add-ons"
-- When the maker is around most (on all day, says the user; these are the busiest), in hours of UTC (winter; an hour earlier in summer). Shown in the player's own clock:
-- worked out on this PC, nothing is asked or sent. The same in every add-on (UpsiUI's modules\coffee.lua).
Coffee.FROM, Coffee.TO = 20, 24

-- text for the active hours, and true while it is that time now
function Coffee.Active()
  local now, utc, mon = date("%H:%M"), date("!%H:%M"), tonumber(date("!%m"))
  local _, _, h, m = string.find(now or "", "^(%d+):(%d+)")
  local _, _, uh, um = string.find(utc or "", "^(%d+):(%d+)")
  if not (h and uh and mon) then return "Active and replying all day" end
  local mine = h * 60 + m
  local off = mine - (uh * 60 + um) - ((mon > 3 and mon < 11) and 60 or 0)
  local from = math.mod(Coffee.FROM * 60 + off + 2880, 1440)
  local to = math.mod(Coffee.TO * 60 + off + 2880, 1440)
  local function Clock(t) return string.format("%02d:%02d", math.floor(t / 60), math.mod(t, 60)) end
  local on = math.mod(mine - from + 1440, 1440) < math.mod(to - from + 1440, 1440)
  return "Active and replying all day, most of all " .. Clock(from) .. " - " .. Clock(to), on
end

-- What the mouse-over says: text (or a function giving it, green while its 2nd answer is true), size, colour, room above.
-- An own panel, because the game's tooltip has one small size.
Coffee.HOVER = {
  { "Support our projects!", 22, 1, 0.87, 0 },
  { "Support your future!", 18, 1, 1, 1 },
  { "Highly active!", 15, 0.55, 0.9, 0.55, 8 },
  { "Fast response to requests!", 15, 0.55, 0.9, 0.55 },
  { "Even faster bug fixing!", 15, 0.55, 0.9, 0.55 },
  { Coffee.WORK, 15, 1, 1, 1, 8 },
  { Coffee.Active, 15, 1, 1, 1 },
  { "Look at our page for future projects!", 15, 1, 0.87, 0, 8 },
  { "OctoBG is free and stays free.", 12, 0.75, 0.77, 0.82, 8 },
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
  for i = 1, table.getn(self.HOVER) do
    local l = self.HOVER[i]
    h.lines[i] = W.Font(h:CreateFontString(nil, "OVERLAY"), l[2], l[3], l[4], l[5])
  end
  self.hover = h
end

-- laid out at every mouse-over: the active hours change with the clock
function Coffee:ShowHover()
  local h = self.hover
  local y, wide = 14, 0
  for i = 1, table.getn(self.HOVER) do
    local l, fs = self.HOVER[i], h.lines[i]
    local x = (i <= 2) and 82 or 14
    local text, on = l[1], nil
    if type(text) == "function" then text, on = text() end
    fs:SetText(text)
    if on then fs:SetTextColor(0.55, 0.9, 0.55) else fs:SetTextColor(l[3], l[4], l[5]) end
    y = y + (l[6] or 0)
    fs:SetPoint("TOPLEFT", h, "TOPLEFT", x, -y)
    wide = math.max(wide, x + (fs:GetStringWidth() or 0))
    y = y + l[2] + 7
    if i == 2 then y = math.max(y, 76) end      -- below the icon
  end
  h:SetWidth(math.max(330, math.ceil(wide) + 14))
  h:SetHeight(y + 7)
  h:Show()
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
  b:SetScript("OnEnter", function() if not Coffee.box:IsShown() then Coffee:ShowHover() end end)
  b:SetScript("OnLeave", function() Coffee.hover:Hide() end)
  b:SetScript("OnHide", function() Coffee.hover:Hide() end)
  b:SetScript("OnClick", function() Coffee:Toggle() end)
  self.button = b
  self:BuildBox(f, b)
  self:BuildHover(f, b)
end
