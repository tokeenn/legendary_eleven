--!strict
-- Compositions d'équipe (match rapide, match à 11). Le serveur fait autorité :
-- le client envoie la composition voulue, le serveur la valide contre l'effectif réel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchFormats = require(Shared:WaitForChild("Config"):WaitForChild("MatchFormats"))
local Formations = require(Shared:WaitForChild("Config"):WaitForChild("Formations"))
local Kits = require(Shared:WaitForChild("Config"):WaitForChild("Kits"))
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
	local baseOf = Squad.baseMap(data.roster)
	local lineups = data.lineups :: { [string]: { string } }
	for _, formatId in MatchFormats.ORDER do
		local format = MatchFormats.BY_ID[formatId]
		local slots = Squad.sanitize(lineups[formatId], MatchFormats.size(format), uids, baseOf)
		Squad.fillEmpty(slots, data.roster)
		lineups[formatId] = slots
	end
	-- Formations : id inconnu ou d'un autre format → formation par défaut (anciens profils, config modifiée).
	local formations = data.formations :: { [string]: string }
	for _, formatId in MatchFormats.ORDER do
		if not Formations.get(formations[formatId], formatId) then
			formations[formatId] = (Formations.DEFAULT :: { [string]: string })[formatId]
		end
	end
	-- Maillot : id inconnu (config modifiée, ancien profil) → maillot par défaut.
	if not Kits.get(data.kit) then
		data.kit = Kits.DEFAULT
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
		-- Deux versions du même personnage (baseId) dans une composition : refusé (règle provisoire).
		local valid, reason =
			Squad.isValid(slots, MatchFormats.size(format), ownedUids(data), Squad.baseMap(data.roster))
		if not valid then
			return { ok = false, error = reason or "invalid" }
		end

		local lineups = data.lineups :: { [string]: { string } }
		lineups[format.id] = table.clone(slots :: { string })
		CoachService.push(player)
		return { ok = true }
	end

	-- Choix de formation pour un format : le client envoie seulement (format, id) ; le serveur valide.
	Remotes.SetFormation.OnServerInvoke = function(player: Player, formatId: unknown, formationId: unknown)
		local format = MatchFormats.get(formatId)
		local formation = if format then Formations.get(formationId, format.id) else nil
		if not format or not formation then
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
		(data.formations :: { [string]: string })[format.id] = formation.id
		CoachService.push(player)
		return { ok = true }
	end

	-- Choix du maillot : seulement les maillots du club pour l'instant (boutique : achat à venir, ART-006).
	Remotes.SetKit.OnServerInvoke = function(player: Player, kitId: unknown)
		local kit = Kits.get(kitId)
		if not kit or not Kits.isFree(kit) then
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
		data.kit = kit.id
		CoachService.push(player)
		return { ok = true }
	end

	-- Caméra du match (MATCH-004) : production / tactical / free, mémorisée dans le profil.
	Remotes.SetMatchCamera.OnServerInvoke = function(player: Player, mode: unknown)
		if mode ~= "production" and mode ~= "tactical" and mode ~= "free" then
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
		data.matchCamera = mode
		CoachService.push(player)
		return { ok = true }
	end

	Players.PlayerRemoving:Connect(function(player)
		lastAt[player] = nil
	end)
end

return SquadService
