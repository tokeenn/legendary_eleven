// Génère src/shared/Config/MatchAnims.luau depuis l'index d'animations de Claude Desktop (MATCH-001)
// et copie les KeyframeSequence .rbxmx dans src/shared/MatchAnims (synchronisées par Rojo, test avant publication).
// Usage : node tools/gen_match_anims.js assets/blender/r15/export/r15_anims.json
// Les animationId déjà renseignés dans MatchAnims.luau sont conservés (publication manuelle après validation).
const fs = require("fs");
const path = require("path");

const indexPath = process.argv[2];
if (!indexPath) {
	console.error("usage : node tools/gen_match_anims.js <index.json>");
	process.exit(1);
}
const root = path.resolve(__dirname, "..");
const out = path.join(root, "src/shared/Config/MatchAnims.luau");
const animsDir = path.join(root, "src/shared/MatchAnims");
const exportDir = path.dirname(path.resolve(indexPath));
const index = JSON.parse(fs.readFileSync(indexPath, "utf8"));

// animationId déjà publiés (à garder).
const published = {};
if (fs.existsSync(out)) {
	const old = fs.readFileSync(out, "utf8");
	for (const m of old.matchAll(/\t(\w+) = \{\s*sequence = "[^"]*",\s*animationId = "([^"]*)"/g)) {
		if (m[2]) published[m[1]] = m[2];
	}
}

const num = (v) => Number(v).toString();
const rig = index._rig || "R6";
const ball = (index._ball && index._ball.diameterStuds) || 1.111;
const entries = [];
fs.mkdirSync(animsDir, { recursive: true });
for (const f of fs.readdirSync(animsDir)) if (f.endsWith(".rbxmx")) fs.unlinkSync(path.join(animsDir, f));
for (const [id, a] of Object.entries(index)) {
	if (id.startsWith("_")) continue;
	fs.copyFileSync(path.join(exportDir, a.file), path.join(animsDir, a.file));
	const markers = Object.entries(a.markers || {})
		.map(([k, v]) => `${k} = ${num(v)}`)
		.join(", ");
	const hit = a.hitPointHRP ? `Vector3.new(${a.hitPointHRP.map(num).join(", ")})` : "nil";
	entries.push(
		`\t${id} = {\n\t\tsequence = "${a.file.replace(".rbxmx", "")}",\n\t\tanimationId = "${published[id] || ""}",\n` +
			`\t\tduration = ${num(a.duration)},\n\t\tloop = ${a.loop},\n\t\tpriority = Enum.AnimationPriority.${a.priority},\n` +
			`\t\tmarkers = { ${markers} },\n\t\thitPoint = ${hit},\n\t},`
	);
}

const luau = `--!strict
-- GÉNÉRÉ par tools/gen_match_anims.js depuis ${path.relative(root, path.resolve(indexPath)).replace(/\\/g, "/")} — ne pas modifier à la main
-- (sauf animationId, conservé à la régénération). Animations de match (MATCH-001, Claude Desktop).
-- \`sequence\` = KeyframeSequence synchronisée par Rojo dans Shared/MatchAnims (test en Studio, avant publication) ;
-- \`animationId\` = Animation publiée (production ; vide tant que le créateur n'a pas validé les animations).
-- \`markers\` = temps (s) des KeyframeMarkers « Hit » / « Land ».
-- \`hitPoint\` = point de contact au marqueur Hit, repère du HumanoidRootPart : ballon à ce point + son rayon vers −Z.

export type Anim = {
	sequence: string,
	animationId: string,
	duration: number,
	loop: boolean,
	priority: Enum.AnimationPriority,
	markers: { [string]: number },
	hitPoint: Vector3?,
}

local MatchAnims = {}

-- Gabarit des personnages animés (choix du créateur : R15 blocky officiel partout sauf les écrans de chargement).
MatchAnims.RIG = "${rig}"

MatchAnims.BALL_DIAMETER = ${num(ball)} -- studs (Match_Ball.fbx)

MatchAnims.BY_ID = {
${entries.join("\n")}
} :: { [string]: Anim }

return MatchAnims
`;
fs.writeFileSync(out, luau);
console.log(`${entries.length} animations (${rig}) → ${path.relative(root, out)}`);
