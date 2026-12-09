--!strict
-- ONBOARD-001 : création du club en 4 étapes (prénom, nom + SUGGÉRER, écussons, confirmation), d'après la spec
-- assets/ui/specs/Onboarding.md. Le serveur valide via SetFirstName / SetClubIdentity ; SuggestClubName propose un nom.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Crests = require(Config:WaitForChild("Crests"))
local ClubName = require(Shared:WaitForChild("ClubName"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SetFirstName = Remotes:WaitForChild("SetFirstName") :: RemoteFunction
local SetClubIdentity = Remotes:WaitForChild("SetClubIdentity") :: RemoteFunction
local SuggestClubName = Remotes:WaitForChild("SuggestClubName") :: RemoteFunction

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local color = Theme.Color
local font = Theme.Font

local Onboarding = {}

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

local function label(
	parent: Instance,
	text: string,
	size: number,
	col: Color3,
	pos: UDim2,
	sz: UDim2
): TextLabel
	local l = C.text({ text = text, font = font.uiBold, size = size, color = col, parent = parent })
	l.AutomaticSize = Enum.AutomaticSize.None
	l.Position = pos
	l.Size = sz
	return l
end

local function field(parent: Instance, pos: UDim2, sz: UDim2, placeholder: string): TextBox
	local box = Instance.new("TextBox")
	box.BackgroundColor3 = color.night
	box.TextColor3 = color.white
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = color.dim
	box.FontFace = font.uiBold
	box.TextSize = 24
	box.ClearTextOnFocus = false
	box.Text = ""
	box.Position = pos
	box.Size = sz
	box.Parent = parent
	C.corner(box, 10)
	C.stroke(box, color.cyan, 2)
	return box
end

function Onboarding.mount(playerGui: PlayerGui, options: { onDone: (() -> ())? }?)
	local gui = Instance.new("ScreenGui")
	gui.Name = "Onboarding"
	gui.DisplayOrder = 40
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = playerGui

	local overlay = frame(gui, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.board,
		BackgroundTransparency = 0.15,
		Active = true,
	})
	local stage = frame(overlay, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1280, 720),
		BackgroundTransparency = 1,
	})
	local scale = Instance.new("UIScale")
	scale.Parent = stage
	local function fit()
		local area = gui.AbsoluteSize
		if area.X > 0 then
			scale.Scale = math.min(1, area.X * 0.98 / 1280, area.Y * 0.96 / 720)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

	-- En-tête penché
	local plaque = frame(stage, {
		Position = UDim2.fromOffset(-30, 0),
		Size = UDim2.fromOffset(470, 66),
		BackgroundColor3 = color.night,
		Rotation = -2,
	})
	C.corner(plaque, 8)
	local cyan = frame(plaque, {
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.fromOffset(92, 50),
		BackgroundColor3 = color.cyan,
	})
	C.corner(cyan, 6)
	local star = label(cyan, "★", 30, color.white, UDim2.fromOffset(0, 4), UDim2.fromScale(1, 1))
	star.TextXAlignment = Enum.TextXAlignment.Center
	label(plaque, "CRÉE TON CLUB", 20, color.white, UDim2.fromOffset(118, 8), UDim2.fromOffset(340, 26))
	local stepLabel =
		label(plaque, "ÉTAPE 1 / 4", 12, color.dim, UDim2.fromOffset(118, 36), UDim2.fromOffset(340, 18))

	local segments: { Frame } = {}
	for index = 1, 4 do
		local seg = frame(stage, {
			Position = UDim2.fromOffset(800 + (index - 1) * 112, 26),
			Size = UDim2.fromOffset(100, 14),
			BackgroundColor3 = color.nightLight,
			Rotation = -2,
		})
		C.corner(seg, 4)
		table.insert(segments, seg)
	end

	local title = label(stage, "", 34, color.white, UDim2.fromOffset(0, 128), UDim2.fromOffset(1280, 44))
	title.TextXAlignment = Enum.TextXAlignment.Center
	local subtitle = label(stage, "", 14, color.dim, UDim2.fromOffset(0, 172), UDim2.fromOffset(1280, 24))
	subtitle.TextXAlignment = Enum.TextXAlignment.Center

	local content = frame(stage, {
		Position = UDim2.fromOffset(0, 210),
		Size = UDim2.fromOffset(1280, 390),
		BackgroundTransparency = 1,
	})
	local pages: { Frame } = {}
	for _ = 1, 4 do
		table.insert(
			pages,
			frame(content, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false })
		)
	end

	local back = C.button(stage, "RETOUR", color.nightLight, 48)
	local backHolder = back.Parent :: Frame
	backHolder.AnchorPoint = Vector2.new(0, 1)
	backHolder.Position = UDim2.new(0, 60, 1, -32)
	backHolder.Size = UDim2.fromOffset(170, 48)
	local primary = C.button(stage, "CONTINUER", color.cyan, 64)
	local primaryHolder = primary.Parent :: Frame
	primaryHolder.AnchorPoint = Vector2.new(1, 1)
	primaryHolder.Position = UDim2.new(1, -60, 1, -34)
	primaryHolder.Size = UDim2.fromOffset(260, 64)

	local firstName, clubName = "", ""
	local selected = "eclair"
	local step = 1

	-- 1. Prénom
	local firstBox = field(pages[1], UDim2.fromOffset(390, 90), UDim2.fromOffset(500, 72), "Prénom du coach")
	local firstHelp = label(
		pages[1],
		"3 – 16 lettres",
		13,
		color.dim,
		UDim2.fromOffset(900, 112),
		UDim2.fromOffset(220, 20)
	)

	-- 2. Nom du club
	local clubBox = field(pages[2], UDim2.fromOffset(300, 40), UDim2.fromOffset(520, 72), "Nom du club")
	local counter =
		label(pages[2], "0 / 20", 12, color.dim, UDim2.fromOffset(760, 116), UDim2.fromOffset(60, 18))
	local suggest = C.button(pages[2], "SUGGÉRER", color.yellow, 72)
	local suggestHolder = suggest.Parent :: Frame
	suggestHolder.Position = UDim2.fromOffset(846, 40)
	suggestHolder.Size = UDim2.fromOffset(176, 72)
	local clubError =
		label(pages[2], "", 13, color.red, UDim2.fromOffset(300, 120), UDim2.fromOffset(560, 20))
	local plaque2 = frame(pages[2], {
		Position = UDim2.fromOffset(420, 180),
		Size = UDim2.fromOffset(440, 120),
		BackgroundColor3 = color.night,
	})
	C.corner(plaque2, 10)
	C.stroke(plaque2, color.cyan, 2)
	local frameIcon = frame(plaque2, {
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(92, 92),
		BackgroundColor3 = color.nightLight,
	})
	C.corner(frameIcon, 46)
	local clubPreview =
		label(plaque2, "", 28, color.white, UDim2.fromOffset(120, 38), UDim2.fromOffset(300, 34))
	label(
		plaque2,
		"Collège des Tilleuls · Coach",
		13,
		color.dim,
		UDim2.fromOffset(120, 74),
		UDim2.fromOffset(300, 18)
	)

	-- 3. Galerie d'écussons
	local preview = frame(pages[3], {
		Position = UDim2.fromOffset(830, 10),
		Size = UDim2.fromOffset(380, 380),
		BackgroundColor3 = color.night,
	})
	C.corner(preview, 12)
	C.stroke(preview, color.yellow, 3)
	local previewImage = Instance.new("ImageLabel")
	previewImage.BackgroundTransparency = 1
	previewImage.Position = UDim2.fromOffset(50, 20)
	previewImage.Size = UDim2.fromOffset(280, 280)
	previewImage.ScaleType = Enum.ScaleType.Fit
	previewImage.Parent = preview
	local previewName =
		label(preview, "", 26, color.white, UDim2.fromOffset(0, 306), UDim2.fromOffset(380, 30))
	previewName.TextXAlignment = Enum.TextXAlignment.Center
	local previewRarity =
		label(preview, "", 13, color.yellow, UDim2.fromOffset(0, 342), UDim2.fromOffset(380, 20))
	previewRarity.TextXAlignment = Enum.TextXAlignment.Center

	local function refreshPreview()
		local crest = Crests.get(selected)
		if crest then
			previewImage.Image = crest.image
			previewName.Text = clubName
			previewRarity.Text = "ÉCUSSON : " .. ClubName.upper(crest.displayName)
		end
	end

	for index, crest in Crests.LIST do
		local column = (index - 1) % 6
		local row = math.floor((index - 1) / 6)
		local cell = C.button(pages[3], "", color.nightLight, 104)
		local holder = cell.Parent :: Frame
		holder.Position = UDim2.fromOffset(74 + column * 118, 10 + row * 144)
		holder.Size = UDim2.fromOffset(104, 104)
		cell.Text = ""
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Position = UDim2.fromOffset(12, 8)
		image.Size = UDim2.fromOffset(80, 80)
		image.ScaleType = Enum.ScaleType.Fit
		image.Image = crest.image
		image.Parent = cell
		local caption = label(
			pages[3],
			crest.displayName,
			11,
			color.dim,
			UDim2.fromOffset(74 + column * 118, 116 + row * 144),
			UDim2.fromOffset(104, 16)
		)
		caption.TextXAlignment = Enum.TextXAlignment.Center
		cell.Activated:Connect(function()
			selected = crest.id
			refreshPreview()
		end)
	end

	-- 4. Confirmation
	local confirmCrest = Instance.new("ImageLabel")
	confirmCrest.BackgroundTransparency = 1
	confirmCrest.Position = UDim2.fromOffset(220, 30)
	confirmCrest.Size = UDim2.fromOffset(320, 320)
	confirmCrest.ScaleType = Enum.ScaleType.Fit
	confirmCrest.Parent = pages[4]
	local confirmName =
		label(pages[4], "", 54, color.white, UDim2.fromOffset(600, 70), UDim2.fromOffset(620, 70))
	label(
		pages[4],
		"DÉFINITIF : nom et écusson ne changent plus",
		13,
		color.white,
		UDim2.fromOffset(600, 366),
		UDim2.fromOffset(620, 22)
	)
	local modify = C.button(pages[4], "MODIFIER", color.nightLight, 56)
	local modifyHolder = modify.Parent :: Frame
	modifyHolder.Position = UDim2.fromOffset(600, 300)
	modifyHolder.Size = UDim2.fromOffset(220, 56)

	local function setStep(nextStep: number)
		step = nextStep
		for index, page in pages do
			page.Visible = index == step
		end
		for index, seg in segments do
			seg.BackgroundColor3 = if index <= step then color.cyan else color.nightLight
		end
		stepLabel.Text = ("ÉTAPE %d / 4"):format(step)
		backHolder.Visible = step == 2 or step == 3
		primary.BackgroundColor3 = if step == 4 then color.yellow else color.cyan
		primaryHolder.Size = if step == 4 then UDim2.fromOffset(320, 64) else UDim2.fromOffset(260, 64)
		if step == 1 then
			title.Text = "QUEL EST TON PRÉNOM ?"
			subtitle.Text = "Ton nom de coach, celui qu'on verra dans l'arène."
			primary.Text = "CONTINUER"
			firstBox:CaptureFocus()
		elseif step == 2 then
			title.Text = "ET TON CLUB ?"
			subtitle.Text = "Un nom qui claque, gravé sur la plaque du bureau."
			primary.Text = "CONTINUER"
			clubBox:CaptureFocus()
		elseif step == 3 then
			title.Text = "CHOISIS TON ÉCUSSON"
			subtitle.Text = "Douze emblèmes originaux. Il ne changera plus."
			primary.Text = "CONTINUER"
			refreshPreview()
		else
			title.Text = "TOUT EST PRÊT"
			subtitle.Text = "Vérifie une dernière fois avant de signer."
			primary.Text = "C'EST PARTI !"
			local crest = Crests.get(selected)
			confirmCrest.Image = if crest then crest.image else ""
			confirmName.Text = clubName
		end
	end

	local function showError(text: string)
		clubError.Text = text
		clubBox.Position = UDim2.fromOffset(300, 40)
		task.delay(0.05, function()
			clubBox.Position = UDim2.fromOffset(306, 40)
		end)
		task.delay(0.15, function()
			clubBox.Position = UDim2.fromOffset(300, 40)
		end)
	end

	primary.Activated:Connect(function()
		if step == 1 then
			local value = string.gsub(firstBox.Text, "^%s*(.-)%s*$", "%1")
			local length = utf8.len(value) or 0
			if length < 3 or length > 16 then
				firstHelp.Text = "3 à 16 lettres"
				firstHelp.TextColor3 = color.red
				return
			end
			local ok, result = pcall(function()
				return SetFirstName:InvokeServer(value)
			end)
			if ok and (type(result) ~= "table" or result.ok or result.error == "name_locked") then
				firstName = value
				clubPreview.Text = if clubName ~= "" then clubName else "Mon club"
				setStep(2)
			else
				firstHelp.Text = if type(result) == "table" then tostring(result.error) else "Erreur réseau"
				firstHelp.TextColor3 = color.red
			end
		elseif step == 2 then
			-- Mêmes règles que le serveur (accents compris) : ClubName.normalize.
			local value, reason = ClubName.normalize(clubBox.Text)
			if value == nil then
				showError(ClubName.REASON_TEXT[reason :: ClubName.Reason] or "Nom invalide.")
				return
			end
			clubName = value
			clubPreview.Text = clubName
			clubError.Text = ""
			setStep(3)
		elseif step == 3 then
			setStep(4)
		else
			local ok, result = pcall(function()
				return SetClubIdentity:InvokeServer(clubName, selected)
			end)
			if ok and type(result) == "table" and result.ok then
				gui.Enabled = false
				if options and options.onDone then
					options.onDone()
				end
			else
				showError(if type(result) == "table" then tostring(result.error) else "Erreur réseau")
				setStep(2)
			end
		end
	end)

	back.Activated:Connect(function()
		if step > 1 then
			setStep(step - 1)
		end
	end)
	modify.Activated:Connect(function()
		setStep(2)
	end)
	clubBox:GetPropertyChangedSignal("Text"):Connect(function()
		counter.Text = ("%d / 20"):format(utf8.len(clubBox.Text) or #clubBox.Text)
		clubPreview.Text = clubBox.Text
	end)
	suggest.Activated:Connect(function()
		local ok, result = pcall(function()
			return SuggestClubName:InvokeServer()
		end)
		if ok and type(result) == "string" then
			clubBox.Text = result
		end
	end)

	fit()
	local api = {
		open = function(profile: any)
			if type(profile) == "table" then
				firstName = if type(profile.firstName) == "string" then profile.firstName else ""
				clubName = if type(profile.clubName) == "string" then profile.clubName else ""
			end
			firstBox.Text = firstName
			clubBox.Text = clubName
			gui.Enabled = true
			-- Coach déjà nommé (joueurs existants) : le prénom est définitif, on commence au nom du club.
			setStep(if firstName ~= "" then 2 else 1)
		end,
		close = function()
			gui.Enabled = false
		end,
		isOpen = function(): boolean
			return gui.Enabled
		end,
	}
	return api
end

return Onboarding
