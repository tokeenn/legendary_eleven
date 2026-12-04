--!strict
-- MATCH-003 v2 : l'UI de décision au ralenti attend la maquette de Claude Desktop. En attendant, en Studio
-- (ou avec l'attribut Workspace « DevMatchV2Auto »), le client répond à MatchDecision avec l'IA du moteur de
-- possession — uniquement pour tester le serveur. Aucune interface affichée.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Possession = require(Shared:WaitForChild("Match"):WaitForChild("Possession"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local MatchDecision = Remotes:WaitForChild("MatchDecision") :: RemoteEvent

local MatchDecisionAuto = {}
local started = false

function MatchDecisionAuto.start()
	if started then
		return
	end
	started = true
	if not (RunService:IsStudio() or workspace:GetAttribute("DevMatchV2Auto") == true) then
		return
	end
	MatchDecision.OnClientEvent:Connect(function(payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local decision = payload :: any
		local ok, attack, defense = pcall(Possession.autoDecide, decision)
		if ok then
			-- Laisse la vue 3D montrer l'approche au ralenti avant de résoudre (test Studio).
			task.delay(2.5, function()
				MatchDecision:FireServer(decision.promptId, attack, defense)
			end)
		end
	end)
end

return MatchDecisionAuto
