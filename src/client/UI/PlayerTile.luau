--!strict
-- Petite fiche joueur (effectif, composition) — charte Arène (§ 6, UI-012) : pastilles de poste et de niveau,
-- note générale, nom, étoiles, drapeau. Taille fixe, cliquable.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName")) -- upper() qui gère les accents

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Countries = require(Config:WaitForChild("Countries"))
local UIImages = require(Config:WaitForChild("UIImages"))
local Recruitment = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Recruitment"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local color = Theme.Color
local font = Theme.Font

local ROLE_SHORT = { GK = "GB", DF = "DÉF", MF = "MIL", FW = "ATT" }
-- Couleurs de poste (spec § 6).
local ROLE_COLOR: { [string]: Color3 } = {
	GK = Color3.fromHex("F5B82E"),
	DF = Color3.fromHex("2F7BFF"),
	MF = Color3.fromHex("3FD6A8"),
	FW = Color3.fromHex("F0453A"),
}

export type Content = {
	playerId: string,
	level: number,
	overall: number,
}

export type Tile = {
	button: TextButton,
	set: (content: Content?, caption: string?) -> (),
	setSelected: (selected: boolean) -> (),
	setTag: (text: string?) -> (),
}

local PlayerTile = {}

PlayerTile.WIDTH = 96
PlayerTile.HEIGHT = 128

