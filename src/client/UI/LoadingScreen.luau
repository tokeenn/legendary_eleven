--!strict
-- Écran de chargement (UI-015, spec assets/blender/PROMPT_Studio_Logo_Intro.md § 4).
-- Logo Legends Eleven assemblé (`UI/LogoAssembly`) sur l'un des 3 fonds (Sakura / Énergie / Stade, tiré au hasard),
-- barre ancrée en bas : astuce, « CHARGEMENT », pourcentage, 20 segments cyan et toupie.
-- Pas de canevas fixe (ART-004) : le fond couvre l'écran, le logo est placé en échelle, la barre a un UIScale
-- clamp(hauteur / 720 ; 0,6 ; 1,5).

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)
local LogoAssembly = require(script.Parent.LogoAssembly)
local LogoRig = require(script.Parent.LogoRigData) :: any

local color = Theme.Color
local font = Theme.Font

local MIN_SECONDS = math.max(2.5, (LogoRig.duration :: number) or 4.875) -- laisse le logo finir de s'assembler
local MAX_SECONDS = 15 -- on n'attend jamais plus longtemps
local SEGMENTS = 20
local BAR_W, BAR_H = 1280, 122
local LOGO_RATIO = 1.4022

local CYAN = Color3.fromHex("2EE6FF")
local ORANGE = Color3.fromHex("FF8A1F")
local BAR_COLOR = Color3.fromHex("0B1430")
local ASTUCE_COLOR = Color3.fromHex("0A1024")

-- Placement du logo par fond (spec § 4.2) : centre et largeur en fractions de l'écran.
-- Fonds HD : 3 × 2 tuiles par fond (`loading_<fond>_r<r>c<c>`, spec § 7).
local BACKGROUNDS = {
	{ key = "sakura", position = Vector2.new(0.4641, 0.3415), width = 0.5921 },
	{ key = "energie", position = Vector2.new(0.7308, 0.3701), width = 0.4500 },
	{ key = "stade", position = Vector2.new(0.4951, 0.3531), width = 0.6158 },
}

local TIPS = {
	"Astuce de Lina : à chaque duel, le vert est sûr, l'orange risqué, le noir lance une super-technique.",
	"Astuce de Lina : les victoires rapportent du Prestige pour recruter et de la Notoriété pour ta réputation.",
	"Astuce de Lina : la réputation débloque des recrues plus rares. Joue des matchs pour grimper !",
	"Astuce de Lina : ta composition se remplit seule, mais c'est toi qui choisis qui joue.",
	"Astuce de Lina : ton nom de famille donne des bonus. Tu peux le retirer depuis ta fiche de coach.",
	"Les recrues Légendaires ont 4 étoiles : la lueur du tunnel prend leur couleur avant la sortie.",
	"Un tir lancé après trois passes réussies gagne un bonus de puissance.",
	"Le pack Tournoi est le seul où la rareté Secret peut sortir.",
}

