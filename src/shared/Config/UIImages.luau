--!strict
-- Images de l'interface Gala (fonds de bannière, vignettes de destination, recrue vedette).
-- Téléversées par le créateur (Gestionnaire de ressources → Images) ; coller ici l'identifiant de chaque image.
-- « rbxassetid://0 » = pas encore téléversée : l'écran affiche alors un fond nuit dégradé à la place.
-- Fichiers sources (assets/blender/…) indiqués à côté de chaque clé.

local UIImages = {}

UIImages.IMAGES = {
	-- Fonds des packs de recrutement (1920×1080)
	pack_tilleuls = "rbxassetid://0", -- tilleuls/renders/cozy/IntroPitch.png
	pack_elite = "rbxassetid://0", -- elite/renders/neutral_PitchView.png
	pack_tournoi = "rbxassetid://0", -- stade/renders/life_PitchLevel.png
	pack_cible = "rbxassetid://0", -- stade/renders/Aerial.png
	-- Destinations du bus (fond plein écran + vignette de la carte)
	travel_tilleuls = "rbxassetid://0", -- tilleuls/renders/cozy/IntroPitch.png (même image que pack_tilleuls)
	travel_academy = "rbxassetid://0", -- elite/renders/neutral_PitchView.png (même image que pack_elite)
	travel_stadium = "rbxassetid://0", -- stade/renders/Aerial.png
	travel_office = "rbxassetid://0", -- stade/renders/life_PitchLevel.png (vue du stade de la loge)
	-- Recrue vedette détourée (à droite de l'écran de recrutement)
	featured_recruit = "rbxassetid://0", -- ui/renders/featured.png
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
