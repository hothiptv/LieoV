-- LieoV ESP | v0.7.1 | Hothiptv
local okRayfield, Rayfield = pcall(function()
	return loadstring(game:HttpGet('https://sirius.menu/rayfield'))()
end)

if not okRayfield or not Rayfield then
	warn("[LieoV ESP] Failed to load Rayfield UI library.")
	return
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local VirtualUser = game:GetService("VirtualUser")
local StarterGui = game:GetService("StarterGui")
local CoreGui = game:GetService("CoreGui")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- ==========================================
-- [CONFIGURATION & STATE VARIABLES]
-- ==========================================
local CLIENT_VERSION_TITLE = "LieoV ESP | v0.7.1 | Hothiptv"
local SCRIPT_SOURCE_URL = "https://raw.githubusercontent.com/Hothiptv/LieoVClient/main/LieoVClient.lua"
local ESP_SAVE_FILE = "LieoVESP_ESPConfig.json"
local SETTINGS_FILE = "LieoVESP_v071_Settings.json"
local STATS_POS_FILE = "LieoVESP_StatsPos.json"
local AUTO_RELAUNCH_FILE = "LieoVESP_AutoRelaunch.json"

local STUDS_PER_METER = 3.57
local PROXIMITY_HIDE_METERS = 15.0
local TAG_STUD_HEIGHT = 3.45
local ESP_BETA_NOTE = "Note: ESP v2 is in beta and may have bugs or glitches."
local FRONT_FOV_DOT_THRESHOLD = 0.05

local COLOR_DAMAGE_FLASH = Color3.fromRGB(255, 55, 55)
local COLOR_HEAL_FLASH = Color3.fromRGB(60, 245, 120)
local COLOR_PICK_RED = Color3.fromRGB(255, 55, 55)
local COLOR_SELECTED_TARGET = Color3.fromRGB(255, 165, 45)

-- Main & Player ESP states
local espEnabled = false
local playerHighlightEnabled = true
local playerHitboxEnabled = false
local showDefaultName = false
local showUsername = false
local showHealth = false
local showDistance = false
local showTracer = false
local boldTextEnabled = true
local damageFlashEnabled = false
local showFriendsEnabled = false

-- NPC ESP sub-states (Options -> NPC)
local espNpcEnabled = false
local npcShowHealth = true
local npcShowOutline = true
local npcShowStuds = true
local npcSecretUseMeters = false

-- Target / Selection mode states
local pickSelectionActive = false
local pickedPlayer = nil
local customPlayerTagText = ""
local deletedPlayerIds = {}
local savedPlayerCharParts = {}
local customPlayerTags = {}

-- Server & Settings states
local autoSaveEnabled = false
local antiAfkEnabled = false
local fpsPingHudEnabled = false
local moveStatsTextEnabled = false
local selectedHopMode = "Balanced Server"

local HOP_MODES = {
	"Lowest Players",
	"Highest Players",
	"Balanced Server",
	"Highest Ping",
	"Lowest Ping",
}

local DEFAULT_STATS_POS = { XScale = 0.5, XOffset = 0, YScale = 0, YOffset = 8 }
local statsPosData = {
	XScale = DEFAULT_STATS_POS.XScale,
	XOffset = DEFAULT_STATS_POS.XOffset,
	YScale = DEFAULT_STATS_POS.YScale,
	YOffset = DEFAULT_STATS_POS.YOffset,
}

-- Colors
local espColor = Color3.fromRGB(255, 255, 255)
local npcColor = Color3.fromRGB(165, 235, 185)
local friendsColor = Color3.fromRGB(255, 215, 55)
local hitboxColor = Color3.fromRGB(255, 95, 95)
local textColor = Color3.fromRGB(255, 255, 255)
local distanceColor = Color3.fromRGB(255, 235, 130)
local usernameColor = Color3.fromRGB(115, 215, 255)
local tracerColor = Color3.fromRGB(255, 255, 255)

local espEntries = {}
local friendCache = {}
local friendChecking = {}
local savedDisplayDistanceTypes = setmetatable({}, { __mode = "k" })
local activeConnections = {}
local renderConnection = nil
local liveListTask = nil
local friendSyncTask = nil
local isCleanedUp = false

local homeStatusParagraph = nil
local targetStatusParagraph = nil
local serverPlayersParagraph = nil
local serverFriendsParagraph = nil
local statsHudGui = nil
local statsLabel = nil
local statsDragButton = nil
local hudStepConnection = nil
local afkIdleConnection = nil
local lastServerSignature = ""
local optionsSubControls = {}

-- Separate Inspector UI (shown when a player is picked)
local inspectorGui = nil
local inspectorFrame = nil
local inspectorAvatarImage = nil
local inspectorNameLabel = nil
local inspectorUserLabel = nil
local inspectorStatsLabel = nil

local CONTROLLED_OPTIONS_NAMES = {
	["Player ESP:"] = true,
	["Player Highlight"] = true,
	["Player Hitbox"] = true,
	["Show Default Name"] = true,
	["Show Username"] = true,
	["Show Health"] = true,
	["Show Distance (M)"] = true,
	["Show Tracer"] = true,
	["Bold Text"] = true,
	["Damage / Heal Flash"] = true,
	["Show Friends"] = true,
	["NPC:"] = true,
	["ESP NPC"] = true,
	["Show Health (NPC)"] = true,
	["Show Outline (NPC)"] = true,
	["Show Studs (NPC)"] = true,
	["Secret: Use Meters (M) for NPC"] = true,
	[ESP_BETA_NOTE] = true,
}

-- ==========================================
-- [AUTO-RELAUNCH & POSITION STORAGE]
-- ==========================================
local function consumeAutoLaunchFlag()
	pcall(function()
		if typeof(isfile) == "function" and isfile(AUTO_RELAUNCH_FILE) then
			if typeof(delfile) == "function" then
				delfile(AUTO_RELAUNCH_FILE)
			elseif typeof(writefile) == "function" then
				writefile(AUTO_RELAUNCH_FILE, "{}")
			end
		end
	end)
end

consumeAutoLaunchFlag()

local function saveStatsPosition()
	pcall(function()
		if typeof(writefile) == "function" and typeof(HttpService.JSONEncode) == "function" then
			writefile(STATS_POS_FILE, HttpService:JSONEncode(statsPosData))
		end
	end)
end

local function loadStatsPosition()
	pcall(function()
		if typeof(isfile) == "function" and typeof(readfile) == "function" and isfile(STATS_POS_FILE) then
			local decoded = HttpService:JSONDecode(readfile(STATS_POS_FILE))
			if typeof(decoded) == "table" then
				statsPosData.XScale = tonumber(decoded.XScale) or statsPosData.XScale
				statsPosData.XOffset = tonumber(decoded.XOffset) or statsPosData.XOffset
				statsPosData.YScale = tonumber(decoded.YScale) or statsPosData.YScale
				statsPosData.YOffset = tonumber(decoded.YOffset) or statsPosData.YOffset
			end
		end
	end)
end

loadStatsPosition()

-- ==========================================
-- [GUI PARENT & OVERLAY CONTAINER]
-- ==========================================
local function getGuiParent()
	local ok, hui = pcall(function()
		return typeof(gethui) == "function" and gethui() or nil
	end)
	if ok and hui then
		return hui
	end
	local okCore, core = pcall(function()
		return CoreGui
	end)
	if okCore and core then
		return core
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local espContainerGui = Instance.new("ScreenGui")
espContainerGui.Name = "LieoVESPTracers"
espContainerGui.ResetOnSpawn = false
espContainerGui.IgnoreGuiInset = true
espContainerGui.Enabled = false
pcall(function()
	espContainerGui.Parent = getGuiParent()
end)

-- ==========================================
-- [OPTIONS SUB-CONTROLS VISIBILITY]
-- ==========================================
local function applyVisibilityToSingleObject(obj, visible)
	if not obj then
		return
	end
	pcall(function()
		if typeof(obj) == "Instance" and obj:IsA("GuiObject") then
			if obj.Name ~= "Enable ESP" then
				obj.Visible = visible
			end
		elseif typeof(obj) == "table" then
			if typeof(obj.SetVisible) == "function" then
				obj:SetVisible(visible)
			end
			if obj.Object and typeof(obj.Object) == "Instance" then
				obj.Object.Visible = visible
			end
			if obj.Frame and typeof(obj.Frame) == "Instance" then
				obj.Frame.Visible = visible
			end
			if obj.Holder and typeof(obj.Holder) == "Instance" then
				obj.Holder.Visible = visible
			end
		end
	end)
end

local function matchAndApplyOptionsGuiObject(desc, visible)
	if not desc or not desc:IsA("GuiObject") or desc.Name == "Enable ESP" then
		return
	end
	if CONTROLLED_OPTIONS_NAMES[desc.Name] then
		desc.Visible = visible
		return
	end
	local lbl = desc:FindFirstChildWhichIsA("TextLabel", true)
	if lbl and CONTROLLED_OPTIONS_NAMES[lbl.Text] then
		desc.Visible = visible
	end
end

local function setOptionsControlsVisible(visible)
	for _, ctrl in ipairs(optionsSubControls) do
		applyVisibilityToSingleObject(ctrl, visible)
	end
	local guiRoot = getGuiParent()
	if not guiRoot then
		return
	end
	for _, desc in ipairs(guiRoot:GetDescendants()) do
		matchAndApplyOptionsGuiObject(desc, visible)
	end
end

local function registerOptionsSubControl(ctrl)
	if ctrl then
		table.insert(optionsSubControls, ctrl)
		applyVisibilityToSingleObject(ctrl, espEnabled)
	end
	return ctrl
end

do
	local guiRoot = getGuiParent()
	if guiRoot then
		local descConn = guiRoot.DescendantAdded:Connect(function(desc)
			if isCleanedUp then
				return
			end
			if not espEnabled then
				matchAndApplyOptionsGuiObject(desc, false)
				task.defer(function()
					if not espEnabled and not isCleanedUp then
						matchAndApplyOptionsGuiObject(desc, false)
					end
				end)
			end
		end)
		table.insert(activeConnections, descConn)
	end
end

-- ==========================================
-- [FRIEND DETECTION & AUTO GOLD SYNC]
-- ==========================================
local function querySingleFriendStatus(targetPlayer, forceRetry)
	if not targetPlayer or targetPlayer == LocalPlayer then
		return false
	end
	local uid = tonumber(targetPlayer.UserId)
	if not uid then
		return false
	end
	if not forceRetry and friendCache[uid] == true then
		return true
	end
	if friendChecking[uid] then
		return friendCache[uid] == true
	end
	friendChecking[uid] = true
	task.spawn(function()
		local ok, result = pcall(function()
			return LocalPlayer:IsFriendsWith(uid)
		end)
		friendChecking[uid] = nil
		if ok and typeof(result) == "boolean" then
			friendCache[uid] = result
		end
	end)
	return friendCache[uid] == true
