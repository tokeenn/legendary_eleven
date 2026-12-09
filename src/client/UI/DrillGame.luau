--!strict
-- Mini-jeu d'un atelier d'entraînement (quête « Les ateliers du carnet », MSG-014-CODE).
-- Un seul geste : taper (clic, toucher, Espace, bouton A) quand l'anneau qui se resserre atteint la cible. Moins de 20 s,
-- rythme fixe (Config/TrainingDrills), aucun hasard, aucun PV qui fait échouer.
-- L'écran ne décide de rien : il note les instants de tap et les rend au serveur, qui recalcule le score
-- (TrainingDrills.score) et valide l'atelier. Le score affiché pendant le jeu n'est qu'un retour visuel.
-- Visuel MINIMAL fait de Slice9 (découpes de Design : qb_detail, boutons, barre) et de Theme : la refonte visuelle des
-- ateliers viendra de Design (INFO-DESIGN-HUBS-ENTRAINEMENT).

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local PlayerStats = require(Config:WaitForChild("PlayerStats"))
local TrainingDrills = require(Config:WaitForChild("TrainingDrills"))

local Theme = require(script.Parent:WaitForChild("Theme"))
local S = require(script.Parent:WaitForChild("Slice9"))

local DrillGame = {}

export type Deps = {
	start: (drillId: string) -> any, -- StartDrillGame -> { ok, duration?, error? }
	submit: (drillId: string, taps: { number }) -> any, -- SubmitDrillGame -> { ok, score?, max?, target?, best?, passed?, error? }
	notify: (message: string, isError: boolean?) -> (),
}

export type Handle = {
	open: (drillId: string) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	onClosed: (callback: () -> ()) -> (),
}

local ERRORS: { [string]: string } = {
	locked = "Les ateliers ne sont pas encore ouverts.",
	not_at_drill = "Reste dans la zone de l'atelier.",
	cooldown = "",
	invalid = "Demande refusée, réessaie.",
	no_run = "La partie n'a pas démarré, réessaie.",
	too_early = "Rendu trop tôt, réessaie.",
	expired = "Temps écoulé, réessaie.",
}

local PANEL_POS = Vector2.new(560, 200)
local PANEL_SIZE = Vector2.new(800, 680)
local STAGE_CENTER = Vector2.new(400, 330)
local TARGET_SIZE = 130 -- px : cible fixe au centre
local RING_FAR = 2.4 -- taille de l'anneau annoncé, en multiples de la cible, au moment où il apparaît

type State = "intro" | "starting" | "play" | "submitting" | "result"

local function circle(parent: Instance, size: number, strokeColor: Color3, thickness: number): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromOffset(STAGE_CENTER.X, STAGE_CENTER.Y)
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = strokeColor
	stroke.Thickness = thickness
	stroke.Parent = frame
	return frame
end

