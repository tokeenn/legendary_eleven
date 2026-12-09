--!strict
-- Niveau d'équipe d'un coach : moyenne (arrondie) des niveaux des titulaires, comme MatchService.averageLevel.
-- Le 11v11 compte quand les 11 places sont tenues (c'est lui qui sert aux matchs d'histoire, StoryMatch.levelOk) ;
-- sinon le 4v4 (seuls les 4 joueurs alignés montent de niveau) ; sinon 1.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Formations = require(Config:WaitForChild("Formations"))

local PlayerData = require(script.Parent.PlayerData)

local TeamLevel = {}

-- Niveau moyen des titulaires d'un format, nil si la composition est incomplète.
function TeamLevel.ofFormat(data: PlayerData.Data, format: string): number?
	local formation = Formations.get((data.formations :: any)[format], format)
	local lineup = (data.lineups :: any)[format]
	if not formation or type(lineup) ~= "table" then
		return nil
	end
	local byUid: { [string]: PlayerData.OwnedPlayer } = {}
	for _, owned in data.roster do
		byUid[owned.uid] = owned
	end
	local total, count = 0, 0
	for index in formation.slots do
		local uid = lineup[index]
		local owned = if type(uid) == "string" then byUid[uid] else nil
		if not owned then
			return nil
		end
		total += owned.level
		count += 1
	end
	if count == 0 then
		return nil
	end
	return math.max(1, math.floor(total / count + 0.5))
end

function TeamLevel.of(data: PlayerData.Data): number
	return TeamLevel.ofFormat(data, "full") or TeamLevel.ofFormat(data, "quick") or 1
end

return TeamLevel
