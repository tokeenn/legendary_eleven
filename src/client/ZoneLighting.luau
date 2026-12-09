--!strict
-- Ambiance selon le lieu du joueur. Le serveur règle l'éclairage de jour (campus, bureau) ;
-- dans l'Académie d'élite (intérieur, nuit) et au Grand Stade National (fin de journée), le client applique
-- localement l'ambiance du lieu, puis rétablit exactement l'éclairage précédent en sortant.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AcademyMap = require(Shared:WaitForChild("Academy"):WaitForChild("AcademyMap"))
local StadiumMap = require(Shared:WaitForChild("Stadium"):WaitForChild("StadiumMap"))
local LobbyMap = require(Shared:WaitForChild("Lobby"):WaitForChild("LobbyMap"))
local NovaData = require(Shared:WaitForChild("Nova"):WaitForChild("NovaData"))
local VenueLights = require(Shared:WaitForChild("Config"):WaitForChild("VenueLights"))

export type Profile = {
	LIGHTING: { [string]: any },
	ATMOSPHERE: { [string]: any },
	BLOOM: { [string]: any },
	COLOR: { [string]: any }?,
}

-- Ambiance de chaque lieu (les autres lieux gardent l'éclairage du serveur).
local PROFILES: { [string]: Profile } = {
	Field = LobbyMap :: any, -- le Field est la Place des Légendes (lobby de nuit)
	Academy = AcademyMap :: any,
	Stadium = StadiumMap :: any,
	Nova = NovaData :: any,
	-- Office : plus de profil propre — le bureau est dans le collège, il garde le jour des Tilleuls (ART-005 § 5).
}
-- Stades de match du palier 1 (PortGris, RanchTornado, VilleNeon, Brumenoire) : une ambiance chacun, clé = id du stade
-- (MatchVenues.lighting). Générée depuis les *_lights.json de Design.
for id, venue in VenueLights.VENUES do
	PROFILES[id] = venue.profile
end

local player = Players.LocalPlayer

local ZoneLighting = {}

-- Propriétés sauvegardées puis rétablies pour chaque effet de Lighting.
local EFFECT_PROPS: { [string]: { string } } = {
	Atmosphere = { "Density", "Haze", "Color", "Decay", "Glare", "Offset" },
	BloomEffect = { "Enabled", "Intensity", "Size", "Threshold" },
	ColorCorrectionEffect = { "Enabled", "Brightness", "Contrast", "Saturation", "TintColor" },
	SunRaysEffect = { "Enabled" },
	DepthOfFieldEffect = { "Enabled" },
}

local saved: { [Instance]: { [string]: any } }? = nil
local created: { Instance } = {}
local grade: ColorCorrectionEffect? = nil

local function snapshot(instance: Instance, props: { string }): { [string]: any }
	local values = {}
	for _, prop in props do
		values[prop] = (instance :: any)[prop]
	end
	return values
end

local function effect(className: string): Instance
	local found = Lighting:FindFirstChildOfClass(className)
	if found then
		return found
	end
	local new = Instance.new(className)
	new.Parent = Lighting
	table.insert(created, new)
	return new
end

local function enterZone(profile: Profile)
	local store: { [Instance]: { [string]: any } } = {}
	local lightingProps = {}
	for prop in profile.LIGHTING do
		table.insert(lightingProps, prop)
	end
	store[Lighting] = snapshot(Lighting, lightingProps)
	for _, child in Lighting:GetChildren() do
		local props = EFFECT_PROPS[child.ClassName]
		if props then
			store[child] = snapshot(child, props)
		end
	end
	saved = store

	for prop, value in profile.LIGHTING do
		(Lighting :: any)[prop] = value
	end
	local atmosphere = effect("Atmosphere") :: any
	for prop, value in profile.ATMOSPHERE do
		atmosphere[prop] = value
	end
	local bloom = effect("BloomEffect") :: any
	bloom.Enabled = true
	for prop, value in profile.BLOOM do
		bloom[prop] = value
	end
	-- Couleurs neutres (pas de teinte) ; l'intro se sert de cet étalonnage pour l'obscurité du départ.
	for _, child in Lighting:GetChildren() do
		if
			child:IsA("ColorCorrectionEffect")
			or child:IsA("SunRaysEffect")
			or child:IsA("DepthOfFieldEffect")
		then
			child.Enabled = false
		end
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ZoneGrade"
	cc.Parent = Lighting
	if profile.COLOR then
		for prop, value in profile.COLOR do
			(cc :: any)[prop] = value
		end
	end
	table.insert(created, cc)
	grade = cc
end

local function leaveZone()
	local store = saved
	if not store then
		return
	end
	saved = nil
	grade = nil
	for _, instance in created do
		instance:Destroy()
	end
	table.clear(created)
	for instance, values in store do
		if instance.Parent or instance == Lighting then
			for prop, value in values do
				(instance :: any)[prop] = value
			end
		end
	end
end

local current: string? = nil

-- Étalonnage de l'Académie (luminosité de l'intro), nil hors de l'Académie.
function ZoneLighting.academyGrade(): ColorCorrectionEffect?
	return if current == "Academy" then grade else nil
