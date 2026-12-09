--!strict
-- Boîte de dialogue des PNJ (spec assets/blender/PROMPT_UI_Quetes_Routes.md § 1, maquette HUD_Quetes_1_Dialogue.png).
-- La boîte `dlg_box` monte du bas, le texte s'écrit lettre par lettre (Theme.TYPEWRITER_CPS), un tap affiche tout puis
-- passe à la réplique suivante ; les choix (`dlg_choice` / `dlg_choice_sel`) apparaissent à droite après la dernière
-- réplique. La caméra se cadre doucement sur le PNJ puis est rendue. Échap ou le bouton B ferment.
-- L'interface ne décide de rien : le choix est rendu à l'appelant (onChoice), qui ferme ou remplace le dialogue.

local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local Theme = require(script.Parent:WaitForChild("Theme"))
local S = require(script.Parent:WaitForChild("Slice9"))

local NpcDialogue = {}

export type Choice = { label: string, action: string }
export type Dialog = { name: string, role: string?, lines: { string }, choices: { Choice } }

export type Handle = {
	open: (dialog: Dialog, focus: BasePart?, onChoice: (choice: Choice) -> ()) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	onClosed: (callback: () -> ()) -> (),
}

local BOX_POS = Vector2.new(340, 800)
local BOX_SIZE = Vector2.new(1240, 230)
local CHOICE_X = 1180
local CHOICE_BOTTOM = 714 -- haut du dernier choix
local CHOICE_PITCH = 76

