--!strict
-- « Théâtre » des séquences chorégraphiées (créateur, 2026-12-05 : « chaque séquence est un théâtre de football où
-- chaque joueur a son rôle prédéfini et bouge d'une manière prédéfinie » ; « prends en compte les formations de
-- chaque équipe »). Logique pure, partagée serveur / vue 3D :
-- • `labels` lit une formation (Config/Formations : GK / DF / MF / FW + place) et donne à chaque joueur son poste
--   tactique (LB, LCB, DM, LCM, AM, LW, ST…) : un 4-4-2 n'a pas d'ailier, un 3-5-2 a des pistons, etc. ;
-- • `resolve` trouve qui joue un poste écrit dans une séquence (« LW » est joué par le LM d'un 4-4-2, par le piston
--   d'un 3-5-2…) : les séquences s'adaptent à la formation choisie au menu, et à celle de l'adversaire ;
-- • `tags` résume la forme (back3 / back4 / back5, front1 / front2 / front3, id de formation) : une séquence peut
--   être réservée à certaines formations (`when`) ;
-- • `phaseTarget` : la PARTITION COLLECTIVE des joueurs qui ne sont pas acteurs de la séquence. Chaque phase est un
--   comportement de football : relance, progression, dernier tiers, contre (appels des milieux, attaquants qui
--   montent), pressing, bloc médian, bloc bas, repli après une perte (attaquants qui redescendent). Le point visé
--   part de la place du joueur dans SA formation : un 5-4-1 en bloc bas ne ressemble pas à un 4-3-3.
--
-- Repère : celui de l'équipe du joueur (x 0 → 100 en largeur, y 0 = son but → 100 = but adverse).

export type Slot = { role: string, x: number, y: number }
export type Pace = "walk" | "jog" | "run" | "sprint"

local PlayShape = {}

-- Place type d'un poste (repère de son équipe) : départage quand aucun poste de la chaîne n'existe.
PlayShape.SPOTS = {
	GK = { 50, 4 },
	LB = { 15, 22 },
	LWB = { 12, 35 },
	LCB = { 36, 15 },
	CB = { 50, 15 },
	RCB = { 64, 15 },
	RB = { 85, 22 },
	RWB = { 88, 35 },
	DM = { 50, 30 },
	LCM = { 38, 42 },
	CM = { 50, 40 },
	RCM = { 62, 42 },
	LM = { 15, 45 },
	RM = { 85, 45 },
	AM = { 50, 55 },
	LW = { 14, 62 },
	RW = { 86, 62 },
	LS = { 38, 72 },
	ST = { 50, 72 },
	RS = { 62, 72 },
} :: { [string]: { number } }

-- Qui joue un poste écrit, par ordre de préférence.
local CHAINS: { [string]: { string } } = {
	GK = { "GK" },
	LB = { "LB", "LWB", "LCB" },
	RB = { "RB", "RWB", "RCB" },
	LWB = { "LWB", "LB", "LM" },
	RWB = { "RWB", "RB", "RM" },
	LCB = { "LCB", "CB", "LB" },
	RCB = { "RCB", "CB", "RB" },
	CB = { "CB", "LCB", "RCB" },
	DM = { "DM", "CM", "LCM", "RCM" },
	CM = { "CM", "LCM", "RCM", "DM", "AM" },
	LCM = { "LCM", "CM", "DM", "LM" },
	RCM = { "RCM", "CM", "DM", "RM" },
	AM = { "AM", "CM", "LCM", "RCM", "ST" },
	LM = { "LM", "LWB", "LW", "LCM" },
	RM = { "RM", "RWB", "RW", "RCM" },
	LW = { "LW", "LM", "LS", "LWB" },
	RW = { "RW", "RM", "RS", "RWB" },
	ST = { "ST", "LS", "RS", "AM" },
	LS = { "LS", "ST", "LW" },
	RS = { "RS", "ST", "RW" },
}

local function byX(list: { number }, slots: { Slot })
	table.sort(list, function(a, b)
		return slots[a].x < slots[b].x
	end)
end

-- Poste tactique de chaque place (même ordre que `slots`). Postes en double (deux DM d'un 3-6-1) : préfixe L / R.
function PlayShape.labels(slots: { Slot }): { string }
	local out: { string } = {}
	local df, mf, fw = {}, {}, {}
	for i, s in slots do
		if i == 1 or s.role == "GK" then
			out[i] = "GK"
		elseif s.role == "DF" then
			table.insert(df, i)
		elseif s.role == "FW" then
			table.insert(fw, i)
		else
			table.insert(mf, i)
		end
	end
	byX(df, slots)
	local dfNames = ({
		{ "CB" },
		{ "LCB", "RCB" },
		{ "LCB", "CB", "RCB" },
		{ "LB", "LCB", "RCB", "RB" },
		{ "LWB", "LCB", "CB", "RCB", "RWB" },
	})[#df] or {}
	for k, i in df do
		out[i] = dfNames[k] or (if slots[i].x < 50 then "LCB" else "RCB")
	end
	byX(fw, slots)
	local wideFront = #fw == 3 and slots[fw[1]].x < 35 and slots[fw[3]].x > 65
	local fwNames = ({
		{ "ST" },
		{ "LS", "RS" },
		if wideFront then { "LW", "ST", "RW" } else { "LS", "ST", "RS" },
	})[#fw] or {}
	for k, i in fw do
		out[i] = fwNames[k] or (if slots[i].x < 50 then "LS" else "RS")
	end
	-- Milieux : excentrés = LM / RM ; dans l'axe, le plus bas = DM, le plus haut = AM, les autres CM.
	local central = {}
	for _, i in mf do
		local x = slots[i].x
		if x <= 25 then
			out[i] = "LM"
		elseif x >= 75 then
			out[i] = "RM"
		else
			table.insert(central, i)
		end
	end
	local minY, maxY = math.huge, -math.huge
	for _, i in central do
		minY, maxY = math.min(minY, slots[i].y), math.max(maxY, slots[i].y)
	end
	local rest = {}
	for _, i in central do
		local y = slots[i].y
		if #central > 1 and y <= minY + 3 and y < maxY - 6 then
			out[i] = "DM"
		elseif #central > 1 and y >= maxY - 3 and y > minY + 6 then
			out[i] = "AM"
		else
			table.insert(rest, i)
		end
	end
	byX(rest, slots)
	local cmNames = ({ { "CM" }, { "LCM", "RCM" }, { "LCM", "CM", "RCM" } })[#rest] or {}
	for k, i in rest do
		out[i] = cmNames[k] or (if slots[i].x < 50 then "LCM" else "RCM")
	end
	-- Doublons : L / R selon le côté.
	local seen: { [string]: number } = {}
	for i in slots do
		local name = out[i]
		if seen[name] then
			local first = seen[name]
			out[first] = (if slots[first].x <= slots[i].x then "L" else "R") .. name
			out[i] = (if slots[i].x < slots[first].x then "L" else "R") .. name
		else
			seen[name] = i
		end
	end
	return out
end

-- Forme de l'équipe, pour réserver une séquence à certaines formations (`when`).
function PlayShape.tags(slots: { Slot }, formationId: string?): { [string]: boolean }
	local df, fw = 0, 0
	for i, s in slots do
		if i > 1 and s.role == "DF" then
			df += 1
		elseif s.role == "FW" then
			fw += 1
		end
	end
	local tags: { [string]: boolean } = { ["back" .. df] = true, ["front" .. fw] = true }
	for _, label in PlayShape.labels(slots) do
		tags[label] = true
	end
	if formationId then
		tags[formationId] = true
	end
	return tags
end

local function baseName(label: string): string
	-- « LDM » (doublon) → « DM » ; les postes à côté naturel (LB, LCM…) restent tels quels.
	if CHAINS[label] then
		return label
	end
	return string.sub(label, 2)
end

-- Place (indice dans `labels`) qui joue le poste écrit `role`, hors `taken`. `spots[i]` = place de formation.
function PlayShape.resolve(
	role: string,
	labels: { string },
	spots: { { number } },
	taken: { [number]: boolean }
): number?
	for _, wanted in CHAINS[role] or { role } do
		for i, label in labels do
			if not taken[i] and (label == wanted or baseName(label) == wanted) then
				return i
			end
		end
	end
	if role == "GK" then
		return nil
	end
	local spot = PlayShape.SPOTS[role] or { 50, 50 }
	local best, bestDistance = nil, math.huge
	for i, label in labels do
		if not taken[i] and label ~= "GK" then
			local d = (spots[i][1] - spot[1]) ^ 2 + (spots[i][2] - spot[2]) ^ 2
			if d < bestDistance then
				best, bestDistance = i, d
			end
		end
	end
	return best
end

-- ─── Partition collective ───────────────────────────────────────────────────

local function lineOf(label: string): string
	local name = baseName(label)
	if name == "GK" then
		return "GK"
	elseif name == "LB" or name == "RB" or name == "LWB" or name == "RWB" then
		return "FB"
	elseif string.find(name, "CB") then
		return "CB"
	elseif name == "LW" or name == "RW" or name == "LS" or name == "RS" or name == "ST" then
		return if name == "LW" or name == "RW" then "W" else "ST"
	elseif name == "LM" or name == "RM" then
		return "WM"
	elseif name == "DM" then
		return "DM"
	elseif name == "AM" then
		return "AM"
	end
	return "CM"
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Phase par défaut : attaque selon la hauteur du ballon (relance → progression → dernier tiers), contre juste après
-- une récupération ; défense : repli juste après la perte, puis pressing / bloc médian / bloc bas.
function PlayShape.defaultPhase(attacking: boolean, situation: string, elapsed: number, ballY: number): string
	local turnover = string.sub(situation, 1, 8) == "recovery"
	if attacking then
		if turnover and elapsed < 3 then
			return "counter"
		elseif ballY < 36 then
			return "build"
		elseif ballY < 68 then
			return "progress"
		end
		return "final"
	end
	-- `ballY` : repère de l'équipe qui attaque.
	if turnover and elapsed < 3.5 then
		return "retreat"
	elseif ballY > 70 then
		return "low_block"
	elseif ballY > 38 then
		return "mid_block"
	end
	return "press"
end

-- Point visé et allure d'un joueur hors acteurs. `hx, hy` = sa place de formation ; `bx, by` = ballon ; tout dans le
-- repère de SON équipe. Phases d'attaque : build, progress, final, counter ; de défense : press, mid_block,
-- low_block, retreat.
function PlayShape.phaseTarget(
	phase: string,
	label: string,
	hx: number,
	hy: number,
	bx: number,
	by: number
): (number, number, Pace)
	local line = lineOf(label)
	local side = if hx < 45 then -1 elseif hx > 55 then 1 else 0
	local ballSide = if bx < 50 then -1 else 1
	local near = side == ballSide
	if line == "GK" then
		local y = if phase == "final" or phase == "progress" then 12 elseif phase == "low_block" then 4 else 6
		return 50 + (bx - 50) * 0.15, y, "jog"
	end
	-- ── Attaque ──
	if phase == "build" then
		if line == "CB" then
			return hx + (hx - 50) * 0.6, 15, "jog" -- les centraux s'écartent pour la relance
		elseif line == "FB" then
			return if side < 0 then 8 else 92, 36, "run" -- les latéraux prennent la largeur
		elseif line == "DM" then
			return lerp(50, bx, 0.4), math.max(by - 8, 24), "jog" -- le 6 décroche pour se montrer
		elseif line == "CM" then
			return lerp(hx, bx, 0.3), math.clamp(by + 12, 32, 52), "run" -- appels entre les lignes
		elseif line == "AM" then
			return lerp(50, bx, 0.25), 56, "jog"
		elseif line == "WM" then
			return if side < 0 then 8 else 92, 50, "jog"
		elseif line == "W" then
			return if side < 0 then 7 else 93, 64, "jog"
		end
		return 50 + (bx - 50) * 0.2, 74, "jog" -- l'attaquant fixe les centraux
	elseif phase == "progress" then
		if line == "CB" then
			return hx + (hx - 50) * 0.3, math.clamp(by - 28, 22, 45), "jog"
		elseif line == "FB" then
			if near then
				return if side < 0 then 7 else 93, math.clamp(by + 6, 30, 76), "run" -- dédoublement côté ballon
			end
			return if side < 0 then 18 else 82, math.clamp(by - 14, 24, 55), "jog"
		elseif line == "DM" then
			return lerp(50, bx, 0.3), math.clamp(by - 12, 26, 55), "jog" -- sentinelle derrière le ballon
		elseif line == "CM" then
			return lerp(hx, bx, 0.45), math.clamp(by + 6, 34, 74), "run" -- soutien en triangle
		elseif line == "AM" then
			return lerp(50, bx, 0.35), math.clamp(by + 14, 50, 80), "run" -- entre les lignes
		elseif line == "WM" then
			return if side < 0 then 8 else 92, math.clamp(by + 8, 45, 80), "run"
		elseif line == "W" then
			return if side < 0 then 9 else 91, math.clamp(by + 18, 62, 86), "run" -- appel en profondeur
		end
		return 50 + (bx - 50) * 0.25 + side * 10, math.clamp(by + 24, 70, 88), "run" -- dans le dos des centraux
	elseif phase == "final" then
		if line == "CB" then
			return hx + (hx - 50) * 0.2, 48, "jog"
		elseif line == "FB" then
			return if side < 0 then 8 else 92, if near then 72 else 56, if near then "run" else "jog"
		elseif line == "DM" then
			return lerp(50, bx, 0.3), 56, "jog" -- couvre le contre
		elseif line == "CM" then
			return lerp(hx, bx, 0.3), 74, "run" -- entrée de surface, deuxième ballon
		elseif line == "AM" then
			return lerp(50, bx, 0.2), 80, "run"
		elseif line == "WM" then
			return if near then (if side < 0 then 10 else 90) else (if side < 0 then 34 else 66), 80, "run"
		elseif line == "W" then
			if near then
				return if side < 0 then 10 else 90, 84, "run"
			end
			return 50 - ballSide * 12, 90, "sprint" -- l'ailier opposé attaque le second poteau
		end
		return 50 + ballSide * 6, 89, "sprint" -- l'attaquant attaque le premier poteau
	elseif phase == "counter" then
		if line == "CB" then
			return hx, math.max(hy + 8, 22), "jog"
		elseif line == "FB" then
			return hx, hy + 14, "run"
		elseif line == "DM" then
			return lerp(hx, bx, 0.3), math.max(hy + 8, by - 10), "run"
		elseif line == "CM" or line == "AM" or line == "WM" then
			return lerp(hx, bx, 0.25), math.clamp(math.max(hy + 18, by + 8), 30, 82), "sprint" -- appels de balle
		elseif line == "W" then
			return if side < 0 then 10 else 90, math.clamp(math.max(hy, by) + 22, 66, 90), "sprint"
		end
		return 50 + side * 8, math.clamp(math.max(hy, by) + 24, 72, 90), "sprint" -- l'attaquant file au but
	end
	-- ── Défense ── (`by` : repère du défenseur, petit = près de son but)
	local width = if phase == "low_block" then 0.6 elseif phase == "mid_block" then 0.75 else 0.9
	local shift = if phase == "low_block" then 0.35 else 0.3
	local x = 50 + (hx - 50) * width + (bx - 50) * shift
	if phase == "retreat" then
		if line == "ST" or line == "W" then
			return lerp(hx, bx, 0.2), math.max(hy - 26, 44), "sprint" -- les attaquants redescendent
		elseif line == "CM" or line == "AM" or line == "WM" then
			return x, math.max(hy - 16, 26), "sprint"
		elseif line == "DM" then
			return lerp(50, bx, 0.3), math.min(hy, 26), "run"
		end
		return x, math.clamp(by - 16, 12, 24), "run" -- la défense recule
	elseif phase == "press" then
		if line == "ST" or line == "W" then
			return lerp(hx, bx, 0.5), math.clamp(by - 6, 58, 92), "run" -- pressing sur la relance
		elseif line == "CM" or line == "AM" or line == "WM" or line == "DM" then
			return lerp(hx, bx, 0.35), math.clamp(by - 20, 42, 66), "run"
		end
		return lerp(hx, bx, 0.25), 40, "jog"
	elseif phase == "mid_block" then
		if line == "ST" or line == "W" then
			return lerp(hx, bx, 0.3), 52, "jog"
		elseif line == "CB" or line == "FB" then
			return x, math.clamp(by - 14, 20, 32), "jog"
		end
		return x, math.clamp(by + 4, 34, 46), "jog"
	end
	-- low_block
	if line == "ST" or line == "W" then
		return lerp(hx, bx, 0.3), 40, "jog"
	elseif line == "CB" or line == "FB" then
		return x, math.clamp(by - 6, 9, 16), "run"
	end
	return x, math.clamp(by - 2, 20, 30), "run"
end

return PlayShape
