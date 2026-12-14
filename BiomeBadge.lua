-- BiomeBadge: shows the biomes (area types) of the current zone under the minimap.
-- Biome membership comes from the game files (Data.lua); zone names are matched in the
-- client's own language through C_Map.GetAreaInfo, so it works on non-English clients.
local ADDON, ns = ...

local issecret = issecretvalue or function() return false end

local BIOMES = {
	[1]  = { short = "Forest",    full = "Forest and Grassland",     color = "66cc4d" },
	[2]  = { short = "Mountain",  full = "Mountainous",              color = "b39a80" },
	[3]  = { short = "Snow",      full = "Snowy",                    color = "cce6ff" },
	[4]  = { short = "Desert",    full = "Desert",                   color = "e6c266" },
	[5]  = { short = "Swamp",     full = "Swamp",                    color = "6b9966" },
	[6]  = { short = "Wasteland", full = "Wasteland",                color = "b38059" },
	[7]  = { short = "Haunted",   full = "Haunted",                  color = "a680e6" },
	[8]  = { short = "Cavern",    full = "Cavernous or Underground", color = "8c8c99" },
	[9]  = { short = "Volcanic",  full = "Volcanic",                 color = "ff6633" },
	[10] = { short = "City",      full = "Strongholds and Cities",   color = "e6e6e6" },
}
ns.BIOMES = BIOMES

local function safeText(fn)
	if type(fn) ~= "function" then return nil end
	local ok, text = pcall(fn)
	if not ok or text == nil or issecret(text) or type(text) ~= "string" or text == "" then return nil end
	return text
end

-- name -> { areaID, ... }, one index for instance areas and one for the open world
local index

local function buildIndex()
	index = { inst = {}, world = {} }
	local getInfo = C_Map and C_Map.GetAreaInfo
	for id, row in pairs(ns.AREAS) do
		local name
		if getInfo then
			local ok, n = pcall(getInfo, id)
			if ok and type(n) == "string" and n ~= "" and not issecret(n) then name = n end
		end
		name = name or row[4]
		local bucket = row[3] and index.inst or index.world
		bucket[name] = bucket[name] or {}
		table.insert(bucket[name], id)
		-- Keep the English name too, in case the client name differs from the file's
		if row[4] ~= name then
			bucket[row[4]] = bucket[row[4]] or {}
			table.insert(bucket[row[4]], id)
		end
	end
end

local function addTypes(id, set, depth)
	local row = ns.AREAS[id]
	if not row or depth > 6 then return end
	for _, t in ipairs(row[1]) do set[t] = true end
	if row[2] and row[2] ~= 0 then addTypes(row[2], set, depth + 1) end
end

local function inInstance()
	local ok, inside = pcall(IsInInstance)
	return ok and inside and not issecret(inside) and true or false
end

