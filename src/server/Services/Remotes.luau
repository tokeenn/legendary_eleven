--!strict
-- Crée les remotes partagés avec le client dans ReplicatedStorage.Remotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Un seul dossier « Remotes » : s'il a été enregistré dans la place (Play sauvegardé), on le réutilise et on le
-- vide, sinon on le crée. Sans ça, le client peut s'attacher à l'ancien dossier et le serveur à un nouveau : les
-- RemoteFunctions n'ont alors plus de gestionnaire et les appels restent suspendus (chargement à 0 %).
local existing = ReplicatedStorage:FindFirstChild("Remotes")
local folder: Folder
if existing and existing:IsA("Folder") then
	folder = existing
	folder:ClearAllChildren()
else
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	folder.Parent = ReplicatedStorage
end
for _, child in ReplicatedStorage:GetChildren() do
	if child ~= folder and child.Name == "Remotes" then
		child:Destroy()
	end
end

local function remoteFunction(name: string): RemoteFunction
	local remote = Instance.new("RemoteFunction")
	remote.Name = name
	remote.Parent = folder
	return remote
end

local function remoteEvent(name: string): RemoteEvent
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

local Remotes = {
	GetProfile = remoteFunction("GetProfile"),
	RollIdentity = remoteFunction("RollIdentity"),
	DecideRoll = remoteFunction("DecideRoll"),
	SetFirstName = remoteFunction("SetFirstName"),
	SetClubIdentity = remoteFunction("SetClubIdentity"), -- (name, crestId) : nom + écusson du club (une fois)
	SuggestClubName = remoteFunction("SuggestClubName"), -- renvoie une suggestion de nom de club
	Recruit = remoteFunction("Recruit"), -- (packId, count) payé en Notoriété
	RecruitRobux = remoteFunction("RecruitRobux"), -- (packId, count) : ouvre l'achat Robux (produit du pack)
	RecruitGranted = remoteEvent("RecruitGranted"),
	UseXpItem = remoteFunction("UseXpItem"), -- (uid, itemId, count) : objets d'XP sur un joueur de l'effectif -- recrues obtenues par achat Robux (pour la révélation)
	PullTitles = remoteFunction("PullTitles"), -- (count 1 | 10) : tirage de titres payé en Insignes
	EquipTitle = remoteFunction("EquipTitle"), -- (uid, titleId | nil) : équipe / retire un titre
	GetRoster = remoteFunction("GetRoster"),
	SetLineup = remoteFunction("SetLineup"),
	SetFormation = remoteFunction("SetFormation"), -- (formatId, formationId) : formation choisie (Config/Formations)
	SetKit = remoteFunction("SetKit"), -- (kitId) : maillot porté (Config/Kits ; club seulement pour l'instant)
	SetMatchCamera = remoteFunction("SetMatchCamera"), -- (mode : production | tactical | free) : caméra du match (MATCH-004)
	StartTraining = remoteFunction("StartTraining"), -- TRAIN-001 : (drillId, sessionId, uid) -> { ok, session?, slots?, error? }
	TrainingDone = remoteEvent("TrainingDone"), -- TRAIN-001 : séance finie (serveur → client) { uid, drillId, xp, level }
	-- Mini-jeu des ateliers (MSG-014-CODE) : le serveur horodate le départ, puis recalcule le score à partir des taps.
	StartDrillGame = remoteFunction("StartDrillGame"), -- (drillId) -> { ok, duration?, error? }
	SubmitDrillGame = remoteFunction("SubmitDrillGame"), -- (drillId, taps : { number }) -> { ok, score?, max?, target?, best?, passed?, error? }
	ChapterTuto = remoteEvent("ChapterTuto"), -- serveur → client : (tutoId) tuto d'un chapitre clé, montré une seule fois
	AdvanceTutorial = remoteFunction("AdvanceTutorial"),
	StartMatch = remoteFunction("StartMatch"),
	-- Routes de match 11v11 (RouteService) : états des nœuds, coffres de parcours.
	GetRoutes = remoteFunction("GetRoutes"),
	ClaimRouteChest = remoteFunction("ClaimRouteChest"),
	AdminAction = remoteFunction("AdminAction"), -- ADMIN-001 : action admin, revalidée serveur
	AdminAnnounce = remoteEvent("AdminAnnounce"), -- ADMIN-001 : annonce filtrée serveur → tous les clients
	MatchEvent = remoteEvent("MatchEvent"),
	MatchDecision = remoteEvent("MatchDecision"), -- v2 : décision au ralenti (serveur → client, réponse client → serveur)
	MatchReady = remoteEvent("MatchReady"), -- entrée des joueurs : (matchId) le coach a validé PRÊT, coup d'envoi
	MatchPlayAt = remoteEvent("MatchPlayAt"), -- séquences : (matchId, playId, step) la vue 3D est arrivée à l'interaction
	MatchCoachDone = remoteEvent("MatchCoachDone"), -- mi-temps v2 : le coach a terminé son panneau, reprendre le match
	MatchReturn = remoteFunction("MatchReturn"), -- MATCH-LOOP : retour au lieu de départ après l'écran de fin
	IntroSeen = remoteEvent("IntroSeen"),
	GoTo = remoteFunction("GoTo"),
	Navigate = remoteFunction("Navigate"), -- carte de navigation : (destinationId) -> { ok, location, destination?, error? }
	ProfileUpdated = remoteEvent("ProfileUpdated"),
	PromptPurchase = remoteFunction("PromptPurchase"), -- (kind : "pass" | "product", key) : boutique Robux
	PurchaseNotice = remoteEvent("PurchaseNotice"), -- serveur → client : achat Robux non livrable, compensé en Prestige { kind, product, prestige }
	MarkStarterSeen = remoteEvent("MarkStarterSeen"), -- le pack de démarrage a été proposé (une fois)
	-- LIVE-001 : récompenses accordées par le serveur.
	ClaimDaily = remoteFunction("ClaimDaily"), -- récompense de connexion du jour
	ClaimQuest = remoteFunction("ClaimQuest"), -- (questId | "all") : récompense d'une quête terminée (QuestService)
	-- Quêtes d'histoire, du jour et de la semaine ; PNJ interactifs (QuestService, contrat dans AI_COMMUNICATION.md).
	GetQuests = remoteFunction("GetQuests"), -- () -> { ok, quests, tracked, claimable, ... }
	TrackQuest = remoteFunction("TrackQuest"), -- (questId | "") : quête suivie (une seule)
	TalkToNpc = remoteFunction("TalkToNpc"), -- (npcId) : parler à un PNJ (distance revalidée) -> { ok, dialog, ... }
	QuestUpdate = remoteEvent("QuestUpdate"), -- serveur → client : changement d'une quête (démarrée, progrès, terminée…)
	RedeemCode = remoteFunction("RedeemCode"), -- (code) : code de récompense, une fois par joueur
	ClaimGroupBonus = remoteFunction("ClaimGroupBonus"), -- bonus unique en rejoignant le groupe
}

folder.Parent = ReplicatedStorage

return Remotes