end

local function refreshFriendCacheAsync(forceAllPlayers)
	task.spawn(function()
		local okPage, friendPages = pcall(function()
			return Players:GetFriendsAsync(LocalPlayer.UserId)
		end)
		if okPage and friendPages then
			while true do
				local okItems, items = pcall(function()
					return friendPages:GetCurrentPage()
				end)
				if okItems and typeof(items) == "table" then
					for _, info in ipairs(items) do
						if info and info.Id then
							friendCache[tonumber(info.Id)] = true
						end
					end
				end
				if friendPages.IsFinished then
					break
				end
				local okNext = pcall(function()
					friendPages:AdvanceToNextPageAsync()
				end)
				if not okNext then
					break
				end
			end
		end

		if forceAllPlayers then
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= LocalPlayer then
					querySingleFriendStatus(plr, true)
				end
			end
		end
	end)
end

refreshFriendCacheAsync(true)

local function isPlayerFriend(targetPlayer)
	if not targetPlayer or targetPlayer == LocalPlayer then
		return false
	end
	local uid = tonumber(targetPlayer.UserId)
	if uid and friendCache[uid] == true then
		return true
	end
	querySingleFriendStatus(targetPlayer, false)
	return uid and (friendCache[uid] == true) or false
end

-- ==========================================
-- [SAVE / LOAD SETTINGS]
-- ==========================================
local function colorFromRgbTable(tbl, fallback)
	if typeof(tbl) == "table" and #tbl >= 3 then
		local r = tonumber(tbl[1])
		local g = tonumber(tbl[2])
		local b = tonumber(tbl[3])
		if r and g and b then
			return Color3.fromRGB(
				math.clamp(r, 0, 255),
				math.clamp(g, 0, 255),
				math.clamp(b, 0, 255)
			)
		end
	end
	return fallback
end

local function saveEspSettings()
	pcall(function()
		if typeof(writefile) == "function" and typeof(HttpService.JSONEncode) == "function" then
			local payload = {
				AutoSave = autoSaveEnabled,
				ESPEnabled = autoSaveEnabled and espEnabled or false,
				PlayerHighlight = playerHighlightEnabled,
				PlayerHitbox = playerHitboxEnabled,
				ESPNPC = espNpcEnabled,
				NpcShowHealth = npcShowHealth,
				NpcShowOutline = npcShowOutline,
				NpcShowStuds = npcShowStuds,
				NpcSecretUseMeters = npcSecretUseMeters,
				ShowDefaultName = showDefaultName,
				ShowUsername = showUsername,
				ShowHealth = showHealth,
				ShowDistance = showDistance,
				ShowTracer = showTracer,
				BoldText = boldTextEnabled,
				DamageFlash = damageFlashEnabled,
				ShowFriends = showFriendsEnabled,
				ESPColor = { math.floor(espColor.R * 255), math.floor(espColor.G * 255), math.floor(espColor.B * 255) },
				NPCColor = { math.floor(npcColor.R * 255), math.floor(npcColor.G * 255), math.floor(npcColor.B * 255) },
				FriendsColor = { math.floor(friendsColor.R * 255), math.floor(friendsColor.G * 255), math.floor(friendsColor.B * 255) },
				HitboxColor = { math.floor(hitboxColor.R * 255), math.floor(hitboxColor.G * 255), math.floor(hitboxColor.B * 255) },
				TextColor = { math.floor(textColor.R * 255), math.floor(textColor.G * 255), math.floor(textColor.B * 255) },
				DistanceColor = { math.floor(distanceColor.R * 255), math.floor(distanceColor.G * 255), math.floor(distanceColor.B * 255) },
				TracerColor = { math.floor(tracerColor.R * 255), math.floor(tracerColor.G * 255), math.floor(tracerColor.B * 255) },
			}
			writefile(ESP_SAVE_FILE, HttpService:JSONEncode(payload))
		end
	end)
end

local function loadAllSettings()
	pcall(function()
		if typeof(isfile) == "function" and typeof(readfile) == "function" and isfile(SETTINGS_FILE) then
			local decoded = HttpService:JSONDecode(readfile(SETTINGS_FILE))
			if typeof(decoded) == "table" then
				autoSaveEnabled = (decoded.AutoSave == true)
				if typeof(decoded.HopMode) == "string" then
					for _, modeName in ipairs(HOP_MODES) do
						if modeName == decoded.HopMode then
							selectedHopMode = modeName
							break
						end
					end
				end
				if autoSaveEnabled then
					antiAfkEnabled = (decoded.AntiAfk == true)
					fpsPingHudEnabled = (decoded.FpsPingHud == true)
				else
					antiAfkEnabled = false
					fpsPingHudEnabled = false
				end
			end
		end

		if typeof(isfile) == "function" and typeof(readfile) == "function" and isfile(ESP_SAVE_FILE) then
			local decoded = HttpService:JSONDecode(readfile(ESP_SAVE_FILE))
			if typeof(decoded) == "table" then
				if decoded.AutoSave == true then
					autoSaveEnabled = true
				end
				if typeof(decoded.PlayerHighlight) == "boolean" then
					playerHighlightEnabled = decoded.PlayerHighlight
				end
				playerHitboxEnabled = (decoded.PlayerHitbox == true)
				espNpcEnabled = (decoded.ESPNPC == true)
				if typeof(decoded.NpcShowHealth) == "boolean" then
					npcShowHealth = decoded.NpcShowHealth
				end
				if typeof(decoded.NpcShowOutline) == "boolean" then
					npcShowOutline = decoded.NpcShowOutline
				end
				if typeof(decoded.NpcShowStuds) == "boolean" then
					npcShowStuds = decoded.NpcShowStuds
				end
				npcSecretUseMeters = (decoded.NpcSecretUseMeters == true)
				showDefaultName = (decoded.ShowDefaultName == true)
				showUsername = (decoded.ShowUsername == true)
				showHealth = (decoded.ShowHealth == true)
				showDistance = (decoded.ShowDistance == true)
				showTracer = (decoded.ShowTracer == true)
				if typeof(decoded.BoldText) == "boolean" then
					boldTextEnabled = decoded.BoldText
				end
				damageFlashEnabled = (decoded.DamageFlash == true)
				showFriendsEnabled = (decoded.ShowFriends == true)
				espColor = colorFromRgbTable(decoded.ESPColor, espColor)
				npcColor = colorFromRgbTable(decoded.NPCColor, npcColor)
				friendsColor = colorFromRgbTable(decoded.FriendsColor, friendsColor)
				hitboxColor = colorFromRgbTable(decoded.HitboxColor, hitboxColor)
				textColor = colorFromRgbTable(decoded.TextColor, textColor)
				distanceColor = colorFromRgbTable(decoded.DistanceColor, distanceColor)
				tracerColor = colorFromRgbTable(decoded.TracerColor, tracerColor)
				if autoSaveEnabled then
					espEnabled = (decoded.ESPEnabled == true)
				else
					espEnabled = false
				end
			end
		end
	end)
end

loadAllSettings()

local function saveAllSettings()
	saveEspSettings()
	pcall(function()
		if typeof(writefile) == "function" and typeof(HttpService.JSONEncode) == "function" then
			writefile(SETTINGS_FILE, HttpService:JSONEncode({
				AutoSave = autoSaveEnabled,
				AntiAfk = autoSaveEnabled and antiAfkEnabled or false,
				FpsPingHud = autoSaveEnabled and fpsPingHudEnabled or false,
				HopMode = selectedHopMode,
			}))
		end
	end)
end

local function triggerAutoSave()
	if autoSaveEnabled and not isCleanedUp then
		saveAllSettings()
	end
end

-- ==========================================
-- [COLOR & FORMATTING UTILITIES]
-- ==========================================
local function toHexColor(c)
	return string.format("#%02X%02X%02X", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255))
end

local function getHealthRatioColor(ratio)
	local r = math.clamp(ratio, 0, 1)
	if r >= 0.5 then
		local t = (r - 0.5) * 2
		return Color3.fromRGB(
			math.floor(255 + (70 - 255) * t),
			math.floor(220 + (235 - 220) * t),
			math.floor(75 + (110 - 75) * t)
		)
	else
		local t = r * 2
		return Color3.fromRGB(
			255,
			math.floor(65 + (220 - 65) * t),
			math.floor(65 + (75 - 65) * t)
		)
	end
end

local function formatStyledSegment(innerText, hexColor, alpha)
	local safeText = tostring(innerText or "")
	if boldTextEnabled then
		safeText = "<b>" .. safeText .. "</b>"
	end
	if hexColor then
		safeText = string.format('<font color="%s">%s</font>', hexColor, safeText)
	end
	if alpha ~= nil then
		local clampedAlpha = math.clamp(alpha, 0, 1)
		local transparency = 1 - clampedAlpha
		safeText = string.format('<font transparency="%.2f">%s</font>', transparency, safeText)
	end
	return safeText
end

-- ==========================================
-- [FRAMELESS FPS, PING & KB/S TELEMETRY]
-- ==========================================
statsHudGui = Instance.new("ScreenGui")
statsHudGui.Name = "LieoVTopStatsHUD"
statsHudGui.ResetOnSpawn = false
statsHudGui.IgnoreGuiInset = true
statsHudGui.Enabled = fpsPingHudEnabled
pcall(function()
	statsHudGui.Parent = getGuiParent()
end)

statsLabel = Instance.new("TextLabel")
statsLabel.Name = "FPSPingKBText"
statsLabel.AnchorPoint = Vector2.new(0.5, 0)
statsLabel.Position = UDim2.new(statsPosData.XScale, statsPosData.XOffset, statsPosData.YScale, statsPosData.YOffset)
statsLabel.Size = UDim2.new(0, 480, 0, 26)
statsLabel.BackgroundTransparency = 1
statsLabel.BorderSizePixel = 0
statsLabel.Font = Enum.Font.GothamBold
statsLabel.TextSize = 15
statsLabel.RichText = true
statsLabel.TextStrokeTransparency = 0.25
statsLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
statsLabel.Text = ""
statsLabel.Parent = statsHudGui

statsDragButton = Instance.new("TextButton")
statsDragButton.Name = "StatsDragHandle"
statsDragButton.Size = UDim2.new(1, 0, 1, 0)
statsDragButton.BackgroundTransparency = 1
statsDragButton.Text = ""
statsDragButton.AutoButtonColor = false
statsDragButton.Active = false
statsDragButton.Visible = false
statsDragButton.ZIndex = 5
statsDragButton.Parent = statsLabel

local draggingStats = false
local statsDragInput = nil
local statsDragStart = nil
local statsStartPos = nil

