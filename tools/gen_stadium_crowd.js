// Public du Grand Stade National à partir de crowd_seats_blender.csv (34 753 places, mètres Blender).
// Usage : node tools/gen_stadium_crowd.js
//  → src/shared/Stadium/CrowdData.luau : panneaux de foule (un par tronçon de rangée) + supporters 3D
//    des premiers rangs et autour du tunnel (≈ 1 500 au maximum) ;
//  → assets/maps/T_Crowd.png (texture de foule stylisée) et assets/maps/T_Confetti.png.
"use strict";
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const ROOT = path.join(__dirname, "..");
const CSV = path.join(ROOT, "assets", "blender", "stade", "export_fans", "crowd_seats_blender.csv");
const TUNNEL = [0, -50.26];
const NEAR_ROWS = 4; // premiers rangs de la tribune basse en modèles 3D
const NEAR_TUNNEL = 60 / 3.571; // 60 studs autour du tunnel
const MAX_FANS = 1500;
const RUN_GAP = 1.9; // m : au-delà, allée ou escalier → nouveau panneau
const RUN_MAX = 24; // places par panneau au maximum
const FAN_VARIANTS = 24;

const seats = fs
	.readFileSync(CSV, "utf8")
	.trim()
	.split(/\r?\n/)
	.slice(1)
	.map((line) => {
		const [x, y, z, rz] = line.split(";").map(Number);
		return { x, y, z, rz };
	});

// Rangées : même hauteur (z).
const rows = new Map();
for (const s of seats) {
	const key = s.z.toFixed(2);
	if (!rows.has(key)) rows.set(key, []);
	rows.get(key).push(s);
}
const levels = [...rows.keys()].map(Number).sort((a, b) => a - b);
const lowRows = new Set(levels.slice(0, NEAR_ROWS).map((z) => z.toFixed(2)));

// Supporters 3D : premiers rangs + abords du tunnel (les plus proches du tunnel d'abord si plafond atteint).
let near = seats.filter(
	(s) => lowRows.has(s.z.toFixed(2)) || Math.hypot(s.x - TUNNEL[0], s.y - TUNNEL[1]) < NEAR_TUNNEL,
);
near.sort((a, b) => Math.hypot(a.x - TUNNEL[0], a.y - TUNNEL[1]) - Math.hypot(b.x - TUNNEL[0], b.y - TUNNEL[1]));
near = near.slice(0, MAX_FANS);
const nearSet = new Set(near);

// Panneaux : tronçons continus d'une rangée (triés par angle autour du centre).
const panels = [];
for (const [, list] of rows) {
	const rest = list.filter((s) => !nearSet.has(s));
	rest.sort((a, b) => Math.atan2(a.y, a.x) - Math.atan2(b.y, b.x));
	let run = [];
	const flush = () => {
		if (run.length === 0) return;
		const a = run[0];
		const b = run[run.length - 1];
		let dx = b.x - a.x;
		let dy = b.y - a.y;
		let len = Math.hypot(dx, dy);
		const cx = (a.x + b.x) / 2;
		const cy = (a.y + b.y) / 2;
		if (len < 1e-3) {
			// Place isolée : orientée vers le centre du terrain.
			dx = -cy;
			dy = cx;
			len = 0;
		}
		// Normale du panneau tournée vers le centre du terrain.
		let nx = -dy;
		let ny = dx;
		if (nx * -cx + ny * -cy < 0) {
			nx = -nx;
			ny = -ny;
		}
		const facing = Math.atan2(ny, nx);
		panels.push([cx, cy, a.z, facing, len + 0.59, run.length]);
		run = [];
	};
	for (const s of rest) {
		const last = run[run.length - 1];
		if (last && (Math.hypot(s.x - last.x, s.y - last.y) > RUN_GAP || run.length >= RUN_MAX)) flush();
		// Changement de direction (angle d'un polygone de tribune) : nouveau panneau.
		if (run.length >= 2) {
			const p = run[run.length - 2];
			const d1 = Math.atan2(last.y - p.y, last.x - p.x);
			const d2 = Math.atan2(s.y - last.y, s.x - last.x);
			let diff = Math.abs(d1 - d2);
			if (diff > Math.PI) diff = 2 * Math.PI - diff;
			if (diff > 0.25) flush();
		}
		run.push(s);
	}
	flush();
}

const r = (v, n = 2) => Math.round(v * 10 ** n) / 10 ** n;
let seed = 7;
const rand = () => {
	seed = (seed * 16807) % 2147483647;
	return seed / 2147483647;
};

