--!strict
-- Réglages de l'intro de première connexion.

local IntroConfig = {}

-- Vidéo de l'intro téléversée sur Roblox (rendu Blender sans logo : assets/intro/Intro_LegendaryEleven.mp4).
-- Vide = intro rejouée en 3D sur la carte « Tilleuls » (secours).
IntroConfig.VIDEO_ID = ""

IntroConfig.FPS = 24
IntroConfig.LAST_FRAME = 790
-- Titre affiché par le jeu par-dessus la vidéo (le rendu ne contient pas de logo).
IntroConfig.TITLE_TEXT = "LEGENDARY ELEVEN" -- provisoire, en attendant le logo
IntroConfig.TITLE_IN_FRAME = 443
IntroConfig.TITLE_OUT_FRAME = 560
IntroConfig.LOAD_TIMEOUT = 8 -- secondes pour charger la vidéo, sinon intro 3D

return IntroConfig
