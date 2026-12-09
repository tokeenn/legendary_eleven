--!strict
-- GÉNÉRÉ par tools/gen_quests.js depuis assets/data/palier1_quetes_tutos.json (Data) — ne pas éditer à la main.
-- Quêtes d'histoire (palier 1), du jour et de la semaine.
-- Objectif : type = talk | goto | win | play | train | recruit | level | drill_score (target = atelier de Config/TrainingDrills) ;
--   target = npc:<id> · location:<Location> · story:<équipe> · route:<route|any>[:<nœud|any>[:<note>]] ·
--            field4v4:<Location|any> · team (level) · any ; count = quantité (niveau pour « level »).
-- unlock : conditions ET — tutorial:done · quest:<id> (quête terminée) · claimed:<id> (récompense réclamée) · story:<équipe> · level:<n>.
-- rewards : prestige, notoriety, items, xp (équipe), unlocks (fonctions révélées), cinematic.

export type Objective = { type: string, target: string, count: number, hint: string }
export type Rewards = {
	prestige: number?,
	notoriety: number?,
	xp: number?,
	items: { [string]: number }?,
	unlocks: { string }?,
	cinematic: string?,
}
export type Quest = {
	id: string,
	kind: "story" | "daily" | "weekly",
	chapter: number,
	title: string,
	summary: string,
	text: string,
	objectives: { Objective },
	rewards: Rewards,
	unlock: { string },
}

local Quests = {}

