--!strict
-- Panneau « ROUTES DE MATCH » (l'arbre des matchs), ouvert en parlant au PNJ des routes, d'après les maquettes de Design
-- (assets/blender/ui/renders/HUD_Routes_Branches.png et _2.png, spec PROMPT_UI_Quetes_Routes.md § 4).
-- Construit à l'échelle de la maquette (1920 × 1080) puis réduit par un UIScale. Les états viennent du serveur
-- (GetRoutes) : l'équipe d'un nœud verrouillé ou inconnu n'est jamais connue du client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local UIImages = require(Config:WaitForChild("UIImages"))
local Routes = require(Config:WaitForChild("Routes"))
local Npcs = require(Config:WaitForChild("Npcs"))

local Theme = require(script.Parent:WaitForChild("Theme"))

local RoutesUI = {}

local REF = Vector2.new(1920, 1080)
local CELL0 = Vector2.new(205, 343) -- centre de la case (1, 1)
local STEP = Vector2.new(104, 122)
local NODE = 88
local CREST = 60
local CHEST = 84
local BIG_CHEST = 100

local RARITY_NAME = {
	common = "COMMUN",
	rare = "RARE",
	epic = "ÉPIQUE",
	legendary = "LÉGENDAIRE",
	mythic = "MYTHIQUE",
}

-- Capitales avec accents (string.upper ne touche pas aux lettres accentuées).
local ACCENTS: { [string]: string } = {
	["é"] = "É",
	["è"] = "È",
	["ê"] = "Ê",
	["à"] = "À",
	["â"] = "Â",
	["ç"] = "Ç",
	["ô"] = "Ô",
	["û"] = "Û",
	["î"] = "Î",
}
local function upper(value: string): string
	local out = {}
	for _, code in utf8.codes(value) do
		local ch = utf8.char(code)
		table.insert(out, ACCENTS[ch] or string.upper(ch))
	end
	return table.concat(out)
end

local function img(key: string): string
	return UIImages.get(key) or ""
end

local function cellPos(c: number, r: number): Vector2
	return CELL0 + Vector2.new((c - 1) * STEP.X, (r - 1) * STEP.Y)
end

local function image(parent: Instance, key: string, center: Vector2, size: Vector2, z: number): ImageLabel
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency = 1
	i.Image = img(key)
	i.AnchorPoint = Vector2.new(0.5, 0.5)
	i.Position = UDim2.fromOffset(center.X, center.Y)
	i.Size = UDim2.fromOffset(size.X, size.Y)
	i.ZIndex = z
	i.ScaleType = Enum.ScaleType.Fit
	i.Parent = parent
	return i
end

-- Images 9-slice (slices.json : tailles et bords en pixels d'affichage, images enregistrées à 2×).
-- Roblox réduit toute image téléversée à 1024 px de côté au plus : les bords sont ramenés à la taille réelle.
local SLICES: { [string]: { size: Vector2, slice: { number } } } = {
	qb_panel = { size = Vector2.new(1560, 860), slice = { 60, 110, 60, 40 } },
	qb_tab = { size = Vector2.new(230, 58), slice = { 24, 0, 24, 0 } },
	qb_tab_sel = { size = Vector2.new(230, 58), slice = { 24, 0, 24, 0 } },
	qb_detail = { size = Vector2.new(800, 680), slice = { 40, 40, 40, 40 } },
	reward_slot = { size = Vector2.new(96, 96), slice = { 20, 20, 20, 20 } },
	btn_yellow = { size = Vector2.new(320, 80), slice = { 30, 20, 30, 20 } },
	btn_grey = { size = Vector2.new(320, 80), slice = { 30, 20, 30, 20 } },
	btn_navy = { size = Vector2.new(320, 80), slice = { 30, 20, 30, 20 } },
	rt_path_h = { size = Vector2.new(120, 16), slice = { 8, 0, 8, 0 } },
	rt_path_v = { size = Vector2.new(16, 120), slice = { 0, 8, 0, 8 } },
	rt_path_h_locked = { size = Vector2.new(120, 16), slice = { 8, 0, 8, 0 } },
	rt_path_v_locked = { size = Vector2.new(16, 120), slice = { 0, 8, 0, 8 } },
}

local function applySlice(i: ImageLabel | ImageButton, key: string)
	local spec = SLICES[key]
	local w, h = spec.size.X * 2, spec.size.Y * 2
	local f = math.min(1, 1024 / math.max(w, h)) -- réduction appliquée par Roblox
	local s = spec.slice
	i.Image = img(key)
	i.ScaleType = Enum.ScaleType.Slice
	i.SliceCenter = Rect.new(s[1] * 2 * f, s[2] * 2 * f, (w - s[3] * 2) * f, (h - s[4] * 2) * f)
	i.SliceScale = 0.5 / f
end

local function panel(parent: Instance, key: string, pos: Vector2, size: Vector2, z: number): ImageLabel
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency = 1
	applySlice(i, key)
	i.Position = UDim2.fromOffset(pos.X, pos.Y)
	i.Size = UDim2.fromOffset(size.X, size.Y)
	i.ZIndex = z
	i.Parent = parent
	return i
end

local function text(
	parent: Instance,
	value: string,
	pos: Vector2,
	size: Vector2,
	font: Font,
	textSize: number,
	color: Color3,
	align: Enum.TextXAlignment?,
	z: number?
): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromOffset(pos.X, pos.Y)
	t.Size = UDim2.fromOffset(size.X, size.Y)
	t.FontFace = font
	t.TextSize = textSize
	t.TextColor3 = color
	t.TextXAlignment = align or Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Center
	t.TextWrapped = true
	t.Text = value
	t.ZIndex = z or 5
	t.Parent = parent
	return t
end

local function button(
	parent: Instance,
	key: string,
	label: string,
	pos: Vector2,
	size: Vector2,
	color: Color3
)
	local b = Instance.new("ImageButton")
	b.BackgroundTransparency = 1
	applySlice(b, key)
	b.Position = UDim2.fromOffset(pos.X, pos.Y)
	b.Size = UDim2.fromOffset(size.X, size.Y)
	b.ZIndex = 6
	b.AutoButtonColor = true
	b.Parent = parent
	text(
		b,
		label,
		Vector2.new(0, -4),
		Vector2.new(size.X, size.Y),
		Theme.Font.title,
		34,
		color,
		Enum.TextXAlignment.Center,
		7
	)
	return b
end

export type Handle = {
	open: (npcId: string?) -> (),
	-- Ouvre sur une route (et sa branche en cours : sélection du nœud « open ») ; ids inconnus = ouverture normale.
	openAt: (routeId: string?, branchIndex: number?, npcId: string?) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	onClosed: (callback: () -> ()) -> (),
	onPlay: (callback: (routeId: string, nodeId: string) -> ()) -> (),
}

function RoutesUI.mount(
	playerGui: PlayerGui,
	getRoutes: (npcId: string?) -> any,
	claimChest: (string, string) -> any
): Handle
	local gui = Instance.new("ScreenGui")
	gui.Name = "RoutesUI"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local veil = Instance.new("TextButton")
	veil.Text = ""
	veil.AutoButtonColor = false
	veil.BackgroundColor3 = Theme.Color.abyss
	veil.BackgroundTransparency = 0.45
	veil.Size = UDim2.fromScale(1, 1)
	veil.Parent = gui

	local design = Instance.new("Frame")
	design.Name = "Design"
	design.BackgroundTransparency = 1
	design.AnchorPoint = Vector2.new(0.5, 0.5)
	design.Position = UDim2.fromScale(0.5, 0.5)
	design.Size = UDim2.fromOffset(REF.X, REF.Y)
	design.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = design
	local function refit()
		local v = gui.AbsoluteSize
		scale.Scale = math.min(v.X / REF.X, v.Y / REF.Y)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	refit()

	-- Cadre fixe : panneau, titre, légende.
	panel(design, "qb_panel", Vector2.new(135, 103), Vector2.new(1652, 874), 1)
	text(
		design,
		"ROUTES DE MATCH",
		Vector2.new(190, 112),
		Vector2.new(900, 70),
		Theme.Font.title,
		50,
		Theme.Color.white
	)
	local closeButton = Instance.new("TextButton")
	closeButton.BackgroundTransparency = 1
	closeButton.Text = "X"
	closeButton.FontFace = Theme.Font.title
	closeButton.TextSize = 34
	closeButton.TextColor3 = Theme.Color.white
	closeButton.Position = UDim2.fromOffset(1742, 108)
	closeButton.Size = UDim2.fromOffset(40, 40)
	closeButton.ZIndex = 8
	closeButton.Parent = design

	local legend = {
		{ "disponible", Theme.Color.yellow },
		{ "gagné", Theme.RouteColor.won },
		{ "à venir", Theme.RouteColor.next },
		{ "branche verrouillée", Theme.RouteColor.locked },
		{ "adversaire inconnu", Theme.Color.abyss },
	}
	local lx = { 183, 388, 593, 798, 1003 }
	for index, entry in legend do
		local box = Instance.new("Frame")
		box.BackgroundColor3 = Theme.Color.night
		box.Position = UDim2.fromOffset(lx[index], 916)
		box.Size = UDim2.fromOffset(30, 30)
		box.ZIndex = 3
		box.Parent = design
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = box
		local stroke = Instance.new("UIStroke")
		stroke.Color = entry[2]
		stroke.Thickness = 2.5
		stroke.Parent = box
		text(
			design,
			entry[1],
			Vector2.new(lx[index] + 41, 913),
			Vector2.new(200, 36),
			Theme.Font.body,
			22,
			Theme.RouteColor.label
		)
	end

	-- Contenus reconstruits à chaque rafraîchissement.
	local tabsLayer = Instance.new("Frame")
	tabsLayer.BackgroundTransparency = 1
	tabsLayer.Size = UDim2.fromScale(1, 1)
	tabsLayer.Parent = design
	local mapLayer = tabsLayer:Clone()
	mapLayer.Parent = design
	local detailLayer = tabsLayer:Clone()
	detailLayer.Parent = design

	local routes: { any } = {}
	local currentRoute = 1
	local selectedId: string? = nil
	local playCallback: ((string, string) -> ())? = nil
	local pulses: { Tween } = {}
	local busy = false
	local askedNpc: string? = nil -- PNJ des routes à qui l'on parle : le serveur ne renvoie que ses routes

	local function stopPulses()
		for _, t in pulses do
			t:Cancel()
		end
		table.clear(pulses)
	end

	local function find(route: any, id: string): (any, any)
		for _, b in route.branches do
			if b.endChest.id == id then
				return b.endChest, b
			end
			for _, item in b.items do
				if item.id == id then
					return item, b
				end
			end
		end
		return nil, nil
	end

	local render: () -> ()

	-- Une route invisible (conditions de visibilité non remplies) n'a pas d'onglet.
	local closedHint = ""
	local function visibleRoutes(list: { any }): { any }
		local out = {}
		closedHint = ""
		local npc = Npcs.get(askedNpc)
		local allowed: { string }? = if npc then npc.routeIds else nil
		for _, route in list do
			if route.visible ~= false and (allowed == nil or table.find(allowed, route.id) ~= nil) then
				table.insert(out, route)
			elseif
				route.visible == false
				and closedHint == ""
				and (allowed == nil or table.find(allowed, route.id) ~= nil)
			then
				-- Condition lisible pour une route encore fermée (premier prérequis non rempli).
				local def = Routes.BY_ID[route.id]
				local first = if def then def.visible[1] else nil
				if first then
					closedHint = `{Routes.conditionText(first)} pour ouvrir {route.name or "cette route"}.`
				end
			end
		end
		return out
	end

	local function reached(entry: any): boolean
		local s = entry.state
		return s == "done" or s == "open" or s == "claimed" or s == "ready"
	end

	local function path(a: Vector2, b: Vector2, on: boolean, z: number)
		local horizontal = math.abs(a.Y - b.Y) < 1
		local key = (if horizontal then "rt_path_h" else "rt_path_v") .. (if on then "" else "_locked")
		local spec = SLICES[key]
		local mid = (a + b) / 2
		local length = (b - a).Magnitude
		local size = if horizontal then Vector2.new(length, 16) else Vector2.new(16, length)
		local p = panel(mapLayer, key, mid - size / 2, size, z)
		if not on then
			-- Pointillés en mosaïque : un 9-slice étirerait les points (5 points sur 120 px d'affichage).
			p.ScaleType = Enum.ScaleType.Tile
			p.ImageRectSize = if horizontal then Vector2.new(48, 32) else Vector2.new(32, 48) -- un seul point
			p.TileSize = if horizontal then UDim2.fromOffset(24, 16) else UDim2.fromOffset(16, 24)
		end
		return p, spec
	end

	local function rewardsOf(entry: any): (number, number)
		return Routes.winReward(entry.level or 1, entry.state ~= "done")
	end

	local function rewardSlot(pos: Vector2, icon: string, amount: string)
		panel(detailLayer, "reward_slot", pos, Vector2.new(84, 84), 4)
		image(detailLayer, icon, pos + Vector2.new(42, 38), Vector2.new(56, 56), 5)
		text(
			detailLayer,
			amount,
			pos + Vector2.new(0, 56),
			Vector2.new(80, 28),
			Theme.Font.title,
			20,
			Theme.Color.white,
			Enum.TextXAlignment.Right,
			6
		)
	end

	local function renderDetail(route: any)
		detailLayer:ClearAllChildren()
		panel(detailLayer, "qb_detail", Vector2.new(1333, 305), Vector2.new(414, 640), 2)
		if not selectedId then
			return
		end
		local entry, b = find(route, selectedId)
		if not entry then
			return
		end
		local left, width = 1360, 360
		local center = 1540
		local function header(value: string)
			text(
				detailLayer,
				value,
				Vector2.new(left, 330),
				Vector2.new(width, 40),
				Theme.Font.ui,
				22,
				Theme.Color.yellow
			)
		end
		local branchLabel = if b.title
			then `BRANCHE {b.index} « {upper(b.title)} »`
			else `BRANCHE {b.index}`
		if entry.kind == "match" then
			header(`{branchLabel} · {entry.index} / {entry.total}`)
			local known = entry.state ~= "locked" and entry.state ~= "unknown"
			if known then
				image(detailLayer, entry.crest or "", Vector2.new(center, 430), Vector2.new(140, 140), 4)
				local nameLabel = text(
					detailLayer,
					upper(entry.name or ""),
					Vector2.new(left - 10, 505),
					Vector2.new(width + 20, 56),
					Theme.Font.title,
					34,
					Theme.Color.white,
					Enum.TextXAlignment.Center
				)
				nameLabel.TextScaled = true -- noms longs (« Corbeaux de Brumenoire (réserve) ») sur une ou deux lignes
				local fit = Instance.new("UITextSizeConstraint")
				fit.MaxTextSize = 34
				fit.Parent = nameLabel
				text(
					detailLayer,
					`Niveau conseillé {entry.level} · 11v11`,
					Vector2.new(left, 556),
					Vector2.new(width, 32),
					Theme.Font.body,
					22,
					Theme.RouteColor.label,
					Enum.TextXAlignment.Center
				)
				text(
					detailLayer,
					"RÉCOMPENSES",
					Vector2.new(left, 608),
					Vector2.new(width, 34),
					Theme.Font.ui,
					22,
					Theme.Color.white
				)
				local prestige, notoriety = rewardsOf(entry)
				rewardSlot(Vector2.new(1364, 648), "cur_prestige", `×{prestige}`)
				rewardSlot(Vector2.new(1468, 648), "cur_notoriete", `×{notoriety}`)
				if entry.grade then
					image(
						detailLayer,
						`rt_grade_{entry.grade}`,
						Vector2.new(1640, 690),
						Vector2.new(56, 56),
						5
					)
				end
			else
				image(detailLayer, "rt_node_unknown", Vector2.new(center, 430), Vector2.new(140, 140), 4)
				text(
					detailLayer,
					"ADVERSAIRE INCONNU",
					Vector2.new(left - 10, 505),
					Vector2.new(width + 20, 56),
					Theme.Font.title,
					32,
					Theme.Color.white,
					Enum.TextXAlignment.Center
				)
			end
			local rarity = b.endChest.rarity
			text(
				detailLayer,
				`Fin de branche : coffre {RARITY_NAME[rarity] or ""}`,
				Vector2.new(left, 766),
				Vector2.new(width, 34),
				Theme.Font.ui,
				22,
				Theme.ChestHalo[rarity] or Theme.Color.white
			)
			local lockedBranch = entry.state == "locked" or entry.state == "unknown"
			local hint = if lockedBranch
				then (if b.unlockText then b.unlockText else "Termine la branche précédente pour l'ouvrir")
				elseif entry.state == "next" then "Gagne le match précédent pour le jouer"
				elseif entry.state == "done" then "Déjà gagné : rejouer pour améliorer la note"
				else "Gagne ce match pour avancer sur la branche"
			if lockedBranch and type(b.conditions) == "table" and #b.conditions > 0 then
				-- Toutes les conditions d'ouverture, remplies en vert (venues de RouteService).
				local lines = {}
				for _, condition in b.conditions do
					local color = if condition.met then Theme.RouteColor.won else Theme.RouteColor.label
					table.insert(lines, `<font color="#{color:ToHex()}">• {condition.text}</font>`)
				end
				local list = text(
					detailLayer,
					table.concat(lines, "\n"),
					Vector2.new(left, 788),
					Vector2.new(width, 58),
					Theme.Font.body,
					18,
					Theme.RouteColor.label
				)
				list.RichText = true
				list.TextYAlignment = Enum.TextYAlignment.Top
			else
				text(
					detailLayer,
					hint,
					Vector2.new(left, 800),
					Vector2.new(width, 34),
					Theme.Font.body,
					20,
					Theme.RouteColor.label
				)
			end
			local playable = entry.state == "open" or entry.state == "done"
			local play = button(
				detailLayer,
				if playable then "btn_yellow" else "btn_grey",
				if playable then "JOUER" elseif entry.state == "next" then "À VENIR" else "VERROUILLÉ",
				Vector2.new(1389, 850),
				Vector2.new(302, 76),
				Theme.Color.night
			)
			play.Name = "PlayButton"
			play.Activated:Connect(function()
				if playable and playCallback then
					playCallback(route.id, entry.id)
				end
			end)
		else
			local isEnd = entry.id == b.endChest.id
			header(if isEnd then `{branchLabel} · GRAND COFFRE` else `{branchLabel} · COFFRE DE PARCOURS`)
			image(detailLayer, `chest_{entry.rarity}`, Vector2.new(center, 440), Vector2.new(160, 160), 4)
			text(
				detailLayer,
				`COFFRE {RARITY_NAME[entry.rarity] or ""}`,
				Vector2.new(left - 10, 525),
				Vector2.new(width + 20, 56),
				Theme.Font.title,
				34,
				Theme.ChestHalo[entry.rarity] or Theme.Color.white,
				Enum.TextXAlignment.Center
			)
			local loot = Routes.CHEST[entry.rarity]
			if loot then
				text(
					detailLayer,
					"CONTENU",
					Vector2.new(left, 608),
					Vector2.new(width, 34),
					Theme.Font.ui,
					22,
					Theme.Color.white
				)
				rewardSlot(Vector2.new(1364, 648), "cur_prestige", `{loot.prestige[1]}–{loot.prestige[2]}`)
				rewardSlot(
					Vector2.new(1468, 648),
					"cur_notoriete",
					`{loot.notoriety[1]}–{loot.notoriety[2]}`
				)
			end
			local hint = if entry.state == "claimed"
				then "Déjà ouvert"
				elseif entry.state == "ready" then "Disponible : ouvre-le !"
				elseif isEnd then "Gagne tous les matchs de la branche"
				else "Gagne le match qui le précède"
			text(
				detailLayer,
				hint,
				Vector2.new(left, 800),
				Vector2.new(width, 34),
				Theme.Font.body,
				20,
				Theme.RouteColor.label
			)
			local ready = entry.state == "ready"
			local open = button(
				detailLayer,
				if ready then "btn_yellow" else "btn_grey",
				if ready then "OUVRIR" elseif entry.state == "claimed" then "OUVERT" else "FERMÉ",
				Vector2.new(1389, 850),
				Vector2.new(302, 76),
				Theme.Color.night
			)
			open.Activated:Connect(function()
				if not ready or busy then
					return
				end
				busy = true
				local ok, result = pcall(claimChest, route.id, entry.id)
				busy = false
				if ok and type(result) == "table" and result.ok and type(result.routes) == "table" then
					routes = visibleRoutes(result.routes)
					render()
				end
			end)
		end
	end

	local function renderMap(route: any)
		stopPulses()
		mapLayer:ClearAllChildren()
		local start = cellPos(route.startC, route.startR)
		-- Chemins (sous les nœuds) : DÉPART ou case de rattachement → éléments → grand coffre.
		for _, b in route.branches do
			local prev = if b.fromC then cellPos(b.fromC, b.fromR) else start
			local prevReached = if b.fromC
				then (function()
					for _, other in route.branches do
						for _, item in other.items do
							if item.c == b.fromC and item.r == b.fromR then
								return reached(item)
							end
						end
					end
					return false
				end)()
				else true
			local chain = table.clone(b.items)
			table.insert(chain, b.endChest)
			for _, entry in chain do
				local here = cellPos(entry.c, entry.r)
				path(prev, here, prevReached and reached(entry), 2)
				prev = here
				prevReached = reached(entry)
			end
		end
		-- DÉPART.
		local startNode = image(mapLayer, "rt_node_open", start, Vector2.new(NODE + 4, NODE + 4), 4)
		text(
			startNode,
			"DÉPART",
			Vector2.new(-10, 0),
			Vector2.new(NODE + 24, NODE),
			Theme.Font.title,
			20,
			Theme.Color.yellow,
			Enum.TextXAlignment.Center,
			6
		)
		-- Nœuds.
		for _, b in route.branches do
			local chain = table.clone(b.items)
			table.insert(chain, b.endChest)
			for _, entry in chain do
				local center = cellPos(entry.c, entry.r)
				local holder: GuiObject
				if entry.kind == "match" then
					local key = "rt_node_" .. (entry.state or "unknown")
					local node = image(mapLayer, key, center, Vector2.new(NODE, NODE), 4)
					holder = node
					if entry.state == "locked" or entry.state == "unknown" then
						text(
							node,
							"?",
							Vector2.zero,
							Vector2.new(NODE, NODE),
							Theme.Font.title,
							44,
							Theme.Color.white,
							Enum.TextXAlignment.Center,
							6
						)
						if entry.state == "locked" then
							image(
								node,
								"ui_cadenas",
								Vector2.new(NODE - 12, NODE - 14),
								Vector2.new(30, 30),
								7
							)
						end
					else
						local crest = image(
							node,
							entry.crest or "",
							Vector2.new(NODE / 2, NODE / 2),
							Vector2.new(CREST, CREST),
							5
						)
						if entry.state == "next" then
							crest.ImageTransparency = 0.4
						end
					end
					if entry.grade then
						local badge = image(
							node,
							`rt_grade_{entry.grade}`,
							Vector2.new(NODE - 6, 4),
							Vector2.new(30, 30),
							7
						)
						text(
							badge,
							entry.grade,
							Vector2.zero,
							Vector2.new(30, 30),
							Theme.Font.title,
							20,
							Theme.Color.night,
							Enum.TextXAlignment.Center,
							8
						)
					end
				else
					local big = entry.id == b.endChest.id
					local size = if big then BIG_CHEST else CHEST
					local slot = image(
						mapLayer,
						if big then "rt_chest_slot_big" else "rt_chest_slot",
						center,
						Vector2.new(size, size),
						3
					)
					slot.ImageColor3 = Theme.ChestHalo[entry.rarity] or Theme.Color.white
					local chest = image(
						mapLayer,
						`chest_{entry.rarity}`,
						center,
						Vector2.new(size * 0.8, size * 0.8),
						4
					)
					holder = chest
					if entry.state == "closed" then
						chest.ImageColor3 = Color3.fromRGB(150, 150, 160)
					elseif entry.state == "claimed" then
						image(chest, "obj_check", Vector2.new(size * 0.8 - 6, 6), Vector2.new(28, 28), 6)
					elseif entry.state == "ready" then
						local bounce = TweenService:Create(
							chest,
							TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
							{ Position = UDim2.fromOffset(center.X, center.Y - 8) }
						)
						bounce:Play()
						table.insert(pulses, bounce)
					end
				end
				-- Sélection : lueur jaune qui pulse (1 → 1,06, 0,9 s).
				if entry.id == selectedId then
					local sel = image(mapLayer, "rt_node_sel", center, Vector2.new(NODE + 16, NODE + 16), 3)
					local s = Instance.new("UIScale")
					s.Parent = sel
					local pulse = TweenService:Create(
						s,
						TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
						{ Scale = 1.06 }
					)
					pulse:Play()
					table.insert(pulses, pulse)
				end
				local hit = Instance.new("TextButton")
				hit.Name = entry.id
				hit.Text = ""
				hit.BackgroundTransparency = 1
				hit.AnchorPoint = Vector2.new(0.5, 0.5)
				hit.Position = UDim2.fromOffset(center.X, center.Y)
				hit.Size = UDim2.fromOffset(NODE, NODE)
				hit.ZIndex = 9
				hit.Parent = mapLayer
				hit.Activated:Connect(function()
					selectedId = entry.id
					render()
				end)
				local _ = holder
			end
		end
	end

	local function renderTabs()
		tabsLayer:ClearAllChildren()
		local xs = { 180, 510 }
		for index, route in routes do
			local selected = index == currentRoute
			local tab = Instance.new("ImageButton")
			tab.Name = "Tab_" .. route.id
			tab.BackgroundTransparency = 1
			applySlice(tab, if selected then "qb_tab_sel" else "qb_tab")
			tab.Position = UDim2.fromOffset(xs[index] or (180 + (index - 1) * 330), 214)
			tab.Size = UDim2.fromOffset(318, 56)
			tab.ZIndex = 4
			tab.Parent = tabsLayer
			text(
				tab,
				upper(route.name),
				Vector2.zero,
				Vector2.new(318, 56),
				Theme.Font.title,
				22,
				if selected then Theme.Color.night else Theme.Color.white,
				Enum.TextXAlignment.Center,
				5
			)
			tab.Activated:Connect(function()
				if currentRoute ~= index then
					currentRoute = index
					selectedId = nil
					render()
				end
			end)
		end
	end

	-- Sélection par défaut : le premier match disponible (branche la plus basse), sinon le dernier gagné.
	local function defaultSelection(route: any): string?
		local fallback: string? = nil
		for _, b in route.branches do
			for _, item in b.items do
				if item.kind == "match" and item.state == "open" then
					return item.id
				elseif item.kind == "match" and item.state == "done" then
					fallback = item.id
				end
			end
		end
		return fallback
	end

	render = function()
		local route = routes[currentRoute]
		renderTabs()
		if not route then
			mapLayer:ClearAllChildren()
			detailLayer:ClearAllChildren()
			text(
				mapLayer,
				if closedHint ~= ""
					then closedHint
					else "Aucune route n'est encore ouverte. Avance dans les quêtes de la manager !",
				Vector2.new(260, 420),
				Vector2.new(1400, 80),
				Theme.Font.body,
				34,
				Theme.RouteColor.label,
				Enum.TextXAlignment.Center
			)
			return
		end
		if not selectedId or not find(route, selectedId) then
			selectedId = defaultSelection(route)
		end
		renderMap(route)
		renderDetail(route)
	end

	local handle: Handle
	local closedCallback: (() -> ())? = nil
	local function close()
		local wasOpen = gui.Enabled
		gui.Enabled = false
		stopPulses()
		if wasOpen and closedCallback then
			closedCallback()
		end
	end
	handle = {
		open = function(npcId)
			askedNpc = npcId
			local ok, result = pcall(getRoutes, npcId)
			if not ok or type(result) ~= "table" or not result.ok then
				return
			end
			routes = visibleRoutes(result.routes)
			currentRoute = math.min(currentRoute, math.max(1, #routes))
			gui.Enabled = true
			render()
		end,
		openAt = function(routeId, branchIndex, npcId)
			askedNpc = npcId
			local ok, result = pcall(getRoutes, npcId)
			if not ok or type(result) ~= "table" or not result.ok then
				return
			end
			routes = visibleRoutes(result.routes)
			currentRoute = 1
			selectedId = nil
			for index, route in routes do
				if route.id == routeId then
					currentRoute = index
				end
			end
			local route = routes[currentRoute]
			if route and branchIndex then
				for _, b in route.branches do
					if b.index == branchIndex then
						for _, item in b.items do
							if item.kind == "match" and item.state == "open" then
								selectedId = item.id
								break
							end
						end
					end
				end
			end
			gui.Enabled = true
			render()
		end,
		close = close,
		isOpen = function()
			return gui.Enabled
		end,
		onClosed = function(callback)
			closedCallback = callback
		end,
		onPlay = function(callback)
			playCallback = callback
		end,
	}
	closeButton.Activated:Connect(close)
	-- (Le voile ne ferme pas : un clic dans un vide du panneau le traverserait.) Échap est « traité » par Roblox : on ne filtre pas processed.
	UserInputService.InputBegan:Connect(function(input)
		if
			gui.Enabled and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB)
		then
			close()
		end
	end)
	return handle
end

return RoutesUI
