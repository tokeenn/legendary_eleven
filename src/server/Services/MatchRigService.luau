--!strict
-- Gabarits de personnages du match en 3D (MATCH-001) : un mannequin R6 et un R15 standard, créés une fois au
-- démarrage avec l'API Roblox (description vide = corps par défaut) et rangés dans ReplicatedStorage.MatchRigs.
-- Le client les clone (client/Match/MatchRig) et les colore aux couleurs des équipes. Le choix du gabarit est dans
-- Config/MatchAnims.RIG : la couche 3D ne dépend ni de R6 ni de R15.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchRigService = {}

local function makeRig(rigType: Enum.HumanoidRigType): Model?
	-- L'appel charge les pièces du corps par défaut : il peut échouer ponctuellement → 3 essais.
	local ok, model
	for attempt = 1, 3 do
		ok, model = pcall(function()
			return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), rigType)
		end)
		if ok and model then
			break
		end
		task.wait(attempt)
	end
	if not ok or not model then
		warn(("[MatchRigService] gabarit %s non créé : %s"):format(rigType.Name, tostring(model)))
		return nil
	end
	-- Pas de scripts ni de couleurs imposées : le client gère l'animation (Animator) et les couleurs d'équipe.
	for _, d in model:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BodyColors") then
			d:Destroy()
		end
	end
	model.Name = rigType.Name
	return model
end

function MatchRigService.start()
	local folder = Instance.new("Folder")
	folder.Name = "MatchRigs"
	for _, rigType in { Enum.HumanoidRigType.R6, Enum.HumanoidRigType.R15 } do
		local rig = makeRig(rigType)
		if rig then
			rig.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
end

return MatchRigService
