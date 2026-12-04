--!strict
-- ADMIN-001 : panneau admin (F2). Le panneau n'est créé/ouvert que si le serveur pose IsAdmin ;
-- chaque action part vers AdminAction, qui revalide côté serveur.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Teams = require(Config:WaitForChild("Teams"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AdminAction = Remotes:WaitForChild("AdminAction") :: RemoteFunction
local AdminAnnounce = Remotes:WaitForChild("AdminAnnounce") :: RemoteEvent

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local color = Theme.Color
local font = Theme.Font
local player = Players.LocalPlayer

local AdminPanel = {}

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

function AdminPanel.mount(playerGui: PlayerGui)
	local gui = Instance.new("ScreenGui")
	gui.Name = "AdminPanel"
	gui.DisplayOrder = 90
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = playerGui

	local panel = frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(900, 560),
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.03,
	})
	C.corner(panel, 14)
	C.stroke(panel, color.rule, 1)

	local title = C.text({
		text = "ADMIN — LE ONZE LÉGENDAIRE",
		font = font.display,
		size = 20,
		color = color.white,
		parent = panel,
	})
	title.Position = UDim2.fromOffset(20, 12)
	title.Size = UDim2.fromOffset(500, 26)
	local status = C.text({
		text = "",
		font = font.typewriter,
		size = 11,
		color = color.dim,
		parent = panel,
	})
	status.Position = UDim2.fromOffset(20, 38)
	status.Size = UDim2.fromOffset(700, 18)

	local close = C.button(panel, "FERMER (F2)", color.nightLight, 28)
	local closeHolder = close.Parent :: Frame
	closeHolder.AnchorPoint = Vector2.new(1, 0)
	closeHolder.Position = UDim2.new(1, -16, 0, 12)
	closeHolder.Size = UDim2.fromOffset(130, 28)
	close.Activated:Connect(function()
		gui.Enabled = false
	end)

	local tabsBar = frame(panel, {
		Position = UDim2.fromOffset(16, 64),
		Size = UDim2.new(1, -32, 0, 34),
		BackgroundTransparency = 1,
	})
	local tabs = { "Lieux", "Profil", "Recrutement", "Match", "Serveur" }
	local contents: { [string]: Frame } = {}
	local tabButtons: { [string]: TextButton } = {}
	local content = frame(panel, {
		Position = UDim2.fromOffset(16, 106),
		Size = UDim2.new(1, -32, 1, -122),
		BackgroundColor3 = color.nightLight,
		BackgroundTransparency = 0.25,
	})
	C.corner(content, 10)

	local function selectTab(id: string)
		for name, tabContent in contents do
			tabContent.Visible = name == id
		end
		for name, button in tabButtons do
			button.BackgroundColor3 = if name == id then color.cyan else color.nightLight
		end
	end

	local x = 0
	for _, id in tabs do
		local b = C.button(tabsBar, id, color.nightLight, 34)
		local holder = b.Parent :: Frame
		holder.Position = UDim2.fromOffset(x, 0)
		holder.Size = UDim2.fromOffset(150, 34)
		x += 158
		tabButtons[id] = b
		b.Activated:Connect(function()
			selectTab(id)
		end)
		local page = frame(content, {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
		})
		contents[id] = page
	end

	local function setStatus(text: string)
		status.Text = text
	end

	local function invoke(action: string, payload: { [string]: any }?)
		local ok, result = pcall(function()
			return AdminAction:InvokeServer(action, payload or {})
		end)
		if not ok then
			setStatus("Erreur réseau : " .. action)
			return nil
		end
		if type(result) == "table" and result.ok then
			setStatus(("%s : OK"):format(action))
			if result.destination and player.Character then
				local character = player.Character
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.Sit = false
				end
				character:PivotTo(result.destination)
			end
			return result
		end
		local errorText = if type(result) == "table" then tostring(result.error) else "echec"
		setStatus(("%s : %s"):format(action, errorText))
		return nil
	end

	local function addField(parent: Frame, label: string, order: number): TextBox
		local field = Instance.new("TextBox")
		field.BackgroundColor3 = color.night
		field.TextColor3 = color.white
		field.PlaceholderText = label
		field.FontFace = font.ui
		field.TextSize = 14
		field.Size = UDim2.fromOffset(220, 30)
		field.Position = UDim2.fromOffset(16, 12 + order * 40)
		field.Parent = parent
		C.corner(field, 6)
		return field
	end

	local function addButton(parent: Frame, label: string, order: number, onClick: () -> ()): TextButton
		local b = C.button(parent, label, color.nightLight, 30)
		local holder = b.Parent :: Frame
		holder.Position = UDim2.fromOffset(260, 12 + order * 40)
		holder.Size = UDim2.fromOffset(220, 30)
		b.Activated:Connect(onClick)
		return b
	end

	-- Lieux
	local lieux = contents.Lieux :: Frame
	local destinations = {
		{ "Bureau", "office" },
		{ "Collège (Tilleuls)", "college" },
		{ "Place des Légendes", "lobby" },
		{ "Académie d'Élite", "elite" },
		{ "Stade National", "stade" },
		{ "Stade Nova", "nova" },
	}
	for index, entry in destinations do
		local b = C.button(lieux, entry[1] .. " — PARTIR", color.nightLight, 30)
		local holder = b.Parent :: Frame
		holder.Position = UDim2.fromOffset(16, 12 + (index - 1) * 38)
		holder.Size = UDim2.fromOffset(340, 30)
		b.Activated:Connect(function()
			invoke("teleport", { pinId = entry[2] })
		end)
	end

	-- Profil
	local profil = contents.Profil :: Frame
	local amount = addField(profil, "montant", 0)
	addButton(profil, "+ Prestige", 0, function()
		invoke("addCurrency", { kind = "prestige", amount = tonumber(amount.Text) or 0 })
	end)
	addButton(profil, "+ Notoriété", 1, function()
		invoke("addCurrency", { kind = "notoriety", amount = tonumber(amount.Text) or 0 })
	end)
	addButton(profil, "+ Insignes", 2, function()
		invoke("addCurrency", { kind = "insignes", amount = tonumber(amount.Text) or 0 })
	end)
	local teamLevel = addField(profil, "niveau (1-99)", 3)
	addButton(profil, "Niveau de toute l'équipe", 3, function()
		invoke("teamLevel", { level = tonumber(teamLevel.Text) or 1 })
	end)
	addButton(profil, "Débloquer toutes les histoires", 4, function()
		invoke("unlockStory")
	end)
	addButton(profil, "Tuto : étape 0", 5, function()
		invoke("tutorial", { step = 0 })
	end)
	addButton(profil, "Rejouer l'intro", 6, function()
		invoke("intro")
	end)
	local resetArmed = false
	addButton(profil, "Réinitialiser mon profil", 7, function()
		if resetArmed then
			invoke("reset")
			resetArmed = false
		else
			resetArmed = true
			setStatus("Réinitialisation : clique encore pour confirmer")
		end
	end)

	-- Recrutement
	local recrutement = contents.Recrutement :: Frame
	local playerId = addField(recrutement, "id du joueur (PlayerCatalog)", 0)
	addButton(recrutement, "Donner ce joueur", 0, function()
		invoke("grantPlayer", { playerId = playerId.Text })
	end)

	-- Match
	local match = contents.Match :: Frame
	for index, team in Teams.ARC_1 do
		if index > 8 then
			break
		end
		local b = C.button(match, team.displayName, color.nightLight, 26)
		local holder = b.Parent :: Frame
		holder.Position = UDim2.fromOffset(16, 10 + (index - 1) * 34)
		holder.Size = UDim2.fromOffset(300, 26)
		b.Activated:Connect(function()
			invoke("matchTeam", { teamId = team.id })
			setStatus("Équipe forcée : " .. team.displayName .. " (HISTOIRE ensuite)")
		end)
	end
	local endMatch = C.button(match, "FORCER LA FIN DU MATCH", color.red, 30)
	local endHolder = endMatch.Parent :: Frame
	endHolder.Position = UDim2.fromOffset(340, 10)
	endHolder.Size = UDim2.fromOffset(260, 30)
	endMatch.Activated:Connect(function()
		invoke("forceEnd")
	end)

	-- Serveur
	local serveur = contents.Serveur :: Frame
	local announce = addField(serveur, "annonce à tous", 0)
	addButton(serveur, "Envoyer l'annonce", 0, function()
		invoke("announce", { text = announce.Text })
	end)
	local clock = addField(serveur, "heure (0-24)", 1)
	addButton(serveur, "Régler l'horloge", 1, function()
		invoke("clock", { time = tonumber(clock.Text) or 12 })
	end)
	local listLabel = C.text({
		text = "",
		font = font.typewriter,
		size = 12,
		color = color.white,
		parent = serveur,
	})
	listLabel.Position = UDim2.fromOffset(16, 110)
	listLabel.Size = UDim2.fromOffset(600, 160)
	listLabel.TextYAlignment = Enum.TextYAlignment.Top
	local refresh = C.button(serveur, "Actualiser les joueurs", color.nightLight, 30)
	local refreshHolder = refresh.Parent :: Frame
	refreshHolder.Position = UDim2.fromOffset(16, 78)
	refreshHolder.Size = UDim2.fromOffset(260, 30)
	refresh.Activated:Connect(function()
		local result = invoke("players")
		if result and type(result.players) == "table" then
			local lines = {}
			for _, entry in result.players do
				table.insert(lines, ("%s (niv. %d)"):format(entry.name, entry.level))
			end
			listLabel.Text = table.concat(lines, "\n")
		end
	end)

	selectTab("Lieux")

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.F2 and player:GetAttribute("IsAdmin") == true then
			gui.Enabled = not gui.Enabled
		end
	end)

	AdminAnnounce.OnClientEvent:Connect(function(text: string)
		local banner = frame(playerGui, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.08),
			Size = UDim2.fromOffset(720, 52),
			BackgroundColor3 = color.night,
			BackgroundTransparency = 0.05,
		})
		C.corner(banner, 10)
		C.stroke(banner, color.orange, 2)
		local label = C.text({
			text = "ADMIN : " .. text,
			font = font.uiBold,
			size = 16,
			color = color.white,
			align = Enum.TextXAlignment.Center,
			parent = banner,
		})
		label.Size = UDim2.fromScale(1, 1)
		label.TextYAlignment = Enum.TextYAlignment.Center
		task.delay(6, function()
			banner:Destroy()
		end)
	end)
end

return AdminPanel
