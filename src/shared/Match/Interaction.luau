--!strict
-- Moteur de match v2 (MATCH-003) — logique pure des interactions et de l'IA de passes, sans services : testable hors
-- Studio, exécutée par le serveur. Règles du créateur : les stats sont absolues (le plus fort gagne à situation égale,
-- le hasard ne départage que des joueurs proches) ; un écart de puissance énorme fait passer « à travers » sans choix ;
-- l'IA de passes choisit la passe qui ne frustre pas (receveur démarqué et mieux armé pour la suite).

local Config = script.Parent.Parent.Config
local MatchSim = require(Config.MatchSim)
local PlayerStats = require(Config.PlayerStats)
local Styles = require(Config.Styles)

export type TechInfo = { id: string, power: number, cost: number, style: Styles.Style }
export type Actor = {
	stats: PlayerStats.StatBlock,
	level: number,
	style: Styles.Style,
	fp: number,
	maxFp: number,
	x: number, -- position sur le terrain, repère 0-100 de l'équipe (y = vers le but adverse)
	y: number,
	bonusPercent: number?, -- tactiques, affinités du coach
	tp: number?, -- PT restants (coût des super-techniques)
	techniques: { [string]: TechInfo }?, -- catégorie (Shot / Dribble / Block / Catch) → technique connue
}

export type Result = { attackerWins: boolean, attackValue: number, defenseValue: number, overwhelmed: boolean }

local LEVEL_WEIGHT = 0.5 -- même règle que Duel.power : le niveau compte en plus des stats

local Interaction = {}

-- Technique associée à une option de super-technique (nil pour un geste normal ou une technique inconnue).
function Interaction.techOf(a: Actor, optionId: MatchSim.OptionId): TechInfo?
	for kind, id in MatchSim.TECH_OPTION do
		if id == optionId then
			return if a.techniques then a.techniques[kind] else nil
		end
	end
	return nil
end

-- Liste d'options + le choix « super-technique » de la catégorie `kind` si le joueur la connaît et a assez de PT.
function Interaction.withTechnique(
	options: { MatchSim.OptionId },
	a: Actor,
	kind: string
): { MatchSim.OptionId }
	local tech = if a.techniques then a.techniques[kind] else nil
	if not tech or (a.tp or 0) < tech.cost then
		return options
	end
	local list = table.clone(options)
	table.insert(list, MatchSim.TECH_OPTION[kind])
	return list
end

-- Après le choix : débite les PT et renvoie l'id de la technique lancée (nil si geste normal).
function Interaction.spendTechnique(a: Actor, optionId: MatchSim.OptionId): string?
	local tech = Interaction.techOf(a, optionId)
	if not tech then
		return nil
	end
	a.tp = math.max(0, (a.tp or 0) - tech.cost)
	return tech.id
end

-- Puissance d'un acteur pour une option, sans hasard (sert aussi à l'IA et au passage en force).
function Interaction.basePower(a: Actor, optionId: MatchSim.OptionId, opponentStyle: Styles.Style): number
	local option = MatchSim.OPTIONS[optionId]
	local stats = a.stats :: any
	local value = (stats[option.primary] or 0) + (stats[option.secondary] or 0) * 0.5 + a.level * LEVEL_WEIGHT
	value *= Styles.getMultiplier(a.style, opponentStyle)
	local tech = Interaction.techOf(a, optionId)
	if tech then
		local same = if tech.style == a.style then MatchSim.TECHNIQUE_SAME_STYLE else 0
		value *= 1 + tech.power * MatchSim.TECHNIQUE_BOOST + same
	end
	value *= 1 + (a.bonusPercent or 0) / 100
	value *= PlayerStats.fpEfficiency(a.fp, a.maxFp)
	return value
end

