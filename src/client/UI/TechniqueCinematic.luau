--!strict
-- Cinématique de super-technique en match (« cut-in » d'anime, DA Arène) : voile, bandes cinéma penchées,
-- bandeau portrait qui glisse depuis le côté de l'équipe, nom de la technique qui claque, effet selon le preset
-- de Config/TechniqueFX, flash et secousse à l'impact. Tout le rendu vient de la config (couleurs, durée, son,
-- portrait) ; les assets 3D (animation, modèle) seront joués par le match en 3D quand il existera.
--
--   TechniqueCinematic.play(screenGui, {
--       techniqueId = "blazing_cyclone", techniqueName = "Cyclone Ardent",
--       playerName = "K. Brasier", side = "home",
--   })  -- bloque jusqu'à la fin (lancer dans task.spawn pour ne pas bloquer)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local TechniqueFX = require(Config:WaitForChild("TechniqueFX"))
local UIImages = require(Config:WaitForChild("UIImages"))
local Theme = require(script.Parent.Theme)

local color = Theme.Color
local font = Theme.Font

export type Info = {
	techniqueId: string?,
	techniqueName: string,
	playerName: string?,
	side: ("home" | "away")?,
}

local TechniqueCinematic = {}

local function tween(
	target: Instance,
	seconds: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
)
	local t = TweenService:Create(
		target,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function box(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

local function glow(parent: Instance, tint: Color3, size: number, z: number): ImageLabel?
	local id = UIImages.get("sprite_glow")
	if not id then
		return nil
	end
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Image = id
	image.ImageColor3 = tint
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(size, size)
	image.ZIndex = z
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.DominantAxis = Enum.DominantAxis.Height
	aspect.Parent = image
	image.Parent = parent
	return image
end

-- ─── Effets (preset) ────────────────────────────────────────────────────────
-- Chaque effet dessine dans `layer` (plein écran) et dure environ `t` secondes.

type Effect = (layer: Frame, fx: TechniqueFX.FX, t: number, rng: Random) -> ()

local function burst(
	layer: Frame,
	fx: TechniqueFX.FX,
	t: number,
	rng: Random,
	count: number,
	w: number,
	h: number
)
	for _ = 1, count do
		local angle = rng:NextNumber(0, math.pi * 2)
		local shard = box(layer, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(w, h),
			Rotation = math.deg(angle),
			BackgroundColor3 = if rng:NextNumber() < 0.5 then fx.color else fx.accent,
			ZIndex = 4,
		})
		local distance = rng:NextNumber(0.25, 0.6)
		tween(shard, t * 0.6, {
			Position = UDim2.fromScale(
				0.5 + math.cos(angle) * distance,
				0.5 + math.sin(angle) * distance * 1.6
			),
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(w * 1.8, h * 0.5),
		})
	end
end

local EFFECTS: { [string]: Effect } = {
	blaze = function(layer, fx, t, rng)
		local core = glow(layer, fx.color, 0.2, 2)
		if core then
			tween(core, t * 0.35, { Size = UDim2.fromScale(1.4, 1.4) }, Enum.EasingStyle.Back)
		end
		-- Spirale de flammes : anneaux de braises qui tournent en grandissant.
		-- Anneaux carrés (UIAspectRatioConstraint) : la spirale reste ronde sur tout format d'écran.

		for ring = 1, 3 do
			local spinner = box(layer, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.55),
				Size = UDim2.fromScale(0.2, 0.2),
				BackgroundTransparency = 1,
				ZIndex = 3,
			})
			local aspect = Instance.new("UIAspectRatioConstraint")
			aspect.DominantAxis = Enum.DominantAxis.Height
			aspect.Parent = spinner
			for i = 1, 10 do
				local a = (i / 10) * math.pi * 2
				local tint = if i % 3 == 0 then fx.accent else fx.color
				-- Lames pleines (et non des halos) : elles se détachent de la lueur centrale.
				local blade = box(spinner, { BackgroundColor3 = if i % 2 == 0 then color.white else tint })
				local round = Instance.new("UICorner")
				round.CornerRadius = UDim.new(0.5, 0)
				round.Parent = blade
				local flame: GuiObject = blade
				flame.AnchorPoint = Vector2.new(0.5, 0.5)
				flame.Position = UDim2.fromScale(0.5 + math.cos(a) * 0.5, 0.5 + math.sin(a) * 0.5)
				flame.Size = UDim2.fromScale(0.36 - ring * 0.06, 0.07)
				flame.Rotation = math.deg(a) + 90
				flame.ZIndex = 3
				flame.Parent = spinner
			end
			tween(spinner, t * 0.75, {
				Size = UDim2.fromScale(0.45 + ring * 0.22, 0.45 + ring * 0.22),
				Rotation = 300 * (if ring % 2 == 0 then -1 else 1),
			})
			task.delay(t * 0.5, function()
				for _, flame in spinner:GetChildren() do
					if flame:IsA("ImageLabel") then
						tween(flame, t * 0.3, { ImageTransparency = 1 })
					elseif flame:IsA("Frame") then
						tween(flame, t * 0.3, { BackgroundTransparency = 1 })
					end
				end
			end)
		end
		burst(layer, fx, t, rng, 22, 22, 8)
	end,
	frost = function(layer, fx, t, rng)
		local core = glow(layer, fx.accent, 0.3, 2)
		if core then
			tween(core, t * 0.3, { Size = UDim2.fromScale(1.1, 1.1) })
		end
		burst(layer, fx, t, rng, 24, 46, 5)
		-- Lame : trait blanc en diagonale qui tranche l'écran.
		local blade = box(layer, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(0, 0, 0, 8),
			Rotation = -24,
			BackgroundColor3 = fx.accent,
			ZIndex = 5,
		})
		tween(blade, t * 0.25, { Size = UDim2.new(1.6, 0, 0, 8) })
		task.delay(t * 0.35, function()
			tween(blade, t * 0.3, { BackgroundTransparency = 1, Size = UDim2.new(1.6, 0, 0, 1) })
		end)
	end,
	storm = function(layer, fx, t, rng)
		for bolt = 1, 3 do
			task.delay((bolt - 1) * t * 0.12, function()
				local x = rng:NextNumber(0.25, 0.75)
				local y = 0
				for _ = 1, 6 do
					local nx, ny = x + rng:NextNumber(-0.08, 0.08), y + 1 / 6
					local seg = box(layer, {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale((x + nx) / 2, (y + ny) / 2),
						Size = UDim2.new(0, 6, 0.19, 0),
						Rotation = math.deg(math.atan2(-(nx - x) * 1.8, 1 / 6)),
						BackgroundColor3 = if bolt == 2 then fx.accent else fx.color,
						ZIndex = 4,
					})
					tween(seg, t * 0.4, { BackgroundTransparency = 1 })
					x, y = nx, ny
				end
			end)
		end
	end,
	gale = function(layer, fx, t, rng)
		for i = 1, 14 do
			local streak = box(layer, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(-0.3, rng:NextNumber(0.1, 0.9)),
				Size = UDim2.new(rng:NextNumber(0.2, 0.45), 0, 0, rng:NextInteger(3, 9)),
				Rotation = -12,
				BackgroundColor3 = if i % 3 == 0 then fx.accent else fx.color,
				BackgroundTransparency = 0.15,
				ZIndex = 3,
			})
			task.delay(rng:NextNumber(0, t * 0.3), function()
				tween(
					streak,
					t * 0.45,
					{ Position = UDim2.fromScale(1.3, streak.Position.Y.Scale - 0.12) },
					Enum.EasingStyle.Quad
				)
			end)
		end
	end,
	hand = function(layer, fx, t, _rng)
		-- Sceau géant : glow + trois anneaux qui s'ouvrent, puis le « choc ».
		local core = glow(layer, fx.color, 0.1, 2)
		if core then
			tween(core, t * 0.4, { Size = UDim2.fromScale(1.3, 1.3) }, Enum.EasingStyle.Back)
		end
		for ring = 1, 3 do
			local disc = box(layer, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.05, 0.05),
				BackgroundTransparency = 1,
				ZIndex = 3,
			})
			local aspect = Instance.new("UIAspectRatioConstraint")
			aspect.Parent = disc
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = disc
			local stroke = Instance.new("UIStroke")
			stroke.Color = if ring == 2 then fx.accent else fx.color
			stroke.Thickness = 10 - ring * 2
			stroke.Parent = disc
			task.delay((ring - 1) * t * 0.1, function()
				tween(disc, t * 0.5, { Size = UDim2.fromScale(0.5 + ring * 0.25, 0.5 + ring * 0.25) })
				tween(stroke, t * 0.5, { Transparency = 1 })
			end)
		end
	end,
	wall = function(layer, fx, t, _rng)
		for i = 1, 7 do
			local panel = box(layer, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.08 + i * 0.12, 1.05),
				Size = UDim2.fromScale(0.1, 0.75),
				Rotation = -6,
				BackgroundColor3 = if i % 2 == 0 then fx.accent else fx.color,
				BackgroundTransparency = 0.2,
				ZIndex = 3,
			})
			task.delay(i * t * 0.03, function()
				tween(
					panel,
					t * 0.3,
					{ Position = UDim2.fromScale(0.08 + i * 0.12, 0.2) },
					Enum.EasingStyle.Back
				)
				task.delay(t * 0.55, function()
					tween(panel, t * 0.25, { BackgroundTransparency = 1 })
				end)
			end)
		end
	end,
	aura = function(layer, fx, t, _rng)
		for pulse = 1, 3 do
			task.delay((pulse - 1) * t * 0.15, function()
				local g = glow(layer, if pulse == 2 then fx.accent else fx.color, 0.2, 2)
				if g then
					tween(g, t * 0.5, { Size = UDim2.fromScale(1.2, 1.2), ImageTransparency = 1 })
				end
			end)
		end
	end,
}

