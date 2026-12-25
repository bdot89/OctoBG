-- OctoBG :: 3D battlefield (a trial)
-- The real ground, buildings and trees of the battleground in a window, with
-- the players on it: ClassicAPI's ModelScene (docs/api/ModelScene.md) shows a
-- map's terrain in map coordinates, so a unit's position needs no conversion.
-- You, raid members and enemies this client sees are copies of the units,
-- one new model per tick (each has to load). Everything is let go when the
-- window closes: the ground is heavy. Opened by hand only, never by itself.
--   drag = turn, wheel = nearer / further, title bar = move, corner X = close,
--   click a player = target them and the camera follows them,
--   the same for whoever you target elsewhere (raid frames, enemy list, Tab),
--   right click or the Me button = back to you, Full = the whole screen,
--   Fly = free flight (see "free flight" below)
-- Flags stand at their bases or lie where they fell; ground spells look as in
-- the world (positions from Danger.lua's scans, so those need DucielPerf).
-- Seen working in Warsong Gulch (24 Dec 2026). The scene's own names were far
-- too small in a window, so names are drawn on top at the projected point.

local B = OctoBG
local U = B.U
local M = B.Map
local S = { actors = {}, free = {}, labels = {}, things = {}, freeThings = {}, flagAt = {}, yaw = 0, pitch = 0.75, dist = 70, n = 0 }
B.Scene3D = S

B.DEFAULTS.scene = { width = 480, height = 340, size = 2, names = true, follow = true, day = true, far = 300,
  fly = 20, look = 1, list = true, group = false, mode = "off", target = true, casts = true, flags = true, spells = true, effects = true }

local MAPS = { WSG = 489, AB = 529, AV = 30, TG = 821 }
local MAX = 50
local STAND, RUN, DEAD = 0, 5, 6       -- AnimationData ids
local PI = U.PI
local LOOK = 0.005                     -- radians a pixel of dragging
local GLIDE = 0.5                      -- seconds the camera takes to somebody else

local function Down(key) return IsKeyDown(key) and true or false end

function S:Available()
  return B.env.classicapi and self.broken == nil
end

-- Map.dbc id of where you are: the battleground, else the continent.
function S:MapID()
  if B.zone then return MAPS[B.zone] end
  local c = GetCurrentMapContinent and GetCurrentMapContinent()
  if c == 1 then return 1 elseif c == 2 then return 0 end
  return nil
end

-- A scene call that must not take the window down: the first error is told, then it stays closed.
function S:Try(fn, a1, a2, a3, a4, a5, a6)
  local ok, r = pcall(fn, a1, a2, a3, a4, a5, a6)
  if ok then return r end
  if not self.broken then
    self.broken = tostring(r)
    B:Error(r)
    B:Print("|cffff7a3athe 3D battlefield stopped|r: " .. self.broken)
  end
  return nil
end

function S:Create()
  if self.frame then return true end
  local db = B.db.scene
  local f = U.Panel("OctoBGScene", "scene", "3D battlefield", db.width, db.height, "CENTER", 0, 60)
  U.Backdrop(f, 0.95)
  f:Hide()
  local ok, sc = pcall(CreateFrame, "ModelScene", nil, f)
  if not ok or not sc or not sc.SetWorldTerrain or not sc.CreateActor then
    self.broken = "this ClassicAPI has no 3D scenes with terrain (needs 1.25 or newer)"
    self.frame = nil
    return false
  end
  sc:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -20)
  sc:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)

  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -214, 0)
  bar:SetHeight(20)
  bar:EnableMouse(true)
  bar:SetScript("OnMouseDown", function() if not S.big then f:StartMoving() end end)
  bar:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    if not S.big then U.SavePos(f) end
  end)
  f.title = U.Text(bar, 11)
  f.title:SetPoint("LEFT", bar, "LEFT", 6, 0)
  f.title:SetPoint("RIGHT", bar, "RIGHT", -2, 0)
  f.title:SetHeight(14)
  f.title:SetJustifyH("LEFT")
  f.title:SetText("3D battlefield")

  B.W.Tip(bar, "3D battlefield", "Drag to move the window. In the picture: drag to turn, wheel to zoom, click a player to target and follow them, right-click to come back to yourself.")

  local function Button(label, w, right, tip, fn)
    local x = CreateFrame("Button", nil, f)
    x:SetWidth(w)
    x:SetHeight(18)
    x:SetPoint("TOPRIGHT", f, "TOPRIGHT", right, -1)
    x.text = U.Text(x, 11)
    x.text:SetPoint("CENTER", x, "CENTER", 0, 0)
    x.text:SetText(label)
    local hl = x:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(U.WHITE)
    hl:SetAllPoints(x)
    hl:SetVertexColor(0.3, 0.7, 1, 0.25)
    x:SetScript("OnClick", fn)
    B.W.Tip(x, label == "X" and "Close" or label, tip)
    return x
  end
  Button("X", 18, -1, "Closes the window.", function() S:Close() end)
  f.full = Button("Full", 36, -20, "The whole screen, or back to the small window. Escape makes it small too.", function() S:Big(not S.big) end)
  f.back = Button("Me", 30, -58, "The camera comes back to you, and the watch mode goes off.", function() S:Home() end)
  f.replay = Button("Replay", 48, -90, "Watch a recorded battleground: pick one from the list.", function() B.Replay:Picker() end)
  f.fly = Button("Fly", 28, -140, "Free flight, steered like your character with your own movement keys. Drag to look, wheel = speed. Click the picture to steer, click elsewhere or Escape to let go.", function() S:Fly(not S.fly) end)
  f.live = Button("Live", 42, -170, "Leave the replay and show what is happening now.", function() B.Replay:Live() end)
  f.watch = Button("Watch", 42, -170, "The camera picks by itself what to show: rogues out of stealth, cappers, incoming calls, fights and more. Hover a mode to see what it does.", function() B.Watch:Menu() end)
  f:SetScript("OnHide", function()
    S:Keys(false)
    S:GripEnd()
  end)

  -- drag the corner to resize; the top left corner stays
  local g = CreateFrame("Button", nil, f)
  g:SetWidth(16)
  g:SetHeight(16)
  g:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  g:SetFrameLevel(sc:GetFrameLevel() + 9)
  g:SetNormalTexture(U.MEDIA .. "resize-bottomright")
  g:SetAlpha(0.5)
  g:SetScript("OnEnter", function()
    this:SetAlpha(1)
    GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Resize")
    GameTooltip:AddLine("Drag to make the window bigger or smaller.", 1, 1, 1, 1)
    GameTooltip:Show()
  end)
  g:SetScript("OnLeave", function()
    GameTooltip:Hide()
    if not S.sizing then this:SetAlpha(0.5) end
  end)
  g:SetScript("OnMouseDown", function()
    U.SavePos(f)
    local x, y = GetCursorPosition()
    S.sizing = { x = x, y = y, w = f:GetWidth(), h = f:GetHeight() }
  end)
  g:SetScript("OnMouseUp", function() S:GripEnd() end)
  g:SetScript("OnUpdate", function() if S.sizing then S:GripTick() end end)
  f.grip = g

  -- the mouse goes to a frame of its own over the picture
  local hit = CreateFrame("Frame", nil, f)
  hit:SetAllPoints(sc)
  hit:SetFrameLevel(sc:GetFrameLevel() + 5)
  hit:EnableMouse(true)
  hit:EnableMouseWheel(true)
  hit:SetScript("OnMouseDown", function()
    S.dragX, S.dragY = GetCursorPosition()
    S.downX, S.downY = S.dragX, S.dragY
    S.picked = nil
    if S.fly and not S.sel then
      S:Select(true)
      S.picked = true            -- this click only takes the controls
    end
  end)
  hit:SetScript("OnMouseUp", function()
    S.dragX = nil
    -- the other button is still held: go on turning with it
    if S.fly and IsKeyDown and Down(arg1 == "LeftButton" and "RightButton" or "LeftButton") then
      S.dragX, S.dragY = GetCursorPosition()
      return
    end
    local x, y = GetCursorPosition()
    -- hardly moved: a click, not a turn
    if S.open and S.downX and math.abs(x - S.downX) + math.abs(y - S.downY) < 6 then
      if arg1 == "RightButton" then
        if not S.fly then S:Home() end
      elseif not S.picked then S:Try(S.Click, S) end
    end
    S.downX = nil
  end)
  hit:SetScript("OnMouseWheel", function() S:Zoom(arg1) end)
  f:SetScript("OnUpdate", function() if S.open and not S.broken then S:Try(S.Frame, S) end end)
  self.frame, self.scene, self.over = f, sc, hit
  return true
