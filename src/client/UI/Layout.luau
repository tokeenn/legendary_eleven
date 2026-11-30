--!strict
-- Mise en page responsive « Arène » (UI-006, spec assets/blender/PROMPT_Studio_Arene.md § 10).
--
-- Remplace le cadre fixe 1280×720 centré : le contenu est réparti en groupes ancrés aux bords de la zone de
-- sécurité (ScreenInsets = CoreUISafeInsets), chacun mis à l'échelle par un UIScale de facteur
--   s = clamp(hauteur utile / 720, 0,6, 1,5).
-- Chaque groupe couvre toute la zone utile, exprimée en px de référence (largeur L.width × hauteur L.height,
-- L.height ≈ 720 sauf aux bornes de l'échelle) : un enfant se positionne en px de référence depuis le bord
-- d'ancrage du groupe (voir L.place). La largeur en plus d'un écran large s'ajoute donc « au milieu ».
-- Le fond (L.background) vit dans un ScreenGui frère sans insets, plein écran, non mis à l'échelle.
--
-- Usage :
--   local L = Layout.attach(screenGui, { compactBelow = 1340 })
--   L.place("BottomRight", bouton, 40, 32)      -- 40 px du bord droit, 32 px du bas (réf.)
--   local stop = L.onChanged(function() relayout(L.compact) end)
--   ...
--   L.destroy()

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local REF_HEIGHT = 720
local MIN_SCALE = 0.6
local MAX_SCALE = 1.5
local DEFAULT_COMPACT_BELOW = 1100

export type GroupName = "TopLeft" | "TopCenter" | "TopRight" | "Left" | "Right" | "BottomLeft" | "BottomRight"

export type Options = {
	-- Largeur de référence (largeur utile / s) sous laquelle on passe au gabarit compact.
	compactBelow: number?,
	-- Nom du ScreenGui de fond (défaut : "<nom>_Background").
	backgroundName: string?,
}

export type Layout = {
	groups: { [GroupName]: Frame },
	background: Frame,
	-- Facteur d'échelle courant (px réels par px de référence).
	scale: number,
	-- Zone utile en px de référence.
	width: number,
	height: number,
	compact: boolean,
	touchOnly: boolean,
	-- Place `child` dans le groupe, à `x`, `y` px de référence du bord d'ancrage (vers l'intérieur).
	-- Pour un axe centré (TopCenter en x, Left / Right en y), x / y sont un décalage signé depuis le centre.
	place: (group: GroupName, child: GuiObject, x: number?, y: number?) -> (),
	-- Taille de texte de référence garantissant `floor` px réels après échelle (§ 8, planchers mobiles).
	textSize: (ref: number, floor: number?) -> number,
	-- Appelle `fn(L)` à chaque changement d'échelle, de taille ou de gabarit. Renvoie une fonction de déconnexion.
	onChanged: (fn: (Layout) -> ()) -> () -> (),
	destroy: () -> (),
}

local ANCHORS: { [GroupName]: Vector2 } = {
	TopLeft = Vector2.new(0, 0),
	TopCenter = Vector2.new(0.5, 0),
	TopRight = Vector2.new(1, 0),
	Left = Vector2.new(0, 0.5),
	Right = Vector2.new(1, 0.5),
	BottomLeft = Vector2.new(0, 1),
	BottomRight = Vector2.new(1, 1),
}

local GROUP_ORDER: { GroupName } =
	{ "TopLeft", "TopCenter", "TopRight", "Left", "Right", "BottomLeft", "BottomRight" }

local Layout = {}

-- Écran tactile sans clavier : les pastilles de touche (B / Y / X) deviennent des icônes.
function Layout.isTouchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- Décalage signé depuis le bord d'ancrage : 0 → vers la droite / le bas, 1 → vers la gauche / le haut, 0,5 → tel quel.
local function edgeOffset(anchor: number, value: number): number
	if anchor >= 1 then
		return -value
	end
	return value
end

-- Verrouille l'orientation paysage (§ 10 : portrait non pris en charge).
local function lockLandscape(screenGui: ScreenGui)
	local playerGui = screenGui:FindFirstAncestorOfClass("PlayerGui")
	if playerGui and playerGui.ScreenOrientation ~= Enum.ScreenOrientation.LandscapeSensor then
		playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
	end
end

