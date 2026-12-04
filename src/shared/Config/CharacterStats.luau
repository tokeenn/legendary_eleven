--!strict
-- GÉNÉRÉ par tools/gen_character_stats.js depuis assets/data/ie_stats.example.json — ne pas modifier à la main.
-- Plafonds de stats, PE (FP) et PT (TP) au niveau 99, par personnage (DATA-002).
-- EXAMPLE = true : données d'exemple, jamais présentées comme les vraies valeurs des jeux.
-- Les entrées d'exemple ne sont utilisées qu'en Studio avec Workspace.DevExampleStats = true, pour tester
-- le format ; en jeu et par défaut en Studio, elles sont ignorées.

local RunService = game:GetService("RunService")
local PlayerStats = require(script.Parent.PlayerStats)

export type Entry = {
	cap: PlayerStats.StatBlock?,
	maxFp: number?,
	maxTp: number?,
	game: string,
	example: boolean,
}

local CharacterStats = {}

CharacterStats.SOURCE = "assets/data/ie_stats.example.json"
CharacterStats.EXAMPLE = true

CharacterStats.BY_ID = {
	kaito_brasier = {
		cap = { kick = 70, body = 95, control = 65, guard = 130, speed = 75, stamina = 105, guts = 110 },
		maxFp = 120,
		maxTp = 80,
		game = "EXEMPLE",
		example = true,
	},
	ren_aiza = {
		cap = { kick = 125, body = 80, control = 100, guard = 60, speed = 115, stamina = 85, guts = 90 },
		maxFp = 110,
		maxTp = 95,
		game = "EXEMPLE",
		example = true,
	},
} :: { [string]: Entry }

function CharacterStats.get(id: unknown): Entry?
	if type(id) ~= "string" then
		return nil
	end
	if
		CharacterStats.EXAMPLE
		and not (RunService:IsStudio() and workspace:GetAttribute("DevExampleStats") == true)
	then
		return nil
	end
	return CharacterStats.BY_ID[id]
end

return CharacterStats
