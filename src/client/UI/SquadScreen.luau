--!strict
-- Écran « Effectif » : collection de joueurs et compositions (match rapide / match à 11).
-- Interaction : toucher une place de la composition, puis un joueur de l'effectif
-- (un joueur déjà aligné échange sa place). Le serveur valide chaque changement.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local MatchFormats = require(Config:WaitForChild("MatchFormats"))
local Squad = require(Shared:WaitForChild("Squad"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)
local PlayerTile = require(script.Parent.PlayerTile)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetRoster = Remotes:WaitForChild("GetRoster") :: RemoteFunction
local SetLineup = Remotes:WaitForChild("SetLineup") :: RemoteFunction

local color = Theme.Color
local font = Theme.Font

local DESIGN_W, DESIGN_H = 940, 540
local HEADER_H, FOOTER_H = 56, 28
local CELL_GAP = 12
local CAPTION_H = 18

type RosterEntry = Squad.Owned & { overall: number }
type RoleFilter = "ALL" | "GK" | "DF" | "MF" | "FW"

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
	invalid = "Composition refusée, réessaie.",
}

export type Screen = {
	open: () -> (),
	close: () -> (),
	isOpen: () -> boolean,
	setProfile: (profile: any) -> (),
	onClosed: (callback: () -> ()) -> (),
}

local SquadScreen = {}

-- Onglet plat (papier kraft ; actif = encre).
local function tab(parent: Instance, text: string, width: number, order: number): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BorderSizePixel = 0
	b.Size = UDim2.fromOffset(width, 34)
	b.FontFace = font.label
	b.TextSize = 15
	b.Text = text
	b.LayoutOrder = order
	b.Parent = parent
	C.stroke(b, color.ink, 2)
	return b
end

local function setTabActive(b: TextButton, active: boolean)
	b.BackgroundColor3 = if active then color.ink else color.kraft
	b.TextColor3 = if active then color.paper else color.ink
end

