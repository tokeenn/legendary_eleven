--!strict
-- Écran « Fiche du coach » : école, lignée, aptitudes, réputation, tirages, recrutement.
-- Direction artistique : docs/design/ART_DIRECTION.md.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Schools = require(Config:WaitForChild("Schools"))
local Surnames = require(Config:WaitForChild("Surnames"))
local Notoriety = require(Config:WaitForChild("Notoriety"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Coach = require(Shared:WaitForChild("Coach"))
local Recruitment = require(Shared:WaitForChild("Recruitment"))
local CoachName = require(Shared:WaitForChild("CoachName"))
local Teams = require(Config:WaitForChild("Teams"))

local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local PackOpening = require(UI:WaitForChild("PackOpening"))
local SquadScreen = require(UI:WaitForChild("SquadScreen"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetProfile = Remotes:WaitForChild("GetProfile") :: RemoteFunction
local RollIdentity = Remotes:WaitForChild("RollIdentity") :: RemoteFunction
local DecideRoll = Remotes:WaitForChild("DecideRoll") :: RemoteFunction
local Recruit = Remotes:WaitForChild("Recruit") :: RemoteFunction
local SetFirstName = Remotes:WaitForChild("SetFirstName") :: RemoteFunction
local ProfileUpdated = Remotes:WaitForChild("ProfileUpdated") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local color = Theme.Color
local font = Theme.Font

type Kind = "school" | "surname"

local ERRORS = {
	cooldown = "Doucement, coach !",
	pending = "Décide d'abord : on garde ou on jette ?",
	nothing_pending = "Aucun dossier en attente.",
	no_spins = "Plus de tirages disponibles.",
	no_prestige = "Pas assez de Prestige.",
	roster_full = "Effectif complet.",
	not_loaded = "Chargement du dossier…",
	invalid = "Requête invalide.",
	locked = "Changement d'école pas encore débloqué.",
	name_locked = "Ton prénom est déjà inscrit.",
	name_filtered = "Ce prénom n'est pas accepté. Essaie-en un autre.",
	filter_unavailable = "Vérification du prénom impossible, réessaie.",
	too_short = CoachName.REASON_TEXT.too_short,
	too_long = CoachName.REASON_TEXT.too_long,
	invalid_chars = CoachName.REASON_TEXT.invalid_chars,
}

local STAT_BAR_MAX = 30
local MIN_FIT_SCALE = 0.6

-- ─── Mise en page adaptative ───────────────────────────────────────────────

local gui = Instance.new("ScreenGui")
gui.Name = "CoachSheet"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

-- Deux fiches : côte à côte en paysage (cas majoritaire sur mobile), empilées en portrait.
local board = Instance.new("Frame")
board.AnchorPoint = Vector2.new(0.5, 0.5)
board.Position = UDim2.fromScale(0.5, 0.5)
board.AutomaticSize = Enum.AutomaticSize.XY
board.BackgroundTransparency = 1
board.Parent = gui
local boardLayout = C.list(board, 24, true)
boardLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
local fitScale = Instance.new("UIScale")
fitScale.Parent = board

local function sheetSlot(index: number): (Frame, Frame, Frame)
	local slot = Instance.new("Frame")
	slot.BackgroundTransparency = 1
	slot.Size = UDim2.fromOffset(400, 0)
	slot.AutomaticSize = Enum.AutomaticSize.Y
	slot.LayoutOrder = index
	slot.Parent = board
	local holder, card = C.paperCard(slot)
	C.padding(card, 18, 22)
	C.list(card, 8)
	return slot, holder, card
end

local identitySlot, sheetHolder, sheet = sheetSlot(1)
local actionSlot, deskHolder, desk = sheetSlot(2)
C.clip(sheetHolder)
C.clip(deskHolder)

-- Zone réellement disponible (barre du haut et encoches exclues) = taille du ScreenGui.
local function relayout()
	local area = gui.AbsoluteSize
	if area.X <= 0 then
		return
	end
	local landscape = area.X > area.Y * 1.15
	boardLayout.FillDirection = if landscape
		then Enum.FillDirection.Horizontal
		else Enum.FillDirection.Vertical
	local width = if landscape then math.min(400, (area.X * 0.94 - 24) / 2) else math.min(420, area.X * 0.92)
	identitySlot.Size = UDim2.fromOffset(width, 0)
	actionSlot.Size = UDim2.fromOffset(width, 0)
end

-- Réduit `target` pour qu'il tienne dans la zone, sans l'agrandir ni descendre sous MIN_FIT_SCALE.
local function fitTo(target: GuiObject, scale: UIScale)
	local area = gui.AbsoluteSize
	local current = math.max(scale.Scale, 0.01)
	local naturalX = target.AbsoluteSize.X / current
	local naturalY = target.AbsoluteSize.Y / current
	if naturalX <= 0 or naturalY <= 0 or area.X <= 0 then
		return
	end
	local wanted =
		math.clamp(math.min(1, area.X * 0.96 / naturalX, area.Y * 0.94 / naturalY), MIN_FIT_SCALE, 1)
	if math.abs(wanted - scale.Scale) > 0.002 then
		scale.Scale = wanted
	end
end

local fitTargets: { { target: GuiObject, scale: UIScale } } = {}
local function registerFit(target: GuiObject, scale: UIScale)
	table.insert(fitTargets, { target = target, scale = scale })
	target:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		fitTo(target, scale)
	end)
end

local function refit()
	relayout()
	task.defer(function()
		for _, entry in fitTargets do
			fitTo(entry.target, entry.scale)
		end
	end)
end

local order = 0
local function nextOrder(): number
	order += 1
	return order
end

local function halfRow(parent: Instance): Frame
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 50 + Theme.BUTTON_DEPTH)
	row.LayoutOrder = nextOrder()
	row.Parent = parent
	C.list(row, 12, true)
	return row
end

local function halfButton(row: Frame, text: string, fill: Color3, index: number): TextButton
	local slot = Instance.new("Frame")
	slot.BackgroundTransparency = 1
	slot.Size = UDim2.new(0.5, -6, 1, 0)
	slot.LayoutOrder = index
	slot.Parent = row
	local face = C.button(slot, text, fill, 1)
	C.setEnabled(face, false) -- activé au premier rendu du profil
	return face
end

local function note(parent: Instance, textFont: Font, size: number, textColor: Color3): TextLabel
	return C.text({
		text = "",
		font = textFont,
		size = size,
		color = textColor,
		order = nextOrder(),
		parent = parent,
	})
end

-- ─── Fiche 1 : identité du coach ───────────────────────────────────────────

local clubTitle, schoolSubtitle, banner = C.banner(sheet, nextOrder())
local CREST_SIZE = 54
local bannerCrest = C.crest(banner, CREST_SIZE)
bannerCrest.frame.AnchorPoint = Vector2.new(1, 0.5)
bannerCrest.frame.Position = UDim2.new(1, 0, 0.5, 0)
bannerCrest.frame.ZIndex = 3
clubTitle.Size = UDim2.new(1, -(CREST_SIZE + 10), 0, 0)
schoolSubtitle.Size = UDim2.new(1, -(CREST_SIZE + 10), 0, 0)

-- Ligne de formulaire : « LIBELLÉ  valeur manuscrite  [TAMPON] »
local function fieldRow(labelText: string): (TextLabel, C.Stamp)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 40)
	row.LayoutOrder = nextOrder()
	row.Parent = sheet

	local label =
		C.text({ text = labelText, font = font.label, size = 14, color = color.pencil, parent = row })
	label.Size = UDim2.new(0.2, 0, 0, 0)
	label.Position = UDim2.fromOffset(0, 12)

	local value = C.text({ text = "", font = font.hand, size = 24, parent = row })
	value.Position = UDim2.new(0.2, 0, 0, 4)
	value.Size = UDim2.new(0.8, -130, 0, 0)
	value.TextTruncate = Enum.TextTruncate.AtEnd
	value.TextWrapped = false

	local underline = Instance.new("Frame")
	underline.BackgroundColor3 = color.rule
	underline.BorderSizePixel = 0
	underline.Position = UDim2.new(0.2, 0, 1, -4)
	underline.Size = UDim2.new(0.8, -130, 0, 2)
	underline.Parent = row

	local stamp = C.stamp(row, 120)
	stamp.frame.AnchorPoint = Vector2.new(1, 0.5)
	stamp.frame.Position = UDim2.new(1, -2, 0.5, 0)

	return value, stamp
end

local firstNameValue, firstNameStamp = fieldRow("PRÉNOM")
firstNameStamp.frame.Visible = false -- le prénom n'a pas de rareté
local surnameValue, surnameStamp = fieldRow("NOM")
local schoolValue, schoolStamp = fieldRow("ÉCOLE")

C.rule(sheet, nextOrder(), color.ink, 2)
C.text({ text = "APTITUDES", font = font.display, size = 16, order = nextOrder(), parent = sheet })

local statTactics = C.statRow(sheet, "TACTIQUE", nextOrder())
local statTraining = C.statRow(sheet, "ENTRAÎNEMENT", nextOrder())
local statScouting = C.statRow(sheet, "RECRUTEMENT", nextOrder())
local statCharisma = C.statRow(sheet, "CHARISME", nextOrder())

local perkNote = note(sheet, font.hand, 18, color.ink)
Theme.bindSchool(perkNote, "TextColor3", "primary")

C.rule(sheet, nextOrder(), color.ink, 2)
local reputationLabel = note(sheet, font.display, 16, color.ink)
local setReputation = C.meter(sheet, nextOrder(), color.lightning)
local reputationDetail = note(sheet, font.typewriter, 13, color.pencil)

-- ─── Fiche 2 : bureau du coach ─────────────────────────────────────────────

C.text({ text = "BUREAU DU COACH", font = font.display, size = 26, order = nextOrder(), parent = desk })
C.rule(desk, nextOrder(), color.lightning, 5)

C.text({ text = "RECRUTEMENT", font = font.display, size = 16, order = nextOrder(), parent = desk })
local walletNote = note(desk, font.typewriter, 13, color.ink)
local recruitRow = halfRow(desk)
local recruitOneButton = halfButton(recruitRow, "", color.signal, 1)
local recruitFiveButton = halfButton(recruitRow, "", color.signal, 2)
local recruitNote = note(desk, font.hand, 17, color.pencil)
local squadButton = C.button(desk, "EFFECTIF & COMPOSITION", color.ink, nextOrder())
C.setEnabled(squadButton, false) -- activé au premier rendu du profil

C.rule(desk, nextOrder(), color.ink, 2)
C.text({ text = "TIRAGES D'IDENTITÉ", font = font.display, size = 16, order = nextOrder(), parent = desk })
local identityRow = halfRow(desk)
local rollSchoolButton = halfButton(identityRow, "", Theme.School.primary, 1)
local rollSurnameButton = halfButton(identityRow, "", Theme.School.primary, 2)
Theme.bindSchool(rollSchoolButton, "@Fill", "primary")
Theme.bindSchool(rollSurnameButton, "@Fill", "primary")
local pityNote = note(desk, font.hand, 17, color.pencil)

local statusNote = note(desk, font.hand, 18, color.stampRed)

-- Taux affichés sur demande (obligation Roblox : consultables avant tout tirage).
local ratesToggle = Instance.new("TextButton")
ratesToggle.BackgroundTransparency = 1
ratesToggle.Size = UDim2.new(1, 0, 0, 22)
ratesToggle.FontFace = font.typewriter
ratesToggle.TextSize = 13
Theme.bindSchool(ratesToggle, "TextColor3", "primary")
ratesToggle.TextXAlignment = Enum.TextXAlignment.Left
ratesToggle.Text = "› Voir les taux"
ratesToggle.LayoutOrder = nextOrder()
ratesToggle.Parent = desk
local ratesNote = note(desk, font.typewriter, 12, color.pencil)
ratesNote.Visible = false
ratesToggle.Activated:Connect(function()
	ratesNote.Visible = not ratesNote.Visible
	ratesToggle.Text = if ratesNote.Visible then "‹ Masquer les taux" else "› Voir les taux"
end)

local function formatRates(rates: { [Rarities.Rarity]: number }): string
	local parts = {}
	for _, rarity in Rarities.ORDER do
		local rate = rates[rarity] or 0
		if rate > 0 then
			table.insert(parts, ("%s %s %%"):format(Rarities.INFO[rarity].displayName, tostring(rate)))
		end
	end
	return table.concat(parts, " · ")
end

-- ─── Dossier de tirage d'identité (superposé) ──────────────────────────────

local overlay = Instance.new("Frame")
overlay.Name = "DrawOverlay"
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundColor3 = color.board
overlay.BackgroundTransparency = 1
overlay.Visible = false
overlay.ZIndex = 10
overlay.Active = true -- bloque les clics vers les fiches
overlay.Parent = gui

local folderColumn = Instance.new("Frame")
folderColumn.AnchorPoint = Vector2.new(0.5, 0.5)
folderColumn.Position = UDim2.fromScale(0.5, 0.5)
folderColumn.Size = UDim2.new(0.88, 0, 0, 0)
folderColumn.AutomaticSize = Enum.AutomaticSize.Y
folderColumn.BackgroundTransparency = 1
folderColumn.Parent = overlay
local folderLimit = Instance.new("UISizeConstraint")
folderLimit.MaxSize = Vector2.new(420, math.huge)
folderLimit.Parent = folderColumn
local folderFit = Instance.new("UIScale")
folderFit.Parent = folderColumn

local folderHolder, folder = C.paperCard(folderColumn, color.kraft)
C.padding(folder, 18, 18)
C.list(folder, 10)

local tab = Instance.new("Frame")
tab.BackgroundColor3 = color.kraft
tab.BorderSizePixel = 0
tab.AnchorPoint = Vector2.new(0, 1)
tab.Position = UDim2.fromOffset(16, 2)
tab.Size = UDim2.fromOffset(170, 26)
tab.ZIndex = 3
tab.Parent = folderHolder
C.stroke(tab)
local tabLabel =
	C.text({ text = "", font = font.typewriter, size = 13, align = Enum.TextXAlignment.Center, parent = tab })
tabLabel.AutomaticSize = Enum.AutomaticSize.None
tabLabel.Size = UDim2.fromScale(1, 1)
tabLabel.TextYAlignment = Enum.TextYAlignment.Center

local folderKicker = C.text({ text = "", font = font.label, size = 14, order = 1, parent = folder })
local folderName = C.text({ text = "", font = font.display, size = 34, order = 2, parent = folder })

local stampSlot = Instance.new("Frame")
stampSlot.BackgroundTransparency = 1
stampSlot.Size = UDim2.new(1, 0, 0, 48)
stampSlot.LayoutOrder = 3
stampSlot.Parent = folder
local folderStamp = C.stamp(stampSlot, 170)
folderStamp.frame.AnchorPoint = Vector2.new(0, 0.5)
folderStamp.frame.Position = UDim2.new(0, 4, 0.5, 0)
-- Écusson de l'école proposée (affiché seulement pour un dossier d'école).
local folderCrest = C.crest(stampSlot, 44)
folderCrest.frame.AnchorPoint = Vector2.new(1, 0.5)
folderCrest.frame.Position = UDim2.new(1, -6, 0.5, 0)
folderCrest.frame.Visible = false

