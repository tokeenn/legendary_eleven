// Génère src/shared/Config/MatchSequences.luau depuis les séquences de match de Claude Desktop
// (assets/blender/r15/export_sequences/sequences.json) et les ids publiés (assets/blender/r15/published_anim_ids.json).
// Usage : node tools/gen_match_sequences.js
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
const seqPath = path.join(root, 'assets/blender/r15/export_sequences/sequences.json');
const idsPath = path.join(root, 'assets/blender/r15/published_anim_ids.json');
const outPath = path.join(root, 'src/shared/Config/MatchSequences.luau');

const data = JSON.parse(fs.readFileSync(seqPath, 'utf8'));
const ids = JSON.parse(fs.readFileSync(idsPath, 'utf8'));
const r = (n) => Math.round(n * 1000) / 1000;

function resolveId(action) {
	const candidates = [action, action.replace(/^R15_/, ''), action.replace(/^R15_Seq_/, '')];
	for (const c of candidates) {
		if (ids[c]) return 'rbxassetid://' + ids[c];
	}
	return null;
}

const missing = new Set();
const lines = [];
lines.push('--!strict');
lines.push('-- GÉNÉRÉ par tools/gen_match_sequences.js — ne pas éditer à la main.');
lines.push('-- Séquences de match imposées (Claude Desktop, MATCH-004) : caméra image par image et acteurs.');
lines.push(`-- ${data.note}`);
lines.push('-- Repère : +X = sens d\'attaque de l\'équipe concernée, Y haut, studs, relatif au point central.');
lines.push('-- Caméra : { f, px, py, pz, lx, ly, lz, fov } ; racine : { f, x, y, z, yawDeg } (regard = (sin yaw, 0, cos yaw)).');
lines.push('');
lines.push('export type Strip = { anim: string, start: number, finish: number, speed: number }');
lines.push('export type Actor = { root: { { number } }, strips: { Strip } }');
lines.push('export type Sequence = { start: number, finish: number, skippableAfter: number, cuts: { { any } }, camera: { { number } } }');
lines.push('');
lines.push('local MatchSequences = {}');
lines.push('');
lines.push('MatchSequences.FPS = 30');
lines.push('');
lines.push('MatchSequences.SEQUENCES = {');
for (const [name, s] of Object.entries(data.sequences)) {
	lines.push(`\t${name} = {`);
	lines.push(`\t\tstart = ${s.start},`);
	lines.push(`\t\tfinish = ${s.end},`);
	lines.push(`\t\tskippableAfter = ${s.skippableAfter},`);
	lines.push(`\t\tcuts = { ${s.cuts.map((c) => `{ "${c[0]}", ${c[1]} }`).join(', ')} },`);
	lines.push('\t\tcamera = {');
	for (const k of s.camera) {
		lines.push(`\t\t\t{ ${k.f}, ${r(k.pos[0])}, ${r(k.pos[1])}, ${r(k.pos[2])}, ${r(k.look[0])}, ${r(k.look[1])}, ${r(k.look[2])}, ${r(k.fov)} },`);
	}
	lines.push('\t\t},');
	lines.push('\t},');
}
lines.push('} :: { [string]: Sequence }');
lines.push('');
lines.push('MatchSequences.ACTORS = {');
for (const [name, a] of Object.entries(data.actors)) {
	lines.push(`\t${name} = {`);
	lines.push('\t\troot = {');
	for (const k of a.root) {
		lines.push(`\t\t\t{ ${k.map(r).join(', ')} },`);
	}
	lines.push('\t\t},');
	lines.push('\t\tstrips = {');
	for (const st of a.strips) {
		const id = resolveId(st.action);
		if (!id) missing.add(st.action);
		lines.push(`\t\t\t{ anim = "${id || ''}", start = ${st.start}, finish = ${st.end}, speed = ${st.speed ?? 1} }, -- ${st.action}`);
	}
	lines.push('\t\t},');
	lines.push('\t},');
}
lines.push('} :: { [string]: Actor }');
lines.push('');
lines.push('return MatchSequences');
lines.push('');

fs.writeFileSync(outPath, lines.join('\n'));
console.log(JSON.stringify({ ok: true, out: outPath, bytes: fs.statSync(outPath).size, missing: [...missing] }));
