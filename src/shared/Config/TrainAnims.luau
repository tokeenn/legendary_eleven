--!strict
-- GÉNÉRÉ par tools/gen_train_anims.js depuis assets/blender/training/export/r15_training.json — ne pas modifier à la main
-- (sauf animationId, conservé à la régénération). Animations R15 des ateliers d'entraînement (TRAIN-001).
-- `sequence` = KeyframeSequence synchronisée par Rojo dans Shared/TrainAnims (repli de test en Studio) ;
-- `animationId` = Animation publiée via Open Cloud (production).

export type Anim = {
	sequence: string,
	animationId: string,
	duration: number,
	loop: boolean,
	priority: Enum.AnimationPriority,
	markers: { [string]: number },
}

local TrainAnims = {}

TrainAnims.RIG = "R15"

TrainAnims.BY_ID = {
	Train_Body = {
		sequence = "R15_Train_Body",
		animationId = "rbxassetid://82964877636771",
		duration = 1.0667,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = {},
	},
	Train_Control = {
		sequence = "R15_Train_Control",
		animationId = "rbxassetid://128895181924460",
		duration = 0.8,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = { Touch = 0.1667, Touch2 = 0.5667 },
	},
	Train_Guard = {
		sequence = "R15_Train_Guard",
		animationId = "rbxassetid://71461260787720",
		duration = 1.6,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = { Save = 0.4333, Save2 = 1.1 },
	},
	Train_Guts = {
		sequence = "R15_Train_Guts",
		animationId = "rbxassetid://93950512729863",
		duration = 1.3333,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = { Hit = 0.2333, Hit2 = 0.8333 },
	},
	Train_Kick = {
		sequence = "R15_Train_Kick",
		animationId = "rbxassetid://101394950652639",
		duration = 1.2,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = { Impact = 0.4333 },
	},
	Train_Speed = {
		sequence = "R15_Train_Speed",
		animationId = "rbxassetid://124235745073157",
		duration = 0.4,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = {},
	},
	Train_Stamina = {
		sequence = "R15_Train_Stamina",
		animationId = "rbxassetid://95575250532645",
		duration = 0.8,
		loop = true,
		priority = Enum.AnimationPriority.Action,
		markers = {},
	},
	Train_Success = {
		sequence = "R15_Train_Success",
		animationId = "rbxassetid://104653074630453",
		duration = 1.3333,
		loop = false,
		priority = Enum.AnimationPriority.Action,
		markers = { Hold = 0.5667 },
	},
} :: { [string]: Anim }

return TrainAnims
