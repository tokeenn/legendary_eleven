--!strict
-- ADMIN-001 : panneau admin en jeu. Le serveur seul décide qui est admin ; chaque remote revalide
-- (`Config/Admins`, créateur, Studio) et journalise. Aucune valeur économique n'est décidée côté client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Admins = require(Config:WaitForChild("Admins"))
local Hub = require(Config:WaitForChild("Hub"))
local Navigation = require(Config:WaitForChild("Navigation"))
local Teams = require(Config:WaitForChild("Teams"))
local Tutorial = require(Config:WaitForChild("Tutorial"))
local AcademyMap = require(Shared:WaitForChild("Academy"):WaitForChild("AcademyMap"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))
local NovaMap = require(Shared:WaitForChild("Nova"):WaitForChild("NovaMap"))

local Services = script.Parent
local PlayerData = require(Services.PlayerData)
local CoachService = require(Services.CoachService)
local OfficeService = require(Services.OfficeService)
local MatchService = require(Services.MatchService)
local Remotes = require(Services.Remotes)

local AdminService = {}

-- Test « forbidden » en Studio : attribut DevNotAdmin posé par execute_luau serveur = joueur non admin.
local function isAdminFor(player: Player): boolean
	if RunService:IsStudio() and player:GetAttribute("DevNotAdmin") == true then
		return false
	end
	return Admins.isAdmin(player)
end

-- Nombre fini (ni NaN ni infini) ; nil sinon. `n ~= n` détecte NaN.
local function finiteNumber(value: unknown): number?
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return nil
	end
	return n
end

-- Jeton de la pose courante d'AdminBypass (matchTeam) : un ancien task.delay ne retire pas le bypass d'un plus récent.
local bypassTokens: { [Player]: number } = {}

local function leaveSeat(character: Model?)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.SeatPart then
		local weld = humanoid.SeatPart:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		humanoid.Sit = false
	end
end

local function destinationFor(location: string): CFrame?
	if location == "Field" then
		return Hub.arrivalCFrame()
	elseif location == "Academy" then
		return AcademyMap.spawnCFrame()
	elseif location == "Stadium" then
		return StadiumMap.spawnCFrame()
	elseif location == "Nova" then
		return NovaMap.spawnCFrame()
	elseif location == "College" then
		local tilleuls = workspace:FindFirstChild("Tilleuls")
		local marker = tilleuls
			and (tilleuls:FindFirstChild("CollegeSpawn") or tilleuls:FindFirstChild("PlayerSpawn"))
		if marker and marker:IsA("BasePart") then
			local position = marker.Position + Vector3.new(0, 3, 0)
			return CFrame.lookAt(position, position + Vector3.new(0, 0, -1))
		end
		return CFrame.new(-13, 56.88, 900)
	end
	return nil
end

