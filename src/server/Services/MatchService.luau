--!strict
-- Match rapide 4v4, entièrement simulé par le serveur.
-- Le client reçoit les événements (MatchEvent) et n'envoie que ses décisions aux interactions (MatchDecision).
-- Récompenses (Prestige, Notoriété, XP) calculées et versées ici uniquement.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CharacterStats = require(Config:WaitForChild("CharacterStats"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local PlayerStats = require(Config:WaitForChild("PlayerStats"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Techniques = require(Config:WaitForChild("Techniques"))
local Styles = require(Config:WaitForChild("Styles"))
local Schools = require(Config:WaitForChild("Schools"))
local QuickMatch = require(Config:WaitForChild("QuickMatch"))
local MatchFormats = require(Config:WaitForChild("MatchFormats"))
local Formations = require(Config:WaitForChild("Formations"))
local StoryMatch = require(Config:WaitForChild("StoryMatch"))
local Teams = require(Config:WaitForChild("Teams"))
local Crests = require(Config:WaitForChild("Crests"))
local Kits = require(Config:WaitForChild("Kits"))
local Tutorial = require(Config:WaitForChild("Tutorial"))
local MatchSim = require(Config:WaitForChild("MatchSim"))
local Possession = require(Shared:WaitForChild("Match"):WaitForChild("Possession"))
local PlayEngine = require(Shared:WaitForChild("Match"):WaitForChild("PlayEngine"))
local Interaction = require(Shared:WaitForChild("Match"):WaitForChild("Interaction"))
local MatchPlays = require(Shared:WaitForChild("Config"):WaitForChild("MatchPlays"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))
local MatchVenues = require(Config:WaitForChild("MatchVenues"))
local Routes = require(Config:WaitForChild("Routes"))
local FieldOpponents = require(Config:WaitForChild("FieldOpponents"))
local Squad = require(Shared:WaitForChild("Squad"))
local Coach = require(Shared:WaitForChild("Coach"))
local Progression = require(Shared:WaitForChild("Progression"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)
local Analytics = require(script.Parent.Analytics)
local StationCheck = require(script.Parent.StationCheck)
local RouteService = require(script.Parent.RouteService)
local LiveService = require(script.Parent.LiveService)
local RateLimit = require(script.Parent.RateLimit)
local QuestService = require(script.Parent.QuestService)

type Kind = Techniques.Kind
type Side = "home" | "away"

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
	tp: number, -- DATA-002 : PT (ressource des super-techniques, branchée plus tard)
	maxTp: number,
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
	hintChecked: boolean?,
	promptId: number,
	aborted: boolean,
	forced: boolean?, -- fin forcée par l'admin : le match s'arrête mais se termine normalement (écran de fin)
	mode: QuickMatch.Mode,
	actions: number, -- actions de jeu (match rapide 8, histoire 12)
	storyTeam: string?, -- équipe de l'histoire affrontée (mode « story »)
	-- Match de route 11v11 (Config/Routes) : route et nœud joués ; storyTeam = équipe du nœud (maillot, écusson).
	routeId: string?,
	routeNode: string?,
	-- MATCH-003 v2 : décision au ralenti en cours et réponse du coach.
	v2Prompt: number?,
	v2Attack: string?,
	v2Defense: string?,
	-- MATCH-LOOP : panneau du coach à la mi-temps (formation).
	halftimeOpen: boolean?,
	halftimeDone: boolean?,
	-- Entrée des joueurs : le coach a validé PRÊT (Remotes.MatchReady) ; le coup d'envoi attend ce signal.
	ready: boolean?,
	-- Séquences : séquence en cours et dernière interaction atteinte par la vue 3D (Remotes.MatchPlayAt).
	playId: string?,
	playReached: number?,
	-- MATCH-LOOP : match 3D déplacé au stade (lieu, streaming, caméra) et retour au lieu de départ.
	format: string, -- composition jouée (« quick » 4v4, « full » 11v11)
	matchLocation: string?,
	venue: string?, -- terrain du match (Config/MatchVenues)
	awayColors: { shirt: string, shorts: string }?, -- couleurs de l'équipe d'un capitaine de terrain
	fieldLocation: string?, -- lieu du capitaine défié (4v4 de terrain) : objectifs « field4v4 » des quêtes
	awayCoach: string?, -- nom du coach PNJ adverse (capitaine de terrain), pour l'intro VS
}

local rng = Random.new()
local sessions: { [Player]: Session } = {}
-- MATCH-LOOP : lieu et CFrame à restaurer après un match 3D (écran de fin → RETOUR).
local returns: { [Player]: { location: string?, cframe: CFrame? } } = {}
-- Terrain gardé chargé côté client pendant le match (StreamingEnabled : sans cela la pelouse disparaît dès que la
-- caméra s'éloigne du personnage).
local streamedVenue: { [Player]: Model } = {}

local function releaseVenueStream(player: Player)
	local model = streamedVenue[player]
	streamedVenue[player] = nil
	if model and model.Parent and model.ModelStreamingMode == Enum.ModelStreamingMode.PersistentPerPlayer then
		pcall(function()
			model:RemovePersistentPlayer(player)
		end)
	end
end

local function pinVenueStream(player: Player, root: string)
	releaseVenueStream(player)
	local node: Instance? = workspace
	for part in string.gmatch(root, "[^/]+") do
		node = if node then node:FindFirstChild(part) else nil
	end
	if not node or not node:IsA("Model") or node.ModelStreamingMode == Enum.ModelStreamingMode.Persistent then
		return
	end
	node.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	node:AddPersistentPlayer(player)
	streamedVenue[player] = node
end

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
	-- DATA-002 : PE (FP) et PT (TP) du personnage (valeurs niveau 99 des jeux) ; repli sur les formules tant que
	-- la collecte n'est pas livrée.
	local entry = CharacterStats.get(def.id)
	local maxFp = if entry and entry.maxFp then entry.maxFp else PlayerStats.maxFP(level, stats)
	local maxMp = PlayerStats.maxMP(level, stats)
	local maxTp = if entry and entry.maxTp then entry.maxTp else maxMp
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
		tp = maxTp,
		maxTp = maxTp,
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
	-- Nom du club choisi à l'onboarding en priorité (sinon l'ancien nom d'école, « Underdog FC »).
	local name = if data.clubName ~= nil and data.clubName ~= ""
		then data.clubName
		elseif school then school.clubName
		else "Mon équipe"
	return { name = name, members = members }
end

-- Équipe adverse : une formation tirée au hasard pour ce format, un joueur du catalogue par place (stats × force).
-- Rareté des adversaires hors histoire, selon le palier de niveau (même formule de stats que le coach).
local function rarityForLevel(level: number): any
	if level >= 26 then
		return "Legendary"
	elseif level >= 16 then
		return "Epic"
	elseif level >= 6 then
		return "Rare"
	end
	return "Common"
end

local function awayTeam(
	name: string,
	level: number,
	strength: number,
	formatId: string,
	styles: { string }?,
	rarity: any?,
	signature: { string }?
): Team
	-- Styles de l'équipe (histoire) : on privilégie les joueurs de ces styles quand il y en a pour le poste.
	local wanted: { [string]: boolean } = {}
	for _, style in styles or {} do
		wanted[style] = true
	end
	local byRole: { [string]: { PlayerCatalog.PlayerDef } } = {}
	local byRoleStyled: { [string]: { PlayerCatalog.PlayerDef } } = {}
	local allowed: { [string]: boolean } = {}
	local targetRarity = if type(rarity) == "string" then rarity else "Common"
	for _, r in Rarities.ORDER do
		allowed[r] = true
		if r == targetRarity then
			break
		end
	end
	for _, def in PlayerCatalog.LIST do
		if allowed[def.rarity] then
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
	-- Règle du créateur (2026-12-02) : le même personnage peut jouer dans les deux équipes, mais jamais deux fois
	-- dans la même → on écarte les personnages déjà pris par cette équipe ; si un poste n'a plus personne, on
	-- élargit au catalogue entier (toujours sans doublon).
	local used: { [string]: boolean } = {}
	local function freeOf(list: { PlayerCatalog.PlayerDef }?): { PlayerCatalog.PlayerDef }
		local free = {}
		for _, def in list or {} do
			if not used[def.baseId] then
				table.insert(free, def)
			end
		end
		return free
	end
	-- Joueurs signature de l'équipe (Config/Teams.signature) : alignés d'office à une place de leur poste.
	local signatureDefs: { PlayerCatalog.PlayerDef } = {}
	for _, playerId in signature or {} do
		local def = PlayerCatalog.get(playerId)
		if def then
			table.insert(signatureDefs, def)
		end
	end
	for _, slot in formation.slots do
		local def: PlayerCatalog.PlayerDef? = nil
		for _, candidate in signatureDefs do
			if candidate.role == slot.role and not used[candidate.baseId] then
				def = candidate
				break
			end
		end
		if not def then
			local styled = freeOf(byRoleStyled[slot.role])
			local candidates = if #styled > 0 and rng:NextNumber() < 0.75
				then styled
				else freeOf(byRole[slot.role])
			if #candidates == 0 then
				candidates = freeOf(PlayerCatalog.LIST)
			end
			if #candidates == 0 then
				candidates = PlayerCatalog.LIST -- catalogue plus petit qu'une équipe : doublon inévitable
			end
			def = candidates[rng:NextInteger(1, #candidates)]
		end
		assert(def, "awayTeam : aucun joueur disponible")
		used[def.baseId] = true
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
			uid = m.uid,
			playerId = m.playerId,
			name = m.name,
			role = m.role,
			style = m.style,
			level = m.level,
			fp = m.fp,
			maxFp = m.maxFp,
			mp = m.mp,
			maxMp = m.maxMp,
			tp = m.tp,
			maxTp = m.maxTp,
			x = m.slotX,
			y = m.slotY,
			speed = m.stats.speed, -- vitesse de course en 3D (un légendaire rapide se voit sur le terrain)
		})
	end
	return { name = team.name, players = list }
end

-- ─── Fin de match et récompenses ───────────────────────────────────────────

local function finish(session: Session)
	local player = session.player
	local data = PlayerData.get(player)
	-- Coach parti en plein match : pas de fin ni de récompense. Fin forcée par l'admin : fin normale (sinon le
	-- client restait sur un écran noir, vu le 2026-12-03).
	if not data or (session.aborted and not session.forced) then
		return
	end
	local outcome: QuickMatch.Outcome = if session.score.home > session.score.away
		then "win"
		elseif session.score.home == session.score.away then "draw"
		else "loss"
	local reward: { prestige: number, notoriety: number, xp: number } = QuickMatch.REWARDS[outcome] :: any
	local coach = Coach.compute(data.schoolId, data.surnameId)
	local training = session.mode == "training"
	local prestigeFactor = if training then QuickMatch.TRAINING.prestigeFactor else 1
	local notorietyFactor = if training then QuickMatch.TRAINING.notorietyFactor else 1
	-- Histoire : récompenses majorées ; première victoire contre l'équipe = bonus et équipe marquée battue.
	local storyCleared = false
	local routeCleared = false
	local routeGrade: string? = nil
	if session.routeId and session.routeNode then
		local route = Routes.get(session.routeId)
		local item = if route then Routes.find(route, session.routeNode) else nil
		local level = if item then item.level or 1 else 1
		-- Victoire : récompense de la route (niveau du nœud) ; nul ou défaite : celle du match rapide.
		if outcome == "win" then
			local diff = session.score.home - session.score.away
			routeCleared = RouteService.recordWin(player, session.routeId, session.routeNode, diff)
			routeGrade = Routes.grade(diff)
			local prestige, notoriety = Routes.winReward(level, routeCleared)
			reward = { prestige = prestige, notoriety = notoriety, xp = reward.xp }
		end
	elseif session.storyTeam then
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
		if training
			then "TrainingMatch_"
			elseif session.routeId then "RouteMatch_"
			elseif session.storyTeam then "StoryMatch_"
			else "QuickMatch_"
	) .. outcome
	Analytics.currencyEarned(player, "Prestige", prestige, data.prestige, sku)
	Analytics.currencyEarned(player, "Notoriety", notoriety, data.notoriety, sku)
	-- Quêtes du jour (Config/Live) : « joue N matchs » / « gagne N matchs » (hors entraînement).
	if not training then
		LiveService.addProgress(player, "play", 1)
		if outcome == "win" then
			LiveService.addProgress(player, "win", 1)
			if session.routeId then
				LiveService.addProgress(player, "route", 1)
			end
		end
	end
	-- Quêtes d'histoire et de la semaine (après l'XP : le niveau d'équipe a pu monter).
	QuestService.onMatch(player, {
		outcome = outcome,
		training = training,
		story = if session.routeId then nil else session.storyTeam,
		routeId = session.routeId,
		routeNode = session.routeNode,
		grade = routeGrade,
		fieldLocation = session.fieldLocation,
	})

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
		routeId = session.routeId,
		routeNode = session.routeNode,
		routeCleared = routeCleared, -- première victoire sur ce nœud de route
		routeGrade = routeGrade,
	})
	CoachService.push(player)
end

local function homeKitOf(session: Session): string
	local data = PlayerData.get(session.player)
	local kit = if data then Kits.get(data.kit) else nil
	return if kit then kit.id else Kits.DEFAULT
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

-- Techniques connues du joueur, au format du moteur (coût en PT = mpCost de la technique).
local function techniqueInfos(m: Member): { [string]: Interaction.TechInfo }
	local infos: { [string]: Interaction.TechInfo } = {}
	for kind, technique in m.techniques do
		infos[kind] =
			{ id = technique.id, power = technique.power, cost = technique.mpCost, style = technique.style }
	end
	return infos
end

-- Équipe de possession depuis l'équipe du match (places de la formation, stats, niveau, style).
local function possessionTeam(team: Team, side: Side): Possession.Team
	local players = {}
	for index, m in team.members do
		local x = m.slotX or 50
		local y = m.slotY or 50
		players[index] = {
			id = m.uid or ("%s_%d"):format(side, index),
			name = m.name,
			stats = m.stats,
			level = m.level,
			style = m.style,
			fp = m.fp,
			maxFp = m.maxFp,
			tp = m.tp,
			maxTp = m.maxTp,
			x = x,
			y = y,
			homeX = x,
			homeY = y,
			isKeeper = index == 1,
			role = m.role,
			techniques = techniqueInfos(m),
		}
	end
	return { side = side, players = players }
end

-- Bulle d'aide de Lina au 1er duel du match du tutoriel : une seule fois par joueur (PlayerData.tutorialFlags.duelHint).
local function takeDuelHint(session: Session): boolean
	if session.hintChecked then
		return false
	end
	session.hintChecked = true
	local data = PlayerData.get(session.player)
	if not data or data.tutorialFlags.duelHint then
		return false
	end
	local step = Tutorial.get(data.tutorialStep + 1)
	if step == nil or step.id ~= "match" then
		return false
	end
	data.tutorialFlags.duelHint = true
	return true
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
		attackerSide = decision.attackerSide,
		attackOptions = decision.attackOptions,
		defenseOptions = decision.defenseOptions,
		attacker = decision.attacker,
		defender = decision.defender,
		deadline = MatchSim.DECISION_SECONDS,
		duelHint = takeDuelHint(session),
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
-- La simulation est cadencée sur les séquences client (MATCH-004) : coup d'envoi, but, mi-temps.
-- But : séquence (6 s) + fondu et remise en place (≈ 1,1 s) + marge avant la reprise (créateur : « reprises trop rapides »).
local SEQUENCE_PACE = { kickoff = 8.0, goal = 9.0, halftime = 4.4 }
local READY_TIMEOUT = 90 -- s : entrée (≈ 17 s) + mise en place + 30 s d'auto-PRÊT, avec marge
-- Séquences chorégraphiées (Config/MatchPlays, créateur 2026-12-05) : matchs 11v11 ; le 4v4 garde le moteur de
-- possession tant que ses séquences (3 joueurs de champ) ne sont pas écrites.
-- Créateur, 2026-12-08 : « un match doit durer 5 minutes ». TEMPO 0,5 : ≈ 16 s réelles par interaction → 9 par
-- mi-temps ≈ 2 min 40 de jeu (mesuré 2026-12-08 : match complet 5 min 38 du coup d'envoi au sifflet, halftime
-- compris ; plage voulue 5 à 7 min) ; HALF_SECONDS borne la mi-temps : on ne lance plus de séquence passé ce délai
-- (la séquence en cours se termine).
local HALF_INTERACTIONS = 8 -- interactions par mi-temps (la mi-temps tombe à la fin de la séquence en cours)
local HALF_SECONDS = 150 -- s : on ne lance plus de séquence au-delà
local RESOLVE_PACE = { duel = 2.5, shot = 3.2 }
local PLAY_SYNC_TIMEOUT = 8 -- s : attente max de la vue 3D avant une interaction de séquence

local function usePlays(session: Session): boolean
	return session.format == "full"
end

-- Mi-temps commune aux deux moteurs : séquence (4 s), panneau du coach (20 s max), formation éventuellement changée.
local function playHalftime(session: Session, score: { home: number, away: number }): Possession.Team?
	local data = PlayerData.get(session.player)
	session.halftimeOpen = true
	session.halftimeDone = false
	send(session, {
		type = "halftime",
		score = table.clone(score),
		formationId = if data then data.formations.full else nil,
		coach = true,
	})
	local halftimeStart = os.clock()
	local minEnd = halftimeStart + SEQUENCE_PACE.halftime
	local deadline = halftimeStart + 20
	while not session.aborted and os.clock() < deadline do
		if session.halftimeDone and os.clock() >= minEnd then
			break
		end
		task.wait(0.1)
	end
	session.halftimeOpen = false
	session.halftimeDone = false
	send(session, { type = "halftime_end", score = table.clone(score) })
	local rebuiltData = PlayerData.get(session.player)
	local rebuilt = if rebuiltData then homeTeam(rebuiltData, session.format) else nil
	if rebuilt then
		session.home = rebuilt
	end
	send(session, { type = "formation", home = publicTeam(session.home) })
	return possessionTeam(session.home, "home")
end

-- Match joué par séquences : chaque séquence est envoyée à la vue 3D (« play »), le serveur attend chaque interaction
-- de la chorégraphie, la résout sans hasard ; gagnée → la séquence reprend (« play_resume ») ; perdue ou but → la
-- séquence prévue pour l'issue, côté du camp qui a le ballon.
local function playMatch(session: Session): { home: number, away: number }
	local engine = PlayEngine.new(
		possessionTeam(session.home, "home"),
		possessionTeam(session.away, "away"),
		Random.new()
	)
	-- Test Studio (Code) : Workspace.DevForceDuels = duels gagnés / tirs ratés ; Workspace.DevPlayQueue = ids de
	-- séquences séparés par des virgules, joués dans l'ordre à la place du tirage (une séquence retirée à chaque fois).
	local studio = RunService:IsStudio()
	engine.devDuels = studio and workspace:GetAttribute("DevForceDuels") == true or nil
	local queued = if studio then workspace:GetAttribute("DevPlayQueue") else nil
	local halfLimit = if type(queued) == "string" and queued ~= "" then 40 else HALF_INTERACTIONS
	local function devNextPlay(): MatchPlays.Play?
		local queue = if studio then workspace:GetAttribute("DevPlayQueue") else nil
		if type(queue) ~= "string" or queue == "" then
			return nil
		end
		local first, rest = string.match(queue, "^%s*([^,]+)%s*,?(.*)$")
		workspace:SetAttribute("DevPlayQueue", rest or "")
		return if first then MatchPlays.BY_ID[first] else nil
	end
	local function decide(decision: Possession.Decision): (MatchSim.OptionId, MatchSim.OptionId)
		return decideV2(session, decision)
	end
	local function emit(event: { [string]: any })
		send(session, event)
	end
	local side: Possession.Side, situation = "home", "kickoff"
	for half = 1, 2 do
		local interactions = 0
		local halfStart = os.clock()
		while not session.aborted and interactions < halfLimit and os.clock() - halfStart < HALF_SECONDS do
			local play = devNextPlay()
				or PlayEngine.choose(engine, situation, side)
				or PlayEngine.choose(engine, "kickoff", side)
			if not play then
				return engine.score
			end
			local cast = PlayEngine.cast(engine, side, play)
			session.playId, session.playReached = play.id, 0
			send(session, { type = "play", id = play.id, side = side, att = cast.att, def = cast.def })
			local elapsed = 0
			for index, step in play.steps do
				-- Au moins la durée écrite, puis on attend que la vue 3D soit arrivée à l'interaction (ses joueurs à
				-- leur place) : sinon le client, figé pendant chaque duel, prenait du retard et le tir partait du rond
				-- central. Plafond si le client ne répond pas.
				task.wait(math.max(0, (step.t - elapsed) / MatchPlays.TEMPO))
				local deadline = os.clock() + PLAY_SYNC_TIMEOUT
				while not session.aborted and (session.playReached or 0) < index and os.clock() < deadline do
					task.wait(0.05)
				end
				elapsed = step.t
				if session.aborted then
					break
				end
				local outcome = PlayEngine.step(engine, side, play, cast, index, decide, emit)
				interactions += 1
				if not outcome.shot then
					send(session, { type = "tick" }) -- horloge du match (minute affichée)
				end
				if outcome.won and not outcome.goal then
					-- Gagnée : la séquence reprend tout de suite (la vue 3D joue la résolution pendant que le terrain
					-- continue au ralenti) ; l'étape suivante attend de toute façon que la vue soit arrivée.
					send(session, { type = "play_resume", id = play.id, step = index })
					continue
				end
				task.wait(if outcome.shot then RESOLVE_PACE.shot else RESOLVE_PACE.duel)
				if outcome.goal then
					task.wait(SEQUENCE_PACE.goal)
				end
				side, situation = outcome.side, outcome.situation
				break
			end
		end
		if half == 1 and not session.aborted then
			local rebuilt = playHalftime(session, engine.score)
			if rebuilt then
				engine.home = rebuilt
			end
			side, situation = "away", "kickoff"
		end
	end
	return engine.score
