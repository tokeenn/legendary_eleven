// Génère src/shared/Config/Quests.luau et src/shared/Config/NpcDialogues.luau depuis la livraison de Data
// (assets/data/palier1_quetes_tutos.json) : quêtes d'histoire / du jour / de la semaine, dialogues des PNJ,
// sujets de « Revoir les explications » et révélations progressives.
// Usage : node tools/gen_quests.js   puis   stylua src
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
const inPath = path.join(root, 'assets/data/palier1_quetes_tutos.json');
const questsOut = path.join(root, 'src/shared/Config/Quests.luau');
const dialoguesOut = path.join(root, 'src/shared/Config/NpcDialogues.luau');

const data = JSON.parse(fs.readFileSync(inPath, 'utf8'));

// ── Sérialisation Luau ──────────────────────────────────────────────────────
const IDENT = /^[A-Za-z_][A-Za-z0-9_]*$/;
function lua(value, depth = 0) {
	const pad = '\t'.repeat(depth + 1);
	const end = '\t'.repeat(depth);
	if (value === null || value === undefined) return 'nil';
	if (typeof value === 'string') return JSON.stringify(value);
	if (typeof value === 'number' || typeof value === 'boolean') return String(value);
	if (Array.isArray(value)) {
		if (value.length === 0) return '{}';
		return '{\n' + value.map((v) => pad + lua(v, depth + 1) + ',\n').join('') + end + '}';
	}
	const keys = Object.keys(value).filter((k) => !k.startsWith('_') && value[k] !== undefined && value[k] !== null);
	if (keys.length === 0) return '{}';
	return (
		'{\n' +
		keys.map((k) => pad + (IDENT.test(k) ? k : `[${JSON.stringify(k)}]`) + ' = ' + lua(value[k], depth + 1) + ',\n').join('') +
		end +
		'}'
	);
}

// ── Quêtes ──────────────────────────────────────────────────────────────────
// Normalisations (choix les plus simples, notés dans le rapport) :
// - « d_play_3 » : type « win » + cible « any_played » devient type « play », cible « any » ;
// - les quêtes du jour / de la semaine n'ont ni chapitre, ni résumé, ni texte : chapitre 0, résumé = titre, texte vide ;
// - déblocages progressifs (MSG-014-CODE, créateur 2026-12-08) : « p1_c0_onze » n'annonce plus « super_tactics » (seule la
//   formation s'ouvre) ; les quêtes du jour / de la semaine « entraîne » (objectif train) demandent la récompense de
//   « p1_c5b_ateliers » (condition « claimed: »), car l'entraînement automatique n'existe qu'à partir d'elle ;
// - « p1_c0_niveau5 » : la Notoriété (225) est versée par le cadeau de passage au niveau 5 (QuestService) :
//   elle est retirée de la récompense de la quête pour ne pas être versée deux fois.
function objective(o) {
	let type = o.type;
	let target = o.target;
	if (type === 'win' && target === 'any_played') {
		type = 'play';
		target = 'any';
	}
	return { type, target, count: o.count, hint: o.hint || '' };
}

function quest(q) {
	const rewards = { ...q.rewards };
	if (q.id === 'p1_c0_niveau5') delete rewards.notoriety;
	if (q.id === 'p1_c0_onze' && rewards.unlocks) rewards.unlocks = rewards.unlocks.filter((u) => u !== 'super_tactics');
	const unlock = [...(q.unlock || [])];
	if (q.kind !== 'story' && q.objectives.some((o) => o.type === 'train')) unlock.push('claimed:p1_c5b_ateliers');
	return {
		id: q.id,
		kind: q.kind,
		chapter: q.chapter === undefined ? 0 : q.chapter,
		title: q.title,
		summary: q.summary || q.title,
		text: q.text || '',
		objectives: q.objectives.map(objective),
		rewards,
		unlock,
	};
}

const all = [...data.quetes_histoire, ...data.quetes_du_jour, ...data.quetes_semaine].map(quest);
const ids = new Set();
for (const q of all) {
	if (ids.has(q.id)) throw new Error('id en double : ' + q.id);
	ids.add(q.id);
}