end

-- Ambiance temporaire (cinématique) : appliquée par-dessus l'ambiance courante, puis tout est rétabli
-- à l'appel de la fonction renvoyée. Renvoie aussi l'étalonnage créé pour l'occasion.
function ZoneLighting.override(profile: Profile): (() -> (), ColorCorrectionEffect)
	local store: { [Instance]: { [string]: any } } = {}
	local props = {}
	for prop in profile.LIGHTING do
		table.insert(props, prop)
	end
	store[Lighting] = snapshot(Lighting, props)
	for _, child in Lighting:GetChildren() do
		local effectProps = EFFECT_PROPS[child.ClassName]
		if effectProps then
			store[child] = snapshot(child, effectProps)
		end
	end
	local made: { Instance } = {}
	local function find(className: string): Instance
		local found = Lighting:FindFirstChildOfClass(className)
		if found then
			return found
		end
		local new = Instance.new(className)
		new.Parent = Lighting
		table.insert(made, new)
		return new
	end
	for prop, value in profile.LIGHTING do
		(Lighting :: any)[prop] = value
	end
	local atmosphere = find("Atmosphere") :: any
	for prop, value in profile.ATMOSPHERE do
		atmosphere[prop] = value
	end
	local bloom = find("BloomEffect") :: any
	bloom.Enabled = true
	for prop, value in profile.BLOOM do
		bloom[prop] = value
	end
	for _, child in Lighting:GetChildren() do
		if
			child:IsA("ColorCorrectionEffect")
			or child:IsA("SunRaysEffect")
			or child:IsA("DepthOfFieldEffect")
		then
			child.Enabled = false
		end
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "CinematicGrade"
	cc.Parent = Lighting
	if profile.COLOR then
		for prop, value in profile.COLOR do
			(cc :: any)[prop] = value
		end
	end
	table.insert(made, cc)
	return function()
		for _, instance in made do
			instance:Destroy()
		end
		for instance, values in store do
			if instance.Parent or instance == Lighting then
				for prop, value in values do
					(instance :: any)[prop] = value
				end
			end
		end
	end,
		cc
end

function ZoneLighting.start()
	local function apply()
		-- Pendant un match 3D, l'ambiance est celle du stade, quel que soit le lieu de départ (lobby de nuit, bureau).
		local location = player:GetAttribute("MatchZone") or player:GetAttribute("Location")
		local zone = if type(location) == "string" and PROFILES[location] then location else nil
		if zone == current then
			return
		end
		leaveZone()
		current = zone
		if zone then
			enterZone(PROFILES[zone])
		end
	end
	player:GetAttributeChangedSignal("Location"):Connect(apply)
	player:GetAttributeChangedSignal("MatchZone"):Connect(apply)
	apply()
end

return ZoneLighting
