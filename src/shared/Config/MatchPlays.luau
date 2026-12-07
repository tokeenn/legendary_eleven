--!strict
-- Séquences de jeu chorégraphiées (créateur, 2026-12-05). Le match est un enchaînement de séquences écrites :
-- • une séquence part d'une SITUATION (coup d'envoi, reprise de balle, perte de balle, touche, corner, relance du
--   gardien, faute, hors-jeu, arrêt…) et raconte une action complète qui se termine par un BUT si l'équipe gagne
--   toutes ses interactions (`steps`, la dernière est le tir) ;
-- • une seule interaction perdue lance la séquence prévue pour cette défaite (`lose` = situation de l'équipe
--   adverse), elle aussi écrite jusqu'au but ;
-- • l'issue d'une interaction ne dépend que des joueurs (stats, niveau, techniques, affinités) et du choix du coach :
--   aucun hasard (Interaction.resolveExact). Seul le CHOIX entre plusieurs séquences d'une même situation est tiré,
--   pour que chaque match soit différent.
-- Inspirées de schémas réels : relance courte, jeu long, une-deux, renversement, contre, débordement + centre,
-- repiquage, corner, touche. Les joueurs qui ne sont pas dans la séquence tiennent leur bloc (vue 3D).
--
-- Repère : celui de l'équipe qui ATTAQUE pendant la séquence, en unités de formation :
--   x 0 → 100 en largeur (petit x = gauche, côté « L »), y 0 = son but → 100 = but adverse (surface à y ≈ 84).
--   Les postes adverses (`def`) sont donnés dans ce même repère, sous le nom de LEUR poste (le RB adverse couvre
--   notre côté gauche).
-- Points : { t, x, y } : t en secondes depuis le début de la séquence ; le joueur y arrive à l'heure dite. Le temps
--   de la séquence s'arrête à chaque interaction et reprend si elle est gagnée.
-- Actions : { t, "pass", de, vers } : vers = poste de la même équipe ; le ballon suit le receveur.
-- Étapes : { t, kind = "duel" | "shot", attacker, defender, lose, keep? } : `lose` = situation suivante, pour
--   l'équipe adverse, ou pour la même équipe si `keep = true` (ex. tir détourné en corner).
-- `mirror = true` : variante gauche ↔ droite générée (id .. "_m"), postes et situations L ↔ R échangés.
-- Allure : 1 unité y ≈ 2,8 studs, 1 unité x ≈ 1,9 studs (Stade National) ; conduite ≈ 4 unités y / s.

