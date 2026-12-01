--!strict
-- LIVE-001 : quêtes du jour et bonus de groupe (UI à faire après les maquettes Arène de Claude Desktop).
-- Les quêtes ont un `kind` que le jeu alimente : « recruit » (branché sur RecruitService), « win » / « play »
-- (à brancher par le nouveau moteur de match, côté Opus).

local DailyRewards = require(script.Parent.DailyRewards)

export type Quest = {
	id: string,
	label: string,
	kind: string,
	target: number,
	reward: DailyRewards.Reward,
}

local Live = {}

-- Groupe Roblox du jeu (bonus de groupe) : 0 = désactivé tant que le créateur n'a pas donné l'id.
Live.GROUP_ID = 0
Live.GROUP_REWARD = { notoriety = 100, items = { isotonic = 2 } } :: DailyRewards.Reward

Live.QUESTS = {
	{ id = "win_2", label = "Gagne 2 matchs", kind = "win", target = 2, reward = { prestige = 500 } },
	{
		id = "recruit_1",
		label = "Recrute 1 joueur",
		kind = "recruit",
		target = 1,
		reward = { notoriety = 40 },
	},
	{ id = "play_3", label = "Joue 3 matchs", kind = "play", target = 3, reward = { prestige = 300 } },
} :: { Quest }

return Live
