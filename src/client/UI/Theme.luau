--!strict
-- Direction artistique « Gala » (v3, docs/design/ART_DIRECTION.md) : plein écran illustré, voiles nuit,
-- filets dorés fins, boutons crème, fenêtres « parchemin », mouvements doux.
-- Seule source de couleurs, polices, formes et animations de l'UI.
-- Les anciennes clés (paper, ink, board…) sont conservées comme alias vers la palette Gala, pour que tous les
-- écrans existants suivent sans changer leur code.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Rarities =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Rarities"))

local Theme = {}

-- ─── Palette (section 2 de la charte) ──────────────────────────────────────
local night = Color3.fromHex("0A0F1C")
local abyss = Color3.fromHex("05080F")
local gold = Color3.fromHex("D9BE86")
local goldDeep = Color3.fromHex("A88B57")
local cream = Color3.fromHex("EFE7D8")
local creamLine = Color3.fromHex("D8CCB4")
local creamRow = Color3.fromHex("E3D9C6")
local ink = Color3.fromHex("4A3F33")
local slate = Color3.fromHex("3B4255")
local text = Color3.fromHex("FFFFFF")
local dim = Color3.fromHex("C9CFDA")
local ember = Color3.fromHex("C8463B")
local muted = Color3.fromHex("8A7D6B") -- texte secondaire sur crème (ink adouci)

Theme.Color = {
	-- Gala
	night = night, -- fonds, voiles (0,35 à 0,95), capsules à 0,6
	abyss = abyss, -- derrière une fenêtre (0,72)
	gold = gold, -- filets, étiquettes, onglet choisi
	goldDeep = goldDeep, -- or sur crème, ornements des parchemins
	cream = cream, -- bouton principal, parchemin
	creamLine = creamLine, -- filet intérieur des boutons crème
	creamRow = creamRow, -- lignes alternées des tableaux
	ink = ink, -- texte sur crème
	slate = slate, -- texte des boutons crème
	text = text, -- texte sur nuit
	dim = dim, -- texte secondaire sur nuit
	ember = ember, -- alertes, promo
	muted = muted, -- texte secondaire sur crème

	-- Alias des clés historiques → Gala (tous les écrans suivent la nouvelle charte).
	board = night, -- voile derrière les fiches
	paper = cream, -- fond des fiches = parchemin
	paperShade = creamRow, -- zones secondaires, cases vides
	kraft = gold, -- pastilles, onglets
	schoolBlue = goldDeep, -- jauges, boutons secondaires
	lightning = gold, -- flèche du tutoriel, éclats, énergie
	signal = cream, -- action principale (bouton crème)
	pitch = cream, -- valider, jouer (bouton crème)
	stampRed = ember, -- refuser, erreurs
	pencil = muted, -- texte secondaire
	rule = creamLine, -- séparateurs, jauges vides
	white = text,
	clip = gold,
	sakura = creamRow,
}

-- Raretés sur fond sombre (versions lumineuses ; Config/Rarities garde ses couleurs pour les fonds clairs).
Theme.RarityGlow = {
	Common = Color3.fromHex("9AA3B0"),
	Rare = Color3.fromHex("4F8EF0"),
	Epic = Color3.fromHex("A77BE0"),
	Legendary = Color3.fromHex("E6B54A"),
	Mythic = Color3.fromHex("E5554C"),
	Secret = Color3.fromHex("FFC72C"),
} :: { [string]: Color3 }
Theme.SECRET_BACKGROUND = Color3.fromHex("0B0B10")

-- Étoiles par rareté (les raretés se comptent en étoiles).
Theme.RARITY_STARS =
	{ Common = 1, Rare = 2, Epic = 3, Legendary = 4, Mythic = 5, Secret = 6 } :: { [string]: number }

