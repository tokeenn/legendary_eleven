--!strict
-- MATCH-LOOP : Stade Invasion Nova — construit les 58 lumières de `nova.json` (Config/NovaLights)
-- autour de la carte importée `Workspace.Maps.InvasionNova`. La carte elle-même est posée dans la place
-- (asset 103092190577016) ; ce service ne fait que l'éclairage, comme StadiumService pour le Stade National.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NovaLights = require(Shared:WaitForChild("Config"):WaitForChild("NovaLights"))
local NovaMap = require(Shared:WaitForChild("Nova"):WaitForChild("NovaMap"))

local NovaService = {}

local function buildLights()
	local map = NovaMap.find()
	if not map then
		return
	end
	local existing = map:FindFirstChild("NovaLights")
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "NovaLights"
	folder.Parent = map
	local origin = NovaMap.origin()
	for _, def in NovaLights.LIST do
		local part = Instance.new("Part")
		part.Name = def.name
		part.Size = Vector3.new(0.2, 0.2, 0.2)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.CFrame = CFrame.new(origin + def.pos)
		part.Parent = folder
		if def.kind == "SpotLight" then
			local attachment = Instance.new("Attachment")
			attachment.CFrame = CFrame.lookAt(Vector3.zero, def.dir)
			attachment.Parent = part
			local light = Instance.new("SpotLight")
			light.Color = def.color
			light.Range = def.range
			light.Brightness = def.brightness
			light.Angle = 90
			light.Parent = attachment
		else
			local light = Instance.new("PointLight")
			light.Color = def.color
			light.Range = def.range
			light.Brightness = def.brightness
			light.Parent = part
		end
	end
end

function NovaService.start()
	task.spawn(function()
		local waited = 0
		while not NovaMap.find() and waited < 30 do
			waited += task.wait(1)
		end
		if not NovaMap.find() then
			warn("[Nova] carte InvasionNova introuvable : lumières non construites")
			return
		end
		buildLights()
	end)
end

return NovaService
