--!strict
-- Direction artistique « Campus » : l'interface reprend le rendu Blender de l'intro (Collège des Tilleuls) —
-- blanc, marine des bandeaux, bleu ciel, vert d'eau de la tour, sakura (voir docs/design/ART_DIRECTION.md).
-- Seule source de couleurs, polices, formes et animations de l'UI.
-- Les noms des clés sont conservés (paper, ink…) pour que tout l'existant suive sans changement.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rarities =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Rarities"))

local Theme = {}

-- Couleurs relevées dans la palette Blender (T_Palette) de la carte.
Theme.Color = {
	ink = Color3.fromHex("26324A"), -- marine sombre : textes, contours
	board = Color3.fromHex("1C2740"), -- fond d'assombrissement derrière les fiches
	paper = Color3.fromHex("FFFFFF"), -- fond des fiches
	paperShade = Color3.fromHex("E4E8EC"), -- zones secondaires, cases vides
	kraft = Color3.fromHex("9CC3DB"), -- bleu ciel : onglets, pastilles, dossiers
	schoolBlue = Color3.fromHex("2E4A7D"), -- marine des bandeaux de l'école
	lightning = Color3.fromHex("FFD23F"), -- énergie : flèche, jauges, éclats
	signal = Color3.fromHex("E86A92"), -- sakura foncé : action principale (recruter)
	pitch = Color3.fromHex("4FA34A"), -- vert pelouse : valider, jouer
	stampRed = Color3.fromHex("C0503A"), -- refuser, erreurs
	pencil = Color3.fromHex("7C8597"), -- texte secondaire
	rule = Color3.fromHex("C9D6E6"), -- séparateurs, jauges vides
	white = Color3.fromHex("FFFFFF"),
	clip = Color3.fromHex("5FA394"), -- vert d'eau de la tour : accent secondaire
	sakura = Color3.fromHex("F6C6D4"), -- rose clair des cerisiers : fonds d'accent
}

-- Formes : coins arrondis, ombre nette décalée (sans flou), contour fin.
Theme.CORNER = 12
Theme.CORNER_SMALL = 8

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
	-- Texte courant (anciennement « manuscrit ») : sans empattement net et lisible sur mobile.
	hand = Font.new(family(Enum.Font.BuilderSans), Enum.FontWeight.Medium),
	-- Petites légendes, taux, notes de bas de fiche.
	typewriter = Font.new(family(Enum.Font.BuilderSans), Enum.FontWeight.Regular),
	-- Uniquement les super-techniques en match.
	impact = Font.fromEnum(Enum.Font.Bangers),
}

Theme.STROKE = 2
Theme.SHADOW = 5
Theme.SHADOW_TRANSPARENCY = 0.7 -- ombre marine nette, adoucie par la transparence (pas de flou)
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