end

S.MINW, S.MINH, S.MAXW, S.MAXH = 340, 200, 1600, 1000
function S:GripTick()
  local g, f, db = self.sizing, self.frame, B.db.scene
  local x, y = GetCursorPosition()
  local k = f:GetEffectiveScale()
  db.width = math.floor(math.max(self.MINW, math.min(self.MAXW, g.w + (x - g.x) / k)))
  db.height = math.floor(math.max(self.MINH, math.min(self.MAXH, g.h + (g.y - y) / k)))
  f:SetWidth(db.width)
  f:SetHeight(db.height)
end

function S:GripEnd()
  if not self.sizing then return end
  self.sizing = nil
  self.frame.grip:SetAlpha(0.5)
  if B.Options then B.Options:Refresh() end
end

-- The player under the cursor; else the one whose name or middle is nearest,
-- since a model far away is only a few pixels wide.
function S:Pick()
  local a = self.scene:GetActorAtCursor()
  local best, bd
  local k = self.scene:GetEffectiveScale()
  local mx, my = GetCursorPosition()
  mx, my = mx / k - (self.scene:GetLeft() or 0), my / k - (self.scene:GetBottom() or 0)
  for guid, o in pairs(self.actors) do
    if a and o.a == a then return guid, o end
    if o.sx then
      local dx, dy = math.abs(mx - o.sx), my - o.sy
      if dx < 26 and dy > -26 and dy < 14 then
        local d = dx + math.abs(dy)
        if not bd or d < bd then best, bd = guid, d end
      end
    end
  end
  return best, best and self.actors[best]
end

function S:Click()
  local guid, o = self:Pick()
  if not o then return nil end
  B.Watch:Manual()
  if o.side == "me" then
    self:Watch(nil)
    return guid
  end
  if o.unit and UnitExists(o.unit) then TargetUnit(o.unit) end
  self:Watch(guid, o.name, o.class)
  return guid
end

-- Back to yourself for good: no watch mode either.
function S:Home()
  if B.Watch:On() then B.Watch:Set("off") end
  self:Watch(nil)
end

-- Look at a place (Watch.lua: a base, where somebody vanished). Its height is
-- found from above once the ground there is loaded.
function S:Spot(x, y, z)
  local p = self.spot
  if p and math.abs(p.x - x) + math.abs(p.y - y) < 3 then return end
  if not self.over3 then self.over3 = { self.dist, self.pitch } end
  self.watch, self.home, self.near = nil, nil, nil
  self.dist, self.pitch = 40, 0.6
  self.glide = GetTime()
  self.gx, self.gy, self.gz = self.fx, self.fy, self.fz
  self.spot = { x = x, y = y, z = z, at = GetTime() }
end

function S:SpotNow()
  local p, now = self.spot, GetTime()
  if not p.z and self.scene.TraceSegment and not self.glide and now - (p.tried or 0) > 0.3 then
    p.tried = now
    local hit, _, hz = self.scene:TraceSegment(p.x, p.y, 1200, p.x, p.y, -600)
    if hit then p.z = hz end
  end
  return p.x, p.y, p.z
end

