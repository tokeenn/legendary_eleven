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

MatchAnims.BY_ID = {
	Celebrate = {
		sequence = "R15_Celebrate",
		animationId = "",
		duration = 2.6667,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	Defend = {
		sequence = "R15_Defend",
		animationId = "",
		duration = 1.3333,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	Dejected = {
		sequence = "R15_Dejected",
		animationId = "",
		duration = 1.6333,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	Dribble = {
		sequence = "R15_Dribble",
		animationId = "",
		duration = 0.8,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = { Hit = 0.2 },
		hitPoint = Vector3.new(1.319, -2.974, -0.79),
	},
	DribbleSprint = {
		sequence = "R15_DribbleSprint",
		animationId = "",
		duration = 0.5333,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = { Hit = 0.1667 },
		hitPoint = Vector3.new(1.069, -3.142, -0.953),
	},
	GKReady = {
		sequence = "R15_GKReady",
		animationId = "",
		duration = 1.2,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	GKSave = {
		sequence = "R15_GKSave",
		animationId = "",
		duration = 1.4333,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.5333, Land = 0.7667 },
		hitPoint = Vector3.new(7.281, 0.214, 0.4),
	},
	Header = {
		sequence = "R15_Header",
		animationId = "",
		duration = 1.1667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.5, Land = 0.8667 },
		hitPoint = Vector3.new(0, 3.103, -2.323),
	},
	Idle = {
		sequence = "R15_Idle",
		animationId = "",
		duration = 2,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = {},
		hitPoint = nil,
	},
	Pass = {
		sequence = "R15_Pass",
		animationId = "",
		duration = 0.9,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.3667 },
		hitPoint = Vector3.new(2.092, -2.64, 0.152),
	},
	Receive = {
		sequence = "R15_Receive",
		animationId = "",
		duration = 0.8333,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.2667 },
		hitPoint = Vector3.new(0.79, -3.522, 0.345),
	},
	Run = {
		sequence = "R15_Run",
		animationId = "",
		duration = 0.5333,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = {},
		hitPoint = nil,
	},
	Shot = {
		sequence = "R15_Shot",
		animationId = "",
		duration = 1.4333,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.5667, Land = 1 },
		hitPoint = Vector3.new(1.229, -2.502, -0.675),
	},
	Sprint = {
		sequence = "R15_Sprint",
		animationId = "",
		duration = 0.4667,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = {},
		hitPoint = nil,
	},
	Stop = {
		sequence = "R15_Stop",
		animationId = "",
		duration = 0.9,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = {},
		hitPoint = nil,
	},
	Tackle = {
		sequence = "R15_Tackle",
		animationId = "",
		duration = 1.3,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.3667, Land = 0.2667 },
		hitPoint = Vector3.new(-0.498, -1.96, -3.607),
	},
	Walk = {
		sequence = "R15_Walk",
		animationId = "",
		duration = 1.2,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = {},
		hitPoint = nil,
	},
} :: { [string]: Anim }

return MatchAnims
