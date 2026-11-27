--!strict
-- Chargement / sauvegarde des données joueur (DataStore).
-- Limite connue : pas de verrou de session. À remplacer par ProfileStore avant la sortie publique.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

export type IdentityKind = "school" | "surname"

export type OwnedPlayer = {
	uid: string,
	playerId: string, -- id dans PlayerCatalog
	level: number,
	xp: number,
	trained: { [string]: number }, -- points d'entraînement par stat
	techniqueUses: { [string]: number }, -- utilisations réussies (évolutions)
	recruitedAt: number,
}

export type Data = {
	version: number,
	roster: { OwnedPlayer },
	recruitPity: number, -- recrutements consécutifs sans Légendaire+
	starterGranted: boolean,
	firstName: string?, -- choisi à la création, définitif (nil = création pas encore faite)
	storyBeaten: { [string]: boolean }, -- équipes de l'histoire battues (id Config/Teams)
	schoolId: string?,
	surnameId: string?,
	spins: { school: number, surname: number },
	pity: { school: number, surname: number },
	pending: { school: string?, surname: string? }, -- résultat tiré en attente de décision
	notoriety: number,
	notorietyLifetime: number,
	prestige: number, -- monnaie de jeu : boutique, entraînements, objets
}

local STORE_NAME = "PlayerData_v1"
local AUTOSAVE_INTERVAL = 120
local MAX_ATTEMPTS = 3

local STARTING_SPINS = 10

local function defaultData(): Data
	return {
		version = 1,
		roster = {},
		recruitPity = 0,
		starterGranted = false,
		firstName = nil,
		storyBeaten = {},
		schoolId = nil,
		surnameId = nil,
		spins = { school = STARTING_SPINS, surname = STARTING_SPINS },
		pity = { school = 0, surname = 0 },
		pending = {},
		notoriety = 0,
		notorietyLifetime = 0,
		prestige = 2500, -- de quoi ouvrir un premier dossier ×5
	}
end

-- Complète les clés manquantes (données créées par une ancienne version).
local function reconcile(target: { [any]: any }, template: { [any]: any })
	for key, value in template do
		if target[key] == nil then
			target[key] = if type(value) == "table" then table.clone(value) else value
		elseif type(value) == "table" and type(target[key]) == "table" then
			reconcile(target[key], value)
		end
	end
end

local store: DataStore? = nil
local storeOk, storeResult = pcall(function()
	return DataStoreService:GetDataStore(STORE_NAME)
end)
if storeOk then
	store = storeResult
else
	warn("[PlayerData] DataStore indisponible :", storeResult)
end

local PlayerData = {}

local loaded: { [Player]: Data } = {}
-- Joueurs dont les données ne doivent pas être écrites (chargement échoué en Studio).
local readOnly: { [Player]: boolean } = {}
local loadedCallbacks: { (Player, Data) -> () } = {}

local function keyFor(player: Player): string
	return "u_" .. player.UserId
end

local function withRetries<T>(label: string, fn: () -> T): (boolean, T | string)
	local lastError = ""
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastError = tostring(result)
		warn(("[PlayerData] %s — tentative %d/%d : %s"):format(label, attempt, MAX_ATTEMPTS, lastError))
		if attempt < MAX_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false, lastError
end

local function load(player: Player)
	local data: Data
	local currentStore = store

	if currentStore then
		local ok, result = withRetries("Chargement " .. player.UserId, function()
			return currentStore:GetAsync(keyFor(player))
		end)
		if not ok then
			if RunService:IsStudio() then
				warn(
					"[PlayerData] Studio : données temporaires (activer « Studio Access to API Services »)."
				)
				readOnly[player] = true
				data = defaultData()
			else
				player:Kick("Impossible de charger tes données. Réessaie dans un instant.")
				return
			end
		else
			data = if type(result) == "table" then result :: any else defaultData()
		end
	else
		readOnly[player] = true
		data = defaultData()
	end

	reconcile(data :: any, defaultData() :: any)

	if player.Parent == nil then
		return -- parti pendant le chargement
	end
	loaded[player] = data
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, data)
	end
end

local function save(player: Player)
	local data = loaded[player]
	local currentStore = store
	if not data or not currentStore or readOnly[player] then
		return
	end
	withRetries("Sauvegarde " .. player.UserId, function()
		currentStore:UpdateAsync(keyFor(player), function()
			return data
		end)
		return true
	end)
end

function PlayerData.get(player: Player): Data?
	return loaded[player]
end

function PlayerData.onLoaded(callback: (Player, Data) -> ())
	table.insert(loadedCallbacks, callback)
	for player, data in loaded do
		task.spawn(callback, player, data)
	end
end

function PlayerData.start()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		save(player)
		loaded[player] = nil
		readOnly[player] = nil
	end)

	game:BindToClose(function()
		local pending = 0
		for player in loaded do
			pending += 1
			task.spawn(function()
				save(player)
				pending -= 1
			end)
		end
		while pending > 0 do
			task.wait()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for player in loaded do
				task.spawn(save, player)
			end
		end
	end)
end

return PlayerData
