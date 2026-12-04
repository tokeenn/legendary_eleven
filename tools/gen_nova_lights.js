// Génère src/shared/Config/NovaLights.luau depuis assets/blender/nova/export/nova.json
// (repères et lumières du Stade Invasion Nova, MATCH-LOOP).
// Usage : node tools/gen_nova_lights.js [nova.json]
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");
const input = process.argv[2] || path.join(root, "assets/blender/nova/export/nova.json");
const out = path.join(root, "src/shared/Config/NovaLights.luau");
const data = JSON.parse(fs.readFileSync(input, "utf8"));

const n = (v) => Number(v).toString();
const entries = (data.lights || []).map((l) => {
	const pos = l.pos.map(n).join(", ");
	const dir = l.dir.map(n).join(", ");
	const color = l.color.map(n).join(", ");
	return `\t{ name = "${l.name}", kind = "${l.type}", pos = Vector3.new(${pos}), dir = Vector3.new(${dir}), color = Color3.new(${color}), range = ${n(l.range)}, brightness = ${n(l.brightness)} },`;
});

const luau = `--!strict
-- GÉNÉRÉ par tools/gen_nova_lights.js depuis ${path.relative(root, input).replace(/\\/g, "/")} — ne pas modifier à la main.
-- Lumières du Stade Invasion Nova (MATCH-LOOP) : positions en studs relatives à l'origine de la carte,
-- construites par NovaService au démarrage.

export type LightDef = {
	name: string,
	kind: string, -- PointLight | SpotLight
	pos: Vector3,
	dir: Vector3,
	color: Color3,
	range: number,
	brightness: number,
}

local NovaLights = {}

NovaLights.LIST = {
${entries.join("\n")}
} :: { LightDef }

return NovaLights
`;
fs.writeFileSync(out, luau);
console.log(`${entries.length} lumières → ${path.relative(root, out)}`);
