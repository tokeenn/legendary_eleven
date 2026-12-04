--!strict
-- Drapeaux de fonctionnalités (décisions du créateur, réversibles sans toucher aux données).
-- Les écoles restent dans les données et dans Config/Schools : on masque seulement l'affichage et le tirage.

local Features = {}

-- Décision du 2026-11-29 : l'usage des écoles n'est pas tranché. L'écusson et les couleurs de l'école de
-- départ restent affichés par défaut, mais le nom de l'école et le tirage d'école sont masqués.
Features.SCHOOLS_VISIBLE = false

-- Test en Studio : partie vierge, jamais sauvegardée (profil factice ProfileStore.Mock). Sans effet hors Studio.
-- ⚠ Remettre à false après le test du créateur (2026-12-01).
Features.DEV_FRESH_PROFILE = false

-- Test en Studio : partie de test qui saute l'onboarding (prénom/club/écusson + intro) pour jouer le tuto.
-- Sans effet hors Studio.
Features.DEV_SKIP_ONBOARDING = false

-- Titres (DEV-004) : débloqués après le 3e boss (BOSS_EVENTS.md). Le système de boss n'existe pas encore :
-- tirage et équipement fermés tant que ce drapeau est faux (en Studio, attribut « DevTitles » sur le joueur).
Features.TITLES_UNLOCKED = false

return Features
