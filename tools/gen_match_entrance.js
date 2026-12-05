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
L.push('export type Venue = { tunnel: { number }, benchHome: { number }, benchAway: { number }, full: Layout?, quick: Layout? }');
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
