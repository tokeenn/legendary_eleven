--!strict
-- Mannequin du match en 3D (MATCH-001), indépendant du gabarit : clone du R6 ou du R15 standard fourni par le serveur
-- (MatchRigService), habillé aux couleurs de l'équipe ; repli sur un R6 construit à la main (Motor6D standard, mêmes
-- noms que les Poses). Construit côté client (non répliqué), racine ancrée : MatchView le déplace, l'Animator anime.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Couleurs de repli + gabarits Roblox Shirt / Pants (Config/Kits ; "" ou nil = couleurs seules).
export type Kit = {
	shirt: Color3,
	shorts: Color3,
	skin: Color3?,
	shirtTemplate: string?,
	pantsTemplate: string?,
}

local MatchRig = {}

local DEFAULT_SKIN = Color3.fromRGB(234, 184, 146)
local HALF_PI = math.pi / 2

local function part(model: Model, name: string, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Parent = model
	return p
end

local function motor(parent: BasePart, name: string, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame)
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = parent
end

-- Couleurs par nom de pièce (R6 et R15) : haut = maillot, bas = short, mains / tête = peau, pieds = chaussures.
local SHIRT = {
	Torso = true,
	UpperTorso = true,
	["Left Arm"] = true,
	["Right Arm"] = true,
	LeftUpperArm = true,
	RightUpperArm = true,
	LeftLowerArm = true,
	RightLowerArm = true,
}
local SHORTS = {
	LowerTorso = true,
	["Left Leg"] = true,
	["Right Leg"] = true,
	LeftUpperLeg = true,
	RightUpperLeg = true,
	LeftLowerLeg = true,
	RightLowerLeg = true,
}
local BOOTS = { LeftFoot = true, RightFoot = true }
local BOOT_COLOR = Color3.fromRGB(25, 25, 30)

-- Clone le gabarit fourni par le serveur (ReplicatedStorage.MatchRigs.<R6|R15>, MatchRigService) et l'habille.
local function fromTemplate(kit: Kit, name: string?, rig: string): Model?
	-- Attendre le gabarit (créé par le serveur au démarrage) au lieu de retomber en silence sur un R6 fait main :
	-- les animations du match sont toutes en R15 et ne jouent pas sur un R6.
	local folder = ReplicatedStorage:FindFirstChild("MatchRigs")
		or ReplicatedStorage:WaitForChild("MatchRigs", 10)
	local template = folder and (folder:FindFirstChild(rig) or folder:WaitForChild(rig, 5))
	if not (template and template:IsA("Model")) then
		return nil
	end
	local model = template:Clone()
	model.Name = name or "MatchPlayer"
	local skin = kit.skin or DEFAULT_SKIN
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			if d.Name == "HumanoidRootPart" then
				d.Anchored = true
				d.Transparency = 1
			elseif SHIRT[d.Name] then
				d.Color = kit.shirt
			elseif SHORTS[d.Name] then
				d.Color = kit.shorts
			elseif BOOTS[d.Name] then
				d.Color = BOOT_COLOR
			else
				d.Color = skin -- tête, mains
			end
		elseif d:IsA("Accessory") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
			d:Destroy()
		end
	end
	-- Vêtements du maillot (gabarits 585 × 559 livrés par Claude Desktop), par-dessus les couleurs.
	if kit.shirtTemplate and kit.shirtTemplate ~= "" then
		local shirt = Instance.new("Shirt")
		shirt.ShirtTemplate = kit.shirtTemplate
		shirt.Parent = model
	end
	if kit.pantsTemplate and kit.pantsTemplate ~= "" then
		local pants = Instance.new("Pants")
		pants.PantsTemplate = kit.pantsTemplate
		pants.Parent = model
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		if not humanoid:FindFirstChildOfClass("Animator") then
			Instance.new("Animator").Parent = humanoid
		end
	end
	model.PrimaryPart = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	return model
end

-- `rig` : gabarit voulu (Config/MatchAnims.RIG) ; repli sur un R6 construit à la main si le gabarit manque.
function MatchRig.build(kit: Kit, name: string?, rig: string?): Model
	local cloned = fromTemplate(kit, name, rig or "R6")
	if cloned then
		return cloned
	end
	warn(
		("[MatchRig] gabarit %s introuvable dans ReplicatedStorage.MatchRigs : repli R6 fait main, les animations R15 ne joueront PAS"):format(
			rig or "R6"
		)
	)
	local skin = kit.skin or DEFAULT_SKIN
	local model = Instance.new("Model")
	model.Name = name or "MatchPlayer"

	local root = part(model, "HumanoidRootPart", Vector3.new(2, 2, 1), skin)
	root.Transparency = 1
	root.Anchored = true
	local torso = part(model, "Torso", Vector3.new(2, 2, 1), kit.shirt)
	local head = part(model, "Head", Vector3.new(2, 1, 1), skin)
	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.Head
	headMesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	headMesh.Parent = head
	local leftArm = part(model, "Left Arm", Vector3.new(1, 2, 1), kit.shirt)
	local rightArm = part(model, "Right Arm", Vector3.new(1, 2, 1), kit.shirt)
	local leftLeg = part(model, "Left Leg", Vector3.new(1, 2, 1), kit.shorts)
	local rightLeg = part(model, "Right Leg", Vector3.new(1, 2, 1), kit.shorts)

	-- Articulations R6 standard (valeurs du rig R6 de Roblox).
	local rootC = CFrame.Angles(-HALF_PI, 0, math.pi)
	motor(root, "RootJoint", root, torso, rootC, rootC)
	motor(torso, "Neck", torso, head, CFrame.new(0, 1, 0) * rootC, CFrame.new(0, -0.5, 0) * rootC)
	motor(
		torso,
		"Right Shoulder",
		torso,
		rightArm,
		CFrame.new(1, 0.5, 0) * CFrame.Angles(0, HALF_PI, 0),
		CFrame.new(-0.5, 0.5, 0) * CFrame.Angles(0, HALF_PI, 0)
	)
	motor(
		torso,
		"Left Shoulder",
		torso,
		leftArm,
		CFrame.new(-1, 0.5, 0) * CFrame.Angles(0, -HALF_PI, 0),
		CFrame.new(0.5, 0.5, 0) * CFrame.Angles(0, -HALF_PI, 0)
	)
	motor(
		torso,
		"Right Hip",
		torso,
		rightLeg,
		CFrame.new(1, -1, 0) * CFrame.Angles(0, HALF_PI, 0),
		CFrame.new(0.5, 1, 0) * CFrame.Angles(0, HALF_PI, 0)
	)
	motor(
		torso,
		"Left Hip",
		torso,
		leftLeg,
		CFrame.new(-1, -1, 0) * CFrame.Angles(0, -HALF_PI, 0),
		CFrame.new(-0.5, 1, 0) * CFrame.Angles(0, -HALF_PI, 0)
	)

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model
	Instance.new("Animator").Parent = humanoid

	model.PrimaryPart = root
	return model
end

return MatchRig
