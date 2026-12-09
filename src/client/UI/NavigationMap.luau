--!strict
-- Carte de navigation (Carte_Navigation.md) : plein écran, épingles des lieux, panneau DESTINATION
-- et téléportation validée par le serveur. S'ouvre à tout moment (cellule CARTE du HUD ou touche M).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Navigation = require(Config:WaitForChild("Navigation"))
local UIImages = require(Config:WaitForChild("UIImages"))

local Theme = require(script.Parent:WaitForChild("Theme"))
local C = require(script.Parent:WaitForChild("Components"))
local Layout = require(script.Parent:WaitForChild("Layout"))

local color = Theme.Color
local font = Theme.Font
local player = Players.LocalPlayer
-- Studio et propriétaire : niveau ignoré pour inspecter les lieux déjà livrés.
local levelBypassed = RunService:IsStudio() or player.UserId == game.CreatorId

export type Options = {
	getTeamLevel: () -> number?,
	onNavigate: (pin: Navigation.Pin) -> (),
	-- Épingles ouvertes par une condition `unlock` (profil : navUnlocked) ; relu à chaque ouverture de la carte.
	getUnlocked: (() -> { [string]: boolean }?)?,
}

export type Controller = {
	open: () -> (),
	close: () -> (),
	toggle: () -> (),
	isOpen: () -> boolean,
}

local NavigationMap = {}

