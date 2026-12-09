--!strict
-- Super-techniques. Modèle DS : coût en MP, 4 catégories (Tir / Dribble / Blocage / Arrêt),
-- bonus si le style du joueur = style de la technique, évolution à l'usage (V2, V3).
-- Contenu 100 % original (voir docs/context/PROPRIETE_INTELLECTUELLE.md).

local Styles = require(script.Parent.Styles)

export type Role = "GK" | "DF" | "MF" | "FW"
export type Kind = "Shot" | "Dribble" | "Block" | "Catch"

export type Technique = {
	id: string,
	displayName: string,
	description: string,
	kind: Kind,
	roles: { Role }, -- postes pouvant l'apprendre
	style: Styles.Style,
	power: number,
	mpCost: number,
	longShot: boolean?, -- tir utilisable de loin (Shot uniquement)
	shotBlock: boolean?, -- blocage pouvant contrer un tir (Block uniquement)
	evolvesTo: string?, -- id de la version supérieure
	usesToEvolve: number?, -- utilisations réussies nécessaires pour évoluer
	duoWith: number?, -- nombre de coéquipiers requis (technique combinée)
}

local list: { Technique } = {
	-- Arrêts (gardiens)
	{
		id = "titan_palm",
		displayName = "Paume du Titan",
		description = "Une main géante d'énergie dorée surgit derrière le gardien et stoppe le ballon.",
		kind = "Catch",
		roles = { "GK" },
		style = "Power",
		power = 40,
		mpCost = 18,
		evolvesTo = "titan_palm_v2",
		usesToEvolve = 30,
	},
	{
		id = "titan_palm_v2",
		displayName = "Paume du Titan V2",
		description = "La main grandit et se charge d'éclairs.",
		kind = "Catch",
		roles = { "GK" },
		style = "Power",
		power = 58,
		mpCost = 24,
		evolvesTo = "titan_palm_v3",
		usesToEvolve = 60,
	},
	{
		id = "titan_palm_v3",
		displayName = "Paume du Titan V3",
		description = "Deux mains géantes se referment sur le ballon.",
		kind = "Catch",
		roles = { "GK" },
		style = "Power",
		power = 75,
		mpCost = 30,
	},
	{
		id = "sunrise_wall",
		displayName = "Mur du Lever de Soleil",
		description = "Un dôme de lumière dorée qui grandit avec la détermination du gardien.",
		kind = "Catch",
		roles = { "GK" },
		style = "Mind",
		power = 45,
		mpCost = 20,
	},
	-- Tirs
	{
		id = "blazing_cyclone",
		displayName = "Cyclone Ardent",
		description = "Saut en vrille enveloppé de flammes, frappe en retombant.",
		kind = "Shot",
		roles = { "FW", "MF" },
		style = "Power",
		power = 42,
		mpCost = 20,
		evolvesTo = "blazing_cyclone_v2",
		usesToEvolve = 30,
	},
	{
		id = "blazing_cyclone_v2",
		displayName = "Cyclone Ardent V2",
		description = "La vrille laisse une colonne de feu derrière elle.",
		kind = "Shot",
		roles = { "FW", "MF" },
		style = "Power",
		power = 60,
		mpCost = 27,
	},
	{
		id = "winter_blade",
		displayName = "Lame d'Hiver",
		description = "Une frappe qui gèle la trajectoire du ballon.",
		kind = "Shot",
		roles = { "FW" },
		style = "Technique",
		power = 44,
		mpCost = 22,
		longShot = true,
	},
	{
		id = "imperial_triad",
		displayName = "Triade Impériale",
		description = "Trois tireurs en triangle qui tourne : la sphère d'énergie part d'un seul coup.",
		kind = "Shot",
		roles = { "FW", "MF" },
		style = "Power",
		power = 70,
		mpCost = 36,
		duoWith = 2,
	},
	{
		id = "twin_thunder",
		displayName = "Foudre Jumelle",
		description = "Feu et foudre mêlés par deux attaquants : le tir transperce la barrière du gardien.",
		kind = "Shot",
		roles = { "FW", "MF" },
		style = "Power",
		power = 62,
		mpCost = 30,
		duoWith = 1,
	},
	-- Dribbles
	{
		id = "beat_drop",
		displayName = "Beat Drop",
		description = "Dribble en rythme : chaque temps fort laisse une image fantôme.",
		kind = "Dribble",
		roles = { "MF", "FW" },
		style = "Speed",
		power = 36,
		mpCost = 14,
	},
	-- Blocages
	{
		id = "iron_rise",
		displayName = "Rempart de Fer",
		description = "Un mur d'acier jaillit du sol devant le défenseur.",
		kind = "Block",
		roles = { "DF" },
		style = "Power",
		power = 38,
		mpCost = 16,
		shotBlock = true,
	},
}

local Techniques = {}

Techniques.LIST = list

-- Bonus de puissance quand le style du joueur correspond à celui de la technique.
Techniques.SAME_STYLE_BONUS = 0.1

Techniques.BY_ID = {} :: { [string]: Technique }
for _, technique in list do
	assert(Techniques.BY_ID[technique.id] == nil, "Technique en double : " .. technique.id)
	Techniques.BY_ID[technique.id] = technique
end

for _, technique in list do
	if technique.evolvesTo then
		assert(Techniques.BY_ID[technique.evolvesTo], "Évolution inconnue pour " .. technique.id)
		assert(technique.usesToEvolve, "usesToEvolve manquant pour " .. technique.id)
	end
end

function Techniques.get(id: string): Technique?
	return Techniques.BY_ID[id]
end

return Techniques
