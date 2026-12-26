-- Paddle Pages v0.5.4
-- Hold a back paddle -> that paddle's own page of 8 slots (D-pad + face buttons).
-- Styled after the native crossbar: square D-pad slots, round face slots, small tag.
-- v0.3: panels and paddle keys are only active while Forever's Gamepad UI is on.
-- v0.5: settings menu (/pp, or the AddOns list in the game options).
--
-- How it works:
--   1. Each paddle is mapped (in your controller software) to a keyboard key.
--   2. That key is bound to a hidden secure "trigger" button.
--   3. The trigger's secure snippet swaps override bindings on press/release:
--      press   -> D-pad + face buttons now click this page's 8 buttons
--      release -> override bindings cleared, native crossbar is back
--   Secure code is what lets the swap happen in combat.
--   4. Gamepad mode off -> panels hidden and the paddle keys are released, so
--      [ and ] behave normally on keyboard and mouse.
--   5. Spells are saved per character AND per spec. Switch spec and the pages swap
--      to that spec's layout (out of combat); every character keeps its own.

local ADDON_NAME = ...

local PAD_KEYS = { "PADDUP", "PADDRIGHT", "PADDDOWN", "PADDLEFT", "PAD4", "PAD2", "PAD1", "PAD3" }
-- Bind every modifier combo so the paddle page wins even if LT/RT are also held.
local MODS = { "", "ALT-", "CTRL-", "SHIFT-", "ALT-CTRL-", "ALT-SHIFT-", "CTRL-SHIFT-", "ALT-CTRL-SHIFT-" }
local DIRS = { { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } } -- up, right, down, left

-- Look and layout (tweak here)
local TAGS = { L = "LP", R = "RP" }               -- small label between the two diamonds
-- Flattened diamonds, like the native crossbar: x = diamond center inside the panel,
-- size = slot size, dx/dy = distance from the center to the side and top/bottom slots.
local DPAD = { x = -57, size = 31, dx = 35, dy = 18 }
local FACE = { x = 57, size = 29, dx = 30, dy = 18 }
local TAG_Y = -35                                 -- LP / RP tag, below the diamond centers
local PANEL_W, PANEL_H = 216, 88
local RING_OFF = { 0.07, 0.06, 0.05 }             -- slot outline at rest
local RIM_OFF = { 0.50, 0.46, 0.40 }              -- thin line inside the outline at rest
local RING_ON = { 0.35, 0.65, 1.0 }               -- both, while the paddle is held
local GLYPH = { 0.08, 0.07, 0.06 }                -- arrow / letter on an empty slot
local LETTERS = { "Y", "B", "A", "X" }            -- face buttons: up, right, down, left
local MEDIA = "Interface\\AddOns\\PaddlePages\\media\\"
-- Icon tints, same meaning as on the native bars.
local TINT = {
	ok = { 1, 1, 1 },
	range = { 0.64, 0.15, 0.15 },                 -- target out of range
	power = { 0.5, 0.5, 1 },                      -- not enough mana, rage, energy, ...
	unusable = { 0.4, 0.4, 0.4 },
}
local CHECK_EVERY = 0.2                           -- seconds between tint and count checks
local SHAPE_SQUARE, SHAPE_ROUND, ARROW = MEDIA .. "slot-square", MEDIA .. "slot-round", MEDIA .. "arrow"
local DEFAULT_Y = 120                             -- panel height above the bottom edge

local SIDES = {
	L = { prefix = "PPLeft", trigger = "PaddlePagesLeftTrigger", x = -250 },
	R = { prefix = "PPRight", trigger = "PaddlePagesRightTrigger", x = 250 },
}
local ORDER = { "L", "R" }

local DB
local pages = {}
local header = CreateFrame("Frame") -- owns the paddle-key -> trigger bindings
local dirty = false
local debug = false
local moving = false
local menu            -- settings window, built on login
local menuOpen = false -- while it is open the panels show at full brightness

local function say(...) print("|cff66ccffPaddlePages|r", ...) end

local function UpdateMenu()
	if menu and menu:IsShown() then menu.Refresh() end
end

---------------------------------------------------------------------------
-- Client-compat helpers (retail namespaces first, old globals as fallback)
---------------------------------------------------------------------------
local function SpellTexture(id)
	if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
	return GetSpellTexture(id)
end

-- Forms the client leaves out of its stance list, with the number [form:N] knows them by.
local UNLISTED_FORMS = { [15473] = 1 } -- Shadowform

-- The number of a form or stance, or nil if the spell is not one.
local function FormIndex(id)
	for i = 1, (GetNumShapeshiftForms and GetNumShapeshiftForms() or 0) do
		if select(4, GetShapeshiftFormInfo(i)) == id then return i end
	end
	return UNLISTED_FORMS[id]
end

local function SpellName(id)
	local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
	return info and info.name or (GetSpellInfo and GetSpellInfo(id)) or nil
end

-- Casting a form that is already on fails with "not ready", so a second press has to leave
-- the form instead. The conditions are checked by the game, so this works in combat too.
local FORM_MACRO = "/cancelform [form:%d]\n/cancelaura [form:%d] %s\n/cast [noform:%d] %s"

local function SetSpell(btn, id)
	local form = FormIndex(id)
	local name = form and SpellName(id)
	if name then
		btn:SetAttribute("type", "macro")
		btn:SetAttribute("macrotext", FORM_MACRO:format(form, form, name, form, name))
		btn:SetAttribute("spell", nil)
	else
		btn:SetAttribute("type", "spell")
		btn:SetAttribute("spell", id)
		btn:SetAttribute("macrotext", nil)
	end
