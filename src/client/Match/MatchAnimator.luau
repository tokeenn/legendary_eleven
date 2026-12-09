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
--
-- TRAIN-001 : `new(character, anims, folderName)` accepte un autre jeu d'animations (Config/TrainAnims,
-- KeyframeSequence dans Shared/TrainAnims). Sans argument : Config/MatchAnims, comme avant.

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchAnims = require(Shared:WaitForChild("Config"):WaitForChild("MatchAnims"))

-- Seuils de locomotion (studs/s) et vitesse de lecture de référence de chaque cycle.
local MOVE_SPEED = 0.5 -- en dessous : attente
local RUN_SPEED = 5.5 -- marche en dessous (seuils de Claude Desktop)
local SPRINT_SPEED = 14 -- course en dessous, sprint au-delà
local DRIBBLE_SPRINT_SPEED = 11 -- avec ballon : conduite en dessous, sprint ballon au pied au-delà
local REFERENCE_SPEED = { Walk = 6, Run = 14, Sprint = 24, Dribble = 10, DribbleSprint = 22 }
local FADE = 0.15
-- Passage d'un cycle de déplacement à l'autre (attente / marche / course / sprint) : fondu plus long et hystérésis,
-- pour un début et une fin de course naturels (créateur, 2026-12-04 : « un début et une fin aux animations »).
local LOCOMOTION_FADE = 0.3
local LOCOMOTION_HYSTERESIS = 1.2 -- studs/s : on ne change de cycle qu'en franchissant nettement un seuil

-- Diagnostic : une animation qui ne se charge pas (propriétaire différent de celui du jeu, id faux) garde une durée
-- nulle et ne joue rien, en silence. On le signale une fois par id dans la console.
local reportedFailures: { [string]: boolean } = {}
local function checkLoaded(loaded: AnimationTrack, label: string)
	-- 25 s : au démarrage d'un match (entrée des joueurs comprise : 7 clips de plus par joueur), 22 personnages chargent leurs pistes en même temps ; à 4 s, une piste valide
	-- (Idle, même propriétaire) était parfois encore en cours de chargement → fausse alerte.
	task.delay(25, function()
		if loaded.Length == 0 and not reportedFailures[label] then
			reportedFailures[label] = true
			warn(
				("[MatchAnimator] animation NON chargée : %s (propriétaire ≠ jeu ou id invalide)"):format(
					label
				)
			)
		end
	end)
end

export type MatchAnimator = {
	play: (id: string, fade: number?, speed: number?) -> AnimationTrack?,
	playRaw: (animationId: string, fade: number?, speed: number?) -> AnimationTrack?,
	stopRaw: (animationId: string, fade: number?) -> (),
	stop: (id: string, fade: number?) -> (),
	setLocomotion: (speed: number, hasBall: boolean?) -> (),
	onMarker: (id: string, marker: string, fn: () -> ()) -> RBXScriptConnection?,
	ballAtHit: (id: string) -> CFrame?,
	destroy: () -> (),
}

local MatchAnimator = {}

-- Enregistrement de test (Studio) : reçoit chaque animation réellement jouée (id, raw).
local playHook: ((id: string, raw: boolean) -> ())? = nil

function MatchAnimator.setPlayHook(hook: ((id: string, raw: boolean) -> ())?)
	playHook = hook
end

type AnimSet = {
	BY_ID: { [string]: any },
	BALL_DIAMETER: number?,
}

local resolved: { [string]: string } = {}
local warned: { [string]: boolean } = {}

-- Id d'animation jouable (publié, ou enregistré à la volée en Studio), mis en cache par jeu d'animations.
local function contentId(anims: AnimSet, sequenceFolder: string, id: string): string?
	local key = sequenceFolder .. ":" .. id
	if resolved[key] then
		return resolved[key]
	end
	local anim = anims.BY_ID[id]
	if not anim then
		return nil
	end
	if anim.animationId ~= "" then
		resolved[key] = anim.animationId
		return anim.animationId
	end
	if RunService:IsStudio() then
		local folder = Shared:FindFirstChild(sequenceFolder)
		local sequence = folder and folder:FindFirstChild(anim.sequence)
		if sequence and sequence:IsA("KeyframeSequence") then
			local ok, temp = pcall(function()
				return KeyframeSequenceProvider:RegisterKeyframeSequence(sequence)
			end)
			if ok and type(temp) == "string" then
				resolved[key] = temp
				return temp
			end
		end
	end
	if not warned[key] then
		warned[key] = true
		warn(
			("[MatchAnimator] animation « %s » non publiée (Config/%s.animationId vide)"):format(
				id,
				sequenceFolder
			)
		)
	end
	return nil
