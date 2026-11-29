--!strict
-- HUD du hub (DA Gala) : plaque du club en haut à gauche, capsules de monnaie en haut à droite,
-- colonne de boutons secondaires à gauche, bouton crème principal en bas à droite (action du moment),
-- messages courts (toasts) en haut au centre. Une seule fiche s'ouvre à la fois (géré par Main).
-- API inchangée : buttons (coach, squad, field, office), setMode, setClub, setWallet, setLocked,
-- setEnabled, onPressed, toast.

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

-- Boutons de la colonne : libellé, couleur (facultative), modes où le bouton s'affiche.
local MENU: { { id: ButtonId, label: string, modes: { [Mode]: boolean } } } = {
	{ id = "coach", label = "MON COACH", modes = { Office = true } },
	{
		id = "squad",
		label = "EFFECTIF",
		modes = { Office = true, Field = true, Academy = true, Stadium = true },
	},
	{ id = "field", label = "TERRAIN", modes = { Office = true, Academy = true, Stadium = true } },
	{ id = "office", label = "BUREAU", modes = { Field = true, Academy = true, Stadium = true } },
}

-- Action principale du bouton crème selon le lieu.
local PRIMARY: { [Mode]: { id: ButtonId, label: string } } = {
	Office = { id = "field", label = "Aller au terrain" },
	Field = { id = "office", label = "Retour au bureau" },
	Academy = { id = "field", label = "Retour au terrain" },
	Stadium = { id = "field", label = "Retour au terrain" },
}

local Hud = {}

local function slot(parent: Instance, height: number, order: number): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, height)
	frame.LayoutOrder = order
	frame.Parent = parent
	return frame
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

	-- ─── Plaque du club (haut gauche) ──────────────────────────────────────
	local plaque = Instance.new("Frame")
	plaque.AnchorPoint = Vector2.new(0, 0)
	plaque.Position = UDim2.fromScale(0, 0)
	plaque.Size = UDim2.fromOffset(300, 66)
	plaque.BackgroundColor3 = color.night
	plaque.BackgroundTransparency = 0.35
	plaque.BorderSizePixel = 0
	plaque.Parent = root
	C.corner(plaque, Theme.CORNER_SMALL + 2)
	C.stroke(plaque, color.gold, 1.2).Transparency = 0.4
	local crest = C.crest(plaque, 46)
	crest.frame.AnchorPoint = Vector2.new(0, 0.5)
	crest.frame.Position = UDim2.new(0, 10, 0.5, 0)
	local clubName = C.text({ text = "", font = font.title, size = 20, color = color.text, parent = plaque })
	clubName.AutomaticSize = Enum.AutomaticSize.None
	clubName.Position = UDim2.fromOffset(68, 8)
	clubName.Size = UDim2.new(1, -78, 0, 24)
	clubName.TextWrapped = false
	clubName.TextTruncate = Enum.TextTruncate.AtEnd
	local coachName =
		C.text({ text = "", font = font.subtitle, size = 13, color = color.gold, parent = plaque })
	coachName.AutomaticSize = Enum.AutomaticSize.None
	coachName.Position = UDim2.fromOffset(68, 34)
	coachName.Size = UDim2.new(1, -78, 0, 18)
	coachName.TextWrapped = false
	coachName.TextTruncate = Enum.TextTruncate.AtEnd
	local plateRule = Instance.new("Frame")
	plateRule.BackgroundColor3 = color.gold
	plateRule.BackgroundTransparency = 0.3
	plateRule.BorderSizePixel = 0
	plateRule.Position = UDim2.new(0, 68, 0, 30)
	plateRule.Size = UDim2.new(1, -78, 0, 1)
	plateRule.Parent = plaque

	-- ─── Monnaies (haut droite) ────────────────────────────────────────────
	local wallet = Instance.new("Frame")
	wallet.BackgroundTransparency = 1
	wallet.AnchorPoint = Vector2.new(1, 0)
	wallet.Position = UDim2.fromScale(1, 0)
	wallet.Size = UDim2.fromOffset(0, 40)
	wallet.AutomaticSize = Enum.AutomaticSize.X
	wallet.Parent = root
	local walletList = C.list(wallet, 10, true)
	walletList.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local prestigeCapsule = C.currency(wallet, "◆", 1)
	local notorietyCapsule = C.currency(wallet, "★", 2)

	-- ─── Bureau du coach (colonne gauche, centrée verticalement) ──────────
	local menu = Instance.new("Frame")
	menu.BackgroundTransparency = 1
	menu.AnchorPoint = Vector2.new(0, 0.5)
	menu.Position = UDim2.fromScale(0, 0.55)
	menu.Size = UDim2.fromOffset(190, 0)
	menu.AutomaticSize = Enum.AutomaticSize.Y
	menu.Parent = root
	C.list(menu, 10)

	local buttons = {} :: { [ButtonId]: TextButton }
	local callbacks: { (id: ButtonId) -> () } = {}
	local mode: Mode = "Office"
	for i, entry in MENU do
		local holder = slot(menu, 48, i)
		local face = C.secondaryButton(holder, entry.label, 1)
		face.TextSize = 14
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

	-- ─── Action du moment (bouton crème, bas droite) ─────────────────────
	local primaryAction = C.creamButton(root, "Aller au terrain", 0, Vector2.new(270, 64))
	primaryAction.button.AnchorPoint = Vector2.new(1, 1)
	primaryAction.button.Position = UDim2.new(1, 0, 1, 0)
	primaryAction.button.Parent = root
	primaryAction.button.Activated:Connect(function()
		if not primaryAction.button.Active then
			return
		end
		local id = PRIMARY[mode].id
		for _, callback in callbacks do
			callback(id)
		end
	end)

	-- ─── Toast (haut centre) ──────────────────────────────────────────────
	local toastHolder = Instance.new("Frame")
	toastHolder.AnchorPoint = Vector2.new(0.5, 0)
	toastHolder.Position = UDim2.new(0.5, 0, 0, 10)
	toastHolder.Size = UDim2.fromOffset(380, 0)
	toastHolder.AutomaticSize = Enum.AutomaticSize.Y
	toastHolder.BackgroundColor3 = color.night
	toastHolder.BackgroundTransparency = 0.25
	toastHolder.BorderSizePixel = 0
	toastHolder.Visible = false
	toastHolder.ZIndex = 20
	toastHolder.Parent = root
	C.corner(toastHolder, Theme.CORNER_SMALL)
	C.stroke(toastHolder, color.gold, 1.2).Transparency = 0.3
	C.padding(toastHolder, 16, 10)
	local toastText = C.text({
		text = "",
		font = font.body,
		size = 15,
		color = color.text,
		align = Enum.TextXAlignment.Center,
		parent = toastHolder,
	})
	toastText.AutomaticSize = Enum.AutomaticSize.Y

	local toastToken = 0

	local locked: string? = nil
	local enabled = true

	local function refreshButtons()
		for _, entry in MENU do
			local face = buttons[entry.id]
			local shown = entry.modes[mode] == true;
			(face.Parent :: GuiObject).Visible = shown
			C.setEnabled(face, shown and enabled and (locked == nil or locked == entry.id))
		end
		local primaryDef = PRIMARY[mode]
		primaryAction.setAction(primaryDef.label)
		primaryAction.setEnabled(enabled and (locked == nil or locked == primaryDef.id))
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
			prestigeCapsule.set(prestige)
			notorietyCapsule.set(notoriety)
		end,
		toast = function(message, isError)
			toastToken += 1
			local token = toastToken
			toastText.Text = message
			toastText.TextColor3 = if isError then color.ember else color.text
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
