--!strict
-- Direction artistique « Arène » (v4, docs/design/ART_DIRECTION.md) : jeu de foot anime — diagonales,
-- typo grasse italique, rubans, gros chiffres orange, boutons cyan/jaune, cartes de rareté.
-- Seule source de couleurs, polices, formes et animations de l'UI.
-- Les anciennes clés (paper, ink, board, cream, gold…) sont conservées comme alias vers Arène, pour que tous les
-- écrans existants suivent sans changer leur code.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Rarities =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Rarities"))

local Theme = {}

-- ─── Palette (section 2 de la charte) ──────────────────────────────────────
local night = Color3.fromHex("0B1430")
local abyss = Color3.fromHex("0A1024")
local nightLight = Color3.fromHex("14245A")
local cyan = Color3.fromHex("2EE6FF")
local cyanDeep = Color3.fromHex("0A9EC4")
local yellow = Color3.fromHex("FFD23F")
local yellowDeep = Color3.fromHex("C98A00")
local orange = Color3.fromHex("FF8A1F")
local red = Color3.fromHex("E8333A")
local white = Color3.fromHex("FFFFFF")
local dim = Color3.fromHex("C9CFDA")

Theme.Color = {
	-- Arène
	night = night, -- panneaux 0,85–0,96, bandeau bas
	abyss = abyss, -- ombres, voiles
	nightLight = nightLight, -- lignes alternées, cartes
	cyan = cyan, -- action principale, jauges, filets d'en-tête
	cyanDeep = cyanDeep, -- tranche du bouton cyan
	yellow = yellow, -- offre multiple, Notoriété
	yellowDeep = yellowDeep,
	orange = orange, -- gros chiffres, blocs d'icône
	red = red, -- alerte, promo, fermer
	white = white,
	text = white,
	dim = dim,
	ember = red,

	-- Alias historiques → Arène (tous les écrans suivent la nouvelle charte).
	board = abyss,
	paper = night,
	paperShade = nightLight,
	kraft = orange,
	schoolBlue = cyanDeep,
	lightning = yellow,
	signal = cyan,
	pitch = cyan,
	stampRed = red,
	pencil = dim,
	rule = nightLight,
	clip = orange,
	sakura = nightLight,
	gold = cyan, -- filets, étiquettes
	goldDeep = cyanDeep,
	cream = cyan, -- bouton principal
	creamLine = white, -- filet intérieur
	creamRow = nightLight, -- lignes alternées
	ink = white, -- texte sur panneau nuit
	slate = night, -- texte sur cyan/jaune
	muted = dim,
}

-- Raretés (blocs pleins, étoiles en nuit dessus).
Theme.RarityGlow = {
	Common = Color3.fromHex("8C96A6"),
	Rare = Color3.fromHex("2F7BFF"),
	Epic = Color3.fromHex("9B5CF0"),
	Legendary = Color3.fromHex("F5B82E"),
	Mythic = Color3.fromHex("F0453A"),
	Secret = Color3.fromHex("FFC72C"),
} :: { [string]: Color3 }
Theme.SECRET_BACKGROUND = Color3.fromHex("0B0B10")

-- Étoiles par rareté (les raretés se comptent en étoiles).
Theme.RARITY_STARS =
	{ Common = 1, Rare = 2, Epic = 3, Legendary = 4, Mythic = 5, Secret = 6 } :: { [string]: number }

-- Routes de match (PROMPT_UI_Quetes_Routes.md § 4) : halo des coffres par rareté, vert « gagné », gris verrouillé.
Theme.ChestHalo = {
	common = Color3.fromHex("C8AA82"),
	rare = Color3.fromHex("4F8BFF"),
	epic = Color3.fromHex("B07CFF"),
	legendary = Color3.fromHex("FFC94A"),
	mythic = Color3.fromHex("FF5A7A"),
} :: { [string]: Color3 }
Theme.RouteColor = {
	won = Color3.fromHex("3FD6A8"),
	locked = Color3.fromHex("5C6884"),
	next = Color3.fromHex("3A5BD9"),
	label = Color3.fromHex("C9CFDA"),
}

-- Accents de contexte (un seul par écran, en plus du cyan).
Theme.Accent = {
	tilleuls = Color3.fromHex("3FB8FF"),
	elite = Color3.fromHex("E9B949"),
	tournoi = Color3.fromHex("FF5A36"),
	cible = Color3.fromHex("3FD6A8"),
	stadium = Color3.fromHex("FF5A36"),
	office = Color3.fromHex("FFE3B0"),
} :: { [string]: Color3 }

-- ─── Formes ────────────────────────────────────────────────────────────────
Theme.SKEW = 0.32 -- pente de toutes les diagonales (haut décalé de 32 % de la hauteur)
Theme.CORNER = 4 -- panneaux Arène : angles nets (les diagonales viennent des sprites/rotations)
Theme.CORNER_SMALL = 3
Theme.CORNER_CARD = 6
Theme.STROKE = 2
Theme.STROKE_TRANSPARENCY = 0
Theme.SHADOW = 4
Theme.SHADOW_TRANSPARENCY = 0.5
Theme.BUTTON_DEPTH = 6 -- tranche du bouton « physique »
Theme.VEIL = 0.3
Theme.WINDOW_VEIL = 0.72

