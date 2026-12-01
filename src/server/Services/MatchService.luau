--!strict
-- Match rapide 4v4, entièrement simulé par le serveur.
-- Le client reçoit les événements (MatchEvent) et n'envoie que la commande choisie à un duel (MatchChoice).
-- Récompenses (Prestige, Notoriété, XP) calculées et versées ici uniquement.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local PlayerStats = require(Config:WaitForChild("PlayerStats"))
local Techniques = require(Config:WaitForChild("Techniques"))
local Styles = require(Config:WaitForChild("Styles"))
local Schools = require(Config:WaitForChild("Schools"))
local QuickMatch = require(Config:WaitForChild("QuickMatch"))
local Formations = require(Config:WaitForChild("Formations"))
local StoryMatch = require(Config:WaitForChild("StoryMatch"))
local Teams = require(Config:WaitForChild("Teams"))
local Kits = require(Config:WaitForChild("Kits"))
local Tutorial = require(Config:WaitForChild("Tutorial"))
local Features = require(Config:WaitForChild("Features"))
local MatchSim = require(Config:WaitForChild("MatchSim"))
local Duel = require(Shared:WaitForChild("Match"):WaitForChild("Duel"))
local Possession = require(Shared:WaitForChild("Match"):WaitForChild("Possession"))
local Squad = require(Shared:WaitForChild("Squad"))
local Coach = require(Shared:WaitForChild("Coach"))
local Progression = require(Shared:WaitForChild("Progression"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)
local Analytics = require(script.Parent.Analytics)
local StationCheck = require(script.Parent.StationCheck)

type Kind = Techniques.Kind
type Side = "home" | "away"
type Command = QuickMatch.Command

local STATION_MARGIN = 12 -- studs au-delà de la zone du pôle (latence, déplacement)

type Member = {
	playerId: string,
	uid: string?, -- joueur possédé (équipe du coach uniquement)
	name: string,
	role: Techniques.Role,
	style: Styles.Style,
	level: number,
	stats: PlayerStats.StatBlock,
	fp: number,
	maxFp: number,
	mp: number,
	maxMp: number,
	techniques: { [Kind]: Techniques.Technique },
	-- Placement tactique (Formations) : la place du joueur dans la formation prime sur son poste au catalogue.
	slotX: number?,
	slotY: number?,
}

type Team = { name: string, members: { Member } } -- members[1] = gardien

type Session = {
	id: string,
	player: Player,
	home: Team,
	away: Team,
	score: { home: number, away: number },
	tutorial: boolean,
	promptId: number,
	pendingPrompt: number?,
	choice: Command?,
	aborted: boolean,
	mode: QuickMatch.Mode,
	actions: number, -- actions de jeu (match rapide 8, histoire 12)
	storyTeam: string?, -- équipe de l'histoire affrontée (mode « story »)
	-- MATCH-003 v2 : décision au ralenti en cours et réponse du coach.
	v2Prompt: number?,
	v2Attack: string?,
	v2Defense: string?,
}

local rng = Random.new()
local sessions: { [Player]: Session } = {}

local MatchService = {}

local function send(session: Session, event: { [string]: any })
	event.matchId = session.id
	if session.player.Parent == Players then
		Remotes.MatchEvent:FireClient(session.player, event)
	end
end

-- Dernière super-technique apprise de chaque type au niveau actuel.
local function techniquesOf(def: PlayerCatalog.PlayerDef, level: number): { [Kind]: Techniques.Technique }
	local known: { [Kind]: Techniques.Technique } = {}
	for _, entry in def.learnset do
		if entry.level <= level then
			local technique = Techniques.get(entry.technique)
			if technique then
				known[technique.kind] = technique
			end
		end
	end
	return known
end

local function member(
	def: PlayerCatalog.PlayerDef,
	level: number,
	stats: PlayerStats.StatBlock,
	uid: string?
): Member
	local maxFp = PlayerStats.maxFP(level, stats)
	local maxMp = PlayerStats.maxMP(level, stats)
	return {
		playerId = def.id,
		uid = uid,
		name = def.displayName,
		role = def.role,
		style = def.style,
		level = level,
		stats = stats,
		fp = maxFp,
		maxFp = maxFp,
		mp = maxMp,
		maxMp = maxMp,
		techniques = techniquesOf(def, level),
	}
end

-- Formation choisie pour ce format (défaut si le profil est ancien ou l'id invalide).
local function formationOf(data: PlayerData.Data, formatId: string): Formations.Formation
	local chosen = Formations.get(data.formations and (data.formations :: any)[formatId], formatId)
	return chosen or Formations.BY_ID[Formations.DEFAULT[formatId]]
end

local function homeTeam(data: PlayerData.Data, formatId: string): Team?
	local school = Schools.get(data.schoolId)
	local byUid: { [string]: PlayerData.OwnedPlayer } = {}
	for _, owned in data.roster do
		byUid[owned.uid] = owned
	end
	local formation = formationOf(data, formatId)
	local lineups = (data.lineups :: any)[formatId]
	local members = {}
	-- Place i ↔ lineups[format][i] ; le rôle tactique est celui de la formation.
	for index, slot in formation.slots do
		local uid = if type(lineups) == "table" then lineups[index] else nil
		local owned = if type(uid) == "string" then byUid[uid] else nil
		local def = if owned then PlayerCatalog.get(owned.playerId) else nil
		if not owned or not def then
			return nil -- composition incomplète
		end
		local stats = Squad.statsOf(owned :: any) :: PlayerStats.StatBlock
		local m = member(def, owned.level, stats, owned.uid)
		m.role = slot.role
		m.slotX, m.slotY = slot.x, slot.y
		table.insert(members, m)
	end
	return { name = if school then school.clubName else "Mon équipe", members = members }
end

-- Équipe adverse : une formation tirée au hasard pour ce format, un joueur du catalogue par place (stats × force).
local function awayTeam(
	name: string,
	level: number,
	strength: number,
	formatId: string,
	styles: { string }?
): Team
	-- Styles de l'équipe (histoire) : on privilégie les joueurs de ces styles quand il y en a pour le poste.
	local wanted: { [string]: boolean } = {}
	for _, style in styles or {} do
		wanted[style] = true
	end
	local byRole: { [string]: { PlayerCatalog.PlayerDef } } = {}
	local byRoleStyled: { [string]: { PlayerCatalog.PlayerDef } } = {}
	for _, def in PlayerCatalog.LIST do
		if def.rarity == "Common" or def.rarity == "Rare" then
			byRole[def.role] = byRole[def.role] or {}
			table.insert(byRole[def.role], def)
			if wanted[def.style] then
				byRoleStyled[def.role] = byRoleStyled[def.role] or {}
				table.insert(byRoleStyled[def.role], def)
			end
		end
	end
	local pool = Formations.forFormat(formatId)
	local formation = if #pool > 0
		then pool[rng:NextInteger(1, #pool)]
		else Formations.BY_ID[Formations.DEFAULT[formatId]]
	local members = {}
	for _, slot in formation.slots do
		local styled = byRoleStyled[slot.role]
		local candidates = if styled and rng:NextNumber() < 0.75
			then styled
			else byRole[slot.role] or PlayerCatalog.LIST
		local def = candidates[rng:NextInteger(1, #candidates)]
		local base = Squad.statsOf({ uid = "", playerId = def.id, level = level }) :: PlayerStats.StatBlock
		local stats = table.clone(base)
		for stat, value in stats do
			stats[stat] = math.max(1, math.floor(value * strength))
		end
		local m = member(def, level, stats, nil)
		m.role = slot.role
		m.slotX, m.slotY = slot.x, slot.y
		table.insert(members, m)
	end
	return { name = name, members = members }
end

local function averageLevel(team: Team): number
	local total = 0
	for _, m in team.members do
		total += m.level
	end
	return math.max(1, math.floor(total / #team.members + 0.5))
end

local function publicTeam(team: Team)
	local list = {}
	for _, m in team.members do
		table.insert(list, {
			playerId = m.playerId,
			name = m.name,
			role = m.role,
			style = m.style,
			level = m.level,
			fp = m.fp,
			maxFp = m.maxFp,
			mp = m.mp,
			maxMp = m.maxMp,
			x = m.slotX,
			y = m.slotY,
		})
	end
	return { name = team.name, players = list }
end

-- ─── Duels ─────────────────────────────────────────────────────────────────

local function canUseTechnique(m: Member, kind: Kind): boolean
	local technique = m.techniques[kind]
	return technique ~= nil and m.mp >= technique.mpCost
end

-- Choix de l'adversaire (IA simple, lisible).
local function aiCommand(m: Member, kind: Kind): Command
	if canUseTechnique(m, kind) and rng:NextNumber() < 0.5 then
		return "technique"
	end
	return if rng:NextNumber() < 0.3 then "risky" else "safe"
end

-- Demande la commande au coach et attend sa réponse (ou le délai).
local function askCoach(session: Session, kind: Kind, homeIndex: number, awayIndex: number): Command
	local m = session.home.members[homeIndex]
	session.promptId += 1
	session.pendingPrompt = session.promptId
	session.choice = nil
	local technique = m.techniques[kind]
	send(session, {
		type = "prompt",
		promptId = session.promptId,
		kind = kind,
		home = homeIndex,
		away = awayIndex,
		labels = QuickMatch.LABELS[kind],
		technique = if technique
			then {
				name = technique.displayName,
				mpCost = technique.mpCost,
				available = m.mp >= technique.mpCost,
			}
			else nil,
		timeout = QuickMatch.CHOICE_TIMEOUT,
	})
	local deadline = os.clock() + QuickMatch.CHOICE_TIMEOUT
	while session.choice == nil and os.clock() < deadline and not session.aborted do
		task.wait(0.1)
	end
	session.pendingPrompt = nil
	local choice = session.choice or "safe"
	if choice == "technique" and not canUseTechnique(m, kind) then
		choice = "safe"
	end
	return choice
end

type Strike = { value: number, command: Command, technique: string?, techniqueId: string?, failed: boolean }

local function strike(
	m: Member,
	kind: Kind,
	command: Command,
	opponentStyle: Styles.Style,
	bonus: number
): Strike
	local technique = if command == "technique" then m.techniques[kind] else nil
	if technique then
		m.mp -= technique.mpCost
	end
	local value = Duel.power({
		stats = m.stats,
		style = m.style,
		fp = m.fp,
		maxFp = m.maxFp,
		technique = technique,
		level = m.level,
		bonusPercent = bonus,
	}, kind, opponentStyle, rng)
	local failed = false
	if command == "risky" then
		failed = rng:NextNumber() < QuickMatch.RISKY_FAIL_CHANCE
		value *= if failed then QuickMatch.RISKY_FAIL_MULTIPLIER else QuickMatch.RISKY_BONUS
	end
	m.fp = math.max(0, m.fp - Duel.fpCost(m.stats, technique ~= nil))
	return {
		value = math.floor(value + 0.5),
		command = command,
		technique = if technique then technique.displayName else nil,
		techniqueId = if technique then technique.id else nil, -- rendu : Config/TechniqueFX (cinématique client)
		failed = failed,
	}
end

-- Un duel complet ; renvoie true si l'équipe qui attaque gagne.
local function duel(
	session: Session,
	attackingSide: Side,
	attackKind: Kind,
	defenseKind: Kind,
	homeIndex: number,
	awayIndex: number,
	homeBonus: number
): boolean
	local homeMember = session.home.members[homeIndex]
	local awayMember = session.away.members[awayIndex]
	local homeKind = if attackingSide == "home" then attackKind else defenseKind
	local awayKind = if attackingSide == "home" then defenseKind else attackKind

	local homeCommand = askCoach(session, homeKind, homeIndex, awayIndex)
	if session.aborted then
		return false
	end
	local awayCommand = aiCommand(awayMember, awayKind)

	local homeStrike = strike(homeMember, homeKind, homeCommand, awayMember.style, homeBonus)
	local awayStrike = strike(awayMember, awayKind, awayCommand, homeMember.style, 0)
	-- Égalité : avantage à la défense.
	local homeWins = if attackingSide == "home"
		then homeStrike.value > awayStrike.value
		else homeStrike.value >= awayStrike.value

	send(session, {
		type = "duel",
		attackingSide = attackingSide,
		homeKind = homeKind,
		awayKind = awayKind,
		home = homeIndex,
		away = awayIndex,
		homeStrike = homeStrike,
		awayStrike = awayStrike,
		winner = if homeWins then "home" else "away",
		homeState = { fp = homeMember.fp, mp = homeMember.mp },
		awayState = { fp = awayMember.fp, mp = awayMember.mp },
	})
	task.wait(QuickMatch.PACE.duel)
	return if attackingSide == "home" then homeWins else not homeWins
end

-- Attaquant : de préférence l'attaquant, puis le milieu ; défenseur adverse : le défenseur, puis le milieu.
local function pickOutfield(team: Team, preferred: { Techniques.Role }): number
	for _, role in preferred do
		local candidates = {}
		for index, m in team.members do
			if index ~= 1 and m.role == role then
				table.insert(candidates, index)
			end
		end
		if #candidates > 0 and rng:NextNumber() < 0.75 then
			return candidates[rng:NextInteger(1, #candidates)]
		end
	end
	return rng:NextInteger(2, #team.members)
end

local function playAction(session: Session, index: number, attackingSide: Side, homeBonus: number)
	local attackers = if attackingSide == "home" then session.home else session.away
	local defenders = if attackingSide == "home" then session.away else session.home
	local carrier = pickOutfield(attackers, { "FW", "MF" })
	local marker = pickOutfield(defenders, { "DF", "MF" })
	local homeIndex = if attackingSide == "home" then carrier else marker
	local awayIndex = if attackingSide == "home" then marker else carrier

	send(
		session,
		{ type = "phase", action = index, attackingSide = attackingSide, home = homeIndex, away = awayIndex }
	)
	task.wait(QuickMatch.PACE.phase)
	if session.aborted then
		return
	end

	-- 1. Dribble contre le défenseur
	if
		not duel(session, attackingSide, "Dribble", "Block", homeIndex, awayIndex, homeBonus)
		or session.aborted
	then
		return
	end

	-- 2. Tir contre le gardien
	local shotHome = if attackingSide == "home" then carrier else 1
	local shotAway = if attackingSide == "home" then 1 else carrier
	send(session, {
		type = "phase",
		action = index,
		attackingSide = attackingSide,
		home = shotHome,
		away = shotAway,
		shot = true,
	})
	task.wait(QuickMatch.PACE.phase)
	if session.aborted then
		return
	end
	if
		duel(session, attackingSide, "Shot", "Catch", shotHome, shotAway, homeBonus) and not session.aborted
	then
		session.score[attackingSide] += 1
		send(session, { type = "goal", side = attackingSide, score = table.clone(session.score) })
		task.wait(QuickMatch.PACE.goal)
	end
end

-- ─── Fin de match et récompenses ───────────────────────────────────────────

local function finish(session: Session)
	local player = session.player
	local data = PlayerData.get(player)
	if not data or session.aborted then
		return
	end
	local outcome: QuickMatch.Outcome = if session.score.home > session.score.away
		then "win"
		elseif session.score.home == session.score.away then "draw"
		else "loss"
	local reward = QuickMatch.REWARDS[outcome]
	local coach = Coach.compute(data.schoolId, data.surnameId)
	local training = session.mode == "training"
	local prestigeFactor = if training then QuickMatch.TRAINING.prestigeFactor else 1
	local notorietyFactor = if training then QuickMatch.TRAINING.notorietyFactor else 1
	-- Histoire : récompenses majorées ; première victoire contre l'équipe = bonus et équipe marquée battue.
	local storyCleared = false
	if session.storyTeam then
		local factor = StoryMatch.REWARD_MULTIPLIER
		if outcome == "win" and not data.storyBeaten[session.storyTeam] then
			storyCleared = true
			data.storyBeaten[session.storyTeam] = true
			factor *= StoryMatch.FIRST_CLEAR_MULTIPLIER
		end
		prestigeFactor *= factor
		notorietyFactor *= factor
	end
	local prestige = math.floor(reward.prestige * prestigeFactor * coach.incomeMultiplier + 0.5)
	local notoriety = math.floor(reward.notoriety * notorietyFactor * coach.notorietyMultiplier + 0.5)

	data.prestige += prestige
	data.notoriety += notoriety
	data.notorietyLifetime += notoriety
	-- XP de match (GD-001) : plafonnée à la rareté ; première victoire officielle du jour = XP ×2.
	local xpGain = reward.xp
	local today = os.time() // 86400
	local firstWin = outcome == "win" and not training and data.firstWinDay ~= today
	if firstWin then
		data.firstWinDay = today
		xpGain = math.floor(xpGain * QuickMatch.FIRST_WIN_XP_MULTIPLIER)
	end
	local levelUps = 0
	for _, m in session.home.members do
		for _, owned in data.roster do
			if owned.uid == m.uid then
				local def = PlayerCatalog.get(owned.playerId)
				local cap = if def then Progression.maxLevel(def.rarity) else nil
				local before = owned.level
				owned.level, owned.xp = Progression.addXP(owned.level, owned.xp, xpGain, cap)
				levelUps += owned.level - before
			end
		end
	end

	local sku = (
		if training then "TrainingMatch_" elseif session.storyTeam then "StoryMatch_" else "QuickMatch_"
	) .. outcome
	Analytics.currencyEarned(player, "Prestige", prestige, data.prestige, sku)
	Analytics.currencyEarned(player, "Notoriety", notoriety, data.notoriety, sku)

	send(session, {
		type = "end",
		outcome = outcome,
		score = table.clone(session.score),
		rewards = {
			prestige = prestige,
			notoriety = notoriety,
			xp = xpGain,
			levelUps = levelUps,
			firstWin = firstWin,
		},
		storyTeam = session.storyTeam,
		storyCleared = storyCleared, -- première victoire contre cette équipe de l'histoire
	})
	CoachService.push(player)
end

local function homeKitOf(session: Session): string
	local data = PlayerData.get(session.player)
	local kit = if data then Kits.get(data.kit) else nil
	return if kit then kit.id else Kits.DEFAULT
end

local function run(session: Session)
	send(session, {
		type = "start",
		home = publicTeam(session.home),
		away = publicTeam(session.away),
		actions = session.actions,
		tutorial = session.tutorial,
		story = session.storyTeam,
		-- Maillots (Config/Kits) : celui du coach, et celui de l'équipe adverse (histoire) ou générique.
		homeKit = homeKitOf(session),
		awayKit = if session.storyTeam then Kits.TEAM_KIT[session.storyTeam] or "opponent" else "opponent",
	})
	task.wait(QuickMatch.PACE.kickoff)

	local data = PlayerData.get(session.player)
	local coach = if data then Coach.compute(data.schoolId, data.surnameId) else nil
	-- Bonus de tactique du coach : +1 % par point au-dessus de la base.
	local homeBonus = if coach then math.max(0, coach.stats.tactics - Coach.BASE_STAT) else 0

	for index = 1, session.actions do
		if session.aborted then
			break
		end
		playAction(session, index, if index % 2 == 1 then "home" else "away", homeBonus)
	end
	-- Match du tutoriel : attaques en plus jusqu'à mener au score (première victoire).
	if session.tutorial then
		local extra = 0
		while
			not session.aborted
			and session.score.home <= session.score.away
			and extra < QuickMatch.TUTORIAL_EXTRA_ACTIONS
		do
			extra += 1
			playAction(session, session.actions + extra, "home", homeBonus)
		end
	end

	finish(session)
	sessions[session.player] = nil
end

-- ─── MATCH-003b : match v2 (possession) pour le mode « story » ────────────────

local function optionIn(list: { any }, id: unknown): boolean
	for _, value in list do
		if value == id then
			return true
		end
	end
	return false
end

-- Équipe de possession depuis l'équipe du match (places de la formation, stats, niveau, style).
local function possessionTeam(team: Team, side: Side): Possession.Team
	local players = {}
	for index, m in team.members do
		local x = m.slotX or 50
		local y = m.slotY or 50
		players[index] = {
			id = m.uid or ("%s_%d"):format(side, index),
			stats = m.stats,
			level = m.level,
			style = m.style,
			fp = m.fp,
			maxFp = m.maxFp,
			x = x,
			y = y,
			homeX = x,
			homeY = y,
			isKeeper = index == 1,
		}
	end
	return { side = side, players = players }
end

-- Décision au ralenti : le client reçoit MatchDecision, le serveur valide ; délai dépassé = choix de l'IA.
local function decideV2(
	session: Session,
	decision: Possession.Decision
): (MatchSim.OptionId, MatchSim.OptionId)
	local aiAttack, aiDefense = Possession.autoDecide(decision)
	local coachAttacks = decision.attackerSide == "home"
	session.v2Prompt = (session.v2Prompt or 0) + 1
	local promptId = session.v2Prompt
	session.v2Attack, session.v2Defense = nil, nil
	Remotes.MatchDecision:FireClient(session.player, {
		matchId = session.id,
		promptId = promptId,
		kind = decision.kind,
		attackOptions = decision.attackOptions,
		defenseOptions = decision.defenseOptions,
		attacker = decision.attacker,
		defender = decision.defender,
		deadline = MatchSim.DECISION_SECONDS,
	})
	local deadline = os.clock() + MatchSim.DECISION_SECONDS
	while os.clock() < deadline and not session.aborted do
		if session.v2Attack ~= nil or session.v2Defense ~= nil then
			break
		end
		task.wait(0.05)
	end
	session.v2Prompt = nil
	local attack = aiAttack
	local defense = aiDefense
	if coachAttacks and optionIn(decision.attackOptions, session.v2Attack) then
		attack = session.v2Attack :: string
	elseif not coachAttacks and optionIn(decision.defenseOptions, session.v2Defense) then
		defense = session.v2Defense :: string
	end
	session.v2Attack, session.v2Defense = nil, nil
	return attack :: MatchSim.OptionId, defense :: MatchSim.OptionId
end

-- Match v2 : 2 mi-temps de StoryMatch.ACTIONS × 3 pas, possession simulée, événements relayés tels quels.
local function runV2(session: Session)
	local halfSteps = StoryMatch.ACTIONS * 3
	send(session, {
		type = "start",
		home = publicTeam(session.home),
		away = publicTeam(session.away),
		actions = halfSteps * 2,
		tutorial = false,
		story = session.storyTeam,
		matchV2 = true,
	})
	task.wait(QuickMatch.PACE.kickoff)
	local home = possessionTeam(session.home, "home")
	local away = possessionTeam(session.away, "away")
	local possessionRng = Random.new()
	local state = Possession.new(home, away, "home", possessionRng)
	local function decide(decision: Possession.Decision): (MatchSim.OptionId, MatchSim.OptionId)
		return decideV2(session, decision)
	end
	local function emit(event: { [string]: any })
		send(session, event)
	end
	for half = 1, 2 do
		for _ = 1, halfSteps do
			if session.aborted then
				break
			end
			Possession.step(state, decide, emit)
		end
		if half == 1 and not session.aborted then
			send(session, { type = "halftime", score = table.clone(state.score) })
			local nextState = Possession.new(home, away, "away", possessionRng)
			nextState.score = table.clone(state.score)
			state = nextState
		end
	end
	session.score = table.clone(state.score)
	finish(session)
	sessions[session.player] = nil
end

local function isTutorialMatch(data: PlayerData.Data): boolean
	local step = Tutorial.get(data.tutorialStep + 1)
	return step ~= nil and step.id == "match"
end

function MatchService.start()
	-- requestedMode : "official" (match rapide 4v4), "training", ou "story" + teamId (match d'histoire 11v11).
	Remotes.StartMatch.OnServerInvoke = function(player: Player, requestedMode: unknown, teamId: unknown)
		local mode: QuickMatch.Mode = if requestedMode == "training"
			then "training"
			elseif requestedMode == "story" then "story"
			else "official"
		if sessions[player] then
			return { ok = false, error = "in_match" }
		end
		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		-- Match d'histoire : équipe de l'arc qui existe et dont c'est le tour (les précédentes battues).
		local storyTeam = if mode == "story" and type(teamId) == "string" then Teams.get(teamId) else nil
		if mode == "story" and (not storyTeam or not StoryMatch.canPlay(storyTeam, data.storyBeaten)) then
			return { ok = false, error = "story_locked" }
		end
		-- Le serveur revalide toujours la présence à la station (Match amical ou Entraînement).
		local station = if mode == "training" then "training" else "match"
		if not StationCheck.at(player, station, STATION_MARGIN) then
			return { ok = false, error = "not_at_station" }
		end
		-- Match rapide / entraînement en 4v4 ; histoire en 11v11 (composition « full », 11 titulaires requis).
		local matchFormat = if mode == "story" then StoryMatch.FORMAT else "quick"
		local home = homeTeam(data, matchFormat)
		if not home then
			return { ok = false, error = "lineup_incomplete" }
		end
		-- Le match du tutoriel est toujours un vrai match (station « Match »).
		local tutorial = mode == "official" and isTutorialMatch(data)
		local level = averageLevel(home)
		-- Histoire : niveau d'équipe (moyenne des 11 titulaires) au moins égal au minimum de l'équipe adverse.
		if storyTeam and not StoryMatch.levelOk(storyTeam, level) then
			return { ok = false, error = "team_level_low", required = storyTeam.levelMin, current = level }
		end
		local away = if storyTeam
			then awayTeam(
				storyTeam.displayName,
				math.max(storyTeam.level, 1),
				StoryMatch.strength(storyTeam),
				matchFormat,
				storyTeam.styles
			)
			elseif tutorial then awayTeam(
				QuickMatch.TUTORIAL_OPPONENT,
				level,
				QuickMatch.TUTORIAL_STRENGTH,
				matchFormat
			)
			elseif mode == "training" then awayTeam(
				QuickMatch.TRAINING.opponent,
				level,
				QuickMatch.TRAINING.strength,
				matchFormat
			)
			else awayTeam(
				QuickMatch.OPPONENTS[rng:NextInteger(1, #QuickMatch.OPPONENTS)],
				level,
				rng:NextNumber(QuickMatch.STRENGTH_MIN, QuickMatch.STRENGTH_MAX),
				matchFormat
			)
		local session: Session = {
			id = HttpService:GenerateGUID(false),
			player = player,
			home = home,
			away = away,
			score = { home = 0, away = 0 },
			tutorial = tutorial,
			mode = mode,
			promptId = 0,
			pendingPrompt = nil,
			choice = nil,
			aborted = false,
			actions = if storyTeam then StoryMatch.ACTIONS else QuickMatch.ACTIONS,
			storyTeam = if storyTeam then storyTeam.id else nil,
			v2Prompt = nil,
			v2Attack = nil,
			v2Defense = nil,
		}
		sessions[player] = session
		local runner = if Features.MATCH_V2 and mode == "story" then runV2 else run
		task.spawn(runner, session)
		return { ok = true, matchId = session.id }
	end

	Remotes.MatchChoice.OnServerEvent:Connect(
		function(player: Player, matchId: unknown, promptId: unknown, choice: unknown)
			local session = sessions[player]
			if not session or matchId ~= session.id or promptId ~= session.pendingPrompt then
				return
			end
			if choice == "safe" or choice == "risky" or choice == "technique" then
				session.choice = choice :: Command
			end
		end
	)

	Remotes.MatchDecision.OnServerEvent:Connect(
		function(player: Player, promptId: unknown, attack: unknown, defense: unknown)
			local session = sessions[player]
			if not session or session.v2Prompt == nil or promptId ~= session.v2Prompt then
				return
			end
			-- Les options sont revalidées contre les listes offertes dans decideV2.
			if type(attack) == "string" then
				session.v2Attack = attack
			end
			if type(defense) == "string" then
				session.v2Defense = defense
			end
		end
	)

	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			session.aborted = true -- pas de récompense si le coach quitte en plein match
			sessions[player] = nil
		end
	end)
end

return MatchService
