--!strict
-- Bas d'écran façon match télévisé (PROMPT_UI_Match_v3.md § 9.6, images de Claude Desktop, cotes 1920 × 1080,
-- échelle hauteur / 1080 bornée 0,6–1,5) : plaque gauche = joueur qui a le ballon, plaque droite = défenseur le plus
-- proche de l'autre équipe. Chaque plaque : jauge d'endurance (PE), numéro orange + nom, cadre avec lueur de rareté
-- (pulsation douce, rien pour Commun) et reflet (Mythique / Secret). Dans le cadre : le blason du club, en attendant
-- les portraits. Cachées pendant un duel, un ralenti, une séquence et avant le coup d'envoi (pas de porteur).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName")) -- upper() qui gère les accents
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local UIImages = require(Config:WaitForChild("UIImages"))
local Crests = require(Config:WaitForChild("Crests"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local MatchPlates = {}

local WHITE = Color3.new(1, 1, 1)
local STAMINA_REFRESH = 1 -- s (spec : mise à jour ≤ 1 fois / s)

type Info = { number: number, fp: number?, maxFp: number? }

type Plate = {
	root: Frame,
	glow: ImageLabel,
	crest: ImageLabel,
	cell: Frame,
	shine: ImageLabel,
	fill: ImageLabel,
	number: TextLabel,
	name: TextLabel,
	actor: any,
	rarity: string?,
	staminaAt: number,
}

local function image(
	parent: Instance,
	key: string,
	x: number,
	y: number,
	w: number,
	h: number,
	z: number
): ImageLabel
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.Image = UIImages.get(key) or ""
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(w, h)
	label.ZIndex = z
	label.Parent = parent
	return label
end

local function text(
	parent: Instance,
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
	label.FontFace = fontFace
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = align
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Size = UDim2.fromOffset(w, size + 8)
	label.Position =
		UDim2.fromOffset(if align == Enum.TextXAlignment.Right then x - w else x, cy - (size + 8) / 2)
	label.ZIndex = 6
	label.Parent = parent
	return label
end

-- Une plaque ; `right` = côté défenseur (symétrique, aligné à droite). Coordonnées absolues de la spec.
local function buildPlate(parent: Instance, right: boolean): Plate
	local root = Instance.new("Frame")
	root.Name = if right then "Defender" else "Carrier"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.Parent = parent
	local frameX = if right then 1524 else 300
	local barX = if right then 1124 else 384
	local glow = image(root, "match_rarity_glow", frameX - 12, 948, 120, 120, 1)
	local cell = Instance.new("Frame")
	cell.Name = "Cell"
	cell.BackgroundTransparency = 1
	cell.BackgroundColor3 = Theme.SECRET_BACKGROUND
	cell.BorderSizePixel = 0
	cell.ClipsDescendants = true
	cell.Position = UDim2.fromOffset(frameX + 9, 960 + 9)
	cell.Size = UDim2.fromOffset(78, 78)
	cell.ZIndex = 3
	cell.Parent = root
	local crest = image(cell, "", 4, 4, 70, 70, 3)
	crest.ScaleType = Enum.ScaleType.Fit
	local shine = image(cell, "match_rarity_shine", -96, -9, 96, 96, 4)
	shine.Visible = false
	image(root, "match_avatar_frame", frameX, 960, 96, 96, 2) -- sous la case : le cadre a un fond opaque
	local track = image(root, "match_plate_stam_track", barX, 974, 412, 20, 2)
	local fill = image(track, "match_plate_stam_fill", 0, 0, 400, 20, 3)
	if right then
		fill.AnchorPoint = Vector2.new(1, 0)
		fill.Position = UDim2.fromOffset(412, 0)
	end
	local bar =
		image(root, if right then "match_plate_bar_right" else "match_plate_bar_left", barX, 988, 416, 64, 4)
	bar.ScaleType = Enum.ScaleType.Slice
	bar.SliceCenter = Rect.new(16, 0, 416 - 16, 64)
	local number, name
	if right then
		number = text(
			root,
			1124 + 416 - 22,
			1028,
			52,
			24,
			Enum.TextXAlignment.Right,
			Theme.Font.title,
			Theme.Color.orange
		)
		name = text(root, 1124 + 416 - 74, 1028, 300, 24, Enum.TextXAlignment.Right, Theme.Font.ui, WHITE)
	else
		number = text(root, 406, 1028, 52, 24, Enum.TextXAlignment.Left, Theme.Font.title, Theme.Color.orange)
		name = text(root, 458, 1028, 300, 24, Enum.TextXAlignment.Left, Theme.Font.ui, WHITE)
	end
	return {
		root = root,
		glow = glow,
		crest = crest,
		cell = cell,
		shine = shine,
		fill = fill,
		number = number,
		name = name,
		actor = nil,
		rarity = nil,
		staminaAt = 0,
	}
end

local function staminaColor(ratio: number): Color3
	if ratio > 0.5 then
		return Theme.Color.cyan
	elseif ratio > 0.25 then
		return Theme.Color.orange
	end
	return Theme.Color.red
end

-- Blason affiché dans le cadre : club du coach (domicile), emblème stable tiré du nom pour l'adversaire.
local function crestFor(side: string, teamName: string?): string
	if side == "home" then
		local own = Players.LocalPlayer:GetAttribute("ClubCrestImage")
		if type(own) == "string" and own ~= "" then
			return own
		end
	end
	local list = Crests.LIST
	local hash = 0
	for i = 1, #(teamName or side) do
		hash = (hash * 31 + string.byte(teamName or side, i)) % 9973
	end
	local pick = list[hash % #list + 1]
	return if pick then pick.image else ""
end

function MatchPlates.start(view: any)
	local player = Players.LocalPlayer
	local screen = Instance.new("ScreenGui")
	screen.Name = "MatchPlates"
	screen.DisplayOrder = 7
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Enabled = false
	screen.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.Name = "Layout"
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.fromScale(0.5, 1)
	frame.Size = UDim2.fromOffset(1920, 1080)
	frame.Parent = screen
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local function refreshScale()
		local camera = Workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
		scale.Scale = math.min(math.clamp(viewport.Y / 1080, 0.6, 1.5), viewport.X / 1920)
	end
	refreshScale()
	local cam = Workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end

	local left = buildPlate(frame, false)
	local right = buildPlate(frame, true)
	local infos: { [string]: Info } = {}
	local teamNames: { [string]: string? } = {}

	view.onEvent(function(event: { [string]: any })
		if event.type ~= "start" then
			return
		end
		table.clear(infos)
		for _, side in { "home", "away" } do
			local team = event[side]
			teamNames[side] = if type(team) == "table" and type(team.name) == "string" then team.name else nil
			local list = if type(team) == "table" and type(team.players) == "table" then team.players else {}
			for i, p in list do
				local info: Info = {
					number = i,
					fp = if type(p.fp) == "number" then p.fp else nil,
					maxFp = if type(p.maxFp) == "number" then p.maxFp else nil,
				}
				for _, alias in { p.uid, p.playerId, p.id, ("%s_%d"):format(side, i) } do
					if type(alias) == "string" and alias ~= "" and infos[alias] == nil then
						infos[alias] = info
					end
				end
			end
		end
	end)

	local function show(plate: Plate, a: any)
		local now = os.clock()
		if plate.actor ~= a then
			plate.actor = a
			local info = infos[a.id]
			plate.number.Text = tostring(if info then info.number else "")
			plate.name.Text = ClubName.upper(a.name or view.actorName(a.id) or "")
			plate.crest.Image = crestFor(a.side, teamNames[a.side])
			plate.rarity = a.rarity
			local rarity = a.rarity
			plate.glow.Visible = rarity ~= nil and rarity ~= "Common"
			if plate.glow.Visible then
				plate.glow.ImageColor3 = Theme.rarityGlow(rarity)
			end
			plate.shine.Visible = rarity == "Mythic" or rarity == "Secret"
			plate.cell.BackgroundTransparency = if rarity == "Secret" then 0 else 1
			plate.staminaAt = 0
			-- Changement de joueur : la plaque se recharge (fondu 0,1 s).
			for _, label in { plate.number, plate.name } do
				label.TextTransparency = 1
				TweenService:Create(label, TweenInfo.new(0.1), { TextTransparency = 0 }):Play()
			end
		end
		if now - plate.staminaAt >= STAMINA_REFRESH then
			plate.staminaAt = now
			local info = infos[a.id]
			local ratio = if info
					and info.fp
					and info.maxFp
					and info.maxFp > 0
				then math.clamp(info.fp / info.maxFp, 0, 1)
				else 1
			plate.fill.Size = UDim2.fromOffset(12 + 388 * ratio, 20)
			plate.fill.ImageColor3 = staminaColor(ratio)
		end
		-- Lueur : transparence 0,15 ↔ 0,45 en 2,4 s (Sine) ; reflet : balayage de 0,5 s toutes les 3 s.
		plate.glow.ImageTransparency = 0.3 - 0.15 * math.cos(now * 2 * math.pi / 2.4)
		if plate.shine.Visible then
			local phase = (now % 3) / 0.5
			plate.shine.Position = UDim2.fromOffset(if phase < 1 then -96 + 192 * phase else -96, -9)
		end
		plate.root.Visible = true
	end

	RunService.RenderStepped:Connect(function()
		local active = player:GetAttribute("Match3DActive") == true
		screen.Enabled = active
		if not active then
			left.actor, right.actor = nil, nil
			return
		end
		local state = view.debugState()
		local carrier = state.carrier
		local busy = state.interaction
			or state.freezeOthers
			or state.sequenceActive
			or (state.timeScale or 1) < 0.99
		if not carrier or busy then
			left.root.Visible, right.root.Visible = false, false
			return
		end
		show(left, carrier)
		-- Défenseur le plus proche de l'autre équipe.
		local best, bestDistance = nil, math.huge
		for side, list in state.teams do
			if side ~= carrier.side then
				for _, a in list do
					local d = (a.root.Position - carrier.root.Position).Magnitude
					if d < bestDistance then
						best, bestDistance = a, d
					end
				end
			end
		end
		if best then
			show(right, best)
		else
			right.root.Visible = false
		end
	end)
end

return MatchPlates