end

function MatchAnimator.new(character: Model, animSet: AnimSet?, sequenceFolder: string?): MatchAnimator
	local anims: AnimSet = animSet or MatchAnims
	local folderName = sequenceFolder or "MatchAnims"
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if humanoid and not animator then
		local created = Instance.new("Animator")
		created.Parent = humanoid
		animator = created
	end
	local tracks: { [string]: AnimationTrack } = {}
	local locomotion: string? = nil

	-- Piste brute : animation publiée hors du lot MatchAnims (interactions v2, séquences).
	local function rawTrack(animationId: string): AnimationTrack?
		local key = "raw:" .. animationId
		if tracks[key] then
			return tracks[key]
		end
		if not animator or animationId == "" then
			return nil
		end
		local animation = Instance.new("Animation")
		animation.AnimationId = animationId
		local loaded = animator:LoadAnimation(animation)
		loaded.Looped = false
		loaded.Priority = Enum.AnimationPriority.Action
		tracks[key] = loaded
		checkLoaded(loaded, animationId)
		return loaded
	end

	local function track(id: string): AnimationTrack?
		if tracks[id] then
			return tracks[id]
		end
		local anim = anims.BY_ID[id]
		local content = contentId(anims, folderName, id)
		if not animator or not anim or not content then
			return nil
		end
		local animation = Instance.new("Animation")
		animation.AnimationId = content
		local loaded = animator:LoadAnimation(animation)
		loaded.Looped = anim.loop
		loaded.Priority = anim.priority
		tracks[id] = loaded
		checkLoaded(loaded, id .. " (" .. content .. ")")
		return loaded
	end

	local self: MatchAnimator
	self = {
		play = function(id: string, fade: number?, speed: number?): AnimationTrack?
			local t = track(id)
			if t then
				t:Play(fade or FADE, 1, speed or 1)
				if playHook then
					playHook(id, false)
				end
			end
			return t
		end,
		stop = function(id: string, fade: number?)
			local t = tracks[id]
			if t and t.IsPlaying then
				t:Stop(fade or FADE)
			end
		end,
		playRaw = function(animationId: string, fade: number?, speed: number?): AnimationTrack?
			local t = rawTrack(animationId)
			if t then
				t:Play(fade or FADE, 1, speed or 1)
				if playHook then
					playHook(animationId, true)
				end
			end
			return t
		end,
		stopRaw = function(animationId: string, fade: number?)
			local t = tracks["raw:" .. animationId]
			if t and t.IsPlaying then
				t:Stop(fade or FADE)
			end
		end,
		-- Cycle de déplacement selon la vitesse ; la vitesse de lecture suit la vitesse réelle.
		setLocomotion = function(speed: number, hasBall: boolean?)
			-- Hystérésis : autour d'un seuil, on garde le cycle en cours (plus de bascule marche/course à chaque image).
			local margin = if locomotion == "Idle" then 0 else LOCOMOTION_HYSTERESIS
			local function below(threshold: number, cycleAbove: string): boolean
				if locomotion == cycleAbove then
					return speed < threshold - margin
				end
				return speed < threshold
			end
			local id = if speed < MOVE_SPEED
				then "Idle"
				elseif hasBall and below(DRIBBLE_SPRINT_SPEED, "DribbleSprint") then "Dribble"
				elseif hasBall then "DribbleSprint"
				elseif below(RUN_SPEED, "Run") then "Walk"
				elseif below(SPRINT_SPEED, "Sprint") then "Run"
				else "Sprint"
			local current = tracks[id]
			if id ~= locomotion then
				if locomotion then
					self.stop(locomotion, LOCOMOTION_FADE)
				end
				locomotion = id
				self.play(id, LOCOMOTION_FADE)
			elseif current and not current.IsPlaying then
				-- Cycle coupé par une action ou une séquence (arrêt des pistes) : on le relance, sinon le joueur
				-- restait figé dans la dernière pose.
				self.play(id)
			end
			local t = tracks[id]
			local reference = REFERENCE_SPEED[id]
			if t and reference then
				t:AdjustSpeed(math.clamp(speed / reference, 0.35, 1.6))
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
			local anim = anims.BY_ID[id]
			local root = character:FindFirstChild("HumanoidRootPart")
			if not anim or not anim.hitPoint or not (root and root:IsA("BasePart")) then
				return nil
			end
			local radius = (anims.BALL_DIAMETER or MatchAnims.BALL_DIAMETER) / 2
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
