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
		local center = Vector3.zero
		for _, d in ipairs(map:GetDescendants()) do
			if
				d:IsA("BasePart")
				and (string.find(d.Name, "Holo_") or string.find(d.Name, "HoloEdge"))
				and not string.find(d.Name, "PadHolo")
			then
				table.insert(parts, d)
				center += d.Position
			end
		end
		if #parts == 0 then
			return
		end
		center /= #parts
		local origin = CFrame.new(center)
		local base: { CFrame } = {}
		for i, part in ipairs(parts) do
			base[i] = origin:ToObjectSpace(part.CFrame)
		end
		local angle = 0
		RunService.Heartbeat:Connect(function(delta)
			angle = (angle + delta * 0.15) % (math.pi * 2)
			local rotation = origin * CFrame.Angles(0, angle, 0)
			for i, part in ipairs(parts) do
				if part.Parent then
					part.CFrame = rotation * base[i]
				end
			end
		end)
	end)
end

return LobbyHolo
