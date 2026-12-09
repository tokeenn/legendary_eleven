// Génère src/shared/Config/SigClips.luau depuis tools/sig_export/<clip>/<clip>.json (tools/blender/extract_sig_clips.py).
// Ids d'animation : tools/sig_export/published_sig_ids.json { "<action R15_Sig_...>": "<assetId>" } ; absent ou vide =
// le lecteur client retombe sur l'animation de match actuelle.
// Usage : node tools/gen_sig_clips.js
const fs = require("fs");
const path = require("path");
const dir = path.join(__dirname, "sig_export");
const idsPath = path.join(dir, "published_sig_ids.json");
const ids = fs.existsSync(idsPath) ? JSON.parse(fs.readFileSync(idsPath, "utf8")) : {};
// technique, issue, interaction (kind), aura (arrêts et tirs seulement), réglages impact frames (sig_post.py : impact,
// début du titre, aplat, radial, parallèle, transitions). Jugement Céleste volontairement absent.
const META = {
	cyclone: { tech: "blazing_cyclone", out: "success", kind: "Shot", aura: true, impact: 73, title: 38, flat: [216, 70, 20], radial: [63, 73], trans: [34] },
	cyclone_v2: { tech: "blazing_cyclone_v2", out: "success", kind: "Shot", aura: true, impact: 73, title: 38, flat: [216, 70, 20], radial: [63, 73], trans: [34] },
	winter_blade: { tech: "winter_blade", out: "success", kind: "Shot", aura: true, impact: 86, title: 40, flat: [150, 200, 255], radial: [76, 86], trans: [] },
	titan_palm: { tech: "titan_palm", out: "success", kind: "Catch", aura: true, impact: 70, title: 26, flat: [214, 150, 20], radial: [47, 66], trans: [10] },
	titan_palm_fail: { tech: "titan_palm", out: "fail", kind: "Catch", aura: true, impact: 70, title: 26, flat: [214, 150, 20], radial: [47, 66], trans: [10, 77] },
	titan_palm_v2: { tech: "titan_palm_v2", out: "success", kind: "Catch", aura: true, impact: 70, title: 26, flat: [214, 150, 20], radial: [47, 66], trans: [10] },
	titan_palm_v2_fail: { tech: "titan_palm_v2", out: "fail", kind: "Catch", aura: true, impact: 70, title: 26, flat: [214, 150, 20], radial: [47, 66], trans: [10, 77] },
	titan_palm_v3: { tech: "titan_palm_v3", out: "success", kind: "Catch", aura: true, impact: 70, title: 26, flat: [214, 150, 20], radial: [47, 66], trans: [10] },
	titan_palm_v3_fail: { tech: "titan_palm_v3", out: "fail", kind: "Catch", aura: true, impact: 70, title: 26, flat: [214, 150, 20], radial: [47, 66], trans: [10, 77] },
	sunrise_wall: { tech: "sunrise_wall", out: "success", kind: "Catch", aura: true, impact: 70, title: 40, flat: [230, 140, 40], radial: [59, 69], trans: [11, 46] },
	sunrise_wall_fail: { tech: "sunrise_wall", out: "fail", kind: "Catch", aura: true, impact: 70, title: 40, flat: [230, 140, 40], radial: [59, 69], trans: [11, 46, 76] },
	beat_drop: { tech: "beat_drop", out: "success", kind: "Dribble", aura: false },
	beat_drop_fail: { tech: "beat_drop", out: "fail", kind: "Dribble", aura: false },
	iron_rise: { tech: "iron_rise", out: "success", kind: "Block", vs: "shot", aura: false },
	iron_rise_fail: { tech: "iron_rise", out: "fail", kind: "Block", vs: "shot", aura: false },
	iron_rise_dribble: { tech: "iron_rise", out: "success", kind: "Block", vs: "dribble", aura: false },
	iron_rise_dribble_fail: { tech: "iron_rise", out: "fail", kind: "Block", vs: "dribble", aura: false },
	imperial_triad: { tech: "imperial_triad", out: "success", kind: "Shot", aura: true, impact: 84, title: 46, flat: [170, 215, 255], radial: [73, 84], parallel: [85, 95], trans: [36] },
	twin_thunder: { tech: "twin_thunder", out: "success", kind: "Shot", aura: true, impact: 73, title: 36, flat: [150, 200, 255], radial: [61, 73], parallel: [77, 96], trans: [9] },
};
const n = (v) => String(v);
const arr = (a) => "{" + a.join(",") + "}";
const out = [];
for (const clip of Object.keys(META)) {
	const f = path.join(dir, clip, clip + ".json");
	if (!fs.existsSync(f)) continue;
	const d = JSON.parse(fs.readFileSync(f, "utf8"));
	const m = META[clip];
	const rigs = Object.entries(d.rigs).map(([name, r]) => {
		const raw = ids[r.action] || "";
		const id = raw ? "rbxassetid://" + String(raw).replace(/^rbxassetid:\/\//, "") : "";
		const root = r.moving ? "{" + r.root.map(arr).join(",") + "}" : arr(r.root);
		return `\t\t\t{ name = "${name}", action = "${r.action}", animationId = "${id}", moving = ${r.moving}, root = ${root} },`;
	});
	const props = Object.entries(d.props).map(([name, p]) => `\t\t\t["${name}"] = {${p.map(arr).join(",")}},`);
	const marks = d.markers.map(([fr, nm]) => `{ ${fr}, "${nm}" }`).join(", ");
	const opt = (k, v) => (v === undefined ? "" : `\t\t${k} = ${typeof v === "string" ? JSON.stringify(v) : Array.isArray(v) ? arr(v) : n(v)},\n`);
	out.push(
		`\t["${clip}"] = {\n\t\tid = "${clip}",\n\t\ttechnique = "${m.tech}",\n\t\toutcome = "${m.out}",\n\t\tkind = "${m.kind}",\n` +
			opt("versus", m.vs) + `\t\taura = ${m.aura},\n` + opt("impact", m.impact) + opt("titleFrame", m.title) + opt("flat", m.flat) +
			opt("radial", m.radial) + opt("parallel", m.parallel) + opt("transitions", m.trans) +
			`\t\tfps = ${d.fps},\n\t\tframes = ${d.frames},\n\t\tmarkers = { ${marks} },\n\t\tcams = {${d.cams.map(arr).join(",")}},\n` +
			`\t\trigs = {\n${rigs.join("\n")}\n\t\t},\n\t\tprops = {\n${props.join("\n")}\n\t\t},\n\t},`
	);
}
const luau = `--!strict
-- GÉNÉRÉ par tools/gen_sig_clips.js depuis tools/sig_export/ — ne pas modifier à la main.
-- Cinématiques de super-techniques (Design, [MSG-020-CODE]) : coordonnées en studs Roblox dans le repère du clip
-- (origine = origine Blender ; −Z = direction du tir adverse pour les arrêts). \`cams\` : une ligne par image
-- { x, y, z, r00..r22, fov } ; \`rigs[i].root\` : CFrame de la racine (12 nombres, par image si \`moving\`) ;
-- \`animationId\` vide = non publiée (le lecteur retombe sur l'animation actuelle). Jugement Céleste : exclu.

export type Rig = { name: string, action: string, animationId: string, moving: boolean, root: { any } }
export type Clip = {
	id: string,
	technique: string,
	outcome: "success" | "fail",
	kind: string,
	versus: string?,
	aura: boolean,
	impact: number?,
	titleFrame: number?,
	flat: { number }?,
	radial: { number }?,
	parallel: { number }?,
	transitions: { number }?,
	fps: number,
	frames: number,
	markers: { { any } },
	cams: { { number } },
	rigs: { Rig },
	props: { [string]: { { number } } },
}

local CLIPS: { [string]: Clip } = {
${out.join("\n")}
}

local SigClips = {}
SigClips.CLIPS = CLIPS

-- Clip d'une technique : issue, et contre quoi pour Rempart de Fer ("shot" / "dribble").
function SigClips.find(technique: string, outcome: string, versus: string?): Clip?
	for _, clip in CLIPS do
		if clip.technique == technique and clip.outcome == outcome and (clip.versus == nil or clip.versus == versus) then
			return clip
		end
	end
	return nil
end

return SigClips
`;
fs.writeFileSync(path.join(__dirname, "..", "src/shared/Config/SigClips.luau"), luau);
console.log("clips :", out.length, "taille", luau.length);
