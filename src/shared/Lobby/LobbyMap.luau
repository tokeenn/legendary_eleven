--!strict
-- Profil d'ambiance du lobby de nuit « Place des Légendes » (LIVRAISON_LOBBY.md § Lighting).
-- Appliqué localement par ZoneLighting quand le joueur est au Field (le lobby) ; le collège des Tilleuls
-- (bureau, intro) garde l'éclairage de jour du serveur.

export type Profile = {
	LIGHTING: { [string]: any },
	ATMOSPHERE: { [string]: any },
	BLOOM: { [string]: any },
	COLOR: { [string]: any }?,
}

local LobbyMap = {}

LobbyMap.MAP_NAME = "Lobby"

LobbyMap.LIGHTING = {
	ClockTime = 0,
	Brightness = 1,
	-- Relevé (2026-12-03) : lumières du lobby atténuées, le personnage était une silhouette noire.
	Ambient = Color3.fromRGB(70, 78, 110),
	OutdoorAmbient = Color3.fromRGB(95, 102, 135),
	EnvironmentDiffuseScale = 0.45,
	EnvironmentSpecularScale = 0.2,
	GlobalShadows = true,
	ExposureCompensation = 0,
}

LobbyMap.ATMOSPHERE = {
	-- Brume du lobby (Design, [CR-DESIGN-MSG007] pt 6 : volume `Lobby_FogVolume` du Blender) : rend visibles les faisceaux.
	Density = 0.32,
	Haze = 1.6,
	Color = Color3.fromHex("C7D2FF"),
	Decay = Color3.fromHex("5A6A9E"),
	Glare = 0.2,
	Offset = 0.1,
}

LobbyMap.BLOOM = {
	Enabled = true,
	Intensity = 0.4,
	Size = 24,
	Threshold = 1,
}

LobbyMap.COLOR = {
	Enabled = true,
	Brightness = 0,
	Contrast = 0.05,
	Saturation = 0.1,
	TintColor = Color3.fromRGB(255, 255, 255),
}

return LobbyMap
