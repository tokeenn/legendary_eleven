// Convertit l'extraction Blender (tools/blender/extract_intro.py) en module Luau pour le jeu.
// Usage : node tools/gen_intro_path.js intro.json
// Repère : Blender (Z haut, mètres) → repère de l'export FBX utilisé pour la carte (Y haut, -Z vers l'école) :
//   (x, y, z) → (x, z, -y). Le jeu recale ensuite ce repère sur la carte importée grâce aux repères.
"use strict";
const fs = require("fs");
const path = require("path");

const input = process.argv[2];
if (!input) {
	console.error("Usage : node tools/gen_intro_path.js intro.json");
	process.exit(1);
}
const data = JSON.parse(fs.readFileSync(input, "utf8"));

const r = (v) => Math.round(v * 10000) / 10000;

// m = 3 lignes × 4 colonnes (rotation 3×3 + translation), repère Blender.
function toFbx(m) {
	const R = [
		[m[0], m[1], m[2]],
		[m[4], m[5], m[6]],
		[m[8], m[9], m[10]],
	];
	const t = [m[3], m[7], m[11]];
	// A = [[1,0,0],[0,0,1],[0,-1,0]] ; R' = A·R ; t' = A·t
	const Rf = [R[0], R[2], R[1].map((v) => -v)];
	const tf = [t[0], t[2], -t[1]];
	return { R: Rf, t: tf };
}

function cframeRow(m) {
	const { R, t } = toFbx(m);
	return [t[0], t[1], t[2], R[0][0], R[0][1], R[0][2], R[1][0], R[1][1], R[1][2], R[2][0], R[2][1], R[2][2]].map(r);
}

// Champ de vision vertical Roblox à partir de la focale (capteur en largeur, image 16:9).
const [resX, resY] = data.res;
const lens = data.frames[0].lens;
const hfov = 2 * Math.atan(data.sensor_width / (2 * lens));
const vfov = (2 * Math.atan(Math.tan(hfov / 2) / (resX / resY)) * 180) / Math.PI;

// Portes : seuls les échantillons où elles bougent (relatif à la première image).
function doorTrack(list) {
	const first = JSON.stringify(list[0]);
	const rows = [];
	list.forEach((m, i) => {
		if (JSON.stringify(m) !== first) rows.push([i + 1, ...cframeRow(m)]);
	});
	return { initial: cframeRow(list[0]), moving: rows };
}

const markers = {};
for (const [name, p] of Object.entries(data.markers)) markers[name] = [r(p[0]), r(p[2]), r(-p[1])];

const lines = [];
lines.push("--!strict");
lines.push("-- GÉNÉRÉ par tools/gen_intro_path.js à partir de Tilleuls_Entree.blend — ne pas modifier à la main.");
lines.push("-- Repère de l'export FBX (Y haut, mètres) ; échantillon = { x, y, z, R00, R01, R02, R10, R11, R12, R20, R21, R22 }.");
lines.push("");
lines.push("local IntroPath = {}");
lines.push("");
lines.push(`IntroPath.FPS = ${data.fps}`);
lines.push(`IntroPath.STEP = ${data.step} -- images Blender entre deux échantillons`);
lines.push(`IntroPath.FIRST_FRAME = ${data.start}`);
lines.push(`IntroPath.LAST_FRAME = ${data.end}`);
lines.push(`IntroPath.FIELD_OF_VIEW = ${r(vfov)}`);
lines.push("");
lines.push("-- Centre des repères (mètres, repère FBX) : sert à recaler la trajectoire sur la carte importée.");
lines.push("IntroPath.MARKERS = {");
for (const [name, p] of Object.entries(markers)) lines.push(`\t${name} = Vector3.new(${p.join(", ")}),`);
lines.push("}");
lines.push("");
lines.push("IntroPath.CAMERA = {");
for (const f of data.frames) lines.push(`\t{ ${cframeRow(f.m).join(", ")} },`);
lines.push("} :: { { number } }");
lines.push("");
lines.push("-- Portes de l'école : position initiale + échantillons où elles bougent ({ index, ...cframe }).");
lines.push("IntroPath.DOORS = {");
for (const [name, list] of Object.entries(data.doors)) {
	if (!list.length) continue;
	const track = doorTrack(list);
	lines.push(`\t${name} = {`);
	lines.push(`\t\tinitial = { ${track.initial.join(", ")} },`);
	lines.push("\t\tmoving = {");
	for (const row of track.moving) lines.push(`\t\t\t{ ${row.join(", ")} },`);
	lines.push("\t\t},");
	lines.push("\t},");
}
lines.push("} :: { [string]: { initial: { number }, moving: { { number } } } }");
lines.push("");
lines.push("return IntroPath");
lines.push("");

const outPath = path.join(__dirname, "..", "src", "client", "Intro", "IntroPath.luau");
fs.mkdirSync(path.dirname(outPath), { recursive: true });
fs.writeFileSync(outPath, lines.join("\n"));
console.log(`OK ${data.frames.length} échantillons, FOV ${r(vfov)}°, écrit dans ${outPath}`);