local function updateStatsDrag(input)
	if not draggingStats or not moveStatsTextEnabled or not statsDragStart or not statsStartPos then
		return
	end
	local delta = input.Position - statsDragStart
	local newXOffset = statsStartPos.X.Offset + delta.X
	local newYOffset = statsStartPos.Y.Offset + delta.Y
	statsLabel.Position = UDim2.new(statsStartPos.X.Scale, newXOffset, statsStartPos.Y.Scale, newYOffset)
	statsPosData.XScale = statsStartPos.X.Scale
	statsPosData.XOffset = newXOffset
	statsPosData.YScale = statsStartPos.Y.Scale
	statsPosData.YOffset = newYOffset
end

statsDragButton.InputBegan:Connect(function(input)
	if not moveStatsTextEnabled or not fpsPingHudEnabled then
		return
	end
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		draggingStats = true
		statsDragStart = input.Position
		statsStartPos = statsLabel.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				draggingStats = false
				saveStatsPosition()
			end
		end)
	end
end)

statsDragButton.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement then
		statsDragInput = input
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if input == statsDragInput and draggingStats then
		updateStatsDrag(input)
	end
end)

local function setMoveStatsTextMode(enabled)
	moveStatsTextEnabled = enabled
	draggingStats = false
	statsDragButton.Active = enabled
	statsDragButton.Visible = enabled
	if not enabled then
		saveStatsPosition()
	end
end

local function readPerfStatItem(name)
	local val = nil
	pcall(function()
		local perfFolder = Stats:FindFirstChild("PerformanceStats")
		if perfFolder then
			local item = perfFolder:FindFirstChild(name)
			if item and typeof(item.GetValue) == "function" then
				local v = item:GetValue()
				if typeof(v) == "number" and v >= 0 then
					val = v
				end
			end
		end
	end)
	return val
end

local function getSystemPingMs()
	local pingVal = nil
	pcall(function()
		local netStats = Stats.Network and Stats.Network.ServerStatsItem
		if netStats and netStats["Data Ping"] then
			local raw = netStats["Data Ping"]:GetValue()
			if typeof(raw) == "number" and raw > 0 then
				pingVal = raw
			end
		end
	end)
	if pingVal == nil then
		local perfPing = readPerfStatItem("Ping")
		if perfPing and perfPing > 0 then
			pingVal = perfPing
		end
	end
	if pingVal == nil then
		pcall(function()
			local pSec = LocalPlayer:GetNetworkPing()
			if typeof(pSec) == "number" and pSec > 0 then
				local ms = pSec * 1000
				pingVal = (ms < 5000) and ms or (pSec * 2000)
			end
		end)
	end
	return math.clamp(math.floor((pingVal or 0) + 0.5), 0, 9999)
end

local function getNetworkKbPerSec()
	local sentKb = 0
	local recvKb = 0
	pcall(function()
		local netStats = Stats.Network and Stats.Network.ServerStatsItem
		if netStats then
			if netStats["Sent KB/s"] then
				sentKb = tonumber(netStats["Sent KB/s"]:GetValue()) or 0
			elseif netStats["Total Sent KB/s"] then
				sentKb = tonumber(netStats["Total Sent KB/s"]:GetValue()) or 0
			end
			if netStats["Received KB/s"] then
				recvKb = tonumber(netStats["Received KB/s"]:GetValue()) or 0
			elseif netStats["Total Received KB/s"] then
				recvKb = tonumber(netStats["Total Received KB/s"]:GetValue()) or 0
			end
		end
	end)
	if sentKb <= 0 and recvKb <= 0 then
		local pSent = readPerfStatItem("Sent")
		local pRecv = readPerfStatItem("Received")
		if pSent then
			sentKb = pSent
		end
		if pRecv then
			recvKb = pRecv
		end
	end
	return math.clamp(math.max(0, sentKb + recvKb), 0, 999999)
end

local function getPingHexColor(pingMs)
	local t = math.clamp((pingMs - 40) / 210, 0, 1)
	local col = (t <= 0.5)
		and Color3.fromRGB(60, 235, 110):Lerp(Color3.fromRGB(255, 215, 55), t * 2)
		or Color3.fromRGB(255, 215, 55):Lerp(Color3.fromRGB(255, 59, 59), (t - 0.5) * 2)
	return toHexColor(col)
end

local function getFpsHexColor(fpsVal)
	local t = math.clamp((fpsVal - 15) / 45, 0, 1)
	local col = (t <= 0.5)
		and Color3.fromRGB(255, 59, 59):Lerp(Color3.fromRGB(255, 215, 55), t * 2)
		or Color3.fromRGB(255, 215, 55):Lerp(Color3.fromRGB(60, 235, 110), (t - 0.5) * 2)
	return toHexColor(col)
end

local function getKbHexColor(kbVal)
	local t = math.clamp(kbVal / 250, 0, 1)
	local col = (t <= 0.5)
		and Color3.fromRGB(60, 235, 110):Lerp(Color3.fromRGB(255, 215, 55), t * 2)
		or Color3.fromRGB(255, 215, 55):Lerp(Color3.fromRGB(255, 59, 59), (t - 0.5) * 2)
	return toHexColor(col)
end

local fpsSampleAccumulator = 0
local fpsFrameCounter = 0
local currentFpsValue = 60
local currentPingValue = 0
local currentKbValue = 0

hudStepConnection = RunService.RenderStepped:Connect(function(dt)
	if isCleanedUp then
		return
	end
	fpsFrameCounter += 1
	fpsSampleAccumulator += math.max(0, tonumber(dt) or 0)
	if fpsSampleAccumulator >= 0.25 then
		currentFpsValue = math.clamp(math.floor((fpsFrameCounter / fpsSampleAccumulator) + 0.5), 1, 999)
		currentPingValue = getSystemPingMs()
		currentKbValue = getNetworkKbPerSec()
		fpsFrameCounter = 0
		fpsSampleAccumulator = 0
	end

	statsHudGui.Enabled = fpsPingHudEnabled
	if fpsPingHudEnabled then
		statsLabel.Text = string.format(
			'<font color="%s"><b>FPS: %d</b></font><font color="#FFFFFF"><b>  |  </b></font><font color="%s"><b>Ping: %d ms</b></font><font color="#FFFFFF"><b>  |  </b></font><font color="%s"><b>KB/s: %.1f</b></font>',
			getFpsHexColor(currentFpsValue),
			currentFpsValue,
			getPingHexColor(currentPingValue),
			currentPingValue,
			getKbHexColor(currentKbValue),
			currentKbValue
		)
	end
end)

afkIdleConnection = LocalPlayer.Idled:Connect(function()
	if not antiAfkEnabled or isCleanedUp then
		return
	end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new(0, 0), workspace.CurrentCamera and workspace.CurrentCamera.CFrame or CFrame.new())
	end)
end)

-- ==========================================
-- [SEPARATE PLAYER INSPECTOR UI]
-- ==========================================
local function getPlayerLeaderboardText(plr)
	if not plr then
		return "Stats: N/A"
	end
	local leaderstats = plr:FindFirstChild("leaderstats")
	if not leaderstats then
		return "Leaderboard: None"
	end
	local items = {}
	for _, stat in ipairs(leaderstats:GetChildren()) do
		if stat:IsA("ValueBase") then
			table.insert(items, string.format("%s: %s", stat.Name, tostring(stat.Value)))
		end
	end
	if #items == 0 then
		return "Leaderboard: Empty"
	end
	return "Leaderboard:\n" .. table.concat(items, "\n")
end

local function createInspectorWindow()
	if inspectorGui then
		return
	end
	inspectorGui = Instance.new("ScreenGui")
	inspectorGui.Name = "LieoVPlayerInspectorUI"
	inspectorGui.ResetOnSpawn = false
	inspectorGui.IgnoreGuiInset = true
	inspectorGui.Enabled = false
	pcall(function()
		inspectorGui.Parent = getGuiParent()
	end)

	inspectorFrame = Instance.new("Frame")
	inspectorFrame.Name = "Card"
	inspectorFrame.AnchorPoint = Vector2.new(1, 0.5)
	inspectorFrame.Position = UDim2.new(1, -24, 0.5, 0)
	inspectorFrame.Size = UDim2.new(0, 270, 0, 250)
	inspectorFrame.BackgroundColor3 = Color3.fromRGB(22, 24, 30)
	inspectorFrame.BorderSizePixel = 0
	inspectorFrame.Parent = inspectorGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = inspectorFrame

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 90, 90)
	stroke.Thickness = 1.5
	stroke.Parent = inspectorFrame

	local headerLbl = Instance.new("TextLabel")
	headerLbl.Size = UDim2.new(1, -44, 0, 28)
	headerLbl.Position = UDim2.new(0, 12, 0, 6)
	headerLbl.BackgroundTransparency = 1
	headerLbl.TextXAlignment = Enum.TextXAlignment.Left
	headerLbl.Font = Enum.Font.GothamBold
	headerLbl.TextSize = 14
	headerLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	headerLbl.Text = "Player Profile"
	headerLbl.Parent = inspectorFrame

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.new(0, 26, 0, 26)
	closeBtn.Position = UDim2.new(1, -34, 0, 7)
	closeBtn.BackgroundColor3 = Color3.fromRGB(45, 48, 58)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 13
	closeBtn.TextColor3 = Color3.fromRGB(255, 110, 110)
	closeBtn.Text = "X"
	closeBtn.Parent = inspectorFrame

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = closeBtn

	inspectorAvatarImage = Instance.new("ImageLabel")
	inspectorAvatarImage.Size = UDim2.new(0, 64, 0, 64)
	inspectorAvatarImage.Position = UDim2.new(0, 12, 0, 42)
	inspectorAvatarImage.BackgroundColor3 = Color3.fromRGB(34, 37, 46)
	inspectorAvatarImage.BorderSizePixel = 0
	inspectorAvatarImage.Image = ""
	inspectorAvatarImage.Parent = inspectorFrame

	local avCorner = Instance.new("UICorner")
	avCorner.CornerRadius = UDim.new(0, 10)
	avCorner.Parent = inspectorAvatarImage

	inspectorNameLabel = Instance.new("TextLabel")
	inspectorNameLabel.Size = UDim2.new(1, -88, 0, 24)
	inspectorNameLabel.Position = UDim2.new(0, 84, 0, 44)
	inspectorNameLabel.BackgroundTransparency = 1
	inspectorNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	inspectorNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	inspectorNameLabel.Font = Enum.Font.GothamBold
	inspectorNameLabel.TextSize = 14
	inspectorNameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	inspectorNameLabel.Text = ""
	inspectorNameLabel.Parent = inspectorFrame

	inspectorUserLabel = Instance.new("TextLabel")
	inspectorUserLabel.Size = UDim2.new(1, -88, 0, 20)
	inspectorUserLabel.Position = UDim2.new(0, 84, 0, 68)
	inspectorUserLabel.BackgroundTransparency = 1
	inspectorUserLabel.TextXAlignment = Enum.TextXAlignment.Left
	inspectorUserLabel.TextTruncate = Enum.TextTruncate.AtEnd
	inspectorUserLabel.Font = Enum.Font.Gotham
	inspectorUserLabel.TextSize = 12
	inspectorUserLabel.TextColor3 = Color3.fromRGB(130, 215, 255)
	inspectorUserLabel.Text = ""
	inspectorUserLabel.Parent = inspectorFrame

	inspectorStatsLabel = Instance.new("TextLabel")
	inspectorStatsLabel.Size = UDim2.new(1, -24, 0, 124)
	inspectorStatsLabel.Position = UDim2.new(0, 12, 0, 116)
	inspectorStatsLabel.BackgroundColor3 = Color3.fromRGB(16, 18, 23)
	inspectorStatsLabel.BorderSizePixel = 0
	inspectorStatsLabel.TextXAlignment = Enum.TextXAlignment.Left
	inspectorStatsLabel.TextYAlignment = Enum.TextYAlignment.Top
	inspectorStatsLabel.TextWrapped = true
	inspectorStatsLabel.Font = Enum.Font.Gotham
	inspectorStatsLabel.TextSize = 12
	inspectorStatsLabel.TextColor3 = Color3.fromRGB(225, 230, 240)
	inspectorStatsLabel.Text = ""
	inspectorStatsLabel.Parent = inspectorFrame

	local statsCorner = Instance.new("UICorner")
	statsCorner.CornerRadius = UDim.new(0, 8)
	statsCorner.Parent = inspectorStatsLabel

	closeBtn.MouseButton1Click:Connect(function()
		pickedPlayer = nil
		if inspectorGui then
			inspectorGui.Enabled = false
		end
	end)
