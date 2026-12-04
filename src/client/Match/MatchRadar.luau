--!strict
-- Mini-carte + journal du match pour le spectateur (créateur, 2026-12-04 : « j'aime bien cette console de match, ça en
-- devient plus clair pour le spectateur, implémente la même pour les vrais matchs » / « une sorte de log général qui
-- informe pendant le match »). Version provisoire au style de la console de debug, en attendant la maquette de
-- Claude Desktop (tout HUD définitif vient de ses images).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MatchPitch =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Match"):WaitForChild("MatchPitch"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local MatchRadar = {}

local MAP_W, MAP_H = 300, 192
local FEED_LINES = 5
local FEED_LIFETIME = 9 -- s avant qu'une ligne ne s'efface

local HOME_COLOR = Theme.Color.cyan
local AWAY_COLOR = Theme.Color.red

type Line = { label: TextLabel, born: number }

local gui: ScreenGui? = nil
local mapFrame: Frame? = nil
local feedFrame: Frame? = nil
local dots: { [any]: Frame } = {}
local lines: { Line } = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function build()
	local player = Players.LocalPlayer
	local screen = Instance.new("ScreenGui")
	screen.Name = "MatchRadar"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 6
	screen.Enabled = false
	screen.Parent = player:WaitForChild("PlayerGui")

	-- Pelouse vue de dessus, en bas à gauche.
	local map = Instance.new("Frame")
	map.Name = "Map"
	map.AnchorPoint = Vector2.new(0, 1)
	map.Position = UDim2.new(0, 14, 1, -14)
	map.Size = UDim2.fromOffset(MAP_W, MAP_H)
	map.BackgroundColor3 = Color3.fromRGB(28, 96, 52)
	map.BackgroundTransparency = 0.2
	map.BorderSizePixel = 0
	map.ClipsDescendants = true
	map.Parent = screen
	corner(map, Theme.CORNER)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Color.white
	stroke.Transparency = 0.55
	stroke.Thickness = 1.5
	stroke.Parent = map
	-- Ligne médiane, rond central et surfaces.
	local function line(x: number, y: number, w: number, h: number)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.new(w, if w == 0 then 1 else 0, h, if h == 0 then 1 else 0)
		f.BackgroundColor3 = Theme.Color.white
		f.BackgroundTransparency = 0.6
		f.BorderSizePixel = 0
		f.Parent = map
	end
	line(0.5, 0.5, 0, 1)
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromScale(0.5, 0.5)
	circle.Size = UDim2.fromOffset(MAP_H * 0.3, MAP_H * 0.3)
	circle.BackgroundTransparency = 1
	circle.Parent = map
	corner(circle, 999)
	local ring = Instance.new("UIStroke")
	ring.Color = Theme.Color.white
	ring.Transparency = 0.6
	ring.Parent = circle
	for _, x in { 0, 1 } do
		local box = Instance.new("Frame")
		box.AnchorPoint = Vector2.new(x, 0.5)
		box.Position = UDim2.fromScale(x, 0.5)
		box.Size = UDim2.fromScale(0.157, 0.6) -- 16,5 m / 105 m et 40 m / 68 m
		box.BackgroundTransparency = 1
		box.Parent = map
		local boxStroke = Instance.new("UIStroke")
		boxStroke.Color = Theme.Color.white
		boxStroke.Transparency = 0.6
		boxStroke.Parent = box
	end

	-- Journal au-dessus de la carte, la ligne la plus récente en bas.
	local feed = Instance.new("Frame")
	feed.Name = "Feed"
	feed.AnchorPoint = Vector2.new(0, 1)
	feed.Position = UDim2.new(0, 14, 1, -(MAP_H + 22))
	feed.Size = UDim2.fromOffset(MAP_W + 60, FEED_LINES * 24)
	feed.BackgroundTransparency = 1
	feed.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 3)
	layout.Parent = feed

	gui, mapFrame, feedFrame = screen, map, feed
end

local order = 0
local function push(text: string, accent: Color3?)
	local feed = feedFrame
	if not feed then
		return
	end
	order += 1
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 21)
	label.BackgroundColor3 = Theme.Color.night
	label.BackgroundTransparency = 0.25
	label.BorderSizePixel = 0
	label.FontFace = Theme.Font.uiBold
	label.TextSize = Theme.Size.body
	label.TextColor3 = accent or Theme.Color.white
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Parent = feed
	corner(label, Theme.CORNER_SMALL)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = label
	table.insert(lines, { label = label, born = os.clock() })
	while #lines > FEED_LINES do
		table.remove(lines, 1).label:Destroy()
	end
end

local function clearFeed()
	for _, l in lines do
		l.label:Destroy()
	end
	table.clear(lines)
	for _, d in dots do
		d:Destroy()
	end
	table.clear(dots)