const questsLua = `--!strict
-- GÉNÉRÉ par tools/gen_quests.js depuis assets/data/palier1_quetes_tutos.json (Data) — ne pas éditer à la main.
-- Quêtes d'histoire (palier 1), du jour et de la semaine.
-- Objectif : type = talk | goto | win | play | train | recruit | level | drill_score (target = atelier de Config/TrainingDrills) ;
--   target = npc:<id> · location:<Location> · story:<équipe> · route:<route|any>[:<nœud|any>[:<note>]] ·
--            field4v4:<Location|any> · team (level) · any ; count = quantité (niveau pour « level »).
-- unlock : conditions ET — tutorial:done · quest:<id> (quête terminée) · claimed:<id> (récompense réclamée) · story:<équipe> · level:<n>.
-- rewards : prestige, notoriety, items, xp (équipe), unlocks (fonctions révélées), cinematic.

export type Objective = { type: string, target: string, count: number, hint: string }
export type Rewards = {
	prestige: number?,
	notoriety: number?,
	xp: number?,
	items: { [string]: number }?,
	unlocks: { string }?,
	cinematic: string?,
}
export type Quest = {
	id: string,
	kind: "story" | "daily" | "weekly",
	chapter: number,
	title: string,
	summary: string,
	text: string,
	objectives: { Objective },
	rewards: Rewards,
	unlock: { string },
}

local Quests = {}

Quests.LIST = ${lua(all)} :: { Quest }

Quests.BY_ID = {} :: { [string]: Quest }
for _, quest in Quests.LIST do
	Quests.BY_ID[quest.id] = quest
end

function Quests.get(id: string): Quest?
	return Quests.BY_ID[id]
end

-- Quêtes d'un genre, dans l'ordre des données.
function Quests.list(kind: string): { Quest }
	local result: { Quest } = {}
	for _, quest in Quests.LIST do
		if quest.kind == kind then
			table.insert(result, quest)
		end
	end
	return result
end

return Quests
`;
fs.writeFileSync(questsOut, questsLua);

// ── Dialogues ───────────────────────────────────────────────────────────────
const VISIBLE = { 'n > 0': 'claimable', 'une branche en cours': 'branch_in_progress' };

function dialogue(d, name, role) {
	const states = d.etats.map((e) => ({ id: e.id, lines: e.lignes, default: e.si === 'défaut' ? true : undefined }));
	// Priorité : le premier état vrai dans l'ordre listé ; l'état « défaut » passe après tous les autres.
	const choices = d.choix.map((c) => ({
		label: c.label,
		action: c.action,
		visible: c.visible ? VISIBLE[c.visible] || c.visible : undefined,
	}));
	return { name, role, states, choices };
}

const dialogues = {
	manager: dialogue(data.dialogues_pnj.manager, data.dialogues_pnj.manager.name, data.dialogues_pnj.manager.role),
	// Nom à définir par le créateur (pas de « Gardien ») : provisoire.
	routes: dialogue(data.dialogues_pnj.routes, 'LES ROUTES', 'Tournois et routes de match'),
};

const captains = data.dialogues_pnj.capitaines_4v4.lignes;

function condOfVisible(text) {
	if (text === 'toujours') return undefined;
	// Les ateliers n'apparaissent plus au niveau 3 mais après la demi-finale (MSG-014-CODE).
	if (/révélation Entraînement/.test(text)) return 'quest:p1_c5_brumenoire';
	const m = text.match(/après (\S+)/);
	if (m) return 'quest:' + m[1];
	throw new Error('visibilité inconnue : ' + text);
}
const topics = [];
for (const s of data.tutoriels.revoir_les_explications.sujets) {
	if (s.id === 'tactiques') {
		// MSG-014-CODE : pas de super tactiques avant la revanche — le sujet est scindé en deux.
		const isSuper = (line) => /^Super tactique/.test(line);
		topics.push({ id: s.id, title: 'Tactiques', requires: condOfVisible(s.visible), lines: s.lignes.filter((l) => !isSuper(l)) });
		topics.push({ id: 'super_tactiques', title: 'Super tactiques', requires: 'quest:p1_c6_revanche', lines: s.lignes.filter(isSuper) });
		continue;
	}
	topics.push({ id: s.id, title: s.titre, requires: condOfVisible(s.visible), lines: s.lignes });
}

function parseWhen(text) {
	let m = text.match(/niveau (\d+)/);
	if (m) return { level: Number(m[1]) };
	m = text.match(/pendant le match de (\S+)/);
	if (m) return { quest: m[1], on: 'match' };
	m = text.match(/quête (\S+) (rendue|démarrée|gagnée)/);
	if (m) return { quest: m[1], on: m[2] === 'démarrée' ? 'started' : 'done' };
	m = text.match(/quête (\S+)$/);
	if (m) return { quest: m[1], on: 'done' };
	throw new Error('révélation inconnue : ' + text);
}
const reveals = data.tutoriels.revelations_progressives.map((r) => {
	const when = parseWhen(r.quand);
	return {
		id: r.target ? r.target.replace(/[^a-z0-9]+/gi, '_') + '_' + (when.quest || 'lvl' + when.level) : 'titles_' + when.quest,
		feature: r.fonction,
		level: when.level,
		quest: when.quest,
		on: when.on,
		bubble: r.bulle,
		target: r.target,
	};
});

