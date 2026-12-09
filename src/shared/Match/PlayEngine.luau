--!strict
-- Moteur de match par séquences chorégraphiées (Config/MatchPlays) — logique pure, sans service, côté serveur.
-- Une séquence est tirée selon la SITUATION (qui a le ballon, où), ses postes sont attribués aux joueurs de la
-- formation (place type la plus proche), la vue 3D la joue, puis l'interaction finale est résolue avec les règles
-- habituelles SANS hasard (Interaction.resolveExact, choix du coach via `decide`). Toutes les interactions gagnées : but ;
-- une seule perdue : la séquence de l'adversaire prévue pour cette défaite (`lose`).

local Config = script.Parent.Parent.Config
local MatchSim = require(Config.MatchSim)
local MatchPlays = require(Config.MatchPlays)
local Interaction = require(script.Parent.Interaction)
local Possession = require(script.Parent.Possession)
local PlayShape = require(script.Parent.PlayShape)

export type Side = Possession.Side
export type Cast = { att: { [string]: string }, def: { [string]: string } } -- poste → id joueur
export type State = {
	home: Possession.Team,
	away: Possession.Team,
	score: { home: number, away: number },
	rng: Random,
	lastPlay: string?,
	tree: string?, -- arbre en cours (ouvert par le coup d'envoi)
	used: { [string]: boolean }, -- séquences de l'arbre déjà jouées (pas de boucle sur la même suite)
	trees: { [string]: boolean }?, -- arbres de coup d'envoi déjà joués dans le match (variété)
	devDuels: boolean?, -- test Studio : duels toujours gagnés, tirs toujours ratés (chaque séquence jusqu'à son tir)
}
export type Outcome = {
	won: boolean,
	goal: boolean,
	shot: boolean,
	side: Side, -- camp qui a le ballon ensuite
	situation: string,
}

local PlayEngine = {}

local function other(side: Side): Side
	return if side == "home" then "away" else "home"
end

function PlayEngine.new(home: Possession.Team, away: Possession.Team, rng: Random): State
	return { home = home, away = away, score = { home = 0, away = 0 }, rng = rng, used = {}, trees = {} }
end

-- Postes tactiques de l'équipe d'après SA formation (PlayShape) : un 4-4-2 n'a pas d'ailier, un 3-5-2 a des pistons.
local function shapeOf(team: Possession.Team): ({ string }, { { number } }, { PlayShape.Slot })
	local slots: { PlayShape.Slot } = {}
	local spots: { { number } } = {}
	for i, p in team.players do
		slots[i] = { role = if p.isKeeper then "GK" else (p.role or "MF"), x = p.homeX, y = p.homeY }
		spots[i] = { p.homeX, p.homeY }
	end
	return PlayShape.labels(slots), spots, slots
end

-- Attribue chaque poste écrit à un joueur distinct : le poste tactique qui le joue dans cette formation
-- (« LW » = l'ailier d'un 4-3-3, le milieu gauche d'un 4-4-2…). Ordre : poste du ballon, duellistes, puis les autres.
local function assign(team: Possession.Team, roles: { string }): { [string]: string }
	local labels, spots = shapeOf(team)
	local cast: { [string]: string } = {}
	local taken: { [number]: boolean } = {}
	for _, role in roles do
		if cast[role] then
			continue
		end
		local index = PlayShape.resolve(role, labels, spots, taken)
		local player = if index then team.players[index] else nil
		if index and player then
			taken[index] = true
			cast[role] = player.id
		end
	end
	return cast
end

-- La séquence convient-elle aux formations en présence ? `when.att` / `when.def` : au moins une des formes citées
-- (back3, front2, LW, id de formation…) pour l'équipe qui attaque / qui défend.
local function fits(state: State, side: Side, play: MatchPlays.Play): boolean
	local when = play.when
	if not when then
		return true
	end
	for key, wanted in { att = when.att, def = when.def } do
		if wanted then
			local team = if key == "att" then state[side] else state[other(side)]
			local _, _, slots = shapeOf(team)
			local tags = PlayShape.tags(slots)
			local ok = false
			for _, tag in wanted do
				ok = ok or tags[tag] == true
			end
			if not ok then
				return false
			end
		end
	end
	return true
end

-- Tirage de la séquence d'une situation. Arbres (créateur, 2026-12-05) : chaque coup d'envoi ouvre son arbre
-- (`tree`) ; la suite d'une défaite est d'abord cherchée dans cet arbre (séquences écrites pour CE coup d'envoi, pas
-- encore jouées), puis parmi les séquences communes (sans `tree`). Seules celles qui conviennent aux deux formations
-- sont gardées (`when`) ; une séquence réservée à une formation pèse double. Jamais deux fois de suite la même.
function PlayEngine.choose(state: State, situation: string, side: Side?): MatchPlays.Play?
	local all = MatchPlays.BY_SITUATION[situation]
	if not all or #all == 0 then
		return nil
	end
	local kickoff = situation == "kickoff"
	local function pool(filter: (MatchPlays.Play) -> boolean): { MatchPlays.Play }
		local list = {}
		for _, play in all do
			if filter(play) and (not side or fits(state, side, play)) then
				table.insert(list, play)
			end
		end
		return list
	end
	local trees = state.trees or {}
	state.trees = trees
	local list = if kickoff
		then pool(function(play)
			return play.tree == nil or not trees[play.tree]
		end)
		else pool(function(play)
			return state.tree ~= nil and play.tree == state.tree and not state.used[play.id]
		end)
	if kickoff and #list == 0 then
		table.clear(trees) -- les cinq arbres ont été joués : nouveau tour
		list = pool(function()
			return true
		end)
	end
	if #list == 0 then
		list = pool(function(play)
			return play.tree == nil
		end)
	end
	if #list == 0 then
		list = all
	end
	local function weight(play: MatchPlays.Play): number
		return (play.weight or 1) * (if play.when then 2 else 1)
	end
	local total = 0
	for _, play in list do
		if play.id ~= state.lastPlay or #list == 1 then
			total += weight(play)
		end
	end
	local pick = state.rng:NextNumber() * total
	local chosen = list[#list]
	for _, play in list do
		if play.id ~= state.lastPlay or #list == 1 then
			pick -= weight(play)
			if pick <= 0 then
				chosen = play
				break
			end
		end
	end
	state.lastPlay = chosen.id
	if kickoff then
		state.tree = chosen.tree
		if chosen.tree then
			trees[chosen.tree] = true
		end
		table.clear(state.used)
	end
	state.used[chosen.id] = true
	return chosen
end

local function ordered(first: { string }, map: { [string]: any }): { string }
	local list = table.clone(first)
	local rest = {}
	for role in map do
		table.insert(rest, role)
	end
	table.sort(rest) -- ordre stable, indépendant du hachage
	for _, role in rest do
		table.insert(list, role)
	end
	return list
end

function PlayEngine.cast(state: State, side: Side, play: MatchPlays.Play): Cast
	local attFirst, defFirst = { play.ball }, {}
	for _, step in play.steps do
		table.insert(attFirst, step.attacker)
		table.insert(defFirst, step.defender)
	end
	local attRoles = ordered(attFirst, play.att)
	local defRoles = ordered(defFirst, play.def)
	return { att = assign(state[side], attRoles), def = assign(state[other(side)], defRoles) }
end

local function find(team: Possession.Team, id: string?): Possession.Player?
	for _, p in team.players do
		if p.id == id then
			return p
		end
	end
	return nil
end

-- Position écrite d'un poste à l'heure `t` (interpolée entre ses points).
local function pointAt(points: { MatchPlays.Point }, t: number): (number, number)
	local previous = points[1]
	for _, point in points do
		if point[1] >= t then
			local span = point[1] - previous[1]
			local k = if span > 0 then (t - previous[1]) / span else 1
			return previous[2] + (point[2] - previous[2]) * k, previous[3] + (point[3] - previous[3]) * k
		end
		previous = point
	end
	return previous[2], previous[3]
end

-- Relais d'un duel (passe) : celui écrit dans l'étape, sinon le partenaire de la séquence le plus proche du porteur
-- à ce moment (hors gardien), de préférence devant lui.
function PlayEngine.relayOf(play: MatchPlays.Play, index: number): string?
	local step = play.steps[index]
	if step.relay and play.att[step.relay] then
		return step.relay
	end
	local carrierPoints = play.att[step.attacker]
	if not carrierPoints then
		return nil
	end
	local cx, cy = pointAt(carrierPoints, step.t)
	local best, bestDistance = nil, math.huge
	for role, points in play.att do
		if role ~= step.attacker and role ~= "GK" then
			local x, y = pointAt(points, step.t)
			-- Un relais devant ou à hauteur vaut mieux qu'un retrait (on cherche à continuer l'action).
			local d = (x - cx) ^ 2 + (y - cy) ^ 2 + (if y < cy then 2 * (cy - y) ^ 2 else 0)
			if d < bestDistance then
				best, bestDistance = role, d
			end
		end
	end
	return best
end

-- Faut-il échanger les rôles après une passe vers `relayRole` au duel `index` ? Non si le script donnait de toute
-- façon le ballon au relais juste après (prochaine passe du porteur vers lui, ou prochaine action / interaction
-- du relais) : la passe anticipe la séquence, qui continue telle quelle. Oui sinon : le relais reprend le rôle du
-- porteur (sa course, ses interactions).
function PlayEngine.swapsAfterPass(play: MatchPlays.Play, index: number, relayRole: string): boolean
	local step = play.steps[index]
	local nextT, nextRole, nextTo = math.huge, nil :: string?, nil :: string?
	for _, action in play.actions do
		if action[1] > step.t and action[1] < nextT then
			nextT, nextRole, nextTo = action[1], action[3], action[4]
		end
	end
	local following = play.steps[index + 1]
	if following and following.t <= nextT then
		nextRole, nextTo = following.attacker, nil
	end
	if nextRole == relayRole then
		return false
	end
	if nextRole == step.attacker and nextTo == relayRole then
		return false
	end
	return true
end

-- Une interaction de la séquence (étape `index`). Résolution SANS hasard (Interaction.resolveExact) : seuls les
-- joueurs et le choix du coach comptent. Émet les mêmes événements que le moteur de possession (vue 3D, HUD).
function PlayEngine.step(
	state: State,
	side: Side,
	play: MatchPlays.Play,
	cast: Cast,
	index: number,
	decide: Possession.Decide,
	emit: Possession.Emit
): Outcome
	local step = play.steps[index]
	local defending = other(side)
	local attacker = find(state[side], cast.att[step.attacker]) or state[side].players[2]
	local defender = find(state[defending], cast.def[step.defender]) or state[defending].players[1]
	local function lost(shot: boolean): Outcome
		return {
			won = false,
			goal = false,
			shot = shot,
			side = if step.keep then side else defending,
			situation = step.lose,
		}
	end
	if step.kind == "shot" then
		local a, d = decide({
			kind = "shot",
			attacker = attacker,
			attackerSide = side,
			defender = defender,
			attackOptions = Interaction.withTechnique(MatchSim.SHOT_ATTACK, attacker, "Shot"),
			defenseOptions = Interaction.withTechnique(MatchSim.SHOT_DEFENSE, defender, "Catch"),
		})
		local attackTech = Interaction.spendTechnique(attacker, a)
		local defenseTech = Interaction.spendTechnique(defender, d)
		local result = Interaction.resolveExact(attacker, a, defender, d, state.rng)
		emit({
			attackTech = attackTech,
			defenseTech = defenseTech,
			type = "shot",
			side = side,
			shooter = attacker.id,
			keeper = defender.id,
			attack = a,
			defense = d,
			goal = result.attackerWins and not state.devDuels,
		})
		if result.attackerWins and not state.devDuels then
			state.score[side] += 1
			emit({ type = "goal", side = side, score = table.clone(state.score) })
			return { won = true, goal = true, shot = true, side = defending, situation = "kickoff" }
		end
		return lost(true)
	end
	local crushing = if state.devDuels
		then "attack"
		else Interaction.overwhelm(attacker, MatchSim.DUEL_MOVES, defender, MatchSim.DUEL_DEFENSE)
	if crushing == "attack" then
		emit({ type = "breakthrough", side = side, attacker = attacker.id, defender = defender.id })
		return { won = true, goal = false, shot = false, side = side, situation = play.situation }
	elseif crushing == "defense" then
		emit({
			type = "breakthrough",
			side = defending,
			attacker = defender.id,
			defender = attacker.id,
			steal = true,
		})
		return lost(false)
	end
	local a, d = decide({
		kind = "duel",
		attacker = attacker,
		attackerSide = side,
		defender = defender,
		attackOptions = Interaction.withTechnique(MatchSim.DUEL_ATTACK, attacker, "Dribble"),
		defenseOptions = Interaction.withTechnique(MatchSim.DUEL_DEFENSE, defender, "Block"),
	})
	local attackTech = Interaction.spendTechnique(attacker, a)
	local defenseTech = Interaction.spendTechnique(defender, d)
	local result = Interaction.resolveExact(attacker, a, defender, d, state.rng)
	if a == "pass" then
		-- Passe pour sortir du duel (créateur, 2026-12-05) : vers le relais ; réussie, le relais PREND LE RÔLE du
		-- porteur pour la suite de la séquence (il suit sa course et joue ses interactions, avec SES stats) et le
		-- porteur prend celui du relais. La séquence continue comme écrite, avec un autre héros.
		local relayRole = PlayEngine.relayOf(play, index)
		local receiver = if relayRole then find(state[side], cast.att[relayRole]) else nil
		if receiver and relayRole and result.attackerWins then
			emit({ type = "pass", side = side, from = attacker.id, to = receiver.id })
			if PlayEngine.swapsAfterPass(play, index, relayRole) then
				cast.att[step.attacker], cast.att[relayRole] = cast.att[relayRole], cast.att[step.attacker]
				emit({ type = "play_swap", id = play.id, a = step.attacker, b = relayRole })
			end
		else
			emit({ type = "interception", side = defending, by = defender.id, from = attacker.id })
			result.attackerWins = false
		end
	else
		emit({
			type = "duel",
			side = side,
			attacker = attacker.id,
			defender = defender.id,
			attack = a,
			defense = d,
			attackTech = attackTech,
			defenseTech = defenseTech,
			attackerWins = result.attackerWins,
		})
	end
	if result.attackerWins then
		return { won = true, goal = false, shot = false, side = side, situation = play.situation }
	end
	return lost(false)
end

return PlayEngine
