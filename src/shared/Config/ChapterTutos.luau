--!strict
-- Tutos des chapitres clés (Data, palier1_quetes_tutos.json « tutoriels.tutos_chapitres_cles » ; créateur, 2026-12-08 :
-- « inclure d'autres tutos, aux chapitres qui importent le plus »). Chaque fonction se montre au moment où l'histoire en
-- a besoin, une étape à la fois.
-- • Le serveur (QuestService) déclenche un tuto quand sa quête déclencheuse est démarrée ou terminée, UNE seule fois :
--   le drapeau est dans PlayerData.chapterTutos (id → true).
-- • Chaque tuto se revoit ensuite dans « Revoir les explications » (Lina, Config/NpcDialogues) : ses lignes y sont ajoutées.
-- • `pending` = en attente d'une fonction pas encore livrée : jamais déclenché, jamais listé.
-- Icônes : clés Config/UIImages (Design, CR-DESIGN-TUTO-QUETES-V2).

export type Trigger = { quest: string, on: "started" | "done" }
export type Tuto = {
	id: string,
	chapter: string, -- libellé du chapitre ("1", "4", "7-8")
	title: string,
	icon: string, -- clé Config/UIImages
	lines: { string },
	trigger: Trigger?,
	pending: boolean?,
}

local UIImages = require(script.Parent.UIImages)

local LIST: { Tuto } = {
	{
		id = "routes",
		chapter = "1",
		title = "Les routes de match",
		icon = "ico_tuto_chapitre",
		lines = {
			"Parle au PNJ des routes du Collège pour ouvrir une route.",
			"Une route est une suite de matchs 11v11, de plus en plus durs.",
			"La branche 1 est obligatoire pour la finale. Chaque victoire ouvre des coffres.",
		},
		trigger = { quest = "p1_c1_inscription", on = "done" },
	},
	{
		id = "duels",
		chapter = "1",
		title = "Les duels",
		icon = "ico_tuto_duel",
		lines = {
			"Le match se joue seul : c'est toi qui décides aux duels.",
			"Fiable, risqué (+30 % ou −40 %) ou super-technique (PT).",
			"La puissance de ton joueur (stats et niveau) prime sur la technique.",
		},
		trigger = { quest = "p1_c1_port_gris", on = "started" },
	},
	{
		id = "super_technique",
		chapter = "1",
		title = "Ta première super-technique",
		icon = "ico_tuto_nouveau",
		lines = {
			"Au duel, une super-technique déclenche une cinématique, puis son effet s'applique.",
			"Elle consomme des PT. Garde-les pour les duels qui comptent.",
		},
		trigger = { quest = "p1_c1_port_gris", on = "done" },
	},
	{
		id = "bus",
		chapter = "3",
		title = "Le bus et la carte",
		icon = "ico_tuto_bus",
		lines = {
			"Le bus de l'équipe t'emmène vers les autres lieux.",
			"Entre dans sa zone, puis choisis ta destination sur la carte.",
			"Les nouveaux lieux apparaissent sur la carte au fil de l'histoire.",
		},
		trigger = { quest = "p1_c3b_academie", on = "started" },
	},
	{
		id = "formation_mi_temps",
		chapter = "4",
		title = "Changer de formation à la mi-temps",
		icon = "ico_tuto_formation",
		lines = {
			"Néon lit ton jeu : surprends-les.",
			"À la mi-temps, ouvre le panneau du coach et change ta formation.",
			"Tes formations se règlent au pôle Tactiques.",
		},
		trigger = { quest = "p1_c4_neon", on = "started" },
	},
	{
		id = "ateliers",
		chapter = "5",
		title = "Les 7 ateliers",
		icon = "menu_entrainement",
		lines = {
			"Un atelier = une stat. Entre dans la zone d'un atelier de la pelouse.",
			"Réussis le score cible : tape au bon moment, sans hasard.",
			"Les 7 réussis, l'entraînement automatique s'ouvre : tes joueurs s'entraînent seuls.",
		},
		trigger = { quest = "p1_c5b_ateliers", on = "started" },
	},
	{
		-- En attente des super tactiques (créateur : il les fait lui-même, elles viennent plus tard).
		id = "super_tactiques",
		chapter = "6",
		title = "Les super tactiques",
		icon = "ico_tuto_super_tactique",
		lines = {
			"L'Académie en utilise une en match.",
			"Pendant la revanche, ton équipe débloque la sienne : active-la au bon moment.",
		},
		pending = true,
	},
	{
		id = "route_stade",
		chapter = "7-8",
		title = "La Route du Grand Stade",
		icon = "ico_tuto_lieu",
		lines = {
			"Le PNJ des routes du Grand Stade ouvre la phase nationale.",
			"Même principe que la route du Collège : branches, coffres, notes S / A / B / C.",
		},
		trigger = { quest = "p1_c7_inauguration", on = "done" },
	},
	{
		id = "titres",
		chapter = "7-8",
		title = "Les titres",
		icon = "ico_tuto_titre",
		lines = {
			"Les titres sont débloqués : tire-les avec tes Insignes.",
			"Équipe un titre sur un joueur pour renforcer ses stats.",
		},
		trigger = { quest = "p1_c8_olympe", on = "done" },
	},
}

local ChapterTutos = {}

ChapterTutos.LIST = LIST
ChapterTutos.BY_ID = {} :: { [string]: Tuto }

for _, tuto in LIST do
	assert(ChapterTutos.BY_ID[tuto.id] == nil, "Tuto en double : " .. tuto.id)
	assert(UIImages.get(tuto.icon), "Icône de tuto inconnue : " .. tuto.icon)
	ChapterTutos.BY_ID[tuto.id] = tuto
end

function ChapterTutos.get(id: unknown): Tuto?
	return if type(id) == "string" then ChapterTutos.BY_ID[id] else nil
end

-- Tutos déclenchés par un changement d'état d'une quête (démarrée / terminée).
function ChapterTutos.forTrigger(questId: string, on: string): { Tuto }
	local result: { Tuto } = {}
	for _, tuto in LIST do
		local trigger = tuto.trigger
		if not tuto.pending and trigger and trigger.quest == questId and trigger.on == on then
			table.insert(result, tuto)
		end
	end
	return result
end

return ChapterTutos
