--!strict
-- Destinations du bus d'équipe (menu de voyage, DA Gala). Source de vérité des cartes du menu.
-- `image` = clé de Config/UIImages (vignette et fond plein écran) ; `accent` = clé de Theme.Accent.
-- `requiredTier` = palier de Notoriété minimal (Config/Notoriety) ; nil = toujours ouvert.
-- `location` = valeur envoyée au serveur (Remotes.GoTo).

export type DestinationId = "Field" | "College" | "Academy" | "Stadium" | "Office"

export type Destination = {
	id: DestinationId,
	label: string,
	subtitle: string,
	image: string,
	accent: string,
	requiredTier: string?,
}

local Travel = {}

Travel.LIST = {
	{
		id = "Field",
		label = "PLACE DES LÉGENDES",
		subtitle = "Le hub de nuit du club",
		image = "travel_lobby",
		accent = "tilleuls",
	},
	{
		id = "College",
		label = "COLLÈGE DES TILLEULS",
		subtitle = "Le terrain d'entraînement",
		image = "travel_tilleuls",
		accent = "tilleuls",
	},
	{
		id = "Academy",
		label = "ACADÉMIE D'ÉLITE",
		subtitle = "Clair-obscur royal",
		image = "travel_academy",
		accent = "elite",
	},
	{
		id = "Stadium",
		label = "GRAND STADE NATIONAL",
		subtitle = "Le grand match",
		image = "travel_stadium",
		accent = "stadium",
	},
	{
		id = "Office",
		label = "BUREAU DU COACH",
		subtitle = "Gestion du club",
		image = "travel_office",
		accent = "office",
	},
} :: { Destination }

Travel.BY_ID = {} :: { [DestinationId]: Destination }
for _, destination in Travel.LIST do
	Travel.BY_ID[destination.id] = destination
end

return Travel
