--!strict
-- LogoAssembly — assemblage animé du logo Soulstrike en interface (pas de vidéo possible sur le compte).
-- Implémentation de RÉFÉRENCE écrite par Claude Desktop (2026-11-30) : à copier tel quel dans
-- src/client/UI/LogoAssembly.luau, avec LogoRigData.luau (généré par assets/blender/ui/logo_pack.py) à côté.
-- Reproduit image par image assets/blender/ui/renders/logo_anim/logo_0001…0118.png (24 i/s, 4,875 s).
--
-- Utilisation :
--   local logo = LogoAssembly.create(parentGui, {
--       sheets = { LogoSheet_A = "rbxassetid://…", LogoSheet_B = "rbxassetid://…", LogoSheet_C = "rbxassetid://…" },
--       -- une entrée par planche listée dans LogoRigData.sheets (haute résolution : 3 planches)
--       glow = "rbxassetid://…",   -- assets/ui/sprites/glow_radial.png (déjà téléversé : Config/UIImages)
--   })
--   -- Taille : le ratio (FitWithinMaxSize) fait tenir le logo DANS la taille donnée -> hauteur = largeur × 16/9 ÷ ratio
--   logo.frame.Position = UDim2.fromScale(0.4949, 0.3612); logo.frame.Size = UDim2.fromScale(0.634, 0.8038)
--   logo.play()            -- animation complète (assemblage puis respiration jusqu'à 4,875 s)
--   logo.showFinal()       -- état final, sans animation (réglage « Réduire les animations »)
--   logo.exit(0.45)        -- sortie : grossit ×1,6 et disparaît en fondu
--   logo.destroy()

local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Rig = require(script.Parent:WaitForChild("LogoRigData")) :: any

-- sheets : id par nom de planche (Rig.sheets : LogoSheet_A, LogoSheet_B, LogoSheet_C…) ; sheetA / sheetB : ancienne forme
export type Sheets = { sheets: { [string]: string }?, sheetA: string?, sheetB: string?, glow: string }
export type Logo = {
	frame: CanvasGroup,
	play: () -> (),
	showFinal: () -> (),
	exit: (seconds: number?) -> (),
	destroy: () -> (),
}

local LogoAssembly = {}

-- Interpolation entre images clés : lissée (ease in-out, comme les courbes Bézier par défaut de Blender),
-- valeur constante avant la première et après la dernière clé.
local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end

local function sample(keys: { { number } }?, t: number, index: number, default: number): number
	if not keys or #keys == 0 then
		return default
	end
	local first, last = keys[1], keys[#keys]
	if t <= first[1] then
		return first[index]
	end
	if t >= last[1] then
		return last[index]
	end
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t <= b[1] then
			local span = b[1] - a[1]
			local u = if span > 0 then smooth((t - a[1]) / span) else 1
			return a[index] + (b[index] - a[index]) * u
		end
	end
	return last[index]
end

local function hex(s: string): Color3
	return Color3.fromHex(s)
end

type Layer = { data: any, gui: ImageLabel, scale: UIScale }

function LogoAssembly.create(parent: Instance, sheets: Sheets): Logo
	local box = Rig.box

	local group = Instance.new("CanvasGroup")
	group.Name = "LogoAssembly"
	group.BackgroundTransparency = 1
	group.AnchorPoint = Vector2.new(0.5, 0.5)
	group.Size = UDim2.fromScale(0.5, 0.5 * 16 / 9 / box.aspect) -- largeur 50 % en 16:9 (hauteur 0 = logo écrasé)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = box.aspect
	ratio.DominantAxis = Enum.DominantAxis.Width
	ratio.Parent = group

	-- Racine : pivote / tremble / respire autour du point `root.pivot` (fractions de la boîte du logo).
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.AnchorPoint = Vector2.new(Rig.root.pivot[1], Rig.root.pivot[2])
	root.Position = UDim2.fromScale(Rig.root.pivot[1], Rig.root.pivot[2])
	root.Parent = group
	local rootScale = Instance.new("UIScale")
	rootScale.Parent = root

	local layers: { Layer } = {}
	for _, d in Rig.layers do
		local img = Instance.new("ImageLabel")
		img.Name = d.name
		img.BackgroundTransparency = 1
		img.AnchorPoint = Vector2.new(d.anchor[1], d.anchor[2])
		img.Position = UDim2.fromScale(d.pos[1], d.pos[2])
		img.Size = UDim2.fromScale(d.size[1], d.size[2])
		img.ZIndex = d.z
		img.ScaleType = Enum.ScaleType.Stretch
		if d.kind == "glow" then
			img.Image = sheets.glow
			img.ImageColor3 = hex(d.color)
			img.ImageTransparency = 1 - d.alpha
		else
			local byName = sheets.sheets
			local id = if byName then byName[d.sheet] else nil
			if not id then
				id = if d.sheet == "LogoSheet_A" then sheets.sheetA else sheets.sheetB
			end
			img.Image = id or ""
			img.ImageRectOffset = Vector2.new(d.rect[1], d.rect[2])
			img.ImageRectSize = Vector2.new(d.rect[3], d.rect[4])
		end
		local s = Instance.new("UIScale")
		s.Scale = 0
		s.Parent = img
		img.Parent = root
		table.insert(layers, { data = d, gui = img, scale = s })
	end

	local function apply(t: number)
		for _, l in layers do
			local d = l.data
			l.scale.Scale = sample(d.scale, t, 2, 1)
			l.gui.Rotation = sample(d.rot, t, 2, 0)
			local dx = sample(d.offset, t, 2, 0)
			local dy = sample(d.offset, t, 3, 0)
			l.gui.Position = UDim2.fromScale(d.pos[1] + dx, d.pos[2] + dy)
		end
		rootScale.Scale = sample(Rig.root.scale, t, 2, 1)
		local rx = sample(Rig.root.offset, t, 2, 0)
		local ry = sample(Rig.root.offset, t, 3, 0)
		root.Position = UDim2.fromScale(Rig.root.pivot[1] + rx, Rig.root.pivot[2] + ry)
	end

	local connection: RBXScriptConnection? = nil
	local function stop()
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end

	-- Précharge les planches dès la création (un ImageLabel dans une SurfaceGui désactivée ne charge rien) ; play()
	-- n'engage l'horloge qu'une fois tout chargé (3 s au plus), sinon les lettres de la planche C arrivent en retard
	-- et on voit leurs silhouettes blanches seules.
	local preloaded = false
	task.spawn(function()
		local toLoad: { Instance } = {}
		for _, l in layers do
			table.insert(toLoad, l.gui)
		end
		pcall(ContentProvider.PreloadAsync, ContentProvider, toLoad)
		preloaded = true
	end)

	local playToken = 0
	local function play()
		stop()
		playToken += 1
		local token = playToken
		group.GroupTransparency = 0.99 -- invisible pendant l'échauffement
		apply(0)
		task.spawn(function()
			local waitStart = os.clock()
			while not preloaded and os.clock() - waitStart < 3 do
				task.wait()
				if token ~= playToken then
					return
				end
			end
			if token ~= playToken then
				return
			end
			-- Échauffement : les planches ne partent au GPU qu'au premier affichage ; sans cela les lettres de la
			-- planche C (invisibles avant 0,4 s) arrivent en retard (silhouettes blanches seules).
			local saved: { number } = {}
			for i, l in layers do
				saved[i] = l.gui.ImageTransparency
				l.scale.Scale = 1
				l.gui.ImageTransparency = 0.985
			end
			local warmStart = os.clock()
			repeat
				RunService.RenderStepped:Wait()
				local all = true
				for _, l in layers do
					if not l.gui.IsLoaded then
						all = false
						break
					end
				end
			until all or os.clock() - warmStart > 3 or token ~= playToken
			for _ = 1, 8 do
				RunService.RenderStepped:Wait()
			end
			for i, l in layers do
				l.gui.ImageTransparency = saved[i]
			end
			apply(0)
			group.GroupTransparency = 0
			if token ~= playToken then
				return
			end
			local start = os.clock()
			connection = RunService.RenderStepped:Connect(function()
				local t = os.clock() - start
				apply(math.min(t, Rig.duration))
				if t >= Rig.duration then
					stop()
				end
			end)
		end)
	end

	local function showFinal()
		stop()
		playToken += 1
		group.GroupTransparency = 0
		apply(Rig.duration)
	end

	local function exit(seconds: number?)
		stop()
		local info = TweenInfo.new(seconds or 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(rootScale, info, { Scale = rootScale.Scale * 1.6 }):Play()
		TweenService:Create(group, info, { GroupTransparency = 1 }):Play()
	end

	local function destroy()
		stop()
		playToken += 1
		group:Destroy()
	end

	apply(0)
	group.Parent = parent
	return { frame = group, play = play, showFinal = showFinal, exit = exit, destroy = destroy }
end

return LogoAssembly