end

-- A form or stance has a second icon while it is on. The action bar knows it for spells
-- placed there; the stance list covers the rest.
local function ActiveSpellIcon(id)
	local bar = C_ActionBar
	local getTexture = (bar and bar.GetActionTexture) or GetActionTexture
	local slots = getTexture and bar and bar.FindSpellActionButtons and bar.FindSpellActionButtons(id)
	if slots and slots[1] then return getTexture(slots[1]) end
	local form = FormIndex(id)
	if form then
		local icon, active = GetShapeshiftFormInfo(form)
		return active and icon or nil
	end
end

local function ItemIcon(id)
	if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
	return GetItemIcon(id)
end

local function DataIcon(d)
	if not d then return nil end
	if d.t == "spell" then
		local ok, icon = pcall(ActiveSpellIcon, d.id)
		return ok and icon or SpellTexture(d.id)
	end
	if d.t == "item" then return ItemIcon(d.id) end
	if d.t == "macro" then
		local _, icon = GetMacroInfo(d.name)
		return icon
	end
end

local function PickupData(d)
	if d.t == "spell" then
		if C_Spell and C_Spell.PickupSpell then C_Spell.PickupSpell(d.id) else PickupSpell(d.id) end
	elseif d.t == "item" then
		local f = (C_Item and C_Item.PickupItem) or PickupItem
		f(d.id)
	elseif d.t == "macro" then
		local i = GetMacroIndexByName(d.name)
		if i and i > 0 then PickupMacro(i) end
	end
end

---------------------------------------------------------------------------
-- Saved data: one layout per character AND per spec
--   DB.chars["Name-Realm"].specs["spec<id>"] = { L = {slot -> action}, R = {...} }
---------------------------------------------------------------------------
local worldReady = false -- spec info isn't trusted until the player has entered the world

local function CharKey()
	return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- Which spec is active? Returns a stable key plus a short note for /pp diag.
-- nil key = not known yet (before the world is entered); nothing is saved or migrated then.
-- Order: spec API (retail style) -> talent group (older style) -> one layout per character.
local function SpecKey()
	local getSpec = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
	if getSpec then
		local ok, idx = pcall(getSpec)
		if not ok then idx = nil end
		if idx == 0 then idx = nil end
		if idx then
			local getInfo = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) or GetSpecializationInfo
			if getInfo then
				local ok2, id = pcall(getInfo, idx)
				if ok2 and type(id) == "number" then return "spec" .. id, "spec index " .. idx .. ", id " .. id end
			end
			return "spec#" .. idx, "spec index " .. idx .. " (no id available)"
		end
		if worldReady then return "none", "no spec chosen" end
		return nil, "waiting for world"
	end
	local getGroup = GetActiveTalentGroup or GetActiveSpecGroup
		or (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup)
	if getGroup then
		local ok, g = pcall(getGroup)
		if ok and type(g) == "number" then return "group" .. g, "talent group " .. g end
	end
	return "all", "no spec API: one layout per character"
end

-- The layout for this character + spec, created on first use.
-- A layout saved by v0.3 and earlier (L/R directly on the character) becomes the layout of
-- whichever spec is active the first time this character loads.
local function Profile()
	local ck, sk = CharKey(), SpecKey()
	if not sk then return { L = {}, R = {} }, ck, nil end -- throwaway, never saved
	local c = DB.chars[ck]
	if not c then c = {}; DB.chars[ck] = c end
	c.specs = c.specs or {}
	if c.L or c.R then
		if not c.specs[sk] then c.specs[sk] = { L = c.L or {}, R = c.R or {} } end
		c.L, c.R = nil, nil
	end
	local p = c.specs[sk]
	if not p then p = {}; c.specs[sk] = p end
	p.L = p.L or {}
	p.R = p.R or {}
	return p, ck, sk
end

---------------------------------------------------------------------------
-- Button state: attributes (what the secure click does) + visuals
---------------------------------------------------------------------------
local function Apply(btn)
	-- Attributes can only change out of combat; caller checks.
	btn:SetAttribute("type", nil)
	btn:SetAttribute("spell", nil)
	btn:SetAttribute("item", nil)
	btn:SetAttribute("macro", nil)
	btn:SetAttribute("macrotext", nil)
	local d = btn.data
	if d then
		if d.t == "spell" then
			SetSpell(btn, d.id)
		elseif d.t == "item" then
			btn:SetAttribute("type", "item")
			btn:SetAttribute("item", "item:" .. d.id)
		elseif d.t == "macro" then
			btn:SetAttribute("type", "macro")
			btn:SetAttribute("macro", d.name)
		end
	end
	btn.icon:SetTexture(DataIcon(d))
	btn.icon:SetShown(d ~= nil)
	btn.glyph:SetShown(d == nil)
	btn.state = nil -- new action: tint it again
end

-- Some combat values are "secret" on newer clients: they can be displayed but not compared.
local function IsSecret(v)
	return issecretvalue ~= nil and issecretvalue(v)
end

local function ItemCount(id, withCharges)
	local f = (C_Item and C_Item.GetItemCount) or GetItemCount
	return f(id, false, withCharges)
end

