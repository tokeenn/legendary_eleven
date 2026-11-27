--!strict
-- Règles du prénom du coach, partagées client / serveur.
-- Le client s'en sert pour l'aperçu ; le serveur revalide puis passe le texte au filtre Roblox.

local CoachName = {}

CoachName.MIN_LENGTH = 2
CoachName.MAX_LENGTH = 16

export type Reason = "too_short" | "too_long" | "invalid_chars"

local SPACE, HYPHEN, APOSTROPHE = 32, 45, 39

-- Lettres latines, accents compris (Latin-1 et Latin étendu A/B), sans × ni ÷.
local function isLetter(code: number): boolean
	return (code >= 65 and code <= 90)
		or (code >= 97 and code <= 122)
		or (code >= 0xC0 and code <= 0x24F and code ~= 0xD7 and code ~= 0xF7)
end

local function isSeparator(code: number): boolean
	return code == SPACE or code == HYPHEN or code == APOSTROPHE
end

-- Renvoie le prénom nettoyé (espaces superflus retirés), ou nil et la raison du refus.
function CoachName.normalize(raw: string): (string?, Reason?)
	local trimmed = raw:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	local length = utf8.len(trimmed)
	if length == nil then
		return nil, "invalid_chars"
	end
	if length < CoachName.MIN_LENGTH then
		return nil, "too_short"
	end
	if length > CoachName.MAX_LENGTH then
		return nil, "too_long"
	end

	local previousWasSeparator = true -- interdit un séparateur en première position
	for _, code in utf8.codes(trimmed) do
		if isLetter(code) then
			previousWasSeparator = false
		elseif isSeparator(code) and not previousWasSeparator then
			previousWasSeparator = true
		else
			return nil, "invalid_chars"
		end
	end
	if previousWasSeparator then
		return nil, "invalid_chars" -- se termine par un séparateur
	end
	return trimmed, nil
end

CoachName.REASON_TEXT = {
	too_short = ("Au moins %d lettres."):format(CoachName.MIN_LENGTH),
	too_long = ("%d caractères maximum."):format(CoachName.MAX_LENGTH),
	invalid_chars = "Lettres, espaces, tirets et apostrophes uniquement.",
} :: { [Reason]: string }

return CoachName