local folderDetail = C.text({ text = "", font = font.hand, size = 20, order = 4, parent = folder })
local folderCurrent = C.text({ text = "", font = font.typewriter, size = 13, order = 5, parent = folder })

local decisionRow = Instance.new("Frame")
decisionRow.BackgroundTransparency = 1
decisionRow.Size = UDim2.new(1, 0, 0, 50 + Theme.BUTTON_DEPTH)
decisionRow.LayoutOrder = 6
decisionRow.Parent = folder
C.list(decisionRow, 12, true)
local keepButton = halfButton(decisionRow, "GARDER", color.pitch, 1)
local discardButton = halfButton(decisionRow, "JETER", color.stampRed, 2)

-- ─── Fiche d'inscription (première connexion : choix du prénom) ───────────

local creationOverlay = Instance.new("Frame")
creationOverlay.Name = "CreationOverlay"
creationOverlay.Size = UDim2.fromScale(1, 1)
creationOverlay.BackgroundColor3 = color.board
creationOverlay.BackgroundTransparency = 0.1
creationOverlay.Visible = false
creationOverlay.ZIndex = 30
creationOverlay.Active = true
creationOverlay.Parent = gui

local creationColumn = Instance.new("Frame")
creationColumn.AnchorPoint = Vector2.new(0.5, 0.5)
creationColumn.Position = UDim2.fromScale(0.5, 0.5)
creationColumn.Size = UDim2.new(0.9, 0, 0, 0)
creationColumn.AutomaticSize = Enum.AutomaticSize.Y
creationColumn.BackgroundTransparency = 1
creationColumn.Parent = creationOverlay
local creationLimit = Instance.new("UISizeConstraint")
creationLimit.MaxSize = Vector2.new(420, math.huge)
creationLimit.Parent = creationColumn
local creationFit = Instance.new("UIScale")
creationFit.Parent = creationColumn

