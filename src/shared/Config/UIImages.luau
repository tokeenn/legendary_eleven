--!strict
-- Images de l'interface Gala (fonds de bannière, vignettes de destination, recrue vedette).
-- Téléversées par le créateur (Gestionnaire de ressources → Images) ; coller ici l'identifiant de chaque image.
-- « rbxassetid://0 » = pas encore téléversée : l'écran affiche alors un fond nuit dégradé à la place.
-- Fichiers sources (assets/blender/…) indiqués à côté de chaque clé.

local UIImages = {}

UIImages.IMAGES = {
	-- Fonds des packs de recrutement (1920×1080)
	pack_tilleuls = "rbxassetid://122073540234414", -- tilleuls/renders/cozy/IntroPitch.png
	pack_elite = "rbxassetid://98788701191408", -- elite/renders/neutral_PitchView.png
	pack_tournoi = "rbxassetid://74130603747097", -- stade/renders/life_PitchLevel.png
	pack_cible = "rbxassetid://132651248266426", -- stade/renders/Aerial.png
	-- Destinations du bus (fond plein écran + vignette de la carte)
	travel_tilleuls = "rbxassetid://122073540234414", -- tilleuls/renders/cozy/IntroPitch.png (même image que pack_tilleuls)
	travel_academy = "rbxassetid://98788701191408", -- elite/renders/neutral_PitchView.png (même image que pack_elite)
	travel_stadium = "rbxassetid://132651248266426", -- stade/renders/Aerial.png
	travel_office = "rbxassetid://74130603747097", -- stade/renders/life_PitchLevel.png (vue du stade de la loge)
	-- Recrue vedette détourée (à droite de l'écran de recrutement)
	featured_recruit = "rbxassetid://135562336352264", -- ui/renders/featured_recruit.png (assets/ui/sprites/)
	-- Lueur radiale blanche (dégradé), à teinter par ImageColor3.
	sprite_glow = "rbxassetid://120194152256769", -- glow_radial.png
	-- Sprites « Arène » (blancs, fond transparent, teintés par ImageColor3) — assets/ui/sprites/
	sprite_slant_left = "rbxassetid://120638592003657", -- triangle_left.png (embout gauche, pente 0,32)
	sprite_slant_right = "rbxassetid://103611160640943", -- triangle_right.png (embout droit)
	sprite_slant = "rbxassetid://87794983050209", -- parallelogram.png (parallélogramme entier, tailles fixes)
	sprite_chevron = "rbxassetid://86162414245504", -- chevron.png
	sprite_star = "rbxassetid://87547705284595", -- star.png
	sprite_cell = "rbxassetid://99715342296435", -- cell_cut.png (cellule HUD à coins coupés)
	sprite_cell_ring = "rbxassetid://138651308013391", -- cell_cut_ring.png (contour de cellule)
	sprite_keychip = "rbxassetid://84325880253928", -- key_chip.png (pastille de touche)
	icon_coach = "rbxassetid://121462601477489", -- icon_coach.png
	icon_squad = "rbxassetid://115492229163352", -- icon_squad.png
	icon_training = "rbxassetid://127918488247161", -- icon_training.png
	icon_field = "rbxassetid://77628307816884", -- icon_field.png
	icon_recruit = "rbxassetid://86265350869762", -- icon_recruit.png
	icon_shop = "rbxassetid://120521245191144", -- icon_shop.png
	-- Monnaies (ART-004) — Robux : icône officielle, voir currency_robux
	currency_prestige = "rbxassetid://125769913677132", -- currency_prestige.png (trophée, tuile or)
	currency_notoriety = "rbxassetid://108170634141218", -- currency_notoriety.png (étoile et ondes, tuile magenta)
	currency_robux = "rbxasset://textures/ui/common/robux@3x.png", -- icône officielle Roblox, pas de téléversement
	-- Logo Legends Eleven et écrans de chargement (UI-015, téléversés par Claude Opus le 2026-11-30).
	logo_sheet_a = "rbxassetid://78606659534659", -- assets/ui/logo/LogoSheet_A.png (1024², ne pas redimensionner)
	logo_sheet_b = "rbxassetid://118235274798229", -- assets/ui/logo/LogoSheet_B.png (1024²)
	logo_main = "rbxassetid://80857617063874", -- assets/ui/logo/Logo_LegendsEleven.png
	loading_sakura = "rbxassetid://111251764036542", -- assets/ui/loading/Loading_Sakura_fond.png
	loading_energie = "rbxassetid://111579022979290", -- assets/ui/loading/Loading_Energie_fond.png
	loading_stade = "rbxassetid://126378886997950", -- assets/ui/loading/Loading_Stade_fond.png
} :: { [string]: string }

-- Identifiant d'une image, ou nil si elle n'est pas encore téléversée.
function UIImages.get(key: string): string?
	local id = UIImages.IMAGES[key]
	if id == nil or id == "rbxassetid://0" or id == "" then
		return nil
	end
	return id
end

return UIImages
