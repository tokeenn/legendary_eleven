--!strict
-- Matchs d'histoire de l'arc 1 (STORY-001) : 11 contre 11 contre les équipes de Config/Teams, dans l'ordre.
-- Même moteur que le match rapide (duels dribble / tir, commandes, super-techniques), plus d'actions, adversaire aux
-- styles de l'équipe, victoire enregistrée dans PlayerData.storyBeaten. Valeurs à équilibrer (GDD).

local Teams = require(script.Parent.Teams)

local StoryMatch = {}

StoryMatch.FORMAT = "full" -- 11 contre 11 (Config/MatchFormats)
StoryMatch.ACTIONS = 12 -- 6 attaques chacun, en alternance
StoryMatch.REWARD_MULTIPLIER = 1.5 -- récompenses du match rapide × ce facteur
StoryMatch.FIRST_CLEAR_MULTIPLIER = 2 -- première victoire contre une équipe : récompenses × 2 en plus

-- Force de l'adversaire (multiplicateur de stats) : croît avec la place dans l'arc ; le boss est plus fort.
function StoryMatch.strength(team: Teams.Team): number
	local base = 0.9 + 0.03 * team.order
	return if team.isBoss then base + 0.15 else base
end

-- Prochaine équipe à affronter : la première de l'arc (ordre ≥ 1) pas encore battue ; nil si l'arc est terminé.
function StoryMatch.nextTeam(beaten: { [string]: boolean }): Teams.Team?
	local best: Teams.Team? = nil
	for _, team in Teams.ARC_1 do
		if team.order >= 1 and not beaten[team.id] and (best == nil or team.order < best.order) then
			best = team
		end
	end
	return best
end

-- L'histoire avance avec le niveau de ton équipe (moyenne des titulaires) : il faut au moins `levelMin` de l'équipe
-- adverse (Config/Teams). Règle du créateur (2026-12-01).
function StoryMatch.levelOk(team: Teams.Team, teamLevel: number): boolean
	return teamLevel >= (team.levelMin or 1)
end

-- Un coach peut affronter une équipe s'il a battu toutes celles d'avant (rejouer une équipe battue est permis).
function StoryMatch.canPlay(team: Teams.Team, beaten: { [string]: boolean }): boolean
	if team.order < 1 then
		return false
	end
	for _, other in Teams.ARC_1 do
		if other.order >= 1 and other.order < team.order and not beaten[other.id] then
			return false
		end
	end
	return true
end

return StoryMatch
