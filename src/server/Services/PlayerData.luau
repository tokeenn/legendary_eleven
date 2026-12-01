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

export type Data = {
	version: number,
	roster: { OwnedPlayer },
	recruitPity: number, -- ancien compteur (dossier unique) ; remplacé par packPity
	-- Garanties par pack (Config/RecruitPacks) : recrutements consécutifs sans la rareté garantie.
	packPity: { [string]: number },
	-- Achats Robux déjà accordés (PurchaseId → true) : un reçu n'est jamais accordé deux fois.
	receipts: { [string]: boolean },
	-- Objets d'XP possédés (Config/XpItems : id → quantité).
	inventory: { [string]: number },
	-- Jour (os.time() // 86400, UTC) de la dernière « première victoire du jour » (XP ×2).
	firstWinDay: number,
	-- Titres (DEV-004) : Insignes (gagnées en jouant), titres possédés (id → niveau 1 à 5), garantie.
	insignes: number,
	titles: { [string]: number },
	titlePity: number,
	starterGranted: boolean,
	starterSeen: boolean, -- pack de démarrage proposé une fois après le tutoriel (SHOP-001)
	-- LIVE-001 : connexion 7 jours, quêtes du jour, codes utilisés, bonus de groupe.
	loginStreak: number, -- jour du calendrier (1 à 7)
	lastDailyDay: number, -- jour UTC du dernier claim quotidien
	quests: { day: number, progress: { [string]: number }, claimed: { [string]: boolean } },
	usedCodes: { [string]: boolean },
	groupRewardClaimed: boolean,
	firstName: string?, -- choisi à la création, définitif (nil = création pas encore faite)
	clubName: string?, -- nom du club choisi à l'onboarding (ONBOARD-001, nil = pas encore)
	crestId: string?, -- écusson du club (Config/Crests, nil = pas encore)
	storyBeaten: { [string]: boolean }, -- équipes de l'histoire battues (id Config/Teams)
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
	tutorialStep: number, -- nombre d'étapes du tutoriel terminées (Config/Tutorial)
	introSeen: boolean, -- intro de première connexion déjà vue (ou passée)
}

-- Les tests en Studio écrivent dans une base séparée : ils ne touchent jamais aux vraies données.
local STORE_NAME = if RunService:IsStudio() then "PlayerProfiles_Studio" else "PlayerProfiles_v1"

local STARTING_SPINS = 10

local function defaultData(): Data
	return {
		version = 1,
		roster = {},
		recruitPity = 0,
		packPity = {},
		receipts = {},
		inventory = {},
		firstWinDay = 0,
		insignes = 0,
		titles = {},
		titlePity = 0,
		starterGranted = false,
		starterSeen = false,
		loginStreak = 0,
		lastDailyDay = 0,
		quests = { day = 0, progress = {}, claimed = {} },
		usedCodes = {},
		groupRewardClaimed = false,
		firstName = nil,
		clubName = nil,
		crestId = nil,
		storyBeaten = {},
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
		tutorialStep = 0,
		introSeen = false,
	}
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
	profiles[player] = profile
	loaded[player] = data
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, data)
	end
end

function PlayerData.get(player: Player): Data?
	return loaded[player]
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