function AdminService.start()
	local function mark(player: Player)
		player:SetAttribute("IsAdmin", isAdminFor(player))
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		bypassTokens[player] = nil
	end)
	Players.PlayerAdded:Connect(mark)
	for _, player in Players:GetPlayers() do
		mark(player)
	end

	Remotes.AdminAction.OnServerInvoke = function(player: Player, action: unknown, payload: unknown)
		if not isAdminFor(player) then
			warn("[Admin] forbidden", player.Name, tostring(action))
			return { ok = false, error = "forbidden" }
		end
		if type(action) ~= "string" then
			return { ok = false, error = "invalid" }
		end
		print("[Admin]", player.Name, action)
		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		local p = if type(payload) == "table" then payload :: { [string]: any } else {}

		if action == "teleport" then
			local pinId = if type(p.pinId) == "string" then p.pinId else ""
			local pin = Navigation.BY_ID[pinId]
			if not pin or not pin.location then
				return { ok = false, error = "invalid" }
			end
			leaveSeat(player.Character)
			player:SetAttribute("Location", pin.location)
			if pin.location == "Office" then
				OfficeService.seatPlayer(player)
				return { ok = true, location = "Office" }
			end
			local destination = destinationFor(pin.location)
			if not destination then
				return { ok = false, error = "no_destination" }
			end
			return { ok = true, location = pin.location, destination = destination }
		elseif action == "addCurrency" then
			local rawAmount = finiteNumber(p.amount)
			if rawAmount == nil then
				return { ok = false, error = "invalid" }
			end
			local amount = math.clamp(rawAmount, -100000000, 100000000)
			amount = math.floor(amount)
			if p.kind == "prestige" then
				data.prestige = math.max(0, data.prestige + amount)
			elseif p.kind == "notoriety" then
				data.notoriety = math.max(0, data.notoriety + amount)
			elseif p.kind == "insignes" then
				data.insignes = math.max(0, data.insignes + amount)
			else
				return { ok = false, error = "invalid" }
			end
			CoachService.push(player)
			return { ok = true }
		elseif action == "teamLevel" then
			local level = math.clamp(math.floor(finiteNumber(p.level) or 1), 1, 99)
			for _, owned in data.roster do
				owned.level = level
			end
			CoachService.push(player)
			return { ok = true }
		elseif action == "unlockStory" then
			for _, team in Teams.ARC_1 do
				if team.order >= 1 then
					data.storyBeaten[team.id] = true
				end
			end
			CoachService.push(player)
			return { ok = true }
		elseif action == "tutorial" then
			local step = finiteNumber(p.step)
			if step == nil then
				return { ok = false, error = "invalid" }
			end
			data.tutorialStep = math.clamp(math.floor(step), 0, #Tutorial.STEPS)
			CoachService.push(player)
			return { ok = true }
		elseif action == "intro" then
			data.introSeen = false
			CoachService.push(player)
			return { ok = true }
		elseif action == "reset" then
			PlayerData.reset(player)
			CoachService.push(player)
			return { ok = true }
		elseif action == "grantPlayer" then
			local owned = PlayerData.grant(player, if type(p.playerId) == "string" then p.playerId else "")
			if not owned then
				return { ok = false, error = "invalid" }
			end
			CoachService.push(player)
			return { ok = true, uid = owned.uid }
		elseif action == "matchTeam" then
			local teamId = if type(p.teamId) == "string" then p.teamId else ""
			if not Teams.get(teamId) then
				return { ok = false, error = "invalid" }
			end
			player:SetAttribute("AdminForceTeam", teamId)
			player:SetAttribute("AdminBypass", true)
			local token = (bypassTokens[player] or 0) + 1
			bypassTokens[player] = token
			task.delay(60, function()
				if token ~= bypassTokens[player] then
					return -- un matchTeam plus récent a repris le bypass : c'est lui qui le retirera
				end
				player:SetAttribute("AdminBypass", nil)
				player:SetAttribute("AdminForceTeam", nil)
			end)
			return { ok = true }
		elseif action == "forceEnd" then
			MatchService.forceEnd(player)
			return { ok = true }
		elseif action == "players" then
			local list = {}
			for _, other in Players:GetPlayers() do
				local otherData = PlayerData.get(other)
				table.insert(list, {
					userId = other.UserId,
					name = other.Name,
					level = if otherData then #otherData.roster else 0,
				})
			end
			return { ok = true, players = list }
		elseif action == "teleportTo" then
			local userId = tonumber(p.userId)
			local other = if userId then Players:GetPlayerByUserId(userId) else nil
			local target = other and other.Character
			local root = target and target:FindFirstChild("HumanoidRootPart")
			if not (root and root:IsA("BasePart")) then
				return { ok = false, error = "invalid" }
			end
			leaveSeat(player.Character)
			return { ok = true, destination = CFrame.new(root.Position + Vector3.new(0, 3, 4)) }
		elseif action == "announce" then
			local text = if type(p.text) == "string" then string.sub(p.text, 1, 200) else ""
			if text == "" then
				return { ok = false, error = "invalid" }
			end
			local filtered = text
			local ok, result = pcall(function()
				return TextService:FilterStringAsync(text, player.UserId)
			end)
			if ok and result then
				local ok2, value = pcall(function()
					return result:GetNonChatStringForBroadcastAsync()
				end)
				if ok2 and type(value) == "string" then
					filtered = value
				end
			end
			Remotes.AdminAnnounce:FireAllClients(filtered)
			return { ok = true }
		elseif action == "clock" then
			local time = tonumber(p.time)
			if not time then
				return { ok = false, error = "invalid" }
			end
			Lighting.ClockTime = math.clamp(time, 0, 24)
			return { ok = true }
		end
		return { ok = false, error = "unknown" }
	end
end

return AdminService