-- Follow a player; nil = yourself. The camera glides there.
function S:Watch(guid, name, class)
  if not guid then self.tgt = U.GuidOf("target") end      -- don't jump back to the target you have
  if guid == self.watch and guid then return end
  local spot = self.spot
  self.spot = nil
  if self.fly then self:Land() end
  self.watch, self.watchName, self.watchClass = guid, name, class
  self.home = guid == nil         -- back to you even with "Follow me" off
  self.glide = GetTime()
  self.gx, self.gy, self.gz = self.fx, self.fy, self.fz
  self.dragAt = nil
  if guid and (spot or not self.over3) then
    -- from the overview down behind them; the overview comes back with you
    self.over3 = self.over3 or { self.dist, self.pitch }
    self.dist, self.pitch = 9 * B.db.scene.size, 0.3
  elseif not guid and self.over3 then
    self.dist, self.pitch = self.over3[1], self.over3[2]
    self.over3 = nil
  end
  local o = guid and self.actors[guid]
  if o then
    local _, _, _, turn = self:Where(guid, o)
    self.yaw = turn or o.dir or self.yaw
  end
  self:Title()
end

-- ---------------------------------------------------------------- free flight

-- The camera goes where you like, through walls too, steered like your
-- character: your own key bindings (forward, back, turn, strafe, autorun; jump
-- = up, sit = down), right or left drag = look, turn keys strafe while the
-- right button is held, both buttons = forward. Shift faster, wheel = speed.
-- The game's own mouse lock isn't used: it would turn the real character.
-- The keys are the camera's while the picture is selected (gold edge) and you aren't typing: a click on it selects, a click anywhere else or
-- Escape lets go, wherever the mouse is in between. Override bindings to a
-- button that does nothing, set so that your character never keeps running.
local MOVES = { ahead = { "MOVEFORWARD", "W" }, back = { "MOVEBACKWARD", "S" }, turnl = { "TURNLEFT", "A" }, turnr = { "TURNRIGHT", "D" },
                left = { "STRAFELEFT", "Q" }, right = { "STRAFERIGHT", "E" }, up = { "JUMP", "SPACE" }, down = { "SITORSTAND", "X" },
                auto = { "TOGGLEAUTORUN", "NUMLOCK" } }
local TURN = 3.14          -- radians a second, the character's turning speed
local flykeys = {}         -- every key taken
local moves = {}           -- move -> its keys

local function Held(move)
  local l = moves[move]
  for i = 1, l and table.getn(l) or 0 do if Down(l[i]) then return true end end
  return false
end

-- The keys you move with, as bound now; the game's defaults where nothing is bound.
local function ReadKeys()
  for i = table.getn(flykeys), 1, -1 do table.remove(flykeys, i) end
  local used = {}
  for move, d in pairs(MOVES) do
    local k1, k2 = nil, nil
    if GetBindingKey then k1, k2 = GetBindingKey(d[1]) end
    local l = {}
    for _, k in pairs({ k1 or false, k2 or false }) do
      -- plain keys only: with a modifier or on the mouse they can't be asked about
      if k and not string.find(k, ".%-") and not string.find(k, "^BUTTON") and not string.find(k, "^MOUSE") then
        table.insert(l, k)
        used[k] = true
      end
    end
    moves[move] = l
  end
  for move, d in pairs(MOVES) do
    if not moves[move][1] and not used[d[2]] then
      table.insert(moves[move], d[2])
      used[d[2]] = true
    end
  end
  for k in pairs(used) do table.insert(flykeys, k) end
end

function S:Keys(on)
  on = on and true or nil
  if on == self.keys or not SetOverrideBindingClick or not ClearOverrideBindings or not IsKeyDown then return end
  if on then
    -- a key held right now belongs to the character: its release must reach the game
    for _, k in ipairs(flykeys) do if Down(k) then return end end
    if not self.nokey then self.nokey = CreateFrame("Button", "OctoBGFlyKey", UIParent) end
    for _, k in ipairs(flykeys) do SetOverrideBindingClick(self.nokey, true, k, "OctoBGFlyKey") end
    if not self.esc then
      self.esc = CreateFrame("Button", "OctoBGFlyEsc", UIParent)
      self.esc:SetScript("OnClick", function() S:Select(false) end)
    end
    SetOverrideBindingClick(self.nokey, true, "ESCAPE", "OctoBGFlyEsc")
  else
    ClearOverrideBindings(self.nokey)
  end
  self.keys = on
end

-- The picture has the keys, or not.
function S:Select(on)
  on = on and self.fly and true or nil
  self.sel = on
  if on then self.frame:SetBackdropBorderColor(1, 0.82, 0, 1) else self.frame:SetBackdropBorderColor(0.22, 0.22, 0.25, 1) end
  if not on then self:Keys(false) end
  self:Title()
end

-- A new press of a mouse button outside the window lets go; a drag that
-- started on the picture may leave it.
function S:ClickedOff()
  if not IsKeyDown then return end
  local down = Down("LeftButton") or Down("RightButton")
  local fresh = down and not self.wasDown
  self.wasDown = down
  if fresh and self.sel and not MouseIsOver(self.frame) then self:Select(false) end
end

function S:Fly(on)
  if not self.open then return end
  if not on then
    self:Watch(nil)            -- lands, and glides back to you
    return
  end
  if self.watch then self:Watch(nil) end
  self.glide = nil
  ReadKeys()
  self.fly = { x = self.camX, y = self.camY, z = self.camZ, vx = 0, vy = 0, vz = 0, at = GetTime() }
  self.frame.fly.text:SetTextColor(1, 0.82, 0)
  self.wasDown = true          -- the press on the Fly button itself
  self:Select(true)
end

-- Out of flight, from where the camera is.
function S:Land()
  self.fx, self.fy, self.fz = self.fly.x, self.fly.y, self.fly.z
  self.fly, self.near = nil, nil
  self.pitch = math.max(0.12, self.pitch)
  self.frame.fly.text:SetTextColor(1, 1, 1)
  self:Select(false)
end

