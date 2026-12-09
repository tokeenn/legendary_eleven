--!strict
-- GÉNÉRÉ par tools/gen_quests.js depuis assets/data/palier1_quetes_tutos.json (Data) — ne pas éditer à la main.
-- Répliques des PNJ interactifs (la manager Lina, le PNJ des routes) selon l'état, choix, répliques des capitaines
-- 4v4, sujets de « Revoir les explications » et révélations progressives des fonctions.
-- Le serveur (QuestService) évalue les états ; resolve() choisit la réplique et les choix.
-- Dans les répliques : %s = prénom du coach, %quest% = titre de la quête suivie, %level% = niveau de l'équipe.

export type State = { id: string, lines: { string }, default: boolean? }
export type Choice = { label: string, action: string, visible: string? }
export type Dialogue = { name: string, role: string, states: { State }, choices: { Choice } }
export type Topic = { id: string, title: string, requires: string?, lines: { string } }
export type Reveal = {
	id: string,
	feature: string,
	level: number?,
	quest: string?,
	on: string?, -- "done" (quête terminée) | "started" (quête démarrée) | "match" (pendant le match de la quête)
	bubble: string,
	target: string?,
}
export type Context = {
	states: { [string]: boolean }, -- ids d'états vrais
	flags: { [string]: boolean }, -- conditions de visibilité des choix (claimable, branch_in_progress)
	coachName: string,
	questTitle: string?,
	claimable: number,
	level: number?,
}
export type Resolved = { name: string, role: string, state: string, lines: { string }, choices: { Choice } }

local NpcDialogues = {}

NpcDialogues.DIALOGUES = {
	manager = {
		name = "LINA",
		role = "Manager du club",
		states = {
			{
				id = "premiere_visite",
				lines = {
					"Coach %s ! Merci d'être venu.",
					"Depuis l'amical, il ne reste que Kaito… Avec toi, le club peut renaître.",
					"Je te confierai des missions. Reviens me voir souvent !",
				},
			},
			{
				id = "quete_a_rendre",
				lines = {
					"Bravo, coach ! Tu as rempli une mission.",
					"Viens récupérer ta récompense.",
				},
			},
			{
				id = "niveau_requis",
				lines = {
					"L'équipe n'est pas encore prête pour ce match.",
					"Monte ton niveau : 4v4, routes de match, entraînement.",
				},
			},
			{
				id = "quete_en_cours",
				lines = {
					"Ta mission en cours : « %quest% ».",
					"Suis la flèche, je t'attends ici.",
				},
			},
			{
				id = "apres_revanche",
				lines = {
					"On a battu l'Académie… Le club est sauvé !",
					"Prochaine étape : le Grand Stade National.",
				},
			},
			{
				id = "rien_a_faire",
				lines = {
					"Les quêtes du jour se renouvellent à minuit (UTC).",
					"En attendant, entraîne l'équipe !",
				},
				default = true,
			},
		},
		choices = {
			{
				label = "Voir le tableau des quêtes",
				action = "open:quest_board",
			},
			{
				label = "Réclamer les récompenses (%n%)",
				action = "claim_all",
				visible = "claimable",
			},
			{
				label = "Revoir les explications",
				action = "open:tutorial_topics",
			},
			{
				label = "À plus tard",
				action = "close",
			},
		},
	},
	routes = {
		name = "LES ROUTES",
		role = "Tournois et routes de match",
		states = {
			{
				id = "verrouille",
				lines = {
					"Les routes de match, c'est pour les équipes de onze.",
					"Complète ton équipe et inscris-toi au tournoi, puis reviens.",
				},
			},
			{
				id = "premiere_visite",
				lines = {
					"Alors c'est toi, le nouveau coach des Tilleuls ?",
					"Chaque branche, c'est une série de matchs 11v11. Gagne-les tous pour le grand coffre.",
					"Plus tu avances, plus les adversaires sont forts.",
				},
			},
			{
				id = "nouvelle_route",
				lines = {
					"Tu as battu l'Académie ? Impressionnant.",
					"La Route du Grand Stade est ouverte : les meilleurs collèges du pays t'y attendent.",
				},
			},
			{
				id = "branche_terminee",
				lines = {
					"Branche terminée ! Ton grand coffre t'attend.",
					"Une nouvelle branche s'est ouverte, va voir.",
				},
			},
			{
				id = "coffre_dispo",
				lines = {
					"Tu as un coffre à ouvrir sur ta route.",
				},
			},
			{
				id = "en_cours",
				lines = {
					"Prêt pour le prochain match ?",
				},
				default = true,
			},
			{
				id = "tout_fini",
				lines = {
					"Tu as tout gagné ici… pour l'instant.",
					"Rejoue les matchs pour améliorer tes notes.",
				},
			},
		},
		choices = {
			{
				label = "Voir les routes",
				action = "open:routes",
			},
			{
				label = "Reprendre la branche en cours",
				action = "open:routes:current",
				visible = "branch_in_progress",
			},
			{
				label = "À plus tard",
				action = "close",
			},
		},
	},
} :: { [string]: Dialogue }