end

createInspectorWindow()

local function updateInspectorWindow()
	if isCleanedUp or not inspectorGui then
		return
	end
	if not pickedPlayer or pickedPlayer.Parent ~= Players or deletedPlayerIds[pickedPlayer.UserId] then
		inspectorGui.Enabled = false
		return
	end

	inspectorGui.Enabled = true
	inspectorNameLabel.Text = pickedPlayer.DisplayName
	inspectorUserLabel.Text = "@" .. pickedPlayer.Name
	inspectorStatsLabel.Text = getPlayerLeaderboardText(pickedPlayer)

	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(
				pickedPlayer.UserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size150x150
			)
		end)
		if ok and content and inspectorAvatarImage and pickedPlayer then
			inspectorAvatarImage.Image = content
		end
	end)
end

-- ==========================================
-- [PLAYER VISIBILITY / HARD DELETE ON CLIENT]
-- ==========================================
local function setCharacterClientVisibility(char, visible)
	if not char or not char.Parent then
		return
	end
	local uid = nil
	local plr = Players:GetPlayerFromCharacter(char)
	if plr then
		uid = plr.UserId
	end
	if uid and not visible then
		if not savedPlayerCharParts[uid] then
			savedPlayerCharParts[uid] = {}
		end
		for _, desc in ipairs(char:GetDescendants()) do
			if desc:IsA("BasePart") or desc:IsA("Decal") or desc:IsA("Texture") then
				if savedPlayerCharParts[uid][desc] == nil then
					savedPlayerCharParts[uid][desc] = {
						Transparency = desc.Transparency,
						LocalTransparencyModifier = desc:IsA("BasePart") and desc.LocalTransparencyModifier or nil,
						CanCollide = desc:IsA("BasePart") and desc.CanCollide or nil,
					}
				end
				desc.Transparency = 1
				if desc:IsA("BasePart") then
					desc.LocalTransparencyModifier = 1
					desc.CanCollide = false
				end
			elseif desc:IsA("BillboardGui") or desc:IsA("SurfaceGui") then
				desc.Enabled = false
			end
		end
	elseif uid and visible and savedPlayerCharParts[uid] then
		for inst, oldProps in pairs(savedPlayerCharParts[uid]) do
			if inst and inst.Parent then
				pcall(function()
					inst.Transparency = oldProps.Transparency
					if inst:IsA("BasePart") then
						if oldProps.LocalTransparencyModifier ~= nil then
							inst.LocalTransparencyModifier = oldProps.LocalTransparencyModifier
						end
						if oldProps.CanCollide ~= nil then
							inst.CanCollide = oldProps.CanCollide
						end
					end
				end)
			end
		end
		savedPlayerCharParts[uid] = nil
	end
end

-- ==========================================
-- [NPC & PLAYER DETECTION HELPERS]
-- ==========================================
local function isNpcModel(model)
	if not model or not model:IsA("Model") then
		return false
	end
	if Players:GetPlayerFromCharacter(model) then
		return false
	end
	if LocalPlayer.Character and model == LocalPlayer.Character then
		return false
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head") or model:FindFirstChildWhichIsA("BasePart")
	return (hum ~= nil and root ~= nil)
end

local function shouldShowEspForPlayer(targetPlayer)
	if not targetPlayer or targetPlayer == LocalPlayer or isCleanedUp then
		return false
	end
	if deletedPlayerIds[targetPlayer.UserId] then
		return false
	end
	if espEnabled or pickSelectionActive then
		return true
	end
	return false
end

local function hasAnyActiveEsp()
	if isCleanedUp then
		return false
	end
	if espEnabled or pickSelectionActive then
		return true
	end
	return false
end

local function syncDefaultNameForHumanoid(humanoid)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local char = humanoid.Parent
	local ownerPlayer = char and Players:GetPlayerFromCharacter(char)
	local hideDefault = false
	if ownerPlayer then
		if deletedPlayerIds[ownerPlayer.UserId] then
			hideDefault = true
		else
			hideDefault = shouldShowEspForPlayer(ownerPlayer) and not showDefaultName
		end
	elseif espEnabled and espNpcEnabled and char and isNpcModel(char) then
		hideDefault = not showDefaultName
	end

	pcall(function()
		if savedDisplayDistanceTypes[humanoid] == nil then
			savedDisplayDistanceTypes[humanoid] = humanoid.DisplayDistanceType
		end

		if hideDefault then
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		else
			local originalType = savedDisplayDistanceTypes[humanoid]
			if originalType and originalType ~= Enum.HumanoidDisplayDistanceType.None then
				humanoid.DisplayDistanceType = originalType
			else
				humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
			end
		end
	end)
end

local function syncAllPlayersDefaultNames()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Character then
			local hum = plr.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				syncDefaultNameForHumanoid(hum)
			end
		end
	end
end

local function destroyEspEntry(key)
	local entry = espEntries[key]
	if entry then
		if entry.highlight then
			pcall(function()
				entry.highlight:Destroy()
			end)
		end
		if entry.hitbox then
			pcall(function()
				entry.hitbox:Destroy()
			end)
		end
		if entry.billboard then
			pcall(function()
				entry.billboard:Destroy()
			end)
		end
		if entry.tracerFrame then
			pcall(function()
				entry.tracerFrame:Destroy()
			end)
		end
		if entry.model then
			local hum = entry.model:FindFirstChildOfClass("Humanoid")
			if hum then
				pcall(function()
					local orig = savedDisplayDistanceTypes[hum]
					hum.DisplayDistanceType = (orig and orig ~= Enum.HumanoidDisplayDistanceType.None)
						and orig
						or Enum.HumanoidDisplayDistanceType.Viewer
				end)
			end
		end
		espEntries[key] = nil
	end
end

local function destroyPlayerEsp(targetPlayer)
	if targetPlayer then
		destroyEspEntry("PLR_" .. tostring(targetPlayer.UserId))
	end
end

local function clearAllEsp()
	for key in pairs(espEntries) do
		destroyEspEntry(key)
	end
	syncAllPlayersDefaultNames()
	if espContainerGui then
		espContainerGui.Enabled = false
	end
end

-- ==========================================
-- [TARGET PICK & DELETE ACTIONS]
-- ==========================================
local function refreshTargetTabStatus()
	if not targetStatusParagraph then
		return
	end
	local statusLine = pickSelectionActive
		and "Pick Mode: ON (All players RED — click a player to open separate profile UI)"
		or "Pick Mode: OFF"
	local targetLine = (pickedPlayer and pickedPlayer.Parent == Players)
		and string.format("Selected: %s (@%s)", pickedPlayer.DisplayName, pickedPlayer.Name)
		or "Selected: None"
	local tagLine = "Tag Input: " .. (customPlayerTagText ~= "" and ("[" .. customPlayerTagText .. "]") or "Empty")
	pcall(function()
		targetStatusParagraph:Set({
			Title = "Target Status",
			Content = statusLine .. "\n" .. targetLine .. "\n" .. tagLine,
		})
	end)
end

local function startPickMode()
	pickSelectionActive = true
	refreshTargetTabStatus()
	Rayfield:Notify({
		Title = "Pick Mode",
		Content = "All players turned RED. Tap/click a player to open their profile UI.",
		Duration = 3,
		Image = 4483345998,
	})
end

local function closePickMode()
	pickSelectionActive = false
	pickedPlayer = nil
	if inspectorGui then
		inspectorGui.Enabled = false
	end
	refreshTargetTabStatus()
	Rayfield:Notify({
		Title = "Pick Mode",
		Content = "Pick mode closed. Red highlights removed and selection disabled.",
		Duration = 3,
		Image = 4483345998,
	})
end

local function deletePickedPlayerEsp()
	if not pickedPlayer or pickedPlayer.Parent ~= Players then
		Rayfield:Notify({
			Title = "Delete Player",
			Content = "Select a player first before deleting.",
			Duration = 2.5,
			Image = 4483345998,
		})
		return
	end

	local target = pickedPlayer
	local uid = target.UserId
	deletedPlayerIds[uid] = true
	destroyPlayerEsp(target)
	if target.Character then
		setCharacterClientVisibility(target.Character, false)
	end
	pickedPlayer = nil
	if inspectorGui then
		inspectorGui.Enabled = false
	end
	refreshTargetTabStatus()

	Rayfield:Notify({
		Title = "Delete Player",
		Content = string.format("%s (@%s) has been removed.", target.DisplayName, target.Name),
		Duration = 3,
		Image = 4483345998,
	})
end

local function applyTagToPickedPlayer()
	if not pickedPlayer or pickedPlayer.Parent ~= Players then
		Rayfield:Notify({
			Title = "Player Tag",
			Content = "Select a player first before setting a tag.",
			Duration = 2.5,
			Image = 4483345998,
		})
		return
	end
	local cleanedTag = string.match(tostring(customPlayerTagText or ""), "^%s*(.-)%s*$") or ""
	if cleanedTag == "" then
		customPlayerTags[pickedPlayer.UserId] = nil
	else
		customPlayerTags[pickedPlayer.UserId] = cleanedTag
	end
	refreshTargetTabStatus()
	Rayfield:Notify({
		Title = "Player Tag",
		Content = cleanedTag ~= ""
			and string.format("Tag [%s] added above %s.", cleanedTag, pickedPlayer.DisplayName)
			or string.format("Cleared tag for %s.", pickedPlayer.DisplayName),
		Duration = 3,
		Image = 4483345998,
	})