function PlayerTile.new(parent: Instance, order: number): Tile
	-- Charte Arène (§ 6) : fond nuit + dégradé de rareté, contour de rareté (blanc 3 px si choisie),
	-- pastille de poste colorée, pastille de niveau orange, note en Montserrat 900i, nom, étoiles, drapeau.
	local button = Instance.new("TextButton")
	button.Name = "PlayerTile"
	button.Text = ""
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.BackgroundColor3 = color.night
	button.Size = UDim2.fromOffset(PlayerTile.WIDTH, PlayerTile.HEIGHT)
	button.LayoutOrder = order
	button.Parent = parent
	local stroke = C.stroke(button, color.white, 1.6)
	stroke.Transparency = 0.6

	local tint = Instance.new("Frame")
	tint.Name = "Tint"
	tint.BorderSizePixel = 0
	tint.Size = UDim2.fromScale(1, 1)
	tint.BackgroundColor3 = color.night
	tint.Parent = button
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(1, 0.35),
	})
	gradient.Parent = tint

	local rolePill = Instance.new("Frame")
	rolePill.Name = "Role"
	rolePill.BorderSizePixel = 0
	rolePill.Position = UDim2.fromOffset(6, 6)
	rolePill.Size = UDim2.fromOffset(42, 18)
	rolePill.ZIndex = 2
	rolePill.Parent = button
	local posIcon = Instance.new("ImageLabel")
	posIcon.Name = "PosIcon"
	posIcon.BackgroundTransparency = 1
	posIcon.Position = UDim2.fromOffset(2, 2)
	posIcon.Size = UDim2.fromOffset(14, 14)
	posIcon.ScaleType = Enum.ScaleType.Fit
	posIcon.ZIndex = 3
	posIcon.Parent = rolePill
	local role = C.text({ text = "", font = font.title, size = 11, color = color.night, parent = rolePill })
	role.AutomaticSize = Enum.AutomaticSize.None
	role.Position = UDim2.fromOffset(16, 0)
	role.Size = UDim2.new(1, -16, 1, 0)
	role.TextXAlignment = Enum.TextXAlignment.Center
	role.TextYAlignment = Enum.TextYAlignment.Center
	role.ZIndex = 3

	local levelPill = Instance.new("Frame")
	levelPill.Name = "Level"
	levelPill.BorderSizePixel = 0
	levelPill.BackgroundColor3 = color.orange
	levelPill.AnchorPoint = Vector2.new(1, 0)
	levelPill.Position = UDim2.new(1, -6, 0, 6)
	levelPill.Size = UDim2.fromOffset(34, 18)
	levelPill.ZIndex = 2
	levelPill.Parent = button
	local levelIcon = Instance.new("ImageLabel")
	levelIcon.Name = "LevelIcon"
	levelIcon.BackgroundTransparency = 1
	levelIcon.Position = UDim2.fromOffset(2, 3)
	levelIcon.Size = UDim2.fromOffset(12, 12)
	levelIcon.ScaleType = Enum.ScaleType.Fit
	levelIcon.Image = UIImages.get("ui_niveau") or ""
	levelIcon.ZIndex = 3
	levelIcon.Parent = levelPill
	local level = C.text({ text = "", font = font.title, size = 11, color = color.white, parent = levelPill })
	level.AutomaticSize = Enum.AutomaticSize.None
	level.Position = UDim2.fromOffset(14, 0)
	level.Size = UDim2.new(1, -14, 1, 0)
	level.TextXAlignment = Enum.TextXAlignment.Center
	level.TextYAlignment = Enum.TextYAlignment.Center
	level.ZIndex = 3

	local overall = C.text({ text = "", font = font.title, size = 30, color = color.white, parent = button })
	overall.AutomaticSize = Enum.AutomaticSize.None
	overall.Position = UDim2.fromOffset(0, 28)
	overall.Size = UDim2.new(1, 0, 0, 34)
	overall.TextXAlignment = Enum.TextXAlignment.Center
	overall.ZIndex = 2

	local name = C.text({ text = "", font = font.ui, size = 11, color = color.white, parent = button })
	name.AutomaticSize = Enum.AutomaticSize.None
	name.Position = UDim2.fromOffset(4, 66)
	name.Size = UDim2.new(1, -8, 0, 28)
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.TextYAlignment = Enum.TextYAlignment.Top
	name.TextWrapped = true
	name.ZIndex = 2

	local starsHolder = Instance.new("Frame")
	starsHolder.Name = "Stars"
	starsHolder.BackgroundTransparency = 1
	starsHolder.AnchorPoint = Vector2.new(1, 1)
	starsHolder.Position = UDim2.new(1, -6, 1, -6)
	starsHolder.Size = UDim2.fromOffset(60, 12)
	starsHolder.ZIndex = 2
	starsHolder.Parent = button

	local flag = C.flag(button, 20, 13)
	flag.frame.AnchorPoint = Vector2.new(0, 1)
	flag.frame.Position = UDim2.new(0, 6, 1, -6)

	-- Gemme de rareté (16 px, au centre bas de la carte, entre le drapeau et les étoiles).
	local rarityGem = Instance.new("ImageLabel")
	rarityGem.Name = "Rarity"
	rarityGem.BackgroundTransparency = 1
	rarityGem.AnchorPoint = Vector2.new(0.5, 1)
	rarityGem.Position = UDim2.new(0.5, 0, 1, -2)
	rarityGem.Size = UDim2.fromOffset(16, 16)
	rarityGem.ScaleType = Enum.ScaleType.Fit
	rarityGem.ZIndex = 3
	rarityGem.Parent = button

	-- Légende en dessous de la fiche (ex. « GARDIEN », « REMP. »)
	local caption = C.text({ text = "", font = font.ui, size = 11, color = color.dim, parent = button })
	caption.AnchorPoint = Vector2.new(0, 0)
	caption.Position = UDim2.new(0, 0, 1, 4)
	caption.TextXAlignment = Enum.TextXAlignment.Center

	-- Pastille (ex. n° de place dans la composition)
	local tag = Instance.new("TextLabel")
	tag.BorderSizePixel = 0
	tag.BackgroundColor3 = color.cyan
	tag.AnchorPoint = Vector2.new(1, 0)
	tag.Position = UDim2.new(1, 4, 0, -8)
	tag.Size = UDim2.fromOffset(26, 20)
	tag.FontFace = font.title
	tag.TextSize = 13
	tag.TextColor3 = color.night
	tag.Visible = false
	tag.ZIndex = 4
	tag.Parent = button

	local rarityColor = color.white
	local selectedNow = false
	local function paintStroke()
		stroke.Color = if selectedNow then color.white else rarityColor
		stroke.Thickness = if selectedNow then 3 else 1.6
		stroke.Transparency = if selectedNow then 0 else 0.1
	end

	local function set(content: Content?, captionText: string?)
		caption.Text = captionText or ""
		local def = if content then PlayerCatalog.get(content.playerId) else nil
		for _, child in starsHolder:GetChildren() do
			child:Destroy()
		end
		if not content or not def then
			tint.BackgroundColor3 = color.night
			rolePill.BackgroundColor3 = color.nightLight
			role.TextColor3 = color.dim
			role.Text = "VIDE"
			posIcon.Image = ""
			rarityGem.Image = ""
			levelPill.Visible = false
			overall.Text = ""
			name.Text = ""
			flag.frame.Visible = false
			rarityColor = color.dim
			paintStroke()
			return
		end
		local glow = Theme.rarityGlow(def.rarity)
		rarityColor = glow
		tint.BackgroundColor3 = glow
		rolePill.BackgroundColor3 = ROLE_COLOR[def.role] or color.cyan
		role.TextColor3 = color.night
		role.Text = ROLE_SHORT[def.role] or Recruitment.ROLE_NAME[def.role]
		posIcon.Image = UIImages.get("pos_" .. string.lower(def.role)) or ""
		rarityGem.Image = UIImages.get("rarity_" .. string.lower(def.rarity)) or ""
		levelPill.Visible = true
		level.Text = ("N%d"):format(content.level)
		overall.Text = tostring(content.overall)
		name.Text = ClubName.upper(def.displayName)
		local stars = C.stars(starsHolder, Theme.RARITY_STARS[def.rarity], glow, 13, 0)
		stars.AnchorPoint = Vector2.new(1, 1)
		stars.Position = UDim2.fromScale(1, 1)
		local country = Countries.get(def.country)
		flag.frame.Visible = country ~= nil
		if country then
			flag.set(country.flag)
		end
		paintStroke()
	end

	local function setSelected(selected: boolean)
		selectedNow = selected
		paintStroke()
	end

	local function setTag(text: string?)
		tag.Visible = text ~= nil
		tag.Text = text or ""
	end

	set(nil)
	return { button = button, set = set, setSelected = setSelected, setTag = setTag }
end

return PlayerTile
