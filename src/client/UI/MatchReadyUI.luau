--!strict
-- Écran « JOUEURS EN PLACE » avant le coup d'envoi (PROMPT_UI_Match_v3.md § 8.4, images de Claude Desktop dans
-- Config/UIImages, cotes 1920 × 1080, échelle hauteur / 1080 bornée 0,6–1,5). Le code pose les images et les textes.
-- Règle du créateur : coup d'envoi SEULEMENT quand tous les joueurs sont à leur poste ET que PRÊT est validé ;
-- contre le bot, l'adversaire est prêt d'office ; PRÊT automatique après 30 s.
--
--   MatchReadyUI.show({ homeName, awayName, awayLabel? }, onReady)  -- onReady appelé une seule fois
--   MatchReadyUI.hide()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName")) -- upper() qui gère les accents
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UIImages = require(Shared:WaitForChild("Config"):WaitForChild("UIImages"))
local Theme = require(script.Parent.Theme)

local font = Theme.Font

local MatchReadyUI = {}

local AUTO_READY = 30 -- s
local NIGHT = Color3.fromHex("0B1430")
local MUTED = Color3.fromHex("C9CFDA")
local WHITE = Color3.new(1, 1, 1)
local HOME = Color3.fromHex("2F7BFF")
local AWAY = Color3.fromHex("F0453A")

export type Info = { homeName: string?, awayName: string?, awayLabel: string? }

local gui: ScreenGui? = nil
local connections: { RBXScriptConnection } = {}

local function image(parent: Instance, key: string, x: number, y: number, w: number, h: number): ImageLabel
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.Image = UIImages.get(key) or ""
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(w, h)
	label.Parent = parent
	return label
end

local function sliced(
	label: ImageLabel,
	w: number,
	h: number,
	left: number,
	top: number,
	right: number,
	bottom: number
)
	label.ScaleType = Enum.ScaleType.Slice
	label.SliceCenter = Rect.new(left, top, w - right, h - bottom)
end

-- Texte centré verticalement sur `cy` (cotes de la spec = centre vertical de la ligne).
local function text(
	parent: Instance,
	value: string,
	x: number,
	cy: number,
	w: number,
	size: number,
	align: Enum.TextXAlignment,
	fontFace: Font,
	color: Color3
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = value
	label.FontFace = fontFace
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = align
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Size = UDim2.fromOffset(w, size + 8)
	local left = if align == Enum.TextXAlignment.Center
		then x - w / 2
		elseif align == Enum.TextXAlignment.Right then x - w
		else x
	label.Position = UDim2.fromOffset(left, cy - (size + 8) / 2)
	label.ZIndex = 5
	label.Parent = parent
	return label
end

local function popCheck(card: Frame)
	local check = image(card, "match_ready_check", 502 + 36, -18 + 36, 72, 72)
	check.AnchorPoint = Vector2.new(0.5, 0.5)
	check.ZIndex = 6
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = check
	local up =
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1.15,
		})
	up.Completed:Once(function()
		TweenService
			:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end)
	up:Play()
end

-- Carte d'un coach : fond, liseré couleur d'équipe, avatar rond, nom, ligne club · niveau, pastille d'état.
local function coachCard(
	parent: Instance,
	x: number,
	color: Color3,
	name: string,
	detail: string,
	avatar: string?
): (Frame, (boolean) -> ())
	local card = Instance.new("Frame")
	card.BackgroundTransparency = 1
	card.Position = UDim2.fromOffset(x, 150)
	card.Size = UDim2.fromOffset(572, 144)
	card.Parent = parent
	local back = image(card, "match_ready_card", 0, 0, 572, 144)
	sliced(back, 572, 144, 80, 30, 40, 30)
	local stripe = image(card, "match_ready_card_stripe", 0, 0, 572, 144)
	stripe.ImageColor3 = color
	stripe.ZIndex = 2
	local face = Instance.new("ImageLabel")
	face.BackgroundColor3 = NIGHT
	face.Image = avatar or ""
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromOffset(182 - 80, 218 - 150)
	face.Size = UDim2.fromOffset(92, 92)
	face.ZIndex = 3
	face.Parent = card
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = face
	text(
		card,
		ClubName.upper(name),
		250 - 80,
		184 - 150,
		300,
		28,
		Enum.TextXAlignment.Left,
		font.title,
		WHITE
	)
	text(card, detail, 252 - 80, 222 - 150, 300, 17, Enum.TextXAlignment.Left, font.body, MUTED)
	local chip = image(card, "match_ready_chip_wait", 330, 76, 232, 60)
	sliced(chip, 232, 60, 24, 0, 24, 0)
	chip.ZIndex = 4
	local chipText = text(chip, "EN ATTENTE", 116, 30, 220, 18, Enum.TextXAlignment.Center, font.ui, WHITE)
	chipText.ZIndex = 6
	local ready = false
	local dotsStart = os.clock()
	table.insert(
		connections,
		RunService.RenderStepped:Connect(function()
			if not ready then
				local dots = math.floor((os.clock() - dotsStart) * 2) % 4
				chipText.Text = "EN ATTENTE" .. string.rep(".", dots)
			end
		end)
	)
	local function setReady(value: boolean)
		if value == ready then
			return
		end
		ready = value
		chip.Image = UIImages.get(if value then "match_ready_chip_ok" else "match_ready_chip_wait") or ""
		chipText.Text = if value then "PRÊT" else "EN ATTENTE"
		chipText.TextColor3 = if value then NIGHT else WHITE
		if value then
			popCheck(card)
		end
	end
	return card, setReady
