--!strict
-- Animations des quêtes et du tuto (Design, CR-DESIGN-TUTO-QUETES-V2 ; keyframes : assets/blender/ui/quetes_anim/quetes_anim.json).
-- Repère 1920 × 1080 mis à l'échelle de l'écran (zone sûre : rien d'essentiel dans les 60 px des bords).
-- Forces (règle du créateur, 2026-12-08 : « ce qui revient souvent = court ») :
--   discret : objectifDone (0,9 s, sans bannière), progress (0,6 s), flashCard
--   moyen   : questTaken (2,8 s), questDone (2,3 s), chapterDone (2,8 s), claimed (2,6 s)
--   fort    : grandMoment (5,2 s, un tap passe)
-- Les moments moyens et forts passent l'un après l'autre (file) ; « Réduire les animations » : pas de boucle ni de pluie.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local fx = Theme.QuestFx
local REF = Vector2.new(1920, 1080)

export type GrandMoment = {
	icon: string?, -- clé UIImages ; nil = selon la variante
	category: string?,
	name: string?,
	subtitle: string?,
}

export type Handle = {
	questTaken: (title: string) -> (),
	questDone: (title: string) -> (),
	chapterDone: (chapter: number, name: string) -> (),
	grandMoment: (variant: string, override: GrandMoment?) -> (),
	claimed: (rewards: { [string]: any }, coinsOnly: boolean) -> (),
	flashCard: (target: GuiObject) -> (),
	objectiveDone: (box: GuiObject, text: GuiObject) -> (),
	progress: (counter: GuiObject) -> (),
	setHidden: (hidden: boolean) -> (),
}

local VARIANTS: { [string]: GrandMoment } = {
	fin_tuto = {
		icon = "npc_logo_manager",
		category = "TUTORIEL TERMINÉ",
		name = "LE CLUB EST À TOI",
		subtitle = "Lina : « À toi de jouer, coach ! »",
	},
	equipe_complete = {
		icon = "menu_effectif",
		category = "ÉQUIPE AU COMPLET",
		name = "11 JOUEURS",
		subtitle = "Le 11v11 et les tactiques s'ouvrent",
	},
	football_frontier = {
		icon = "logo_frontier",
		category = "INSCRIPTION",
		name = "FOOTBALL FRONTIER",
		subtitle = "Les routes et l'histoire s'ouvrent",
	},
	boss = { icon = "npc_logo_4v4_vs", category = "VICTOIRE", name = "", subtitle = "" },
	nouveau_lieu = {
		icon = "ico_tuto_lieu",
		category = "NOUVEAU LIEU",
		name = "GRAND STADE NATIONAL",
		subtitle = "Prends le bus pour t'y rendre",
	},
	branche_terminee = {
		icon = "chest_legendary",
		category = "BRANCHE TERMINÉE",
		name = "",
		subtitle = "Grand coffre débloqué",
	},
	recrue_rare = { icon = "ico_quete_terminee", category = "NOUVELLE RECRUE", name = "", subtitle = "" },
}

local QuestFX = {}
QuestFX.VARIANTS = VARIANTS

local function upper(text: string): string
	local out = string.upper(text)
	local map = {
		["é"] = "É",
		["è"] = "È",
		["ê"] = "Ê",
		["à"] = "À",
		["ç"] = "Ç",
		["î"] = "Î",
		["ô"] = "Ô",
	}
	for lower, big in map do
		out = string.gsub(out, lower, big)
	end
	return out
end
QuestFX.upper = upper

function QuestFX.mount(playerGui: PlayerGui): Handle
	local gui = Instance.new("ScreenGui")
	gui.Name = "QuestFX"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local hidden = false
	local busy = false
	local queue: { (skipSignal: BindableEvent) -> () } = {}
	local pumpQueue: () -> ()

	local function img(key: string): string
		return UIImages.get(key) or ""
	end

	local function tween(
		inst: Instance,
		seconds: number,
		style: Enum.EasingStyle,
		dir: Enum.EasingDirection,
		goals: { [string]: any }
	)
		Theme.tween(inst, TweenInfo.new(seconds, style, dir), goals)
	end

	local function later(seconds: number, fn: () -> ())
		task.delay(seconds, fn)
	end

	-- Image du repère 1920 × 1080 : centre (x, y), taille en px, ancrée au centre.
	local function image(parent: Instance, key: string, center: Vector2, size: Vector2, z: number): ImageLabel
		local label = Instance.new("ImageLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromOffset(center.X, center.Y)
		label.Size = UDim2.fromOffset(size.X, size.Y)
		label.Image = img(key)
		label.ZIndex = z
		label.Parent = parent
		return label
	end

	local function text(
		parent: Instance,
		content: string,
		center: Vector2,
		width: number,
		size: number,
		color: Color3,
		z: number,
		font: Font?
	): TextLabel
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromOffset(center.X, center.Y)
		label.Size = UDim2.fromOffset(width, size * 1.3)
		label.FontFace = font or Theme.Font.title
		label.TextSize = size
		label.TextScaled = true
		label.Text = content
		label.TextColor3 = color
		label.ZIndex = z
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = size
		limit.Parent = label
		label.Parent = parent
		return label
	end

	-- Couches : voile plein écran, canevas 1920 × 1080 mis à l'échelle (CanvasGroup : fondu du tout), bandes cinéma.
	local function newLayers(): (Frame, CanvasGroup, Frame)
		local screen = Instance.new("Frame")
		screen.Name = "Moment"
		screen.BackgroundTransparency = 1
		screen.Size = UDim2.fromScale(1, 1)
		screen.Parent = gui
		local canvas = Instance.new("CanvasGroup")
		canvas.BackgroundTransparency = 1
		canvas.AnchorPoint = Vector2.new(0.5, 0.5)
		canvas.Position = UDim2.fromScale(0.5, 0.5)
		canvas.Size = UDim2.fromOffset(REF.X, REF.Y)
		canvas.ZIndex = 5
		canvas.Parent = screen
		local scale = Instance.new("UIScale")
		scale.Parent = canvas
		local function refit()
			local v = gui.AbsoluteSize
			if v.X > 0 and v.Y > 0 then
				scale.Scale = math.min(v.X / REF.X, v.Y / REF.Y)
			end
		end
		screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
		refit()
		local veil = Instance.new("Frame")
		veil.Name = "Veil"
		veil.BackgroundColor3 = fx.ink
		veil.BackgroundTransparency = 1
		veil.BorderSizePixel = 0
		veil.Size = UDim2.fromScale(1, 1)
		veil.ZIndex = 1
		veil.Parent = screen
		return screen, canvas, veil
	end

	-- Confettis : 8 formes de la planche 512 × 256 (4 × 2), physique simple.
	local function confetti(
		canvas: Instance,
		origin: Vector2,
		count: number,
		burst: boolean,
		duration: number
	)
		if Theme.reducedMotion then
			return
		end
		local colors = { fx.yel, fx.grn, fx.cyan, Color3.new(1, 1, 1), fx.gold, Theme.Color.orange }
		local pieces: {
			{
				label: ImageLabel,
				position: Vector2,
				velocity: Vector2,
				spin: number,
				angle: number,
				delay: number,
			}
		} =
			{}
		for _ = 1, count do
			local label = Instance.new("ImageLabel")
			label.BackgroundTransparency = 1
			label.Image = img("qa_confettis")
			local shape = math.random(0, 7)
			label.ImageRectSize = Vector2.new(128, 128)
			label.ImageRectOffset = Vector2.new((shape % 4) * 128, (shape // 4) * 128)
			label.ImageColor3 = colors[math.random(1, #colors)]
			label.Size = UDim2.fromOffset(34, 34)
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.ZIndex = 8
			label.Parent = canvas
			local position: Vector2
			local velocity: Vector2
			if burst then
				position = origin
				local angle = math.rad(-90 + math.random(-60, 60))
				local speed = math.random(800, 1300)
				velocity = Vector2.new(math.cos(angle), math.sin(angle)) * speed
			else
				position = Vector2.new(math.random(0, REF.X), -40 - math.random(0, 600))
				velocity = Vector2.new(math.random(-60, 60), math.random(250, 450))
			end
			table.insert(pieces, {
				label = label,
				position = position,
				velocity = velocity,
				spin = math.random(-360, 360),
				angle = math.random(0, 360),
				delay = if burst then 0 else math.random() * duration * 0.5,
			})
		end
		local elapsed = 0
		local connection: RBXScriptConnection
		connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			for _, p in pieces do
				if elapsed >= p.delay then
					if burst then
						p.velocity += Vector2.new(0, 2200 * dt)
					end
					p.position += p.velocity * dt
					p.angle += p.spin * dt
					p.label.Position = UDim2.fromOffset(p.position.X, p.position.Y)
					p.label.Rotation = p.angle
					p.label.Visible = true
				else
					p.label.Visible = false
				end
			end
			if elapsed >= duration or not canvas.Parent then
				connection:Disconnect()
				for _, p in pieces do
					p.label:Destroy()
				end
			end
		end)
	end

	local function rays(
		canvas: Instance,
		center: Vector2,
		size: number,
		color: Color3,
		opacity: number,
		seconds: number,
		degrees: number
	): ImageLabel
		local label = image(canvas, "qa_rayons", center, Vector2.new(size, size), 2)
		label.ImageColor3 = color
		label.ImageTransparency = 1 - opacity
		local scale = Instance.new("UIScale")
		scale.Scale = if Theme.reducedMotion then 1 else 0
		scale.Parent = label
		tween(scale, 0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
		if not Theme.reducedMotion then
			TweenService
				:Create(label, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Rotation = degrees })
				:Play()
		end
		return label
	end

	local function popIn(inst: GuiObject, seconds: number, from: number?)
		local s = Instance.new("UIScale")
		s.Scale = if Theme.reducedMotion then 1 else (from or 0)
		s.Parent = inst
		if Theme.reducedMotion then
			return
		end
		local up = TweenService:Create(
			s,
			TweenInfo.new(seconds * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = 1.3 }
		)
		up:Play()
		up.Completed:Once(function()
			tween(s, seconds * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, { Scale = 1 })
		end)
	end

	local function sparkle(canvas: Instance, center: Vector2, size: number, startAt: number)
		local label = image(canvas, "qa_scintille", center, Vector2.new(size, size), 9)
		label.ImageTransparency = 1
		local s = Instance.new("UIScale")
		s.Scale = 0
		s.Parent = label
		later(startAt, function()
			if not label.Parent or Theme.reducedMotion then
				return
			end
			label.ImageTransparency = 0
			local up = TweenService:Create(
				s,
				TweenInfo.new(0.25, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
				{ Scale = 1.3 }
			)
			up:Play()
			up.Completed:Once(function()
				tween(s, 0.25, Enum.EasingStyle.Cubic, Enum.EasingDirection.In, { Scale = 0 })
			end)
		end)
	end

	local function sweep(banner: GuiObject, startAt: number, seconds: number, fromX: number, toX: number)
		later(startAt, function()
			if not banner.Parent or Theme.reducedMotion then
				return
			end
			local light = Instance.new("ImageLabel")
			light.BackgroundTransparency = 1
			light.Image = img("qa_balayage")
			light.AnchorPoint = Vector2.new(0.5, 0.5)
			light.Size = UDim2.new(0, 160, 1.4, 0)
			light.Position = UDim2.new(0, fromX, 0.5, 0)
			light.ImageTransparency = 0.2
			light.ZIndex = 6
			light.Parent = banner
			local t = TweenService:Create(
				light,
				TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
				{ Position = UDim2.new(0, toX, 0.5, 0) }
			)
			t:Play()
			t.Completed:Once(function()
				light:Destroy()
			end)
		end)
	end

	-- Bannière qui entre en glissant (x de départ → x final), texte posé dessus, puis sort.
	local function banner(
		canvas: Instance,
		key: string,
		from: Vector2,
		to: Vector2,
		size: Vector2,
		z: number,
		at: number,
		seconds: number
	): ImageLabel
		local b = image(canvas, key, from, size, z)
		b.ClipsDescendants = true
		later(at, function()
			if b.Parent then
				tween(
					b,
					seconds,
					Enum.EasingStyle.Back,
					Enum.EasingDirection.Out,
					{ Position = UDim2.fromOffset(to.X, to.Y) }
				)
			end
		end)
		return b
	end

	-- File des moments forts / moyens.
	local function run(play: (skip: BindableEvent) -> ())
		table.insert(queue, play)
		pumpQueue()
	end

	pumpQueue = function()
		if busy then
			return
		end
		busy = true
		task.spawn(function()
			while #queue > 0 do
				if hidden then
					task.wait(0.5)
				else
					local play = table.remove(queue, 1) :: (BindableEvent) -> ()
					local skip = Instance.new("BindableEvent")
					local ok, err = pcall(play, skip)
					if not ok then
						warn("[QuestFX]", err)
					end
					skip:Destroy()
				end
			end
			busy = false
		end)
	end

	-- Attend `seconds` (ou un tap si `skip` est fourni) ; renvoie quand le moment est fini.
	local function hold(seconds: number, skip: BindableEvent?)
		local waited = 0
		local skipped = false
		local connection: RBXScriptConnection? = nil
		if skip then
			connection = skip.Event:Connect(function()
				skipped = true
			end)
		end
		while waited < seconds and not skipped do
			waited += task.wait(0.05)
		end
		if connection then
			connection:Disconnect()
		end
	end

	local function finish(screen: Frame, canvas: CanvasGroup, veil: Frame, fadeSeconds: number)
		tween(canvas, fadeSeconds, Enum.EasingStyle.Cubic, Enum.EasingDirection.In, { GroupTransparency = 1 })
		tween(
			veil,
			fadeSeconds,
			Enum.EasingStyle.Cubic,
			Enum.EasingDirection.In,
			{ BackgroundTransparency = 1 }
		)
		task.wait(if Theme.reducedMotion then 0 else fadeSeconds)
		screen:Destroy()
	end

	local function setVeil(veil: Frame, opacity: number, seconds: number)
		tween(
			veil,
			seconds,
			Enum.EasingStyle.Cubic,
			Enum.EasingDirection.Out,
			{ BackgroundTransparency = 1 - opacity }
		)
	end

	-- ─── Prise de quête (moyen, 2,8 s) ─────────────────────────────────
	local function questTaken(title: string)
		run(function()
			local screen, canvas, veil = newLayers()
			local b = banner(
				canvas,
				"qa_banniere_jaune",
				Vector2.new(-600, 230),
				Vector2.new(540, 230),
				Vector2.new(1078, 147),
				3,
				0,
				0.3
			)
			text(b, "NOUVELLE QUÊTE", Vector2.new(560, 52), 760, 46, fx.ink, 7)
			text(b, title, Vector2.new(560, 100), 760, 26, fx.ink, 7, Theme.Font.body)
			local icon = image(canvas, "ico_quete_prise", Vector2.new(100, 60), Vector2.new(150, 150), 5)
			later(0.15, function()
				if icon.Parent then
					tween(
						icon,
						0.37,
						Enum.EasingStyle.Bounce,
						Enum.EasingDirection.Out,
						{ Position = UDim2.fromOffset(100, 230) }
					)
				end
			end)
			popIn(icon, 0.4, 1.4)
			sparkle(canvas, Vector2.new(100, 230), 120, 0.38)
			sweep(b, 0.45, 0.5, -30, 1080)
			hold(2.15)
			tween(
				b,
				0.35,
				Enum.EasingStyle.Cubic,
				Enum.EasingDirection.In,
				{ Position = UDim2.fromOffset(-600, 230) }
			)
			tween(
				icon,
				0.35,
				Enum.EasingStyle.Cubic,
				Enum.EasingDirection.In,
				{ Position = UDim2.fromOffset(-700, 230) }
			)
			hold(0.35)
			finish(screen, canvas, veil, 0.05)
		end)
	end

	-- ─── Quête terminée (moyen, 2,3 s) ─────────────────────────────────
	local function questDone(_title: string)
		run(function()
			local screen, canvas, veil = newLayers()
			setVeil(veil, 0.35, 0.2)
			rays(canvas, Vector2.new(960, 430), 620, fx.yel, 0.45, 2.3, 30)
			local icon = image(canvas, "ico_quete_terminee", Vector2.new(960, 430), Vector2.new(220, 220), 4)
			popIn(icon, 0.37)
			local stamp = image(canvas, "qa_tampon", Vector2.new(960, 660), Vector2.new(765, 170), 6)
			stamp.ImageColor3 = fx.grn
			stamp.Rotation = -6
			local label =
				text(stamp, "QUÊTE TERMINÉE", Vector2.new(382, 85), 640, 84, Color3.new(1, 1, 1), 7)
			label.Rotation = 0
			local stroke = Instance.new("UIStroke")
			stroke.Color = fx.ink
			stroke.Thickness = 4
			stroke.Parent = label
			stamp.ImageTransparency = 1
			label.TextTransparency = 1
			stroke.Transparency = 1
			later(0.4, function()
				if not stamp.Parent then
					return
				end
				stamp.ImageTransparency = 0
				label.TextTransparency = 0
				stroke.Transparency = 0
				local s = Instance.new("UIScale")
				s.Scale = if Theme.reducedMotion then 1 else 2
				s.Parent = stamp
				tween(s, 0.2, Enum.EasingStyle.Cubic, Enum.EasingDirection.In, { Scale = 1 })
			end)
			later(0.6, function()
				if canvas.Parent then
					confetti(canvas, Vector2.new(960, 430), 24, true, 1.2)
				end
			end)
			local sub = text(
				canvas,
				"Va voir Lina pour ta récompense",
				Vector2.new(960, 800),
				1100,
				30,
				Color3.new(1, 1, 1),
				6,
				Theme.Font.body
			)
			sub.TextTransparency = 1
			later(0.7, function()
				if sub.Parent then
					tween(
						sub,
						0.3,
						Enum.EasingStyle.Cubic,
						Enum.EasingDirection.Out,
						{ TextTransparency = 0 }
					)
				end
			end)
			hold(1.95)
			finish(screen, canvas, veil, 0.35)
		end)
	end

	-- ─── Chapitre terminé (moyen, 2,8 s, sans bandes cinéma) ───────────
	local function chapterDone(chapter: number, name: string)
		run(function()
			local screen, canvas, veil = newLayers()
			setVeil(veil, 0.45, 0.3)
			rays(canvas, Vector2.new(960, 400), 720, fx.gold, 0.55, 2.8, 35)
			local icon = image(canvas, "ico_tuto_chapitre", Vector2.new(960, 380), Vector2.new(240, 240), 4)
			later(0.25, function()
				if icon.Parent then
					popIn(icon, 0.35)
				end
			end)
			local night = banner(
				canvas,
				"qa_banniere_nuit",
				Vector2.new(2600, 640),
				Vector2.new(960, 640),
				Vector2.new(910, 133),
				3,
				0.45,
				0.3
			)
			text(night, `CHAPITRE {chapter}`, Vector2.new(455, 40), 700, 40, fx.yel, 7)
			text(night, name, Vector2.new(455, 92), 700, 34, Color3.new(1, 1, 1), 7, Theme.Font.body)
			local gold = banner(
				canvas,
				"qa_banniere_or",
				Vector2.new(-700, 800),
				Vector2.new(960, 800),
				Vector2.new(910, 133),
				3,
				0.6,
				0.3
			)
			text(gold, "CHAPITRE TERMINÉ", Vector2.new(455, 66), 780, 80, fx.ink, 7)
			sweep(gold, 0.9, 0.5, -20, 930)
			later(0.8, function()
				if canvas.Parent then
					confetti(canvas, Vector2.zero, 30, false, 1.6)
				end
			end)
			hold(2.45)
			finish(screen, canvas, veil, 0.35)
		end)
	end

	-- ─── Grand moment (fort, 5,2 s, un tap passe) ──────────────────────
	local function grandMoment(variant: string, override: GrandMoment?)
		run(function(skip)
			local base = VARIANTS[variant] or VARIANTS.fin_tuto
			local data = {
				icon = (override and override.icon) or base.icon,
				category = (override and override.category) or base.category,
				name = (override and override.name ~= nil and override.name ~= "" and override.name)
					or base.name,
				subtitle = (override and override.subtitle) or base.subtitle,
			}
			local screen, canvas, veil = newLayers()
			-- Un tap passe : bouton plein écran transparent.
			local tap = Instance.new("TextButton")
			tap.BackgroundTransparency = 1
			tap.Text = ""
			tap.Size = UDim2.fromScale(1, 1)
			tap.ZIndex = 20
			tap.Parent = screen
			tap.Activated:Connect(function()
				skip:Fire()
			end)
			-- Bandes cinéma (0 → 110 px en 0,45 s).
			local bars: { Frame } = {}
			for i = 1, 2 do
				local bar = Instance.new("Frame")
				bar.BackgroundColor3 = Color3.new(0, 0, 0)
				bar.BorderSizePixel = 0
				bar.AnchorPoint = Vector2.new(0, if i == 1 then 0 else 1)
				bar.Position = UDim2.fromScale(0, if i == 1 then 0 else 1)
				bar.Size = UDim2.new(1, 0, 0, 0)
				bar.ZIndex = 12
				bar.Parent = screen
				bars[i] = bar
				local px = 110 * math.clamp(gui.AbsoluteSize.Y / REF.Y, 0.5, 1.5)
				tween(
					bar,
					0.45,
					Enum.EasingStyle.Cubic,
					Enum.EasingDirection.Out,
					{ Size = UDim2.new(1, 0, 0, px) }
				)
			end
			local flash = Instance.new("Frame")
			flash.BackgroundColor3 = Color3.new(1, 1, 1)
			flash.BackgroundTransparency = 0.2
			flash.BorderSizePixel = 0
			flash.Size = UDim2.fromScale(1, 1)
			flash.ZIndex = 11
			flash.Parent = screen
			tween(
				flash,
				0.26,
				Enum.EasingStyle.Cubic,
				Enum.EasingDirection.Out,
				{ BackgroundTransparency = 1 }
			)
			setVeil(veil, 0.7, 0.45)
			rays(canvas, Vector2.new(960, 380), 1000, fx.gold, 0.7, 5, 60)
			local icon = image(canvas, "", Vector2.new(960, 380), Vector2.new(340, 340), 4)
			icon.Image = img(data.icon or "")
			icon.Rotation = 0
			later(0.35, function()
				if icon.Parent then
					popIn(icon, 0.45)
				end
			end)
			if not Theme.reducedMotion then
				later(0.9, function()
					if icon.Parent then
						TweenService:Create(
							icon,
							TweenInfo.new(2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
							{ Position = UDim2.fromOffset(960, 372) }
						):Play()
					end
				end)
			end
			sparkle(canvas, Vector2.new(960, 380), 300, 0.65)
			local night = banner(
				canvas,
				"qa_banniere_nuit",
				Vector2.new(2600, 650),
				Vector2.new(960, 650),
				Vector2.new(1040, 152),
				3,
				0.7,
				0.3
			)
			text(night, data.category or "", Vector2.new(520, 46), 800, 44, fx.yel, 7)
			local gold = banner(
				canvas,
				"qa_banniere_or",
				Vector2.new(-700, 810),
				Vector2.new(960, 810),
				Vector2.new(1040, 152),
				3,
				0.85,
				0.3
			)
			text(gold, upper(data.name or ""), Vector2.new(520, 76), 900, 84, fx.ink, 7)
			sweep(gold, 1.2, 0.6, -20, 1060)
			later(0.8, function()
				if canvas.Parent then
					confetti(canvas, Vector2.new(960, 380), 40, true, 1.6)
				end
			end)
			later(1.2, function()
				if canvas.Parent then
					confetti(canvas, Vector2.zero, 60, false, 3.2)
				end
			end)
			local sub = text(
				canvas,
				data.subtitle or "",
				Vector2.new(960, 925),
				1300,
				30,
				Color3.new(1, 1, 1),
				6,
				Theme.Font.body
			)
			sub.TextTransparency = 1
			later(1.3, function()
				if sub.Parent then
					tween(
						sub,
						0.3,
						Enum.EasingStyle.Cubic,
						Enum.EasingDirection.Out,
						{ TextTransparency = 0 }
					)
				end
			end)
			-- Secousse de tout l'écran (8 px, 0,15 s).
			later(0.8, function()
				if Theme.reducedMotion or not canvas.Parent then
					return
				end
				canvas.Position = UDim2.new(0.5, 8, 0.5, 0)
				tween(
					canvas,
					0.15,
					Enum.EasingStyle.Cubic,
					Enum.EasingDirection.Out,
					{ Position = UDim2.fromScale(0.5, 0.5) }
				)
			end)
			hold(4.8, skip)
			for _, bar in bars do
				tween(
					bar,
					0.4,
					Enum.EasingStyle.Cubic,
					Enum.EasingDirection.In,
					{ Size = UDim2.new(1, 0, 0, 0) }
				)
			end
			finish(screen, canvas, veil, 0.4)
		end)
	end

	-- ─── Récompense réclamée (moyen, 2,6 s ; quêtes du jour : pièces seulement) ──
	local function claimed(rewards: { [string]: any }, coinsOnly: boolean)
		local slots: { { key: string, amount: number } } = {}
		for _, entry in { { "prestige", "cur_prestige" }, { "notoriety", "cur_notoriete" } } do
			local amount = rewards[entry[1]]
			if type(amount) == "number" and amount > 0 then
				table.insert(slots, { key = entry[2], amount = amount })
			end
		end
		if #slots == 0 then
			return
		end
		run(function()
			local screen, canvas, veil = newLayers()
			local pitch = 240
			local origin = 960 - (#slots - 1) * pitch / 2
			for i, slot in slots do
				local center = Vector2.new(origin + (i - 1) * pitch, 540)
				local holder = Instance.new("Frame")
				holder.BackgroundTransparency = 1
				holder.Size = UDim2.fromOffset(240, 240)
				holder.AnchorPoint = Vector2.new(0.5, 0.5)
				holder.Position = UDim2.fromOffset(center.X, center.Y)
				holder.Parent = canvas
				local frame =
					image(holder, "qa_slot_recompense", Vector2.new(120, 120), Vector2.new(240, 240), 2)
				frame.Visible = not coinsOnly
				local icon = image(holder, slot.key, Vector2.new(120, 100), Vector2.new(120, 120), 3)
				icon.Visible = not coinsOnly
				local qty =
					text(holder, `+{slot.amount}`, Vector2.new(120, 190), 200, 40, Color3.new(1, 1, 1), 4)
				qty.Visible = not coinsOnly
				if not coinsOnly then
					later((i - 1) * 0.09, function()
						if holder.Parent then
							popIn(holder, 0.32)
						end
					end)
				end
				-- 8 pièces par case, vol en courbe de Bézier vers le compteur en haut à droite.
				for c = 1, 8 do
					later(0.9 + (i - 1) * 0.04 + (c - 1) * 0.04, function()
						if not canvas.Parent or Theme.reducedMotion then
							return
						end
						local coin = image(canvas, slot.key, center, Vector2.new(56, 56), 9)
						-- Compteur de monnaie en haut à droite : repère de l'écran converti dans le repère du canevas.
						local canvasScale = canvas:FindFirstChildOfClass("UIScale")
						local scaleValue = if canvasScale then math.max(canvasScale.Scale, 0.01) else 1
						local screenTarget = Vector2.new(gui.AbsoluteSize.X - 175, 90)
						local target = (screenTarget - canvas.AbsolutePosition) / scaleValue
						local control = (center + target) / 2 + Vector2.new(0, -300)
						local startClock = os.clock()
						local connection: RBXScriptConnection
						connection = RunService.Heartbeat:Connect(function()
							local t = math.clamp((os.clock() - startClock) / 0.8, 0, 1)
							local e = t * t * t
							local a = center:Lerp(control, e)
							local b = control:Lerp(target, e)
							local p = a:Lerp(b, e)
							coin.Position = UDim2.fromOffset(p.X, p.Y)
							if t >= 1 or not coin.Parent then
								connection:Disconnect()
								coin:Destroy()
							end
						end)
					end)
				end
			end
			hold(if coinsOnly then 1.8 else 1.95)
			finish(screen, canvas, veil, 0.35)
		end)
	end

	-- ─── Discrets : s'appliquent à des éléments existants (carte de suivi, ligne d'objectif) ──
	local function flashCard(target: GuiObject)
		local overlay = Instance.new("ImageLabel")
		overlay.BackgroundTransparency = 1
		overlay.Image = img("qa_carte_flash")
		overlay.ImageColor3 = fx.yel
		overlay.ImageTransparency = 1
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.ZIndex = 20
		overlay.Active = false
		overlay.Parent = target
		later(0.9, function()
			if not overlay.Parent then
				return
			end
			local up = TweenService:Create(
				overlay,
				TweenInfo.new(0.3, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
				{ ImageTransparency = 0.1 }
			)
			up:Play()
			up.Completed:Once(function()
				local down = TweenService:Create(
					overlay,
					TweenInfo.new(0.3, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
					{ ImageTransparency = 1 }
				)
				down:Play()
				down.Completed:Once(function()
					overlay:Destroy()
				end)
			end)
		end)
	end

	-- Objectif terminé (0,9 s, sans bannière) : la case saute, une rayure verte barre le texte.
	local function objectiveDone(box: GuiObject, label: GuiObject)
		popIn(box, 0.3)
		local stripe = Instance.new("ImageLabel")
		stripe.BackgroundTransparency = 1
		stripe.Image = img("qa_rayure")
		stripe.ImageColor3 = fx.grn
		stripe.AnchorPoint = Vector2.new(0, 0.5)
		stripe.Position = UDim2.fromScale(0, 0.5)
		stripe.Size = UDim2.new(0, 0, 0, 6)
		stripe.ZIndex = label.ZIndex + 2
		stripe.Active = false
		stripe.Parent = label
		later(0.15, function()
			if stripe.Parent then
				tween(
					stripe,
					0.27,
					Enum.EasingStyle.Cubic,
					Enum.EasingDirection.Out,
					{ Size = UDim2.new(1, 0, 0, 6) }
				)
			end
		end)
		later(0.9, function()
			stripe:Destroy()
		end)
	end

	-- Progression (0,6 s) : le compteur saute en jaune ; « +1 » à droite, hors du titre, monte en s'effaçant.
	local function progress(counter: GuiObject)
		local chip = Instance.new("ImageLabel")
		chip.BackgroundTransparency = 1
		chip.Image = img("qa_pastille_compteur")
		chip.AnchorPoint = Vector2.new(0, 0.5)
		chip.Size = UDim2.fromOffset(75, 26)
		chip.Position = UDim2.new(1, 8, 0.5, 0)
		chip.ImageTransparency = 1
		chip.ZIndex = counter.ZIndex + 3
		chip.Active = false
		chip.Parent = counter
		local plus = Instance.new("TextLabel")
		plus.BackgroundTransparency = 1
		plus.Size = UDim2.fromScale(1, 1)
		plus.Text = "+1"
		plus.FontFace = Theme.Font.title
		plus.TextSize = 18
		plus.TextColor3 = fx.ink
		plus.TextTransparency = 1
		plus.ZIndex = chip.ZIndex + 1
		plus.Parent = chip
		tween(
			chip,
			0.3,
			Enum.EasingStyle.Cubic,
			Enum.EasingDirection.Out,
			{ ImageTransparency = 0, Position = UDim2.new(1, 8, 0.5, -15) }
		)
		tween(plus, 0.3, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out, { TextTransparency = 0 })
		later(0.3, function()
			if chip.Parent then
				tween(chip, 0.3, Enum.EasingStyle.Cubic, Enum.EasingDirection.In, { ImageTransparency = 1 })
				tween(plus, 0.3, Enum.EasingStyle.Cubic, Enum.EasingDirection.In, { TextTransparency = 1 })
			end
		end)
		later(0.65, function()
			chip:Destroy()
		end)
	end

	return {
		questTaken = questTaken,
		questDone = questDone,
		chapterDone = chapterDone,
		grandMoment = grandMoment,
		claimed = claimed,
		flashCard = flashCard,
		objectiveDone = objectiveDone,
		progress = progress,
		setHidden = function(value: boolean)
			hidden = value
			gui.Enabled = not value
		end,
	}
end

return QuestFX
