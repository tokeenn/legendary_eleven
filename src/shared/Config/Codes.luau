--!strict
-- Codes de récompense (LIVE-001). Le créateur ajoute ses codes ici (réseaux sociaux) ; un code = une récompense,
-- utilisable une seule fois par joueur. La comparaison ignore la casse.

local DailyRewards = require(script.Parent.DailyRewards)

export type Code = {
	code: string,
	reward: DailyRewards.Reward,
	expiresDay: number?, -- jour UTC (os.time() // 86400) de fin ; nil = sans date
}

local Codes = {}

-- Exemple à dupliquer (le créateur choisit les vrais codes, la casse est libre) :
-- { code = "LEGENDS", reward = { prestige = 500 } },
Codes.LIST = {} :: { Code }

function Codes.get(code: string): Code?
	local wanted = string.upper(code)
	for _, entry in Codes.LIST do
		if string.upper(entry.code) == wanted then
			return entry
		end
	end
	return nil
end

return Codes
