--!strict
-- Carte de tuto d'un chapitre clé (Config/ChapterTutos, MSG-014-CODE). Le serveur envoie l'id du tuto une seule fois
-- (PlayerData.chapterTutos) quand la quête déclencheuse démarre ou se termine ; la carte attend que l'écran soit libre
-- (`canShow`), s'affiche, puis laisse la place au suivant. Elle se revoit dans « Revoir les explications » de Lina.
-- Visuel : découpes de Design (qb_detail, btn_yellow) + icônes ico_tuto_* ; textes et couleurs via Theme.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChapterTutos =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("ChapterTutos"))

local Theme = require(script.Parent:WaitForChild("Theme"))
local S = require(script.Parent:WaitForChild("Slice9"))

local ChapterTutoCard = {}

export type Deps = {
	canShow: () -> boolean, -- faux tant qu'un match, un dialogue ou un menu occupe l'écran
}

export type Handle = {
	show: (tutoId: string) -> (),
	isOpen: () -> boolean,
}

local PANEL_SIZE = Vector2.new(900, 600)
local PANEL_POS = Vector2.new((1920 - PANEL_SIZE.X) / 2, (1080 - PANEL_SIZE.Y) / 2)
local WAIT_STEP = 0.5 -- s entre deux vérifications « l'écran est libre ? »

function ChapterTutoCard.mount(playerGui: PlayerGui, deps: Deps): Handle
	local gui = Instance.new("ScreenGui")
	gui.Name = "ChapterTutoCard"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 42
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local veil = Instance.new("Frame")
	veil.Name = "Veil"
	veil.BackgroundColor3 = Theme.Color.abyss
	veil.BackgroundTransparency = 0.45
	veil.BorderSizePixel = 0
	veil.Size = UDim2.fromScale(1, 1)
	veil.Parent = gui

	local design = S.canvas(gui)
	local panel = S.panel(design, "qb_detail", PANEL_POS, PANEL_SIZE, 2)
	panel.Name = "Card"

	local tag =
		S.text(panel, "", Vector2.new(190, 40), Vector2.new(640, 36), Theme.Font.ui, 24, Theme.Color.yellow)
	tag.ZIndex = 4
	local title =
		S.text(panel, "", Vector2.new(190, 78), Vector2.new(660, 90), Theme.Font.title, 42, Theme.Color.white)
	title.ZIndex = 4
	local icon = S.image(panel, "ico_tuto_chapitre", Vector2.new(110, 110), Vector2.new(130, 130), 4)
	local body =
		S.text(panel, "", Vector2.new(60, 210), Vector2.new(780, 270), Theme.Font.body, 30, Theme.Color.white)
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.ZIndex = 4
	local button = S.button(
		panel,
		"btn_yellow",
		"COMPRIS",
		Vector2.new(290, 500),
		Vector2.new(320, 76),
		Theme.Color.night,
		34
	)

	local queue: { string } = {}
	local open = false
	local waiting = false
	local showNext: () -> ()

	local function present(tutoId: string)
		local tuto = ChapterTutos.get(tutoId)
		if not tuto then
			return false
		end
		tag.Text = S.upper(`NOUVEAU · CHAPITRE {tuto.chapter}`)
		title.Text = S.upper(tuto.title)
		icon.Image = S.img(tuto.icon)
		body.Text = table.concat(tuto.lines, "\n\n")
		gui.Enabled = true
		open = true
		return true
	end

	showNext = function()
		if open or waiting then
			return
		end
		waiting = true
		task.spawn(function()
			while #queue > 0 and not deps.canShow() do
				task.wait(WAIT_STEP)
			end
			waiting = false
			while #queue > 0 and not open do
				if present(table.remove(queue, 1) :: string) then
					return
				end
			end
		end)
	end

	button.Activated:Connect(function()
		if not open then
			return
		end
		open = false
		gui.Enabled = false
		showNext()
	end)

	local handle: Handle = {
		show = function(tutoId: string)
			if ChapterTutos.get(tutoId) == nil or table.find(queue, tutoId) then
				return
			end
			table.insert(queue, tutoId)
			showNext()
		end,
		isOpen = function()
			return open
		end,
	}
	return handle
end

return ChapterTutoCard