function S:Flight()
  local c, now = self.fly, GetTime()
  local dt = math.min(now - c.at, 0.1)
  c.at = now
  local typing = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
  self:ClickedOff()
  self:Keys(self.sel and not typing)
  local ahead, side, up, speed = 0, 0, 0, B.db.scene.fly
  if self.keys then
    local fwd, back, auto = Held("ahead"), Held("back"), Held("auto")
    if auto and not c.autoWas then c.auto = not c.auto end
    c.autoWas = auto
    if fwd or back then c.auto = nil end
    if fwd or c.auto then ahead = ahead + 1 end
    if back then ahead = ahead - 1 end
    if Held("left") then side = side + 1 end
    if Held("right") then side = side - 1 end
    local turn = (Held("turnl") and 1 or 0) - (Held("turnr") and 1 or 0)
    if self.dragX and Down("RightButton") then side = side + turn else self.yaw = self.yaw + turn * TURN * dt end
    if side > 1 then side = 1 elseif side < -1 then side = -1 end
    if Held("up") then up = up + 1 end
    if Held("down") then up = up - 1 end
    if Down("LSHIFT") then speed = speed * 3 end
  end
  if self.dragX and IsKeyDown and Down("LeftButton") and Down("RightButton") then ahead = 1 end
  local cp, sp = math.cos(self.pitch), math.sin(self.pitch)
  local cy, sy = math.cos(self.yaw), math.sin(self.yaw)
  local fx, fy, fz = cp * cy, cp * sy, -sp
  local len = math.sqrt(ahead * ahead + side * side + up * up)
  if len > 0 then speed = speed / len end
  -- starts and stops almost at once, as the character does
  local k = math.min(1, dt * 16)
  c.vx = c.vx + ((fx * ahead - sy * side) * speed - c.vx) * k
  c.vy = c.vy + ((fy * ahead + cy * side) * speed - c.vy) * k
  c.vz = c.vz + ((fz * ahead + up) * speed - c.vz) * k
  c.x, c.y, c.z = c.x + c.vx * dt, c.y + c.vy * dt, c.z + c.vz * dt
  local sc = self.scene
  sc:SetCameraFarClip(math.max(B.db.scene.far, 200))
  self.camX, self.camY, self.camZ = c.x, c.y, c.z
  sc:SetCameraPosition(c.x, c.y, c.z)
  sc:SetCameraOrientationByYawPitchRoll(self.yaw, self.pitch, 0)
  return fx, fy, fz
end

-- A new target, however it was picked: follow them once they are on the field.
-- No target = the camera stays with whom it was.
function S:Target()
  if not B.db.scene.target or self.replay then return end
  if self.fly or B.Watch:On() then
    self.tgt = U.GuidOf("target")         -- targets picked in flight or a watch mode don't pull the camera away
    return
  end
  local g = U.GuidOf("target")
  if not g then self.tgt = nil end        -- the same player picked again counts as new
  if not g or g == self.tgt then return end
  local o = self.actors[g]
  if not o then return end
  self.tgt = g
  if o.side == "me" then self:Watch(nil) else self:Watch(g, o.name, o.class) end
end

function S:Title()
  local t = self.replay and B.Replay:Name(self.replay.rec) or "3D battlefield"
  if self.fly then
    t = "Free flight, " .. math.floor(B.db.scene.fly + 0.5) .. " yd/s" .. (self.sel and "" or " (click the picture to steer)")
  elseif not self.replay and B.Watch:Title() then
    t = B.Watch:Title()
  elseif self.watch then
    t = "Following " .. (self.watchName or "?")
    if not self.actors[self.watch] then t = t .. " (out of sight)" end
  end
  if t ~= self.title then
    self.title = t
    self.frame.title:SetText(t)
    if self.watch then self.frame.title:SetTextColor(U.ClassColor(self.watchClass)) else self.frame.title:SetTextColor(1, 1, 1) end
  end
end

-- The whole screen and back. Escape goes back too (see the ticker).
function S:Big(on)
  local f = self.frame
  if not f then return end
  on = on and true or nil
  if on and not self.big then
    table.insert(UISpecialFrames, "OctoBGScene")
  elseif self.big and not on then
    for i = table.getn(UISpecialFrames), 1, -1 do
      if UISpecialFrames[i] == "OctoBGScene" then table.remove(UISpecialFrames, i) end
    end
  end
  self.big = on
  f.full.text:SetText(on and "Small" or "Full")
  if on then
    self.strata = self.strata or f:GetFrameStrata()
    f:SetFrameStrata("DIALOG")
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  else
    f:SetFrameStrata(self.strata or "MEDIUM")
    U.RestorePos(f)
  end
  self:Layout()
end

-- ---------------------------------------------------------------- names

-- o.name = the text, o.flag = the flag carried. Names that would cover each other move up.
local px, py, np = {}, {}, 0
function S:Label(o, x, y, z, cx, cy, cz)
  local l = o.label
  local db = B.db.scene
  local big = self.big and 1.4 or 1
  o.sx = nil
  local show = (o.name and db.names and o.side ~= "me") or o.flag
  -- behind the camera a point still projects somewhere
  local ahead = (x - self.camX) * cx + (y - self.camY) * cy + (z - self.camZ) * cz
  local sx, sy
  if (show or o.side == "me") and ahead > 1 then sx, sy = self.scene:Project3DPointTo2D(x, y, z + 2.3 * db.size) end
  if sx then
    local k = self.scene:GetEffectiveScale()
    sx, sy = sx / k, sy / k
    if sx < 4 or sy < 4 or sx > self.scene:GetWidth() - 4 or sy > self.scene:GetHeight() - 8 then sx = nil end
  end
  o.sx, o.sy = sx, sy
  if not sx or not show then
    if l then
      l.text:Hide()
      l.icon:Hide()
    end
    return
  end
  if not l then
    l = table.remove(self.labels)
    if not l then
      l = { text = U.Text(self.over, 10), icon = U.Tex(self.over, U.FLAG.Alliance, "ARTWORK") }
      l.icon:SetWidth(18)
      l.icon:SetHeight(18)
      l.icon:SetPoint("BOTTOM", l.text, "TOP", 0, 0)
    end
    o.label = l
  end
  if l.big ~= big then
    l.big = big
    l.text:SetFont(U.FONT, 10 * big, "OUTLINE")
  end
  for try = 1, 4 do
    local free = true
    for i = 1, np do
      if math.abs(px[i] - sx) < 44 * big and math.abs(py[i] - sy) < 10 * big then
        sy = py[i] + 10 * big
        free = false
      end
    end
    if free then break end
  end
  np = np + 1
  px[np], py[np] = sx, sy
  l.text:ClearAllPoints()
  l.text:SetPoint("BOTTOM", self.scene, "BOTTOMLEFT", sx, sy)
  -- this runs every frame for everybody: words and colours only when they change
  local name = db.names and o.side ~= "me" and o.name or " "
  if l.name ~= name then
    l.name = name
    l.text:SetText(name)
  end
  local look = o.anim == DEAD and "dead" or o.class or "?"
  if l.look ~= look then
    l.look = look
    if look == "dead" then l.text:SetTextColor(0.6, 0.6, 0.6) else l.text:SetTextColor(U.ClassColor(o.class)) end
  end
  l.text:Show()
  if o.flag then
    if l.flag ~= o.flag then
      l.flag = o.flag
      l.icon:SetTexture(U.FLAG[o.flag])
    end
    l.icon:Show()
  else
    l.icon:Hide()
  end
