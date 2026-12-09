--!strict
-- HUD de match v3 (UI-021 / UI-022 lot A) : images de Claude Desktop (assets/blender/ui/match_hud/, ids dans
-- Config/UIImages), cotes de assets/blender/PROMPT_UI_Match_v3.md (1920 × 1080). Le code ne dessine rien : il pose
-- les images et les textes. Règle du créateur : aucun HUD recréé en Frames.
-- • Pendant le match 3D : bandeau de score + minute (haut gauche).
-- • À chaque décision (MatchDecision) : cartes de puissance + VS, 3 boutons d'option (touche, verbe, % de réussite),
--   barre de temps 4 s, roue des éléments. Le coach choisit pour son camp ; l'IA serveur décide pour l'autre.
-- Écart volontaire à la spec : les cartes de puissance sont posées à l'écran (comme sur la maquette) et non en
-- BillboardGui au-dessus des joueurs — la vue 3D (client/Match) appartient à une autre session pour l'instant.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName")) -- upper() qui gère les accents
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local MatchDecision = Remotes:WaitForChild("MatchDecision") :: RemoteEvent
local MatchEvent = Remotes:WaitForChild("MatchEvent") :: RemoteEvent

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local UIImages = require(Config:WaitForChild("UIImages"))
local MatchSim = require(Config:WaitForChild("MatchSim"))
local Styles = require(Config:WaitForChild("Styles"))
local Interaction = require(Shared:WaitForChild("Match"):WaitForChild("Interaction"))

local Theme = require(script.Parent.Theme)

local font = Theme.Font

local MatchDecisionUI = {}

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

-- Couleurs de la spec (§ en-tête).
local WHITE = hex("FFFFFF")
local NIGHT = hex("0B1430")
local ORANGE = hex("FF8A1F")
local RED = hex("E8333A")
local HOME = hex("2F7BFF")
local AWAY = hex("F0453A")

-- Les 4 styles du jeu sur la roue validée : Puissance → Technique → Vitesse → Mental (chaque style bat le suivant)
-- = FEU → FORÊT → VENT → MONTAGNE dans le sens horaire.
local ELEMENT: { [string]: { label: string, color: Color3 } } = {
	Power = { label = "FEU", color = hex("FF5A36") },
	Technique = { label = "FORÊT", color = hex("3FD66A") },
	Speed = { label = "VENT", color = hex("7FE3FF") },
	Mind = { label = "MONTAGNE", color = hex("C9A36A") },
}

local LABELS: { [string]: string } = {
	dodge = "ESQUIVE",
	force = "FORCE",
	pass = "PASSE",
	tackle = "TACLE",
	block = "BLOC",
	shot_placed = "TIR PLACÉ",
	shot_power = "TIR PUISSANT",
	dive = "PLONGEON",
	rush = "SORTIE",
	punch = "POING",
	tech_shot = "SUPER-TECH.",
	tech_dribble = "SUPER-TECH.",
	tech_block = "SUPER-TECH.",
	tech_catch = "SUPER-TECH.",
}

-- Couleur du bouton selon l'option (spec : attaque = vert, force = rouge, passe / tir = bleu).
local OPTION_COLOR: { [string]: string } = {
	dodge = "vert",
	tackle = "vert",
	dive = "vert",
	force = "rouge",
	block = "rouge",
	punch = "rouge",
	rush = "rouge",
	shot_power = "rouge",
	pass = "bleu",
	shot_placed = "bleu",
}

local KEYS_PC = { "1", "2", "3" }
local KEYS_PAD = { "X", "Y", "B" }

local function image(parent: Instance, key: string, x: number, y: number, w: number, h: number): ImageLabel
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.Image = UIImages.get(key) or ""
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(w, h)
	label.Parent = parent
	return label
end

local function sliced(
	label: ImageLabel,
	w: number,
	h: number,
	left: number,
	top: number,
	right: number,
	bottom: number
)
	label.ScaleType = Enum.ScaleType.Slice
	label.SliceCenter = Rect.new(left, top, w - right, h - bottom)
end

