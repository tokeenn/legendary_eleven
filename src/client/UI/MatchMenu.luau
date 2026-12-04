--!strict
-- Menu de la station Match (STORY-001) : match rapide 4 contre 4 ou match d'histoire 11 contre 11.
-- DA Arène (Theme / Components) : voile, carte nuit, deux blocs de choix, boutons physiques.
-- Le menu ne décide de rien : il envoie une intention (mode + équipe) au client principal ; le serveur reste
-- autoritaire (station, composition, niveau d'équipe).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Teams = require(Config:WaitForChild("Teams"))
local UIImages = require(Config:WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetRoster = Remotes:WaitForChild("GetRoster") :: RemoteFunction

local color = Theme.Color
local font = Theme.Font

local CARD_W = 824
local CARD_H = 484
local CHOICE_W = 374
local CHOICE_H = 352
local GAP = 20
local BUTTON_H = 62
local BUTTON_Y = CHOICE_H - 18 - (BUTTON_H + 6)
local VICTORY = Theme.Accent.cible -- vert « cible » de l'accent Arène

local MatchMenu = {}

export type PlayMode = "official" | "story"

export type Menu = {
	open: (profile: any) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	onPlay: (callback: (mode: PlayMode, teamId: string?) -> ()) -> (),
	onClosed: (callback: () -> ()) -> (),
}

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

local function label(
	parent: Instance,
	text: string,
	textFont: Font,
	size: number,
	textColor: Color3,
	position: Vector2,
	width: number,
	height: number
): TextLabel
	local l = C.text({ text = text, font = textFont, size = size, color = textColor, parent = parent })
	l.AutomaticSize = Enum.AutomaticSize.None
	l.Position = UDim2.fromOffset(position.X, position.Y)
	l.Size = UDim2.fromOffset(width, height)
	l.TextYAlignment = Enum.TextYAlignment.Top
	return l
end

-- Niveau de l'équipe = moyenne des 11 titulaires, arrondie au plus proche (même calcul que le serveur).
-- Renvoie (niveau?, titulaires résolus, effectif lisible). Sans les 11 titulaires, le niveau est nil.
local function teamLevel(profile: any): (number?, number, boolean)
	local slots = if profile and type(profile.lineups) == "table" then (profile.lineups :: any).full else nil
	if type(slots) ~= "table" then
		return nil, 0, true
	end
	local ok, result = pcall(GetRoster.InvokeServer, GetRoster)
	if not ok or type(result) ~= "table" then
		return nil, 0, false
	end
	local levels: { [string]: number } = {}
	for _, raw in result do
		if type(raw) == "table" and type(raw.uid) == "string" then
			levels[raw.uid] = tonumber(raw.level) or 1
		end
	end
	local total, count = 0, 0
	for index = 1, 11 do
		local uid = slots[index]
		local level = if type(uid) == "string" then levels[uid] else nil
		if level then
			total += level
			count += 1
		end
	end
	if count < 11 then
		return nil, count, true
	end
	return math.max(1, math.floor(total / count + 0.5)), count, true
end

function MatchMenu.mount(playerGui: PlayerGui): Menu
	local gui = Instance.new("ScreenGui")
	gui.Name = "MatchMenu"
	gui.DisplayOrder = 14
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local veil = frame(gui, {
		Name = "Veil",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.abyss,
		BackgroundTransparency = Theme.WINDOW_VEIL,
		Active = true,
	})

	local dismiss = Instance.new("TextButton")
	dismiss.Name = "Dismiss"
	dismiss.Text = ""
	dismiss.AutoButtonColor = false
	dismiss.BackgroundTransparency = 1
	dismiss.Size = UDim2.fromScale(1, 1)
	dismiss.ZIndex = 1
	dismiss.Parent = veil

	local card = frame(veil, {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.03,
		ZIndex = 2,
	})
	C.corner(card, Theme.CORNER)
	C.stroke(card, color.white, 1.5).Transparency = 0.3
	local scale = Instance.new("UIScale")
	scale.Parent = card
	local function fit()
		local area = gui.AbsoluteSize
		if area.X <= 0 or area.Y <= 0 then
			return
		end
		local wanted = math.min(1, area.X * 0.96 / CARD_W, area.Y * 0.92 / CARD_H)
		if math.abs(wanted - scale.Scale) > 0.002 then
			scale.Scale = wanted
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

	local body = frame(card, {
		Name = "Body",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		ZIndex = 2,
	})
	C.padding(body, 28, 22)
	C.list(body, 14)

	-- ─── En-tête ───────────────────────────────────────────────────────────
	local header = frame(body, {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 58),
		LayoutOrder = 1,
		ZIndex = 2,
	})
	local title = label(header, "MATCH", font.title, 34, color.white, Vector2.new(0, 0), 600, 40)
	title.ZIndex = 3
	local subtitle = label(
		header,
		"Choisis ton rendez-vous, coach.",
		font.subtitle,
		16,
		color.cyan,
		Vector2.new(0, 38),
		600,
		20
	)
	subtitle.ZIndex = 3
	local closeButton = C.closeButton(card)
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.new(1, -18, 0, 16)
	closeButton.ZIndex = 6

	local rule = C.rule(body, 2, color.cyan, 2)
	rule.ZIndex = 2

	-- ─── Deux choix ────────────────────────────────────────────────────────
	local row = frame(body, {
		Name = "Choices",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CHOICE_W * 2 + GAP, CHOICE_H),
		LayoutOrder = 3,
		ZIndex = 2,
	})
	C.list(row, GAP, true)

	local innerW = CHOICE_W - 36

	-- Bloc « MATCH RAPIDE » (cyan).
	local fastHolder, fastContent = (function(): (Frame, Frame)
		local holder = frame(row, {
			Name = "Fast",
			BackgroundColor3 = color.nightLight,
			Size = UDim2.fromOffset(CHOICE_W, CHOICE_H),
			ZIndex = 3,
		})
		C.corner(holder, Theme.CORNER_CARD)
		C.stroke(holder, color.cyan, 1.5).Transparency = 0.4
		frame(holder, { BackgroundColor3 = color.cyan, Size = UDim2.new(1, 0, 0, 6), ZIndex = 4 })
		local content = frame(holder, {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(18, 20),
			Size = UDim2.fromOffset(innerW, CHOICE_H - 40),
			ZIndex = 4,
		})
		return holder, content
	end)()
	fastHolder.LayoutOrder = 1
	C.icon(fastContent, "match_quick", 32, { position = UDim2.fromOffset(0, -3) }).ZIndex = 4
	label(fastContent, "MATCH RAPIDE", font.ui, 20, color.white, Vector2.new(40, 0), innerW - 40, 26)
	label(
		fastContent,
		"Ton équipe affronte une sélection aléatoire en 4 contre 4. Sans enjeu d'histoire : idéal pour gagner du Prestige et tester tes tactiques.",
		font.body,
		13,
		color.dim,
		Vector2.new(0, 44),
		innerW,
		110
	)
	local fastButton = C.pressButton(
		fastHolder,
		Vector2.new(innerW - math.floor(BUTTON_H * Theme.SKEW), BUTTON_H),
		color.cyan,
		color.cyanDeep,
		"JOUER"
	)
	fastButton.frame.LayoutOrder = 0
	fastButton.frame.Position = UDim2.fromOffset(18, BUTTON_Y)
	fastButton.frame.ZIndex = 5
	fastButton.setCost("4 CONTRE 4")

	-- Bloc « HISTOIRE » (jaune) : prochaine équipe de l'arc, niveau requis, comparaison avec l'équipe.
	local storyHolder, storyContent = (function(): (Frame, Frame)
		local holder = frame(row, {
			Name = "Story",
			BackgroundColor3 = color.nightLight,
			Size = UDim2.fromOffset(CHOICE_W, CHOICE_H),
			ZIndex = 3,
		})
		C.corner(holder, Theme.CORNER_CARD)
		C.stroke(holder, color.yellow, 1.5).Transparency = 0.4
		frame(holder, { BackgroundColor3 = color.yellow, Size = UDim2.new(1, 0, 0, 6), ZIndex = 4 })
		local content = frame(holder, {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(18, 20),
			Size = UDim2.fromOffset(innerW, CHOICE_H - 40),
			ZIndex = 4,
		})
		return holder, content
	end)()
	storyHolder.LayoutOrder = 2
	C.icon(storyContent, "match_story", 32, { position = UDim2.fromOffset(0, -3) }).ZIndex = 4
	label(storyContent, "HISTOIRE", font.ui, 20, color.white, Vector2.new(40, 0), innerW - 40, 26)
	local arcTag = C.tag(storyContent, "ARC 1", 0)
	arcTag.AnchorPoint = Vector2.new(1, 0)
	arcTag.Position = UDim2.new(1, 0, 0, 0)
	arcTag.ZIndex = 5
	local teamName = label(storyContent, "", font.ui, 16, color.white, Vector2.new(0, 34), innerW - 72, 40)
	local teamTheme = label(storyContent, "", font.body, 13, color.dim, Vector2.new(0, 78), innerW - 72, 56)
	-- Écusson de l'équipe adverse (v2, 64 px) à droite du nom.
	local teamCrest = Instance.new("ImageLabel")
	teamCrest.Name = "TeamCrest"
	teamCrest.BackgroundTransparency = 1
	teamCrest.AnchorPoint = Vector2.new(1, 0)
	teamCrest.Position = UDim2.new(1, 0, 0, 34)
	teamCrest.Size = UDim2.fromOffset(64, 64)
	teamCrest.ScaleType = Enum.ScaleType.Fit
	teamCrest.Visible = false
	teamCrest.ZIndex = 4
	teamCrest.Parent = storyContent
	local badgeRow = frame(storyContent, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 140),
		Size = UDim2.fromOffset(innerW, 26),
		ZIndex = 4,
	})
	C.list(badgeRow, 8, true)
	local reqTag = C.tag(badgeRow, "", 1)
	reqTag.ZIndex = 5
	local bossTag = C.tag(badgeRow, "BOSS", 2)
	bossTag.BackgroundColor3 = color.red
	bossTag.TextColor3 = color.white
	bossTag.Visible = false
	bossTag.ZIndex = 5
	local levelLine = label(storyContent, "", font.body, 13, color.dim, Vector2.new(0, 174), innerW, 20)
	local verdict = label(storyContent, "", font.ui, 14, color.dim, Vector2.new(0, 198), innerW, 24)
	local storyButton = C.pressButton(
		storyHolder,
		Vector2.new(innerW - math.floor(BUTTON_H * Theme.SKEW), BUTTON_H),
		color.yellow,
		color.yellowDeep,
		"HISTOIRE"
	)
	storyButton.frame.Position = UDim2.fromOffset(18, BUTTON_Y)
	storyButton.frame.ZIndex = 5
	storyButton.setCost("11 CONTRE 11")

	-- ─── État ──────────────────────────────────────────────────────────────
	local nextTeam: Teams.Team? = nil
	local currentLevel: number? = nil
	local resolved = 0
	local loaded = true
	local checking = true
	local openToken = 0
	local playCallbacks: { (PlayMode, string?) -> () } = {}
	local closedCallbacks: { () -> () } = {}

	local function renderTeam()
		local team = nextTeam
		if not team then
			teamName.Text = "ARC 1 TERMINÉ"
			teamTheme.Text =
				"Toutes les équipes de l'histoire sont battues. En attendant l'arc 2, joue des matchs rapides."
			teamCrest.Visible = false
			badgeRow.Visible = false
			levelLine.Text = ""
			verdict.Text = "BRAVO, COACH !"
			verdict.TextColor3 = color.cyan
			storyButton.setAction("TERMINÉ")
			storyButton.setCost("")
			storyButton.setEnabled(false)
			return
		end
		local required = team.levelMin or 1
		local maxLevel = team.levelMax or required
		teamName.Text = team.displayName
		teamTheme.Text = team.theme
		local crestId = if team.crest then UIImages.get(team.crest) else nil
		teamCrest.Image = crestId or ""
		teamCrest.Visible = crestId ~= nil
		reqTag.Text = ("NIVEAU REQUIS %d–%d"):format(required, maxLevel)
		badgeRow.Visible = true
		bossTag.Visible = team.isBoss
		storyButton.setEnabled(true)
		storyButton.setAction("HISTOIRE")
		storyButton.setCost("11 CONTRE 11")
	end

	local function renderLevel()
		local team = nextTeam
		if not team then
			return
		end
		if checking then
			levelLine.Text = "TON ÉQUIPE : CALCUL DU NIVEAU…"
			levelLine.TextColor3 = color.dim
			verdict.Text = ""
			return
		end
		if not loaded then
			levelLine.Text = "TON ÉQUIPE : NIVEAU INDISPONIBLE"
			levelLine.TextColor3 = color.dim
			verdict.Text = "RÉESSAIE PLUS TARD"
			verdict.TextColor3 = color.dim
			return
		end
		if currentLevel == nil then
			levelLine.Text = ("COMPOSITION INCOMPLÈTE : %d / 11 TITULAIRES"):format(resolved)
			levelLine.TextColor3 = color.red
			verdict.Text = "COMPLÈTE TON EFFECTIF"
			verdict.TextColor3 = color.red
			return
		end
		local required = team.levelMin or 1
		levelLine.Text = ("TON ÉQUIPE : NIVEAU %d"):format(currentLevel)
		levelLine.TextColor3 = color.white
		if currentLevel >= required then
			verdict.Text = "PRÊT À AFFRONTER"
			verdict.TextColor3 = VICTORY
		else
			verdict.Text = ("NIVEAU INSUFFISANT : IL MANQUE %d"):format(required - currentLevel)
			verdict.TextColor3 = color.red
		end
	end

	local function close()
		if not gui.Enabled then
			return
		end
		openToken += 1
		gui.Enabled = false
		for _, callback in closedCallbacks do
			task.spawn(callback)
		end
	end

	local Menu: Menu = {
		open = function(profile: any)
			local id = if profile and type(profile.nextStoryTeam) == "string"
				then profile.nextStoryTeam
				else nil
			nextTeam = if id then Teams.get(id) else nil
			currentLevel = nil
			resolved = 0
			loaded = true
			checking = true
			renderTeam()
			renderLevel()
			openToken += 1
			local token = openToken
			gui.Enabled = true
			fit()
			task.spawn(function()
				local level, count, ok = teamLevel(profile)
				if token ~= openToken or not gui.Enabled then
					return
				end
				currentLevel, resolved, loaded = level, count, ok
				checking = false
				renderLevel()
			end)
		end,
		close = close,
		isOpen = function()
			return gui.Enabled
		end,
		onPlay = function(callback)
			table.insert(playCallbacks, callback)
		end,
		onClosed = function(callback)
			table.insert(closedCallbacks, callback)
		end,
	}

	fastButton.button.Activated:Connect(function()
		if not fastButton.button.Active then
			return
		end
		close()
		for _, callback in playCallbacks do
			task.spawn(callback, "official", nil)
		end
	end)
	storyButton.button.Activated:Connect(function()
		if not storyButton.button.Active or not nextTeam then
			return
		end
		local id = nextTeam.id
		close()
		for _, callback in playCallbacks do
			task.spawn(callback, "story", id)
		end
	end)
	closeButton.Activated:Connect(close)
	dismiss.Activated:Connect(close)

	return Menu
end

return MatchMenu
