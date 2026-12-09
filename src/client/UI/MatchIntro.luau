--!strict
-- Calques de l'entrée de match (CR-DESIGN-ENTREE-COMPLET, vidéo Entree_Match_Complete.mp4), posés PAR-DESSUS la caméra
-- d'intro du stade et l'entrée des joueurs existantes (rien n'est remplacé ni rallongé) :
--   • VS (0 → 4 s) : panneaux d'équipe, coachs en ViewportFrame, écussons 3D, VS, noms, niveaux, plaque du lieu ;
--   • COMPOSITION (lecture seule) : mon équipe puis l'adversaire, plein écran, joueurs en jetons, remplaçants à droite ;
--   • COUP D'ENVOI (après l'écran PRÊT, qui reste MatchReadyUI).
-- Repère 1920 × 1080 (échelle = hauteur / 1080). Les animations sont des fonctions du temps (mêmes courbes que les
-- scripts de Design ui/vs_intro_anim.py et ui/compo_v3.py), pas des tweens.
--
--   MatchIntro.begin(event)   -- événement « start » du match (home, away, intro) : planifie VS puis compositions
--   MatchIntro.stop()         -- coupe tous les calques (fin de l'entrée, fin du match)
--   MatchIntro.kickoff()      -- flash + « COUP D'ENVOI ! »

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local UIImages = require(Config:WaitForChild("UIImages"))
local Crests = require(Config:WaitForChild("Crests"))
local MatchEntrance = require(Config:WaitForChild("MatchEntrance"))
local Theme = require(script.Parent.Theme)
local MatchRig = require(script.Parent.Parent:WaitForChild("Match"):WaitForChild("MatchRig"))

local font = Theme.Font
local palette = Theme.Intro

local MatchIntro = {}

-- Chronologie (secondes depuis le début de l'entrée des joueurs ; vidéo : images 168 / 282 à 30 i/s).
local VS_DURATION = 4
local COMPO_HOME_AT, COMPO_HOME_FOR = 5.6, 3.6
local COMPO_AWAY_AT, COMPO_AWAY_FOR = 9.4, 3.5
local COMPO_FADE_OUT = 0.33

local ELEMENT_ICON = {
	Power = "elem_feu",
	Technique = "elem_foret",
	Speed = "elem_vent",
	Mind = "elem_montagne",
} :: { [string]: string }

local ACCENTS: { [string]: string } = {
	["é"] = "É",
	["è"] = "È",
	["ê"] = "Ê",
	["à"] = "À",
	["â"] = "Â",
	["ç"] = "Ç",
	["ô"] = "Ô",
	["û"] = "Û",
	["î"] = "Î",
	["ï"] = "Ï",
}
local function upper(value: string): string
	local out = {}
	for _, code in utf8.codes(value) do
		local ch = utf8.char(code)
		table.insert(out, ACCENTS[ch] or string.upper(ch))
	end
	return table.concat(out)
end

-- ─── Courbes ─────────────────────────────────────────────────────────────────
local function ease(t: number): number
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end
local function back(t: number, s: number?): number
	local overshoot = s or 1.70158
	t = math.clamp(t, 0, 1) - 1
	return 1 + t * t * ((overshoot + 1) * t + overshoot)
end
local function seg(t: number, a: number, b: number): number
	return (t - a) / (b - a)
end

-- ─── Données ─────────────────────────────────────────────────────────────────
type PlayerInfo = { name: string, role: string, style: string, x: number, y: number, id: string? }
type TeamInfo = {
	name: string,
	level: number,
	crest: string, -- rbxassetid de l'écusson 3D
	coach: string,
	players: { PlayerInfo },
	bench: { PlayerInfo },
}
type Info = {
	venue: string?,
	format: string?,
	home: TeamInfo,
	away: TeamInfo,
}

-- Écusson de repli d'une équipe sans écusson livré : stable, tiré du nom (comme MatchPlates).
local function fallbackCrest(name: string): string
	local list = Crests.LIST
	local hash = 0
	for i = 1, #name do
		hash = (hash * 31 + string.byte(name, i)) % 9973
	end
	local pick = list[hash % #list + 1]
	return if pick then pick.image else ""
end

local function playersOf(team: any): { PlayerInfo }
	local out: { PlayerInfo } = {}
	if type(team) == "table" and type(team.players) == "table" then
		for _, p in team.players do
			table.insert(out, {
				name = tostring(p.name or "?"),
				role = tostring(p.role or "MF"),
				style = tostring(p.style or "Power"),
				x = if type(p.x) == "number" then p.x else 50,
				y = if type(p.y) == "number" then p.y else 50,
				id = if type(p.id) == "string"
					then p.id
					elseif type(p.playerId) == "string" then p.playerId
					else nil,
			})
		end
	end
	return out
end

local function infoOf(event: { [string]: any }): Info?
	local intro = event.intro
	if type(intro) ~= "table" or type(event.home) ~= "table" or type(event.away) ~= "table" then
		return nil
	end
	local homeName = if type(event.home.name) == "string" then event.home.name else "MON CLUB"
	local awayName = if type(event.away.name) == "string" then event.away.name else "ADVERSAIRE"
	local homeCrest = if type(intro.homeCrestId) == "string" then Crests.get(intro.homeCrestId) else nil
	local awayCrest = if type(intro.awayCrestKey) == "string" then UIImages.get(intro.awayCrestKey) else nil
	local bench: { PlayerInfo } = {}
	if type(intro.bench) == "table" then
		for _, p in intro.bench do
			table.insert(bench, {
				name = tostring(p.name or "?"),
				role = tostring(p.role or "MF"),
				style = tostring(p.style or "Power"),
				x = 50,
				y = 50,
			})
		end
	end
	return {
		venue = if type(intro.venue) == "string" then intro.venue else nil,
		format = if type(event.format) == "string" then event.format else nil,
		home = {
			name = homeName,
			level = if type(intro.homeLevel) == "number" then intro.homeLevel else 1,
			crest = if homeCrest and homeCrest.image ~= "" then homeCrest.image else fallbackCrest(homeName),
			coach = if type(intro.homeCoach) == "string"
				then intro.homeCoach
				else Players.LocalPlayer.DisplayName,
			players = playersOf(event.home),
			bench = bench,
		},
		away = {
			name = awayName,
			level = if type(intro.awayLevel) == "number" then intro.awayLevel else 1,
			crest = awayCrest or fallbackCrest(awayName),
			coach = if type(intro.awayCoach) == "string" then intro.awayCoach else "Coach PNJ",
			players = playersOf(event.away),
			bench = {},
		},
	}
end

-- ─── Fabrique d'éléments ─────────────────────────────────────────────────────
local function newGui(name: string, order: number): (ScreenGui, Frame, () -> ())
	local screen = Instance.new("ScreenGui")
	screen.Name = name
	screen.DisplayOrder = order
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local layout = Instance.new("Frame")
	layout.Name = "Layout"
	layout.BackgroundTransparency = 1
	layout.AnchorPoint = Vector2.new(0.5, 0.5)
	layout.Position = UDim2.fromScale(0.5, 0.5)
	layout.Size = UDim2.fromOffset(1920, 1080)
	layout.Parent = screen
	local scale = Instance.new("UIScale")
	scale.Parent = layout
	local function refresh()
		local camera = Workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
		scale.Scale = math.clamp(math.min(viewport.X / 1920, viewport.Y / 1080), 0.4, 1.5)
	end
	refresh()
	local camera = Workspace.CurrentCamera
	local connection = if camera
		then camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
		else nil
	return screen, layout, function()
		if connection then
			connection:Disconnect()
		end
	end
end

local function center(object: GuiObject, cx: number, cy: number)
	object.AnchorPoint = Vector2.new(0.5, 0.5)
	object.Position = UDim2.fromOffset(cx, cy)
end

local function image(parent: Instance, key: string, w: number, h: number, tint: Color3?): ImageLabel
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.Image = if string.find(key, "rbxassetid", 1, true) then key else (UIImages.get(key) or "")
	label.Size = UDim2.fromOffset(w, h)
	label.ScaleType = Enum.ScaleType.Fit
	if tint then
		label.ImageColor3 = tint
	end
	label.Parent = parent
	return label
end

-- Texte dont (x, y) est le point d'ancrage selon l'alignement (gauche / centre / droite), centré verticalement.
local function text(
	parent: Instance,
	value: string,
	x: number,
	y: number,
	w: number,
	size: number,
	align: Enum.TextXAlignment,
	face: Font,
	color: Color3,
	stroke: number?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = value
	label.FontFace = face
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = align
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Size = UDim2.fromOffset(w, size * 1.4)
	local ax = if align == Enum.TextXAlignment.Left
		then 0
		elseif align == Enum.TextXAlignment.Right then 1
		else 0.5
	label.AnchorPoint = Vector2.new(ax, 0.5)
	label.Position = UDim2.fromOffset(x, y)
	if stroke and stroke > 0 then
		local line = Instance.new("UIStroke")
		line.Color = palette.ink
		line.Thickness = stroke
		line.Parent = label
	end
	label.Parent = parent
	return label
end

local function canvas(parent: Instance, name: string): CanvasGroup
	local group = Instance.new("CanvasGroup")
	group.Name = name
	group.BackgroundTransparency = 1
	group.Size = UDim2.fromOffset(1920, 1080)
	group.Parent = parent
	return group
end

local function box(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	color: Color3,
	alpha: number
): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1 - alpha
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.Parent = parent
	return f
end

-- Contour blanc (cadre vide) : lignes du terrain.
local function outline(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	alpha: number,
	round: boolean?
): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 4
	stroke.Transparency = 1 - alpha
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = f
	if round then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
	end
	f.Parent = parent
	return f
end

-- ─── Gestion des calques actifs ──────────────────────────────────────────────
local generation = 0
local active: { { gui: ScreenGui, cleanup: () -> (), connection: RBXScriptConnection? } } = {}

local function closeLayer(entry: { gui: ScreenGui, cleanup: () -> (), connection: RBXScriptConnection? })
	if entry.connection then
		entry.connection:Disconnect()
		entry.connection = nil
	end
	entry.cleanup()
	entry.gui:Destroy()
	local index = table.find(active, entry)
	if index then
		table.remove(active, index)
	end
end

-- Joue `step(t)` chaque image jusqu'à `duration` s, puis détruit le calque.
local function run(gui: ScreenGui, cleanup: () -> (), duration: number, step: (number) -> ())
	local entry = { gui = gui, cleanup = cleanup, connection = nil :: RBXScriptConnection? }
	table.insert(active, entry)
	local started = os.clock()
	step(0)
	entry.connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		if t >= duration then
			closeLayer(entry)
			return
		end
		step(t)
	end)
end

function MatchIntro.stop()
	generation += 1
	for _, entry in table.clone(active) do
		closeLayer(entry)
	end
end

-- ─── Coachs : vrais avatars en ViewportFrame ─────────────────────────────────
local function coachViewport(parent: Instance, yawDeg: number, build: () -> Model?): ViewportFrame
	local vp = Instance.new("ViewportFrame")
	vp.BackgroundTransparency = 1
	vp.Size = UDim2.fromOffset(560, 800)
	vp.Ambient = Color3.fromRGB(190, 190, 200)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.4, -0.6, -0.7)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 28
	camera.Parent = vp
	vp.CurrentCamera = camera
	vp.Parent = parent
	task.spawn(function()
		local model = build()
		if not model or vp.Parent == nil then
			return
		end
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		model:PivotTo(CFrame.Angles(0, math.rad(yawDeg), 0))
		model.Parent = vp
		local boxCf, size = model:GetBoundingBox()
		local distance = (size.Y * 0.62) / math.tan(math.rad(14))
		camera.CFrame = CFrame.lookAt(boxCf.Position + Vector3.new(0, 0, distance), boxCf.Position)
		-- Attente du coach (animation du bureau des coachs).
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
		local entry = MatchEntrance.ANIMS.Coach_ArmsCrossed
		if humanoid and not animator then
			animator = Instance.new("Animator")
			animator.Parent = humanoid
		end
		if animator and entry then
			pcall(function()
				local anim = Instance.new("Animation")
				anim.AnimationId = entry.id
				local track = (animator :: Animator):LoadAnimation(anim)
				track.Looped = true
				track:Play()
			end)
		end
	end)
	return vp
end

-- L'avatar est chargé à l'avance (premier appel réseau lent) : le VS dure 4 s, il ne peut pas l'attendre.
local avatarCache: Model? = nil
local avatarFetching = false
local function prefetchAvatar()
	if avatarCache or avatarFetching then
		return
	end
	avatarFetching = true
	task.spawn(function()
		local ok, model = pcall(function()
			local description = Players:GetHumanoidDescriptionFromUserId(Players.LocalPlayer.UserId)
			return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
		end)
		if ok and typeof(model) == "Instance" and model:IsA("Model") then
			-- Les articulations ne s'assemblent qu'une fois le modèle dans le Workspace (sinon membres éparpillés) :
			-- il y passe une image, très bas et ancré, puis est retiré.
			model:PivotTo(CFrame.new(0, -5000, 0))
			model.Parent = Workspace
			task.wait()
			task.wait()
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
			end
			model:PivotTo(CFrame.new(0, -5000, 0))
			task.wait()
			model.Parent = nil
			avatarCache = model
		end
		avatarFetching = false
	end)
end
prefetchAvatar()

local function playerAvatar(): Model?
	prefetchAvatar()
	local waited = 0
	while not avatarCache and waited < 3 do
		task.wait(0.1)
		waited += 0.1
	end
	local cached = avatarCache
	return if cached then cached:Clone() else nil
end

-- Coach PNJ : mannequin du match aux couleurs de l'équipe adverse (il n'a pas d'avatar Roblox).
local function npcCoach(): Model?
	local ok, model =
		pcall(MatchRig.build, { shirt = palette.themDark, shorts = palette.night }, "CoachPNJ", "R15")
	if ok then
		return model
	end
	return nil
end

-- ─── Calque VS (0 → 4 s) ─────────────────────────────────────────────────────
local function playVS(info: Info)
	local gui, layout, cleanup = newGui("MatchIntroVS", 26)
	local accent = Theme.VenueAccent[info.venue or ""] or palette.gold

	local function panel(key: string, tint: Color3, side: number): ImageLabel
		local p = image(layout, key, 960, 1080, tint)
		p.ScaleType = Enum.ScaleType.Stretch
		p.ZIndex = 1
		p.Position = UDim2.fromOffset(side * 960, 0)
		return p
	end
	local sideL = panel("match_vs_side_left", palette.us, 0)
	local edgeL = panel("match_vs_edge_left", accent, 0)
	local sideR = panel("match_vs_side_right", palette.them, 1)
	local edgeR = panel("match_vs_edge_right", accent, 1)
	edgeL.ZIndex, edgeR.ZIndex = 2, 2
	-- Écrans plus larges que 16:9 : les panneaux se prolongent de part et d'autre du repère 1920 × 1080.
	local extL = box(layout, -2400, 0, 2400, 1080, palette.us, 0.55)
	local extR = box(layout, 1920, 0, 2400, 1080, palette.them, 0.55)

	local content = canvas(layout, "Content")
	content.ZIndex = 3

	local coachL = coachViewport(content, -35, playerAvatar)
	local coachR = coachViewport(content, 35, npcCoach)
	local crestL = image(content, info.home.crest, 300, 300)
	local crestR = image(content, info.away.crest, 300, 300)
	local mark = image(content, "match_vs_mark", 312, 192)
	local plateL = image(content, "match_vs_name_plate", 632, 78, palette.usDark)
	local plateR = image(content, "match_vs_name_plate", 632, 78, palette.themDark)
	local nameL = text(
		content,
		upper(info.home.name),
		910,
		634,
		540,
		36,
		Enum.TextXAlignment.Right,
		font.title,
		Color3.new(1, 1, 1),
		2
	)
	local nameR = text(
		content,
		upper(info.away.name),
		1020,
		634,
		540,
		36,
		Enum.TextXAlignment.Left,
		font.title,
		Color3.new(1, 1, 1),
		2
	)
	local coachNameL = text(
		content,
		info.home.coach,
		910,
		690,
		480,
		22,
		Enum.TextXAlignment.Right,
		font.body,
		palette.muted,
		2
	)
	local coachNameR = text(
		content,
		info.away.coach,
		1020,
		690,
		480,
		22,
		Enum.TextXAlignment.Left,
		font.body,
		palette.muted,
		2
	)
	local venuePlate = image(content, "match_vs_venue_plate", 652, 72, accent)
	local venueName = text(
		content,
		Theme.VenueName[info.venue or ""] or "STADE",
		960,
		68,
		572,
		24,
		Enum.TextXAlignment.Center,
		font.title,
		palette.night
	)
	local modeLabel = text(
		content,
		if info.format == "quick" then "4 CONTRE 4" else "11 CONTRE 11",
		960,
		122,
		800,
		18,
		Enum.TextXAlignment.Center,
		font.body,
		Color3.new(1, 1, 1),
		2
	)
	local levelPlates: { ImageLabel } = {}
	local levelCaptions: { TextLabel } = {}
	local levelValues: { TextLabel } = {}
	for i = 1, 2 do
		levelPlates[i] = image(content, "match_vs_level_plate", 312, 132)
		levelCaptions[i] = text(
			content,
			"NIVEAU D'ÉQUIPE",
			0,
			0,
			280,
			16,
			Enum.TextXAlignment.Center,
			font.ui,
			palette.muted,
			1
		)
		levelValues[i] =
			text(content, "1", 0, 0, 280, 66, Enum.TextXAlignment.Center, font.impact, palette.gold, 3)
	end
	local flash = Instance.new("Frame")
	flash.BorderSizePixel = 0
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.Size = UDim2.fromScale(1, 1)
	flash.ZIndex = 4
	flash.Parent = layout

	run(gui, cleanup, VS_DURATION, function(t)
		local out = ease(seg(t, 3.55, 3.95))
		local p = ease(seg(t, 0, 0.30))
		local dxl = -960 * (1 - p) - 960 * out
		local dxr = 960 * (1 - p) + 960 * out
		sideL.Position, edgeL.Position = UDim2.fromOffset(dxl, 0), UDim2.fromOffset(dxl, 0)
		sideR.Position, edgeR.Position = UDim2.fromOffset(960 + dxr, 0), UDim2.fromOffset(960 + dxr, 0)
		content.GroupTransparency = out
		extL.Position = UDim2.fromOffset(-2400 + dxl, 0)
		extR.Position = UDim2.fromOffset(1920 + dxr, 0)
		local shake = 0
		if t >= 0.65 and t < 0.95 then
			shake = 14 * (1 - seg(t, 0.65, 0.95)) * math.sin(t * 90)
		end
		-- Coachs.
		local c = back(seg(t, 0.20, 0.55))
		center(coachL, 240 - 520 * (1 - c) + dxl + shake, 700)
		center(coachR, 1680 + 520 * (1 - c) + dxr + shake, 700)
		-- Écussons.
		local bob = if t > 1 then 4 * math.sin(2 * math.pi * t / 1.6) else 0
		for i, crest in { crestL, crestR } do
			local start = if i == 1 then 0.40 else 0.48
			local k = back(seg(t, start, start + 0.30), 2.6)
			crest.Visible = k > 0.01
			crest.Size = UDim2.fromOffset(300 * k, 300 * k)
			crest.Rotation = (1 - math.min(1, k)) * (if i == 1 then -12 else 12)
			center(crest, (if i == 1 then 610 + dxl else 1310 + dxr) + shake, 390 + bob)
		end
		-- VS : arrive en grand et claque.
		mark.Visible = t >= 0.65
		if t >= 0.65 then
			local s = seg(t, 0.65, 0.83)
			local k = if s < 1 then 3 - 2 * ease(s) else 1 + 0.03 * math.sin(2 * math.pi * (t - 0.83) / 1.2)
			mark.Size = UDim2.fromOffset(312 * k, 192 * k)
			mark.ImageTransparency = 1 - math.min(1, s * 3)
			center(mark, 960 + shake, 396)
		end
		-- Noms d'équipe.
		local n = ease(seg(t, 0.85, 1.10))
		local show = n > 0.01
		for _, o in { plateL, plateR, nameL, nameR, coachNameL, coachNameR } do
			o.Visible = show
		end
		if show then
			local off = (1 - n) * 700
			center(plateL, 646 - off + dxl, 629)
			center(plateR, 1286 + off + dxr, 629)
			nameL.Position = UDim2.fromOffset(910 - off + dxl, 634)
			nameR.Position = UDim2.fromOffset(1020 + off + dxr, 634)
			coachNameL.Position = UDim2.fromOffset(910 - off + dxl, 690)
			coachNameR.Position = UDim2.fromOffset(1020 + off + dxr, 690)
		end
		-- Plaque du lieu.
		local v = ease(seg(t, 1.00, 1.25))
		venuePlate.Visible, venueName.Visible, modeLabel.Visible = v > 0.01, v > 0.01, v > 0.01
		if v > 0.01 then
			local dy = -120 * (1 - v)
			center(venuePlate, 966, 66 + dy)
			venueName.Position = UDim2.fromOffset(960, 68 + dy)
			modeLabel.Position = UDim2.fromOffset(960, 122 + dy)
			venueName.Size = UDim2.fromOffset(572, 34)
			venueName.AnchorPoint = Vector2.new(0.5, 0.5)
		end
		-- Niveaux d'équipe (compteur de 1 au niveau entre 1,25 et 1,75 s).
		for i = 1, 2 do
			local r = back(seg(t, 1.10 + 0.08 * (i - 1), 1.40 + 0.08 * (i - 1)))
			local plate, caption, value = levelPlates[i], levelCaptions[i], levelValues[i]
			plate.Visible, caption.Visible, value.Visible = r > 0.01, r > 0.01, r > 0.01
			if r > 0.01 then
				local x = if i == 1 then 790 else 1130
				local y = 826 + 160 * (1 - r)
				local target = if i == 1 then info.home.level else info.away.level
				local count = math.max(1, math.floor(target * ease(seg(t, 1.25, 1.75)) + 0.5))
				local pop = if t >= 1.75 then 1 + 0.25 * math.max(0, 1 - seg(t, 1.75, 1.95)) else 1
				center(plate, x + (if i == 1 then dxl else dxr), y)
				caption.Position = UDim2.fromOffset(x + (if i == 1 then dxl else dxr), y - 34)
				value.Position = UDim2.fromOffset(x + (if i == 1 then dxl else dxr), y + 26)
				value.Text = tostring(count)
				value.TextSize = math.floor(66 * pop)
			end
		end
		-- Flash blanc à l'impact du VS.
		if t >= 0.65 and t < 0.90 then
			flash.BackgroundTransparency = 1 - (150 / 255) * (1 - seg(t, 0.65, 0.90))
		else
			flash.BackgroundTransparency = 1
		end
	end)
end

-- ─── Calque COMPOSITION v3 ───────────────────────────────────────────────────
local PITCH_X, PITCH_Y, PITCH_W, PITCH_H = 600, 40, 640, 1000
local HEADER_X = 270
local BENCH_X = 1660

-- Lignes de la formation : gardien, puis une ligne par rang de hauteur (y proche = même ligne).
local function formationLines(players: { PlayerInfo }): { { PlayerInfo } }
	local keeper: PlayerInfo? = nil
	local others: { PlayerInfo } = {}
	for _, p in players do
		if not keeper and p.role == "GK" then
			keeper = p
		else
			table.insert(others, p)
		end
	end
	if not keeper then
		keeper = table.remove(others, 1)
	end
	table.sort(others, function(a, b)
		if a.y ~= b.y then
			return a.y < b.y
		end
		return a.x < b.x
	end)
	local lines: { { PlayerInfo } } = { { keeper :: PlayerInfo } }
	local lastY = -100
	for _, p in others do
		if p.y - lastY > 6 then
			table.insert(lines, {})
		end
		lastY = p.y
		table.insert(lines[#lines], p)
	end
	for _, line in lines do
		table.sort(line, function(a, b)
			return a.x < b.x
		end)
	end
	return lines
end

-- Hauteurs depuis le bas du terrain (maquette : 4 lignes et 5 lignes ; autre nombre : réparties de 100 à 830).
local function rowHeights(count: number): { number }
	if count == 4 then
		return { 100, 290, 560, 830 }
	elseif count == 5 then
		return { 100, 260, 470, 680, 870 }
	end
	local out = {}
	for i = 1, count do
		out[i] = if count == 1 then 100 else 100 + (i - 1) * (730 / (count - 1))
	end
	return out
end

type Token = { frame: Frame, scale: UIScale, at: number }

-- Joueur sans carte : portrait rond cerclé de la couleur du poste, élément en haut à droite, nom dessous.
local function makeToken(
	parent: Instance,
	cx: number,
	cy: number,
	p: PlayerInfo,
	r: number,
	at: number
): Token
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromOffset(cx, cy)
	root.Size = UDim2.fromOffset(2 * r, 2 * r)
	root.Visible = false
	local function disc(name: string, x: number, y: number, d: number, color: Color3, alpha: number?): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color
		f.BackgroundTransparency = 1 - (alpha or 1)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromOffset(x, y)
		f.Size = UDim2.fromOffset(d, d)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
		f.Parent = root
		return f
	end
	disc("Shadow", r, r + 8, 2 * r + 6, Color3.new(0, 0, 0), 0.43)
	disc("Ring", r, r, 2 * r, palette[p.role] or palette.MF)
	disc("Inner", r, r, 2 * r * 0.84, palette.token)
	-- Portrait (Design : PNG 256², `portrait_<id PlayerCatalog>`), recadré en rond ; portrait générique tant que
	-- le personnage n'a pas le sien.
	local portraitKey = if p.id then UIImages.get("portrait_" .. p.id) else nil
	local portrait = Instance.new("ImageLabel")
	portrait.Name = "Portrait"
	portrait.BackgroundTransparency = 1
	portrait.Image = portraitKey or UIImages.get("portrait_placeholder") or ""
	portrait.AnchorPoint = Vector2.new(0.5, 0.5)
	portrait.Position = UDim2.fromOffset(r, r)
	portrait.Size = UDim2.fromOffset(2 * r * 0.84, 2 * r * 0.84)
	portrait.ScaleType = Enum.ScaleType.Crop
	portrait.ZIndex = 1
	local portraitCorner = Instance.new("UICorner")
	portraitCorner.CornerRadius = UDim.new(0.5, 0)
	portraitCorner.Parent = portrait
	portrait.Parent = root
	local icon = image(root, ELEMENT_ICON[p.style] or "elem_feu", r * 0.8, r * 0.8)
	icon.Position = UDim2.fromOffset(r * 1.42, -r * 0.08)
	icon.ZIndex = 3
	local name = text(
		root,
		upper(p.name),
		r,
		r * 2.55,
		r * 3.6,
		math.floor(r * 0.5),
		Enum.TextXAlignment.Center,
		font.uiBold,
		Color3.new(1, 1, 1),
		3
	)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local scale = Instance.new("UIScale")
	scale.Scale = 0.001
	scale.Parent = root
	root.Parent = parent
	return { frame = root, scale = scale, at = at }
end

-- quickSide : -1 (gauche) ou 1 (droite) = format 4v4, composition réduite à côté de l'autre, sans écusson ni banc.
local function playCompo(team: TeamInfo, isHome: boolean, duration: number, quickSide: number?)
	local gui, layout, cleanup =
		newGui("MatchIntroCompo" .. (if quickSide then tostring(quickSide) else ""), 25)
	local root = canvas(layout, "Root")
	if quickSide then
		root.AnchorPoint = Vector2.new(640 / 1920, 0.5)
		root.Position = UDim2.fromOffset(960 + quickSide * 480, 540)
		local shrink = Instance.new("UIScale")
		shrink.Scale = 0.78
		shrink.Parent = root
	end
	local bg = canvas(root, "Background")
	local teamColor = if isHome then palette.us else palette.them

	-- Voile (lisibilité, aucun fond de carte) et terrain vertical transparent (mon but en bas).
	local veil = Instance.new("Frame")
	veil.BorderSizePixel = 0
	veil.BackgroundColor3 = palette.veil
	veil.BackgroundTransparency = 1 - 95 / 255
	veil.Size = UDim2.fromScale(1, 1)
	veil.Parent = bg
	for i = 0, 9 do
		box(
			bg,
			PITCH_X,
			PITCH_Y + i * PITCH_H / 10,
			PITCH_W,
			PITCH_H / 10,
			if i % 2 == 1 then palette.grassDark else palette.grassLight,
			95 / 255
		)
	end
	local line = 200 / 255
	outline(bg, PITCH_X, PITCH_Y, PITCH_W, PITCH_H, line)
	box(bg, PITCH_X, PITCH_Y + PITCH_H / 2 - 2, PITCH_W, 4, Color3.new(1, 1, 1), line)
	outline(bg, PITCH_X + PITCH_W / 2 - 90, PITCH_Y + PITCH_H / 2 - 90, 180, 180, line, true)
	for _, bottom in { true, false } do
		local bigY = if bottom then PITCH_Y + PITCH_H - 165 else PITCH_Y
		local smallY = if bottom then PITCH_Y + PITCH_H - 60 else PITCH_Y
		outline(bg, PITCH_X + PITCH_W * 0.2, bigY, PITCH_W * 0.6, 165, line)
		outline(bg, PITCH_X + PITCH_W * 0.36, smallY, PITCH_W * 0.28, 60, line)
	end

	-- Joueurs un par un : gardien, défense, milieu, attaque, puis remplaçants.
	local tokens: { Token } = {}
	local lines = formationLines(team.players)
	local rows = rowHeights(#lines)
	local index = 0
	for li, row in lines do
		for j, p in row do
			local x = PITCH_X + PITCH_W * j / (#row + 1)
			local y = PITCH_Y + PITCH_H - rows[li]
			table.insert(tokens, makeToken(root, x, y, p, 46, 0.35 + index * 0.07))
			index += 1
		end
	end
	local benchStart = 0.35 + index * 0.07
	local benchTitle = text(
		root,
		"REMPLAÇANTS",
		BENCH_X,
		80,
		400,
		30,
		Enum.TextXAlignment.Center,
		font.uiBold,
		Color3.new(1, 1, 1),
		3
	)
	benchTitle.Visible = false
	for j, p in (if quickSide then {} else team.bench) do
		table.insert(
			tokens,
			makeToken(root, BENCH_X, 205 + (j - 1) * 178, p, 40, benchStart + (j - 1) * 0.07)
		)
	end
	local hasBench = not quickSide and #team.bench > 0

	-- En-tête : emblème, nom d'équipe, niveau (rien d'autre).
	local crest = image(root, team.crest, 360, 360)
	crest.Visible = false
	local header = canvas(root, "Header")
	header.GroupTransparency = 1
	box(header, HEADER_X - 230, 612, 460, 6, teamColor, 1)
	text(
		header,
		upper(team.name),
		HEADER_X,
		670,
		760,
		48,
		Enum.TextXAlignment.Center,
		font.uiBold,
		Color3.new(1, 1, 1),
		4
	)
	text(
		header,
		"NIV.",
		HEADER_X - 8,
		780,
		200,
		30,
		Enum.TextXAlignment.Right,
		font.uiBold,
		Color3.new(1, 1, 1),
		3
	)
	text(
		header,
		tostring(team.level),
		HEADER_X + 2,
		780,
		300,
		110,
		Enum.TextXAlignment.Left,
		font.impact,
		palette.gold,
		5
	)

	run(gui, cleanup, duration, function(t)
		bg.GroupTransparency = 1 - ease(t / 0.35)
		-- Sortie : fondu sur les 10 dernières images (0,33 s).
		root.GroupTransparency = 1 - math.clamp((duration - t) / COMPO_FADE_OUT, 0, 1)
		local kc = back((t - 0.1) / 0.35)
		crest.Visible = kc > 0.02 and not quickSide
		crest.Size = UDim2.fromOffset(360 * kc, 360 * kc)
		center(crest, HEADER_X, 400)
		local an = ease((t - 0.3) / 0.3)
		header.GroupTransparency = 1 - an
		header.Position = UDim2.fromOffset(-60 * (1 - an), 0)
		for _, token in tokens do
			local k = back((t - token.at) / 0.3)
			token.frame.Visible = k > 0.02
			token.scale.Scale = math.max(k, 0.001)
		end
		benchTitle.Visible = hasBench and t >= benchStart
	end)
end

-- ─── Format 4v4 : bandeau VS bref (niveaux seulement) ────────────────────────────────────────────────
local QUICK_VS_DURATION = 1.1
local QUICK_COMPO_AT, QUICK_COMPO_FOR = 1.0, 2.5

local function playQuickVS(info: Info)
	local gui, layout, cleanup = newGui("MatchIntroVSQuick", 26)
	local band = canvas(layout, "Band")
	band.ZIndex = 3
	local halves: { Frame } = {}
	local teams = { info.home, info.away }
	for i = 1, 2 do
		local side = if i == 1 then -1 else 1
		local half = box(
			band,
			if i == 1 then 0 else 960,
			400,
			960,
			280,
			if i == 1 then palette.us else palette.them,
			0.82
		)
		halves[i] = half
		local x = 960 + side * 330
		text(
			band,
			upper(teams[i].name),
			x,
			470,
			560,
			40,
			Enum.TextXAlignment.Center,
			font.title,
			Color3.new(1, 1, 1),
			2
		)
		text(band, "NIVEAU D'ÉQUIPE", x, 535, 400, 20, Enum.TextXAlignment.Center, font.ui, palette.muted, 1)
		text(
			band,
			tostring(teams[i].level),
			x,
			605,
			400,
			80,
			Enum.TextXAlignment.Center,
			font.impact,
			palette.gold,
			3
		)
	end
	local mark = image(band, "match_vs_mark", 234, 144)
	center(mark, 960, 540)
	run(gui, cleanup, QUICK_VS_DURATION, function(t)
		local inK = ease(seg(t, 0, 0.18))
		local outK = ease(seg(t, QUICK_VS_DURATION - 0.2, QUICK_VS_DURATION))
		band.GroupTransparency = 1 - inK + outK
		band.Position = UDim2.fromOffset(0, 40 * (1 - inK))
		local k = if t < 0.3 then 1.6 - 0.6 * ease(seg(t, 0.05, 0.3)) else 1
		mark.Size = UDim2.fromOffset(234 * k, 144 * k)
	end)
end

-- ─── Calque COUP D'ENVOI ─────────────────────────────────────────────────────
function MatchIntro.kickoff()
	local gui, layout, cleanup = newGui("MatchIntroKickoff", 28)
	local flash = Instance.new("Frame")
	flash.BorderSizePixel = 0
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.Size = UDim2.fromScale(1, 1)
	flash.Parent = gui
	local label = text(
		layout,
		"COUP D'ENVOI !",
		960,
		540,
		1500,
		130,
		Enum.TextXAlignment.Center,
		font.impact,
		palette.gold,
		8
	)
	label.TextTruncate = Enum.TextTruncate.None
	local scale = Instance.new("UIScale")
	scale.Parent = label
	local duration = 1.05
	run(gui, cleanup, duration, function(t)
		flash.BackgroundTransparency = 1 - (170 / 255) * (1 - math.clamp(t / 0.2, 0, 1))
		scale.Scale = 2.2 - 1.2 * back(t / 0.33)
		local fade = math.clamp((t - 0.47) / 0.45, 0, 1)
		label.TextTransparency = fade
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = fade
		end
	end)
end

-- ─── Entrée publique ─────────────────────────────────────────────────────────
-- À appeler quand l'entrée des joueurs démarre : le VS part tout de suite, les compositions suivent.
function MatchIntro.begin(event: { [string]: any })
	MatchIntro.stop()
	local info = infoOf(event)
	if not info then
		return
	end
	local mine = generation
	if info.format == "quick" then
		-- 4v4 : niveaux face à face (~1 s) puis les deux compositions côte à côte ; ~3,5 s en tout.
		playQuickVS(info)
		task.delay(QUICK_COMPO_AT, function()
			if generation == mine then
				playCompo(info.home, true, QUICK_COMPO_FOR, -1)
				playCompo(info.away, false, QUICK_COMPO_FOR, 1)
			end
		end)
		return
	end
	playVS(info)
	task.delay(COMPO_HOME_AT, function()
		if generation == mine then
			playCompo(info.home, true, COMPO_HOME_FOR)
		end
	end)
	task.delay(COMPO_AWAY_AT, function()
		if generation == mine then
			playCompo(info.away, false, COMPO_AWAY_FOR)
		end
	end)
end

return MatchIntro
