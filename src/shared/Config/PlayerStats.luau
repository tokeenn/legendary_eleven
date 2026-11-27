--!strict
-- Stats des joueurs (modèle des jeux DS : 7 stats + Forme + MP).

local Techniques = require(script.Parent.Techniques)

export type StatId = "kick" | "body" | "control" | "guard" | "speed" | "stamina" | "guts"
export type StatBlock = {
	kick: number, -- puissance de tir, longueur de passe
	body: number, -- dribble, bonus défense/arrêts
	control: number, -- précision, garder le ballon après un duel
	guard: number, -- stat principale des blocages et arrêts
	speed: number, -- vitesse de déplacement
	stamina: number, -- ralentit la perte de Forme
	guts: number, -- bonus de tir, duels aériens / ballons disputés
}

local PlayerStats = {}

PlayerStats.ORDER = { "kick", "body", "control", "guard", "speed", "stamina", "guts" } :: { StatId }

PlayerStats.DISPLAY_NAME = {
	kick = "Frappe",
	body = "Physique",
	control = "Contrôle",
	guard = "Garde",
	speed = "Vitesse",
	stamina = "Endurance",
	guts = "Cran",
} :: { [StatId]: string }

PlayerStats.MAX_LEVEL = 99

-- Croissance par niveau (avant multiplicateur de rareté), selon le poste.
PlayerStats.GROWTH_BY_ROLE = {
	GK = { kick = 0.25, body = 0.6, control = 0.3, guard = 0.8, speed = 0.3, stamina = 0.5, guts = 0.6 },
	DF = { kick = 0.3, body = 0.7, control = 0.35, guard = 0.75, speed = 0.5, stamina = 0.55, guts = 0.45 },
	MF = { kick = 0.45, body = 0.4, control = 0.75, guard = 0.35, speed = 0.6, stamina = 0.7, guts = 0.4 },
	FW = { kick = 0.8, body = 0.5, control = 0.55, guard = 0.2, speed = 0.65, stamina = 0.45, guts = 0.55 },
} :: { [Techniques.Role]: StatBlock }

-- Forme (FP) : se vide pendant le match ; un joueur fatigué perd en efficacité.
function PlayerStats.maxFP(level: number, stats: StatBlock): number
	return math.floor(60 + level * 1.2 + stats.stamina * 0.5)
end

-- MP : dépensés par les super-techniques et les super tactiques.
function PlayerStats.maxMP(level: number, stats: StatBlock): number
	return math.floor(40 + level * 1.0 + stats.guts * 0.3 + stats.control * 0.2)
end

-- Multiplicateur de perte de Forme selon l'Endurance (min 0,5).
function PlayerStats.fpDrainMultiplier(stats: StatBlock): number
	return math.max(0.5, 1 - stats.stamina / 250)
end

-- Efficacité selon la Forme restante : 100 % en pleine forme, 60 % à vide.
function PlayerStats.fpEfficiency(fp: number, maxFp: number): number
	if maxFp <= 0 then
		return 0.6
	end
	return 0.6 + 0.4 * math.clamp(fp / maxFp, 0, 1)
end

return PlayerStats