-- Meilleure option d'une liste pour cet acteur (puissance de base la plus haute).
function Interaction.bestOption(
	a: Actor,
	options: { MatchSim.OptionId },
	opponentStyle: Styles.Style
): (MatchSim.OptionId, number)
	local best, bestValue = options[1], -math.huge
	for _, id in options do
		local v = Interaction.basePower(a, id, opponentStyle)
		if v > bestValue then
			best, bestValue = id, v
		end
	end
	return best, bestValue
end

-- Écart de puissance énorme : le plus fort passe à travers (pas de ralenti, pas de choix).
-- Renvoie "attack" / "defense" (qui écrase l'autre) ou nil.
function Interaction.overwhelm(
	attacker: Actor,
	attackOptions: { MatchSim.OptionId },
	defender: Actor,
	defenseOptions: { MatchSim.OptionId }
): ("attack" | "defense")?
	local _, a = Interaction.bestOption(attacker, attackOptions, defender.style)
	local _, d = Interaction.bestOption(defender, defenseOptions, attacker.style)
	if a >= d * MatchSim.OVERWHELM_RATIO then
		return "attack"
	elseif d >= a * MatchSim.OVERWHELM_RATIO then
		return "defense"
	end
	return nil
end

-- Choix de l'IA (camp non contrôlé par le coach) : sa meilleure option, sans connaître celle d'en face.
function Interaction.aiChoice(
	a: Actor,
	options: { MatchSim.OptionId },
	opponentStyle: Styles.Style
): MatchSim.OptionId
	local id = Interaction.bestOption(a, options, opponentStyle)
	return id
end

-- Résolution : puissance de chaque option (+ bonus de contre) × hasard ±VARIANCE. Égalité : la défense l'emporte.
function Interaction.resolve(
	attacker: Actor,
	attackOption: MatchSim.OptionId,
	defender: Actor,
	defenseOption: MatchSim.OptionId,
	rng: Random
): Result
	local a = Interaction.basePower(attacker, attackOption, defender.style)
	local d = Interaction.basePower(defender, defenseOption, attacker.style)
	if MatchSim.COUNTERS[attackOption] == defenseOption then
		a *= 1 + MatchSim.COUNTER_BONUS
	elseif MatchSim.COUNTERS[defenseOption] == attackOption then
		d *= 1 + MatchSim.COUNTER_BONUS
	end
	a *= rng:NextNumber(1 - MatchSim.VARIANCE, 1 + MatchSim.VARIANCE)
	d *= rng:NextNumber(1 - MatchSim.VARIANCE, 1 + MatchSim.VARIANCE)
	return { attackerWins = a > d, attackValue = a, defenseValue = d, overwhelmed = false }
end

-- Résolution des séquences (créateur 2026-12-05 : « la victoire dépend des joueurs, leurs stats, niveau et techniques
-- ainsi que les affinités ») : puissance de chaque option (stats, niveau, style, bonus, endurance) + bonus de contre ;
-- le plus fort gagne (égalité exacte : la défense). Seule exception, la SURPRISE (MatchSim.UPSET_*) : le moins fort qui
-- a choisi l'option qui contre celle d'en face, sans être trop loin, a une faible chance de l'emporter (`rng`).
function Interaction.resolveExact(
	attacker: Actor,
	attackOption: MatchSim.OptionId,
	defender: Actor,
	defenseOption: MatchSim.OptionId,
	rng: Random?
): Result
	local a = Interaction.basePower(attacker, attackOption, defender.style)
	local d = Interaction.basePower(defender, defenseOption, attacker.style)
	if MatchSim.COUNTERS[attackOption] == defenseOption then
		a *= 1 + MatchSim.COUNTER_BONUS
	elseif MatchSim.COUNTERS[defenseOption] == attackOption then
		d *= 1 + MatchSim.COUNTER_BONUS
	end
	local attackerWins = a > d
	if rng then
		local underdogCounters = if attackerWins
			then MatchSim.COUNTERS[defenseOption] == attackOption
			else MatchSim.COUNTERS[attackOption] == defenseOption
		local ratio = math.min(a, d) / math.max(a, d, 0.001)
		local span = 1 - MatchSim.UPSET_MIN_RATIO
		if underdogCounters and ratio >= MatchSim.UPSET_MIN_RATIO then
			local chance = MatchSim.UPSET_CHANCE * (ratio - MatchSim.UPSET_MIN_RATIO) / math.max(span, 0.001)
			if rng:NextNumber() < chance then
				attackerWins = not attackerWins
			end
		end
	end
	return { attackerWins = attackerWins, attackValue = a, defenseValue = d, overwhelmed = false }
end

-- ─── IA de passes ───────────────────────────────────────────────────────────

local function distance(ax: number, ay: number, bx: number, by: number): number
	return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

-- Distance d'un point au segment [p, q] (risque d'interception).
local function segmentDistance(px: number, py: number, qx: number, qy: number, x: number, y: number): number
	local dx, dy = qx - px, qy - py
	local len2 = dx * dx + dy * dy
	local t = if len2 > 0 then math.clamp(((x - px) * dx + (y - py) * dy) / len2, 0, 1) else 0
	return distance(x, y, px + t * dx, py + t * dy)
