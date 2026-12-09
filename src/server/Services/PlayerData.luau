--!strict
-- Chargement / sauvegarde des données joueur, via ProfileStore (verrou de session).
-- Un profil n'est ouvert que sur un seul serveur à la fois : pas de perte ni de duplication
-- quand un joueur change vite de serveur. Sauvegarde automatique et à la fermeture gérées par ProfileStore.
--
-- Règles de ProfileStore sur les données : pas de tableaux à trous, pas de tables mixtes
-- (clés numériques + texte), pas d'Instance, de Color3/Vector3 ni de fonction.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileStore = require(script.Parent.Parent.Vendor.ProfileStore)
local MatchFormats =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("MatchFormats"))
local Features =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Features"))
local Formations =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Formations"))
local PlayerCatalog =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PlayerCatalog"))
local Tutorial =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Tutorial"))
local Rarities =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Rarities"))
local Quests = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Quests"))
local Squad = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Squad"))

export type IdentityKind = "school" | "surname"

export type OwnedPlayer = {
	uid: string,
	playerId: string, -- id dans PlayerCatalog
	level: number,
	xp: number,
	trained: { [string]: number }, -- points d'entraînement par stat
	techniqueUses: { [string]: number }, -- utilisations réussies (évolutions)
	recruitedAt: number,
	-- Titre équipé (Config/Titles) et son niveau, recopié depuis `titles` pour le calcul des stats.
	title: string?,
	titleLevel: number?,
}

