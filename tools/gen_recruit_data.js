// Animation de recrutement → module Luau (tools/blender/extract_recrutement.py → recrutement.json + markers.json).
// Usage : node tools/gen_recruit_data.js assets/maps/recrutement.json assets/blender/recrutement/markers.json
//  → src/shared/Recruit/RecruitData.luau
// Repère « scène » : (x, y, z) Blender de Recrutement_Stade.blend → (x, z, −y) en mètres (Y haut).
// Ce stade est le Grand Stade National tourné d'un demi-tour : le jeu passe de la scène au monde par
// RecruitMap.toWorld (même conversion que StadiumMap, demi-tour compris).
"use strict";
const fs = require("fs");
const path = require("path");

const [input, markersPath] = process.argv.slice(2);
if (!input || !markersPath) {
	console.error("Usage : node tools/gen_recruit_data.js recrutement.json markers.json");
	process.exit(1);
}
const data = JSON.parse(fs.readFileSync(input, "utf8"));
const markers = JSON.parse(fs.readFileSync(markersPath, "utf8"));
const STEP = 2;

// Repères ajoutés par le jeu (absents des marqueurs Blender) : séquence Secret, § 6.6 de
// docs/design/PROMPTS_BLENDER_RECRUTEMENT.md (glitch de l'écran 36 → 45, éclair qui frappe la pelouse à 75).
const EXTRA_MARKERS = {
	Normal_Secret: { Glitch: 36, Strike: 75 },
};
const r = (v, n = 4) => Math.round(v * 10 ** n) / 10 ** n;

// m = 3 × 4 (rotation + translation) Blender → (position, quaternion) dans le repère scène.
function convert(m) {
	const R = [
		[m[0], m[1], m[2]],
		[m[4], m[5], m[6]],
		[m[8], m[9], m[10]],
	];
	const A = [R[0], R[2], R[1].map((v) => -v)];
	const pos = [m[3], m[11], -m[7]];
	// Normalise les colonnes (échelle éventuelle des os).
	for (let c = 0; c < 3; c++) {
		const len = Math.hypot(A[0][c], A[1][c], A[2][c]) || 1;
		for (let row = 0; row < 3; row++) A[row][c] /= len;
	}
	const [m00, m01, m02] = A[0];
	const [m10, m11, m12] = A[1];
	const [m20, m21, m22] = A[2];
	let qw, qx, qy, qz;
	const tr = m00 + m11 + m22;
	if (tr > 0) {
		const s = Math.sqrt(tr + 1) * 2;
		qw = 0.25 * s;
		qx = (m21 - m12) / s;
		qy = (m02 - m20) / s;
		qz = (m10 - m01) / s;
	} else if (m00 > m11 && m00 > m22) {
		const s = Math.sqrt(1 + m00 - m11 - m22) * 2;
		qw = (m21 - m12) / s;
		qx = 0.25 * s;
		qy = (m01 + m10) / s;
		qz = (m02 + m20) / s;
	} else if (m11 > m22) {
		const s = Math.sqrt(1 + m11 - m00 - m22) * 2;
		qw = (m02 - m20) / s;
		qx = (m01 + m10) / s;
		qy = 0.25 * s;
		qz = (m12 + m21) / s;
	} else {
		const s = Math.sqrt(1 + m22 - m00 - m11) * 2;
		qw = (m10 - m01) / s;
		qx = (m02 + m20) / s;
		qy = (m12 + m21) / s;
		qz = 0.25 * s;
	}
	return [...pos, qx, qy, qz, qw].map((v) => r(v));
}

// Focale → champ de vision vertical Roblox (capteur 36 mm horizontal, image 16:9).
const fov = (lens) => r((2 * Math.atan((data.sensor / 2) * (9 / 16) / lens) * 180) / Math.PI, 3);

const scenePoint = (p) => `Vector3.new(${r(p[0])}, ${r(p[2])}, ${r(-p[1])})`;