-- Returns a set of biome IDs, the zone and subzone names, and the matched area IDs.
local function getCurrent()
	if not index then buildIndex() end
	local zone = safeText(GetRealZoneText) or safeText(GetZoneText)
	local sub = safeText(GetSubZoneText)
	local mini = safeText(GetMinimapZoneText)
	local primary, secondary = index.world, index.inst
	if inInstance() then primary, secondary = index.inst, index.world end

	local set, matched, seen = {}, {}, {}
	for _, name in ipairs({ sub or "", mini or "", zone or "" }) do
		if name ~= "" and not seen[name] then
			seen[name] = true
			local ids = primary[name] or secondary[name]
			if ids then
				for _, id in ipairs(ids) do
					matched[#matched + 1] = id
					addTypes(id, set, 0)
				end
			end
		end
	end
	return set, zone, sub, matched
end

-- Public API for other addons (or a later tooltip module)
BiomeBadge = BiomeBadge or {}
function BiomeBadge.GetCurrentBiomes()
	local set = getCurrent()
	local list = {}
	for t in pairs(set) do list[#list + 1] = t end
	table.sort(list)
	return list
end
function BiomeBadge.GetBiomeInfo(t) return BIOMES[t] end

local function colored(t, key)
	local b = BIOMES[t]
	return "|cff" .. b.color .. b[key] .. "|r"
end

local function sortedTypes(set)
	local list = {}
	for t in pairs(set) do if BIOMES[t] then list[#list + 1] = t end end
	table.sort(list)
	return list
end

-- Display -------------------------------------------------------------------

local frame = CreateFrame("Frame", "BiomeBadgeFrame", UIParent)
frame:SetSize(160, 16)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetClampedToScreen(true)

local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
text:SetPoint("TOP", frame, "TOP", 0, -2)

-- Second row: the target's creature type, only when some item has a bonus against it
local mobText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
mobText:SetPoint("TOP", text, "BOTTOM", 0, -2)

-- Game CreatureType IDs that item effects target (Giant, Critter, Totem etc. have none)
local MOB_TYPES = {
	[1] = { name = "Beast",      color = "c69b6d" },
	[2] = { name = "Dragonkin",  color = "e6a033" },
	[3] = { name = "Demon",      color = "a64dff" },
	[4] = { name = "Elemental",  color = "4db3ff" },
	[6] = { name = "Undead",     color = "99e699" },
	[7] = { name = "Humanoid",   color = "e6cc99" },
	[9] = { name = "Mechanical", color = "b3b3b3" },
}
ns.MOB_TYPES = MOB_TYPES

-- localized creature type name -> ID, built from the client when it can tell us
local mobByName
local function buildMobIndex()
	mobByName = {}
	for id, m in pairs(MOB_TYPES) do
		mobByName[m.name] = id
		local info = C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo
		if info then
			local ok, res = pcall(info, id)
			if ok and type(res) == "table" and type(res.name) == "string" and not issecret(res.name) then
				mobByName[res.name] = id
			end
		end
	end
end

-- Returns the relevant mob type ID of the target, or "secret" with the raw value when the
-- client hides it (instances), or nil when the target has no item-relevant type.
local function targetMobType()
	local okE, exists = pcall(UnitExists, "target")
	if not okE or issecret(exists) or not exists then return nil end
	local okA, attackable = pcall(UnitCanAttack, "player", "target")
	if okA and not issecret(attackable) and not attackable then return nil end
	local ok, name, typeID = pcall(UnitCreatureType, "target")
	if not ok or name == nil then return nil end
	if issecret(name) then return "secret", name end
	if typeID and not issecret(typeID) and MOB_TYPES[typeID] then return typeID end
	if not mobByName then buildMobIndex() end
	return mobByName[name]
end

local current = {}

-- Settings ----------------------------------------------------------------------

local DEFAULTS = { show = false, showMob = true, locked = true, scale = 1, minimapButton = true, minimapAngle = 215 }
local DB_VERSION = 2

local function db() return BiomeBadgeDB or DEFAULTS end

local function applyDefaults()
	BiomeBadgeDB = BiomeBadgeDB or {}
	if BiomeBadgeDB.hidden ~= nil then -- 0.1.0 used "hidden"
		BiomeBadgeDB.show = not BiomeBadgeDB.hidden
		BiomeBadgeDB.hidden = nil
	end
	if (BiomeBadgeDB.version or 1) < 2 then
		BiomeBadgeDB.show = false -- 0.3.0: the badge is shown on demand from its button
	end
	BiomeBadgeDB.version = DB_VERSION
	for k, v in pairs(DEFAULTS) do
		if BiomeBadgeDB[k] == nil then BiomeBadgeDB[k] = v end
	end
	local s = tonumber(BiomeBadgeDB.scale) or 1
	BiomeBadgeDB.scale = math.min(2, math.max(0.6, s))
end

local function place()
	frame:ClearAllPoints()
	local p = BiomeBadgeDB and BiomeBadgeDB.point
	if p then
		frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	elseif Minimap then
		frame:SetPoint("TOP", Minimap, "BOTTOM", 0, -16)
	else
		frame:SetPoint("TOP", UIParent, "TOP", 0, -200)
	end
	frame:SetScale(db().scale)
end

local updatePanel -- set once the options panel exists

local function refresh()
	local set, zone, sub, matched = getCurrent()
	current = { set = set, zone = zone, sub = sub, matched = matched }
	local parts = {}
	for _, t in ipairs(sortedTypes(set)) do parts[#parts + 1] = colored(t, "short") end
	if #parts == 0 then
		text:SetText("|cff808080No biome|r")
	else
		text:SetText(table.concat(parts, " |cff808080·|r "))
	end
	local mob, raw = targetMobType()
	current.mob, current.mobRaw = mob, raw
	local showMob = mob and db().showMob
	if showMob and mob == "secret" then
		mobText:SetText(raw) -- display-only: the client allows showing a secret, not comparing it
		mobText:Show()
	elseif showMob then
		local m = MOB_TYPES[mob]
		mobText:SetText("|cff" .. m.color .. m.name .. "|r")
		mobText:Show()
	else
		mobText:SetText("")
		mobText:Hide()
	end
	frame:SetWidth(math.max(60, (text:GetStringWidth() or 100) + 12))
	frame:SetHeight(showMob and 30 or 16)
	frame:SetShown(db().show and true or false)
	if ns.placeMinimapButton then ns.placeMinimapButton() end
	if updatePanel then updatePanel() end
end

local function openOptions()
	if InCombatLockdown and InCombatLockdown() then
		print("|cff66cc4dBiomeBadge|r: options open after combat.")
		return
	end
	if ns.category and Settings and Settings.OpenToCategory then
		Settings.OpenToCategory(ns.category:GetID())
	end
end
BiomeBadge.OpenOptions = openOptions

local function toggleBadge()
	BiomeBadgeDB.show = not BiomeBadgeDB.show
	refresh()
end
BiomeBadge.Toggle = toggleBadge

-- Addon menu (the button next to the minimap): left-click shows/hides, right-click options
function BiomeBadge_OnCompartmentClick(_, button)
	if button == "RightButton" then openOptions() else toggleBadge() end
end

-- Minimap button ------------------------------------------------------------------

local mmButton

local function placeMinimapButton()
	if not mmButton then return end
	local a = math.rad(db().minimapAngle or 215)
	local r = (Minimap:GetWidth() or 140) / 2 + 6
	mmButton:ClearAllPoints()
	mmButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
	mmButton:SetShown(db().minimapButton and true or false)
end
ns.placeMinimapButton = placeMinimapButton

local function buildMinimapButton()
	if not Minimap then return end
	mmButton = CreateFrame("Button", "BiomeBadgeMinimapButton", Minimap)
	mmButton:SetSize(31, 31)
	mmButton:SetFrameStrata("MEDIUM")
	mmButton:SetFrameLevel(8)
	mmButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	mmButton:RegisterForDrag("LeftButton")
	local icon = mmButton:CreateTexture(nil, "BACKGROUND")
	icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
	icon:SetSize(20, 20)
	icon:SetPoint("TOPLEFT", 7, -5)
	local border = mmButton:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	mmButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	mmButton:SetScript("OnClick", function(_, button)
		if button == "RightButton" then openOptions() else toggleBadge() end
	end)
	mmButton:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local px, py = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			BiomeBadgeDB.minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx))
			placeMinimapButton()
		end)
	end)
	mmButton:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	mmButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("BiomeBadge")
		GameTooltip:AddLine(db().show and "Left-click: hide biomes" or "Left-click: show biomes", 1, 1, 1)
		GameTooltip:AddLine("Right-click: options", 1, 1, 1)
		GameTooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	mmButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
	placeMinimapButton()
