--!strict
-- Masque le personnage du joueur (pièces et accessoires) pendant une animation de caméra (intros),
-- côté client seulement : LocalTransparencyModifier. `restore` le rend visible.

local Players = game:GetService("Players")

local IntroCharacter = {}

export type Handle = { restore: () -> () }

function IntroCharacter.hide(): Handle
	local player = Players.LocalPlayer
	local hidden: { BasePart } = {}
	local connection: RBXScriptConnection? = nil
	local function hidePart(part: BasePart)
		part.LocalTransparencyModifier = 1
		table.insert(hidden, part)
	end
	local character = player.Character
	if character then
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") then
				hidePart(d)
			end
		end
		-- Accessoires ou pièces qui arrivent pendant l'animation.
		connection = character.DescendantAdded:Connect(function(d)
			if d:IsA("BasePart") then
				hidePart(d)
			end
		end)
	end
	return {
		restore = function()
			if connection then
				connection:Disconnect()
			end
			for _, part in hidden do
				if part.Parent then
					part.LocalTransparencyModifier = 0
				end
			end
			table.clear(hidden)
		end,
	}
end

return IntroCharacter
