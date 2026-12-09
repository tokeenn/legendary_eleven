--!strict
-- Lecteur de l'entrée des joueurs (Config/MatchEntrance, données de Claude Desktop) : les deux équipes sortent du
-- tunnel en file (Entree_Walk), s'alignent face à la tribune (Entree_LineupIdle), domicile salue (Entree_Wave),
-- extérieur applaudit (Entree_Clap). Caméra : plans TUNNEL, TRAVELLING, ALIGNEMENT (le plan COACHS attend les
-- modèles de coachs). Passable après SKIPPABLE_AFTER s (clic / Espace).
--
-- Écart assumé : à WALK_SPEED, le trajet tunnel → ligne (~155 studs) dure ~21 s, bien plus que les 9 s prévues par
-- les plans. À la coupe TUNNEL → TRAVELLING, chaque joueur est avancé sur son trajet (invisible : la caméra change de
-- plan) pour arriver sur la ligne à la fin du travelling, les derniers un peu après (montage de cinéma).
--
--   local cancel = MatchEntrancePlayer.play({ venue, format, teams = { home = {...}, away = {...} },
--       center, axis, done = function() end })

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchEntrance = require(Shared:WaitForChild("Config"):WaitForChild("MatchEntrance"))
local VenueIntroPlayer = require(script.Parent.VenueIntroPlayer)

export type Walker = {
	root: BasePart,
	height: number,
	anim: {
		playRaw: (animationId: string, fade: number?, speed: number?) -> AnimationTrack?,
		stopRaw: (animationId: string, fade: number?) -> (),
	},
}

export type Options = {
	venue: string,
	format: string?,
	teams: { home: { Walker }, away: { Walker } },
	center: Vector3, -- centre de la pelouse, au sol
	axis: Vector3, -- sens d'attaque de l'équipe à domicile
	done: () -> (),
	started: (() -> ())?, -- appelée au début de l'entrée des joueurs (après la présentation du stade, s'il y en a une)
}

local MatchEntrancePlayer = {}

local WAVE_AT = 0.5 -- s après le début du plan ALIGNEMENT
local ALIGN_HOLD = 4.5 -- s de plan ALIGNEMENT une fois tout le monde arrivé (au plus tard)
local TRAVEL_ARRIVAL_STAGGER = 0.25 -- s entre deux arrivées sur la ligne après la coupe
-- Format 4v4 (« quick ») : entrée accélérée (marche ×1,8, plans raccourcis, tenue de ligne brève) pour tenir en ~4 s.
local QUICK_RATE = 1.8
local QUICK_ALIGN_HOLD = 0.8
local QUICK_WAVE_AT = 0.2
local QUICK_STAGGER = 0.1
local QUICK_SHOTS: { [string]: { t: number, dur: number } } = {
	TUNNEL = { t = 0, dur = 1 },
	TRAVELLING = { t = 1, dur = 1.8 },
	ALIGNEMENT = { t = 2.8, dur = 1.5 },
}

local function anim(name: string): string
	local entry = MatchEntrance.ANIMS[name]
	return if entry then entry.id else ""
end

type Runner = {
	walker: Walker,
	side: string,
	order: number,
	startDelay: number,
	points: { Vector3 }, -- au sol
	lengths: { number }, -- longueur cumulée à chaque point
	total: number,
	travelled: number,
	walking: boolean,
	arrived: boolean,
	greeted: boolean,
	greetAt: number,
}

-- Liste des animations jouées par l'entrée, arrêtées à la fin (le match reprend avec ses cycles).
local USED = { "Entree_Walk", "Entree_LineupIdle", "Entree_Wave", "Entree_Clap" }

function MatchEntrancePlayer.available(venue: string, format: string?): boolean
	local v = MatchEntrance.VENUES[venue]
	if not v then
		return false
	end
	local layout = if format == "quick" then v.quick else v.full
	return layout ~= nil and anim("Entree_Walk") ~= ""
end

