--!strict
-- Point d'entrée serveur : valide les données de jeu puis démarre les services.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Techniques = require(Config:WaitForChild("Techniques"))
local Teams = require(Config:WaitForChild("Teams"))
local Schools = require(Config:WaitForChild("Schools"))

assert(
	Teams.get(Schools.REROLL_UNLOCK_TEAM),
	"Équipe de déblocage du tirage d'école inconnue : " .. Schools.REROLL_UNLOCK_TEAM
)

-- Les taux affichés aux joueurs doivent totaliser exactement 100 %.
local total = 0
for _, rarity in Rarities.ORDER do
	total += Rarities.INFO[rarity].standardRate
end
assert(
	math.abs(total - 100) < 1e-6,
	("Les taux de rareté totalisent %.2f %% au lieu de 100 %%"):format(total)
)

-- Charge tous les modules partagés au démarrage pour détecter toute erreur de config.
local Shared = ReplicatedStorage:WaitForChild("Shared")
for _, module in Shared:GetDescendants() do
	if module:IsA("ModuleScript") then
		require(module)
	end
end

local techniqueCount = 0
for _ in Techniques.BY_ID do
	techniqueCount += 1
end

local Services = script.Parent:WaitForChild("Services")
local PlayerData = require(Services:WaitForChild("PlayerData"))
local CoachService = require(Services:WaitForChild("CoachService"))
local LiveService = require(Services:WaitForChild("LiveService"))
local QuestService = require(Services:WaitForChild("QuestService"))
local RecruitService = require(Services:WaitForChild("RecruitService"))
local SquadService = require(Services:WaitForChild("SquadService"))
local OfficeService = require(Services:WaitForChild("OfficeService"))
local HubService = require(Services:WaitForChild("HubService"))
local NavigationService = require(Services:WaitForChild("NavigationService"))
local AcademyService = require(Services:WaitForChild("AcademyService"))
local StadiumService = require(Services:WaitForChild("StadiumService"))
local NovaService = require(Services:WaitForChild("NovaService"))
local VenueLightService = require(Services:WaitForChild("VenueLightService"))
local MatchService = require(Services:WaitForChild("MatchService"))
local RouteService = require(Services:WaitForChild("RouteService"))
local AdminService = require(Services:WaitForChild("AdminService"))
local MatchRigService = require(Services:WaitForChild("MatchRigService"))
local MonetizationService = require(Services:WaitForChild("MonetizationService"))
local ProgressionService = require(Services:WaitForChild("ProgressionService"))
local TrainingService = require(Services:WaitForChild("TrainingService"))
local TitleService = require(Services:WaitForChild("TitleService"))

-- Ordre important : fondateurs ajoutés, puis compositions remplies, avant le premier envoi du profil.
OfficeService.start()
AcademyService.start()
StadiumService.start()
NovaService.start() -- MATCH-LOOP : lumières du Stade Invasion Nova
VenueLightService.start() -- lumières des 4 stades de match du palier 1
HubService.start()
NavigationService.start()
RecruitService.start()
SquadService.start()
CoachService.start()
LiveService.start()
MatchService.start()
RouteService.start() -- routes de match 11v11 (Config/Routes)
QuestService.start() -- quêtes d'histoire / de la semaine, PNJ interactifs (après LiveService et RouteService)
AdminService.start() -- ADMIN-001 : panneau admin (attribut IsAdmin, actions revalidées)
MatchRigService.start() -- gabarits R6 / R15 du match en 3D (MATCH-001)
MonetizationService.start()
ProgressionService.start()
TrainingService.start() -- TRAIN-001 : ateliers des Tilleuls (séances horodatées, XP)
TitleService.start()
PlayerData.start()

print(("[Soulstrike] Config OK — %d techniques, %d équipes (arc 1)"):format(techniqueCount, #Teams.ARC_1))