NpcDialogues.CAPTAIN = {
	challenge = "On joue en 4v4 ? Premier à 3 buts ! (niv. %level%)",
	win = "Bien joué… Reviens quand tu veux une revanche.",
	loss = "Entraîne-toi et reviens !",
}

NpcDialogues.TOPICS = {
	{
		id = "recrutement",
		title = "Recruter",
		lines = {
			"Le pôle Invocation tire des joueurs contre de la Notoriété.",
			"×5 coûte moins cher que 5 tirages simples.",
			"Ta Notoriété débloque des raretés plus hautes.",
		},
	},
	{
		id = "effectif",
		title = "Effectif et formation",
		lines = {
			"Choisis tes titulaires : 4 en 4v4, 11 + 5 en 11v11.",
			"Les places vides sont comblées automatiquement.",
			"Chaque format a sa formation.",
		},
	},
	{
		id = "match4v4",
		title = "Le 4v4",
		lines = {
			"Défie un capitaine posé au bord d'un terrain.",
			"Premier à 3 buts, sans chrono.",
			"Rapide pour monter de niveau, mais seuls les 4 joueurs alignés gagnent de l'XP.",
		},
	},
	{
		id = "duels",
		title = "Les duels",
		lines = {
			"Le match se joue seul : tu décides aux duels.",
			"Fiable, risqué (+30 % ou −40 %), ou super-technique (PT).",
			"La puissance (stats + niveau) prime sur la technique.",
		},
	},
	{
		id = "niveau",
		title = "Niveau et histoire",
		lines = {
			"Ton niveau d'équipe = moyenne des titulaires.",
			"Chaque équipe de l'histoire demande un niveau minimum.",
			"Certaines étapes demandent aussi une mission.",
		},
	},
	{
		id = "entrainement",
		title = "Entraînement",
		requires = "quest:p1_c5_brumenoire",
		lines = {
			"L'entraînement fait monter les stats de tes joueurs.",
		},
	},
	{
		id = "routes",
		title = "Routes de match",
		requires = "quest:p1_c1_inscription",
		lines = {
			"Parle au PNJ des routes : Collège, Grand Stade, ou Lobby (les deux routes).",
			"Chaque branche : des matchs 11v11 de plus en plus durs.",
			"Gagne pour ouvrir les coffres et la branche suivante.",
			"Notes S / A / B / C selon l'écart et les duels.",
		},
	},
	{
		id = "tactiques",
		title = "Tactiques",
		requires = "quest:p1_c0_onze",
		lines = {
			"Tactique : placement de l'équipe avant le match.",
		},
	},
	{
		id = "super_tactiques",
		title = "Super tactiques",
		requires = "quest:p1_c6_revanche",
		lines = {
			"Super tactique : effet d'équipe activé pendant le match.",
		},
	},
	{
		id = "monnaies",
		title = "Monnaies",
		lines = {
			"Prestige : boutique et objets.",
			"Notoriété : recrues et raretés.",
		},
	},
} :: { Topic }

