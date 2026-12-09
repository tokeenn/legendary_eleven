--!strict
-- Conversation avec un PNJ (touche E) : TalkToNpc (le serveur revalide lieu et distance, fait avancer les quêtes « parler »
-- et renvoie le dialogue résolu), affichage par UI/NpcDialogue, puis action du choix (voir Config/NpcDialogues) :
--   open:quest_board · claim_all · open:tutorial_topics · open:routes · open:routes:current · close.

local NpcDialogue = require(script.Parent:WaitForChild("UI"):WaitForChild("NpcDialogue"))

local NpcTalk = {}

export type Deps = {
	dialogue: NpcDialogue.Handle,
	talk: (npcId: string) -> any,
	claimAll: () -> any,
	openQuests: () -> (),
	openRoutes: (npcId: string, routeId: string?, branch: number?) -> (),
	headOf: (npcId: string) -> BasePart?,
	notify: (message: string, isError: boolean?) -> (),
}

local TOPICS_PER_PAGE = 6 -- les choix montent depuis le bas de l'écran : au-delà, la liste serait coupée

local TALK_ERRORS: { [string]: string } = {
	too_far = "Rapproche-toi pour lui parler.",
	cooldown = "",
	invalid = "Personne à qui parler ici.",
}

local function rewardText(reward: any): string
	local parts = {}
	if type(reward) == "table" then
		if (reward.prestige or 0) > 0 then
			table.insert(parts, `+{reward.prestige} Prestige`)
		end
		if (reward.notoriety or 0) > 0 then
			table.insert(parts, `+{reward.notoriety} Notoriété`)
		end
		if (reward.xp or 0) > 0 then
			table.insert(parts, `+{reward.xp} XP équipe`)
		end
	end
	return if #parts > 0 then table.concat(parts, " · ") else "Rien à réclamer."
end

function NpcTalk.mount(deps: Deps): (npcId: string) -> ()
	local dialogue = deps.dialogue
	local busy = false

	local function show(npcId: string, dialog: any, replacement: NpcDialogue.Dialog?)
		local shown: NpcDialogue.Dialog = replacement
			or { name = dialog.name, role = dialog.role, lines = dialog.lines, choices = dialog.choices }
		dialogue.open(shown, deps.headOf(npcId), function(choice)
			local action = choice.action
			if action == "open:quest_board" then
				dialogue.close()
				deps.openQuests()
			elseif action == "claim_all" then
				dialogue.close()
				local ok, result = pcall(deps.claimAll)
				if ok and type(result) == "table" and result.ok then
					deps.notify(rewardText(result.reward))
				else
					deps.notify("Aucune récompense à réclamer.", true)
				end
			elseif action == "open:tutorial_topics" or string.sub(action, 1, 7) == "topics:" then
				local topics = if type(dialog.topics) == "table" then dialog.topics else {}
				local page = if action == "open:tutorial_topics"
					then 1
					else (tonumber(string.sub(action, 8)) or 1)
				local first = (page - 1) * TOPICS_PER_PAGE + 1
				local choices: { NpcDialogue.Choice } = {}
				for index = first, math.min(#topics, first + TOPICS_PER_PAGE - 1) do
					table.insert(choices, { label = topics[index].title, action = `topic:{index}` })
				end
				if first + TOPICS_PER_PAGE <= #topics then
					table.insert(choices, { label = "Suite", action = `topics:{page + 1}` })
				end
				table.insert(choices, { label = "Retour", action = "back" })
				show(npcId, dialog, {
					name = dialog.name,
					role = dialog.role,
					lines = { "De quoi veux-tu parler ?" },
					choices = choices,
				})
			elseif action == "back" then
				show(npcId, dialog, nil)
			elseif string.sub(action, 1, 6) == "topic:" then
				local topic = dialog.topics and dialog.topics[tonumber(string.sub(action, 7)) or 0]
				if topic then
					show(npcId, dialog, {
						name = dialog.name,
						role = dialog.role,
						lines = topic.lines,
						choices = {
							{ label = "Autres sujets", action = "open:tutorial_topics" },
							{ label = "À plus tard", action = "close" },
						},
					})
				end
			elseif action == "open:routes" then
				dialogue.close()
				deps.openRoutes(npcId, dialog.routeId, nil)
			elseif action == "open:routes:current" then
				dialogue.close()
				deps.openRoutes(npcId, dialog.currentRoute, dialog.currentBranch)
			else
				dialogue.close()
			end
		end)
	end

	return function(npcId: string)
		if busy or dialogue.isOpen() then
			return
		end
		busy = true
		local ok, result = pcall(deps.talk, npcId)
		busy = false
		if not ok or type(result) ~= "table" then
			deps.notify("Erreur réseau, réessaie.", true)
			return
		end
		if not result.ok or type(result.dialog) ~= "table" then
			local message = TALK_ERRORS[tostring(result.error)]
			if message and message ~= "" then
				deps.notify(message, true)
			end
			return
		end
		show(npcId, result.dialog, nil)
	end
end

return NpcTalk
