--!strict
-- TRAIN-001 : joueurs animés des 7 ateliers des Tilleuls (côté client uniquement).
-- • Un mannequin R15 par atelier (gabarit ReplicatedStorage.MatchRigs.R15, MatchRigService), habillé à la couleur
--   de la stat, qui joue en boucle l'animation de l'atelier (Config/TrainAnims) et l'animation de réussite.
-- • Étiquette au-dessus : nom de l'atelier + joueur en séance et temps restant (profil.TRAIN-001.training).
-- • Cachés (dossier détaché) tant que la demi-finale n'est pas passée : attribut AteliersOpen posé par QuestService.
-- • Les mannequins ne sont créés que si la carte des Tilleuls est là ; les animations tournent quand le joueur
--   est au collège (Location = "College").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local PlayerStats = require(Config:WaitForChild("PlayerStats"))
local ClubName = require(Shared:WaitForChild("ClubName"))
local TrainAnims = require(Config:WaitForChild("TrainAnims"))
local TrainingDrills = require(Config:WaitForChild("TrainingDrills"))

local MatchAnimator = require(script.Parent.Parent:WaitForChild("Match"):WaitForChild("MatchAnimator"))
local MatchRig = require(script.Parent.Parent:WaitForChild("Match"):WaitForChild("MatchRig"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local player = Players.LocalPlayer
local color = Theme.Color

local UPDATE_EVERY = 0.5
local ANIMATION_RADIUS = 260 -- studs : au-delà, les boucles sont coupées

type Entity = {
	drill: TrainingDrills.Drill,
	model: Model,
	anim: MatchAnimator.MatchAnimator?,
	track: AnimationTrack?,
	status: TextLabel,
	sub: TextLabel,
	celebrating: boolean,
	playing: boolean,
}

local TrainingNPCs = {}

local entities: { [string]: Entity } = {}
local builtFor: Instance? = nil
local folder: Folder? = nil
local profile: any = nil
local rosterNames: { [string]: string } = {}

local function formatTime(seconds: number): string
	local total = math.max(0, math.floor(seconds + 0.5))
	return ("%02d:%02d"):format(total // 60, total % 60)
end

local function rootHeight(model: Model, root: BasePart): number
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		return humanoid.HipHeight + root.Size.Y / 2
	end
	return 3
end

local function makeEntity(drill: TrainingDrills.Drill, cframe: CFrame, parent: Folder): Entity?
	local model = MatchRig.build(
		{ shirt = drill.color, shorts = Color3.fromHex("101A33") },
		"TrainNPC_" .. drill.id,
		TrainAnims.RIG
	)
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return nil
	end
	model.Parent = parent
	local position = cframe.Position + Vector3.new(0, rootHeight(model, root), 0)
	root.CFrame = CFrame.lookAt(position, position + cframe.LookVector)

	local head = model:FindFirstChild("Head")
	local anchor: BasePart = if head and head:IsA("BasePart") then head :: BasePart else root

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TrainName"
	billboard.Size = UDim2.fromOffset(210, 46)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0)
	billboard.AlwaysOnTop = false -- plus visibles à travers les murs du bureau
	billboard.MaxDistance = 70
	billboard.Parent = anchor

	local status = Instance.new("TextLabel")
	status.BackgroundTransparency = 1
	status.Size = UDim2.new(1, 0, 0, 24)
	status.FontFace = Theme.Font.world
	status.TextScaled = true
	status.TextColor3 = drill.color
	status.TextStrokeColor3 = color.night
	status.TextStrokeTransparency = 0.1
	status.Text = "ATELIER · " .. ClubName.upper(PlayerStats.DISPLAY_NAME[drill.stat])
	status.Parent = billboard

	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(0, 23)
	sub.Size = UDim2.new(1, 0, 0, 20)
	sub.FontFace = Theme.Font.ui
	sub.TextScaled = true
	sub.TextColor3 = color.dim
	sub.TextStrokeColor3 = color.night
	sub.TextStrokeTransparency = 0.2
	sub.Text = "ATELIER LIBRE"
	sub.Parent = billboard

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local anim: MatchAnimator.MatchAnimator? = nil
	local track: AnimationTrack? = nil
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		anim = MatchAnimator.new(model, TrainAnims, "TrainAnims")
		track = anim.play(drill.animation)
	end

	return {
		drill = drill,
		model = model,
		anim = anim,
		track = track,
		status = status,
		sub = sub,
		celebrating = false,
		playing = track ~= nil and track.IsPlaying == true,
	}
end

local function rebuild()
	local map = workspace:FindFirstChild(TrainingDrills.MAP_NAME)
	if not map or map == builtFor then
		return
	end
	local previous = folder
	if previous then
		previous:Destroy()
	end
	table.clear(entities)
	folder = Instance.new("Folder")
	folder.Name = "TrainingNPCs_Client"
	folder.Parent = workspace
	builtFor = map

	for _, drill in TrainingDrills.LIST do
		local cframe = TrainingDrills.worldCFrame(drill)
		if cframe then
			local entity = makeEntity(drill, cframe, folder)
			if entity then
				entities[drill.id] = entity
			end
		end
	end
end

-- Coupe / relance les boucles selon le lieu (économie : rien ne tourne hors du collège).
local function setPlaying(entity: Entity, playing: boolean)
	if entity.playing == playing then
		return
	end
	entity.playing = playing
	if entity.celebrating or not entity.track then
		return
	end
	if playing then
		if not entity.track.IsPlaying then
			entity.track:Play(0.2, 1, 1)
		end
	elseif entity.track.IsPlaying then
		entity.track:Stop(0.2)
	end
end

function TrainingNPCs.setProfile(value: any)
	profile = value
end

-- `list` = retour de Remotes.GetRoster (uid, playerId, ...) : noms affichés au-dessus des ateliers.
function TrainingNPCs.setRoster(list: { any })
	table.clear(rosterNames)
	for _, raw in list do
		if type(raw) == "table" and type(raw.uid) == "string" then
			local def = PlayerCatalog.get(raw.playerId)
			rosterNames[raw.uid] = if def then def.displayName else "JOUEUR"
		end
	end
end

-- Animation de réussite quand une séance se termine (Remotes.TrainingDone).
function TrainingNPCs.celebrate(drillId: string)
	local entity = entities[drillId]
	if not entity or not entity.anim or entity.celebrating then
		return
	end
	entity.celebrating = true
	if entity.track and entity.track.IsPlaying then
		entity.track:Stop(0.15)
	end
	entity.anim.play(entity.drill.success, 0.1, 1)
	local duration = TrainAnims.BY_ID[entity.drill.success]
	local waitTime = if duration then duration.duration else 1.2
	task.delay(waitTime + 0.15, function()
		entity.celebrating = false
		if entity.track and entity.playing and not entity.track.IsPlaying then
			entity.track:Play(0.2, 1, 1)
		end
	end)
end

function TrainingNPCs.start()
	task.spawn(function()
		while true do
			task.wait(UPDATE_EVERY)
			rebuild()
			if next(entities) == nil then
				continue
			end

			-- Les 7 ateliers n'existent pas avant la demi-finale : on détache les mannequins et on coupe les boucles.
			local open = player:GetAttribute("AteliersOpen") == true
			local holder = folder
			if holder then
				holder.Parent = if open then workspace else nil
			end
			if not open then
				for _, entity in entities do
					setPlaying(entity, false)
				end
				continue
			end

			local character = player.Character
			local found = if character then character:FindFirstChild("HumanoidRootPart") else nil
			local root: BasePart? = if found and found:IsA("BasePart") then found :: BasePart else nil
			local atCollege = player:GetAttribute("Location") == "College"
			local closeEnough = true
			if root then
				closeEnough = false
				for _, entity in entities do
					local offset = root.Position - entity.model:GetPivot().Position
					if Vector3.new(offset.X, 0, offset.Z).Magnitude <= ANIMATION_RADIUS then
						closeEnough = true
						break
					end
				end
			end
			local active = atCollege and closeEnough
			-- Étiquettes seulement sur le terrain du collège (le bureau est dans le même bâtiment).
			for _, entity in entities do
				local tag = entity.model:FindFirstChild("TrainName", true)
				if tag and tag:IsA("BillboardGui") then
					tag.Enabled = atCollege
				end
			end

			local now = workspace:GetServerTimeNow()
			local sessions = if type(profile) == "table" and type(profile.training) == "table"
				then profile.training
				else {}
			local byDrill: { [string]: any } = {}
			for _, session in sessions do
				if type(session) == "table" and type(session.drillId) == "string" then
					byDrill[session.drillId] = session
				end
			end

			for drillId, entity in entities do
				setPlaying(entity, active)
				local session = byDrill[drillId]
				if session then
					local name = rosterNames[session.uid] or "ENTRAÎNEMENT"
					local remaining = (tonumber(session.endsAt) or now) - now
					entity.sub.Text = ClubName.upper(name) .. " · " .. formatTime(remaining)
					entity.sub.TextColor3 = entity.drill.color
				else
					entity.sub.Text = "ATELIER LIBRE"
					entity.sub.TextColor3 = color.dim
				end
			end
		end
	end)
end

return TrainingNPCs
