--!strict
-- Compositions d'équipe (match rapide, match à 11). Le serveur fait autorité :
-- le client envoie la composition voulue, le serveur la valide contre l'effectif réel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchFormats = require(Shared:WaitForChild("Config"):WaitForChild("MatchFormats"))
local Squad = require(Shared:WaitForChild("Squad"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)

local COOLDOWN = 0.2

local lastAt: { [Player]: number } = {}

local SquadService = {}

local function ownedUids(data: PlayerData.Data): { [string]: boolean }
	local set = {}
	for _, owned in data.roster do
		set[owned.uid] = true
	end
	return set
end

-- Remet chaque composition au bon format et comble les places vides avec les meilleurs joueurs.
-- À appeler après toute modification de l'effectif (recrutement, départ…).
function SquadService.refresh(data: PlayerData.Data)
	local uids = ownedUids(data)
	local lineups = data.lineups :: { [string]: { string } }
	for _, formatId in MatchFormats.ORDER do
		local format = MatchFormats.BY_ID[formatId]
		local slots = Squad.sanitize(lineups[formatId], MatchFormats.size(format), uids)
		Squad.fillEmpty(slots, data.roster)
		lineups[formatId] = slots
	end
end

function SquadService.start()
	-- Enregistré après RecruitService : les fondateurs sont déjà dans l'effectif.
	PlayerData.onLoaded(function(_player, data)
		SquadService.refresh(data)
	end)

	Remotes.SetLineup.OnServerInvoke = function(player: Player, formatId: unknown, slots: unknown)
		local format = MatchFormats.get(formatId)
		if not format then
			return { ok = false, error = "invalid" }
		end

		local now = os.clock()
		if now - (lastAt[player] or 0) < COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastAt[player] = now

		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		if not Squad.isValid(slots, MatchFormats.size(format), ownedUids(data)) then
			return { ok = false, error = "invalid" }
		end

		local lineups = data.lineups :: { [string]: { string } }
		lineups[format.id] = table.clone(slots :: { string })
		CoachService.push(player)
		return { ok = true }
	end

	Players.PlayerRemoving:Connect(function(player)
		lastAt[player] = nil
	end)
end

return SquadService