end


-- Badge interaction ----------------------------------------------------------------

frame:SetScript("OnDragStart", function(self)
	if not db().locked or IsShiftKeyDown() then self:StartMoving() end
end)
frame:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	local point, _, relPoint, x, y = self:GetPoint()
	BiomeBadgeDB.point = { point, relPoint, x, y }
end)
frame:SetScript("OnMouseUp", function(_, button)
	if button == "RightButton" then openOptions() end
end)

frame:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
	GameTooltip:AddLine("Biomes here")
	local list = sortedTypes(current.set or {})
	if #list == 0 then
		GameTooltip:AddLine("None: biome items give only their base effect.", 0.6, 0.6, 0.6, true)
	end
	for _, t in ipairs(list) do GameTooltip:AddLine(colored(t, "full")) end
	local where = current.zone or "?"
	if current.sub and current.sub ~= current.zone then where = where .. " - " .. current.sub end
	GameTooltip:AddLine(where, 0.6, 0.6, 0.6)
	if current.mob and current.mob ~= "secret" then
		GameTooltip:AddLine("Target type with item bonuses: " .. MOB_TYPES[current.mob].name, 0.8, 0.8, 0.8, true)
	end
	GameTooltip:AddLine(db().locked and "Right-click: options  ·  Shift-drag: move"
		or "Right-click: options  ·  Drag: move", 0.5, 0.5, 0.5)
	GameTooltip:AddLine("Hide it again with the minimap button.", 0.5, 0.5, 0.5)
	GameTooltip:Show()