-- Accents de contexte (un seul par écran, en plus de l'or).
Theme.Accent = {
	tilleuls = Color3.fromHex("7CC6DA"),
	elite = Color3.fromHex("E2BE72"),
	tournoi = Color3.fromHex("F0C35C"),
	stadium = Color3.fromHex("F0C35C"),
	office = Color3.fromHex("FFE3B0"),
} :: { [string]: Color3 }

-- ─── Formes ────────────────────────────────────────────────────────────────
Theme.CORNER = 16 -- fenêtres parchemin
Theme.CORNER_SMALL = 6 -- vignettes, onglets
Theme.CORNER_CARD = 10 -- cartes de recrue
Theme.STROKE = 1.5 -- filets or
Theme.STROKE_TRANSPARENCY = 0.25
Theme.SHADOW = 3
Theme.SHADOW_TRANSPARENCY = 0.5
Theme.BUTTON_DEPTH = 4 -- marge sous les boutons (ombre douce)
Theme.VEIL = 0.35 -- voile général
Theme.WINDOW_VEIL = 0.72 -- voile abyss derrière une fenêtre

-- ─── Couleurs de l'école du coach ──────────────────────────────────────────
-- L'école change l'écusson et l'accent de l'UI ; on lie une propriété à une couleur avec `bindSchool`.
-- Préfixe « @ » = attribut (ex. "@Fill" pour les boutons de Components).

export type SchoolColorKey = "primary" | "secondary"

Theme.School = {
	primary = goldDeep,
	secondary = gold,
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

-- ─── Typographie (section 3) ───────────────────────────────────────────────
local function family(font: Enum.Font): string
	return Font.fromEnum(font).Family
end
local serif = family(Enum.Font.Merriweather)
local sans = family(Enum.Font.BuilderSans)

Theme.Font = {
	-- Titres, noms, boutons de tirage.
	title = Font.new(serif, Enum.FontWeight.Bold),
	-- Sous-titres (en or).
	subtitle = Font.new(serif, Enum.FontWeight.Bold, Enum.FontStyle.Italic),
	-- Chiffres, étiquettes, boutons secondaires, onglets.
	ui = Font.new(sans, Enum.FontWeight.SemiBold),
	uiBold = Font.new(sans, Enum.FontWeight.Bold),
	-- Texte courant, légendes, taux.
	body = Font.new(sans, Enum.FontWeight.Regular),
	-- Super-techniques en match uniquement.
	impact = Font.fromEnum(Enum.Font.Bangers),

	-- Alias des clés historiques.
	display = Font.new(serif, Enum.FontWeight.Bold),
	label = Font.new(sans, Enum.FontWeight.Bold),
	hand = Font.new(sans, Enum.FontWeight.Medium),
	typewriter = Font.new(sans, Enum.FontWeight.Regular),
}

-- Tailles de référence (1280×720, adaptées par UIScale).
Theme.Size = {
	title = 58,
	subtitle = 36,
	window = 32,
	pull = 21,
	body = 15,
	caption = 13,
	tag = 12,
}

-- ─── Animations (section 5) ────────────────────────────────────────────────
Theme.Tween = {
	open = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	close = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	banner = TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
	featured = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	pressDown = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	pressUp = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	flashIn = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	flashOut = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	reveal = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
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
}
Theme.CASCADE = 0.04 -- écart entre éléments d'une cascade (s)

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

-- Tween qui respecte « Réduire les animations » (boucles coupées, transitions instantanées).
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
-- Majuscules accentuées écrites à la main : string.upper ne gère pas l'UTF-8.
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

-- Couleur d'une rareté sur fond clair (Config) ou sombre (version lumineuse).
function Theme.rarityInk(rarity: Rarities.Rarity): Color3
	return Rarities.INFO[rarity].color
end

function Theme.rarityGlow(rarity: Rarities.Rarity): Color3
	return Theme.RarityGlow[rarity] or Rarities.INFO[rarity].color
end

-- Couleur plus claire (survol) : mélange vers le blanc.
function Theme.lighten(c: Color3, amount: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), amount)
end

-- Clarté perçue (0 à 1) : sert à choisir le style d'un bouton à partir de sa couleur.
function Theme.luminance(c: Color3): number
	return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
end

return Theme
