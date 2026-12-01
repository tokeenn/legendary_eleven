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
		text = "Bienvenue au club, coach %s ! Moi, c'est Lina, la manager. Ici, c'est ton bureau : c'est là que tu gères ton équipe.",
		advance = "next",
	},
	{
		id = "coach",
		text = "Touche MON COACH : ta fiche de coach. Ton nom de famille et ton école te donnent des bonus.",
		target = "coach",
		advance = "coachOpened",
	},
	{
		id = "field",
		text = "On n'a que trois joueurs… Direction le terrain ! Touche TERRAIN.",
		target = "field",
		advance = "fieldReached",
	},
	{
		id = "invocation",
		text = "Bienvenue au terrain, le cœur du club ! Suis la flèche jaune jusqu'au pôle INVOCATION et recrute des joueurs.",
		target = "station:invocation",
		advance = "recruited",
	},
	{
		id = "squad",
		text = "Super recrues ! Touche EFFECTIF : ta composition s'est remplie toute seule.",
		target = "squad",
		advance = "squadOpened",
	},
	-- Visite des lieux (décision du créateur, 2026-12-01) : tant que le système de match n'est pas prêt, le tutoriel
	-- présente seulement les fonctionnalités et les lieux, sans faire jouer de match. Pour remettre le premier match :
	-- une étape d'id "match" (le serveur la reconnaît : adversaire faible) avec advance = "matchWon".
	{
		id = "tour_match",
		text = "Le pôle MATCH : c'est ici que tu joueras tes matchs et l'histoire du tournoi régional. Ils arrivent très bientôt !",
		target = "station:match",
		advance = "next",
	},
	{
		id = "tour_training",
		text = "Le pôle ENTRAÎNEMENT : tes joueurs y progressent entre deux matchs.",
		target = "station:training",
		advance = "next",
	},
	{
		id = "tour_tactics",
		text = "Le pôle TACTIQUES : formations et super-tactiques pour ton équipe.",
		target = "station:tactics",
		advance = "next",
	},
	{
		id = "tour_bus",
		text = "Le BUS du club t'emmène à l'Académie d'élite et au Grand Stade national. Monte quand tu veux !",
		target = "station:bus",
		advance = "next",
	},
	{
		id = "tour_end",
		text = "Voilà, coach %s, le club est à toi ! Le Prestige sert à la boutique et aux entraînements ; la Notoriété sert à recruter. Prépare ton équipe : les matchs arrivent.",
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
