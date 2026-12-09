--!strict
-- Hub du coach : vue 3D du bureau + HUD (menu, monnaies) + une fiche ouverte à la fois
-- (Mon coach, Recrutement, Effectif) + tutoriel guidé. Direction artistique : « Le carnet du coach ».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ClubName = require(Shared:WaitForChild("ClubName"))
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Schools = require(Config:WaitForChild("Schools"))
local Crests = require(Config:WaitForChild("Crests"))
local Features = require(Config:WaitForChild("Features"))
local PlayerStats = require(Config:WaitForChild("PlayerStats"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))
local Surnames = require(Config:WaitForChild("Surnames"))
local Notoriety = require(Config:WaitForChild("Notoriety"))
local Teams = require(Config:WaitForChild("Teams"))
local Coach = require(Shared:WaitForChild("Coach"))
local CoachName = require(Shared:WaitForChild("CoachName"))
local Hub = require(Config:WaitForChild("Hub"))

local OfficeView = require(script.Parent:WaitForChild("OfficeView"))
local MatchView = require(script.Parent:WaitForChild("Match"):WaitForChild("MatchView"))
local IntroCinematic = require(script.Parent:WaitForChild("Intro"):WaitForChild("IntroCinematic"))
local AcademyIntro = require(script.Parent:WaitForChild("Intro"):WaitForChild("AcademyIntro"))
local ZoneLighting = require(script.Parent:WaitForChild("ZoneLighting"))
local HubHologram = require(script.Parent:WaitForChild("HubHologram"))
local LobbyHolo = require(script.Parent:WaitForChild("LobbyHolo"))
local LobbyLanterns = require(script.Parent:WaitForChild("LobbyLanterns"))
local StadiumFX = require(script.Parent:WaitForChild("StadiumFX"))
local VenueFX = require(script.Parent:WaitForChild("VenueFX"))
local BusTravel = require(script.Parent:WaitForChild("BusTravel"))
local StationZones = require(script.Parent:WaitForChild("StationZones"))
local TrainingZones = require(script.Parent:WaitForChild("Training"):WaitForChild("TrainingZones"))
local TrainingNPCs = require(script.Parent:WaitForChild("Training"):WaitForChild("TrainingNPCs"))
local FieldNPCs = require(script.Parent:WaitForChild("FieldNPCs"))
local CoachControls = require(script.Parent:WaitForChild("CoachControls"))
local RecruitCinematic = require(script.Parent:WaitForChild("Recruit"):WaitForChild("RecruitCinematic"))
local RecruitParade = require(script.Parent:WaitForChild("Recruit"):WaitForChild("RecruitParade"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))
local AcademyMap = require(Shared:WaitForChild("Academy"):WaitForChild("AcademyMap"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local PackOpening = require(UI:WaitForChild("PackOpening"))
local RecruitMenu = require(UI:WaitForChild("RecruitMenu"))
local SquadScreen = require(UI:WaitForChild("SquadScreen"))
local Hud = require(UI:WaitForChild("Hud"))
local NavigationMap = require(UI:WaitForChild("NavigationMap"))
local Tutorial = require(UI:WaitForChild("Tutorial"))
local MatchScreen = require(UI:WaitForChild("MatchScreen"))
local AdminPanel = require(UI:WaitForChild("AdminPanel"))
local TrainingPanel = require(UI:WaitForChild("TrainingPanel"))
local Onboarding = require(UI:WaitForChild("Onboarding"))
local MatchMenu = require(UI:WaitForChild("MatchMenu"))
local RoutesUI = require(UI:WaitForChild("RoutesUI"))
local NpcDialogue = require(UI:WaitForChild("NpcDialogue"))
local QuestsUI = require(UI:WaitForChild("QuestsUI"))
local QuestTracker = require(UI:WaitForChild("QuestTracker"))
local ShopUI = require(UI:WaitForChild("ShopUI"))
local DailyUI = require(UI:WaitForChild("DailyUI"))
local CodesUI = require(UI:WaitForChild("CodesUI"))
local NpcTalk = require(script.Parent:WaitForChild("NpcTalk"))
local Music = require(script.Parent:WaitForChild("Music"))
local MatchDecisionUI = require(UI:WaitForChild("MatchDecisionUI"))
local LoadingScreen = require(UI:WaitForChild("LoadingScreen"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetProfile = Remotes:WaitForChild("GetProfile") :: RemoteFunction
local RollIdentity = Remotes:WaitForChild("RollIdentity") :: RemoteFunction
local DecideRoll = Remotes:WaitForChild("DecideRoll") :: RemoteFunction
local Recruit = Remotes:WaitForChild("Recruit") :: RemoteFunction
local RecruitRobux = Remotes:WaitForChild("RecruitRobux") :: RemoteFunction
local RecruitGranted = Remotes:WaitForChild("RecruitGranted") :: RemoteEvent
local SetFirstName = Remotes:WaitForChild("SetFirstName") :: RemoteFunction
local StartMatch = Remotes:WaitForChild("StartMatch") :: RemoteFunction
local GetRoutes = Remotes:WaitForChild("GetRoutes") :: RemoteFunction
local GetQuests = Remotes:WaitForChild("GetQuests") :: RemoteFunction
local ClaimQuest = Remotes:WaitForChild("ClaimQuest") :: RemoteFunction
local TrackQuest = Remotes:WaitForChild("TrackQuest") :: RemoteFunction
local TalkToNpc = Remotes:WaitForChild("TalkToNpc") :: RemoteFunction
local QuestUpdate = Remotes:WaitForChild("QuestUpdate") :: RemoteEvent
local ClaimRouteChest = Remotes:WaitForChild("ClaimRouteChest") :: RemoteFunction
local GoTo = Remotes:WaitForChild("GoTo") :: RemoteFunction
local Navigate = Remotes:WaitForChild("Navigate") :: RemoteFunction
local GetRoster = Remotes:WaitForChild("GetRoster") :: RemoteFunction
local IntroSeen = Remotes:WaitForChild("IntroSeen") :: RemoteEvent
local ProfileUpdated = Remotes:WaitForChild("ProfileUpdated") :: RemoteEvent
local TrainingDone = Remotes:WaitForChild("TrainingDone") :: RemoteEvent
local MatchReturn = Remotes:WaitForChild("MatchReturn") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local color = Theme.Color
local font = Theme.Font

type Kind = "school" | "surname"
type PanelId = "coach" | "squad"

local ERRORS = {
	cooldown = "Doucement, coach !",
	pending = "Décide d'abord : on garde ou on jette ?",
	nothing_pending = "Aucun dossier en attente.",
	no_spins = "Plus de tirages disponibles.",
	no_prestige = "Pas assez de Prestige.",
	no_notoriety = "Pas assez de Notoriété pour ce dossier.",
	pack_locked = "Palier de Notoriété insuffisant pour ce dossier.",
	pack_closed = "Ce dossier n'est plus disponible.",
	not_at_station = "Approche-toi de la station pour agir.",
	route_locked = "Ce match de route n'est pas encore ouvert.",
	product_unavailable = "Achat indisponible pour l'instant.",
	paid_random_restricted = "Les tirages payants sont indisponibles dans ta région.",
	roster_full = "Effectif complet.",
	not_loaded = "Chargement du dossier…",
	invalid = "Requête invalide.",
	locked = "Changement d'école pas encore débloqué.",
	name_locked = "Ton prénom est déjà inscrit.",
	name_filtered = "Ce prénom n'est pas accepté. Essaie-en un autre.",
	filter_unavailable = "Vérification du prénom impossible, réessaie.",
	lineup_incomplete = "Composition incomplète : recrute des joueurs !",
	in_match = "Un match est déjà en cours.",
	story_locked = "Histoire : bats d'abord les équipes précédentes.",
	route_required = "Finale régionale : termine d'abord la 1re branche de la Route des Tilleuls.",
	nav_locked = "Ce lieu n'est pas encore débloqué.",
	team_level_low = "Ton équipe n'a pas encore le niveau requis.",
	no_field = "Le terrain n'est pas disponible pour l'instant.",
	no_stadium = "Le Stade National n'est pas disponible pour l'instant.",
	no_academy = "L'Académie d'élite n'est pas disponible pour l'instant.",
	level_low = "Niveau d'équipe insuffisant pour ce lieu.",
	no_destination = "Ce lieu n'est pas encore accessible.",
	too_short = CoachName.REASON_TEXT.too_short,
	too_long = CoachName.REASON_TEXT.too_long,
	invalid_chars = CoachName.REASON_TEXT.invalid_chars,
}

local STAT_BAR_MAX = 30
local MIN_FIT_SCALE = 0.6
local PANEL_WIDTH = 420

-- Écran de chargement tout de suite : il couvre l'interface pendant la mise en place.
local loading = LoadingScreen.mount(playerGui)

OfficeView.start()
HubHologram.start()
LobbyHolo.start()
LobbyLanterns.start()
StadiumFX.start()
VenueFX.start() -- effets d'ambiance des stades de match (pluie, brume, éolienne, phare…)
MatchView.start() -- match en 3D (MATCH-001), seule vue de match
-- Studio uniquement : console de debug du match (F8) et labo de match scripté (MatchLabControl).
do
	local MatchDebug = require(script.Parent:WaitForChild("Match"):WaitForChild("MatchDebug"))
	local MatchLab = require(script.Parent:WaitForChild("Match"):WaitForChild("MatchLab"))
	MatchDebug.start(MatchView)
	MatchLab.start(MatchView, MatchDebug)
end
-- Mini-carte + journal du match pour le spectateur (en ligne aussi).
require(script.Parent:WaitForChild("Match"):WaitForChild("MatchRadar")).start(MatchView)
require(script.Parent:WaitForChild("Match"):WaitForChild("MatchPlates")).start(MatchView) -- § 9.6 plaques porteur / défenseur

-- ─── Calques ───────────────────────────────────────────────────────────────

local hud = Hud.mount(playerGui)

local gui = Instance.new("ScreenGui")
gui.Name = "Panels"
gui.DisplayOrder = 5
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

-- Réduit `target` pour qu'il tienne à l'écran, sans l'agrandir ni descendre sous MIN_FIT_SCALE.
local function fitTo(target: GuiObject, scale: UIScale)
	local area = gui.AbsoluteSize
	local current = math.max(scale.Scale, 0.01)
	local naturalX = target.AbsoluteSize.X / current
	local naturalY = target.AbsoluteSize.Y / current
	if naturalX <= 0 or naturalY <= 0 or area.X <= 0 then
		return
	end
	local wanted =
		math.clamp(math.min(1, area.X * 0.94 / naturalX, area.Y * 0.92 / naturalY), MIN_FIT_SCALE, 1)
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

-- ─── Fiches (une seule ouverte à la fois) ──────────────────────────────────

-- Fond assombri derrière la fiche ; le toucher ferme la fiche (code courant des jeux mobiles).
local dim = Instance.new("TextButton")
dim.Name = "Dim"
dim.Text = ""
dim.AutoButtonColor = false
dim.Size = UDim2.fromScale(1, 1)
dim.BackgroundColor3 = color.board
dim.BackgroundTransparency = 0.45
dim.BorderSizePixel = 0
dim.Visible = false
dim.Parent = gui

type Panel = { column: Frame, holder: Frame, card: ScrollingFrame }

local function makePanel(): Panel
	local column = Instance.new("Frame")
	column.AnchorPoint = Vector2.new(0.5, 0.5)
	column.Position = UDim2.fromScale(0.5, 0.5)
	column.Size = UDim2.fromOffset(PANEL_WIDTH, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.BackgroundTransparency = 1
	column.Visible = false
	column.ZIndex = 2
	column.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = column
	registerFit(column, scale)

	local holder, card = C.paperCard(column)
	C.clip(holder)
	-- Contenu défilant : la fiche Coach est plus haute que l'écran sur mobile / 720p.
	card.AutomaticSize = Enum.AutomaticSize.None
	card.Size = UDim2.fromOffset(PANEL_WIDTH, 470)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Content"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.new(1, 0, 1, 0)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = color.goldDeep
	scroll.Parent = card
	C.padding(scroll, 18, 22)
	C.list(scroll, 8)
	return { column = column, holder = holder, card = scroll }
end

-- Bouton « X » de fermeture, en haut à droite de la fiche.
local function closeButton(panel: Panel): TextButton
	local x = Instance.new("TextButton")
	x.AutoButtonColor = false
	x.BorderSizePixel = 0
	x.BackgroundColor3 = color.stampRed
	x.AnchorPoint = Vector2.new(0.5, 0.5)
	x.Position = UDim2.new(1, -4, 0, 4)
	x.Size = UDim2.fromOffset(40, 40)
	x.FontFace = font.display
	x.TextSize = 24
	x.TextColor3 = color.white
	x.Text = "X"
	x.ZIndex = 8
	x.Parent = panel.holder
	C.stroke(x)
	return x
end

-- Bloc « Voir les taux » (obligation Roblox : consultables avant tout tirage).
local function ratesBlock(parent: Instance): TextLabel
	local toggle = Instance.new("TextButton")
	toggle.BackgroundTransparency = 1
	toggle.Size = UDim2.new(1, 0, 0, 22)
	toggle.FontFace = font.typewriter
	toggle.TextSize = 13
	Theme.bindSchool(toggle, "TextColor3", "primary")
	toggle.TextXAlignment = Enum.TextXAlignment.Left
	toggle.Text = "› Voir les taux"
	toggle.LayoutOrder = nextOrder()
	toggle.Parent = parent
	local rates = note(parent, font.typewriter, 12, color.pencil)
	rates.Visible = false
	toggle.Activated:Connect(function()
		rates.Visible = not rates.Visible
		toggle.Text = if rates.Visible then "‹ Masquer les taux" else "› Voir les taux"
		refit()
	end)
	return rates
end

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

-- ─── Fiche « Mon coach » ───────────────────────────────────────────────────

local coachPanel = makePanel()
local coachClose = closeButton(coachPanel)
local sheet = coachPanel.card

local clubTitle, schoolSubtitle, banner = C.banner(sheet, nextOrder())
if not Features.SCHOOLS_VISIBLE then
	schoolSubtitle.Visible = false -- décision créateur : nom d'école masqué pour le moment
end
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
if not Features.SCHOOLS_VISIBLE then
	schoolValue.Parent.Visible = false -- ligne « ÉCOLE » masquée, données conservées
end

C.rule(sheet, nextOrder(), color.ink, 2)
C.text({ text = "APTITUDES", font = font.display, size = 16, order = nextOrder(), parent = sheet })
-- Bonus du nom de coach (PROGRESSION.md § 5) : rendement d'entraînement et gain de notoriété, en %.
local statTrainingYield = C.statRow(sheet, "ENTRAÎNEMENT (+%)", nextOrder())
local statNotoriety = C.statRow(sheet, "NOTORIÉTÉ (+%)", nextOrder())
local perkNote = note(sheet, font.hand, 18, color.ink)
Theme.bindSchool(perkNote, "TextColor3", "primary")

C.rule(sheet, nextOrder(), color.ink, 2)
local reputationLabel = note(sheet, font.display, 16, color.ink)
local setReputation = C.meter(sheet, nextOrder(), color.lightning)
local reputationDetail = note(sheet, font.typewriter, 13, color.pencil)

-- ─── Tirages d'identité (dans la fiche du coach) ───────────────────────────
-- Le recrutement des joueurs se fait au menu Invocation du terrain (RecruitMenu, packs Gala).

C.rule(sheet, nextOrder(), color.ink, 2)
C.text({ text = "TIRAGES D'IDENTITÉ", font = font.display, size = 16, order = nextOrder(), parent = sheet })
local identityRow = halfRow(sheet)
local rollSurnameButton = halfButton(identityRow, "", Theme.School.primary, 1)
local rollSchoolButton = halfButton(identityRow, "", Theme.School.primary, 2)
Theme.bindSchool(rollSchoolButton, "@Fill", "primary")
Theme.bindSchool(rollSurnameButton, "@Fill", "primary")
if not Features.SCHOOLS_VISIBLE then
	-- Tirage d'école masqué : le tirage de nom occupe toute la rangée.
	local schoolSlot = rollSchoolButton.Parent :: GuiObject
	local surnameSlot = rollSurnameButton.Parent :: GuiObject
	schoolSlot.Visible = false
	surnameSlot.Size = UDim2.new(1, 0, 1, 0)
end
local pityNote = note(sheet, font.hand, 17, color.pencil)
local identityRates = ratesBlock(sheet)

-- ─── Accessibilité : réduire les animations (préférence côté client) ───────
C.rule(sheet, nextOrder(), color.ink, 2)
local motionRow = Instance.new("Frame")
motionRow.BackgroundTransparency = 1
motionRow.Size = UDim2.new(1, 0, 0, 50 + Theme.BUTTON_DEPTH)
motionRow.LayoutOrder = nextOrder()
motionRow.Parent = sheet
local motionSlot = Instance.new("Frame")
motionSlot.BackgroundTransparency = 1
motionSlot.Size = UDim2.new(0.72, 0, 1, 0)
motionSlot.Parent = motionRow
local motionButton = C.button(motionSlot, "", color.pencil, 1)
local function refreshMotionButton()
	if Theme.reducedMotion then
		motionButton.Text = "ANIMATIONS : RÉDUITES"
	else
		motionButton.Text = "RÉDUIRE LES ANIMATIONS"
	end
end
refreshMotionButton()
motionButton.Activated:Connect(function()
	if not motionButton.Active then
		return
	end
	Theme.setReducedMotion(not Theme.reducedMotion)
	player:SetAttribute("ReducedMotion", Theme.reducedMotion)
	refreshMotionButton()
end)
Theme.onReducedMotion(refreshMotionButton)
local storedMotion = player:GetAttribute("ReducedMotion")
if type(storedMotion) == "boolean" then
	Theme.setReducedMotion(storedMotion)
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
registerFit(folderColumn, folderFit)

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
creationOverlay.BackgroundTransparency = 0.35
creationOverlay.BorderSizePixel = 0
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
registerFit(creationColumn, creationFit)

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
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
local squad = SquadScreen.mount(playerGui)
local matchScreen = MatchScreen.mount(playerGui)
AdminPanel.mount(playerGui) -- ADMIN-001 : panneau F2, créé côté client (ouvert seulement si IsAdmin)
local onboarding = Onboarding.mount(playerGui) -- ONBOARD-001 : création du club en 4 étapes
local matchMenu = MatchMenu.mount(playerGui)
-- Routes de match 11v11 : arbre des matchs ouvert en parlant au PNJ des routes (Collège et Lobby), états et coffres côté serveur.
local routesUI = RoutesUI.mount(playerGui, function(npcId: string?)
	return GetRoutes:InvokeServer(npcId)
end, function(routeId: string, chestId: string)
	return ClaimRouteChest:InvokeServer(routeId, chestId)
end)
-- Dialogues des PNJ et tableau des quêtes (étape 2 des quêtes) ; le suivi de quête est monté plus bas (il dépend du tutoriel).
local npcDialogue = NpcDialogue.mount(playerGui)
-- GetQuests est limité à 1 appel / 0,25 s côté serveur (RateLimit) : le suivi et le tableau le sollicitent en même
-- temps à chaque QuestUpdate. Un refus « cooldown » est donc réessayé après un court délai décalé.
local function fetchQuests(): any
	local result: any = nil
	for attempt = 1, 4 do
		result = GetQuests:InvokeServer()
		if type(result) ~= "table" or result.error ~= "cooldown" then
			break
		end
		task.wait(0.28 + 0.1 * attempt * math.random())
	end
	return result
end
local questsUI = QuestsUI.mount(playerGui, {
	getQuests = fetchQuests,
	claim = function(id: string)
		return ClaimQuest:InvokeServer(id)
	end,
	track = function(id: string)
		return TrackQuest:InvokeServer(id)
	end,
})
local questTracker: QuestTracker.Handle? = nil
-- Boutique Robux, récompense quotidienne et codes (SHOP-001 / LIVE-001, UI-022 lot D) : intentions seulement, le serveur accorde.
local PromptPurchase = Remotes:WaitForChild("PromptPurchase") :: RemoteFunction
local MarkStarterSeen = Remotes:WaitForChild("MarkStarterSeen") :: RemoteEvent
local ClaimDaily = Remotes:WaitForChild("ClaimDaily") :: RemoteFunction
local RedeemCode = Remotes:WaitForChild("RedeemCode") :: RemoteFunction
local ClaimGroupBonus = Remotes:WaitForChild("ClaimGroupBonus") :: RemoteFunction
local shopUI: ShopUI.Handle
local dailyUI = DailyUI.mount(playerGui, {
	claim = function()
		return ClaimDaily:InvokeServer()
	end,
	notify = function(message: string, isError: boolean?)
		hud.toast(message, isError)
	end,
})
local codesUI = CodesUI.mount(playerGui, {
	redeem = function(code: string)
		return RedeemCode:InvokeServer(code)
	end,
	claimGroup = function()
		return ClaimGroupBonus:InvokeServer()
	end,
	notify = function(message: string, isError: boolean?)
		hud.toast(message, isError)
	end,
})
shopUI = ShopUI.mount(playerGui, {
	prompt = function(kind: string, key: string)
		return PromptPurchase:InvokeServer(kind, key)
	end,
	markStarterSeen = function()
		MarkStarterSeen:FireServer()
	end,
	openCodes = function()
		shopUI.close()
		codesUI.open()
	end,
	openDaily = function()
		shopUI.close()
		dailyUI.open()
	end,
	notify = function(message: string, isError: boolean?)
		hud.toast(message, isError)
	end,
})
local recruitMenu = RecruitMenu.mount(playerGui)
Music.start() -- AUDIO-001 : musique par lieu, coupée au chargement, baissée sous les cinématiques
MatchDecisionUI.start(playerGui) -- UI-018/MATCH-005 : décision du coach (remplace l'IA automatique)
TrainingNPCs.start() -- TRAIN-001 : joueurs animés des ateliers (créés quand la carte des Tilleuls est là)
local trainingPanel = TrainingPanel.mount(playerGui, {
	getRoster = function()
		return GetRoster:InvokeServer()
	end,
	notify = function(message, isError)
		hud.toast(message, isError)
	end,
	onRoster = function(list)
		TrainingNPCs.setRoster(list)
	end,
})
TrainingDone.OnClientEvent:Connect(function(report)
	if type(report) ~= "table" then
		return
	end
	TrainingNPCs.celebrate(tostring(report.drillId))
	local xp = tonumber(report.xp) or 0
	local statGain = tonumber(report.statGain) or 0
	local statText = ""
	if statGain > 0 and type(report.stat) == "string" then
		statText = (" · +%d %s"):format(statGain, PlayerStats.DISPLAY_NAME[report.stat] or report.stat)
	end
	hud.toast(
		("Entraînement terminé : %s +%d XP%s"):format(tostring(report.name or "Joueur"), xp, statText)
	)
end)

-- ─── Gestion des fiches ────────────────────────────────────────────────────

local panels: { coach: Panel } = { coach = coachPanel }
local openPanelId: PanelId? = nil
local tutorial: Tutorial.Controller

local function closePanels()
	trainingPanel.close()
	for _, panel in panels do
		panel.column.Visible = false
	end
	dim.Visible = false
	local wasSquad = openPanelId == "squad"
	openPanelId = nil
	if wasSquad then
		squad.close()
	end
	tutorial.setDialogHidden(false)
end

local function showPanel(id: PanelId)
	closePanels()
	openPanelId = id
	tutorial.setDialogHidden(true)
	if id == "squad" then
		squad.open()
		return
	end
	local panel = coachPanel
	dim.Visible = true
	panel.column.Visible = true
	C.popIn(panel.holder)
	refit()
end

squad.onClosed(function()
	if openPanelId == "squad" then
		openPanelId = nil
		tutorial.setDialogHidden(false)
	end
end)
dim.Activated:Connect(closePanels)
coachClose.Activated:Connect(closePanels)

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

local navigationMap: any = nil
local lastSchoolId: string? = nil
local lastSurnameId: string? = nil
local openKind: Kind? = nil
local freshRoll: { [Kind]: boolean } = {}
local packOpen = false
local profileState: any = nil
local tutorialLock: { active: boolean, target: string? } = { active = false, target = nil }

-- État du HUD : bloqué pendant l'inscription et les animations, verrouillé par le tutoriel.
local function refreshHud()
	if profileState and type(profileState.matchCamera) == "string" then
		player:SetAttribute("MatchCamera", profileState.matchCamera)
	end
	local blocked = creationOverlay.Visible
		or onboarding.isOpen()
		or packOpen
		or recruitMenu.isOpen()
		or matchMenu.isOpen()
		or matchScreen.isOpen()
		or trainingPanel.isOpen()
		or shopUI.isOpen()
		or dailyUI.isOpen()
		or codesUI.isOpen()
		or (tutorialLock.active and tutorialLock.target == nil)
	hud.setEnabled(not blocked)
	-- Pendant un match (2D ou 3D) et une ouverture de pack, le HUD du hub (plaque, monnaies, menu, fond) disparaît.
	local in3D = player:GetAttribute("Match3DActive") == true
	hud.gui.Enabled = not (
		matchScreen.isOpen()
		or in3D
		or packOpen
		or shopUI.isOpen()
		or dailyUI.isOpen()
		or codesUI.isOpen()
		or squad.isOpen()
	)
	hud.setLocked(if tutorialLock.active then tutorialLock.target else nil)
	-- Le suivi de quête (carte, flèche, chemin) se cache pendant les dialogues, les menus et les matchs.
	local tracker = questTracker
	if tracker then
		tracker.setHidden(
			blocked
				or in3D
				or packOpen
				or hud.gui.Enabled == false
				or npcDialogue.isOpen()
				or questsUI.isOpen()
				or routesUI.isOpen()
				or openPanelId ~= nil
		)
	end
end
npcDialogue.onClosed(function()
	task.defer(refreshHud)
end)
questsUI.onClosed(refreshHud)
shopUI.onClosed(refreshHud)
dailyUI.onClosed(refreshHud)
codesUI.onClosed(refreshHud)
for _, name in { "ShopUI", "DailyUI", "CodesUI", "Squad" } do
	local shopGui = playerGui:WaitForChild(name) :: ScreenGui
	shopGui:GetPropertyChangedSignal("Enabled"):Connect(refreshHud)
end
routesUI.onClosed(refreshHud)

-- Fermer le menu de recrutement rend le HUD.
recruitMenu.onClosed(refreshHud)
-- Fermer le menu de match (station Match) rend le HUD.
matchMenu.onClosed(refreshHud)
-- Fermer le panneau d'atelier rend le HUD.
trainingPanel.onClosed(refreshHud)
player:GetAttributeChangedSignal("Match3DActive"):Connect(refreshHud)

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
	shopUI.setProfile(profile)
	dailyUI.setProfile(profile)
	codesUI.setProfile(profile)
	hud.setBadge("daily", dailyUI.claimable())
	squad.setProfile(profile)
	TrainingNPCs.setProfile(profile)
	trainingPanel.setProfile(profile)
	local coach = Coach.compute(profile.schoolId, profile.surnameId)

	-- École : couleurs de l'interface et écusson
	local school = entryOf("school", profile.schoolId)
	local schoolDef = Schools.get(profile.schoolId) or Schools.get(Schools.STARTER_ID)
	if schoolDef and profile.schoolId ~= lastSchoolId then
		Theme.applySchool(schoolDef.palette.primary, schoolDef.palette.secondary)
		bannerCrest.set(schoolDef.palette, schoolDef.crest)
	end
	-- ONBOARD-001 : le nom choisi par le coach prime sur celui de l'école de départ.
	local clubDisplay = if type(profile.clubName) == "string" and profile.clubName ~= ""
		then ClubName.upper(profile.clubName)
		else coach.clubName
	clubTitle.Text = clubDisplay
	schoolSubtitle.Text = if school then school.name else "Sans école"

	-- Identité
	local hasName = type(profile.firstName) == "string"
	local surname = entryOf("surname", profile.surnameId)
	firstNameValue.Text = if hasName then profile.firstName else "—"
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

	-- ONBOARD-001 : création du club en 4 étapes tant que l'identité n'est pas complète.
	local needsIdentity = not hasName
		or profile.clubName == nil
		or profile.crestId == nil
		-- Attributs de test : Studio seulement (sinon un attribut oublié dans la place bloquerait tous les joueurs).
		or (
			game:GetService("RunService"):IsStudio()
			and (
				player:GetAttribute("DevOnboarding") == true
				or workspace:GetAttribute("DevOnboarding") == true
			)
		)
	if needsIdentity then
		if not onboarding.isOpen() then
			onboarding.open(profile)
		end
	elseif onboarding.isOpen() then
		onboarding.close()
	end
	creationOverlay.Visible = false
	surnameHint.Text = if surname
		then ("Nom de famille tiré au sort : %s (%s). Tu pourras le retirer depuis ta fiche de coach."):format(
			surname.name,
			Rarities.INFO[surname.rarity].displayName
		)
		else ""

	-- Deux bonus seulement (le maximum, Mythique, vaut +30 % sur chaque barre).
	statTrainingYield(math.floor(coach.trainingYield * 100 + 0.5), STAT_BAR_MAX)
	statNotoriety(math.floor((coach.notorietyMultiplier - 1) * 100 + 0.5), STAT_BAR_MAX)
	perkNote.Text = if surname then ("« %s »"):format(surname.detail) else ""

	-- Réputation
	local lifetime = profile.notorietyLifetime :: number
	local tier = Notoriety.getTier(lifetime)
	local nextTier = nextTierOf(lifetime)
	local tierLabel = Theme.TIER_LABEL[tier.id] or tier.displayName
	reputationLabel.Text = ("RÉPUTATION — %s"):format(tierLabel)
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

	-- HUD
	local surnameText = if surname then surname.name else ""
	local clubCrest = if profile.crestId then Crests.get(profile.crestId) else nil
	local crestImageId = if clubCrest and clubCrest.image ~= "" then clubCrest.image else nil
	player:SetAttribute("ClubCrestImage", crestImageId) -- local : blason dans les plaques de match (MatchPlates)
	hud.setClub(
		clubDisplay,
		if hasName then ("Coach %s %s"):format(profile.firstName, surnameText) else "Nouveau coach",
		if schoolDef then schoolDef.palette else nil,
		if schoolDef then schoolDef.crest else nil,
		crestImageId
	)
	hud.setWallet(thousands(profile.prestige), thousands(profile.notoriety))

	-- Recrutement : le menu Invocation (packs Gala) est mis à jour avec le profil.
	recruitMenu.setProfile(profile)
	BusTravel.setProfile(profile) -- palier de Notoriété pour les destinations du bus

	-- Tirages d'identité (école masquée pour le moment : seule la lignée est proposée)
	local schoolUnlocked = Features.SCHOOLS_VISIBLE and profile.schoolRerollUnlocked == true
	rollSurnameButton.Text = ("NOM ×%d"):format(profile.spins.surname)
	rollSchoolButton.Text = if schoolUnlocked
		then ("ÉCOLE ×%d"):format(profile.spins.school)
		else "ÉCOLE · VERROU"
	C.setEnabled(rollSurnameButton, profile.spins.surname > 0)
	C.setEnabled(rollSchoolButton, schoolUnlocked and profile.spins.school > 0)
	if not Features.SCHOOLS_VISIBLE then
		pityNote.Text = ("Légendaire garanti dans %d"):format(Surnames.PITY.threshold - profile.pity.surname)
	elseif schoolUnlocked then
		pityNote.Text = ("Légendaire garanti dans %d · Épique (école) dans %d"):format(
			Surnames.PITY.threshold - profile.pity.surname,
			Schools.PITY.threshold - profile.pity.school
		)
	else
		local unlockTeam = Teams.get(Schools.REROLL_UNLOCK_TEAM)
		pityNote.Text = ("Légendaire garanti dans %d · Changer d'école : bats « %s »"):format(
			Surnames.PITY.threshold - profile.pity.surname,
			if unlockTeam then unlockTeam.displayName else "?"
		)
	end
	identityRates.Text = if Features.SCHOOLS_VISIBLE
		then ("Nom — %s\nÉcole — %s"):format(formatRates(Surnames.RATES), formatRates(Schools.RATES))
		else ("Nom — %s"):format(formatRates(Surnames.RATES))

	-- Dossier d'identité en attente (persiste même après une déconnexion ; école masquée = ignorée).
	local pendingSchool = if Features.SCHOOLS_VISIBLE then profile.pending.school else nil
	local pendingSurname = profile.pending.surname
	if pendingSchool then
		openFolder("school", pendingSchool, profile.schoolId)
	elseif pendingSurname then
		openFolder("surname", pendingSurname, profile.surnameId)
	else
		closeFolder()
	end

	tutorial.setProfile(profile)
	refreshHud()
	refit()
end

-- ─── Tutoriel ──────────────────────────────────────────────────────────────

-- Repères des stations pour la flèche du tutoriel : inventaire construit depuis les dossiers connus
-- (Workspace.Hub, bus du lobby, TeamBus des cartes), refait quand le lieu change.
-- Aucun parcours complet de Workspace (coût évité sur les grandes cartes).
local stationRegistry: { BasePart } = {}
local function collectStationRegistry()
	local seen: { [BasePart]: boolean } = {}
	local list = {}
	local function add(part: Instance?)
		if
			part
			and part:IsA("BasePart")
			and type(part:GetAttribute("StationId")) == "string"
			and not seen[part]
		then
			seen[part] = true
			table.insert(list, part)
		end
	end
	local hub = workspace:FindFirstChild("Hub")
	if hub then
		for _, child in hub:GetChildren() do
			add(child)
		end
	end
	local busPoint = Hub.part(Hub.BUS_POINT)
	if busPoint then
		add(busPoint)
	end
	local maps = workspace:FindFirstChild("Maps")
	if maps then
		for _, map in maps:GetChildren() do
			local bus = map:FindFirstChild("TeamBus")
			if bus then
				add(bus:FindFirstChild(Hub.BUS_POINT))
			end
		end
	end
	stationRegistry = list
end
collectStationRegistry()
task.spawn(function()
	-- Le dossier Hub est créé par le serveur : nouvel inventaire dès qu'il arrive.
	workspace:WaitForChild("Hub", 20)
	collectStationRegistry()
end)
player:GetAttributeChangedSignal("Location"):Connect(function()
	task.wait(1) -- laisser le streamer charger les ancres du nouveau lieu
	collectStationRegistry()
end)
workspace.ChildAdded:Connect(function(instance)
	if instance.Name == "Hub" then
		task.wait(0.5)
		collectStationRegistry()
	end
end)

local function resolveStationPart(stationId: string): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, part in stationRegistry do
		if part.Parent and part:GetAttribute("StationId") == stationId then
			local distance = if root then (part.Position - root.Position).Magnitude else 0
			if distance < bestDistance then
				bestDistance = distance
				best = part
			end
		end
	end
	return best
end

tutorial = Tutorial.mount(playerGui, {
	resolveTarget = function(target)
		-- Menu Invocation ouvert pendant l'étape « recruter » : la flèche montre le bouton ×5.
		if target == "station:invocation" and recruitMenu.isOpen() then
			return if recruitMenu.fiveButton.Active then recruitMenu.fiveButton else recruitMenu.oneButton
		end
		if openPanelId ~= nil or recruitMenu.isOpen() then
			return nil -- la fiche demandée est déjà ouverte
		end
		return (hud.buttons :: any)[target]
	end,
	resolveStation = resolveStationPart,
	resolveNpc = function(npcId)
		return FieldNPCs.partOf(npcId)
	end,
	lockHud = function(target, active)
		tutorialLock.active = active
		tutorialLock.target = target
		refreshHud()
	end,
	onFinished = function()
		if questTracker then
			questTracker.fx.grandMoment("fin_tuto")
		end
	end,
})

-- ─── Actions ───────────────────────────────────────────────────────────────

local busy = false

-- Renvoie le résultat serveur si l'appel a réussi, sinon nil (message affiché).
local function call(remote: RemoteFunction, ...: any): any
	busy = true
	local ok, result = pcall(remote.InvokeServer, remote, ...)
	busy = false
	if not ok then
		hud.toast("Erreur réseau, réessaie.", true)
		return nil
	elseif type(result) == "table" and not result.ok then
		hud.toast(ERRORS[result.error] or "Action impossible.", true)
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

-- Affiche la révélation d'un tirage (résultats renvoyés par le serveur), puis rafraîchit l'interface.
-- Une révélation déjà en cours met la suivante en file (achat Robux qui aboutit pendant l'animation).
local revealing = false
local pendingGrant: { any }? = nil
local playReveal: (results: { any }, packId: string?) -> ()
local recruit: (packId: string, count: number) -> ()

playReveal = function(results: { any }, packId: string?)
	if revealing then
		pendingGrant = results
		return
	end
	revealing = true
	packOpen = true
	refreshHud()
	refreshHud()
	tutorial.setSuspended(true)
	recruitMenu.setBusy(true)
	render(profileState)
	-- « RECRUTER ×5 » du récapitulatif : grisé si le solde ne suffit pas (le serveur revérifie de toute façon).
	local againPack = if packId then RecruitPacks.BY_ID[packId] else nil
	local balance = if profileState and type(profileState.notoriety) == "number"
		then profileState.notoriety
		else 0
	local againCount = if #results > 1 then RecruitPacks.MULTI_COUNT else 1
	local againCost = if againPack
		then (if againCount > 1 then againPack.cost.multi else againPack.cost.single)
		else math.huge
	local canAgain = againPack ~= nil and not againPack.soon and balance >= againCost
	local ok, again = pcall(
		PackOpening.play,
		playerGui,
		results,
		RecruitCinematic.play,
		RecruitParade.play,
		{ packId = packId, canAgain = canAgain, profile = profileState }
	)
	if not ok then
		warn("[PackOpening]", again)
	end
	packOpen = false
	refreshHud()
	refreshHud()
	recruitMenu.setBusy(false)
	tutorial.setSuspended(false)
	if tutorial.isActive() then
		closePanels()
	end
	tutorial.notify("recruited")
	render(profileState)
	revealing = false
	local nextResults = pendingGrant
	pendingGrant = nil
	if nextResults then
		task.spawn(playReveal, nextResults)
	elseif ok and again == true and packId then
		task.spawn(recruit, packId, if #results > 1 then RecruitPacks.MULTI_COUNT else 1)
	end
end

-- Tirage d'un pack (payé en Notoriété) : le serveur valide coût, palier et présence au pôle.
recruit = function(packId: string, count: number)
	if busy or packOpen then
		return
	end
	local result = call(Recruit, packId, count)
	if result == nil or type(result.results) ~= "table" then
		return
	end
	recruitMenu.close()
	playReveal(result.results, packId)
end

-- Déplacements du personnage (déclarés avant startMatch : le serveur renvoie la destination du stade).
local moveCharacter: (CFrame) -> ()
local followCharacter: () -> ()

-- Lance un match (l'écran s'ouvre à l'événement « start » envoyé par le serveur).
-- Les erreurs d'histoire sont expliquées précisément (niveau requis, composition à 11, verrou de l'arc).
local function startMatch(mode: "official" | "training" | "story" | "field" | "route", teamId: string?)
	closePanels()
	routesUI.close()
	if busy or matchScreen.isOpen() then
		return
	end
	busy = true
	local ok, result = pcall(StartMatch.InvokeServer, StartMatch, mode, teamId)
	busy = false
	if not ok then
		hud.toast("Erreur réseau, réessaie.", true)
		return
	end
	if type(result) == "table" and not result.ok then
		local message = ERRORS[result.error] or "Action impossible."
		if
			result.error == "team_level_low"
			and type(result.required) == "number"
			and type(result.current) == "number"
		then
			message = ("Niveau d'équipe trop bas : %d requis, ton équipe est au niveau %d."):format(
				result.required,
				result.current
			)
		elseif result.error == "lineup_incomplete" and mode == "story" then
			message = "Composition incomplète : il faut 11 titulaires en formation à 11 (onglet Effectif)."
		end
		hud.toast(message, true)
		return
	end
	-- Match 3D : le serveur a changé le lieu et renvoie la destination du stade ; on y place le personnage
	-- (le streaming et la caméra suivent alors le stade pour tous les matchs d'histoire).
	if typeof(result.destination) == "CFrame" then
		moveCharacter(result.destination)
	end
	tutorial.setSuspended(true)
	-- L'écran de match s'ouvre à l'événement « start » : on masque le HUD du hub (bouton, cellules) pendant le match.
	task.delay(0.4, refreshHud)
	task.delay(1.2, refreshHud)
end

-- Place son propre personnage (le client en a la maîtrise physique) : quitte le fauteuil puis se déplace.
moveCharacter = function(destination: CFrame)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not humanoid then
		return
	end
	humanoid.Sit = false
	local started = os.clock()
	while humanoid.SeatPart ~= nil and os.clock() - started < 1.5 do
		task.wait()
	end
	character:PivotTo(destination)
end

-- Caméra normale qui suit le personnage (après une intro).
followCharacter = function()
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = 70
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

-- Déplacements bureau ↔ terrain ↔ Académie : le serveur valide et change l'attribut « Location »,
-- le client déplace son personnage ; le retour au bureau le rassoit (côté serveur).
-- Chaque entrée dans l'Académie joue son intro, puis le joueur apparaît sur le repère PlayerSpawn.
-- Le décor autour de la destination est-il déjà chargé côté client ? (streaming de la carte / du bureau)
-- On ne montre l'écran de chargement que si ce n'est pas le cas.
local function destinationReady(location: string, position: Vector3): boolean
	if location == "Office" then
		local name = player:GetAttribute("OfficeName")
		local offices = workspace:FindFirstChild("Offices")
		local office = if type(name) == "string" and offices then offices:FindFirstChild(name) else nil
		return office ~= nil and office:FindFirstChild("CoachSeat") ~= nil
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local character = player.Character
	if character then
		params.FilterDescendantsInstances = { character }
	end
	local parts = workspace:GetPartBoundsInRadius(position, 60, params)
	return #parts >= 12
end

local travelling = false

local function applyDestination(location: string, result: any, withAcademyIntro: boolean)
	if not (result and typeof(result.destination) == "CFrame") then
		return
	end
	local destination = result.destination :: CFrame
	if location == "Academy" and withAcademyIntro then
		-- L'intro de l'Académie couvre elle-même le voyage.
		AcademyIntro.play(playerGui)
		moveCharacter(destination)
		followCharacter()
		return
	end
	-- Chargement uniquement si les ressources de la destination ne sont pas déjà là.
	local ready = destinationReady(location, destination.Position)
	if not ready then
		loading.show()
	end
	moveCharacter(destination)
	if location ~= "Office" then
		-- La caméra du bureau reste Scriptable quand on sort : on rend la caméra qui suit le personnage.
		followCharacter()
	end
	if not ready then
		-- Attendre le streaming autour de la destination (6 s max), puis rendre la main.
		local deadline = os.clock() + 6
		while os.clock() < deadline and not destinationReady(location, destination.Position) do
			task.wait(0.1)
		end
		task.wait(0.1)
		loading.hide()
	end
end

local function goTo(location: "Field" | "College" | "Office" | "Academy" | "Stadium")
	if busy or travelling or matchScreen.isOpen() or BusTravel.isMenuOpen() then
		return
	end
	closePanels()
	travelling = true
	local result = call(GoTo, location)
	applyDestination(location, result, true)
	travelling = false
end

-- Carte de navigation : le serveur valide le niveau ; même voyage, sans cinématique d'histoire.
local function navigate(pin: any)
	if busy or travelling or matchScreen.isOpen() or BusTravel.isMenuOpen() then
		return
	end
	closePanels()
	travelling = true
	local result = call(Navigate, pin.id)
	if result then
		applyDestination(tostring(result.location), result, true) -- l'intro de l'Académie se joue aussi depuis la carte (« à chaque visite »)
	end
	travelling = false
end

-- Réapparition pendant qu'on est au terrain : on y revient directement.
player.CharacterAdded:Connect(function(character)
	local location = player:GetAttribute("Location")
	if location == "Field" or location == "College" or location == "Academy" or location == "Stadium" then
		character:WaitForChild("HumanoidRootPart", 10)
		local arrival: CFrame? = nil
		if location == "Field" then
			arrival = Hub.arrivalCFrame()
		elseif location == "College" then
			local tilleuls = workspace:FindFirstChild("Tilleuls")
			local marker = tilleuls
				and (tilleuls:FindFirstChild("CollegeSpawn") or tilleuls:FindFirstChild("PlayerSpawn"))
			local position = if marker and marker:IsA("BasePart")
				then marker.Position + Vector3.new(0, 3, 0)
				else Vector3.new(-13, 56.88, 900)
			arrival = CFrame.lookAt(
				position,
				position
					+ (
						if marker and marker:IsA("BasePart")
							then marker.CFrame.LookVector * Vector3.new(1, 0, 1)
							else Vector3.new(0, 0, -1)
					)
			)
		elseif location == "Academy" then
			arrival = AcademyMap.spawnCFrame()
		else
			arrival = StadiumMap.spawnCFrame()
		end
		if arrival then
			moveCharacter(arrival)
		end
	end
end)

-- Bus du hub : la destination choisie passe par le même déplacement que le HUD.
BusTravel.start(function(destination)
	goTo(destination)
end)

hud.onPressed(function(id)
	if id == "squad" then
		showPanel("squad")
		tutorial.notify("squadOpened")
	elseif id == "coach" then
		showPanel("coach")
		tutorial.notify("coachOpened")
	elseif id == "field" then
		-- Depuis le bureau : terrain d'entraînement du collège (le lobby passe par le bus ou la carte).
		goTo(if player:GetAttribute("Location") == "Office" then "College" else "Field")
	elseif id == "office" then
		goTo("Office")
	elseif id == "training" then
		if player:GetAttribute("Location") == "Field" then
			hud.toast("Rejoins le pôle Entraînement sur le terrain.")
		else
			goTo("Field")
		end
	elseif id == "recruit" then
		if player:GetAttribute("Location") == "Field" then
			hud.toast("Rejoins le pôle Invocation sur le terrain.")
		else
			goTo("Field")
		end
	elseif id == "shop" then
		closePanels()
		shopUI.open()
	elseif id == "daily" then
		closePanels()
		dailyUI.open()
	elseif id == "map" then
		closePanels()
		if navigationMap then
			navigationMap.open()
		else
			hud.toast("Carte en chargement…")
		end
	end
end)

-- Le « + » d'une monnaie ouvre la boutique : Prestige → sacs de Prestige, Notoriété → onglet Recrutement.
hud.onPlus(function(currency)
	closePanels()
	if currency == "prestige" then
		shopUI.openPlus()
	else
		shopUI.open("recruit")
	end
end)

-- Mini-jeu des ateliers d'entraînement (quête « Les ateliers du carnet ») : le serveur horodate et note, le client tape.
local drillGame = require(UI:WaitForChild("DrillGame")).mount(playerGui, {
	start = function(drillId: string)
		return (Remotes:WaitForChild("StartDrillGame") :: RemoteFunction):InvokeServer(drillId)
	end,
	submit = function(drillId: string, taps: { number })
		return (Remotes:WaitForChild("SubmitDrillGame") :: RemoteFunction):InvokeServer(drillId, taps)
	end,
	notify = function(message: string, isError: boolean?)
		hud.toast(message, isError)
	end,
})
drillGame.onClosed(refreshHud)

-- Rien ne se déclenche pendant une fiche, un menu, une cinématique, un voyage ou quand le joueur est assis.
local function interactionBlocked(ignoreSeat: boolean?): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return packOpen
		or matchScreen.isOpen()
		or matchMenu.isOpen()
		or BusTravel.isMenuOpen()
		or BusTravel.isTravelling()
		or openPanelId ~= nil
		or recruitMenu.isOpen()
		or trainingPanel.isOpen()
		or drillGame.isOpen()
		or shopUI.isOpen()
		or dailyUI.isOpen()
		or codesUI.isOpen()
		or travelling
		or creationOverlay.Visible
		or (ignoreSeat ~= true and humanoid ~= nil and humanoid.SeatPart ~= nil)
end

-- Stations du terrain : entrer dans la zone d'une station ouvre la fiche correspondante (sans touche).
StationZones.start(function(stationId)
	if interactionBlocked() then
		return
	end
	if stationId == "invocation" then
		closePanels()
		recruitMenu.open(profileState)
		refreshHud()
	elseif stationId == "match" then
		-- STORY-001 : le pôle Match propose le match rapide ou le prochain match d'histoire (11 contre 11).
		closePanels()
		if profileState == nil then
			hud.toast("Chargement du dossier…")
		else
			matchMenu.open(profileState)
		end
		refreshHud()
	elseif stationId == "training" then
		startMatch("training")
	elseif stationId == "tactics" then
		showPanel("squad")
		tutorial.notify("squadOpened")
	elseif stationId == "bus" then
		closePanels()
		recruitMenu.close()
		BusTravel.board()
	elseif stationId == "cosmetics" then
		hud.toast("Les cosmétiques arrivent bientôt : maillots, tenues et objets !")
	end
end, interactionBlocked)

-- Ateliers d'entraînement des Tilleuls (TRAIN-001) : entrer dans une zone ouvre le panneau de l'atelier.
TrainingZones.start(function(drillId)
	if interactionBlocked() then
		return
	end
	closePanels()
	if player:GetAttribute("TrainingAuto") == true then
		trainingPanel.open(drillId) -- entraînement automatique ouvert par la quête des ateliers
	else
		drillGame.open(drillId) -- avant : le mini-jeu de l'atelier (score cible de la quête)
	end
	refreshHud()
end, interactionBlocked)

-- Tutos des chapitres clés (Config/ChapterTutos) : le serveur envoie l'id une seule fois, la carte attend l'écran libre.
do
	local card = require(UI:WaitForChild("ChapterTutoCard")).mount(playerGui, {
		canShow = function()
			return not interactionBlocked(true) and not npcDialogue.isOpen()
		end,
	})
	local tutoRemote = Remotes:WaitForChild("ChapterTuto") :: RemoteEvent
	tutoRemote.OnClientEvent:Connect(function(tutoId)
		if type(tutoId) == "string" then
			card.show(tutoId)
		end
	end)
end

-- Le HUD suit le lieu du joueur ; arriver au terrain fait avancer le tutoriel.
local function onLocationChanged()
	local location = player:GetAttribute("Location")
	hud.setMode(
		if location == "Field"
				or location == "College"
				or location == "Academy"
				or location == "Stadium"
			then location
			elseif location == "Nova" then "Stadium"
			else "Office"
	)
	if location == "Field" or location == "College" then -- « terrain » = le Collège des Tilleuls (premier hub)
		tutorial.notify("fieldReached")
	end
	if location == "Field" then -- Place des Légendes : étape « go_lobby »
		tutorial.notify("lobbyReached")
	end
end
player:GetAttributeChangedSignal("Location"):Connect(onLocationChanged)
onLocationChanged()

-- Carte de navigation : niveau d'équipe (11 titulaires) pour griser les destinations verrouillées.
local function teamLevelForMap(): number?
	if not profileState or type(profileState.lineups) ~= "table" then
		return nil
	end
	local ok, result = pcall(GetRoster.InvokeServer, GetRoster)
	if not ok or type(result) ~= "table" then
		return nil
	end
	local levels: { [string]: number } = {}
	for _, raw in ipairs(result) do
		if type(raw) == "table" and type(raw.uid) == "string" then
			levels[raw.uid] = tonumber(raw.level) or 1
		end
	end
	-- Même règle que TeamLevel.of côté serveur : le 11 s'il est complet, sinon le 4v4, sinon 1.
	local function ofFormat(format: string, size: number): number?
		local slots = (profileState.lineups :: any)[format]
		if type(slots) ~= "table" then
			return nil
		end
		local total = 0
		for index = 1, size do
			local uid = slots[index]
			local level = if type(uid) == "string" then levels[uid] else nil
			if not level then
				return nil
			end
			total += level
		end
		return math.max(1, math.floor(total / size + 0.5))
	end
	return ofFormat("full", 11) or ofFormat("quick", 4) or 1
end

navigationMap = NavigationMap.mount(playerGui, {
	getTeamLevel = teamLevelForMap,
	onNavigate = navigate,
	getUnlocked = function()
		-- Le serveur ne repousse pas le profil à la fin d'un match d'histoire ou d'une quête : relu à l'ouverture.
		local ok, profile = pcall(GetProfile.InvokeServer, GetProfile)
		if ok and type(profile) == "table" and type(profile.navUnlocked) == "table" then
			if profileState then
				profileState.navUnlocked = profile.navUnlocked
			end
			return profile.navUnlocked
		end
		return if profileState then profileState.navUnlocked else nil
	end,
})
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	-- La carte reste accessible assis (bureau : le joueur y apparaît sur le siège), comme la cellule CARTE du HUD.
	if input.KeyCode == Enum.KeyCode.M and not interactionBlocked(true) and navigationMap then
		navigationMap.toggle()
	end
end)

matchScreen.onFinished(function(outcome)
	tutorial.setSuspended(false)
	-- Retour au lieu de départ (le serveur a mémorisé le CFrame et le lieu avant le match 3D).
	task.spawn(function()
		local ok, result = pcall(MatchReturn.InvokeServer, MatchReturn)
		if ok and type(result) == "table" and result.ok then
			if typeof(result.destination) == "CFrame" then
				moveCharacter(result.destination)
				if result.location ~= "Office" then
					followCharacter()
				end
			end
		end
		refreshHud()
	end)
	if outcome == "win" then
		tutorial.notify("matchWon")
	end
end)

-- Menu de la station Match : le mode choisi part au serveur (qui revalide station, composition et niveau).
matchMenu.onPlay(function(mode, teamId)
	startMatch(mode, teamId)
end)

-- FIELD-001 : défi d'un capitaine sur un terrain (4v4 sur place).
FieldNPCs.onChallenge(function(id)
	startMatch("field", id)
end)
local talkToNpc = NpcTalk.mount({
	dialogue = npcDialogue,
	talk = function(npcId: string)
		return TalkToNpc:InvokeServer(npcId)
	end,
	claimAll = function()
		return ClaimQuest:InvokeServer("all")
	end,
	openQuests = function()
		if not busy and not matchScreen.isOpen() then
			closePanels()
			questsUI.open()
			refreshHud()
		end
	end,
	openRoutes = function(npcId: string, routeId: string?, branch: number?)
		if not busy and not matchScreen.isOpen() then
			closePanels()
			routesUI.openAt(routeId, branch, npcId)
			refreshHud()
		end
	end,
	headOf = function(npcId: string)
		return FieldNPCs.headOf(npcId)
	end,
	notify = function(message: string, isError: boolean?)
		hud.toast(message, isError)
	end,
})
FieldNPCs.onTalk(function(npcId)
	if not busy and not matchScreen.isOpen() then
		closePanels()
		talkToNpc(npcId)
		refreshHud()
	end
end)
questsUI.onClaimed(function(result)
	local parts = {}
	if type(result.reward) == "table" then
		if (result.reward.prestige or 0) > 0 then
			table.insert(parts, `+{result.reward.prestige} Prestige`)
		end
		if (result.reward.notoriety or 0) > 0 then
			table.insert(parts, `+{result.reward.notoriety} Notoriété`)
		end
	end
	if #parts > 0 then
		hud.toast(table.concat(parts, " · "))
	end
end)
questsUI.onTrackChanged(function()
	if questTracker then
		questTracker.refresh()
	end
end)
questTracker = QuestTracker.mount(playerGui, {
	getQuests = fetchQuests,
	resolveStation = resolveStationPart,
	tutorialActive = function()
		return tutorial.isActive()
	end,
})
QuestUpdate.OnClientEvent:Connect(function(payload)
	if questTracker then
		questTracker.onUpdate(payload)
	end
	questsUI.refresh()
end)
-- Achat Robux non livrable (équipe pleine, offre unique déjà prise) : le serveur a compensé en Prestige.
local PurchaseNotice = Remotes:WaitForChild("PurchaseNotice") :: RemoteEvent
PurchaseNotice.OnClientEvent:Connect(function(payload)
	if type(payload) == "table" and type(payload.prestige) == "number" then
		hud.toast(
			("Achat non livrable : %d Prestige offerts en compensation."):format(payload.prestige),
			false
		)
	end
end)
routesUI.onPlay(function(routeId, nodeId)
	startMatch("route", routeId .. ":" .. nodeId)
end)
FieldNPCs.start()
CoachControls.start() -- Shift = sprint, Ctrl = caméra verrouillée sur le coach

-- UI-016 : « ENTRAÎNER » de l'écran Effectif lance le match d'entraînement (le serveur vérifie la station).
squad.onTrain(function()
	squad.close()
	startMatch("training")
end)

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
recruitMenu.onPull(function(packId, count)
	recruit(packId, count)
end)
recruitMenu.onRobux(function(packId, count)
	if busy or packOpen then
		return
	end
	if call(RecruitRobux, packId, count) ~= nil then
		recruitMenu.close()
		hud.toast("Achat en cours…")
	end
end)
-- Achat Robux : les recrues arrivent par RecruitGranted (révélation) une fois le reçu validé.
RecruitGranted.OnClientEvent:Connect(function(grant)
	if type(grant) == "table" and type(grant.results) == "table" then
		playReveal(grant.results)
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

-- ─── Arrivée dans le jeu ───────────────────────────────────────────────────
-- Nouveau joueur : intro (une seule fois) → fond blanc → chargement → bureau.
-- Joueur qui revient : chargement → bureau.

local function officeReady(): boolean
	local name = player:GetAttribute("OfficeName")
	local offices = workspace:FindFirstChild("Offices")
	local office = if type(name) == "string" and offices then offices:FindFirstChild(name) else nil
	return office ~= nil and office:FindFirstChild("CoachSeat") ~= nil and profileState ~= nil
end

task.spawn(function()
	-- Le profil peut arriver un peu après (chargement des données côté serveur).
	local waited = 0
	while profileState == nil and waited < 15 do
		waited += task.wait(0.1)
	end

	if profileState and profileState.showIntro == true then
		loading.hide()
		local played, cleanup = IntroCinematic.play(playerGui)
		if played then
			IntroSeen:FireServer() -- seulement si elle a vraiment été jouée (carte présente)
		end
		loading.show()
		if played and cleanup then
			-- Une image avec le chargement affiché avant de rendre la caméra du bureau et de détruire l'intro :
			-- sinon le bureau apparaît un instant entre l'intro et l'écran de chargement.
			task.wait()
			cleanup() -- l'écran de chargement (blanc) couvre déjà tout
		end
	end

	-- L'ambiance du bureau n'est appliquée qu'après l'intro (sinon le campus de l'intro 3D serait de nuit).
	ZoneLighting.start()
	local office = workspace:FindFirstChild("Offices")
	loading.finish(officeReady, if office then { office, gui } else { gui })
end)

-- Ouvertures automatiques (une fois par session) : récompense du jour à la première connexion du jour, puis pack de démarrage
-- (offre unique, après le tutoriel) s'il est achetable. Rien n'est ouvert pendant un menu, un match, un dialogue ou le tutoriel.
task.spawn(function()
	local dailyShown, starterShown = false, false
	while not (dailyShown and starterShown) do
		task.wait(1.5)
		local loadingGui = playerGui:FindFirstChild("Loading")
		local ready = profileState ~= nil
			and not (loadingGui ~= nil and loadingGui:IsA("ScreenGui") and loadingGui.Enabled)
			and not onboarding.isOpen()
			and not creationOverlay.Visible
			and not tutorial.isActive()
			and not npcDialogue.isOpen()
			and not questsUI.isOpen()
			and not routesUI.isOpen()
			and not interactionBlocked()
			and player:GetAttribute("Match3DActive") ~= true
			and not matchScreen.isOpen() -- l'écran de fin de match reste affiché après la fin de la vue 3D
		if ready then
			-- Écrans de match (mise en place « PRÊT », intro, coach, décision) : jamais recouverts par la récompense du jour.
			for _, name in { "MatchReady", "MatchDecision", "MatchMenu", "Match", "MatchIntro", "MatchCoach" } do
				local child = playerGui:FindFirstChild(name)
				if child and child:IsA("ScreenGui") and child.Enabled then
					ready = false
					break
				end
			end
		end
		if ready then
			if not dailyShown then
				dailyShown = true
				if dailyUI.claimable() then
					closePanels()
					dailyUI.open()
				end
			elseif not starterShown then
				starterShown = true
				if profileState.starterSeen ~= true and shopUI.starterAvailable() then
					closePanels()
					shopUI.openStarter()
				end
			end
		end
	end
end)
