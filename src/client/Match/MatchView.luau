--!strict
-- Match en 3D (MATCH-001) : rejoue sur la pelouse du Stade National les événements du moteur serveur
-- (MatchEvent : start / phase / duel / goal / end) — le moteur (MatchService) ne change pas, il décide ; cette vue
-- ne fait que montrer. Joueurs = mannequins R6 locaux (MatchRig) aux places de leur formation (MatchPitch),
-- animations de Claude Desktop (MatchAnimator), ballon, caméra de retransmission. Activée par Features.MATCH_3D.
-- Fonctionne de 4 à 11 joueurs par équipe (aucune hypothèse sur l'effectif).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Features = require(Shared:WaitForChild("Config"):WaitForChild("Features"))
local MatchAnims = require(Shared:WaitForChild("Config"):WaitForChild("MatchAnims"))
local Kits = require(Shared:WaitForChild("Config"):WaitForChild("Kits"))
local MatchPitch = require(Shared:WaitForChild("Match"):WaitForChild("MatchPitch"))
local MatchRig = require(script.Parent.MatchRig)
local MatchAnimator = require(script.Parent.MatchAnimator)

type Side = MatchPitch.Side

-- Vitesses (studs/s) et réglages de mise en scène.
local SPRINT = 26
local JOG = 14
local BALL_SPEED = 70
local CAMERA_HEIGHT = 46
local CAMERA_BACK = 74
local CAMERA_LERP = 0.06
-- Test 4v4 (demande du créateur, 2026-12-01) : vue de haut simple + déplacements d'équipe.
local TOP_DOWN = true
local TOP_HEIGHT = 150
local TOP_BACK = 55

-- Maillot d'une équipe (Config/Kits), envoyé par le serveur dans l'événement « start ».
local function kitFor(id: unknown, fallback: string): MatchRig.Kit
	local kit = Kits.get(id) or Kits.BY_ID[fallback]
	return {
		shirt = kit.colors.shirt,
		shorts = kit.colors.shorts,
		shirtTemplate = kit.shirt,
		pantsTemplate = kit.pants,
	}
end

type Actor = {
	model: Model,
	root: BasePart,
	anim: MatchAnimator.MatchAnimator,
	slot: Vector3, -- place de formation (monde)
	height: number, -- hauteur de la racine au-dessus du sol (R6 / R15)
	target: Vector3,
	speed: number,
	side: Side,
	role: string, -- poste (GK / DF / MF / FW)
}

local MatchView = {}

local folder: Folder? = nil
local teams: { [Side]: { Actor } } = { home = {}, away = {} }
local ball: Part? = nil
local carrier: Actor? = nil -- joueur qui a le ballon au pied
local ballTarget: Vector3? = nil
local ballArc = 0 -- hauteur de cloche du vol en cours
local ballFrom: Vector3? = nil
local stepConnection: RBXScriptConnection? = nil
local cameraFocus: Vector3? = nil
local pitchCenter: Vector3? = nil
local pitchLength = 1

local function actor(side: Side, index: unknown): Actor?
	if type(index) ~= "number" then
		return nil
	end
	return teams[side][index]
end

local function other(side: Side): Side
	return if side == "home" then "away" else "home"
end

local function ground(position: Vector3): Vector3
	return position -- la pelouse est plane ; MatchPitch renvoie déjà des points au sol
end

-- Hauteur de la racine au-dessus du sol : R15 = HipHeight + demi-racine (≈ 3,19, relevé r15_blocky.json) ; R6 = 3.
local function rootHeight(model: Model, root: BasePart): number
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		return humanoid.HipHeight + root.Size.Y / 2
	end
	return 3
end

local function clear()
	if stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
	for _, list in teams do
		for _, a in list do
			a.anim.destroy()
		end
	end
	teams = { home = {}, away = {} }
	if folder then
		folder:Destroy()
		folder = nil
	end
	ball, carrier, ballTarget, ballFrom, cameraFocus = nil, nil, nil, nil, nil
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

-- Tout le monde reprend sa place (coup d'envoi, après un but).
local function resetPositions()
	for _, list in teams do
		for _, a in list do
			a.target = a.slot
			a.speed = JOG
		end
	end
	carrier = nil
	if ball then
		local center = MatchPitch.slotToWorld(50, 50, "home")
		if center then
			ballTarget = center + Vector3.new(0, MatchAnims.BALL_DIAMETER / 2, 0) -- posé sur la pelouse
			ballFrom, ballArc = ball.Position, 0
		end
	end
end

-- Bloc d'équipe qui avance (attaque) ou recule (défense) vers le ballon.
local function shiftTeam(side: Side, forward: number)
	for _, a in teams[side] do
		a.target = a.slot + MatchPitch.attackDirection(side) * forward
		a.speed = JOG
	end
end

local function sendBall(to: Vector3, arc: number)
	if not ball then
		return
	end
	carrier = nil
	ballFrom, ballTarget, ballArc = ball.Position, to, arc
end

-- Déplacements d'équipe (test 4v4, demande du créateur) : le plus proche presse le ballon, les autres gardent
-- la forme ; la ligne recule quand l'adversaire avance et monte quand on attaque. Le serveur reste décideur :
-- cette fonction ne fait que choisir les cibles à chaque image.
local function updateAI()
	if not ball or not pitchCenter then
		return
	end
	local ballPos = ball.Position
	for _, side in { "home", "away" } :: { Side } do
		local list = teams[side]
		if #list > 0 then
			local dir = MatchPitch.attackDirection(side)
			local lateral = dir:Cross(Vector3.yAxis)
			local progress = math.clamp((ballPos - pitchCenter):Dot(dir) / (pitchLength * 0.5), -1, 1)
			local weHave = carrier ~= nil and carrier.side == side

			local nearest: Actor? = nil
			local nearestDist = math.huge
			for _, a in list do
				if a.role ~= "GK" then
					local distance = (a.root.Position - ballPos).Magnitude
					if distance < nearestDist then
						nearest, nearestDist = a, distance
					end
				end
			end

			for _, a in list do
				if a.role == "GK" then
					-- Gardien : sur sa ligne, suit le ballon latéralement (max ±16 studs).
					local defendGoal = MatchPitch.goalToWorld(other(side))
					if defendGoal then
						local across = math.clamp((ballPos - defendGoal):Dot(lateral), -16, 16)
						a.target = Vector3.new(defendGoal.X, a.slot.Y, defendGoal.Z)
							- dir * 16
							+ lateral * across
						a.speed = JOG
					end
				elseif a == carrier then
					-- Porteur : conduit vers le but adverse.
					local goal = MatchPitch.goalToWorld(side)
					if goal then
						a.target = Vector3.new(goal.X, a.slot.Y, goal.Z) - dir * 18
						a.speed = JOG * 1.25
					end
				elseif a == nearest then
					if weHave then
						-- Appui : se démarque devant le porteur, en restant dans son couloir.
						local across = math.clamp((ballPos - a.slot):Dot(lateral) * 0.2, -10, 10)
						a.target = a.slot + dir * (progress * 50 + 25) + lateral * across
						a.target = Vector3.new(a.target.X, a.slot.Y, a.target.Z)
						a.speed = SPRINT
					else
						-- Le plus proche presse le porteur (ou le ballon libre).
						local target = if carrier then carrier.root.Position else ballPos
						a.target = Vector3.new(target.X, a.slot.Y, target.Z)
						a.speed = SPRINT
					end
				else
					-- Forme : la ligne suit le ballon (recul quand l'adversaire avance, montée quand on attaque).
					local shift = progress * 55
					if not weHave then
						shift -= 20
					end
					local target = a.slot + dir * math.clamp(shift, -110, 110)
					local across = math.clamp((ballPos - a.slot):Dot(lateral) * 0.22, -10, 10)
					target += lateral * across
					a.target = Vector3.new(target.X, a.slot.Y, target.Z)
					a.speed = JOG
				end
			end
		end
	end
end

local function step(dt: number)
	updateAI()
	for _, list in teams do
		for _, a in list do
			local offset = a.target - a.root.Position
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local distance = flat.Magnitude
			local move = math.min(distance, a.speed * dt)
			local position = a.root.Position
			local facing = a.root.CFrame.LookVector
			if distance > 0.2 then
				position += flat.Unit * move
				facing = flat.Unit
			elseif ball then
				local toBall = ball.Position - position
				local flatBall = Vector3.new(toBall.X, 0, toBall.Z)
				if flatBall.Magnitude > 0.5 then
					facing = flatBall.Unit
				end
			end
			a.root.CFrame = CFrame.lookAt(position, position + facing)
			a.anim.setLocomotion(if distance > 0.2 then a.speed else 0, carrier == a)
		end
	end
	if ball then
		if carrier then
			-- Ballon au pied, devant le porteur.
			local drop = carrier.height - MatchAnims.BALL_DIAMETER / 2
			ball.Position = (carrier.root.CFrame * CFrame.new(0, -drop, -1.8)).Position
		elseif ballTarget and ballFrom then
			local total = (ballTarget - ballFrom).Magnitude
			local flat = ballTarget - ball.Position
			if flat.Magnitude <= BALL_SPEED * dt or total < 0.01 then
				ball.Position = ballTarget
				ballTarget = nil
			else
				local next = ball.Position + flat.Unit * BALL_SPEED * dt
				local progress = 1 - (ballTarget - next).Magnitude / total
				ball.Position = next + Vector3.new(0, math.sin(progress * math.pi) * ballArc * 0.15, 0)
			end
		end
		-- Caméra : vue de haut du test 4v4 (le ballon reste au centre), sinon retransmission de côté.
		local camera = workspace.CurrentCamera
		cameraFocus = if cameraFocus then cameraFocus:Lerp(ball.Position, CAMERA_LERP) else ball.Position
		local focus = cameraFocus :: Vector3
		camera.CameraType = Enum.CameraType.Scriptable
		if TOP_DOWN then
			camera.CFrame = CFrame.lookAt(focus + Vector3.new(0, TOP_HEIGHT, TOP_BACK), focus)
		else
			local side = MatchPitch.attackDirection("home"):Cross(Vector3.yAxis)
			camera.CFrame =
				CFrame.lookAt(focus + side * CAMERA_BACK + Vector3.new(0, CAMERA_HEIGHT, 0), focus)
		end
	end
end

-- ─── Événements ─────────────────────────────────────────────────────────────

local function onStart(event: { [string]: any })
	clear()
	local map = workspace:FindFirstChild("Maps")
	if not map then
		return
	end
	local kits: { [Side]: MatchRig.Kit } = {
		home = kitFor(event.homeKit, Kits.DEFAULT),
		away = kitFor(event.awayKit, "opponent"),
	}
	folder = Instance.new("Folder")
	folder.Name = "Match3D"
	folder.Parent = workspace
	for _, side in { "home", "away" } :: { Side } do
		local team = event[side]
		local list = (team and team.players) or {}
		for i, p in list do
			local slot = MatchPitch.slotToWorld(p.x or 50, p.y or 50, side)
			if not slot then
				clear()
				return
			end
			local model = MatchRig.build(kits[side], ("%s_%d"):format(side, i), MatchAnims.RIG)
			model.Parent = folder
			local root = model.PrimaryPart :: BasePart
			local height = rootHeight(model, root)
			local position = ground(slot) + Vector3.new(0, height, 0)
			root.CFrame = CFrame.lookAt(position, position + MatchPitch.attackDirection(side))
			table.insert(teams[side], {
				model = model,
				root = root,
				anim = MatchAnimator.new(model),
				slot = position,
				height = height,
				target = position,
				speed = JOG,
				side = side,
				role = if type(p.role) == "string" then p.role else "MF",
			})
		end
	end
	local b = Instance.new("Part")
	b.Name = "Ball"
	b.Shape = Enum.PartType.Ball
	b.Size = Vector3.one * MatchAnims.BALL_DIAMETER
	b.Color = Color3.new(1, 1, 1)
	b.Material = Enum.Material.SmoothPlastic
	b.Anchored = true
	b.CanCollide = false
	b.CanQuery = false
	b.Parent = folder
	local center = MatchPitch.slotToWorld(50, 50, "home")
	b.Position = (center or Vector3.zero) + Vector3.new(0, MatchAnims.BALL_DIAMETER / 2, 0)
	ball = b
	-- Repères de la pelouse (mètres Blender → studs) pour les déplacements d'équipe.
	pitchCenter = center
	local own = MatchPitch.slotToWorld(50, 0, "home")
	local far = MatchPitch.slotToWorld(50, 100, "home")
	if own and far then
		pitchLength = (far - own).Magnitude
	end
	stepConnection = RunService.RenderStepped:Connect(step)
end

local function onPhase(event: { [string]: any })
	local side: Side = if event.attackingSide == "away" then "away" else "home"
	local defending = other(side)
	local attacker = actor(side, event[side])
	local defender = actor(defending, event[defending])
	if not attacker then
		return
	end
	shiftTeam(side, if event.shot then 40 else 22)
	shiftTeam(defending, -12)
	carrier = attacker
	ballTarget = nil
	local lane = attacker.slot -- reste dans son couloir
	local attackDir = MatchPitch.attackDirection(side)
	local goal = MatchPitch.goalToWorld(side)
	if event.shot and goal then
		-- Position de tir à ~20 m du but, gardien sur sa ligne.
		attacker.target = Vector3.new(goal.X, lane.Y, goal.Z)
			- attackDir * 70
			+ (lane - goal) * Vector3.new(1, 0, 1) * 0.15
		if defender then
			defender.target = Vector3.new(goal.X, defender.slot.Y, goal.Z) - attackDir * 4
		end
	else
		attacker.target = lane + attackDir * 55
		if defender then
			defender.target = attacker.target + attackDir * 7
		end
	end
	attacker.speed = SPRINT
	if defender then
		defender.speed = SPRINT
	end
end

local function onDuel(event: { [string]: any })
	local side: Side = if event.attackingSide == "away" then "away" else "home"
	local defending = other(side)
	local attacker = actor(side, event[side])
	local defender = actor(defending, event[defending])
	if not attacker then
		return
	end
	local attackKind = if side == "home" then event.homeKind else event.awayKind
	local attackerWins = event.winner == side
	if attackKind == "Shot" then
		attacker.anim.play("Shot")
		local goal = MatchPitch.goalToWorld(side)
		if defender then
			defender.anim.play("GKSave")
		end
		if attackerWins and goal then
			sendBall(goal + MatchPitch.attackDirection(side) * 4 + Vector3.new(0, 4, 0), 18)
		elseif defender then
			sendBall(defender.root.Position, 10)
			task.delay(0.6, function()
				carrier = defender
				defender.anim.play("Receive")
			end)
		end
	else
		if defender then
			defender.anim.play("Tackle")
		end
		if not attackerWins and defender then
			attacker.anim.play("Stop")
			task.delay(0.5, function()
				carrier = defender
				defender.anim.play("Receive")
			end)
		end
	end
end

local function onGoal(event: { [string]: any })
	-- Célébration de l'équipe qui marque, déception de l'autre, puis replacement.
	local scorers: Side = if event.side == "away" then "away" else "home"
	for _, a in teams[scorers] do
		a.target = a.root.Position
		a.anim.play("Celebrate")
	end
	for _, a in teams[other(scorers)] do
		a.target = a.root.Position
		a.anim.play("Dejected")
	end
	task.delay(2.2, function()
		for _, list in teams do
			for _, a in list do
				a.anim.stop("Celebrate")
				a.anim.stop("Dejected")
			end
		end
		resetPositions()
	end)
end

function MatchView.start()
	-- Test en Studio : attribut « DevMatch3D » sur Workspace = vue 3D du match sans changer le drapeau publié.
	local devFlag = RunService:IsStudio() and workspace:GetAttribute("DevMatch3D") == true -- jamais en ligne
	if not (Features.MATCH_3D or devFlag) then
		return
	end
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local matchEvent = remotes:WaitForChild("MatchEvent") :: RemoteEvent
	matchEvent.OnClientEvent:Connect(function(event: { [string]: any })
		if type(event) ~= "table" then
			return
		end
		if event.type == "start" then
			onStart(event)
		elseif not folder then
			return
		elseif event.type == "phase" then
			onPhase(event)
		elseif event.type == "duel" then
			onDuel(event)
		elseif event.type == "goal" then
			onGoal(event)
		elseif event.type == "end" then
			task.delay(1.5, clear)
		end
	end)
end

return MatchView