NpcDialogues.REVEALS = {
	{
		id = "station_invocation_p1_c0_niveau5",
		feature = "2e invocation ×5",
		quest = "p1_c0_niveau5",
		on = "done",
		bubble = "Recrute 5 joueurs de plus !",
		target = "station:invocation",
	},
	{
		id = "squad_p1_c0_onze",
		feature = "Compo 11 + formation 11v11",
		quest = "p1_c0_onze",
		on = "done",
		bubble = "Ton onze : choisis ta formation.",
		target = "squad",
	},
	{
		id = "station_tactics_p1_c0_onze",
		feature = "Pôle Tactiques (formation seulement, PAS les super tactiques)",
		quest = "p1_c0_onze",
		on = "done",
		bubble = "Tactiques : place ton équipe.",
		target = "station:tactics",
	},
	{
		id = "location_Field_p1_c0_onze",
		feature = "Stands du lobby (cosmétiques ; le stand des super tactiques reste caché jusqu'à la revanche)",
		quest = "p1_c0_onze",
		on = "done",
		bubble = "Les stands du lobby sont ouverts !",
		target = "location:Field",
	},
	{
		id = "station_training_p1_c5_brumenoire",
		feature = "Ateliers d'entraînement (les 7 ateliers apparaissent sur la pelouse)",
		quest = "p1_c5_brumenoire",
		on = "done",
		bubble = "Le carnet ouvre les ateliers !",
		target = "station:training",
	},
	{
		id = "npc_routes_college_p1_c1_inscription",
		feature = "Routes de match (Collège)",
		quest = "p1_c1_inscription",
		on = "done",
		bubble = "Parle à ce PNJ : routes de match.",
		target = "npc:routes_college",
	},
	{
		id = "station_match_p1_c1_inscription",
		feature = "Matchs d'histoire (pôle Match)",
		quest = "p1_c1_inscription",
		on = "done",
		bubble = "Pôle MATCH : le tournoi commence.",
		target = "station:match",
	},
	{
		id = "station_bus_p1_c3b_academie",
		feature = "Bus → Académie d'Élite",
		quest = "p1_c3b_academie",
		on = "started",
		bubble = "Le BUS mène à l'Académie.",
		target = "station:bus",
	},
	{
		id = "station_bus_p1_c6_revanche",
		feature = "Bus → Grand Stade + Route du Grand Stade (PNJ des routes du stade)",
		quest = "p1_c6_revanche",
		on = "done",
		bubble = "Le Grand Stade t'attend !",
		target = "station:bus",
	},
	{
		id = "titles_p1_c8_olympe",
		feature = "Titres",
		quest = "p1_c8_olympe",
		on = "done",
		bubble = "Les titres sont débloqués.",
	},
	{
		id = "titles_p1_c6_revanche",
		feature = "Super tactiques : 1re activation EN MATCH",
		quest = "p1_c6_revanche",
		on = "match",
		bubble = "Active ta super tactique !",
	},
	{
		id = "station_tactics_p1_c6_revanche",
		feature = "Pôle / stand / HUD des super tactiques",
		quest = "p1_c6_revanche",
		on = "done",
		bubble = "Tes super tactiques sont prêtes.",
		target = "station:tactics",
	},
} :: { Reveal }

local function fill(text: string, context: Context): string
	local result = string.gsub(text, "%%s", function()
		return context.coachName
	end)
	result = string.gsub(result, "%%quest%%", function()
		return context.questTitle or ""
	end)
	result = string.gsub(result, "%%level%%", function()
		return tostring(context.level or 1)
	end)
	result = string.gsub(result, "%%n%%", function()
		return tostring(context.claimable)
	end)
	return result
end

-- Réplique et choix d'un dialogue selon l'état : le premier état vrai (dans l'ordre des données), sinon l'état
-- « défaut ». Les choix à condition de visibilité (« claimable », « branch_in_progress ») sont filtrés.
function NpcDialogues.resolve(dialogueId: string, context: Context): Resolved?
	local dialogue = NpcDialogues.DIALOGUES[dialogueId]
	if not dialogue then
		return nil
	end
	local chosen: State? = nil
	local fallback: State? = nil
	for _, state in dialogue.states do
		if state.default then
			fallback = fallback or state
		elseif context.states[state.id] then
			chosen = state
			break
		end
	end
	local state = chosen or fallback
	if not state then
		return nil
	end
	local lines: { string } = {}
	for _, line in state.lines do
		table.insert(lines, fill(line, context))
	end
	local choices: { Choice } = {}
	for _, choice in dialogue.choices do
		if choice.visible == nil or context.flags[choice.visible] then
			table.insert(choices, { label = fill(choice.label, context), action = choice.action })
		end
	end
	return { name = dialogue.name, role = dialogue.role, state = state.id, lines = lines, choices = choices }
end

-- Réplique d'un capitaine 4v4 (« challenge » | « win » | « loss »).
function NpcDialogues.captainLine(kind: string, level: number): string
	local text = (NpcDialogues.CAPTAIN :: any)[kind] or NpcDialogues.CAPTAIN.challenge
	local result = string.gsub(text, "%%level%%", tostring(level))
	return result
end

return NpcDialogues