local function SlotState(d)
	if d.t == "spell" then
		if C_Spell and C_Spell.IsSpellInRange then
			local inRange = C_Spell.IsSpellInRange(d.id, "target") -- nil = no target or no range
			if not IsSecret(inRange) and inRange == false then return "range" end
		end
		local usable, noPower = ((C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell)(d.id)
		if IsSecret(usable) or IsSecret(noPower) or usable then return "ok" end
		return noPower and "power" or "unusable"
	elseif d.t == "item" and ItemCount(d.id) == 0 then
		return "unusable"
	end
	return "ok"
end

-- The number in the corner: spell charges, a stackable item's count, or an item's own charges.
-- A charge count can be secret, so it goes straight to SetText.
local function SlotCount(d)
	if d.t == "spell" then
		local c = C_Spell and C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(d.id)
		if c and (IsSecret(c.maxCharges) or c.maxCharges > 1) then return c.currentCharges end
	elseif d.t == "item" then
		local count, uses = ItemCount(d.id), ItemCount(d.id, true)
		if uses ~= count then return uses end
		local stack = select(8, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(d.id))
		if stack and stack > 1 then return count end -- nil until the client has loaded the item
	end
	return ""
end

-- Tint, count and a spell's icon. Checked on a timer as well as on events, because range has
-- no event here and the usable event does not cover every change.
local function UpdateState(btn)
	local d = btn.data
	if not d then
		btn.state = nil
		btn.count:SetText("")
		return
	end
	if d.t == "spell" then btn.icon:SetTexture(DataIcon(d)) end
	local ok, state = pcall(SlotState, d)
	if ok and state ~= btn.state then
		btn.state = state
		local c = TINT[state]
		btn.icon:SetVertexColor(c[1], c[2], c[3])
		if debug then say(btn.side .. btn.index, d.t, d.id or d.name, state) end
	end
	local ok2, count = pcall(SlotCount, d)
	if ok2 then btn.count:SetText(count) end
end

local function Refresh(btn)
	UpdateState(btn)
	local d = btn.data
	if not d then
		btn.cd:Clear()
		return
	end
	-- pcall: cooldown values may be restricted in combat on newer clients.
	pcall(function()
		local s, du, active
		if d.t == "spell" then
			if C_Spell and C_Spell.GetSpellCooldown then
				local i = C_Spell.GetSpellCooldown(d.id)
				if i then
					s, du, active = i.startTime, i.duration, i.isActive
					if not IsSecret(active) and active == nil then active = i.isEnabled end
				end
			else
				s, du, active = GetSpellCooldown(d.id)
			end
		elseif d.t == "item" then
			local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
			s, du, active = f(d.id)
		end
		-- Not running, or waiting to start (a form, stealth, a potion used in combat): no swirl.
		if not IsSecret(active) and (active == false or active == 0) then
			btn.cd:Clear()
		elseif s then
			btn.cd:SetCooldown(s, du)
		end
	end)
end

local function SetData(btn, d)
	btn.data = d
	Profile()[btn.side][btn.index] = d
	Apply(btn)
	Refresh(btn)
end

local function Receive(btn)
	if InCombatLockdown() or DB.lock then return end
	local kind, a, _, c = GetCursorInfo()
	local new
	if kind == "spell" then
		new = { t = "spell", id = c or a }
	elseif kind == "item" then
		new = { t = "item", id = a }
	elseif kind == "macro" then
		new = { t = "macro", name = (GetMacroInfo(a)) }
	end
	if not new then return end
	local old = btn.data
	ClearCursor()
	SetData(btn, new)
	if old then PickupData(old) end -- swap: old action goes onto the cursor
end

local function PickUp(btn)
	if InCombatLockdown() or DB.lock or not btn.data then return end
	PickupData(btn.data)
	SetData(btn, nil)
end

-- Load the active character + spec layout onto the buttons. Cheap to call often: it does
-- nothing unless the character or spec changed. In combat it waits (attributes are locked).
local loadedKey
local function LoadAll()
	if InCombatLockdown() then dirty = true return end
	local p, ck, sk = Profile()
	local key = sk and (ck .. "/" .. sk) or nil
	if key and key == loadedKey then
		-- The stance list can arrive or change after the layout was loaded.
		for _, side in ipairs(ORDER) do
			for _, btn in ipairs(pages[side].buttons) do
				local d = btn.data
				if d and d.t == "spell" then SetSpell(btn, d.id) end
			end
		end
		return
	end
	for _, side in ipairs(ORDER) do
		for i, btn in ipairs(pages[side].buttons) do
			btn.data = p[side][i]
			Apply(btn)
			Refresh(btn)
		end
	end
	loadedKey = key
	if debug then say("loaded layout", key or "(spec not known yet)") end
end

local function RefreshAll()
	for _, side in ipairs(ORDER) do
		for _, btn in ipairs(pages[side].buttons) do Refresh(btn) end
	end
end

---------------------------------------------------------------------------
-- Secure snippet: runs on paddle press/release, even in combat.
---------------------------------------------------------------------------
local function BuildSnippet(prefix)
	local t = { "if down then" }
	for i, key in ipairs(PAD_KEYS) do
		for _, mod in ipairs(MODS) do
			t[#t + 1] = ('self:SetBindingClick(true, "%s%s", "%s%d", "LeftButton")'):format(mod, key, prefix, i)
		end
	end
	t[#t + 1] = 'self:SetAttribute("held", 1)'
	t[#t + 1] = "else"
	t[#t + 1] = "self:ClearBindings()"
	t[#t + 1] = 'self:SetAttribute("held", 0)'
	t[#t + 1] = "end"
	return table.concat(t, "\n")
end

---------------------------------------------------------------------------
-- UI: a panel per paddle. D-pad = square slots (left), face = round slots
-- (right), small tag in the gap, like the native crossbar layers.
---------------------------------------------------------------------------
local function SavePos(side)
	local p, _, rp, x, y = pages[side].panel:GetPoint()
	DB.pos[side] = { p, rp, x, y }
end

local function Place(side)
	local panel = pages[side].panel
	panel:ClearAllPoints()
	local pos = DB.pos[side]
	if pos then
		panel:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	else
		panel:SetPoint("BOTTOM", UIParent, "BOTTOM", SIDES[side].x, DEFAULT_Y)
	end
end

-- Resting = dim; held = full opacity, blue outlines, bright tag.
-- Only colors and alpha change, because protected buttons can't be resized in combat.
-- While the settings menu is open the panels stay at full opacity so spells are easy to drop on.
local function SetHeld(page, held)
	page.panel:SetAlpha((held or menuOpen) and 1 or DB.idle)
	local ring, rim = held and RING_ON or RING_OFF, held and RING_ON or RIM_OFF
	for _, b in ipairs(page.buttons) do
		b.ring:SetVertexColor(ring[1], ring[2], ring[3], 1)
		b.rim:SetVertexColor(rim[1], rim[2], rim[3], 1)
	end
	if held then page.tag.txt:SetTextColor(1, 1, 1) else page.tag.txt:SetTextColor(0.75, 0.75, 0.75) end
end

local function RefreshAlpha()
	for _, side in ipairs(ORDER) do
		local page = pages[side]
		if page then SetHeld(page, page.trigger:GetAttribute("held") == 1) end
	end
end

-- Native-style slot: dark outline, thin lighter rim, brown face, and an arrow or letter while empty.
local function StyleSlot(b, round, index)
	local shape = round and SHAPE_ROUND or SHAPE_SQUARE
	local function Layer(sub, inset)
		local t = b:CreateTexture(nil, "BACKGROUND", nil, sub)
		t:SetPoint("TOPLEFT", inset, -inset)
		t:SetPoint("BOTTOMRIGHT", -inset, inset)
		t:SetTexture(shape)
		return t
	end
	b.ring = Layer(-3, 0)
	b.rim = Layer(-2, 1)
	b.bg = Layer(-1, 2)
	b.bg:SetVertexColor(0.24, 0.22, 0.20, 1)

	if round then
		b.glyph = b:CreateFontString(nil, "BORDER", "GameFontNormalLarge")
		b.glyph:SetPoint("CENTER")
		b.glyph:SetText(LETTERS[index - 4])
		b.glyph:SetTextColor(GLYPH[1], GLYPH[2], GLYPH[3])
		b.glyph:SetShadowColor(0, 0, 0, 0)
	else
		b.glyph = b:CreateTexture(nil, "BORDER")
		b.glyph:SetPoint("CENTER")
		b.glyph:SetSize(16, 16)
		b.glyph:SetTexture(ARROW)
		b.glyph:SetVertexColor(GLYPH[1], GLYPH[2], GLYPH[3])
		b.glyph:SetRotation(-(index - 1) * math.pi / 2) -- up, right, down, left
	end

	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 2, -2)
	b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cd:SetAllPoints(b.icon)
	-- The count sits in its own frame so the cooldown swirl does not cover it.
	local top = CreateFrame("Frame", nil, b)
	top:SetAllPoints()
	top:SetFrameLevel(b.cd:GetFrameLevel() + 1)
	b.count = top:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	b.count:SetPoint("BOTTOMRIGHT", round and -4 or -3, 3)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	-- Clip the icon, highlight and cooldown to the slot shape. Optional: skipped if unsupported.
	pcall(function()
		local m = b:CreateMaskTexture()
		m:SetTexture(shape, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		m:SetAllPoints(b.icon)
		b.icon:AddMaskTexture(m)
		local h = b:GetHighlightTexture()
		if h then h:AddMaskTexture(m) end
		b.cd:SetSwipeTexture(shape)
		b.cd:SetSwipeColor(0, 0, 0, 0.7)
		if round then b.cd:SetUseCircularEdge(true) end
	end)
end

local function HideTooltip(btn)
	if GameTooltip:IsOwned(btn) then GameTooltip:Hide() end
end

-- Same tooltip and position as the game's own action buttons. Empty slots have none.
local function ShowTooltip(btn)
	local d = btn.data
	if not d then HideTooltip(btn) return end
	if GameTooltip_SetDefaultAnchor then
		GameTooltip_SetDefaultAnchor(GameTooltip, btn)
	else
		GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
	end
	local spell = d.t == "spell" and d.id or d.t == "macro" and GetMacroSpell and GetMacroSpell(d.name)
	if spell then
		GameTooltip:SetSpellByID(spell)
	elseif d.t == "item" then
		GameTooltip:SetItemByID(d.id)
	else
		GameTooltip:SetText(d.name, 1, 1, 1)
	end
	GameTooltip:Show()
end

local function Build()
	for _, side in ipairs(ORDER) do
		local cfg = SIDES[side]
		local page = { buttons = {} }
		pages[side] = page

		local panel = CreateFrame("Frame", cfg.prefix .. "Panel", UIParent)
		panel:SetSize(PANEL_W, PANEL_H)
		panel:SetMovable(true)
		panel:SetClampedToScreen(true)
		page.panel = panel
		Place(side)
		panel:SetScale(DB.scale)

		for i = 1, 8 do
			local b = CreateFrame("Button", cfg.prefix .. i, panel, "SecureActionButtonTemplate")
			b.side, b.index = side, i
			local g = (i <= 4) and DPAD or FACE
			b:SetSize(g.size, g.size)
			local d = DIRS[(i - 1) % 4 + 1]
			b:SetPoint("CENTER", panel, "CENTER", g.x + d[1] * g.dx, d[2] * g.dy)
			StyleSlot(b, i > 4, i)

			b:RegisterForClicks("AnyDown", "AnyUp")
			b:RegisterForDrag("LeftButton")
			b:SetScript("OnReceiveDrag", Receive)
			b:SetScript("OnDragStart", function(self)
				if IsShiftKeyDown() then PickUp(self) end -- shift-drag to pull an action off
			end)
			b:HookScript("OnEnter", ShowTooltip)
			b:HookScript("OnLeave", HideTooltip)
			b.UpdateTooltip = ShowTooltip -- the game calls this while the tooltip is open
			page.buttons[i] = b
		end

		-- Small tag in the gap between the diamonds (native layers have LT / RT / LT + RT).
		local tag = CreateFrame("Frame", nil, panel)
		tag:SetSize(30, 18)
		tag:SetPoint("CENTER", panel, "CENTER", 0, TAG_Y)
		tag.bg = tag:CreateTexture(nil, "BACKGROUND")
		tag.bg:SetAllPoints()
		tag.bg:SetColorTexture(0.08, 0.08, 0.08, 0.85)
		tag.txt = tag:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		tag.txt:SetPoint("CENTER")
		tag.txt:SetText(TAGS[side])
		page.tag = tag
		-- Runs only while the panel is shown.
		local elapsed = 0
		tag:SetScript("OnUpdate", function(_, dt)
			elapsed = elapsed + dt
			if elapsed < CHECK_EVERY then return end
			elapsed = 0
			for _, b in ipairs(page.buttons) do UpdateState(b) end
		end)

		-- Hidden trigger the paddle key is bound to.
		local trigger = CreateFrame("Button", cfg.trigger, UIParent, "SecureHandlerClickTemplate")
		trigger:RegisterForClicks("AnyDown", "AnyUp")
		trigger:SetAttribute("_onclick", BuildSnippet(cfg.prefix))
		trigger:HookScript("PreClick", function(_, button, down)
			if debug then say(side, "trigger click", tostring(button), "down=" .. tostring(down)) end
		end)
		trigger:HookScript("OnAttributeChanged", function(_, name, value)
			if name == "held" then SetHeld(page, value == 1) end
		end)
		page.trigger = trigger
		SetHeld(page, false)

		-- Unlock overlay for /pp move
		local ov = CreateFrame("Frame", nil, panel)
		ov:SetAllPoints(panel)
		ov:SetFrameLevel(panel:GetFrameLevel() + 20)
		ov:EnableMouse(true)
		ov:RegisterForDrag("LeftButton")
		ov.tex = ov:CreateTexture(nil, "OVERLAY")
		ov.tex:SetAllPoints()
		ov.tex:SetColorTexture(0, 1, 0, 0.25)
		ov:SetScript("OnDragStart", function() if not InCombatLockdown() then panel:StartMoving() end end)
		ov:SetScript("OnDragStop", function()
			panel:StopMovingOrSizing()
			SavePos(side)
		end)
		ov:Hide()
		page.overlay = ov
	end
end

---------------------------------------------------------------------------
-- Paddle key assignment
---------------------------------------------------------------------------
-- Is gamepad mode on?
-- Forever's "Enable Gamepad UI" option is the InputDeviceInterfaceStyle CVar
-- (0 = mouse and keyboard, 1 = gamepad). That is the one we follow. GamePadEnable /
-- C_GamePad.IsEnabled are NOT used first: they stay on whenever a controller is in use,
-- even with the Gamepad UI off. They are only a fallback for clients without the CVar.
-- If nothing is readable we assume "on" so the addon never disappears by mistake.
-- /pp auto off skips the check entirely.
local STYLE_CVAR = "InputDeviceInterfaceStyle"

local function GamepadOn()
	if DB.auto == false then return true end
	local oks, style = pcall(GetCVar, STYLE_CVAR)
	local n = oks and tonumber(style)
	if n ~= nil and n ~= false then return n ~= 0 end
	if C_GamePad and C_GamePad.IsEnabled then
		local ok, r = pcall(C_GamePad.IsEnabled)
		if ok and r ~= nil then return r and true or false end
	end
	local ok, v = pcall(GetCVar, "GamePadEnable")
	if ok and v ~= nil then return v == "1" or v == 1 end
	return true
end

local function ApplyKeys()
	if InCombatLockdown() then dirty = true return end
	ClearOverrideBindings(header)
	local on = GamepadOn()
	for _, side in ipairs(ORDER) do
		local page = pages[side]
		if on then
			local key = DB.keys[side]
			if key then SetOverrideBindingClick(header, true, key, SIDES[side].trigger, "LeftButton") end
		elseif page then
			-- Gamepad off: drop anything a held paddle left behind and reset the held look.
			ClearOverrideBindings(page.trigger)
			page.trigger:SetAttribute("held", 0)
		end
	end
end

-- Show the panels and own the paddle keys only while gamepad mode is on.
-- Panels also show while /pp move or the settings menu is active, so you can position and
-- fill them with gamepad off.
-- Protected buttons can't be shown/hidden in combat, so a change in combat waits for it to end.
local lastOn
local function UpdateGate()
	if InCombatLockdown() then dirty = true return end
	local on = GamepadOn()
	for _, side in ipairs(ORDER) do
		if pages[side] then pages[side].panel:SetShown(on or moving or menuOpen) end
	end
	ApplyKeys()
	if debug and on ~= lastOn then say("Gamepad UI", on and "on" or "off") end
	lastOn = on
end

local function SetKey(side, key)
	if InCombatLockdown() then say("can't change keys in combat") return end
	DB.keys[side] = key
	ApplyKeys()
	UpdateMenu()
	say(side == "L" and "left" or "right", "paddle key =", key)
end

local IGNORE = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
local capture = CreateFrame("Frame", nil, UIParent)
capture:SetAllPoints()
capture:SetFrameStrata("DIALOG")
capture:EnableKeyboard(true)
capture:Hide()
capture:SetScript("OnKeyDown", function(self, key)
	if IGNORE[key] then return end
	self:Hide()
	if key == "ESCAPE" then say("cancelled") return end
	SetKey(self.side, key)
end)

local function StartCapture(side)
	if InCombatLockdown() then say("can't change keys in combat") return end
	capture.side = side
	capture:Show()
	UpdateMenu()
	say("press the key your", side == "L" and "left" or "right", "paddle sends (Esc cancels)...")
end
capture:HookScript("OnHide", UpdateMenu)

---------------------------------------------------------------------------
-- Settings shared by the slash commands and the menu
---------------------------------------------------------------------------
local function Round2(v) return math.floor(v * 100 + 0.5) / 100 end

local function ToggleMove()
	moving = not moving
	for _, side in ipairs(ORDER) do pages[side].overlay:SetShown(moving) end
	UpdateGate() -- keeps the panels visible while moving, even with gamepad mode off
	UpdateMenu()
	say(moving and "drag the green boxes, then Lock panels (or /pp move) to lock" or "locked")
end

local function ResetPositions()
	if InCombatLockdown() then say("can't reset in combat") return end
	DB.pos = {}
	for _, side in ipairs(ORDER) do Place(side) end
	say("panel positions reset")
end

local function SetScaleValue(v)
	if InCombatLockdown() then say("can't change scale in combat") return end
	DB.scale = Round2(math.max(0.5, math.min(2, v)))
	for _, side in ipairs(ORDER) do pages[side].panel:SetScale(DB.scale) end
end

local function SetIdle(v)
	DB.idle = Round2(math.max(0, math.min(1, v)))
	RefreshAlpha()
end

local function SetAuto(on)
	DB.auto = on and true or false
	UpdateGate()
	UpdateMenu()
end

---------------------------------------------------------------------------
-- Settings menu: /pp opens it, and so does the entry in the game's AddOns options.
-- Plain frames and stock textures only, so it does not depend on the newer settings
-- templates. Nothing here is protected, so it opens in combat too (changes that need
-- protected frames still wait for combat to end, as they do from the slash commands).
---------------------------------------------------------------------------
local function MakeButton(parent, name, text, w)
	local ok, b = pcall(CreateFrame, "Button", name, parent, "UIPanelButtonTemplate")
	if not ok or not b then
		b = CreateFrame("Button", name, parent)
		b.bg = b:CreateTexture(nil, "BACKGROUND")
		b.bg:SetAllPoints()
		b.bg:SetColorTexture(0.22, 0.22, 0.22, 1)
		b:SetNormalFontObject("GameFontNormal")
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	end
	b:SetSize(w or 90, 22)
	b:SetText(text)
	return b
end

local function MakeCheck(parent, name, label, onClick)
	local c = CreateFrame("CheckButton", name, parent)
	c:SetSize(24, 24)
	c:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
	c:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
	c:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
	c:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
	c.label = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
	c.label:SetText(label)
	c:SetScript("OnClick", onClick)
	return c
end

-- "Label   [-]  1.00  [+]" (simpler and more portable than a slider)
local function MakeStepper(parent, name, label, get, set, step)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(268, 24)
	row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.label:SetPoint("LEFT")
	row.label:SetText(label)
	local plus = MakeButton(row, name .. "Plus", "+", 24)
	plus:SetPoint("RIGHT")
	row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.value:SetPoint("RIGHT", plus, "LEFT", -6, 0)
	row.value:SetWidth(36)
	local minus = MakeButton(row, name .. "Minus", "-", 24)
	minus:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
	row.Refresh = function() row.value:SetText(("%.2f"):format(get())) end
	minus:SetScript("OnClick", function() set(get() - step) row.Refresh() end)
	plus:SetScript("OnClick", function() set(get() + step) row.Refresh() end)
	return row
end

local MENU_H, MENU_H_ADV = 232, 328

local function BuildMenu()
	local f = CreateFrame("Frame", "PaddlePagesMenu", UIParent)
	f:SetSize(300, MENU_H)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
	f:SetFrameStrata("HIGH") -- under the key-capture frame (DIALOG)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) self:StartMoving() end)
	f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	f:Hide()
	if UISpecialFrames then table.insert(UISpecialFrames, "PaddlePagesMenu") end -- Esc closes it

	local edge = f:CreateTexture(nil, "BACKGROUND", nil, -1)
	edge:SetAllPoints()
	edge:SetColorTexture(0.35, 0.35, 0.35, 1)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	bg:SetColorTexture(0.06, 0.06, 0.06, 0.95)

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 14, -12)
	title:SetText("Paddle Pages")

	local okc, close = pcall(CreateFrame, "Button", "PaddlePagesMenuClose", f, "UIPanelCloseButton")
	if okc and close then
		close:SetPoint("TOPRIGHT", 0, 0)
	else
		close = MakeButton(f, "PaddlePagesMenuClose", "X", 22)
		close:SetPoint("TOPRIGHT", -6, -6)
	end
	close:SetScript("OnClick", function() f:Hide() end)

	-- Paddle keys
	local function KeyRow(side, y, label)
		local l = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		l:SetPoint("TOPLEFT", 16, y)
		l:SetText(label)
		local v = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		v:SetPoint("TOPLEFT", 110, y)
		local b = MakeButton(f, "PaddlePagesMenuChange" .. side, "Change", 80)
		b:SetPoint("TOPRIGHT", -16, y + 4)
		b:SetScript("OnClick", function() StartCapture(side) end)
		local which = side == "L" and "left" or "right"
		b:SetScript("OnEnter", function(self)
			if not GameTooltip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText("Change " .. which .. " paddle")
			GameTooltip:AddLine("Click, then press the key you want to bind to the " .. which .. " paddle. Esc cancels.", 1, 1, 1, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		return v
	end
	f.keyL = KeyRow("L", -46, "Left paddle")
	f.keyR = KeyRow("R", -74, "Right paddle")

	f.status = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	f.status:SetPoint("TOPLEFT", 16, -100)
	f.status:SetWidth(268)
	f.status:SetJustifyH("LEFT")

	f.lock = MakeCheck(f, "PaddlePagesMenuLock", "Lock spell slots", function(self)
		DB.lock = not DB.lock
		self:SetChecked(DB.lock)
		f.Refresh()
	end)
	f.lock:SetPoint("TOPLEFT", 12, -122)

	f.move = MakeButton(f, "PaddlePagesMenuMove", "Move panels", 128)
	f.move:SetPoint("TOPLEFT", 16, -156)
	f.move:SetScript("OnClick", ToggleMove)
	local reset = MakeButton(f, "PaddlePagesMenuReset", "Reset positions", 128)
	reset:SetPoint("TOPRIGHT", -16, -156)
	reset:SetScript("OnClick", ResetPositions)

	-- Advanced (collapsed by default)
	local adv = CreateFrame("Frame", nil, f)
	adv:SetPoint("TOPLEFT", 16, -222)
	adv:SetSize(268, 92)
	adv:Hide()
	f.advFrame = adv
	f.advToggle = MakeButton(f, "PaddlePagesMenuAdvanced", "Advanced +", 128)
	f.advToggle:SetPoint("TOPLEFT", 16, -190)
	f.advToggle:SetScript("OnClick", function()
		adv:SetShown(not adv:IsShown())
		f.Refresh()
	end)

	f.scaleRow = MakeStepper(adv, "PaddlePagesMenuScale", "Panel size",
		function() return DB.scale end, SetScaleValue, 0.1)
	f.scaleRow:SetPoint("TOPLEFT", 0, 0)
	f.idleRow = MakeStepper(adv, "PaddlePagesMenuIdle", "Resting opacity",
		function() return DB.idle end, SetIdle, 0.05)
	f.idleRow:SetPoint("TOPLEFT", 0, -30)
	f.auto = MakeCheck(adv, "PaddlePagesMenuAuto", "Show only while the Gamepad UI is on", function(self)
		SetAuto(DB.auto == false)
		self:SetChecked(DB.auto ~= false)
	end)
	f.auto:SetPoint("TOPLEFT", -4, -60)

	function f.Refresh()
		f.keyL:SetText(DB.keys.L or "Not set")
		f.keyR:SetText(DB.keys.R or "Not set")
		if capture:IsShown() then
			f.status:SetText(("Press your %s paddle now. Esc cancels."):format(capture.side == "L" and "left" or "right"))
		elseif DB.lock then
			f.status:SetText("Spell slots are locked.")
		else
			f.status:SetText("Drag spells onto the slots. Shift-drag takes one off.")
		end
		f.lock:SetChecked(DB.lock and true or false)
		f.move:SetText(moving and "Lock panels" or "Move panels")
		local open = adv:IsShown()
		f.advToggle:SetText(open and "Advanced -" or "Advanced +")
		f:SetHeight(open and MENU_H_ADV or MENU_H)
		f.scaleRow.Refresh()
		f.idleRow.Refresh()
		f.auto:SetChecked(DB.auto ~= false)
	end

	f:SetScript("OnShow", function()
		menuOpen = true
		f.Refresh()
		UpdateGate()
		RefreshAlpha()
	end)
	f:SetScript("OnHide", function()
		menuOpen = false
		if capture:IsShown() then capture:Hide() end
		UpdateGate()
		RefreshAlpha()
	end)
	return f
end

-- Entry in the game's options (AddOns list). It is a small launcher for the window above,
-- so the same menu works whether or not this client has the newer Settings API.
local function RegisterOptions()
	local p = CreateFrame("Frame", "PaddlePagesOptions")
	p.name = "Paddle Pages"
	local t = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	t:SetPoint("TOPLEFT", 16, -16)
	t:SetText("Paddle Pages")
	local b = MakeButton(p, "PaddlePagesOptionsOpen", "Open settings", 140)
	b:SetPoint("TOPLEFT", 16, -48)
	b:SetScript("OnClick", function()
		pcall(function() if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end end)
		pcall(function() if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end end)
		menu:Show()
	end)
	local ok, err = pcall(function()
		if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
			Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(p, p.name))
		elseif InterfaceOptions_AddCategory then
			InterfaceOptions_AddCategory(p)
		end
	end)
	if not ok and debug then say("options entry not added:", tostring(err)) end
end

---------------------------------------------------------------------------
-- Events + slash commands
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, e in ipairs({
	"ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "SPELL_UPDATE_COOLDOWN",
	"SPELL_UPDATE_USABLE", "BAG_UPDATE_COOLDOWN", "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED",
	"CVAR_UPDATE", "GAME_PAD_CONNECTED", "GAME_PAD_DISCONNECTED", "PLAYER_ENTERING_WORLD",
	"PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE",
	"UPDATE_SHAPESHIFT_FORMS",
}) do
	pcall(events.RegisterEvent, events, e)
end

events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON_NAME then return end
		PaddlePagesDB = PaddlePagesDB or {}
		DB = PaddlePagesDB
		DB.chars = DB.chars or {}
		DB.keys = DB.keys or {}
		DB.pos = DB.pos or {}
		DB.idle = DB.idle or 0.55
		DB.scale = DB.scale or 1
		DB.v = 2 -- 2 = layouts stored per character and per spec
	elseif event == "PLAYER_LOGIN" then
		Build()
		menu = BuildMenu()
		RegisterOptions()
		LoadAll()
		UpdateGate()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if dirty then
			dirty = false
			LoadAll()
			UpdateGate()
		end
	elseif not pages.L then
		return
	elseif event == "PLAYER_ENTERING_WORLD" then
		local first = not worldReady
		worldReady = true
		LoadAll() -- spec info is trustworthy now
		UpdateGate()
		-- First login with no paddle keys yet: open the menu so setup starts there.
		if first and not DB.keys.L and not DB.keys.R then menu:Show() end
	elseif event == "GAME_PAD_CONNECTED" or event == "GAME_PAD_DISCONNECTED"
		or (event == "CVAR_UPDATE" and type(arg1) == "string"
			and (arg1:lower() == STYLE_CVAR:lower() or arg1:lower() == "gamepadenable")) then
		UpdateGate()
	elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED"
		or event == "PLAYER_TALENT_UPDATE" then
		if arg1 == nil or arg1 == "player" then LoadAll() end
	elseif event ~= "CVAR_UPDATE" then
		-- SPELLS_CHANGED is also the safety net if a spec event is missed.
		if event == "SPELLS_CHANGED" or event == "UPDATE_SHAPESHIFT_FORMS" then LoadAll() end
		RefreshAll()
	end
end)

SLASH_PADDLEPAGES1 = "/pp"
SLASH_PADDLEPAGES2 = "/paddlepages"
SlashCmdList["PADDLEPAGES"] = function(msg)
	local cmd, arg = (msg or ""):match("^(%S*)%s*(.-)$")
	cmd = cmd:lower()
	if cmd == "left" or cmd == "right" then
		local side = cmd == "left" and "L" or "R"
		if arg ~= "" then SetKey(side, arg:upper()) else StartCapture(side) end
	elseif cmd == "" then
		menu:SetShown(not menu:IsShown())
	elseif cmd == "move" then
		ToggleMove()
	elseif cmd == "idle" then
		local v = tonumber(arg)
		if v then SetIdle(v) UpdateMenu() end
		say("resting opacity =", DB.idle)
	elseif cmd == "scale" then
		local v = tonumber(arg)
		if v then SetScaleValue(v) UpdateMenu() end
		say("scale =", DB.scale)
	elseif cmd == "reset" then
		ResetPositions()
	elseif cmd == "debug" then
		debug = not debug
		say("debug", debug and "on" or "off")
	elseif cmd == "auto" then
		arg = arg:lower()
		if arg == "on" then SetAuto(true) elseif arg == "off" then SetAuto(false) else UpdateGate() end
		say("gamepad gating", DB.auto == false and "OFF (panels always shown)" or "on (panels only while the Gamepad UI is on)")
	elseif cmd == "diag" then
		local api = "n/a"
		if C_GamePad and C_GamePad.IsEnabled then
			local ok, r = pcall(C_GamePad.IsEnabled)
			api = ok and tostring(r) or "error"
		end
		local okc, cv = pcall(GetCVar, "GamePadEnable")
		local oks, sv = pcall(GetCVar, STYLE_CVAR)
		say("gamepad: " .. STYLE_CVAR .. "=" .. ((oks and sv ~= nil) and tostring(sv) or "n/a") .. " (this one decides)",
			"| GamePadEnable=" .. (okc and tostring(cv) or "n/a"), "| C_GamePad.IsEnabled=" .. api)
		say("gating=" .. (DB.auto == false and "off" or "on"), "-> panels active=" .. tostring(GamepadOn()))
		local sk, how = SpecKey()
		say("character=" .. CharKey(), "| layout=" .. tostring(sk), "(" .. how .. ")", "| data v" .. tostring(DB.v))
		for _, side in ipairs(ORDER) do
			local key = DB.keys[side]
			local bound = key and GetBindingAction(key, true) or ""
			say(side, "key=" .. tostring(key), "bound=" .. (bound ~= "" and bound or "NOTHING"),
				"held=" .. tostring(pages[side].trigger:GetAttribute("held")))
		end
		local forms = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
		say("forms=" .. forms, "current=" .. tostring(GetShapeshiftForm and GetShapeshiftForm()))
		for i = 1, forms do
			local _, active, castable, id = GetShapeshiftFormInfo(i)
			say("form " .. i, "spell=" .. tostring(id), "active=" .. tostring(active), "castable=" .. tostring(castable))
		end
		for _, side in ipairs(ORDER) do
			for _, btn in ipairs(pages[side].buttons) do
				local d = btn.data
				if d and d.t == "spell" and FormIndex(d.id) then
					say(side .. btn.index, "form slot, spell=" .. d.id, "type=" .. tostring(btn:GetAttribute("type")),
						((btn:GetAttribute("macrotext") or ""):gsub("\n", " ; ")))
				end
			end
		end
	else
		say("/pp  open or close the settings menu")
		say("/pp left [KEY] | /pp right [KEY]  assign paddle key (no KEY = press it)")
		say("/pp move  unlock/lock panels  |  /pp scale 0.5-2  |  /pp idle 0-1  |  /pp reset")
		say("/pp auto on|off  show panels only while Forever's Gamepad UI is on (default on)")
		say("/pp diag  |  /pp debug   -- drag spells onto slots; shift-drag to remove")
	end
end
