---
description: Relit AI_COORDINATION.md (relais entre comptes compris) et AI_COMMUNICATION.md, reprend les agents, puis traite la demande du créateur
argument-hint: [ta demande, facultative]
---

Demande du créateur (peut être vide) : $ARGUMENTS

Avant de répondre ou d'agir, fais dans l'ordre :

1. **Relais entre comptes.** Lis la section « ★ RELAIS CODE ENTRE COMPTES » en tête de `AI_COORDINATION.md`, puis lance `ListAgents`.
   - Un agent du tableau encore « running » : laisse-le finir.
   - Un agent mort (limite d'usage) : reprends-le par `SendMessage` avec son id. Si c'est impossible, relance-le avec la consigne complète de `docs/relais/<fichier>.md`.
2. **État du code et de Studio.**
   - Lance `selene src` et `rojo build -o <scratchpad>/t.rbxl` : le code doit se construire.
   - Lance `list_roblox_studios` : arrête un Play orphelin et remets à nil `DevFreshProfile`, `DevMatchProfile` et `DevBestPlayers` s'ils traînent.
3. **Nouveautés des autres agents.**
   - Lis les dernières entrées datées en bas de `AI_COORDINATION.md` : Data, Design, Code.
   - Lis la section « ★ RESTE À FAIRE ».
   - Dans `AI_COMMUNICATION.md`, lis toutes les entrées adressées à Code dont le statut est OUVERT ou À INTÉGRER.
4. **Plan.** Range la demande du créateur dans les priorités. Sans demande, prends le prochain point « Code peut le faire maintenant » ou la prochaine livraison à intégrer.
   - Confie les tâches bornées à des agents Sonnet, Studio à tour de rôle : un seul agent en Play à la fois.
   - Avant chaque lancement, écris la consigne complète dans `docs/relais/` et ajoute une ligne au tableau du relais.
5. **Règles permanentes.**
   - Respecte `CLAUDE.md` et la mémoire.
   - Écris à Design ou à Data uniquement dans `AI_COMMUNICATION.md`.
   - Aucun commit ni push sans demande explicite du créateur.
   - Mets à jour le tableau du relais à chaque lancement ou fin d'agent.
6. Réponds au créateur en français, en quelques lignes : ce que tu as repris, ce que tu lances, ce qui attend sa décision.
