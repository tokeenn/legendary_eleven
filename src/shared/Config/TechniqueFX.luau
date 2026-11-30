--!strict
-- Mise en scène des super-techniques (cinématique « cut-in » en match). Seule source de vérité de leur rendu.
-- Chaque technique de Config/Techniques reçoit un rendu : entrée explicite dans BY_TECHNIQUE, sinon défaut selon
-- son type (Shot / Dribble / Block / Catch) et son style. Les champs facultatifs (son, animation, modèle 3D,
-- portrait) se branchent sans toucher au code : il suffit de renseigner l'id quand l'asset existe.

local Techniques = require(script.Parent.Techniques)

-- Effets disponibles dans le lecteur (client/UI/TechniqueCinematic) :
--   blaze  : flammes en spirale, braises (tirs de puissance)
--   frost  : éclats de glace, lame blanche (tirs techniques, froid)
--   storm  : éclairs en zigzag, flash (vitesse, électricité)
--   gale   : traînées de vent en diagonale (dribbles rapides)
--   hand   : main / sceau géant qui surgit (arrêts)
--   wall   : mur / bouclier qui se dresse (blocages)
--   aura   : halo pulsé générique (mental, repli)
export type Preset = "blaze" | "frost" | "storm" | "gale" | "hand" | "wall" | "aura"

export type FX = {
	preset: Preset,
	color: Color3, -- couleur principale de l'effet
	accent: Color3, -- couleur secondaire (éclats, contour du nom)
	duration: number, -- durée totale de la cinématique (s)
	sound: string?, -- rbxassetid du son (facultatif)
	animation: string?, -- rbxassetid d'animation 3D du joueur (pour le match en 3D, facultatif)
	model: string?, -- nom d'un modèle d'effet dans ReplicatedStorage.TechniqueFX (facultatif)
	portrait: string?, -- clé Config/UIImages du portrait de cut-in (facultatif ; sinon portrait générique)
}

local TechniqueFX = {}

local rgb = Color3.fromRGB

-- Couleurs par style (accent de l'effet si rien n'est précisé).
TechniqueFX.STYLE_COLOR = {
	Power = rgb(255, 98, 31),
	Technique = rgb(46, 230, 255),
	Speed = rgb(255, 214, 51),
	Mind = rgb(181, 102, 255),
} :: { [string]: Color3 }

-- Rendu par défaut selon le type de technique.
TechniqueFX.KIND_PRESET = {
	Shot = "blaze",
	Dribble = "gale",
	Block = "wall",
	Catch = "hand",
} :: { [string]: Preset }

TechniqueFX.DEFAULT_DURATION = 1.7
-- Version courte avec « Réduire les animations » (nom affiché, sans effet ni secousse).
TechniqueFX.REDUCED_DURATION = 0.9

-- Rendus explicites (techniques originales actuelles).
TechniqueFX.BY_TECHNIQUE = {
	titan_palm = { preset = "hand", color = rgb(255, 196, 61), accent = rgb(255, 245, 200) },
	titan_palm_v2 = {
		preset = "hand",
		color = rgb(255, 196, 61),
		accent = rgb(140, 220, 255),
		duration = 1.9,
	},
	titan_palm_v3 = {
		preset = "hand",
		color = rgb(255, 170, 40),
		accent = rgb(255, 255, 255),
		duration = 2.1,
	},
	sunrise_wall = { preset = "wall", color = rgb(255, 150, 70), accent = rgb(255, 230, 160) },
	blazing_cyclone = { preset = "blaze", color = rgb(255, 98, 31), accent = rgb(255, 214, 51) },
	blazing_cyclone_v2 = {
		preset = "blaze",
		color = rgb(255, 60, 20),
		accent = rgb(255, 240, 120),
		duration = 2,
	},
	winter_blade = { preset = "frost", color = rgb(150, 225, 255), accent = rgb(255, 255, 255) },
	beat_drop = { preset = "gale", color = rgb(255, 214, 51), accent = rgb(255, 120, 200) },
	iron_rise = { preset = "wall", color = rgb(160, 175, 195), accent = rgb(46, 230, 255) },
} :: { [string]: { [string]: any } }

-- Rendu complet d'une technique (jamais nil pour une technique connue ; nil sinon).
function TechniqueFX.get(techniqueId: string): FX?
	local technique = Techniques.get(techniqueId)
	if not technique then
		return nil
	end
	local styleColor = TechniqueFX.STYLE_COLOR[technique.style] or rgb(255, 255, 255)
	local custom = TechniqueFX.BY_TECHNIQUE[techniqueId] or {}
	return {
		preset = custom.preset or TechniqueFX.KIND_PRESET[technique.kind] or "aura",
		color = custom.color or styleColor,
		accent = custom.accent or rgb(255, 255, 255),
		duration = custom.duration or TechniqueFX.DEFAULT_DURATION,
		sound = custom.sound,
		animation = custom.animation,
		model = custom.model,
		portrait = custom.portrait,
	}
end

return TechniqueFX
