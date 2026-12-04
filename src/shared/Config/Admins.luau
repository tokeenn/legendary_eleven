--!strict
-- ADMIN-001 : liste des administrateurs (UserIds), en plus du créateur de l'expérience et de Studio.
-- Le serveur seul s'en sert ; le client ne reçoit qu'un attribut IsAdmin (vrai/faux).

local RunService = game:GetService("RunService")

local Admins = {}

Admins.USER_IDS = {
	6228838051, -- créateur
} :: { number }

function Admins.isAdmin(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if player.UserId == game.CreatorId then
		return true
	end
	return table.find(Admins.USER_IDS, player.UserId) ~= nil
end

return Admins
