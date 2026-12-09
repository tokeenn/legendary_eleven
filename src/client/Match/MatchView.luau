--!strict
-- Match en 3D (MATCH-001) : rejoue sur la pelouse du Stade National les événements du moteur serveur
-- (MatchEvent : start / phase / duel / goal / end) — le moteur (MatchService) ne change pas, il décide ; cette vue
-- ne fait que montrer. Joueurs = mannequins R6 locaux (MatchRig) aux places de leur formation (MatchPitch),
-- animations de Claude Desktop (MatchAnimator), ballon, caméra de retransmission.
-- Fonctionne de 4 à 11 joueurs par équipe (aucune hypothèse sur l'effectif).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchAnims = require(Shared:WaitForChild("Config"):WaitForChild("MatchAnims"))
local MatchInteractions = require(Shared:WaitForChild("Config"):WaitForChild("MatchInteractions"))
local SigClips =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("SigClips"))
local Techniques =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Techniques"))
local SigClipPlayer = require(script.Parent.SigClipPlayer)
local MatchSequences = require(Shared:WaitForChild("Config"):WaitForChild("MatchSequences"))
local MatchPitch = require(Shared:WaitForChild("Match"):WaitForChild("MatchPitch"))
local PlayShape = require(Shared:WaitForChild("Match"):WaitForChild("PlayShape"))
local MatchRig = require(script.Parent.MatchRig)
local MatchAnimator = require(script.Parent.MatchAnimator)
local MatchPlays = require(Shared:WaitForChild("Config"):WaitForChild("MatchPlays"))
-- Modules peu utilisés, regroupés (limite Luau de 200 registres locaux au niveau du module).
local Lib = {
	Kits = require(Shared:WaitForChild("Config"):WaitForChild("Kits")),
	MatchVenues = require(Shared:WaitForChild("Config"):WaitForChild("MatchVenues")),
	UIImages = require(Shared:WaitForChild("Config"):WaitForChild("UIImages")),
	PlayerCatalog = require(Shared:WaitForChild("Config"):WaitForChild("PlayerCatalog")),
	Rarities = require(Shared:WaitForChild("Config"):WaitForChild("Rarities")),
	Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme")),
	MatchEntrancePlayer = require(script.Parent.MatchEntrancePlayer),
	MatchReadyUI = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("MatchReadyUI")),
	MatchIntro = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("MatchIntro")),
}

type Side = MatchPitch.Side

-- Vitesses (studs/s) et réglages de mise en scène.
local SPRINT = 10.5 -- ralenti (créateur, 2026-12-04 puis 2026-12-08 : « la course est trop rapide »)
local JOG = 6.5
local WALK = 3.2
local CARRY_FAST, CARRY_SLOW = 9.5, 7 -- porteur : conduite rapide / près du but
local BALL_SPEED = 38 -- passes lisibles à l'œil
local SLIDE_SPEED = 10 -- studs/s (temps réel) : écartement des joueurs figés autour d'une interaction
local BOX_DEPTH = 59 -- studs : profondeur de la surface de réparation (16,5 m) sur la grande pelouse
local CAMERA_LERP = 0.12 -- amorti du point visé (0,07/image à 30 i/s)
-- Réalisation « production » (créateur, 2026-12-03 : « alterner entre zoom, changement d'angle et grand plan, pas un
-- zoom constant ») : une suite de plans, changés toutes les quelques secondes, avec des transitions douces.
-- back / height : recul et hauteur de la caméra (studs) ; angle : rotation autour du point visé (degrés, 0 = bord
-- de touche) ; fov : focale ; seconds : durée du plan.
type Shot = { name: string, back: number, height: number, angle: number, fov: number, seconds: number }
local SHOTS: { Shot } = {
	-- Plans rapprochés et plus plongeants (revue visuelle 2026-12-06 : 50-70 % de tribunes à l'image, joueurs minuscules).
	{ name = "large", back = 58, height = 50, angle = 0, fov = 50, seconds = 6 },
	{ name = "moyen", back = 50, height = 36, angle = 0, fov = 44, seconds = 5 },
	{ name = "angle", back = 48, height = 30, angle = 38, fov = 46, seconds = 4.5 },
	-- Plans serrés remontés (créateur, 2026-12-05 : bugs caméra) : à 13 studs de haut, le porteur sortait du cadre
	-- dès qu'il accélérait ou que le ballon partait.
	{ name = "serré", back = 40, height = 26, angle = -12, fov = 44, seconds = 3.5 },
	{ name = "large", back = 58, height = 50, angle = 0, fov = 50, seconds = 5 },
	{ name = "dos", back = 48, height = 34, angle = 60, fov = 48, seconds = 4 },
}
local CAMERA_MODES = { "production", "tactical", "free" }
local FREE_MIN_DISTANCE, FREE_MAX_DISTANCE = 15, 120

-- Maillot d'une équipe (Config/Kits), envoyé par le serveur dans l'événement « start ».
local function kitFor(id: unknown, fallback: string): MatchRig.Kit
	local kit = Lib.Kits.get(id) or Lib.Kits.BY_ID[fallback]
	return {
		shirt = kit.colors.shirt,
		shorts = kit.colors.shorts,
		shirtTemplate = kit.shirt,
		pantsTemplate = kit.pants,
	}
end

type Actor = {
	id: string,
	model: Model,
	root: BasePart,
	anim: MatchAnimator.MatchAnimator,
	slot: Vector3, -- place de formation (monde)
	height: number, -- hauteur de la racine au-dessus du sol (R6 / R15)
	target: Vector3,
	speed: number,
	side: Side,
	role: string, -- poste (GK / DF / MF / FW)
	locked: boolean?, -- duelliste pendant une interaction : ni l'IA ni la boucle ne le déplacent
	recoverUntil: number?, -- perdant d'un duel : se replace derrière le gagnant au lieu de lui coller (créateur)
	recoverFrom: Actor?,
	moving: boolean?, -- hystérésis d'arrivée (pas de bascule attente / marche à chaque image)
	pace: number?, -- vitesse réelle lissée (studs/s), pilote le cycle d'animation
	name: string?,
	rarity: string?, -- rareté du personnage (Config/Rarities) : aura et traînée à partir d'Épique
	speedFactor: number?, -- stat Vitesse relative aux 22 joueurs (0,85 → 1,15) : un rapide va vraiment plus vite
	phase: number?, -- décalage propre à chaque joueur pour les appels de balle et le mouvement sans ballon
	trail: Trail?,
	openSpot: Vector3?, -- espace libre choisi (démarquage)
	openAt: number?,
	beatenChase: boolean?, -- éliminé sur un dribble : chasse le porteur au lieu de se replacer
	curSpeed: number?, -- vitesse réelle avec accélération / freinage (studs/s)
	slideTo: Vector3?, -- écartement en cours (joueur figé déplacé) : atteint en glissant, jamais d'un coup
	homeX: number?, -- place de formation (repère 0-100 de son camp), pour le bloc des séquences
	homeY: number?,
	label: string?, -- poste tactique dans la formation (PlayShape : LB, DM, LW…)
	kinematic: boolean?, -- séquence : posé sur sa trajectoire (updatePlay), hors pilotage par cible
	faceAt: Vector3?, -- séquence : regard imposé (passe : vers le receveur) jusqu'à faceUntil
	faceUntil: number?,
	rawPos: Vector3?, -- séquence : position sur la trajectoire, avant l'évitement doux
	sepOff: Vector3?, -- séquence : décalage d'évitement (PlayTrack.separate), lissé
}

local MatchView = {}

-- Horloge de match (MATCH-006, docs/design/INTERACTIONS_FLUX.md) : TOUT le rendu (déplacements, locomotion,
-- ballon) lit `timeScale`. Le ralenti d'une interaction = faire varier cette valeur, pas ralentir deux pistes.
local timeScale = 1
local fovOffset = 0 -- léger resserrement de la caméra pendant le ralenti
local duelSpread: number? = nil -- écart entre les deux duellistes (studs), pour le recul de la caméra
local duelFocus: Vector3? = nil -- milieu des deux duellistes pendant une interaction (caméra rapprochée)

local folder: Folder? = nil
local teams: { [Side]: { Actor } } = { home = {}, away = {} }
local byId: { [string]: Actor } = {}
local ball: BasePart? = nil
local ballHalo: Part? = nil
local carrier: Actor? = nil -- joueur qui a le ballon au pied
local ballTarget: Vector3? = nil
local ballArc = 0 -- hauteur de cloche du vol en cours
local ballFrom: Vector3? = nil
-- Passe en cours : le ballon voyage jusqu'aux pieds du receveur (qui peut bouger), et ce n'est qu'à l'arrivée qu'il
-- devient porteur (créateur, 2026-12-04 : « les passes sont instantanées sur les joueurs »).
local ballReceiver: Actor? = nil
local carrierAim: Vector3? = nil -- position du porteur côté serveur (tick x/y) : la vue court vers ce point
local lastBreakthrough: { key: string, at: number }? = nil
local lastBeat: { side: Side, at: number }? = nil -- côté qui vient de se faire éliminer
local ballOnArrive: (() -> ())? = nil
local ballGround: Vector3? = nil -- position au sol du ballon en vol (sans la cloche)
local ballTravelled = 0
-- Modèle du ballon usé v2, chargé une fois (AssetService) ; le ballon roule selon son déplacement.
local ballLook: { template: MeshPart?, rollFrom: Vector3? } = { template = nil, rollFrom = nil }
task.spawn(function()
	local ok, part = pcall(function()
		-- selene: allow(undefined_variable)
		return (game:GetService("AssetService") :: any):CreateMeshPartAsync(
			Content.fromUri(MatchAnims.BALL_MESH)
		)
	end)
	if not ok then
		ok, part = pcall(function()
			return (game:GetService("AssetService") :: any):CreateMeshPartAsync(MatchAnims.BALL_MESH)
		end)
	end
	if ok and typeof(part) == "Instance" and part:IsA("MeshPart") then
		-- Ballon officiel Football Frontier (voir MatchAnims) : même maillage que le v2, autre texture.
		part.TextureID = MatchAnims.BALL_COLOR_FRONTIER
		-- Studio : écrire ColorMap depuis un script client lève « lacking capability Plugin » ; sans pcall le fil mourait ici
		-- et le ballon restait la sphère de secours. On garde alors la TextureID seule.
		pcall(function()
			local look = Instance.new("SurfaceAppearance")
			look.ColorMap = MatchAnims.BALL_COLOR_FRONTIER
			look.NormalMap = MatchAnims.BALL_NORMAL_FRONTIER
			look.Parent = part
		end)
		ballLook.template = part
	else
		warn("[MatchView] ballon 3D indisponible, sphère de secours :", part)
	end
end)
RunService.RenderStepped:Connect(function()
	local b = ball
	if not b or not b.Parent then
		ballLook.rollFrom = nil
		return
	end
	local position = b.Position
	local before = ballLook.rollFrom
	ballLook.rollFrom = position
	if not before then
		return
	end
	local delta = Vector3.new(position.X - before.X, 0, position.Z - before.Z)
	local distance = delta.Magnitude
	if distance < 0.001 or distance > 20 then
		return -- immobile, ou replacé d'un coup (pas de toupie)
	end
	local axis = Vector3.new(0, 1, 0):Cross(delta.Unit)
	local angle = distance / math.max(b.Size.Y / 2, 0.1)
	b.CFrame = CFrame.new(position) * CFrame.fromAxisAngle(axis, angle) * b.CFrame.Rotation
end)
local stepConnection: RBXScriptConnection? = nil
local cameraFocus: Vector3? = nil
local pitchCenter: Vector3? = nil
local pitchLength = 1
local player = Players.LocalPlayer
local cameraMode = "production"
local cameraButtons: Frame? = nil

-- Lisibilité (créateur, 2026-12-03) : pendant une interaction, TOUT le jeu se fige sauf les deux duellistes ; un
-- cercle gris marque le porteur du ballon et les deux joueurs en duel ; après un but, fondu + remise en place nette.
local freezeOthers = false
local duelists: { Actor } = {}

local snapCamera = false
local markerList: { any } = {} -- marqueurs au sol (voir updateMarkers)
local nameTags: { BillboardGui } = {} -- noms au-dessus du porteur et du presseur (voir updateMarkers)
local shotIndex = 1
local shotStarted = os.clock()
local fadeFrame: Frame? = nil
local SEPARATION = 5.5 -- studs : deux joueurs ne se superposent jamais
local TARGET_SPACING = 9 -- studs : deux cibles plus proches sont écartées (jamais deux joueurs vers le même point)
local ACCEL, DECEL = 20, 24 -- studs/s² : démarrage progressif et freinage avant l'arrivée (plus de départ arrêté → sprint)
local ARRIVE, DEPART = 1.2, 3 -- studs : arrêt sous ARRIVE, redémarrage au-delà de DEPART

-- Change la caméra (touche C ou boutons), mémorisée dans le profil, et met le bouton actif en évidence.
local function setCameraMode(mode: string)
	if not table.find(CAMERA_MODES, mode) then
		return
	end
	cameraMode = mode
	player:SetAttribute("MatchCamera", mode)
	if cameraButtons then
		for _, button in cameraButtons:GetChildren() do
			if button:IsA("ImageButton") then
				button.Image = Lib.UIImages.get(
					if button.Name == mode then "match_cam_button_actif" else "match_cam_button_normal"
				) or ""
			end
		end
	end
	task.spawn(function()
		pcall(function()
			(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetMatchCamera") :: RemoteFunction):InvokeServer(
				mode
			)
		end)
	end)
end
local lastBallPosition: Vector3? = nil
local tacticalFocus: Vector3? = nil
local freeYaw, freePitch, freeDistance = 0, 25, 45

local function readCameraMode()
	local saved = player:GetAttribute("MatchCamera")
	if saved == "production" or saved == "tactical" or saved == "free" then
		cameraMode = saved
	end
end
readCameraMode()
player:GetAttributeChangedSignal("MatchCamera"):Connect(readCameraMode)

-- Séquences imposées (MATCH-004) : les 5 animations livrées, caméra dédiée, passables après un délai.
local SEQUENCE_ANIMS = {
	Handshake = "rbxassetid://108284348311396",
	KickoffTap = "rbxassetid://140697525840414",
	CelebSlide = "rbxassetid://140412166007807",
	GKBeaten = "rbxassetid://126036833350102",
	JumpWin = "rbxassetid://114696509467010",
}
local SEQUENCE_DURATION = { Kickoff = 5, Goal = 6, Halftime = 4 }

-- Journal de test (Studio) : chaque animation réellement jouée pendant le match, une fois par libellé.
local animLog: StringValue? = nil
local animSeen: { [string]: boolean } = {}

local function animLabel(id: string, raw: boolean): string
	if not raw then
		return "Match_" .. id
	end
	for name, anim in MatchInteractions.ANIMS do
		if anim.animationId == id then
			return name
		end
	end
	for name, anim in MatchAnims.BY_ID do
		if anim.animationId == id then
			return "Match_" .. name
		end
	end
	for name, sequenceId in SEQUENCE_ANIMS do
		if sequenceId == id then
			return "Seq_" .. name
		end
	end
	return id
end

local function startAnimLog()
	if not RunService:IsStudio() then
		return
	end
	local playerGui = player:FindFirstChild("PlayerGui")
	if not playerGui then
		return
	end
	if animLog == nil or animLog.Parent ~= playerGui then
		local existing = playerGui:FindFirstChild("AnimLog")
		animLog = if existing and existing:IsA("StringValue") then existing else Instance.new("StringValue")
		animLog.Name = "AnimLog"
		animLog.Parent = playerGui
	end
	animLog.Value = ""
	table.clear(animSeen)
	MatchAnimator.setPlayHook(function(id: string, raw: boolean)
		local label = animLabel(id, raw)
		if animSeen[label] then
			return
		end
		animSeen[label] = true
		animLog.Value ..= label .. "\n"
	end)
end

local sequenceActive = false
-- Avant le coup d'envoi (Config/MatchEntrance) : `entranceActive` = l'entrée pilote joueurs et caméra (boucle de jeu
-- suspendue) ; `preKickoff` = mise en place puis écran PRÊT (joueurs vers leur poste, sans IA, caméra large).
local entranceActive = false
local preKickoff = false
-- Mode séquences chorégraphiées (start.plays) et séquence en cours (voir updatePlay).
local playMode = false
local activePlay: ActivePlay? = nil
local playMatchId: unknown = nil -- id du match, renvoyé avec MatchPlayAt
local entranceCancel: (() -> ())? = nil
local entranceToken = 0
local sequenceStart = 0
local sequenceSkipAfter = 0
local sequenceToken = 0
local sequenceConnection: RBXScriptConnection? = nil
local sequenceInput: RBXScriptConnection? = nil

local function stopSequence()
	sequenceToken += 1
	sequenceActive = false
	if sequenceConnection then
		sequenceConnection:Disconnect()
		sequenceConnection = nil
	end
	if sequenceInput then
		sequenceInput:Disconnect()
		sequenceInput = nil
	end
end

local function playSequence(duration: number, skipAfter: number, update: (number) -> (), done: () -> ())
	-- Une nouvelle séquence prend la main sur la précédente (ex. but pendant le coup d'envoi) : sinon la caméra
	-- restait bloquée sur la dernière image de la séquence ignorée.
	if sequenceActive then
		stopSequence()
	end
	sequenceToken += 1
	local myToken = sequenceToken
	sequenceActive = true
	sequenceStart = os.clock()
	sequenceSkipAfter = skipAfter
	local finished = false
	local function finish()
		if finished or sequenceToken ~= myToken then
			return
		end
		finished = true
		stopSequence()
		done()
	end
	-- Filet de sécurité : même si RenderStepped est interrompu ou si update lève une erreur, la séquence se termine.
	task.delay(duration + 0.5, finish)
	sequenceInput = UserInputService.InputBegan:Connect(function(_, processed)
		if processed then
			return
		end
		if os.clock() - sequenceStart >= sequenceSkipAfter then
			finish()
		end
	end)
	sequenceConnection = RunService.RenderStepped:Connect(function()
		if not sequenceActive then
			return
		end
		local elapsed = os.clock() - sequenceStart
		local ok, err = pcall(update, elapsed)
		if not ok then
			warn("[MatchView] séquence :", err)
			finish()
			return
		end
		if elapsed >= duration then
			finish()
		end
	end)
end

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

-- Le stade importé contient de grandes façades de verre qui enveloppent la pelouse : vues de l'intérieur, elles
-- rendent l'écran noir et bloquent le raycast de caméra. On les masque localement pendant le match (jamais dans
-- la place), puis on restaure leur état.
local hiddenGlass: { [BasePart]: { transparency: number, canQuery: boolean, canCollide: boolean } } = {}
local tutorialGui: ScreenGui? = nil
local tutorialWasEnabled = false
local guideFolder: Instance? = nil
local guideParent: Instance? = nil

-- Panneau du tutoriel (Lina) et chemin en pointillés : à retirer pendant le match 3D, restaurés ensuite.
local function hideMatchOverlays()
	local playerGui = player:FindFirstChild("PlayerGui")
	local tutorial = if playerGui then playerGui:FindFirstChild("Tutorial") else nil
	if tutorial and tutorial:IsA("ScreenGui") then
		tutorialGui = tutorial
		tutorialWasEnabled = tutorial.Enabled
		tutorial.Enabled = false
	end
	local guide = workspace:FindFirstChild("GuidePath")
	if guide then
		guideFolder = guide
		guideParent = guide.Parent
		guide.Parent = nil
	end
end

local function restoreMatchOverlays()
	if tutorialGui and tutorialGui.Parent ~= nil then
		tutorialGui.Enabled = tutorialWasEnabled
	end
	tutorialGui = nil
	if guideFolder and guideParent and guideFolder.Parent == nil then
		guideFolder.Parent = guideParent
	end
	guideFolder, guideParent = nil, nil
end

local function findPath(root: Instance?, path: string): Instance?
	local node = root
	for name in path:gmatch("[^/]+") do
		node = if node then node:FindFirstChild(name) else nil
	end
	return node
end

local function stadiumMap(): Model?
	local map = findPath(workspace, MatchPitch.venue().root)
	return if map and map:IsA("Model") then map else nil
end

-- Objets du lieu posés sur la pelouse (Config/Lib.MatchVenues.hide) : retirés localement pendant le match, puis remis.
local hiddenVenueObjects: { { instance: Instance, parent: Instance } } = {}
local function hideVenueObjects()
	for _, path in MatchPitch.venue().hide or {} do
		local node = findPath(workspace, path)
		if node and node.Parent then
			table.insert(hiddenVenueObjects, { instance = node, parent = node.Parent })
			node.Parent = nil
		end
	end
end
local function restoreVenueObjects()
	for _, entry in hiddenVenueObjects do
		if entry.parent.Parent then
			entry.instance.Parent = entry.parent
		end
	end
	table.clear(hiddenVenueObjects)
end

-- 4v4 : copie des vrais buts du terrain, réduits et posés aux extrémités de la zone de jeu (dans `folder`).
local function placeMiniGoals(parent: Instance)
	local venue = MatchPitch.venue()
	local root = findPath(workspace, venue.root)
	if not root or not venue.goals then
		return
	end
	local scale = Lib.MatchVenues.QUICK_SCALE.goal
	for side, paths in { home = venue.goals.home, away = venue.goals.away } do
		-- But défendu par `side` : sa ligne est du côté opposé à sa direction d'attaque.
		local line = MatchPitch.goalToWorld(if side == "home" then "away" else "home")
		local fullLine = venue.center + (line - venue.center).Unit * venue.halfLength
		for _, path in paths do
			local source = findPath(root, path)
			if source and source:IsA("BasePart") then
				local copy = source:Clone()
				copy:ClearAllChildren()
				copy.Anchored = true
				copy.CanCollide = false
				copy.CanQuery = false
				copy.CanTouch = false
				local offset = source.Position - fullLine
				local groundY = venue.center.Y
				copy.Size = source.Size * scale
				local lifted = Vector3.new(0, (source.Position.Y - groundY) * scale, 0)
				copy.CFrame = source.CFrame.Rotation
					+ Vector3.new(line.X + offset.X * scale, groundY, line.Z + offset.Z * scale)
					+ lifted
				copy.Parent = parent
			end
		end
	end
end

-- Grandes pièces décoratives de l'import qui recouvrent la pelouse (façades, dalle de parvis, anneau néon) :
-- masquées localement pendant le match, jamais dans la place.
local HIDDEN_STADIUM_PARTS = {
	Facade_1 = true,
	Facade_2 = true,
	Concourse = true,
	Concourse__Neon = true,
	Plaza_Props__Warm = true,
}

local function hideStadiumGlass()
	local map = stadiumMap()
	if not map then
		return
	end
	for _, d in map:GetDescendants() do
		if
			d:IsA("BasePart")
			and hiddenGlass[d] == nil
			and (
				string.find(d.Name, "__Glass", 1, true) ~= nil
				or string.find(d.Name, "Holo_Trophy", 1, true) ~= nil
				or HIDDEN_STADIUM_PARTS[d.Name] == true
			)
		then
			hiddenGlass[d] =
				{ transparency = d.Transparency, canQuery = d.CanQuery, canCollide = d.CanCollide }
			d.Transparency = 1
			d.CanQuery = false
			d.CanCollide = false
		end
	end
end

local function restoreStadiumGlass()
	for part, state in hiddenGlass do
		if part.Parent ~= nil then
			part.Transparency = state.transparency
			part.CanQuery = state.canQuery
			part.CanCollide = state.canCollide
		end
	end
	table.clear(hiddenGlass)
end

local hiddenCharacterParts: { [BasePart]: number } = {}

local function hideLocalCharacter()
	local character = player.Character
	if not character then
		return
	end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			hiddenCharacterParts[d] = d.LocalTransparencyModifier
			d.LocalTransparencyModifier = 1
		end
	end
end

local function restoreLocalCharacter()
	for part, value in hiddenCharacterParts do
		if part.Parent ~= nil then
			part.LocalTransparencyModifier = value
		end
	end
	table.clear(hiddenCharacterParts)
end

local function clear()
	stopSequence()
	playMode, activePlay = false, nil
	entranceToken += 1
	if entranceCancel then
		entranceCancel()
		entranceCancel = nil
	end
	entranceActive, preKickoff = false, false
	Lib.MatchReadyUI.hide()
	-- Ralenti d'interaction : jamais laissé actif après un match.
	timeScale, fovOffset, duelFocus = 1, 0, nil
	freezeOthers = false
	table.clear(duelists)
	table.clear(markerList) -- les marqueurs vivent dans `folder`, détruit avec le match
	table.clear(nameTags)
	if fadeFrame then
		fadeFrame.BackgroundTransparency = 1
	end
	local slow = game:GetService("Lighting"):FindFirstChild("MatchSlowMotion")
	if slow and slow:IsA("ColorCorrectionEffect") then
		slow.Saturation, slow.Contrast = 0, 0
	end
	restoreStadiumGlass()
	restoreVenueObjects()
	restoreLocalCharacter()
	restoreMatchOverlays()
	player:SetAttribute("Match3DActive", false)
	player:SetAttribute("MatchZone", nil)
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
	byId = {}
	if folder then
		folder:Destroy()
		folder = nil
	end
	ball, carrier, ballTarget, ballFrom, cameraFocus = nil, nil, nil, nil, nil
	ballReceiver, ballOnArrive, ballGround = nil, nil, nil
	carrierAim, lastBreakthrough, lastBeat = nil, nil, nil
	ballHalo = nil
	lastBallPosition, tacticalFocus = nil, nil
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = 70 -- les séquences de but / coup d'envoi laissaient leur champ (33,4°) à la sortie du match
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
			local radius = if ball then ball.Size.Y / 2 else MatchAnims.BALL_DIAMETER / 2
			ballTarget = center + Vector3.new(0, radius, 0) -- posé sur la pelouse
			ballFrom, ballArc = ball.Position, 0
		end
	end
end

-- Remise en place nette (créateur : « reprises trop rapides », « joueurs dans les cages ») : fondu au noir, chaque
-- joueur posé instantanément à sa place de formation face au but adverse, ballon au centre, caméra recalée, fondu
-- retour. `done` est appelé une fois l'image revenue.
local function ensureFade(): Frame
	if not fadeFrame then
		local gui = Instance.new("ScreenGui")
		gui.Name = "MatchFade"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 30
		gui.Parent = player:WaitForChild("PlayerGui")
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.Parent = gui
		-- Masqué hors des fondus : transparent, il restait par-dessus les boutons de décision et prenait les clics.
		f.Visible = false
		f:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function()
			f.Visible = f.BackgroundTransparency < 0.999
		end)
		fadeFrame = f
	end
	return fadeFrame :: Frame
