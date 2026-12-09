--!strict
-- Moteur de match v2 (MATCH-003) — boucle de possession, logique pure et pas à pas (aucun service) :
-- le porteur avance, les blocs suivent, un défenseur vient au contact → interaction (ou passe de l'IA), tir en zone,
-- gardien. Le serveur fournit `decide` (choix du coach, au ralenti ; IA pour l'adversaire) et relaie les événements
-- à la vue 3D. Repère : chaque équipe joue de y = 0 (son but) vers y = 100 (but adverse) ; x de 0 à 100.

local Config = script.Parent.Parent.Config
local MatchSim = require(Config.MatchSim)
local Interaction = require(script.Parent.Interaction)

export type Side = "home" | "away"
export type Player = Interaction.Actor & {
	id: string,
	homeX: number,
	homeY: number,
	isKeeper: boolean,
	role: string?, -- ligne de la formation (GK / DF / MF / FW) : postes tactiques des séquences (PlayShape)
	beaten: number?, -- pas restants pendant lesquels ce défenseur, déjà éliminé, ne peut pas être re-défié
}
export type Team = { side: Side, players: { Player } } -- players[1] = gardien

-- Une décision à prendre : `kind` = "duel" (porteur contre défenseur) ou "shot" (tireur contre gardien).
export type Decision = {
	kind: "duel" | "shot",
	attacker: Player,
	attackerSide: Side,
	defender: Player,
	attackOptions: { MatchSim.OptionId },
	defenseOptions: { MatchSim.OptionId },
}
-- Renvoie le choix de chaque camp (le serveur demande au coach pour son camp, l'IA décide pour l'autre).
export type Decide = (decision: Decision) -> (MatchSim.OptionId, MatchSim.OptionId)
export type Emit = (event: { [string]: any }) -> ()

export type State = {
	home: Team,
	away: Team,
	carrier: Player,
	carrierSide: Side,
	score: { home: number, away: number },
	rng: Random,
}

-- MATCH-006 : le défenseur s'arrête à gapTrigger = 10 studs du porteur (10 / 3,571 / 1,05 ≈ 2,7 unités
-- le long du terrain) et l'interaction démarre à cette distance, jamais au contact.
local GAP_TRIGGER_UNITS = 2.7
-- Rayon de DÉTECTION du duel (logique) ≠ écart VISUEL (gapTrigger, posé par le client et `shiftBlocks`).
-- 2,9 (= gapTrigger + 0,2) avec un porteur qui avance de 16 unités par pas : aucun défenseur n'était jamais
-- rattrapé → 0 duel, 0 passe sur une mi-temps (vérif Opus 2026-12-02). Valeur simulée d'origine : 7.
local ENGAGE = 7
-- Simulation Studio (2026-12-01, 300 pas, 2 équipes égales de niveau 30) : CARRIER_STEP 6 / SHOT_ZONE 78 donnait
-- 1,4 but en moyenne ; 12 / 74 → 2,4 ; 14 / 72 → 2,8 ; 16 / 70 → 3,3 (cible 2-6). Favori ×1,3 : 80/80 victoires.
-- 2026-12-04 : 8 par pas de 2 s ≈ 30 studs, l'allure réelle d'une conduite de balle dans la vue 3D (à 16 par 1,1 s le
-- serveur allait 3× plus vite que les joueurs, qui tiraient alors loin de la surface). Buts à revérifier.
local CARRIER_STEP = 8 -- avancée du porteur par pas de 2,5 s ≈ 30 studs ≈ 12 studs/s (conduite 3D)
local SHOT_ZONE = 84 -- y à partir duquel le porteur tire : entrée de la surface (16,5 m / 105 m), demande du créateur
local BLOCK_SHIFT = 0.35 -- part de l'avancée du ballon suivie par les blocs

local Possession = {}

local function other(side: Side): Side
	return if side == "home" then "away" else "home"
end

-- Position d'un joueur adverse exprimée dans le repère de `side` (le terrain est retourné).
local function mirrored(p: Player): (number, number)
	return 100 - p.x, 100 - p.y
end

-- Vue d'une équipe adverse dans le repère du camp `side` (copies légères pour l'IA).
local function opponentsSeenBy(state: State, side: Side): { Interaction.Actor }
	local list = {}
	for _, p in state[other(side)].players do
		local x, y = mirrored(p)
		local copy = table.clone(p) :: any
		copy.x, copy.y = x, y
		table.insert(list, copy)
	end
	return list
end

