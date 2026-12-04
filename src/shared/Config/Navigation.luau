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
	requiredLevel: number?, -- refus serveur si le niveau d'équipe est inférieur (nil = ouvert)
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
		state = "open",
		color = Color3.fromHex("E9B949"),
		screen = Vector2.new(645.4, 259.2),
		location = "Academy",
		requiredLevel = 10,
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
		requiredLevel = 20,
		image = "travel_stadium",
		recruitment = "Pas de tirage ici",
	},
	{
		id = "nova",
		name = "STADE INVASION NOVA",
		sub = "Stade du boss · statue oni",
		level = 45,
		state = "locked",
		color = Color3.fromHex("C13BFF"),
		screen = Vector2.new(752.0, 132.0),
		location = "Nova",
		requiredLevel = 45,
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