local function playEntrance(options: Options): () -> ()
	local venue = MatchEntrance.VENUES[options.venue]
	local layout = venue and (if options.format == "quick" then venue.quick else venue.full)
	if not venue or not layout then
		task.defer(options.done)
		return function() end
	end
	-- rot180 : stades de match du palier 1, mise en scène tournée de 180° (tunnel du côté +Z du monde).
	if options.started then
		options.started()
	end
	local axis = Vector3.new(options.axis.X, 0, options.axis.Z).Unit * (if venue.rot180 then -1 else 1)
	local lateral = axis:Cross(Vector3.yAxis)
	local center = options.center
	local function world(x: number, z: number, y: number?): Vector3
		return center + axis * x + lateral * z + Vector3.new(0, y or 0, 0)
	end
	local quick = options.format == "quick"
	local rate = if quick then QUICK_RATE else 1
	local alignHold = if quick then QUICK_ALIGN_HOLD else ALIGN_HOLD
	local waveAt = if quick then QUICK_WAVE_AT else WAVE_AT
	local stagger = if quick then QUICK_STAGGER else TRAVEL_ARRIVAL_STAGGER
	local facing = (axis * layout.facing[1] + lateral * layout.facing[2]).Unit
	local relPoints: { [string]: Vector3 } = {
		tunnel = world(venue.tunnel[1], venue.tunnel[2]),
		lineup = world(0, layout.lineupZ),
		benchHome = world(venue.benchHome[1], venue.benchHome[2]),
	}

	-- Trajets : order 0 = premier acteur de l'équipe (gardien), comme dans les données.
	local runners: { Runner } = {}
	for _, side in { "home", "away" } do
		local walkers = (options.teams :: any)[side] :: { Walker }
		local data = (layout.teams :: any)[side] :: { MatchEntrance.Walker }
		for _, entry in data do
			local walker = walkers[entry.order + 1]
			if walker and #entry.path >= 2 then
				local points, lengths = {}, {}
				local total = 0
				for i, p in entry.path do
					local point = world(p[1], p[2])
					if i > 1 then
						total += (point - points[i - 1]).Magnitude
					end
					points[i] = point
					lengths[i] = total
				end
				table.insert(runners, {
					walker = walker,
					side = side,
					order = entry.order,
					startDelay = entry.startDelay,
					points = points,
					lengths = lengths,
					total = total,
					travelled = 0,
					walking = false,
					arrived = false,
					greeted = false,
					greetAt = math.random() * 0.4,
				})
			end
		end
	end

	local function sample(r: Runner, distance: number): (Vector3, Vector3)
		for i = 2, #r.points do
			if distance <= r.lengths[i] or i == #r.points then
				local a, b = r.points[i - 1], r.points[i]
				local span = r.lengths[i] - r.lengths[i - 1]
				local t = if span > 0 then math.clamp((distance - r.lengths[i - 1]) / span, 0, 1) else 1
				local dir = b - a
				return a:Lerp(b, t), if dir.Magnitude > 0.01 then dir.Unit else facing
			end
		end
		return r.points[#r.points], facing
	end

	local function place(r: Runner, position: Vector3, look: Vector3)
		local root = r.walker.root
		local p = position + Vector3.new(0, r.walker.height, 0)
		root.CFrame = CFrame.lookAt(p, p + look)
	end

	local function arrive(r: Runner)
		r.arrived = true
		r.walking = false
		place(r, r.points[#r.points], facing)
		r.walker.anim.stopRaw(anim("Entree_Walk"), 0.25)
		local idle = r.walker.anim.playRaw(anim("Entree_LineupIdle"), 0.25, 1)
		if idle then
			idle.Looped = true
		end
	end

	-- Tout le monde au départ, caché dans le tunnel jusqu'à son départ (posé au premier point, immobile).
	for _, r in runners do
		place(r, r.points[1], (r.points[2] - r.points[1]).Unit)
	end

	local camera = workspace.CurrentCamera
	local shots = {}
	for _, shot in MatchEntrance.SHOTS do
		if relPoints[shot.rel] and shot.id ~= "COACHS" then
			local quickShot = if quick then QUICK_SHOTS[shot.id] else nil
			if quickShot then
				local copy = table.clone(shot)
				copy.t, copy.dur = quickShot.t, quickShot.dur
				table.insert(shots, copy)
			else
				table.insert(shots, shot)
			end
		end
	end
	local speed = MatchEntrance.WALK_SPEED * rate
	local start = os.clock()
	local finished = false
	local cutDone = false
	local alignStart: number? = nil
	local connection: RBXScriptConnection? = nil
	local input: RBXScriptConnection? = nil

	local function stop()
		if connection then
			connection:Disconnect()
			connection = nil
		end
		if input then
			input:Disconnect()
			input = nil
		end
	end

	local function finish()
		if finished then
			return
		end
		finished = true
		stop()
		for _, r in runners do
			if not r.arrived then
				arrive(r)
			end
		end
		for _, r in runners do
			for _, name in USED do
				r.walker.anim.stopRaw(anim(name), 0.3)
			end
		end
		options.done()
	end

	local function shotAt(elapsed: number)
		-- Plans TUNNEL et TRAVELLING aux temps des données ; ALIGNEMENT quand tout le monde est (presque) arrivé.
		local shot = shots[1]
		local localTime = elapsed - shot.t
		local align: any = nil
		for _, s in shots do
			if s.id == "ALIGNEMENT" then
				align = s
			elseif elapsed >= s.t then
				shot, localTime = s, elapsed - s.t
			end
		end
		if align and alignStart then
			shot, localTime = align, elapsed - alignStart
		end
		local base = relPoints[shot.rel]
		local progress = math.clamp(localTime / shot.dur, 0, 1)
		local ease = progress * progress * (3 - 2 * progress)
		local dolly = shot.dolly
		local pos = base
			+ axis * (shot.pos[1] + dolly[1] * ease)
			+ lateral * (shot.pos[3] + dolly[3] * ease)
			+ Vector3.new(0, shot.pos[2] + dolly[2] * ease, 0)
		local look = base
			+ axis * shot.lookAt[1]
			+ lateral * shot.lookAt[3]
			+ Vector3.new(0, shot.lookAt[2], 0)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(pos, look)
		camera.FieldOfView = shot.fov
	end

	connection = RunService.RenderStepped:Connect(function(dt)
		local elapsed = os.clock() - start
		local travelStart = 4
		for _, s in shots do
			if s.id == "TRAVELLING" then
				travelStart = s.t
			end
		end
		local travelEnd = travelStart + 5
		for _, s in shots do
			if s.id == "TRAVELLING" then
				travelEnd = s.t + s.dur
			end
		end
		-- Coupe TUNNEL → TRAVELLING : chacun avance sur son trajet pour arriver à la fin du travelling.
		if not cutDone and elapsed >= travelStart then
			cutDone = true
			for _, r in runners do
				if not r.arrived then
					local arrival = travelEnd + r.order * stagger + (if r.side == "away" then 0.12 else 0)
					local needed = r.total - speed * (arrival - elapsed)
					r.travelled = math.max(r.travelled, needed)
					if not r.walking then
						r.walking = true
						local walk = r.walker.anim.playRaw(anim("Entree_Walk"), 0.1, rate)
						if walk then
							walk.Looped = true
						end
					end
				end
			end
		end
		local allArrived = true
		for _, r in runners do
			if r.arrived then
				continue
			end
			allArrived = false
			if not r.walking then
				if elapsed >= r.startDelay / rate then
					r.walking = true
					local walk = r.walker.anim.playRaw(anim("Entree_Walk"), 0.2, rate)
					if walk then
						walk.Looped = true
					end
				else
					continue
				end
			end
			r.travelled += speed * dt
			if r.travelled >= r.total then
				arrive(r)
			else
				local position, look = sample(r, r.travelled)
				-- Fin de trajet : on se tourne vers la tribune sur les derniers studs.
				local remaining = r.total - r.travelled
				if remaining < 3 then
					look = look:Lerp(facing, 1 - remaining / 3).Unit
				end
				place(r, position, look)
			end
		end
		-- ALIGNEMENT : quand le dernier arrive (ou au plus tard 3 s après la fin du travelling).
		if
			not alignStart
			and (allArrived or elapsed >= travelEnd + (if quick then 1 else 3))
			and elapsed >= travelEnd
		then
			alignStart = elapsed
		end
		if alignStart then
			for _, r in runners do
				if r.arrived and not r.greeted and elapsed >= alignStart + waveAt + r.greetAt / rate then
					r.greeted = true
					r.walker.anim.playRaw(
						anim(if r.side == "home" then "Entree_Wave" else "Entree_Clap"),
						0.2,
						1
					)
				end
			end
			if allArrived and elapsed >= alignStart + alignHold then
				finish()
				return
			end
		end
		shotAt(elapsed)
	end)

	input = UserInputService.InputBegan:Connect(function(io, processed)
		if processed then
			return
		end
		local skip = io.UserInputType == Enum.UserInputType.MouseButton1
			or io.UserInputType == Enum.UserInputType.Touch
			or io.KeyCode == Enum.KeyCode.Space
			or io.KeyCode == Enum.KeyCode.ButtonA
		if skip and os.clock() - start >= MatchEntrance.SKIPPABLE_AFTER then
			finish()
		end
	end)

	-- Filet de sécurité : l'entrée ne bloque jamais le match.
	task.delay(40, finish)

	return function()
		finished = true
		stop()
		for _, r in runners do
			for _, name in USED do
				r.walker.anim.stopRaw(anim(name), 0)
			end
		end
	end
end

-- Entrée complète : présentation du stade (Config/VenueIntros, ~5 s, passable) s'il y en a une, puis l'entrée des joueurs.
-- Pendant la présentation, les joueurs sont rangés sous la pelouse (hors champ), puis placés par l'entrée.
function MatchEntrancePlayer.play(options: Options): () -> ()
	-- 4v4 : jamais de présentation caméra du stade (entrée directe).
	if options.format == "quick" or not VenueIntroPlayer.available(options.venue) then
		return playEntrance(options)
	end
	for _, side in { "home", "away" } do
		for _, walker in (options.teams :: any)[side] :: { Walker } do
			walker.root.CFrame = CFrame.new(options.center + Vector3.new(0, -290, 0))
		end
	end
	local cancelled = false
	local cancelEntrance: (() -> ())? = nil
	local cancelIntro = VenueIntroPlayer.play({
		venue = options.venue,
		center = options.center,
		done = function()
			if not cancelled then
				cancelEntrance = playEntrance(options)
			end
		end,
	})
	return function()
		cancelled = true
		cancelIntro()
		if cancelEntrance then
			cancelEntrance()
		end
	end
end

return MatchEntrancePlayer
