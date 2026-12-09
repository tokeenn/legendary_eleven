--!strict
-- GÉNÉRÉ par tools/gen_match_anims.js depuis assets/blender/r15/export/r15_anims.json — ne pas modifier à la main
-- (sauf animationId, conservé à la régénération). Animations de match (MATCH-001, Claude Desktop).
-- `sequence` = KeyframeSequence synchronisée par Rojo dans Shared/MatchAnims (test en Studio, avant publication) ;
-- `animationId` = Animation publiée (production ; vide tant que le créateur n'a pas validé les animations).
-- `markers` = temps (s) des KeyframeMarkers « Hit » / « Land ».
-- `hitPoint` = point de contact au marqueur Hit, repère du HumanoidRootPart : ballon à ce point + son rayon vers −Z.

export type Anim = {
	sequence: string,
	animationId: string,
	duration: number,
	loop: boolean,
	priority: Enum.AnimationPriority,
	markers: { [string]: number },
	hitPoint: Vector3?,
}

local MatchAnims = {}

-- Gabarit des personnages animés (choix du créateur : R15 blocky officiel partout sauf les écrans de chargement).
MatchAnims.RIG = "R15"

MatchAnims.BALL_DIAMETER = 1.111 -- studs (Match_Ball.fbx)
-- Ballon de match usé v2 (Desktop, assets/blender/ball, 2026-12-05) : maillage Ø 1 stud + texture couleur.
MatchAnims.BALL_MESH = "rbxassetid://98070711567689"
MatchAnims.BALL_TEXTURE = "rbxassetid://104558534206647"
-- Ballon officiel du tournoi « Football Frontier » (Design, Match_Ball_Frontier.fbx, modèle Open Cloud 96404458978032) :
-- même maillage que le v2 (même id), autre texture ; la couleur et la normale viennent de son SurfaceAppearance.
-- Branché sur tous les matchs : rien dans la config d'un match ne distingue encore le tournoi des autres.
MatchAnims.BALL_MODEL_FRONTIER = 96404458978032
MatchAnims.BALL_COLOR_FRONTIER = "rbxassetid://136713243041566"
MatchAnims.BALL_NORMAL_FRONTIER = "rbxassetid://77766103218816"

MatchAnims.BY_ID = {
	Celebrate = {
		sequence = "R15_Celebrate",
		animationId = "rbxassetid://78437682267579",
		duration = 2,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	Defend = {
		sequence = "R15_Defend",
		animationId = "rbxassetid://122235824752455",
		duration = 1.3333,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	Dejected = {
		sequence = "R15_Dejected",
		animationId = "rbxassetid://113658898138108",
		duration = 1.5667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	Dribble = {
		sequence = "R15_Dribble",
		animationId = "rbxassetid://136032012383493",
		duration = 0.8,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = { Hit = 0.2 },
		hitPoint = Vector3.new(0.919, -3.041, -0.554),
	},
	DribbleSprint = {
		sequence = "R15_DribbleSprint",
		animationId = "rbxassetid://78291445724160",
		duration = 0.5333,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = { Hit = 0.1667 },
		hitPoint = Vector3.new(1.069, -3.142, -0.953),
	},
	GKReady = {
		sequence = "R15_GKReady",
		animationId = "rbxassetid://91256345022402",
		duration = 1.2,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	GKSave = {
		sequence = "R15_GKSave",
		animationId = "rbxassetid://89635117151115",
		duration = 1.3,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.4667, Land = 0.7 },
		hitPoint = Vector3.new(5.279, 1.089, 0.062),
	},
	Header = {
		sequence = "R15_Header",
		animationId = "rbxassetid://110650985042040",
		duration = 1.0333,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.4333, Land = 0.7333 },
		hitPoint = Vector3.new(0, 2.365, -1.428),
	},
	Idle = {
		sequence = "R15_Idle",
		animationId = "rbxassetid://111398033833058",
		duration = 2.1333,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = {},
		hitPoint = nil,
	},
	Pass = {
		sequence = "R15_Pass",
		animationId = "rbxassetid://114181317444262",
		duration = 0.7667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.2667 },
		hitPoint = Vector3.new(1.508, -2.807, -0.31),
	},
	Receive = {
		sequence = "R15_Receive",
		animationId = "rbxassetid://86522525372510",
		duration = 0.7,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.2333 },
		hitPoint = Vector3.new(0.751, -3.164, 0.015),
	},
	Run = {
		sequence = "R15_Run",
		animationId = "rbxassetid://129825020615638",
		duration = 0.5333,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = {},
		hitPoint = nil,
	},
	Shot = {
		sequence = "R15_Shot",
		animationId = "rbxassetid://131129631389362",
		duration = 1.1667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.3, Land = 0.6667 },
		hitPoint = Vector3.new(0.791, -2.656, -0.653),
	},
	Sprint = {
		sequence = "R15_Sprint",
		animationId = "rbxassetid://123790224935952",
		duration = 0.4667,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = {},
		hitPoint = nil,
	},
	Stop = {
		sequence = "R15_Stop",
		animationId = "rbxassetid://96971020441469",
		duration = 0.7667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	Tackle = {
		sequence = "R15_Tackle",
		animationId = "rbxassetid://80834195488515",
		duration = 1.1667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.3333, Land = 0.2667 },
		hitPoint = Vector3.new(-0.475, -2.737, -3.155),
	},
	Walk = {
		sequence = "R15_Walk",
		animationId = "rbxassetid://90753910244763",
		duration = 1.2,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = {},
		hitPoint = nil,
	},
} :: { [string]: Anim }

return MatchAnims