export type Loading = {
	show: () -> (),
	hide: () -> (), -- masque tout de suite (laisse la place à l'intro)
	-- Attend que `isReady()` renvoie true (avec un minimum et un maximum), puis disparaît en fondu.
	finish: (isReady: () -> boolean, preload: { Instance }?) -> (),
}

type Logo = {
	frame: GuiObject,
	play: () -> (),
}

local LoadingScreen = {}

-- Logo : assemblage animé si les planches sont téléversées ; sinon image fixe `logo_main` (ratio 1,263) ou texte.
local function makeLogo(parent: Instance): Logo
	local sheetA = UIImages.get("logo_sheet_a")
	local sheetB = UIImages.get("logo_sheet_b")
	local sheetC = UIImages.get("logo_sheet_c")
	local glow = UIImages.get("sprite_glow")
	if sheetA and sheetB and sheetC and glow then
		local assembly = LogoAssembly.create(parent, {
			sheets = { LogoSheet_A = sheetA, LogoSheet_B = sheetB, LogoSheet_C = sheetC },
			glow = glow,
		})
		assembly.frame.ZIndex = 5
		return {
			frame = assembly.frame,
			play = function()
				if Theme.reducedMotion then
					assembly.showFinal()
				else
					assembly.play()
				end
			end,
		}
	end

	local holder = Instance.new("Frame")
	holder.Name = "Logo"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.ZIndex = 5
	holder.Parent = parent
	local main = UIImages.get("logo_main")
	if main then
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.ScaleType = Enum.ScaleType.Fit
		image.Image = main
		image.ZIndex = 5
		image.Parent = holder
		local ratio = Instance.new("UIAspectRatioConstraint")
		ratio.AspectRatio = 1.263
		ratio.DominantAxis = Enum.DominantAxis.Width
		ratio.Parent = image
	else
		local label = C.text({
			text = "LEGENDS ELEVEN",
			font = font.title,
			size = 64,
			color = color.white,
			align = Enum.TextXAlignment.Center,
			parent = holder,
		})
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.fromScale(1, 1)
		label.TextScaled = true
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.ZIndex = 5
	end
	return { frame = holder, play = function() end }
end

function LoadingScreen.mount(playerGui: PlayerGui): Loading
	local gui = Instance.new("ScreenGui")
	gui.Name = "Loading"
	gui.DisplayOrder = 51
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- ─── Fond plein écran en 3 × 2 tuiles HD (§ 7) ─────────────────────────
	-- Cadre 16:9 plus grand que l'écran (couverture), 6 ImageLabel Stretch avec un léger chevauchement
	-- (0,001) pour éviter les filets entre les tuiles.
	local cover = Instance.new("Frame")
	cover.Name = "Cover"
	cover.BackgroundColor3 = color.abyss
	cover.BorderSizePixel = 0
	cover.AnchorPoint = Vector2.new(0.5, 0.5)
	cover.Position = UDim2.fromScale(0.5, 0.5)
	cover.Size = UDim2.fromOffset(1280, 720)
	cover.ZIndex = 1
	cover.Parent = gui
	local coverScale = Instance.new("UIScale")
	coverScale.Parent = cover
	local tiles: { { ImageLabel } } = {}
	for r = 0, 1 do
		tiles[r] = {}
		for c = 0, 2 do
			local tile = Instance.new("ImageLabel")
			tile.Name = ("Tile_r%dc%d"):format(r, c)
			tile.BackgroundTransparency = 1
			tile.Size = UDim2.fromScale(1 / 3 + 0.001, 0.5 + 0.001)
			tile.Position = UDim2.fromScale(c / 3, r / 2)
			tile.ScaleType = Enum.ScaleType.Stretch
			tile.ZIndex = 1
			tile.Parent = cover
			tiles[r][c] = tile
		end
	end

	-- ─── Logo (position et taille réglées à chaque ouverture) ───────────────
	local logo = makeLogo(gui)

	-- Halo blanc doux derrière le logo (maquettes Énergie/Stade) ; `LogoAssembly` n'est pas modifié.
	local glowId = UIImages.get("sprite_glow")
	local logoHalo: ImageLabel? = nil
	if glowId then
		logoHalo = Instance.new("ImageLabel")
		logoHalo.Name = "LogoHalo"
		logoHalo.BackgroundTransparency = 1
		logoHalo.Image = glowId
		logoHalo.ImageColor3 = color.white
		logoHalo.ImageTransparency = 0.5
		logoHalo.AnchorPoint = Vector2.new(0.5, 0.5)
		logoHalo.ZIndex = 4
		logoHalo.Parent = gui
	end

	-- ─── Barre basse (1280 × 122 de référence, ancrée en bas, centrée) ──────
	local bar = Instance.new("CanvasGroup")
	bar.Name = "Bar"
	bar.BackgroundTransparency = 1
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, 0)
	bar.Size = UDim2.fromOffset(BAR_W, BAR_H)
	bar.ZIndex = 10
	bar.Parent = gui
	local barScale = Instance.new("UIScale")
	barScale.Parent = bar

	-- Fond de barre plein écran (sans insets) : sur téléphone, le bandeau atteint les bords ; le contenu reste la
	-- barre 1280 × 122 centrée et mise à l'échelle. Masqué quand le bandeau du contenu couvre déjà l'écran.
	local barFill = Instance.new("Frame")
	barFill.Name = "BarFill"
	barFill.BorderSizePixel = 0
	barFill.BackgroundColor3 = BAR_COLOR
	barFill.BackgroundTransparency = 0.1
	barFill.AnchorPoint = Vector2.new(0, 1)
	barFill.Position = UDim2.new(0, 0, 1, 0)
	barFill.Size = UDim2.new(1, 0, 0, BAR_H)
	barFill.ZIndex = 8
	barFill.Parent = gui
	local barFillLine = Instance.new("Frame")
	barFillLine.Name = "BarFillLine"
	barFillLine.BorderSizePixel = 0
	barFillLine.BackgroundColor3 = CYAN
	barFillLine.AnchorPoint = Vector2.new(0, 1)
	barFillLine.Position = UDim2.new(0, 0, 1, -BAR_H)
	barFillLine.Size = UDim2.new(1, 0, 0, 3)
	barFillLine.ZIndex = 9
	barFillLine.Parent = gui

	-- Bandeau + filet haut.
	local band = C.slant(bar, Vector2.new(1360, BAR_H), BAR_COLOR, 0.1)
	band.frame.Position = UDim2.fromOffset(-40, 0)
	band.frame.ZIndex = 1
	local filet = Instance.new("Frame")
	filet.Name = "Filet"
	filet.BorderSizePixel = 0
	filet.BackgroundColor3 = CYAN
	filet.Position = UDim2.fromOffset(-40, 0)
	filet.Size = UDim2.fromOffset(1360, 3)
	filet.ZIndex = 2
	filet.Parent = bar

	-- Cadre de l'astuce (contour blanc 1,5 px) + étiquette orange.
	local tipOutline = C.slant(bar, Vector2.new(563, 75), color.white, 0.65)
	tipOutline.frame.Position = UDim2.fromOffset(62.5, 18.5)
	tipOutline.frame.ZIndex = 3
	local tipFrame = C.slant(bar, Vector2.new(560, 72), ASTUCE_COLOR, 0.2)
	tipFrame.frame.Position = UDim2.fromOffset(64, 20)
	tipFrame.frame.ZIndex = 4
	local astuce = C.slant(bar, Vector2.new(110, 72), ORANGE, 0)
	astuce.frame.Position = UDim2.fromOffset(64, 20)
	astuce.frame.ZIndex = 5
	local astuceShadow = C.text({
		text = "ASTUCE",
		font = font.title,
		size = 15,
		color = ASTUCE_COLOR,
		align = Enum.TextXAlignment.Center,
		parent = astuce.frame,
	})
	astuceShadow.AutomaticSize = Enum.AutomaticSize.None
	astuceShadow.Position = UDim2.fromOffset(1, 1)
	astuceShadow.Size = UDim2.fromOffset(110, 72)
	astuceShadow.TextYAlignment = Enum.TextYAlignment.Center
	astuceShadow.TextTransparency = 0.35
	astuceShadow.ZIndex = 6
	local astuceLabel = C.text({
		text = "ASTUCE",
		font = font.title,
		size = 15,
		color = color.white,
		align = Enum.TextXAlignment.Center,
		parent = astuce.frame,
	})
	astuceLabel.AutomaticSize = Enum.AutomaticSize.None
	astuceLabel.Size = UDim2.fromOffset(110, 72)
	astuceLabel.TextYAlignment = Enum.TextYAlignment.Center
	astuceLabel.ZIndex = 6

	local tipText = C.text({ text = "", font = font.body, size = 15, color = color.white, parent = bar })
	tipText.AutomaticSize = Enum.AutomaticSize.None
	tipText.Position = UDim2.fromOffset(214, 20)
	tipText.Size = UDim2.fromOffset(420, 72)
	tipText.TextWrapped = true
	tipText.TextTruncate = Enum.TextTruncate.AtEnd
	tipText.TextYAlignment = Enum.TextYAlignment.Center
	tipText.ZIndex = 6

	-- « CHARGEMENT » + pourcentage (ombre décalée).
	local loadLabel =
		C.text({ text = "CHARGEMENT", font = font.title, size = 18, color = color.white, parent = bar })
	loadLabel.AutomaticSize = Enum.AutomaticSize.None
	loadLabel.Position = UDim2.fromOffset(700, 19)
	loadLabel.Size = UDim2.fromOffset(240, 26)
	loadLabel.TextYAlignment = Enum.TextYAlignment.Center
	loadLabel.ZIndex = 6
	local pctShadow = C.text({
		text = "0%",
		font = font.title,
		size = 26,
		color = ASTUCE_COLOR,
		align = Enum.TextXAlignment.Right,
		parent = bar,
	})
	pctShadow.AutomaticSize = Enum.AutomaticSize.None
	pctShadow.AnchorPoint = Vector2.new(1, 0.5)
	pctShadow.Position = UDim2.fromOffset(1171, 33)
	pctShadow.Size = UDim2.fromOffset(170, 34)
	pctShadow.TextYAlignment = Enum.TextYAlignment.Center
	pctShadow.TextTransparency = 0.35
	pctShadow.ZIndex = 5
	local pctLabel = C.text({
		text = "0%",
		font = font.title,
		size = 26,
		color = ORANGE,
		align = Enum.TextXAlignment.Right,
		parent = bar,
	})
	pctLabel.AutomaticSize = Enum.AutomaticSize.None
	pctLabel.AnchorPoint = Vector2.new(1, 0.5)
	pctLabel.Position = UDim2.fromOffset(1170, 32)
	pctLabel.Size = UDim2.fromOffset(170, 34)
	pctLabel.TextYAlignment = Enum.TextYAlignment.Center
	pctLabel.ZIndex = 6

	local function updateScale()
		local camera = Workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		local height = viewport.Y
		-- Couverture 16:9 : on prend le plus grand des deux rapports (déborde sur l'autre axe).
		coverScale.Scale = math.max(viewport.X / 1280, viewport.Y / 720)
		local s = math.clamp(height / 720, 0.6, 1.5)
		barScale.Scale = s
		barFill.Size = UDim2.new(1, 0, 0, BAR_H * s)
		barFillLine.Position = UDim2.new(0, 0, 1, -BAR_H * s)
		local margins = 1360 * s < gui.AbsoluteSize.X - 1
		barFill.Visible = margins
		barFillLine.Visible = margins
		-- Planchers de taille réelle (§ 8) : le texte reste lisible sur mobile.
		tipText.TextSize = math.max(15, math.ceil(Theme.FontFloor.body / s))
		loadLabel.TextSize = math.max(18, math.ceil(Theme.FontFloor.ui / s))
		pctLabel.TextSize = math.max(26, math.ceil(Theme.FontFloor.ui / s))
		pctShadow.TextSize = pctLabel.TextSize
		astuceLabel.TextSize = math.max(15, math.ceil(Theme.FontFloor.ui / s))
		astuceShadow.TextSize = astuceLabel.TextSize
	end

	-- 20 segments penchés (pente 5 px) : vides blancs 0,82, pleins cyan.
	local segments: { { slant: C.Slant, scale: UIScale } } = {}
	for i = 0, SEGMENTS - 1 do
		local seg = C.slant(bar, Vector2.new(22, 16), color.white, 0.82)
		seg.frame.Position = UDim2.fromOffset(700 + i * 26, 52)
		seg.frame.ZIndex = 6
		local scale = Instance.new("UIScale")
		scale.Parent = seg.frame
		table.insert(segments, { slant = seg, scale = scale })
	end

	-- Toupie : cercle blanc Ø44, 3 arcs cyan (0,7 rad) qui tournent en 1,2 s, disque intérieur Ø34.
	local spinner = Instance.new("Frame")
	spinner.Name = "Spinner"
	spinner.BackgroundTransparency = 1
	spinner.AnchorPoint = Vector2.new(0.5, 0.5)
	spinner.Position = UDim2.fromOffset(1226, 60)
	spinner.Size = UDim2.fromOffset(44, 44)
	spinner.ZIndex = 6
	spinner.Parent = bar
	local spinnerWhite = Instance.new("Frame")
	spinnerWhite.Size = UDim2.fromScale(1, 1)
	spinnerWhite.BackgroundColor3 = color.white
	spinnerWhite.BorderSizePixel = 0
	spinnerWhite.ZIndex = 1
	spinnerWhite.Parent = spinner
	C.corner(spinnerWhite, 22)
	local rotor = Instance.new("Frame")
	rotor.Name = "Rotor"
	rotor.BackgroundTransparency = 1
	rotor.Size = UDim2.fromScale(1, 1)
	rotor.ZIndex = 2
	rotor.Parent = spinner
	for arc = 0, 2 do
		for chunk = 0, 5 do
			local theta = arc * 2 * math.pi / 3 + (chunk + 0.5) * (0.7 / 6)
			local piece = Instance.new("Frame")
			piece.BorderSizePixel = 0
			piece.BackgroundColor3 = CYAN
			piece.Size = UDim2.fromOffset(4, 4)
			piece.AnchorPoint = Vector2.new(0.5, 0.5)
			piece.Position = UDim2.fromOffset(22 + math.cos(theta) * 20, 22 + math.sin(theta) * 20)
			piece.Rotation = math.deg(theta) + 90
			piece.ZIndex = 2
			piece.Parent = rotor
		end
	end
	local spinnerInner = Instance.new("Frame")
	spinnerInner.AnchorPoint = Vector2.new(0.5, 0.5)
	spinnerInner.Position = UDim2.fromScale(0.5, 0.5)
	spinnerInner.Size = UDim2.fromOffset(34, 34)
	spinnerInner.BackgroundColor3 = BAR_COLOR
	spinnerInner.BorderSizePixel = 0
	spinnerInner.ZIndex = 3
	spinnerInner.Parent = spinner
	C.corner(spinnerInner, 17)
	TweenService:Create(
		rotor,
		TweenInfo.new(1.2, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1),
		{ Rotation = 360 }
	):Play()

	-- Fondu final (voile abyss plein écran).
	local fade = Instance.new("Frame")
	fade.Name = "Fade"
	fade.BorderSizePixel = 0
	fade.BackgroundColor3 = color.abyss
	fade.BackgroundTransparency = 1
	fade.Size = UDim2.fromScale(1, 1)
	fade.ZIndex = 100
	fade.Parent = gui

	local filled = -1
	local function setProgress(ratio: number)
		local count = math.floor(math.clamp(ratio, 0, 1) * SEGMENTS + 0.5)
		local text = ("%d%%"):format(math.floor(math.clamp(ratio, 0, 1) * 100 + 0.5))
		pctLabel.Text = text
		pctShadow.Text = text
		if count == filled then
			return
		end
		local previous = filled
		filled = count
		for index, item in segments do
			local on = index <= count
			item.slant.setColor(if on then CYAN else color.white)
			item.slant.setTransparency(if on then 0 else 0.82)
			if on and index > previous and not Theme.reducedMotion then
				item.scale.Scale = 1.25
				TweenService:Create(
					item.scale,
					TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Scale = 1 }
				):Play()
			else
				item.scale.Scale = 1
			end
		end
	end

	local function show()
		updateScale()
		gui.Enabled = true
		fade.BackgroundTransparency = 1
		local background = BACKGROUNDS[math.random(1, #BACKGROUNDS)]
		for r = 0, 1 do
			for c = 0, 2 do
				tiles[r][c].Image = UIImages.get(("loading_%s_r%dc%d"):format(background.key, r, c)) or ""
			end
		end
		logo.frame.Position = UDim2.fromScale(background.position.X, background.position.Y)
		-- Boîte au ratio 1,4022 en pixels réels quel que soit le format (16:9 → même formule que la spec).
		local aspect = if gui.AbsoluteSize.Y > 0 then gui.AbsoluteSize.X / gui.AbsoluteSize.Y else 16 / 9
		logo.frame.Size = UDim2.fromScale(background.width, background.width * aspect / LOGO_RATIO)
		logo.frame.Visible = true
		if logoHalo then
			local side = background.width * 1.2
			logoHalo.Position = logo.frame.Position
			logoHalo.Size = UDim2.fromScale(side, side * aspect)
			logoHalo.Visible = true
		end
		logo.play()
		tipText.Text = TIPS[math.random(1, #TIPS)]
		filled = -1
		setProgress(0)
	end

	local function finish(isReady: () -> boolean, preload: { Instance }?)
		local started = os.clock()
		if preload and #preload > 0 then
			task.spawn(function()
				pcall(ContentProvider.PreloadAsync, ContentProvider, preload)
			end)
		end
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
		task.wait(0.35)
		TweenService:Create(
			fade,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 0 }
		):Play()
		task.wait(0.4)
		gui.Enabled = false
	end

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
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