end

do
	local clickConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if isCleanedUp or not pickSelectionActive then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local cam = workspace.CurrentCamera or Camera
			if not cam then
				return
			end
			local ray = cam:ViewportPointToRay(input.Position.X, input.Position.Y)
			local rayParams = RaycastParams.new()
			rayParams.FilterType = Enum.RaycastFilterType.Exclude
			if LocalPlayer.Character then
				rayParams.FilterDescendantsInstances = { LocalPlayer.Character }
			end
			local result = workspace:Raycast(ray.Origin, ray.Direction * 1500, rayParams)
			if result and result.Instance then
				local hitModel = result.Instance:FindFirstAncestorOfClass("Model")
				local hitPlr = hitModel and Players:GetPlayerFromCharacter(hitModel)
				if hitPlr and hitPlr ~= LocalPlayer and not deletedPlayerIds[hitPlr.UserId] then
					pickedPlayer = hitPlr
					updateInspectorWindow()
					refreshTargetTabStatus()
				end
			end
		end
	end)
	table.insert(activeConnections, clickConn)
end

-- ==========================================
-- [ESP ENTRY BUILDER FOR PLAYERS & NPCS]
-- ==========================================
local function ensureEspEntry(key, meta)
	if isCleanedUp then
		return nil
	end
	local model = meta.model
	if not model or not model.Parent then
		return nil
	end
	local head = model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart") or model:FindFirstChildWhichIsA("BasePart")
	if not head then
		return nil
	end

	local entry = espEntries[key]
	if not entry then
		entry = {
			key = key,
			targetType = meta.targetType,
			player = meta.player,
			model = model,
			distAlpha = 1,
			lastHp = nil,
			flashColor = espColor,
			flashAlpha = 0,
			friendPulseClock = 0,
		}
		espEntries[key] = entry
	else
		entry.targetType = meta.targetType
		entry.player = meta.player
		entry.model = model
	end

	local isNpc = (meta.targetType == "NPC")
	local useHighlight = isNpc and (espEnabled and espNpcEnabled and npcShowOutline)
		or ((not isNpc) and (pickSelectionActive or (espEnabled and playerHighlightEnabled)))

	if useHighlight then
		local baseOutline = isNpc and npcColor or (pickSelectionActive and COLOR_PICK_RED or espColor)
		if not entry.highlight or entry.highlight.Parent ~= model then
			if entry.highlight then
				pcall(function()
					entry.highlight:Destroy()
				end)
			end
			local hl = Instance.new("Highlight")
			hl.Name = "LieoVHighlight"
			hl.Adornee = model
			hl.FillTransparency = 0.85
			hl.OutlineTransparency = 0
			hl.FillColor = baseOutline
			hl.OutlineColor = baseOutline
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.Parent = model
			entry.highlight = hl
		end
	elseif entry.highlight then
		pcall(function()
			entry.highlight:Destroy()
		end)
		entry.highlight = nil
	end

	local useHitbox = (not isNpc) and espEnabled and playerHitboxEnabled
	local rootPart = model:FindFirstChild("HumanoidRootPart") or head
	if useHitbox and rootPart then
		if not entry.hitbox or not entry.hitbox.Parent then
			if entry.hitbox then
				pcall(function()
					entry.hitbox:Destroy()
				end)
			end
			local box = Instance.new("BoxHandleAdornment")
			box.Name = "LieoVHitbox"
			box.Adornee = rootPart
			box.AlwaysOnTop = true
			box.ZIndex = 2
			box.Size = Vector3.new(4, 5.5, 3)
			box.Color3 = hitboxColor
			box.Transparency = 0.65
			box.Parent = getGuiParent()
			entry.hitbox = box
		else
			entry.hitbox.Adornee = rootPart
			entry.hitbox.Color3 = hitboxColor
		end
	elseif entry.hitbox then
		pcall(function()
			entry.hitbox:Destroy()
		end)
		entry.hitbox = nil
	end

	if not entry.billboard or not entry.billboard.Parent then
		if entry.billboard then
			pcall(function()
				entry.billboard:Destroy()
			end)
		end
		local bb = Instance.new("BillboardGui")
		bb.Name = "LieoVESPTag"
		bb.Adornee = head
		bb.Size = UDim2.new(0, 260, 0, 86)
		bb.StudsOffset = Vector3.new(0, TAG_STUD_HEIGHT, 0)
		bb.AlwaysOnTop = true
		bb.Parent = getGuiParent()

		local lbl = Instance.new("TextLabel")
		lbl.Name = "InfoLabel"
		lbl.Size = UDim2.new(1, 0, 1, 0)
		lbl.BackgroundTransparency = 1
		lbl.TextWrapped = true
		lbl.Font = boldTextEnabled and Enum.Font.GothamBold or Enum.Font.Gotham
		lbl.TextSize = 13
		lbl.TextColor3 = textColor
		lbl.TextStrokeTransparency = 0.25
		lbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		lbl.RichText = true
		lbl.Parent = bb

		entry.billboard = bb
		entry.label = lbl
	else
		entry.billboard.Adornee = head
		entry.billboard.StudsOffset = Vector3.new(0, TAG_STUD_HEIGHT, 0)
		if entry.label then
			entry.label.Font = boldTextEnabled and Enum.Font.GothamBold or Enum.Font.Gotham
		end
	end

	if espEnabled and showTracer then
		if not entry.tracerFrame or not entry.tracerFrame.Parent then
			if entry.tracerFrame then
				pcall(function()
					entry.tracerFrame:Destroy()
				end)
			end
			local line = Instance.new("Frame")
			line.Name = "TracerLine"
			line.AnchorPoint = Vector2.new(0.5, 0.5)
			line.BorderSizePixel = 0
			line.BackgroundColor3 = tracerColor
			line.Visible = false
			line.Parent = espContainerGui
			entry.tracerFrame = line
		else
			entry.tracerFrame.BackgroundColor3 = tracerColor
		end
	elseif entry.tracerFrame then
		entry.tracerFrame.Visible = false
	end

	return entry
end

local function renderSingleTargetEntry(entry, meta, deltaTime, cam, myRoot, textHex, friendNameHex, distHex, userHex, npcHex)
	local char = meta.model
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChildWhichIsA("BasePart"))
	if not char or not humanoid or not root then
		destroyEspEntry(entry.key)
		return
	end

	syncDefaultNameForHumanoid(humanoid)

	local isNpc = (meta.targetType == "NPC")
	local isInFrontOfCamera = true
	if cam then
		local toTarget = root.Position - cam.CFrame.Position
		if toTarget.Magnitude > 0.001 then
			isInFrontOfCamera = (cam.CFrame.LookVector:Dot(toTarget.Unit) >= FRONT_FOV_DOT_THRESHOLD)
		end
	end

	if not isInFrontOfCamera then
		if entry.highlight then
			entry.highlight.Enabled = false
		end
		if entry.hitbox then
			entry.hitbox.Visible = false
		end
		if entry.billboard then
			entry.billboard.Enabled = false
		end
		if entry.tracerFrame then
			entry.tracerFrame.Visible = false
		end
		return
	end

	if entry.highlight then
		entry.highlight.Enabled = true
	end
	if entry.hitbox then
		entry.hitbox.Visible = true
	end
	if entry.billboard then
		entry.billboard.Enabled = true
	end

	local isFriend = (not isNpc) and espEnabled and showFriendsEnabled and isPlayerFriend(meta.player)
	local isPicked = (not isNpc) and (pickedPlayer == meta.player)
	local baseOutline = isNpc and npcColor or (pickSelectionActive and COLOR_PICK_RED or (isFriend and friendsColor or espColor))

	local curHp = math.max(0, tonumber(humanoid.Health) or 0)
	if entry.lastHp == nil then
		entry.lastHp = curHp
	elseif math.abs(curHp - entry.lastHp) > 0.05 then
		if espEnabled and damageFlashEnabled then
			if curHp < entry.lastHp then
				entry.flashColor = COLOR_DAMAGE_FLASH
				entry.flashAlpha = 1
			elseif curHp > entry.lastHp then
				entry.flashColor = COLOR_HEAL_FLASH
				entry.flashAlpha = 1
			end
		end
		entry.lastHp = curHp
	end

	if not (espEnabled and damageFlashEnabled) then
		entry.flashAlpha = 0
	elseif (entry.flashAlpha or 0) > 0 then
		entry.flashAlpha = math.max(0, entry.flashAlpha - deltaTime * 2.2)
	end

	if isFriend then
		entry.friendPulseClock = (entry.friendPulseClock or 0) + deltaTime * 4.5
	else
		entry.friendPulseClock = 0
	end

	if entry.highlight then
		local activeOutlineColor = baseOutline
		if (entry.flashAlpha or 0) > 0.01 then
			activeOutlineColor = baseOutline:Lerp(entry.flashColor or baseOutline, entry.flashAlpha)
		elseif isFriend and not pickSelectionActive then
			local wave = (math.sin(entry.friendPulseClock) + 1) * 0.5
			local friendBrightColor = friendsColor:Lerp(Color3.fromRGB(255, 255, 255), 0.35)
			activeOutlineColor = friendsColor:Lerp(friendBrightColor, wave)
			entry.highlight.FillTransparency = 0.88 - (wave * 0.14)
			entry.highlight.OutlineTransparency = 0.05 * (1 - wave)
		else
			entry.highlight.FillTransparency = pickSelectionActive and 0.72 or 0.85
			entry.highlight.OutlineTransparency = 0
		end
		entry.highlight.OutlineColor = activeOutlineColor
		entry.highlight.FillColor = activeOutlineColor
	end

	if entry.hitbox then
		entry.hitbox.Color3 = isPicked and COLOR_SELECTED_TARGET or hitboxColor
	end

	if entry.label then
		local distStuds = myRoot and (root.Position - myRoot.Position).Magnitude or 0
		local distMeters = distStuds / STUDS_PER_METER

		local targetAlpha = (distMeters < PROXIMITY_HIDE_METERS) and 0 or 1
		local currentAlpha = tonumber(entry.distAlpha) or 1
		currentAlpha = currentAlpha + (targetAlpha - currentAlpha) * math.clamp(deltaTime * 10, 0, 1)
		if math.abs(targetAlpha - currentAlpha) < 0.01 then
			currentAlpha = targetAlpha
		end
		entry.distAlpha = currentAlpha

		local lines = {}
		if not isNpc and meta.player then
			local customTag = customPlayerTags[meta.player.UserId]
			if customTag and customTag ~= "" then
				table.insert(lines, formatStyledSegment("[" .. customTag .. "]", toHexColor(COLOR_SELECTED_TARGET), nil))
			end
		end

		local titleText = isNpc and (humanoid.DisplayName ~= "" and humanoid.DisplayName or char.Name) or meta.player.DisplayName
		if isNpc then
			titleText = "[NPC] " .. titleText
		elseif isPicked then
			titleText = "[SELECTED] " .. titleText
		end
		local activeNameHex = isNpc and npcHex or (pickSelectionActive and toHexColor(COLOR_PICK_RED) or (isFriend and friendNameHex or textHex))
		table.insert(lines, formatStyledSegment(titleText, activeNameHex, nil))

		if (not isNpc) and espEnabled and showUsername and meta.player then
			table.insert(lines, formatStyledSegment("@" .. meta.player.Name, userHex, nil))
		end

		local metaSegs = {}
		local canShowHp = isNpc and (espEnabled and espNpcEnabled and npcShowHealth) or (espEnabled and showHealth)
		if canShowHp then
			local maxHp = math.max(1, tonumber(humanoid.MaxHealth) or 100)
			local hpRatio = math.clamp(curHp / maxHp, 0, 1)
			local hpPct = math.floor(hpRatio * 100)
			local hpHex = toHexColor(getHealthRatioColor(hpRatio))
			table.insert(metaSegs, formatStyledSegment(string.format("HP: %d%%", hpPct), hpHex, nil))
		end

		if isNpc then
			if espEnabled and espNpcEnabled and npcShowStuds and currentAlpha > 0.01 then
				if npcSecretUseMeters then
					table.insert(metaSegs, formatStyledSegment(string.format("%.1fm", distMeters), distHex, currentAlpha))
				else
					table.insert(metaSegs, formatStyledSegment(string.format("%.0f studs", distStuds), distHex, currentAlpha))
				end
			end
		else
			if espEnabled and showDistance and currentAlpha > 0.01 then
				table.insert(metaSegs, formatStyledSegment(string.format("%.1fm", distMeters), distHex, currentAlpha))
			end
		end

		if #metaSegs > 0 then
			table.insert(lines, table.concat(metaSegs, formatStyledSegment(" | ", textHex, nil)))
		end

		entry.label.Text = table.concat(lines, "\n")
	end

	if entry.tracerFrame and espEnabled and showTracer and cam then
		local screenPos, onScreen = cam:WorldToViewportPoint(root.Position)
		if onScreen and screenPos.Z > 0 then
			local viewportSize = cam.ViewportSize
			local startPt = Vector2.new(viewportSize.X * 0.5, viewportSize.Y * 0.85)
			local endPt = Vector2.new(screenPos.X, screenPos.Y)
			local delta = endPt - startPt
			local dist = delta.Magnitude
			if dist > 2 then
				entry.tracerFrame.Visible = true
				entry.tracerFrame.BackgroundColor3 = tracerColor
				entry.tracerFrame.Size = UDim2.new(0, dist, 0, 2)
				entry.tracerFrame.Position = UDim2.new(0, (startPt.X + endPt.X) * 0.5, 0, (startPt.Y + endPt.Y) * 0.5)
				entry.tracerFrame.Rotation = math.deg(math.atan2(delta.Y, delta.X))
			else
				entry.tracerFrame.Visible = false
			end
		else
			entry.tracerFrame.Visible = false
		end
	elseif entry.tracerFrame then
		entry.tracerFrame.Visible = false
	end