local function nearestOpponent(state: State, side: Side, x: number, y: number): (Player?, number)
	local best, bestDistance = nil, math.huge
	for _, p in state[other(side)].players do
		if not p.isKeeper and (p.beaten or 0) <= 0 then
			local ox, oy = mirrored(p)
			local d = math.sqrt((ox - x) ^ 2 + (oy - y) ^ 2)
			if d < bestDistance then
				best, bestDistance = p, d
			end
		end
	end
	return best, bestDistance
end

-- Meilleure passe vers un joueur de champ : le gardien ne reçoit jamais le ballon dans le jeu (il le recevait, puis
-- traversait tout le terrain balle au pied — vu dans la vue 3D).
local function bestFieldPass(carrier: Player, mates: { Player }, opponents: { Player }): (Player?, number)
	local field = {}
	for _, mate in mates do
		if not mate.isKeeper then
			table.insert(field, mate)
		end
	end
	local index, score = Interaction.bestPass(carrier, field, opponents)
	return if index then field[index] else nil, score
end

-- Les deux blocs glissent avec le ballon (l'équipe qui attaque monte, l'autre recule), autour de leurs places.
local function shiftBlocks(state: State)
	local ballY = state.carrier.y
	for _, side in { "home", "away" } :: { Side } do
		local attacking = side == state.carrierSide
		local push = if attacking then (ballY - 50) * BLOCK_SHIFT else -((ballY - 50) * BLOCK_SHIFT)
		for _, p in state[side].players do
			if p ~= state.carrier and not p.isKeeper then
				p.y = math.clamp(p.homeY + push, 4, 96)
				p.x = p.homeX
			end
		end
	end
	-- Le défenseur le plus proche ferme l'angle mais s'arrête à gapTrigger : jamais au contact.
	local defender = nearestOpponent(state, state.carrierSide, state.carrier.x, state.carrier.y)
	if defender then
		-- Le défenseur se place DEVANT le porteur (entre lui et le but), à gapTrigger : le porteur, en avançant,
		-- vient à lui et le duel se déclenche. (Viser la position actuelle du défenseur le laissait derrière le
		-- porteur : aucun duel sur une mi-temps entière.) Repère du défenseur : « devant le porteur » = cy − écart.
		local cx, cy = mirrored(state.carrier)
		local targetX, targetY = cx, cy - GAP_TRIGGER_UNITS
		defender.x += (targetX - defender.x) * 0.6
		defender.y += (targetY - defender.y) * 0.6
	end
end

local function givePossession(state: State, side: Side, player: Player)
	state.carrier, state.carrierSide = player, side
end

-- Remise en jeu après un but ou un arrêt : le gardien relance vers son meilleur partenaire.
local function restartFromKeeper(state: State, side: Side)
	local team = state[side]
	for _, p in team.players do
		p.x, p.y = p.homeX, p.homeY
	end
	for _, p in state[other(side)].players do
		p.x, p.y = p.homeX, p.homeY
	end
	local keeper = team.players[1]
	local receiver = bestFieldPass(keeper, team.players, opponentsSeenBy(state, side))
	givePossession(state, side, receiver or team.players[2] or keeper)
end

