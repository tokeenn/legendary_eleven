--!strict
-- Tutoriel de première session : la manager du club guide le coach, une étape à la fois.
-- Déroulé : bureau (accueil, fiche du coach) → terrain (invocation, effectif, premier match) → victoire.
-- `target` = ce que la flèche (bouton du HUD) ou le repère flottant (station du terrain) désigne ;
-- `advance` = ce qui termine l'étape. Personnage original (archétype générique de la manager d'équipe).

export type Target = "coach" | "squad" | "field" | "office" | "station:invocation" | "station:match"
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
	{
		-- Le serveur reconnaît cette étape (id "match") : adversaire faible, victoire quasi assurée.
		id = "match",
		text = "C'est l'heure de ton premier match, coach %s ! Rends-toi au pôle MATCH AMICAL, suis la flèche jaune.",
		target = "station:match",
		advance = "matchWon",
	},
	{
		id = "victory",
		text = "PREMIÈRE VICTOIRE ! Le Prestige sert à la boutique et aux entraînements ; la Notoriété sert à recruter et fait grandir ta réputation. Le terrain est à toi !",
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