Quests.LIST = {
	{
		id = "p1_c0_carnet",
		kind = "story",
		chapter = 0,
		title = "Un club à sauver",
		summary = "Va parler à Lina au Collège.",
		text = "L'Académie d'Élite a écrasé le club en amical. Tout le monde est parti, sauf Kaito, le capitaine. Lina compte sur toi pour faire revivre le club.",
		objectives = {
			{
				type = "talk",
				target = "npc:manager",
				count = 1,
				hint = "Collège des Tilleuls — terrain d'entraînement",
			},
		},
		rewards = {
			prestige = 200,
		},
		unlock = {
			"tutorial:done",
		},
	},
	{
		id = "p1_c0_niveau5",
		kind = "story",
		chapter = 0,
		title = "Les premiers matchs",
		summary = "Gagne 3 matchs 4v4 contre les capitaines du Collège.",
		text = "Avec Kaito et tes 4 recrues, tu peux jouer à 4. Défie les capitaines au bord du terrain : environ 3 victoires suffisent pour atteindre le niveau 5. Seuls les 4 joueurs alignés gagnent de l'expérience.",
		objectives = {
			{
				type = "win",
				target = "field4v4:College",
				count = 3,
				hint = "Capitaines 4v4 au bord du terrain des Tilleuls",
			},
			{
				type = "level",
				target = "team",
				count = 5,
				hint = "Niveau d'équipe 5",
			},
		},
		rewards = {
			unlocks = {
				"recruit_multi_2",
			},
		},
		unlock = {
			"quest:p1_c0_carnet",
		},
	},
	{
		id = "p1_c0_onze",
		kind = "story",
		chapter = 0,
		title = "Onze au complet",
		summary = "Recrute 5 joueurs, puis va voir Lina.",
		text = "Il te faut onze joueurs pour t'inscrire au tournoi. Utilise ta Notoriété au pôle Invocation, puis montre ton équipe à Lina.",
		objectives = {
			{
				type = "recruit",
				target = "any",
				count = 5,
				hint = "Pôle Invocation",
			},
			{
				type = "talk",
				target = "npc:manager",
				count = 1,
				hint = "Collège des Tilleuls — terrain d'entraînement",
			},
		},
		rewards = {
			prestige = 500,
			unlocks = {
				"squad_11",
				"tactics",
				"lobby_stands",
				"cosmetics",
			},
		},
		unlock = {
			"quest:p1_c0_niveau5",
		},
	},
	{
		id = "p1_c1_inscription",
		kind = "story",
		chapter = 1,
		title = "Le Tournoi des Collèges",
		summary = "Parle au PNJ des routes du Collège.",
		text = "Le club est inscrit au tournoi régional. Avant les grands matchs, aguerris ton équipe sur la Route du Collège.",
		objectives = {
			{
				type = "talk",
				target = "npc:routes_college",
				count = 1,
				hint = "Collège des Tilleuls",
			},
		},
		rewards = {
			prestige = 300,
			unlocks = {
				"route:college",
				"story_matches",
			},
		},
		unlock = {
			"quest:p1_c0_onze",
		},
	},
	{
		id = "p1_c1_port_gris",
		kind = "story",
		chapter = 1,
		title = "Les Mouettes de Port-Gris",
		summary = "Bats les Mouettes de Port-Gris (match d'histoire).",
		text = "Premier vrai match du tournoi, sur le port de Port-Gris. Une victoire, et ton club existe à nouveau.",
		objectives = {
			{
				type = "win",
				target = "story:port_gris",
				count = 1,
				hint = "Pôle Match — Histoire",
			},
		},
		rewards = {
			prestige = 600,
			notoriety = 60,
		},
		unlock = {
			"quest:p1_c1_inscription",
		},
	},
	{
		id = "p1_c2_sakura",
		kind = "story",
		chapter = 2,
		title = "La discipline du Collège Sakura",
		summary = "Atteins le niveau 4 et bats le Collège Sakura.",
		text = "Sakura joue avec la rigueur du kendo. C'est le jour où Ren, ton buteur, accepte enfin de rejouer.",
		objectives = {
			{
				type = "level",
				target = "team",
				count = 4,
				hint = "Niveau d'équipe 4",
			},
			{
				type = "win",
				target = "story:sakura",
				count = 1,
				hint = "Pôle Match — Histoire",
			},
		},
		rewards = {
			prestige = 800,
			notoriety = 80,
		},
		unlock = {
			"quest:p1_c1_port_gris",
		},
	},
	{
		id = "p1_c3_ranch",
		kind = "story",
		chapter = 3,
		title = "Ouverture du tournoi régional",
		summary = "Atteins le niveau 7 et bats Ranch Tornado.",
		text = "Les cowboys du Ranch Tornado courent plus vite que tout le monde. Les routes de match t'aideront à progresser.",
		objectives = {
			{
				type = "level",
				target = "team",
				count = 7,
				hint = "Niveau d'équipe 7",
			},
			{
				type = "win",
				target = "story:ranch_tornado",
				count = 1,
				hint = "Pôle Match — Histoire",
			},
		},
		rewards = {
			prestige = 1000,
			notoriety = 100,
		},
		unlock = {
			"quest:p1_c2_sakura",
		},
	},
	{
		id = "p1_c3b_academie",
		kind = "story",
		chapter = 3,
		title = "Repérage à l'Académie",
		summary = "Prends le bus et va observer l'Académie d'Élite.",
		text = "Lina a obtenu une visite de l'Académie qui a détruit ton club. Observe leurs installations : la finale régionale se jouera ici.",
		objectives = {
			{
				type = "goto",
				target = "location:Academy",
				count = 1,
				hint = "Académie d'Élite (bus)",
			},
		},
		rewards = {
			prestige = 900,
			notoriety = 90,
			unlocks = {
				"location:Academy",
			},
		},
		unlock = {
			"quest:p1_c3_ranch",
		},
	},
	{
		id = "p1_c4_neon",
		kind = "story",
		chapter = 4,
		title = "L'Académie Néon lit ton jeu",
		summary = "Atteins le niveau 11 et bats l'Académie Néon.",
		text = "D'anciens joueurs d'e-sport qui prédisent chaque action. Pour les surprendre, change ta formation au bon moment.",
		objectives = {
			{
				type = "level",
				target = "team",
				count = 11,
				hint = "Niveau d'équipe 11",
			},
			{
				type = "win",
				target = "story:neon_academy",
				count = 1,
				hint = "Pôle Match — Histoire",
			},
		},
		rewards = {
			prestige = 1300,
			notoriety = 130,
		},
		unlock = {
			"quest:p1_c3_ranch",
		},
	},
	{
		id = "p1_c5_brumenoire",
		kind = "story",
		chapter = 5,
		title = "Demi-finale dans la brume",
		summary = "Atteins le niveau 15 et bats les Corbeaux de Brumenoire.",
		text = "Brouillard, feintes, peur. Après le match, un Corbeau avoue que le Directeur de l'Académie les menace.",
		objectives = {
			{
				type = "level",
				target = "team",
				count = 15,
				hint = "Niveau d'équipe 15",
			},
			{
				type = "win",
				target = "story:brumenoire",
				count = 1,
				hint = "Pôle Match — Histoire",
			},
		},
		rewards = {
			prestige = 1600,
			notoriety = 160,
		},
		unlock = {
			"quest:p1_c4_neon",
		},
	},
	{
		id = "p1_c5b_ateliers",
		kind = "story",
		chapter = 5,
		title = "Les ateliers du carnet",
		summary = "Réussis le score demandé à chacun des 7 ateliers d'entraînement.",
		text = "Après la demi-finale, Lina ouvre les ateliers décrits dans le carnet. Pour affronter l'Académie, chaque joueur doit passer les 7 épreuves.",
		objectives = {
			{
				type = "drill_score",
				target = "Train_kick",
				count = 1,
				hint = "Tirs au but : score cible",
			},
			{
				type = "drill_score",
				target = "Train_body",
				count = 1,
				hint = "Musculation : score cible",
			},
			{
				type = "drill_score",
				target = "Train_control",
				count = 1,
				hint = "Jonglage : score cible",
			},
			{
				type = "drill_score",
				target = "Train_guard",
				count = 1,
				hint = "Duel défensif : score cible",
			},
			{
				type = "drill_score",
				target = "Train_speed",
				count = 1,
				hint = "Sprints : score cible",
			},
			{
				type = "drill_score",
				target = "Train_stamina",
				count = 1,
				hint = "Endurance : score cible",
			},
			{
				type = "drill_score",
				target = "Train_guts",
				count = 1,
				hint = "Mental : score cible",
			},
		},
		rewards = {
			prestige = 1200,
			notoriety = 120,
			unlocks = {
				"station:training_auto",
			},
		},
		unlock = {
			"quest:p1_c5_brumenoire",
		},
	},
	{
		id = "p1_c6_revanche",
		kind = "story",
		chapter = 6,
		title = "Finale régionale : la revanche",
		summary = "Complète la 1re branche de la Route des Tilleuls pour débloquer la finale, puis bats l'Académie d'Élite.",
		text = "Ceux qui ont détruit ton club t'attendent chez eux, à l'Académie, pour la finale régionale. Kaito n'a pas oublié. Gagne, et le Grand Stade National s'ouvre à toi.",
		objectives = {
			{
				type = "win",
				target = "route:college:b1m4",
				count = 1,
				hint = "PNJ des routes — Collège (fin de la branche 1)",
			},
			{
				type = "level",
				target = "team",
				count = 20,
				hint = "Niveau d'équipe 20",
			},
			{
				type = "win",
				target = "story:academie_elite",
				count = 1,
				hint = "Académie d'Élite (le match se joue sur leur terrain)",
			},
		},
		rewards = {
			prestige = 3000,
			notoriety = 300,
			xp = 2000,
			unlocks = {
				"location:Stadium",
				"route:grand_stade",
				"super_tactic_first",
				"station:super_tactics",
			},
			cinematic = "victoire_finale_regionale",
		},
		unlock = {
			"quest:p1_c1_inscription",
		},
	},
	{
		id = "p1_c7_inauguration",
		kind = "story",
		chapter = 7,
		title = "L'inauguration du Grand Stade",
		summary = "Rends-toi au Grand Stade National.",
		text = "Toutes les équipes qualifiées défilent pour l'ouverture du tournoi national. Ton club en fait partie.",
		objectives = {
			{
				type = "goto",
				target = "location:Stadium",
				count = 1,
				hint = "Grand Stade National (bus)",
			},
		},
		rewards = {
			prestige = 500,
			cinematic = "inauguration_grand_stade",
			unlocks = {
				"route:grand_stade",
				"npc:routes_stade",
			},
		},
		unlock = {
			"quest:p1_c6_revanche",
		},
	},
	{
		id = "p1_c7_ouverture",
		kind = "story",
		chapter = 7,
		title = "Premier match national",
		summary = "Gagne le match d'ouverture du Grand Stade.",
		text = "Ton premier match sur la plus grande pelouse du pays, contre une équipe de rue qui ne craint personne.",
		objectives = {
			{
				type = "win",
				target = "route:grand_stade:b1m1",
				count = 1,
				hint = "PNJ des routes — Grand Stade ou Lobby",
			},
		},
		rewards = {
			prestige = 1500,
			notoriety = 150,
		},
		unlock = {
			"quest:p1_c7_inauguration",
		},
	},
	{
		id = "p1_c7_branche1",
		kind = "story",
		chapter = 7,
		title = "La phase nationale",
		summary = "Termine la branche 1 de la Route du Grand Stade.",
		text = "Chaque victoire te rapproche de la finale. Les adversaires sont les meilleurs collèges du pays.",
		objectives = {
			{
				type = "win",
				target = "route:grand_stade:b1m4",
				count = 1,
				hint = "PNJ des routes — Grand Stade ou Lobby",
			},
		},
		rewards = {
			prestige = 2000,
			notoriety = 200,
		},
		unlock = {
			"quest:p1_c7_ouverture",
		},
	},
	{
		id = "p1_c8_olympe",
		kind = "story",
		chapter = 8,
		title = "Finale nationale : l'Institut Olympe",
		summary = "Atteins le niveau 25 et bats l'Institut Olympe.",
		text = "Ils se croient des dieux grâce à leur « nectar ». Sous les projecteurs du Grand Stade, Kaito trouve enfin sa main d'énergie.",
		objectives = {
			{
				type = "level",
				target = "team",
				count = 25,
				hint = "Niveau d'équipe 25",
			},
			{
				type = "win",
				target = "story:olympe",
				count = 1,
				hint = "Grand Stade National",
			},
		},
		rewards = {
			prestige = 5000,
			notoriety = 500,
			xp = 2000,
			unlocks = {
				"route:grand_stade:b3",
				"route:grand_stade:b4",
				"titles",
			},
			cinematic = "titre_national",
		},
		unlock = {
			"quest:p1_c7_branche1",
		},
	},
	{
		id = "p1_fin_ciel_violet",
		kind = "story",
		chapter = 8,
		title = "Le ciel violet",
		summary = "Reviens au Grand Stade pour la fête.",
		text = "Pendant la célébration, le ciel devient violet. Un vaisseau inconnu pulvérise la tribune…",
		objectives = {
			{
				type = "goto",
				target = "location:Stadium",
				count = 1,
				hint = "Grand Stade National",
			},
		},
		rewards = {
			prestige = 1000,
			cinematic = "teaser_palier2",
		},
		unlock = {
			"quest:p1_c8_olympe",
		},
	},
	{
		id = "d_win_2",
		kind = "daily",
		chapter = 0,
		title = "Gagne 2 matchs",
		summary = "Gagne 2 matchs",
		text = "",
		objectives = {
			{
				type = "win",
				target = "any",
				count = 2,
				hint = "",
			},
		},
		rewards = {
			prestige = 500,
		},
		unlock = {},
	},
	{
		id = "d_play_3",
		kind = "daily",
		chapter = 0,
		title = "Joue 3 matchs",
		summary = "Joue 3 matchs",
		text = "",
		objectives = {
			{
				type = "play",
				target = "any",
				count = 3,
				hint = "",
			},
		},
		rewards = {
			prestige = 300,
		},
		unlock = {},
	},
	{
		id = "d_recruit_1",
		kind = "daily",
		chapter = 0,
		title = "Recrute 1 joueur",
		summary = "Recrute 1 joueur",
		text = "",
		objectives = {
			{
				type = "recruit",
				target = "any",
				count = 1,
				hint = "",
			},
		},
		rewards = {
			notoriety = 40,
		},
		unlock = {},
	},
	{
		id = "d_train_1",
		kind = "daily",
		chapter = 0,
		title = "Entraîne un joueur",
		summary = "Entraîne un joueur",
		text = "",
		objectives = {
			{
				type = "train",
				target = "any",
				count = 1,
				hint = "",
			},
		},
		rewards = {
			items = {
				isotonic = 1,
			},
		},
		unlock = {
			"quest:p1_c0_onze",
			"claimed:p1_c5b_ateliers",
		},
	},
	{
		id = "d_route_1",
		kind = "daily",
		chapter = 0,
		title = "Gagne un match de route",
		summary = "Gagne un match de route",
		text = "",
		objectives = {
			{
				type = "win",
				target = "route:any",
				count = 1,
				hint = "",
			},
		},
		rewards = {
			prestige = 400,
		},
		unlock = {
			"quest:p1_c1_inscription",
		},
	},
	{
		id = "w_win_10",
		kind = "weekly",
		chapter = 0,
		title = "Gagne 10 matchs",
		summary = "Gagne 10 matchs",
		text = "",
		objectives = {
			{
				type = "win",
				target = "any",
				count = 10,
				hint = "",
			},
		},
		rewards = {
			prestige = 3000,
			notoriety = 150,
		},
		unlock = {},
	},
	{
		id = "w_route_5",
		kind = "weekly",
		chapter = 0,
		title = "Gagne 5 matchs de route",
		summary = "Gagne 5 matchs de route",
		text = "",
		objectives = {
			{
				type = "win",
				target = "route:any",
				count = 5,
				hint = "",
			},
		},
		rewards = {
			prestige = 2500,
			items = {
				energy_bar = 2,
			},
		},
		unlock = {
			"quest:p1_c1_inscription",
		},
	},
	{
		id = "w_grade_s",
		kind = "weekly",
		chapter = 0,
		title = "Obtiens 3 notes S sur les routes",
		summary = "Obtiens 3 notes S sur les routes",
		text = "",
		objectives = {
			{
				type = "win",
				target = "route:any:S",
				count = 3,
				hint = "",
			},
		},
		rewards = {
			notoriety = 300,
		},
		unlock = {
			"quest:p1_c1_inscription",
		},
	},
	{
		id = "w_recruit_10",
		kind = "weekly",
		chapter = 0,
		title = "Recrute 10 joueurs",
		summary = "Recrute 10 joueurs",
		text = "",
		objectives = {
			{
				type = "recruit",
				target = "any",
				count = 10,
				hint = "",
			},
		},
		rewards = {
			prestige = 2000,
			items = {
				captain_bento = 1,
			},
		},
		unlock = {},
	},
	{
		id = "w_train_5",
		kind = "weekly",
		chapter = 0,
		title = "Entraîne 5 fois",
		summary = "Entraîne 5 fois",
		text = "",
		objectives = {
			{
				type = "train",
				target = "any",
				count = 5,
				hint = "",
			},
		},
		rewards = {
			items = {
				team_cooler = 1,
			},
		},
		unlock = {
			"quest:p1_c0_onze",
			"claimed:p1_c5b_ateliers",
		},
	},
} :: { Quest }

Quests.BY_ID = {} :: { [string]: Quest }
for _, quest in Quests.LIST do
	Quests.BY_ID[quest.id] = quest
end

function Quests.get(id: string): Quest?
	return Quests.BY_ID[id]
end

-- Quêtes d'un genre, dans l'ordre des données.
function Quests.list(kind: string): { Quest }
	local result: { Quest } = {}
	for _, quest in Quests.LIST do
		if quest.kind == kind then
			table.insert(result, quest)
		end
	end
	return result
end

return Quests