end

local function nearest(list: { Actor }, x: number, y: number): (Actor?, number)
	local best, bestDistance = nil, math.huge
	for _, other in list do
		local dist = distance(other.x, other.y, x, y)
		if dist < bestDistance then
			best, bestDistance = other, dist
		end
	end
	return best, bestDistance
end

-- Meilleur receveur pour le porteur (indice dans `mates`, score), ou nil si aucune passe n'est sensée.
-- `opponents` sont exprimés dans le même repère que l'équipe qui attaque.
function Interaction.bestPass(carrier: Actor, mates: { Actor }, opponents: { Actor }): (number?, number)
	local w = MatchSim.PASS_WEIGHTS
	local bestIndex, bestScore = nil, -math.huge
	for index, mate in mates do
		if mate ~= carrier then
			local marker, space = nearest(opponents, mate.x, mate.y)
			local progress = (mate.y - carrier.y) / 100
			-- Duel qui attend le receveur : son meilleur dribble contre le meilleur geste du défenseur proche.
			local nextDuel = 1
			if marker then
				local _, a = Interaction.bestOption(mate, MatchSim.DUEL_MOVES, marker.style)
				local _, d = Interaction.bestOption(marker, MatchSim.DUEL_DEFENSE, mate.style)
				nextDuel = a / math.max(d, 1)
			end
			-- Risque : l'adversaire le plus proche de la trajectoire.
			local laneGap = math.huge
			for _, opponent in opponents do
				laneGap = math.min(
					laneGap,
					segmentDistance(carrier.x, carrier.y, mate.x, mate.y, opponent.x, opponent.y)
				)
			end
			local risk = math.clamp(1 - laneGap / 12, 0, 1) -- 0 si personne à moins de 12 unités de la ligne
			local score = w.space * math.min(space, 30) / 30
				+ w.progress * progress
				+ w.nextDuel * (nextDuel - 1)
				- w.risk * risk
			if score > bestScore then
				bestIndex, bestScore = index, score
			end
		end
	end
	return bestIndex, bestScore
end

-- Faut-il passer plutôt qu'affronter ? Oui si une passe sûre donne un meilleur duel que celui du porteur.
function Interaction.shouldPass(
	carrier: Actor,
	defender: Actor,
	mates: { Actor },
	opponents: { Actor }
): number?
	local index, score = Interaction.bestPass(carrier, mates, opponents)
	if not index then
		return nil
	end
	local _, a = Interaction.bestOption(carrier, MatchSim.DUEL_MOVES, defender.style)
	local _, d = Interaction.bestOption(defender, MatchSim.DUEL_DEFENSE, carrier.style)
	local ownDuel = a / math.max(d, 1)
	-- Le porteur garde le ballon s'il est nettement favori ; sinon il passe si la passe vaut mieux.
	if ownDuel >= 1.25 or score < 0 then
		return nil
	end
	return index
end

return Interaction
