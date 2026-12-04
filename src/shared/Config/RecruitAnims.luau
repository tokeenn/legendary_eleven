--!strict
-- GÉNÉRÉ par tools/gen_recruit_anims.js depuis assets/blender/r15/export_recrue_holo/r15_recrue_holo.json — ne pas modifier à la main
-- (sauf animationId, conservé à la régénération). Animations R15 des hologrammes du hub et du recrutement (R15-001).
-- `sequence` = KeyframeSequence synchronisée par Rojo dans Shared/RecruitAnims (repli de test en Studio) ;
-- `animationId` = Animation publiée via Open Cloud (production).

export type Anim = {
	sequence: string,
	animationId: string,
	duration: number,
	loop: boolean,
	priority: Enum.AnimationPriority,
	markers: { [string]: number },
}

local RecruitAnims = {}

RecruitAnims.RIG = "R15"

RecruitAnims.BY_ID = {
	Celebrate_Common = {
		sequence = "R15_Celebrate_Common",
		animationId = "rbxassetid://94648128181314",
		duration = 1.9667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = {},
	},
	Celebrate_Epic = {
		sequence = "R15_Celebrate_Epic",
		animationId = "rbxassetid://107919553571654",
		duration = 3.9667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = {},
	},
	Celebrate_Legendary = {
		sequence = "R15_Celebrate_Legendary",
		animationId = "rbxassetid://88264446929509",
		duration = 4.9667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Burst = 2.0333 },
	},
	Celebrate_Mythic = {
		sequence = "R15_Celebrate_Mythic",
		animationId = "rbxassetid://83590100309465",
		duration = 5.9667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Land = 3.8333 },
	},
	Celebrate_Rare = {
		sequence = "R15_Celebrate_Rare",
		animationId = "rbxassetid://98068995309099",
		duration = 2.9667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = {},
	},
	Celebrate_Secret = {
		sequence = "R15_Celebrate_Secret",
		animationId = "rbxassetid://87116738966533",
		duration = 6.9667,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = {},
	},
	HoloCosmetic = {
		sequence = "R15_HoloCosmetic",
		animationId = "rbxassetid://132952870008202",
		duration = 4,
		loop = true,
		priority = Enum.AnimationPriority.Idle,
		markers = {},
	},
	HoloInvoc = {
		sequence = "R15_HoloInvoc",
		animationId = "rbxassetid://86710299040444",
		duration = 4,
		loop = true,
		priority = Enum.AnimationPriority.Idle,
		markers = {},
	},
	HoloPass = {
		sequence = "R15_HoloPass",
		animationId = "rbxassetid://86070116007198",
		duration = 1.6,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.2333, Receive = 1.0333 },
	},
	RecruitLineup = {
		sequence = "R15_RecruitLineup",
		animationId = "rbxassetid://72865118072601",
		duration = 2,
		loop = true,
		priority = Enum.AnimationPriority.Idle,
		markers = {},
	},
	RecruitWalk = {
		sequence = "R15_RecruitWalk",
		animationId = "rbxassetid://130877879984445",
		duration = 1.3333,
		loop = true,
		priority = Enum.AnimationPriority.Movement,
		markers = {},
	},
} :: { [string]: Anim }

return RecruitAnims
