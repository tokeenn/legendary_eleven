--!strict
-- Mesure de la première session (entonnoir d'onboarding du Creator Dashboard → Analytics → Funnels).
-- Étapes : 1 nouveau joueur · 2 prénom choisi · 3+ chaque étape du tutoriel terminée (Config/Tutorial).
-- Roblox ne compte chaque étape qu'une fois par joueur.

local AnalyticsService = game:GetService("AnalyticsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tutorial =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Tutorial"))

local STEP_JOINED = 1
local STEP_NAMED = 2
local FIRST_TUTORIAL_STEP = 3

local Analytics = {}

local function log(player: Player, step: number, name: string)
	-- L'analytics ne doit jamais casser le jeu (service indisponible, joueur parti…).
	local ok, err = pcall(AnalyticsService.LogOnboardingFunnelStepEvent, AnalyticsService, player, step, name)
	if not ok then
		warn(("[Analytics] étape %d « %s » non enregistrée : %s"):format(step, name, tostring(err)))
	end
end

-- Uniquement pour un coach pas encore créé : un joueur déjà installé fausserait l'entonnoir.
function Analytics.newPlayerJoined(player: Player)
	log(player, STEP_JOINED, "Arrivée (nouveau joueur)")
end

function Analytics.coachNamed(player: Player)
	log(player, STEP_NAMED, "Prénom du coach choisi")
end

-- `completed` = nombre d'étapes du tutoriel terminées (1 = la première vient d'être terminée).
function Analytics.tutorialStepCompleted(player: Player, completed: number)
	local step = Tutorial.get(completed)
	if step == nil then
		return
	end
	local name = if completed == #Tutorial.STEPS
		then "Tutoriel terminé"
		else ("Tutoriel %d : %s"):format(completed, step.id)
	log(player, FIRST_TUTORIAL_STEP + completed - 1, name)
end

-- ─── Économie (Creator Dashboard → Analytics → Economy) ────────────────────
-- Sources et dépenses de Prestige et de Notoriété. `sku` = ce qui a causé le mouvement.

export type Currency = "Prestige" | "Notoriety"

local function economy(
	player: Player,
	flow: Enum.AnalyticsEconomyFlowType,
	currency: Currency,
	amount: number,
	balance: number,
	transaction: Enum.AnalyticsEconomyTransactionType,
	sku: string
)
	if amount <= 0 then
		return
	end
	local ok, err = pcall(
		AnalyticsService.LogEconomyEvent,
		AnalyticsService,
		player,
		flow,
		currency,
		amount,
		balance,
		transaction.Name,
		sku
	)
	if not ok then
		warn(("[Analytics] économie %s %s non enregistrée : %s"):format(currency, sku, tostring(err)))
	end
end

-- Gain obtenu en jouant (match, récompense…).
function Analytics.currencyEarned(
	player: Player,
	currency: Currency,
	amount: number,
	balance: number,
	sku: string
)
	economy(
		player,
		Enum.AnalyticsEconomyFlowType.Source,
		currency,
		amount,
		balance,
		Enum.AnalyticsEconomyTransactionType.Gameplay,
		sku
	)
end

-- Dépense (recrutement, entraînement, boutique en monnaie du jeu…).
function Analytics.currencySpent(
	player: Player,
	currency: Currency,
	amount: number,
	balance: number,
	sku: string
)
	economy(
		player,
		Enum.AnalyticsEconomyFlowType.Sink,
		currency,
		amount,
		balance,
		Enum.AnalyticsEconomyTransactionType.Shop,
		sku
	)
end

return Analytics
