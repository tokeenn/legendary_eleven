--!strict
-- GÉNÉRÉ par tools/gen_match_entrance.js — ne pas éditer à la main.
-- Entrée des joueurs et des coachs avant le coup d'envoi (Claude Desktop, 2026-12-04, demande du créateur).
-- Repère terrain : origine au centre de la pelouse, x = sens d'attaque de l'équipe à domicile,
-- z = x:Cross(Vector3.yAxis), studs ; points 2D = { x, z }. Caméras : pos / lookAt relatifs au point « rel ».
-- Règles (Desktop / créateur) :
--   • passable après 3 s
--   • après ALIGNEMENT : phase FORMATION — chaque joueur rejoint en Entree_Walk (puis course si > 40 studs) son poste de la formation choisie, se tourne vers le but adverse et prend l'attente de match
--   • coup d'envoi SEULEMENT quand tous les joueurs sont à leur poste ET que le bouton PRÊT est validé : par les deux coachs en joueur contre joueur ; par le joueur seul contre le bot (le bot est prêt d'office). Pendant l'attente : caméra large sur la formation, temps non décompté
--   • PRÊT validé → séquence KICKOFF (sequences.json) puis le match
--   • joueurs : Entree_Walk le long de path (vitesse walkSpeed), à l'arrivée se tournent vers facing puis Entree_LineupIdle
--   • à ALIGNEMENT + 0,5 s : domicile Entree_Wave, extérieur Entree_Clap (décalage aléatoire 0–0,4 s par joueur)
--   • coachs : avatars Roblox des deux joueurs ; contre le bot, le coach PNJ adverse
--   • format rapide (4v4) : mêmes règles avec n = 4 ; les terrains 4v4 n'ont pas de tunnel : partir du repère Captain le plus proche (court_*.json)
--   • ambiance propre à chaque stade (lumières, effets) : StadiumFX, pas dans ces données

export type Anim = { id: string, duration: number, loop: boolean }
export type Walker = { order: number, startDelay: number, path: { { number } }, finish: string }
export type Coach = {
	startDelay: number,
	path: { { number } },
	walk: string,
	speed: number,
	onArrive: { string },
}
export type Layout = {
	lineupZ: number,
	facing: { number },
	teams: { home: { Walker }, away: { Walker } },
	coaches: { home: Coach, away: Coach },
}
export type Venue = {
	tunnel: { number },
	benchHome: { number },
	benchAway: { number },
	rot180: boolean?,
	full: Layout?,
	quick: Layout?,
}
export type Shot = {
	id: string,
	t: number,
	dur: number,
	rel: string,
	pos: { number },
	lookAt: { number },
	fov: number,
	dolly: { number },
}

local MatchEntrance = {}

MatchEntrance.WALK_SPEED = 7.5
MatchEntrance.SPACING = 4.6
MatchEntrance.SKIPPABLE_AFTER = 3 -- s

MatchEntrance.ANIMS = {
	Coach_ArmsCrossed = { id = "rbxassetid://133988345867344", duration = 2.133, loop = true },
	Coach_Salute = { id = "rbxassetid://70833289163197", duration = 1.8, loop = false },
	Coach_Walk = { id = "rbxassetid://124818831437935", duration = 1.333, loop = true },
	Entree_Clap = { id = "rbxassetid://94100386228289", duration = 1.333, loop = false },
	Entree_LineupIdle = { id = "rbxassetid://129131984227218", duration = 2.133, loop = true },
	Entree_Walk = { id = "rbxassetid://117137956535189", duration = 1.2, loop = true },
	Entree_Wave = { id = "rbxassetid://136839309329488", duration = 1.6, loop = false },
} :: { [string]: Anim }

MatchEntrance.SHOTS = {
	{
		id = "TUNNEL",
		t = 0,
		dur = 4,
		rel = "tunnel",
		pos = { 0, 4, -26 },
		lookAt = { 0, 4.5, 0 },
		fov = 50,
		dolly = { 0, 0, -10 },
	}, -- plan bas face au tunnel, les deux files sortent vers la caméra
	{
		id = "TRAVELLING",
		t = 4,
		dur = 5,
		rel = "lineup",
		pos = { -40, 6, 26 },
		lookAt = { 0, 4, 0 },
		fov = 46,
		dolly = { 60, 0, 0 },
	}, -- travelling latéral le long des files qui rejoignent la ligne
	{
		id = "ALIGNEMENT",
		t = 9,
		dur = 4.5,
		rel = "lineup",
		pos = { 0, 7, 34 },
		lookAt = { 0, 4, 0 },
		fov = 52,
		dolly = { 0, -1, -6 },
	}, -- plan frontal large : alignement, Entree_Wave (domicile) puis Entree_Clap (extérieur)
	{
		id = "COACHS",
		t = 13.5,
		dur = 3.5,
		rel = "benchHome",
		pos = { 16, 5, 14 },
		lookAt = { 0, 3.5, 0 },
		fov = 48,
		dolly = { -6, 0, 0 },
	}, -- les deux coachs (avatars des joueurs) rejoignent leur banc, Coach_Salute à l'arrivée
} :: { Shot }

