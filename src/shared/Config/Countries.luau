--!strict
-- Nationalités des joueurs (première étape de la révélation d'une recrue).
-- Drapeaux simplifiés, dessinés en UI (aucune image, aucun emoji) : bandes + motif optionnel.

export type Flag = {
	stripes: { Color3 }, -- bandes de même largeur, dans l'ordre
	vertical: boolean, -- true = bandes verticales (gauche → droite)
	weights: { number }?, -- largeurs relatives des bandes (sinon égales)
	disc: Color3?, -- disque centré (ex. Japon)
	cross: Color3?, -- croix centrée (ex. Angleterre)
}

export type Country = {
	id: string,
	displayName: string,
	flag: Flag,
}

local hex = Color3.fromHex
local WHITE = hex("FFFFFF")

local Countries = {}

Countries.LIST = {
	{
		id = "fr",
		displayName = "France",
		flag = { stripes = { hex("0055A4"), WHITE, hex("EF4135") }, vertical = true },
	},
	{
		id = "jp",
		displayName = "Japon",
		flag = { stripes = { WHITE }, vertical = false, disc = hex("BC002D") },
	},
	{
		id = "ng",
		displayName = "Nigeria",
		flag = { stripes = { hex("008751"), WHITE, hex("008751") }, vertical = true },
	},
	{
		id = "pt",
		displayName = "Portugal",
		flag = { stripes = { hex("006600"), hex("FF0000") }, vertical = true, weights = { 2, 3 } },
	},
	{
		id = "de",
		displayName = "Allemagne",
		flag = { stripes = { hex("000000"), hex("DD0000"), hex("FFCE00") }, vertical = false },
	},
	{
		id = "ua",
		displayName = "Ukraine",
		flag = { stripes = { hex("0057B7"), hex("FFD700") }, vertical = false },
	},
	{
		id = "mx",
		displayName = "Mexique",
		flag = { stripes = { hex("006847"), WHITE, hex("CE1126") }, vertical = true },
	},
	{
		id = "ie",
		displayName = "Irlande",
		flag = { stripes = { hex("169B62"), WHITE, hex("FF883E") }, vertical = true },
	},
	{
		id = "ro",
		displayName = "Roumanie",
		flag = { stripes = { hex("002B7F"), hex("FCD116"), hex("CE1126") }, vertical = true },
	},
	{
		id = "gb_eng",
		displayName = "Angleterre",
		flag = { stripes = { WHITE }, vertical = false, cross = hex("CE1124") },
	},
	{
		id = "es",
		displayName = "Espagne",
		flag = {
			stripes = { hex("AA151B"), hex("F1BF00"), hex("AA151B") },
			vertical = false,
			weights = { 1, 2, 1 },
		},
	},
	-- Joueur sans passé connu : drapeau vierge, gris crayon.
	{
		id = "unknown",
		displayName = "Inconnu",
		flag = { stripes = { hex("8A8577") }, vertical = false },
	},
} :: { Country }

Countries.BY_ID = {} :: { [string]: Country }
for _, country in Countries.LIST do
	assert(Countries.BY_ID[country.id] == nil, "Pays en double : " .. country.id)
	local flag = country.flag
	assert(#flag.stripes > 0, "Drapeau sans bande : " .. country.id)
	assert(
		flag.weights == nil or #flag.weights == #flag.stripes,
		"Largeurs de bandes incohérentes : " .. country.id
	)
	Countries.BY_ID[country.id] = country
end

function Countries.get(id: string?): Country?
	return if id then Countries.BY_ID[id] else nil
end

return Countries
