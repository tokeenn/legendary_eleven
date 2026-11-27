// Convertit l'extraction des effets (tools/blender/extract_intro_fx.py) en module Luau.
// Usage : node tools/gen_intro_fx.js fx.json   → src/client/Intro/IntroFX.luau (généré)
// Chaque effet : images-clés (seulement quand quelque chose change) =
//   { échantillon, visible, opacité, échelle, x, y, z, R00…R22 }
// Transformation relative à la caméra pour les effets accrochés à la caméra (repère caméra identique
// dans Blender et Roblox), sinon repère de l'export FBX (comme la trajectoire de caméra).
"use strict";
const fs = require("fs");
const path = require("path");

const input = process.argv[2];
if (!input) {
	console.error("Usage : node tools/gen_intro_fx.js fx.json");
	process.exit(1);
}
const data = JSON.parse(fs.readFileSync(input, "utf8"));
const r = (v) => Math.round(v * 10000) / 10000;
const r3 = (v) => Math.round(v * 1000) / 1000; // millimètre / millième : invisible à l'écran

// Sépare rotation (normalisée), échelle uniforme et translation ; convertit au repère FBX si besoin.
function decompose(m, toFbx) {
	let R = [
		[m[0], m[1], m[2]],
		[m[4], m[5], m[6]],
		[m[8], m[9], m[10]],
	];
	let t = [m[3], m[7], m[11]];
	const cols = [0, 1, 2].map((c) => Math.hypot(R[0][c], R[1][c], R[2][c]) || 1);
	const s = (cols[0] + cols[1] + cols[2]) / 3;
	R = R.map((row) => row.map((v, c) => v / cols[c]));
	if (toFbx) {
		R = [R[0], R[2], R[1].map((v) => -v)];
		t = [t[0], t[2], -t[1]];
	}
	return { s, values: [t[0], t[1], t[2], ...R.flat()] };
}

const lines = [];
lines.push("--!strict");
lines.push("-- GÉNÉRÉ par tools/gen_intro_fx.js à partir de Tilleuls_Entree.blend — ne pas modifier à la main.");
lines.push("-- Image-clé = { échantillon, visible, opacité, échelle, x, y, z, R00, R01, R02, R10, R11, R12, R20, R21, R22 }");
lines.push("");
lines.push("local IntroFX = {}");
lines.push("");
lines.push(`IntroFX.STEP = ${data.step}`);
lines.push(`IntroFX.FX_FRAME = ${data.fxFrame} -- image à laquelle les effets ont été exportés dans la carte`);
lines.push(`IntroFX.FX_SAMPLE = ${Math.floor((data.fxFrame - data.start) / data.step) + 1}`);
lines.push("");
lines.push("-- export = { échelle, x, y, z, R00…R22 } à l'image d'export (recalage des pièces importées).");
lines.push(
	"export type Effect = { onCamera: boolean, pieces: { string }, export: { number }, keys: { { number } } }"
);
lines.push("");
lines.push("IntroFX.EFFECTS = {");
let keyCount = 0;
for (const [name, fx] of Object.entries(data.fx)) {
	const keys = [];
	let last = null;
	fx.samples.forEach((sample, i) => {
		const [rawVisible, alpha, ...m] = sample;
		// Invisible ou opacité nulle : une seule image-clé « caché », la position n'importe pas.
		const visible = rawVisible && alpha > 0.001 ? 1 : 0;
		const { s, values } = decompose(m, !fx.onCamera);
		const row = visible
			? [i + 1, 1, r3(alpha), r3(s), ...values.map(r3)]
			: [i + 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1];
		const signature = JSON.stringify(row.slice(1));
		if (signature !== last) {
			keys.push(row);
			last = signature;
		}
	});
	keyCount += keys.length;
	// Transformation à l'image d'export (même si l'effet y est invisible) : sert au recalage des pièces.
	const exportSample = fx.samples[Math.floor((data.fxFrame - data.start) / data.step)];
	const exported = decompose(exportSample.slice(2), !fx.onCamera);
	const pieces = fx.pieces.map((p) => `"${name}${p.suffix}"`).join(", ");
	lines.push(`\t${name} = {`);
	lines.push(`\t\tonCamera = ${fx.onCamera},`);
	lines.push(`\t\tpieces = { ${pieces} },`);
	lines.push(`\t\texport = { ${[r3(exported.s), ...exported.values.map(r3)].join(", ")} },`);
	lines.push("\t\tkeys = {");
	for (const k of keys) lines.push(`\t\t\t{ ${k.join(", ")} },`);
	lines.push("\t\t},");
	lines.push("\t},");
}
lines.push("} :: { [string]: Effect }");
lines.push("");
// Lumière des portes (intensité Blender, normalisée 0–1).
const energy = data.doorLight.energy;
const maxEnergy = Math.max(...energy) || 1;
const dl = data.doorLight.position;
lines.push("-- Lumière des portes : position (repère FBX) et intensité par échantillon (0–1).");
lines.push(`IntroFX.DOOR_LIGHT_POSITION = Vector3.new(${r(dl[0])}, ${r(dl[2])}, ${r(-dl[1])})`);
lines.push(`IntroFX.DOOR_LIGHT = { ${energy.map((e) => r(e / maxEnergy)).join(", ")} }`);
lines.push("");
lines.push("return IntroFX");
lines.push("");

const outPath = path.join(__dirname, "..", "src", "client", "Intro", "IntroFX.luau");
fs.writeFileSync(outPath, lines.join("\n"));
console.log(`OK ${Object.keys(data.fx).length} effets, ${keyCount} images-clés, écrit dans ${outPath}`);
