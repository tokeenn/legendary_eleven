--!strict
-- Carte de navigation (Carte_Navigation.md) : téléportation directe entre les lieux, distincte du bus
-- d'histoire. Le serveur valide la destination et le niveau d'équipe (Stade National), puis règle
-- l'attribut « Location » ; le client déplace le personnage vers `destination` (sauf bureau, assis).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Hub = require(Shared:WaitForChild("Config"):WaitForChild("Hub"))
local Navigation = require(Shared:WaitForChild("Config"):WaitForChild("Navigation"))
local AcademyMap = require(Shared:WaitForChild("Academy"):WaitForChild("AcademyMap"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))
local NovaMap = require(Shared:WaitForChild("Nova"):WaitForChild("NovaMap"))

local OfficeService = require(script.Parent.OfficeService)
local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)

local COOLDOWN = 1
local lastMove: { [Player]: number } = {}

local NavigationService = {}

local function leaveSeat(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local seatPart = humanoid.SeatPart
		if seatPart then
			local weld = seatPart:FindFirstChild("SeatWeld")
			if weld then
				weld:Destroy()
			end
		end
		humanoid.Sit = false
		humanoid.UseJumpPower = true
		humanoid.JumpPower = 50
	end
end

-- Niveau d'équipe = moyenne des 11 titulaires (même calcul que MatchService/le menu Histoire).
local function teamLevel(player: Player): (number?, number)
	local data = PlayerData.get(player)
	if not data then
		return nil, 0
	end
	local levels: { [string]: number } = {}
	for _, owned in ipairs(data.roster) do
		levels[owned.uid] = owned.level
	end
	local slots = data.lineups and data.lineups.full
	if type(slots) ~= "table" then
		return nil, 0
	end
	local total, count = 0, 0
	for index = 1, 11 do
		local uid = slots[index]
		local level = if type(uid) == "string" then levels[uid] else nil
		if level then
			total += level
			count += 1
		end
	end
	if count < 11 then
		return nil, count
	end
	return math.max(1, math.floor(total / count + 0.5)), count
end

function NavigationService.start()
	Remotes.Navigate.OnServerInvoke = function(player: Player, pinId: unknown)
		if type(pinId) ~= "string" then
			return { ok = false, error = "invalid" }
		end
		local pin = Navigation.BY_ID[pinId]
		if not pin or not pin.location then
			return { ok = false, error = "invalid" }
		end
		local now = os.clock()
		if now - (lastMove[player] or 0) < COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastMove[player] = now

		-- Studio et propriétaire de l'expérience : niveau ignoré pour inspecter les lieux déjà livrés.
		local bypassLevel = RunService:IsStudio() or player.UserId == game.CreatorId
		if pin.requiredLevel and not bypassLevel then
			local current, count = teamLevel(player)
			if current == nil or current < pin.requiredLevel then
				return {
					ok = false,
					error = "level_low",
					required = pin.requiredLevel,
					current = current,
					lineup = count,
				}
			end
		end

		if pin.location == "Office" then
			if player.Character then
				leaveSeat(player.Character)
			end
			player:SetAttribute("Location", "Office")
			OfficeService.seatPlayer(player)
			return { ok = true, location = "Office" }
		end

		local destination: CFrame? = nil
		if pin.location == "Field" then
			destination = Hub.arrivalCFrame()
		elseif pin.location == "College" then
			local tilleuls = workspace:FindFirstChild("Tilleuls")
			local marker = tilleuls
				and (tilleuls:FindFirstChild("CollegeSpawn") or tilleuls:FindFirstChild("PlayerSpawn"))
			local position = if marker and marker:IsA("BasePart")
				then marker.Position + Vector3.new(0, 3, 0)
				else Vector3.new(-13, 56.88, 900) -- repli : bord sud de la pelouse des Tilleuls
			destination = CFrame.lookAt(
				position,
				position
					+ (
						if marker and marker:IsA("BasePart")
							then marker.CFrame.LookVector * Vector3.new(1, 0, 1)
							else Vector3.new(0, 0, -1)
					)
			)
		elseif pin.location == "Academy" then
			destination = AcademyMap.spawnCFrame()
		elseif pin.location == "Stadium" then
			destination = StadiumMap.spawnCFrame()
		elseif pin.location == "Nova" then
			destination = NovaMap.spawnCFrame()
		end
		if not destination then
			return { ok = false, error = "no_destination" }
		end
		local target = destination
		if pin.location == "Field" then
			target = destination + Vector3.new(math.random(-4, 4), 0, math.random(-4, 4))
		end
		pcall(function()
			player:RequestStreamAroundAsync(target.Position, 4)
		end)
		if player.Character then
			leaveSeat(player.Character)
		end
		player:SetAttribute("Location", pin.location)
		return { ok = true, location = pin.location, destination = target }
	end

	Players.PlayerRemoving:Connect(function(player)
		lastMove[player] = nil
	end)
end

return NavigationService
