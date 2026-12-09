// Génère src/shared/Config/VenueIntros.luau depuis les *_intro.json des 4 stades de match du palier 1
// (assets/blender/stade_{port,ranch,neon,brume}/export/). Caméra image par image (30 i/s), relative au centre du
// terrain (repère monde, Y haut, studs), plans (cuts) et titre du stade.
// Usage : node tools/gen_venue_intro.js
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");
const out = path.join(root, "src/shared/Config/VenueIntros.luau");

const VENUES = [
	{ id: "PortGris", dir: "stade_port", file: "port_intro.json" },
	{ id: "RanchTornado", dir: "stade_ranch", file: "ranch_intro.json" },
	{ id: "VilleNeon", dir: "stade_neon", file: "neon_intro.json" },
	{ id: "Brumenoire", dir: "stade_brume", file: "brume_intro.json" },
];

const r = (v) => String(Math.round(Number(v) * 1000) / 1000);
const rgb = (a) => `Color3.fromRGB(${a.map((x) => Math.round(x)).join(", ")})`;

const L = [];
L.push("--!strict");
L.push("-- GÉNÉRÉ par tools/gen_venue_intro.js depuis assets/blender/stade_*/export/*_intro.json — ne pas modifier à la main.");
L.push("-- Présentation de chaque stade de match du palier 1 avant l'entrée des joueurs : caméra image par image et titre.");
L.push("-- Repère : monde (Y haut), studs, relatif au centre du terrain (MatchVenues.center) ; pas de rotation par l'axe.");
L.push("-- Caméra : { f, px, py, pz, lx, ly, lz, fov } ; `cuts` = images où la caméra change de plan (pas d'interpolation).");
L.push("");
L.push("export type Intro = {");
L.push("\tsequence: string,");
L.push("\tstart: number,");
L.push("\tfinish: number,");
L.push("\tskippableAfter: number, -- images");
L.push("\tcuts: { number },");
L.push("\ttitle: string,");
L.push("\ttitleShow: number, -- image d'apparition du titre");
L.push("\ttitleHide: number, -- image de disparition du titre");
L.push("\ttitleColor: Color3,");
L.push("\taccentColor: Color3,");
L.push("\ttrimColor: Color3,");
L.push("\tcamera: { { number } },");
L.push("}");
L.push("");
L.push("local VenueIntros = {}");
L.push("");
L.push("VenueIntros.FPS = 30");
L.push("");
L.push("VenueIntros.VENUES = {");
for (const v of VENUES) {
	const file = path.join(root, "assets/blender", v.dir, "export", v.file);
	const data = JSON.parse(fs.readFileSync(file, "utf8"));
	const [name, s] = Object.entries(data.sequences)[0];
	L.push(`\t-- ${path.relative(root, file).split(path.sep).join("/")} : ${name}`);
	L.push(`\t${v.id} = {`);
	L.push(`\t\tsequence = ${JSON.stringify(name)},`);
	L.push(`\t\tstart = ${s.start},`);
	L.push(`\t\tfinish = ${s.end},`);
	L.push(`\t\tskippableAfter = ${s.skippableAfter},`);
	L.push(`\t\tcuts = { ${s.cuts.map((c) => c[1]).filter((f) => f > 0).join(", ")} },`);
	L.push(`\t\ttitle = ${JSON.stringify(s.title.text)},`);
	L.push(`\t\ttitleShow = ${s.title.showFrame},`);
	L.push(`\t\ttitleHide = ${s.title.hideFrame},`);
	L.push(`\t\ttitleColor = ${rgb(s.title.color)},`);
	L.push(`\t\taccentColor = ${rgb(s.title.accent)},`);
	L.push(`\t\ttrimColor = ${rgb(s.title.trim)},`);
	L.push("\t\tcamera = {");
	for (const k of s.camera) {
		L.push(`\t\t\t{ ${k.f}, ${r(k.pos[0])}, ${r(k.pos[1])}, ${r(k.pos[2])}, ${r(k.look[0])}, ${r(k.look[1])}, ${r(k.look[2])}, ${r(k.fov)} },`);
	}
	L.push("\t\t},");
	L.push("\t},");
}
L.push("} :: { [string]: Intro }");
L.push("");
L.push("return VenueIntros");
L.push("");
fs.writeFileSync(out, L.join("\n"));
console.log(`${VENUES.length} intros -> ${path.relative(root, out)}`);