local function grid(parent: Instance, cellHeight: number): (ScrollingFrame, UIGridLayout)
	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = color.ink
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = parent
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = scroll
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(PlayerTile.WIDTH, cellHeight)
	layout.CellPadding = UDim2.fromOffset(CELL_GAP, CELL_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	return scroll, layout
end

-- Cellule de grille qui contient une fiche (la fiche garde sa taille fixe).
local function cell(parent: Instance, height: number, order: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromOffset(PlayerTile.WIDTH, height)
	f.LayoutOrder = order
	f.Parent = parent
	return f
end

function SquadScreen.mount(playerGui: PlayerGui): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "Squad"
	gui.DisplayOrder = 10
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = color.board
	backdrop.BackgroundTransparency = 0.2
	backdrop.BorderSizePixel = 0
	backdrop.Active = true
	backdrop.Parent = gui

	local stage = Instance.new("Frame")
	stage.AnchorPoint = Vector2.new(0.5, 0.5)
	stage.Position = UDim2.fromScale(0.5, 0.5)
	stage.Size = UDim2.fromOffset(DESIGN_W, DESIGN_H)
	stage.BackgroundTransparency = 1
	stage.Parent = gui
	local stageScale = Instance.new("UIScale")
	stageScale.Parent = stage
	local function fit()
		local area = gui.AbsoluteSize
		if area.X > 0 then
			stageScale.Scale = math.min(1, area.X * 0.96 / DESIGN_W, area.Y * 0.94 / DESIGN_H)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

	local holder, card = C.paperCard(stage)
	holder.AutomaticSize = Enum.AutomaticSize.None
	holder.Size = UDim2.fromScale(1, 1)
	card.AutomaticSize = Enum.AutomaticSize.None
	card.Size = UDim2.fromScale(1, 1)
	C.padding(card, 16, 14)

	-- En-tête : titre, formats, fermer
	local header = Instance.new("Frame")
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, HEADER_H)
	header.Parent = card

	local title = C.text({ text = "EFFECTIF", font = font.display, size = 30, parent = header })
	title.Size = UDim2.fromOffset(170, 0)
	title.Position = UDim2.fromOffset(0, 6)

	local formatRow = Instance.new("Frame")
	formatRow.BackgroundTransparency = 1
	formatRow.Position = UDim2.fromOffset(180, 10)
	formatRow.Size = UDim2.fromOffset(400, 34)
	formatRow.Parent = header
	C.list(formatRow, 8, true)
	local formatTabs: { [MatchFormats.FormatId]: TextButton } = {}
	for i, formatId in MatchFormats.ORDER do
		local format = MatchFormats.BY_ID[formatId]
		formatTabs[formatId] = tab(
			formatRow,
			("%s (%d)"):format(string.upper(format.displayName), MatchFormats.size(format)),
			186,
			i
		)
	end

	local closeSlot = Instance.new("Frame")
	closeSlot.BackgroundTransparency = 1
	closeSlot.AnchorPoint = Vector2.new(1, 0)
	closeSlot.Position = UDim2.fromScale(1, 0)
	closeSlot.Size = UDim2.fromOffset(130, 50 + Theme.BUTTON_DEPTH)
	closeSlot.Parent = header
	local closeButton = C.button(closeSlot, "FERMER", color.ink, 1)

	-- Corps : composition (tableau tactique) | effectif (fiche)
	local bodyTop = HEADER_H + 8
	local bodyHeight = -(bodyTop + FOOTER_H + 6)

	local pitchPanel = Instance.new("Frame")
	pitchPanel.BackgroundColor3 = color.pitch
	pitchPanel.BorderSizePixel = 0
	pitchPanel.Position = UDim2.fromOffset(0, bodyTop)
	pitchPanel.Size = UDim2.new(0.43, 0, 1, bodyHeight)
	pitchPanel.Parent = card
	C.stroke(pitchPanel)
	local pitchTitle =
		C.text({ text = "", font = font.display, size = 16, color = color.paper, parent = pitchPanel })
	pitchTitle.Position = UDim2.fromOffset(12, 8)
	pitchTitle.Size = UDim2.new(1, -24, 0, 0)
	local slotsScroll = grid(pitchPanel, PlayerTile.HEIGHT + CAPTION_H)
	slotsScroll.Position = UDim2.fromOffset(8, 34)
	slotsScroll.Size = UDim2.new(1, -16, 1, -40)

	local rosterPanel = Instance.new("Frame")
	rosterPanel.BackgroundTransparency = 1
	rosterPanel.Position = UDim2.new(0.45, 0, 0, bodyTop)
	rosterPanel.Size = UDim2.new(0.55, 0, 1, bodyHeight)
	rosterPanel.Parent = card

	local filterRow = Instance.new("Frame")
	filterRow.BackgroundTransparency = 1
	filterRow.Size = UDim2.new(1, 0, 0, 34)
	filterRow.Parent = rosterPanel
	C.list(filterRow, 6, true)
	local filterTabs: { [RoleFilter]: TextButton } = {}
	for i, filter in FILTERS do
		filterTabs[filter.id] = tab(filterRow, filter.label, 64, i)
	end
	local rosterCount =
		C.text({ text = "", font = font.typewriter, size = 13, color = color.pencil, parent = filterRow })
	rosterCount.AutomaticSize = Enum.AutomaticSize.None
	rosterCount.Size = UDim2.fromOffset(150, 34)
	rosterCount.TextXAlignment = Enum.TextXAlignment.Right
	rosterCount.TextYAlignment = Enum.TextYAlignment.Center
	rosterCount.LayoutOrder = #FILTERS + 1

	local rosterScroll = grid(rosterPanel, PlayerTile.HEIGHT)
	rosterScroll.Position = UDim2.fromOffset(0, 42)
	rosterScroll.Size = UDim2.new(1, 0, 1, -42)
	local emptyNote =
		C.text({ text = "", font = font.hand, size = 20, color = color.pencil, parent = rosterPanel })
	emptyNote.Position = UDim2.fromOffset(6, 60)

	local hint = C.text({ text = "", font = font.hand, size = 19, color = color.pencil, parent = card })
	hint.AnchorPoint = Vector2.new(0, 1)
	hint.Position = UDim2.fromScale(0, 1)

	-- ─── État ──────────────────────────────────────────────────────────────

	local profile: any = nil
	local roster: { RosterEntry } = {}
	local rosterLoadedFor = -1 -- rosterCount du profil au dernier chargement
	local formatId: MatchFormats.FormatId = "quick"
	local filter: RoleFilter = "ALL"
	local selectedSlot: number? = nil
	local busy = false
	local errorText: string? = nil

	local slotTiles: { PlayerTile.Tile } = {}
	local slotTilesFormat: MatchFormats.FormatId? = nil
	local rosterTiles: { Frame } = {}

	local render: () -> ()

	local function currentSlots(): { string }
		local lineups = if profile then profile.lineups else nil
		local slots = if type(lineups) == "table" then lineups[formatId] else nil
		return if type(slots) == "table" then slots else {}
	end

	local function rosterIndex(): { [string]: RosterEntry }
		local byUid = {}
		for _, entry in roster do
			byUid[entry.uid] = entry
		end
		return byUid
	end

	local function slotCaption(format: MatchFormats.Format, index: number, entry: RosterEntry?): string
		if index == MatchFormats.KEEPER_SLOT then
			local def = if entry then PlayerCatalog.get(entry.playerId) else nil
			return if def and def.role ~= "GK" then "GARDIEN · HORS POSTE" else "GARDIEN"
		end
		return if index <= format.starters then "TITULAIRE" else "REMPLAÇANT"
	end

	local function loadRoster()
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
		-- Affichage immédiat ; le profil renvoyé par le serveur fait foi.
		local previous = currentSlots()
		profile.lineups[formatId] = newSlots
		selectedSlot = nil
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

	local function onRosterTapped(uid: string)
		if busy then
			return
		end
		local target = selectedSlot
		if target == nil then
			errorText = "Choisis d'abord une place à gauche."
			render()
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
			newSlots[from] = newSlots[target] -- échange de place
		end
		newSlots[target] = uid
		sendLineup(newSlots)
	end

	-- ─── Rendu ─────────────────────────────────────────────────────────────

	render = function()
		local format = MatchFormats.BY_ID[formatId]
		local size = MatchFormats.size(format)
		local slots = currentSlots()
		local byUid = rosterIndex()

		for id, button in formatTabs do
			setTabActive(button, id == formatId)
		end
		for id, button in filterTabs do
			setTabActive(button, id == filter)
		end
		pitchTitle.Text = if format.bench > 0
			then ("COMPOSITION — %d TITULAIRES + %d REMPLAÇANTS"):format(format.starters, format.bench)
			else ("COMPOSITION — %d TITULAIRES"):format(format.starters)

		-- Places de la composition (reconstruites au changement de format)
		if slotTilesFormat ~= formatId then
			for _, tile in slotTiles do
				(tile.button.Parent :: Instance):Destroy()
			end
			slotTiles = {}
			for i = 1, size do
				local holderCell = cell(slotsScroll, PlayerTile.HEIGHT + CAPTION_H, i)
				local tile = PlayerTile.new(holderCell, 1)
				tile.button.Activated:Connect(function()
					if busy then
						return
					end
					errorText = nil
					selectedSlot = if selectedSlot == i then nil else i
					render()
				end)
				slotTiles[i] = tile
			end
			slotTilesFormat = formatId
		end
		local slotOf: { [string]: number } = {}
		for i, tile in slotTiles do
			local uid = slots[i]
			local entry = if type(uid) == "string" then byUid[uid] else nil
			if entry then
				slotOf[entry.uid] = i
			end
			tile.set(
				if entry
					then { playerId = entry.playerId, level = entry.level, overall = entry.overall }
					else nil,
				slotCaption(format, i, entry)
			)
			tile.setSelected(selectedSlot == i)
			tile.setTag(tostring(i))
		end

		-- Effectif filtré
		for _, f in rosterTiles do
			f:Destroy()
		end
		rosterTiles = {}
		local shown = 0
		for _, entry in roster do
			local def = PlayerCatalog.get(entry.playerId)
			if def and (filter == "ALL" or def.role == filter) then
				shown += 1
				local holderCell = cell(rosterScroll, PlayerTile.HEIGHT, shown)
				local tile = PlayerTile.new(holderCell, 1)
				tile.set({ playerId = entry.playerId, level = entry.level, overall = entry.overall })
				local inSlot = slotOf[entry.uid]
				tile.setTag(if inSlot then tostring(inSlot) else nil)
				local uid = entry.uid
				tile.button.Activated:Connect(function()
					onRosterTapped(uid)
				end)
				table.insert(rosterTiles, holderCell)
			end
		end
		emptyNote.Text = if #roster == 0
			then "Chargement de l'effectif…"
			elseif shown == 0 then "Aucun joueur à ce poste."
			else ""
		rosterCount.Text = ("%d joueur%s"):format(#roster, if #roster > 1 then "s" else "")

		if errorText then
			hint.TextColor3 = color.stampRed
			hint.Text = errorText
		elseif selectedSlot then
			hint.TextColor3 = color.ink
			hint.Text = ("Place n°%d choisie : touche un joueur pour l'y mettre."):format(selectedSlot)
		else
			hint.TextColor3 = color.pencil
			hint.Text = "Touche une place de la composition, puis un joueur de ton effectif."
		end
	end

	for id, button in formatTabs do
		button.Activated:Connect(function()
			if formatId ~= id then
				formatId = id
				selectedSlot = nil
				errorText = nil
				render()
			end
		end)
	end
	for id, button in filterTabs do
		button.Activated:Connect(function()
			filter = id
			render()
		end)
	end

	local screen: Screen

	local closedCallbacks: { () -> () } = {}
	local function close()
		if not gui.Enabled then
			return
		end
		gui.Enabled = false
		selectedSlot = nil
		errorText = nil
		for _, callback in closedCallbacks do
			callback()
		end
	end
	closeButton.Activated:Connect(close)

	screen = {
		onClosed = function(callback: () -> ())
			table.insert(closedCallbacks, callback)
		end,
		open = function()
			gui.Enabled = true
			fit()
			C.popIn(holder)
			render()
			if profile then
				rosterLoadedFor = profile.rosterCount
			end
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
	}
	return screen
end

return SquadScreen
