--!strict
-- Résolution d'un duel (modèle DS) : (stats + niveau) × super-technique × style × soutien × Forme × aléa.
-- Règle du créateur (2026-12-01) : la puissance (niveau + stats) prime ; une super-technique est un bonus en %
-- de la puissance du joueur, pas un ajout fixe : entre joueurs proches elle fait la différence, mais un écart de
-- puissance d'environ ×1,6 l'emporte même contre une super-technique (« je passe le défenseur malgré sa technique »).
-- Logique pure : aucun accès aux services, testable hors Studio. Exécutée côté serveur.

local Config = script.Parent.Parent.Config
local PlayerStats = require(Config.PlayerStats)
local Styles = require(Config.Styles)
local Techniques = require(Config.Techniques)

type StatBlock = PlayerStats.StatBlock
type Kind = Techniques.Kind

export type Combatant = {
	stats: StatBlock,
	style: Styles.Style,
	fp: number,
	maxFp: number,
	technique: Techniques.Technique?, -- nil = action normale
	level: number?, -- niveau du joueur : compte dans la puissance en plus des stats
	supporters: number?, -- coéquipiers impliqués dans l'action (0–2)
	bonusPercent: number?, -- affinités coach + super tactique active
}

export type DuelResult = {
	attackerWins: boolean,
	attackValue: number,
	defenseValue: number,
}

-- Stat principale + stat secondaire (×0,25) par type d'action.
local STATS: { [Kind]: { primary: PlayerStats.StatId, secondary: PlayerStats.StatId } } = {
	Shot = { primary = "kick", secondary = "guts" },
	Dribble = { primary = "control", secondary = "body" },
	Block = { primary = "guard", secondary = "speed" },
	Catch = { primary = "guard", secondary = "body" },
}

local SUPPORT_BONUS = 0.15 -- +15 % par coéquipier impliqué
local MAX_SUPPORTERS = 2
local VARIANCE = 0.1 -- ±10 %
local LEVEL_WEIGHT = 0.5 -- puissance par niveau, ajoutée aux stats
local TECHNIQUE_BOOST = 0.015 -- +1,5 % de puissance par point de puissance de la technique (40 → +60 %)

local Duel = {}

function Duel.power(c: Combatant, kind: Kind, opponentStyle: Styles.Style, rng: Random): number
	local statKeys = STATS[kind]
	local value = c.stats[statKeys.primary]
		+ c.stats[statKeys.secondary] * 0.25
		+ (c.level or 0) * LEVEL_WEIGHT

	local technique = c.technique
	if technique then
		local boost = technique.power * TECHNIQUE_BOOST
		if technique.style == c.style then
			boost *= 1 + Techniques.SAME_STYLE_BONUS
		end
		value *= 1 + boost
	end

	value *= Styles.getMultiplier(c.style, opponentStyle)
	value *= 1 + math.clamp(c.supporters or 0, 0, MAX_SUPPORTERS) * SUPPORT_BONUS
	value *= 1 + (c.bonusPercent or 0) / 100
	value *= PlayerStats.fpEfficiency(c.fp, c.maxFp)
	value *= rng:NextNumber(1 - VARIANCE, 1 + VARIANCE)
	return value
end

-- `attackKind` : Shot ou Dribble. `defenseKind` : Block ou Catch.
-- Le coût en MP des techniques est vérifié et débité par l'appelant (serveur).
function Duel.resolve(
	attacker: Combatant,
	attackKind: Kind,
	defender: Combatant,
	defenseKind: Kind,
	rng: Random
): DuelResult
	local attackValue = Duel.power(attacker, attackKind, defender.style, rng)
	local defenseValue = Duel.power(defender, defenseKind, attacker.style, rng)
	return {
		attackerWins = attackValue > defenseValue,
		attackValue = attackValue,
		defenseValue = defenseValue,
	}
end

-- Forme consommée par une action.
Duel.FP_COST_ACTION = 3
Duel.FP_COST_TECHNIQUE = 6

function Duel.fpCost(stats: StatBlock, usedTechnique: boolean, drainPercent: number?): number
	local cost = if usedTechnique then Duel.FP_COST_TECHNIQUE else Duel.FP_COST_ACTION
	cost *= PlayerStats.fpDrainMultiplier(stats)
	cost *= 1 + (drainPercent or 0) / 100
	return math.max(1, math.floor(cost + 0.5))
end

return Duel
