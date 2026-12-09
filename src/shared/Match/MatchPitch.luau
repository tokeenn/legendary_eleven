--!strict
-- Terrain du match en 3D (MATCH-001) : convertit le repère des formations (Config/Formations : x de 0 à 100 de
-- gauche à droite, y de 0 = but défendu à 100 = but adverse) en positions sur la pelouse du terrain choisi
-- (Config/MatchVenues : Stade National, Nova, Collège des Tilleuls, Académie).
-- L'équipe à domicile attaque dans le sens de `venue.axis` ; l'équipe extérieure est le miroir.
-- En 4v4 (« quick »), la zone de jeu est réduite au centre de la pelouse (MatchVenues.QUICK_SCALE).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchVenues =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("MatchVenues"))

export type Side = "home" | "away"

local MatchPitch = {}

-- Terrain courant (id de MatchVenues.LIST) et dimensions de la zone de jeu.
MatchPitch.STADIUM = "NationalStadium"
local venue: MatchVenues.Venue = MatchVenues.LIST.NationalStadium
local halfLength = venue.halfLength
local halfWidth = venue.halfWidth
-- Marge devant chaque but (studs), pour que le gardien soit dans sa surface et les attaquants avant la ligne.
local GOAL_MARGIN = 10

-- Choisit le terrain du match ; `format` « quick » = zone 4v4 réduite.
function MatchPitch.setStadium(name: string, format: string?)
	venue = MatchVenues.LIST[name] or MatchVenues.LIST.NationalStadium
	MatchPitch.STADIUM = venue.id
	local quick = format == "quick" and venue.court ~= true -- un terrain 4v4 dédié est déjà à la bonne taille
	halfLength = venue.halfLength * (if quick then MatchVenues.QUICK_SCALE.length else 1)
	halfWidth = venue.halfWidth * (if quick then MatchVenues.QUICK_SCALE.width else 1)
end

function MatchPitch.venue(): MatchVenues.Venue
	return venue
end

-- Demi-longueur de la zone de jeu (studs) : sert à mettre les distances de jeu à l'échelle du terrain.
function MatchPitch.halfLength(): number
	return halfLength
end

function MatchPitch.halfWidth(): number
	return halfWidth
end

local function lateral(): Vector3
	return Vector3.new(-venue.axis.Z, 0, venue.axis.X)
end

-- Position monde (au sol) d'une place de formation pour un camp.
function MatchPitch.slotToWorld(x: number, y: number, side: Side): Vector3?
	local usable = halfLength - GOAL_MARGIN
	local along = -usable + (y / 100) * usable * 2 -- −usable (son but) → +usable (but adverse)
	local across = ((x - 50) / 100) * halfWidth * 2
	if side == "away" then
		along, across = -along, -across
	end
	return venue.center + venue.axis * along + lateral() * across
end

-- Inverse de slotToWorld : point du monde → repère de formation du camp (x 0–100 en largeur, y 0 = son but, 100 = but adverse).
function MatchPitch.worldToSlot(p: Vector3, side: Side): (number, number)
	local usable = halfLength - GOAL_MARGIN
	local rel = p - venue.center
	local along, across = rel:Dot(venue.axis), rel:Dot(lateral())
	if side == "away" then
		along, across = -along, -across
	end
	return 50 + across / (halfWidth * 2) * 100, (along + usable) / (usable * 2) * 100
end

-- Direction d'attaque d'un camp, dans le monde (unitaire, horizontale).
function MatchPitch.attackDirection(side: Side): Vector3
	return if side == "home" then venue.axis else -venue.axis
end

-- Centre du but attaqué par un camp (monde).
function MatchPitch.goalToWorld(side: Side): Vector3?
	return venue.center + MatchPitch.attackDirection(side) * halfLength
end

return MatchPitch
