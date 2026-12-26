import sys
from pathlib import Path
from lupa.lua51 import LuaRuntime

# Run from anywhere: the addon is ../PaddlePages/PaddlePages.lua relative to this file.
ADDON = Path(__file__).resolve().parent.parent / "PaddlePages" / "PaddlePages.lua"

lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().ADDON_PATH = str(ADDON)

HARNESS = r'''
local out = {}
local frames = {}
local calls = { SetBindingClick = 0, ClearBindings = 0 }

-- Show/Hide fire OnShow/OnHide (scripts and hooks) when visibility actually changes, like the client.
local function setShown(self, v)
  v = v and true or false
  local was = self.shown ~= false
  self.shown = v
  if was == v then return end
  local s = v and "OnShow" or "OnHide"
  if self.scripts[s] then self.scripts[s](self) end
  if self.hooks[s] then for _, f in ipairs(self.hooks[s]) do f(self) end end
end

local function newproxy(kind, name)
  local o = { __kind = kind, __name = name, attrs = {}, scripts = {}, hooks = {} }
  setmetatable(o, { __index = function(t, k)
    if k == "SetAttribute" then return function(self, a, v) self.attrs[a] = v
        if self.hooks.OnAttributeChanged then for _, f in ipairs(self.hooks.OnAttributeChanged) do f(self, a, v) end end end end
    if k == "GetAttribute" then return function(self, a) return self.attrs[a] end end
    if k == "SetScript" then return function(self, s, f) self.scripts[s] = f end end
    if k == "HookScript" then return function(self, s, f) self.hooks[s] = self.hooks[s] or {}; table.insert(self.hooks[s], f) end end
    if k == "SetShown" then return function(self, v) setShown(self, v) end end
    if k == "Show" then return function(self) setShown(self, true) end end
    if k == "Hide" then return function(self) setShown(self, false) end end
    if k == "IsShown" then return function(self) return self.shown ~= false end end
    if k == "SetAlpha" then return function(self, v) self.alpha = v end end
    if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
    if k == "GetFrameLevel" then return function() return 1 end end
    if type(k) == "string" and k:match("^%u") then
      return function(self, ...)
        calls[k] = (calls[k] or 0) + 1
        return newproxy("child")
      end
    end
    return nil
  end })
  return o
end

function CreateFrame(kind, name, parent, template)
  local f = newproxy(kind, name)
  if name then _G[name] = f end
  table.insert(frames, f)
  return f
end

UIParent = newproxy("UIParent")
SlashCmdList = {}
function print(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring((select(i, ...))) end table.insert(out, table.concat(t, " ")) end
local charName = "Tester"
function UnitName() return charName end
local specIndex = nil -- nil until set: spec info "not ready" before the world is entered
function GetSpecialization() return specIndex end
function GetSpecializationInfo(i) return 250 + i end
function GetRealmName() return "Realm" end
local inCombat = false
local gamepadEnabled = true   -- legacy GamePadEnable / C_GamePad (stays on while a controller is in use)
local styleCVar = "1"          -- Forever "Enable Gamepad UI": InputDeviceInterfaceStyle (0 = KB/M, 1 = gamepad)
function InCombatLockdown() return inCombat end
C_GamePad = { IsEnabled = function() return gamepadEnabled end }
function GetCVar(n)
  if n == "InputDeviceInterfaceStyle" then return styleCVar end
  if n == "GamePadEnable" then return gamepadEnabled and "1" or "0" end
end
function GetCursorInfo() return nil end
function ClearCursor() end
function IsShiftKeyDown() return false end
function GetSpellTexture() return 1234 end
function GetSpellCooldown() return 0, 0, 1 end
function IsUsableSpell() return true end
function GetItemIcon() return 1 end
function GetMacroInfo() return "m", 1 end
function GetMacroIndexByName() return 1 end
function PickupSpell() end
function PickupItem() end
function PickupMacro() end
local bound = {}
function ClearOverrideBindings() bound = {} end
function SetOverrideBindingClick(owner, prio, key, btn, mb) bound[key] = "CLICK " .. btn .. ":" .. mb end
function GetBindingAction(key) return bound[key] or "" end
local registered
Settings = {
  RegisterCanvasLayoutCategory = function(panel, name) return { panel = panel, name = name } end,
  RegisterAddOnCategory = function(cat) registered = cat end,
}

-- load addon
local chunk, err = loadfile(ADDON_PATH)
assert(chunk, err)
chunk("PaddlePages")

local ev = nil
for _, f in ipairs(frames) do if f.scripts.OnEvent then ev = f end end
assert(ev, "no OnEvent frame")
ev.scripts.OnEvent(ev, "ADDON_LOADED", "PaddlePages")
ev.scripts.OnEvent(ev, "PLAYER_LOGIN")
assert(next(PaddlePagesDB.chars) == nil, "nothing may be saved or migrated while the spec is unknown")
specIndex = 1
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
ev.scripts.OnEvent(ev, "SPELL_UPDATE_COOLDOWN")

-- first login with no keys opens the settings menu; later world entries do not
local M = _G["PaddlePagesMenu"]
assert(M and M.shown == true, "menu should open on first login when no paddle keys are set")
M:Hide()
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
assert(M.shown == false, "menu must only auto-open once per session")
assert(registered and registered.name == "Paddle Pages", "menu should be listed in the game's AddOns options")
table.insert(out, "menu: auto-opens once with no keys, listed in AddOns options")

-- slash: assign keys and diag
SlashCmdList.PADDLEPAGES("left F15")
SlashCmdList.PADDLEPAGES("right f16")
SlashCmdList.PADDLEPAGES("diag")
SlashCmdList.PADDLEPAGES("idle 0.3")
SlashCmdList.PADDLEPAGES("scale 1.2")
SlashCmdList.PADDLEPAGES("scale 9")
SlashCmdList.PADDLEPAGES("reset")
assert(PaddlePagesDB.scale == 2, "scale not clamped to 2, got " .. tostring(PaddlePagesDB.scale))
SlashCmdList.PADDLEPAGES("move")
SlashCmdList.PADDLEPAGES("debug")
SlashCmdList.PADDLEPAGES("help")
assert(M.shown == false, "/pp help prints commands and leaves the menu closed")

-- check the trigger snippet compiles and behaves
local trig = _G["PaddlePagesLeftTrigger"]
assert(trig, "no left trigger")
local snippet = trig.attrs["_onclick"]
assert(snippet and #snippet > 0, "no snippet")
local fn, serr = loadstring(snippet)
assert(fn, "snippet syntax error: " .. tostring(serr))

local function run(down)
  local self_ = newproxy("env")
  local seen = {}
  local clears = 0
  self_.SetBindingClick = function(s, prio, key, btn, mb) seen[#seen+1] = key .. "->" .. btn end
  self_.ClearBindings = function() clears = clears + 1 end
  self_.SetAttribute = function(s, k, v) s.attrs[k] = v end
  setfenv(fn, { self = self_, down = down, button = "LeftButton" })
  fn()
  return seen, clears, self_.attrs.held
end
local seen, clears, held = run(true)
table.insert(out, "down=true: binds=" .. #seen .. " first=" .. seen[1] .. " last=" .. seen[#seen] .. " held=" .. tostring(held))
local seen2, clears2, held2 = run(false)
table.insert(out, "down=false: binds=" .. #seen2 .. " clears=" .. clears2 .. " held=" .. tostring(held2))
assert(#seen == 64, "expected 64 binds, got " .. #seen)

-- simulate OnAttributeChanged hook (held visuals) on both sides
local trigR = _G["PaddlePagesRightTrigger"]
trig:SetAttribute("held", 1)
trig:SetAttribute("held", 0)
trigR:SetAttribute("held", 1)
trigR:SetAttribute("held", 0)

-- every slot (8 per page x 2 pages) gets one mask that clips its icon to the slot shape
table.insert(out, "mask textures created: " .. tostring(calls.CreateMaskTexture))
assert(calls.CreateMaskTexture == 16, "expected 16 slot shape masks (8 slots x 2 pages), got " .. tostring(calls.CreateMaskTexture))
-- 16 slot buttons + 2 triggers are protected template frames
local nslots = 0
for _, f in ipairs(frames) do if f.__name and f.__name:match("^PP%a+%d$") then nslots = nslots + 1 end end
assert(nslots == 16, "expected 16 slot buttons, got " .. nslots)
table.insert(out, "slot buttons: " .. nslots)

-- simulate receiving a spell on slot 1 of left page
local btn = _G["PPLeft1"]
assert(btn, "no PPLeft1")
GetCursorInfo = function() return "spell", 5, "spell", 133 end
btn.scripts.OnReceiveDrag(btn)
table.insert(out, "slot1 after drop: type=" .. tostring(btn.attrs.type) .. " spell=" .. tostring(btn.attrs.spell))
assert(btn.attrs.type == "spell" and btn.attrs.spell == 133, "drop did not set attributes")
assert(PaddlePagesDB.chars["Tester-Realm"].specs.spec251.L[1].id == 133, "drop not saved under the active spec")

-- ---------------------------------------------------------------------
-- layouts are per character AND per spec
-- ---------------------------------------------------------------------
local C = PaddlePagesDB.chars
local function spec_event(unit) ev.scripts.OnEvent(ev, "PLAYER_SPECIALIZATION_CHANGED", unit or "player") end
assert(C["Tester-Realm"].L == nil, "no loose layout should remain on the character")

-- a different spec starts empty; the first spec keeps its layout
specIndex = 2
spec_event()
assert(btn.attrs.type == nil and btn.data == nil, "new spec should start with an empty page")
GetCursorInfo = function() return "spell", 5, "spell", 200 end
btn.scripts.OnReceiveDrag(btn)
assert(C["Tester-Realm"].specs.spec252.L[1].id == 200, "second spec layout not saved")
assert(C["Tester-Realm"].specs.spec251.L[1].id == 133, "first spec layout was overwritten")
specIndex = 1
spec_event()
assert(btn.attrs.spell == 133, "switching back should restore the first spec's layout")
table.insert(out, "per-spec: separate layouts, restored on switch back")

-- another character never sees this one's layout (same spec id, different character)
charName = "Other"
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
assert(btn.data == nil and btn.attrs.type == nil, "another character must not see this layout")
GetCursorInfo = function() return "spell", 5, "spell", 300 end
btn.scripts.OnReceiveDrag(btn)
assert(C["Other-Realm"].specs.spec251.L[1].id == 300, "second character layout not saved")
charName = "Tester"
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
assert(btn.attrs.spell == 133 and C["Tester-Realm"].specs.spec251.L[1].id == 133, "first character layout should come back")
table.insert(out, "per-character: same spec on two characters stays separate")

-- a spec change in combat waits until combat ends
inCombat = true
specIndex = 2
spec_event()
assert(btn.attrs.spell == 133, "page must not change in combat")
inCombat = false
ev.scripts.OnEvent(ev, "PLAYER_REGEN_ENABLED")
assert(btn.attrs.spell == 200, "spec swap should apply when combat ends")
specIndex = 1
spec_event()
table.insert(out, "spec change in combat deferred until it ends")

-- safety net: a missed spec event is caught by SPELLS_CHANGED
specIndex = 2
ev.scripts.OnEvent(ev, "SPELLS_CHANGED")
assert(btn.attrs.spell == 200, "SPELLS_CHANGED should catch a missed spec event")
specIndex = 1
ev.scripts.OnEvent(ev, "SPELLS_CHANGED")
assert(btn.attrs.spell == 133)

-- another unit's spec change is ignored
specIndex = 2
spec_event("party1")
assert(btn.attrs.spell == 133, "another unit's spec change must be ignored")
specIndex = 1

-- a layout saved by v0.3 and earlier (L/R directly on the character) moves into the active spec
C["Legacy-Realm"] = { L = { [3] = { t = "spell", id = 77 } }, R = {} }
charName = "Legacy"
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
assert(C["Legacy-Realm"].specs.spec251.L[3].id == 77, "old layout should move into the active spec")
assert(C["Legacy-Realm"].L == nil and C["Legacy-Realm"].R == nil, "old keys should be removed")
assert(_G["PPLeft3"].attrs.spell == 77, "migrated slot should be live")
charName = "Tester"
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
table.insert(out, "v0.3 layout migrated into the current spec")

-- fallbacks: no spec chosen, no spec API at all, spec API that errors
local sg, si = GetSpecialization, GetSpecializationInfo
GetCursorInfo = function() return "spell", 5, "spell", 400 end
specIndex = 0
charName = "Newbie"
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
btn.scripts.OnReceiveDrag(btn)
assert(C["Newbie-Realm"].specs.none.L[1].id == 400, "no-spec characters should save under 'none'")
GetSpecialization, GetSpecializationInfo = nil, nil
charName = "Classic"
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
btn.scripts.OnReceiveDrag(btn)
assert(C["Classic-Realm"].specs.all.L[1].id == 400, "no spec API should mean one layout per character")
GetSpecialization = function() error("boom") end
charName = "Broken"
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD") -- must not raise
GetSpecialization, GetSpecializationInfo = sg, si
specIndex = 1
charName = "Tester"
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
assert(btn.attrs.spell == 133, "back on the first character and spec")
table.insert(out, "layout fallbacks ok (no spec, no API, API error)")

-- ---------------------------------------------------------------------
-- gamepad gating: follows Forever's "Enable Gamepad UI" (InputDeviceInterfaceStyle)
-- ---------------------------------------------------------------------
local function shown(n) return _G[n].shown ~= false end
local function pp(cmd) SlashCmdList.PADDLEPAGES(cmd) end
local function cvar(name) ev.scripts.OnEvent(ev, "CVAR_UPDATE", name or "InputDeviceInterfaceStyle") end

pp("move") -- earlier in this test /pp move unlocked the panels; lock them again
assert(shown("PPLeftPanel") and shown("PPRightPanel"), "panels should show with Gamepad UI on")
assert(GetBindingAction("F15") ~= "" and GetBindingAction("F16") ~= "", "paddle keys should be bound with Gamepad UI on")

-- REGRESSION (the reported bug): GamePadEnable/C_GamePad stay ON, but Gamepad UI is switched off.
gamepadEnabled = true
styleCVar = "0"
cvar()
assert(not shown("PPLeftPanel") and not shown("PPRightPanel"), "Gamepad UI off must hide panels even though GamePadEnable=1")
assert(GetBindingAction("F15") == "" and GetBindingAction("F16") == "", "paddle keys must be released with Gamepad UI off")
table.insert(out, "Gamepad UI off (GamePadEnable still 1): panels hidden, keys released")

-- a different CVar updating must not re-check/flip anything
styleCVar = "1"
ev.scripts.OnEvent(ev, "CVAR_UPDATE", "SomethingElse")
assert(not shown("PPLeftPanel"), "unrelated CVAR_UPDATE changed visibility")

-- /pp move shows panels even with Gamepad UI off, and hides them again on lock
styleCVar = "0"
pp("move")
assert(shown("PPLeftPanel") and shown("PPRightPanel"), "panels should show while moving")
pp("move")
assert(not shown("PPLeftPanel"), "panels should hide again after locking")

-- /pp auto off -> always shown and bound; auto on -> back to gating
pp("auto off")
assert(shown("PPLeftPanel") and GetBindingAction("F15") ~= "", "auto off should show panels and bind keys")
pp("auto on")
assert(not shown("PPLeftPanel") and GetBindingAction("F15") == "", "auto on should gate again")

-- Gamepad UI back on (number or string value) -> panels return, keys rebound
styleCVar = 1
cvar()
assert(shown("PPLeftPanel") and shown("PPRightPanel") and GetBindingAction("F16") ~= "", "Gamepad UI on should restore panels + keys")
table.insert(out, "Gamepad UI on: panels shown, keys rebound")

-- a change during combat is deferred until combat ends
inCombat = true
styleCVar = "0"
cvar()
assert(shown("PPLeftPanel"), "panel must not change in combat")
inCombat = false
ev.scripts.OnEvent(ev, "PLAYER_REGEN_ENABLED")
assert(not shown("PPLeftPanel") and GetBindingAction("F15") == "", "deferred gate change should apply after combat")
table.insert(out, "combat change deferred, applied on regen")

-- interface reload (the game reloads the UI when this setting flips): entering world re-evaluates
styleCVar = "1"
ev.scripts.OnEvent(ev, "PLAYER_ENTERING_WORLD")
assert(shown("PPLeftPanel"), "PLAYER_ENTERING_WORLD should re-check")

-- fallbacks when the Forever CVar is missing: C_GamePad, then GamePadEnable CVar, then fail open
styleCVar = nil
gamepadEnabled = false; cvar("GamePadEnable")
assert(not shown("PPLeftPanel"), "fallback to C_GamePad.IsEnabled=false should hide")
gamepadEnabled = true; cvar("GamePadEnable")
assert(shown("PPLeftPanel"), "fallback to C_GamePad.IsEnabled=true should show")
local savedAPI = C_GamePad
C_GamePad = nil
gamepadEnabled = false; cvar("GamePadEnable")
assert(not shown("PPLeftPanel"), "GamePadEnable CVar fallback should read 0 as off")
gamepadEnabled = true; cvar("GamePadEnable")
assert(shown("PPLeftPanel"), "GamePadEnable CVar fallback should read 1 as on")
local savedCVar = GetCVar
GetCVar = nil
gamepadEnabled = false; cvar("GamePadEnable")
assert(shown("PPLeftPanel"), "no readable gamepad state at all should fail open (shown)")
GetCVar = savedCVar
C_GamePad = savedAPI
table.insert(out, "fallbacks ok (C_GamePad, GamePadEnable, fail-open)")

-- ---------------------------------------------------------------------
-- settings menu
-- ---------------------------------------------------------------------
gamepadEnabled = true
local function click(name) local b = _G[name]; assert(b, "no " .. name); b.scripts.OnClick(b) end

-- /pp opens it; with the Gamepad UI off the panels still show, at full brightness
styleCVar = "0"; cvar()
assert(not shown("PPLeftPanel"), "panels hidden with Gamepad UI off before the menu opens")
pp("")
assert(M.shown == true, "/pp should open the menu")
assert(shown("PPLeftPanel") and shown("PPRightPanel"), "panels should show while the menu is open")
assert(_G.PPLeftPanel.alpha == 1 and _G.PPRightPanel.alpha == 1, "panels should be full brightness while the menu is open")

-- Change buttons explain themselves on hover
local tip = { lines = {} }
GameTooltip = {
  SetOwner = function() tip.lines = {} end,
  SetText = function(_, t) tip.lines[#tip.lines + 1] = t end,
  AddLine = function(_, t) tip.lines[#tip.lines + 1] = t end,
  Show = function() tip.shown = true end,
  Hide = function() tip.shown = false end,
}
for _, s in ipairs({ { "L", "left" }, { "R", "right" } }) do
  local b = _G["PaddlePagesMenuChange" .. s[1]]
  b.scripts.OnEnter(b)
  local body = table.concat(tip.lines, " | ")
  assert(tip.shown and body:find("press the key you want to bind to the " .. s[2] .. " paddle", 1, true),
    "Change " .. s[2] .. " tooltip wrong: " .. body)
  b.scripts.OnLeave(b)
  assert(not tip.shown, "tooltip should hide on leave")
end
table.insert(out, "menu: Change tooltips name the paddle")

-- slots show the tooltip of what is on them
do
  local slot = _G["PPLeft1"]
  local savedData = slot.data
  local owner, shows
  GameTooltip.SetOwner = function(_, f) owner, shows = f, nil end
  GameTooltip.IsOwned = function(_, f) return owner == f end
  GameTooltip.Hide = function() owner, shows, tip.shown = nil, nil, false end
  GameTooltip.SetText = function(_, t) shows = "text:" .. t end
  GameTooltip.SetSpellByID = function(_, id) shows = "spell:" .. id end
  GameTooltip.SetItemByID = function(_, id) shows = "item:" .. id end
  local function enter(d)
    slot.data = d
    for _, f in ipairs(slot.hooks.OnEnter) do f(slot) end
    return shows
  end
  local function leave() for _, f in ipairs(slot.hooks.OnLeave) do f(slot) end end
  local function check(d, want)
    local got = enter(d)
    assert(got == want and owner == slot and tip.shown, "slot tooltip: expected " .. want .. ", got " .. tostring(got))
    leave()
    assert(not tip.shown and owner == nil, "slot tooltip should hide on leave")
  end
  for _, combat in ipairs({ false, true }) do
    inCombat = combat
    check({ t = "spell", id = 133 }, "spell:133")
    check({ t = "item", id = 6948 }, "item:6948")
    GetMacroSpell = nil
    check({ t = "macro", name = "Pull" }, "text:Pull")
    GetMacroSpell = function(n) return n == "Pull" and 585 or nil end
    check({ t = "macro", name = "Pull" }, "spell:585")
    check({ t = "macro", name = "Dance" }, "text:Dance")
  end
  inCombat = false
  assert(enter(nil) == nil and not tip.shown, "an empty slot has no tooltip")
  -- taking the spell off while hovering closes the tooltip on the game's next refresh
  enter({ t = "spell", id = 133 })
  slot.data = nil
  slot:UpdateTooltip()
  assert(not tip.shown, "tooltip should close when the slot becomes empty")
  -- leaving a slot must not close a tooltip that belongs to something else
  owner, tip.shown = M, true
  leave()
  assert(tip.shown, "leaving a slot closed another frame's tooltip")
  tip.shown, owner = false, nil
  GameTooltip_SetDefaultAnchor = function(t, f) t:SetOwner(f, "ANCHOR_NONE") end
  check({ t = "spell", id = 133 }, "spell:133")
  GetMacroSpell, GameTooltip_SetDefaultAnchor = nil, nil
  slot.data = savedData
  table.insert(out, "slots: tooltips for spells, items and macros, none on empty slots")
end

-- Change button -> press a key -> saved and bound
click("PaddlePagesMenuChangeL")
local cap
for _, f in ipairs(frames) do if f.scripts.OnKeyDown then cap = f end end
assert(cap and cap.shown == true, "Change should start key capture")
cap.scripts.OnKeyDown(cap, "F13")
assert(PaddlePagesDB.keys.L == "F13" and cap.shown == false, "captured key should be saved")
click("PaddlePagesMenuChangeR")
cap.scripts.OnKeyDown(cap, "ESCAPE")
assert(PaddlePagesDB.keys.R == "F16", "Esc must cancel without changing the key")
table.insert(out, "menu: Change sets a key, Esc cancels")

-- Lock spell slots blocks dropping on and shift-dragging off
assert(btn.attrs.spell == 133)
click("PaddlePagesMenuLock")
assert(PaddlePagesDB.lock == true, "lock box should turn the lock on")
GetCursorInfo = function() return "spell", 5, "spell", 999 end
btn.scripts.OnReceiveDrag(btn)
assert(btn.attrs.spell == 133, "a locked slot must not accept a drop")
IsShiftKeyDown = function() return true end
btn.scripts.OnDragStart(btn)
assert(btn.attrs.spell == 133, "a locked slot must not be pulled off")
click("PaddlePagesMenuLock")
assert(PaddlePagesDB.lock == false, "lock box should turn the lock off")
btn.scripts.OnDragStart(btn)
assert(btn.data == nil, "unlocked shift-drag should take the action off")
assert(btn.glyph:IsShown(), "an empty slot should show its arrow or letter")
IsShiftKeyDown = function() return false end
GetCursorInfo = function() return "spell", 5, "spell", 133 end
btn.scripts.OnReceiveDrag(btn)
assert(btn.attrs.spell == 133)
assert(not btn.glyph:IsShown(), "a filled slot must hide its arrow or letter")
table.insert(out, "menu: Lock spell slots blocks drop and shift-drag")

-- Tint and count: checked on a timer, in combat too
do
  local tick
  for _, f in ipairs(frames) do if f.scripts.OnUpdate and not tick then tick = f end end
  assert(tick, "no OnUpdate timer for tint and count")
  local usable, noPower, inRange, charges = true, false, nil, nil
  local counts, uses, stack = 5, 5, 20
  local SECRET = {}
  issecretvalue = function(v) return v == SECRET end
  C_Spell = {
    IsSpellUsable = function() return usable, noPower end,
    IsSpellInRange = function(_, unit) assert(unit == "target"); return inRange end,
    GetSpellCharges = function() return charges end,
  }
  C_Item = {
    GetItemCount = function(_, _, withUses) return withUses and uses or counts end,
    GetItemInfo = function() return nil, nil, nil, nil, nil, nil, nil, stack end,
  }
  btn.count.SetText = function(self, t) self.text = t end
  btn.icon.SetVertexColor = function(self, r, g, b) self.color = r .. "/" .. g .. "/" .. b end
  local function check(state, count, why)
    tick.scripts.OnUpdate(tick, 0.1)
    tick.scripts.OnUpdate(tick, 0.15)
    assert(btn.state == state and btn.count.text == count,
      why .. ": got " .. tostring(btn.state) .. " / " .. tostring(btn.count.text))
  end
  inCombat = true
  check("ok", "", "usable spell, no target")
  usable = false
  check("unusable", "", "unusable spell")
  assert(btn.icon.color == "0.4/0.4/0.4", "unusable should be gray")
  noPower = true
  check("power", "", "not enough mana")
  inRange = false
  check("range", "", "out of range wins over mana")
  usable, noPower, inRange = true, false, true
  charges = { currentCharges = 2, maxCharges = 3 }
  check("ok", 2, "back in range, with charges")
  assert(btn.icon.color == "1/1/1", "usable should be back to full color")
  charges = { currentCharges = 1, maxCharges = 1 }
  check("ok", "", "single-charge spell shows no number")
  usable, inRange, charges = SECRET, SECRET, { currentCharges = SECRET, maxCharges = SECRET }
  check("ok", SECRET, "secret values are shown, never compared")
  local saved = btn.data
  btn.data = { t = "item", id = 1 }
  check("ok", 5, "item stack count")
  counts, uses = 0, 0
  check("unusable", 0, "none left")
  counts, uses, stack = 1, 3, 1
  check("ok", 3, "item with charges")
  uses = 1
  check("ok", "", "single unstackable item shows no number")
  btn.data = saved
  inCombat = false
  issecretvalue, C_Spell, C_Item = nil, nil, nil
  table.insert(out, "slots: range, mana, unusable, item counts and charges update on the timer in combat")
end

-- Move / Reset buttons
click("PaddlePagesMenuMove")
click("PaddlePagesMenuMove")
click("PaddlePagesMenuReset")

-- Advanced: steppers and the Gamepad UI check
click("PaddlePagesMenuAdvanced")
local s0 = PaddlePagesDB.scale
click("PaddlePagesMenuScaleMinus")
assert(math.abs(PaddlePagesDB.scale - (s0 - 0.1)) < 1e-9, "scale minus, got " .. tostring(PaddlePagesDB.scale))
click("PaddlePagesMenuScalePlus")
click("PaddlePagesMenuScalePlus")
assert(PaddlePagesDB.scale == 2, "scale stays clamped at 2, got " .. tostring(PaddlePagesDB.scale))
PaddlePagesDB.idle = 0.3
click("PaddlePagesMenuIdlePlus")
assert(PaddlePagesDB.idle == 0.35, "idle plus should give 0.35, got " .. tostring(PaddlePagesDB.idle))
click("PaddlePagesMenuAuto")
assert(PaddlePagesDB.auto == false, "unticking should turn gating off")
click("PaddlePagesMenuAuto")
assert(PaddlePagesDB.auto == true, "ticking should turn gating back on")
table.insert(out, "menu: move, reset, scale, opacity, gating controls work")

-- closing: panels go back to hidden (Gamepad UI still off) and resting opacity
click("PaddlePagesMenuClose")
assert(M.shown == false and not shown("PPLeftPanel"), "closing the menu should re-apply gating")
assert(_G.PPLeftPanel.alpha == 0.35, "closing should go back to resting opacity")
pp("")
pp("")
assert(M.shown == false, "/pp twice toggles the menu closed")
table.insert(out, "menu: close restores gating and resting opacity, /pp toggles")

-- cooldowns: one that is waiting to start (Shadowform, stealth) must not draw a swirl
do
  local btn = _G.PPLeft5
  local savedData, savedCd, savedOld, savedItem = btn.data, btn.cd, GetSpellCooldown, GetItemCooldown
  local last
  btn.cd = { SetCooldown = function(_, s, d) last = s .. "/" .. d end, Clear = function() last = "clear" end }
  local function check(want, what)
    last = nil
    ev.scripts.OnEvent(ev, "SPELL_UPDATE_COOLDOWN")
    assert(last == want, what .. ": expected " .. want .. ", got " .. tostring(last))
  end
  btn.data = { t = "spell", id = 15473 }
  local info
  C_Spell = { GetSpellCooldown = function() return info end }
  info = { startTime = 100, duration = 1.5, isEnabled = false }
  check("clear", "waiting cooldown")
  info = { startTime = 100, duration = 1.5, isEnabled = false, isActive = false }
  check("clear", "inactive cooldown")
  info = { startTime = 100, duration = 8, isEnabled = true, isActive = true }
  check("100/8", "running cooldown")
  info = { startTime = 100, duration = 8, isEnabled = true }
  check("100/8", "running cooldown without isActive")
  C_Spell = nil
  GetSpellCooldown = function() return 100, 1.5, 0 end
  check("clear", "waiting cooldown, old API")
  GetSpellCooldown = function() return 100, 8, 1 end
  check("100/8", "running cooldown, old API")
  btn.data = { t = "item", id = 1 }
  GetItemCooldown = function() return 100, 60, 0 end
  check("clear", "potion waiting for combat to end")
  GetItemCooldown = function() return 100, 60, 1 end
  check("100/60", "running item cooldown")
  btn.data, btn.cd, GetSpellCooldown, GetItemCooldown = savedData, savedCd, savedOld, savedItem
  table.insert(out, "cooldowns: running ones draw a swirl, waiting ones do not")
end

-- a form's icon follows the game: its action bar first, then the stance list
do
  local btn = _G.PPLeft5
  local savedData, savedIcon = btn.data, btn.icon
  local shown
  btn.icon = setmetatable({ SetTexture = function(_, t) shown = t end }, { __index = savedIcon })
  btn.data = { t = "spell", id = 15473 }
  local function check(want, what)
    shown = nil
    ev.scripts.OnEvent(ev, "SPELL_UPDATE_USABLE")
    assert(shown == want, what .. ": expected icon " .. want .. ", got " .. tostring(shown))
  end
  check(1234, "no stance or bar info")
  local active = false
  GetNumShapeshiftForms = function() return 2 end
  GetShapeshiftFormInfo = function(i)
    if i == 1 then return 50, true, true, 99 end
    return 77, active, true, 15473
  end
  check(1234, "form off")
  active = true
  check(77, "form on, from the stance list")
  local onBar = 88
  C_ActionBar = { FindSpellActionButtons = function(id) return id == 15473 and { 30 } or nil end }
  GetActionTexture = function(slot) return slot == 30 and onBar or nil end
  check(88, "form on, from the action bar")
  onBar = 1234
  check(1234, "form off again, from the action bar")
  GetActionTexture = function() error("restricted") end
  active = false
  check(1234, "an error keeps the normal icon")
  C_ActionBar, GetActionTexture, GetNumShapeshiftForms, GetShapeshiftFormInfo = nil, nil, nil, nil
  btn.data, btn.icon = savedData, savedIcon
  table.insert(out, "icons: a form shows its active icon and goes back")
end

-- a second press on a form leaves it; other spells keep their ID (rank)
do
  local btn = _G.PPLeft1
  local savedData, savedAttr = btn.data, btn.attrs.spell
  GetSpellInfo = function(id) return id == 15473 and "Shadowform" or "Other" end
  btn.data = { t = "spell", id = 15473 }
  btn.attrs.spell = 15473
  inCombat = true
  GetNumShapeshiftForms = function() return 1 end
  GetShapeshiftFormInfo = function() return 77, false, true, 15473 end
  ev.scripts.OnEvent(ev, "UPDATE_SHAPESHIFT_FORMS")
  assert(btn.attrs.spell == 15473, "attributes must not change in combat")
  inCombat = false
  ev.scripts.OnEvent(ev, "PLAYER_REGEN_ENABLED")
  local want = "/cancelform [form:1]\n/cancelaura [form:1] Shadowform\n/cast [noform:1] Shadowform"
  assert(btn.attrs.type == "macro" and btn.attrs.macrotext == want, "form press, got " .. tostring(btn.attrs.macrotext))
  assert(btn.attrs.spell == nil and btn.attrs.macro == nil, "a form slot must not keep a spell or macro name")
  pp("diag")
  assert(out[#out]:find("form slot, spell=15473", 1, true), "diag should list form slots, got " .. out[#out])
  -- the client has no stance list entry for Shadowform
  GetNumShapeshiftForms = function() return 0 end
  GetShapeshiftFormInfo = function() end
  btn.attrs.type, btn.attrs.macrotext, btn.attrs.spell = "spell", nil, 15473
  ev.scripts.OnEvent(ev, "SPELLS_CHANGED")
  assert(btn.attrs.type == "macro" and btn.attrs.macrotext == want, "Shadowform must work without a stance list entry")
  btn.data = { t = "spell", id = 8406 }
  ev.scripts.OnEvent(ev, "UPDATE_SHAPESHIFT_FORMS")
  assert(btn.attrs.type == "spell" and btn.attrs.spell == 8406, "other spells should be cast by ID, got " .. tostring(btn.attrs.spell))
  assert(btn.attrs.macrotext == nil, "a normal spell must not keep the form macro")
  GetNumShapeshiftForms, GetShapeshiftFormInfo, GetSpellInfo = nil, nil, nil
  btn.data, btn.attrs.spell = savedData, savedAttr
  table.insert(out, "forms: a second press leaves the form, everything else casts by ID")
end

pp("left F15")
styleCVar = "1"; cvar()
pp("diag")
return table.concat(out, "\n")
'''