end

function S:Zoom(d)
  if self.fly then
    B.db.scene.fly = math.max(3, math.min(150, B.db.scene.fly * (d > 0 and 1.25 or 0.8)))
    self:Title()
    return
  end
  self.dist = math.max(5, math.min(260, self.dist * (d > 0 and 0.85 or 1.18)))
end

function S:Open()
  if not self:Available() or not self:Create() then
    B:Print("the 3D battlefield needs ClassicAPI 1.25 or newer" .. (self.broken and (" (" .. self.broken .. ")") or ""))
    return false
  end
  local id = self:MapID()
  local x, y, z, turn
  if self.replay then
    id = MAPS[self.replay.rec.zone]
    x, y, z, turn = B.Replay:First()
  else
    x, y, z = U.Position("player")
  end
  if not id or not x then
    B:Print("the 3D battlefield has no map for this place")
    return false
  end
  self.fx, self.fy, self.fz = x, y, z or 0
  self.yaw = turn or M:Facing() or 0
  self.open = true
  self.map, self.short, self.bareAt, self.bareTries, self.bareNext, self.bareCheck = id, nil, nil, nil, nil, nil
  if self.frame.note then self.frame.note:Hide() end
  self.tgt = U.GuidOf("target")
  self.watch, self.glide, self.home, self.near = nil, nil, true, nil
  self.spot, B.Watch.cur, B.Watch.hold, B.Watch.why = nil, nil, nil, nil
  B.Watch:Paint()
  self.fly = nil
  self.frame:Show()
  self:Layout()
  -- the copies of ground spells play their sounds again: listen from far away
  if self.scene.SetSoundListenerActor and not self.ear then
    self.ear = self:Try(self.scene.CreateActor, self.scene)
    if self.ear then
      self.ear:SetPosition(0, 0, -20000)
      self:Try(self.scene.SetSoundListenerActor, self.scene, self.ear)
    end
  end
  self:Try(self.Camera, self)       -- the ground loads where the camera is: camera first
  local shown = self:Try(self.scene.SetWorldTerrain, self.scene, id)
  if self.broken or not shown then
    if not self.broken then B:Print("ClassicAPI has no ground for map " .. id) end
    self:Close()
    return false
  end
  return true
end

function S:Layout()
  local db, f = B.db.scene, self.frame
  if not f then return end
  self.scene:ClearAllPoints()
  self.scene:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -20)
  self.scene:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, self.replay and 44 or 3)
  if self.replay then
    f.live:Show()
    f.watch:Hide()
    B.Watch:Menu(false)
  else
    f.live:Hide()
    f.watch:Show()
  end
  B.Replay:Bar(self.replay ~= nil)
  if self.big then f.grip:Hide() else f.grip:Show() end
  if self.big then
    local k = f:GetScale() or 1
    f:SetWidth(UIParent:GetWidth() / k)
    f:SetHeight(UIParent:GetHeight() / k)
  else
    f:SetWidth(db.width)
    f:SetHeight(db.height)
  end
  if self.scene.SetWorldTimeOfDay then
    if db.day then self:Try(self.scene.SetWorldTimeOfDay, self.scene, 0.5)
    else self:Try(self.scene.ClearWorldTimeOfDay, self.scene) end
  end
end

function S:Release(guid)
  local o = self.actors[guid]
  if not o then return end
  self.actors[guid] = nil
  self.n = self.n - 1
  if o.label then
    o.label.text:Hide()
    o.label.icon:Hide()
    table.insert(self.labels, o.label)
  end
  pcall(o.a.ClearModel, o.a)
  pcall(o.a.ClearSelectionCircle, o.a)
  pcall(o.a.Hide, o.a)
  table.insert(self.free, o.a)
end

function S:Close()
  if self.watch or self.fly or self.spot then self:Watch(nil) end       -- the overview's distance again
  self.open, self.dragX, self.replay = nil, nil, nil
  if not self.frame then return end
  B.Replay:Picker(false)
  B.Replay:Bar(false)
  B.Replay:Stop()
  B.Field:Hide()
  B.Watch:Menu(false)
  if self.big then self:Big(false) end
  for g in pairs(self.actors) do self:Release(g) end
  for key in pairs(self.things) do self:Drop(key) end
  pcall(self.scene.ClearWorldTerrain, self.scene)
  self.frame:Hide()
end

function S:Toggle()
  if self.open then self:Close() else self:Open() end
end

-- ---------------------------------------------------------------- the camera

function S:Camera()
  local sc, db = self.scene, B.db.scene
  local cp, sp = math.cos(self.pitch), math.sin(self.pitch)
  local fx, fy, fz = cp * math.cos(self.yaw), cp * math.sin(self.yaw), -sp
  sc:SetCameraFarClip(math.max(self.short or db.far, self.dist + 120))
  local x, y, z = self.fx, self.fy, self.fz + 2
  local d = self.dist
  -- a wall, a roof or a hill between: in front of it, and slowly out again afterwards
  if sc.TraceSegment then
    local hit, _, _, _, _, _, part = sc:TraceSegment(x, y, z, x - fx * d, y - fy * d, z - fz * d, true)
    if hit and part then d = math.max(2, d * part - 0.7) end
    if self.near and d > self.near then d = math.min(d, self.near + math.max(0.3, (d - self.near) * 0.08)) end
    self.near = d
  end
  self.camX, self.camY, self.camZ = x - fx * d, y - fy * d, z - fz * d
  sc:SetCameraPosition(self.camX, self.camY, self.camZ)
  sc:SetCameraOrientationByYawPitchRoll(self.yaw, self.pitch, 0)
  return fx, fy, fz
