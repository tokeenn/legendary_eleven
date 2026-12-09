--!strict
-- Hub : chaque joueur a son bureau de coach, dans le collège des Tilleuls (aile ouest, 2e étage, ART-005 § 5) ;
-- tous les bureaux sont au même endroit et chaque client ne voit que le sien. Avatar assis, caméra gérée côté client.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Schools = require(Config:WaitForChild("Schools"))
local Surnames = require(Config:WaitForChild("Surnames"))
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))

local OfficeBuilder = require(script.Parent.Parent.Office.OfficeBuilder)
local OfficePlacement =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Office"):WaitForChild("OfficePlacement"))
local PlayerData = require(script.Parent.PlayerData)

local SLOT_SPACING = 600
local OFFICE_HEIGHT = 300
-- Bureaux loin de la carte du campus (≈ 5 000 studs de large une fois à l'échelle Roblox).
local OFFICE_DISTANCE = 12000

-- Un seul dossier « Offices » : le client le cherche par son nom. On supprime les doublons laissés dans la place
-- (sinon le client peut tomber sur un dossier vide et rester bloqué sur l'écran de chargement).
for _, stray in workspace:GetChildren() do
	if stray.Name == "Offices" then
		stray:Destroy()
	end
end
local folder = Instance.new("Folder")
folder.Name = "Offices"
folder.Parent = workspace

local offices: { [Player]: OfficeBuilder.Office } = {}
local slotOf: { [Player]: number } = {}
local usedSlots: { [number]: boolean } = {}

local OfficeService = {}

local function freeSlot(): number
	local slot = 1
	while usedSlots[slot] do
		slot += 1
	end
	usedSlots[slot] = true
	return slot
end

local function seat(player: Player, character: Model)
	local office = offices[player]
	if not office then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root or offices[player] ~= office then
		return
	end
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0 -- rester assis
	character:PivotTo(office.seat.CFrame * CFrame.new(0, 3, 0))
	task.wait() -- laisse la physique placer le personnage avant de l'asseoir
	if office.seat.Parent and humanoid.Parent then
		office.seat:Sit(humanoid)
	end
end

-- Ramène le joueur à son bureau (retour du terrain) : il se rassoit à son fauteuil.
function OfficeService.seatPlayer(player: Player)
	local character = player.Character
	if character then
		task.spawn(seat, player, character)
	end
end

-- Met à jour la plaque du bureau et le fanion (nom du coach, couleurs de l'école).
function OfficeService.refresh(player: Player)
	local office = offices[player]
	local data = PlayerData.get(player)
	if not office or not data then
		return
	end
	-- La plaque devant le bureau porte le nom du coach (créateur, 2026-12-02) ; le nom du club est sur l'écran du mur.
	local surname = Surnames.get(data.surnameId)
	office.nameplate.Text = ClubName.upper(
		("COACH %s %s"):format(data.firstName or "", if surname then surname.displayName else "")
	)
	office.nameplate.TextScaled = true -- retrouvé à false en Play (2026-12-02) : texte de 8 px illisible
	local school = Schools.get(data.schoolId)
	if school then
		office.pennant.Color = school.palette.primary
		office.nameplateAccent.BackgroundColor3 = school.palette.primary
		for _, neon in office.schoolNeons do
			neon.Color = school.palette.primary
		end
		local club = data.clubName
		office.clubLabel.Text = if type(club) == "string" and club ~= ""
			then ClubName.upper(club) -- ONBOARD-001 : nom choisi par le coach
			else ClubName.upper(school.clubName)
		office.clubLabel.TextColor3 = Color3.new(1, 1, 1) -- blanc : s'accorde au décor chaud du bureau v2
	end
end

-- Ambiance « nostalgique » : fin d'après-midi dorée, ombres longues et douces.
-- La technologie « Future », l'Atmosphere, le ciel, les nuages et le post-traitement sont réglés
-- dans la place (Lighting, Terrain) : la technologie d'éclairage n'est pas modifiable par script.
local function setupLighting()
	Lighting.ClockTime = 16.6
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 2.8
	Lighting.Ambient = Color3.fromRGB(78, 72, 82)
	Lighting.OutdoorAmbient = Color3.fromRGB(128, 118, 128)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 222, 180)
	Lighting.ColorShift_Bottom = Color3.fromRGB(70, 60, 80)
	Lighting.EnvironmentDiffuseScale = 0.7
	Lighting.EnvironmentSpecularScale = 0.55
	Lighting.ShadowSoftness = 0.25
	Lighting.GlobalShadows = true
	Lighting.ExposureCompensation = 0.1
end

function OfficeService.start()
	setupLighting()

	-- Carte de l'intro (importée depuis Blender) : toujours chargée chez tous les joueurs,
	-- même loin de leur bureau, pour que la caméra de l'intro la voie.
	local map = workspace:FindFirstChild("Tilleuls")
	if map and map:IsA("Model") then
		map.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end

	-- Bureau DANS le collège des Tilleuls (aile ouest, 2e étage ; ART-005 § 5) : tous les bureaux au même endroit,
	-- chaque client ne voit que le sien (OfficeView masque les autres bureaux et les autres coachs assis).
	-- Repli si la carte ou ses repères manquent : bureaux alignés loin de la carte.
	local schoolOrigin = OfficePlacement.origin(map)
	if not schoolOrigin then
		warn("[OfficeService] repères des Tilleuls introuvables : bureaux hors du collège (repli)")
	end

	local function onPlayerAdded(player: Player)
		local slot = freeSlot()
		slotOf[player] = slot
		local origin = schoolOrigin or CFrame.new(slot * SLOT_SPACING, OFFICE_HEIGHT, OFFICE_DISTANCE)
		local office = OfficeBuilder.build(origin, tostring(player.UserId))
		office.model.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
		office.model.Parent = folder
		office.model:AddPersistentPlayer(player)
		offices[player] = office
		player:SetAttribute("OfficeName", office.model.Name)
		player:SetAttribute("Location", "Office") -- le bureau est le point d'apparition

		player.CharacterAdded:Connect(function(character)
			-- Ailleurs qu'au bureau (terrain, Académie), c'est le client qui place le personnage.
			if player:GetAttribute("Location") == "Office" then
				seat(player, character)
			end
		end)
		if player.Character then
			task.spawn(seat, player, player.Character)
		end
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	PlayerData.onLoaded(function(player)
		OfficeService.refresh(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local office = offices[player]
		if office then
			office.model:Destroy()
		end
		offices[player] = nil
		local slot = slotOf[player]
		if slot then
			usedSlots[slot] = nil
		end
		slotOf[player] = nil
	end)
end

return OfficeService