MatchEntrance.VENUES = {
	NationalStadium = {
		tunnel = { 0, 179.5 },
		benchHome = { -50, 141.1 },
		benchAway = { 50, 141.1 },
		full = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 7.55,
					path = { { 0, 179.5 }, { -50, 141.1 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 7.55,
					path = { { 0, 179.5 }, { 50, 141.1 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 179.5 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 179.5 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 179.5 }, { -50, 141.1 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 179.5 }, { 50, 141.1 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	InvasionNova = {
		tunnel = { -212.7, 0 },
		benchHome = { -60, 136.6 },
		benchAway = { 60, 136.6 },
		full = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 7.55,
					path = { { -212.7, 0 }, { -60, 136.6 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 7.55,
					path = { { -212.7, 0 }, { 60, 136.6 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -212.7, -3.2 }, { -182.7, 14.8 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -212.7, 3.2 }, { -182.7, 21.2 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { -212.7, 0 }, { -60, 136.6 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { -212.7, 0 }, { 60, 136.6 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	Tilleuls = {
		tunnel = { 0, 132 },
		benchHome = { -46, 128 },
		benchAway = { 46, 128 },
		full = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 7.55,
					path = { { 0, 132 }, { -46, 128 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 7.55,
					path = { { 0, 132 }, { 46, 128 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 132 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 132 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 132 }, { -46, 128 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 132 }, { 46, 128 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	EliteAcademy = {
		tunnel = { 0, 146 },
		benchHome = { -50, 141 },
		benchAway = { 50, 141 },
		full = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 7.55,
					path = { { 0, 146 }, { -50, 141 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 7.55,
					path = { { 0, 146 }, { 50, 141 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 146 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 146 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 146 }, { -50, 141 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 146 }, { 50, 141 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	PortGris = {
		tunnel = { 0, 143.026 },
		benchHome = { -49.994, 141.597 },
		benchAway = { 49.994, 141.597 },
		rot180 = true,
		full = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 7.55,
					path = { { 0, 143.026 }, { -49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 7.55,
					path = { { 0, 143.026 }, { 49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 143.026 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 143.026 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 143.026 }, { -49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 143.026 }, { 49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	RanchTornado = {
		tunnel = { 0, 150.168 },
		benchHome = { -49.994, 141.597 },
		benchAway = { 49.994, 141.597 },
		rot180 = true,
		full = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 7.55,
					path = { { 0, 150.168 }, { -49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 7.55,
					path = { { 0, 150.168 }, { 49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 150.168 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 150.168 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 150.168 }, { -49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 150.168 }, { 49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	VilleNeon = {
		tunnel = { -214.26, 152.839 },
		benchHome = { -49.994, 139.098 },
		benchAway = { 49.994, 139.098 },
		rot180 = true,
		full = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 7.55,
					path = { { -214.26, 152.839 }, { -49.994, 139.098 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 7.55,
					path = { { -214.26, 152.839 }, { 49.994, 139.098 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -217.46, 152.839 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -211.06, 152.839 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { -214.26, 152.839 }, { -49.994, 139.098 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { -214.26, 152.839 }, { 49.994, 139.098 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	Brumenoire = {
		tunnel = { 0, 153.739 },
		benchHome = { -49.994, 141.597 },
		benchAway = { 49.994, 141.597 },
		rot180 = true,
		full = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 4,
						startDelay = 2.2,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 20.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 5,
						startDelay = 2.75,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 25.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 6,
						startDelay = 3.3,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 30.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 7,
						startDelay = 3.85,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 34.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 8,
						startDelay = 4.4,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 39.3, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 9,
						startDelay = 4.95,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 43.9, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 10,
						startDelay = 5.5,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 48.5, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 7.55,
					path = { { 0, 153.739 }, { -49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 7.55,
					path = { { 0, 153.739 }, { 49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 153.739 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 153.739 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 153.739 }, { -49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 153.739 }, { 49.994, 141.597 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	Court_College = {
		tunnel = { 0, 45.016 },
		benchHome = { -34.284, 45.016 },
		benchAway = { 34.284, 45.016 },
		rot180 = true,
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 45.016 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 45.016 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 45.016 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 45.016 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 45.016 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 45.016 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 45.016 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 45.016 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 45.016 }, { -34.284, 45.016 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 45.016 }, { 34.284, 45.016 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	Court_Academy = {
		tunnel = { 0, 48.93 },
		benchHome = { -36.57, 48.93 },
		benchAway = { 36.57, 48.93 },
		rot180 = true,
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 48.93 }, { -36.57, 48.93 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 48.93 }, { 36.57, 48.93 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	Court_Stadium = {
		tunnel = { 0, 48.93 },
		benchHome = { -36.57, 48.93 },
		benchAway = { 36.57, 48.93 },
		rot180 = true,
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 48.93 }, { -36.57, 48.93 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 48.93 }, { 36.57, 48.93 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
	Court_Nova = {
		tunnel = { 0, 48.93 },
		benchHome = { -36.57, 48.93 },
		benchAway = { 36.57, 48.93 },
		rot180 = true,
		quick = {
			lineupZ = 18,
			facing = { 0, 1 },
			teams = {
				home = {
					{
						order = 0,
						startDelay = 0,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { -3.2, 48.93 }, { -3.2, 24 }, { -16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
				away = {
					{
						order = 0,
						startDelay = 0,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 2.5, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 1,
						startDelay = 0.55,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 7.1, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 2,
						startDelay = 1.1,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 11.7, 18 } },
						finish = "Entree_LineupIdle",
					},
					{
						order = 3,
						startDelay = 1.65,
						path = { { 3.2, 48.93 }, { 3.2, 24 }, { 16.3, 18 } },
						finish = "Entree_LineupIdle",
					},
				},
			},
			coaches = {
				home = {
					startDelay = 3.7,
					path = { { 0, 48.93 }, { -36.57, 48.93 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
				away = {
					startDelay = 3.7,
					path = { { 0, 48.93 }, { 36.57, 48.93 } },
					walk = "Coach_Walk",
					speed = 5.5,
					onArrive = { "Coach_Salute", "Coach_ArmsCrossed" },
				},
			},
		},
	},
} :: { [string]: Venue }

return MatchEntrance
