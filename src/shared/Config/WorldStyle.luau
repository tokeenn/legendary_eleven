--!strict
-- Style « Arène » des textes posés dans le monde 3D par le serveur (bureau, stations du hub).
-- Le serveur n'a pas accès à `client/UI/Theme` : ce module en reprend les familles et couleurs utiles.
-- Garder ces valeurs alignées sur `Theme.Font` / `Theme.Color` (docs/design/ART_DIRECTION.md, v4).

local MONTSERRAT = "rbxasset://fonts/families/Montserrat.json"
local TITILLIUM = "rbxasset://fonts/families/TitilliumWeb.json"

local WorldStyle = {}

WorldStyle.Font = {
	-- Titres, noms, gros chiffres (900 italique, capitales).
	title = Font.new(MONTSERRAT, Enum.FontWeight.Heavy, Enum.FontStyle.Italic),
	-- Libellés, étiquettes (800 italique, capitales).
	label = Font.new(MONTSERRAT, Enum.FontWeight.ExtraBold, Enum.FontStyle.Italic),
	-- Texte courant (600 droit).
	body = Font.new(TITILLIUM, Enum.FontWeight.SemiBold),
}

WorldStyle.Color = {
	night = Color3.fromHex("0B1430"),
	nightLight = Color3.fromHex("14245A"),
	cyan = Color3.fromHex("2EE6FF"),
	orange = Color3.fromHex("FF8A1F"),
	white = Color3.fromHex("FFFFFF"),
	dim = Color3.fromHex("C9CFDA"),
}

return WorldStyle