-- Texte centré verticalement sur `cy` (cotes de la spec = centre vertical de la ligne).
local function text(
	parent: Instance,
	value: string,
	x: number,
	cy: number,
	w: number,
	size: number,
	align: Enum.TextXAlignment,
	fontFace: Font,
	textColor: Color3
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = value
	label.FontFace = fontFace
	label.TextSize = size
	label.TextColor3 = textColor
	label.TextXAlignment = align
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Size = UDim2.fromOffset(w, size + 8)
	local left = if align == Enum.TextXAlignment.Center
		then x - w / 2
		elseif align == Enum.TextXAlignment.Right then x - w
		else x
	label.Position = UDim2.fromOffset(left, cy - (size + 8) / 2)
	label.ZIndex = 5
	label.Parent = parent
	return label
end

-- Groupe ancré à un bord de l'écran, mis à l'échelle hauteur / 1080 (bornée 0,6–1,5).
local function group(gui: ScreenGui, anchor: Vector2, w: number, h: number): (Frame, UIScale)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = anchor
	frame.Position = UDim2.fromScale(anchor.X, anchor.Y)
	frame.Size = UDim2.fromOffset(w, h)
	frame.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	return frame, scale
end

local function shortName(name: unknown): string
	local s = ClubName.upper(tostring(name or "???"))
	s = string.gsub(s, "[^%w]", "")
	return string.sub(s, 1, 3)
end

local function tween(target: Instance, seconds: number, props: { [string]: any }, style: Enum.EasingStyle?)
	TweenService
		:Create(
			target,
			TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			props
		)
		:Play()
end

-- Probabilité que NOTRE camp gagne avec `option`, contre la réponse attendue de l'IA d'en face (même règle que le
-- serveur, Interaction.resolve : puissance de base × contre × hasard ±VARIANCE ; égalité = défense). Monte-Carlo léger.
local function successRate(
	mine: any,
	option: string,
	other: any,
	otherOptions: { string },
	attacking: boolean
): number?
	local ok, result = pcall(function()
		local otherChoice = Interaction.aiChoice(other, otherOptions :: any, mine.style)
		local myValue = Interaction.basePower(mine, option :: any, other.style)
		local otherValue = Interaction.basePower(other, otherChoice, mine.style)
		if MatchSim.COUNTERS[option] == otherChoice then
			myValue *= 1 + MatchSim.COUNTER_BONUS
		elseif MatchSim.COUNTERS[otherChoice] == option then
			otherValue *= 1 + MatchSim.COUNTER_BONUS
		end
		local wins = 0
		local rng = Random.new(7)
		local v = MatchSim.VARIANCE
		for _ = 1, 200 do
			local mv = myValue * rng:NextNumber(1 - v, 1 + v)
			local ov = otherValue * rng:NextNumber(1 - v, 1 + v)
			-- Attaque : il faut strictement plus ; défense : l'égalité suffit.
			if (attacking and mv > ov) or (not attacking and mv >= ov) then
				wins += 1
			end
		end
		return wins / 200
	end)
	return if ok then result :: number else nil
end

function MatchDecisionUI.start(playerGui: PlayerGui)
	local player = Players.LocalPlayer

	-- Préchargement des images du HUD de match (`match_*`) : sinon le bandeau VICTOIRE / le ruban arrivaient avec
	-- plusieurs secondes de retard sur l'écran de fin (vu le 2026-12-03).
	task.spawn(function()
		local list = {}
		for key, id in UIImages.IMAGES do
			if string.sub(key, 1, 6) == "match_" and type(id) == "string" and id ~= "" then
				local probe = Instance.new("ImageLabel")
				probe.Image = id
				table.insert(list, probe)
			end
		end
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync(list)
		end)
	end)

	local gui = Instance.new("ScreenGui")
	gui.Name = "MatchDecision"
	gui.DisplayOrder = 26
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = true
	gui.Parent = playerGui

	local scales: { UIScale } = {}

	-- ─── Bandeau de score + minute (haut gauche, tout le match) ─────────────────────────────
	local scoreGroup, scoreScale = group(gui, Vector2.new(0, 0), 520, 96)
	table.insert(scales, scoreScale)
	scoreGroup.Visible = false
	local plate = image(scoreGroup, "match_score_plate", 18, 15, 382, 63)
	sliced(plate, 382, 63, 40, 8, 40, 8)
	local stripeHome = image(scoreGroup, "match_score_stripe", 18, 15, 52, 63)
	stripeHome.ImageColor3 = HOME
	stripeHome.ZIndex = 2
	local stripeAway = image(scoreGroup, "match_score_stripe", 344, 15, 52, 63)
	stripeAway.ImageColor3 = AWAY
	stripeAway.ZIndex = 2
	local homeCode = text(scoreGroup, "UND", 84, 47, 90, 20, Enum.TextXAlignment.Center, font.display, WHITE)
	local scoreText =
		text(scoreGroup, "0 - 0", 201, 47, 120, 26, Enum.TextXAlignment.Center, font.display, WHITE)
	local awayCode = text(scoreGroup, "ADV", 273, 47, 90, 20, Enum.TextXAlignment.Center, font.display, WHITE)
	local minutePlate = image(scoreGroup, "match_minute_plate", 381, 15, 127, 63)
	sliced(minutePlate, 127, 63, 24, 8, 24, 8)
	local minuteText =
		text(scoreGroup, "0'", 444, 47, 100, 23, Enum.TextXAlignment.Center, font.display, WHITE)

	-- ─── Décision : cartes de puissance + VS (haut centre) ──────────────────────────────────
	local duelGroup, duelScale = group(gui, Vector2.new(0.5, 0), 1100, 340)
	table.insert(scales, duelScale)
	duelGroup.Visible = false
	-- VS à 927, 243 en 1920 → centre du groupe (1100 de large, centré) : x = 927 − (960 − 550) = 517.
	local vs = image(duelGroup, "match_vs", 517, 243, 108, 72)
	local vsScale = Instance.new("UIScale")
	vsScale.Parent = vs

	type Card = {
		root: Frame,
		scale: UIScale,
		frame: ImageLabel,
		elemTag: ImageLabel,
		multTag: ImageLabel,
		power: TextLabel,
		name: TextLabel,
		elem: TextLabel,
		mult: TextLabel,
	}
	local function makeCard(x: number): Card
		local root = Instance.new("Frame")
		root.BackgroundTransparency = 1
		root.Position = UDim2.fromOffset(x, 180)
		root.Size = UDim2.fromOffset(236, 116)
		root.Parent = duelGroup
		local scale = Instance.new("UIScale")
		scale.Parent = root
		image(root, "match_power_plate", 0, 32, 248, 96)
		local frame = image(root, "match_power_frame", 0, 32, 248, 96)
		frame.ZIndex = 2
		local elemTag = image(root, "match_power_elem_tag", 36, 98, 172, 39)
		elemTag.ZIndex = 3
		local multTag = image(root, "match_power_mult_tag", 174, 11, 98, 45)
		multTag.ZIndex = 3
		return {
			root = root,
			scale = scale,
			frame = frame,
			elemTag = elemTag,
			multTag = multTag,
			power = text(root, "0", 124, 70, 200, 51, Enum.TextXAlignment.Center, font.display, WHITE),
			name = text(root, "", 124, 17, 236, 16, Enum.TextXAlignment.Center, font.display, WHITE),
			elem = text(root, "", 122, 117, 172, 14, Enum.TextXAlignment.Center, font.display, NIGHT),
			mult = text(root, "", 223, 33, 98, 16, Enum.TextXAlignment.Center, font.display, WHITE),
		}
	end
	-- Positions de la maquette (cartes de part et d'autre du VS).
	local leftCard = makeCard(170)
	local rightCard = makeCard(700)

	-- ─── Options + barre de temps (bas centre) ─────────────────────────────────────────────
	local optionGroup, optionScale = group(gui, Vector2.new(0.5, 1), 1000, 170)
	table.insert(scales, optionScale)
	optionGroup.Visible = false
	optionGroup.Name = "Options"
	-- Boutons à 522 + i × 294, 936 en 1920 → groupe de 1000 centré (origine x = 460), bas à 1080 (origine y = 910).
	type OptionButton = {
		holder: Frame,
		button: ImageButton,
		scale: UIScale,
		key: TextLabel,
		verb: TextLabel,
		rate: TextLabel,
		colorName: string,
		option: string?,
	}
	local buttons: { OptionButton } = {}
	for index = 1, 3 do
		local x = 522 + (index - 1) * 294 - 460
		local holder = Instance.new("Frame")
		holder.Name = "Option" .. index -- nom unique : cliquable par les tests (user_mouse_input)
		holder.BackgroundTransparency = 1
		holder.Position = UDim2.fromOffset(x, 936 - 910)
		holder.Size = UDim2.fromOffset(308, 89)
		holder.Parent = optionGroup
		local button = Instance.new("ImageButton")
		button.BackgroundTransparency = 1
		button.Size = UDim2.fromScale(1, 1)
		button.AutoButtonColor = false
		button.Parent = holder
		sliced(button :: any, 308, 89, 70, 12, 40, 12)
		local scale = Instance.new("UIScale")
		scale.Parent = holder
		local entry: OptionButton = {
			holder = holder,
			button = button,
			scale = scale,
			key = text(holder, "", 36, 40, 40, 21, Enum.TextXAlignment.Center, font.display, NIGHT),
			verb = text(holder, "", 75, 40, 96, 23, Enum.TextXAlignment.Left, font.display, WHITE),
			rate = text(holder, "", 252, 40, 74, 26, Enum.TextXAlignment.Right, font.display, WHITE),
			colorName = "vert",
			option = nil,
		}
		table.insert(buttons, entry)
	end
	local track = image(optionGroup, "match_timer_track", 522 - 460, 1020 - 910, 870, 20)
	sliced(track, 870, 20, 6, 0, 6, 0)
	track.ImageTransparency = 0.82
	local fill = image(optionGroup, "match_timer_fill", 522 - 460, 1020 - 910, 870, 20)
	sliced(fill, 870, 20, 6, 0, 6, 0)
	fill.ZIndex = 2

	-- ─── Roue des éléments (bas droite) ────────────────────────────────────────────────────
	local wheelGroup, wheelScale = group(gui, Vector2.new(1, 1), 300, 300)
	table.insert(scales, wheelScale)
	wheelGroup.Visible = false
	-- Spec : 1653, 795 — mais les boutons de caméra (y = 1080 − 98) la chevauchaient : roue remontée juste au-dessus
	-- (bas de la roue à 1080 − 108), même x.
	wheelGroup.Position = UDim2.new(1, 0, 1, -100)
	image(wheelGroup, "match_element_wheel", 300 - 282 + 15, 300 - 282, 282, 282)

	local function refreshScale()
		local camera = Workspace.CurrentCamera
		local height = if camera then camera.ViewportSize.Y else 1080
		local value = math.clamp(height / 1080, 0.6, 1.5)
		for _, s in scales do
			s.Scale = value
		end
	end
	refreshScale()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end

	-- ─── État du match (score, minute) ─────────────────────────────────────────────────────
	local totalSteps = 1
	local ticks = 0
	local goalTarget: number? = nil -- 4v4 : « premier à N buts », pas de chrono
	local score = { home = 0, away = 0 }

	local function setVisibleForMatch()
		scoreGroup.Visible = player:GetAttribute("Match3DActive") == true
	end
	player:GetAttributeChangedSignal("Match3DActive"):Connect(function()
		setVisibleForMatch()
		if scoreGroup.Visible then
			scoreGroup.Position = UDim2.fromOffset(-400, 0)
			tween(scoreGroup, 0.28, { Position = UDim2.fromScale(0, 0) })
		end
	end)

	local function updateScore()
		scoreText.Text = ("%d - %d"):format(score.home, score.away)
	end
	local function updateMinute()
		if goalTarget then
			minuteText.Text = ("1ER À %d"):format(goalTarget)
			return
		end
		minuteText.Text = ("%d'"):format(math.clamp(math.floor(ticks / math.max(1, totalSteps) * 90), 0, 90))
	end

	-- ─── Grand score (§ 9.7) : au centre aux coups d'envoi et après un but, puis retour en petit en haut à gauche ───
	-- Cotes de l'image 952 × 172 centrée en (960, 300) ; minute 216 × 74 centrée 166 px plus bas.
	local bigGroup, bigGroupScale = group(gui, Vector2.new(0.5, 0), 952, 340)
	table.insert(scales, bigGroupScale)
	bigGroup.Position = UDim2.fromScale(0.5, 214 / 1080)
	bigGroup.ZIndex = 20
	local big = Instance.new("CanvasGroup")
	big.Name = "BigScore"
	big.BackgroundTransparency = 1
	big.AnchorPoint = Vector2.new(0.5, 0.5)
	big.Position = UDim2.fromOffset(476, 86)
	big.Size = UDim2.fromOffset(952, 420) -- centré sur l'image (y 86), assez haut pour la minute (bas à y 289)
	big.Visible = false
	big.Parent = bigGroup
	local bigScale = Instance.new("UIScale")
	bigScale.Parent = big
	local bigInner = Instance.new("Frame")
	bigInner.BackgroundTransparency = 1
	bigInner.Size = UDim2.fromOffset(952, 340)
	bigInner.Position = UDim2.fromOffset(0, 210 - 86) -- le CanvasGroup est centré sur l'image (86) : décalage vers son centre
	bigInner.Parent = big
	image(bigInner, "match_score_big", 0, 0, 952, 172)
	local bigStripeHome = image(bigInner, "match_score_big_stripe", 0, 0, 952, 172)
	bigStripeHome.ImageColor3 = HOME
	bigStripeHome.ZIndex = 2
	local bigStripeAway = image(bigInner, "match_score_big_stripe", 0, 0, 952, 172)
	bigStripeAway.ImageColor3 = AWAY
	bigStripeAway.Rotation = 180
	bigStripeAway.ZIndex = 2
	local bigHome = text(bigInner, "", 200, 80, 260, 40, Enum.TextXAlignment.Center, font.display, WHITE)
	bigHome.TextTruncate = Enum.TextTruncate.AtEnd
	local bigAway = text(bigInner, "", 740, 80, 260, 40, Enum.TextXAlignment.Center, font.display, WHITE)
	bigAway.TextTruncate = Enum.TextTruncate.AtEnd
	-- Score en trois morceaux : le chiffre qui change rebondit seul après un but.
	local bigHomeGoals = text(bigInner, "0", 425, 80, 80, 84, Enum.TextXAlignment.Center, font.display, WHITE)
	text(bigInner, "-", 470, 80, 40, 84, Enum.TextXAlignment.Center, font.display, WHITE)
	local bigAwayGoals = text(bigInner, "0", 515, 80, 80, 84, Enum.TextXAlignment.Center, font.display, WHITE)
	local bounceScales: { [string]: UIScale } = {}
	for side, label in { home = bigHomeGoals, away = bigAwayGoals } do
		local s = Instance.new("UIScale")
		s.Parent = label
		bounceScales[side] = s
	end
	image(bigInner, "match_score_big_minute", 476 - 108, 86 + 166 - 37, 216, 74).ZIndex = 3
	local bigMinute =
		text(bigInner, "0'", 476, 86 + 166, 200, 30, Enum.TextXAlignment.Center, font.display, NIGHT)
	local bigToken = 0

	-- `changed` = camp dont le chiffre vient de changer (but), sinon nil (coup d'envoi).
	local function showBigScore(changed: string?)
		if duelGroup.Visible then
			return -- jamais pendant un ralenti de décision
		end
		bigToken += 1
		local token = bigToken
		bigHomeGoals.Text, bigAwayGoals.Text = tostring(score.home), tostring(score.away)
		bigMinute.Text = minuteText.Text
		big.Position = UDim2.fromOffset(476, 86)
		big.GroupTransparency = 0
		bigScale.Scale = 0
		big.Visible = true
		scoreGroup.Visible = false
		-- 1. Pop 0 → 1,1 → 1 (Back Out) en 0,25 s.
		TweenService:Create(bigScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
		if changed and bounceScales[changed] then
			task.delay(0.4, function()
				local s = bounceScales[changed]
				local up = TweenService:Create(s, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Scale = 1.3 })
				up.Completed:Once(function()
					TweenService:Create(s, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1 }):Play()
				end)
				up:Play()
			end)
		end
		-- 2. Tenue jusqu'à 2,6 s ; 3. rétrécit vers le coin haut-gauche (Quad InOut, 0,5 s) ; 4. fondu vers le petit.
		task.delay(2.6, function()
			if token ~= bigToken then
				return
			end
			local unit = bigGroupScale.Scale
			local target = scoreGroup.AbsolutePosition + scoreGroup.AbsoluteSize / 2
			local origin = bigGroup.AbsolutePosition
			local goal = (target - origin) / math.max(unit, 0.01)
			TweenService:Create(big, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {
				Position = UDim2.fromOffset(goal.X, goal.Y),
			}):Play()
			TweenService
				:Create(bigScale, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {
					Scale = 0.35,
				})
				:Play()
			task.wait(0.4)
			if token ~= bigToken then
				return
			end
			setVisibleForMatch()
			TweenService:Create(big, TweenInfo.new(0.3), { GroupTransparency = 1 }):Play()
			task.wait(0.3)
			if token == bigToken then
				big.Visible = false
			end
		end)
	end

	MatchEvent.OnClientEvent:Connect(function(incoming: unknown)
		if type(incoming) ~= "table" then
			return
		end
		local event = incoming :: any
		if event.type == "start" then
			totalSteps = math.max(1, tonumber(event.actions) or 1)
			goalTarget = tonumber(event.goalTarget)
			ticks = 0
			score = { home = 0, away = 0 }
			homeCode.Text = shortName(event.home and event.home.name)
			awayCode.Text = shortName(event.away and event.away.name)
			bigHome.Text = ClubName.upper(tostring(event.home and event.home.name or ""))
			bigAway.Text = ClubName.upper(tostring(event.away and event.away.name or ""))
			updateScore()
			updateMinute()
			bigToken += 1
			big.Visible = false
			if not event.entrance then
				task.delay(0.8, showBigScore) -- sans entrée des joueurs (labo) : coup d'envoi tout de suite
			end
		elseif event.type == "kickoff" or event.type == "halftime_end" then
			showBigScore(nil)
		elseif event.type == "tick" or event.type == "shot" then
			-- Un pas de possession = un « tick », sauf quand il se termine par un tir (pas de tick) : on compte les deux.
			ticks += 1
			updateMinute()
		elseif event.type == "halftime" then
			ticks = math.floor(totalSteps / 2)
			updateMinute()
		elseif event.type == "end" then
			ticks = totalSteps
			updateMinute()
		elseif event.type == "goal" and type(event.score) == "table" then
			local before = score
			score = { home = tonumber(event.score.home) or 0, away = tonumber(event.score.away) or 0 }
			updateScore()
			showBigScore(
				if score.home ~= before.home then "home" elseif score.away ~= before.away then "away" else nil
			)
			-- But : la minute clignote (2 × 120 ms).
			task.spawn(function()
				for _ = 1, 2 do
					minuteText.TextTransparency = 1
					task.wait(0.12)
					minuteText.TextTransparency = 0
					task.wait(0.12)
				end
			end)
		end
	end)

	-- ─── Décision ─────────────────────────────────────────────────────────────────────────
	local payload: any = nil
	local options: { string } = {}
	local elapsed = 0
	local chosen: number? = nil

	-- Bulle d'aide de Lina au tout premier duel du match du tutoriel (le serveur envoie duelHint, une seule fois).
	local hintBubble = Instance.new("Frame")
	hintBubble.Name = "DuelHint"
	hintBubble.AnchorPoint = Vector2.new(0, 0.5)
	hintBubble.Position = UDim2.fromScale(0.02, 0.5)
	hintBubble.Size = UDim2.fromOffset(300, 0)
	hintBubble.AutomaticSize = Enum.AutomaticSize.Y
	hintBubble.BackgroundColor3 = NIGHT
	hintBubble.BackgroundTransparency = 0.05
	hintBubble.BorderSizePixel = 0
	hintBubble.Visible = false
	hintBubble.ZIndex = 20
	hintBubble.Parent = gui
	do
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = hintBubble
		local stroke = Instance.new("UIStroke")
		stroke.Color = ORANGE
		stroke.Thickness = 2
		stroke.Parent = hintBubble
		local pad = Instance.new("UIPadding")
		pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 10), UDim.new(0, 12)
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
		pad.Parent = hintBubble
		local list = Instance.new("UIListLayout")
		list.Padding = UDim.new(0, 6)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = hintBubble
		local who = Instance.new("TextLabel")
		who.BackgroundTransparency = 1
		who.Size = UDim2.new(1, 0, 0, 18)
		who.FontFace = font.title
		who.TextSize = 15
		who.TextColor3 = ORANGE
		who.TextXAlignment = Enum.TextXAlignment.Left
		who.Text = "LINA · MANAGER DU CLUB"
		who.LayoutOrder = 1
		who.ZIndex = 21
		who.Parent = hintBubble
		local body = Instance.new("TextLabel")
		body.Name = "Body"
		body.BackgroundTransparency = 1
		body.Size = UDim2.new(1, 0, 0, 0)
		body.AutomaticSize = Enum.AutomaticSize.Y
		body.FontFace = font.body
		body.TextSize = 17
		body.TextColor3 = WHITE
		body.TextWrapped = true
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.Text =
			"Duel : fiable, risqué ou technique ? Le fiable passe plus souvent, le risqué rapporte plus mais peut échouer, la super-technique frappe le plus fort."
		body.LayoutOrder = 2
		body.ZIndex = 21
		body.Parent = hintBubble
	end
	local hintToken = 0
	local function showDuelHint()
		hintToken += 1
		local token = hintToken
		hintBubble.Visible = true
		task.delay(9, function()
			if token == hintToken then
				hintBubble.Visible = false
			end
		end)
	end

	local function paint(entry: OptionButton, state: string)
		entry.button.Image = UIImages.get(("match_option_%s_%s"):format(entry.colorName, state)) or ""
	end

	local function close()
		payload = nil
		options = {}
		chosen = nil
		duelGroup.Visible = false
		optionGroup.Visible = false
		wheelGroup.Visible = false
	end

	local function send(action: string)
		if payload == nil then
			return
		end
		local attacking = payload.attackerSide == "home"
		MatchDecision:FireServer(
			payload.promptId,
			if attacking then action else nil,
			if attacking then nil else action
		)
	end

	local function choose(index: number)
		local entry = buttons[index]
		local action = options[index]
		if not entry or not action or payload == nil then
			return
		end
		-- On peut changer d'avis jusqu'à la fin du délai : seul le dernier choix compte.
		chosen = index
		for i, other in buttons do
			if other.option then
				paint(other, if i == index then "choisi" else "normal")
			end
		end
		entry.scale.Scale = 0.96
		tween(entry.scale, 0.12, { Scale = 1 })
		send(action)
	end

	for index, entry in buttons do
		entry.button.Activated:Connect(function()
			choose(index)
		end)
		entry.button.MouseEnter:Connect(function()
			if entry.option and chosen ~= index then
				paint(entry, "survol")
				tween(entry.scale, 0.09, { Scale = 1.04 })
			end
		end)
		entry.button.MouseLeave:Connect(function()
			if entry.option and chosen ~= index then
				paint(entry, "normal")
				tween(entry.scale, 0.09, { Scale = 1 })
			end
		end)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or payload == nil then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.One or key == Enum.KeyCode.ButtonX then
			choose(1)
		elseif key == Enum.KeyCode.Two or key == Enum.KeyCode.ButtonY then
			choose(2)
		elseif key == Enum.KeyCode.Three or key == Enum.KeyCode.ButtonB then
			choose(3)
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		if payload == nil then
			return
		end
		elapsed += dt
		local deadline = math.max(0.1, tonumber(payload.deadline) or 4)
		local left = math.clamp(1 - elapsed / deadline, 0, 1)
		fill.Size = UDim2.fromOffset(math.max(12, 870 * left), 20)
		fill.Visible = left > 0
		if elapsed >= deadline then
			close()
		end
	end)

	local function fillCard(
		card: Card,
		actor: any,
		opponent: any,
		teamColor: Color3,
		options_: { string },
		advantage: boolean
	)
		local style = if type(actor) == "table" then actor.style else nil
		local element = ELEMENT[style or ""] or ELEMENT.Power
		card.frame.ImageColor3 = teamColor
		card.elemTag.ImageColor3 = element.color
		card.elem.Text = element.label
		card.name.Text = if type(actor) == "table" then ClubName.upper(tostring(actor.name or "")) else ""
		local ok, power = pcall(function()
			local _, value = Interaction.bestOption(actor, options_ :: any, opponent.style)
			return value
		end)
		card.power.Text = if ok then tostring(math.floor((power :: number) + 0.5)) else "—"
		card.power.TextColor3 = if advantage then ORANGE else WHITE
		local mult = 1
		pcall(function()
			mult = Styles.getMultiplier(actor.style, opponent.style)
		end)
		card.multTag.Visible = mult ~= 1
		card.mult.Visible = mult ~= 1
		card.multTag.ImageColor3 = if mult > 1 then ORANGE else RED
		card.mult.Text = (if mult > 1 then "×1,25" else "×0,8")
	end

	MatchDecision.OnClientEvent:Connect(function(incoming: unknown)
		if type(incoming) ~= "table" then
			return
		end
		local p = incoming :: any
		if p.promptId == nil then
			return
		end
		payload = p
		elapsed = 0
		chosen = nil
		if p.duelHint == true then
			showDuelHint()
		end
		local attacking = p.attackerSide == "home"
		local list: { string } = {}
		for _, option in (if attacking then p.attackOptions else p.defenseOptions) or {} do
			if type(option) == "string" then
				table.insert(list, option)
			end
		end
		options = list

		-- Cartes : notre joueur à gauche (couleur domicile), l'adversaire à droite (couleur extérieur).
		local mine = if attacking then p.attacker else p.defender
		local theirs = if attacking then p.defender else p.attacker
		local myOptions = list
		local theirOptions = (if attacking then p.defenseOptions else p.attackOptions) or {}
		local myPower, theirPower = 0, 0
		pcall(function()
			_, myPower = Interaction.bestOption(mine, myOptions :: any, theirs.style)
			_, theirPower = Interaction.bestOption(theirs, theirOptions :: any, mine.style)
		end)
		fillCard(leftCard, mine, theirs, HOME, myOptions, myPower >= theirPower)
		fillCard(rightCard, theirs, mine, AWAY, theirOptions, theirPower > myPower)

		local usePad = UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled
		for index, entry in buttons do
			local option = list[index]
			entry.option = option
			entry.holder.Visible = option ~= nil
			if option then
				-- Maquette : 3 couleurs distinctes, toujours vert / rouge / bleu de gauche à droite.
				entry.colorName = ({ "vert", "rouge", "bleu" })[index] or OPTION_COLOR[option] or "bleu"
				paint(entry, "normal")
				entry.key.Text = (if usePad then KEYS_PAD else KEYS_PC)[index]
				entry.verb.Text = LABELS[option] or ClubName.upper(option)
				-- Verbes longs (PLONGEON, TIR PUISSANT) : réduits pour ne pas mordre sur le %.
				entry.verb.TextScaled = true
				if not entry.verb:FindFirstChildOfClass("UITextSizeConstraint") then
					local limit = Instance.new("UITextSizeConstraint")
					limit.MaxTextSize = 23
					limit.Parent = entry.verb
				end
				local rate = successRate(mine, option, theirs, theirOptions, attacking)
				entry.rate.Text = if rate then ("%d%%"):format(math.floor(rate * 100 + 0.5)) else ""
				entry.rate.TextColor3 = if rate and rate >= 0.5 then ORANGE else WHITE
			end
		end

		-- Entrées (spec § 6) : cartes 0,8 → 1 (180 ms, Back Out), VS 0 → 1 (140 ms), boutons +60 px (220 ms,
		-- décalés de 50 ms), barre pleine.
		duelGroup.Visible = true
		optionGroup.Visible = true
		wheelGroup.Visible = true
		for _, card in { leftCard, rightCard } do
			card.scale.Scale = 0.8
			tween(card.scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
		end
		vsScale.Scale = 0
		tween(vsScale, 0.14, { Scale = 1 })
		for index, entry in buttons do
			local base = UDim2.fromOffset(522 + (index - 1) * 294 - 460, 936 - 910)
			entry.holder.Position = base + UDim2.fromOffset(0, 60)
			task.delay((index - 1) * 0.05, function()
				tween(entry.holder, 0.22, { Position = base })
			end)
		end
		fill.Size = UDim2.fromOffset(870, 20)
	end)

	setVisibleForMatch()
end

return MatchDecisionUI