export type Point = { number }
export type Action = { any }
export type Step = {
	t: number,
	kind: "duel" | "shot",
	attacker: string,
	defender: string,
	lose: string,
	keep: boolean?,
	-- Relais si le coach choisit la PASSE dans ce duel (sinon : le partenaire de la séquence le plus proche). Passe
	-- réussie : le relais prend le rôle du porteur pour la suite (c'est lui qui frappe), le porteur prend le sien.
	relay: string?,
}
export type Play = {
	id: string,
	situation: string,
	weight: number?,
	mirror: boolean?,
	ball: string, -- poste qui a le ballon au départ
	att: { [string]: { Point } },
	def: { [string]: { Point } },
	actions: { Action },
	steps: { Step },
	tree: string?, -- arbre du coup d'envoi auquel la séquence appartient (nil = séquence commune)
	when: { att: { string }?, def: { string }? }?, -- formes requises (PlayShape.tags) : variante de formation
}

local PlayShape = require(script.Parent.Parent.Match.PlayShape)

local MatchPlays = {}

-- Tempo de lecture des séquences (créateur, 2026-12-05 : « le jeu hors interactions est trop rapide ») : 1 seconde
-- écrite dure 1 / TEMPO secondes réelles ; allures et attentes du serveur suivent.
MatchPlays.TEMPO = 0.7

-- Postes écrits et place type (repère de SA propre équipe) : voir Match/PlayShape (qui joue quel poste selon la
-- formation : « LW » = ailier d'un 4-3-3, milieu gauche d'un 4-4-2, piston d'un 5-4-1…).
MatchPlays.ROLES = PlayShape.SPOTS

-- Types de séquences prévus par le créateur. Les situations présentes ici ont au moins une séquence.
-- À écrire ensuite : fautes (coups francs), hors-jeu, 6 mètres, pertes de balle sur passe interceptée.
MatchPlays.SITUATIONS = {
	kickoff = "coup d'envoi",
	save = "arrêt du gardien, relance",
	recovery_L = "reprise de balle du côté gauche",
	recovery_R = "reprise de balle du côté droit",
	recovery_C = "reprise de balle dans l'axe",
	corner_L = "corner à gauche",
	corner_R = "corner à droite",
	throw_in_L = "touche à gauche",
	throw_in_R = "touche à droite",
}

local BASE: { Play } = {
	{
		-- Coup d'envoi en retrait, renversement vers le latéral puis l'ailier ; il élimine son latéral, déborde et
		-- centre au premier poteau pour l'attaquant.
		id = "kickoff_flank",
		situation = "kickoff",
		tree = "k1",
		mirror = true,
		ball = "ST",
		att = {
			ST = { { 0, 50, 50 }, { 8, 55, 80 }, { 10.8, 52, 84 }, { 12, 46, 88 } },
			CM = { { 0, 50, 42 }, { 1.8, 50, 44 }, { 8, 42, 62 }, { 12, 45, 76 } },
			LB = { { 0, 15, 30 }, { 3.4, 15, 34 }, { 8, 20, 60 }, { 12, 22, 70 } },
			LW = { { 0, 12, 52 }, { 3.4, 12, 56 }, { 8, 12, 74 }, { 10.5, 13, 90 } },
			RW = { { 0, 88, 52 }, { 8, 85, 72 }, { 12, 70, 86 } },
		},
		def = {
			RB = { { 0, 15, 72 }, { 8, 14, 79 }, { 10.5, 16, 86 } },
			CB = { { 0, 50, 82 }, { 12, 50, 90 } },
			GK = { { 0, 50, 96 }, { 12, 47, 95 } },
		},
		actions = {
			{ 0.4, "pass", "ST", "CM" },
			{ 1.8, "pass", "CM", "LB" },
			{ 3.4, "pass", "LB", "LW" },
			{ 10.8, "pass", "LW", "ST" },
		},
		steps = {
			{ t = 8, kind = "duel", attacker = "LW", defender = "RB", lose = "recovery_R" },
			{ t = 12.2, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- Coup d'envoi joué dans l'axe : le milieu passe son vis-à-vis, une-deux avec l'attaquant, passe en profondeur.
		id = "kickoff_central",
		situation = "kickoff",
		tree = "k2",
		ball = "ST",
		att = {
			ST = {
				{ 0, 50, 50 },
				{ 0.4, 50, 52 },
				{ 4.5, 52, 66 },
				{ 5.1, 52, 70 },
				{ 6.3, 52, 70 },
				{ 9.5, 56, 86 },
			},
			CM = { { 0, 50, 42 }, { 4.5, 50, 52 }, { 6.3, 48, 64 }, { 9.5, 48, 74 } },
			LW = { { 0, 12, 52 }, { 9.5, 22, 80 } },
			RW = { { 0, 88, 52 }, { 9.5, 78, 80 } },
		},
		def = {
			CM = { { 0, 50, 60 }, { 4.5, 50, 56 }, { 6, 46, 58 } },
			CB = { { 0, 50, 80 }, { 9.5, 54, 88 } },
			GK = { { 0, 50, 96 }, { 9.5, 52, 94 } },
		},
		actions = {
			{ 0.4, "pass", "ST", "CM" },
			{ 5.1, "pass", "CM", "ST" },
			{ 6.3, "pass", "ST", "CM" },
			{ 7.3, "pass", "CM", "ST" },
		},
		steps = {
			{ t = 4.5, kind = "duel", attacker = "CM", defender = "CM", lose = "recovery_C" },
			-- Frappe détournée par le gardien : corner pour l'attaque.
			{ t = 9.6, kind = "shot", attacker = "ST", defender = "GK", lose = "corner_R", keep = true },
		},
	},
	{
		-- Le latéral reprend le ballon, sécurise vers son gardien, qui relance long sur le milieu excentré ; percée sur
		-- l'aile, passe à l'attaquant qui élimine le central et frappe.
		id = "recovery_via_keeper",
		situation = "recovery_L",
		mirror = true,
		ball = "LB",
		att = {
			LB = { { 0, 15, 20 }, { 1, 16, 22 }, { 6.5, 15, 34 } },
			GK = { { 0, 50, 5 }, { 1, 48, 6 } },
			LM = { { 0, 15, 40 }, { 3.2, 15, 46 }, { 6.5, 18, 56 }, { 9, 15, 72 } },
			CM = { { 0, 50, 36 }, { 6.5, 45, 48 }, { 12.5, 46, 70 } },
			ST = { { 0, 50, 60 }, { 9.3, 50, 78 }, { 11, 52, 82 }, { 12.5, 54, 88 } },
		},
		def = {
			RM = { { 0, 15, 62 }, { 6.5, 17, 61 }, { 8, 16, 64 } },
			CB = { { 0, 50, 80 }, { 11, 51, 84 }, { 12.5, 52, 90 } },
			GK = { { 0, 50, 96 }, { 12.5, 52, 94 } },
		},
		actions = { { 1, "pass", "LB", "GK" }, { 3.2, "pass", "GK", "LM" }, { 9.3, "pass", "LM", "ST" } },
		steps = {
			{ t = 6.5, kind = "duel", attacker = "LM", defender = "RM", lose = "recovery_R" },
			{ t = 11, kind = "duel", attacker = "ST", defender = "CB", lose = "recovery_C" },
			{ t = 12.6, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- Reprise dans l'axe : le central relance au sol, le milieu passe son adversaire et renverse à droite ; l'ailier
		-- élimine son latéral et repique dans l'axe pour frapper.
		id = "recovery_switch",
		situation = "recovery_C",
		ball = "CB",
		att = {
			CB = { { 0, 50, 15 }, { 4.5, 50, 22 } },
			CM = { { 0, 50, 30 }, { 1, 48, 34 }, { 4.5, 50, 48 }, { 9.5, 56, 60 } },
			RW = { { 0, 86, 50 }, { 5.5, 86, 64 }, { 9.5, 88, 78 }, { 12, 70, 86 } },
			ST = { { 0, 50, 60 }, { 12, 45, 90 } },
		},
		def = {
			CM = { { 0, 50, 60 }, { 4.5, 50, 53 } },
			LB = { { 0, 84, 74 }, { 9.5, 86, 83 }, { 12, 76, 88 } },
			GK = { { 0, 50, 96 }, { 12, 55, 95 } },
		},
		actions = { { 1, "pass", "CB", "CM" }, { 5.5, "pass", "CM", "RW" } },
		steps = {
			{ t = 4.5, kind = "duel", attacker = "CM", defender = "CM", lose = "recovery_C" },
			-- Le latéral gagne en dégageant en touche : touche pour son équipe (de son côté gauche).
			{ t = 9.5, kind = "duel", attacker = "RW", defender = "LB", lose = "throw_in_L" },
			{ t = 12.1, kind = "shot", attacker = "RW", defender = "GK", lose = "save" },
		},
	},
	{
		-- Arrêt du gardien, relance courte : central, milieu qui passe son vis-à-vis, passe en profondeur.
		id = "save_short",
		situation = "save",
		mirror = true,
		ball = "GK",
		att = {
			GK = { { 0, 50, 5 }, { 1, 50, 6 } },
			RCB = { { 0, 68, 14 }, { 0.8, 70, 16 } },
			CM = { { 0, 50, 30 }, { 2.6, 55, 36 }, { 6, 52, 50 }, { 9.5, 52, 62 } },
			ST = { { 0, 50, 62 }, { 6, 50, 68 }, { 9.5, 56, 86 } },
			LW = { { 0, 14, 52 }, { 9.5, 24, 80 } },
		},
		def = {
			CM = { { 0, 50, 62 }, { 6, 52, 55 } },
			CB = { { 0, 50, 80 }, { 9.5, 52, 88 } },
			GK = { { 0, 50, 96 }, { 9.5, 53, 94 } },
		},
		actions = { { 0.8, "pass", "GK", "RCB" }, { 2.6, "pass", "RCB", "CM" }, { 7, "pass", "CM", "ST" } },
		steps = {
			{ t = 6, kind = "duel", attacker = "CM", defender = "CM", lose = "recovery_C" },
			{ t = 9.6, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- Arrêt du gardien, dégagement long : duel aérien de l'attaquant, qui se retourne et file au but.
		id = "save_long",
		situation = "save",
		weight = 0.7,
		ball = "GK",
		att = {
			GK = { { 0, 50, 5 } },
			ST = { { 0, 50, 64 }, { 3, 50, 60 }, { 8.5, 54, 86 } },
			LW = { { 0, 14, 58 }, { 3.2, 18, 64 }, { 8.5, 26, 80 } },
			RW = { { 0, 86, 58 }, { 3.2, 82, 64 }, { 8.5, 74, 80 } },
		},
		def = {
			CB = { { 0, 50, 72 }, { 3, 50, 64 }, { 8.5, 52, 84 } },
			GK = { { 0, 50, 96 }, { 8.5, 52, 94 } },
		},
		actions = { { 1.2, "pass", "GK", "ST" } },
		steps = {
			{ t = 3.2, kind = "duel", attacker = "ST", defender = "CB", lose = "recovery_C" },
			{ t = 8.6, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- Corner rentrant : l'attaquant prend le dessus sur le central de la tête, puis la frappe contre le gardien.
		id = "corner_header",
		situation = "corner_L",
		mirror = true,
		ball = "LW",
		att = {
			LW = { { 0, 2, 99 } },
			ST = { { 0, 56, 84 }, { 2.4, 48, 90 } },
			CM = { { 0, 50, 76 }, { 2.4, 52, 82 } },
			RW = { { 0, 70, 86 }, { 2.4, 62, 92 } },
		},
		def = {
			CB = { { 0, 50, 92 }, { 2.4, 48, 92 } },
			GK = { { 0, 50, 97 }, { 2.4, 48, 96 } },
		},
		actions = { { 1, "pass", "LW", "ST" } },
		steps = {
			{ t = 2.4, kind = "duel", attacker = "ST", defender = "CB", lose = "recovery_C" },
			{ t = 2.9, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- Touche courte sur l'ailier, qui élimine le latéral et centre en retrait pour le milieu.
		id = "throw_in_cutback",
		situation = "throw_in_L",
		mirror = true,
		ball = "LB",
		att = {
			LB = { { 0, 1, 60 }, { 4, 10, 64 } },
			LW = { { 0, 12, 64 }, { 1, 12, 66 }, { 4, 12, 76 }, { 6, 14, 90 } },
			CM = { { 0, 45, 62 }, { 7.2, 44, 85 } },
			ST = { { 0, 52, 78 }, { 7.2, 56, 92 } },
		},
		def = {
			RB = { { 0, 14, 74 }, { 4, 13, 80 }, { 6, 16, 88 } },
			GK = { { 0, 50, 96 }, { 7.2, 48, 95 } },
		},
		actions = { { 0.6, "pass", "LB", "LW" }, { 6.2, "pass", "LW", "CM" } },
		steps = {
			{ t = 4, kind = "duel", attacker = "LW", defender = "RB", lose = "recovery_R" },
			{ t = 7.3, kind = "shot", attacker = "CM", defender = "GK", lose = "save" },
		},
	},
	-- ═══ Arbres des coups d'envoi (créateur, 2026-12-05) ═══════════════════════════════════════════════════════
	-- Chaque coup d'envoi ouvre son arbre (`tree`) : ses défaites mènent d'abord aux séquences écrites pour lui (même
	-- `tree`), puis aux séquences communes. Variantes de formation : `when` (back3 / back5, front2…).
	-- Les joueurs non cités jouent la partition collective (PlayShape : appels, montées, repli, blocs).
	{
		-- k1 · variante 3 / 5 défenseurs : le piston gauche prend tout le couloir, centre pour l'avant-centre.
		id = "kickoff_flank_wb",
		situation = "kickoff",
		tree = "k1",
		mirror = true,
		when = { att = { "back3", "back5" } },
		ball = "ST",
		att = {
			ST = { { 0, 50, 50 }, { 0.4, 50, 52 }, { 8, 48, 76 }, { 10, 46, 86 }, { 11.2, 46, 88 } },
			CM = { { 0, 50, 42 }, { 0.4, 50, 42 }, { 1.8, 46, 40 }, { 8, 44, 64 } },
			LCB = { { 0, 30, 22 }, { 1.8, 28, 24 }, { 3.2, 26, 28 } },
			LWB = { { 0, 12, 40 }, { 3.2, 10, 46 }, { 8, 10, 74 }, { 10, 12, 86 } },
			RS = { { 0, 58, 62 }, { 10, 60, 86 } },
		},
		def = {
			RB = { { 0, 15, 66 }, { 8, 12, 76 }, { 9, 14, 82 } },
			CB = { { 0, 50, 82 }, { 11.2, 50, 90 } },
			GK = { { 0, 50, 96 }, { 11.2, 49, 95 } },
		},
		actions = {
			{ 0.4, "pass", "ST", "CM" },
			{ 1.8, "pass", "CM", "LCB" },
			{ 3.2, "pass", "LCB", "LWB" },
			{ 10, "pass", "LWB", "ST" },
		},
		steps = {
			{ t = 8, kind = "duel", attacker = "LWB", defender = "RB", lose = "recovery_R" },
			{ t = 11.3, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- k1 · défaite de l'ailier : le latéral adverse le stoppe et lance tout de suite son ailier dans le couloir
		-- libéré ; débordement, centre pour l'attaquant.
		id = "k1_rb_counter",
		situation = "recovery_R",
		tree = "k1",
		mirror = true,
		ball = "RB",
		att = {
			RB = { { 0, 86, 26 }, { 1.2, 88, 30 } },
			RW = { { 0, 80, 45 }, { 1.2, 86, 48 }, { 5, 88, 66 }, { 8, 86, 84 } },
			ST = { { 0, 55, 55 }, { 5, 52, 70 }, { 8.4, 48, 86 }, { 9.6, 48, 88 } },
			CM = { { 0, 55, 40 }, { 5, 58, 55 }, { 9.6, 56, 72 } },
		},
		def = {
			LB = { { 0, 78, 40 }, { 5, 86, 64 }, { 6.5, 84, 70 } },
			CB = { { 0, 50, 75 }, { 9.6, 50, 90 } },
			GK = { { 0, 50, 96 }, { 9.6, 49, 95 } },
		},
		actions = { { 1.2, "pass", "RB", "RW" }, { 8.4, "pass", "RW", "ST" } },
		steps = {
			{ t = 5, kind = "duel", attacker = "RW", defender = "LB", lose = "recovery_L" },
			{ t = 9.7, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- k2 · le milieu adverse gagne le duel dans le rond : passe immédiate dans la course de son attaquant entre
		-- les centraux.
		id = "k2_cm_counter",
		situation = "recovery_C",
		tree = "k2",
		ball = "CM",
		att = {
			CM = { { 0, 50, 46 }, { 0.8, 50, 48 }, { 4.2, 50, 62 } },
			ST = { { 0, 52, 62 }, { 0.8, 50, 64 }, { 4.2, 50, 80 }, { 6.5, 52, 88 } },
			LW = { { 0, 15, 55 }, { 6.5, 30, 84 } },
			RW = { { 0, 85, 55 }, { 6.5, 70, 84 } },
		},
		def = {
			CM = { { 0, 52, 50 }, { 4.2, 50, 60 } },
			CB = { { 0, 50, 82 }, { 4.2, 50, 82 }, { 5, 48, 84 } },
			GK = { { 0, 50, 96 }, { 6.5, 51, 95 } },
		},
		actions = { { 0.8, "pass", "CM", "ST" } },
		steps = {
			{ t = 4.2, kind = "duel", attacker = "ST", defender = "CB", lose = "recovery_C" },
			{ t = 6.6, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- k2 · frappe détournée en corner : corner joué à deux, le milieu élimine son vis-à-vis et centre au point de
		-- penalty.
		id = "k2_corner_short",
		situation = "corner_R",
		tree = "k2",
		ball = "RW",
		att = {
			RW = { { 0, 98, 99 }, { 1, 92, 95 } },
			CM = { { 0, 84, 94 }, { 0.6, 86, 93 }, { 1.8, 84, 90 } },
			ST = { { 0, 50, 84 }, { 3.6, 46, 90 } },
			LW = { { 0, 34, 86 }, { 3.6, 40, 92 } },
		},
		def = {
			LB = { { 0, 80, 90 }, { 1.8, 82, 90 }, { 2.6, 80, 92 } },
			CB = { { 0, 50, 92 }, { 3.6, 47, 92 } },
			GK = { { 0, 50, 97 }, { 3.6, 48, 96 } },
		},
		actions = { { 0.4, "pass", "RW", "CM" }, { 3, "pass", "CM", "ST" } },
		steps = {
			{ t = 1.8, kind = "duel", attacker = "CM", defender = "LB", lose = "recovery_L" },
			{ t = 3.6, kind = "duel", attacker = "ST", defender = "CB", lose = "recovery_C" },
			{ t = 4.1, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- k3 · coup d'envoi en jeu long : retrait au central, ballon long sur l'attaquant, duel aérien, remise pour le
		-- milieu qui arrive lancé et frappe.
		id = "kickoff_long",
		situation = "kickoff",
		tree = "k3",
		ball = "ST",
		att = {
			ST = { { 0, 50, 50 }, { 0.4, 50, 52 }, { 4.6, 52, 70 }, { 6, 50, 76 } },
			CM = {
				{ 0, 50, 42 },
				{ 0.4, 50, 42 },
				{ 1.6, 48, 40 },
				{ 5.2, 50, 64 },
				{ 7, 50, 76 },
				{ 8.4, 48, 85 },
			},
			LCB = { { 0, 36, 20 }, { 1.6, 36, 24 }, { 3.2, 38, 26 } },
			LW = { { 0, 12, 52 }, { 7, 20, 80 } },
			RW = { { 0, 88, 52 }, { 7, 80, 80 } },
		},
		def = {
			CB = { { 0, 50, 80 }, { 4.6, 52, 72 }, { 6, 52, 76 } },
			DM = { { 0, 50, 64 }, { 5.2, 54, 66 }, { 7, 54, 74 }, { 8.4, 54, 82 } },
			GK = { { 0, 50, 96 }, { 8.4, 49, 95 } },
		},
		actions = {
			{ 0.4, "pass", "ST", "CM" },
			{ 1.6, "pass", "CM", "LCB" },
			{ 3.2, "pass", "LCB", "ST" },
			{ 5.2, "pass", "ST", "CM" },
		},
		steps = {
			{ t = 4.6, kind = "duel", attacker = "ST", defender = "CB", lose = "recovery_C" },
			{ t = 8.5, kind = "shot", attacker = "CM", defender = "GK", lose = "save" },
		},
	},
	{
		-- k3 · variante à deux attaquants : déviation de la tête pour le second attaquant lancé dans le dos.
		id = "kickoff_long_twin",
		situation = "kickoff",
		tree = "k3",
		when = { att = { "front2" } },
		ball = "LS",
		att = {
			LS = { { 0, 46, 50 }, { 0.4, 46, 52 }, { 4.6, 46, 70 }, { 6, 44, 74 } },
			RS = { { 0, 54, 50 }, { 0.4, 56, 50 }, { 4.6, 60, 72 }, { 6.4, 56, 86 } },
			CM = { { 0, 50, 42 }, { 0.4, 50, 42 }, { 1.6, 48, 40 }, { 6.4, 50, 66 } },
			LCB = { { 0, 36, 20 }, { 1.6, 36, 24 }, { 3.2, 38, 26 } },
		},
		def = {
			CB = { { 0, 48, 80 }, { 4.6, 46, 72 }, { 6, 46, 76 } },
			LCB = { { 0, 58, 80 }, { 4.6, 60, 78 }, { 6.4, 58, 84 } },
			GK = { { 0, 50, 96 }, { 6.4, 52, 95 } },
		},
		actions = {
			{ 0.4, "pass", "LS", "CM" },
			{ 1.6, "pass", "CM", "LCB" },
			{ 3.2, "pass", "LCB", "LS" },
			{ 4.8, "pass", "LS", "RS" },
		},
		steps = {
			{ t = 4.6, kind = "duel", attacker = "LS", defender = "CB", lose = "recovery_C" },
			{ t = 6.5, kind = "shot", attacker = "RS", defender = "GK", lose = "save" },
		},
	},
	{
		-- k3 · le central adverse gagne le duel aérien : relance courte par la sentinelle, transversale vers l'ailier
		-- gauche, débordement et centre.
		id = "k3_cb_build",
		situation = "recovery_C",
		tree = "k3",
		ball = "CB",
		att = {
			CB = { { 0, 48, 28 }, { 1, 48, 30 } },
			DM = { { 0, 50, 38 }, { 1, 52, 40 }, { 4, 50, 48 } },
			LW = { { 0, 12, 55 }, { 4, 10, 60 }, { 7.5, 12, 76 }, { 9.5, 16, 88 } },
			ST = { { 0, 50, 62 }, { 9.6, 52, 86 }, { 10.8, 50, 88 } },
		},
		def = {
			ST = { { 0, 52, 30 }, { 1, 50, 34 }, { 4, 50, 42 } },
			RB = { { 0, 15, 72 }, { 7.5, 14, 78 }, { 9, 16, 84 } },
			CB = { { 0, 50, 82 }, { 10.8, 50, 90 } },
			GK = { { 0, 50, 96 }, { 10.8, 50, 95 } },
		},
		actions = { { 1, "pass", "CB", "DM" }, { 4, "pass", "DM", "LW" }, { 9.6, "pass", "LW", "ST" } },
		steps = {
			{ t = 7.5, kind = "duel", attacker = "LW", defender = "RB", lose = "recovery_R" },
			{ t = 10.9, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- k4 · combinaison à droite : le latéral monte, passe le milieu adverse, l'ailier élimine son latéral et
		-- repique dans l'axe pour frapper.
		id = "kickoff_right_combo",
		situation = "kickoff",
		tree = "k4",
		ball = "ST",
		att = {
			ST = { { 0, 50, 50 }, { 0.4, 50, 52 }, { 9.2, 46, 88 } },
			RCM = { { 0, 58, 42 }, { 0.4, 58, 42 }, { 1.8, 62, 44 }, { 9.2, 60, 74 } },
			RB = { { 0, 85, 22 }, { 1.8, 85, 30 }, { 4.2, 86, 44 }, { 5, 84, 50 } },
			RW = { { 0, 88, 52 }, { 4.8, 88, 62 }, { 7.2, 88, 76 }, { 9.2, 70, 86 } },
		},
		def = {
			LM = { { 0, 85, 58 }, { 4.2, 86, 46 }, { 5, 84, 48 } },
			LB = { { 0, 85, 74 }, { 7.2, 87, 78 }, { 8.2, 80, 82 } },
			CB = { { 0, 50, 82 }, { 9.2, 54, 88 } },
			GK = { { 0, 50, 96 }, { 9.2, 54, 95 } },
		},
		actions = { { 0.4, "pass", "ST", "RCM" }, { 1.8, "pass", "RCM", "RB" }, { 4.8, "pass", "RB", "RW" } },
		steps = {
			{ t = 4.2, kind = "duel", attacker = "RB", defender = "LM", lose = "recovery_L" },
			{ t = 7.2, kind = "duel", attacker = "RW", defender = "LB", lose = "recovery_L" },
			{ t = 9.3, kind = "shot", attacker = "RW", defender = "GK", lose = "save" },
		},
	},
	{
		-- k4 · récupération sur l'aile gauche adverse : le milieu gauche file dans le couloir, centre en retrait pour le
		-- milieu qui arrive.
		id = "k4_left_break",
		situation = "recovery_L",
		tree = "k4",
		ball = "LM",
		att = {
			LM = { { 0, 15, 45 }, { 3, 14, 60 }, { 5.5, 16, 78 } },
			CM = { { 0, 40, 45 }, { 5.8, 44, 80 }, { 6.8, 45, 85 } },
			ST = { { 0, 50, 60 }, { 5.8, 54, 88 } },
		},
		def = {
			RB = { { 0, 20, 62 }, { 3, 15, 62 }, { 4, 18, 66 } },
			CM = { { 0, 45, 55 }, { 5.8, 48, 72 } },
			CB = { { 0, 50, 80 }, { 5.8, 48, 86 } },
			GK = { { 0, 50, 96 }, { 6.8, 48, 95 } },
		},
		actions = { { 5.8, "pass", "LM", "CM" } },
		steps = {
			{ t = 3, kind = "duel", attacker = "LM", defender = "RB", lose = "recovery_R" },
			{ t = 6.9, kind = "shot", attacker = "CM", defender = "GK", lose = "save" },
		},
	},
	{
		-- k5 · relance depuis le gardien sous le pressing : retrait, circulation derrière, la sentinelle se retourne
		-- face à l'attaquant qui presse, transversale pour l'ailier gauche, centre.
		id = "kickoff_build_gk",
		situation = "kickoff",
		tree = "k5",
		ball = "ST",
		att = {
			ST = { { 0, 50, 50 }, { 0.4, 50, 52 }, { 7, 52, 64 }, { 13, 50, 86 }, { 14, 50, 88 } },
			CM = { { 0, 50, 42 }, { 0.4, 50, 42 }, { 1.8, 46, 38 }, { 8, 48, 56 } },
			LCB = { { 0, 36, 20 }, { 1.8, 34, 18 }, { 3, 34, 16 } },
			GK = { { 0, 50, 5 }, { 3, 50, 6 }, { 4.4, 50, 6 } },
			RCB = { { 0, 64, 20 }, { 4.4, 70, 14 } },
			DM = { { 0, 50, 30 }, { 5.8, 56, 24 }, { 6.6, 54, 26 } },
			LW = { { 0, 12, 52 }, { 7.6, 10, 58 }, { 11.5, 12, 76 }, { 13, 14, 84 } },
		},
		def = {
			ST = { { 0, 50, 60 }, { 4.4, 58, 30 }, { 6.6, 54, 30 } },
			RB = { { 0, 15, 70 }, { 11.5, 14, 74 }, { 12.5, 16, 80 } },
			CB = { { 0, 50, 80 }, { 14, 50, 90 } },
			GK = { { 0, 50, 96 }, { 14, 50, 95 } },
		},
		actions = {
			{ 0.4, "pass", "ST", "CM" },
			{ 1.8, "pass", "CM", "LCB" },
			{ 3, "pass", "LCB", "GK" },
			{ 4.4, "pass", "GK", "RCB" },
			{ 5.8, "pass", "RCB", "DM" },
			{ 7.6, "pass", "DM", "LW" },
			{ 13, "pass", "LW", "ST" },
		},
		steps = {
			{ t = 6.6, kind = "duel", attacker = "DM", defender = "ST", lose = "recovery_C" },
			{ t = 11.5, kind = "duel", attacker = "LW", defender = "RB", lose = "recovery_R" },
			{ t = 14.1, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
	{
		-- k5 · le pressing paie : l'attaquant adverse vole le ballon à la sentinelle aux abords de la surface, élimine
		-- le dernier central et frappe.
		id = "k5_high_steal",
		situation = "recovery_C",
		tree = "k5",
		ball = "ST",
		att = {
			ST = { { 0, 46, 74 }, { 1.6, 48, 80 }, { 2.8, 50, 84 } },
			AM = { { 0, 50, 58 }, { 2.8, 54, 76 } },
			LW = { { 0, 20, 60 }, { 2.8, 30, 82 } },
		},
		def = {
			RCB = { { 0, 40, 84 }, { 1.6, 48, 82 } },
			DM = { { 0, 48, 72 }, { 1.6, 50, 76 } },
			GK = { { 0, 50, 96 }, { 2.8, 50, 95 } },
		},
		actions = {},
		steps = {
			{ t = 1.6, kind = "duel", attacker = "ST", defender = "RCB", lose = "recovery_C" },
			{ t = 2.9, kind = "shot", attacker = "ST", defender = "GK", lose = "save" },
		},
	},
}

-- ─── Variantes en miroir ─────────────────────────────────────────────────────
-- Postes « L… » ↔ « R… » (LB, LCB, LM, LW) et situations « …_L » ↔ « …_R ».
local function swapSide(name: string): string
	local first = string.sub(name, 1, 1)
	if first == "L" then
		name = "R" .. string.sub(name, 2)
	elseif first == "R" then
		name = "L" .. string.sub(name, 2)
	end
	local tail = string.sub(name, -2)
	if tail == "_L" then
		name = string.sub(name, 1, -2) .. "R"
	elseif tail == "_R" then
		name = string.sub(name, 1, -2) .. "L"
	end
	return name
end

local function mirrorRoles(map: { [string]: { Point } }): { [string]: { Point } }
	local out = {}
	for role, points in map do
		local list = {}
		for i, p in points do
			list[i] = { p[1], 100 - p[2], p[3] }
		end
		out[swapSide(role)] = list
	end
	return out
end

local function mirrorWhen(
	when: { att: { string }?, def: { string }? }?
): { att: { string }?, def: { string }? }?
	if not when then
		return nil
	end
	local out = {}
	for key, list in { att = when.att, def = when.def } do
		local swapped = {}
		for i, tag in list do
			-- Postes (LW, LWB…) échangés ; formes (back3, front2) et ids de formation inchangés.
			swapped[i] = if PlayShape.SPOTS[tag] then swapSide(tag) else tag
		end
		out[key] = swapped
	end
	return out :: any
end

local function mirrorPlay(play: Play): Play
	local actions = {}
	for i, a in play.actions do
		actions[i] = { a[1], a[2], swapSide(a[3]), swapSide(a[4]) }
	end
	local steps = {}
	for i, s in play.steps do
		steps[i] = {
			t = s.t,
			kind = s.kind,
			attacker = swapSide(s.attacker),
			defender = swapSide(s.defender),
			lose = swapSide(s.lose),
			keep = s.keep,
			relay = if s.relay then swapSide(s.relay) else nil,
		}
	end
	return {
		id = play.id .. "_m",
		situation = swapSide(play.situation),
		weight = play.weight,
		tree = play.tree,
		when = mirrorWhen(play.when),
		ball = swapSide(play.ball),
		att = mirrorRoles(play.att),
		def = mirrorRoles(play.def),
		actions = actions,
		steps = steps,
	}
end

MatchPlays.LIST = {} :: { Play }
MatchPlays.BY_ID = {} :: { [string]: Play }
MatchPlays.BY_SITUATION = {} :: { [string]: { Play } }

local function register(play: Play)
	table.insert(MatchPlays.LIST, play)
	MatchPlays.BY_ID[play.id] = play
	local list = MatchPlays.BY_SITUATION[play.situation]
	if not list then
		list = {}
		MatchPlays.BY_SITUATION[play.situation] = list
	end
	table.insert(list, play)
end

for _, play in BASE do
	register(play)
	if play.mirror then
		register(mirrorPlay(play))
	end
end

-- Contrôle au chargement : situations atteignables couvertes, postes connus, dernière étape = tir.
for _, play in MatchPlays.LIST do
	for _, step in play.steps do
		if not MatchPlays.BY_SITUATION[step.lose] then
			warn(("[MatchPlays] %s mène à « %s », sans séquence"):format(play.id, step.lose))
		end
	end
	local last = play.steps[#play.steps]
	if not last or last.kind ~= "shot" then
		warn(("[MatchPlays] %s ne se termine pas par un tir"):format(play.id))
	end
	for _, map in { play.att, play.def } do
		for role in map do
			if not MatchPlays.ROLES[role] then
				warn(("[MatchPlays] %s : poste inconnu « %s »"):format(play.id, role))
			end
		end
	end
end

return MatchPlays
