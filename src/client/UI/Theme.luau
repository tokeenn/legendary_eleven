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

-- ─── Couleurs de l'école du coach ──────────────────────────────────────────
-- Le bandeau, les boutons et les notes « d'école » prennent les couleurs de l'école choisie.
-- On lie une propriété à une couleur avec `bindSchool` ; `applySchool` met tout à jour.
-- Préfixe « @ » = attribut (ex. "@Fill" pour les boutons de Components).

export type SchoolColorKey = "primary" | "secondary"

Theme.School = {
	primary = Theme.Color.schoolBlue,
	secondary = Theme.Color.lightning,
} :: { [SchoolColorKey]: Color3 }

type Binding = { property: string, key: SchoolColorKey }
local bindings: { [Instance]: { Binding } } = setmetatable({}, { __mode = "k" }) :: any

local function write(instance: Instance, property: string, value: Color3)
	if string.sub(property, 1, 1) == "@" then
		instance:SetAttribute(string.sub(property, 2), value)
	else
		(instance :: any)[property] = value
	end
end

function Theme.bindSchool(instance: Instance, property: string, key: SchoolColorKey)
	local list = bindings[instance]
	if not list then
		list = {}
		bindings[instance] = list
		instance.Destroying:Once(function()
			bindings[instance] = nil
		end)
	end
	table.insert(list, { property = property, key = key })
	write(instance, property, Theme.School[key])
end

-- Renvoie true si les couleurs ont changé.
function Theme.applySchool(primary: Color3, secondary: Color3): boolean
	if Theme.School.primary == primary and Theme.School.secondary == secondary then
		return false
	end
	Theme.School.primary = primary
	Theme.School.secondary = secondary
	for instance, list in bindings do
		for _, binding in list do
			write(instance, binding.property, Theme.School[binding.key])
		end
	end
	return true
end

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