end

local function updateEspFrame(dt)
	if not hasAnyActiveEsp() or isCleanedUp then
		if espContainerGui then
			espContainerGui.Enabled = false
		end
		return
	end

	local deltaTime = math.clamp(tonumber(dt) or 0.016, 0.001, 0.1)
	espContainerGui.Enabled = (espEnabled and showTracer)
	local cam = workspace.CurrentCamera or Camera
	local myChar = LocalPlayer.Character
	local myRoot = myChar and (myChar:FindFirstChild("HumanoidRootPart") or myChar:FindFirstChildWhichIsA("BasePart"))

	local textHex = toHexColor(textColor)
	local friendNameHex = toHexColor(friendsColor)
	local distHex = toHexColor(distanceColor)
	local userHex = toHexColor(usernameColor)
	local npcHex = toHexColor(npcColor)

	local activeKeys = {}

	-- 1. Players
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and shouldShowEspForPlayer(plr) then
			local key = "PLR_" .. tostring(plr.UserId)
			activeKeys[key] = true
			local entry = ensureEspEntry(key, {
				targetType = "PLAYER",
				player = plr,
				model = plr.Character,
			})
			if entry then
				renderSingleTargetEntry(entry, {
					targetType = "PLAYER",
					player = plr,
					model = plr.Character,
				}, deltaTime, cam, myRoot, textHex, friendNameHex, distHex, userHex, npcHex)
			end
		end
	end

	-- 2. NPCs (when ESP & ESP NPC are active)
	if espEnabled and espNpcEnabled then
		for _, inst in ipairs(workspace:GetDescendants()) do
			if inst:IsA("Model") and isNpcModel(inst) then
				local key = "NPC_" .. tostring(inst:GetDebugId())
				activeKeys[key] = true
				local entry = ensureEspEntry(key, {
					targetType = "NPC",
					player = nil,
					model = inst,
				})
				if entry then
					renderSingleTargetEntry(entry, {
						targetType = "NPC",
						player = nil,
						model = inst,
					}, deltaTime, cam, myRoot, textHex, friendNameHex, distHex, userHex, npcHex)
				end
			end
		end
	end

	for key in pairs(espEntries) do
		if not activeKeys[key] then
			destroyEspEntry(key)
		end
	end
end

local function startEspLoop()
	if renderConnection then
		return
	end
	renderConnection = RunService.RenderStepped:Connect(function(dt)
		updateEspFrame(dt)
	end)
end

local function stopEspLoopIfIdle()
	if hasAnyActiveEsp() then
		return
	end
	if renderConnection then
		renderConnection:Disconnect()
		renderConnection = nil
	end
	clearAllEsp()
end

local function setEspEnabled(enabled)
	espEnabled = enabled
	setOptionsControlsVisible(espEnabled)
	syncAllPlayersDefaultNames()
	if showFriendsEnabled then
		refreshFriendCacheAsync(true)
	end
	if hasAnyActiveEsp() then
		startEspLoop()
		updateEspFrame(0.016)
	else
		stopEspLoopIfIdle()
	end
end

-- ==========================================
-- [LIVE SERVER LISTS & HOME OVERVIEW]
-- ==========================================
local function buildServerSignature()
	local parts = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local isFr = isPlayerFriend(plr) and "1" or "0"
		local isDel = deletedPlayerIds[plr.UserId] and "1" or "0"
		local tagStr = customPlayerTags[plr.UserId] or ""
		table.insert(parts, tostring(plr.UserId) .. ":" .. tostring(plr.Name) .. ":" .. tostring(plr.DisplayName) .. ":" .. isFr .. ":" .. isDel .. ":" .. tagStr)
	end
	return table.concat(parts, "|") .. "|" .. tostring(espEnabled) .. "|" .. tostring(espNpcEnabled) .. "|" .. tostring(pickSelectionActive)
end

