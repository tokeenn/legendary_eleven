--!strict
-- Écran « Effectif » en Arène (UI-016, maquette assets/blender/ui/renders/Arene_Effectif.png) :
-- plein écran via Layout, terrain penché #0E5A3A, cartes compactes 96 × 64 placées selon la formation,
-- fiche du joueur sélectionné à droite, banc des remplaçants, RETOUR / ENTRAÎNER.
-- DATA-001 : sélecteur de formation par format (`Formations.forFormat`, `Remotes.SetFormation`) et placement
-- des joueurs aux coordonnées des places (x, y ; place i ↔ `lineups[format][i]`).
-- Interaction : toucher une carte du terrain (ou du banc), puis un joueur de l'effectif ; le serveur valide.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Techniques = require(Config:WaitForChild("Techniques"))
local MatchFormats = require(Config:WaitForChild("MatchFormats"))
local Formations = require(Config:WaitForChild("Formations"))
local CharacterStats = require(Config:WaitForChild("CharacterStats"))
local PlayerStats = require(Config:WaitForChild("PlayerStats"))
local XpItems = require(Config:WaitForChild("XpItems"))
local UIImages = require(Config:WaitForChild("UIImages"))
local Squad = require(Shared:WaitForChild("Squad"))
local Progression = require(Shared:WaitForChild("Progression"))
local Recruitment = require(Shared:WaitForChild("Recruitment"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetRoster = Remotes:WaitForChild("GetRoster") :: RemoteFunction
local SetLineup = Remotes:WaitForChild("SetLineup") :: RemoteFunction
local SetFormation = Remotes:WaitForChild("SetFormation") :: RemoteFunction
local UseXpItem = Remotes:WaitForChild("UseXpItem") :: RemoteFunction

local color = Theme.Color
local font = Theme.Font

-- Style de jeu → suffixe d'icône d'élément (les icônes `elem_*`).
local ELEMENT_SUFFIX = {
	Power = "feu",
	Technique = "foret",
	Speed = "vent",
	Mind = "montagne",
} :: { [string]: string }

local ROLE_SHORT = { GK = "GB", DF = "DÉF", MF = "MIL", FW = "ATT" }
local ROLE_COLOR: { [string]: Color3 } = {
	GK = Color3.fromHex("F5B82E"),
	DF = Color3.fromHex("2F7BFF"),
	MF = Color3.fromHex("3FD6A8"),
	FW = Color3.fromHex("F0453A"),
}
local PITCH = Color3.fromHex("0E5A3A")
local CARD_W, CARD_H, CARD_SKEW = 82, 64, 14 -- 96 de large au total, maquette
local PITCH_TOP_INSET = 26 -- trapèze : bords rentrés en haut

-- Libellé de la place (maquette) : le poste vient de la formation, pas du joueur.
local function placeLabel(role: string, index: number): string
	if role == "GK" then
		return "GARDIEN"
	end
	return ("%s. %d"):format(ROLE_SHORT[role] or role, index)
end

type RosterEntry = Squad.Owned & { overall: number }
type RoleFilter = "ALL" | "GK" | "DF" | "MF" | "FW"
type PanelMode = "detail" | "list"

local FILTERS: { { id: RoleFilter, label: string } } = {
	{ id = "ALL", label = "TOUS" },
	{ id = "GK", label = "GB" },
	{ id = "DF", label = "DÉF" },
	{ id = "MF", label = "MIL" },
	{ id = "FW", label = "ATT" },
}

local ERRORS = {
	cooldown = "Doucement, coach !",
	not_loaded = "Chargement du dossier…",
	invalid = "Choix refusé, réessaie.",
	duplicate_version = "Ce personnage est déjà aligné (autre version).",
	no_item = "Tu n'as plus cet objet.",
	max_level = "Ce joueur est déjà au niveau maximum.",
	network = "Erreur réseau, réessaie.",
}

export type Screen = {
	open: () -> (),
	close: () -> (),
	isOpen: () -> boolean,
	setProfile: (profile: any) -> (),
	onClosed: (callback: () -> ()) -> (),
	onTrain: (callback: () -> ()) -> (),
}

local SquadScreen = {}

function SquadScreen.mount(playerGui: PlayerGui): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "Squad"
	gui.DisplayOrder = 10
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local L = Layout.attach(gui, { compactBelow = 1100 })
	L.background.BackgroundColor3 = color.abyss
	L.background.BackgroundTransparency = 0.45

	-- ─── En-tête : bloc d'icône + EFFECTIF, onglets de format, monnaies ─────
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundTransparency = 1
	header.Size = UDim2.fromOffset(470, 66)
	L.place("TopLeft", header, 0, 0)
	local iconBlock = Instance.new("Frame")
	iconBlock.Name = "IconBlock"
	iconBlock.BackgroundColor3 = color.schoolBlue
	iconBlock.BorderSizePixel = 0
	iconBlock.Size = UDim2.fromOffset(92, 66)
	iconBlock.Parent = header
	local iconId = UIImages.get("icon_squad")
	if iconId then
		local icon = Instance.new("ImageLabel")
		icon.BackgroundTransparency = 1
		icon.Image = iconId
		icon.ImageColor3 = color.white
		icon.ScaleType = Enum.ScaleType.Fit
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromOffset(46, 33)
		icon.Size = UDim2.fromOffset(46, 46)
		icon.Parent = iconBlock
	end
	local titleBand = C.slant(header, Vector2.new(380, 66), color.night, 0.05)
	titleBand.frame.Position = UDim2.fromOffset(78, 0)
	local title = C.text({
		text = "EFFECTIF",
		font = font.title,
		size = 30,
		color = color.white,
		parent = titleBand.frame,
	})
	title.AutomaticSize = Enum.AutomaticSize.None
	title.Position = UDim2.fromOffset(34, 0)
	title.Size = UDim2.fromOffset(320, 66)
	title.TextYAlignment = Enum.TextYAlignment.Center
	local rule = Instance.new("Frame")
	rule.BorderSizePixel = 0
	rule.BackgroundColor3 = color.cyan
	rule.Position = UDim2.fromOffset(0, 66)
	rule.Size = UDim2.fromOffset(470, 3)
	rule.Parent = header

	-- Formats : MATCH À 11 / MATCH RAPIDE 4 (onglets penchés Arène).
	local formatRow = Instance.new("Frame")
	formatRow.Name = "Formats"
	formatRow.BackgroundTransparency = 1
	formatRow.Size = UDim2.fromOffset(540, 46)
	L.place("TopCenter", formatRow, 0, 12)

	-- Monnaies (haut droite).
	local wallet = Instance.new("Frame")
	wallet.Name = "Wallet"
	wallet.BackgroundTransparency = 1
	wallet.Size = UDim2.fromOffset(0, 40)
	wallet.AutomaticSize = Enum.AutomaticSize.X
	L.place("TopRight", wallet, 24, 20)
	local walletList = C.list(wallet, 10, true)
	walletList.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local prestige = C.currency(wallet, "prestige", 1)
	local notoriety = C.currency(wallet, "notoriety", 2)

	-- ─── Terrain penché (gauche) ────────────────────────────────────────────
	local pitch = Instance.new("Frame")
	pitch.Name = "Pitch"
	pitch.BackgroundColor3 = PITCH
	pitch.BackgroundTransparency = 1
	pitch.BorderSizePixel = 0
	pitch.Size = UDim2.fromOffset(698, 505)
	pitch.ClipsDescendants = false
	L.place("Left", pitch, 38, -17.5)
	-- Lignes du terrain (demi-terrain, rond central, surface).
	local function pitchLine(x: number, y: number, w: number, h: number)
		local line = Instance.new("Frame")
		line.BorderSizePixel = 0
		line.BackgroundColor3 = color.white
		line.BackgroundTransparency = 0.72
		line.Position = UDim2.fromOffset(x, y)
		line.Size = UDim2.fromOffset(w, h)
		line.ZIndex = 1
		line.Parent = pitch
	end
	pitchLine(13, 250, 672, 2) -- ligne médiane, rentrée comme le trapèze
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromOffset(349, 250)
	circle.Size = UDim2.fromOffset(150, 150)
	circle.BackgroundTransparency = 1
	circle.Parent = pitch
	C.corner(circle, 999)
	C.stroke(circle, color.white, 2).Transparency = 0.72

	-- Sélecteur de formation intégré au terrain (rangée défilante, style Arène).
	local formationScroll = Instance.new("ScrollingFrame")
	formationScroll.Name = "Formations"
	formationScroll.BackgroundTransparency = 1
	formationScroll.BorderSizePixel = 0
	formationScroll.ScrollingDirection = Enum.ScrollingDirection.X
	formationScroll.ScrollBarThickness = 0
	formationScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	formationScroll.CanvasSize = UDim2.new()
	formationScroll.Position = UDim2.fromOffset(28, 8)
	formationScroll.Size = UDim2.fromOffset(642, 32)
	formationScroll.ZIndex = 3
	formationScroll.Parent = pitch
	C.list(formationScroll, 6, true)

	local cardsLayer = Instance.new("Frame")
	cardsLayer.Name = "Cards"
	cardsLayer.BackgroundTransparency = 1
	cardsLayer.Position = UDim2.fromOffset(0, 46)
	cardsLayer.Size = UDim2.fromOffset(698, 459)
	cardsLayer.ZIndex = 2
	cardsLayer.Parent = pitch

	-- ─── Fiche du joueur / liste de l'effectif (droite) ─────────────────────
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = color.night
	panel.BackgroundTransparency = 0
	panel.BorderSizePixel = 0
	panel.Size = UDim2.fromOffset(464, 505)
	L.place("Right", panel, 42, -17.5)
	C.stroke(panel, color.white, 1.5).Transparency = 0.6

	-- ─── Banc des remplaçants (bas gauche) ──────────────────────────────────
	local bench = Instance.new("Frame")
	bench.Name = "Bench"
	bench.BackgroundTransparency = 1
	bench.Size = UDim2.fromOffset(640, 86)
	L.place("BottomLeft", bench, 67, 22)
	local benchLabel = C.text({
		text = "REMPLAÇANTS",
		font = font.title,
		size = 13,
		color = color.white,
		parent = bench,
	})
	benchLabel.Position = UDim2.fromOffset(2, 0)
	benchLabel.Size = UDim2.fromOffset(300, 18)
	local benchRow = Instance.new("Frame")
	benchRow.BackgroundTransparency = 1
	benchRow.Position = UDim2.fromOffset(0, 18)
	benchRow.Size = UDim2.fromOffset(640, 68)
	benchRow.Parent = bench
	C.list(benchRow, 8, true)

	-- ─── Boutons ────────────────────────────────────────────────────────────
	local backSlot = Instance.new("Frame")
	backSlot.BackgroundTransparency = 1
	backSlot.Size = UDim2.fromOffset(140, 54)
	L.place("BottomLeft", backSlot, 730, 42)
	local backButton = C.button(backSlot, "RETOUR", color.night, 1)
	-- Pastille de touche (B au clavier, flèche en tactile).
	local keyChip = Instance.new("Frame")
	keyChip.Name = "KeyChip"
	keyChip.AnchorPoint = Vector2.new(0, 0.5)
	keyChip.Position = UDim2.new(0, 10, 0.5, 0)
	keyChip.Size = UDim2.fromOffset(20, 20)
	keyChip.BackgroundColor3 = color.white
	keyChip.BorderSizePixel = 0
	keyChip.ZIndex = 5
	keyChip.Parent = backButton
	C.corner(keyChip, 10)
	local keyText = C.text({
		text = if Layout.isTouchOnly() then "←" else "B",
		font = font.title,
		size = 11,
		color = color.night,
		align = Enum.TextXAlignment.Center,
		parent = keyChip,
	})
	keyText.AutomaticSize = Enum.AutomaticSize.None
	keyText.Size = UDim2.fromScale(1, 1)
	keyText.TextYAlignment = Enum.TextYAlignment.Center
	keyText.ZIndex = 6

	local trainSlot = Instance.new("Frame")
	trainSlot.BackgroundTransparency = 1
	trainSlot.Size = UDim2.fromOffset(247, 69)
	L.place("BottomRight", trainSlot, 42, 32)
	local trainButton =
		C.pressButton(trainSlot, Vector2.new(247, 69), color.cyan, color.cyanDeep, "ENTRAÎNER")

	-- Aide sous le terrain (au-dessus de la zone des remplaçants).
	local hint = C.text({ text = "", font = font.hand, size = 12, color = color.dim })
	L.place("BottomLeft", hint, 38, 108)
	hint.Size = UDim2.fromOffset(680, 16)
	hint.ZIndex = 50

	-- ─── Fiche joueur (détails) / liste de l'effectif ───────────────────────
	local detailLayer = Instance.new("Frame")
	detailLayer.Name = "Detail"
	detailLayer.BackgroundTransparency = 1
	detailLayer.Size = UDim2.fromScale(1, 1)
	detailLayer.Parent = panel
	local listLayer = Instance.new("Frame")
	listLayer.Name = "Roster"
	listLayer.BackgroundTransparency = 1
	listLayer.Size = UDim2.fromScale(1, 1)
	listLayer.Visible = false
	listLayer.Parent = panel

	-- ─── État ──────────────────────────────────────────────────────────────
	local profile: any = nil
	local roster: { RosterEntry } = {}
	local rosterLoadedFor = -1
	local formatId: MatchFormats.FormatId = "quick"
	local filter: RoleFilter = "ALL"
	local selectedSlot: number? = nil
	local mode: PanelMode = "detail"
	local busy = false
	local errorText: string? = nil
	local trainCallbacks: { () -> () } = {}
	local closedCallbacks: { () -> () } = {}

	local render: () -> ()
	local loadRoster: () -> ()

	local function currentSlots(): { string }
		local lineups = if profile then profile.lineups else nil
		local slots = if type(lineups) == "table" then lineups[formatId] else nil
		return if type(slots) == "table" then slots else {}
	end

	local function currentFormation(): Formations.Formation
		local raw = if profile and type(profile.formations) == "table"
			then profile.formations[formatId]
			else nil
		return Formations.get(raw, formatId) or Formations.BY_ID[Formations.DEFAULT[formatId]]
	end

	local function rosterIndex(): { [string]: RosterEntry }
		local byUid = {}
		for _, entry in roster do
			byUid[entry.uid] = entry
		end
		return byUid
	end

	local function activeEntry(): RosterEntry?
		local byUid = rosterIndex()
		if selectedSlot then
			local uid = currentSlots()[selectedSlot]
			return if type(uid) == "string" then byUid[uid] else nil
		end
		for _, uid in currentSlots() do
			if type(uid) == "string" and byUid[uid] then
				return byUid[uid]
			end
		end
		return nil
	end

	-- ─── Chargement / envoi ────────────────────────────────────────────────
	loadRoster = function()
		local ok, result = pcall(GetRoster.InvokeServer, GetRoster)
		if not ok or type(result) ~= "table" then
			errorText = "Effectif indisponible, réessaie."
			render()
			return
		end
		local list: { RosterEntry } = {}
		for _, raw in result do
			if type(raw) == "table" and type(raw.uid) == "string" and PlayerCatalog.get(raw.playerId) then
				local owned: Squad.Owned = {
					uid = raw.uid,
					playerId = raw.playerId,
					level = tonumber(raw.level) or 1,
					trained = if type(raw.trained) == "table" then raw.trained else nil,
				}
				local entry = table.clone(owned) :: any
				entry.overall = Squad.overallOf(owned)
				table.insert(list, entry)
			end
		end
		table.sort(list, function(a, b)
			if a.overall ~= b.overall then
				return a.overall > b.overall
			end
			return a.uid < b.uid
		end)
		roster = list
		render()
	end

	local function sendLineup(newSlots: { string })
		if busy then
			return
		end
		busy = true
		errorText = nil
		local previous = currentSlots()
		profile.lineups[formatId] = newSlots
		render()
		local ok, result = pcall(SetLineup.InvokeServer, SetLineup, formatId, newSlots)
		busy = false
		if not ok or type(result) ~= "table" or not result.ok then
			profile.lineups[formatId] = previous
			errorText = if ok and type(result) == "table"
				then ERRORS[result.error] or "Action impossible."
				else "Erreur réseau, réessaie."
		end
		render()
	end

	local function sendFormation(id: string)
		if busy then
			return
		end
		busy = true
		errorText = nil
		profile.formations = if type(profile.formations) == "table" then profile.formations else {}
		local previous = profile.formations[formatId]
		profile.formations[formatId] = id
		render()
		local ok, result = pcall(SetFormation.InvokeServer, SetFormation, formatId, id)
		busy = false
		if not ok or type(result) ~= "table" or not result.ok then
			profile.formations[formatId] = previous
			errorText = if ok and type(result) == "table"
				then ERRORS[result.error] or "Formation refusée."
				else "Erreur réseau, réessaie."
		end
		render()
	end

	local openPlayerDetail: (uid: string) -> ()

	local function onRosterTapped(uid: string)
		if busy then
			return
		end
		local target = selectedSlot
		if target == nil then
			openPlayerDetail(uid)
			return
		end
		local newSlots = table.clone(currentSlots())
		local from = table.find(newSlots, uid)
		if from == target then
			selectedSlot = nil
			render()
			return
		end
		if from then
			newSlots[from] = newSlots[target]
		end
		newSlots[target] = uid
		selectedSlot = nil
		mode = "detail"
		sendLineup(newSlots)
	end

	-- ─── Cartes compactes (96 × 64, penchées) ──────────────────────────────
	local capLeft = UIImages.get("sprite_slant_left")
	local capRight = UIImages.get("sprite_slant_right")
	local function slanted(
		parent: Instance,
		w: number,
		h: number,
		skew: number,
		tint: Color3,
		transparency: number,
		z: number
	): Frame
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(w + skew, h)
		holder.ZIndex = z
		local body = Instance.new("Frame")
		body.BorderSizePixel = 0
		body.Position = UDim2.fromOffset(if capLeft then skew else 0, 0)
		body.Size = UDim2.fromOffset(if capLeft then w - skew else w + skew, h)
		body.BackgroundColor3 = tint
		body.BackgroundTransparency = transparency
		body.ZIndex = z
		body.Parent = holder
		if capLeft and capRight then
			for side, id in { capLeft, capRight } do
				local cap = Instance.new("ImageLabel")
				cap.BackgroundTransparency = 1
				cap.ScaleType = Enum.ScaleType.Stretch
				cap.Image = id
				cap.ImageColor3 = tint
				cap.ImageTransparency = transparency
				cap.Size = UDim2.fromOffset(skew, h)
				cap.Position = UDim2.fromOffset(if side == 1 then 0 else w, 0)
				cap.ZIndex = z
				cap.Parent = holder
			end
		end
		holder.Parent = parent
		return holder
	end

	-- Terrain en trapèze (plus étroit en haut), simulé par des bandes horizontales.
	local function trapezoid(
		parent: Instance,
		w: number,
		h: number,
		topInset: number,
		tint: Color3,
		transparency: number,
		z: number
	): Frame
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(w, h)
		holder.ZIndex = z
		local strips = 64
		local step = h / strips
		for i = 0, strips - 1 do
			local y = i * step
			local inset = topInset * (1 - y / h)
			local strip = Instance.new("Frame")
			strip.BorderSizePixel = 0
			strip.BackgroundColor3 = tint
			strip.BackgroundTransparency = transparency
			strip.Position = UDim2.fromOffset(inset, y)
			strip.Size = UDim2.fromOffset(w - 2 * inset, step + 0.6)
			strip.ZIndex = z
			strip.Parent = holder
		end
		holder.Parent = parent
		return holder
	end
	local pitchOutline = trapezoid(pitch, 702, 509, PITCH_TOP_INSET + 3, color.white, 0.65, 0)
	pitchOutline.Position = UDim2.fromOffset(-2, -2)
	trapezoid(pitch, 698, 505, PITCH_TOP_INSET, PITCH, 0, 0)

	local function buildCard(index: number, role: string, entry: RosterEntry?, selected: boolean): Frame
		local holder = Instance.new("Frame")
		holder.Name = "Slot" .. index
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Size = UDim2.fromOffset(CARD_W + CARD_SKEW, CARD_H)
		holder.ZIndex = 4
		local def = if entry then PlayerCatalog.get(entry.playerId) else nil
		local tint = if def then Theme.rarityGlow(def.rarity) else color.nightLight
		if selected then
			local outline = slanted(holder, CARD_W + 4, CARD_H + 4, CARD_SKEW, color.white, 0, 3)
			outline.Position = UDim2.fromOffset(-2, -2)
		end
		slanted(holder, CARD_W, CARD_H, CARD_SKEW, tint, if def then 0.15 else 0.35, 4)
		-- Pastille de niveau (orange).
		if entry then
			local pill = Instance.new("Frame")
			pill.BackgroundColor3 = color.orange
			pill.BorderSizePixel = 0
			pill.Position = UDim2.fromOffset(CARD_SKEW + 4, 4)
			pill.Size = UDim2.fromOffset(24, 15)
			pill.ZIndex = 6
			pill.Parent = holder
			local level = C.text({
				text = tostring(entry.level),
				font = font.title,
				size = 11,
				color = color.white,
				align = Enum.TextXAlignment.Center,
				parent = pill,
			})
			level.AutomaticSize = Enum.AutomaticSize.None
			level.Size = UDim2.fromScale(1, 1)
			level.TextYAlignment = Enum.TextYAlignment.Center
			level.ZIndex = 7
		end
		-- Étiquette de poste.
		local tag = Instance.new("Frame")
		tag.BackgroundColor3 = ROLE_COLOR[role] or color.dim
		tag.BorderSizePixel = 0
		tag.AnchorPoint = Vector2.new(1, 0)
		tag.Position = UDim2.new(1, -4, 0, 4)
		tag.Size = UDim2.fromOffset(26, 15)
		tag.ZIndex = 6
		tag.Parent = holder
		local tagLabel = C.text({
			text = role,
			font = font.uiBold,
			size = 10,
			color = color.night,
			align = Enum.TextXAlignment.Center,
			parent = tag,
		})
		tagLabel.AutomaticSize = Enum.AutomaticSize.None
		tagLabel.Size = UDim2.fromScale(1, 1)
		tagLabel.TextYAlignment = Enum.TextYAlignment.Center
		tagLabel.ZIndex = 7
		-- Rond central (note) + libellé de place.
		local disc = Instance.new("Frame")
		disc.AnchorPoint = Vector2.new(0.5, 0.5)
		disc.Position = UDim2.fromOffset((CARD_W + CARD_SKEW) / 2, 30)
		disc.Size = UDim2.fromOffset(32, 32)
		disc.BackgroundColor3 = color.white
		disc.BackgroundTransparency = 0.12
		disc.BorderSizePixel = 0
		disc.ZIndex = 6
		disc.Parent = holder
		C.corner(disc, 16)
		local value = C.text({
			text = if entry then tostring(entry.overall) else "—",
			font = font.title,
			size = 15,
			color = color.night,
			align = Enum.TextXAlignment.Center,
			parent = disc,
		})
		value.AutomaticSize = Enum.AutomaticSize.None
		value.Size = UDim2.fromScale(1, 1)
		value.TextYAlignment = Enum.TextYAlignment.Center
		value.ZIndex = 7
		-- Libellé depuis la place de la formation (les remplaçants gardent le poste du joueur).
		local labelRole = if role == "REM" and def then def.role else role
		local label = C.text({
			text = if entry then placeLabel(labelRole, index) else ("PLACE %d"):format(index),
			font = font.uiBold,
			size = 9,
			color = color.white,
			align = Enum.TextXAlignment.Center,
			parent = holder,
		})
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Position = UDim2.fromOffset(CARD_SKEW + 2, 48)
		label.Size = UDim2.fromOffset(CARD_W - 4, 13)
		label.ZIndex = 7
		-- Zone cliquable.
		local hit = Instance.new("TextButton")
		hit.Text = ""
		hit.AutoButtonColor = false
		hit.BackgroundTransparency = 1
		hit.Size = UDim2.fromOffset(CARD_W + CARD_SKEW, CARD_H)
		hit.ZIndex = 8
		hit.Parent = holder
		hit.Activated:Connect(function()
			if busy then
				return
			end
			errorText = nil
			selectedSlot = if selectedSlot == index then nil else index
			mode = "detail"
			render()
		end)
		return holder
	end

	-- ─── Fiche joueur (droite) ─────────────────────────────────────────────
	local function buildDetail(entry: RosterEntry?)
		for _, child in detailLayer:GetChildren() do
			child:Destroy()
		end
		if not entry then
			local empty = C.text({
				text = "Aucun joueur sélectionné.",
				font = font.body,
				size = 16,
				color = color.dim,
				parent = detailLayer,
			})
			empty.Position = UDim2.fromOffset(24, 24)
			return
		end
		local def = PlayerCatalog.get(entry.playerId)
		if not def then
			return
		end
		local glow = Theme.rarityGlow(def.rarity)
		-- Bandeau supérieur orange : niveau + nom + poste.
		local band = C.slant(detailLayer, Vector2.new(464, 58), color.orange, 0)
		band.frame.Position = UDim2.fromOffset(0, 0)
		band.frame.ZIndex = 2
		local levelPill = Instance.new("Frame")
		levelPill.BackgroundColor3 = color.white
		levelPill.BorderSizePixel = 0
		levelPill.Position = UDim2.fromOffset(20, 12)
		levelPill.Size = UDim2.fromOffset(44, 34)
		levelPill.ZIndex = 3
		levelPill.Parent = band.frame
		local levelText = C.text({
			text = tostring(entry.level),
			font = font.title,
			size = 20,
			color = color.orange,
			align = Enum.TextXAlignment.Center,
			parent = levelPill,
		})
		levelText.AutomaticSize = Enum.AutomaticSize.None
		levelText.Size = UDim2.fromScale(1, 1)
		levelText.TextYAlignment = Enum.TextYAlignment.Center
		levelText.ZIndex = 4
		local name = C.text({
			text = ClubName.upper(def.displayName),
			font = font.title,
			size = 22,
			color = color.night,
			parent = band.frame,
		})
		name.AutomaticSize = Enum.AutomaticSize.None
		name.Position = UDim2.fromOffset(76, 4)
		name.Size = UDim2.fromOffset(280, 28)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.ZIndex = 4
		local roleTag = Instance.new("Frame")
		roleTag.BackgroundColor3 = ROLE_COLOR[def.role] or color.dim
		roleTag.BorderSizePixel = 0
		roleTag.AnchorPoint = Vector2.new(1, 0)
		roleTag.Position = UDim2.new(1, -14, 0, 12)
		roleTag.Size = UDim2.fromOffset(44, 34)
		roleTag.ZIndex = 3
		roleTag.Parent = band.frame
		local roleLabel = C.text({
			text = ROLE_SHORT[def.role] or def.role,
			font = font.title,
			size = 15,
			color = color.night,
			align = Enum.TextXAlignment.Center,
			parent = roleTag,
		})
		roleLabel.AutomaticSize = Enum.AutomaticSize.None
		roleLabel.Size = UDim2.fromScale(1, 1)
		roleLabel.TextYAlignment = Enum.TextYAlignment.Center
		roleLabel.ZIndex = 4
		roleLabel.Visible = false
		local roleIcon = C.icon(roleTag, "pos_" .. string.lower(def.role), 24, {
			anchor = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.5, 0.5),
		})
		roleIcon.ZIndex = 4
		local roleName = C.text({
			text = Recruitment.ROLE_NAME[def.role] or def.role,
			font = font.uiBold,
			size = 13,
			color = color.night,
			parent = band.frame,
		})
		roleName.AutomaticSize = Enum.AutomaticSize.None
		roleName.Position = UDim2.fromOffset(76, 32)
		roleName.Size = UDim2.fromOffset(280, 18)
		roleName.ZIndex = 4
		-- Avatar (carte Arène compacte) + étoiles / rareté / style.
		local avatarHolder = Instance.new("Frame")
		avatarHolder.BackgroundTransparency = 1
		avatarHolder.Position = UDim2.fromOffset(24, 74)
		avatarHolder.Size = UDim2.fromOffset(130, 150)
		avatarHolder.Parent = detailLayer
		local avatar = C.slant(avatarHolder, Vector2.new(120, 140), glow, 0.25)
		avatar.frame.Position = UDim2.fromOffset(5, 5)
		local avatarCircle = Instance.new("Frame")
		avatarCircle.AnchorPoint = Vector2.new(0.5, 0.5)
		avatarCircle.Position = UDim2.fromOffset(65, 76)
		avatarCircle.Size = UDim2.fromOffset(80, 80)
		avatarCircle.BackgroundColor3 = color.night
		avatarCircle.BackgroundTransparency = 0.15
		avatarCircle.BorderSizePixel = 0
		avatarCircle.ZIndex = 3
		avatarCircle.Parent = avatarHolder
		C.corner(avatarCircle, 40)
		C.stroke(avatarCircle, glow, 2).Transparency = 0.2
		local avatarRole = C.text({
			text = ROLE_SHORT[def.role] or def.role,
			font = font.title,
			size = 28,
			color = color.white,
			align = Enum.TextXAlignment.Center,
			parent = avatarCircle,
		})
		avatarRole.AutomaticSize = Enum.AutomaticSize.None
		avatarRole.Size = UDim2.fromScale(1, 1)
		avatarRole.TextYAlignment = Enum.TextYAlignment.Center
		avatarRole.ZIndex = 4
		-- Étoiles sur leur propre ligne (18 px), rareté dessous (maquette).
		local stars = C.stars(detailLayer, Theme.RARITY_STARS[def.rarity], glow, 18, 0)
		stars.Position = UDim2.fromOffset(170, 78)
		local rarity = C.text({
			text = ClubName.upper(Theme.RARITY_NAME[def.rarity]),
			font = font.title,
			size = 16,
			color = glow,
			parent = detailLayer,
		})
		rarity.AutomaticSize = Enum.AutomaticSize.None
		rarity.Position = UDim2.fromOffset(170, 104)
		rarity.Size = UDim2.fromOffset(240, 20)
		local style = C.text({
			text = ("%s · %s"):format(ClubName.upper(def.style), ClubName.upper(def.origin or "")),
			font = font.uiBold,
			size = 12,
			color = color.dim,
			parent = detailLayer,
		})
		style.AutomaticSize = Enum.AutomaticSize.None
		style.Position = UDim2.fromOffset(170, 128)
		style.Size = UDim2.fromOffset(250, 18)
		C.icon(detailLayer, "elem_" .. (ELEMENT_SUFFIX[def.style] or "feu"), 24, {
			position = UDim2.fromOffset(430, 124),
		})
		-- Barres de stats (7 stats, 10 segments, valeur orange) ; DATA-002 : remplies sur le plafond du personnage.
		local stats = Squad.statsOf({
			uid = entry.uid,
			playerId = entry.playerId,
			level = entry.level,
			trained = entry.trained,
		})
		local charStats = CharacterStats.get(entry.playerId)
		local y = 236
		for _, statId in PlayerStats.ORDER do
			local row = Instance.new("Frame")
			row.BackgroundTransparency = 1
			row.Position = UDim2.fromOffset(24, y)
			row.Size = UDim2.fromOffset(416, 24)
			row.Parent = detailLayer
			local statIcon = Instance.new("ImageLabel")
			statIcon.Name = "StatIcon"
			statIcon.BackgroundTransparency = 1
			statIcon.Position = UDim2.fromOffset(0, 2)
			statIcon.Size = UDim2.fromOffset(20, 20)
			statIcon.ScaleType = Enum.ScaleType.Fit
			statIcon.Image = UIImages.get("stat_" .. statId) or ""
			statIcon.Parent = row
			local statName = C.text({
				text = ClubName.upper(PlayerStats.DISPLAY_NAME[statId] or statId),
				font = font.title,
				size = 11,
				color = color.white,
				parent = row,
			})
			statName.AutomaticSize = Enum.AutomaticSize.None
			statName.Position = UDim2.fromOffset(24, 0)
			statName.Size = UDim2.fromOffset(80, 24)
			statName.TextYAlignment = Enum.TextYAlignment.Center
			local value = stats[statId] or 0
			local cap = if charStats and charStats.cap then charStats.cap[statId] else nil
			local filled = math.clamp(math.floor(value / math.max(1, cap or 100) * 10 + 0.5), 0, 10)
			for i = 0, 9 do
				local seg = C.slant(
					row,
					Vector2.new(22, 10),
					if i < filled then color.cyan else color.white,
					if i < filled then 0 else 0.82
				)
				seg.frame.Position = UDim2.fromOffset(104 + i * 24, 7)
			end
			local number = C.text({
				text = if cap then ("%d / %d"):format(value, cap) else tostring(value),
				font = font.title,
				size = 14,
				color = color.orange,
				align = Enum.TextXAlignment.Right,
				parent = row,
			})
			number.AutomaticSize = Enum.AutomaticSize.None
			number.AnchorPoint = Vector2.new(1, 0)
			number.Position = UDim2.fromOffset(416, 0)
			number.Size = UDim2.fromOffset(90, 24)
			number.TextYAlignment = Enum.TextYAlignment.Center
			y += 28
		end
		-- Techniques du joueur : type + élément (24 px) et coût MP (16 px).
		local techniqueTitle = C.text({
			text = "TECHNIQUES",
			font = font.title,
			size = 11,
			color = color.dim,
			parent = detailLayer,
		})
		techniqueTitle.AutomaticSize = Enum.AutomaticSize.None
		techniqueTitle.Position = UDim2.fromOffset(24, y + 4)
		techniqueTitle.Size = UDim2.fromOffset(120, 16)
		local techniqueX = 24
		for index, learn in ipairs(def.learnset) do
			if index > 4 then
				break
			end
			local technique = Techniques.get(learn.technique)
			if technique then
				local suffix = ELEMENT_SUFFIX[technique.style] or "feu"
				local variant = "tech_" .. string.lower(technique.kind) .. "_" .. suffix
				local key = if UIImages.get(variant) then variant else "tech_" .. string.lower(technique.kind)
				C.icon(detailLayer, key, 24, { position = UDim2.fromOffset(techniqueX, y + 22) })
				C.icon(detailLayer, "tech_cost_mp", 16, {
					position = UDim2.fromOffset(techniqueX + 26, y + 28),
				})
				local cost = C.text({
					text = tostring(technique.mpCost),
					font = font.title,
					size = 11,
					color = color.orange,
					parent = detailLayer,
				})
				cost.AutomaticSize = Enum.AutomaticSize.None
				cost.Position = UDim2.fromOffset(techniqueX + 44, y + 24)
				cost.Size = UDim2.fromOffset(20, 20)
				cost.TextYAlignment = Enum.TextYAlignment.Center
				techniqueX += 56
			end
		end
		local listButton = C.button(detailLayer, "VOIR L'EFFECTIF", color.nightLight, 30)
		local listHolder = listButton.Parent :: Frame
		listHolder.AnchorPoint = Vector2.new(0.5, 1)
		listHolder.Position = UDim2.fromScale(0.5, 0.97)
		listHolder.Size = UDim2.fromOffset(220, 46)
		listButton.Activated:Connect(function()
			mode = "list"
			render()
		end)
	end

	-- ─── Liste de l'effectif (mode séparé) ─────────────────────────────────
	local filterButtons: { [RoleFilter]: TextButton } = {}
	local function buildList()
		for _, child in listLayer:GetChildren() do
			child:Destroy()
		end
		filterButtons = {}
		local listTitle = C.text({
			text = if selectedSlot then ("CHOISIR POUR LA PLACE %d"):format(selectedSlot) else "EFFECTIF",
			font = font.title,
			size = 18,
			color = color.white,
			parent = listLayer,
		})
		listTitle.AutomaticSize = Enum.AutomaticSize.None
		listTitle.Position = UDim2.fromOffset(18, 12)
		listTitle.Size = UDim2.fromOffset(330, 24)
		local back = C.button(listLayer, "RETOUR", color.nightLight, 2)
		local backHolder = back.Parent :: Frame
		backHolder.AnchorPoint = Vector2.new(1, 0)
		backHolder.Position = UDim2.new(1, -14, 0, 10)
		backHolder.Size = UDim2.fromOffset(100, 44)
		back.Activated:Connect(function()
			mode = "detail"
			render()
		end)
		local filterRow = Instance.new("Frame")
		filterRow.BackgroundTransparency = 1
		filterRow.Position = UDim2.fromOffset(14, 46)
		filterRow.Size = UDim2.fromOffset(436, 28)
		filterRow.Parent = listLayer
		C.list(filterRow, 4, true)
		for _, f in FILTERS do
			local b = Instance.new("TextButton")
			b.AutoButtonColor = false
			b.BorderSizePixel = 0
			b.Size = UDim2.fromOffset(58, 26)
			b.FontFace = font.label
			b.TextSize = 12
			b.Text = f.label
			b.Parent = filterRow
			local active = filter == f.id
			b.BackgroundColor3 = if active then color.cyan else color.nightLight
			b.TextColor3 = if active then color.night else color.white
			b.Activated:Connect(function()
				filter = f.id
				render()
			end)
			filterButtons[f.id] = b
		end
		local scroll = Instance.new("ScrollingFrame")
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 4
		scroll.ScrollBarImageColor3 = color.cyan
		scroll.Position = UDim2.fromOffset(14, 82)
		scroll.Size = UDim2.fromOffset(436, 400)
		scroll.CanvasSize = UDim2.new()
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.Parent = listLayer
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 4)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = scroll
		local shown = 0
		for _, entry in roster do
			local def = PlayerCatalog.get(entry.playerId)
			if def and (filter == "ALL" or def.role == filter) then
				shown += 1
				local row = Instance.new("TextButton")
				row.Name = "Row"
				row.AutoButtonColor = false
				row.BackgroundColor3 = color.nightLight
				row.BackgroundTransparency = 0.15
				row.BorderSizePixel = 0
				row.Size = UDim2.fromOffset(430, 42)
				row.LayoutOrder = shown
				row.Text = ""
				row.Parent = scroll
				local text = C.text({
					text = ("%s"):format(ClubName.upper(def.displayName)),
					font = font.title,
					size = 13,
					color = color.white,
					parent = row,
				})
				text.AutomaticSize = Enum.AutomaticSize.None
				text.Position = UDim2.fromOffset(10, 6)
				text.Size = UDim2.fromOffset(220, 18)
				text.TextTruncate = Enum.TextTruncate.AtEnd
				local info = C.text({
					text = ("%s · NIV. %d · OVR %d"):format(
						ROLE_SHORT[def.role] or def.role,
						entry.level,
						entry.overall
					),
					font = font.uiBold,
					size = 10,
					color = color.dim,
					parent = row,
				})
				info.AutomaticSize = Enum.AutomaticSize.None
				info.Position = UDim2.fromOffset(10, 24)
				info.Size = UDim2.fromOffset(280, 14)
				local uid = entry.uid
				row.Activated:Connect(function()
					onRosterTapped(uid)
				end)
			end
		end
		if shown == 0 then
			local empty = C.text({
				text = if #roster == 0 then "Chargement de l'effectif…" else "Aucun joueur à ce poste.",
				font = font.body,
				size = 14,
				color = color.dim,
				parent = listLayer,
			})
			empty.Position = UDim2.fromOffset(18, 92)
		end
	end

	-- ─── Détail joueur (objets d'XP) ───────────────────────────────────────
	local detailOpen = false
	openPlayerDetail = function(uid: string)
		if detailOpen then
			return
		end
		local entry = rosterIndex()[uid]
		local def = entry and PlayerCatalog.get(entry.playerId)
		if not def then
			return
		end
		detailOpen = true
		local cap = Progression.maxLevel(def.rarity)
		local parchment = C.parchment(
			gui,
			def.displayName,
			("%s · %s · NIV. %d / %d"):format(
				Recruitment.ROLE_NAME[def.role],
				Theme.RARITY_NAME[def.rarity],
				entry.level,
				cap
			),
			640
		)
		parchment.gui.Destroying:Once(function()
			detailOpen = false
		end)
		local body = parchment.body
		local levelLabel = C.text({
			text = ("NIVEAU %d / %d"):format(entry.level, cap),
			font = font.title,
			size = 18,
			color = color.white,
			order = 5,
			parent = body,
		})
		C.text({
			text = "Les objets en trop ne sont pas consommés au plafond ; l'XP en trop y est perdue.",
			font = font.body,
			size = 13,
			color = color.dim,
			order = 6,
			parent = body,
		})
		local using = false
		local function itemRow(order: number, item: XpItems.XpItem, count: number)
			local slot = Instance.new("Frame")
			slot.BackgroundTransparency = 1
			slot.Size = UDim2.new(1, 0, 0, 52)
			slot.LayoutOrder = order
			slot.Parent = body
			local itemName = C.text({
				text = item.displayName,
				font = font.title,
				size = 17,
				color = color.white,
				parent = slot,
			})
			itemName.AutomaticSize = Enum.AutomaticSize.None
			itemName.Size = UDim2.new(0.4, 0, 0, 24)
			itemName.Position = UDim2.fromOffset(0, 2)
			local info = C.text({
				text = ("%s · ×%d"):format(item.description, count),
				font = font.body,
				size = 12,
				color = color.dim,
				parent = slot,
			})
			info.AutomaticSize = Enum.AutomaticSize.None
			info.Size = UDim2.new(0.55, 0, 0, 18)
			info.Position = UDim2.fromOffset(0, 28)
			local oneSlot = Instance.new("Frame")
			oneSlot.BackgroundTransparency = 1
			oneSlot.AnchorPoint = Vector2.new(1, 0.5)
			oneSlot.Position = UDim2.new(1, -150, 0.5, 0)
			oneSlot.Size = UDim2.fromOffset(140, 48 + Theme.BUTTON_DEPTH)
			oneSlot.Parent = slot
			local oneButton = C.button(oneSlot, "UTILISER ×1", color.cyan, 1)
			local maxSlot = Instance.new("Frame")
			maxSlot.BackgroundTransparency = 1
			maxSlot.AnchorPoint = Vector2.new(1, 0.5)
			maxSlot.Position = UDim2.new(1, 0, 0.5, 0)
			maxSlot.Size = UDim2.fromOffset(140, 48 + Theme.BUTTON_DEPTH)
			maxSlot.Parent = slot
			local maxButton = C.button(maxSlot, "PLAFOND", color.yellow, 1)
			local have = count
			local function refresh()
				info.Text = ("%s · ×%d"):format(item.description, have)
				local usable = have > 0 and entry.level < cap and not using
				C.setEnabled(oneButton, usable)
				C.setEnabled(maxButton, usable)
			end
			local function use(amount: number)
				if using or have <= 0 or entry.level >= cap then
					return
				end
				using = true
				refresh()
				local ok, res = pcall(UseXpItem.InvokeServer, UseXpItem, uid, item.id, amount)
				using = false
				if ok and type(res) == "table" and res.ok then
					have = math.max(0, have - (tonumber(res.used) or 0))
					entry.level = tonumber(res.level) or entry.level
					cap = tonumber(res.maxLevel) or cap
					levelLabel.Text = ("NIVEAU %d / %d"):format(entry.level, cap)
					loadRoster()
				else
					local err = if ok and type(res) == "table" then res.error else "network"
					errorText = ERRORS[err] or "Objet impossible à utiliser."
					render()
				end
				refresh()
			end
			oneButton.Activated:Connect(function()
				use(1)
			end)
			maxButton.Activated:Connect(function()
				use(999)
			end)
			refresh()
		end
		local inventory = if profile and type(profile.inventory) == "table" then profile.inventory else {}
		for index, item in XpItems.LIST do
			itemRow(index, item, tonumber(inventory[item.id]) or 0)
		end
	end

	-- ─── Rendu ─────────────────────────────────────────────────────────────
	local formatVisuals: { [MatchFormats.FormatId]: { frame: Frame, label: TextLabel, set: (active: boolean) -> () } } =
		{}

	local function buildFormatTabs()
		for _, visual in formatVisuals do
			visual.frame:Destroy()
		end
		formatVisuals = {}
		local list = MatchFormats.ORDER
		for i, id in list do
			local holder = Instance.new("Frame")
			holder.BackgroundTransparency = 1
			holder.Size = UDim2.fromOffset(254, 44)
			holder.Position = UDim2.fromOffset((i - 1) * 266, 0)
			holder.Parent = formatRow
			local face = C.slant(holder, Vector2.new(250, 44), color.night, 0.05)
			face.frame.Position = UDim2.fromOffset(0, 0)
			local label = C.text({
				text = if id == "full" then "MATCH À 11" else "MATCH RAPIDE 4",
				font = font.title,
				size = 16,
				color = color.white,
				align = Enum.TextXAlignment.Center,
				parent = face.frame,
			})
			label.AutomaticSize = Enum.AutomaticSize.None
			label.Size = UDim2.fromScale(1, 1)
			label.TextYAlignment = Enum.TextYAlignment.Center
			local button = Instance.new("TextButton")
			button.Text = ""
			button.AutoButtonColor = false
			button.BackgroundTransparency = 1
			button.Size = UDim2.fromScale(1, 1)
			button.ZIndex = 5
			button.Parent = holder
			button.Activated:Connect(function()
				if formatId ~= id then
					formatId = id
					selectedSlot = nil
					mode = "detail"
					errorText = nil
					render()
				end
			end)
			formatVisuals[id] = {
				frame = holder,
				label = label,
				set = function(active: boolean)
					face.setColor(if active then color.cyan else color.night)
					face.setTransparency(if active then 0 else 0.05)
					label.TextColor3 = if active then color.night else color.white
				end,
			}
		end
	end

	local formationVisuals: { [string]: { frame: Frame, label: TextLabel, set: (active: boolean) -> () } } =
		{}
	local function buildFormationTabs()
		for _, visual in formationVisuals do
			visual.frame:Destroy()
		end
		formationVisuals = {}
		local list = Formations.forFormat(formatId)
		local width = if #list <= 4 then 160 else 150
		for i, f in list do
			local holder = Instance.new("Frame")
			holder.BackgroundTransparency = 1
			holder.Size = UDim2.fromOffset(width, 30)
			holder.LayoutOrder = i
			holder.Parent = formationScroll
			local face = C.slant(holder, Vector2.new(width - 8, 28), color.night, 0.15)
			face.frame.Position = UDim2.fromOffset(0, 0)
			local label = C.text({
				text = ClubName.upper(f.displayName),
				font = font.title,
				size = 11,
				color = color.white,
				align = Enum.TextXAlignment.Center,
				parent = face.frame,
			})
			label.AutomaticSize = Enum.AutomaticSize.None
			label.Size = UDim2.fromScale(1, 1)
			label.TextYAlignment = Enum.TextYAlignment.Center
			local button = Instance.new("TextButton")
			button.Text = ""
			button.AutoButtonColor = false
			button.BackgroundTransparency = 1
			button.Size = UDim2.fromScale(1, 1)
			button.ZIndex = 5
			button.Parent = holder
			button.Activated:Connect(function()
				if not busy and currentFormation().id ~= f.id then
					sendFormation(f.id)
				end
			end)
			formationVisuals[f.id] = {
				frame = holder,
				label = label,
				set = function(active: boolean)
					face.setColor(if active then color.cyan else color.night)
					face.setTransparency(if active then 0 else 0.15)
					label.TextColor3 = if active then color.night else color.white
				end,
			}
		end
	end

	render = function()
		local format = MatchFormats.BY_ID[formatId]
		local slots = currentSlots()
		local byUid = rosterIndex()
		local formation = currentFormation()

		buildFormatTabs()
		for id, visual in formatVisuals do
			visual.set(id == formatId)
		end
		buildFormationTabs()
		for id, visual in formationVisuals do
			visual.set(id == formation.id)
		end
		bench.Visible = format.bench > 0
		-- cartes du terrain + banc
		for _, child in cardsLayer:GetChildren() do
			child:Destroy()
		end
		for _, child in benchRow:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local slotOf: { [string]: number } = {}
		for i = 1, MatchFormats.size(format) do
			local slot = formation.slots[i]
			local role = if slot then slot.role else "REM"
			local uid = slots[i]
			local entry = if type(uid) == "string" then byUid[uid] else nil
			if entry then
				slotOf[entry.uid] = i
			end
			local card = buildCard(i, role, entry, selectedSlot == i)
			if slot and i <= format.starters then
				-- Perspective du trapèze : y légèrement compressé en haut, largeur réduite à cette hauteur.
				local t = 1 - slot.y / 100
				local cy = (t ^ 0.92) * 459
				local inset = PITCH_TOP_INSET * (1 - (46 + cy) / 505)
				local usable = 698 - 2 * inset
				card.Position = UDim2.fromOffset(inset + slot.x / 100 * usable, cy)
				card.Parent = cardsLayer
			else
				card.AnchorPoint = Vector2.new(0, 0.5)
				card.Position = UDim2.fromOffset(0, 32)
				card.Parent = benchRow
			end
		end
		-- fiche / liste
		detailLayer.Visible = mode == "detail"
		listLayer.Visible = mode == "list"
		if mode == "detail" then
			buildDetail(activeEntry())
		else
			buildList()
		end
		-- monnaies + entraînement
		if profile then
			prestige.setValue(tonumber(profile.prestige) or 0)
			notoriety.setValue(tonumber(profile.notoriety) or 0)
		end
		trainButton.setEnabled(true)
		-- texte d'aide / erreurs
		if errorText then
			hint.TextColor3 = color.red
			hint.Text = errorText
		elseif selectedSlot then
			hint.TextColor3 = color.white
			hint.Text = ("Place n°%d choisie : choisis un joueur dans l'effectif."):format(selectedSlot)
		else
			hint.TextColor3 = color.dim
			hint.Text = "Touche une place du terrain, puis un joueur de l'effectif."
		end
	end

	-- ─── Événements fixes ──────────────────────────────────────────────────
	trainButton.button.Activated:Connect(function()
		if not trainButton.button.Active then
			return
		end
		for _, callback in trainCallbacks do
			callback()
		end
	end)

	local function close()
		if not gui.Enabled then
			return
		end
		gui.Enabled = false
		selectedSlot = nil
		mode = "detail"
		errorText = nil
		for _, callback in closedCallbacks do
			callback()
		end
	end
	backButton.Text = "RETOUR"
	backButton.Activated:Connect(close)

	local screen: Screen
	screen = {
		open = function()
			gui.Enabled = true
			render()
			task.spawn(loadRoster)
		end,
		close = close,
		isOpen = function()
			return gui.Enabled
		end,
		setProfile = function(newProfile: any)
			profile = newProfile
			if not gui.Enabled or busy then
				return
			end
			if newProfile.rosterCount ~= rosterLoadedFor then
				rosterLoadedFor = newProfile.rosterCount
				task.spawn(loadRoster)
			else
				render()
			end
		end,
		onClosed = function(callback: () -> ())
			table.insert(closedCallbacks, callback)
		end,
		onTrain = function(callback: () -> ())
			table.insert(trainCallbacks, callback)
		end,
	}
	return screen
end

return SquadScreen