end

-- x, y, z, facing of somebody on the field: now, or at the replay's moment.
function S:Where(guid, o)
  if self.replay then return B.Replay:At(o and o.index) end
  local x, y, z = U.Position(o.unit)
  return x, y, z, x and U.UnitFacing(o.unit)
end

function S:Frame()
  if self.replay then B.Replay:Advance() end
  if self.dragX then
    local x, y = GetCursorPosition()
    self.yaw = math.mod(self.yaw - (x - self.dragX) * LOOK * B.db.scene.look, 2 * PI)
    self.pitch = math.max(self.fly and -1.5 or 0.12, math.min(1.5, self.pitch - (y - self.dragY) * LOOK * B.db.scene.look))
    self.dragX, self.dragY = x, y
    -- the cursor stops at the screen's edge: keep turning while it is held there
    local now = GetTime()
    local dt = math.min(now - (self.dragAt or now), 0.1)
    local k = UIParent:GetEffectiveScale()
    if x <= 2 then self.yaw = self.yaw + 1.6 * dt
    elseif x >= UIParent:GetWidth() * k - 3 then self.yaw = self.yaw - 1.6 * dt end
    self.dragAt = now
  end
  if not B.env.safe and not self.replay then return end
  -- whoever is watched; out of sight = the camera waits where they were
  local x, y, z
  if self.fly then
    x = nil
  elseif self.watch then
    local o = self.actors[self.watch]
    if o then
      local to
      x, y, z, to = self:Where(self.watch, o)
      -- turn with them, unless you turned the view yourself in the last seconds
      local now = GetTime()
      local step = math.min(now - (self.turnAt or now), 0.1)
      self.turnAt = now
      to = to or o.dir
      if to and not self.dragX and now - (self.dragAt or -9) > 3 then
        local diff = math.mod(to - self.yaw, 2 * PI)
        if diff > PI then diff = diff - 2 * PI elseif diff < -PI then diff = diff + 2 * PI end
        self.yaw = self.yaw + diff * math.min(1, step * 3)
      end
    end
  elseif self.spot then
    x, y, z = self:SpotNow()
  elseif B.db.scene.follow or self.home then
    if self.replay then x, y, z = B.Replay:At(self.replay.me) else x, y, z = U.Position("player") end
  end
  if x then
    z = z or self.fz
    local k = self.glide and 1 - (GetTime() - self.glide) / GLIDE or 0
    if k > 0 then
      k = k * k
      x, y, z = x + (self.gx - x) * k, y + (self.gy - y) * k, z + (self.gz - z) * k
    else
      self.glide = nil
      if not self.watch and not self.spot and not B.db.scene.follow then self.home = nil end
    end
    self.fx, self.fy, self.fz = x, y, z
  end
  local cx, cy, cz
  if self.fly then cx, cy, cz = self:Flight() else cx, cy, cz = self:Camera() end
  np = 0
  for guid, o in pairs(self.actors) do
    local x, y, z, turn = self:Where(guid, o)
    if x and z then
      local s = B.db.scene.size
      o.a:SetPosition(x / s, y / s, z / s)     -- an actor's position is multiplied by its scale
      if turn then o.a:SetYaw(turn) end
      self:Label(o, x, y, z, cx, cy, cz)
    end
  end
end

-- ---------------------------------------------------------------- the players

local seen = {}
local loaded

-- an effect that can fail without harm: told once (B:Error), the window goes on
local function Soft(fn, a1, a2, a3, a4, a5)
  local ok, err = pcall(fn, a1, a2, a3, a4, a5)
  if not ok then B:Error(err) end
end

function S:Player(guid, unit, side, name, class, now)
  if not guid or seen[guid] then return end
  local x, y, z = U.Position(unit)
  if not x or not z then return end
  local flag
  for f, c in pairs(B.Flags.carriers) do
    if not c.dropped and c.name == name then
      flag = f
      local at = self.flagAt[f] or {}
      at.x, at.y, at.z, at.name = x, y, z, name
      self.flagAt[f] = at
    end
  end
  local o = self:Put(guid, unit, side, name, class, now, x, y, UnitIsDeadOrGhost(unit), flag)
  if o then o.unit = unit end
end

-- Somebody on the field. model = the unit to copy, or a player of a replay.
function S:Put(guid, model, side, name, class, now, x, y, dead, flag)
  seen[guid] = true
  local o = self.actors[guid]
  if not o then
    if loaded or self.n >= MAX then return end
    loaded = true
    local a = table.remove(self.free) or self.scene:CreateActor()
    local made
    if type(model) == "table" then made = B.Replay:Dress(a, model) else made = a:SetModelByUnit(model) end
    if not made then
      table.insert(self.free, a)
      return
    end
    a:SetScale(B.db.scene.size)
    a:Show()
    o = { a = a, x = x, y = y, at = now }
    self.actors[guid] = o
    self.n = self.n + 1
  end
  local dt = now - o.at
  if dt >= 0.25 then
    local dx, dy = x - o.x, y - o.y
    o.run = dx * dx + dy * dy > 4 * dt * dt
    if o.run then o.dir = math.atan2(dy, dx) end
    o.x, o.y, o.at = x, y, now
  end
  local anim = dead and DEAD or (o.run and RUN or STAND)
  if anim ~= o.anim then
    if anim == DEAD and o.a.StopSpellVisual then Soft(o.a.StopSpellVisual, o.a) end
    if o.a.SetMoving then Soft(o.a.SetMoving, o.a, anim == RUN) end
    o.anim = anim
    o.a:SetAnimation(anim)
  end
  o.name, o.class, o.flag = name, class, flag
  if side ~= o.side then
    o.side = side
    if side == "me" then o.a:SetSelectionCircle(1, 0.82, 0)
    elseif side == "enemy" then o.a:SetSelectionCircle(1, 0.1, 0.1)
    else o.a:SetSelectionCircle(0.1, 0.9, 0.2) end
  end
  return o
