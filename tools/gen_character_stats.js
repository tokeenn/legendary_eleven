// Génère src/shared/Config/CharacterStats.luau depuis assets/data/ie_stats.json (DATA-002).
// Format accepté : tableau d'entrées, ou { "_example": true, "players": [ ... ] }.
// Entrée : { id, nameJp, nameEn, game, level: 99, fp, tp, kick, body, control, guard, speed, stamina, guts, url }
// Une valeur introuvable = null : jamais d'estimation. `cap` n'est généré que si les 7 stats sont présentes.
// Usage : node tools/gen_character_stats.js [ie_stats.json]
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");
const input = process.argv[2] || path.join(root, "assets/data/ie_stats.json");
const out = path.join(root, "src/shared/Config/CharacterStats.luau");
if (!fs.existsSync(input)) {
	console.error(`Fichier introuvable : ${input}`);
	console.error("Utilise tools/gen_character_stats.js assets/data/ie_stats.example.json pour tester le format.");
	process.exit(1);
}
const raw = JSON.parse(fs.readFileSync(input, "utf8"));
const list = Array.isArray(raw) ? raw : Array.isArray(raw.players) ? raw.players : [];
const example = raw && raw._example === true ? true : /example/i.test(path.basename(input));
const STATS = ["kick", "body", "control", "guard", "speed", "stamina", "guts"];
const num = (v) => (typeof v === "number" && Number.isFinite(v) ? Number(v) : null);
const q = (v) => JSON.stringify(String(v));

const entries = [];
for (const p of list) {
	if (!p || typeof p.id !== "string" || p.id === "") continue;
	const values = STATS.map((s) => num(p[s]));
	const hasCap = values.every((v) => v !== null);
	const cap = hasCap
		? `{ ${STATS.map((s, i) => `${s} = ${values[i]}`).join(", ")} }`
		: "nil";
	const fp = num(p.fp);
	const tp = num(p.tp);
	const fields = [`cap = ${cap}`];
	if (fp !== null) fields.push(`maxFp = ${fp}`);
	if (tp !== null) fields.push(`maxTp = ${tp}`);
	fields.push(`game = ${q(p.game || "unknown")}`);
	fields.push(`example = ${p.example === true || example}`);
	entries.push(`\t${/^[A-Za-z_][A-Za-z0-9_]*$/.test(p.id) ? p.id : `["${p.id}"]`} = { ${fields.join(", ")} },`);
}

const luau = `--!strict
-- GÉNÉRÉ par tools/gen_character_stats.js depuis ${path.relative(root, input).replace(/\\/g, "/")} — ne pas modifier à la main.
-- Plafonds de stats, PE (FP) et PT (TP) au niveau 99, par personnage (DATA-002).
-- EXAMPLE = true : données d'exemple, jamais présentées comme les vraies valeurs des jeux.
-- Les entrées d'exemple ne sont utilisées qu'en Studio avec Workspace.DevExampleStats = true, pour tester
-- le format ; en jeu et par défaut en Studio, elles sont ignorées.

local RunService = game:GetService("RunService")
local PlayerStats = require(script.Parent.PlayerStats)

export type Entry = {
	cap: PlayerStats.StatBlock?,
	maxFp: number?,
	maxTp: number?,
	game: string,
	example: boolean,
}

local CharacterStats = {}

CharacterStats.SOURCE = ${q(path.relative(root, input).replace(/\\/g, "/"))}
CharacterStats.EXAMPLE = ${example ? "true" : "false"}

CharacterStats.BY_ID = {
${entries.join("\n")}
} :: { [string]: Entry }

function CharacterStats.get(id: unknown): Entry?
	if type(id) ~= "string" then
		return nil
	end
	if
		CharacterStats.EXAMPLE
		and not (RunService:IsStudio() and workspace:GetAttribute("DevExampleStats") == true)
	then
		return nil
	end
	return CharacterStats.BY_ID[id]
end

return CharacterStats
`;
fs.writeFileSync(out, luau);
console.log(`${entries.length} personnages${example ? " (EXEMPLE)" : ""} → ${path.relative(root, out)}`);
