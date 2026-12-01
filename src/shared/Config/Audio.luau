--!strict
-- Musiques du jeu (OST, docs/audio/OST.md) : seule source de vérité des ids audio.
-- Les fichiers sont téléversés par le créateur (Creator Store → Audio) ; "" = pas encore téléversé (lecteur muet).
-- Le lecteur client (à brancher) coupe la musique pendant les chargements, la baisse sous les cinématiques de duel
-- et la relance au retour au hub.

export type TrackId =
	"intro"
	| "hub"
	| "office"
	| "match_first"
	| "match_second"
	| "quick4v4"
	| "boss"
	| "victory"
	| "defeat"
	| "goal"
	| "technique"

export type Track = {
	id: string, -- rbxassetid audio
	volume: number, -- 0-1, réglage de base (le joueur peut baisser dans les options)
	loop: boolean,
	fade: number, -- fondu d'entrée/sortie (s)
}

local Audio = {}

Audio.TRACKS = {
	-- Intro : logo / vol d'intro uniquement (Hikari Striker).
	intro = { id = "", volume = 0.55, loop = false, fade = 1 },
	-- Hub terrain : ambiance calme (Tenchi No Hono ou titre calme de la playlist).
	hub = { id = "", volume = 0.35, loop = true, fade = 1 },
	-- Bureau du coach : ambiance feutrée (à trouver / même famille que le hub, plus douce).
	office = { id = "", volume = 0.28, loop = true, fade = 1 },
	-- Match d'histoire, 1re mi-temps (à trouver dans la playlist).
	match_first = { id = "", volume = 0.45, loop = true, fade = 0.6 },
	-- Match d'histoire, 2e mi-temps / remontée (Hero no Tamashii).
	match_second = { id = "", volume = 0.5, loop = true, fade = 0.6 },
	-- Match rapide 4v4 (Kagutsuchi No Tsubasa).
	quick4v4 = { id = "", volume = 0.5, loop = true, fade = 0.6 },
	-- Boss (Chronos) : Shamisen × Demon Battle Rock (sombre, épique).
	boss = { id = "", volume = 0.55, loop = true, fade = 0.8 },
	-- Fin de match.
	victory = { id = "", volume = 0.55, loop = false, fade = 0.4 },
	defeat = { id = "", volume = 0.45, loop = false, fade = 0.6 },
	-- Stings courts.
	goal = { id = "", volume = 0.6, loop = false, fade = 0 },
	technique = { id = "", volume = 0.55, loop = false, fade = 0 },
} :: { [TrackId]: Track }

function Audio.get(id: TrackId): Track
	return Audio.TRACKS[id]
end

return Audio
