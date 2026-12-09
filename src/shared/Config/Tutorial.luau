--!strict
-- Tutoriel de première session : la manager du club (Lina) guide le coach, une étape à la fois.
-- Déroulé (Data, palier1_quetes_tutos.json « ordre_premiere_session ») : bureau (accueil, fiche du coach, aller au
-- terrain) → Collège (cadeau de Notoriété) → lobby, Place des Légendes (go_lobby, invocation ×5 : le pôle
-- Invocation n'existe qu'au lobby, MSG-014-DATA option a) → retour au Collège (effectif, formation 4v4, premier match
-- 4v4 contre un capitaine, la quête mène à Lina) → fin. Les révélations progressives des autres fonctions et « Revoir les
-- explications » sont dans Config/NpcDialogues (REVEALS, TOPICS).
-- `target` = ce que la flèche (bouton du HUD) ou le repère flottant (station du terrain, PNJ) désigne ;
-- `advance` = ce qui termine l'étape. `reward` = versée par le serveur à la fin de l'étape, une seule fois.
-- (Étape « duel_hint » de Data — bulle au 1er duel du 1er match — non reprise ici : elle demande un crochet dans
-- l'interface de décision du match ; à ajouter avec l'UI.)

export type Target =
	"coach"
	| "squad"
	| "field"
	| "office"
	| "map"
	| "station:invocation"
	| "station:match"
	| "station:training"
	| "station:tactics"
	| "station:bus"
	| "npc:manager"
	| "npc:field4v4:til_1"
export type Advance =
	"next"
	| "coachOpened"
	| "squadOpened"
	| "fieldReached"
	| "lobbyReached"
	| "recruited"
	| "matchWon"

export type Step = {
	id: string,
	text: string, -- %s = prénom du coach
	target: Target?,
	advance: Advance,
	place: string?, -- lieu où se déroule l'étape (indicatif) : "Office" | "College" | "Field" (lobby)
	reward: { notoriety: number? }?, -- versée par le serveur à la fin de l'étape (une seule fois, PlayerData.questLog.gifts)
}

local Tutorial = {}

Tutorial.SPEAKER = "LINA"
Tutorial.SPEAKER_ROLE = "Manager du club"

-- Cadeau du tutoriel (étape « gift ») : de quoi faire la 1re invocation ×5 (prix d'un ×5 Tilleuls).
Tutorial.GIFT_STEP = "gift"

Tutorial.STEPS = {
	{
		id = "welcome",
		text = "Coach %s ! Le club n'a plus que Kaito.",
		advance = "next",
		place = "Office",
	},
	{
		id = "coach",
		text = "Voici ta fiche COACH.",
		target = "coach",
		advance = "coachOpened",
		place = "Office",
	},
	{
		id = "field",
		text = "Rejoins le terrain du collège.",
		target = "field",
		advance = "fieldReached",
		place = "Office",
	},
	{
		id = "gift",
		text = "Prends cette Notoriété : recrute 5 joueurs !",
		advance = "next",
		place = "College",
		reward = { notoriety = 225 },
	},
	{
		id = "go_lobby",
		text = "Va au lobby pour recruter !",
		target = "field", -- bouton TERRAIN depuis le Collège ; le client bascule sur la carte hors du Collège
		advance = "lobbyReached",
		place = "College",
	},
	{
		id = "invocation",
		text = "Pôle INVOCATION : choisis ×5.",
		target = "station:invocation",
		advance = "recruited",
		place = "Field",
	},
	{
		id = "squad",
		text = "EFFECTIF : choisis tes 4 titulaires.",
		target = "squad",
		advance = "squadOpened",
		place = "College",
	},
	{
		id = "formation4",
		text = "Choisis aussi ta formation 4v4.",
		target = "squad",
		advance = "next",
		place = "College",
	},
	-- Premier match : id « match » (le serveur le reconnaît : adversaire faible). 4v4, premier à 3 buts.
	{
		id = "match",
		text = "Défie ce capitaine en 4v4 !",
		target = "npc:field4v4:til_1",
		advance = "matchWon",
		place = "College",
	},
	{
		id = "quests",
		text = "Parle-moi : voici tes quêtes.",
		target = "npc:manager",
		advance = "next",
		place = "College",
	},
	{
		id = "end",
		text = "Gagne des 4v4 pour monter au niveau 5.",
		advance = "next",
		place = "College",
	},
} :: { Step }

function Tutorial.get(index: number): Step?
	return Tutorial.STEPS[index]
end

-- Une cible de PNJ (« npc:<id> » ou « npc:field4v4:<capitaine> ») : l'id du PNJ ; nil sinon.
function Tutorial.npcOf(target: Target?): string?
	if target and string.sub(target, 1, 4) == "npc:" then
		local id = string.sub(target, 5)
		return if string.sub(id, 1, 8) == "field4v4" then string.sub(id, 10) else id
	end
	return nil
end

-- Une cible de station du terrain (« station:<id> ») ; nil pour un bouton du HUD.
function Tutorial.stationOf(target: Target?): string?
	if target and string.sub(target, 1, 8) == "station:" then
		return string.sub(target, 9)
	end
	return nil
end

return Tutorial
