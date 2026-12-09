// Génère src/shared/Config/VenueLights.luau depuis les *_lights.json des 4 stades de match du palier 1
// (assets/blender/stade_{port,ranch,neon,brume}/export/). Positions relatives au centre du terrain (studs, Y haut).
// Chaque stade a : les lumières locales (hors « Sun »), une ambiance (profil ZoneLighting) et le soleil (informatif).
// Section fx = effets d'ambiance joués par src/client/VenueFX.luau.
// Usage : node tools/gen_venue_lights.js
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");
const out = path.join(root, "src/shared/Config/VenueLights.luau");

const VENUES = [
	{ id: "PortGris", dir: "stade_port", file: "port_lights.json", markers: "port_markers.json" },
	{ id: "RanchTornado", dir: "stade_ranch", file: "ranch_lights.json", markers: "ranch_markers.json" },
	{ id: "VilleNeon", dir: "stade_neon", file: "neon_lights.json", markers: "neon_markers.json" },
	{ id: "Brumenoire", dir: "stade_brume", file: "brume_lights.json", markers: "brume_markers.json" },
];

// Effets d'ambiance (VenueFX, client) : choix de réalisation par stade. Les valeurs du ciel (sky) et les pièces
// qui tournent (rotating, markers.json) viennent des JSON de Design ; le reste est réglé ici.
// Positions relatives au centre du terrain (studs).
const FX = {
	PortGris: {
		// Faisceau du phare : la lumière « Lighthouse_Beam » tourne d'un tour en 12 s (note de port_lights.json).
		lighthouse: { light: "Lighthouse_Beam", period: 12, length: 160 },
	},
	RanchTornado: {
		// Paille et poussière dorée qui volent vers +X (note de ranch_lights.json).
		straw: { wind: [14, -1.5, 0], rate: 26 },
	},
	VilleNeon: {
		// Pluie fine (note de neon_lights.json : Rate 400, gouttes verticales bleutées).
		rain: { rate: 650, reducedRate: 220, color: [0.62, 0.74, 1] },
	},
	Brumenoire: {
		// Nappes de brume au ras du sol + corbeaux qui tournent au-dessus du cimetière (Cemetery_Gate).
		fog: { rate: 3, color: [0.66, 0.64, 0.8], height: 5 },
		crows: { center: [-192.8, 95, -285.7], radius: 80, count: 7, period: 26 },
	},
};
// Réglages de lisibilité par stade (vérifiés en jeu) : les ambiances de Design laissent la pelouse presque noire.
// Ville Néon : lumières de Roblox plafonnées à 60 studs de portée, les projecteurs d'angle n'atteignent pas la pelouse,
// donc ambiance relevée et brume allégée (la nuit et les couleurs néon restent).
const TWEAK = {
	VilleNeon: {
		lighting: { Brightness: 2.4, Ambient: [0.46, 0.44, 0.66], OutdoorAmbient: [0.52, 0.5, 0.74], ExposureCompensation: 0.6 },
		atmosphere: { Density: 0.18, Haze: 1 },
	},
	// Brumenoire : la brume bleue noyait la pelouse (densité 0,48) ; on garde le côté sombre mais la pelouse reste verte.
	Brumenoire: {
		lighting: { Brightness: 2.2, Ambient: [0.42, 0.44, 0.55], OutdoorAmbient: [0.5, 0.52, 0.62], ExposureCompensation: 0.5 },
		atmosphere: { Density: 0.22, Haze: 1.2 },
	},
};
const SKY_KEYS = ["StarCount", "SunAngularSize", "MoonAngularSize", "CelestialBodiesShown"];

const n = (v) => String(Math.round(Number(v) * 10000) / 10000);
const str = (s) => JSON.stringify(s);
const vec = (a) => `Vector3.new(${a.map(n).join(", ")})`;
const col = (a) => `Color3.new(${a.map(n).join(", ")})`;

const COLOR_KEYS = new Set(["Ambient", "OutdoorAmbient", "ColorShift_Top", "ColorShift_Bottom", "Color", "Decay", "TintColor"]);
// Propriétés non réglables en cours de partie ou hors du profil ZoneLighting.
const SKIP = new Set(["Technology", "note"]);

function dict(obj, indent) {
	const rows = [];
	for (const [k, v] of Object.entries(obj || {})) {
		if (SKIP.has(k)) continue;
		let lua;
		if (COLOR_KEYS.has(k) && Array.isArray(v)) lua = col(v);
		else if (typeof v === "boolean") lua = String(v);
		else if (typeof v === "number") lua = n(v);
		else continue;
		rows.push(`${indent}\t${k} = ${lua},`);
	}
	return `{\n${rows.join("\n")}\n${indent}}`;
}

// Valeurs Luau d'un objet JS simple (nombres, booléens, chaînes, tableaux de 3 nombres = Vector3).
function lua(v) {
	if (typeof v === "number") return n(v);
	if (typeof v === "boolean") return String(v);
	if (typeof v === "string") return str(v);
	if (Array.isArray(v)) return vec(v);
	return `{ ${Object.entries(v)
		.map(([k, x]) => `${k} = ${lua(x)}`)
		.join(", ")} }`;
}