end

-- ---------------------------------------------------------------- casts and swings

-- Kinds as in UNIT_CASTEVENT. A START plays the whole cast by itself: the
-- preparation for ms, then the missile and its hit; its CAST is skipped.
function S:Cast(caster, target, kind, id, ms, now)
  local o = self.actors[caster]
  if not o or not o.a.PlaySpellVisual or not B.db.scene.casts then return end
  if kind == "FAIL" then
    o.cast = nil
    Soft(o.a.StopSpellVisual, o.a)
    return
  end
  if not id or o.anim == DEAD then return end
  if kind == "CAST" and o.cast == id and now < o.castEnd then
    o.cast = nil
    return
  end
  if target == "" or target == caster then target = nil end
  local t = target and self.actors[target]
  if target and not t then return end        -- nobody to fly to
  ms = ms or 0
  if kind == "START" then
    o.cast, o.castEnd = id, now + ms / 1000 + 1
    Soft(o.a.PlaySpellVisual, o.a, id, t and t.a, ms)
  elseif kind == "CHANNEL" then
    Soft(o.a.PlaySpellVisual, o.a, id, t and t.a, 0, ms)
  elseif kind == "CAST" then
    Soft(o.a.PlaySpellVisual, o.a, id, t and t.a, 0)
  end
end

S.RESULT = { [0] = "HIT", "MISS", "DODGE", "PARRY", "HIT", "BLOCK" }
function S:Swing(att, tgt, result, crit)
  local o, t = self.actors[att], self.actors[tgt]
  if not o or not o.a.PlaySwing or not B.db.scene.casts or o.anim == DEAD then return end
  Soft(o.a.PlaySwing, o.a, t and t.a, self.RESULT[result] or "HIT", crit)
end

-- nampower's hitInfo / victimState -> a key of RESULT, critical
function S.Outcome(info, state)
  info = info or 0
  local miss = math.mod(math.floor(info / 16), 2) == 1
  local crit = math.mod(math.floor(info / 128), 2) == 1
  if miss then return 1, crit end
  if state == 2 or state == 3 or state == 5 then return state, crit end
  return 0, crit
end

B:On("UNIT_CASTEVENT", function(ev, caster, target, kind, id, ms)
  if S.open and not S.replay and caster then S:Cast(caster, target, kind, id, ms, GetTime()) end
end)
local function OnSwing(ev, att, tgt, dmg, info, state)
  if S.open and not S.replay and att and tgt then
    local r, crit = S.Outcome(info, state)
    S:Swing(att, tgt, r, crit)
  end
end
B:On("AUTO_ATTACK_SELF", OnSwing, true)
B:On("AUTO_ATTACK_OTHER", OnSwing, true)

-- ---------------------------------------------------------------- flags, spells, traps

local here, out = {}, {}
local DISPLAY = { Alliance = 5912, Horde = 5913 }                -- the flags' GameObjectDisplayInfo ids
local LYING = { [179785] = "Alliance", [179786] = "Horde" }
local TRAP = { [2561] = 3071, [164876] = 3071, [164877] = 3071, [164639] = 3073, [164839] = 3072, [164879] = 3072, [164880] = 3072 }

function S:Drop(key)
  local a = self.things[key]
  if not a then return end
  self.things[key] = nil
  pcall(a.ClearModel, a)
  pcall(a.ClearGroundReticle, a)
  pcall(a.Hide, a)
  table.insert(self.freeThings, a)
end

-- model = "go" (game object display id) or "spell" (spell id with radius r).
-- ring = radius of a circle on the ground, bad = an enemy's.
function S:Thing(key, model, id, x, y, z, scale, r, ring, bad)
  here[key] = true
  local a = self.things[key]
  if not a then
    if loaded then return end
    loaded = true
    a = table.remove(self.freeThings) or self.scene:CreateActor()
    self.things[key] = a
    a:SetScale(scale)
    a:SetPosition(x / scale, y / scale, z / scale)
    if model == "go" then a:SetModelByGameObjectDisplayID(id)
    elseif model == "spell" then a:SetModelBySpellArea(id, r) end
    if ring and a.SetGroundReticle then a:SetGroundReticle(ring, not bad) end
    a:Show()
    return
  end
  a:SetPosition(x / scale, y / scale, z / scale)
end

-- A flag on its stand, or lying at x, y, z.
function S:Flag(f, x, y, z)
  local s = 1.5 * B.db.scene.size
  if x then
    self:Thing("down" .. f, "go", DISPLAY[f], x, y, z, s, nil, 4)
  else
    local p = M.WSG[f].flag
    self:Thing("flag" .. f, "go", DISPLAY[f], p[1], p[2], p[3], s)
  end
end

-- k = "s" ground spell (spell id), "t" trap (object entry)
function S:Area(key, k, id, x, y, z, radius, bad)
  if k == "t" then self:Thing(key, "go", TRAP[id] or 3074, x, y, z, 1, nil, 5, bad)
  else self:Thing(key, B.db.scene.effects and "spell" or "none", id, x, y, z, 1, radius, radius, bad) end
end

function S:Flags(now)
  -- where a dropped flag lies: the object itself (DucielPerf), else where its carrier was last seen
  if type(DP_ScanGameObjects) == "function" and now >= (self.flagScan or 0) then
    self.flagScan = now + 0.5
    local ok, n = pcall(DP_ScanGameObjects, out, 200, B.Ground.FLAGS)
    for i = 1, ok and type(n) == "number" and n or 0 do
      local g = out[i]
      local f = g and LYING[g.entry]
      if f and g.x then
        local at = self.flagAt[f] or {}
        at.x, at.y, at.z, at.name = g.x, g.y, g.z, nil
        self.flagAt[f] = at
      end
    end
  end
  for f in pairs(DISPLAY) do
    local c = B.Flags.carriers[f]
    if not c then
      self.flagAt[f] = nil
      self:Flag(f)
    elseif c.dropped then
      local at = self.flagAt[f]
      if at and (not at.name or at.name == c.name) then self:Flag(f, at.x, at.y, at.z) end
    end
  end
