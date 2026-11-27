--!strict
-- Résolution d'un duel (modèle DS) : stats + style + super-technique + soutien + Forme + aléa.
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
local TECHNIQUE_POWER_SCALE = 2

local Duel = {}

function Duel.power(c: Combatant, kind: Kind, opponentStyle: Styles.Style, rng: Random): number
	local statKeys = STATS[kind]
	local value = c.stats[statKeys.primary] + c.stats[statKeys.secondary] * 0.25

	local technique = c.technique
	if technique then
		local techPower = technique.power * TECHNIQUE_POWER_SCALE
		if technique.style == c.style then
			techPower *= 1 + Techniques.SAME_STYLE_BONUS
		end
		value += techPower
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