-- Un pas de jeu. Renvoie true si un but a été marqué pendant ce pas.
function Possession.step(state: State, decide: Decide, emit: Emit): boolean
	local side = state.carrierSide
	local carrier = state.carrier
	local mates = state[side].players
	for _, team in { state.home, state.away } do
		for _, p in team.players do
			if p.beaten and p.beaten > 0 then
				p.beaten -= 1
			end
		end
	end

	-- 1. Zone de tir : interaction de tir contre le gardien adverse.
	if carrier.y >= SHOT_ZONE then
		local keeper = state[other(side)].players[1]
		local decision: Decision = {
			kind = "shot",
			attacker = carrier,
			attackerSide = side,
			defender = keeper,
			attackOptions = Interaction.withTechnique(MatchSim.SHOT_ATTACK, carrier, "Shot"),
			defenseOptions = Interaction.withTechnique(MatchSim.SHOT_DEFENSE, keeper, "Catch"),
		}
		local a, d = decide(decision)
		local attackTech = Interaction.spendTechnique(carrier, a)
		local defenseTech = Interaction.spendTechnique(keeper, d)
		local result = Interaction.resolve(carrier, a, keeper, d, state.rng)
		emit({
			attackTech = attackTech,
			defenseTech = defenseTech,
			type = "shot",
			side = side,
			shooter = carrier.id,
			keeper = keeper.id,
			attack = a,
			defense = d,
			goal = result.attackerWins,
		})
		if result.attackerWins then
			state.score[side] += 1
			emit({ type = "goal", side = side, score = table.clone(state.score) })
			restartFromKeeper(state, other(side))
			return true
		end
		restartFromKeeper(state, other(side)) -- arrêt : le gardien relance
		return false
	end

	-- 2. Un défenseur au contact ?
	local defender, gap = nearestOpponent(state, side, carrier.x, carrier.y)
	if defender and gap <= ENGAGE then
		local opponents = opponentsSeenBy(state, side)
		-- Passage en force automatique (écart énorme) : pas de ralenti, pas de choix.
		local crushing = Interaction.overwhelm(carrier, MatchSim.DUEL_MOVES, defender, MatchSim.DUEL_DEFENSE)
		if crushing == "attack" then
			emit({ type = "breakthrough", side = side, attacker = carrier.id, defender = defender.id })
			carrier.y = math.min(100, carrier.y + CARRIER_STEP)
			defender.beaten = 4 -- éliminé : hors jeu ~10 s (2 pas suffisaient : percées en rafale contre les deux mêmes défenseurs)
		elseif crushing == "defense" then
			emit({
				type = "breakthrough",
				side = other(side),
				attacker = defender.id,
				defender = carrier.id,
				steal = true,
			})
			givePossession(state, other(side), defender)
		else
			local decision: Decision = {
				kind = "duel",
				attacker = carrier,
				attackerSide = side,
				defender = defender,
				attackOptions = Interaction.withTechnique(MatchSim.DUEL_ATTACK, carrier, "Dribble"),
				defenseOptions = Interaction.withTechnique(MatchSim.DUEL_DEFENSE, defender, "Block"),
			}
			local a, d = decide(decision)
			local attackTech = Interaction.spendTechnique(carrier, a)
			local defenseTech = Interaction.spendTechnique(defender, d)
			if a == "pass" then
				-- Passe choisie : l'IA de passes désigne le receveur ; interception possible par le défenseur.
				local receiver = bestFieldPass(carrier, mates, opponents)
				local result = Interaction.resolve(carrier, "pass", defender, "tackle", state.rng)
				if receiver and result.attackerWins then
					emit({ type = "pass", side = side, from = carrier.id, to = receiver.id })
					givePossession(state, side, receiver)
				else
					emit({ type = "interception", side = other(side), by = defender.id, from = carrier.id })
					givePossession(state, other(side), defender)
				end
			else
				local result = Interaction.resolve(carrier, a, defender, d, state.rng)
				emit({
					type = "duel",
					side = side,
					attacker = carrier.id,
					defender = defender.id,
					attack = a,
					defense = d,
					attackTech = attackTech,
					defenseTech = defenseTech,
					attackerWins = result.attackerWins,
				})
				if result.attackerWins then
					carrier.y = math.min(100, carrier.y + CARRIER_STEP)
					defender.beaten = 4
				else
					givePossession(state, other(side), defender)
				end
			end
		end
	else
		-- 3. Circulation : avancer, ou passer si un partenaire est bien mieux placé (IA de passes, sans ralenti).
		local mate, score = bestFieldPass(carrier, mates, opponentsSeenBy(state, side))
		if mate and score > 1.2 and mate.y > carrier.y + 8 then
			emit({ type = "pass", side = side, from = carrier.id, to = mate.id })
			givePossession(state, side, mate)
		else
			local speed = (carrier.stats :: any).speed or 50
			carrier.y = math.min(100, carrier.y + CARRIER_STEP * (0.6 + speed / 150))
		end
	end
	shiftBlocks(state)
	-- Position du porteur (repère de formation de son camp, 0-100) : la vue 3D le fait courir vers ce point, pour que
	-- le tir parte bien de l'entrée de la surface et pas du milieu du terrain (vu par le créateur).
	emit({
		type = "tick",
		carrier = state.carrier.id,
		side = state.carrierSide,
		x = state.carrier.x,
		y = state.carrier.y,
	})
	return false
end

-- Nouvel état : coup d'envoi pour `kickoff`, joueurs à leurs places.
function Possession.new(home: Team, away: Team, kickoff: Side, rng: Random): State
	local state: State = {
		home = home,
		away = away,
		carrier = (if kickoff == "home" then home else away).players[2],
		carrierSide = kickoff,
		score = { home = 0, away = 0 },
		rng = rng,
	}
	restartFromKeeper(state, kickoff)
	return state
end

-- Décision automatique (IA des deux camps) : utile pour l'adversaire et pour simuler des matchs entiers.
function Possession.autoDecide(decision: Decision): (MatchSim.OptionId, MatchSim.OptionId)
	local a = Interaction.aiChoice(decision.attacker, decision.attackOptions, decision.defender.style)
	local d = Interaction.aiChoice(decision.defender, decision.defenseOptions, decision.attacker.style)
	return a, d
end

return Possession
