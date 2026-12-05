--!strict
-- Mini-carte + journal du match pour le spectateur (créateur, 2026-12-04 : « j'aime bien cette console de match, ça en
-- devient plus clair pour le spectateur, implémente la même pour les vrais matchs » / « une sorte de log général qui
-- informe pendant le match »). Images de Claude Desktop (HUD-RADAR-001, PROMPT_UI_Match_v3.md § 9.5), à 2× :
-- cadre + gazon, lignes, pastilles blanches teintées à la couleur d'équipe, fond de ligne du journal + liseré + icônes.
-- Placement : en haut à droite (bas gauche = coach, bas droite = cartes de décision, haut centre = score).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchPitch = require(Shared:WaitForChild("Match"):WaitForChild("MatchPitch"))
local UIImages = require(Shared:WaitForChild("Config"):WaitForChild("UIImages"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local MatchRadar = {}

local IMG = UIImages.IMAGES
local MAP_W, MAP_H = 300, 192
local SHADOW_W, SHADOW_H = 4, 5 -- ombre du cadre (à droite et en bas)
local EDGE = 14 -- marge au coin haut droit
local FEED_LINES = 5
local FEED_LIFETIME = 9 -- s avant qu'une ligne ne s'efface
local LINE_H = 22
local PIN_PLAYER, PIN_CARRIER, PIN_BALL = 16, 22, 12

local HOME_COLOR = Theme.Color.cyan
local AWAY_COLOR = Theme.Color.red

type Line = { root: ImageLabel, text: TextLabel, images: { ImageLabel }, born: number }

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

	-- Mini-carte : cadre (avec son ombre), lignes, puis calque des pastilles découpé au gazon.
	local map = Instance.new("Frame")
	map.Name = "Map"
	map.AnchorPoint = Vector2.new(1, 0)
	map.Position = UDim2.new(1, -(EDGE + SHADOW_W), 0, EDGE)
	map.Size = UDim2.fromOffset(MAP_W, MAP_H)
	map.BackgroundTransparency = 1
	map.Parent = screen
	image(map, IMG.match_radar_frame, UDim2.fromOffset(MAP_W + SHADOW_W, MAP_H + SHADOW_H), 1)
	image(map, IMG.match_radar_lines, UDim2.fromOffset(MAP_W, MAP_H), 2)
	local layer = Instance.new("Frame")
	layer.Name = "Pins"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.ClipsDescendants = true
	layer.ZIndex = 3
	layer.Parent = map

	-- Journal sous la carte, aligné à droite, la ligne la plus récente en haut.
	local feed = Instance.new("Frame")
	feed.Name = "Feed"
	feed.AnchorPoint = Vector2.new(1, 0)
	feed.Position = UDim2.new(1, -(EDGE + SHADOW_W), 0, EDGE + MAP_H + SHADOW_H + 8)
	feed.Size = UDim2.fromOffset(MAP_W + 60, FEED_LINES * (LINE_H + 3))
	feed.BackgroundTransparency = 1
	feed.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 3)
	layout.Parent = feed

	gui, pinLayer, feedFrame = screen, layer, feed
end

local order = 0
local function push(text: string, accent: Color3, icon: string?)
	local feed = feedFrame
	if not feed then
		return
	end
	order += 1
	-- Fond 9-slice (24 px de bord à 2× → SliceScale 0,5), liseré teinté, icône éventuelle, texte.
	local row = image(feed, IMG.match_feed_line, UDim2.fromOffset(0, LINE_H), 1)
	row.LayoutOrder = -order -- la plus récente en haut, juste sous la carte
	row.AutomaticSize = Enum.AutomaticSize.X
	row.ScaleType = Enum.ScaleType.Slice
	row.SliceCenter = Rect.new(24, 0, 708, 56)
	row.SliceScale = 0.5
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Padding = UDim.new(0, 6)
	rowLayout.Parent = row
	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = row
	local images = { row }
	local stripe = image(row, IMG.match_feed_accent, UDim2.fromOffset(15, LINE_H), 2)
	stripe.ImageColor3 = accent
	stripe.LayoutOrder = 1
	table.insert(images, stripe)
	if icon then
		local glyph = image(row, icon, UDim2.fromOffset(20, 20), 2)
		glyph.LayoutOrder = 2
		table.insert(images, glyph)
	end
	local label = Instance.new("TextLabel")
	label.LayoutOrder = 3
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, LINE_H)
	label.BackgroundTransparency = 1
	label.FontFace = Theme.Font.uiBold
	label.TextSize = Theme.Size.body
	label.TextColor3 = Theme.Color.white
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.ZIndex = 2
	label.Parent = row
	table.insert(lines, { root = row, text = label, images = images, born = os.clock() })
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

-- Couleur du liseré : jaune / orange pour les temps forts, sinon couleur de l'équipe concernée.
local function accentFor(event: { [string]: any }, accent: Color3?): Color3
	if accent then
		return accent
	end
	if event.side == "home" then
		return HOME_COLOR
	elseif event.side == "away" then
		return AWAY_COLOR
	end
	return Theme.Color.white
end

local function iconFor(event: { [string]: any }): string?
	if event.type == "goal" then
		return IMG.match_ev_goal
	elseif event.type == "shot" and not event.goal then
		return IMG.match_ev_save
	end
	return nil
end

function MatchRadar.start(view: any)
	build()
	local player = Players.LocalPlayer
	local wasActive = false
	view.onEvent(function(event: { [string]: any })
		if event.type == "start" then
			clearFeed()
		end
		local text, accent = describe(view, event)
		if text then
			push(text, accentFor(event, accent), iconFor(event))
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
		-- Lignes du journal qui s'effacent.
		local now = os.clock()
		for i = #lines, 1, -1 do
			local l = lines[i]
			local age = now - l.born
			if age > FEED_LIFETIME then
				l.root:Destroy()
				table.remove(lines, i)
			elseif age > FEED_LIFETIME - 1 then
				local fade = age - (FEED_LIFETIME - 1)
				l.text.TextTransparency = fade
				for _, img in l.images do
					img.ImageTransparency = fade
				end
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
