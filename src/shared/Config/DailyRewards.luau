--!strict
-- Calendrier de connexion 7 jours (LIVE-001). Les récompenses sont accordées par LiveService.ClaimDaily.
-- Jour 7 : le maillot prévu par la spec attend le système de maillots possédés ; en attendant, Prestige + objets.

export type Reward = {
	prestige: number?,
	notoriety: number?,
	items: { [string]: number }?, -- ids de Config/Items
	spins: number?, -- tirages d'école ET de nom
}

local DailyRewards = {}

DailyRewards.DAYS = {
	{ prestige = 300 },
	{ notoriety = 50 },
	{ prestige = 700 },
	{ items = { isotonic = 2 } },
	{ notoriety = 100 },
	{ prestige = 1500, items = { energy_bar = 1 } },
	{ prestige = 3000, notoriety = 200, items = { captain_bento = 1 } },
} :: { Reward }

DailyRewards.CYCLE = #DailyRewards.DAYS

return DailyRewards
