--!strict
-- Styles de jeu : pierre-feuille-ciseaux à 4.
-- Cycle : Power -> Technique -> Speed -> Mind -> Power (chaque style bat le suivant).
-- Les styles opposés (Power/Speed, Technique/Mind) sont neutres entre eux.

export type Style = "Power" | "Technique" | "Speed" | "Mind"

local Styles = {}

Styles.ORDER = { "Power", "Technique", "Speed", "Mind" } :: { Style }

Styles.DISPLAY_NAME = {
	Power = "Puissance",
	Technique = "Technique",
	Speed = "Vitesse",
	Mind = "Mental",
} :: { [Style]: string }

Styles.ADVANTAGE_MULTIPLIER = 1.25
Styles.DISADVANTAGE_MULTIPLIER = 0.8

local BEATS: { [Style]: Style } = {
	Power = "Technique",
	Technique = "Speed",
	Speed = "Mind",
	Mind = "Power",
}

-- Multiplicateur appliqué à une action de style `attacker` contre un adversaire de style `defender`.
function Styles.getMultiplier(attacker: Style, defender: Style): number
	if BEATS[attacker] == defender then
		return Styles.ADVANTAGE_MULTIPLIER
	elseif BEATS[defender] == attacker then
		return Styles.DISADVANTAGE_MULTIPLIER
	end
	return 1
end

return Styles
