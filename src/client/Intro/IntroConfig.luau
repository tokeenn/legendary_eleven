--!strict
-- Réglages de l'intro de première connexion.

local IntroConfig = {}

-- Vidéo de l'intro téléversée sur Roblox (rendu Blender sans logo : assets/intro/Intro_LegendaryEleven.mp4).
-- Vide = intro rejouée en 3D sur la carte « Tilleuls » (secours).
IntroConfig.VIDEO_ID = ""

IntroConfig.FPS = 24
IntroConfig.LAST_FRAME = 790
-- Titre affiché par le jeu par-dessus la vidéo (le rendu ne contient pas de logo).
IntroConfig.TITLE_TEXT = "LEGENDS ELEVEN" -- dernier recours si les planches du logo ne sont pas téléversées (UI-015)
-- Logo en image (identifiant rbxassetid://…) : vide = titre en texte ci-dessus.
IntroConfig.LOGO_IMAGE = ""
-- Minutage (images à 24 i/s) : impact 18,5 s, reflets 19,0 s et 21,2 s, sortie 22,8 s.
IntroConfig.TITLE_IN_FRAME = 444
IntroConfig.TITLE_SHINE_FRAMES = { 456, 509 }
IntroConfig.TITLE_OUT_FRAME = 548
IntroConfig.LOAD_TIMEOUT = 8 -- secondes pour charger la vidéo, sinon intro 3D

return IntroConfig