end

function MatchReadyUI.hide()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	if gui then
		gui:Destroy()
		gui = nil
	end
end

function MatchReadyUI.show(info: Info, onReady: () -> ())
	MatchReadyUI.hide()
	local player = Players.LocalPlayer
	local screen = Instance.new("ScreenGui")
	screen.Name = "MatchReady"
	screen.DisplayOrder = 27
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = player:WaitForChild("PlayerGui")
	gui = screen

	-- Voiles haut / bas (pleine largeur, hors cadre mis à l'échelle).
	for _, veil in { { 0, 180 / 1080, 0.65 }, { 855 / 1080, 225 / 1080, 0.55 } } do
		local f = Instance.new("Frame")
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BackgroundTransparency = veil[3]
		f.BorderSizePixel = 0
		f.Position = UDim2.fromScale(0, veil[1])
		f.Size = UDim2.fromScale(1, veil[2])
		f.Parent = screen
	end

	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(1920, 1080)
	frame.Name = "Layout"
	frame.Parent = screen
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local function refreshScale()
		local camera = Workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
		-- Hauteur / 1080 bornée ; on réduit encore si l'écran est trop étroit pour les deux cartes.
		scale.Scale = math.min(math.clamp(viewport.Y / 1080, 0.6, 1.5), viewport.X / 1920)
	end
	refreshScale()
	local camera = Workspace.CurrentCamera
	if camera then
		table.insert(connections, camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale))
	end

	local plate = image(frame, "match_vs_venue_plate", 640, 30, 652, 72)
	text(plate, "JOUEURS EN PLACE", 326, 36, 600, 24, Enum.TextXAlignment.Center, font.title, NIGHT)
	text(
		frame,
		"Tous les joueurs sont à leur poste — valide pour lancer le coup d'envoi",
		960,
		108,
		1200,
		18,
		Enum.TextXAlignment.Center,
		font.body,
		MUTED
	)

	local avatar: string? = nil
	pcall(function()
		avatar = Players:GetUserThumbnailAsync(
			player.UserId,
			Enum.ThumbnailType.HeadShot,
			Enum.ThumbnailSize.Size150x150
		)
	end)
	local level = player:GetAttribute("ClubLevel") or player:GetAttribute("Level")
	local homeDetail = (info.homeName or "Mon club")
		.. (if type(level) == "number" then (" · Niv. %d"):format(level) else "")
	local _, setHomeReady = coachCard(frame, 80, HOME, player.DisplayName, homeDetail, avatar)
	local _, setAwayReady =
		coachCard(frame, 1280, AWAY, info.awayName or "Adversaire", info.awayLabel or "Coach PNJ", nil)
	-- Contre le bot : l'adversaire est prêt d'office.
	task.delay(0.6, function()
		if gui == screen then
			setAwayReady(true)
		end
	end)

	local button = Instance.new("ImageButton")
	button.BackgroundTransparency = 1
	button.Image = UIImages.get("match_btn_jaune_normal") or ""
	button.HoverImage = UIImages.get("match_btn_jaune_survol") or ""
	button.PressedImage = UIImages.get("match_btn_jaune_presse") or ""
	button.Name = "ReadyButton"
	button.Position = UDim2.fromOffset(744, 900)
	button.Size = UDim2.fromOffset(444, 120)
	button.Parent = frame
	local label = text(button, "PRÊT !", 222, 60, 420, 34, Enum.TextXAlignment.Center, font.title, NIGHT)
	label.ZIndex = 6
	local help = text(frame, "", 960, 1030, 900, 18, Enum.TextXAlignment.Center, font.body, MUTED)

	local done = false
	local shownAt = os.clock()
	local function validate()
		if done or gui ~= screen then
			return
		end
		done = true
		setHomeReady(true)
		button.Image = UIImages.get("match_btn_primaire_grise") or ""
		button.HoverImage = ""
		button.PressedImage = ""
		button.Active = false
		label.Text = "COUP D'ENVOI…"
		label.TextSize = 26
		label.TextColor3 = WHITE
		help.Text = ""
		onReady()
	end
	table.insert(connections, button.Activated:Connect(validate))
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonA then
				validate()
			end
		end)
	)
	table.insert(
		connections,
		RunService.RenderStepped:Connect(function()
			if done then
				return
			end
			local left = math.max(0, math.ceil(AUTO_READY - (os.clock() - shownAt)))
			help.Text = ("Entrée / A pour valider · lancement automatique dans %d s"):format(left)
			if left <= 0 then
				validate()
			end
		end)
	)
end

return MatchReadyUI
