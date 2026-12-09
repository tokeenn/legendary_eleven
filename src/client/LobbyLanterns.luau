--!strict
-- Lanternes célestes du lobby de nuit (Design, [CR-DESIGN-MSG007] pt 6 + correction [CR-DESIGN-LOBBY-EXPORT]) :
-- ~46 lanternes rouge lanterne #ED503F (Neon) qui montent lentement au-dessus de la place, de 14 à 70 m.
-- Un seul ParticleEmitter sur une pièce invisible, côté client ; actif seulement au lobby (Location "Field").
-- La brume du lobby est dans le profil d'ambiance (Shared/Lobby/LobbyMap.ATMOSPHERE, appliqué par ZoneLighting).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Hub = require(Shared:WaitForChild("Config"):WaitForChild("Hub"))

local LobbyLanterns = {}

local METER = Hub.METER
local LANTERN_COUNT = 46
local LIFETIME = 35 -- secondes ; montée 1,5 à 3 studs/s
-- Volume d'apparition : x ±40 m, profondeur -10 à 70 m depuis le centre de la place (vers -Z), 14 à ~50 m de haut.
local CENTER = Hub.LOBBY_ORIGIN + Vector3.new(0, 0, 71) + Vector3.new(0, 0, -30 * METER)
local VOLUME = Vector3.new(80 * METER, 130, 80 * METER)
local BASE_HEIGHT = 14 * METER

local LANTERN_COLOR = Color3.fromHex("ED503F")

local function build(): Part
	local part = Instance.new("Part")
	part.Name = "LobbySkyLanterns"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = VOLUME
	part.CFrame = CFrame.new(CENTER + Vector3.new(0, BASE_HEIGHT + VOLUME.Y / 2, 0))

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Lanterns"
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(LANTERN_COLOR)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Orientation = Enum.ParticleOrientation.FacingCamera
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.6, 0.4),
		NumberSequenceKeypoint.new(1, 1.6, 0.4),
	})
	-- Fondu à l'apparition et à la disparition.
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.06, 0.15),
		NumberSequenceKeypoint.new(0.94, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(LIFETIME * 0.9, LIFETIME * 1.1)
	emitter.Rate = LANTERN_COUNT / LIFETIME
	emitter.Speed = NumberRange.new(1.5, 3)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.SpreadAngle = Vector2.new(4, 4)
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.InAndOut
	emitter.Drag = 0
	emitter.RotSpeed = NumberRange.new(-10, 10)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Parent = part
	-- Nuée déjà en l'air à l'arrivée au lobby.
	emitter:Emit(LANTERN_COUNT)
	part.Parent = workspace
	return part
end

function LobbyLanterns.start()
	local player = Players.LocalPlayer
	local active: Part? = nil
	local function apply()
		local atLobby = player:GetAttribute("Location") == "Field" and player:GetAttribute("MatchZone") == nil
		if atLobby and not active then
			active = build()
		elseif not atLobby and active then
			active:Destroy()
			active = nil
		end
	end
	player:GetAttributeChangedSignal("Location"):Connect(apply)
	player:GetAttributeChangedSignal("MatchZone"):Connect(apply)
	apply()
end

return LobbyLanterns
