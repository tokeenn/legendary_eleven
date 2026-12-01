--!strict
-- Ambiance du bureau du coach (« loge du coach, soir de match », DA Gala) : lumière tamisée chaude,
-- contraste et saturation légèrement corrigés, bloom doux. Appliquée par ZoneLighting quand le joueur
-- est au bureau, rétablie en sortant.

local OfficeLighting = {}

OfficeLighting.LIGHTING = {
	ClockTime = 19, -- crépuscule : ciel bleu profond plutôt que noir absolu derrière la baie
	Brightness = 1.6,
	Ambient = Color3.fromRGB(80, 72, 64), -- bureau v2 (ART-005) : vrai bureau chaud, sans néons
	OutdoorAmbient = Color3.fromRGB(80, 80, 90),
	EnvironmentDiffuseScale = 0.35,
	EnvironmentSpecularScale = 0.5,
	ExposureCompensation = 0.1,
	ColorShift_Top = Color3.fromRGB(46, 30, 20),
	ColorShift_Bottom = Color3.new(0, 0, 0),
}

OfficeLighting.ATMOSPHERE = {
	Density = 0.2,
	Haze = 0.4,
	Color = Color3.fromRGB(40, 40, 52),
	Decay = Color3.fromRGB(10, 10, 20),
	Glare = 0,
	Offset = 0,
}

OfficeLighting.BLOOM = { Intensity = 0.4, Size = 20, Threshold = 1.5 }

-- Étalonnage (ColorCorrection) propre au bureau.
OfficeLighting.COLOR = {
	Brightness = 0,
	Contrast = 0.15,
	Saturation = -0.1,
	TintColor = Color3.fromRGB(255, 255, 255), -- bureau v2 : pas d'étalonnage teinté
}

return OfficeLighting
