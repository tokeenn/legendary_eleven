--!strict
-- Titres (docs/design/PROGRESSION.md § 4, DEV-004) : tirage en Insignes et équipement. Le serveur fait autorité :
-- le client n'envoie que « tirer ×N » ou « équiper tel titre sur tel joueur ».
-- • Tirage : taux de Config/Titles, garantie Légendaire+ au 60e (compteur `titlePity`). Doublon → niveau +1 (max 5).
-- • Équipement : un titre possédé, sur un seul joueur à la fois ; le niveau est recopié sur le joueur.
-- • Fermé tant que Features.TITLES_UNLOCKED est faux (débloqué après le 3e boss, système à venir).
--   En Studio : attribut « DevTitles » = true sur le joueur pour tester ; « DevGrantInsignes » = n pour en ajouter.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Titles = require(Config:WaitForChild("Titles"))
local Features = require(Config:WaitForChild("Features"))
local RarityRoll = require(Shared:WaitForChild("Util"):WaitForChild("RarityRoll"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)

local COOLDOWN = 0.5
local rng = Random.new()

local TitleService = {}

local lastCall: { [Player]: number } = {}

RarityRoll.validatePool(Titles.LIST, function(t)
	return t.rarity
end, Titles.RATES :: any, "Titles")

local function unlocked(player: Player): boolean
	return Features.TITLES_UNLOCKED or (RunService:IsStudio() and player:GetAttribute("DevTitles") == true)
end

local function throttled(player: Player): boolean
	local now = os.clock()
	if now - (lastCall[player] or 0) < COOLDOWN then
		return true
	end
	lastCall[player] = now
	return false
end

-- Recopie le niveau d'un titre sur le joueur qui le porte (après une montée de niveau).
local function syncLevel(data: PlayerData.Data, titleId: string)
	for _, owned in data.roster do
		if owned.title == titleId then
			owned.titleLevel = data.titles[titleId]
		end
	end
end

-- Insignes gagnées en jouant (boss, événements, saisons) : point d'entrée pour les futurs systèmes.
function TitleService.grantInsignes(data: PlayerData.Data, amount: number)
	if amount > 0 then
		data.insignes += math.floor(amount)
	end
end

export type PullResult = { titleId: string, rarity: string, level: number, isNew: boolean }

local function pull(data: PlayerData.Data, count: number): { PullResult }
	local results: { PullResult } = {}
	for _ = 1, count do
		local rarity, counter = RarityRoll.roll(Titles.RATES :: any, rng, data.titlePity, Titles.PITY)
		data.titlePity = counter
		local entry = RarityRoll.pickItem(Titles.LIST, function(t)
			return t.rarity
		end, rarity, rng)
		local current = data.titles[entry.id]
		local isNew = current == nil
		local level = if current then math.min(current + 1, Titles.MAX_LEVEL) else 1
		data.titles[entry.id] = level
		if not isNew then
			syncLevel(data, entry.id)
		end
		table.insert(results, { titleId = entry.id, rarity = entry.rarity, level = level, isNew = isNew })
	end
	return results
end

function TitleService.start()
	if RunService:IsStudio() then
		PlayerData.onLoaded(function(player, data)
			player:GetAttributeChangedSignal("DevGrantInsignes"):Connect(function()
				local amount = player:GetAttribute("DevGrantInsignes")
				if type(amount) == "number" then
					TitleService.grantInsignes(data, math.clamp(amount, 0, 100000))
					CoachService.push(player)
				end
			end)
		end)
	end

	Remotes.PullTitles.OnServerInvoke = function(player: Player, count: unknown)
		if throttled(player) then
			return { ok = false, error = "cooldown" }
		end
		if not unlocked(player) then
			return { ok = false, error = "locked" }
		end
		if count ~= 1 and count ~= Titles.MULTI_COUNT then
			return { ok = false, error = "invalid" }
		end
		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		local amount = count :: number
		local cost = if amount == 1 then Titles.COST.single else Titles.COST.multi
		if data.insignes < cost then
			return { ok = false, error = "no_insignes" }
		end
		data.insignes -= cost
		local results = pull(data, amount)
		CoachService.push(player)
		return { ok = true, results = results, insignes = data.insignes }
	end

	Remotes.EquipTitle.OnServerInvoke = function(player: Player, uid: unknown, titleId: unknown)
		if throttled(player) then
			return { ok = false, error = "cooldown" }
		end
		if not unlocked(player) then
			return { ok = false, error = "locked" }
		end
		local data = PlayerData.get(player)
		if not data or type(uid) ~= "string" then
			return { ok = false, error = if data then "invalid" else "not_loaded" }
		end
		local target = nil
		for _, owned in data.roster do
			if owned.uid == uid then
				target = owned
				break
			end
		end
		if not target then
			return { ok = false, error = "invalid" }
		end
		-- nil = retirer le titre.
		if titleId == nil then
			target.title = nil
			target.titleLevel = nil
			CoachService.push(player)
			return { ok = true }
		end
		local entry = Titles.get(titleId)
		if not entry or data.titles[entry.id] == nil then
			return { ok = false, error = "not_owned" }
		end
		-- Un titre n'est porté que par un joueur à la fois : on le retire de l'ancien porteur.
		for _, owned in data.roster do
			if owned.title == entry.id then
				owned.title = nil
				owned.titleLevel = nil
			end
		end
		target.title = entry.id
		target.titleLevel = data.titles[entry.id]
		CoachService.push(player)
		return { ok = true, titleId = entry.id, level = target.titleLevel }
	end

	Players.PlayerRemoving:Connect(function(player)
		lastCall[player] = nil
	end)
end

return TitleService