local creationHolder, creationCard = C.paperCard(creationColumn)
C.clip(creationHolder)
C.padding(creationCard, 22, 22)
C.list(creationCard, 8)

local function creationText(
	text: string,
	textFont: Font,
	size: number,
	textColor: Color3,
	slot: number
): TextLabel
	return C.text({
		text = text,
		font = textFont,
		size = size,
		color = textColor,
		order = slot,
		parent = creationCard,
	})
end

creationText("FICHE D'INSCRIPTION — CLUB DE FOOTBALL", font.typewriter, 13, color.pencil, 1)
creationText("QUI EST LE NOUVEAU COACH ?", font.display, 28, color.ink, 2)
C.rule(creationCard, 3, color.lightning, 5)
creationText("PRÉNOM", font.label, 14, color.pencil, 4)

local nameField = Instance.new("TextBox")
nameField.Size = UDim2.new(1, 0, 0, 40)
nameField.BackgroundTransparency = 1
nameField.ClearTextOnFocus = false
nameField.FontFace = font.hand
nameField.TextSize = 30
nameField.TextColor3 = color.ink
nameField.PlaceholderText = "Écris ton prénom ici"
nameField.PlaceholderColor3 = color.pencil
nameField.TextXAlignment = Enum.TextXAlignment.Left
nameField.Text = ""
nameField.LayoutOrder = 5
nameField.Parent = creationCard
C.rule(creationCard, 6, color.rule, 2)

