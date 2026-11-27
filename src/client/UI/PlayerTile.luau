--!strict
-- Petite fiche joueur (effectif, composition) : bandeau de poste à l'encre de rareté,
-- note générale, nom, drapeau, niveau. Taille fixe, cliquable.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Countries = require(Config:WaitForChild("Countries"))
local Recruitment = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Recruitment"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local color = Theme.Color
local font = Theme.Font

local ROLE_SHORT = { GK = "GB", DF = "DÉF", MF = "MIL", FW = "ATT" }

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
	local button = Instance.new("TextButton")
	button.Name = "PlayerTile"
	button.Text = ""
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.BackgroundColor3 = color.paper
	button.Size = UDim2.fromOffset(PlayerTile.WIDTH, PlayerTile.HEIGHT)
	button.LayoutOrder = order
	button.Parent = parent
	local stroke = C.stroke(button, color.ink, 3)

	local band = Instance.new("Frame")
	band.BorderSizePixel = 0
	band.Size = UDim2.new(1, 0, 0, 24)
	band.Parent = button
	local role = C.text({ text = "", font = font.label, size = 13, color = color.white, parent = band })
	role.AutomaticSize = Enum.AutomaticSize.None
	role.Size = UDim2.fromScale(1, 1)
	role.TextXAlignment = Enum.TextXAlignment.Center
	role.TextYAlignment = Enum.TextYAlignment.Center

	local overall = C.text({ text = "", font = font.display, size = 34, parent = button })
	overall.Position = UDim2.fromOffset(0, 26)
	overall.TextXAlignment = Enum.TextXAlignment.Center

	local name = C.text({ text = "", font = font.label, size = 13, parent = button })
	name.AutomaticSize = Enum.AutomaticSize.None
	name.Position = UDim2.fromOffset(4, 70)
	name.Size = UDim2.new(1, -8, 0, 32)
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.TextYAlignment = Enum.TextYAlignment.Top

	local flag = C.flag(button, 20, 13)
	flag.frame.AnchorPoint = Vector2.new(0, 1)
	flag.frame.Position = UDim2.new(0, 6, 1, -6)

	local level =
		C.text({ text = "", font = font.typewriter, size = 11, color = color.pencil, parent = button })
	level.AnchorPoint = Vector2.new(1, 1)
	level.Position = UDim2.new(1, -6, 1, -4)
	level.Size = UDim2.fromOffset(60, 0)
	level.TextXAlignment = Enum.TextXAlignment.Right

	-- Légende en dessous de la fiche (ex. « GARDIEN », « REMP. »)
	local caption =
		C.text({ text = "", font = font.typewriter, size = 11, color = color.paper, parent = button })
	caption.AnchorPoint = Vector2.new(0, 0)
	caption.Position = UDim2.new(0, 0, 1, 4)
	caption.TextXAlignment = Enum.TextXAlignment.Center

	-- Pastille (ex. n° de place dans la composition)
	local tag = Instance.new("TextLabel")
	tag.BorderSizePixel = 0
	tag.BackgroundColor3 = color.lightning
	tag.AnchorPoint = Vector2.new(1, 0)
	tag.Position = UDim2.new(1, 4, 0, -6)
	tag.Size = UDim2.fromOffset(26, 20)
	tag.FontFace = font.display
	tag.TextSize = 13
	tag.TextColor3 = color.ink
	tag.Visible = false
	tag.ZIndex = 3
	tag.Parent = button
	C.stroke(tag, color.ink, 2)

	local function set(content: Content?, captionText: string?)
		caption.Text = captionText or ""
		local def = if content then PlayerCatalog.get(content.playerId) else nil
		if not content or not def then
			button.BackgroundColor3 = color.paperShade
			band.BackgroundColor3 = color.pencil
			role.Text = "VIDE"
			overall.Text = ""
			name.Text = ""
			level.Text = ""
			flag.frame.Visible = false
			return
		end
		button.BackgroundColor3 = color.paper
		band.BackgroundColor3 = Theme.rarityInk(def.rarity)
		role.Text = ROLE_SHORT[def.role] or Recruitment.ROLE_NAME[def.role]
		overall.Text = tostring(content.overall)
		name.Text = def.displayName
		level.Text = ("NIV. %d"):format(content.level)
		local country = Countries.get(def.country)
		flag.frame.Visible = country ~= nil
		if country then
			flag.set(country.flag)
		end
	end

	local function setSelected(selected: boolean)
		stroke.Color = if selected then color.lightning else color.ink
		stroke.Thickness = if selected then 5 else 3
	end

	local function setTag(text: string?)
		tag.Visible = text ~= nil
		tag.Text = text or ""
	end

	set(nil)
	return { button = button, set = set, setSelected = setSelected, setTag = setTag }
end

return PlayerTile
