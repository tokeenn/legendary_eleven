--!strict
-- HUD du hub, aux codes des jeux Roblox populaires :
-- plaque du club en haut à gauche, monnaies en haut à droite, gros boutons de menu à gauche,
-- messages courts (toasts) en haut au centre. Une seule fiche s'ouvre à la fois (géré par Main).

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local color = Theme.Color
local font = Theme.Font

export type ButtonId = "coach" | "squad" | "field" | "office"
export type Mode = "Office" | "Field" | "Academy" | "Stadium"

export type Hud = {
	gui: ScreenGui,
	buttons: { [ButtonId]: TextButton },
	onPressed: (callback: (id: ButtonId) -> ()) -> (),
	-- Tutoriel : seul le bouton `allowed` est actif (nil = tous ; une cible hors HUD = aucun).
	setLocked: (allowed: string?) -> (),
	setEnabled: (enabled: boolean) -> (),
	setMode: (mode: Mode) -> (), -- boutons du bureau ou du terrain
	setClub: (clubName: string, coachName: string, palette: any, crest: any) -> (),
	setWallet: (prestige: string, notoriety: string) -> (),
	toast: (message: string, isError: boolean?) -> (),
}

-- Bureau : gestion (fiche du coach, effectif) + sortie vers le terrain.
-- Terrain : retour au bureau + effectif ; le reste se fait aux stations du terrain.
-- Académie d'élite, Stade National : retour au terrain ou au bureau + effectif.
local MENU: { { id: ButtonId, label: string, fill: Color3?, school: boolean?, modes: { [Mode]: boolean } } } =
	{
		{ id = "coach", label = "MON COACH", school = true, modes = { Office = true } },
		{
			id = "squad",
			label = "EFFECTIF",
			fill = color.ink,
			modes = { Office = true, Field = true, Academy = true, Stadium = true },
		},
		{
			id = "field",
			label = "TERRAIN",
			fill = color.pitch,
			modes = { Office = true, Academy = true, Stadium = true },
		},
		{
			id = "office",
			label = "BUREAU",
			fill = color.schoolBlue,
			modes = { Field = true, Academy = true, Stadium = true },
		},
	}

local Hud = {}

local function pill(parent: Instance, caption: string, order: number): TextLabel
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = color.kraft
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromOffset(0, 40)
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.LayoutOrder = order
	frame.Parent = parent
	C.stroke(frame)
	C.padding(frame, 12, 4)
	local list = C.list(frame, 8, true)
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	local cap =
		C.text({ text = caption, font = font.typewriter, size = 12, color = color.ink, parent = frame })
	cap.AutomaticSize = Enum.AutomaticSize.XY
	cap.Size = UDim2.new()
	cap.LayoutOrder = 1
	local value = C.text({ text = "", font = font.display, size = 22, color = color.ink, parent = frame })
	value.AutomaticSize = Enum.AutomaticSize.XY
	value.Size = UDim2.new()
	value.TextWrapped = false
	value.LayoutOrder = 2
	return value
end