function fxBlock(v, data, markers) {
	const fx = { ...(FX[v.id] || {}) };
	const sky = {};
	for (const k of SKY_KEYS) if (data.sky && data.sky[k] !== undefined) sky[k] = data.sky[k];
	if (Object.keys(sky).length) fx.sky = sky;
	const rows = Object.entries(fx).map(([k, x]) => `\t\t\t${k} = ${lua(x)},`);
	// Les pivots des markers.json sont dans le repère d'avant la rotation de 180° (axe Y) de l'import des stades : X et Z inversés
	// (vérifié en jeu : l'éolienne du Ranch décrivait un grand cercle avec le pivot brut).
	const rotating = Object.entries(markers.rotating || {}).map(([part, r]) => ({ part, pivot: [-r.pivot[0], r.pivot[1], -r.pivot[2]], axis: r.axis, rpm: r.rpm }));
	if (rotating.length) rows.push(`\t\t\trotating = { ${rotating.map(lua).join(", ")} },`);
	return `{\n${rows.join("\n")}\n\t\t}`;
}

const L = [];
L.push("--!strict");
L.push("-- GÉNÉRÉ par tools/gen_venue_lights.js depuis assets/blender/stade_*/export/*_lights.json — ne pas modifier à la main.");
L.push("-- Lumières et ambiance des 4 stades de match du palier 1. Positions en studs relatives au centre du terrain");
L.push("-- (MatchVenues.center) ; construites par VenueLightService (serveur) dans Workspace.Maps.<id>.Lights.");
L.push("-- `profile` = ambiance appliquée par ZoneLighting pendant le match (attribut MatchZone = id du stade).");
L.push("");
L.push("export type LightDef = {");
L.push("\tname: string,");
L.push("\tkind: string, -- PointLight | SpotLight");
L.push("\tpos: Vector3,");
L.push("\tdir: Vector3,");
L.push("\tcolor: Color3,");
L.push("\trange: number,");
L.push("\tbrightness: number,");
L.push("\tangle: number,");
L.push("}");
L.push("export type Profile = {");
L.push("\tLIGHTING: { [string]: any },");
L.push("\tATMOSPHERE: { [string]: any },");
L.push("\tBLOOM: { [string]: any },");
L.push("\tCOLOR: { [string]: any }?,");
L.push("}");
L.push("export type Fx = {");
L.push("	sky: { StarCount: number?, SunAngularSize: number?, MoonAngularSize: number?, CelestialBodiesShown: boolean? }?,");
L.push("	rotating: { { part: string, pivot: Vector3, axis: Vector3, rpm: number } }?,");
L.push("	lighthouse: { light: string, period: number, length: number }?,");
L.push("	straw: { wind: Vector3, rate: number }?,");
L.push("	rain: { rate: number, reducedRate: number, color: Vector3 }?,");
L.push("	fog: { rate: number, color: Vector3, height: number }?,");
L.push("	crows: { center: Vector3, radius: number, count: number, period: number }?,");
L.push("}");
L.push("export type Venue = { lights: { LightDef }, profile: Profile, sunColor: Color3, sunBrightness: number, fx: Fx }");
L.push("");
L.push("local VenueLights = {}");
L.push("");
L.push("VenueLights.VENUES = {");
let total = 0;
for (const v of VENUES) {
	const file = path.join(root, "assets/blender", v.dir, "export", v.file);
	const data = JSON.parse(fs.readFileSync(file, "utf8"));
	const markers = JSON.parse(fs.readFileSync(path.join(root, "assets/blender", v.dir, "export", v.markers), "utf8"));
	const tweak = TWEAK[v.id] || {};
	data.lighting = { ...(data.lighting || {}), ...(tweak.lighting || {}) };
	data.atmosphere = { ...(data.atmosphere || {}), ...(tweak.atmosphere || {}) };
	const sun = (data.lights || []).find((l) => l.type === "Sun");
	const locals = (data.lights || []).filter((l) => l.type !== "Sun");
	L.push(`\t-- ${path.relative(root, file).split(path.sep).join("/")}`);
	L.push(`\t${v.id} = {`);
	L.push("\t\tlights = {");
	for (const l of locals) {
		const kind = l.type === "SpotLight" ? "SpotLight" : "PointLight";
		const angle = kind === "SpotLight" ? Math.min(Number(l.angle || 90), 120) : 0;
		L.push(
			`\t\t\t{ name = ${str(l.name)}, kind = ${str(kind)}, pos = ${vec(l.pos)}, dir = ${vec(l.dir)}, color = ${col(l.color)}, range = ${n(l.range)}, brightness = ${n(l.brightness)}, angle = ${n(angle)} },`,
		);
		total++;
	}
	L.push("\t\t},");
	L.push("\t\tprofile = {");
	L.push(`\t\t\tLIGHTING = ${dict(data.lighting, "\t\t\t")},`);
	L.push(`\t\t\tATMOSPHERE = ${dict(data.atmosphere, "\t\t\t")},`);
	L.push(`\t\t\tBLOOM = ${dict(data.bloom, "\t\t\t")},`);
	L.push(`\t\t\tCOLOR = ${dict(data.colorCorrection, "\t\t\t")},`);
	L.push("\t\t},");
	L.push(`\t\tsunColor = ${sun ? col(sun.color) : "Color3.new(1, 1, 1)"},`);
	L.push(`\t\tsunBrightness = ${sun ? n(sun.brightness) : "0"},`);
	L.push(`\t\tfx = ${fxBlock(v, data, markers)},`);
	L.push("\t},");
}
L.push("} :: { [string]: Venue }");
L.push("");
L.push("return VenueLights");
L.push("");
fs.writeFileSync(out, L.join("\n"));
console.log(`${VENUES.length} stades, ${total} lumières -> ${path.relative(root, out)}`);
