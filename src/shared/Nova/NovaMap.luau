--!strict
-- Stade Invasion Nova (MATCH-LOOP) : carte importée `Workspace.Maps.InvasionNova`.
-- `nova.json` donne les repères en studs, Y haut, relatifs au point central du terrain (origine de la carte).
-- La carte est posée à `NovaMap.ORIGIN` (attribut « Origin »), échelle 3,571 (attribut « Scale »).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))

local NovaMap = {}

NovaMap.MAP_NAME = "InvasionNova"
NovaMap.ORIGIN = Vector3.new(20000, 300, 0)

-- Repères de `assets/blender/nova/export/nova.json` (studs, relatifs au centre du terrain).
NovaMap.HOME_ENTRANCE = Vector3.new(-371.43, 0.71, 0)
NovaMap.HOME_PITCH_ENTRY = Vector3.new(-185.71, 0.71, 0)
NovaMap.AWAY_ENTRANCE = Vector3.new(371.43, 0.71, 0)
NovaMap.AWAY_PITCH_ENTRY = Vector3.new(185.71, 0.71, 0)
NovaMap.CENTER = Vector3.new(0, 0, 0)

function NovaMap.find(): Model?
	return StadiumMap.find(NovaMap.MAP_NAME)
end

function NovaMap.origin(): Vector3
	local map = NovaMap.find()
	local origin = if map then map:GetAttribute("Origin") else nil
	return if typeof(origin) == "Vector3" then origin else NovaMap.ORIGIN
end

function NovaMap.toWorld(localStuds: Vector3): Vector3
	return NovaMap.origin() + localStuds
end

-- Apparition devant l'entrée de l'équipe (portail ouest), face au terrain.
function NovaMap.spawnCFrame(): CFrame?
	local map = NovaMap.find()
	if not map then
		return nil
	end
	local origin = NovaMap.origin()
	local position = origin + NovaMap.HOME_ENTRANCE + Vector3.new(0, 3, 0)
	return CFrame.lookAt(position, Vector3.new(origin.X, position.Y, origin.Z))
end

return NovaMap
