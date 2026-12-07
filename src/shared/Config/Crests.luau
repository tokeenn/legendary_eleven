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
	{ id = "eclair", displayName = "Éclair", image = "rbxassetid://101288676858120" },
	{ id = "flamme", displayName = "Flamme", image = "rbxassetid://111313569743144" },
	{ id = "aigle", displayName = "Aigle", image = "rbxassetid://109362624912461" },
	{ id = "loup", displayName = "Loup", image = "rbxassetid://137710586091717" },
	{ id = "etoile", displayName = "Étoile", image = "rbxassetid://114561991105660" },
	{ id = "couronne", displayName = "Couronne", image = "rbxassetid://120223921790741" },
	{ id = "vague", displayName = "Vague", image = "rbxassetid://133552157699432" },
	{ id = "montagne", displayName = "Montagne", image = "rbxassetid://100264490529373" },
	{ id = "lion", displayName = "Lion", image = "rbxassetid://108415686075955" },
	{ id = "epee", displayName = "Épée", image = "rbxassetid://96140716922922" },
	{ id = "ballon_aille", displayName = "Ballon ailé", image = "rbxassetid://81568240139620" },
	{ id = "soleil", displayName = "Soleil", image = "rbxassetid://85124751635704" },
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