const dialoguesLua = `--!strict
-- GÉNÉRÉ par tools/gen_quests.js depuis assets/data/palier1_quetes_tutos.json (Data) — ne pas éditer à la main.
-- Répliques des PNJ interactifs (la manager Lina, le PNJ des routes) selon l'état, choix, répliques des capitaines
-- 4v4, sujets de « Revoir les explications » et révélations progressives des fonctions.
-- Le serveur (QuestService) évalue les états ; resolve() choisit la réplique et les choix.
-- Dans les répliques : %s = prénom du coach, %quest% = titre de la quête suivie, %level% = niveau de l'équipe.

export type State = { id: string, lines: { string }, default: boolean? }
export type Choice = { label: string, action: string, visible: string? }
export type Dialogue = { name: string, role: string, states: { State }, choices: { Choice } }
export type Topic = { id: string, title: string, requires: string?, lines: { string } }
export type Reveal = {
	id: string,
	feature: string,
	level: number?,
	quest: string?,
	on: string?, -- "done" (quête terminée) | "started" (quête démarrée) | "match" (pendant le match de la quête)
	bubble: string,
	target: string?,
}
export type Context = {
	states: { [string]: boolean }, -- ids d'états vrais
	flags: { [string]: boolean }, -- conditions de visibilité des choix (claimable, branch_in_progress)
	coachName: string,
	questTitle: string?,
	claimable: number,
	level: number?,
}
export type Resolved = { name: string, role: string, state: string, lines: { string }, choices: { Choice } }

local NpcDialogues = {}

NpcDialogues.DIALOGUES = ${lua(dialogues)} :: { [string]: Dialogue }

NpcDialogues.CAPTAIN = ${lua({
	challenge: captains.defi,
	win: captains.victoire_joueur,
	loss: captains.defaite_joueur,
})}

NpcDialogues.TOPICS = ${lua(topics)} :: { Topic }

NpcDialogues.REVEALS = ${lua(reveals)} :: { Reveal }

local function fill(text: string, context: Context): string
	local result = string.gsub(text, "%%s", function()
		return context.coachName
	end)
	result = string.gsub(result, "%%quest%%", function()
		return context.questTitle or ""
	end)
	result = string.gsub(result, "%%level%%", function()
		return tostring(context.level or 1)
	end)
	result = string.gsub(result, "%%n%%", function()
		return tostring(context.claimable)
	end)
	return result
end

-- Réplique et choix d'un dialogue selon l'état : le premier état vrai (dans l'ordre des données), sinon l'état
-- « défaut ». Les choix à condition de visibilité (« claimable », « branch_in_progress ») sont filtrés.
function NpcDialogues.resolve(dialogueId: string, context: Context): Resolved?
	local dialogue = NpcDialogues.DIALOGUES[dialogueId]
	if not dialogue then
		return nil
	end
	local chosen: State? = nil
	local fallback: State? = nil
	for _, state in dialogue.states do
		if state.default then
			fallback = fallback or state
		elseif context.states[state.id] then
			chosen = state
			break
		end
	end
	local state = chosen or fallback
	if not state then
		return nil
	end
	local lines: { string } = {}
	for _, line in state.lines do
		table.insert(lines, fill(line, context))
	end
	local choices: { Choice } = {}
	for _, choice in dialogue.choices do
		if choice.visible == nil or context.flags[choice.visible] then
			table.insert(choices, { label = fill(choice.label, context), action = choice.action })
		end
	end
	return { name = dialogue.name, role = dialogue.role, state = state.id, lines = lines, choices = choices }
end

-- Réplique d'un capitaine 4v4 (« challenge » | « win » | « loss »).
function NpcDialogues.captainLine(kind: string, level: number): string
	local text = (NpcDialogues.CAPTAIN :: any)[kind] or NpcDialogues.CAPTAIN.challenge
	local result = string.gsub(text, "%%level%%", tostring(level))
	return result
end

return NpcDialogues
`;
fs.writeFileSync(dialoguesOut, dialoguesLua);
console.log(`Quests.luau : ${all.length} quêtes · NpcDialogues.luau : ${Object.keys(dialogues).length} dialogues, ${topics.length} sujets, ${reveals.length} révélations`);
