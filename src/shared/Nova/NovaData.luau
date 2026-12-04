--!strict
-- Ambiance du Stade Invasion Nova (MATCH-LOOP), d'après l'ambiance de `nova.json` :
-- nuit violette, brume basse. Utilisée par ZoneLighting quand le joueur est au Stade Nova.

local NovaData = {}

NovaData.LIGHTING = {
	ClockTime = 0,
	Brightness = 1,
	Ambient = Color3.fromHex("1A1030"),
	OutdoorAmbient = Color3.fromHex("2A1848"),
	ExposureCompensation = 0,
}

NovaData.ATMOSPHERE = {
	Density = 0.38,
	Offset = 0,
	Color = Color3.fromHex("6A4AA8"),
	Decay = Color3.fromHex("2A1440"),
	Glare = 0.4,
	Haze = 2.2,
}

NovaData.BLOOM = {
	Enabled = true,
	Intensity = 0.35,
	Size = 18,
	Threshold = 1.1,
}

return NovaData
