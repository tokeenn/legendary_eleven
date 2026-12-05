--!strict
-- Labo de match (Studio uniquement, demande du créateur 2026-12-04) : un match 11v11 entièrement scripté, sans
-- serveur ni hasard, pour rejouer chaque situation et corriger jusqu'à zéro anomalie (console MatchDebug).
-- Les événements injectés ont exactement la forme de ceux du serveur (Possession / MatchService).
--
-- Contrôle depuis l'agent (execute_luau côté client) :
--   PlayerScripts.MatchLabControl:Invoke("run", "standard")  → lance le scénario (asynchrone)
--   PlayerScripts.MatchLabControl:Invoke("report")           → rapport de la console
--   PlayerScripts.MatchLabControl:Invoke("reset")            → remet la console à zéro
--   PlayerScripts.MatchLabControl:Invoke("stop")             → arrête le match du labo
--   PlayerScripts.MatchLabControl:Invoke("inject", event)    → un événement ponctuel (forme serveur)
--   PlayerScripts.MatchLabControl:Invoke("decision", payload) → une décision ponctuelle
--   PlayerScripts.MatchLabControl:Invoke("state")            → état court de la vue
--   (les reports de fin de clip — settle / flush — sont aussi tracés dans la timeline)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Formations = require(Config:WaitForChild("Formations"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))

local MatchLab = {}

type Step = { wait: number, event: { [string]: any }?, decision: { [string]: any }?, label: string }

local view: any = nil
local debugConsole: any = nil
local runToken = 0
local timeline: { string } = {}

-- Équipe de 11 en formation par défaut, un personnage du catalogue par poste (sans doublon).
local function team(_side: string, name: string): { [string]: any }
	local formation = Formations.BY_ID[Formations.DEFAULT.full]
	local used: { [string]: boolean } = {}
	local players = {}
	for i, slot in formation.slots do
		local pick = nil
		for _, def in PlayerCatalog.LIST do
			if def.role == slot.role and not used[def.id] then
				pick = def
				break
			end
		end
		pick = pick or PlayerCatalog.LIST[i]
		used[pick.id] = true
		table.insert(players, {
			playerId = pick.id,
			name = pick.displayName,
			role = slot.role,
			x = slot.x,
			y = slot.y,
			speed = 40 + (i * 7) % 40,
			level = 20,
		})
	end
	return { name = name, players = players }
end

local function id(side: string, index: number): string
	return ("%s_%d"):format(side, index)
end

-- Indices dans la formation 4-4-2 losange : 1 = GK, 2-5 = DF, 6-9 = MF, 10-11 = FW (vérifié au lancement).
local SCENARIOS: { [string]: () -> { Step } } = {
	standard = function()
		local score = { home = 0, away = 0 }
		return {
			{
				wait = 9,
				label = "coup d'envoi → home_10 au ballon",
				event = { type = "tick", carrier = id("home", 10), side = "home" },
			},
			{
				wait = 2,
				label = "passe home_10 → home_7",
				event = { type = "pass", side = "home", from = id("home", 10), to = id("home", 7) },
			},
			{
				wait = 2.5,
				label = "conduite home_7",
				event = { type = "tick", carrier = id("home", 7), side = "home" },
			},
			{
				wait = 2,
				label = "décision duel home_7 vs away_7",
				decision = {
					kind = "duel",
					attackerSide = "home",
					attacker = { id = id("home", 7) },
					defender = { id = id("away", 7) },
				},
			},
			{
				wait = 4,
				label = "duel gagné (dribble)",
				event = {
					type = "duel",
					side = "home",
					attacker = id("home", 7),
					defender = id("away", 7),
					attack = "dodge",
					defense = "tackle",
					attackerWins = true,
				},
			},
			{
				wait = 2.5,
				label = "passe home_7 → home_11",
				event = { type = "pass", side = "home", from = id("home", 7), to = id("home", 11) },
			},
			{
				wait = 2.5,
				label = "décision tir home_11 vs away_1",
				decision = {
					kind = "shot",
					attackerSide = "home",
					attacker = { id = id("home", 11) },
					defender = { id = id("away", 1) },
				},
			},
			{
				wait = 4,
				label = "tir arrêté (plongeon capté)",
				event = {
					type = "shot",
					side = "home",
					shooter = id("home", 11),
					keeper = id("away", 1),
					attack = "shot_power",
					defense = "dive",
					goal = false,
				},
			},
			{
				wait = 3.5,
				label = "relance away_1 → away_6",
				event = { type = "pass", side = "away", from = id("away", 1), to = id("away", 6) },
			},
			{
				wait = 2.5,
				label = "décision duel away_6 vs home_6",
				decision = {
					kind = "duel",
					attackerSide = "away",
					attacker = { id = id("away", 6) },
					defender = { id = id("home", 6) },
				},
			},
			{
				wait = 4,
				label = "duel perdu (tacle)",
				event = {
					type = "duel",
					side = "away",
					attacker = id("away", 6),
					defender = id("home", 6),
					attack = "force",
					defense = "tackle",
					attackerWins = false,
				},
			},
			{
				wait = 2.5,
				label = "passe home_6 → home_10",
				event = { type = "pass", side = "home", from = id("home", 6), to = id("home", 10) },
			},
			{
				wait = 2,
				label = "interception away_8",
				event = { type = "interception", side = "away", by = id("away", 8), from = id("home", 10) },
			},
			{
				wait = 2,
				label = "passe away_8 → away_11",
				event = { type = "pass", side = "away", from = id("away", 8), to = id("away", 11) },
			},
			{
				wait = 2.5,
				label = "décision tir away_11 vs home_1",
				decision = {
					kind = "shot",
					attackerSide = "away",
					attacker = { id = id("away", 11) },
					defender = { id = id("home", 1) },
				},
			},
			{
				wait = 4,
				label = "tir au but (puissant)",
				event = {
					type = "shot",
					side = "away",
					shooter = id("away", 11),
					keeper = id("home", 1),
					attack = "shot_power",
					defense = "dive",
					goal = true,
				},
			},
			{
				wait = 0.1,
				label = "but away",
				event = (function()
					score.away += 1
					return { type = "goal", side = "away", score = table.clone(score) }
				end)(),
			},
			{
				wait = 11,
				label = "reprise home_10",
				event = { type = "tick", carrier = id("home", 10), side = "home" },
			},
			{ wait = 3, label = "fin", event = { type = "end" } },
		}
	end,
}

