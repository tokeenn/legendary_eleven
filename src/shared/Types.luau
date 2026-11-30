--!strict
-- Types partagés entre les modules de config et la logique coach.

local Styles = require(script.Parent.Config.Styles)
local Techniques = require(script.Parent.Config.Techniques)

export type CoachStats = {
	tactics: number, -- influence la simulation de match
	training: number, -- vitesse de progression des joueurs
	scouting: number, -- qualité des recrues proposées
	charisma: number, -- gain de notoriété
}

export type PartialStats = {
	tactics: number?,
	training: number?,
	scouting: number?,
	charisma: number?,
}

export type Bonus = {
	stats: PartialStats?,
	notorietyMultiplier: number?, -- ×gain de notoriété
	incomeMultiplier: number?, -- ×revenus du club
	trainingTimeMultiplier: number?, -- ×durée des entraînements (<1 = plus rapide)
	tacticCostMultiplier: number?, -- ×coût en MP des super tactiques
	trainingYield: number?, -- +rendement d'entraînement (fraction : 0,05 = +5 % d'objets d'XP produits)
	styleAffinity: { style: Styles.Style, percent: number }?,
	roleAffinity: { role: Techniques.Role, percent: number }?,
}

-- Module de types uniquement : un ModuleScript doit renvoyer exactement une valeur.
return {}