function Layout.attach(screenGui: ScreenGui, opts: Options?): Layout
	local options: Options = opts or {}
	local compactBelow = options.compactBelow or DEFAULT_COMPACT_BELOW

	screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Fond plein écran : ScreenGui frère, sans insets, juste sous le contenu.
	local backgroundGui = Instance.new("ScreenGui")
	backgroundGui.Name = options.backgroundName or (screenGui.Name .. "_Background")
	backgroundGui.ScreenInsets = Enum.ScreenInsets.None
	backgroundGui.IgnoreGuiInset = true
	backgroundGui.ResetOnSpawn = screenGui.ResetOnSpawn
	backgroundGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	backgroundGui.DisplayOrder = screenGui.DisplayOrder - 1
	backgroundGui.Enabled = screenGui.Enabled

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.BackgroundTransparency = 1
	background.BorderSizePixel = 0
	background.Size = UDim2.fromScale(1, 1)
	background.Parent = backgroundGui

	local groups: { [GroupName]: Frame } = {} :: any
	local scales: { UIScale } = {}
	for _, name in GROUP_ORDER do
		local anchor = ANCHORS[name]
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.AnchorPoint = anchor
		frame.Position = UDim2.fromScale(anchor.X, anchor.Y)
		frame.Size = UDim2.fromOffset(1280, REF_HEIGHT)
		frame.Parent = screenGui
		local uiScale = Instance.new("UIScale")
		uiScale.Parent = frame
		groups[name] = frame
		table.insert(scales, uiScale)
	end

	local listeners: { (Layout) -> () } = {}
	local connections: { RBXScriptConnection } = {}
	local destroyed = false

	local L: Layout
	L = {
		groups = groups,
		background = background,
		scale = 1,
		width = 1280,
		height = REF_HEIGHT,
		compact = false,
		touchOnly = Layout.isTouchOnly(),
		place = function(group: GroupName, child: GuiObject, x: number?, y: number?)
			local anchor = ANCHORS[group]
			child.AnchorPoint = anchor
			child.Position =
				UDim2.new(anchor.X, edgeOffset(anchor.X, x or 0), anchor.Y, edgeOffset(anchor.Y, y or 0))
			child.Parent = groups[group]
		end,
		textSize = function(ref: number, floor: number?): number
			if floor == nil then
				return ref
			end
			return math.max(ref, math.ceil(floor / L.scale))
		end,
		onChanged = function(fn: (Layout) -> ()): () -> ()
			table.insert(listeners, fn)
			return function()
				local index = table.find(listeners, fn)
				if index then
					table.remove(listeners, index)
				end
			end
		end,
		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(listeners)
			backgroundGui:Destroy()
			for _, frame in groups do
				frame:Destroy()
			end
		end,
	}

	-- Taille utile en px réels : celle du ScreenGui à insets (zone de sécurité) ; avant son premier rendu,
	-- la fenêtre de la caméra moins l'inset de la barre Roblox.
	local function usableSize(): Vector2
		local size = screenGui.AbsoluteSize
		if size.X > 0 and size.Y > 0 then
			return size
		end
		local camera = Workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1280, REF_HEIGHT)
		local inset = GuiService:GetGuiInset()
		return Vector2.new(viewport.X, math.max(1, viewport.Y - inset.Y))
	end

	local function recompute(notify: boolean)
		if destroyed then
			return
		end
		-- Filet : le fond ne doit jamais rester affiché quand l'écran est fermé (il couvrirait les autres GUI).
		backgroundGui.Enabled = screenGui.Enabled
		local size = usableSize()
		local s = math.clamp(size.Y / REF_HEIGHT, MIN_SCALE, MAX_SCALE)
		local width = size.X / s
		local height = size.Y / s
		local compact = width < compactBelow
		local touchOnly = Layout.isTouchOnly()

		local changed = math.abs(s - L.scale) > 1e-4
			or math.abs(width - L.width) > 0.5
			or math.abs(height - L.height) > 0.5
			or compact ~= L.compact
			or touchOnly ~= L.touchOnly

		L.scale, L.width, L.height, L.compact, L.touchOnly = s, width, height, compact, touchOnly
		for _, uiScale in scales do
			uiScale.Scale = s
		end
		local groupSize = UDim2.fromOffset(width, height)
		for _, frame in groups do
			frame.Size = groupSize
		end

		if notify and changed then
			for _, fn in table.clone(listeners) do
				task.spawn(fn, L)
			end
		end
	end

	local function syncParent()
		backgroundGui.Parent = screenGui.Parent
		lockLandscape(screenGui)
	end

	table.insert(
		connections,
		screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			recompute(true)
		end)
	)
	table.insert(
		connections,
		screenGui:GetPropertyChangedSignal("Enabled"):Connect(function()
			backgroundGui.Enabled = screenGui.Enabled
		end)
	)
	table.insert(
		connections,
		screenGui:GetPropertyChangedSignal("DisplayOrder"):Connect(function()
			backgroundGui.DisplayOrder = screenGui.DisplayOrder - 1
		end)
	)
	table.insert(connections, screenGui:GetPropertyChangedSignal("Parent"):Connect(syncParent))
	table.insert(
		connections,
		UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(function()
			recompute(true)
		end)
	)
	table.insert(
		connections,
		screenGui.Destroying:Connect(function()
			L.destroy()
		end)
	)

	syncParent()
	recompute(false)
	return L
end

return Layout
