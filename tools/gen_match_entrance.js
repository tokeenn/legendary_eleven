// Génère src/shared/Config/MatchEntrance.luau depuis l'entrée des joueurs de Claude Desktop
// (assets/blender/r15/export_entree/entree.json + r15_entree.json) et les ids publiés (published_anim_ids.json).
// Usage : node tools/gen_match_entrance.js
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
const dir = path.join(root, 'assets/blender/r15/export_entree');
const data = JSON.parse(fs.readFileSync(path.join(dir, 'entree.json'), 'utf8'));
const clips = JSON.parse(fs.readFileSync(path.join(dir, 'r15_entree.json'), 'utf8'));
const ids = JSON.parse(fs.readFileSync(path.join(root, 'assets/blender/r15/published_anim_ids.json'), 'utf8'));
const outPath = path.join(root, 'src/shared/Config/MatchEntrance.luau');

// Stades de match du palier 1 (Design, assets/blender/stade_*/export/*_markers.json) : même mise en scène que le Grand
// Stade (NationalStadium), recalée sur le tunnel et les bancs de chaque stade. Repère : pour ces stades, la mise en scène
// est tournée de 180° (rot180 : le lecteur inverse l'axe), car leur tunnel est du côté +Z du monde alors que celui du
// Grand Stade est du côté -Z ; ainsi x / z des marqueurs = décalage monde (X, Z) par rapport au centre du terrain.
const P1_STADES = [
	{ id: 'PortGris', file: 'stade_port/export/port_markers.json' },
	{ id: 'RanchTornado', file: 'stade_ranch/export/ranch_markers.json' },
	{ id: 'VilleNeon', file: 'stade_neon/export/neon_markers.json' },
	{ id: 'Brumenoire', file: 'stade_brume/export/brume_markers.json' },
];
function adaptLayout(layout, natTunnelZ, tunnel, benchHome, benchAway) {
	const out = JSON.parse(JSON.stringify(layout));
	const fix = (p) => (Math.abs(p[1] - natTunnelZ) < 0.01 ? [tunnel[0] + p[0], tunnel[1]] : p);
	for (const side of ['home', 'away']) {
		for (const w of out.teams[side]) w.path = w.path.map(fix);
		const c = out.coaches[side];
		const bench = side === 'home' ? benchHome : benchAway;
		c.path = [[tunnel[0], tunnel[1]], [bench[0], bench[1]]];
	}
	return out;
}
const nat = data.venues.NationalStadium;
for (const st of P1_STADES) {
	const m = JSON.parse(fs.readFileSync(path.join(root, 'assets/blender', st.file), 'utf8')).markers;
	const tunnel = [m.TunnelExit[0], m.TunnelExit[2]];
	const benchHome = [m.BenchHome[0], m.BenchHome[2]];
	const benchAway = [m.BenchAway[0], m.BenchAway[2]];
	const v = { rot180: true, tunnel, benchHome, benchAway };
	for (const fmt of ['full', 'quick']) {
		if (nat[fmt] && nat[fmt].teams) v[fmt] = adaptLayout(nat[fmt], nat.tunnel[1], tunnel, benchHome, benchAway);
	}
	data.venues[st.id] = v;
}

// Terrains 4v4 de Design (assets/blender/courts/export/court_*.json) : pas de tunnel, l'entrée part du repère Captain le plus
// proche (Captain_2, au milieu du bord nord). Les modèles sont posés avec une rotation de 180° (préau / tribune côté +Z du
// monde) : mise en scène en rot180, x / z = décalage monde (X, Z) par rapport au Court_Center ; les repères du JSON sont donc
// inversés (x et z) et multipliés par l'échelle posée (CourtScale : 0,92 au Collège). Pas de repère de banc : à côté des capitaines.
// Format rapide (n = 4) seulement.
const COURTS = [
	{ id: 'Court_College', file: 'court_college.json', scale: 0.92 },
	{ id: 'Court_Academy', file: 'court_academy.json', scale: 1 },
	{ id: 'Court_Stadium', file: 'court_stadium.json', scale: 1 },
	{ id: 'Court_Nova', file: 'court_nova.json', scale: 1 },
];
for (const c of COURTS) {
	const j = JSON.parse(fs.readFileSync(path.join(root, 'assets/blender/courts/export', c.file), 'utf8'));
	const caps = j.captains.map((k) => [-k.position[0] * c.scale, -k.position[2] * c.scale]);
	const tunnel = caps[1]; // repère Captain le plus proche du milieu du terrain
	const xs = caps.map((p) => p[0]);
	const benchHome = [Math.min(...xs) - 8, caps[0][1]]; // équipe à domicile côté -X du monde (rot180)
	const benchAway = [Math.max(...xs) + 8, caps[0][1]];
	data.venues[c.id] = {
		rot180: true,
		tunnel,
		benchHome,
		benchAway,
		quick: adaptLayout(nat.quick, nat.tunnel[1], tunnel, benchHome, benchAway),
	};
}

const r = (n) => Math.round(n * 1000) / 1000;
const vec2 = (p) => `{ ${r(p[0])}, ${r(p[1])} }`;
const vec3 = (p) => `{ ${r(p[0])}, ${r(p[1])}, ${r(p[2])} }`;
const str = (s) => JSON.stringify(s);

