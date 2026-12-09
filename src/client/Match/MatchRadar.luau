--!strict
-- Mini-carte + journal du match pour le spectateur (créateur, 2026-12-04 : « j'aime bien cette console de match, ça en
-- devient plus clair pour le spectateur, implémente la même pour les vrais matchs » / « une sorte de log général qui
-- informe pendant le match »). Images de Claude Desktop (HUD-RADAR-001, PROMPT_UI_Match_v3.md § 9.5), à 2× :
-- cadre + gazon, lignes, pastilles blanches teintées à la couleur d'équipe, fond de ligne du journal + liseré + icônes.
-- Placement (§ 9.6, demande du créateur 2026-12-05) : carte au CENTRE BAS, gazon foncé semi-transparent
-- (`radar_frame_glass`, transparence dans l'image), entre les plaques porteur / défenseur ; journal en haut à droite.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName")) -- upper() qui gère les accents
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchPitch = require(Shared:WaitForChild("Match"):WaitForChild("MatchPitch"))
local UIImages = require(Shared:WaitForChild("Config"):WaitForChild("UIImages"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local MatchRadar = {}

local IMG = UIImages.IMAGES
local MAP_W, MAP_H = 300, 192
local EDGE = 14 -- marge du journal au coin haut droit
local BOTTOM_GAP = 14 -- 1080 − 874 − 192 : marge de la carte au bas de l'écran
local FEED_LINES = 6
local FEED_W = 360
local FEED_LIFETIME = 9 -- s avant qu'une ligne ne s'efface
local PIN_PLAYER, PIN_CARRIER, PIN_BALL = 16, 22, 12

local HOME_COLOR = Theme.Color.cyan
local AWAY_COLOR = Theme.Color.red

type Line = { root: Frame, canvas: CanvasGroup, kind: string, born: number, life: number, leaving: boolean }

local gui: ScreenGui? = nil
local pinLayer: Frame? = nil
local feedFrame: Frame? = nil
local pins: { [any]: ImageLabel } = {}
local lines: { Line } = {}

local function image(parent: Instance, id: string, size: UDim2, z: number): ImageLabel
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency = 1
	i.Image = id
	i.Size = size
	i.ZIndex = z
	i.Parent = parent
	return i
end

local function build()
	local player = Players.LocalPlayer
	local screen = Instance.new("ScreenGui")
	screen.Name = "MatchRadar"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 6
	screen.Enabled = false
	screen.Parent = player:WaitForChild("PlayerGui")

	-- Mini-carte au centre bas, cotes 1920 × 1080 : (810, 874) en 300 × 192, à l'échelle hauteur / 1080 (0,6–1,5).
	local map = Instance.new("Frame")
	map.Name = "Map"
	map.AnchorPoint = Vector2.new(0.5, 1)
	map.Position = UDim2.new(0.5, 0, 1, -BOTTOM_GAP)
	map.Size = UDim2.fromOffset(MAP_W, MAP_H)
	map.BackgroundTransparency = 1
	map.Parent = screen
	local mapScale = Instance.new("UIScale")
	mapScale.Parent = map
	local function refreshScale()
		local camera = workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
		mapScale.Scale = math.min(math.clamp(viewport.Y / 1080, 0.6, 1.5), viewport.X / 1920)
	end
	refreshScale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	-- Image 612 × 396 (2×) : 3 px de bord blanc autour du gazon 300 × 192.
	local glass = image(map, IMG.match_radar_frame_glass, UDim2.fromOffset(MAP_W + 6, MAP_H + 6), 1)
	glass.Position = UDim2.fromOffset(-3, -3)
	image(map, IMG.match_radar_lines, UDim2.fromOffset(MAP_W, MAP_H), 2)
	local layer = Instance.new("Frame")
	layer.Name = "Pins"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.ClipsDescendants = true
	layer.ZIndex = 3
	layer.Parent = map

	-- Journal en haut à droite, aligné à droite, la ligne la plus récente en haut.
	local feed = Instance.new("Frame")
	feed.Name = "Feed"
	feed.AnchorPoint = Vector2.new(1, 0)
	feed.Position = UDim2.new(1, -EDGE, 0, EDGE)
	feed.Size = UDim2.fromOffset(FEED_W, FEED_LINES * 36)
	feed.BackgroundTransparency = 1
	feed.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 4)
	layout.Parent = feed

	gui, pinLayer, feedFrame = screen, layer, feed
end

-- Journal v2 (§ 9.8) : une ligne par type d'événement (fond, case d'icône teintée, minute en pastille, liseré d'équipe).
type Kind = "goal" | "chance" | "save" | "duel" | "intercept" | "pass" | "banner"
local KIND: {
	[string]: {
		line: string,
		h: number,
		tile: Color3?,
		icon: string,
		size: number,
		color: Color3,
		life: number,
	},
} =
	{
		goal = {
			line = "match_feed2_line_goal",
			h = 32,
			tile = Color3.fromHex("FFD23F"),
			icon = "match_feed2_ic_goal",
			size = 16,
			color = Color3.fromHex("0B1430"),
			life = 14,
		},
		chance = {
			line = "match_feed2_line",
			h = 24,
			tile = Color3.fromHex("FF8A1F"),
			icon = "match_feed2_ic_chance",
			size = 14,
			color = Color3.new(1, 1, 1),
			life = FEED_LIFETIME,
		},
		save = {
			line = "match_feed2_line",
			h = 24,
			tile = Color3.fromHex("2EE6FF"),
			icon = "match_feed2_ic_save",
			size = 14,
			color = Color3.new(1, 1, 1),
			life = FEED_LIFETIME,
		},
		duel = {
			line = "match_feed2_line",
			h = 24,
			tile = Color3.fromHex("9B5CF0"),
			icon = "match_feed2_ic_duel",
			size = 14,
			color = Color3.new(1, 1, 1),
			life = FEED_LIFETIME,
		},
		intercept = {
			line = "match_feed2_line",
			h = 24,
			tile = Color3.fromHex("3FD6A8"),
			icon = "match_feed2_ic_intercept",
			size = 14,
			color = Color3.new(1, 1, 1),
			life = FEED_LIFETIME,
		},
		pass = {
			line = "match_feed2_line_minor",
			h = 20,
			tile = Color3.fromHex("C8CFDA"),
			icon = "match_feed2_ic_pass",
			size = 12,
			color = Color3.fromHex("C9CFDA"),
			life = FEED_LIFETIME,
		},
		banner = {
			line = "match_feed2_banner",
			h = 28,
			tile = nil,
			icon = "match_feed2_ic_whistle",
			size = 15,
			color = Color3.fromHex("FFD23F"),
			life = 14,
		},
	}
local NIGHT = Color3.fromHex("0B1430")
local YELLOW = Color3.fromHex("FFD23F")

local function feedImage(
	parent: Instance,
	key: string,
	x: number,
	y: number,
	w: number,
	h: number,
	z: number
): ImageLabel
	local i = image(parent, UIImages.get(key) or "", UDim2.fromOffset(w, h), z)
	i.Position = UDim2.fromOffset(x, y)
	return i
end

local function feedText(
	parent: Instance,
	value: string,
	x: number,
	w: number,
	h: number,
	size: number,
	color: Color3
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = Theme.Font.uiBold
	label.Text = value
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Position = UDim2.fromOffset(x, 0)
	label.Size = UDim2.fromOffset(w, h)
	label.ZIndex = 5
	label.Parent = parent
	return label
end

local order = 0
local function push(kind: Kind, text: string, accent: Color3, minute: string)
	local feed = feedFrame
	if not feed then
		return
	end
	local spec = KIND[kind]
	-- Passes : une seule ligne à la fois (la nouvelle remplace l'ancienne).
	if kind == "pass" then
		for i = #lines, 1, -1 do
			if lines[i].kind == "pass" then
				table.remove(lines, i).root:Destroy()
			end
		end
	end
	order += 1
	local h = spec.h
	local row = Instance.new("Frame")
	row.Name = "Line_" .. kind
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromOffset(FEED_W, h)
	row.LayoutOrder = -order -- la plus récente en haut
	row.Parent = feed
	local canvas = Instance.new("CanvasGroup")
	canvas.BackgroundTransparency = 1
	canvas.Size = UDim2.fromOffset(FEED_W, h)
	canvas.Position = UDim2.fromOffset(300, 0)
	canvas.GroupTransparency = 1
	canvas.Parent = row
	local bg = feedImage(canvas, spec.line, 0, 0, FEED_W, h, 1)
	bg.ScaleType = Enum.ScaleType.Slice
	bg.SliceScale = 0.5
	bg.SliceCenter = if kind == "banner" then Rect.new(40, 10, 692, 58) else Rect.new(40, 0, 692, h * 2)
	if kind == "banner" then
		local whistle = feedImage(canvas, spec.icon, 40, (h - 18) / 2, 18, 18, 3)
		whistle.ImageColor3 = YELLOW
		local label = feedText(canvas, text, 0, FEED_W, h, spec.size, spec.color)
		label.TextXAlignment = Enum.TextXAlignment.Center
	else
		local stripe = feedImage(canvas, "match_feed2_accent", 0, 0, 10, h, 2)
		stripe.ImageColor3 = accent
		local pill = feedImage(canvas, "match_feed2_minute", 22, (h - 18) / 2, 38, 18, 3)
		pill.ImageColor3 = if kind == "goal" then YELLOW else NIGHT
		local minuteLabel =
			feedText(pill, minute, 0, 38, 18, 12, if kind == "goal" then NIGHT else Color3.new(1, 1, 1))
		minuteLabel.TextXAlignment = Enum.TextXAlignment.Center
		local tileSize = if kind == "pass" then 18 else 22
		local tile = feedImage(canvas, "match_feed2_tile", 66, (h - tileSize) / 2, tileSize, tileSize, 3)
		tile.ImageColor3 = spec.tile or NIGHT
		local glyphSize = math.round(tileSize * 0.78)
		local glyph = feedImage(
			tile,
			spec.icon,
			(tileSize - glyphSize) / 2,
			(tileSize - glyphSize) / 2,
			glyphSize,
			glyphSize,
			4
		)
		glyph.ImageColor3 = NIGHT
		feedText(canvas, text, 96, FEED_W - 96 - 10, h, spec.size, spec.color)
	end
	-- Entrée : par la droite (+300 → 0, Back Out, 0,25 s) en fondu ; but : pop d'échelle puis reflet qui traverse.
	if kind == "goal" then
		canvas.Position = UDim2.fromOffset(0, 0)
		local pop = Instance.new("UIScale")
		pop.Scale = 0.3
		pop.Parent = canvas
		TweenService
			:Create(pop, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
		TweenService:Create(canvas, TweenInfo.new(0.15), { GroupTransparency = 0 }):Play()
		local shine = feedImage(canvas, "match_feed2_shine", -120, 0, 120, h, 6)
		task.delay(0.2, function()
			TweenService
				:Create(shine, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {
					Position = UDim2.fromOffset(FEED_W, 0),
				})
				:Play()
		end)
	else
		TweenService:Create(canvas, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(0, 0),
			GroupTransparency = 0,
		}):Play()
	end
	table.insert(
		lines,
		{ root = row, canvas = canvas, kind = kind, born = os.clock(), life = spec.life, leaving = false }
	)
	while #lines > FEED_LINES do
		table.remove(lines, 1).root:Destroy()
	end
end

local function clearFeed()
	for _, l in lines do
		l.root:Destroy()
	end
	table.clear(lines)
	for _, p in pins do
		p:Destroy()
	end
	table.clear(pins)
end

local function pin(key: any, id: string, color: Color3, size: number, z: number): ImageLabel
	local p = pins[key]
	if not p then
		local created = Instance.new("ImageLabel")
		created.AnchorPoint = Vector2.new(0.5, 0.5)
		created.BackgroundTransparency = 1
		created.Parent = pinLayer
		pins[key] = created
		p = created
	end
	local label = p :: ImageLabel
	label.Image = id
	label.ImageColor3 = color
	label.Size = UDim2.fromOffset(size, size)
	label.ZIndex = z
	return label
end

-- Texte et type de ligne d'un événement (forme serveur / labo). Les noms viennent de MatchView.actorName.
local match = { home = "DOM", away = "EXT", score = { home = 0, away = 0 } }
local function short(name: unknown): string
	local s = ClubName.upper(tostring(name or "???"))
	s = string.gsub(s, "[^%w]", "")
	return string.sub(s, 1, 3)
end
local function scoreLine(title: string): string
	return ("%s · %s %d - %d %s"):format(title, match.home, match.score.home, match.score.away, match.away)
end

local function describe(view: any, event: { [string]: any }): (string?, Kind?)
	local function n(id: unknown): string
		return view.actorName(id) or "?"
	end
	local kind = event.type
	if kind == "kickoff" or (kind == "start" and not event.entrance) then
		return "COUP D'ENVOI", "banner"
	elseif kind == "pass" then
		return ("Passe de %s vers %s"):format(n(event.from), n(event.to)), "pass"
	elseif kind == "decision" then
		if event.kind == "shot" then
			return ("Occasion ! %s face au gardien %s"):format(n(event.attacker), n(event.defender)), "chance"
		end
		return ("Duel : %s face à %s"):format(n(event.attacker), n(event.defender)), "duel"
	elseif kind == "duel" then
		if event.attackerWins then
			return ("%s élimine %s"):format(n(event.attacker), n(event.defender)), "duel"
		end
		return ("%s récupère le ballon devant %s"):format(n(event.defender), n(event.attacker)), "duel"
	elseif kind == "shot" then
		if event.goal then
			return ("Frappe de %s…"):format(n(event.shooter)), "chance"
		end
		return ("Arrêt de %s sur la frappe de %s"):format(n(event.keeper), n(event.shooter)), "save"
	elseif kind == "goal" then
		return ("BUT !  %s %d - %d %s"):format(match.home, match.score.home, match.score.away, match.away),
			"goal"
	elseif kind == "interception" then
		return ("Interception de %s"):format(n(event.by)), "intercept"
	elseif kind == "breakthrough" then
		return ("%s perce la défense"):format(n(event.attacker)), "duel"
	elseif kind == "halftime" then
		return scoreLine("MI-TEMPS"), "banner"
	elseif kind == "end" then
		return scoreLine("FIN DU MATCH"), "banner"
	end
	return nil, nil
end

-- Liseré : couleur de l'équipe concernée (blanc si l'événement ne dit pas de quel camp il s'agit).
local function accentFor(event: { [string]: any }): Color3
	local side = event.side or event.scorer or event.team
	if side == "home" then
		return HOME_COLOR
	elseif side == "away" then
		return AWAY_COLOR
	end
	return Theme.Color.white
end

function MatchRadar.start(view: any)
	build()
	local player = Players.LocalPlayer
	local wasActive = false
	local totalSteps, ticks = 1, 0
	local firstTo = false -- 4v4 « premier à 3 buts » : pas de minute dans le journal
	view.onEvent(function(event: { [string]: any })
		if event.type == "start" then
			clearFeed()
			totalSteps, ticks = math.max(1, tonumber(event.actions) or 1), 0
			firstTo = tonumber(event.goalTarget) ~= nil
			match.home = short(type(event.home) == "table" and event.home.name)
			match.away = short(type(event.away) == "table" and event.away.name)
			match.score = { home = 0, away = 0 }
		elseif event.type == "tick" or event.type == "shot" then
			ticks += 1 -- même horloge que le petit score (MatchDecisionUI)
		elseif event.type == "halftime" then
			ticks = math.floor(totalSteps / 2)
		elseif event.type == "end" then
			ticks = totalSteps
		elseif event.type == "goal" and type(event.score) == "table" then
			match.score = { home = tonumber(event.score.home) or 0, away = tonumber(event.score.away) or 0 }
		end
		local text, kind = describe(view, event)
		if text and kind then
			local minute = if firstTo
				then ""
				else ("%d'"):format(math.clamp(math.floor(ticks / totalSteps * 90), 0, 90))
			push(kind, text, accentFor(event), minute)
		end
	end)
	RunService.RenderStepped:Connect(function()
		local screen = gui
		if not screen then
			return
		end
		local active = player:GetAttribute("Match3DActive") == true
		screen.Enabled = active
		if active ~= wasActive then
			-- La liste des joueurs de Roblox occupe le coin haut droit : masquée pendant le match, rendue ensuite.
			wasActive = active
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, not active)
		end
		if not active then
			return
		end
		-- Lignes du journal : +0,12 de transparence par rang ; sortie en glissant de +30 px en fondu (0,25 s).
		local now = os.clock()
		local rank = 0
		for i = #lines, 1, -1 do
			local l = lines[i]
			if not l.leaving and now - l.born > l.life then
				l.leaving = true
				TweenService:Create(l.canvas, TweenInfo.new(0.25), {
					Position = UDim2.fromOffset(30, 0),
					GroupTransparency = 1,
				}):Play()
				local root = l.root
				task.delay(0.26, function()
					root:Destroy()
				end)
				table.remove(lines, i)
			elseif now - l.born > 0.3 then
				l.canvas.GroupTransparency = math.min(0.6, rank * 0.12)
			end
			rank += 1
		end
		-- Joueurs et ballon. Carte du bas masquée pendant une interaction (demande du créateur, 2026-12-05).
		local state = view.debugState()
		local map = screen:FindFirstChild("Map")
		if map and map:IsA("GuiObject") then
			map.Visible = not (state.interaction or state.freezeOthers or (state.timeScale or 1) < 0.99)
		end
		local center: Vector3? = state.pitchCenter
		if not center then
			return
		end
		local axis = MatchPitch.attackDirection("home")
		local lateral = axis:Cross(Vector3.yAxis)
		local hl, hw = MatchPitch.halfLength(), MatchPitch.halfWidth()
		local function place(f: GuiObject, p: Vector3)
			local along = (p - (center :: Vector3)):Dot(axis)
			local across = (p - (center :: Vector3)):Dot(lateral)
			f.Position = UDim2.fromScale(
				0.5 + 0.5 * math.clamp(along / hl, -1.05, 1.05),
				0.5 + 0.5 * math.clamp(across / hw, -1.05, 1.05)
			)
		end
		-- Pulsation du porteur : 1 → 1,15 en 0,6 s (spec Desktop).
		local pulse = 1 + 0.075 * (1 - math.cos(now * 2 * math.pi / 0.6))
		local seen: { [any]: boolean } = {}
		for side, list in state.teams do
			local color = if side == "home" then HOME_COLOR else AWAY_COLOR
			for _, a in list do
				local isCarrier = a == state.carrier
				local p = if isCarrier
					then pin(a, IMG.match_pin_carrier, color, math.round(PIN_CARRIER * pulse), 5)
					else pin(a, IMG.match_pin_player, color, PIN_PLAYER, 4)
				place(p, a.root.Position)
				seen[a] = true
			end
		end
		local ball: BasePart? = state.ball
		if ball then
			local p = pin("ball", IMG.match_pin_ball, Color3.new(1, 1, 1), PIN_BALL, 6)
			place(p, ball.Position)
			seen["ball"] = true
		end
		for key, p in pins do
			if not seen[key] then
				p:Destroy()
				pins[key] = nil
			end
		end
	end)
end

return MatchRadar