local namePreview = creationText("", font.hand, 20, color.ink, 7)
Theme.bindSchool(namePreview, "TextColor3", "primary")
local surnameHint = creationText("", font.typewriter, 13, color.pencil, 8)
creationText("Définitif : ton prénom ne pourra plus être changé.", font.typewriter, 12, color.stampRed, 9)
local creationError = creationText("", font.hand, 18, color.stampRed, 10)

local signSlot = Instance.new("Frame")
signSlot.BackgroundTransparency = 1
signSlot.Size = UDim2.new(1, 0, 0, 50 + Theme.BUTTON_DEPTH)
signSlot.LayoutOrder = 11
signSlot.Parent = creationCard
local signButton = C.button(signSlot, "SIGNER LA FICHE", color.pitch, 1)
C.setEnabled(signButton, false)

gui.Parent = playerGui
local squad = SquadScreen.mount(playerGui)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
registerFit(board, fitScale)
registerFit(folderColumn, folderFit)
registerFit(creationColumn, creationFit)
refit()

-- ─── Rendu ─────────────────────────────────────────────────────────────────

type Entry = { name: string, rarity: Rarities.Rarity, detail: string }

local function entryOf(kind: Kind, id: string?): Entry?
	if kind == "school" then
		local school = Schools.get(id)
		return if school
			then { name = school.displayName, rarity = school.rarity, detail = school.description }
			else nil
	end
	local surname = Surnames.get(id)
	return if surname
		then { name = surname.displayName, rarity = surname.rarity, detail = surname.perk }
		else nil