-- TRAIN-001 : séance d'atelier en cours. `endsAt` = os.time() de fin : la séance continue hors ligne.
-- Le gain est calculé au départ (durée et XP réelles, bonus compris) ; aucun point de stat n'est appliqué
-- tant que le créateur n'a pas validé la partie `trained[stat]`.
export type TrainingSession = {
	uid: string,
	drillId: string, -- Config/TrainingDrills
	sessionId: string, -- Config/Training.SESSIONS
	endsAt: number,
	duration: number,
	xp: number,
	statPoints: number, -- DATA-002 : points de stat gagnés à la fin (0 tant que la collecte n'est pas livrée)
}

-- Quêtes d'histoire et de la semaine, cadeaux d'invocation, dialogues vus (QuestService, Config/Quests).
-- Progression par quête : `obj` = objectif courant (1 à #objectives), `n` = compteur de cet objectif.
-- Terminée (`done`) = tous les objectifs remplis ; réclamée (`claimed`) = récompense versée.
export type QuestLog = {
	active: { [string]: { obj: number, n: number } },
	done: { [string]: boolean },
	claimed: { [string]: boolean },
	tracked: string, -- quête suivie (une seule) ; "" = aucune
	week: number, -- semaine UTC courante (les quêtes de la semaine sont remises à zéro au changement)
	seen: { [string]: boolean }, -- PNJ déjà parlés (npcId), nouvelle route vue (« route:<id> »)
	gifts: { tutorial: boolean, level5: boolean }, -- invocations offertes déjà versées
}

export type Data = {
	version: number,
	roster: { OwnedPlayer },
	recruitPity: number, -- ancien compteur (dossier unique) ; remplacé par packPity
	-- Garanties par pack (Config/RecruitPacks) : recrutements consécutifs sans la rareté garantie.
	packPity: { [string]: number },
	-- Achats Robux déjà accordés (PurchaseId → true) : un reçu n'est jamais accordé deux fois.
	receipts: { [string]: boolean },
	-- Ordre des reçus (tableau dense, du plus ancien au plus récent) : sert à plafonner `receipts` (200 derniers).
	receiptOrder: { string },
	-- Objets d'XP possédés (Config/XpItems : id → quantité).
	inventory: { [string]: number },
	-- Jour (os.time() // 86400, UTC) de la dernière « première victoire du jour » (XP ×2).
	firstWinDay: number,
	-- Titres (DEV-004) : Insignes (gagnées en jouant), titres possédés (id → niveau 1 à 5), garantie.
	insignes: number,
	titles: { [string]: number },
	titlePity: number,
	starterGranted: boolean,
	starterBought: boolean, -- pack de démarrage acheté (offre unique)
	starterSeen: boolean, -- pack de démarrage proposé une fois après le tutoriel (SHOP-001)
	-- LIVE-001 : connexion 7 jours, quêtes du jour, codes utilisés, bonus de groupe.
	loginStreak: number, -- jour du calendrier (1 à 7)
	lastDailyDay: number, -- jour UTC du dernier claim quotidien
	quests: { day: number, progress: { [string]: number }, claimed: { [string]: boolean } },
	usedCodes: { [string]: boolean },
	groupRewardClaimed: boolean,
	questLog: QuestLog,
	firstName: string?, -- choisi à la création, définitif (nil = création pas encore faite)
	clubName: string?, -- nom du club choisi à l'onboarding (ONBOARD-001, nil = pas encore)
	crestId: string?, -- écusson du club (Config/Crests, nil = pas encore)
	storyBeaten: { [string]: boolean }, -- équipes de l'histoire battues (id Config/Teams)
	-- Routes de match 11v11 (Config/Routes) : par route, notes des matchs gagnés et coffres réclamés.
	routes: { [string]: { won: { [string]: string }, claimed: { [string]: boolean } } },
	schoolId: string?,
	surnameId: string?,
	spins: { school: number, surname: number },
	pity: { school: number, surname: number },
	pending: { school: string?, surname: string? }, -- résultat tiré en attente de décision
	notoriety: number,
	notorietyLifetime: number,
	prestige: number, -- monnaie de jeu : boutique, entraînements, objets
	-- Compositions par format (Config/MatchFormats) : uid par place, "" = vide.
	lineups: { quick: { string }, full: { string } },
	-- Formation choisie par format (Config/Formations, id validé par le serveur ; DATA-001).
	formations: { quick: string, full: string },
	kit: string, -- maillot porté (Config/Kits ; validé par le serveur)
	tutorialFlags: { duelHint: boolean }, -- drapeaux du tutoriel : bulle d'aide du 1er duel déjà montrée
	tutorialStep: number, -- nombre d'étapes du tutoriel terminées (Config/Tutorial)
	tutorialMigrated: boolean, -- déroulé du 2026-12-08 (étape go_lobby insérée) appliqué à tutorialStep
	introSeen: boolean, -- intro de première connexion déjà vue (ou passée)
	matchCamera: string, -- caméra de match choisie : "production" | "tactical" | "free" (MATCH-004)
	-- Ateliers d'entraînement des Tilleuls en cours (TRAIN-001), tableau dense.
	training: { TrainingSession },
	-- Meilleur score du mini-jeu de chaque atelier (id Config/TrainingDrills → score, validé par le serveur).
	drillBest: { [string]: number },
	-- Tutos des chapitres clés déjà montrés (id Config/ChapterTutos → true) : chacun ne s'affiche qu'une fois.
	chapterTutos: { [string]: boolean },
}

-- Les tests en Studio écrivent dans une base séparée : ils ne touchent jamais aux vraies données.
local STORE_NAME = if RunService:IsStudio() then "PlayerProfiles_Studio" else "PlayerProfiles_v1"

local STARTING_SPINS = 10

-- Index (1-based) de l'étape « go_lobby » dans Config/Tutorial.STEPS (migration des profils existants).
local TUTORIAL_GO_LOBBY_INDEX = 5

local function defaultData(): Data
	return {
		version = 1,
		roster = {},
		recruitPity = 0,
		packPity = {},
		receipts = {},
		receiptOrder = {},
		inventory = {},
		firstWinDay = 0,
		insignes = 0,
		titles = {},
		titlePity = 0,
		starterGranted = false,
		starterBought = false,
		starterSeen = false,
		loginStreak = 0,
		lastDailyDay = 0,
		quests = { day = 0, progress = {}, claimed = {} },
		usedCodes = {},
		groupRewardClaimed = false,
		questLog = {
			active = {},
			done = {},
			claimed = {},
			tracked = "",
			week = 0,
			seen = {},
			gifts = { tutorial = false, level5 = false },
		},
		firstName = if RunService:IsStudio() and Features.DEV_SKIP_ONBOARDING then "Test" else nil,
		clubName = if RunService:IsStudio() and Features.DEV_SKIP_ONBOARDING then "Les Étoiles" else nil,
		crestId = if RunService:IsStudio() and Features.DEV_SKIP_ONBOARDING then "eclair" else nil,
		storyBeaten = {},
		routes = {},
		schoolId = nil,
		surnameId = nil,
		spins = { school = STARTING_SPINS, surname = STARTING_SPINS },
		pity = { school = 0, surname = 0 },
		pending = {},
		-- Les packs se paient en Notoriété : 250 au départ = un premier dossier ×5 du tutoriel (à valider).
		notoriety = 250,
		notorietyLifetime = 0,
		prestige = 2500,
		lineups = {
			quick = table.create(MatchFormats.size(MatchFormats.BY_ID.quick), ""),
			full = table.create(MatchFormats.size(MatchFormats.BY_ID.full), ""),
		},
		formations = { quick = Formations.DEFAULT.quick, full = Formations.DEFAULT.full },
		kit = "club_home", -- Config/Kits.DEFAULT
		tutorialFlags = { duelHint = false },
		tutorialStep = 0,
		tutorialMigrated = false, -- passe à true au chargement (migration) : un profil neuf n'est jamais décalé
		introSeen = if RunService:IsStudio() and Features.DEV_SKIP_ONBOARDING then true else false,
		matchCamera = "production",
		training = {},
		drillBest = {},
		chapterTutos = {},
	}
end

-- Profil de test de Code (Studio uniquement, attribut Workspace.DevMatchProfile = true) : tuto passé, club « Les
-- Étoiles », jamais attaché au profil ProfileStore (aucune sauvegarde, le vrai profil reste intact).
-- Option Workspace.DevBestPlayers = true : TOUT le catalogue au niveau maximum de sa rareté, et les meilleurs
-- joueurs (puissance, Squad.overallOf) alignés poste par poste dans les deux formats (créateur, 2026-12-06 :
-- « ajoute l'option d'équiper les meilleurs joueurs (pui) pour ton équipe »). Sans l'option : 11 joueurs niveau 30.
local function devMatchData(): Data
	local data = defaultData()
	local best = workspace:GetAttribute("DevBestPlayers") == true
	local roster: { OwnedPlayer } = {}
	for index, def in ipairs(PlayerCatalog.LIST) do
		if not best and index > 11 then
			break
		end
		local info = Rarities.INFO[def.rarity]
		table.insert(roster, {
			uid = ("dev_match_%d"):format(index),
			playerId = def.id,
			level = if best and info then info.maxLevel else 30,
			xp = 0,
			trained = {},
			techniqueUses = {},
			recruitedAt = os.time(),
		})
	end
	data.roster = roster
	-- Composition : à chaque place, le plus puissant disponible de ce poste (sinon le plus puissant tout court).
	local power: { [string]: number } = {}
	for _, owned in roster do
		power[owned.uid] = Squad.overallOf(owned :: any)
	end
	local ordered = table.clone(roster)
	table.sort(ordered, function(a, b)
		return power[a.uid] > power[b.uid]
	end)
	for _, format in { "quick", "full" } do
		local formation = Formations.get(data.formations[format], format)
		local size = MatchFormats.size(MatchFormats.BY_ID[format])
		local slots = table.create(size, "")
		local used: { [string]: boolean } = {}
		local usedBase: { [string]: boolean } = {} -- jamais deux versions du même personnage
		local function pick(role: string?): string
			for _, owned in ordered do
				local def = PlayerCatalog.get(owned.playerId)
				if
					not used[owned.uid]
					and def
					and not usedBase[def.baseId]
					and (role == nil or def.role == role)
				then
					used[owned.uid] = true
					usedBase[def.baseId] = true
					return owned.uid
				end
			end
			return ""
		end
		for i = 1, size do
			local slot = formation and formation.slots[i]
			slots[i] = pick(slot and slot.role or nil)
		end
		for i = 1, size do
			if slots[i] == "" then
				slots[i] = pick(nil)
			end
		end
		data.lineups[format] = slots
	end
	data.tutorialStep = #Tutorial.STEPS
	data.firstName = "Code"
	data.clubName = "Les Étoiles"
	data.crestId = "eclair"
	data.introSeen = true
	-- Histoire : quêtes d'histoire rendues (routes jouables), sans toucher aux équipes battues ; attribut
	-- Workspace.DevQuestsFresh = true pour tester le parcours des quêtes depuis le début.
	if workspace:GetAttribute("DevQuestsFresh") ~= true then
		for _, quest in Quests.list("story") do
			data.questLog.done[quest.id] = true
			data.questLog.claimed[quest.id] = true
		end
		data.questLog.gifts = { tutorial = true, level5 = true }
	end
	return data
end

-- Gabarit : ProfileStore le copie pour un nouveau joueur et complète les anciens profils (Reconcile).
local store = ProfileStore.New(STORE_NAME, defaultData())

local PlayerData = {}

local profiles: { [Player]: any } = {}
local loaded: { [Player]: Data } = {}
local loadedCallbacks: { (Player, Data) -> () } = {}

local function keyFor(player: Player): string
	return "u_" .. player.UserId
end

-- Test en Studio : Features.DEV_FRESH_PROFILE (ou attribut « DevFreshProfile » sur Workspace) = partie vierge, jamais sauvegardée (DataStore
-- factice de ProfileStore) ; la progression habituelle n'est pas touchée. Sans effet hors Studio.
local function storeFor(): any
	local fresh = Features.DEV_FRESH_PROFILE or workspace:GetAttribute("DevFreshProfile") == true
	if RunService:IsStudio() and fresh then
		warn("[PlayerData] DevFreshProfile : partie vierge de test (non sauvegardée)")
		return store.Mock
	end
	return store
end

local function load(player: Player)
	local profile = storeFor():StartSessionAsync(keyFor(player), {
		-- Abandonne si le joueur part pendant l'attente du verrou.
		Cancel = function()
			return player.Parent ~= Players
		end,
	})

	if profile == nil then
		if player.Parent == Players then
			player:Kick("Impossible de charger tes données. Réessaie dans un instant.")
		end
		return
	end

	profile:AddUserId(player.UserId) -- RGPD : rattache le profil à l'utilisateur
	profile:Reconcile()

	-- La session peut se terminer sans que le joueur parte (ouverte sur un autre serveur).
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		loaded[player] = nil
		if player.Parent == Players then
			player:Kick("Ta partie a été ouverte sur un autre serveur.")
		end
	end)

	if player.Parent ~= Players then
		profile:EndSession() -- parti pendant le chargement
		return
	end

	-- ProfileStore n'est pas typé finement : on passe par `any` pour annoncer notre schéma.
	local data: Data = profile.Data :: any

	-- Migration du tutoriel : l'étape « go_lobby » (index 5) a été insérée avant « invocation ». Un joueur qui avait
	-- déjà terminé l'invocation (ancien index >= 5) est recalé d'un cran ; les autres gardent leur index.
	if not data.tutorialMigrated then
		if data.tutorialStep >= TUTORIAL_GO_LOBBY_INDEX then
			data.tutorialStep = math.min(data.tutorialStep + 1, #Tutorial.STEPS)
		end
		data.tutorialMigrated = true
	end

	-- Studio : profil de match de test en mémoire. Le profil réel reste attaché à ProfileStore (il continue de
	-- sauvegarder ses propres données, jamais celles du test) ; le profil dev n'est jamais sauvegardé.
	if RunService:IsStudio() and workspace:GetAttribute("DevMatchProfile") == true then
		local devData = devMatchData()
		profiles[player] = profile
		loaded[player] = devData
		for _, callback in loadedCallbacks do
			task.spawn(callback, player, devData)
		end
		return
	end

	profiles[player] = profile
	loaded[player] = data
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, data)
	end
end

function PlayerData.get(player: Player): Data?
	return loaded[player]
end

-- Test en Studio : injecte un profil de test en mémoire (ProfileStore.Mock peut rester suspendu au chargement).
-- Jamais appelé en jeu ; aucune sauvegarde (il n'y a pas de profil ProfileStore derrière).
function PlayerData.devSet(player: Player, data: Data?): Data
	local value = data or defaultData()
	value.tutorialMigrated = true
	loaded[player] = value
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, value)
	end
	return value
end

-- ADMIN-001 : réinitialise le profil (le profil ProfileStore réel est réécrit et sauvegardé).
function PlayerData.reset(player: Player): Data
	local value = defaultData()
	value.tutorialMigrated = true
	loaded[player] = value
	local profile = profiles[player]
	if profile then
		profile.Data = value
	end
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, value)
	end
	return value
end

-- ADMIN-001 : donne un joueur précis (id de Config/PlayerCatalog).
function PlayerData.grant(player: Player, playerId: string): OwnedPlayer?
	local data = loaded[player]
	local def = PlayerCatalog.get(playerId)
	if not data or not def then
		return nil
	end
	local owned: OwnedPlayer = {
		uid = "admin_" .. tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999)),
		playerId = def.id,
		level = 1,
		xp = 0,
		trained = {},
		techniqueUses = {},
		recruitedAt = os.time(),
	}
	table.insert(data.roster, owned)
	return owned
end

function PlayerData.onLoaded(callback: (Player, Data) -> ())
	table.insert(loadedCallbacks, callback)
	for player, data in loaded do
		task.spawn(callback, player, data)
	end
end

function PlayerData.start()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			profile:EndSession() -- sauvegarde finale + libère le verrou
		end
	end)
end

return PlayerData
