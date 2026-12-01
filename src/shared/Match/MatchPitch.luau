--!strict
-- Terrain du match en 3D (MATCH-001) : convertit le repère des formations (Config/Formations : x de 0 à 100 de
-- gauche à droite, y de 0 = but défendu à 100 = but adverse) en positions sur la pelouse du Stade National.
-- Pelouse : 105 × 68 m centrée sur CenterSpot, longueur sur l'axe X de Blender (build_stade.py : PX 52,5, PY 34).
-- L'équipe à domicile attaque vers +X Blender ; l'équipe extérieure est le miroir (elle attaque vers −X).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))
local StadiumData = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumData"))

export type Side = "home" | "away"

local MatchPitch = {}

MatchPitch.HALF_LENGTH = 52.5 -- m (Blender)
MatchPitch.HALF_WIDTH = 34 -- m
-- Les formations n'utilisent pas tout le terrain : marge devant chaque but (m), pour que le gardien soit dans sa
-- surface et les attaquants avant la ligne.
MatchPitch.GOAL_MARGIN = 3

-- Position Blender (m, au sol) d'une place de formation pour un camp.
function MatchPitch.slotToBlender(x: number, y: number, side: Side): Vector3
	local usable = MatchPitch.HALF_LENGTH - MatchPitch.GOAL_MARGIN
	local along = -usable + (y / 100) * usable * 2 -- −usable (son but) → +usable (but adverse)
	local across = ((x - 50) / 100) * MatchPitch.HALF_WIDTH * 2
	local center = StadiumData.MARKERS.CenterSpot
	if side == "away" then
		along, across = -along, -across
	end
	return Vector3.new(center.X + along, center.Y + across, center.Z)
end

-- Position monde d'une place de formation, ou nil si le stade n'est pas chargé.
function MatchPitch.slotToWorld(x: number, y: number, side: Side): Vector3?
	local map = StadiumMap.find()
	local frame = map and StadiumMap.frame(map)
	if not frame then
		return nil
	end
	return StadiumMap.toWorld(frame, MatchPitch.slotToBlender(x, y, side))
end

-- Direction d'attaque d'un camp, dans le monde (unitaire, horizontale).
function MatchPitch.attackDirection(side: Side): Vector3
	return StadiumMap.direction(Vector3.new(if side == "home" then 1 else -1, 0, 0))
end

-- Centre du but attaqué par un camp (monde), ou nil.
function MatchPitch.goalToWorld(side: Side): Vector3?
	local map = StadiumMap.find()
	local frame = map and StadiumMap.frame(map)
	if not frame then
		return nil
	end
	local center = StadiumData.MARKERS.CenterSpot
	local x = center.X + (if side == "home" then MatchPitch.HALF_LENGTH else -MatchPitch.HALF_LENGTH)
	return StadiumMap.toWorld(frame, Vector3.new(x, center.Y, center.Z))
end

return MatchPitch
