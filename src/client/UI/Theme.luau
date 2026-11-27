--!strict
-- Direction artistique « Le carnet du coach » (voir docs/design/ART_DIRECTION.md).
-- Seule source de couleurs, polices et animations de l'UI.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rarities =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Rarities"))

local Theme = {}

Theme.Color = {
	ink = Color3.fromHex("1B2440"),
	board = Color3.fromHex("14213D"),
	paper = Color3.fromHex("F2EAD3"),
	paperShade = Color3.fromHex("E3D7B8"),
	kraft = Color3.fromHex("E2C27A"),
	schoolBlue = Color3.fromHex("1E4FA3"),
	lightning = Color3.fromHex("FFC72C"),
	signal = Color3.fromHex("FF6A13"),
	pitch = Color3.fromHex("2E8B3E"),
	stampRed = Color3.fromHex("C8312B"),
	pencil = Color3.fromHex("8A8577"),
	rule = Color3.fromHex("B9C7DD"),
	white = Color3.fromHex("FFFFFF"),
	clip = Color3.fromHex("5A5F6B"),
}

local function family(font: Enum.Font): string
	return Font.fromEnum(font).Family
end

Theme.Font = {
	display = Font.new(family(Enum.Font.Oswald), Enum.FontWeight.Bold),
	label = Font.new(family(Enum.Font.Oswald), Enum.FontWeight.Medium),
	hand = Font.fromEnum(Enum.Font.PatrickHand),
	typewriter = Font.fromEnum(Enum.Font.SpecialElite),
	impact = Font.fromEnum(Enum.Font.Bangers),
}

Theme.STROKE = 3
Theme.SHADOW = 6
Theme.BUTTON_DEPTH = 5

Theme.Tween = {
	snap = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	pop = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	slam = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	settle = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	fade = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

-- Libellés de tampon (majuscules accentuées écrites à la main : string.upper ne gère pas l'UTF-8).
Theme.RARITY_STAMP = {
	Common = "COMMUN",
	Rare = "RARE",
	Epic = "ÉPIQUE",
	Legendary = "LÉGENDAIRE",
	Mythic = "MYTHIQUE",
} :: { [Rarities.Rarity]: string }

Theme.TIER_LABEL = {
	unknown = "INCONNU",
	["local"] = "LOCAL",
	regional = "RÉGIONAL",
	national = "NATIONAL",
	world = "MONDIAL",
	legendary = "LÉGENDAIRE",
} :: { [string]: string }

Theme.STYLE_LABEL = {
	Power = "PUISSANCE",
	Technique = "TECHNIQUE",
	Speed = "VITESSE",
	Mind = "MENTAL",
} :: { [string]: string }

function Theme.rarityInk(rarity: Rarities.Rarity): Color3
	return Rarities.INFO[rarity].color
end

return Theme
