// Convertit l'extraction de l'Académie d'élite (tools/blender/export_elite.py) en module Luau.
// Usage : node tools/gen_elite_intro.js elite.json   → src/shared/Academy/AcademyData.luau
// Repère : Blender (Z haut, mètres) → repère de l'export FBX (Y haut) : (x, y, z) → (x, z, -y).
// Le jeu recale ensuite ce repère sur la carte importée grâce aux repères ArrivalStart / PitchView.
"use strict";
const fs = require("fs");
const path = require("path");

const input = process.argv[2];
if (!input) {
	console.error("Usage : node tools/gen_elite_intro.js elite.json");
	process.exit(1);
}
const data = JSON.parse(fs.readFileSync(input, "utf8"));
const r = (v, n = 4) => Math.round(v * 10 ** n) / 10 ** n;
const vec = (p) => [r(p[0]), r(p[2]), r(-p[1])];

// m = 3 lignes × 4 colonnes (rotation + translation) ; A·R et A·t avec A = (x, z, -y).
function cameraRow(m, lens) {
	const R = [
		[m[0], m[1], m[2]],
		[m[4], m[5], m[6]],
		[m[8], m[9], m[10]],
	];
	const t = [m[3], m[7], m[11]];
	const Rf = [R[0], R[2], R[1].map((v) => -v)];
	const tf = [t[0], t[2], -t[1]];
	// Champ de vision vertical Roblox à partir de la focale (capteur en largeur, image 16:9).
	const [resX, resY] = data.res;
	const hfov = 2 * Math.atan(data.sensor_width / (2 * lens));
	const vfov = (2 * Math.atan(Math.tan(hfov / 2) / (resX / resY)) * 180) / Math.PI;
	return [...tf, ...Rf[0], ...Rf[1], ...Rf[2], vfov].map((v) => r(v));
}

// Courbe d'émission d'une matière, relative à sa valeur finale (1 = allumée normalement).
function glow(list) {
	const final = list[list.length - 1] || 1;
	return list.map((v) => r(v / final, 3));
}

const KIND = { SPOT: "Spot", POINT: "Point", AREA: "Area" };
const lights = data.lights
	.filter((l) => l.final > 0)
	.sort((a, b) => a.name.localeCompare(b.name))
	.map((l) => {
		const p = vec(l.pos);
		const d = vec(l.dir);
		return `\t{ name = "${l.name}", kind = "${KIND[l.type]}", position = Vector3.new(${p.join(", ")}), direction = Vector3.new(${d.join(", ")}), color = Color3.new(${l.color.join(", ")}), energy = ${r(l.final, 1)}, peak = ${r(l.energy / l.final, 3)}, onFrame = ${l.onFrame ?? data.start}, angle = ${l.angle ?? 0} },`;
	});

const lines = [];
lines.push("--!strict");
lines.push("-- GÉNÉRÉ par tools/gen_elite_intro.js à partir de Elite_Academy.blend — ne pas modifier à la main.");
lines.push("-- Repère de l'export FBX (Y haut, mètres).");
lines.push("");
lines.push("export type Light = {");
lines.push("\tname: string,");
lines.push('\tkind: "Spot" | "Point" | "Area",');
lines.push("\tposition: Vector3,");
lines.push("\tdirection: Vector3,");
lines.push("\tcolor: Color3,");
lines.push("\tenergy: number, -- énergie Blender une fois allumée (W)");
lines.push("\tpeak: number, -- surcharge à l'allumage (« clac »), relative à `energy`");
lines.push("\tonFrame: number, -- image Blender de l'allumage dans l'intro");
lines.push("\tangle: number, -- ouverture du cône (degrés, projecteurs)");
lines.push("}");
lines.push("");
lines.push("local AcademyData = {}");
lines.push("");
lines.push(`AcademyData.FPS = ${data.fps}`);
lines.push(`AcademyData.STEP = ${data.step} -- images Blender entre deux échantillons`);
lines.push(`AcademyData.FIRST_FRAME = ${data.start}`);
lines.push(`AcademyData.LAST_FRAME = ${data.end}`);
lines.push("");
lines.push("-- Centre des repères (mètres, repère FBX).");
lines.push("AcademyData.MARKERS = {");
for (const [name, p] of Object.entries(data.markers)) lines.push(`\t${name} = Vector3.new(${vec(p).join(", ")}),`);
lines.push("} :: { [string]: Vector3 }");
lines.push("");
lines.push("-- Caméra de l'intro : { x, y, z, R00, R01, R02, R10, R11, R12, R20, R21, R22, champ de vision }.");
lines.push("AcademyData.CAMERA = {");
for (const f of data.frames) lines.push(`\t{ ${cameraRow(f.m, f.lens).join(", ")} },`);
lines.push("} :: { { number } }");
lines.push("");
lines.push("-- Émission des matières lumineuses par échantillon, relative à l'état allumé.");
lines.push("AcademyData.GLOW = {");
const GLOW_NAMES = { M_Neon: "Neon", M_NeonRed: "NeonRed", M_Warm: "Warm", M_EmblemGlow: "Glow" };
for (const [mat, list] of Object.entries(data.mats)) lines.push(`\t${GLOW_NAMES[mat]} = { ${glow(list).join(", ")} },`);
lines.push("} :: { [string]: { number } }");
lines.push("");
lines.push("AcademyData.LIGHTS = {");
lines.push(...lights);
lines.push("} :: { Light }");
lines.push("");
lines.push("return AcademyData");
lines.push("");

const outPath = path.join(__dirname, "..", "src", "shared", "Academy", "AcademyData.luau");
fs.mkdirSync(path.dirname(outPath), { recursive: true });
fs.writeFileSync(outPath, lines.join("\n"));
console.log(`OK ${data.frames.length} échantillons, ${lights.length} lumières → ${outPath}`);