end

local function stampWith(stamp: C.Stamp, rarity: Rarities.Rarity)
	stamp.set(Theme.RARITY_STAMP[rarity], Theme.rarityInk(rarity))
end

local function nextTierOf(lifetime: number): Notoriety.Tier?
	for _, tier in Notoriety.TIERS do
		if tier.min > lifetime then
			return tier
		end
	end
	return nil
end

local function thousands(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (formatted:gsub("^ ", ""))
end

local lastSchoolId: string? = nil
local lastSurnameId: string? = nil
local openKind: Kind? = nil
local freshRoll: { [Kind]: boolean } = {}
local packOpen = false
local profileState: any = nil

local function openFolder(kind: Kind, pendingId: string, currentId: string?)
	local entry = entryOf(kind, pendingId)
	if not entry then
		return
	end
	local current = entryOf(kind, currentId)

	tabLabel.Text = if kind == "school" then "DOSSIER — ÉCOLE" else "DOSSIER — LIGNÉE"
	folderKicker.Text = if kind == "school" then "NOUVELLE ÉCOLE" else "NOUVEAU NOM DE FAMILLE"
	folderName.Text = entry.name
	stampWith(folderStamp, entry.rarity)
	folderDetail.Text = entry.detail
	local pendingSchool = if kind == "school" then Schools.get(pendingId) else nil
	folderCrest.frame.Visible = pendingSchool ~= nil
	if pendingSchool then
		folderCrest.set(pendingSchool.palette, pendingSchool.crest)
	end
	folderCurrent.Text = if current
		then ("Actuel : %s (%s)"):format(current.name, Rarities.INFO[current.rarity].displayName)
		else ""

	local alreadyOpen = openKind == kind
	openKind = kind
	if alreadyOpen then
		return
	end

	overlay.Visible = true
	folderColumn.Visible = true
	overlay.BackgroundTransparency = 1
	TweenService:Create(overlay, Theme.Tween.fade, { BackgroundTransparency = 0.35 }):Play()
	C.popIn(folderHolder)

	local fresh = freshRoll[kind] == true
	freshRoll[kind] = nil
	if fresh then
		-- Anticipation : le dossier tremble, puis le tampon frappe.
		folderStamp.frame.Visible = false
		C.setEnabled(keepButton, false)
		C.setEnabled(discardButton, false)
		C.shake(folderHolder, 3, 0.4)
		task.delay(0.5, function()
			folderStamp.frame.Visible = true
			folderStamp.slam()
			task.delay(Theme.Tween.slam.Time, function()
				C.shake(folderHolder, 3, 0.12)
			end)
		end)
		task.delay(0.9, function()
			if openKind == kind then
				C.setEnabled(keepButton, true)
				C.setEnabled(discardButton, true)
			end
		end)
	else
		folderStamp.frame.Visible = true
		C.setEnabled(keepButton, true)
		C.setEnabled(discardButton, true)
	end
end

local function closeFolder()
	if openKind == nil then
		return
	end
	openKind = nil
	TweenService:Create(overlay, Theme.Tween.fade, { BackgroundTransparency = 1 }):Play()
	folderColumn.Visible = false
	task.delay(Theme.Tween.fade.Time, function()
		if openKind == nil then
			overlay.Visible = false
		end
	end)
end

local function render(profile: any)
	if type(profile) ~= "table" then
		return
	end
	profileState = profile
	squad.setProfile(profile)
	C.setEnabled(squadButton, not packOpen)
	local coach = Coach.compute(profile.schoolId, profile.surnameId)

	-- Identité
	local school = entryOf("school", profile.schoolId)
	clubTitle.Text = coach.clubName
	schoolSubtitle.Text = if school then school.name else "Sans école"

	-- Couleurs et écusson de l'école : toute l'interface suit l'école du coach.
	local schoolDef = Schools.get(profile.schoolId) or Schools.get(Schools.STARTER_ID)
	if schoolDef and profile.schoolId ~= lastSchoolId then
		Theme.applySchool(schoolDef.palette.primary, schoolDef.palette.secondary)
		bannerCrest.set(schoolDef.palette, schoolDef.crest)
	end

	firstNameValue.Text = if type(profile.firstName) == "string" then profile.firstName else "—"

	-- Fiche d'inscription tant que le prénom n'est pas choisi.
	local needsName = type(profile.firstName) ~= "string"
	if needsName and not creationOverlay.Visible then
		C.popIn(creationHolder)
	end
	creationOverlay.Visible = needsName
	local surnameDef = Surnames.get(profile.surnameId)
	surnameHint.Text = if surnameDef
		then ("Nom de famille tiré au sort : %s (%s). Tu pourras le retirer depuis ton bureau."):format(
			surnameDef.displayName,
			Rarities.INFO[surnameDef.rarity].displayName
		)
		else ""

	local surname = entryOf("surname", profile.surnameId)
	surnameValue.Text = if surname then surname.name else "—"
	schoolValue.Text = if school then school.name else "—"
	if surname then
		stampWith(surnameStamp, surname.rarity)
	end
	if school then
		stampWith(schoolStamp, school.rarity)
	end
	-- Le tampon frappe quand l'identité change (nouveau choix gardé).
	if lastSurnameId ~= nil and profile.surnameId ~= lastSurnameId then
		surnameStamp.slam()
	end
	if lastSchoolId ~= nil and profile.schoolId ~= lastSchoolId then
		schoolStamp.slam()
	end
	lastSurnameId = profile.surnameId
	lastSchoolId = profile.schoolId

	local s = coach.stats
	statTactics(s.tactics, STAT_BAR_MAX)
	statTraining(s.training, STAT_BAR_MAX)
	statScouting(s.scouting, STAT_BAR_MAX)
	statCharisma(s.charisma, STAT_BAR_MAX)
	perkNote.Text = if surname then ("« %s »"):format(surname.detail) else ""

	-- Réputation
	local lifetime = profile.notorietyLifetime :: number
	local tier = Notoriety.getTier(lifetime)
	local nextTier = nextTierOf(lifetime)
	reputationLabel.Text = ("RÉPUTATION — %s"):format(Theme.TIER_LABEL[tier.id] or tier.displayName)
	if nextTier then
		setReputation((lifetime - tier.min) / (nextTier.min - tier.min))
		reputationDetail.Text = ("%d / %d vers « %s » · gain ×%.2f"):format(
			lifetime,
			nextTier.min,
			nextTier.displayName,
			coach.notorietyMultiplier
		)
	else
		setReputation(1)
		reputationDetail.Text = "Palier maximum atteint"
	end

	-- Recrutement
	local maxRarity = tier.maxRecruitRarity
	local capacity = Monetization.BASE_ROSTER_SIZE
	walletNote.Text = ("Prestige %s · Notoriété %d · Effectif %d/%d"):format(
		thousands(profile.prestige),
		profile.notoriety,
		profile.rosterCount or 0,
		capacity
	)
	recruitOneButton.Text = ("×1 · %s"):format(thousands(Recruitment.COST_SINGLE))
	recruitFiveButton.Text = ("×%d · %s"):format(Recruitment.MULTI_COUNT, thousands(Recruitment.COST_MULTI))
	C.setEnabled(recruitOneButton, not packOpen and profile.prestige >= Recruitment.COST_SINGLE)
	C.setEnabled(recruitFiveButton, not packOpen and profile.prestige >= Recruitment.COST_MULTI)
	if nextTier and nextTier.maxRecruitRarity ~= maxRarity then
		recruitNote.Text = ("Rareté max : %s · %s débloqué au palier « %s »"):format(
			Rarities.INFO[maxRarity].displayName,
			Rarities.INFO[nextTier.maxRecruitRarity].displayName,
			nextTier.displayName
		)
	else
		recruitNote.Text = ("Rareté max : %s"):format(Rarities.INFO[maxRarity].displayName)
	end

	-- Tirages d'identité
	local schoolUnlocked = profile.schoolRerollUnlocked == true
	rollSchoolButton.Text = if schoolUnlocked
		then ("ÉCOLE ×%d"):format(profile.spins.school)
		else "ÉCOLE · VERROU"
	rollSurnameButton.Text = ("NOM ×%d"):format(profile.spins.surname)
	C.setEnabled(rollSchoolButton, schoolUnlocked and profile.spins.school > 0)
	C.setEnabled(rollSurnameButton, profile.spins.surname > 0)
	if schoolUnlocked then
		pityNote.Text = ("Épique garanti dans %d · Légendaire garanti dans %d"):format(
			Schools.PITY.threshold - profile.pity.school,
			Surnames.PITY.threshold - profile.pity.surname
		)
	else
		local unlockTeam = Teams.get(Schools.REROLL_UNLOCK_TEAM)
		pityNote.Text = ("Changer d'école : bats « %s » · Légendaire garanti dans %d"):format(
			if unlockTeam then unlockTeam.displayName else "?",
			Surnames.PITY.threshold - profile.pity.surname
		)
	end

	ratesNote.Text = ("Recrutement — %s\nÉcole — %s\nNom — %s"):format(
		formatRates(Recruitment.effectiveRates(maxRarity)),
		formatRates(Schools.RATES),
		formatRates(Surnames.RATES)
	)

	-- Dossier d'identité en attente (persiste même après une déconnexion)
	local pendingSchool = profile.pending.school
	local pendingSurname = profile.pending.surname
	if pendingSchool then
		openFolder("school", pendingSchool, profile.schoolId)
	elseif pendingSurname then
		openFolder("surname", pendingSurname, profile.surnameId)
	else
		closeFolder()
	end
end

-- ─── Actions ───────────────────────────────────────────────────────────────

local busy = false

-- Renvoie le résultat serveur si l'appel a réussi, sinon nil (message affiché).
local function call(remote: RemoteFunction, ...: any): any
	busy = true
	statusNote.Text = ""
	local ok, result = pcall(remote.InvokeServer, remote, ...)
	busy = false
	if not ok then
		statusNote.Text = "Erreur réseau, réessaie."
		return nil
	elseif type(result) == "table" and not result.ok then
		statusNote.Text = ERRORS[result.error] or "Action impossible."
		return nil
	end
	return result
end

local function roll(kind: Kind)
	if busy or packOpen then
		return
	end
	freshRoll[kind] = true
	if call(RollIdentity, kind) == nil then
		freshRoll[kind] = nil
	end
end

local function recruit(count: number)
	if busy or packOpen then
		return
	end
	local result = call(Recruit, count)
	if result == nil or type(result.results) ~= "table" then
		return
	end
	packOpen = true
	render(profileState)
	local ok, err = pcall(PackOpening.play, playerGui, result.results)
	if not ok then
		warn("[PackOpening]", err)
	end
	packOpen = false
	render(profileState)
end

rollSchoolButton.Activated:Connect(function()
	if rollSchoolButton.Active then
		roll("school")
	end
end)
rollSurnameButton.Activated:Connect(function()
	if rollSurnameButton.Active then
		roll("surname")
	end
end)
recruitOneButton.Activated:Connect(function()
	if recruitOneButton.Active then
		recruit(1)
	end
end)
squadButton.Activated:Connect(function()
	if squadButton.Active and not packOpen then
		squad.open()
	end
end)
recruitFiveButton.Activated:Connect(function()
	if recruitFiveButton.Active then
		recruit(Recruitment.MULTI_COUNT)
	end
end)
keepButton.Activated:Connect(function()
	if openKind and keepButton.Active and not busy then
		call(DecideRoll, openKind, true)
	end
end)
discardButton.Activated:Connect(function()
	if openKind and discardButton.Active and not busy then
		call(DecideRoll, openKind, false)
	end
end)

-- Fiche d'inscription : aperçu en direct, puis envoi au serveur (qui revalide et filtre).
local signing = false

local function refreshNamePreview()
	local raw = nameField.Text
	local length = utf8.len(raw)
	if length and length > CoachName.MAX_LENGTH then
		-- Coupe au nombre de caractères maximum (le changement relance cette fonction).
		nameField.Text = string.sub(raw, 1, (utf8.offset(raw, CoachName.MAX_LENGTH + 1) :: number) - 1)
		return
	end
	local name, reason = CoachName.normalize(raw)
	local surnameDef = if profileState then Surnames.get(profileState.surnameId) else nil
	namePreview.Text = if name
		then ("Coach %s %s"):format(name, if surnameDef then surnameDef.displayName else "")
		else ""
	creationError.Text = if name == nil and raw ~= "" and reason then CoachName.REASON_TEXT[reason] else ""
	C.setEnabled(signButton, name ~= nil and not signing)
end

local function submitName()
	local name = CoachName.normalize(nameField.Text)
	if signing or name == nil then
		return
	end
	signing = true
	C.setEnabled(signButton, false)
	local ok, result = pcall(SetFirstName.InvokeServer, SetFirstName, name)
	signing = false
	refreshNamePreview()
	if not ok then
		creationError.Text = "Erreur réseau, réessaie."
	elseif type(result) == "table" and not result.ok then
		creationError.Text = ERRORS[result.error] or "Action impossible."
	end
	-- En cas de succès, le serveur renvoie le profil et la fiche se ferme au rendu.
end

nameField:GetPropertyChangedSignal("Text"):Connect(refreshNamePreview)
nameField.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		submitName()
	end
end)
signButton.Activated:Connect(function()
	if signButton.Active then
		submitName()
	end
end)

ProfileUpdated.OnClientEvent:Connect(render)
render(GetProfile:InvokeServer())
C.popIn(sheetHolder)
C.popIn(deskHolder)