end

function S:Spells()
  for g, e in pairs(B.Danger.areas) do
    if e.x then self:Area(g, "s", e.spell, e.x, e.y, e.z, e.radius, e.hostile) end
  end
  for g, e in pairs(B.Danger.traps) do
    if e.x then self:Area(g, "t", e.entry, e.x, e.y, e.z, 5, e.hostile ~= false) end
  end
end

function S:Tick()
  if not self.open or self.broken or not (B.env.safe or self.replay) then return end
  local now = GetTime()
  for g in pairs(seen) do seen[g] = nil end
  for key in pairs(here) do here[key] = nil end
  loaded = nil
  if self.replay then B.Replay:Feed(now) else self:Now(now) end
  for g in pairs(self.actors) do
    if not seen[g] then self:Release(g) end
  end
  for key in pairs(self.things) do
    if not here[key] then self:Drop(key) end
  end
  self:Target()
  self:Title()
  local there
  if self.replay then there = true
  elseif self.spot then there = self.spot.z
  else there = self.actors[self.watch or U.GuidOf("player") or ""] end
  self:Bare(now, there)
  if not self.replay then
    local ok, err = pcall(B.Watch.Tick, B.Watch, now)
    if not ok then
      B.Watch:Set("off")
      B:Error(err)
    end
  end
  local ok, err = pcall(B.Field.Tick, B.Field, now)
  if not ok then
    B.Field:Hide()
    B:Error(err)
  end
end

-- ---------------------------------------------------------------- the ground is missing

-- Seen in Arathi Basin (24 Dec 2026): sky and players, no ground at all.
-- ClassicAPI (SceneTerrain.cpp, TileAt) marks a piece of the map as missing
-- for good when reading it fails once; only SetWorldTerrain starts afresh. So:
-- a line straight down from where the camera looks; nothing below for a second
-- = the ground is loaded again, then with a shorter view (less memory), and the
-- window says so instead of staying empty. What happened is kept in
-- db.scene.bare (last 5) for reading later.
local BARE_FOR = 1                          -- seconds without ground before anything is done
local RETRY = { 0, 2, 5, 10, 20, 30 }       -- seconds between the tries

function S:Bare(now, somebody)
  local sc = self.scene
  if not sc.TraceSegment or not somebody or (self.bareCheck and now - self.bareCheck < 0.3 and now >= self.bareCheck) then return end
  self.bareCheck = now
  local x, y, z, down = self.fx, self.fy, self.fz + 3, 60
  if self.fly then x, y, z, down = self.fly.x, self.fly.y, self.fly.z, 900 end
  if sc:TraceSegment(x, y, z, x, y, z - down) then
    if self.bareTries and self.bareTries > 0 then self:BareLog("back after " .. self.bareTries .. " tries") end
    self.bareAt, self.bareTries, self.bareNext = nil, nil, nil
    if self.frame.note then self.frame.note:Hide() end
    return
  end
  -- flying past the edge of the map there is none to find
  if self.fly then return end
  if not self.bareAt then
    self.bareAt = now
    return
  end
  if now - self.bareAt < BARE_FOR or (self.bareNext and now < self.bareNext) then return end
  local n = (self.bareTries or 0) + 1
  self.bareTries = n
  self.bareNext = now + (RETRY[n + 1] or 60)
  if not self.frame.note then
    self.frame.note = U.Text(self.over, 13)
    self.frame.note:SetPoint("CENTER", self.over, "CENTER", 0, -60)
  end
  self.frame.note:SetText(n < 4 and "The ground is missing: loading it again ..." or "The ground does not load here. Trying again now and then.")
  self.frame.note:Show()
  self.short = n >= 2 and 150 or nil
  self:BareLog("try " .. n)
  self:Try(sc.ClearWorldTerrain, sc)
  self:Try(self.Camera, self)
  self:Try(sc.SetWorldTerrain, sc, self.map)
  if B.db.scene.day and sc.SetWorldTimeOfDay then self:Try(sc.SetWorldTimeOfDay, sc, 0.5) end
end

function S:BareLog(what)
  local db = B.db.scene
  db.bare = db.bare or {}
  table.insert(db.bare, 1, string.format("%s map %s, %s: at %.0f %.0f %.0f, view %d, %s, Lua %d KB", date and date("%d %b %H:%M:%S") or "",
    tostring(self.map), self.replay and "replay" or "live", self.fx, self.fy, self.fz, self.short or db.far, what, gcinfo and gcinfo() or 0))
  while table.getn(db.bare) > 5 do table.remove(db.bare) end
end

function S:Now(now)
  local _, class = UnitClass("player")
  self:Player(U.GuidOf("player") or "player", "player", "me", UnitName("player"), class, now)
  for guid, u in pairs(B.Tracker.units) do
    if u.visible and not u.fake then self:Player(guid, guid, "enemy", u.name, u.class, now) end
  end
  for i = 1, GetNumRaidMembers() do
    local unit = "raid" .. i
    if UnitExists(unit) and UnitIsVisible(unit) then
      _, class = UnitClass(unit)
      self:Player(U.GuidOf(unit), unit, "friend", UnitName(unit), class, now)
    end
  end
  if B.zone == "WSG" and B.db.scene.flags then self:Flags(now) end
  if B.db.scene.spells then self:Spells() end
end
B:Every(0.1, function()
  -- Escape hid the big window: back to the small one; hidden by anything else = closed
  if S.open and not S.frame:IsShown() then
    if S.big then
      S:Big(false)
      S.frame:Show()
    else
      S:Close()
    end
  end
  if S.open then
    S:Try(S.Tick, S)
    if S.broken then S:Close() end
  end
end)

-- a new size: the models are made again
function S:Restyle()
  if not self.open then return end
  self:Layout()
  for g in pairs(self.actors) do self:Release(g) end
  for key in pairs(self.things) do self:Drop(key) end
end

B:On("OBG_ZONE", function() S:Close() end)
B:On("PLAYER_LEAVING_WORLD", function() S:Close() end)

B:Command("3d", "open / close the 3D battlefield (needs ClassicAPI)", function() S:Toggle() end)
