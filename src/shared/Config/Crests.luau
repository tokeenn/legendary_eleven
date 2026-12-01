--!strict
-- Écussons du club (ONBOARD-001) : 12 emblèmes ORIGINAUX (pas de copie d'une licence). `image` reste vide tant que
-- Claude Desktop n'a pas livré les 512 px ; l'UI attend ses maquettes.

export type Crest = {
	id: string,
	displayName: string,
	image: string, -- rbxassetid du PNG 512 px ("" = pas encore livré)
}

local Crests = {}

Crests.LIST = {
	{ id = "eclair", displayName = "Éclair", image = "" },
	{ id = "flamme", displayName = "Flamme", image = "" },
	{ id = "aigle", displayName = "Aigle", image = "" },
	{ id = "loup", displayName = "Loup", image = "" },
	{ id = "etoile", displayName = "Étoile", image = "" },
	{ id = "couronne", displayName = "Couronne", image = "" },
	{ id = "vague", displayName = "Vague", image = "" },
	{ id = "montagne", displayName = "Montagne", image = "" },
	{ id = "lion", displayName = "Lion", image = "" },
	{ id = "epee", displayName = "Épée", image = "" },
	{ id = "ballon_aille", displayName = "Ballon ailé", image = "" },
	{ id = "soleil", displayName = "Soleil", image = "" },
} :: { Crest }

Crests.BY_ID = {} :: { [string]: Crest }
for _, crest in Crests.LIST do
	assert(Crests.BY_ID[crest.id] == nil, "Écusson en double : " .. crest.id)
	Crests.BY_ID[crest.id] = crest
end

function Crests.get(id: unknown): Crest?
	return if type(id) == "string" then Crests.BY_ID[id] else nil
end

return Crests