end

-- 4v4 : « premier à N buts » (Config/MatchFormats.goalTarget), sans chrono ni mi-temps (créateur, 2026-12-03).
local QUICK_STEP_CAP = 600 -- garde-fou : au-delà, le match s'arrête sur le score courant
local function goalTargetOf(session: Session): number?
	local format = MatchFormats.get(session.format)
	return if format then format.goalTarget else nil
end

-- Données des calques d'entrée (VS, compositions) : niveau d'équipe, écusson, coach, remplaçants (client/UI/MatchIntro).
local INTRO_BENCH = 5 -- remplaçants montrés (colonne de la maquette)

local function introOf(session: Session): { [string]: any }
	local data = PlayerData.get(session.player)
	local homeCrest = if data and data.crestId then Crests.get(data.crestId) else nil
	local storyTeam = if session.storyTeam then Teams.get(session.storyTeam) else nil
	local bench = {}
	if data then
		local lineup = (data.lineups :: any)[session.format]
		local inLineup: { [string]: boolean } = {}
		if type(lineup) == "table" then
			for _, uid in lineup do
				if type(uid) == "string" then
					inLineup[uid] = true
				end
			end
		end
		local spare = {}
		for _, owned in data.roster do
			if not inLineup[owned.uid] and PlayerCatalog.get(owned.playerId) then
				table.insert(spare, owned)
			end
		end
		table.sort(spare, function(a, b)
			if a.level ~= b.level then
				return a.level > b.level
			end
			return a.uid < b.uid
		end)
		for index = 1, math.min(INTRO_BENCH, #spare) do
			local def = PlayerCatalog.get(spare[index].playerId) :: PlayerCatalog.PlayerDef
			table.insert(
				bench,
				{ playerId = def.id, name = def.displayName, role = def.role, style = def.style }
			)
		end
	end
	return {
		venue = session.venue,
		homeLevel = averageLevel(session.home),
		awayLevel = averageLevel(session.away),
		homeCrestId = if homeCrest then homeCrest.id else nil,
		awayCrestKey = if storyTeam then storyTeam.crest else nil,
		homeCoach = session.player.DisplayName,
		awayCoach = session.awayCoach, -- nil = coach PNJ sans nom (le client affiche « Coach PNJ »)
		bench = bench,
	}
end

local function runV2(session: Session)
	local halfSteps = session.actions * 5 -- pas plus courts (CARRIER_STEP 8) : plus de pas pour garder des occasions
	local plays = usePlays(session)
	send(session, {
		type = "start",
		home = publicTeam(session.home),
		away = publicTeam(session.away),
		actions = if plays then HALF_INTERACTIONS * 2 else halfSteps * 2,
		goalTarget = if plays then nil else goalTargetOf(session), -- 4v4 : premier à 3 buts, sans chrono
		plays = plays, -- vue 3D pilotée par les séquences (« play ») au lieu de l'IA libre
		tutorial = session.tutorial,
		story = session.storyTeam,
		matchV2 = true,
		match3D = true,
		-- Maillots (Config/Kits) : celui du coach, et celui de l'équipe adverse (histoire) ou générique.
		homeKit = homeKitOf(session),
		awayKit = if session.storyTeam then Kits.TEAM_KIT[session.storyTeam] or "opponent" else "opponent",
		stadium = session.venue,
		format = session.format,
		awayColors = session.awayColors,
		-- Entrée des joueurs (Config/MatchEntrance) : tunnel, alignement, mise en place, écran PRÊT.
		entrance = true,
		intro = introOf(session), -- calques VS et compositions (client/UI/MatchIntro)
	})
	-- Coup d'envoi SEULEMENT quand tous les joueurs sont à leur poste ET que PRÊT est validé (créateur) :
	-- le client envoie MatchReady (auto après 30 s en place) ; plafond serveur si le client ne répond jamais.
	local readyDeadline = os.clock() + READY_TIMEOUT
	while not session.ready and not session.aborted and os.clock() < readyDeadline do
		task.wait(0.1)
	end
	if session.aborted then
		-- Abandon avant le coup d'envoi (forceEnd, coach parti) : libère la session et le terrain gardé chargé.
		if sessions[session.player] == session then
			sessions[session.player] = nil
		end
		-- Fin de secours au client (sinon son écran de match reste ouvert sur l'écran PRÊT).
		send(session, {
			type = "end",
			outcome = "draw",
			score = table.clone(session.score),
			rewards = { prestige = 0, notoriety = 0, xp = 0, levelUps = {}, firstWin = false },
			aborted = true,
		})
		releaseVenueStream(session.player)
		return
	end
	send(session, { type = "kickoff" })
	-- Le client lance la séquence KICKOFF 0,8 s après « kickoff » et la joue 5 s : on attend avant le premier pas.
	task.wait(SEQUENCE_PACE.kickoff)
	if plays then
		session.score = playMatch(session)
		finish(session)
		sessions[session.player] = nil
		-- terrain gardé chargé sous l’écran de fin : libéré au RETOUR (MatchReturn), au match suivant ou au départ
		return
	end
	local home = possessionTeam(session.home, "home")
	local away = possessionTeam(session.away, "away")
	local possessionRng = Random.new()
	local state = Possession.new(home, away, "home", possessionRng)
	local goalThisStep = false
	local goalPaced = false
	local shotThisStep = false
	local function decide(decision: Possession.Decision): (MatchSim.OptionId, MatchSim.OptionId)
		-- Un même pas peut marquer puis enchaîner un nouveau duel : on laisse d'abord la séquence de but finir,
		-- sinon le duel démarrait pendant la célébration (joueurs dans les cages, caméra du but bloquée).
		if goalThisStep and not goalPaced then
			goalPaced = true
			task.wait(SEQUENCE_PACE.goal)
		end
		return decideV2(session, decision)
	end
	local function emit(event: { [string]: any })
		if event.type == "goal" then
			goalThisStep = true
		elseif event.type == "shot" then
			shotThisStep = true
		end
		send(session, event)
	end
	local goalTarget = goalTargetOf(session)
	local halves = if goalTarget then 1 else 2
	local stepsPerHalf = if goalTarget then QUICK_STEP_CAP else halfSteps
	for half = 1, halves do
		for _ = 1, stepsPerHalf do
			if goalTarget and math.max(state.score.home, state.score.away) >= goalTarget then
				break
			end
			if session.aborted then
				break
			end
			goalThisStep = false
			goalPaced = false
			shotThisStep = false
			Possession.step(state, decide, emit)
			-- Cadence la vue 3D : approche au ralenti, résolution, puis pas suivant. Un tir se joue en plans
			-- (frappe, vol, réaction ≈ 2,3 s côté client) : on lui laisse le temps avant le duel suivant.
			task.wait(if shotThisStep and not goalThisStep then 3.2 else 2.5) -- pas de 2,5 s : jeu plus lent (créateur)
			if goalThisStep and not goalPaced then
				-- Laisse la séquence GOAL (6 s) finir avant de relancer la possession.
				task.wait(SEQUENCE_PACE.goal)
			end
		end
		if half == 1 and halves == 2 and not session.aborted then
			local data = PlayerData.get(session.player)
			session.halftimeOpen = true
			session.halftimeDone = false
			send(session, {
				type = "halftime",
				score = table.clone(state.score),
				formationId = if data then data.formations.full else nil,
				coach = true,
			})
			-- Laisse la séquence de mi-temps se jouer (4 s), puis attend le panneau du coach (20 s max).
			local halftimeStart = os.clock()
			local minEnd = halftimeStart + SEQUENCE_PACE.halftime
			local deadline = halftimeStart + 20
			while not session.aborted and os.clock() < deadline do
				if session.halftimeDone and os.clock() >= minEnd then
					break
				end
				task.wait(0.1)
			end
			session.halftimeOpen = false
			session.halftimeDone = false
			send(session, { type = "halftime_end", score = table.clone(state.score) })
			-- La formation a pu être changée via SetFormation (validé par SquadService) pendant la pause.
			local rebuiltData = PlayerData.get(session.player)
			local rebuilt = if rebuiltData then homeTeam(rebuiltData, session.format) else nil
			if rebuilt then
				session.home = rebuilt
			end
			home = possessionTeam(session.home, "home")
			send(session, { type = "formation", home = publicTeam(session.home) })
			local nextState = Possession.new(home, away, "away", possessionRng)
			nextState.score = table.clone(state.score)
			state = nextState
		end
	end
	session.score = table.clone(state.score)
	finish(session)
	sessions[session.player] = nil
	-- terrain gardé chargé sous l’écran de fin : libéré au RETOUR (MatchReturn), au match suivant ou au départ
end

local function isTutorialMatch(data: PlayerData.Data): boolean
	local step = Tutorial.get(data.tutorialStep + 1)
	return step ~= nil and step.id == "match"
end

-- Le coach est-il en plein match ? (HubService / NavigationService refusent les déplacements pendant un match.)
function MatchService.inMatch(player: Player): boolean
	return sessions[player] ~= nil
end

-- ADMIN-001 : fin forcée du match en cours (le résultat est traité normalement).
function MatchService.forceEnd(player: Player): boolean
	local session = sessions[player]
	if not session then
		return false
	end
	session.forced = true
	session.aborted = true
	return true
end

function MatchService.start()
	-- requestedMode : "official" (match rapide 4v4), "training", ou "story" + teamId (match d'histoire 11v11).
	Remotes.StartMatch.OnServerInvoke = function(player: Player, requestedMode: unknown, teamId: unknown)
		if not RateLimit.allowed(player, "StartMatch", 0.5) then
			return { ok = false, error = "cooldown" }
		end
		if type(teamId) == "string" and #teamId > 64 then
			return { ok = false, error = "invalid" }
		end
		local mode: QuickMatch.Mode = if requestedMode == "training"
			then "training"
			elseif requestedMode == "story" or requestedMode == "route" then "story"
			else "official"
		if sessions[player] then
			return { ok = false, error = "in_match" }
		end
		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		-- ADMIN-001 : équipe forcée et conditions contournées pour la session admin uniquement.
		local adminBypass = player:GetAttribute("AdminBypass") == true
		local forcedTeamId = player:GetAttribute("AdminForceTeam")
		-- Match d'histoire : équipe de l'arc qui existe et dont c'est le tour (les précédentes battues).
		-- Match de route : « <route>:<nœud> », nœud ouvert (ou déjà gagné) et coach près d'un PNJ des routes.
		local routeId, routeNode, routeItem = nil, nil, nil
		if requestedMode == "route" then
			local parsed = if type(teamId) == "string" then string.split(teamId, ":") else {}
			routeId, routeNode = parsed[1], parsed[2]
			routeItem = if routeId and routeNode
				then RouteService.playable(player, routeId, routeNode)
				else nil
			if not routeItem then
				return { ok = false, error = "route_locked" }
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if
				not adminBypass
				and not (
					root
					and root:IsA("BasePart")
					and Routes.nearKeeper(player:GetAttribute("Location"), root.Position, routeId)
				)
			then
				return { ok = false, error = "not_at_station" }
			end
		end
		local storyTeam = if routeItem
			then Teams.get(routeItem.team or "")
			elseif adminBypass and type(forcedTeamId) == "string" then Teams.get(forcedTeamId)
			elseif mode == "story" and type(teamId) == "string" then Teams.get(teamId)
			else nil
		if
			not adminBypass
			and not routeItem
			and mode == "story"
			and (not storyTeam or not StoryMatch.canPlay(storyTeam, data.storyBeaten))
		then
			return { ok = false, error = "story_locked" }
		end
		-- Finale régionale : la 1re branche de la Route des Tilleuls (victoire sur college:b1m4) doit être terminée.
		if
			not adminBypass
			and not routeItem
			and mode == "story"
			and storyTeam
			and storyTeam.id == "academie_elite"
		then
			local college = data.routes.college
			if not (college and college.won.b1m4) then
				return { ok = false, error = "route_required", route = "college", node = "b1m4" }
			end
		end
		-- FIELD-001 : défi d'un capitaine sur un terrain (4v4 sur place). Le serveur revalide le lieu et la distance.
		local fieldOpponent = if requestedMode == "field" then FieldOpponents.get(teamId) else nil
		-- (Match de route : lieu déjà revalidé plus haut, près du PNJ des routes.)
		if requestedMode == "field" then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if
				not fieldOpponent
				or player:GetAttribute("Location") ~= fieldOpponent.location
				or not (root and root:IsA("BasePart"))
				or (root.Position - fieldOpponent.position).Magnitude > FieldOpponents.RANGE + 6
			then
				return { ok = false, error = "not_at_station" }
			end
		elseif not routeItem then
			-- Le serveur revalide toujours la présence à la station (Match amical ou Entraînement).
			local station = if mode == "training" then "training" else "match"
			if not adminBypass and not StationCheck.at(player, station, STATION_MARGIN) then
				return { ok = false, error = "not_at_station" }
			end
		end
		-- Match rapide / entraînement en 4v4 ; histoire en 11v11 (composition « full », 11 titulaires requis).
		local matchFormat = if mode == "story" then StoryMatch.FORMAT else "quick"
		local home = homeTeam(data, matchFormat)
		if not home then
			return { ok = false, error = "lineup_incomplete" }
		end
		-- Le match du tutoriel est toujours un vrai match (station « Match »).
		local tutorial = mode == "official" and fieldOpponent == nil and isTutorialMatch(data)
		local level = averageLevel(home)
		-- Histoire : niveau d'équipe (moyenne des 11 titulaires) au moins égal au minimum de l'équipe adverse.
		if not adminBypass and storyTeam and not routeItem and not StoryMatch.levelOk(storyTeam, level) then
			return { ok = false, error = "team_level_low", required = storyTeam.levelMin, current = level }
		end
		local away = if fieldOpponent
			then awayTeam(
				fieldOpponent.team,
				fieldOpponent.level,
				fieldOpponent.strength,
				matchFormat,
				nil,
				rarityForLevel(fieldOpponent.level)
			)
			elseif routeItem and storyTeam then awayTeam(
				routeItem.name or storyTeam.displayName,
				math.max(routeItem.level or 1, 1),
				Routes.strength(routeItem),
				matchFormat,
				storyTeam.styles,
				rarityForLevel(routeItem.level or 1),
				storyTeam.signature
			)
			elseif storyTeam then awayTeam(
				storyTeam.displayName,
				math.max(storyTeam.level, 1),
				StoryMatch.strength(storyTeam),
				matchFormat,
				storyTeam.styles,
				storyTeam.rarity,
				storyTeam.signature
			)
			elseif tutorial then awayTeam(
				QuickMatch.TUTORIAL_OPPONENT,
				level,
				QuickMatch.TUTORIAL_STRENGTH,
				matchFormat,
				nil,
				rarityForLevel(level)
			)
			elseif mode == "training" then awayTeam(
				QuickMatch.TRAINING.opponent,
				level,
				QuickMatch.TRAINING.strength,
				matchFormat,
				nil,
				rarityForLevel(level)
			)
			else awayTeam(
				QuickMatch.OPPONENTS[rng:NextInteger(1, #QuickMatch.OPPONENTS)],
				level,
				rng:NextNumber(QuickMatch.STRENGTH_MIN, QuickMatch.STRENGTH_MAX),
				matchFormat,
				nil,
				rarityForLevel(level)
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
			aborted = false,
			actions = if storyTeam then StoryMatch.ACTIONS else QuickMatch.ACTIONS,
			storyTeam = if storyTeam then storyTeam.id else nil,
			routeId = if routeItem then routeId else nil,
			routeNode = if routeItem then routeNode else nil,
			v2Prompt = nil,
			v2Attack = nil,
			v2Defense = nil,
			halftimeOpen = false,
			halftimeDone = false,
			format = matchFormat,
			matchLocation = nil,
		}
		sessions[player] = session
		if fieldOpponent then
			session.fieldLocation = fieldOpponent.location
			session.awayCoach = fieldOpponent.captain
			session.awayColors =
				{ shirt = fieldOpponent.shirt:ToHex(), shorts = fieldOpponent.shorts:ToHex() }
		end

		-- Terrain du match : celui du lieu où se trouve le coach (Config/MatchVenues). Sans terrain (lobby, bureau),
		-- le match se joue au Stade National : le serveur y déplace le personnage et mémorise le lieu et le CFrame de
		-- départ ; MatchReturn les restaure au clic « RETOUR » de l'écran de fin.
		local currentLocation = player:GetAttribute("Location")
		-- Terrain imposé : route → terrain de la route ; histoire → stade de l'équipe (Config/Teams.venue).
		local route = if routeItem and routeId then Routes.get(routeId) else nil
		local forcedId = if route
			then route.venue
			elseif storyTeam and mode == "story" then storyTeam.venue
			else nil
		local forced = if forcedId then MatchVenues.LIST[forcedId] else nil
		-- Défi d'un capitaine de terrain (4v4) : il se joue sur le terrain 4v4 du lieu, pas sur la grande pelouse.
		local court = if fieldOpponent then MatchVenues.courtForLocation(fieldOpponent.location) else nil
		local here = court or MatchVenues.forLocation(currentLocation)
		local venue = if forced and forced ~= here then nil else here
		local target = forced or here or MatchVenues.LIST.NationalStadium
		session.venue = target.id
		local pinned, pinErr = pcall(pinVenueStream, player, target.root)
		if not pinned then
			warn("[MatchService] pinVenueStream a échoué :", pinErr)
		end
		local destination: CFrame? = nil
		if not venue then
			-- Route du Collège lancée depuis le Lobby : le coach part au bord de la pelouse des Tilleuls.
			local college = target.location == "College"
			destination = if target.spawn
				then CFrame.lookAt(target.spawn, target.center)
				elseif college then CFrame.lookAt(
					target.center + Vector3.new(0, 5, target.halfWidth + 30),
					target.center + Vector3.new(0, 5, 0)
				)
				else StadiumMap.spawnCFrame()
			if destination then
				local matchLocation = if college then "College" else "Stadium"
				local character = player.Character
				returns[player] = {
					location = if type(currentLocation) == "string" then currentLocation else nil,
					cframe = if character then character:GetPivot() else nil,
				}
				player:SetAttribute("Location", matchLocation)
				session.matchLocation = matchLocation
			end
		end

		-- Une erreur dans runV2 ne doit jamais laisser la session coincée en « in_match » : fin de secours au client,
		-- session libérée et terrain relâché.
		task.spawn(function()
			local ok, err = pcall(runV2, session)
			if not ok then
				warn("[MatchService] runV2 a échoué :", err)
				send(session, {
					type = "end",
					outcome = "draw",
					score = table.clone(session.score),
					rewards = { prestige = 0, notoriety = 0, xp = 0, levelUps = {}, firstWin = false },
					aborted = true,
				})
				if sessions[player] == session then
					sessions[player] = nil
				end
				releaseVenueStream(player)
			end
		end)
		return {
			ok = true,
			matchId = session.id,
			location = session.matchLocation,
			destination = destination,
		}
	end

	-- Retour au lieu de départ, appelé par le client quand il ferme l'écran de fin.
	Remotes.MatchReturn.OnServerInvoke = function(player: Player)
		if sessions[player] then
			return { ok = false, error = "in_match" }
		end
		releaseVenueStream(player)
		local saved = returns[player]
		if not saved or type(saved.location) ~= "string" then
			return { ok = false, error = "none" }
		end
		returns[player] = nil
		local location = saved.location :: string
		player:SetAttribute("Location", location)
		-- Le client se replace au CFrame mémorisé (bureau compris) ; il gère aussi la désassise.
		return { ok = true, location = location, destination = saved.cframe }
	end

	-- Panneau du coach : le client signale qu'il a terminé (ou passe), le serveur reprend la seconde mi-temps.
	Remotes.MatchCoachDone.OnServerEvent:Connect(function(player: Player, matchId: unknown)
		local session = sessions[player]
		if session and matchId == session.id and session.halftimeOpen then
			session.halftimeDone = true
		end
	end)

	-- Entrée des joueurs : le coach a validé PRÊT (ou l'auto-PRÊT client a expiré).
	-- Séquences : la vue 3D signale qu'elle est arrivée à l'interaction `step` de la séquence en cours (rythme seulement).
	Remotes.MatchPlayAt.OnServerEvent:Connect(
		function(player: Player, matchId: unknown, playId: unknown, step: unknown)
			local session = sessions[player]
			if session and matchId == session.id and playId == session.playId and type(step) == "number" then
				if step ~= step or step < 0 or step >= 1000 then
					return -- NaN, infini ou hors plage (math.huge >= 1000)
				end
				session.playReached = math.max(session.playReached or 0, math.floor(step))
			end
		end
	)

	Remotes.MatchReady.OnServerEvent:Connect(function(player: Player, matchId: unknown)
		local session = sessions[player]
		if session and matchId == session.id then
			session.ready = true
		end
	end)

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
		returns[player] = nil
		releaseVenueStream(player) -- pas de fuite de la table streamedVenue
	end)
end

return MatchService
