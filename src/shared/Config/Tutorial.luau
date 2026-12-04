--!strict
-- Tutoriel de première session : la manager du club guide le coach, une étape à la fois.
-- Déroulé : bureau (accueil, fiche du coach) → terrain (invocation, effectif) → visite des pôles et du bus.
-- (Premier match retiré tant que le système de match n'est pas prêt — décision du créateur, 2026-12-01.)
-- `target` = ce que la flèche (bouton du HUD) ou le repère flottant (station du terrain) désigne ;
-- `advance` = ce qui termine l'étape. Personnage original (archétype générique de la manager d'équipe).

export type Target =
	"coach"
	| "squad"
	| "field"
	| "office"
	| "station:invocation"
	| "station:match"
	| "station:training"
	| "station:tactics"
	| "station:bus"
export type Advance = "next" | "coachOpened" | "squadOpened" | "fieldReached" | "recruited" | "matchWon"

export type Step = {
	id: string,
	text: string, -- %s = prénom du coach
	target: Target?,
	advance: Advance,
}

local Tutorial = {}

Tutorial.SPEAKER = "LINA"
Tutorial.SPEAKER_ROLE = "Manager du club"

Tutorial.STEPS = {
	{
		id = "welcome",
		text = "Bienvenue, coach %s ! Je suis Lina, ta manager.",
		advance = "next",
	},
	{
		id = "coach",
		text = "Ouvre ta fiche COACH.",
		target = "coach",
		advance = "coachOpened",
	},
	{
		id = "field",
		text = "Va au TERRAIN.",
		target = "field",
		advance = "fieldReached",
	},
	{
		id = "invocation",
		text = "Rejoins le pôle INVOCATION et recrute.",
		target = "station:invocation",
		advance = "recruited",
	},
	{
		id = "squad",
		text = "Ouvre EFFECTIF.",
		target = "squad",
		advance = "squadOpened",
	},
	-- Visite des lieux (décision du créateur, 2026-12-01) : tant que le système de match n'est pas prêt, le tutoriel
	-- présente seulement les fonctionnalités et les lieux, sans faire jouer de match. Pour remettre le premier match :
	-- une étape d'id "match" (le serveur la reconnaît : adversaire faible) avec advance = "matchWon".
	{
		id = "tour_match",
		text = "Le pôle MATCH arrive bientôt.",
		target = "station:match",
		advance = "next",
	},
	{
		id = "tour_training",
		text = "Ici, tes joueurs s'entraînent.",
		target = "station:training",
		advance = "next",
	},
	{
		id = "tour_tactics",
		text = "Pôle TACTIQUES : formations et tactiques.",
		target = "station:tactics",
		advance = "next",
	},
	{
		id = "tour_bus",
		text = "Le BUS mène à l'Académie et au Stade.",
		target = "station:bus",
		advance = "next",
	},
	{
		id = "tour_end",
		text = "Prestige : boutique. Notoriété : recrues. À toi !",
		advance = "next",
	},
} :: { Step }

function Tutorial.get(index: number): Step?
	return Tutorial.STEPS[index]
end

-- Une cible de station du terrain (« station:<id> ») ; nil pour un bouton du HUD.
function Tutorial.stationOf(target: Target?): string?
	if target and string.sub(target, 1, 8) == "station:" then
		return string.sub(target, 9)
	end
	return nil
end

return Tutorial