-- ─── Lecture ────────────────────────────────────────────────────────────────

function TechniqueCinematic.play(parent: Instance, info: Info)
	local fx = (info.techniqueId and TechniqueFX.get(info.techniqueId))
		or {
			preset = "aura",
			color = color.cyan,
			accent = color.white,
			duration = TechniqueFX.DEFAULT_DURATION,
		} :: TechniqueFX.FX
	local reduced = Theme.reducedMotion
	local t = if reduced then TechniqueFX.REDUCED_DURATION else fx.duration
	local fromLeft = info.side ~= "away"
	local rng = Random.new()

	local root = box(parent, {
		Name = "TechniqueCinematic",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 50,
		ClipsDescendants = true,
	})
	local canvas = Instance.new("CanvasGroup")
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.BackgroundTransparency = 1
	canvas.ZIndex = 50
	canvas.Parent = root

	-- Voile + bandes cinéma penchées.
	local veil = box(canvas, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.abyss,
		BackgroundTransparency = 1,
		ZIndex = 1,
	})
	tween(veil, 0.15, { BackgroundTransparency = 0.3 })
	for _, top in { true, false } do
		local band = box(canvas, {
			AnchorPoint = Vector2.new(0.5, if top then 1 else 0),
			Position = UDim2.fromScale(0.5, if top then 0 else 1),
			Size = UDim2.fromScale(1.3, 0.16),
			Rotation = -3,
			BackgroundColor3 = color.night,
			ZIndex = 6,
		})
		local edge = box(band, {
			AnchorPoint = Vector2.new(0, if top then 1 else 0),
			Position = UDim2.fromScale(0, if top then 1 else 0),
			Size = UDim2.new(1, 0, 0, 4),
			BackgroundColor3 = fx.color,
			ZIndex = 7,
		})
		edge.Name = "Edge"
		tween(band, 0.25, { Position = UDim2.fromScale(0.5, if top then 0.14 else 0.86) })
	end

	-- Effet.
	local layer = box(canvas, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 })
	if not reduced then
		local effect = EFFECTS[fx.preset] or EFFECTS.aura
		task.spawn(effect, layer, fx, t, rng)
	end

	-- Bandeau portrait (côté de l'équipe) avec le nom du joueur.
	local strip = box(canvas, {
		AnchorPoint = Vector2.new(if fromLeft then 0 else 1, 0.5),
		Position = UDim2.fromScale(if fromLeft then -0.6 else 1.6, 0.3),
		Size = UDim2.fromScale(0.46, 0.2),
		Rotation = 0, -- pas de rotation : Roblox ne découpe pas (ClipsDescendants) un cadre tourné
		BackgroundColor3 = color.night,
		ClipsDescendants = true, -- le portrait reste dans le bandeau
		ZIndex = 8,
	})
	box(strip, {
		AnchorPoint = Vector2.new(if fromLeft then 1 else 0, 0),
		Position = UDim2.fromScale(if fromLeft then 1 else 0, 0),
		Size = UDim2.new(0, 10, 1, 0),
		BackgroundColor3 = fx.color,
		ZIndex = 9,
	})
	local portraitId = (fx.portrait and UIImages.get(fx.portrait)) or UIImages.get("featured_recruit")
	if portraitId then
		local portrait = Instance.new("ImageLabel")
		portrait.BackgroundTransparency = 1
		portrait.Image = portraitId
		-- Cadrage buste : l'image (plein pied) est agrandie et calée sur le haut, la tête reste visible.
		portrait.ScaleType = Enum.ScaleType.Fit
		portrait.AnchorPoint = Vector2.new(if fromLeft then 1 else 0, 0)
		portrait.Position = UDim2.new(if fromLeft then 1 else 0, if fromLeft then -14 else 14, -0.08, 0)
		portrait.Size = UDim2.fromScale(0.36, 2.2)
		portrait.ZIndex = 9
		portrait.Parent = strip
	end
	if info.playerName then
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.FontFace = font.title
		name.TextScaled = true
		name.TextColor3 = color.white
		name.Text = ClubName.upper(info.playerName)
		name.TextXAlignment = if fromLeft then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		name.AnchorPoint = Vector2.new(if fromLeft then 0 else 1, 0.5)
		name.Position = UDim2.fromScale(if fromLeft then 0.06 else 0.94, 0.5)
		name.Size = UDim2.fromScale(0.52, 0.42)
		name.ZIndex = 10
		name.Parent = strip
	end
	tween(strip, 0.3, { Position = UDim2.fromScale(if fromLeft then 0 else 1, 0.3) }, Enum.EasingStyle.Back)

	-- Nom de la technique : claque au centre.
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.FontFace = font.impact
	title.TextScaled = true
	title.TextColor3 = color.white
	title.Text = ClubName.upper(info.techniqueName) .. " !"
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.62)
	title.Size = UDim2.fromScale(0.8, 0.16)
	title.Rotation = -4
	title.ZIndex = 12
	local stroke = Instance.new("UIStroke")
	stroke.Color = fx.color
	stroke.Thickness = 4
	stroke.Parent = title
	local scale = Instance.new("UIScale")
	scale.Scale = if reduced then 1 else 2.4
	scale.Parent = title
	title.TextTransparency = 1
	title.Parent = canvas
	task.delay(0.12, function()
		title.TextTransparency = 0
		if not reduced then
			tween(scale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end)

	-- Son (facultatif).
	if fx.sound then
		local sound = Instance.new("Sound")
		sound.SoundId = fx.sound
		sound.Volume = 0.8
		sound.Parent = SoundService
		sound:Play()
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end

	-- Impact : flash blanc + secousse, aux deux tiers.
	if not reduced then
		task.delay(t * 0.45, function()
			local flash = box(canvas, {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = color.white,
				BackgroundTransparency = 0.2,
				ZIndex = 20,
			})
			tween(flash, 0.25, { BackgroundTransparency = 1 })
			for i = 1, 6 do
				canvas.Position = UDim2.fromOffset(rng:NextInteger(-10, 10), rng:NextInteger(-8, 8))
				task.wait(0.03 + i * 0.005)
			end
			canvas.Position = UDim2.new()
		end)
	end

	-- Sortie.
	task.wait(t - 0.25)
	tween(canvas, 0.25, { GroupTransparency = 1 })
	task.wait(0.25)
	root:Destroy()
end

return TechniqueCinematic
