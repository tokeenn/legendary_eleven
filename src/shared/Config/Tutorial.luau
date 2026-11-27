--!strict
-- Tutoriel de première session : la manager du club guide le coach, une étape à la fois.
-- `target` = bouton désigné par la flèche ; `advance` = ce qui termine l'étape.
-- Personnage original (archétype générique de la manager d'équipe).

export type Target = "recruit" | "squad" | "coach" | "match"
export type Advance = "next" | "recruited" | "squadOpened" | "coachOpened" | "matchWon"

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
		text = "Bienvenue au club, coach %s ! Moi, c'est Lina, la manager. On n'a que trois joueurs… Il nous faut des recrues !",
		advance = "next",
	},
	{
		id = "recruit",
		text = "Touche RECRUTER, puis ouvre un dossier. Tu as assez de Prestige pour en ouvrir un ×5 !",
		target = "recruit",
		advance = "recruited",
	},
	{
		id = "squad",
		text = "Super recrues ! Touche EFFECTIF : ta composition s'est remplie toute seule.",
		target = "squad",
		advance = "squadOpened",
	},
	{
		id = "coach",
		text = "Dernière chose : touche MON COACH. Ton nom de famille donne des bonus, et tu peux le retirer.",
		target = "coach",
		advance = "coachOpened",
	},
	{
		-- Le serveur reconnaît cette étape (id "match") : adversaire faible, victoire quasi assurée.
		id = "match",
		text = "C'est l'heure de ton premier match, coach %s ! Touche MATCH. À chaque duel, choisis l'action de ton joueur.",
		target = "match",
		advance = "matchWon",
	},
	{
		id = "victory",
		text = "PREMIÈRE VICTOIRE ! Le Prestige gagné en match sert à recruter, la Notoriété fait grandir ta réputation. Continue comme ça !",
		advance = "next",
	},
} :: { Step }

function Tutorial.get(index: number): Step?
	return Tutorial.STEPS[index]
end

return Tutorial
