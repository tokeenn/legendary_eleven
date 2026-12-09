--!strict
-- Carte de navigation (Carte_Navigation.md) : destinations, états et positions des épingles
-- (positions écran en 1280×720, source assets/blender/ui/map/pins.json).
-- La carte est distincte du bus d'histoire : elle s'ouvre à tout moment et téléporte.

export type DestinationId = "lobby" | "college" | "elite" | "stade" | "nova" | "berge" | "montagne"

export type PinState = "current" | "open" | "locked" | "soon"

export type Pin = {
	id: DestinationId,
	name: string,
	sub: string,
	level: number, -- niveau conseillé / requis (affiché)
	state: PinState,
	color: Color3,
	screen: Vector2, -- position de l'épingle dans le repère 1280×720
	location: string?, -- "Field" | "Office" | "Academy" | "Stadium" (nil = bientôt)
	requiredLevel: number?, -- refus serveur si le niveau d'équipe est inférieur (nil = pas de niveau requis)
	unlock: string?, -- condition de déblocage : "story:<équipe>" (battue) ou "quest:<id>" (lancée ou terminée) ; nil = aucune
	image: string?, -- clé Config/UIImages de la miniature
	recruitment: string, -- ligne « recrutement » du panneau
}

local Navigation = {}

Navigation.MAP_SIZE = Vector2.new(1280, 720)
Navigation.PANEL = { x = 900, y = 96, width = 356, height = 520 }

Navigation.PINS = {
	{
		id = "lobby",
		name = "PLACE DES LÉGENDES",
		sub = "Lobby · invocation, boutiques, match amical",
		level = 1,
		state = "current",
		color = Color3.fromHex("FF5A36"),
		screen = Vector2.new(523.1, 436.5),
		location = "Field",
		image = "travel_lobby",
		recruitment = "Invocation disponible",
	},
	{
		id = "college",
		name = "COLLÈGE DES TILLEULS",
		sub = "Collège de départ · terrain",
		level = 1,
		state = "open",
		color = Color3.fromHex("3FB8FF"),
		screen = Vector2.new(242.1, 460.8),
		location = "College",
		image = "travel_tilleuls",
		recruitment = "Pas de tirage ici",
	},
	{
		id = "elite",
		name = "ACADÉMIE D'ÉLITE",
		sub = "Recrutement prestige · stade de verre",
		level = 10,
		state = "locked", -- ouverte par la quête de repérage (unlock)
		color = Color3.fromHex("E9B949"),
		screen = Vector2.new(645.4, 259.2),
		location = "Academy",
		unlock = "quest:p1_c3b_academie",
		image = "travel_academy",
		recruitment = "Packs prestige",
	},
	{
		id = "stade",
		name = "STADE NATIONAL",
		sub = "Grands matchs du tournoi",
		level = 20,
		state = "locked",
		color = Color3.fromHex("9B5CF0"),
		screen = Vector2.new(811.9, 365.0),
		location = "Stadium",
		unlock = "story:academie_elite", -- victoire contre l'Académie d'Élite (finale régionale)
		image = "travel_stadium",
		recruitment = "Pas de tirage ici",
	},
	{
		id = "nova",
		name = "STADE INVASION NOVA",
		sub = "Stade du boss · statue oni",
		level = 99,
		state = "locked",
		color = Color3.fromHex("C13BFF"),
		screen = Vector2.new(752.0, 132.0),
		location = "Nova",
		requiredLevel = 99,
		image = "travel_stadium",
		recruitment = "—",
	},
	{
		id = "berge",
		name = "TERRAIN DE LA BERGE",
		sub = "Bientôt",
		level = 0,
		state = "soon",
		color = Color3.fromHex("3FD6A8"),
		screen = Vector2.new(517.2, 617.0),
		recruitment = "—",
	},
	{
		id = "montagne",
		name = "TERRAIN DE MONTAGNE",
		sub = "Bientôt",
		level = 0,
		state = "soon",
		color = Color3.fromHex("8C96A6"),
		screen = Vector2.new(661.0, 139.8),
		recruitment = "—",
	},
} :: { Pin }

Navigation.BY_ID = {} :: { [DestinationId]: Pin }
for _, pin in Navigation.PINS do
	Navigation.BY_ID[pin.id] = pin
end

-- Contexte du déblocage (rempli côté serveur par NavigationService) : équipes battues, quêtes terminées / lancées.
export type UnlockContext = {
	storyBeaten: { [string]: boolean },
	questsDone: { [string]: boolean },
	questsActive: { [string]: boolean },
}

-- Condition `unlock` remplie ? (« quest: » = quête lancée ou terminée : le repérage se termine en arrivant sur le lieu.)
function Navigation.unlockMet(pin: Pin, context: UnlockContext): boolean
	local condition = pin.unlock
	if condition == nil then
		return true
	end
	local kind, id = string.match(condition, "^(%a+):(.+)$")
	if kind == "story" and id then
		return context.storyBeaten[id] == true
	elseif kind == "quest" and id then
		return context.questsDone[id] == true or context.questsActive[id] == true
	end
	return false
end

-- Lieux débloqués d'un joueur (id de l'épingle -> true) d'après ses données (PlayerData : storyBeaten, questLog).
function Navigation.unlockedFor(
	storyBeaten: { [string]: boolean },
	done: { [string]: boolean },
	active: { [string]: any }
): { [string]: boolean }
	local active_: { [string]: boolean } = {}
	for id in active do
		active_[id] = true
	end
	local context: UnlockContext = { storyBeaten = storyBeaten, questsDone = done, questsActive = active_ }
	local result: { [string]: boolean } = {}
	for _, pin in Navigation.PINS do
		result[pin.id] = Navigation.unlockMet(pin, context)
	end
	return result
end

-- Épingle du lieu courant d'après l'attribut Location.
Navigation.CURRENT_BY_LOCATION = {
	Field = "lobby",
	College = "college",
	-- Bureau : pas d'épingle courante (il est dans le collège, mais on doit pouvoir sortir vers le terrain du collège).
	Academy = "elite",
	Stadium = "stade",
	Nova = "nova",
} :: { [string]: DestinationId }

return Navigation
