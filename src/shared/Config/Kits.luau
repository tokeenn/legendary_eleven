--!strict
-- Maillots (ART-006) : un maillot = gabarits Roblox Shirt / Pants (585 × 559, livrés par Claude Desktop) + couleurs de
-- repli (tant que les gabarits ne sont pas téléversés, ou pour les corps sans vêtement). Seule source de vérité.
-- Styles génériques uniquement (rayures, écharpe, moitiés…) : aucun maillot réel, marque ni écusson de club réel.

export type Kind = "club" | "rival" | "shop"
export type Kit = {
	id: string,
	displayName: string,
	kind: Kind,
	shirt: string, -- rbxassetid du gabarit Shirt ("" = pas encore téléversé)
	pants: string, -- rbxassetid du gabarit Pants
	colors: { shirt: Color3, shorts: Color3 }, -- repli
	price: number?, -- boutique : prix en Prestige (nil = non vendu)
}

local Kits = {}

local rgb = Color3.fromRGB

Kits.LIST = {
	-- Maillots du club (les couleurs suivront la palette de l'école quand les écoles seront rouvertes).
	{
		id = "club_home",
		displayName = "Domicile",
		kind = "club",
		shirt = "rbxassetid://124218990305968",
		pants = "rbxassetid://71640030809981",
		colors = { shirt = rgb(46, 111, 214), shorts = rgb(240, 240, 240) },
	},
	{
		id = "club_away",
		displayName = "Extérieur",
		kind = "club",
		shirt = "rbxassetid://123009812409936",
		pants = "rbxassetid://114353155927980",
		colors = { shirt = rgb(240, 240, 240), shorts = rgb(25, 40, 90) },
	},
	-- Rival : Académie d'élite.
	{
		id = "elite",
		displayName = "Académie d'élite",
		kind = "rival",
		shirt = "rbxassetid://136012948797741",
		pants = "rbxassetid://80776644068905",
		colors = { shirt = rgb(30, 30, 40), shorts = rgb(200, 170, 80) },
	},
	-- Adversaire générique (autres équipes, en attendant un maillot par équipe).
	{
		id = "opponent",
		displayName = "Adversaire",
		kind = "rival",
		shirt = "rbxassetid://127273133113470",
		pants = "rbxassetid://116834954294000",
		colors = { shirt = rgb(200, 55, 50), shorts = rgb(25, 30, 45) },
	},
	-- Boutique : 6 à 8 maillots à thèmes livrés par Claude Desktop (ART-006 § 3) — à ajouter ici avec leur prix.
} :: { Kit }

Kits.DEFAULT = "club_home"

-- Maillot porté par chaque équipe de l'histoire (Config/Teams) ; absent = « opponent ».
-- (À compléter : l'équipe de l'arc qui porte le maillot « elite » n'est pas encore tranchée.)
Kits.TEAM_KIT = {} :: { [string]: string }

Kits.BY_ID = {} :: { [string]: Kit }
for _, kit in Kits.LIST do
	Kits.BY_ID[kit.id] = kit
end

function Kits.get(id: unknown): Kit?
	return if type(id) == "string" then Kits.BY_ID[id] else nil
end

-- Maillots que le coach peut porter sans les acheter (club) ; les maillots de boutique demandent un achat.
function Kits.isFree(kit: Kit): boolean
	return kit.kind == "club"
end

return Kits