function DrillGame.mount(playerGui: PlayerGui, deps: Deps): Handle
	local gui = Instance.new("ScreenGui")
	gui.Name = "DrillGame"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local veil = Instance.new("TextButton") -- avale les clics : rien ne se passe derrière le mini-jeu
	veil.Name = "Veil"
	veil.Text = ""
	veil.AutoButtonColor = false
	veil.BackgroundColor3 = Theme.Color.abyss
	veil.BackgroundTransparency = 0.35
	veil.BorderSizePixel = 0
	veil.Size = UDim2.fromScale(1, 1)
	veil.Parent = gui

	local design = S.canvas(gui)
	local panel = S.panel(design, "qb_detail", PANEL_POS, PANEL_SIZE, 2)
	panel.Name = "Panel"

	local title =
		S.text(panel, "", Vector2.new(48, 30), Vector2.new(704, 60), Theme.Font.title, 44, Theme.Color.white)
	title.ZIndex = 4
	local subtitle =
		S.text(panel, "", Vector2.new(48, 92), Vector2.new(704, 36), Theme.Font.ui, 24, Theme.Color.dim)
	subtitle.ZIndex = 4
	local body =
		S.text(panel, "", Vector2.new(48, 150), Vector2.new(704, 330), Theme.Font.body, 30, Theme.Color.white)
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.ZIndex = 4

	-- Scène de jeu : cible fixe, anneaux annoncés, note du dernier tap, score courant, zone de tap.
	local stage = Instance.new("TextButton")
	stage.Name = "Stage"
	stage.Text = ""
	stage.AutoButtonColor = false
	stage.BackgroundTransparency = 1
	stage.Position = UDim2.fromOffset(0, 140)
	stage.Size = UDim2.fromOffset(PANEL_SIZE.X, 380)
	stage.ZIndex = 5
	stage.Visible = false
	stage.Parent = panel
	local targetRing = circle(stage, TARGET_SIZE, Theme.Color.white, 6)
	targetRing.Position = UDim2.fromOffset(STAGE_CENTER.X, STAGE_CENTER.Y - 140)
	local targetFill = Instance.new("Frame")
	targetFill.AnchorPoint = Vector2.new(0.5, 0.5)
	targetFill.Position = UDim2.fromScale(0.5, 0.5)
	targetFill.Size = UDim2.fromOffset(TARGET_SIZE - 24, TARGET_SIZE - 24)
	targetFill.BackgroundColor3 = Theme.Color.cyan
	targetFill.BackgroundTransparency = 0.7
	targetFill.BorderSizePixel = 0
	targetFill.Parent = targetRing
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = targetFill
	local gradeLabel = S.text(
		stage,
		"",
		Vector2.new(150, 4),
		Vector2.new(500, 56),
		Theme.Font.title,
		44,
		Theme.Color.yellow,
		Enum.TextXAlignment.Center,
		7
	)
	local scoreLabel = S.text(
		stage,
		"",
		Vector2.new(48, 320),
		Vector2.new(704, 44),
		Theme.Font.ui,
		28,
		Theme.Color.white,
		Enum.TextXAlignment.Center,
		7
	)
	local hint = S.text(
		stage,
		"TAPE QUAND L'ANNEAU ATTEINT LE CERCLE",
		Vector2.new(48, 280),
		Vector2.new(704, 36),
		Theme.Font.ui,
		22,
		Theme.Color.dim,
		Enum.TextXAlignment.Center,
		7
	)
	hint.Name = "Hint"

	local barTrack = S.panel(panel, "bar_track", Vector2.new(60, 548), Vector2.new(680, 14), 4)
	barTrack.Visible = false
	local barFill = S.panel(barTrack, "bar_fill", Vector2.new(0, 0), Vector2.new(680, 14), 5)
	barFill.Size = UDim2.fromScale(0, 1)

	local primary = S.button(
		panel,
		"btn_yellow",
		"COMMENCER",
		Vector2.new(120, 568),
		Vector2.new(260, 76),
		Theme.Color.night,
		32
	)
	local secondary = S.button(
		panel,
		"btn_navy",
		"FERMER",
		Vector2.new(420, 568),
		Vector2.new(260, 76),
		Theme.Color.white,
		32
	)

	local state: State = "intro"
	local isOpen = false
	local drill: TrainingDrills.Drill? = nil
	local session = 0 -- invalide les rappels d'une partie abandonnée
	local startedAt = 0
	local duration = 0
	local taps: { number } = {}
	local matched: { boolean } = {}
	local markers: { Frame } = {}
	local gradeUntil = 0
	local updateConnection: RBXScriptConnection? = nil
	local closedCallback: (() -> ())? = nil
	local finish: () -> ()

	local function setButtons(primaryText: string?, secondaryText: string?)
		primary.Visible = primaryText ~= nil
		secondary.Visible = secondaryText ~= nil
		if primaryText then
			local label = primary:FindFirstChildOfClass("TextLabel")
			if label then
				label.Text = primaryText
			end
		end
		if secondaryText then
			local label = secondary:FindFirstChildOfClass("TextLabel")
			if label then
				label.Text = secondaryText
			end
		end
	end

	local function clearMarkers()
		for _, marker in markers do
			marker:Destroy()
		end
		table.clear(markers)
	end

	local function stopPlay()
		if updateConnection then
			updateConnection:Disconnect()
			updateConnection = nil
		end
		ContextActionService:UnbindAction("DrillTap")
		stage.Visible = false
		barTrack.Visible = false
		clearMarkers()
	end

	local function showGrade(text: string, tint: Color3)
		gradeLabel.Text = text
		gradeLabel.TextColor3 = tint
		gradeUntil = os.clock() + 0.6
	end

	local function showIntro()
		local current = drill
		if not current then
			return
		end
		state = "intro"
		stopPlay()
		title.Text = S.upper(current.displayName)
		subtitle.Text = S.upper(PlayerStats.DISPLAY_NAME[current.stat])
		body.Visible = true
		body.Text = current.description
			.. `\n\nUne cible = un tap au bon moment. Réussis au moins {current.targetScore} points sur {TrainingDrills.maxScore(
				current
			)}. Pas de hasard, pas d'échec : rejoue autant que tu veux.`
		setButtons("COMMENCER", "FERMER")
	end

	local function onTap()
		local current = drill
		if state ~= "play" or not current then
			return
		end
		local game = TrainingDrills.GAME
		if #taps >= #current.rhythm + game.maxExtraTaps then
			return
		end
		local t = os.clock() - startedAt
		table.insert(taps, t)
		-- Retour visuel : même règle que le serveur (cible libre la plus proche dans la fenêtre « ok »).
		local bestIndex, bestDelta = 0, game.okWindow
		for index, beat in current.rhythm do
			local delta = math.abs(t - beat)
			if not matched[index] and delta <= bestDelta then
				bestIndex, bestDelta = index, delta
			end
		end
		if bestIndex > 0 then
			matched[bestIndex] = true
			markers[bestIndex].Visible = false
			if bestDelta <= game.perfectWindow then
				showGrade("PARFAIT !", Theme.Color.yellow)
			elseif bestDelta <= game.goodWindow then
				showGrade("BIEN", Theme.Color.cyan)
			else
				showGrade("OK", Theme.Color.white)
			end
		else
			showGrade("RATÉ", Theme.Color.dim)
		end
		local running = TrainingDrills.score(current, taps)
		scoreLabel.Text =
			`SCORE {running} / {TrainingDrills.maxScore(current)} · CIBLE {current.targetScore}`
		targetFill.BackgroundTransparency = 0.2
		Theme.tween(
			targetFill,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 0.7 }
		)
	end

	local function update()
		local current = drill
		if state ~= "play" or not current then
			return
		end
		local game = TrainingDrills.GAME
		local t = os.clock() - startedAt
		barFill.Size = UDim2.fromScale(math.clamp(t / duration, 0, 1), 1)
		for index, beat in current.rhythm do
			local marker = markers[index]
			local remaining = beat - t
			if matched[index] or remaining > game.approach or remaining < -game.okWindow then
				marker.Visible = false
			else
				local ratio = math.clamp(remaining / game.approach, 0, 1)
				local size = TARGET_SIZE * (1 + (RING_FAR - 1) * ratio)
				marker.Visible = true
				marker.Size = UDim2.fromOffset(size, size)
			end
		end
		if gradeUntil > 0 and os.clock() > gradeUntil then
			gradeUntil = 0
			gradeLabel.Text = ""
		end
		if t >= duration then
			finish()
		end
	end

	local function beginPlay(length: number)
		local current = drill
		if not current then
			return
		end
		state = "play"
		duration = length
		table.clear(taps)
		table.clear(matched)
		clearMarkers()
		for index = 1, #current.rhythm do
			matched[index] = false
			local marker = circle(stage, TARGET_SIZE, current.color, 5)
			marker.Position = UDim2.fromOffset(STAGE_CENTER.X, STAGE_CENTER.Y - 140)
			marker.Visible = false
			markers[index] = marker
		end
		body.Visible = false
		stage.Visible = true
		barTrack.Visible = true
		barFill.Size = UDim2.fromScale(0, 1)
		gradeLabel.Text = ""
		hint.Visible = true
		scoreLabel.Text = `SCORE 0 / {TrainingDrills.maxScore(current)} · CIBLE {current.targetScore}`
		setButtons(nil, "ABANDONNER")
		ContextActionService:BindActionAtPriority("DrillTap", function(_name, inputState, _input)
			if inputState == Enum.UserInputState.Begin then
				onTap()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
		startedAt = os.clock()
		updateConnection = RunService.RenderStepped:Connect(update)
	end

	local function showResult(result: any)
		local current = drill
		if not current then
			return
		end
		state = "result"
		stopPlay()
		body.Visible = true
		if type(result) == "table" and result.ok == true then
			local passed = result.passed == true
			title.Text = if passed then "ATELIER VALIDÉ !" else "PAS ENCORE"
			subtitle.Text = S.upper(current.displayName)
			body.Text = `Score : {result.score} sur {result.max}.\nCible : {result.target}. Meilleur score : {result.best}.`
				.. (
					if passed
						then "\n\nBravo, cet atelier est validé."
						else "\n\nRejoue : le rythme est toujours le même."
				)
		else
			local code = if type(result) == "table" then tostring(result.error) else "invalid"
			title.Text = "SCORE NON VALIDÉ"
			subtitle.Text = S.upper(current.displayName)
			body.Text = ERRORS[code] or "Réessaie."
		end
		setButtons("REJOUER", "FERMER")
	end

	finish = function()
		local current = drill
		if state ~= "play" or not current then
			return
		end
		state = "submitting"
		stopPlay()
		title.Text = "VÉRIFICATION…"
		body.Visible = true
		body.Text = "Le score est validé par le serveur."
		setButtons(nil, nil)
		local mySession = session
		local sent = table.clone(taps)
		task.spawn(function()
			local ok, result = pcall(deps.submit, current.id, sent)
			if mySession ~= session or not isOpen then
				return
			end
			showResult(if ok then result else { ok = false, error = "invalid" })
		end)
	end

	local function startGame()
		local current = drill
		if not current or state == "starting" or state == "submitting" then
			return
		end
		state = "starting"
		setButtons(nil, nil)
		local mySession = session
		task.spawn(function()
			local ok, result = pcall(deps.start, current.id)
			if mySession ~= session or not isOpen then
				return
			end
			if ok and type(result) == "table" and result.ok == true then
				beginPlay(tonumber(result.duration) or TrainingDrills.duration(current))
			else
				local code = if ok and type(result) == "table" then tostring(result.error) else "invalid"
				local message = ERRORS[code]
				if message and message ~= "" then
					deps.notify(message, true)
				end
				showIntro()
			end
		end)
	end

	local function close()
		if not isOpen then
			return
		end
		isOpen = false
		session += 1
		stopPlay()
		gui.Enabled = false
		local callback = closedCallback
		if callback then
			callback()
		end
	end

	-- Tap souris / tactile sur la scène.
	stage.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			onTap()
		end
	end)
	primary.Activated:Connect(function()
		if state == "intro" or state == "result" then
			startGame()
		end
	end)
	secondary.Activated:Connect(close)

	local handle: Handle = {
		open = function(drillId: string)
			local found = TrainingDrills.get(drillId)
			if not found or isOpen then
				return
			end
			drill = found
			isOpen = true
			session += 1
			gui.Enabled = true
			showIntro()
		end,
		close = close,
		isOpen = function()
			return isOpen
		end,
		onClosed = function(callback: () -> ())
			closedCallback = callback
		end,
	}
	return handle
end

return DrillGame