local function log(line: string)
	table.insert(timeline, ("%.1f %s"):format(os.clock(), line))
	if #timeline > 200 then
		table.remove(timeline, 1)
	end
end

local function run(name: string): string
	local build = SCENARIOS[name]
	if not build then
		return "scénario inconnu : " .. name
	end
	if not view then
		return "MatchView absent"
	end
	runToken += 1
	local token = runToken
	table.clear(timeline)
	if debugConsole then
		debugConsole.reset()
	end
	view.inject({
		type = "start",
		matchId = "lab",
		match3D = true,
		stadium = "NationalStadium",
		format = "full",
		home = team("home", "Labo Bleu"),
		away = team("away", "Labo Rouge"),
	})
	log("start")
	task.spawn(function()
		for _, step in build() do
			task.wait(step.wait)
			if token ~= runToken then
				return
			end
			log(step.label)
			if step.decision then
				view.injectDecision(step.decision)
			elseif step.event then
				view.inject(step.event)
			end
		end
		log("scénario terminé")
	end)
	return "lancé : " .. name
end

function MatchLab.start(matchView: any, console: any)
	if not RunService:IsStudio() then
		return
	end
	view, debugConsole = matchView, console
	-- Journal des événements reçus (serveur ou labo), pour relier une anomalie de la console à sa cause.
	matchView.onEvent(function(event: { [string]: any })
		local parts = {}
		for key, value in event do
			if key ~= "type" and type(value) ~= "table" then
				table.insert(parts, ("%s=%s"):format(key, tostring(value)))
			end
		end
		table.sort(parts)
		log(("evt %s %s"):format(tostring(event.type), table.concat(parts, " ")))
	end)
	if matchView.setSettleProbe then
		matchView.setSettleProbe(log)
	end
	local control = Instance.new("BindableFunction")
	control.Name = "MatchLabControl"
	control.OnInvoke = function(command: string, arg: any): string
		if command == "run" then
			return run(if type(arg) == "string" then arg else "standard")
		elseif command == "report" then
			local text = if debugConsole then debugConsole.report(tonumber(arg)) else "pas de console"
			return text .. "\ntimeline:\n" .. table.concat(timeline, "\n")
		elseif command == "reset" then
			if debugConsole then
				debugConsole.reset()
			end
			log("reset console (t=0 du rapport)")
			return "ok"
		elseif command == "inject" then
			-- Événement ponctuel, même forme que le serveur : Invoke("inject", {type = "pass", ...})
			if type(arg) ~= "table" then
				return "inject attend une table"
			end
			log("inject " .. tostring(arg.type))
			view.inject(arg)
			return "ok"
		elseif command == "decision" then
			if type(arg) ~= "table" then
				return "decision attend une table"
			end
			log("decision " .. tostring(arg.kind))
			view.injectDecision(arg)
			return "ok"
		elseif command == "timeline" then
			return table.concat(timeline, "\n")
		elseif command == "state" then
			local state = view.debugState()
			return ("carrier=%s seq=%s plans=%s interaction=%s"):format(
				tostring(state.carrier),
				tostring(state.sequenceActive),
				tostring(state.shotPlansActive),
				tostring(state.interaction)
			)
		elseif command == "stop" then
			runToken += 1
			view.inject({ type = "end" })
			return "arrêté"
		end
		return "commande inconnue"
	end
	control.Parent = Players.LocalPlayer:WaitForChild("PlayerScripts")
end

return MatchLab
