--!strict
-- Stades de match du palier 1 (PortGris, RanchTornado, VilleNeon, Brumenoire) : construit les lumières locales de
-- Config/VenueLights (généré depuis les *_lights.json de Design) dans Workspace.Maps.<id>.Lights. Les modèles sont
-- posés dans la place ; l'ambiance (soleil, atmosphère…) est appliquée côté client par ZoneLighting pendant le match.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local VenueLights = require(Config:WaitForChild("VenueLights"))
local MatchVenues = require(Config:WaitForChild("MatchVenues"))

local VenueLightService = {}

local function buildLights(model: Instance, center: Vector3, defs: { VenueLights.LightDef })
	local existing = model:FindFirstChild("Lights")
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Lights"
	folder.Parent = model
	for _, def in defs do
		local part = Instance.new("Part")
		part.Name = def.name
		part.Size = Vector3.new(0.2, 0.2, 0.2)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.CFrame = CFrame.new(center + def.pos)
		part.Parent = folder
		if def.kind == "SpotLight" then
			local attachment = Instance.new("Attachment")
			attachment.CFrame = CFrame.lookAt(Vector3.zero, def.dir)
			attachment.Parent = part
			local light = Instance.new("SpotLight")
			light.Color = def.color
			light.Range = def.range
			light.Brightness = def.brightness
			light.Angle = def.angle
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

function VenueLightService.start()
	for id, venueLights in VenueLights.VENUES do
		local venue = MatchVenues.LIST[id]
		if not venue then
			warn("[VenueLights] stade inconnu dans MatchVenues : " .. id)
			continue
		end
		task.spawn(function()
			local maps = Workspace:WaitForChild("Maps", 30)
			local model = if maps then maps:WaitForChild(id, 30) else nil
			if not model then
				warn("[VenueLights] modèle Maps." .. id .. " introuvable : lumières non construites")
				return
			end
			buildLights(model, venue.center, venueLights.lights)
		end)
	end
end

return VenueLightService