function NavigationMap.mount(playerGui: PlayerGui, options: Options): Controller
	local gui = Instance.new("ScreenGui")
	gui.Name = "NavigationMap"
	gui.DisplayOrder = 30
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local L = Layout.attach(gui, { compactBelow = 1000 })

	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = color.night
	overlay.BackgroundTransparency = 0.1
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 1
	overlay.Parent = gui

	-- Repère 1280×720 (positions de pins.json), mis à l'échelle par le Layout.
	local map = Instance.new("Frame")
	map.Name = "Map"
	map.AnchorPoint = Vector2.new(0.5, 0.5)
	map.Position = UDim2.fromScale(0.5, 0.5)
	map.Size = UDim2.fromOffset(Navigation.MAP_SIZE.X, Navigation.MAP_SIZE.Y)
	map.BackgroundColor3 = Color3.fromRGB(7, 13, 30)
	map.BorderSizePixel = 0
	map.ZIndex = 2
	map.Parent = gui
	local mapScale = Instance.new("UIScale")
	mapScale.Parent = map
	local function fit()
		mapScale.Scale = L.scale
	end
	L.onChanged(fit)
	fit()

	local background = Instance.new("ImageLabel")
	background.Name = "Background"
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundTransparency = 1
	background.Image = UIImages.get("map_background") or ""
	background.ScaleType = Enum.ScaleType.Crop
	background.ZIndex = 2
	background.Parent = map

	local shade = Instance.new("Frame")
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = color.night
	shade.BackgroundTransparency = 0.55
	shade.BorderSizePixel = 0
	shade.ZIndex = 3
	shade.Parent = map

	local title = C.text({ text = "CARTE", font = font.title, size = 34, color = color.white, parent = map })
	title.AutomaticSize = Enum.AutomaticSize.None
	title.Position = UDim2.fromOffset(40, 28)
	title.Size = UDim2.fromOffset(320, 44)
	title.ZIndex = 5
	local subtitle = C.text({
		text = "NAVIGATION · TÉLÉPORTATION",
		font = font.label,
		size = 14,
		color = color.cyan,
		parent = map,
	})
	subtitle.AutomaticSize = Enum.AutomaticSize.None
	subtitle.Position = UDim2.fromOffset(40, 72)
	subtitle.Size = UDim2.fromOffset(420, 20)
	subtitle.ZIndex = 5

	local closeButton = C.closeButton(map, true)
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.new(1, -30, 0, 24)
	closeButton.ZIndex = 7

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Position = UDim2.fromOffset(Navigation.PANEL.x, Navigation.PANEL.y)
	panel.Size = UDim2.fromOffset(Navigation.PANEL.width, Navigation.PANEL.height)
	panel.BackgroundColor3 = color.night
	panel.BackgroundTransparency = 0.05
	panel.BorderSizePixel = 0
	panel.ZIndex = 5
	panel.Parent = map
	C.corner(panel, Theme.CORNER_CARD)
	C.stroke(panel, color.white, 1.2).Transparency = 0.5

	local preview = Instance.new("ImageLabel")
	preview.Name = "Preview"
	preview.Position = UDim2.fromOffset(18, 18)
	preview.Size = UDim2.fromOffset(320, 160)
	preview.BackgroundColor3 = color.nightLight
	preview.BackgroundTransparency = 0
	preview.BorderSizePixel = 0
	preview.ScaleType = Enum.ScaleType.Crop
	preview.ZIndex = 6
	preview.Parent = panel
	C.corner(preview, Theme.CORNER_CARD)

	local previewEmpty = C.text({
		text = "BIENTÔT",
		font = font.title,
		size = 18,
		color = color.dim,
		parent = panel,
	})
	previewEmpty.AutomaticSize = Enum.AutomaticSize.None
	previewEmpty.Position = UDim2.fromOffset(18, 18)
	previewEmpty.Size = UDim2.fromOffset(320, 160)
	previewEmpty.TextXAlignment = Enum.TextXAlignment.Center
	previewEmpty.TextYAlignment = Enum.TextYAlignment.Center
	previewEmpty.ZIndex = 7

	local pinName = C.text({ text = "", font = font.title, size = 22, color = color.white, parent = panel })
	pinName.AutomaticSize = Enum.AutomaticSize.None
	pinName.Position = UDim2.fromOffset(18, 190)
	pinName.Size = UDim2.fromOffset(320, 30)
	pinName.TextWrapped = true
	pinName.ZIndex = 6

	local pinSub = C.text({ text = "", font = font.body, size = 14, color = color.dim, parent = panel })
	pinSub.AutomaticSize = Enum.AutomaticSize.None
	pinSub.Position = UDim2.fromOffset(18, 224)
	pinSub.Size = UDim2.fromOffset(320, 38)
	pinSub.TextWrapped = true
	pinSub.ZIndex = 6

	local levelLine = C.text({ text = "", font = font.label, size = 13, color = color.white, parent = panel })
	levelLine.AutomaticSize = Enum.AutomaticSize.None
	levelLine.Position = UDim2.fromOffset(18, 274)
	levelLine.Size = UDim2.fromOffset(320, 20)
	levelLine.ZIndex = 6

	local teleportLine = C.text({
		text = "TÉLÉPORTATION INSTANTANÉE",
		font = font.body,
		size = 13,
		color = color.dim,
		parent = panel,
	})
	teleportLine.AutomaticSize = Enum.AutomaticSize.None
	teleportLine.Position = UDim2.fromOffset(18, 300)
	teleportLine.Size = UDim2.fromOffset(320, 20)
	teleportLine.ZIndex = 6

	local recruitLine = C.text({ text = "", font = font.body, size = 13, color = color.dim, parent = panel })
	recruitLine.AutomaticSize = Enum.AutomaticSize.None
	recruitLine.Position = UDim2.fromOffset(18, 326)
	recruitLine.Size = UDim2.fromOffset(320, 20)
	recruitLine.ZIndex = 6

	local partButton = C.pressButton(panel, Vector2.new(320, 56), color.cyan, color.cyanDeep, "PARTIR")
	partButton.frame.Position = UDim2.fromOffset(18, 378)
	partButton.frame.ZIndex = 7

	local backButton = C.button(panel, "B · RETOUR", color.nightLight, 20)
	local backHolder = backButton.Parent :: GuiObject
	backHolder.Position = UDim2.fromOffset(18, 446)
	backHolder.Size = UDim2.fromOffset(320, 52)
	backButton.ZIndex = 7

	local legend = Instance.new("Frame")
	legend.Name = "Legend"
	legend.Position = UDim2.fromOffset(40, 600)
	legend.Size = UDim2.fromOffset(360, 86)
	legend.BackgroundTransparency = 1
	legend.ZIndex = 5
	legend.Parent = map
	local legendRows = {
		{ text = "OUVERT", tint = color.cyan },
		{ text = "VERROUILLÉ", tint = color.dim },
		{ text = "BIENTÔT", tint = color.nightLight },
	}
	for index, row in legendRows do
		local dot = Instance.new("Frame")
		dot.Position = UDim2.fromOffset(0, (index - 1) * 26)
		dot.Size = UDim2.fromOffset(14, 14)
		dot.BackgroundColor3 = row.tint
		dot.BorderSizePixel = 0
		dot.ZIndex = 6
		dot.Parent = legend
		C.corner(dot, 7)
		local label = C.text({
			text = row.text,
			font = font.label,
			size = 12,
			color = color.white,
			parent = legend,
		})
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Position = UDim2.fromOffset(22, (index - 1) * 22)
		label.Size = UDim2.fromOffset(300, 18)
		label.ZIndex = 6
	end

	-- Épingles.
	type PinView = {
		button: TextButton,
		halo: Frame,
		badge: TextLabel,
		icon: ImageLabel,
		label: TextLabel,
	}
	local views: { [string]: PinView } = {}
	local selected: Navigation.Pin? = nil
	local currentId: string? = nil
	local unlocked: { [string]: boolean } = {}
	local pulseConnection: RBXScriptConnection? = nil

	local function effectiveState(pin: Navigation.Pin): string
		if pin.id == currentId then
			return "current"
		end
		if pin.state == "current" then
			return "open"
		end
		if pin.unlock then
			-- Épingle à condition : ouverte par le serveur (navUnlocked), le niveau n'est pas contourné.
			return if pin.state == "locked" and unlocked[pin.id] then "open" else pin.state
		end
		if pin.state == "locked" and levelBypassed then
			return "open"
		end
		return pin.state
	end

	local function paintPins()
		for _, pin in Navigation.PINS do
			local view = views[pin.id]
			if view then
				local state = effectiveState(pin)
				local tint = if state == "current" or state == "open" then pin.color else color.dim
				view.button.BackgroundColor3 = tint
				view.icon.Image = if state == "current" or state == "open"
					then UIImages.get("sprite_star") or ""
					elseif state == "locked" then UIImages.get("ui_cadenas") or ""
					else ""
				view.icon.Visible = state ~= "soon"
				view.badge.Visible = state == "locked" or state == "soon"
				view.badge.Text = if state == "locked"
					then (if pin.unlock then "VERROUILLÉ" else ("NIV. %d"):format(pin.level))
					else "BIENTÔT"
				view.badge.TextColor3 = if state == "locked" then color.white else color.dim
				view.label.TextColor3 = if state == "current" or state == "open"
					then color.white
					else color.dim
				view.halo.Visible = selected ~= nil and selected.id == pin.id
			end
		end
	end

	local function refreshPartButton()
		local pin = selected
		if not pin then
			partButton.setAction("PARTIR")
			partButton.setEnabled(false)
			return
		end
		local state = effectiveState(pin)
		if state == "current" then
			partButton.setAction("TU ES ICI")
			partButton.setEnabled(false)
		elseif state == "soon" then
			partButton.setAction("BIENTÔT")
			partButton.setEnabled(false)
		elseif state == "locked" then
			partButton.setAction("VERROUILLÉ")
			partButton.setEnabled(false)
		elseif pin.requiredLevel and not levelBypassed then
			local level = options.getTeamLevel()
			if level == nil or level < pin.requiredLevel then
				partButton.setAction("NIVEAU INSUFFISANT")
				partButton.setEnabled(false)
			else
				partButton.setAction("PARTIR")
				partButton.setEnabled(true)
			end
		else
			partButton.setAction("PARTIR")
			partButton.setEnabled(true)
		end
	end

	local function selectPin(pin: Navigation.Pin)
		selected = pin
		preview.Image = UIImages.get(pin.image or "") or ""
		previewEmpty.Visible = preview.Image == ""
		pinName.Text = pin.name
		pinSub.Text = pin.sub
		local state = effectiveState(pin)
		if state == "current" then
			levelLine.Text = "TU ES ICI · NIV. " .. tostring(pin.level)
			levelLine.TextColor3 = color.cyan
		elseif pin.level > 0 then
			levelLine.Text = ("NIVEAU REQUIS %d · TON ÉQUIPE NIV. %s"):format(
				pin.level,
				tostring(options.getTeamLevel() or "—")
			)
			levelLine.TextColor3 = if state == "locked" then color.dim else color.white
		else
			levelLine.Text = "NIVEAU —"
			levelLine.TextColor3 = color.dim
		end
		recruitLine.Text = "RECRUTEMENT · " .. pin.recruitment
		refreshPartButton()
		paintPins()
	end

	for _, pin in Navigation.PINS do
		local button = Instance.new("TextButton")
		button.Name = "Pin_" .. pin.id
		button.AutoButtonColor = false
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Position = UDim2.fromOffset(pin.screen.X, pin.screen.Y)
		button.Size = UDim2.fromOffset(38, 38)
		button.BackgroundColor3 = pin.color
		button.BorderSizePixel = 0
		button.Text = ""
		button.ZIndex = 7
		button.Parent = map
		C.corner(button, 19)
		C.stroke(button, color.white, 2).Transparency = 0.2

		local halo = Instance.new("Frame")
		halo.Name = "Halo"
		halo.AnchorPoint = Vector2.new(0.5, 0.5)
		halo.Position = UDim2.fromScale(0.5, 0.5)
		halo.Size = UDim2.fromOffset(60, 60)
		halo.BackgroundTransparency = 1
		halo.BorderSizePixel = 0
		halo.ZIndex = 6
		halo.Visible = false
		halo.Parent = button
		C.corner(halo, 30)
		local halo2 = Instance.new("Frame")
		halo2.AnchorPoint = Vector2.new(0.5, 0.5)
		halo2.Position = UDim2.fromScale(0.5, 0.5)
		halo2.Size = UDim2.fromOffset(52, 52)
		halo2.BackgroundTransparency = 1
		halo2.BorderSizePixel = 0
		halo2.ZIndex = 6
		halo2.Parent = button
		C.corner(halo2, 26)
		C.stroke(halo, color.white, 2).Transparency = 0.4
		C.stroke(halo2, pin.color, 3).Transparency = 0.15

		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromOffset(22, 22)
		icon.BackgroundTransparency = 1
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Image = UIImages.get("sprite_star") or ""
		icon.ZIndex = 8
		icon.Parent = button

		local badge = C.text({ text = "", font = font.label, size = 10, color = color.white, parent = map })
		badge.AutomaticSize = Enum.AutomaticSize.None
		badge.AnchorPoint = Vector2.new(0.5, 1)
		badge.Position = UDim2.fromOffset(pin.screen.X, pin.screen.Y - 24)
		badge.Size = UDim2.fromOffset(90, 14)
		badge.TextXAlignment = Enum.TextXAlignment.Center
		badge.BackgroundColor3 = color.red
		badge.BackgroundTransparency = 0.25
		badge.TextColor3 = color.white
		badge.Visible = false
		badge.ZIndex = 8

		local label =
			C.text({ text = pin.name, font = font.label, size = 12, color = color.white, parent = map })
		label.AutomaticSize = Enum.AutomaticSize.None
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.fromOffset(pin.screen.X, pin.screen.Y + 22)
		label.Size = UDim2.fromOffset(220, 18)
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.ZIndex = 7

		views[pin.id] = { button = button, halo = halo, badge = badge, icon = icon, label = label }
		button.Activated:Connect(function()
			if effectiveState(pin) == "soon" then
				return
			end
			selectPin(pin)
		end)
	end

	local function currentPinId(): string?
		local location = player:GetAttribute("Location")
		if type(location) == "string" then
			return Navigation.CURRENT_BY_LOCATION[location]
		end
		return nil
	end

	local function open()
		currentId = currentPinId()
		local getUnlocked = options.getUnlocked
		unlocked = if getUnlocked then getUnlocked() or {} else {}
		gui.Enabled = true
		fit()
		local target = currentId and Navigation.BY_ID[currentId] or Navigation.PINS[1]
		if target then
			selectPin(target)
		end
		paintPins()
	end

	local function close()
		gui.Enabled = false
		selected = nil
		if pulseConnection then
			pulseConnection:Disconnect()
			pulseConnection = nil
		end
	end

	closeButton.Activated:Connect(close)
	backButton.Activated:Connect(close)
	partButton.button.Activated:Connect(function()
		local pin = selected
		if not pin or not partButton.button.Active then
			return
		end
		local state = effectiveState(pin)
		if state == "current" or state == "soon" or state == "locked" then
			return
		end
		close()
		options.onNavigate(pin)
	end)

	-- Pulsation des halos sélectionnés (1,2 s).
	local pulse = 0
	pulseConnection = game:GetService("RunService").Heartbeat:Connect(function(delta)
		if not gui.Enabled or not selected then
			return
		end
		pulse = (pulse + delta / 1.2) % 1
		for _, pin in Navigation.PINS do
			local view = views[pin.id]
			if view and view.halo.Visible then
				local scale = 1 + 0.12 * math.sin(pulse * math.pi * 2)
				view.halo.Size = UDim2.fromOffset(60 * scale, 60 * scale)
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or not gui.Enabled then
			return
		end
		if input.KeyCode == Enum.KeyCode.B or input.KeyCode == Enum.KeyCode.Escape then
			close()
		end
	end)

	local controller: Controller = {
		open = open,
		close = close,
		toggle = function()
			if gui.Enabled then
				close()
			else
				open()
			end
		end,
		isOpen = function()
			return gui.Enabled
		end,
	}
	return controller
end

return NavigationMap
