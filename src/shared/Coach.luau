--!strict
-- Calcule le profil effectif du coach à partir de son école et de son nom de famille.

local Config = script.Parent.Config
local Schools = require(Config.Schools)
local Surnames = require(Config.Surnames)
local Styles = require(Config.Styles)
local Techniques = require(Config.Techniques)
local Types = require(script.Parent.Types)

export type CoachProfile = {
	stats: Types.CoachStats,
	notorietyMultiplier: number,
	incomeMultiplier: number,
	trainingTimeMultiplier: number,
	tacticCostMultiplier: number,
	-- Rendement d'entraînement (PROGRESSION.md § 5) : fraction ajoutée aux objets d'XP produits (0,05 = +5 %).
	-- Lu par l'entraînement (§ 6) quand il existera.
	trainingYield: number,
	styleAffinity: { [Styles.Style]: number }, -- bonus en %
	roleAffinity: { [Techniques.Role]: number }, -- bonus en %
	facilityLevel: number,
	clubName: string,
}

local Coach = {}

Coach.BASE_STAT = 10
Coach.DEFAULT_CLUB_NAME = "Underdog FC"

local function applyBonus(profile: CoachProfile, bonus: Types.Bonus)
	local stats = bonus.stats
	if stats then
		profile.stats.tactics += stats.tactics or 0
		profile.stats.training += stats.training or 0
		profile.stats.scouting += stats.scouting or 0
		profile.stats.charisma += stats.charisma or 0
	end
	profile.notorietyMultiplier *= bonus.notorietyMultiplier or 1
	profile.incomeMultiplier *= bonus.incomeMultiplier or 1
	profile.trainingTimeMultiplier *= bonus.trainingTimeMultiplier or 1
	profile.tacticCostMultiplier *= bonus.tacticCostMultiplier or 1
	profile.trainingYield += bonus.trainingYield or 0
	if bonus.styleAffinity then
		local style = bonus.styleAffinity.style
		profile.styleAffinity[style] = (profile.styleAffinity[style] or 0) + bonus.styleAffinity.percent
	end
	if bonus.roleAffinity then
		local role = bonus.roleAffinity.role
		profile.roleAffinity[role] = (profile.roleAffinity[role] or 0) + bonus.roleAffinity.percent
	end
end

function Coach.compute(schoolId: string?, surnameId: string?): CoachProfile
	local base = Coach.BASE_STAT
	local profile: CoachProfile = {
		stats = { tactics = base, training = base, scouting = base, charisma = base },
		notorietyMultiplier = 1,
		incomeMultiplier = 1,
		trainingTimeMultiplier = 1,
		tacticCostMultiplier = 1,
		trainingYield = 0,
		styleAffinity = {},
		roleAffinity = {},
		facilityLevel = 1,
		clubName = Coach.DEFAULT_CLUB_NAME,
	}

	local school = Schools.get(schoolId)
	if school then
		applyBonus(profile, school.bonus)
		profile.facilityLevel = school.facilityLevel
		profile.clubName = school.clubName
	end

	local surname = Surnames.get(surnameId)
	if surname then
		applyBonus(profile, surname.bonus)
	end

	return profile
end

return Coach
