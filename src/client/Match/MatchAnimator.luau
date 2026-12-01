--!strict
-- Animations de match d'un joueur (R15 ou R6 selon Config/MatchAnims.RIG ; MATCH-001) : locomotion (attente / marche / course / sprint / conduite de balle selon
-- la vitesse) et actions (défense, arrêt net, gardien, plongeon, tacle, tête), avec fondus, marqueurs « Hit » /
-- « Land » et position du ballon au contact. Données : Config/MatchAnims.
--
-- Source de chaque animation :
--   • `animationId` publié → Animation jouée par l'Animator (production) ;
--   • sinon, en Studio : la KeyframeSequence synchronisée par Rojo (Shared/MatchAnims) est enregistrée à la volée
--     (KeyframeSequenceProvider) — permet de tester avant publication ;
--   • sinon : animation ignorée (avertissement unique), le joueur reste en pose par défaut.
--
--   local anim = MatchAnimator.new(character)
--   anim.setLocomotion(speed, hasBall)      -- à chaque image : Idle / Walk / Run / Sprint / Dribble
--   anim.play("Tackle")                     -- action ponctuelle
--   anim.onMarker("Tackle", "Hit", function() ... end)
--   local ballCFrame = anim.ballAtHit("Header")

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchAnims = require(Shared:WaitForChild("Config"):WaitForChild("MatchAnims"))

-- Seuils de locomotion (studs/s) et vitesse de lecture de référence de chaque cycle.
local MOVE_SPEED = 0.5 -- en dessous : attente
local RUN_SPEED = 8 -- marche en dessous (seuils de Claude Desktop)
local SPRINT_SPEED = 18 -- course en dessous, sprint au-delà
local DRIBBLE_SPRINT_SPEED = 14 -- avec ballon : conduite en dessous, sprint ballon au pied au-delà
local REFERENCE_SPEED = { Walk = 6, Run = 14, Sprint = 24, Dribble = 10, DribbleSprint = 22 }
local FADE = 0.15

export type MatchAnimator = {
	play: (id: string, fade: number?, speed: number?) -> AnimationTrack?,
	stop: (id: string, fade: number?) -> (),
	setLocomotion: (speed: number, hasBall: boolean?) -> (),
	onMarker: (id: string, marker: string, fn: () -> ()) -> RBXScriptConnection?,
	ballAtHit: (id: string) -> CFrame?,
	destroy: () -> (),
}

local MatchAnimator = {}

local resolved: { [string]: string } = {}
local warned: { [string]: boolean } = {}

-- Id d'animation jouable (publié, ou enregistré à la volée en Studio), mis en cache.
local function contentId(id: string): string?
	if resolved[id] then
		return resolved[id]
	end
	local anim = MatchAnims.BY_ID[id]
	if not anim then
		return nil
	end
	if anim.animationId ~= "" then
		resolved[id] = anim.animationId
		return anim.animationId
	end
	if RunService:IsStudio() then
		local folder = Shared:FindFirstChild("MatchAnims")
		local sequence = folder and folder:FindFirstChild(anim.sequence)
		if sequence and sequence:IsA("KeyframeSequence") then
			local ok, temp = pcall(function()
				return KeyframeSequenceProvider:RegisterKeyframeSequence(sequence)
			end)
			if ok and type(temp) == "string" then
				resolved[id] = temp
				return temp
			end
		end
	end
	if not warned[id] then
		warned[id] = true
		warn(
			("[MatchAnimator] animation « %s » non publiée (Config/MatchAnims.animationId vide)"):format(
				id
			)
		)
	end
	return nil
end

function MatchAnimator.new(character: Model): MatchAnimator
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if humanoid and not animator then
		local created = Instance.new("Animator")
		created.Parent = humanoid
		animator = created
	end
	local tracks: { [string]: AnimationTrack } = {}
	local locomotion: string? = nil

	local function track(id: string): AnimationTrack?
		if tracks[id] then
			return tracks[id]
		end
		local anim = MatchAnims.BY_ID[id]
		local content = contentId(id)
		if not animator or not anim or not content then
			return nil
		end
		local animation = Instance.new("Animation")
		animation.AnimationId = content
		local loaded = animator:LoadAnimation(animation)
		loaded.Looped = anim.loop
		loaded.Priority = anim.priority
		tracks[id] = loaded
		return loaded
	end

	local self: MatchAnimator
	self = {
		play = function(id: string, fade: number?, speed: number?): AnimationTrack?
			local t = track(id)
			if t then
				t:Play(fade or FADE, 1, speed or 1)
			end
			return t
		end,
		stop = function(id: string, fade: number?)
			local t = tracks[id]
			if t and t.IsPlaying then
				t:Stop(fade or FADE)
			end
		end,
		-- Cycle de déplacement selon la vitesse ; la vitesse de lecture suit la vitesse réelle.
		setLocomotion = function(speed: number, hasBall: boolean?)
			local id = if speed < MOVE_SPEED
				then "Idle"
				elseif hasBall and speed < DRIBBLE_SPRINT_SPEED then "Dribble"
				elseif hasBall then "DribbleSprint"
				elseif speed < RUN_SPEED then "Walk"
				elseif speed < SPRINT_SPEED then "Run"
				else "Sprint"
			if id ~= locomotion then
				if locomotion then
					self.stop(locomotion)
				end
				locomotion = id
				self.play(id)
			end
			local t = tracks[id]
			local reference = REFERENCE_SPEED[id]
			if t and reference then
				t:AdjustSpeed(math.clamp(speed / reference, 0.5, 1.6))
			end
		end,
		onMarker = function(id: string, marker: string, fn: () -> ()): RBXScriptConnection?
			local t = track(id)
			if not t then
				return nil
			end
			return t:GetMarkerReachedSignal(marker):Connect(fn)
		end,
		-- Position du ballon au contact (marqueur Hit) : point de contact + rayon vers l'avant.
		ballAtHit = function(id: string): CFrame?
			local anim = MatchAnims.BY_ID[id]
			local root = character:FindFirstChild("HumanoidRootPart")
			if not anim or not anim.hitPoint or not (root and root:IsA("BasePart")) then
				return nil
			end
			local radius = MatchAnims.BALL_DIAMETER / 2
			local offset = anim.hitPoint + Vector3.new(0, 0, -radius)
			local world = root.CFrame * CFrame.new(offset)
			-- Jamais sous la pelouse (ex. Receive : contact un peu sous le sol) : sol = racine − hauteur de hanche.
			local rootHeight = if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15
				then humanoid.HipHeight + root.Size.Y / 2
				else 3
			local minY = root.Position.Y - rootHeight + radius
			if world.Position.Y < minY then
				world = world + Vector3.new(0, minY - world.Position.Y, 0)
			end
			return world
		end,
		destroy = function()
			for _, t in tracks do
				t:Stop(0)
				t:Destroy()
			end
			table.clear(tracks)
		end,
	}
	return self
end

return MatchAnimator