const lines = [];
lines.push("--!strict");
lines.push("-- GÉNÉRÉ par tools/gen_stadium_crowd.js à partir de crowd_seats_blender.csv — ne pas modifier à la main.");
lines.push("-- Mètres Blender (x, y, z = hauteur du siège).");
lines.push("");
lines.push("local CrowdData = {}");
lines.push("");
lines.push(`CrowdData.SEATS = ${seats.length}`);
lines.push("CrowdData.SEAT_SPACING = 0.59");
lines.push("");
lines.push("-- Panneaux : { x, y, z, orientation (rad, normale vers le terrain), longueur (m), places }.");
lines.push("CrowdData.PANELS = {");
for (const p of panels) lines.push(`\t{ ${[r(p[0]), r(p[1]), r(p[2]), r(p[3], 3), r(p[4]), p[5]].join(", ")} },`);
lines.push("} :: { { number } }");
lines.push("");
lines.push("-- Supporters 3D : { x, y, z, rz (rad), variante 0..23 }.");
lines.push("CrowdData.FANS = {");
for (const s of near) lines.push(`\t{ ${[r(s.x), r(s.y), r(s.z), r(s.rz, 3), Math.floor(rand() * FAN_VARIANTS)].join(", ")} },`);
lines.push("} :: { { number } }");
lines.push("");
lines.push("return CrowdData");
lines.push("");
const out = path.join(ROOT, "src", "shared", "Stadium", "CrowdData.luau");
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, lines.join("\n"));

// ── PNG ─────────────────────────────────────────────────────────────────────
function png(width, height, pixel) {
	const raw = Buffer.alloc((width * 4 + 1) * height);
	for (let y = 0; y < height; y++) {
		raw[y * (width * 4 + 1)] = 0;
		for (let x = 0; x < width; x++) {
			const [R, G, B, A] = pixel(x, y);
			const o = y * (width * 4 + 1) + 1 + x * 4;
			raw[o] = R;
			raw[o + 1] = G;
			raw[o + 2] = B;
			raw[o + 3] = A;
		}
	}
	const crcTable = [];
	for (let n = 0; n < 256; n++) {
		let c = n;
		for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
		crcTable[n] = c >>> 0;
	}
	const crc = (buf) => {
		let c = 0xffffffff;
		for (const b of buf) c = crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
		return (c ^ 0xffffffff) >>> 0;
	};
	const chunk = (type, data) => {
		const len = Buffer.alloc(4);
		len.writeUInt32BE(data.length);
		const body = Buffer.concat([Buffer.from(type), data]);
		const c = Buffer.alloc(4);
		c.writeUInt32BE(crc(body));
		return Buffer.concat([len, body, c]);
	};
	const ihdr = Buffer.alloc(13);
	ihdr.writeUInt32BE(width, 0);
	ihdr.writeUInt32BE(height, 4);
	ihdr[8] = 8;
	ihdr[9] = 6;
	return Buffer.concat([
		Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
		chunk("IHDR", ihdr),
		chunk("IDAT", zlib.deflateSync(raw)),
		chunk("IEND", Buffer.alloc(0)),
	]);
}

// Foule stylisée : 8 supporters par tuile (largeur d'une place chacun), maillots bleu / blanc / or,
// quelques écharpes levées ; fond = siège sombre.
const W = 512;
const H = 128;
const SHIRTS = [
	[31, 79, 166],
	[31, 79, 166],
	[240, 242, 246],
	[212, 163, 59],
	[31, 79, 166],
	[240, 242, 246],
	[212, 163, 59],
	[26, 50, 110],
];
const SKINS = [
	[241, 204, 170],
	[198, 140, 98],
	[141, 92, 62],
	[228, 182, 140],
	[96, 62, 42],
	[235, 195, 160],
	[176, 120, 82],
	[214, 166, 126],
];
const HAIR = [
	[30, 24, 20],
	[60, 40, 25],
	[20, 20, 22],
	[140, 100, 50],
	[25, 22, 20],
	[90, 60, 30],
	[15, 15, 18],
	[200, 170, 110],
];
const cell = W / 8;
const crowd = png(W, H, (x, y) => {
	const i = Math.floor(x / cell);
	const u = (x % cell) / cell - 0.5;
	const bob = (i % 3) * 3;
	const v = y + bob;
	// tête
	const hx = u * cell;
	const hy = v - 34;
	if (hx * hx + hy * hy < 13 * 13) {
		if (hy < -4 && hx * hx + hy * hy > 5 * 5) return [...HAIR[i], 255];
		return [...SKINS[i], 255];
	}
	// bras levés (un sur trois)
	if (i % 3 === 1 && v > 6 && v < 50 && Math.abs(Math.abs(u) - 0.36) < 0.06) return [...SKINS[i], 255];
	// écharpe tendue au-dessus des têtes
	if (i % 3 === 1 && v > 4 && v < 12 && Math.abs(u) < 0.42) return [212, 163, 59, 255];
	// torse
	if (v > 46 && v < 110 && Math.abs(u) < 0.38 - (v < 56 ? (56 - v) * 0.01 : 0)) return [...SHIRTS[i], 255];
	// siège
	if (v >= 100) return [36, 42, 58, 255];
	return [0, 0, 0, 0];
});
fs.writeFileSync(path.join(ROOT, "assets", "maps", "T_Crowd.png"), crowd);
const confetti = png(32, 16, () => [255, 255, 255, 255]);
fs.writeFileSync(path.join(ROOT, "assets", "maps", "T_Confetti.png"), confetti);

console.log(`OK ${seats.length} places · ${levels.length} rangées · ${panels.length} panneaux · ${near.length} supporters 3D`);
