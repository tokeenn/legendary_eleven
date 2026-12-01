--!strict
-- Match rapide 4 contre 4 : règles, commandes de duel, adversaires et récompenses.
-- Déroulé : une suite d'actions ; à chaque action, l'équipe qui attaque tente un dribble
-- (contre un défenseur) puis, si elle passe, un tir (contre le gardien).
-- Le coach choisit la commande de son joueur à chaque duel : fiable, risquée ou super-technique.

local Techniques = require(script.Parent.Techniques)

export type Command = "safe" | "risky" | "technique"
export type Outcome = "win" | "draw" | "loss"

local QuickMatch = {}

QuickMatch.ACTIONS = 8 -- actions par match (4 attaques chacun, en alternance)
QuickMatch.CHOICE_TIMEOUT = 12 -- secondes pour choisir ; ensuite commande fiable
QuickMatch.TUTORIAL_EXTRA_ACTIONS = 6 -- match du tutoriel : attaques en plus tant que le coach ne mène pas

-- Pauses côté serveur pour laisser le client animer (secondes).
QuickMatch.PACE = {
	kickoff = 2.0,
	phase = 1.2,
	duel = 2.6,
	goal = 3.2,
}

-- Effet des commandes sur la puissance du duel.
QuickMatch.RISKY_BONUS = 1.3 -- réussie : +30 %
QuickMatch.RISKY_FAIL_CHANCE = 0.3
QuickMatch.RISKY_FAIL_MULTIPLIER = 0.6 -- ratée : −40 %

-- Libellés des commandes selon le type d'action.
QuickMatch.LABELS = {
	Dribble = { safe = "FEINTE", risky = "ACCÉLÉRATION" },
	Shot = { safe = "TIR PLACÉ", risky = "FRAPPE EN FORCE" },
	Block = { safe = "MARQUAGE", risky = "TACLE GLISSÉ" },
	Catch = { safe = "PLACEMENT", risky = "SORTIE AUX PIEDS" },
} :: { [Techniques.Kind]: { safe: string, risky: string } }

QuickMatch.HINTS = {
	safe = "Sûr : puissance normale.",
	risky = "Risqué : +30 % ou −40 % (1 chance sur 3 de rater).",
	technique = "Super-technique : très puissante, coûte des MP.",
} :: { [Command]: string }

-- Adversaires (clubs originaux de quartier). Force = multiplicateur des stats adverses.
QuickMatch.OPPONENTS = {
	"Les Renards du Canal",
	"FC des Hauts-Fourneaux",
	"Union Sportive des Pins",
	"Les Mouettes du Phare",
	"Olympique des Rizières",
	"Les Faucons de la Gare",
}
QuickMatch.STRENGTH_MIN = 0.85
QuickMatch.STRENGTH_MAX = 1.05
QuickMatch.TUTORIAL_OPPONENT = "Les Bleus du Dimanche"
QuickMatch.TUTORIAL_STRENGTH = 0.55

-- Match d'entraînement (station « Entraînement ») : adversaire plus faible, XP complète,
-- peu de Prestige et pas de Notoriété (la réputation se gagne en vrai match).
export type Mode = "official" | "training" | "story"
QuickMatch.TRAINING = {
	opponent = "Équipe B du club",
	strength = 0.75,
	prestigeFactor = 0.3,
	notorietyFactor = 0,
}

-- Récompenses par résultat ; Prestige × bonus de revenus du coach, Notoriété × bonus de notoriété.
QuickMatch.REWARDS = {
	-- XP par joueur aligné (docs/design/PROGRESSION.md § 1.2, validé le 2026-11-29).
	win = { prestige = 300, notoriety = 40, xp = 350 },
	draw = { prestige = 150, notoriety = 20, xp = 220 },
	loss = { prestige = 75, notoriety = 10, xp = 120 },
} :: { [Outcome]: { prestige: number, notoriety: number, xp: number } }

-- Première victoire du jour (match officiel) : XP multipliée (levier de retour quotidien).
QuickMatch.FIRST_WIN_XP_MULTIPLIER = 2

return QuickMatch
