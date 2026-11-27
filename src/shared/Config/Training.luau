--!strict
-- Entraînements en temps réel (continuent hors ligne).
-- Chaque séance donne de l'XP au joueur + des points dans la stat travaillée,
-- dans la limite du plafond d'entraînement de sa rareté (Rarities.INFO.trainingCap).

local PlayerStats = require(script.Parent.PlayerStats)

export type Session = {
	id: string,
	displayName: string,
	duration: number, -- secondes, avant bonus
	xp: number,
	statPoints: number,
	pricePrestige: number,
}

local Training = {}

Training.SESSIONS = {
	{
		id = "short",
		displayName = "Séance courte",
		duration = 5 * 60,
		xp = 60,
		statPoints = 1,
		pricePrestige = 50,
	},
	{
		id = "standard",
		displayName = "Séance",
		duration = 30 * 60,
		xp = 400,
		statPoints = 3,
		pricePrestige = 200,
	},
	{
		id = "camp",
		displayName = "Stage intensif",
		duration = 2 * 3600,
		xp = 1800,
		statPoints = 8,
		pricePrestige = 600,
	},
} :: { Session }

-- Exercices : la stat travaillée.
Training.DRILLS = {
	kick = "Tirs au but",
	body = "Musculation",
	control = "Jonglage",
	guard = "Duel défensif",
	speed = "Sprints",
	stamina = "Footing",
	guts = "Mental d'acier",
} :: { [PlayerStats.StatId]: string }

-- Joueurs entraînables en même temps (+2 gamepass, +1 VIP).
Training.BASE_SLOTS = 2

-- Bonus d'installations : +10 % d'XP par niveau au-dessus de 1.
function Training.facilityMultiplier(facilityLevel: number): number
	return 1 + 0.1 * (facilityLevel - 1)
end

-- Bonus de la stat coach Entraînement : +2 % d'XP par point au-dessus de 10.
function Training.coachMultiplier(coachTraining: number): number
	return 1 + math.max(0, coachTraining - 10) * 0.02
end

Training.BY_ID = {} :: { [string]: Session }
for _, session in Training.SESSIONS do
	Training.BY_ID[session.id] = session
end

return Training