const missing = [];
const L = [];
L.push('--!strict');
L.push('-- GÉNÉRÉ par tools/gen_match_entrance.js — ne pas éditer à la main.');
L.push("-- Entrée des joueurs et des coachs avant le coup d'envoi (Claude Desktop, 2026-12-04, demande du créateur).");
L.push('-- Repère terrain : origine au centre de la pelouse, x = sens d\'attaque de l\'équipe à domicile,');
L.push('-- z = x:Cross(Vector3.yAxis), studs ; points 2D = { x, z }. Caméras : pos / lookAt relatifs au point « rel ».');
L.push('-- Règles (Desktop / créateur) :');
for (const rule of data._regles) L.push(`--   • ${rule}`);
L.push('');
L.push('export type Anim = { id: string, duration: number, loop: boolean }');
L.push('export type Walker = { order: number, startDelay: number, path: { { number } }, finish: string }');
L.push('export type Coach = { startDelay: number, path: { { number } }, walk: string, speed: number, onArrive: { string } }');
L.push('export type Layout = { lineupZ: number, facing: { number }, teams: { home: { Walker }, away: { Walker } }, coaches: { home: Coach, away: Coach } }');
L.push('export type Venue = { tunnel: { number }, benchHome: { number }, benchAway: { number }, rot180: boolean?, full: Layout?, quick: Layout? }');
L.push('export type Shot = { id: string, t: number, dur: number, rel: string, pos: { number }, lookAt: { number }, fov: number, dolly: { number } }');
L.push('');
L.push('local MatchEntrance = {}');
L.push('');
L.push(`MatchEntrance.WALK_SPEED = ${r(data.walkSpeed)}`);
L.push(`MatchEntrance.SPACING = ${r(data.spacing)}`);
L.push('MatchEntrance.SKIPPABLE_AFTER = 3 -- s');
L.push('');
L.push('MatchEntrance.ANIMS = {');
for (const [name, c] of Object.entries(clips)) {
	if (name.startsWith('_')) continue;
	const id = ids[name];
	if (!id) missing.push(name);
	L.push(`\t${name} = { id = ${str(id ? 'rbxassetid://' + id : '')}, duration = ${r(c.duration)}, loop = ${c.loop ? 'true' : 'false'} },`);
}
L.push('} :: { [string]: Anim }');
L.push('');
L.push('MatchEntrance.SHOTS = {');
for (const s of data.shots) {
	const c = s.cam;
	L.push(`\t{ id = ${str(s.id)}, t = ${r(s.t)}, dur = ${r(s.dur)}, rel = ${str(c.rel)}, pos = ${vec3(c.pos)}, lookAt = ${vec3(c.lookAt)}, fov = ${r(c.fov)}, dolly = ${vec3(c.dolly || [0, 0, 0])} }, -- ${s.note}`);
}
L.push('} :: { Shot }');
L.push('');

function layout(lay, indent) {
	const t = indent;
	const out = [];
	out.push(`${t}lineupZ = ${r(lay.lineupZ)},`);
	out.push(`${t}facing = ${vec2(lay.facing)},`);
	out.push(`${t}teams = {`);
	for (const side of ['home', 'away']) {
		out.push(`${t}\t${side} = {`);
		for (const w of lay.teams[side]) {
			out.push(`${t}\t\t{ order = ${w.order}, startDelay = ${r(w.startDelay)}, path = { ${w.path.map(vec2).join(', ')} }, finish = ${str(w.end)} },`);
		}
		out.push(`${t}\t},`);
	}
	out.push(`${t}},`);
	out.push(`${t}coaches = {`);
	for (const side of ['home', 'away']) {
		const c = lay.coaches[side];
		out.push(`${t}\t${side} = { startDelay = ${r(c.startDelay)}, path = { ${c.path.map(vec2).join(', ')} }, walk = ${str(c.walk)}, speed = ${r(c.speed)}, onArrive = { ${c.onArrive.map(str).join(', ')} } },`);
	}
	out.push(`${t}},`);
	return out;
}

L.push('MatchEntrance.VENUES = {');
for (const [name, v] of Object.entries(data.venues)) {
	L.push(`\t${name} = {`);
	L.push(`\t\ttunnel = ${vec2(v.tunnel)},`);
	L.push(`\t\tbenchHome = ${vec2(v.benchHome)},`);
	L.push(`\t\tbenchAway = ${vec2(v.benchAway)},`);
	if (v.rot180) L.push('		rot180 = true,');
	for (const fmt of ['full', 'quick']) {
		if (v[fmt] && v[fmt].teams) {
			L.push(`\t\t${fmt} = {`);
			L.push(...layout(v[fmt], '\t\t\t'));
			L.push('\t\t},');
		}
	}
	L.push('\t},');
}
L.push('} :: { [string]: Venue }');
L.push('');
L.push('return MatchEntrance');
L.push('');

fs.writeFileSync(outPath, L.join('\n'));
console.log(`MatchEntrance.luau écrit (${Object.keys(data.venues).length} lieux)`);
if (missing.length) {
	console.error('ids manquants : ' + missing.join(', '));
	process.exit(1);
}
