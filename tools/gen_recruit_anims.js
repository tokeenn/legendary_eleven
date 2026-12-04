// Génère src/shared/Config/RecruitAnims.luau depuis l'index d'animations hologramme/recrutement
// de Claude Desktop (R15-001) et copie les KeyframeSequence .rbxmx dans src/shared/RecruitAnims
// (synchronisées par Rojo, repli de test en Studio avant publication).
// Usage : node tools/gen_recruit_anims.js assets/blender/r15/export_recrue_holo/r15_recrue_holo.json [ids.json]
// `ids.json` : { "Celebrate_Common": "94648128181314", ... } ; sans lui, les animationId déjà écrits
// dans RecruitAnims.luau sont conservés.
const fs = require("fs");
const path = require("path");

const indexPath = process.argv[2];
const idsPath = process.argv[3];
if (!indexPath) {
	console.error("usage : node tools/gen_recruit_anims.js <index.json> [ids.json]");
	process.exit(1);
}
const root = path.resolve(__dirname, "..");
const out = path.join(root, "src/shared/Config/RecruitAnims.luau");
const animsDir = path.join(root, "src/shared/RecruitAnims");
const exportDir = path.dirname(path.resolve(indexPath));
const index = JSON.parse(fs.readFileSync(indexPath, "utf8"));

// IDs déjà publiés : fichier fourni, puis complétés par ceux du module existant.
const published = {};
if (fs.existsSync(out)) {
	const old = fs.readFileSync(out, "utf8");
	for (const m of old.matchAll(/\t(\w+) = \{\s*sequence = "[^"]*",\s*animationId = "([^"]*)"/g)) {
		if (m[2]) published[m[1]] = m[2];
	}
}
if (idsPath && fs.existsSync(idsPath)) {
	Object.assign(published, JSON.parse(fs.readFileSync(idsPath, "utf8")));
}

const num = (v) => Number(v).toString();
const rig = index._rig || "R15";
const entries = [];
fs.mkdirSync(animsDir, { recursive: true });
for (const f of fs.readdirSync(animsDir)) if (f.endsWith(".rbxmx")) fs.unlinkSync(path.join(animsDir, f));
for (const [id, a] of Object.entries(index)) {
	if (id.startsWith("_")) continue;
	fs.copyFileSync(path.join(exportDir, a.file), path.join(animsDir, a.file));
	const markers = Object.entries(a.markers || {})
		.map(([k, v]) => `${k} = ${num(v)}`)
		.join(", ");
	const publishedId = (published[id] || "").replace(/^rbxassetid:\/\//, "");
	const animationId = publishedId !== "" ? "rbxassetid://" + publishedId : "";
	entries.push(
		`\t${id} = {\n\t\tsequence = "${a.file.replace(".rbxmx", "")}",\n\t\tanimationId = "${animationId}",\n` +
			`\t\tduration = ${num(a.duration)},\n\t\tloop = ${a.loop},\n\t\tpriority = Enum.AnimationPriority.${a.priority},\n` +
			`\t\tmarkers = { ${markers} },\n\t},`
	);
}

const luau = `--!strict
-- GÉNÉRÉ par tools/gen_recruit_anims.js depuis ${path.relative(root, path.resolve(indexPath)).replace(/\\/g, "/")} — ne pas modifier à la main
-- (sauf animationId, conservé à la régénération). Animations R15 des hologrammes du hub et du recrutement (R15-001).
-- \`sequence\` = KeyframeSequence synchronisée par Rojo dans Shared/RecruitAnims (repli de test en Studio) ;
-- \`animationId\` = Animation publiée via Open Cloud (production).

export type Anim = {
	sequence: string,
	animationId: string,
	duration: number,
	loop: boolean,
	priority: Enum.AnimationPriority,
	markers: { [string]: number },
}

local RecruitAnims = {}

RecruitAnims.RIG = "${rig}"

RecruitAnims.BY_ID = {
${entries.join("\n")}
} :: { [string]: Anim }

return RecruitAnims
`;
fs.writeFileSync(out, luau);
console.log(`${entries.length} animations (${rig}) → ${path.relative(root, out)}`);
