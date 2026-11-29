--!strict
-- Crée les remotes partagés avec le client dans ReplicatedStorage.Remotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = Instance.new("Folder")
folder.Name = "Remotes"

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
	Recruit = remoteFunction("Recruit"), -- (packId, count) payé en Notoriété
	RecruitRobux = remoteFunction("RecruitRobux"), -- (packId, count) : ouvre l'achat Robux (produit du pack)
	RecruitGranted = remoteEvent("RecruitGranted"), -- recrues obtenues par achat Robux (pour la révélation)
	GetRoster = remoteFunction("GetRoster"),
	SetLineup = remoteFunction("SetLineup"),
	AdvanceTutorial = remoteFunction("AdvanceTutorial"),
	StartMatch = remoteFunction("StartMatch"),
	MatchChoice = remoteEvent("MatchChoice"),
	MatchEvent = remoteEvent("MatchEvent"),
	IntroSeen = remoteEvent("IntroSeen"),
	GoTo = remoteFunction("GoTo"),
	ProfileUpdated = remoteEvent("ProfileUpdated"),
}

folder.Parent = ReplicatedStorage

return Remotes
