--!strict
-- Réglages du moteur de match v2 (MATCH-003, docs/design/LOGIQUE_DU_JEU.md § 7). Seule source de vérité des chiffres :
-- les valeurs par défaut sont les propositions de Claude Opus (§ 12, questions ouvertes) — à ajuster après validation.

local MatchSim = {}

-- Ralenti de décision : durée réelle pour choisir, vitesse de lecture pendant le ralenti (rapport de recherche).
MatchSim.DECISION_SECONDS = 12 -- créateur, 2026-12-08 : temps de réflexion allongé (7 → 12 s)
MatchSim.SLOW_MOTION = 0.12

-- Passage en force automatique : au-delà de ce rapport de puissance, pas de choix, le plus fort passe à travers.
MatchSim.OVERWHELM_RATIO = 1.6

-- Le coach choisit aussi quand son défenseur est attaqué.
MatchSim.DEFENDER_CHOOSES = true

-- Hasard : ne départage que des joueurs proches (±10 %).
MatchSim.VARIANCE = 0.1

-- Séquences (Interaction.resolveExact) : pas de hasard, sauf la SURPRISE (créateur, 2026-12-05 : « une faible chance
-- qu'un adversaire gagne en prenant la bonne décision, avec un peu de chance, même s'il est moins puissant ») : le
-- moins fort n'a une chance que s'il a choisi l'option qui CONTRE celle d'en face et s'il a au moins UPSET_MIN_RATIO
-- de la puissance adverse ; chance = UPSET_CHANCE × (rapport ramené entre 0 et 1 sur [UPSET_MIN_RATIO, 1]).
MatchSim.UPSET_CHANCE = 0.15
MatchSim.UPSET_MIN_RATIO = 0.7

-- Options d'interaction et stats décisives (stat principale, stat secondaire × 0,5).
export type OptionId =
	"dodge"
	| "force"
	| "pass"
	| "tackle"
	| "block"
	| "shot_placed"
	| "shot_power"
	| "dive"
	| "rush"
	| "punch"
	| "tech_shot"
	| "tech_dribble"
	| "tech_block"
	| "tech_catch"
export type Option = {
	id: OptionId,
	displayName: string,
	primary: string,
	secondary: string,
	side: "attack" | "defense",
}

MatchSim.OPTIONS = {
	dodge = {
		id = "dodge",
		displayName = "ESQUIVE",
		primary = "control",
		secondary = "speed",
		side = "attack",
	},
	force = { id = "force", displayName = "EN FORCE", primary = "body", secondary = "guts", side = "attack" },
	pass = { id = "pass", displayName = "PASSE", primary = "kick", secondary = "control", side = "attack" },
	tackle = {
		id = "tackle",
		displayName = "TACLE",
		primary = "guard",
		secondary = "speed",
		side = "defense",
	},
	block = { id = "block", displayName = "BLOQUER", primary = "guard", secondary = "body", side = "defense" },
	shot_placed = {
		id = "shot_placed",
		displayName = "TIR PLACÉ",
		primary = "kick",
		secondary = "control",
		side = "attack",
	},
	shot_power = {
		id = "shot_power",
		displayName = "FRAPPE EN FORCE",
		primary = "kick",
		secondary = "guts",
		side = "attack",
	},
	dive = { id = "dive", displayName = "PLONGEON", primary = "guard", secondary = "speed", side = "defense" },
	rush = { id = "rush", displayName = "SORTIE", primary = "guard", secondary = "body", side = "defense" },
	punch = { id = "punch", displayName = "POING", primary = "guard", secondary = "guts", side = "defense" },
	-- Super-technique (3e choix de la décision) : mêmes stats que le geste de base, puissance × bonus de la technique.
	tech_shot = {
		id = "tech_shot",
		displayName = "SUPER-TECHNIQUE",
		primary = "kick",
		secondary = "guts",
		side = "attack",
	},
	tech_dribble = {
		id = "tech_dribble",
		displayName = "SUPER-TECHNIQUE",
		primary = "control",
		secondary = "speed",
		side = "attack",
	},
	tech_block = {
		id = "tech_block",
		displayName = "SUPER-TECHNIQUE",
		primary = "guard",
		secondary = "body",
		side = "defense",
	},
	tech_catch = {
		id = "tech_catch",
		displayName = "SUPER-TECHNIQUE",
		primary = "guard",
		secondary = "guts",
		side = "defense",
	},
} :: { [OptionId]: Option }

-- Option de super-technique selon la catégorie de la technique (Techniques.Kind) ; elle n'est proposée que si le
-- joueur connaît la technique et a assez de PT (coût = mpCost de la technique).
MatchSim.TECH_OPTION = {
	Shot = "tech_shot",
	Dribble = "tech_dribble",
	Block = "tech_block",
	Catch = "tech_catch",
} :: { [string]: OptionId }
MatchSim.TECHNIQUE_BOOST = 0.015 -- +1,5 % de puissance par point de puissance de la technique (comme Match/Duel)
MatchSim.TECHNIQUE_SAME_STYLE = 0.1

-- Options proposées par interaction.
MatchSim.DUEL_ATTACK = { "dodge", "force", "pass" } :: { OptionId }
-- Gestes de duel du porteur (sans la passe) : servent au passage en force automatique et à l'IA de passes.
MatchSim.DUEL_MOVES = { "dodge", "force" } :: { OptionId }
MatchSim.DUEL_DEFENSE = { "tackle", "block" } :: { OptionId }
MatchSim.SHOT_ATTACK = { "shot_placed", "shot_power" } :: { OptionId }
MatchSim.SHOT_DEFENSE = { "dive", "rush", "punch" } :: { OptionId }

-- Contres (pierre-feuille-ciseaux léger) : bonus de puissance quand l'option répond bien à celle d'en face.
MatchSim.COUNTER_BONUS = 0.08 -- entre joueurs égaux : bon contre ≈ 80 %, mauvais ≈ 20 % ; écart ×1,3 = victoire quasi sûre (simulation 2026-12-01)
MatchSim.COUNTERS = {
	dodge = "tackle", -- l'esquive punit le tacle engagé
	force = "block", -- le passage en force bouscule celui qui se place
	tackle = "force", -- le tacle coupe la course en force
	block = "dodge", -- bien placé, on lit la feinte
	shot_placed = "rush", -- le tir placé lobe la sortie
	shot_power = "punch", -- la frappe en force traverse le poing
	dive = "shot_placed",
	rush = "shot_power",
	punch = "shot_placed",
	tech_shot = "rush",
	tech_dribble = "tackle",
	tech_block = "dodge",
	tech_catch = "shot_placed",
} :: { [string]: string }

-- IA de passes : poids du score d'un receveur (plus haut = meilleur choix).
MatchSim.PASS_WEIGHTS = {
	space = 1.0, -- distance au défenseur le plus proche du receveur
	progress = 0.6, -- gain de terrain vers le but adverse
	nextDuel = 1.2, -- avantage du receveur dans le duel qui l'attend (sa puissance / celle du défenseur proche)
	risk = 1.4, -- risque d'interception sur la trajectoire (pénalité)
}

return MatchSim
