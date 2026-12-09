--!strict
-- Limiteur de fréquence partagé pour les remotes serveur : `allowed(player, key, interval)` renvoie true
-- au plus une fois par `interval` secondes et par joueur et par clé. Table par UserId, nettoyée à la sortie.

local Players = game:GetService("Players")

local RateLimit = {}

local lastAt: { [number]: { [string]: number } } = {}

function RateLimit.allowed(player: Player, key: string, interval: number): boolean
	local bucket = lastAt[player.UserId]
	if not bucket then
		bucket = {}
		lastAt[player.UserId] = bucket
	end
	local now = os.clock()
	local last = bucket[key]
	if last and now - last < interval then
		return false
	end
	bucket[key] = now
	return true
end

Players.PlayerRemoving:Connect(function(player: Player)
	lastAt[player.UserId] = nil
end)

return RateLimit