end)
frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- Options panel ------------------------------------------------------------------

local function tip(widget, title, body)
	widget:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(title)
		GameTooltip:AddLine(body, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function makeCheck(parent, label, key, x, y, title, body)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetPoint("TOPLEFT", x, y)
	cb:SetSize(24, 24)
	local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
	fs:SetText(label)
	cb:SetScript("OnClick", function(self)
		BiomeBadgeDB[key] = self:GetChecked() and true or false
		refresh()
	end)
	tip(cb, title, body)
	cb.key = key
	return cb
end

local function buildPanel()
	local panel = CreateFrame("Frame")
	panel.name = "BiomeBadge"

	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("BiomeBadge")

	local checks = {
		makeCheck(panel, "Show badge", "show", 16, -48, "Show badge",
			"Shows your zone's biomes under the minimap."),
		makeCheck(panel, "Target type", "showMob", 150, -48, "Target type",
			"Adds a second line with your hostile target's creature type, only when items have a bonus against it (Beast, Demon, Dragonkin, Elemental, Humanoid, Mechanical, Undead)."),
		makeCheck(panel, "Lock", "locked", 284, -48, "Lock position",
			"When locked, hold Shift to drag the badge. When unlocked, drag it freely."),
		makeCheck(panel, "Minimap button", "minimapButton", 360, -48, "Minimap button",
			"Left-click it to show or hide the biomes, right-click for these options. The addons menu next to the minimap does the same."),
	}

	-- Scale slider (plain Slider, no mouse wheel so scrolling the page can't move it)
	local scaleLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	scaleLabel:SetPoint("TOPLEFT", 20, -86)
	scaleLabel:SetText("Scale")
	local slider = CreateFrame("Slider", nil, panel)
	slider:SetOrientation("HORIZONTAL")
	slider:SetSize(160, 16)
	slider:SetPoint("LEFT", scaleLabel, "RIGHT", 12, 0)
	slider:SetMinMaxValues(0.6, 2)
	slider:SetValueStep(0.05)
	slider:SetObeyStepOnDrag(true)
	slider:EnableMouseWheel(false)
	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetColorTexture(0, 0, 0, 0.6)
	track:SetPoint("LEFT")
	track:SetPoint("RIGHT")
	track:SetHeight(6)
	local thumb = slider:CreateTexture(nil, "OVERLAY")
	thumb:SetColorTexture(1, 0.82, 0, 1)
	thumb:SetSize(8, 16)
	slider:SetThumbTexture(thumb)
	local scaleValue = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	scaleValue:SetPoint("LEFT", slider, "RIGHT", 8, 0)
	slider:SetScript("OnValueChanged", function(_, v)
		v = math.floor(v * 20 + 0.5) / 20
		BiomeBadgeDB.scale = v
		scaleValue:SetText(("%.2f"):format(v))
		frame:SetScale(v)
	end)
	tip(slider, "Scale", "Size of the badge.")

	local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	reset:SetSize(80, 22)
	reset:SetPoint("LEFT", scaleValue, "RIGHT", 24, 0)
	reset:SetText("Reset")
	reset:SetScript("OnClick", function()
		for k, v in pairs(DEFAULTS) do BiomeBadgeDB[k] = v end
		BiomeBadgeDB.point = nil
		place()
		placeMinimapButton()
		refresh()
	end)
	tip(reset, "Reset", "Restores every setting on this page and puts the badge back under the minimap.")

	-- Live readout: what the addon sees right now
	local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	header:SetPoint("TOPLEFT", 16, -124)
	header:SetText("Right now")

	local rows = {}
	local labels = { "Zone", "Biomes", "Target", "Areas" }
	for i, name in ipairs(labels) do
		local l = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		l:SetPoint("TOPLEFT", 20, -128 - i * 18)
		l:SetText(name)
		local v = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		v:SetPoint("LEFT", l, "LEFT", 70, 0)
		v:SetJustifyH("LEFT")
		v:SetWidth(460)
		rows[name] = v
	end

	updatePanel = function()
		if not panel:IsVisible() then return end
		for _, cb in ipairs(checks) do cb:SetChecked(db()[cb.key] and true or false) end
		slider:SetValue(db().scale)
		scaleValue:SetText(("%.2f"):format(db().scale))
		local where = current.zone or "?"
		if current.sub and current.sub ~= current.zone then where = where .. " - " .. current.sub end
		if inInstance() then where = where .. "  |cff808080(instance)|r" end
		rows.Zone:SetText(where)
		local names = {}
		for _, t in ipairs(sortedTypes(current.set or {})) do names[#names + 1] = colored(t, "full") end
		rows.Biomes:SetText(#names > 0 and table.concat(names, ", ") or "|cff808080None|r")
		if current.mob == "secret" then
			rows.Target:SetText(current.mobRaw)
		elseif current.mob then
			local m = MOB_TYPES[current.mob]
			rows.Target:SetText("|cff" .. m.color .. m.name .. "|r")
		else
			rows.Target:SetText("|cff808080No target with item bonuses|r")
		end
		local ids = {}
		for _, id in ipairs(current.matched or {}) do ids[#ids + 1] = tostring(id) end
		rows.Areas:SetText(#ids > 0 and table.concat(ids, ", ") or "|cff808080Not in the list|r")
	end
	panel:SetScript("OnShow", function() refresh() end)

	if Settings and Settings.RegisterCanvasLayoutCategory then
		local category = Settings.RegisterCanvasLayoutCategory(panel, "BiomeBadge")
		Settings.RegisterAddOnCategory(category)
		ns.category = category
	end
	ns.panel = panel
end

-- Events ----------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, ev in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED",
	"ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_TARGET_CHANGED" }) do
	pcall(events.RegisterEvent, events, ev)
end
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == ADDON then
			applyDefaults()
			place()
			buildMinimapButton()
			buildPanel()
		end
		return
	end
	if event == "PLAYER_ENTERING_WORLD" then index = nil end -- names are loaded by now
	refresh()
end)

-- /biome opens the options (everything is in the UI)
SLASH_BIOMEBADGE1 = "/biome"
SlashCmdList.BIOMEBADGE = function() openOptions() end
