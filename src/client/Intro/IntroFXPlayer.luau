--!strict
-- Rejoue les effets de l'intro Blender (éclairs, charge, étincelles, onde de choc, halo, rayons, lumière des portes)
-- sur les pièces importées avec la carte (dossier Tilleuls.IntroFX), image par image.
-- Recalage : chaque pièce a été importée telle qu'elle était à l'image FX_FRAME ; on garde son décalage
-- par rapport à la transformation de l'effet à cette image, puis on applique la transformation courante.

local IntroFX = require(script.Parent.IntroFX)

export type Controller = {
	update: (sample: number) -> (),
	stop: () -> (),
}

type Piece = {
	part: BasePart,
	original: CFrame,
	size0: Vector3,
	offset: CFrame,
	baseTransparency: number,
}

type Track = {
	effect: IntroFX.Effect,
	pieces: { Piece },
	exportScale: number,
	cursor: number,
}

local IntroFXPlayer = {}

local function cframeOf(values: { number }, first: number): CFrame
	local i = first
	return CFrame.new(
		values[i],
		values[i + 1],
		values[i + 2],
		values[i + 3],
		values[i + 4],
		values[i + 5],
		values[i + 6],
		values[i + 7],
		values[i + 8],
		values[i + 9],
		values[i + 10],
		values[i + 11]
	)
end

-- Transparence de base : cœur plein, lueur légère, voiles (onde, halo, rayons) translucides.
-- Les rayons des portes étaient une grande nappe Neon à 0,25 : on les rend très légers pour que la lumière
-- sorte progressivement de la porte sans former un mur bleu devant le terrain.
local function baseTransparencyOf(name: string): number
	if string.find(name, "__Glow", 1, true) then
		return 0.35
	elseif string.find(name, "__Core", 1, true) then
		return 0
	elseif name == "Door_Rays" then
		return 0.82
	elseif name == "Halo_Card" then
		return 0.55
	end
	return 0.1
end

-- `cameraFrames` : caméra recalée par échantillon ; `toWorld` : repère FBX → monde (carte recalée).
function IntroFXPlayer.prepare(
	map: Instance,
	cameraFrames: { CFrame },
	toWorld: (row: { number }, first: number?) -> CFrame,
	scale: number
): Controller?
	local folder = map:FindFirstChild("IntroFX")
	if not folder then
		return nil
	end

	local function worldOf(effect: IntroFX.Effect, values: { number }, first: number, sample: number): CFrame
		if effect.onCamera then
			local localCf = cframeOf(values, first)
			return cameraFrames[math.clamp(sample, 1, #cameraFrames)]
				* (CFrame.new(localCf.Position * scale) * localCf.Rotation)
		end
		return toWorld(values, first)
	end

	local tracks: { Track } = {}
	for _, effect in IntroFX.EFFECTS do
		local exportWorld = worldOf(effect, effect.export, 2, IntroFX.FX_SAMPLE)
		local pieces = {}
		for _, pieceName in effect.pieces do
			local part = folder:FindFirstChild(pieceName)
			if part and part:IsA("BasePart") then
				table.insert(pieces, {
					part = part,
					original = part.CFrame,
					size0 = part.Size,
					offset = exportWorld:Inverse() * part.CFrame,
					baseTransparency = baseTransparencyOf(pieceName),
				})
			end
		end
		if #pieces > 0 then
			table.insert(
				tracks,
				{ effect = effect, pieces = pieces, exportScale = effect.export[1], cursor = 1 }
			)
		end
	end

	-- Lumière des portes (rayons de l'intérieur de l'école)
	local lightAnchor = Instance.new("Part")
	lightAnchor.Name = "IntroDoorLight"
	lightAnchor.Anchored = true
	lightAnchor.CanCollide = false
	lightAnchor.CanQuery = false
	lightAnchor.CanTouch = false
	lightAnchor.Transparency = 1
	lightAnchor.Size = Vector3.new(0.2, 0.2, 0.2)
	local p = IntroFX.DOOR_LIGHT_POSITION
	lightAnchor.CFrame = toWorld({ p.X, p.Y, p.Z, 1, 0, 0, 0, 1, 0, 0, 0, 1 })
	lightAnchor.Parent = workspace
	local light = Instance.new("PointLight")
	light.Color = Color3.new(1, 0.96, 0.88)
	light.Range = 40
	light.Brightness = 0
	light.Shadows = false
	light.Parent = lightAnchor

	local function update(sample: number)
		local index = math.floor(sample)
		local alphaStep = sample - index
		for _, track in tracks do
			local keys = track.effect.keys
			-- Image-clé courante (les images-clés sont triées ; on avance un curseur).
			if keys[track.cursor] and keys[track.cursor][1] > index then
				track.cursor = 1
			end
			while keys[track.cursor + 1] and keys[track.cursor + 1][1] <= index do
				track.cursor += 1
			end
			local key = keys[track.cursor]
			if key == nil or key[2] == 0 then
				for _, piece in track.pieces do
					piece.part.Transparency = 1
				end
				continue
			end
			-- Interpolation vers l'image-clé suivante si elle suit immédiatement (mouvements continus).
			local nextKey = keys[track.cursor + 1]
			local world = worldOf(track.effect, key, 5, index)
			local opacity, size = key[3], key[4]
			if nextKey and nextKey[1] == index + 1 and nextKey[2] == 1 then
				world = world:Lerp(worldOf(track.effect, nextKey, 5, index + 1), alphaStep)
				opacity += (nextKey[3] - opacity) * alphaStep
				size += (nextKey[4] - size) * alphaStep
			end
			local ratio = if track.exportScale > 0 then size / track.exportScale else 1
			for _, piece in track.pieces do
				local offset = CFrame.new(piece.offset.Position * ratio) * piece.offset.Rotation
				piece.part.CFrame = world * offset
				piece.part.Size = piece.size0 * ratio
				piece.part.Transparency = piece.baseTransparency
					+ (1 - piece.baseTransparency) * (1 - opacity)
			end
		end
		local energy = IntroFX.DOOR_LIGHT[math.clamp(index, 1, #IntroFX.DOOR_LIGHT)] or 0
		light.Brightness = energy * 8
	end

	local function stop()
		for _, track in tracks do
			for _, piece in track.pieces do
				piece.part.CFrame = piece.original
				piece.part.Size = piece.size0
				piece.part.Transparency = 1
			end
		end
		lightAnchor:Destroy()
	end

	update(1)
	return { update = update, stop = stop }
end

return IntroFXPlayer