local function buildSecretServerSummary()
	local allPlayers = Players:GetPlayers()
	local maxCount = Players.MaxPlayers > 0 and Players.MaxPlayers or #allPlayers
	local lines = {
		string.format("Total Players: %d/%d | Auto-Sync: ON", #allPlayers, maxCount)
	}
	for i, plr in ipairs(allPlayers) do
		local tag = (plr == LocalPlayer) and " [You]" or ""
		table.insert(lines, string.format("%d. %s (@%s)%s", i, plr.DisplayName, plr.Name, tag))
	end
	return table.concat(lines, "\n")
end

local function buildServerFriendsText()
	local friends = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and isPlayerFriend(plr) then
			table.insert(friends, string.format("%s (@%s)", plr.DisplayName, plr.Name))
		end
	end
	if #friends == 0 then
		return "Friends in Server: 0\nNone"
	end
	local lines = {
		string.format("Friends in Server: %d", #friends)
	}
	for idx, fText in ipairs(friends) do
		table.insert(lines, string.format("%d. %s", idx, fText))
	end
	return table.concat(lines, "\n")
end

local function buildHomeOverviewText()
	local totalPlayers = #Players:GetPlayers()
	local maxPlayers = Players.MaxPlayers > 0 and Players.MaxPlayers or totalPlayers
	local espState = espEnabled and "ON" or "OFF"
	local npcState = espNpcEnabled and "ON" or "OFF"
	return string.format(
		"Welcome, %s (@%s)\nESP Status: %s | NPC ESP: %s\nServer Players: %d/%d | Place ID: %d",
		LocalPlayer.DisplayName,
		LocalPlayer.Name,
		espState,
		npcState,
		totalPlayers,
		maxPlayers,
		game.PlaceId
	)
end

local function refreshServerDataUI()
	if isCleanedUp then
		return
	end
	local sig = buildServerSignature()
	if sig == lastServerSignature then
		return
	end
	lastServerSignature = sig

	if homeStatusParagraph then
		pcall(function()
			homeStatusParagraph:Set({
				Title = "Session Overview",
				Content = buildHomeOverviewText(),
			})
		end)
	end

	if serverPlayersParagraph then
		pcall(function()
			serverPlayersParagraph:Set({
				Title = "All Players",
				Content = buildSecretServerSummary(),
			})
		end)
	end

	if serverFriendsParagraph then
		pcall(function()
			serverFriendsParagraph:Set({
				Title = "Friends List",
				Content = buildServerFriendsText(),
			})
		end)
	end

	updateInspectorWindow()
	refreshTargetTabStatus()
end

-- ==========================================
-- [SERVER HOP / REJOIN / EXIT / CONSOLE]
-- ==========================================
local function getRelaunchSnippet()
	return string.format([[
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		local Players = game:GetService("Players")
		if not Players.LocalPlayer then
			Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
		end
		task.wait(1.2)
		pcall(function()
			loadstring(game:HttpGet(%q))()
		end)
	]], SCRIPT_SOURCE_URL)
end

local function queueAutoLaunchScript()
	pcall(function()
		if typeof(writefile) == "function" and typeof(HttpService.JSONEncode) == "function" then
			writefile(AUTO_RELAUNCH_FILE, HttpService:JSONEncode({
				Enabled = true,
				PlaceId = game.PlaceId,
				Time = os.time(),
			}))
		end
	end)

	local snippet = getRelaunchSnippet()
	local targets = {}
	if typeof(queue_on_teleport) == "function" then
		table.insert(targets, queue_on_teleport)
	end
	if typeof(syn) == "table" and typeof(syn.queue_on_teleport) == "function" then
		table.insert(targets, syn.queue_on_teleport)
	end
	if typeof(fluxus) == "table" and typeof(fluxus.queue_on_teleport) == "function" then
		table.insert(targets, fluxus.queue_on_teleport)
	end
	if typeof(getgenv) == "function" then
		local okEnv, env = pcall(getgenv)
		if okEnv and typeof(env) == "table" and typeof(env.queue_on_teleport) == "function" then
			table.insert(targets, env.queue_on_teleport)
		end
	end

	for _, fn in ipairs(targets) do
		pcall(fn, snippet)
	end
end

local function pickServerByMode(servers, currentJobId, mode)
	local candidates = {}
	for _, srv in ipairs(servers) do
		if typeof(srv) == "table" and srv.id and tostring(srv.id) ~= tostring(currentJobId) then
			local playing = tonumber(srv.playing) or 0
			local maxPlr = tonumber(srv.maxPlayers) or 0
			if maxPlr > 0 and playing < maxPlr then
				table.insert(candidates, {
					id = tostring(srv.id),
					playing = playing,
					maxPlayers = maxPlr,
					ping = tonumber(srv.ping) or 9999,
				})
			end
		end
	end

	if #candidates == 0 then
		return nil
	end

	if mode == "Lowest Players" then
		table.sort(candidates, function(a, b)
			if a.playing == b.playing then
				return a.ping < b.ping
			end
			return a.playing < b.playing
		end)
		return candidates[1].id
	elseif mode == "Highest Players" then
		table.sort(candidates, function(a, b)
			if a.playing == b.playing then
				return a.ping < b.ping
			end
			return a.playing > b.playing
		end)
		return candidates[1].id
	elseif mode == "Balanced Server" then
		table.sort(candidates, function(a, b)
			local ratioA = math.abs((a.playing / a.maxPlayers) - 0.65)
			local ratioB = math.abs((b.playing / b.maxPlayers) - 0.65)
			if ratioA == ratioB then
				return a.ping < b.ping
			end
			return ratioA < ratioB
		end)
		return candidates[1].id
	elseif mode == "Highest Ping" then
		table.sort(candidates, function(a, b)
			return a.ping > b.ping
		end)
		return candidates[1].id
	elseif mode == "Lowest Ping" then
		table.sort(candidates, function(a, b)
			return a.ping < b.ping
		end)
		return candidates[1].id
	end

	return candidates[math.random(1, #candidates)].id
end

local function hopServer()
	queueAutoLaunchScript()
	Rayfield:Notify({
		Title = "Server Hop",
		Content = "Searching server by mode: " .. tostring(selectedHopMode),
		Duration = 3,
		Image = 4483345998,
	})

	task.spawn(function()
		local placeId = game.PlaceId
		local currentJobId = tostring(game.JobId)
		local collected = {}
		local cursor = ""

		for _ = 1, 5 do
			local url = string.format(
				"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Desc&limit=100%s",
				placeId,
				cursor ~= "" and ("&cursor=" .. cursor) or ""
			)
			local okReq, raw = pcall(function()
				return game:HttpGet(url)
			end)
			if not okReq or not raw then
				break
			end
			local okDec, decoded = pcall(function()
				return HttpService:JSONDecode(raw)
			end)
			if not okDec or typeof(decoded) ~= "table" or typeof(decoded.data) ~= "table" then
				break
			end
			for _, item in ipairs(decoded.data) do
				table.insert(collected, item)
			end
			if decoded.nextPageCursor and tostring(decoded.nextPageCursor) ~= "" then
				cursor = tostring(decoded.nextPageCursor)
			else
				break
			end
		end

		local chosenId = pickServerByMode(collected, currentJobId, selectedHopMode)
		if chosenId then
			pcall(function()
				TeleportService:TeleportToPlaceInstance(placeId, chosenId, LocalPlayer)
			end)
		else
			pcall(function()
				TeleportService:Teleport(placeId, LocalPlayer)
			end)
		end
	end)
end

local function rejoinServer()
	queueAutoLaunchScript()
	Rayfield:Notify({
		Title = "Rejoin Server",
		Content = "Rejoining current server...",
		Duration = 3,
		Image = 4483345998,
	})
	task.spawn(function()
		local ok = pcall(function()
			if game.JobId and tostring(game.JobId) ~= "" then
				TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
			else
				TeleportService:Teleport(game.PlaceId, LocalPlayer)
			end
		end)
		if not ok then
			pcall(function()
				TeleportService:Teleport(game.PlaceId, LocalPlayer)
			end)
		end
	end)
end

local function exitGame()
	pcall(function()
		game:Shutdown()
	end)
	task.delay(0.15, function()
		pcall(function()
			LocalPlayer:Kick("Exited game via LieoV ESP.")
		end)
	end)
end

local function openRobloxConsole()
	local opened = false
	pcall(function()
		StarterGui:SetCore("DevConsoleVisible", true)
		opened = true
	end)
	if not opened then
		pcall(function()
			local core = CoreGui
			local devConsole = core and core:FindFirstChild("DevConsoleMaster")
			if devConsole then
				local mainWindow = devConsole:FindFirstChild("MainWindow")
				if mainWindow and mainWindow:IsA("GuiObject") then
					mainWindow.Visible = true
				end
				if devConsole:IsA("ScreenGui") then
					devConsole.Enabled = true
				end
				opened = true
			end
		end)
	end
	Rayfield:Notify({
		Title = "Roblox Console",
		Content = opened and "Opened Roblox Developer Console." or "Unable to open Roblox Console on this client.",
		Duration = 2.5,
		Image = 4483345998,
	})
end

-- ==========================================
-- [PLAYER EVENTS, AUTO FRIEND SYNC & CLEANUP]
-- ==========================================
local function bindPlayerTracking(plr)
	if not plr or plr == LocalPlayer then
		return
	end
	querySingleFriendStatus(plr, true)
	local conn = plr.CharacterAdded:Connect(function(newChar)
		task.wait(0.25)
		if isCleanedUp then
			return
		end
		if deletedPlayerIds[plr.UserId] then
			setCharacterClientVisibility(newChar, false)
			return
		end
		local key = "PLR_" .. tostring(plr.UserId)
		if espEntries[key] then
			espEntries[key].lastHp = nil
			espEntries[key].flashAlpha = 0
		end
		if showFriendsEnabled then
			querySingleFriendStatus(plr, true)
		end
		syncAllPlayersDefaultNames()
		if hasAnyActiveEsp() then
			updateEspFrame(0.016)
		end
	end)
	table.insert(activeConnections, conn)
end

table.insert(activeConnections, Players.PlayerAdded:Connect(function(plr)
	bindPlayerTracking(plr)
	refreshServerDataUI()
end))

table.insert(activeConnections, Players.PlayerRemoving:Connect(function(plr)
	destroyPlayerEsp(plr)
	if pickedPlayer == plr then
		pickedPlayer = nil
		updateInspectorWindow()
	end
	refreshServerDataUI()
end))

table.insert(activeConnections, LocalPlayer.OnTeleport:Connect(function(state)
	if state == Enum.TeleportState.Started or state == Enum.TeleportState.InProgress then
		queueAutoLaunchScript()
	end
end))

for _, plr in ipairs(Players:GetPlayers()) do
	bindPlayerTracking(plr)
end

liveListTask = task.spawn(function()
	while not isCleanedUp do
		refreshServerDataUI()
		task.wait(1)
	end
end)

friendSyncTask = task.spawn(function()
	while not isCleanedUp do
		refreshFriendCacheAsync(true)
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer then
				querySingleFriendStatus(plr, true)
			end
		end
		task.wait(3)
	end
end)

local function cleanupAllOnClose()
	if isCleanedUp then
		return
	end
	isCleanedUp = true

	espEnabled = false
	espNpcEnabled = false
	pickSelectionActive = false
	pickedPlayer = nil
	showDefaultName = true
	showUsername = false
	showHealth = false
	showDistance = false
	showTracer = false
	damageFlashEnabled = false
	showFriendsEnabled = false
	antiAfkEnabled = false
	fpsPingHudEnabled = false
	moveStatsTextEnabled = false

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and deletedPlayerIds[plr.UserId] then
			setCharacterClientVisibility(plr.Character, true)
		end
	end

	if renderConnection then
		renderConnection:Disconnect()
		renderConnection = nil
	end
	if hudStepConnection then
		hudStepConnection:Disconnect()
		hudStepConnection = nil
	end
	if afkIdleConnection then
		afkIdleConnection:Disconnect()
		afkIdleConnection = nil
	end
	clearAllEsp()
	syncAllPlayersDefaultNames()

	for _, conn in ipairs(activeConnections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(activeConnections)

	if espContainerGui then
		pcall(function()
			espContainerGui:Destroy()
		end)
	end
	if statsHudGui then
		pcall(function()
			statsHudGui:Destroy()
		end)
	end
	if inspectorGui then
		pcall(function()
			inspectorGui:Destroy()
		end)
	end
end

if espEnabled then
	task.spawn(function()
		task.wait(0.4)
		setEspEnabled(true)
	end)
end

-- ==========================================
-- [RAYFIELD WINDOW & TABS]
-- ==========================================
local Window = Rayfield:CreateWindow({
   Name = CLIENT_VERSION_TITLE,
   Icon = 0,
   LoadingTitle = "LieoV ESP",
   LoadingSubtitle = "v0.7.1 | Hothiptv",
   Theme = "Default",

   DisableRayfieldPrompts = false,
   DisableBuildWarnings = false,

   ConfigurationSaving = {
      Enabled = false
   }
})

-- ==========================================
-- [HOME TAB]
-- ==========================================
local HomeTab = Window:CreateTab("Home", "home")

HomeTab:CreateSection("Welcome:")

homeStatusParagraph = HomeTab:CreateParagraph({
   Title = "Session Overview",
   Content = buildHomeOverviewText(),
})

HomeTab:CreateSection("Information:")

HomeTab:CreateLabel("LieoV ESP v0.7.1 — Developed by Hothiptv")
HomeTab:CreateLabel("Tabs: Home, Options, Color, Target, Server & Settings.")

-- ==========================================
-- [OPTIONS TAB]
-- ==========================================
local OptionsTab = Window:CreateTab("Options", "sliders")

OptionsTab:CreateSection("Main ESP:")

OptionsTab:CreateToggle({
   Name = "Enable ESP",
   CurrentValue = espEnabled,
   Flag = "EnableESPToggle",
   Callback = function(Value)
      setEspEnabled(Value)
      refreshServerDataUI()
      triggerAutoSave()
   end,
})

registerOptionsSubControl(OptionsTab:CreateSection("Player ESP:"))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Player Highlight",
   CurrentValue = playerHighlightEnabled,
   Flag = "PlayerHighlightToggle",
   Callback = function(Value)
      playerHighlightEnabled = Value
      if hasAnyActiveEsp() then
         updateEspFrame(0.016)
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Player Hitbox",
   CurrentValue = playerHitboxEnabled,
   Flag = "PlayerHitboxToggle",
   Callback = function(Value)
      playerHitboxEnabled = Value
      if hasAnyActiveEsp() then
         updateEspFrame(0.016)
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Show Default Name",
   CurrentValue = showDefaultName,
   Flag = "ShowDefaultNameToggle",
   Callback = function(Value)
      showDefaultName = Value
      syncAllPlayersDefaultNames()
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Show Username",
   CurrentValue = showUsername,
   Flag = "ShowUsernameToggle",
   Callback = function(Value)
      showUsername = Value
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Show Health",
   CurrentValue = showHealth,
   Flag = "ShowHealthToggle",
   Callback = function(Value)
      showHealth = Value
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Show Distance (M)",
   CurrentValue = showDistance,
   Flag = "ShowDistanceToggle",
   Callback = function(Value)
      showDistance = Value
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Show Tracer",
   CurrentValue = showTracer,
   Flag = "ShowTracerToggle",
   Callback = function(Value)
      showTracer = Value
      if not showTracer and espContainerGui then
         espContainerGui.Enabled = false
         for _, entry in pairs(espEntries) do
            if entry.tracerFrame then
               entry.tracerFrame.Visible = false
            end
         end
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Bold Text",
   CurrentValue = boldTextEnabled,
   Flag = "BoldTextToggle",
   Callback = function(Value)
      boldTextEnabled = Value
      if hasAnyActiveEsp() then
         updateEspFrame(0.016)
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Damage / Heal Flash",
   CurrentValue = damageFlashEnabled,
   Flag = "DamageFlashToggle",
   Callback = function(Value)
      damageFlashEnabled = Value
      if not Value then
         for _, entry in pairs(espEntries) do
            entry.flashAlpha = 0
         end
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Show Friends",
   CurrentValue = showFriendsEnabled,
   Flag = "ShowFriendsToggle",
   Callback = function(Value)
      showFriendsEnabled = Value
      if Value then
         refreshFriendCacheAsync(true)
         for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
               querySingleFriendStatus(plr, true)
            end
         end
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateSection("NPC:"))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "ESP NPC",
   CurrentValue = espNpcEnabled,
   Flag = "ESPNPCToggle",
   Callback = function(Value)
      espNpcEnabled = Value
      if not Value then
         for key, entry in pairs(espEntries) do
            if entry and entry.targetType == "NPC" then
               destroyEspEntry(key)
            end
         end
      end
      if hasAnyActiveEsp() then
         updateEspFrame(0.016)
      end
      refreshServerDataUI()
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Show Health (NPC)",
   CurrentValue = npcShowHealth,
   Flag = "NpcShowHealthToggle",
   Callback = function(Value)
      npcShowHealth = Value
      if hasAnyActiveEsp() then
         updateEspFrame(0.016)
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Show Outline (NPC)",
   CurrentValue = npcShowOutline,
   Flag = "NpcShowOutlineToggle",
   Callback = function(Value)
      npcShowOutline = Value
      if hasAnyActiveEsp() then
         updateEspFrame(0.016)
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Show Studs (NPC)",
   CurrentValue = npcShowStuds,
   Flag = "NpcShowStudsToggle",
   Callback = function(Value)
      npcShowStuds = Value
      if hasAnyActiveEsp() then
         updateEspFrame(0.016)
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateToggle({
   Name = "Secret: Use Meters (M) for NPC",
   CurrentValue = npcSecretUseMeters,
   Flag = "NpcSecretMetersToggle",
   Callback = function(Value)
      npcSecretUseMeters = Value
      if hasAnyActiveEsp() then
         updateEspFrame(0.016)
      end
      triggerAutoSave()
   end,
}))

registerOptionsSubControl(OptionsTab:CreateLabel(ESP_BETA_NOTE))

-- ==========================================
-- [COLOR TAB]
-- ==========================================
local ColorTab = Window:CreateTab("Color", "palette")

ColorTab:CreateSection("ESP Colors:")

ColorTab:CreateColorPicker({
   Name = "ESP Color",
   Color = espColor,
   Flag = "ESPColorPicker",
   Callback = function(Color)
      espColor = Color
      triggerAutoSave()
   end,
})

ColorTab:CreateColorPicker({
   Name = "NPC Color",
   Color = npcColor,
   Flag = "NPCColorPicker",
   Callback = function(Color)
      npcColor = Color
      triggerAutoSave()
   end,
})

ColorTab:CreateColorPicker({
   Name = "Friends Color",
   Color = friendsColor,
   Flag = "FriendsColorPicker",
   Callback = function(Color)
      friendsColor = Color
      triggerAutoSave()
   end,
})

ColorTab:CreateColorPicker({
   Name = "Hitbox Color",
   Color = hitboxColor,
   Flag = "HitboxColorPicker",
   Callback = function(Color)
      hitboxColor = Color
      triggerAutoSave()
   end,
})

ColorTab:CreateColorPicker({
   Name = "Text Color",
   Color = textColor,
   Flag = "TextColorPicker",
   Callback = function(Color)
      textColor = Color
      triggerAutoSave()
   end,
})

ColorTab:CreateColorPicker({
   Name = "Distance (M) Color",
   Color = distanceColor,
   Flag = "DistanceColorPicker",
   Callback = function(Color)
      distanceColor = Color
      triggerAutoSave()
   end,
})

ColorTab:CreateColorPicker({
   Name = "Tracer Color",
   Color = tracerColor,
   Flag = "TracerColorPicker",
   Callback = function(Color)
      tracerColor = Color
      triggerAutoSave()
   end,
})

-- ==========================================
-- [TARGET TAB]
-- ==========================================
local TargetTab = Window:CreateTab("Target", "crosshair")

TargetTab:CreateSection("Selection Mode:")

TargetTab:CreateButton({
   Name = "Pick",
   Callback = function()
      startPickMode()
   end,
})

TargetTab:CreateButton({
   Name = "Close Pick",
   Callback = function()
      closePickMode()
   end,
})

TargetTab:CreateSection("Player Actions:")

TargetTab:CreateButton({
   Name = "Delete",
   Callback = function()
      deletePickedPlayerEsp()
   end,
})

TargetTab:CreateInput({
   Name = "Tag Text",
   CurrentValue = "",
   PlaceholderText = "Enter tag above player head...",
   RemoveTextAfterFocusLost = false,
   Flag = "CustomPlayerTagInput",
   Callback = function(Text)
      customPlayerTagText = tostring(Text or "")
      refreshTargetTabStatus()
   end,
})

TargetTab:CreateButton({
   Name = "Tag",
   Callback = function()
      applyTagToPickedPlayer()
   end,
})

targetStatusParagraph = TargetTab:CreateParagraph({
   Title = "Target Status",
   Content = "Pick Mode: OFF\nSelected: None\nTag Input: Empty",
})

-- ==========================================
-- [SERVER TAB]
-- ==========================================
local ServerTab = Window:CreateTab("Server", "server")

ServerTab:CreateSection("Server Players:")

serverPlayersParagraph = ServerTab:CreateParagraph({
   Title = "All Players",
   Content = buildSecretServerSummary(),
})

ServerTab:CreateSection("Friends in Server:")

serverFriendsParagraph = ServerTab:CreateParagraph({
   Title = "Friends List",
   Content = buildServerFriendsText(),
})

ServerTab:CreateSection("Server Controls:")

ServerTab:CreateButton({
   Name = "Hop Server",
   Callback = function()
      hopServer()
   end,
})

ServerTab:CreateButton({
   Name = "Rejoin Server",
   Callback = function()
      rejoinServer()
   end,
})

ServerTab:CreateButton({
   Name = "Exit Game",
   Callback = function()
      exitGame()
   end,
})

ServerTab:CreateSection("Secret:")

ServerTab:CreateDropdown({
   Name = "Server Hop Mode",
   Options = HOP_MODES,
   CurrentOption = { selectedHopMode },
   MultipleOptions = false,
   Flag = "SecretHopModeDropdown",
   Callback = function(Option)
      local chosen = typeof(Option) == "table" and Option[1] or Option
      if chosen then
         selectedHopMode = tostring(chosen)
         triggerAutoSave()
      end
   end,
})

-- ==========================================
-- [SETTINGS TAB]
-- ==========================================
local SettingsTab = Window:CreateTab("Settings", "settings")

SettingsTab:CreateSection("Configuration:")

SettingsTab:CreateToggle({
   Name = "Auto Save",
   CurrentValue = autoSaveEnabled,
   Flag = "AutoSaveToggle",
   Callback = function(Value)
      autoSaveEnabled = Value
      saveAllSettings()
   end,
})

SettingsTab:CreateToggle({
   Name = "Anti AFK",
   CurrentValue = antiAfkEnabled,
   Flag = "AntiAfkToggle",
   Callback = function(Value)
      antiAfkEnabled = Value
      triggerAutoSave()
   end,
})

SettingsTab:CreateToggle({
   Name = "Show FPS, Ping & KB/s",
   CurrentValue = fpsPingHudEnabled,
   Flag = "FpsPingHudToggle",
   Callback = function(Value)
      fpsPingHudEnabled = Value
      statsHudGui.Enabled = Value
      if not Value and moveStatsTextEnabled then
         setMoveStatsTextMode(false)
      end
      triggerAutoSave()
   end,
})

SettingsTab:CreateToggle({
   Name = "Move Stats Text",
   CurrentValue = moveStatsTextEnabled,
   Flag = "MoveStatsTextToggle",
   Callback = function(Value)
      if Value and not fpsPingHudEnabled then
         fpsPingHudEnabled = true
         statsHudGui.Enabled = true
      end
      setMoveStatsTextMode(Value)
   end,
})

SettingsTab:CreateButton({
   Name = "Open Roblox Console",
   Callback = function()
      openRobloxConsole()
   end,
})

SettingsTab:CreateButton({
   Name = "Close UI",
   Callback = function()
      cleanupAllOnClose()
      Rayfield:Destroy()
   end,
})

-- ==========================================
-- [FINAL SYNC & DESTROY WATCHER]
-- ==========================================
setOptionsControlsVisible(espEnabled)
refreshServerDataUI()

task.spawn(function()
	local guiRoot = getGuiParent()
	if guiRoot then
		local conn
		conn = guiRoot.ChildRemoved:Connect(function(child)
			if child and string.find(string.lower(child.Name), "rayfield", 1, true) then
				cleanupAllOnClose()
				if conn then
					conn:Disconnect()
				end
			end
		end)
	end
end)