def check_files():
    """Release hygiene: one version in the .toc, the .lua header and the README."""
    import re
    folder = ADDON.parent
    toc = (folder / "PaddlePages.toc").read_text(encoding="utf-8")
    lua_head = ADDON.read_text(encoding="utf-8").splitlines()[0]
    readme_head = (folder / "README.txt").read_text(encoding="utf-8").splitlines()[0]
    v = re.search(r"^## Version: (\S+)", toc, re.M).group(1)
    assert lua_head == f"-- Paddle Pages v{v}", f"PaddlePages.lua header says {lua_head!r}, .toc says {v}"
    assert readme_head == f"PADDLE PAGES v{v}", f"README.txt says {readme_head!r}, .toc says {v}"
    # The license ships twice: the repo root (for GitHub) and inside the addon folder (for the zip).
    lic = (folder / "LICENSE").read_text(encoding="utf-8")
    root_lic = (folder.parent / "LICENSE").read_text(encoding="utf-8")
    assert lic == root_lic, "LICENSE in the repo root and in PaddlePages/ differ"
    author = re.search(r"^## Author: (.+)$", toc, re.M).group(1).strip()
    assert f"Copyright (c) 2026 {author}\n" in lic, f"LICENSE copyright line does not name the .toc author {author!r}"
    # A texture the client can't find is drawn as a solid green box.
    for name in ("icon", "slot-square", "slot-round", "arrow"):
        assert (folder / "media" / f"{name}.tga").is_file(), f"media/{name}.tga is missing"
    return f"files: version {v} matches in .toc, .lua and README; LICENSE matches author {author}"


try:
    print(lua.execute(HARNESS))
    print(check_files())
    print("\nSMOKE TEST PASSED")
except Exception as e:
    print("SMOKE TEST FAILED:", e)
    sys.exit(1)