end

local function dot(key: any, color: Color3, size: number): Frame
	local d = dots[key]
	if not d then
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.ZIndex = 3
		f.Parent = mapFrame
		corner(f, 999)
		dots[key] = f
		d = f
	end
	local f = d :: Frame
	f.BackgroundColor3 = color
	f.Size = UDim2.fromOffset(size, size)
	return f
end

-- Texte d'un événement (forme serveur / labo). Les noms viennent de MatchView.actorName.
local function describe(view: any, event: { [string]: any }): (string?, Color3?)
	local function n(id: unknown): string
		return view.actorName(id) or "?"
	end
	local kind = event.type
	if kind == "start" then
		return "Coup d'envoi", Theme.Color.yellow
	elseif kind == "pass" then
		return ("Passe de %s vers %s"):format(n(event.from), n(event.to)), nil
	elseif kind == "decision" then
		if event.kind == "shot" then
			return ("Occasion ! %s face au gardien %s"):format(n(event.attacker), n(event.defender)),
				Theme.Color.yellow
		end
		return ("Duel : %s face à %s"):format(n(event.attacker), n(event.defender)), Theme.Color.yellow
	elseif kind == "duel" then
		if event.attackerWins then
			return ("%s élimine %s"):format(n(event.attacker), n(event.defender)), nil
		end
		return ("%s récupère le ballon devant %s"):format(n(event.defender), n(event.attacker)), nil
	elseif kind == "shot" then
		if event.goal then
			return ("Frappe de %s…"):format(n(event.shooter)), nil
		end
		return ("Arrêt de %s sur la frappe de %s"):format(n(event.keeper), n(event.shooter)), nil
	elseif kind == "goal" then
		local score = event.score
		local tail = if type(score) == "table"
			then (" %d – %d"):format(score.home or 0, score.away or 0)
			else ""
		return "BUT !" .. tail, Theme.Color.orange
	elseif kind == "interception" then
		return ("Interception de %s"):format(n(event.by)), nil
	elseif kind == "breakthrough" then
		return ("%s perce la défense"):format(n(event.attacker)), nil
	elseif kind == "halftime" then
		return "Mi-temps", Theme.Color.yellow
	elseif kind == "end" then
		return "Fin du match", Theme.Color.yellow
	end
	return nil, nil
end

function MatchRadar.start(view: any)
	build()
	local player = Players.LocalPlayer
	view.onEvent(function(event: { [string]: any })
		if event.type == "start" then
			clearFeed()
		end
		local text, accent = describe(view, event)
		if text then
			push(text, accent)
		end
	end)
	RunService.RenderStepped:Connect(function()
		local screen = gui
		if not screen then
			return
		end
		local active = player:GetAttribute("Match3DActive") == true
		screen.Enabled = active
		if not active then
			return
		end
		-- Lignes du journal qui s'effacent.
		local now = os.clock()
		for i = #lines, 1, -1 do
			local l = lines[i]
			local age = now - l.born
			if age > FEED_LIFETIME then
				l.label:Destroy()
				table.remove(lines, i)
			elseif age > FEED_LIFETIME - 1 then
				local fade = age - (FEED_LIFETIME - 1)
				l.label.TextTransparency = fade
				l.label.BackgroundTransparency = 0.25 + 0.75 * fade
			end
		end
		-- Joueurs et ballon.
		local state = view.debugState()
		local center: Vector3? = state.pitchCenter
		if not center then
			return
		end
		local axis = MatchPitch.attackDirection("home")
		local lateral = axis:Cross(Vector3.yAxis)
		local hl, hw = MatchPitch.halfLength(), MatchPitch.halfWidth()
		local function place(f: Frame, p: Vector3)
			local along = (p - (center :: Vector3)):Dot(axis)
			local across = (p - (center :: Vector3)):Dot(lateral)
			f.Position = UDim2.fromScale(
				0.5 + 0.5 * math.clamp(along / hl, -1.05, 1.05),
				0.5 + 0.5 * math.clamp(across / hw, -1.05, 1.05)
			)
		end
		local seen: { [any]: boolean } = {}
		for side, list in state.teams do
			for _, a in list do
				local isCarrier = a == state.carrier
				local d =
					dot(a, if side == "home" then HOME_COLOR else AWAY_COLOR, if isCarrier then 11 else 8)
				place(d, a.root.Position)
				seen[a] = true
			end
		end
		local ball: BasePart? = state.ball
		if ball then
			local d = dot("ball", Theme.Color.white, 6)
			d.ZIndex = 4
			place(d, ball.Position)
			seen["ball"] = true
		end
		for key, d in dots do
			if not seen[key] then
				d:Destroy()
				dots[key] = nil
			end
		end
	end)
end

return MatchRadar