-- ─── Couleurs de l'école du coach ──────────────────────────────────────────
-- L'école change l'écusson et l'accent de l'UI ; on lie une propriété à une couleur avec `bindSchool`.
export type SchoolColorKey = "primary" | "secondary"

Theme.School = {
	primary = cyan,
	secondary = yellow,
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

-- ─── Typographie (spec Arène § 8, UI-007) ──────────────────────────────────
-- Familles installées avec Studio. BuilderSans n'est plus utilisé dans l'interface.
local MONTSERRAT = "rbxasset://fonts/families/Montserrat.json"
local TITILLIUM = "rbxasset://fonts/families/TitilliumWeb.json"
-- Affichage : titres, gros chiffres, boutons principaux, onglets, monnaies (900 italique, capitales).
local heavy = Font.new(MONTSERRAT, Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
-- Interface : libellés, boutons secondaires, pastilles, étiquettes, noms sur cartes (800 italique, capitales).
local interface = Font.new(MONTSERRAT, Enum.FontWeight.ExtraBold, Enum.FontStyle.Italic)
-- Texte courant : descriptions, aide, taux détaillés, tutoriel (600 droit, casse normale).
local body = Font.new(TITILLIUM, Enum.FontWeight.SemiBold)

Theme.Font = {
	title = heavy,
	subtitle = heavy,
	ui = interface,
	uiBold = interface,
	body = body,
	-- Notes (600 italique).
	note = Font.new(TITILLIUM, Enum.FontWeight.SemiBold, Enum.FontStyle.Italic),
	-- Super-techniques en match uniquement.
	impact = Font.fromEnum(Enum.Font.Bangers),
	-- Textes posés dans le monde 3D (hologrammes, zones, panneaux).
	world = heavy,

	-- Alias historiques.
	display = heavy,
	label = interface,
	hand = body,
	typewriter = body,
}

-- Planchers de taille réelle après échelle (§ 8, mobile) : à passer à Layout `L.textSize(ref, floor)`.
Theme.FontFloor = {
	body = 13,
	ui = 12,
	button = 16,
}

-- Tailles de référence (1280×720, adaptées par UIScale).
Theme.Size = {
	title = 60,
	subtitle = 30,
	window = 32,
	pull = 22,
	body = 15,
	caption = 13,
	tag = 13,
}

-- ─── Animations (section 5) ────────────────────────────────────────────────
Theme.Tween = {
	open = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	close = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	slide = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	banner = TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
	featured = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	pressDown = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	pressUp = TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	flashIn = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	flashOut = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	reveal = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	window = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	shine = TweenInfo.new(0.6, Enum.EasingStyle.Linear),
	breathe = TweenInfo.new(2.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	float = TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	-- Alias historiques.
	snap = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	pop = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	slam = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	settle = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	fade = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	-- Monnaies (§ 9) : défilement du nombre et bond de l'icône à chaque gain.
	count = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	bounce = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
}
Theme.CASCADE = 0.05 -- écart entre éléments d'une cascade (s)

-- Option « Réduire les animations » : les tweens sont alors appliqués instantanément et les boucles coupées.
Theme.reducedMotion = false
local motionListeners: { (boolean) -> () } = {}

function Theme.setReducedMotion(value: boolean)
	Theme.reducedMotion = value
	for _, listener in motionListeners do
		task.spawn(listener, value)
	end
end

function Theme.onReducedMotion(listener: (boolean) -> ())
	table.insert(motionListeners, listener)
end

function Theme.tween(instance: Instance, info: TweenInfo, goals: { [string]: any }): Tween?
	if Theme.reducedMotion then
		if info.RepeatCount ~= 0 then
			return nil
		end
		for prop, value in goals do
			(instance :: any)[prop] = value
		end
		return nil
	end
	local tween = TweenService:Create(instance, info, goals)
	tween:Play()
	return tween
end

-- ─── Libellés ──────────────────────────────────────────────────────────────
Theme.RARITY_STAMP = {
	Common = "COMMUN",
	Rare = "RARE",
	Epic = "ÉPIQUE",
	Legendary = "LÉGENDAIRE",
	Mythic = "MYTHIQUE",
	Secret = "SECRET",
} :: { [Rarities.Rarity]: string }

Theme.RARITY_NAME = {
	Common = "Commun",
	Rare = "Rare",
	Epic = "Épique",
	Legendary = "Légendaire",
	Mythic = "Mythique",
	Secret = "Secret",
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

function Theme.rarityGlow(rarity: Rarities.Rarity): Color3
	return Theme.RarityGlow[rarity] or Rarities.INFO[rarity].color
end

function Theme.lighten(c: Color3, amount: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), amount)
end

function Theme.luminance(c: Color3): number
	return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
end

return Theme