end

local function hardReset(done: (() -> ())?)
	local f = ensureFade()
	local fadeOut = TweenService:Create(f, TweenInfo.new(0.35), { BackgroundTransparency = 0 })
	fadeOut:Play()
	fadeOut.Completed:Wait()
	for _, list in teams do
		for _, a in list do
			a.locked = false
			a.recoverUntil = nil
			a.slideTo = nil
			a.curSpeed = 0
			a.anim.stop("Celebrate")
			a.anim.stop("Dejected")
			local dir = MatchPitch.attackDirection(a.side)
			a.root.CFrame = CFrame.lookAt(a.slot, a.slot + dir)
			a.target = a.slot
			a.speed = JOG
			a.anim.setLocomotion(0, false)
		end
	end
	carrier = nil
	table.clear(duelists)
	freezeOthers = false
	duelFocus = nil
	fovOffset = 0
	if ball then
		local center = MatchPitch.slotToWorld(50, 50, "home")
		if center then
			ball.Position = center + Vector3.new(0, ball.Size.Y / 2, 0)
			ballTarget, ballFrom, ballArc = nil, nil, 0
			ballReceiver, ballOnArrive, ballGround = nil, nil, nil
			carrierAim, lastBreakthrough, lastBeat = nil, nil, nil
		end
	end
	snapCamera = true
	task.wait(0.25)
	TweenService:Create(f, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
	if done then
		done()
	end
end

-- Bloc d'équipe qui avance (attaque) ou recule (défense) vers le ballon.
local function shiftTeam(side: Side, forward: number)
	for _, a in teams[side] do
		a.target = a.slot + MatchPitch.attackDirection(side) * forward
		a.speed = JOG
	end
end

local function sendBall(to: Vector3, arc: number, receiver: Actor?, onArrive: (() -> ())?)
	if not ball then
		return
	end
	carrier = nil
	ballFrom, ballTarget, ballArc = ball.Position, to, arc
	ballReceiver, ballOnArrive = receiver, onArrive
	ballGround, ballTravelled = ball.Position, 0
	carrierAim = nil -- le prochain tick donnera la position du nouveau porteur
end

-- Ramène un point dans la pelouse (marge en studs depuis les lignes) : plus personne dans les cages ni hors du
-- terrain (bug vu par le créateur en 11v11).
local function insidePitch(v: Vector3, margin: number): Vector3
	local center = pitchCenter
	if not center then
		return v
	end
	local axis = MatchPitch.attackDirection("home")
	local lat = Vector3.new(-axis.Z, 0, axis.X)
	local rel = v - center
	local hl, hw = MatchPitch.halfLength() - margin, MatchPitch.halfWidth() - margin
	local p = center + axis * math.clamp(rel:Dot(axis), -hl, hl) + lat * math.clamp(rel:Dot(lat), -hw, hw)
	return Vector3.new(p.X, v.Y, p.Z)
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Déplacements d'équipe (le serveur reste décideur : cette fonction ne choisit que les cibles à chaque image).
-- • porteur : conduit vers le but ; le plus proche adverse presse ; le plus proche coéquipier se propose ;
-- • sans ballon en attaque : les attaquants font des appels dans la profondeur, les milieux soutiennent en
--   bougeant dans leur couloir, les défenseurs montent avec le bloc ;
-- • en défense : chaque joueur marque (côté but) l'adversaire le plus proche de sa place, sans doublon ;
-- • tout le monde vit un peu (petit décalage propre à chaque joueur) : plus de statues sans ballon.
-- ─── IA d'équipe (créateur, 2026-12-04 : « une IA poussée qui agit comme une vraie équipe de foot ») ─────────────
-- Avec le ballon : le bloc monte, chacun cherche un espace libre (loin des défenseurs, ligne de passe ouverte depuis
-- le porteur), le plus proche offre un appui court, les attaquants attaquent la profondeur.
-- Sans le ballon : le plus proche bloque le porteur, le deuxième couvre, les autres marquent en coupant la ligne de
-- passe ; quand le porteur élimine un défenseur, le battu se retourne pour le chasser et les deux suivants foncent
-- sur lui (« d'autres défenseurs tentent désespérément de l'arrêter »).
-- Le serveur reste maître du ballon (qui l'a, où il va) ; cette IA ne fait que rendre le jeu lisible et vivant.
local OPEN_REFRESH = 0.6 -- s : chaque joueur réévalue son espace libre (décalé par joueur)
local CHASE_WINDOW = 3 -- s : après un dribble réussi, la défense est « en alerte »

local function nearestTo(list: { Actor }, p: Vector3, skip: (Actor) -> boolean): (Actor?, number)
	local best, bestDistance = nil, math.huge
	for _, a in list do
		if not skip(a) then
			local d = flatDistance(a.root.Position, p)
			if d < bestDistance then
				best, bestDistance = a, d
			end
		end
	end
	return best, bestDistance
end

-- Distance d'un point au segment [a, b] (au sol).
local function segmentGap(a: Vector3, b: Vector3, p: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local length = ab.Magnitude
	if length < 0.01 then
		return ap.Magnitude
	end
	local t = math.clamp(ap:Dot(ab) / (length * length), 0, 1)
	return (ap - ab * t).Magnitude
end

-- Espace libre autour d'un point de base : on teste 8 points sur un cercle + la base, on garde celui qui est le
-- plus loin des adversaires avec une ligne de passe ouverte depuis le porteur, sans trop s'éloigner de son poste.
local function findSpace(base: Vector3, radius: number, opponents: { Actor }, from: Vector3?): Vector3
	local best, bestScore = base, -math.huge
	for i = 0, 8 do
		local candidate = base
		if i > 0 then
			local angle = (i / 8) * math.pi * 2
			candidate = base + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
		end
		candidate = insidePitch(candidate, 6)
		local space, lane = 30, 14
		for _, o in opponents do
			local p = o.root.Position
			space = math.min(space, flatDistance(p, candidate))
			if from then
				lane = math.min(lane, segmentGap(from, candidate, p))
			end
		end
		local score = space + lane * 1.2 - flatDistance(candidate, base) * 0.25
		if score > bestScore then
			best, bestScore = candidate, score
		end
	end
	return best
end

local function updateAI()
	if not ball or not pitchCenter then
		return
	end
	local center = pitchCenter :: Vector3
	local ballPos = ball.Position
	-- Distances réglées pour la grande pelouse (demi-longueur 187,7) : mises à l'échelle de la zone (4v4 réduit).
	local k = MatchPitch.halfLength() / 187.7
	local now = os.clock()
	local deepest = MatchPitch.halfLength() - 22 * k -- appel le plus profond (avant la surface du gardien)
	local holder = carrier or ballReceiver
	local holderPos = if holder then holder.root.Position else ballPos
	local beat = lastBeat
	local alarm = beat ~= nil and now - beat.at < CHASE_WINDOW
	for _, side in { "home", "away" } :: { Side } do
		local list = teams[side]
		local opponents = teams[other(side)]
		if #list > 0 then
			local dir = MatchPitch.attackDirection(side)
			local lateral = dir:Cross(Vector3.yAxis)
			local progress = math.clamp((ballPos - center):Dot(dir) / (pitchLength * 0.5), -1, 1)
			local ballAlong = (ballPos - center):Dot(dir)
			local weHave = holder ~= nil and holder.side == side
			local ownGoal = MatchPitch.goalToWorld(other(side))

			-- Place dans le bloc : la ligne suit le ballon (montée franche en attaque, repli en défense).
			local function shape(a: Actor): Vector3
				local shift = progress * 55 * k + (if weHave then 18 * k else -22 * k)
				local target = a.slot + dir * math.clamp(shift, -110 * k, 120 * k)
				target += lateral * math.clamp((ballPos - a.slot):Dot(lateral) * 0.35, -18 * k, 18 * k)
				return Vector3.new(target.X, a.slot.Y, target.Z)
			end

			local function isBusy(a: Actor): boolean
				return a.role == "GK" or a == carrier or a.locked == true
			end

			-- Défense : presseur, couverture, chasseurs (après un dribble), puis marquage des autres.
			local presser: Actor?, cover: Actor? = nil, nil
			local chasers: { [Actor]: boolean } = {}
			local marks: { [Actor]: Actor } = {}
			if not weHave and holder then
				local function beaten(a: Actor): boolean
					return isBusy(a) or (a.recoverUntil ~= nil and now < (a.recoverUntil :: number))
				end
				presser = nearestTo(list, holderPos, beaten)
				cover = nearestTo(list, holderPos, function(a)
					return beaten(a) or a == presser
				end)
				if alarm and beat and beat.side == side then
					-- Alerte : les deux défenseurs suivants courent droit sur le porteur.
					local first = nearestTo(list, holderPos, function(a)
						return beaten(a) or a == presser or a == cover
					end)
					local secondChaser = nearestTo(list, holderPos, function(a)
						return beaten(a) or a == presser or a == cover or a == first
					end)
					for _, c in { first, secondChaser } do
						if c then
							chasers[c] = true
						end
					end
				end
				local taken: { [Actor]: boolean } = {}
				for _, a in list do
					if not isBusy(a) and a ~= presser and a ~= cover and not chasers[a] then
						local spot = shape(a)
						local best: Actor? = nil
						local bestDistance = 45 * k
						for _, o in opponents do
							if o.role ~= "GK" and o ~= holder and not taken[o] then
								local d = flatDistance(o.root.Position, spot)
								if d < bestDistance then
									best, bestDistance = o, d
								end
							end
						end
						if best then
							marks[a] = best
							taken[best] = true
						end
					end
				end
			end

			-- Attaque : appui court = le coéquipier le plus proche du porteur.
			local support: Actor? = nil
			if weHave and holder then
				support = nearestTo(list, holderPos, function(a)
					return isBusy(a) or a == holder
				end)
			end

			for _, a in list do
				local phase = a.phase or 0
				local recovering = a.recoverUntil ~= nil and now < (a.recoverUntil :: number)
				if a.role == "GK" then
					-- Gardien : devant sa ligne, suit le ballon latéralement ; sort un peu quand le ballon approche.
					if ownGoal then
						local across = math.clamp((ballPos - ownGoal):Dot(lateral), -16 * k, 16 * k)
						local danger = math.clamp(1 - flatDistance(ballPos, ownGoal) / (90 * k), 0, 1)
						a.target = Vector3.new(ownGoal.X, a.slot.Y, ownGoal.Z)
							+ dir * (7 + 6 * danger) * k
							+ lateral * across
						a.speed = JOG
					end
				elseif a == carrier and carrierAim then
					-- Porteur : suit la position du serveur (le tir part donc bien de l'entrée de la surface).
					local aim = carrierAim :: Vector3
					a.target = Vector3.new(aim.X, a.slot.Y, aim.Z)
					local distance = flatDistance(a.root.Position, a.target)
					a.speed = if distance > 25 then SPRINT elseif distance > 8 then CARRY_FAST else CARRY_SLOW
				elseif a == carrier then
					local goal = MatchPitch.goalToWorld(side)
					if goal then
						a.target = Vector3.new(goal.X, a.slot.Y, goal.Z) - dir * 18 * k
						a.speed = if (a.root.Position - goal).Magnitude < 100 * k
							then CARRY_SLOW
							else CARRY_FAST
					end
				elseif recovering and a.recoverFrom then
					local winner = a.recoverFrom :: Actor
					if a.beatenChase then
						-- Éliminé : se retourne et chasse le porteur par derrière.
						local behind = winner.root.Position - dir * 4
						a.target = Vector3.new(behind.X, a.slot.Y, behind.Z)
						a.speed = SPRINT
					else
						-- A perdu le ballon : se replace derrière le gagnant, sans le presser.
						local behind = winner.root.Position - dir * 10 + lateral * 5
						a.target = Vector3.new(behind.X, a.slot.Y, behind.Z)
						a.speed = JOG
					end
				elseif weHave then
					-- Démarquage : base selon le poste, puis recherche d'un espace libre autour.
					local spot = shape(a)
					local base: Vector3
					if a == support and holder then
						-- Appui court en diagonale, côté opposé au défenseur le plus proche.
						local side01 = if phase % 2 < 1 then 1 else -1
						base = holderPos + lateral * side01 * 16 * k - dir * 4 * k
					elseif a.role == "FW" then
						local across = (a.slot - center):Dot(lateral) + math.sin(now * 0.5 + phase) * 10 * k
						local ahead = ballAlong + (24 + 12 * math.sin(now * 0.35 + phase * 1.3)) * k
						local along = math.clamp(math.max((spot - center):Dot(dir), ahead), -deepest, deepest)
						base = center + dir * along + lateral * across
					elseif a.role == "MF" then
						base = spot + dir * 12 * k
					else
						base = spot + dir * 6 * k
					end
					if not a.openAt or now - a.openAt > OPEN_REFRESH + (phase % 1) * 0.3 then
						a.openAt = now
						a.openSpot = findSpace(base, 12 * k, opponents, if holder then holderPos else nil)
					end
					local open = a.openSpot or base
					a.target = Vector3.new(open.X, a.slot.Y, open.Z)
					a.speed = if flatDistance(a.root.Position, a.target) > 18 then SPRINT else JOG
				elseif a == presser and holder then
					-- Bloque le porteur : ferme l'angle du but et s'arrête à la limite du duel (jockey).
					local toGoal = if ownGoal then ownGoal - holderPos else -dir
					toGoal = Vector3.new(toGoal.X, 0, toGoal.Z)
					local gap = MatchInteractions.GAP_TRIGGER
					local stop = holderPos + (if toGoal.Magnitude > 0.1 then toGoal.Unit else -dir) * gap
					a.target = Vector3.new(stop.X, a.slot.Y, stop.Z)
					a.speed = if flatDistance(a.root.Position, a.target) < gap * 2 then JOG else SPRINT
				elseif chasers[a] and holder then
					-- Course désespérée vers le porteur.
					local toward = holderPos - a.root.Position
					toward = Vector3.new(toward.X, 0, toward.Z)
					local stop = holderPos - (if toward.Magnitude > 0.1 then toward.Unit else dir) * 5
					a.target = Vector3.new(stop.X, a.slot.Y, stop.Z)
					a.speed = SPRINT
				elseif a == cover and holder then
					-- Couverture : derrière le presseur, entre le porteur et le but.
					local toGoal = if ownGoal then ownGoal - holderPos else -dir
					toGoal = Vector3.new(toGoal.X, 0, toGoal.Z)
					local spot = holderPos
						+ (if toGoal.Magnitude > 0.1 then toGoal.Unit else -dir) * 18 * k
						+ lateral * (if phase % 2 < 1 then 6 else -6) * k
					a.target = Vector3.new(spot.X, a.slot.Y, spot.Z)
					a.speed = if flatDistance(a.root.Position, a.target) > 20 then SPRINT else JOG
				elseif marks[a] then
					-- Marquage : côté but ET dans la ligne de passe (entre l'adversaire et le porteur).
					local o = (marks[a] :: Actor).root.Position
					local toGoal = if ownGoal then ownGoal - o else -dir
					toGoal = Vector3.new(toGoal.X, 0, toGoal.Z)
					local toBall = Vector3.new(holderPos.X - o.X, 0, holderPos.Z - o.Z)
					local blend = (if toGoal.Magnitude > 0.1 then toGoal.Unit else -dir) * 0.65
						+ (if toBall.Magnitude > 0.1 then toBall.Unit else Vector3.zero) * 0.35
					local mark = o + (if blend.Magnitude > 0.05 then blend.Unit else -dir) * 6
					a.target = Vector3.new(mark.X, a.slot.Y, mark.Z)
					a.speed = if flatDistance(a.root.Position, a.target) > 20 then SPRINT else JOG
				else
					-- Bloc : garde sa place en coulissant avec le ballon.
					a.target = shape(a) + lateral * math.sin(now * 0.4 + phase) * 6 * k
					a.speed = JOG
				end
				-- Petites distances : on marche (plus de sprint pour deux pas), sauf porteur et chasseurs.
				if a ~= carrier and not chasers[a] and flatDistance(a.root.Position, a.target) < 8 then
					a.speed = WALK
				end
			end
		end
	end
	-- Cibles trop proches (deux joueurs vers le même point) : on les écarte ; duelliste et porteur ne bougent pas.
	local all: { Actor } = {}
	for _, list in teams do
		for _, a in list do
			table.insert(all, a)
		end
	end
	for i = 1, #all do
		for j = i + 1, #all do
			local a, b = all[i], all[j]
			local gap = Vector3.new(a.target.X - b.target.X, 0, a.target.Z - b.target.Z)
			local d = gap.Magnitude
			if d < TARGET_SPACING then
				local push = (if d > 0.05 then gap.Unit else Vector3.new(0, 0, 1)) * (TARGET_SPACING - d)
				local aFixed = a.locked == true or a == carrier
				local bFixed = b.locked == true or b == carrier
				if aFixed and not bFixed then
					b.target -= push
				elseif bFixed and not aFixed then
					a.target += push
				elseif not aFixed then
					a.target += push * 0.5
					b.target -= push * 0.5
				end
			end
		end
	end
	-- Toujours dans la pelouse : le gardien peut aller jusqu'à sa ligne, les autres restent devant.
	for _, a in all do
		a.target = insidePitch(a.target, if a.role == "GK" then 1 else 4)
	end
	-- Receveur d'une passe : il vient au-devant du ballon au pas, au lieu de partir ailleurs.
	local receiver = ballReceiver
	if receiver and not receiver.locked and ballGround then
		local toBall =
			Vector3.new(ballGround.X - receiver.root.Position.X, 0, ballGround.Z - receiver.root.Position.Z)
		receiver.target = receiver.root.Position
			+ (if toBall.Magnitude > 1 then toBall.Unit * 3 else Vector3.zero)
		receiver.speed = WALK
	end
end

-- Caméra MATCH-004 : production (retransmission), tactique (haut, zone morte), libre (orbite).
-- Anti-traversée : un rayon de la cible vers la caméra la ramène devant l'obstacle.
local function updateCamera(dt: number)
	if sequenceActive then
		return
	end
	local camera = workspace.CurrentCamera
	local ballPosition = if ball then ball.Position else cameraFocus
	if not ballPosition then
		return
	end
	local previous = lastBallPosition or ballPosition
	local velocity = (ballPosition - previous) / math.max(dt, 1 / 240)
	lastBallPosition = ballPosition
	local desired = ballPosition + velocity * 0.3
	local focus = desired
	local position = desired
	local targetFov = 50

	if cameraMode == "tactical" then
		if not tacticalFocus then
			tacticalFocus = desired
		end
		local flat = Vector3.new(desired.X - tacticalFocus.X, 0, desired.Z - tacticalFocus.Z)
		if flat.Magnitude > 43 then
			tacticalFocus += flat.Unit * (flat.Magnitude - 43) * (1 - 0.3 ^ dt)
		end
		cameraFocus = tacticalFocus
		focus = tacticalFocus
		position = focus + Vector3.new(0, 280, 57)
		targetFov = 60
	elseif cameraMode == "free" then
		cameraFocus = if cameraFocus then cameraFocus:Lerp(desired, 1 - CAMERA_LERP ^ dt) else desired
		focus = cameraFocus :: Vector3
		local orbit = CFrame.Angles(math.rad(-freePitch), math.rad(freeYaw), 0)
			* CFrame.new(0, 0, freeDistance)
		position = focus + orbit.Position
		targetFov = 70
	else
		cameraFocus = if cameraFocus then cameraFocus:Lerp(desired, 1 - CAMERA_LERP ^ dt) else desired
		focus = cameraFocus :: Vector3
		local centre = pitchCenter or focus
		local side = MatchPitch.attackDirection("home"):Cross(Vector3.yAxis)
		local tangent = MatchPitch.attackDirection("home")
		local parallax = (focus - centre):Dot(tangent) * 0.97
		local depth = (focus - centre):Dot(side) * 0.85
		local aimed = centre + tangent * parallax + side * depth + Vector3.new(0, 3, 0)
		-- Plan courant de la réalisation ; on passe au suivant quand sa durée est écoulée.
		if os.clock() - shotStarted > SHOTS[shotIndex].seconds then
			shotIndex = shotIndex % #SHOTS + 1
			shotStarted = os.clock()
		end
		local shot = SHOTS[shotIndex]
		-- Angle : rotation du point de vue autour du ballon (0 = bord de touche ; positif = vers le but attaqué par
		-- l'équipe qui a le ballon, pour un plan « de dos » / en diagonale).
		local attackSide: Side = if carrier then carrier.side else "home"
		local toward = MatchPitch.attackDirection(attackSide)
		local yaw = math.rad(shot.angle)
		local offsetDir = (side * math.cos(yaw) - toward * math.sin(yaw))
		position = aimed + offsetDir * shot.back + Vector3.new(0, shot.height, 0)
		targetFov = shot.fov
		if duelFocus then
			-- Interaction : lent travelling sur les deux duellistes (MATCH-006).
			focus = duelFocus + Vector3.new(0, 3, 0)
			cameraFocus = focus
			-- Recul selon l'écart des duellistes : un tir de l'entrée de surface doit montrer tireur ET gardien.
			local spread = duelSpread or 0
			local back = math.max(26, spread * 0.95)
			position = focus + side * back + Vector3.new(0, back * 0.5, 0)
			targetFov = 42
		end
	end

	local ignore: { Instance } = {}
	if folder then
		table.insert(ignore, folder)
	end
	local character = player.Character
	if character then
		table.insert(ignore, character)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true -- les façades décoratives non solides ne doivent pas tirer la caméra
	local direction = position - focus
	local hit = workspace:Raycast(focus, direction, params)
	if hit then
		-- Devant l'obstacle (côté joueurs), jamais derrière : sinon la caméra passait dans les cages ou les tribunes.
		position = hit.Position - direction.Unit * 2
	end

	camera.CameraType = Enum.CameraType.Scriptable
	local target = CFrame.lookAt(position, focus)
	-- Caméra déplacée ailleurs par un autre script (bureau, personnage) : retour net, pas une glissade de
	-- plusieurs milliers de studs (console : CAMERA_LOIN puis ballon hors champ pendant 1 s).
	if (camera.CFrame.Position - position).Magnitude > 250 then
		snapCamera = true
	end
	if snapCamera then
		-- Après une séquence (but, mi-temps) : la caméra de jeu reprend d'un coup, au lieu de rester sur le plan
		-- de la séquence et de glisser lentement (« caméra des cages qui reste bloquée »).
		snapCamera = false
		camera.CFrame = target
	end
	camera.CFrame = camera.CFrame:Lerp(target, math.clamp(dt / (if duelFocus then 0.6 else 0.25), 0, 1))
	camera.FieldOfView += (targetFov + fovOffset - camera.FieldOfView) * math.clamp(dt / 0.6, 0, 1)
end

-- ─── Marqueurs au sol (images Desktop, PROMPT_UI_Match_v3.md « marqueurs au sol ») ───────────────────────
-- Porteur : anneau fin couleur d'équipe (4,5 studs, 0,25), rotation 360° en 6 s, apparition 0,6 → 1 en 150 ms.
-- Duel (×2) : champ gris #C9CFDA (7 studs, 0,35) + anneau blanc à encoches qui claque 1,25 → 1 puis pulse
-- 1 → 1,06 toutes les 900 ms. Tout en temps réel (pas le temps ralenti). À plat, LightInfluence 0, sans néon.
type Marker = { part: Part, layers: { ImageLabel }, shownAt: number, who: Actor? }

local HOME_TINT, AWAY_TINT = Color3.fromHex("2F7BFF"), Color3.fromHex("F0453A")

local function makeMarker(diameter: number, keys: { string }): Marker
	local part = Instance.new("Part")
	part.Name = "PlayerMarker"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(diameter, 0.05, diameter)
	part.Parent = folder
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(512, 512)
	gui.LightInfluence = 0
	gui.Parent = part
	local layers = {}
	for _, key in keys do
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromScale(1, 1)
		img.Image = Lib.UIImages.get(key) or ""
		img.ImageTransparency = 1
		img.Parent = gui
		table.insert(layers, img)
	end
	return { part = part, layers = layers, shownAt = 0, who = nil }
end

-- Planche 4×4 de 256 px : image n = ligne × 4 + colonne (boucle sur 16).
local function setSheetFrame(img: ImageLabel, n: number)
	local i = n % 16
	img.ImageRectSize = Vector2.new(256, 256)
	img.ImageRectOffset = Vector2.new((i % 4) * 256, math.floor(i / 4) * 256)
end

local function placeMarker(marker: Marker, who: Actor?, spin: number?)
	if not who then
		marker.who = nil
		marker.part.CFrame = CFrame.new(0, -500, 0)
		return
	end
	if marker.who ~= who then
		marker.who = who
		marker.shownAt = os.clock()
	end
	-- 0,3 stud au-dessus du sol calculé : à 0,05 l'anneau passait sous la pelouse du stade (« pas vu les cercles »).
	local feet = who.root.Position - Vector3.new(0, who.height - 0.3, 0)
	marker.part.CFrame = CFrame.new(feet) * CFrame.Angles(0, spin or 0, 0)
end

-- Nom au-dessus d'un joueur (porteur / presseur), à la couleur de sa rareté : on sait qui joue et qui défend.
-- Provisoire en attendant la maquette de Claude Desktop (règle : tout HUD vient de ses maquettes).
local function updateNameTag(index: number, who: Actor?)
	local tag = nameTags[index]
	if not tag then
		local gui = Instance.new("BillboardGui")
		gui.Name = "MatchNameTag"
		gui.Size = UDim2.fromOffset(180, 26)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.MaxDistance = 220
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.FontFace = Lib.Theme.Font.uiBold
		label.TextScaled = true
		label.TextStrokeTransparency = 0.35
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Parent = gui
		gui.Parent = folder
		nameTags[index] = gui
		tag = gui
	end
	if not who or not who.name then
		tag.Enabled = false
		return
	end
	tag.Enabled = true
	tag.Adornee = who.root
	local label = tag:FindFirstChild("Label") :: TextLabel
	label.Text = who.name :: string
	local info = who.rarity and (Lib.Rarities.INFO :: any)[who.rarity]
	label.TextStrokeColor3 = if info then info.color else Color3.new(0, 0, 0)
	label.TextTransparency = if index == 1 then 0 else 0.2
end

local function updateMarkers()
	if not folder then
		return
	end
	if #markerList == 0 then
		markerList = {
			makeMarker(4.5, { "match_ring_carrier_sheet" }),
			makeMarker(
				7,
				{ "match_ring_duel_field", "match_ring_duel_intro_sheet", "match_ring_duel_sheet" }
			),
			makeMarker(
				7,
				{ "match_ring_duel_field", "match_ring_duel_intro_sheet", "match_ring_duel_sheet" }
			),
			makeMarker(4.5, { "match_ring_carrier_sheet" }), -- défenseur qui presse le porteur
		}
	end
	local now = os.clock()
	local carrierMarker, duelA, duelB = markerList[1], markerList[2], markerList[3]
	local dueling = #duelists > 0
	-- Porteur (masqué pendant un duel : le champ gris prend le relais). La planche tourne d'elle-même.
	local holder = if dueling then nil else carrier
	placeMarker(carrierMarker, holder)
	-- Qui défend : l'adversaire le plus proche du porteur, anneau à la couleur de son équipe, plus discret.
	local presser: Actor? = nil
	if holder then
		local best = 40
		for _, o in teams[other(holder.side)] do
			if o.role ~= "GK" then
				local d = (o.root.Position - holder.root.Position).Magnitude
				if d < best then
					presser, best = o, d
				end
			end
		end
	end
	local presserMarker = markerList[4]
	placeMarker(presserMarker, presser)
	if presser then
		local ring = presserMarker.layers[1]
		setSheetFrame(ring, math.floor(now / 0.09))
		ring.ImageColor3 = if presser.side == "home" then HOME_TINT else AWAY_TINT
		ring.Size = UDim2.fromScale(0.85, 0.85)
		ring.ImageTransparency = 0.5
	end
	updateNameTag(1, holder)
	updateNameTag(2, presser)
	if holder then
		local k = math.clamp((now - carrierMarker.shownAt) / 0.15, 0, 1)
		local ring = carrierMarker.layers[1]
		setSheetFrame(ring, math.floor(now / 0.06))
		ring.ImageColor3 = if holder.side == "home" then HOME_TINT else AWAY_TINT
		ring.Size = UDim2.fromScale(0.6 + 0.4 * k, 0.6 + 0.4 * k)
		ring.ImageTransparency = 1 - 0.75 * k
	end
	for index, marker in { duelA, duelB } do
		local who = if dueling then duelists[index] else nil
		placeMarker(marker, who)
		if who then
			local t = now - marker.shownAt
			local field, intro, loop = marker.layers[1], marker.layers[2], marker.layers[3]
			-- Champ : 0 → 1 en 220 ms (Back Out approché), gris #C9CFDA à 0,35, puis respiration 1 → 1,04 (900 ms).
			local f = math.clamp(t / 0.22, 0, 1)
			local back = 1 + 2.7 * (f - 1) ^ 3 + 1.7 * (f - 1) ^ 2
			local breathe = if f >= 1 then 1 + 0.02 * (1 - math.cos((t - 0.22) / 0.9 * math.pi * 2)) else 1
			field.ImageColor3 = Color3.fromHex("C9CFDA")
			field.Size = UDim2.fromScale(back * breathe, back * breathe)
			field.ImageTransparency = 1 - 0.65 * f
			-- Anneau : l'intro se trace une fois (16 × 30 ms), puis la boucle de duel (16 × 55 ms).
			local introFrame = math.floor(t / 0.03)
			local white = Color3.fromHex("F0F0F5")
			intro.ImageColor3 = white
			loop.ImageColor3 = white
			if introFrame < 16 then
				setSheetFrame(intro, introFrame)
				intro.ImageTransparency = 0
				loop.ImageTransparency = 1
			else
				setSheetFrame(loop, math.floor((t - 0.48) / 0.055))
				intro.ImageTransparency = 1
				loop.ImageTransparency = 0
			end
		end
	end
end

-- ─── Séquences chorégraphiées (Config/MatchPlays) ─────────────────────────────────────────────
-- En mode séquences (`start.plays`), plus d'IA libre (créateur, 2026-12-06 : « une séquence s'occupe des positions des
-- 22 joueurs en même temps […] chaque bot sait où, quand et comment ») : à la réception d'une séquence, la vue calcule
-- la TRAJECTOIRE COMPLÈTE de chaque joueur (PlayTrack.bake) — points écrits pour les acteurs, partition collective
-- (PlayShape) échantillonnée sur le ballon prévu par le script pour les autres — puis chacun est posé à chaque image
-- sur sa trajectoire lissée : arrivée à l'heure, pas d'arrêt-redémarrage, animation et regard tirés du déplacement
-- réel. Le temps s'arrête à chaque interaction et reprend sur « play_resume » ; au retour, chacun rejoint sa
-- trajectoire en douceur depuis l'endroit où l'interaction l'a laissé.
type TrackKey = { t: number, p: Vector3 }
type Blend = { offset: Vector3, left: number, total: number }
type ActivePlay = {
	data: MatchPlays.Play,
	side: Side,
	att: { [string]: Actor },
	def: { [string]: Actor },
	cast: { [Actor]: boolean },
	elapsed: number,
	stepIndex: number, -- prochaine interaction (le temps s'arrête à son t)
	actionIndex: number,
	reported: number, -- dernière interaction signalée au serveur (MatchPlayAt)
	hold: number, -- s pendant lesquelles le temps de la séquence attend (transition)
	rejoinAfterHold: boolean?, -- fin d'interaction gagnée : raccord de chacun à sa trajectoire après le battement
	tracks: { [Actor]: { TrackKey } },
	blend: { [Actor]: Blend },
}
-- Trajectoires des séquences (regroupées dans une table : limite de 200 registres locaux du module).
local PlayTrack = {
	SAMPLE = 1.5, -- s de séquence entre deux points de la partition collective
	MAX_SPEED = 11, -- studs/s réels : allure maximale d'un joueur hors acteurs (× sa stat Vitesse)
	PASS_TIME = 0.8, -- s de séquence : vol d'une passe écrite (position du ballon prévue)
	-- Gardien battu tenu dans sa pose de plongeon jusqu'à la cinématique de but.
	held = nil :: { actor: Actor, track: AnimationTrack }?,
}

-- Position écrite d'un poste (repère 0-100 de l'attaque) à l'heure `t`, interpolée.
function PlayTrack.pointAt(points: { MatchPlays.Point }, t: number): (number, number)
	local previous = points[1]
	for _, point in points do
		if point[1] >= t then
			local span = point[1] - previous[1]
			local k = if span > 0 then (t - previous[1]) / span else 1
			return previous[2] + (point[2] - previous[2]) * k, previous[3] + (point[3] - previous[3]) * k
		end
		previous = point
	end
	return previous[2], previous[3]
end

-- Position lissée (Catmull-Rom) sur une trajectoire à l'heure `t`.
function PlayTrack.sample(track: { TrackKey }, t: number): Vector3
	local n = #track
	if n == 1 or t <= track[1].t then
		return track[1].p
	end
	if t >= track[n].t then
		return track[n].p
	end
	local i = 1
	while i < n - 1 and track[i + 1].t <= t do
		i += 1
	end
	local k1, k2 = track[i], track[i + 1]
	local p0 = (track[i - 1] or k1).p
	local p3 = (track[i + 2] or k2).p
	local u = (t - k1.t) / math.max(k2.t - k1.t, 0.001)
	local u2, u3 = u * u, u * u * u
	return 0.5
		* (
			2 * k1.p
			+ (k2.p - p0) * u
			+ (2 * p0 - 5 * k1.p + 4 * k2.p - p3) * u2
			+ (3 * k1.p - p0 - 3 * k2.p + p3) * u3
		)
end

-- Trajectoires des 22 joueurs pour la séquence. `fresh` : départ après un fondu (chacun sera posé au départ de sa
-- trajectoire) ; sinon chacun part de là où il est (raccord en douceur).
function PlayTrack.bake(p: ActivePlay, fresh: boolean)
	local data, side = p.data, p.side
	local endT = 1
	for _, s in data.steps do
		endT = math.max(endT, s.t)
	end
	for _, map in { data.att, data.def } do
		for _, points in map do
			endT = math.max(endT, points[#points][1])
		end
	end
	endT += 1.5
	local function rolePos(role: string, t: number): (number, number)
		local points = data.att[role]
		if points then
			return PlayTrack.pointAt(points, t)
		end
		return 50, 50
	end
	-- Ballon prévu par le script (repère de l'attaque) : au pied du porteur écrit, en vol pendant une passe.
	local function ballAt(t: number): (number, number)
		local holder = data.ball
		for _, action in data.actions do
			if action[2] == "pass" and t >= action[1] then
				local t0 = action[1]
				if t < t0 + PlayTrack.PASS_TIME then
					local fx, fy = rolePos(action[3], t0)
					local tx, ty = rolePos(action[4], t0 + PlayTrack.PASS_TIME)
					local k = (t - t0) / PlayTrack.PASS_TIME
					return fx + (tx - fx) * k, fy + (ty - fy) * k
				end
				holder = action[4]
			end
		end
		return rolePos(holder, t)
	end
	local function world(a: Actor, x: number, y: number, frame: Side): Vector3?
		local spot = MatchPitch.slotToWorld(math.clamp(x, 2, 98), math.clamp(y, 1, 99), frame)
		return if spot then spot + Vector3.new(0, a.height, 0) else nil
	end
	p.tracks, p.blend = {}, {}
	-- Moments où chaque acteur est engagé (porteur, passe, duel) : là, sa position écrite est exacte. Ailleurs, il
	-- vit : il coulisse avec le ballon comme un vrai bloc (CR-001 : gardiens et centraux figés 13-26 s).
	local busy: { [string]: { number } } = { ["att:" .. data.ball] = { 0 } }
	local function mark(key: string, t: number)
		busy[key] = busy[key] or {}
		table.insert(busy[key], t)
	end
	for _, s in data.steps do
		mark("att:" .. s.attacker, s.t)
		mark("def:" .. s.defender, s.t)
	end
	for _, action in data.actions do
		if action[2] == "pass" then
			mark("att:" .. action[3], action[1])
			mark("att:" .. action[4], action[1] + PlayTrack.PASS_TIME)
		end
	end
	-- Acteurs : leurs points écrits, plus le coulissement hors engagement.
	for _, pair in { { data.att, p.att, "att:" }, { data.def, p.def, "def:" } } do
		for role, points in pair[1] do
			local a = pair[2][role]
			if a then
				local times = busy[pair[3] .. role] or {}
				local keeper = a.label == "GK"
				local track: { TrackKey } = {}
				local t, last = 0, points[#points][1] + 1.5
				local written = {}
				for _, point in points do
					written[point[1]] = true
				end
				local grid = {}
				while t <= last do
					grid[t] = true
					t += PlayTrack.SAMPLE / 2
				end
				for key in written do
					grid[key] = true
				end
				local ordered = {}
				for key in grid do
					table.insert(ordered, key)
				end
				table.sort(ordered)
				for _, at in ordered do
					local x, y = PlayTrack.pointAt(points, at)
					local free = math.huge
					for _, bt in times do
						free = math.min(free, math.abs(at - bt))
					end
					local w = math.clamp((free - 0.8) / 1.5, 0, 1)
					if w > 0 then
						local bx, by = ballAt(at)
						x += (bx - 50) * (if keeper then 0.15 else 0.25) * w
						-- Le bloc monte et descend avec le ballon, et personne n'est une statue : léger pas de
						-- placement (CR-002 : gardien et centraux immobiles 10-12 s).
						local phase = (string.byte(role, 1) + #role * 3) % 7
							+ (if pair[3] == "def:" then 2.1 else 0)
						x += math.sin(at * 1.6 + phase) * 1.2 * w
						if not keeper then
							y += (by - y) * 0.15 * w
						end
						if keeper then
							x = math.clamp(x, 38, 62)
						end
					end
					local spot = world(a, x, y, side)
					if spot then
						table.insert(track, { t = at, p = spot })
					end
				end
				if #track > 0 then
					p.tracks[a] = track
				end
			end
		end
	end
	-- Les autres : partition collective échantillonnée, allure plafonnée (personne ne court plus vite qu'un sprint).
	for teamSide, list in teams do
		local attacking = teamSide == side
		for _, a in list do
			if p.tracks[a] then
				continue
			end
			local track: { TrackKey } = {}
			local t = 0
			while true do
				local bx, by = ballAt(t)
				local ox, oy = if attacking then bx else 100 - bx, if attacking then by else 100 - by
				local phase = PlayShape.defaultPhase(attacking, data.situation, t, by)
				local x, y =
					PlayShape.phaseTarget(phase, a.label or "CM", a.homeX or 50, a.homeY or 50, ox, oy)
				local spot = world(a, x, y, teamSide)
				if spot then
					local previous = track[#track]
					if t == 0 and not fresh then
						spot = Vector3.new(a.root.Position.X, spot.Y, a.root.Position.Z)
					elseif previous then
						local reach = PlayTrack.MAX_SPEED
							* (a.speedFactor or 1)
							* (t - previous.t)
							/ MatchPlays.TEMPO
						local delta = spot - previous.p
						if delta.Magnitude > reach then
							spot = previous.p + delta.Unit * reach
						end
					end
					table.insert(track, { t = t, p = spot })
				end
				if t >= endT then
					break
				end
				t = math.min(endT, t + PlayTrack.SAMPLE)
			end
			if #track > 0 then
				p.tracks[a] = track
			end
		end
	end
	if not fresh then
		PlayTrack.rejoin(p)
	end
end

-- Raccord : chacun rejoint sa trajectoire depuis sa position réelle (fin d'interaction, début de séquence), en un
-- temps proportionnel à l'écart (jamais de saut).
function PlayTrack.rejoin(p: ActivePlay, only: { Actor }?)
	local function one(a: Actor)
		local track = p.tracks[a]
		if not track then
			return
		end
		local offset = a.root.Position - PlayTrack.sample(track, p.elapsed)
		offset = Vector3.new(offset.X, 0, offset.Z)
		a.sepOff = Vector3.zero -- absorbé par le raccord
		if offset.Magnitude > 0.3 then
			local total = math.max(0.6, offset.Magnitude / 12)
			p.blend[a] = { offset = offset, left = total, total = total }
		end
	end
	if only then
		for _, a in only do
			one(a)
		end
	else
		for a in p.tracks do
			one(a)
		end
	end
end

-- Fin de cinématique de coup d'envoi : remise en place NETTE (fondu, chacun posé à son poste, pas de marche visible
-- vers sa place — créateur : « les joueurs qui se positionnent avant le coup d'envoi ») ; la séquence en cours
-- recalcule ensuite ses trajectoires depuis ces places.
function PlayTrack.cut()
	task.delay(0.36, PlayTrack.releaseHeld) -- gardien battu relevé sous le noir complet
	task.spawn(hardReset, function()
		if activePlay then
			PlayTrack.bake(activePlay, false)
			table.clear(activePlay.blend)
		end
	end)
end

-- Gardien battu : on lâche sa pose de plongeon tenue (début de la cinématique de but ou remise en place).
function PlayTrack.releaseHeld()
	local held = PlayTrack.held
	PlayTrack.held = nil
	if held then
		held.track:Stop(0.25)
		held.actor.locked = false
	end
end

-- Passage bref au noir avant une cinématique (but, mi-temps) : ses joueurs sont posés à leurs places de départ
-- pendant le noir, pas sous les yeux du joueur (revue visuelle 2026-12-06 : 7 à 8 joueurs sautaient à l'image).
function PlayTrack.dip(start: () -> ())
	task.spawn(function()
		local f = ensureFade()
		local out = TweenService:Create(f, TweenInfo.new(0.25), { BackgroundTransparency = 0 })
		out:Play()
		out.Completed:Wait()
		start()
		task.wait(0.1)
		TweenService:Create(f, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
	end)
end

-- Panneaux LED derrière les buts (NationalStadium) : masqués localement pendant les plans de tir, au ras du sol, où
-- ils bouchaient l'image (revue visuelle 2026-12-06).
function PlayTrack.boards(hidden: boolean)
	local boards = findPath(workspace, "Maps/NationalStadium/Geometry/LED_Boards")
	if boards and boards:IsA("BasePart") then
		boards.LocalTransparencyModifier = if hidden then 1 else 0
	end
end

-- Fin de la séquence en cours (but, mi-temps, fin) : les joueurs redeviennent libres pour les séquences de but.
function PlayTrack.release()
	activePlay = nil
	for _, list in teams do
		for _, a in list do
			a.kinematic = nil
		end
	end
end

-- Postes tactiques (PlayShape) d'une équipe d'après les places de sa formation.
local function relabel(side: Side)
	local list = teams[side]
	local slots = {}
	for i, a in list do
		slots[i] = { role = a.role, x = a.homeX or 50, y = a.homeY or 50 }
	end
	for i, label in PlayShape.labels(slots) do
		list[i].label = label
	end
end

local function playPass(from: Actor?, to: Actor)
	if from then
		-- Le passeur se tourne vers le receveur avant de frapper (créateur : « une passe longue en regardant les
		-- tribunes ») et garde ce regard le temps du geste.
		local aim = Vector3.new(to.root.Position.X, from.root.Position.Y, to.root.Position.Z)
		if flatDistance(aim, from.root.Position) > 0.5 then
			from.root.CFrame = CFrame.lookAt(from.root.Position, aim)
		end
		from.faceAt, from.faceUntil = to.root.Position, os.clock() + 0.7
		from.anim.play("Pass")
	end
	-- Le receveur regarde d'où vient le ballon.
	to.faceAt, to.faceUntil = from and from.root.Position or nil, if from then os.clock() + 0.9 else nil
	local origin = if ball then ball.Position else (if from then from.root.Position else to.root.Position)
	local distance = flatDistance(origin, to.root.Position)
	sendBall(to.root.Position, if distance > 60 then 14 else 3, to, function()
		to.anim.play("Receive")
	end)
end

-- Évitement doux pendant les séquences : deux joueurs sur leurs trajectoires qui passent à moins de SEQ_GAP studs
-- s'écartent d'un décalage lissé (jamais le porteur ni un duelliste, qui servent de points fixes).
PlayTrack.SEQ_GAP = 5
function PlayTrack.separate(p: ActivePlay, dt: number)
	local list: { Actor } = {}
	local desired: { [Actor]: Vector3 } = {}
	for _, team in teams do
		for _, a in team do
			table.insert(list, a)
		end
	end
	local function free(a: Actor): boolean
		return p.tracks[a] ~= nil and a.kinematic == true and a ~= carrier and not a.locked and not a.slideTo
	end
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			local aFree, bFree = free(a), free(b)
			if aFree or bFree then
				local pa = if aFree and a.rawPos then a.rawPos else a.root.Position
				local pb = if bFree and b.rawPos then b.rawPos else b.root.Position
				local gap = Vector3.new(pa.X - pb.X, 0, pa.Z - pb.Z)
				local d = gap.Magnitude
				if d < PlayTrack.SEQ_GAP then
					local dir = if d > 0.05 then gap.Unit else a.root.CFrame.RightVector
					local push = dir * (PlayTrack.SEQ_GAP - d)
					local share = if aFree and bFree then 0.5 else 1
					if aFree then
						desired[a] = (desired[a] or Vector3.zero) + push * share
					end
					if bFree then
						desired[b] = (desired[b] or Vector3.zero) - push * share
					end
				end
			end
		end
	end
	for _, a in list do
		local current = a.sepOff or Vector3.zero
		local want = desired[a] or Vector3.zero
		if want.Magnitude > 3.5 then
			want = want.Unit * 3.5
		end
		local step = want - current
		local maxStep = 9 * dt
		if step.Magnitude > maxStep then
			step = step.Unit * maxStep
		end
		a.sepOff = current + step
	end
end

local function updatePlay(dt: number)
	local p = activePlay
	if not p then
		return
	end
	local nextStep = p.data.steps[p.stepIndex]
	local limit = if nextStep then nextStep.t else math.huge
	if sequenceActive then
		-- Cinématique (coup d'envoi, but) : elle seule place les joueurs ; la séquence attend sa fin (créateur :
		-- « les joueurs qui se positionnent avant le coup d'envoi »).
		return
	end
	if p.hold == math.huge then
		return -- fondu au noir en cours (nouvelle séquence) : rien ne bouge avant le noir complet (CR-002)
	end
	-- Interaction annoncée au serveur : le terrain continue sur sa lancée (jusqu'à 3 s) pendant la résolution, au
	-- lieu de se figer ; gagnée → la suite reprend, perdue → fondu (CR-002 : gel de 3 s après un duel perdu).
	local cap = if nextStep and p.reported >= p.stepIndex then limit + 3 else limit
	if p.hold > 0 then
		p.hold -= dt -- transition (fondu, fin d'animation d'interaction) : le temps de la séquence attend
		if p.hold <= 0 and p.rejoinAfterHold then
			p.rejoinAfterHold = nil
			PlayTrack.rejoin(p) -- chacun repart de là où l'interaction l'a laissé, sans saut
		end
	elseif not freezeOthers then
		p.elapsed = math.min(cap, p.elapsed + dt * timeScale * MatchPlays.TEMPO)
	end
	local waiting = p.elapsed >= limit
	-- (timeScale < 1 : une résolution d'interaction est encore en cours, on ne lance pas la suivante par-dessus.)
	if waiting and nextStep and p.reported < p.stepIndex and p.hold <= 0 and timeScale >= 0.99 then
		-- Tout le monde est à sa place (trajectoires) : le serveur peut lancer l'interaction.
		p.reported = p.stepIndex
		local remote = ReplicatedStorage:WaitForChild("Remotes"):FindFirstChild("MatchPlayAt")
		if remote and remote:IsA("RemoteEvent") then
			remote:FireServer(playMatchId, p.data.id, p.stepIndex)
		end
	end
	-- Passes écrites.
	local action = p.data.actions[p.actionIndex]
	while action and action[1] <= math.min(p.elapsed, limit) do -- pas de passe écrite pendant la lancée
		p.actionIndex += 1
		if action[2] == "pass" then
			local to = p.att[action[4]]
			-- Passe déjà faite (passe choisie au duel, qui anticipait la séquence) : pas de geste dans le vide.
			if to and to ~= carrier and to ~= ballReceiver then
				playPass(p.att[action[3]], to)
			end
		end
		action = p.data.actions[p.actionIndex]
	end
	-- Les 22 joueurs sur leur trajectoire.
	if not freezeOthers then
		PlayTrack.separate(p, dt)
	end
	for _, list in teams do
		for _, a in list do
			local track = p.tracks[a]
			if not track or a.locked or a.slideTo then
				a.kinematic = nil -- duelliste (piloté par l'interaction) ou écartement en cours
				continue
			end
			if not a.kinematic then
				PlayTrack.rejoin(p, { a }) -- sortie d'interaction / d'écartement : raccord sans saut
			end
			a.kinematic = true
			if freezeOthers then
				a.anim.setLocomotion(0, false)
				continue
			end
			local start = a.root.Position
			local position = PlayTrack.sample(track, p.elapsed)
			local b = p.blend[a]
			if b then
				b.left -= dt
				if b.left <= 0 then
					p.blend[a] = nil
				else
					local k = b.left / b.total
					position += b.offset * (k * k * (3 - 2 * k))
				end
			end
			a.rawPos = position
			local sepOff = a.sepOff
			if sepOff and sepOff.Magnitude > 0.01 then
				position = insidePitch(position + sepOff, if a.role == "GK" then 0.5 else 2)
			end
			local moved = Vector3.new(position.X - start.X, 0, position.Z - start.Z)
			local speed = if dt > 0 then moved.Magnitude / dt else 0
			local facing = a.root.CFrame.LookVector * Vector3.new(1, 0, 1)
			-- Regard : imposé (passe), sinon dans le sens de la course quand il court vraiment, sinon vers le
			-- ballon (un joueur qui se replace au trot regarde le jeu, pas les tribunes).
			local look = if a.faceUntil and os.clock() < a.faceUntil then a.faceAt else nil
			if look then
				local toward = Vector3.new(look.X - position.X, 0, look.Z - position.Z)
				if toward.Magnitude > 0.5 then
					facing = toward.Unit
				end
			elseif speed > 6 then
				facing = moved.Unit
			elseif ball then
				local toBall = Vector3.new(ball.Position.X - position.X, 0, ball.Position.Z - position.Z)
				if toBall.Magnitude > 0.5 then
					facing = toBall.Unit
				end
			end
			local current = a.root.CFrame.LookVector * Vector3.new(1, 0, 1)
			if current.Magnitude > 0.1 and facing.Magnitude > 0.1 then
				local blended = current.Unit:Lerp(facing.Unit, math.min(1, dt * 10))
				facing = if blended.Magnitude > 0.05 then blended.Unit else facing.Unit
			end
			if facing.Magnitude < 0.1 then
				facing = MatchPitch.attackDirection(a.side)
			end
			a.root.CFrame = CFrame.lookAt(position, position + facing)
			local pace = (a.pace or 0) + (speed - (a.pace or 0)) * math.min(1, dt * 8)
			a.pace = pace
			a.curSpeed = speed
			a.anim.setLocomotion(if pace > 1 then pace else 0, carrier == a)
			if a.trail then
				a.trail.Enabled = pace > 15
			end
		end
	end
end

local function step(dt: number)
	if entranceActive then
		return -- l'entrée des joueurs pilote les acteurs et la caméra
	end
	if not preKickoff then
		if playMode then
			updatePlay(dt)
		else
			updateAI()
		end
	end
	local scaled = dt * timeScale
	for _, list in teams do
		for _, a in list do
			local slideTo = a.slideTo
			if slideTo and not a.locked then
				-- Écartement : glissement en temps réel (même pendant le ralenti), avec un pas de course.
				local delta = Vector3.new(slideTo.X - a.root.Position.X, 0, slideTo.Z - a.root.Position.Z)
				local stepLength = SLIDE_SPEED * dt
				if delta.Magnitude <= stepLength then
					a.root.CFrame = a.root.CFrame.Rotation
						+ Vector3.new(slideTo.X, a.root.Position.Y, slideTo.Z)
					a.slideTo = nil
					a.anim.setLocomotion(0, false)
				else
					a.root.CFrame = a.root.CFrame + delta.Unit * stepLength
					a.anim.setLocomotion(SLIDE_SPEED, false)
				end
				continue
			end
			if a.locked then
				continue -- duelliste : piloté par l'interaction
			end
			if a.kinematic then
				continue -- séquence : posé sur sa trajectoire par updatePlay
			end
			if freezeOthers then
				-- Interaction en cours : le reste du terrain est figé (état de jeu global, demande du créateur).
				a.anim.setLocomotion(0, false)
				continue
			end
			local offset = a.target - a.root.Position
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local distance = flat.Magnitude
			-- Hystérésis : arrêt sous ARRIVE, redémarrage seulement au-delà de DEPART (plus de piétinement).
			if a.moving then
				a.moving = distance > ARRIVE
			else
				a.moving = distance > DEPART
			end
			local start = a.root.Position
			local position = start
			local facing = a.root.CFrame.LookVector
			-- Début et fin de course : la vitesse monte et descend progressivement, et le joueur freine avant son point.
			local want = if a.moving then a.speed * (a.speedFactor or 1) else 0
			want = math.min(want, math.sqrt(2 * DECEL * math.max(distance - ARRIVE, 0)))
			local cur = a.curSpeed or 0
			cur = if want > cur
				then math.min(want, cur + ACCEL * scaled)
				else math.max(want, cur - DECEL * scaled)
			a.curSpeed = cur
			if cur > 0.05 and distance > 0.05 then
				position += flat.Unit * math.min(distance, cur * scaled)
				facing = flat.Unit
			end
			-- Séparation : on s'écarte de tout joueur à moins de SEPARATION studs (jamais de corps superposés).
			-- L'écart se fait à vitesse de course au plus (un écart complet d'un coup = saut de 2-3 studs, console).
			local beforeSeparation = position
			for _, otherList in teams do
				for _, b in otherList do
					if b ~= a then
						local gap =
							Vector3.new(position.X - b.root.Position.X, 0, position.Z - b.root.Position.Z)
						local d = gap.Magnitude
						if d < SEPARATION then
							local push = if d > 0.05 then gap.Unit else Vector3.new(1, 0, 0)
							-- Face à un duelliste (immobile), l'autre fait tout l'écart.
							position += push * (SEPARATION - d) * (if b.locked then 1 else 0.5)
						end
					end
				end
			end
			local pushed = position - beforeSeparation
			local maxPush = SPRINT * dt
			if pushed.Magnitude > maxPush then
				position = beforeSeparation + pushed.Unit * maxPush
			end
			-- Retour dans le terrain progressif (fin de plongeon dans le but, report de clip près d'une ligne) :
			-- un recadrage d'un coup faisait sauter le joueur de plusieurs studs.
			local inside = insidePitch(position, if a.role == "GK" then 0.5 else 2)
			local correction = inside - position
			if correction.Magnitude > maxPush then
				position += correction.Unit * maxPush
			else
				position = inside
			end
			if not a.moving and ball then
				local toBall = ball.Position - position
				local flatBall = Vector3.new(toBall.X, 0, toBall.Z)
				if flatBall.Magnitude > 0.5 then
					facing = flatBall.Unit
				end
			end
			-- Demi-tour progressif (~0,15 s) au lieu d'un pivot instantané.
			local current = a.root.CFrame.LookVector * Vector3.new(1, 0, 1)
			if current.Magnitude > 0.1 then
				current = current.Unit
				if current:Dot(facing) < -0.9 then
					facing = (current + current:Cross(Vector3.yAxis) * 0.5).Unit -- passer par le côté
				end
				local blended = current:Lerp(facing, math.min(1, dt * 12))
				facing = if blended.Magnitude > 0.05 then blended.Unit else facing
			end
			a.root.CFrame = CFrame.lookAt(position, position + facing)
			-- Cycle d'animation sur la vitesse RÉELLE lissée, pas la vitesse demandée (plus de sprint sur place).
			local moved = Vector3.new(position.X - start.X, 0, position.Z - start.Z).Magnitude
			local actual = if dt > 0 then moved / dt else 0
			local pace = (a.pace or 0) + (actual - (a.pace or 0)) * math.min(1, dt * 8)
			a.pace = pace
			a.anim.setLocomotion(if pace > 1 then pace else 0, carrier == a)
			if a.trail then
				a.trail.Enabled = pace > 15 -- traînée de rareté seulement en pleine course
			end
		end
	end
	if ball then
		if carrier then
			-- Ballon au pied, devant le porteur.
			local radius = if ball then ball.Size.Y / 2 else MatchAnims.BALL_DIAMETER / 2
			local drop = carrier.height - radius
			ball.Position = (carrier.root.CFrame * CFrame.new(0, -drop, -1.8)).Position
		elseif ballTarget and ballFrom then
			local receiver = ballReceiver
			if receiver then
				-- La cible suit le receveur : le ballon arrive à ses pieds, même s'il s'est déplacé.
				local radius = ball.Size.Y / 2
				ballTarget = (receiver.root.CFrame * CFrame.new(0, -(receiver.height - radius), -1.8)).Position
			end
			local flying = ballGround or ball.Position
			local toTarget = (ballTarget :: Vector3) - flying
			local stepLength = BALL_SPEED * dt * timeScale
			if toTarget.Magnitude <= stepLength then
				ball.Position = ballTarget :: Vector3
				ballTarget, ballGround = nil, nil
				local arrive = ballOnArrive
				ballReceiver, ballOnArrive = nil, nil
				if receiver then
					carrier = receiver
				end
				if arrive then
					arrive()
				end
			else
				flying += toTarget.Unit * stepLength
				ballGround = flying
				ballTravelled += stepLength
				local progress = ballTravelled / (ballTravelled + toTarget.Magnitude - stepLength)
				ball.Position = flying + Vector3.new(0, math.sin(progress * math.pi) * ballArc * 0.15, 0)
			end
		end
		if ballHalo and ball then
			ballHalo.Position = ball.Position
		end
		-- Traînée seulement quand le ballon vole (passe, tir), jamais au pied.
		local trail = ball:FindFirstChild("BallTrail")
		if trail and trail:IsA("Trail") then
			trail.Enabled = carrier == nil and ballTarget ~= nil
		end
		if not preKickoff then
			updateCamera(dt)
		end
	end
	updateMarkers()
end

-- ─── Événements ─────────────────────────────────────────────────────────────

-- ─── Séquences imposées (MATCH-004) ─────────────────────────────────────────

-- Lecteur des séquences de Claude Desktop (Config/MatchSequences, généré depuis sequences.json) : caméra image par
-- image, 3 plans, acteurs placés sur leurs trajectoires et animations aux bonnes images. Repère des données :
-- +X = sens d'attaque de `side`, Y haut, relatif au point central ; `cast` relie un acteur des données à un joueur.
local lastShooter: Actor? = nil
local DATA_GOAL_X = 182.857 -- ligne de but dans les données (gardien) → mise à l'échelle sur notre stade

local function playDataSequence(
	name: string,
	side: Side,
	cast: { [string]: Actor? },
	done: () -> (),
	skipFrames: number?
): boolean
	local seq = MatchSequences.SEQUENCES[name]
	local center = MatchPitch.slotToWorld(50, 50, "home")
	local goal = MatchPitch.goalToWorld(side)
	if not seq or not center or not goal then
		return false
	end
	local xAxis = MatchPitch.attackDirection(side)
	local zAxis = xAxis:Cross(Vector3.yAxis)
	local scale = (goal - center).Magnitude / DATA_GOAL_X
	local function toWorld(x: number, y: number, z: number): Vector3
		return center + xAxis * (x * scale) + Vector3.yAxis * (y * scale) + zAxis * (z * scale)
	end
	local function toDir(yawDeg: number): Vector3
		local r = math.rad(yawDeg)
		return xAxis * math.sin(r) + zAxis * math.cos(r)
	end
	local camera = workspace.CurrentCamera
	local keys = seq.camera
	local camIndex = 1
	local rootIndex: { [string]: number } = {}
	local started: { [string]: boolean } = {}
	local stopped: { [string]: boolean } = {}
	-- Position de chacun à l'ouverture de la séquence : les acteurs la rejoignent en glissant (les données les posent
	-- d'un coup à 18–25 studs de leur place d'avant le coup d'envoi : « positions bizarres » vues par le créateur).
	local fromPos: { [string]: Vector3 } = {}
	for actorName, who in cast do
		if who then
			who.target = who.root.Position
			fromPos[actorName] = who.root.Position
		end
		rootIndex[actorName] = 1
	end
	local SETTLE_SEC = 0.9
	local function update(elapsed: number)
		local frame = seq.start + (skipFrames or 0) + elapsed * MatchSequences.FPS
		-- Caméra : clé courante interpolée vers la suivante.
		while camIndex < #keys and keys[camIndex + 1][1] <= frame do
			camIndex += 1
		end
		local a = keys[camIndex]
		local b = keys[math.min(camIndex + 1, #keys)]
		-- Clé au-delà de la fin de séquence (remise à zéro de la scène Blender) : on tient la dernière clé.
		local t = if b[1] > a[1] and b[1] <= seq.finish
			then math.clamp((frame - a[1]) / (b[1] - a[1]), 0, 1)
			else 0
		local pos = toWorld(a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t)
		local look = toWorld(a[5] + (b[5] - a[5]) * t, a[6] + (b[6] - a[6]) * t, a[7] + (b[7] - a[7]) * t)
		-- Anti-traversée : notre stade n'a pas exactement la géométrie de la scène Blender ; si un décor solide est
		-- entre le point visé et la caméra (tribunes derrière le but), on ramène la caméra devant.
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = if folder then { folder } else {}
		params.RespectCanCollide = true
		-- Le rayon part 2 studs au-dessus du point visé : posé au sol, il touchait la pelouse tout de suite et
		-- plaçait la caméra sous le terrain, regard vers le ciel (console : CAMERA_CIEL au coup d'envoi).
		local origin = look + Vector3.new(0, 2, 0)
		local toCam = pos - origin
		local hit = workspace:Raycast(origin, toCam, params)
		if hit and hit.Distance > 3 then
			pos = hit.Position - toCam.Unit * 2
		end
		pos = Vector3.new(pos.X, math.max(pos.Y, center.Y + 2), pos.Z)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(pos, look)
		camera.FieldOfView = a[8] + (b[8] - a[8]) * t
		-- Acteurs : trajectoire de la racine et animations.
		for actorName, who in cast do
			local data = MatchSequences.ACTORS[actorName]
			if who and data then
				local list = data.root
				local i = rootIndex[actorName]
				while i < #list and list[i + 1][1] <= frame do
					i += 1
				end
				rootIndex[actorName] = i
				local r0 = list[i]
				local r1 = list[math.min(i + 1, #list)]
				-- Les données KICKOFF ont une clé à l'image 151 (fin = 150) qui ramène les acteurs à leur départ :
				-- interpolée, elle les faisait glisser de 45 à 75 studs dans les dernières images (vu à la console).
				-- Saut de placement entre deux plans (> 20 unités/image) : appliqué d'un coup, pas en glissade.
				local jump = Vector3.new(r1[2] - r0[2], 0, r1[4] - r0[4]).Magnitude
					/ math.max(r1[1] - r0[1], 1e-3)
				local u = if r1[1] > r0[1]
						and r1[1] <= seq.finish
						and jump <= 20
					then math.clamp((frame - r0[1]) / (r1[1] - r0[1]), 0, 1)
					else 0
				local spot = toWorld(
					r0[2] + (r1[2] - r0[2]) * u,
					r0[3] + (r1[3] - r0[3]) * u,
					r0[4] + (r1[4] - r0[4]) * u
				)
				local rootPos = spot + Vector3.new(0, who.height, 0)
				local from = fromPos[actorName]
				if from and elapsed < SETTLE_SEC then
					local s = elapsed / SETTLE_SEC
					local k = s * s * (3 - 2 * s)
					local blended = from:Lerp(rootPos, k)
					rootPos = Vector3.new(blended.X, rootPos.Y, blended.Z)
				end
				who.root.CFrame = CFrame.lookAt(rootPos, rootPos + toDir(r0[5] + (r1[5] - r0[5]) * u))
				who.target = rootPos
				-- Gardien battu tenu dans sa pose de plongeon : placé par la cinématique, mais sans son clip « battu »
				-- (qui le relevait puis le recouchait — créateur : « le goal bug dans son animation d'arrêt échoué »).
				local held = PlayTrack.held
				for index, strip in if held and held.actor == who then {} else data.strips do
					local key = actorName .. "#" .. index
					if
						strip.anim ~= ""
						and frame >= strip.start
						and frame < strip.finish
						and not started[key]
					then
						if strip.start >= seq.start - 1 then
							started[key] = true
							who.anim.playRaw(strip.anim, 0.15, strip.speed)
						end
					elseif started[key] and not stopped[key] and frame >= strip.finish then
						stopped[key] = true
						who.anim.stopRaw(strip.anim, 0.2)
					end
				end
			end
		end
	end
	local duration = (seq.finish - seq.start - (skipFrames or 0)) / MatchSequences.FPS
	playSequence(
		duration,
		math.max(0, seq.skippableAfter - (skipFrames or 0)) / MatchSequences.FPS,
		update,
		function()
			for actorName, who in cast do
				local data = MatchSequences.ACTORS[actorName]
				if who and data then
					for _, strip in data.strips do
						if strip.anim ~= "" then
							who.anim.stopRaw(strip.anim, 0.2)
						end
					end
				end
			end
			done()
		end
	)
	return true
end

-- Joueurs de champ d'une équipe (sans le gardien, place 1).
local function fieldPlayers(side: Side): { Actor }
	local list = {}
	for index, a in teams[side] do
		if index > 1 then
			table.insert(list, a)
		end
	end
	return list
end

-- Acteurs de la séquence KICKOFF (données Desktop) → joueurs du match.
function PlayTrack.kickoffCast(): { [string]: Actor? }
	local home, away = fieldPlayers("home"), fieldPlayers("away")
	return {
		CapHome = home[1],
		CapAway = away[1],
		Striker = home[#home],
		Home2 = home[2],
		Home3 = home[3],
		Away2 = away[2],
		Away3 = away[3],
		Keeper = teams.away[1],
	}
end

-- Places où la séquence KICKOFF pose ses acteurs à sa première image : la mise en place d'avant le coup d'envoi s'y
-- rend directement (sinon ils étaient téléportés à 18–130 studs de leur poste à l'ouverture de la séquence).
function PlayTrack.kickoffSpots(): { [Actor]: Vector3 }
	local spots: { [Actor]: Vector3 } = {}
	local seq = MatchSequences.SEQUENCES.KICKOFF
	local center = MatchPitch.slotToWorld(50, 50, "home")
	local goal = MatchPitch.goalToWorld("home")
	if not seq or not center or not goal then
		return spots
	end
	local xAxis = MatchPitch.attackDirection("home")
	local zAxis = xAxis:Cross(Vector3.yAxis)
	local scale = (goal - center).Magnitude / DATA_GOAL_X
	for actorName, who in PlayTrack.kickoffCast() do
		local data = MatchSequences.ACTORS[actorName]
		if who and data and #data.root > 0 then
			local list = data.root
			local i = 1
			while i < #list and list[i + 1][1] <= seq.start do
				i += 1
			end
			local r = list[i]
			local spot = center + xAxis * (r[2] * scale) + zAxis * (r[4] * scale)
			spots[who] = Vector3.new(spot.X, who.root.Position.Y, spot.Z)
		end
	end
	return spots
end

local function kickoffSequence()
	if playDataSequence("KICKOFF", "home", PlayTrack.kickoffCast(), function()
		PlayTrack.cut()
	end) then
		return
	end
	local center = MatchPitch.slotToWorld(50, 50, "home")
	if not center then
		return
	end
	local camera = workspace.CurrentCamera
	local capture = center + Vector3.new(-60, 30, -80)
	local look = center + Vector3.new(0, 3, 0)
	local homeTeam = teams.home
	local captain = homeTeam[1]
	local striker = homeTeam[#homeTeam]
	local playedHandshake, playedTap = false, false
	local function update(elapsed: number)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(capture, look)
		camera.FieldOfView = 50
		if captain and elapsed >= 1.2 and not playedHandshake then
			playedHandshake = true
			captain.anim.playRaw(SEQUENCE_ANIMS.Handshake, 0.2, 1)
		end
		if striker and elapsed >= 3 and not playedTap then
			playedTap = true
			striker.anim.playRaw(SEQUENCE_ANIMS.KickoffTap, 0.2, 1)
		end
	end
	playSequence(SEQUENCE_DURATION.Kickoff, 1, update, function()
		camera.CFrame = CFrame.lookAt(capture, look)
		PlayTrack.cut()
	end)
end

local function goalSequence(scorers: Side, done: () -> ())
	-- Séquence de Claude Desktop : ballon au filet, glissade du VRAI buteur, gardien battu, joie / déception.
	local mates = fieldPlayers(scorers)
	local rivals = fieldPlayers(other(scorers))
	local scorerActor = if lastShooter and lastShooter.side == scorers then lastShooter else mates[#mates]
	local others = {}
	for _, a in mates do
		if a ~= scorerActor then
			table.insert(others, a)
		end
	end
	if
		playDataSequence("GOAL", scorers, {
			Striker = scorerActor,
			CapHome = others[1],
			Home2 = others[2],
			Home3 = others[3],
			Away2 = rivals[1],
			Away3 = rivals[2],
			Keeper = teams[other(scorers)][1], -- tenu dans sa pose de plongeon (PlayTrack.held), sans clip
		}, done, 45) -- départ au plan « Glissade » : le plan « Filet » filmait l'intérieur de notre but (créateur : « le goal bugge »)
	then
		return
	end
	local goal = MatchPitch.goalToWorld(scorers)
	if not goal then
		done()
		return
	end
	local camera = workspace.CurrentCamera
	local attackDir = MatchPitch.attackDirection(scorers)
	-- Caméra dans le terrain, en hauteur : derrière le but elle traversait les tribunes (écran noir).
	local side = attackDir:Cross(Vector3.yAxis)
	local capture = goal - attackDir * 55 + side * 35 + Vector3.new(0, 42, 0)
	local look = goal + Vector3.new(0, 3, 0)
	local team = teams[scorers]
	local scorer = team[#team] or team[1]
	local keeper = teams[other(scorers)][1]
	local playedSlide, playedKeeper, playedJump = false, false, false
	local function update(elapsed: number)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(capture, look)
		camera.FieldOfView = 45
		if scorer and elapsed >= 0.2 and not playedSlide then
			playedSlide = true
			scorer.anim.playRaw(SEQUENCE_ANIMS.CelebSlide, 0.2, 1)
		end
		if keeper and elapsed >= 0.2 and not playedKeeper then
			playedKeeper = true
			keeper.anim.playRaw(SEQUENCE_ANIMS.GKBeaten, 0.2, 1)
		end
		if elapsed >= 1.5 and not playedJump then
			playedJump = true
			for _, a in team do
				if a ~= scorer then
					a.anim.playRaw(SEQUENCE_ANIMS.JumpWin, 0.2, 1)
				end
			end
		end
	end
	playSequence(SEQUENCE_DURATION.Goal, 2, update, done)
end

local function halftimeSequence()
	local home, away = fieldPlayers("home"), fieldPlayers("away")
	if
		playDataSequence("HALFTIME", "home", {
			CapHome = home[1],
			CapAway = away[1],
			Striker = home[#home],
			Home2 = home[2],
			Home3 = home[3],
			Away2 = away[2],
			Away3 = away[3],
			Keeper = teams.away[1],
		}, function()
			task.spawn(hardReset, nil)
		end)
	then
		return
	end
	local center = MatchPitch.slotToWorld(50, 50, "home")
	if not center then
		resetPositions()
		return
	end
	local camera = workspace.CurrentCamera
	local capture = center + Vector3.new(50, 26, -70)
	local look = center + Vector3.new(0, 3, 0)
	local a = teams.home[1]
	local b = teams.away[1]
	local played = false
	local function update(elapsed: number)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(capture, look)
		camera.FieldOfView = 48
		if elapsed >= 0.5 and not played then
			played = true
			if a then
				a.anim.playRaw(SEQUENCE_ANIMS.Handshake, 0.2, 1)
			end
			if b then
				b.anim.playRaw(SEQUENCE_ANIMS.Handshake, 0.2, 1)
			end
		end
	end
	playSequence(SEQUENCE_DURATION.Halftime, 1, update, function()
		task.spawn(hardReset, nil)
	end)
end

local runAnimShowcase: () -> ()

-- Rareté visible sur le terrain (créateur : « un légendaire doit se sentir différent d'un commun ») :
-- à partir d'Épique, un disque lumineux à la couleur de la rareté sous les pieds ; à partir de Légendaire, une
-- traînée de la même couleur quand il court (allumée dans `step`). Communs et rares restent sobres.
local AURA_RARITIES = { Epic = 0.72, Legendary = 0.55, Mythic = 0.5, Secret = 0.45 } -- transparence du disque
local TRAIL_RARITIES = { Legendary = true, Mythic = true, Secret = true }

-- Disque d'équipe sous chaque joueur (créateur : « je n'ai pas vu les cercles en bas des joueurs ») : on lit les
-- deux équipes d'un coup d'œil. Hauteurs séparées : disque 0,18, aura 0,26, anneaux 0,3 (pas de z-fighting).
local function addTeamDisc(a: Actor)
	local disc = Instance.new("Part")
	disc.Name = "TeamDisc"
	disc.Shape = Enum.PartType.Cylinder
	disc.Size = Vector3.new(0.06, 3.6, 3.6)
	disc.Color = if a.side == "home" then HOME_TINT else AWAY_TINT
	disc.Material = Enum.Material.SmoothPlastic
	disc.Transparency = 0.35
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Massless = true
	disc.Anchored = false
	disc.CFrame = a.root.CFrame * CFrame.new(0, -(a.height - 0.18), 0) * CFrame.Angles(0, 0, math.pi / 2)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = a.root
	weld.Part1 = disc
	weld.Parent = disc
	disc.Parent = a.model
end

local function addRarityFx(a: Actor, rarity: string)
	local info = (Lib.Rarities.INFO :: any)[rarity]
	local transparency = AURA_RARITIES[rarity]
	if not info or not transparency then
		return
	end
	local color: Color3 = info.color
	local aura = Instance.new("Part")
	aura.Name = "RarityAura"
	aura.Shape = Enum.PartType.Cylinder
	aura.Size = Vector3.new(0.08, 6, 6)
	aura.Color = color
	aura.Material = Enum.Material.Neon
	aura.Transparency = transparency
	aura.CanCollide = false
	aura.CanQuery = false
	aura.CanTouch = false
	aura.CastShadow = false
	aura.Massless = true
	aura.Anchored = false
	aura.CFrame = a.root.CFrame * CFrame.new(0, -(a.height - 0.26), 0) * CFrame.Angles(0, 0, math.pi / 2)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = a.root
	weld.Part1 = aura
	weld.Parent = aura
	aura.Parent = a.model
	if TRAIL_RARITIES[rarity] then
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, 1.2, 0.6)
		top.Parent = a.root
		local bottom = Instance.new("Attachment")
		bottom.Position = Vector3.new(0, -1.6, 0.6)
		bottom.Parent = a.root
		local trail = Instance.new("Trail")
		trail.Name = "RarityTrail"
		trail.Attachment0 = top
		trail.Attachment1 = bottom
		trail.Color = ColorSequence.new(color)
		trail.Transparency = NumberSequence.new(0.35, 1)
		trail.LightEmission = 0.6
		trail.Lifetime = 0.35
		trail.Enabled = false
		trail.Parent = a.root
		a.trail = trail
	end
end

-- ─── Avant le coup d'envoi : entrée des joueurs, mise en place, PRÊT ─────────────────────────────────
-- Règle (créateur / Desktop) : coup d'envoi SEULEMENT quand tous les joueurs sont à leur poste ET que PRÊT est validé.
local FORMATION_TIMEOUT = 20 -- s : au-delà, l'écran PRÊT s'ouvre même si un joueur traîne
local FORMATION_WALK = 5.5 -- studs/s ; course (JOG) au-delà de 40 studs (règle de Desktop)
local FORMATION_TIME = 6 -- s visés pour la mise en place
local FORMATION_MAX_SPEED = 20 -- studs/s : le gardien traverse ~150 studs depuis l'alignement
local KICKOFF_LINE_GAP = 4 -- studs : distance minimale à la ligne médiane avant le coup d'envoi
local matchNames: { home: string?, away: string? } = {}
local quickFormat = false -- 4v4 : mise en place accélérée (positions proches, pas besoin de 6 s)
local FORMATION_QUICK_WALK, FORMATION_QUICK_TIME = 9, 2.2

local function beginFormation(matchId: unknown)
	entranceActive = false
	preKickoff = true
	local token = entranceToken
	local spots = PlayTrack.kickoffSpots()
	for side, list in teams do
		local forward = MatchPitch.attackDirection(side :: Side)
		for _, a in list do
			-- Poste de coup d'envoi : celui de la formation, ramené dans son propre camp (les attaquants ont leur
			-- poste dans la moitié adverse ; au coup d'envoi, chacun reste chez soi). Les acteurs de la séquence de
			-- coup d'envoi vont directement à leur place de départ de la séquence.
			local target = spots[a] or a.slot
			if spots[a] == nil and pitchCenter then
				local ahead = (target - pitchCenter):Dot(forward)
				if ahead > -KICKOFF_LINE_GAP then
					target -= forward * (ahead + KICKOFF_LINE_GAP)
				end
			end
			a.target = target
			local flat = (target - a.root.Position) * Vector3.new(1, 0, 1)
			-- Marche sous 40 studs, course au-delà (Desktop), assez vite pour être en place en ~FORMATION_TIME s.
			a.speed = if quickFormat
				then math.clamp(
					flat.Magnitude / FORMATION_QUICK_TIME,
					FORMATION_QUICK_WALK,
					FORMATION_MAX_SPEED
				)
				elseif flat.Magnitude > 40 then math.clamp(
					flat.Magnitude / FORMATION_TIME,
					JOG,
					FORMATION_MAX_SPEED
				)
				else FORMATION_WALK
		end
	end
	-- Caméra large sur la formation, rejointe en douceur depuis le dernier plan de l'entrée.
	local center = pitchCenter
	local wide: CFrame? = nil
	if center then
		local axis = MatchPitch.attackDirection("home")
		local side = Vector3.new(-axis.Z, 0, axis.X)
		wide = CFrame.lookAt(center - side * 95 + Vector3.new(0, 55, 0), center)
	end
	local cameraConnection: RBXScriptConnection? = nil
	cameraConnection = RunService.RenderStepped:Connect(function(dt)
		if token ~= entranceToken or not preKickoff then
			if cameraConnection then
				cameraConnection:Disconnect()
			end
			return
		end
		local camera = workspace.CurrentCamera
		if wide and not sequenceActive then
			camera.CameraType = Enum.CameraType.Scriptable
			local k = math.min(1, dt * 1.5)
			camera.CFrame = camera.CFrame:Lerp(wide, k)
			camera.FieldOfView += (55 - camera.FieldOfView) * k
		end
	end)
	task.spawn(function()
		local started = os.clock()
		while token == entranceToken and preKickoff do
			local placed = true
			for _, list in teams do
				for _, a in list do
					local flat = (a.target - a.root.Position) * Vector3.new(1, 0, 1)
					-- 4v4 : sous DEPART le joueur ne repart plus (hystérésis) ; l'attendre plus bas bloquait jusqu'au délai.
					if flat.Magnitude > (if quickFormat then DEPART else ARRIVE + 0.6) then
						placed = false
					end
				end
			end
			if placed or os.clock() - started > FORMATION_TIMEOUT then
				break
			end
			task.wait(0.1)
		end
		if token ~= entranceToken or not preKickoff then
			return
		end
		Lib.MatchReadyUI.show({ homeName = matchNames.home, awayName = matchNames.away }, function()
			local remote = ReplicatedStorage:WaitForChild("Remotes"):FindFirstChild("MatchReady")
			if remote and remote:IsA("RemoteEvent") then
				remote:FireServer(matchId)
			end
		end)
	end)
end

local function onKickoff()
	entranceToken += 1
	if entranceCancel then
		entranceCancel()
		entranceCancel = nil
	end
	entranceActive, preKickoff = false, false
	Lib.MatchReadyUI.hide()
	Lib.MatchIntro.stop()
	Lib.MatchIntro.kickoff() -- calque COUP D'ENVOI par-dessus la séquence de coup d'envoi
	kickoffSequence()
end

local function onStart(event: { [string]: any })
	clear()
	local token = entranceToken
	local withEntrance = event.entrance == true
	playMode, activePlay, playMatchId = event.plays == true, nil, event.matchId
	entranceActive = withEntrance -- boucle de jeu suspendue dès maintenant (pas d'IA avant l'entrée)
	matchNames = {
		home = if type(event.home) == "table" and type(event.home.name) == "string"
			then event.home.name
			else nil,
		away = if type(event.away) == "table" and type(event.away.name) == "string"
			then event.away.name
			else nil,
	}
	startAnimLog()
	MatchPitch.setStadium(
		if type(event.stadium) == "string" then event.stadium else "NationalStadium",
		if type(event.format) == "string" then event.format else nil
	)
	hideLocalCharacter()
	hideMatchOverlays()
	player:SetAttribute("MatchZone", MatchPitch.venue().lighting) -- ZoneLighting (rien = éclairage du lieu)
	player:SetAttribute("Match3DActive", true)
	hideStadiumGlass()
	hideVenueObjects()
	local map = workspace:FindFirstChild("Maps")
	if not map then
		return
	end
	local kits: { [Side]: MatchRig.Kit } = {
		home = kitFor(event.homeKit, Lib.Kits.DEFAULT),
		away = kitFor(event.awayKit, "opponent"),
	}
	-- Défi d'un capitaine de terrain (FIELD-001) : maillot uni aux couleurs de son équipe.
	local colors = event.awayColors
	if type(colors) == "table" and type(colors.shirt) == "string" and type(colors.shorts) == "string" then
		kits.away = { shirt = Color3.fromHex(colors.shirt), shorts = Color3.fromHex(colors.shorts) }
	end
	folder = Instance.new("Folder")
	folder.Name = "Match3D"
	folder.Parent = workspace
	local speeds: { [Actor]: number } = {}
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
			local actorId = if type(p.uid) == "string"
				then p.uid
				elseif type(p.playerId) == "string" then p.playerId
				else ("%s_%d"):format(side, i)
			local a: Actor = {
				id = actorId,
				model = model,
				root = root,
				anim = MatchAnimator.new(model),
				slot = position,
				height = height,
				target = position,
				speed = JOG,
				side = side,
				role = if type(p.role) == "string" then p.role else "MF",
				name = if type(p.name) == "string" then p.name else nil,
				phase = i * 1.7 + (if side == "away" then 0.9 else 0),
				homeX = if type(p.x) == "number" then p.x else 50,
				homeY = if type(p.y) == "number" then p.y else 50,
			}
			addTeamDisc(a)
			local def = Lib.PlayerCatalog.get(if type(p.playerId) == "string" then p.playerId else nil)
			if def then
				a.rarity = def.rarity
				addRarityFx(a, def.rarity)
			end
			if type(p.speed) == "number" then
				speeds[a] = p.speed
			end
			table.insert(teams[side], a)
			-- Le serveur ne désigne pas toujours un joueur par le même identifiant (uid de profil, id de catalogue,
			-- id de simulation, ou « côté_numéro ») : sans alias, onDecision ne trouvait pas l'acteur et
			-- s'arrêtait → ni animation ni ralenti (bug vu par le créateur).
			byId[actorId] = a
			for _, alias in { p.uid, p.playerId, p.id, ("%s_%d"):format(side, i) } do
				if type(alias) == "string" and alias ~= "" and byId[alias] == nil then
					byId[alias] = a
				end
			end
		end
	end
	relabel("home")
	relabel("away")
	-- Stat Vitesse relative aux 22 joueurs : le plus lent ×0,8, le plus rapide ×1,25.
	local slowest, fastest = math.huge, -math.huge
	for _, value in speeds do
		slowest, fastest = math.min(slowest, value), math.max(fastest, value)
	end
	for a, value in speeds do
		a.speedFactor = if fastest > slowest then 0.85 + 0.3 * (value - slowest) / (fastest - slowest) else 1
	end
	-- Ballon usé v2 (maillage texturé) ; sphère de secours tant qu'il n'est pas chargé.
	local b: BasePart
	local template = ballLook.template
	if template then
		b = template:Clone()
	else
		local sphere = Instance.new("Part")
		sphere.Shape = Enum.PartType.Ball
		b = sphere
	end
	b.Name = "Ball"
	-- Vrai ballon (retour du créateur : « une boule de lumière ») : taille réelle ×1,3 pour la lisibilité,
	-- matière mate, pas de néon ; la traînée ne s'allume que pendant les vols (voir la boucle du ballon).
	b.Size = Vector3.one * MatchAnims.BALL_DIAMETER * 1.3
	b.Color = Color3.fromRGB(245, 245, 245)
	b.Material = Enum.Material.SmoothPlastic
	b.Anchored = true
	b.CanCollide = false
	b.CanQuery = false
	b.Parent = folder
	local halo = Instance.new("Part")
	halo.Name = "BallHalo"
	halo.Shape = Enum.PartType.Ball
	halo.Size = b.Size * 1.6
	halo.Color = Color3.fromRGB(64, 217, 255)
	halo.Material = Enum.Material.Neon
	halo.Transparency = 1 -- halo néon retiré (« boule de lumière ») ; gardé invisible pour ne rien casser
	halo.Anchored = true
	halo.CanCollide = false
	halo.CanQuery = false
	halo.CanTouch = false
	halo.CastShadow = false
	halo.Parent = folder
	local a0 = Instance.new("Attachment")
	a0.Name = "TrailA"
	a0.Position = Vector3.new(0, 0, -0.2)
	a0.Parent = b
	local a1 = Instance.new("Attachment")
	a1.Name = "TrailB"
	a1.Position = Vector3.new(0, 0, 0.2)
	a1.Parent = b
	local trail = Instance.new("Trail")
	trail.Name = "BallTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1))
	trail.Transparency = NumberSequence.new(0.55, 1)
	trail.Lifetime = 0.25
	trail.MinLength = 0
	trail.FaceCamera = true
	trail.LightEmission = 0
	trail.Enabled = false
	trail.Parent = b
	local center = MatchPitch.slotToWorld(50, 50, "home")
	b.Position = (center or Vector3.zero) + Vector3.new(0, b.Size.Y / 2, 0)
	halo.Position = b.Position
	ball, ballHalo = b, halo
	-- Repères de la pelouse (mètres Blender → studs) pour les déplacements d'équipe.
	pitchCenter = center
	local own = MatchPitch.slotToWorld(50, 0, "home")
	local far = MatchPitch.slotToWorld(50, 100, "home")
	if own and far then
		pitchLength = (far - own).Magnitude
	end
	-- Caméra posée tout de suite au-dessus du terrain : sinon la caméra de retransmission glissait depuis l'ancienne
	-- position (bureau, ~12 000 studs) et passait sous la pelouse → écran vide au coup d'envoi (vu par le créateur).
	if center then
		local axis = MatchPitch.attackDirection("home")
		local side = Vector3.new(-axis.Z, 0, axis.X)
		local cam = workspace.CurrentCamera
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(center - side * 95 + Vector3.new(0, 55, 0), center)
		cameraFocus = center
		snapCamera = true
	end
	quickFormat = event.format == "quick"
	stepConnection = RunService.RenderStepped:Connect(step)
	-- Streaming : le match se joue au Stade National, souvent loin du personnage (lobby). Sans ce chargement,
	-- la caméra ne voit que du vide. On attend la zone autour du terrain avant de lancer le coup d'envoi.
	task.spawn(function()
		if center then
			pcall(function()
				player:RequestStreamAroundAsync(center, 10)
			end)
		end
		if event.format == "quick" and folder then
			placeMiniGoals(folder)
		end
		task.wait(0.4)
		if token ~= entranceToken then
			return -- match effacé ou coup d'envoi déjà reçu pendant le chargement
		end
		if not withEntrance then
			kickoffSequence()
			return
		end
		local venueName = if type(event.stadium) == "string" then event.stadium else "NationalStadium"
		local format = if type(event.format) == "string" then event.format else nil
		if center and Lib.MatchEntrancePlayer.available(venueName, format) then
			entranceCancel = Lib.MatchEntrancePlayer.play({
				venue = venueName,
				format = format,
				teams = teams :: any,
				center = center,
				axis = MatchPitch.attackDirection("home"),
				started = function()
					if token == entranceToken then
						Lib.MatchIntro.begin(event) -- calques VS puis compositions, par-dessus l'entrée
					end
				end,
				done = function()
					if token == entranceToken then
						entranceCancel = nil
						Lib.MatchIntro.stop()
						beginFormation(event.matchId)
					end
				end,
			})
		else
			beginFormation(event.matchId)
		end
	end)
	task.delay(3, runAnimShowcase)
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

local function onGoalNow(event: { [string]: any })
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
	PlayTrack.dip(function()
		if folder == nil then
			return -- match déjà nettoyé (événement « end » arrivé pendant le fondu) : pas de séquence, la caméra reste libre
		end
		goalSequence(scorers, function()
			task.spawn(hardReset, nil)
		end)
	end)
end

-- ─── Interactions v2 (MATCH-003) ─────────────────────────────────────────────
-- Le serveur envoie la décision (MatchDecision) puis le résultat (shot/duel/pass/…).
-- La vue place les deux acteurs à 10 studs, joue l'approche au ralenti ×0,1, puis la résolution A/D.

local function actorForId(id: unknown): Actor?
	if type(id) ~= "string" then
		return nil
	end
	return byId[id]
end

-- Le choix du défenseur (tacle / bloc) et l'issue déterminent la paire d'animations.
local function duelInteraction(attack: unknown, defense: unknown, attackerWins: boolean): string
	local a = if type(attack) == "string" then attack else ""
	local d = if type(defense) == "string" then defense else ""
	if a == "dodge" then
		if d == "block" then
			return if attackerWins then "duel_block_lose" else "duel_block_win"
		end
		return if attackerWins then "duel_dodge_win" else "duel_dodge_fail"
	elseif a == "force" then
		if d == "block" then
			return if attackerWins then "duel_tackle_lose" else "duel_power_lose"
		end
		return if attackerWins then "duel_power_win" else "duel_tackle_win"
	end
	return if attackerWins then "duel_phase_through" else "duel_power_lose"
end

-- Issue d'un tir (créateur, 2026-12-04) : « soit il saute et arrête le ballon, soit il saute et le ballon entre ».
-- But → plongeon trop court (DiveLate) ; arrêt → plongeon capté (DiveCatch). Plus de gardien battu sur place
-- (Beaten), de plongeon du mauvais côté sur un arrêt (DiveWrong) ni d'arrêt sans plongeon.
local function shotInteraction(_attack: unknown, _defense: unknown, goal: boolean): string
	return if goal then "shot_goal_placed" else "shot_save_catch"
end

-- Geste du tireur selon le choix du joueur (puissant / placé), indépendant de l'issue.
local function shotAttackAnim(attack: unknown): string
	return if attack == "shot_power" then "R15_I2_Shot_A_Power" else "R15_I2_Shot_A_Placed"
end

-- ─── Flux d'interaction (MATCH-006, docs/design/INTERACTIONS_FLUX.md) ───────────────────────────────
-- APPROCHE (l'IA arrête le presseur à gapTrigger) → DÉCLENCHEMENT depuis les positions réelles (aucune téléportation)
-- → DÉCISION : ralenti GLOBAL (timeScale 1 → 0,1 en rampe), duellistes qui avancent à peine, désaturation, caméra
-- resserrée → RÉSOLUTION : écart gapResolve de la famille, paire A/D, temps 0,1 → 1 (smoothstep 0,73 s),
-- micro-gel 0,12 s au marqueur Impact + secousse → REPRISE depuis la position finale.

type Interaction = {
	attacker: Actor,
	defender: Actor,
	family: string,
	tracks: { AnimationTrack },
	token: number,
	winsA: boolean?, -- résultat connu (résolution) : sert à replacer le perdant derrière le gagnant
}
local current: Interaction? = nil
local interactionToken = 0
local slowConnection: RBXScriptConnection? = nil
local slowFx: ColorCorrectionEffect? = nil

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function setSlowFx(on: boolean)
	if not slowFx then
		local fx = Instance.new("ColorCorrectionEffect")
		fx.Name = "MatchSlowMotion"
		fx.Parent = game:GetService("Lighting")
		slowFx = fx
	end
	local fx = slowFx :: ColorCorrectionEffect
	TweenService:Create(fx, TweenInfo.new(0.35), {
		Saturation = if on then -0.35 else 0,
		Contrast = if on then 0.08 else 0,
	}):Play()
	fovOffset = if on then -6 else 0
end

local function stopSlowLoop()
	if slowConnection then
		slowConnection:Disconnect()
		slowConnection = nil
	end
end

-- Libère les duellistes : ils reprennent le suivi depuis leur position finale (pas de snap).
local function endInteraction(token: number)
	local it = current
	if not it or it.token ~= token then
		return
	end
	stopSlowLoop()
	for _, track in it.tracks do
		if track.IsPlaying then
			track:AdjustSpeed(1)
		end
	end
	for _, a in { it.attacker, it.defender } do
		a.locked = false
		a.target = a.root.Position
	end
	-- Repositionnement d'après le résultat (créateur) : le perdant d'un duel se replace derrière le gagnant
	-- pendant ~1,6 s au lieu de rester collé à lui.
	if it.winsA ~= nil and it.attacker ~= it.defender and it.family ~= "shot" then
		local winner = if it.winsA then it.attacker else it.defender
		local loser = if it.winsA then it.defender else it.attacker
		-- Dribble réussi : le défenseur battu se retourne et chasse, et toute sa défense passe en alerte.
		loser.beatenChase = it.winsA
		loser.recoverUntil = os.clock() + (if it.winsA then 3 else 1.6)
		loser.recoverFrom = winner
		if it.winsA then
			lastBeat = { side = loser.side, at = os.clock() }
		end
	end
	freezeOthers = false
	table.clear(duelists)
	timeScale = 1
	setSlowFx(false)
	duelFocus = nil
	current = nil
end

local function stopApproach(a: Actor)
	for _, family in MatchInteractions.FAMILIES do
		for _, name in { family.approachA, family.approachD } do
			local anim = MatchInteractions.ANIMS[name]
			if anim then
				a.anim.stopRaw(anim.animationId)
			end
		end
	end
end

-- Terrain figé (interaction) : aucun joueur figé à moins de SEPARATION d'un autre ni à moins de 9 studs des
-- duellistes. Deux joueurs écartés dans la même direction tombaient au même point, puis restaient l'un dans
-- l'autre pendant tout le ralenti (vu en 11v11).
local function spreadFrozen(attacker: Actor?, defender: Actor?, centres: { Vector3 })
	-- Calcul sur des positions de travail, puis glissement (slideTo) : avant, les joueurs étaient téléportés
	-- (créateur, 2026-12-04 : « un personnage passe d'une position à une autre sans délai »).
	local spot: { [Actor]: Vector3 } = {}
	for _, list in teams do
		for _, a in list do
			spot[a] = a.slideTo or a.root.Position
		end
	end
	for _ = 1, 8 do
		local changed = false
		for _, listA in teams do
			for _, a in listA do
				if a ~= attacker and a ~= defender then
					local position = spot[a]
					for _, listB in teams do
						for _, b in listB do
							if b ~= a and b ~= attacker and b ~= defender then
								local otherSpot = spot[b]
								local gap = Vector3.new(position.X - otherSpot.X, 0, position.Z - otherSpot.Z)
								if gap.Magnitude < SEPARATION + 0.5 then
									local push = if gap.Magnitude > 0.1
										then gap.Unit
										else Vector3.new(0, 0, 1)
									position += push * (SEPARATION + 0.5 - gap.Magnitude) * 0.5
									changed = true
								end
							end
						end
					end
					for _, centre in centres do
						local gap = Vector3.new(position.X - centre.X, 0, position.Z - centre.Z)
						if gap.Magnitude < 9 then
							position += (if gap.Magnitude > 0.1 then gap.Unit else Vector3.new(1, 0, 0)) * (9 - gap.Magnitude)
						end
					end
					spot[a] = insidePitch(position, if a.role == "GK" then 0.5 else 2)
				end
			end
		end
		if not changed then
			break
		end
	end
	for a, position in spot do
		if a ~= attacker and a ~= defender and flatDistance(position, a.root.Position) > 0.3 then
			a.slideTo = position
			a.target = position
		end
	end
end

local function faceEachOther(a: Actor, b: Actor)
	local pa, pb = a.root.Position, b.root.Position
	local flat = Vector3.new(pb.X - pa.X, 0, pb.Z - pa.Z)
	-- Écart nul (joueurs superposés) : lookAt donnerait une orientation invalide (NaN) → la caméra partait au ciel.
	local dir = if flat.Magnitude > 0.2 then flat.Unit else MatchPitch.attackDirection(a.side)
	a.root.CFrame = CFrame.lookAt(pa, pa + dir)
	b.root.CFrame = CFrame.lookAt(pb, pb - dir)
end

-- Fin de clip d'interaction : le clip déplace le corps (endOffset / endYawDeg, repère de la racine au début du clip,
-- −Z avant, +X droite). À la dernière image, on reporte ce déplacement sur la racine et on coupe la piste dans la
-- même image : sinon le joueur revenait d'un coup à son point de départ (jusqu'à 35 studs pour un dribble).
-- Reports de fin de clip en attente. Une nouvelle interaction les applique tout de suite (au prorata du clip joué) :
-- sinon le report d'une percée tombait une image après le début de la décision suivante (saut de ~25 studs, console).
local pendingSettles: { [() -> ()]: boolean } = {}
-- Après Stop(0), la pose du clip (Transform des Motor6D) reste appliquée jusqu'à la prochaine étape d'animation :
-- l'image affichée montrait la racine déplacée + l'ancien décalage du clip (corps projeté ~17 studs plus loin, console).
-- On remet le joint racine à zéro dans la même image : le corps tombe exactement sur la nouvelle racine.
local function clearRootMotion(a: Actor)
	local torso = a.model:FindFirstChild("LowerTorso")
	local joint = torso and torso:FindFirstChild("Root")
	-- Rig classique (Motor6D) ou rig à contraintes (AnimationConstraint) : les deux portent la pose dans Transform.
	if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
		(joint :: any).Transform = CFrame.identity
	end
end
-- Sonde de debug (labo Studio) : trace chaque report de fin de clip.
local settleProbe: ((string) -> ())? = nil
function MatchView.setSettleProbe(probe: ((string) -> ())?)
	settleProbe = probe
end
local function flushSettles()
	local list = {}
	for flush in pendingSettles do
		table.insert(list, flush)
	end
	for _, flush in list do
		flush()
	end
end

local function settleAtEnd(a: Actor, track: AnimationTrack, anim: MatchInteractions.Anim)
	local offset = anim.endOffset or Vector3.zero
	local yaw = anim.endYawDeg or 0
	if anim.loop or (Vector3.new(offset.X, 0, offset.Z).Magnitude < 0.05 and math.abs(yaw) < 1) then
		return
	end
	local connection: RBXScriptConnection? = nil
	local function disconnect()
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end
	-- Report sur la racine de là où le clip a VRAIMENT mis le corps (torse mesuré dans le repère de la racine), et
	-- non de l'endOffset du catalogue : certains endOffset sont faux (tacle gagné : 18,7 studs annoncés, 10,5 réels →
	-- saut de 8 studs, console). Le corps ne bouge donc pas à l'écran ; seule la racine le rejoint.
	local function apply(kind: string, fraction: number)
		local torso = a.model:FindFirstChild("LowerTorso")
		local rel = if torso and torso:IsA("BasePart") then a.root.CFrame:ToObjectSpace(torso.CFrame) else nil
		local shift = if rel
			then Vector3.new(rel.Position.X, 0, rel.Position.Z)
			else Vector3.new(offset.X, 0, offset.Z) * fraction
		local turn = if rel
			then math.atan2(-rel.LookVector.X, -rel.LookVector.Z)
			else math.rad(yaw * fraction)
		if settleProbe then
			settleProbe(
				("%s %s f=%.2f corps=%.1f,%.1f catalogue=%.1f,%.1f"):format(
					kind,
					a.model.Name,
					fraction,
					shift.X,
					shift.Z,
					offset.X * fraction,
					offset.Z * fraction
				)
			)
		end
		track:Stop(0)
		local moved = a.root.CFrame * CFrame.new(shift) * CFrame.Angles(0, turn, 0)
		-- Pas de recadrage ici (le corps resterait sur place et la racine sauterait) : step ramène le joueur en douceur.
		local position = moved.Position
		a.root.CFrame = moved.Rotation + position
		clearRootMotion(a)
		a.target = position
	end
	local flush: () -> ()
	flush = function()
		pendingSettles[flush] = nil
		disconnect()
		if not track.IsPlaying or track.Length <= 0 or not a.root.Parent then
			return
		end
		apply("flush", math.clamp(track.TimePosition / track.Length, 0, 1))
	end
	pendingSettles[flush] = true
	connection = RunService.RenderStepped:Connect(function(dt)
		if track.IsPlaying and track.Length <= 0 and a.root.Parent then
			return -- première lecture : animation pas encore chargée (Length = 0), on attend au lieu d'abandonner
		end
		if not track.IsPlaying or not a.root.Parent then
			pendingSettles[flush] = nil
			disconnect() -- piste coupée par autre chose : rien à reporter
			if settleProbe then
				settleProbe(("perdu %s t=%.2f/%.2f"):format(a.model.Name, track.TimePosition, track.Length))
			end
			return
		end
		-- Marge = une image et demie de clip au moins : la piste ne doit jamais finir seule entre deux images
		-- (sa pose disparaît alors avant le report, et le corps revient d'un coup à la racine).
		local margin = math.max(0.06, dt * math.abs(track.Speed) * 1.5)
		if track.TimePosition >= track.Length - margin then
			pendingSettles[flush] = nil
			disconnect()
			apply("settle", 1)
		end
	end)
end

-- Résolution : placement à l'écart de la famille, paire A/D, rampe du temps, micro-gel à l'impact.
local function playResolve(attacker: Actor?, defender: Actor?, key: string, attackerWins: boolean?)
	local interaction = MatchInteractions.BY_ID[key]
	if not interaction or not attacker then
		return
	end
	flushSettles()
	interactionToken += 1
	local token = interactionToken
	stopSlowLoop()
	stopApproach(attacker)
	if defender then
		stopApproach(defender)
	end
	local family = MatchInteractions.FAMILIES[interaction.family]
	local gap = if family then family.gapResolve else 9
	-- Écart de résolution sur l'axe du duel (le gardien reste dans son but : c'est le tireur qui se place).
	local startA, startD = attacker.root.Position, if defender then defender.root.Position else nil
	local goalA, goalD = startA, startD
	if defender and startD then
		local axis = Vector3.new(startD.X - startA.X, 0, startD.Z - startA.Z)
		axis = if axis.Magnitude > 0.1 then axis.Unit else MatchPitch.attackDirection(attacker.side)
		if interaction.family == "shot" then
			goalA = startA -- le tireur frappe d'où il est (entrée de surface), il ne fonce plus sur le gardien
		elseif interaction.family == "rushout" then
			goalA = Vector3.new(startD.X, startA.Y, startD.Z) - axis * gap
		else
			goalD = Vector3.new(startA.X, startD.Y, startA.Z) + axis * gap
		end
	end
	attacker.locked = true
	if defender then
		defender.locked = true
	end
	local tracks: { AnimationTrack } = {}
	local impact: number? = nil
	local function play(who: Actor?, name: string?, isA: boolean)
		if not who or not name then
			return
		end
		local anim = MatchInteractions.ANIMS[name]
		if not anim then
			return
		end
		local track = who.anim.playRaw(anim.animationId, MatchInteractions.RESOLVE.blendInSec, timeScale)
		if track then
			track.Looped = false
			table.insert(tracks, track)
			settleAtEnd(who, track, anim)
			if isA then
				impact = anim.markers.Impact or anim.markers.Hit
			end
		end
	end
	play(attacker, interaction.A, true)
	play(defender, interaction.D, false)
	spreadFrozen(
		attacker,
		defender,
		{ attacker.root.Position, if defender then defender.root.Position else attacker.root.Position }
	)
	-- Séquences : le reste du terrain continue au ralenti (timeScale) pendant la résolution, puis reprend sa vitesse
	-- (créateur : « pas de transition entre les interactions et la reprise de jeu »).
	freezeOthers = not playMode
	duelists = if defender then { attacker, defender } else { attacker }
	current = {
		attacker = attacker,
		defender = defender or attacker,
		family = interaction.family,
		tracks = tracks,
		token = token,
		winsA = attackerWins,
	}
	local fromScale = math.min(timeScale, MatchInteractions.RESOLVE.timeRamp[1])
	local rampSec = MatchInteractions.RESOLVE.rampSec
	local elapsed, hitstopUntil, impactDone = 0, 0, false
	local glided = 0
	local glideDistance =
		math.max((goalA - startA).Magnitude, if startD and goalD then (goalD - startD).Magnitude else 0)
	local glideTime = math.max(0.15, glideDistance / (SPRINT * 1.5))
	local camera = workspace.CurrentCamera
	slowConnection = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		-- Glissement vers l'écart de résolution, au plus à la vitesse d'un sprint et demi (plus de saut visible).
		local glide = smoothstep(math.min(elapsed / glideTime, 1))
		-- Glissement par incréments (et non position absolue) : si le clip se termine pendant le glissement, le report
		-- de fin de clip n'est plus écrasé (le joueur revenait 17 studs en arrière, console).
		local glideStep = glide - glided
		glided = glide
		if glideStep > 0 then
			attacker.root.CFrame += (goalA - startA) * glideStep
			if defender and startD and goalD then
				defender.root.CFrame += (goalD - startD) * glideStep
				if glide < 1 then
					faceEachOther(attacker, defender)
				end
			end
		end
		if defender then
			duelSpread = flatDistance(attacker.root.Position, defender.root.Position)
			duelFocus = (attacker.root.Position + defender.root.Position) / 2
				- Vector3.new(0, attacker.height, 0)
		end
		local now = os.clock()
		if now < hitstopUntil then
			-- Micro-gel : tout est figé, légère secousse.
			camera.CFrame *= CFrame.new((math.random() - 0.5) * 0.35, (math.random() - 0.5) * 0.35, 0)
			return
		end
		timeScale = fromScale + (1 - fromScale) * smoothstep(elapsed / rampSec)
		local first = tracks[1]
		if impact and not impactDone and first and first.TimePosition >= impact then
			impactDone = true
			hitstopUntil = now + 0.12
			for _, track in tracks do
				track:AdjustSpeed(0)
			end
			return
		end
		for _, track in tracks do
			if track.IsPlaying then
				track:AdjustSpeed(timeScale)
			end
		end
		local done = elapsed > rampSec
			and (not first or not first.IsPlaying or first.TimePosition >= first.Length - 0.05)
		if done or elapsed > 4 then
			endInteraction(token)
		end
	end)
end

-- ─── Tir découpé en plans (demande du créateur, 2026-12-04, comme les jeux DS) ────────────────────────────────
-- Plan « frappe » : caméra sur le tireur, ballon 1 au pied jusqu'au contact, puis il sort du cadre.
-- Plan « vol » : ballon 2 seul, caméra qui le suit, aucune animation de joueur.
-- Plan « réaction » : coupe sur le gardien, dont le clip démarre juste avant le contact (pas d'attente immobile) ;
-- ballon 3 qui rejoint ses mains au marqueur Impact puis suit l'issue (capté, repoussé, au fond).
-- Retour : le ballon du match reprend la position finale, puis la vitesse revient en douceur.
-- Les coupes masquent les changements de ballon. Valeurs par défaut en attendant les données de plans de Claude
-- Desktop (durées, caméras, startAt, contacts, trajectoires).
local SHOT_PLANS = {
	strikeTail = 0.3, -- s après le contact du tireur avant la coupe
	flight = 0.7, -- durée du plan vol
	reactionLead = 0.25, -- le clip du gardien démarre à Impact − 0,25 s
	reactionMax = 1.1,
	goalTail = 0.45, -- ballon au fond : temps du filet après le contact manqué
	resumeSec = 0.5, -- reprise de la vitesse du jeu
}
local shotPlansActive = false
local shotPlansCleanup: (() -> ())? = nil
local pendingGoal: { [string]: any }? = nil

local function planBall(): BasePart?
	if not ball or not folder then
		return nil
	end
	local b = ball:Clone()
	b.Name = "PlanBall"
	b.Transparency = 0
	local trail = b:FindFirstChild("BallTrail")
	if trail and trail:IsA("Trail") then
		trail.Enabled = false
	end
	b.Parent = folder
	return b
end

local function bezier(a: Vector3, b: Vector3, arc: number, t: number): Vector3
	local c = (a + b) / 2 + Vector3.new(0, arc, 0)
	return a * (1 - t) ^ 2 + c * 2 * (1 - t) * t + b * t ^ 2
end

local function handsOf(a: Actor): Vector3
	local right = a.model:FindFirstChild("RightHand", true)
	local left = a.model:FindFirstChild("LeftHand", true)
	if right and left and right:IsA("BasePart") and left:IsA("BasePart") then
		return (right.Position + left.Position) / 2
	end
	return a.root.Position + Vector3.new(0, 1, 0)
end

local function playShotPlans(shooter: Actor, keeper: Actor, key: string, goal: boolean, attackAnim: string?)
	local interaction = MatchInteractions.BY_ID[key]
	local animA = interaction and MatchInteractions.ANIMS[attackAnim or interaction.A]
	local animD = interaction and MatchInteractions.ANIMS[interaction.D]
	if not interaction or not animA or not animD or not ball then
		return false
	end
	-- Fin de la décision : plus de ralenti, les deux acteurs sont pilotés par les plans, le reste est figé.
	flushSettles()
	interactionToken += 1
	stopSlowLoop()
	stopApproach(shooter)
	stopApproach(keeper)
	setSlowFx(false)
	current = nil
	timeScale = 1
	shooter.locked, keeper.locked = true, true
	freezeOthers = true
	table.clear(duelists)
	-- Le cadrage de duel posé par la décision n'est levé que par endInteraction, que les plans n'appellent pas :
	-- sans ceci, la caméra restait figée sur le tireur et le gardien après chaque tir (ballon hors champ, console).
	duelFocus = nil
	carrier = nil
	ballTarget = nil
	local logical = ball :: BasePart
	logical.Transparency = 1
	shotPlansActive = true
	PlayTrack.boards(true) -- panneaux LED derrière le but : ils bouchaient les plans bas de tir

	local S, K = shooter.root.Position, keeper.root.Position
	local towards = Vector3.new(K.X - S.X, 0, K.Z - S.Z)
	local f = if towards.Magnitude > 0.5 then towards.Unit else MatchPitch.attackDirection(shooter.side)
	local r = f:Cross(Vector3.yAxis)
	shooter.root.CFrame = CFrame.lookAt(S, S + f)
	keeper.root.CFrame = CFrame.lookAt(K, K - f)
	local radius = logical.Size.Y / 2
	local groundY = S.Y - shooter.height
	local name = interaction.D
	local catches = not goal and (string.find(name, "Catch") ~= nil or string.find(name, "Smother") ~= nil)
	local impactA = animA.markers.Impact or animA.markers.Hit or 0.17
	local impactD = animD.markers.Impact or animD.markers.Hit or 0.3
	local startAt = math.max(0, impactD - SHOT_PLANS.reactionLead)
	local contactT = impactD - startAt
	local strikeEnd = impactA + SHOT_PLANS.strikeTail
	local flightEnd = strikeEnd + SHOT_PLANS.flight
	local reactionLen = math.min(animD.duration - startAt, SHOT_PLANS.reactionMax)
	if goal then
		reactionLen = math.max(reactionLen, contactT + SHOT_PLANS.goalTail + 0.3)
	end
	local total = flightEnd + reactionLen
	-- Points de la trajectoire : sortie du cadre du tireur, entrée dans le cadre du gardien, but (si but).
	local exitPoint = S + f * 6
	exitPoint = Vector3.new(exitPoint.X, groundY + 1.5, exitPoint.Z)
	local entryPoint = K - f * 7
	entryPoint = Vector3.new(entryPoint.X, groundY + 3, entryPoint.Z)
	local goalLine = MatchPitch.goalToWorld(shooter.side) or (K + f * 4)
	local netPoint = Vector3.new(goalLine.X, groundY + 3.2, goalLine.Z)
		+ f * 3
		+ r * (if (keeper.phase or 0) % 2 < 1 then 7 else -7)

	local ball1, ball2, ball3 = planBall(), nil :: BasePart?, nil :: BasePart?
	local trackA = shooter.anim.playRaw(animA.animationId, 0.05, 1)
	if trackA then
		settleAtEnd(shooter, trackA, animA)
	end
	local trackD: AnimationTrack? = nil
	local finalBall = netPoint
	local deflectFrom: Vector3? = nil
	local deflectTo = K - f * 16 + r * (if (shooter.phase or 0) % 2 < 1 then 10 else -10)
	deflectTo = Vector3.new(deflectTo.X, groundY + radius, deflectTo.Z)

	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		shotPlansActive = false
		PlayTrack.boards(false)
		shotPlansCleanup = nil
		for _, b in { ball1, ball2, ball3 } do
			if b then
				b:Destroy()
			end
		end
		-- But : le ballon retombe au fond du filet (il restait suspendu à 3 studs près du poteau pendant la séquence).
		local restY = if goal then groundY + radius else math.max(finalBall.Y, groundY + radius)
		logical.Position = Vector3.new(finalBall.X, restY, finalBall.Z)
		logical.Transparency = 0
		shooter.locked, keeper.locked = false, goal
		shooter.target, keeper.target = shooter.root.Position, keeper.root.Position
		if goal and trackD and trackD.IsPlaying then
			-- But encaissé : le gardien reste au sol dans sa pose de plongeon jusqu'à la cinématique de but (créateur :
			-- « le goal bug dans son animation d'arrêt échoué » : il se relevait, se recouchait, se relevait).
			trackD:AdjustSpeed(0)
			PlayTrack.held = { actor = keeper, track = trackD }
		end
		if catches then
			carrier = keeper
		end
		freezeOthers = false
		snapCamera = true
		-- Reprise progressive : 0,3 → 1 en douceur (plus d'à-coup au retour du jeu).
		local started = os.clock()
		timeScale = 0.3
		local resume: RBXScriptConnection? = nil
		resume = RunService.RenderStepped:Connect(function()
			local k = smoothstep((os.clock() - started) / SHOT_PLANS.resumeSec)
			timeScale = 0.3 + 0.7 * k
			if k >= 1 and resume then
				resume:Disconnect()
			end
		end)
		local goalEvent = pendingGoal
		pendingGoal = nil
		if goalEvent then
			task.defer(onGoalNow, goalEvent)
		end
	end
	shotPlansCleanup = cleanup

	playSequence(total, 999, function(t: number)
		local camera = workspace.CurrentCamera
		if t < strikeEnd then
			-- Plan frappe : caméra basse, de côté, sur le tireur.
			camera.CFrame = CFrame.lookAt(S + r * 7 + f * 3.5 + Vector3.new(0, 0.6, 0), S + f * 1.5)
			camera.FieldOfView = 45
			if ball1 then
				if t < impactA then
					ball1.Position = (shooter.root.CFrame * CFrame.new(0, -shooter.height + radius, -1.8)).Position
				else
					local d = (t - impactA) * 110
					ball1.Position = S
						+ f * (1.8 + d)
						+ Vector3.new(0, -shooter.height + radius + d * 0.12, 0)
				end
			end
		elseif t < flightEnd then
			-- Plan vol : ballon 2 seul, caméra qui le suit.
			if ball1 then
				ball1:Destroy()
				ball1 = nil
				ball2 = planBall()
				local trail = ball2 and ball2:FindFirstChild("BallTrail")
				if trail and trail:IsA("Trail") then
					trail.Enabled = true
				end
			end
			local u = (t - strikeEnd) / SHOT_PLANS.flight
			local p = bezier(exitPoint, entryPoint, 3, u)
			if ball2 then
				ball2.CFrame = CFrame.new(p) * CFrame.Angles(u * 40, u * 15, 0)
			end
			camera.CFrame = CFrame.lookAt(p - f * 9 + r * 3 + Vector3.new(0, 2.5, 0), p + f * 6)
			camera.FieldOfView = 55
		else
			-- Plan réaction : coupe sur le gardien, clip démarré juste avant le contact.
			if ball2 then
				ball2:Destroy()
				ball2 = nil
				ball3 = planBall()
				trackD = keeper.anim.playRaw(animD.animationId, 0, 1)
				if trackD then
					trackD.Looped = false
					trackD.TimePosition = startAt
					settleAtEnd(keeper, trackD, animD)
					if goal then
						-- But : le plongeon se fige sur sa dernière image (gardien au sol) au lieu de rendre la main
						-- à l'animation d'attente qui le relevait.
						local dive = trackD
						task.spawn(function()
							while
								dive.IsPlaying
								and (dive.Length == 0 or dive.TimePosition < dive.Length - 0.08)
							do
								task.wait()
							end
							if dive.IsPlaying then
								dive:AdjustSpeed(0)
							end
						end)
					end
				end
			end
			camera.CFrame =
				-- Contrechamp face au gardien (du côté du tireur) : son plongeon latéral traverse l'image. Le plan de côté
				-- le filmait plongeant VERS la caméra, vu par la tête ou les pieds : « une boule tête en bas » (revue
				-- visuelle 2026-12-06 ; les clips sont justes, vérifié par Design et par les pistes en jeu).
				CFrame.lookAt(K - f * 16 + r * 2 + Vector3.new(0, 3.5, 0), K + f * 1 + Vector3.new(0, 1.2, 0))
			camera.FieldOfView = 50
			local e = t - flightEnd
			if not ball3 then
				return
			end
			if goal then
				-- Le gardien est battu : le ballon passe à côté de lui et finit au fond du filet.
				local u = math.clamp(e / (contactT + SHOT_PLANS.goalTail), 0, 1)
				ball3.Position = bezier(entryPoint, netPoint, 1.5, u)
				finalBall = netPoint
			elseif e < contactT then
				ball3.Position = entryPoint:Lerp(handsOf(keeper), smoothstep(e / math.max(contactT, 0.05)))
			elseif catches then
				ball3.Position = handsOf(keeper)
				finalBall = ball3.Position
			else
				-- Repoussé (poing, plongeon repoussé, bloc) : le ballon repart vers le terrain.
				deflectFrom = deflectFrom or handsOf(keeper)
				local u = math.clamp((e - contactT) / 0.5, 0, 1)
				ball3.Position = bezier(deflectFrom :: Vector3, deflectTo, 6, u)
				finalBall = ball3.Position
			end
		end
	end, cleanup)
	return true
end

-- But : le serveur l'envoie juste après le tir ; pendant les plans du tir, la célébration attend leur fin.
local function onGoal(event: { [string]: any })
	PlayTrack.release() -- la séquence lâche les joueurs : place à la célébration
	if shotPlansActive then
		pendingGoal = event
		return
	end
	onGoalNow(event)
end

-- Approche au ralenti : boucles d'approche de la famille, vitesse liée à l'horloge de match.
local function playApproach(attacker: Actor, defender: Actor, family: string): { AnimationTrack }
	local fam = MatchInteractions.FAMILIES[family]
	local tracks: { AnimationTrack } = {}
	if not fam then
		return tracks
	end
	stopApproach(attacker)
	stopApproach(defender)
	local function loop(who: Actor, name: string)
		local anim = MatchInteractions.ANIMS[name]
		if not anim then
			return
		end
		local track = who.anim.playRaw(anim.animationId, 0.15, timeScale)
		if track then
			track.Looped = true
			table.insert(tracks, track)
		end
	end
	loop(attacker, fam.approachA)
	loop(defender, fam.approachD)
	return tracks
end

local function onDecision(payload: { [string]: any })
	local attackerData = payload.attacker
	local defenderData = payload.defender
	if type(attackerData) ~= "table" or type(defenderData) ~= "table" then
		return
	end
	local attacker = actorForId(attackerData.id)
	local defender = actorForId(defenderData.id)
	if not attacker or not defender then
		return
	end
	flushSettles()
	if shotPlansCleanup then
		-- Nouveau duel pendant les plans d'un tir : on les termine proprement (ballon, verrous, vitesse).
		stopSequence();
		(shotPlansCleanup :: () -> ())()
	end
	if current then
		endInteraction(current.token)
	end
	-- Une décision arrive pendant une séquence (coup d'envoi trop long) : la séquence gardait la caméra et l'on
	-- filmait les tribunes pendant le duel → on la coupe et la caméra se recale sur les duellistes.
	if sequenceActive then
		stopSequence()
		snapCamera = true
	end
	interactionToken += 1
	local token = interactionToken
	-- Déclenchement depuis les positions RÉELLES : aucune téléportation. Si le défenseur choisi par le serveur est
	-- trop près (ou superposé), il recule en douceur jusqu'à la limite de la zone (gapTrigger) pendant l'entrée en
	-- ralenti, au lieu d'un saut.
	attacker.locked, defender.locked = true, true
	carrier = attacker
	faceEachOther(attacker, defender)
	local pa0, pd0 = attacker.root.Position, defender.root.Position
	local gapNow = Vector3.new(pd0.X - pa0.X, 0, pd0.Z - pa0.Z).Magnitude
	-- La caméra de duel prend la main tout de suite (sinon elle restait sur le plan en cours, parfois hors du terrain).
	duelSpread = gapNow
	duelFocus = (pa0 + pd0) / 2 - Vector3.new(0, attacker.height, 0)
	snapCamera = true
	local backOff: Vector3? = nil
	-- Le défenseur est ramené à la limite de la zone d'interaction (gapTrigger), qu'il soit trop près OU trop loin :
	-- la vue 3D ne suit pas exactement les positions du serveur, et un défenseur à 60 studs rendait le duel illisible.
	local gapMin, gapMax = MatchInteractions.GAP_TRIGGER * 0.8, MatchInteractions.GAP_TRIGGER * 1.4
	if payload.kind ~= "shot" and (gapNow < gapMin or gapNow > gapMax) then
		local towards = Vector3.new(pd0.X - pa0.X, 0, pd0.Z - pa0.Z)
		local dir = if gapNow > gapMax and towards.Magnitude > 0.1
			then towards.Unit
			else (attacker.root.CFrame.LookVector * Vector3.new(1, 0, 1))
		dir = if dir.Magnitude > 0.1 then dir.Unit else MatchPitch.attackDirection(attacker.side)
		backOff = pa0 + dir * MatchInteractions.GAP_TRIGGER
		backOff = Vector3.new((backOff :: Vector3).X, pd0.Y, (backOff :: Vector3).Z)
	end
	-- Tir : le tireur était parfois à 60 studs du gardien (aucun des deux à l'image) → il s'avance jusqu'à 24 studs
	-- du gardien pendant l'entrée en ralenti ; le gardien reste dans son but.
	-- Tir depuis l'entrée de la surface (créateur, 2026-12-04 : « pas à un mètre du gardien, l'interaction s'active
	-- quand le joueur vient à peine d'entrer dans la surface ») : 16,5 m du but = 59 studs sur la grande pelouse.
	local shooterSpot: Vector3? = nil
	local goal = MatchPitch.goalToWorld(attacker.side)
	if payload.kind == "shot" and goal then
		local k = MatchPitch.halfLength() / 187.7
		local dir = MatchPitch.attackDirection(attacker.side)
		local lateral = dir:Cross(Vector3.yAxis)
		local across = math.clamp((pa0 - goal):Dot(lateral), -40 * k, 40 * k)
		local spot = goal - dir * (BOX_DEPTH * k + 1) + lateral * across
		shooterSpot = Vector3.new(spot.X, pa0.Y, spot.Z)
	end
	-- Zone dégagée : les joueurs figés à moins de 9 studs d'un duelliste sont écartés (plus de corps superposés).
	local defenderSpot = backOff or pd0
	for _, list in teams do
		for _, bystander in list do
			if bystander ~= attacker and bystander ~= defender then
				for _, centre in { shooterSpot or pa0, defenderSpot } do
					local gap = Vector3.new(
						bystander.root.Position.X - centre.X,
						0,
						bystander.root.Position.Z - centre.Z
					)
					if gap.Magnitude < 9 then
						local push = if gap.Magnitude > 0.1 then gap.Unit else Vector3.new(1, 0, 0)
						local spot = centre + push * 9
						local slide = Vector3.new(spot.X, bystander.root.Position.Y, spot.Z)
						bystander.slideTo = slide
						bystander.target = slide
					end
				end
			end
		end
	end
	if ball then
		ballTarget = nil
	end
	spreadFrozen(attacker, defender, { shooterSpot or pa0, defenderSpot })
	local family = if payload.kind == "shot" then "shot" else "duel"
	local tracks = playApproach(attacker, defender, family)
	freezeOthers = true
	duelists = { attacker, defender }
	current = { attacker = attacker, defender = defender, family = family, tracks = tracks, token = token }
	setSlowFx(true)
	local decision = MatchInteractions.DECISION
	local rampIn = decision.enterRampFrames30 / 30
	-- Rapprochement au plus à la vitesse d'un sprint (la console relevait jusqu'à 100 studs/s : un saut visible).
	local GLIDE_SPEED = SPRINT
	local backOffTime = if backOff then math.max(rampIn, (backOff - pd0).Magnitude / GLIDE_SPEED) else rampIn
	local shooterTime = if shooterSpot
		then math.max(rampIn, (shooterSpot - pa0).Magnitude / GLIDE_SPEED)
		else rampIn
	local gapResolve = (MatchInteractions.FAMILIES[family] or { gapResolve = 9 }).gapResolve
	local elapsed = 0
	stopSlowLoop()
	slowConnection = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		-- Entrée en ralenti : 1 → animTimeScale en douceur.
		timeScale = 1 + (decision.animTimeScale - 1) * smoothstep(elapsed / rampIn)
		for _, track in tracks do
			if track.IsPlaying then
				track:AdjustSpeed(timeScale)
			end
		end
		if backOff then
			local k = smoothstep(elapsed / backOffTime)
			defender.root.CFrame = CFrame.new(pd0:Lerp(backOff, k)) * defender.root.CFrame.Rotation
			if k >= 1 then
				backOff = nil
			end
			faceEachOther(attacker, defender)
		end
		if shooterSpot then
			local k = smoothstep(elapsed / shooterTime)
			attacker.root.CFrame = CFrame.new(pa0:Lerp(shooterSpot, k)) * attacker.root.CFrame.Rotation
			if k >= 1 then
				shooterSpot = nil
			end
			faceEachOther(attacker, defender)
		end
		-- Les duellistes continuent d'avancer, très lentement (×rootSpeedScale au plein ralenti).
		local pa, pd = attacker.root.Position, defender.root.Position
		duelSpread = flatDistance(pa, pd)
		duelFocus = (pa + pd) / 2 - Vector3.new(0, attacker.height, 0)
		local between = Vector3.new(pd.X - pa.X, 0, pd.Z - pa.Z)
		if between.Magnitude > gapResolve then
			local creep = JOG * timeScale * (decision.rootSpeedScale / decision.animTimeScale) * dt
			attacker.root.CFrame += between.Unit * creep
			if family ~= "shot" then
				defender.root.CFrame -= between.Unit * creep
			end
		end
		if ball then
			ball.Position = (attacker.root.CFrame * CFrame.new(0, -attacker.height + ball.Size.Y / 2, -1.8)).Position
		end
		-- Filet de sécurité : sans résultat après la décision, on relâche.
		if elapsed > decision.durationSec + 3 then
			endInteraction(token)
		end
	end)
end

local function onV2Duel(event: { [string]: any })
	local attacker = actorForId(event.attacker)
	local defender = actorForId(event.defender)
	if not attacker then
		return
	end
	local wins = event.attackerWins == true
	playResolve(attacker, defender, duelInteraction(event.attack, event.defense, wins), wins)
	if wins then
		carrier = attacker
	elseif defender then
		task.delay(0.9, function()
			carrier = defender
			defender.anim.play("Receive")
		end)
	end
end

-- Cinématique de super-technique (Config/SigClips) : jouée avant l'issue normale ; sans animation publiée
-- (id vide) ou sans clip pour cette technique, rien ne change. Tir : clip du tireur (s'arrête sur la traînée) ;
-- arrêt du gardien : clip réussi / raté selon l'issue. Dribble / Rempart de Fer (2 rigs) : pas encore branchés.
local function playSigClip(
	event: { [string]: any },
	shooter: Actor,
	keeper: Actor?,
	goal: boolean,
	after: () -> ()
): boolean
	local function run(
		techId: unknown,
		outcome: string,
		user: Actor,
		from: Vector3,
		to: Vector3,
		flip: boolean
	): boolean
		if type(techId) ~= "string" then
			return false
		end
		local clip = SigClips.find(techId, outcome, nil)
		local tech = Techniques.get(techId)
		if not clip or not tech or #clip.rigs ~= 1 or not SigClipPlayer.available(clip) then
			return false
		end
		local anchor = CFrame.lookAt(from, to) * (if flip then CFrame.Angles(0, math.pi, 0) else CFrame.new())
		return SigClipPlayer.play(clip, { user :: any }, anchor, tech.displayName, after)
	end
	if
		keeper
		and run(
			event.defenseTech,
			if goal then "fail" else "success",
			keeper,
			keeper.root.Position,
			shooter.root.Position,
			false
		)
	then
		return true
	end
	if
		run(
			event.attackTech,
			"success",
			shooter,
			shooter.root.Position,
			if keeper then keeper.root.Position else shooter.root.Position + Vector3.zAxis,
			true
		)
	then
		return true
	end
	return false
end

local function onV2ShotNormal(event: { [string]: any })
	local shooter = actorForId(event.shooter)
	local keeper = actorForId(event.keeper)
	if not shooter then
		return
	end
	lastShooter = shooter -- le vrai buteur pour la séquence GOAL
	local goal = event.goal == true
	local key = shotInteraction(event.attack, event.defense, goal)
	local interaction = MatchInteractions.BY_ID[key]
	if
		keeper
		and interaction
		and interaction.family == "shot"
		and playShotPlans(shooter, keeper, key, goal, shotAttackAnim(event.attack))
	then
		return -- tir découpé en plans : ballon et issue gérés par les plans
	end
	playResolve(shooter, keeper, key)
	carrier = nil
	if goal then
		local target = MatchPitch.goalToWorld(shooter.side)
		if target then
			sendBall(target + MatchPitch.attackDirection(shooter.side) * 4 + Vector3.new(0, 4, 0), 18)
		end
	elseif keeper then
		sendBall(keeper.root.Position, 10)
		task.delay(0.7, function()
			carrier = keeper
			keeper.anim.play("Receive")
		end)
	end
end

local function onV2Shot(event: { [string]: any })
	local shooter = actorForId(event.shooter)
	local keeper = actorForId(event.keeper)
	if shooter and (event.attackTech ~= nil or event.defenseTech ~= nil) then
		if
			playSigClip(event, shooter, keeper, event.goal == true, function()
				onV2ShotNormal(event)
			end)
		then
			return
		end
	end
	onV2ShotNormal(event)
end

-- Décision (duel au ralenti) encore ouverte sur ce porteur ? Une passe ou une interception la conclut : sans
-- résolution, les verrous et le gel du terrain restaient jusqu'à l'interaction suivante (6 s figé, console).
local function pendingDecisionOn(from: Actor?): boolean
	local it = current
	return from ~= nil and it ~= nil and it.attacker == from and it.family ~= "shot"
end

local function onV2Pass(event: { [string]: any })
	local from = actorForId(event.from)
	local to = actorForId(event.to)
	if from and pendingDecisionOn(from) then
		local it = current :: any
		playResolve(from, if it.defender ~= from then it.defender else nil, "duel_pass_escape", nil)
		if to then
			local distance = flatDistance(from.root.Position, to.root.Position)
			sendBall(to.root.Position, if distance > 60 then 14 else 3, to, function()
				to.anim.play("Receive")
			end)
		end
		return
	end
	if from then
		-- Passe sous pression : le pack d'interactions v2 (QuickPass), pas la passe générique.
		local interaction = MatchInteractions.BY_ID.duel_pass_escape
		local anim = interaction and MatchInteractions.ANIMS[interaction.A]
		if anim then
			from.anim.playRaw(anim.animationId, 0.08, 1)
		else
			from.anim.play("Pass")
		end
	end
	if to then
		-- Passe au sol courte, petite cloche si elle est longue ; contrôle à l'arrivée du ballon.
		local distance = if from then flatDistance(from.root.Position, to.root.Position) else 30
		sendBall(to.root.Position, if distance > 60 then 14 else 3, to, function()
			to.anim.play("Receive")
		end)
	end
end

local function onV2Interception(event: { [string]: any })
	local by = actorForId(event.by)
	local from = actorForId(event.from)
	if from and pendingDecisionOn(from) then
		local it = current :: any
		local cutter = by or (if it.defender ~= from then it.defender else nil)
		playResolve(from, cutter, "duel_pass_blocked", false)
		if cutter then
			sendBall(cutter.root.Position, 3, cutter)
		end
		return
	end
	if from then
		local interaction = MatchInteractions.BY_ID.duel_pass_blocked
		local anim = interaction and MatchInteractions.ANIMS[interaction.A]
		if anim then
			from.anim.playRaw(anim.animationId, 0.1, 1)
		else
			from.anim.play("Pass")
		end
	end
	if by then
		local interaction = MatchInteractions.BY_ID.duel_pass_blocked
		local anim = interaction and MatchInteractions.ANIMS[interaction.D]
		if anim then
			by.anim.playRaw(anim.animationId, 0.1, 1)
		end
		sendBall(by.root.Position, 3, by)
	end
end

local function onV2Breakthrough(event: { [string]: any })
	local winner = actorForId(event.attacker)
	local loser = actorForId(event.defender)
	-- Même percée répétée par le serveur (pas suivants) : on ne rejoue pas le duel, le porteur continue.
	local key = tostring(event.attacker) .. ">" .. tostring(event.defender)
	local previous = lastBreakthrough
	if previous and previous.key == key and os.clock() - previous.at < 4 then
		return
	end
	lastBreakthrough = { key = key, at = os.clock() }
	if winner then
		playResolve(winner, loser, "duel_phase_through", true)
		sendBall(winner.root.Position, 12, winner)
	end
end

-- Test Studio (attribut Workspace.DevAnimShowcase) : joue une fois chaque animation d'interaction sur les acteurs,
-- pour vérifier que tout le pack est publié et jouable pendant un match. Sans effet en ligne.
runAnimShowcase = function()
	if not RunService:IsStudio() or workspace:GetAttribute("DevAnimShowcase") ~= true then
		return
	end
	task.spawn(function()
		task.wait(2.5)
		local home, away = teams.home, teams.away
		if #home == 0 or #away == 0 then
			return
		end
		local index = 1
		for _, interaction in MatchInteractions.BY_ID do
			local a = home[(index - 1) % #home + 1]
			local d = away[(index - 1) % #away + 1]
			local animA = MatchInteractions.ANIMS[interaction.A]
			local animD = MatchInteractions.ANIMS[interaction.D]
			if a and animA then
				a.anim.playRaw(animA.animationId, 0.05, 1)
			end
			if d and animD then
				d.anim.playRaw(animD.animationId, 0.05, 1)
			end
			index += 1
			task.wait(0.12)
		end
		-- Approches du pack (partagées par toutes les familles).
		local approachActor = home[2] or home[1]
		for _, name in { "R15_Defend", "R15_GKReady", "R15_DribbleSprint" } do
			local anim = MatchInteractions.ANIMS[name]
			if approachActor and anim then
				approachActor.anim.playRaw(anim.animationId, 0.05, 1)
			end
			task.wait(0.12)
		end
		local a = home[2] or home[1]
		if a then
			a.anim.play("Walk", 0.1, 1)
			task.wait(0.25)
			a.anim.play("Dribble", 0.1, 1)
		end
	end)
end

-- Formation choisie au panneau du coach : replace les acteurs de l'équipe du coach à leurs nouvelles places.
local function onFormation(event: { [string]: any })
	local team = event.home
	if type(team) ~= "table" or type(team.players) ~= "table" then
		return
	end
	for _, p in team.players do
		local a = actorForId(p.uid) or actorForId(p.playerId)
		if a then
			local spot = MatchPitch.slotToWorld(tonumber(p.x) or 50, tonumber(p.y) or 50, "home")
			if spot then
				a.slot = Vector3.new(spot.X, spot.Y + a.height, spot.Z)
				a.target = a.slot
			end
			a.homeX, a.homeY = tonumber(p.x) or a.homeX, tonumber(p.y) or a.homeY
			if type(p.role) == "string" then
				a.role = p.role
			end
		end
	end
	relabel("home")
end

local function onHalftime(_event: { [string]: any })
	PlayTrack.release()
	carrier = nil
	for _, list in teams do
		for _, a in list do
			a.anim.stop("Celebrate")
			a.anim.stop("Dejected")
		end
	end
	PlayTrack.dip(halftimeSequence)
end

-- Aiguillage des événements de match (serveur, ou labo de test en Studio : MatchLab).
local eventListeners: { (event: { [string]: any }) -> () } = {}
local function notify(event: { [string]: any })
	for _, listener in eventListeners do
		task.spawn(listener, event)
	end
end

-- Nouvelle séquence : postes → acteurs, ballon donné au poste de départ (passe si le ballon est loin).
local function onPlay(event: { [string]: any })
	local data = MatchPlays.BY_ID[event.id]
	if not data then
		warn("[MatchView] séquence inconnue :", event.id)
		return
	end
	local side: Side = if event.side == "away" then "away" else "home"
	local p: ActivePlay = {
		data = data,
		side = side,
		att = {},
		def = {},
		cast = {},
		elapsed = 0,
		stepIndex = 1,
		actionIndex = 1,
		reported = 0,
		hold = 0,
		tracks = {},
		blend = {},
	}
	for _, pair in { { event.att, p.att }, { event.def, p.def } } do
		local ids, actors = pair[1], pair[2]
		if type(ids) == "table" then
			for role, id in ids do
				local a = actorForId(id)
				if a then
					actors[role] = a
					p.cast[a] = true
				end
			end
		end
	end
	local previous = activePlay
	activePlay = p
	local holder = p.att[data.ball]
	local fade = previous ~= nil and data.situation ~= "kickoff"
	PlayTrack.bake(p, fade)
	if fade then
		-- Interaction perdue → nouvelle séquence (créateur, 2026-12-05 : « une transition fondu au noir ») : noir,
		-- fin propre de l'interaction, chacun posé à sa place de départ, ballon au porteur, retour à l'image.
		p.hold = math.huge
		task.spawn(function()
			local f = ensureFade()
			local out = TweenService:Create(f, TweenInfo.new(0.35), { BackgroundTransparency = 0 })
			out:Play()
			out.Completed:Wait()
			if activePlay ~= p then
				f.BackgroundTransparency = 1
				return
			end
			if shotPlansCleanup then
				(shotPlansCleanup :: () -> ())()
			end
			if current then
				endInteraction(current.token)
			end
			stopSlowLoop()
			freezeOthers, timeScale, duelFocus = false, 1, nil
			table.clear(duelists)
			-- Chacun posé au départ de sa trajectoire (calculée à la réception de la séquence).
			for a, track in p.tracks do
				a.locked, a.slideTo, a.recoverUntil, a.beatenChase = false, nil, nil, nil
				a.curSpeed, a.pace = 0, 0
				local spot = PlayTrack.sample(track, 0)
				local look = MatchPitch.attackDirection(a.side)
				a.root.CFrame = CFrame.lookAt(spot, spot + look)
				a.target = spot
				a.anim.setLocomotion(0, false)
			end
			table.clear(p.blend)
			ballTarget, ballReceiver, ballOnArrive = nil, nil, nil
			carrier = holder
			if ball and holder then
				ball.Position = holder.root.Position - Vector3.new(0, holder.height - ball.Size.Y / 2, 0)
			end
			snapCamera = true
			task.wait(0.25)
			TweenService:Create(f, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			p.hold = 0.3
		end)
	elseif holder and holder ~= carrier and not ballReceiver then
		local gap = if ball then flatDistance(ball.Position, holder.root.Position) else 0
		if gap > 6 then
			playPass(carrier, holder)
		else
			carrier = holder
		end
	end
end

local function onPlayResume(event: { [string]: any })
	local p = activePlay
	if p and p.data.id == event.id and type(event.step) == "number" then
		-- Interaction gagnée : la séquence continue sans pause (le terrain bougeait déjà au ralenti pendant la
		-- résolution) ; les duellistes rejoignent leur course en douceur à la fin de leur animation.
		p.stepIndex = math.max(p.stepIndex, event.step + 1)
	end
end

local function dispatch(event: { [string]: any })
	notify(event)
	if type(event) ~= "table" then
		return
	end
	if event.type == "start" then
		onStart(event)
	elseif not folder then
		return
	elseif event.type == "kickoff" then
		onKickoff()
	elseif event.type == "play" then
		onPlay(event)
	elseif event.type == "play_resume" then
		onPlayResume(event)
	elseif event.type == "play_swap" then
		-- Passe réussie dans un duel : le relais prend le rôle du porteur pour la suite de la séquence.
		local p = activePlay
		if p and p.data.id == event.id and type(event.a) == "string" and type(event.b) == "string" then
			local first, second = p.att[event.a], p.att[event.b]
			p.att[event.a], p.att[event.b] = second, first
			if first and second then
				-- Chacun reprend la course de l'autre, raccordée en douceur.
				p.tracks[first], p.tracks[second] = p.tracks[second], p.tracks[first]
				PlayTrack.rejoin(p, { first, second })
			end
		end
	elseif event.type == "phase" then
		onPhase(event)
	elseif event.type == "duel" then
		if event.attack ~= nil then
			onV2Duel(event)
		else
			onDuel(event)
		end
	elseif event.type == "shot" then
		onV2Shot(event)
	elseif event.type == "pass" then
		onV2Pass(event)
	elseif event.type == "interception" then
		onV2Interception(event)
	elseif event.type == "breakthrough" then
		onV2Breakthrough(event)
	elseif event.type == "tick" then
		local a = actorForId(event.carrier)
		if a and type(event.x) == "number" and type(event.y) == "number" then
			carrierAim = MatchPitch.slotToWorld(event.x, event.y, a.side)
		end
		if a and ballReceiver then
			-- Passe encore en vol : on la redirige au besoin, sans coller le ballon au pied d'un coup.
			ballReceiver = a
		elseif a and a ~= carrier then
			local gap = if ball then flatDistance(ball.Position, a.root.Position) else 0
			if gap > 6 then
				sendBall(a.root.Position, 3, a)
			else
				carrier = a
			end
		end
	elseif event.type == "halftime" then
		onHalftime(event)
	elseif event.type == "halftime_end" then
		-- Le panneau du coach est géré par MatchScreen ; la reprise passe par l'événement « formation ».
		return
	elseif event.type == "formation" then
		onFormation(event)
	elseif event.type == "goal" then
		onGoal(event)
	elseif event.type == "end" then
		task.delay(1.5, clear)
	end
end

-- Outils de test (Studio) : injecter un événement / une décision comme le ferait le serveur.
MatchView.inject = dispatch
-- Abonnement aux événements du match (mini-carte et journal spectateur). Les décisions arrivent avec type = "decision".
function MatchView.onEvent(listener: (event: { [string]: any }) -> ())
	table.insert(eventListeners, listener)
end

-- Nom affichable d'un joueur à partir d'un identifiant d'événement.
function MatchView.actorName(id: unknown): string?
	local a = actorForId(id)
	return if a then a.name or a.id else nil
end

local function decide(payload: { [string]: any })
	notify({
		type = "decision",
		kind = payload.kind,
		attacker = payload.attacker and payload.attacker.id,
		defender = payload.defender and payload.defender.id,
	})
	onDecision(payload)
end

function MatchView.injectDecision(payload: { [string]: any })
	decide(payload)
end

-- État courant pour la console de debug (MatchDebug) : lecture seule.
function MatchView.debugState(): { [string]: any }
	return {
		folder = folder,
		teams = teams,
		ball = ball,
		carrier = carrier,
		ballTarget = ballTarget,
		freezeOthers = freezeOthers,
		sequenceActive = sequenceActive,
		shotPlansActive = shotPlansActive,
		interaction = current ~= nil,
		pitchCenter = pitchCenter,
		timeScale = timeScale,
	}
end

function MatchView.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local matchEvent = remotes:WaitForChild("MatchEvent") :: RemoteEvent
	matchEvent.OnClientEvent:Connect(dispatch)

	-- Décision v2 : place les acteurs face à face et lance l'approche au ralenti.
	local matchDecision = remotes:WaitForChild("MatchDecision") :: RemoteEvent
	matchDecision.OnClientEvent:Connect(function(payload: unknown)
		if type(payload) == "table" then
			decide(payload :: { [string]: any })
		end
	end)

	-- Touche C : PRODUCTION → TACTIQUE → LIBRE, mémorisée dans le profil.
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.C then
			local index = table.find(CAMERA_MODES, cameraMode) or 1
			setCameraMode(CAMERA_MODES[index % #CAMERA_MODES + 1])
		end
	end)

	-- Sélecteur visible (retour du créateur : « il n'y a pas les options de caméra ») : 3 boutons en bas à droite,
	-- affichés seulement pendant le match 3D.
	local camGui = Instance.new("ScreenGui")
	camGui.Name = "MatchCameraGui"
	camGui.ResetOnSpawn = false
	camGui.DisplayOrder = 40
	camGui.Enabled = player:GetAttribute("Match3DActive") == true
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.AnchorPoint = Vector2.new(1, 1)
	bar.Position = UDim2.new(1, -16, 1, -16)
	-- UI-022 lot A : fonds `cam_button_normal / survol / actif` (84 × 86, Desktop) + icône 44 px centrée (−3 px en y),
	-- touche « C » sous le bouton actif ; mis à l'échelle hauteur / 1080.
	bar.Size = UDim2.fromOffset(3 * 84 + 2 * 12, 86 + 20)
	bar.BackgroundTransparency = 1
	bar.Parent = camGui
	local barScale = Instance.new("UIScale")
	barScale.Parent = bar
	local function refreshBarScale()
		local camera = workspace.CurrentCamera
		barScale.Scale = math.clamp((if camera then camera.ViewportSize.Y else 1080) / 1080, 0.6, 1.5)
	end
	refreshBarScale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshBarScale)
	end
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = bar
	local CAM_ICON = { production = "cam_production", tactical = "cam_tactique", free = "cam_libre" }
	for order, mode in CAMERA_MODES do
		local button = Instance.new("ImageButton")
		button.Name = mode
		button.LayoutOrder = order
		button.Size = UDim2.fromOffset(84, 86)
		button.BackgroundTransparency = 1
		button.Image = Lib.UIImages.get(
			if mode == cameraMode then "match_cam_button_actif" else "match_cam_button_normal"
		) or ""
		button.AutoButtonColor = false
		local icon = Instance.new("ImageLabel")
		icon.BackgroundTransparency = 1
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.new(0.5, 0, 0.5, -3)
		icon.Size = UDim2.fromOffset(44, 44)
		icon.Image = Lib.UIImages.get(CAM_ICON[mode]) or ""
		icon.Parent = button
		button.MouseEnter:Connect(function()
			if mode ~= cameraMode then
				button.Image = Lib.UIImages.get("match_cam_button_survol") or button.Image
			end
		end)
		button.MouseLeave:Connect(function()
			if mode ~= cameraMode then
				button.Image = Lib.UIImages.get("match_cam_button_normal") or button.Image
			end
		end)
		button.Activated:Connect(function()
			setCameraMode(mode)
		end)
		button.Parent = bar
	end
	camGui.Parent = player:WaitForChild("PlayerGui")
	cameraButtons = bar
	-- Boutons de caméra masqués pendant une interaction (duel, ralenti) : demande du créateur, 2026-12-05.
	RunService.Heartbeat:Connect(function()
		local inInteraction = current ~= nil or freezeOthers or timeScale < 0.99
		camGui.Enabled = player:GetAttribute("Match3DActive") == true and not inInteraction
	end)

	-- Vue libre : clic droit + glisser (orbite), molette (zoom).
	UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if gameProcessed or cameraMode ~= "free" or not folder then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			freeDistance =
				math.clamp(freeDistance - input.Position.Z * 4, FREE_MIN_DISTANCE, FREE_MAX_DISTANCE)
		elseif
			input.UserInputType == Enum.UserInputType.MouseMovement
			and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
		then
			freeYaw -= input.Delta.X * 0.6
			freePitch = math.clamp(freePitch - input.Delta.Y * 0.4, 4, 80)
		end
	end)
end

return MatchView