const L = [];
L.push("--!strict");
L.push("-- GÉNÉRÉ par tools/gen_recruit_data.js à partir de Recrutement_Stade.blend — ne pas modifier à la main.");
L.push("-- Repère scène en mètres (x, hauteur, −y Blender) ; échantillon = { x, y, z, qx, qy, qz, qw [, champ de vision] }.");
L.push("");
L.push("local RecruitData = {}");
L.push("");
L.push(`RecruitData.FPS = ${data.fps}`);
L.push(`RecruitData.STEP = ${STEP} -- images entre deux échantillons`);
L.push("");
L.push("-- Repères temporels (images à 30 i/s) et début de la marche du joueur, par plan caméra.");
L.push("RecruitData.SHOTS = {");
for (const key of Object.keys(data.cameras)) {
	const info = markers["Cam_" + key];
	if (!info) continue;
	const all = Object.assign({}, info.markers, EXTRA_MARKERS[key] || {});
	const m = Object.entries(all)
		.map(([k, v]) => `${k} = ${v}`)
		.join(", ");
	L.push(`\t${key} = { frames = ${info.frames}, celebrate = ${info.celebrate ? info.celebrate.start_frame : 0}, markers = { ${m} } },`);
}
L.push("} :: { [string]: { frames: number, celebrate: number, markers: { [string]: number } } }");
L.push("");
L.push("-- Célébrations : durée et temps fort.");
L.push("RecruitData.CELEBRATIONS = {");
for (const key of Object.keys(data.celebrations)) {
	const info = markers["Celebrate_" + key];
	L.push(`\t${key} = { frames = ${info ? info.frames : data.celebrations[key].length - 1}, peak = ${info ? info.markers.Peak : 0} },`);
}
L.push("} :: { [string]: { frames: number, peak: number } }");
L.push("");
const pts = markers._points_blender_m;
L.push("-- Points de la scène (mètres, repère scène).");
L.push("RecruitData.POINTS = {");
for (const name of ["RevealSpot", "TunnelExit", "SmokeTunnel", "PositionDecal"]) L.push(`\t${name} = ${scenePoint(pts[name])},`);
L.push("} :: { [string]: Vector3 }");
L.push("RecruitData.PYRO = {");
for (const p of pts["Pyro_1..8"]) L.push(`\t${scenePoint(p)},`);
L.push("} :: { Vector3 }");
L.push("RecruitData.FIREWORKS = {");
for (const p of [[-92.19, -50, 37.38], [92.19, -50, 37.38], [92.19, 50, 37.38], [-92.19, 50, 37.38]]) L.push(`\t${scenePoint(p)},`);
L.push("} :: { Vector3 }");
L.push(`RecruitData.SCREEN_HEIGHT = { start = ${pts.ScreenCube_bottom_start_z}, finish = ${pts.ScreenCube_bottom_end_z} }`);
L.push("");
// Défilé ×5 (BLD-001) : places de la ligne (1 = moins rare, à gauche vu de la caméra), lueur de la porte du tunnel.
const multi = markers.Multi;
if (multi) {
	L.push("-- Défilé ×5 : places de la ligne (1 = moins rare, à gauche vu de la caméra) et lueur de la porte du tunnel.");
	L.push("RecruitData.MULTI = {");
	L.push("	slots = {");
	for (let i = 1; i <= 5; i++) L.push(`		${scenePoint(multi.slots["Multi_Slot_" + i])},`);
	L.push("	},");
	L.push(`	walkSlot = 3, -- la marche Walk_Multi et le plan Multi_Walk cadrent la place 3`);
	L.push(`	doorGlow = ${scenePoint(multi.door_glow)},`);
	L.push("} :: { slots: { Vector3 }, walkSlot: number, doorGlow: Vector3 }");
}
L.push("");
L.push("RecruitData.CAMERAS = {");
for (const [key, frames] of Object.entries(data.cameras)) {
	L.push(`\t${key} = {`);
	for (let i = 0; i < frames.length; i += STEP) L.push(`\t\t{ ${[...convert(frames[i].m), fov(frames[i].lens)].join(", ")} },`);
	L.push("\t},");
}
L.push("} :: { [string]: { { number } } }");
L.push("");
const BONES = ["HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg"];
L.push("-- Os du joueur (R6), dans cet ordre.");
L.push(`RecruitData.BONES = { ${BONES.map((b) => `"${b}"`).join(", ")} }`);
L.push("RecruitData.REST = {");
for (const b of BONES) L.push(`\t{ ${convert(data.rest[b]).join(", ")} },`);
L.push("} :: { { number } }");
L.push("");
L.push("-- Célébrations : par image, les 7 os à la suite (7 × 7 nombres).");
L.push("RecruitData.POSES = {");
for (const [key, frames] of Object.entries(data.celebrations)) {
	L.push(`\t${key} = {`);
	for (let i = 0; i < frames.length; i += STEP) L.push(`\t\t{ ${BONES.flatMap((b) => convert(frames[i][b])).join(", ")} },`);
	L.push("\t},");
}
L.push("} :: { [string]: { { number } } }");
L.push("");
L.push("return RecruitData");
L.push("");

const out = path.join(__dirname, "..", "src", "shared", "Recruit", "RecruitData.luau");
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, L.join("\n"));
console.log(`OK ${Object.keys(data.cameras).length} plans, ${Object.keys(data.celebrations).length} célébrations → ${out} (${Math.round(fs.statSync(out).size / 1024)} Ko)`);
