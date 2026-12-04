// Génère src/shared/Config/MatchInteractions.luau depuis le pack d'interactions v2 de Claude Desktop
// (MATCH-003) et copie les KeyframeSequence .rbxmx dans src/shared/MatchInteractions (repli Studio).
// Usage : node tools/gen_match_interactions.js
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");
const exportDir = path.join(root, "assets/blender/r15/export_interactions_v2");
const indexPath = path.join(exportDir, "r15_interactions_v2_anims.json");
const interactionsPath = path.join(exportDir, "interactions_v2.json");
const publishedPath = path.join(root, "assets/blender/r15/published_anim_ids.json");
const out = path.join(root, "src/shared/Config/MatchInteractions.luau");
const animsDir = path.join(root, "src/shared/MatchInteractions");

const index = JSON.parse(fs.readFileSync(indexPath, "utf8"));
const interactions = JSON.parse(fs.readFileSync(interactionsPath, "utf8"));
const published = JSON.parse(fs.readFileSync(publishedPath, "utf8"));
const rig = index._rig || "R15";
const num = (v) => Number(v).toString();
const vec = (v) => (v ? `Vector3.new(${v.map(num).join(", ")})` : "nil");
const str = (v) => JSON.stringify(String(v));

// Copie des séquences pour le repli Studio.
fs.mkdirSync(animsDir, { recursive: true });
for (const f of fs.readdirSync(animsDir)) if (f.endsWith(".rbxmx")) fs.unlinkSync(path.join(animsDir, f));
for (const [, a] of Object.entries(index)) {
	if (a && a.file) fs.copyFileSync(path.join(exportDir, a.file), path.join(animsDir, a.file));
}

const animEntries = [];
for (const [key, a] of Object.entries(index)) {
	if (key.startsWith("_") || !a || !a.file) continue;
	const sequence = a.file.replace(".rbxmx", "");
	const raw = published[sequence] || published[key] || "";
	const animationId = raw ? `rbxassetid://${String(raw).replace(/^rbxassetid:\/\//, "")}` : "";
	const markers = Object.entries(a.markers || {})
		.map(([k, v]) => `${k} = ${num(v)}`)
		.join(", ");
	animEntries.push(
		`\t[${str(sequence)}] = {\n` +
			`\t\tsequence = ${str(sequence)},\n` +
			`\t\tanimationId = ${str(animationId)},\n` +
			`\t\tduration = ${num(a.duration)},\n` +
			`\t\tloop = ${a.loop},\n` +
			`\t\tpriority = Enum.AnimationPriority.${a.priority},\n` +
			`\t\tmarkers = { ${markers} },\n` +
			`\t\tendOffset = ${vec(a.endOffsetHRP)},\n` +
			`\t\tendYawDeg = ${a.endYawDeg == null ? "nil" : num(a.endYawDeg)},\n` +
			`\t},`
	);
}

const familyEntries = Object.entries(interactions.families)
	.map(
		([key, f]) =>
			`\t${key} = { gapResolve = ${num(f.gapResolve)}, approachA = ${str(f.approachA)}, approachD = ${str(f.approachD)} },`
	)
	.join("\n");

const minDistanceEntries = Object.entries(interactions.minDistanceStuds || {})
	.map(([key, v]) => `\t${key} = ${num(v)},`)
	.join("\n");

const interactionEntries = Object.entries(interactions.interactions)
	.map(
		([key, it]) =>
			`\t${key} = { family = ${str(it.family)}, A = ${str(it.A)}, D = ${str(it.D)} },`
	)
	.join("\n");

const hud = (interactions.decision.hud || []).map(str).join(", ");
const timeRamp = (interactions.resolve.timeRamp || []).map(num).join(", ");

const luau = `--!strict
-- GÉNÉRÉ par tools/gen_match_interactions.js depuis assets/blender/r15/export_interactions_v2/ — ne pas modifier à la main.
-- Pack d'interactions v2 (MATCH-003) : 23 interactions, 42 animations R15.
-- \`ANIMS\` : KeyframeSequence synchronisée par Rojo dans Shared/MatchInteractions (test local) et Animation publiée.
-- \`BY_ID\` : animation de résolution côté attaquant (A) et côté défenseur (D) ; \`FAMILIES\` : approche et écart.

export type Anim = {
	sequence: string,
	animationId: string,
	duration: number,
	loop: boolean,
	priority: Enum.AnimationPriority,
	markers: { [string]: number },
	endOffset: Vector3?,
	endYawDeg: number?,
}

export type Interaction = {
	family: string,
	A: string,
	D: string,
}

export type Family = {
	gapResolve: number,
	approachA: string,
	approachD: string,
}

local MatchInteractions = {}

MatchInteractions.RIG = ${str(rig)}
MatchInteractions.GAP_TRIGGER = ${num(interactions.gapTrigger)}
MatchInteractions.GAP_RESOLVE = ${num(interactions.gapResolve)}

MatchInteractions.DECISION = {
	animTimeScale = ${num(interactions.decision.animTimeScale)},
	rootSpeedScale = ${num(interactions.decision.rootSpeedScale)},
	enterRampFrames30 = ${num(interactions.decision.enterRampFrames30)},
	durationSec = ${num(interactions.decision.durationSec)},
	hud = { ${hud} },
}

MatchInteractions.RESOLVE = {
	timeRamp = { ${timeRamp} },
	rampSec = ${num(interactions.resolve.rampSec)},
	rampCurve = ${str(interactions.resolve.rampCurve)},
	blendInSec = ${num(interactions.resolve.blendInSec)},
}

MatchInteractions.FAMILIES = {
${familyEntries}
} :: { [string]: Family }

MatchInteractions.MIN_DISTANCE = {
${minDistanceEntries}
} :: { [string]: number }

MatchInteractions.BY_ID = {
${interactionEntries}
} :: { [string]: Interaction }

MatchInteractions.ANIMS = {
${animEntries.join("\n")}
} :: { [string]: Anim }

return MatchInteractions
`;

fs.writeFileSync(out, luau);
console.log(
	`${Object.keys(interactions.interactions).length} interactions, ${animEntries.length} animations (${rig}) → ${path.relative(root, out)}`
);