function NpcDialogue.mount(playerGui: PlayerGui): Handle
	local gui = Instance.new("ScreenGui")
	gui.Name = "NpcDialogue"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 45
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui
	local design = S.canvas(gui)

	local box = S.panel(design, "dlg_box", BOX_POS, BOX_SIZE, 2)
	box.Name = "Box"
	local nameLabel =
		S.text(box, "", Vector2.new(65, 10), Vector2.new(300, 48), Theme.Font.title, 34, Theme.Color.night)
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.ZIndex = 4
	local body =
		S.text(box, "", Vector2.new(50, 82), Vector2.new(1080, 110), Theme.Font.body, 32, Theme.Color.white)
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.ZIndex = 4
	local arrow = S.text(
		box,
		"▼",
		Vector2.new(1160, 178),
		Vector2.new(40, 36),
		Theme.Font.ui,
		28,
		Theme.Color.white,
		Enum.TextXAlignment.Center
	)
	arrow.ZIndex = 4
	arrow.Visible = false
	-- Zone de tap sur toute la boîte.
	local tap = Instance.new("TextButton")
	tap.Name = "Tap"
	tap.Text = ""
	tap.BackgroundTransparency = 1
	tap.Size = UDim2.fromScale(1, 1)
	tap.ZIndex = 8
	tap.Parent = box
	local choicesLayer = Instance.new("Frame")
	choicesLayer.Name = "Choices"
	choicesLayer.BackgroundTransparency = 1
	choicesLayer.Size = UDim2.fromScale(1, 1)
	choicesLayer.Parent = design

	local current: Dialog? = nil
	local lineIndex = 1
	local lineDone = false
	local session = 0 -- invalide les écritures en cours à chaque nouvelle réplique
	local choiceCallback: ((Choice) -> ())? = nil
	local closedCallback: (() -> ())? = nil
	local choiceButtons: { ImageButton } = {}
	local selected = 1
	local blinkTween: Tween? = nil
	local camera = workspace.CurrentCamera
	local savedType: Enum.CameraType? = nil
	local savedCFrame: CFrame? = nil
	local savedFov: number? = nil
	local open = false

	local function paintChoices()
		for index, button in choiceButtons do
			S.apply(button, if index == selected then "dlg_choice_sel" else "dlg_choice")
			local label = button:FindFirstChildOfClass("TextLabel")
			if label then
				label.TextColor3 = if index == selected then Theme.Color.night else Theme.Color.white
			end
		end
	end

	local function showChoices()
		choicesLayer:ClearAllChildren()
		table.clear(choiceButtons)
		local dialog = current
		if not dialog then
			return
		end
		local count = #dialog.choices
		selected = 1
		for index, choice in dialog.choices do
			local y = CHOICE_BOTTOM - (count - index) * CHOICE_PITCH
			local button = Instance.new("ImageButton")
			button.Name = "Choice_" .. index
			button.BackgroundTransparency = 1
			S.apply(button, "dlg_choice")
			button.Position = UDim2.fromOffset(CHOICE_X, y)
			button.Size = UDim2.fromOffset(420, 64)
			button.ZIndex = 6
			button.AutoButtonColor = false
			button.Parent = choicesLayer
			S.text(
				button,
				choice.label,
				Vector2.new(38, 0),
				Vector2.new(360, 60),
				Theme.Font.ui,
				26,
				Theme.Color.white,
				Enum.TextXAlignment.Left,
				7
			)
			button.MouseEnter:Connect(function()
				selected = index
				paintChoices()
			end)
			button.Activated:Connect(function()
				if choiceCallback and open then
					choiceCallback(choice)
				end
			end)
			table.insert(choiceButtons, button)
			-- Entrée en fondu, en cascade.
			button.ImageTransparency = 1
			Theme.tween(button, Theme.Tween.fade, { ImageTransparency = 0 })
		end
		paintChoices()
	end

	local function startLine()
		local dialog = current
		if not dialog then
			return
		end
		session += 1
		local mine = session
		local line = dialog.lines[lineIndex] or ""
		body.Text = line
		lineDone = false
		arrow.Visible = false
		choicesLayer:ClearAllChildren()
		table.clear(choiceButtons)
		local total = utf8.len(line) or #line
		body.MaxVisibleGraphemes = if Theme.reducedMotion then -1 else 0
		task.spawn(function()
			if not Theme.reducedMotion then
				local started = os.clock()
				while session == mine and open do
					local shown = math.floor((os.clock() - started) * Theme.TYPEWRITER_CPS)
					if shown >= total then
						break
					end
					body.MaxVisibleGraphemes = shown
					task.wait()
				end
			end
			if session ~= mine or not open then
				return
			end
			body.MaxVisibleGraphemes = -1
			lineDone = true
			if lineIndex < #dialog.lines then
				arrow.Visible = true
			else
				showChoices()
			end
		end)
	end

	local function advance()
		local dialog = current
		if not dialog or not open then
			return
		end
		if not lineDone then
			session += 1 -- coupe l'écriture, affiche tout
			body.MaxVisibleGraphemes = -1
			lineDone = true
			if lineIndex < #dialog.lines then
				arrow.Visible = true
			else
				showChoices()
			end
		elseif lineIndex < #dialog.lines then
			lineIndex += 1
			startLine()
		end
	end

	local function restoreCamera()
		if savedType == nil then
			return
		end
		local cam = camera
		local cameraType = savedType
		local cf = savedCFrame
		local fov = savedFov
		savedType, savedCFrame, savedFov = nil, nil, nil
		if cam and cf then
			local tween = Theme.tween(cam, Theme.Tween.dialogCamera, { CFrame = cf })
			if tween then
				-- Pas de Completed:Wait() seul : une tween annulée laissait la caméra bloquée en Scriptable (vu en test).
				task.wait(Theme.Tween.dialogCamera.Time + 0.05)
			end
			cam.CameraType = cameraType or Enum.CameraType.Custom
			if fov then
				cam.FieldOfView = fov
			end
		end
	end

	local function frame(focus: BasePart)
		camera = workspace.CurrentCamera
		local cam = camera
		if not cam or savedType ~= nil then
			return
		end
		savedType = cam.CameraType
		savedCFrame = cam.CFrame
		savedFov = cam.FieldOfView
		local head = focus.Position
		local forward = focus.CFrame.LookVector
		local right = focus.CFrame.RightVector
		local position = head + forward * 7 + Vector3.new(0, 0.6, 0) - right * 0.5
		local target = CFrame.lookAt(position, head + right * 2.2 + Vector3.new(0, -0.1, 0))
		cam.CameraType = Enum.CameraType.Scriptable
		Theme.tween(cam, Theme.Tween.dialogCamera, { CFrame = target })
	end

	local handle: Handle
	local function close()
		if not open then
			return
		end
		open = false
		session += 1
		current = nil
		choiceCallback = nil
		if blinkTween then
			blinkTween:Cancel()
			blinkTween = nil
		end
		choicesLayer:ClearAllChildren()
		table.clear(choiceButtons)
		gui.Enabled = false
		task.spawn(restoreCamera)
		local callback = closedCallback
		if callback then
			callback()
		end
	end

	handle = {
		open = function(dialog, focus, onChoice)
			current = dialog
			choiceCallback = onChoice
			lineIndex = 1
			nameLabel.Text = S.upper(dialog.name)
			if not open then
				open = true
				gui.Enabled = true
				box.Position = UDim2.fromOffset(BOX_POS.X, BOX_POS.Y + 300)
				Theme.tween(box, Theme.Tween.dialogBox, { Position = UDim2.fromOffset(BOX_POS.X, BOX_POS.Y) })
				if focus then
					frame(focus)
				end
				if not blinkTween and not Theme.reducedMotion then
					arrow.TextTransparency = 0
					blinkTween = Theme.tween(arrow, Theme.Tween.blink, { TextTransparency = 0.8 })
				end
			end
			startLine()
		end,
		close = close,
		isOpen = function()
			return open
		end,
		onClosed = function(callback)
			closedCallback = callback
		end,
	}

	tap.Activated:Connect(advance)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not open then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Escape or key == Enum.KeyCode.ButtonB then
			close()
		elseif processed then
			return
		elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.Space or key == Enum.KeyCode.ButtonA then
			if #choiceButtons > 0 and lineDone then
				local dialog = current
				local choice = if dialog then dialog.choices[selected] else nil
				if choice and choiceCallback then
					choiceCallback(choice)
				end
			else
				advance()
			end
		elseif key == Enum.KeyCode.Up or key == Enum.KeyCode.DPadUp then
			if #choiceButtons > 0 then
				selected = math.max(1, selected - 1)
				paintChoices()
			end
		elseif key == Enum.KeyCode.Down or key == Enum.KeyCode.DPadDown then
			if #choiceButtons > 0 then
				selected = math.min(#choiceButtons, selected + 1)
				paintChoices()
			end
		end
	end)
	Players.LocalPlayer:GetAttributeChangedSignal("Match3DActive"):Connect(function()
		if Players.LocalPlayer:GetAttribute("Match3DActive") == true then
			close()
		end
	end)
	return handle
end

return NpcDialogue
