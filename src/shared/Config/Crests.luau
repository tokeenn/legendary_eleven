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
	{ id = "eclair", displayName = "Éclair", image = "rbxassetid://70728849929835" },
	{ id = "flamme", displayName = "Flamme", image = "rbxassetid://124978250431319" },
	{ id = "aigle", displayName = "Aigle", image = "rbxassetid://131840619838221" },
	{ id = "loup", displayName = "Loup", image = "rbxassetid://92974254420710" },
	{ id = "etoile", displayName = "Étoile", image = "rbxassetid://72861288731668" },
	{ id = "couronne", displayName = "Couronne", image = "rbxassetid://128006138525604" },
	{ id = "vague", displayName = "Vague", image = "rbxassetid://73390906974733" },
	{ id = "montagne", displayName = "Montagne", image = "rbxassetid://116311673571045" },
	{ id = "lion", displayName = "Lion", image = "rbxassetid://137225730432981" },
	{ id = "epee", displayName = "Épée", image = "rbxassetid://136226483392980" },
	{ id = "ballon_aille", displayName = "Ballon ailé", image = "rbxassetid://72309975062185" },
	{ id = "soleil", displayName = "Soleil", image = "rbxassetid://110559869095301" },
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
