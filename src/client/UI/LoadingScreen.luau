--!strict
-- Écran de chargement : affiché à l'arrivée (après l'intro pour un nouveau joueur), jusqu'à ce que
-- le bureau du coach soit prêt, puis fondu vers le bureau. Fond blanc pour enchaîner avec la fin de l'intro.

local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local color = Theme.Color
local font = Theme.Font

local TITLE_TEXT = "LEGENDARY ELEVEN" -- provisoire, en attendant le logo
local MIN_SECONDS = 2.5 -- le temps de lire l'astuce
local MAX_SECONDS = 15 -- on n'attend jamais plus longtemps

local TIPS = {
	"Astuce de Lina : à chaque duel, le vert est sûr, l'orange risqué, le noir lance une super-technique.",
	"Astuce de Lina : les victoires rapportent du Prestige pour recruter et de la Notoriété pour ta réputation.",
	"Astuce de Lina : la réputation débloque des recrues plus rares. Joue des matchs pour grimper !",
	"Astuce de Lina : ta composition se remplit seule, mais c'est toi qui choisis qui joue.",
	"Astuce de Lina : ton nom de famille donne des bonus. Tu peux le retirer depuis ta fiche de coach.",
}

export type Loading = {
	show: () -> (),
	hide: () -> (), -- masque tout de suite (laisse la place à l'intro)
	-- Attend que `isReady()` renvoie true (avec un minimum et un maximum), puis disparaît en fondu.
	finish: (isReady: () -> boolean, preload: { Instance }?) -> (),
}

local LoadingScreen = {}

function LoadingScreen.mount(playerGui: PlayerGui): Loading
	local gui = Instance.new("ScreenGui")
	gui.Name = "Loading"
	gui.DisplayOrder = 50
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local background = Instance.new("Frame")
	background.BorderSizePixel = 0
	background.BackgroundColor3 = color.white
	background.Size = UDim2.fromScale(1, 1)
	background.Active = true
	background.Parent = gui

	local column = Instance.new("Frame")
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(0.5, 0.5)
	column.Position = UDim2.fromScale(0.5, 0.5)
	column.Size = UDim2.fromOffset(520, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.Parent = background
	local scale = Instance.new("UIScale")
	scale.Parent = column
	local list = C.list(column, 14)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center

	local title = C.text({
		text = TITLE_TEXT,
		font = font.display,
		size = 56,
		color = color.ink,
		align = Enum.TextXAlignment.Center,
		order = 1,
		parent = column,
	})
	title.Rotation = -2
	C.rule(column, 2, color.lightning, 6)

	-- Barre de progression (jauge du carnet : cadre encre, remplissage éclair)
	local track = Instance.new("Frame")
	track.BorderSizePixel = 0
	track.BackgroundColor3 = color.paperShade
	track.Size = UDim2.new(1, 0, 0, 22)
	track.LayoutOrder = 3
	track.Parent = column
	C.stroke(track)
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = color.lightning
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = track

	local status = C.text({
		text = "CHARGEMENT DU BUREAU DU COACH…",
		font = font.typewriter,
		size = 14,
		color = color.pencil,
		align = Enum.TextXAlignment.Center,
		order = 4,
		parent = column,
	})
	local tip = C.text({
		text = "",
		font = font.hand,
		size = 22,
		color = color.ink,
		align = Enum.TextXAlignment.Center,
		order = 5,
		parent = column,
	})

	local function fit()
		local area = gui.AbsoluteSize
		if area.X > 0 then
			scale.Scale = math.min(1, area.X * 0.9 / 520)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	local function setProgress(ratio: number)
		TweenService:Create(fill, Theme.Tween.snap, { Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1) })
			:Play()
	end

	local function show()
		gui.Enabled = true
		background.BackgroundTransparency = 0
		for _, child in column:GetDescendants() do
			if child:IsA("TextLabel") then
				child.TextTransparency = 0
			end
		end
		tip.Text = TIPS[math.random(1, #TIPS)]
		setProgress(0)
	end

	local function finish(isReady: () -> boolean, preload: { Instance }?)
		local started = os.clock()
		if preload and #preload > 0 then
			task.spawn(function()
				pcall(ContentProvider.PreloadAsync, ContentProvider, preload)
			end)
		end
		-- Progression : avance avec le temps, se complète quand tout est prêt.
		while true do
			local elapsed = os.clock() - started
			local ready = isReady()
			if (ready and elapsed >= MIN_SECONDS) or elapsed >= MAX_SECONDS then
				break
			end
			setProgress(if ready then 0.9 else math.min(0.85, elapsed / MIN_SECONDS * 0.6))
			task.wait(0.1)
		end
		setProgress(1)
		status.Text = "C'EST PARTI, COACH !"
		task.wait(0.4)
		local fade = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(background, fade, { BackgroundTransparency = 1 }):Play()
		for _, child in column:GetDescendants() do
			if child:IsA("TextLabel") then
				TweenService:Create(child, fade, { TextTransparency = 1 }):Play()
			elseif child:IsA("Frame") then
				TweenService:Create(child, fade, { BackgroundTransparency = 1 }):Play()
			elseif child:IsA("UIStroke") then
				TweenService:Create(child, fade, { Transparency = 1 }):Play()
			end
		end
		task.wait(0.6)
		gui.Enabled = false
	end

	show()
	return {
		show = show,
		hide = function()
			gui.Enabled = false
		end,
		finish = finish,
	}
end

return LoadingScreen
