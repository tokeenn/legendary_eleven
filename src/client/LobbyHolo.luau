--!strict
-- Rotation lente de la statue hologramme du lobby de nuit (LIVRAISON_LOBBY.md § Matières).
-- Les pièces `Holo*` / `HoloEdge*` (hors pads des stations) tournent autour de leur centre commun.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Hub = require(Shared:WaitForChild("Config"):WaitForChild("Hub"))

local LobbyHolo = {}

function LobbyHolo.start()
	task.spawn(function()
		local map = workspace:WaitForChild(Hub.MAP_NAME)
		if not map then
			return
		end
		local parts: { BasePart } = {}
		local bases: { [BasePart]: CFrame } = {}
		local function isHoloPart(d: Instance): boolean
			return d:IsA("BasePart")
				and (string.find(d.Name, "Holo_") ~= nil or string.find(d.Name, "HoloEdge") ~= nil)
				and string.find(d.Name, "PadHolo") == nil
		end
		-- Lobby streamé : les pièces `Holo*` arrivent après le démarrage (le joueur apparaît au bureau). On attend
		-- que leur nombre se stabilise pour fixer le centre commun ; celles qui reviennent du streaming (nouvelles
		-- instances, à leur place d'origine) sont ajoutées au même repère.
		local origin = CFrame.new()
		local ready = false
		local function add(d: Instance)
			if ready and isHoloPart(d) then
				local part = d :: BasePart
				bases[part] = origin:ToObjectSpace(part.CFrame)
				table.insert(parts, part)
			end
		end
		map.DescendantAdded:Connect(add)
		task.spawn(function()
			local lastCount, stableSince = 0, os.clock()
			while true do
				local found: { BasePart } = {}
				for _, d in ipairs(map:GetDescendants()) do
					if isHoloPart(d) then
						table.insert(found, d :: BasePart)
					end
				end
				if #found ~= lastCount then
					lastCount, stableSince = #found, os.clock()
				elseif #found > 0 and os.clock() - stableSince > 1 then
					local center = Vector3.zero
					for _, part in found do
						center += part.Position
					end
					origin = CFrame.new(center / #found)
					ready = true
					for _, part in found do
						add(part)
					end
					return
				end
				task.wait(0.5)
			end
		end)
		-- Faisceaux des pads (PadHolo_*, HoloBeam*) : Neon opaque ; quand la caméra y entre (joueur sur le disque),
		-- ils s'effacent localement pour ne pas remplir l'écran de blanc.
		-- Le lobby est streamé : les pièces arrivent après le démarrage (et repartent), d'où DescendantAdded.
		local beams: { BasePart } = {}
		local function addBeam(d: Instance)
			if d:IsA("BasePart") and (string.find(d.Name, "PadHolo") or string.find(d.Name, "HoloBeam")) then
				table.insert(beams, d)
			end
		end
		for _, d in ipairs(map:GetDescendants()) do
			addBeam(d)
		end
		map.DescendantAdded:Connect(addBeam)
		local FADE_MARGIN = 7 -- studs autour du faisceau où il commence à s'effacer
		RunService.RenderStepped:Connect(function(delta)
			local camera = workspace.CurrentCamera
			if not camera then
				return
			end
			local cameraPos = camera.CFrame.Position
			for index = #beams, 1, -1 do
				local beam = beams[index]
				if not beam.Parent then
					table.remove(beams, index) -- pièce streamée hors du jeu
				else
					local local3 = beam.CFrame:PointToObjectSpace(cameraPos)
					local half = beam.Size / 2
					-- Distance (dans le repère de la pièce) à la boîte : 0 = caméra dedans.
					local dx = math.max(math.abs(local3.X) - half.X, 0)
					local dy = math.max(math.abs(local3.Y) - half.Y, 0)
					local dz = math.max(math.abs(local3.Z) - half.Z, 0)
					local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
					local target = 1 - math.clamp(distance / FADE_MARGIN, 0, 1)
					local current = beam.LocalTransparencyModifier
					beam.LocalTransparencyModifier = current + (target - current) * math.min(1, delta * 10)
				end
			end
		end)
		local angle = 0
		RunService.Heartbeat:Connect(function(delta)
			if not ready then
				return
			end
			angle = (angle + delta * 0.15) % (math.pi * 2)
			local rotation = origin * CFrame.Angles(0, angle, 0)
			for i = #parts, 1, -1 do
				local part = parts[i]
				if part.Parent then
					part.CFrame = rotation * bases[part]
				else
					bases[part] = nil
					table.remove(parts, i)
				end
			end
		end)
	end)
end

return LobbyHolo
