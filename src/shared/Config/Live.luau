--!strict
-- LIVE-001 : quêtes du jour et bonus de groupe (UI à faire après les maquettes Arène de Claude Desktop).
-- Les quêtes ont un `kind` que le jeu alimente : « recruit » (RecruitService), « win » / « play » / « route »
-- (MatchService.finish), « train » (TrainingService).

local DailyRewards = require(script.Parent.DailyRewards)
local Quests = require(script.Parent.Quests)

export type Quest = {
	id: string,
	label: string,
	kind: string,
	target: number,
	reward: DailyRewards.Reward,
	unlock: { string }, -- conditions de déblocage (voir Config/Quests) ; vide = toujours disponible
}

local Live = {}

-- Groupe Roblox du jeu (bonus de groupe) : 0 = désactivé tant que le créateur n'a pas donné l'id.
Live.GROUP_ID = 0
Live.GROUP_REWARD = { notoriety = 100, items = { isotonic = 2 } } :: DailyRewards.Reward

-- Quêtes du jour : dérivées de Config/Quests (kind « daily », Data) pour rester la seule source de vérité.
-- `kind` Live = ce que le jeu fait avancer (LiveService.addProgress) : win · play · recruit · train · route.
local function liveKind(objective: Quests.Objective): string
	if objective.type == "win" and string.sub(objective.target, 1, 5) == "route" then
		return "route"
	end
	return objective.type
end

Live.QUESTS = {} :: { Quest }
for _, quest in Quests.list("daily") do
	local objective = quest.objectives[1]
	table.insert(Live.QUESTS, {
		id = quest.id,
		label = quest.title,
		kind = liveKind(objective),
		target = objective.count,
		reward = quest.rewards,
		unlock = quest.unlock,
	})
end

return Live
