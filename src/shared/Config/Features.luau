--!strict
-- Drapeaux de fonctionnalités (décisions du créateur, réversibles sans toucher aux données).
-- Les écoles restent dans les données et dans Config/Schools : on masque seulement l'affichage et le tirage.

local Features = {}

-- Décision du 2026-11-29 : l'usage des écoles n'est pas tranché. L'écusson et les couleurs de l'école de
-- départ restent affichés par défaut, mais le nom de l'école et le tirage d'école sont masqués.
Features.SCHOOLS_VISIBLE = false

-- Match en 3D sur la pelouse du Stade National (MATCH-001, client/Match/MatchView) : désactivé tant qu'il n'est pas
-- validé en Play ; l'écran de match 2D reste la référence.
Features.MATCH_3D = false

-- Test en Studio : partie vierge, jamais sauvegardée (profil factice ProfileStore.Mock). Sans effet hors Studio.
-- ⚠ Remettre à false après le test du créateur (2026-12-01).
Features.DEV_FRESH_PROFILE = true

-- Match v2 (MATCH-003) : boucle de possession + interactions au ralenti (shared/Match/Possession).
-- Faux = ancien moteur (duels abstraits). Branché sur le mode « story » uniquement.
Features.MATCH_V2 = false

-- Titres (DEV-004) : débloqués après le 3e boss (BOSS_EVENTS.md). Le système de boss n'existe pas encore :
-- tirage et équipement fermés tant que ce drapeau est faux (en Studio, attribut « DevTitles » sur le joueur).
Features.TITLES_UNLOCKED = false

return Features