function Hud.mount(playerGui: PlayerGui): Hud
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.DisplayOrder = 1
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui
	C.padding(root, 16, 10)
	local scale = Instance.new("UIScale")
	scale.Parent = root
	local function fit()
		-- Petit écran (téléphone en paysage) : on réduit légèrement tout le HUD.
		local height = gui.AbsoluteSize.Y
		scale.Scale = if height > 0 then math.clamp(height / 600, 0.7, 1) else 1
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	-- Plaque du club (haut gauche)
	local clubHolder, clubCard = C.paperCard(root)
	clubHolder.Size = UDim2.fromOffset(250, 0)
	clubCard.AutomaticSize = Enum.AutomaticSize.Y
	C.padding(clubCard, 10, 8)
	local crest = C.crest(clubCard, 40)
	crest.frame.Position = UDim2.fromOffset(0, 2)
	local clubName = C.text({ text = "", font = font.display, size = 20, parent = clubCard })
	clubName.Position = UDim2.fromOffset(52, 0)
	clubName.Size = UDim2.new(1, -52, 0, 0)
	clubName.TextTruncate = Enum.TextTruncate.AtEnd
	clubName.TextWrapped = false
	local coachName =
		C.text({ text = "", font = font.typewriter, size = 12, color = color.pencil, parent = clubCard })
	coachName.Position = UDim2.fromOffset(52, 26)
	coachName.Size = UDim2.new(1, -52, 0, 0)
	coachName.TextTruncate = Enum.TextTruncate.AtEnd
	coachName.TextWrapped = false
	local clubSpacer = Instance.new("Frame")
	clubSpacer.BackgroundTransparency = 1
	clubSpacer.Size = UDim2.fromOffset(1, 48)
	clubSpacer.Parent = clubCard

	-- Monnaies (haut droit)
	local wallet = Instance.new("Frame")
	wallet.BackgroundTransparency = 1
	wallet.AnchorPoint = Vector2.new(1, 0)
	wallet.Position = UDim2.fromScale(1, 0)
	wallet.Size = UDim2.fromOffset(0, 40)
	wallet.AutomaticSize = Enum.AutomaticSize.X
	wallet.Parent = root
	local walletList = C.list(wallet, 10, true)
	walletList.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local prestigeValue = pill(wallet, "PRESTIGE", 1)
	local notorietyValue = pill(wallet, "NOTORIÉTÉ", 2)

	-- Menu (gauche, centré verticalement)
	local menu = Instance.new("Frame")
	menu.BackgroundTransparency = 1
	menu.AnchorPoint = Vector2.new(0, 0.5)
	menu.Position = UDim2.fromScale(0, 0.55)
	menu.Size = UDim2.fromOffset(170, 0)
	menu.AutomaticSize = Enum.AutomaticSize.Y
	menu.Parent = root
	C.list(menu, 12)

	local buttons = {} :: { [ButtonId]: TextButton }
	local callbacks: { (id: ButtonId) -> () } = {}
	for i, entry in MENU do
		local face = C.button(menu, entry.label, entry.fill or Theme.School.primary, i)
		face.TextSize = 22
		if entry.school then
			Theme.bindSchool(face, "@Fill", "primary")
		end
		local id = entry.id
		face.Activated:Connect(function()
			if face.Active then
				for _, callback in callbacks do
					callback(id)
				end
			end
		end)
		buttons[id] = face
	end

	-- Toast (haut centre)
	local toastHolder, toastCard = C.paperCard(root)
	toastHolder.AnchorPoint = Vector2.new(0.5, 0)
	toastHolder.Position = UDim2.new(0.5, 0, 0, 56)
	toastHolder.Size = UDim2.fromOffset(360, 0)
	toastHolder.Visible = false
	toastHolder.ZIndex = 20
	C.padding(toastCard, 14, 8)
	local toastText = C.text({
		text = "",
		font = font.hand,
		size = 20,
		align = Enum.TextXAlignment.Center,
		parent = toastCard,
	})
	local toastToken = 0

	local locked: string? = nil
	local enabled = true
	local mode: Mode = "Office"
	local function refreshButtons()
		for _, entry in MENU do
			local face = buttons[entry.id]
			local shown = entry.modes[mode] == true;
			(face.Parent :: GuiObject).Visible = shown
			C.setEnabled(face, shown and enabled and (locked == nil or locked == entry.id))
		end
	end
	refreshButtons()

	return {
		gui = gui,
		buttons = buttons,
		onPressed = function(callback)
			table.insert(callbacks, callback)
		end,
		setLocked = function(allowed)
			locked = allowed
			refreshButtons()
		end,
		setEnabled = function(value)
			enabled = value
			refreshButtons()
		end,
		setMode = function(newMode)
			mode = newMode
			refreshButtons()
		end,
		setClub = function(club, coach, palette, crestDef)
			clubName.Text = club
			coachName.Text = coach
			crest.set(palette, crestDef)
		end,
		setWallet = function(prestige, notoriety)
			prestigeValue.Text = prestige
			notorietyValue.Text = notoriety
		end,
		toast = function(message, isError)
			toastToken += 1
			local token = toastToken
			toastText.Text = message
			toastText.TextColor3 = if isError then color.stampRed else color.ink
			toastHolder.Visible = true
			C.popIn(toastHolder)
			task.delay(2.6, function()
				if token == toastToken then
					toastHolder.Visible = false
				end
			end)
		end,
	}
end

return Hud
