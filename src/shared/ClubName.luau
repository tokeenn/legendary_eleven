--!strict
-- Règles du nom de club (ONBOARD-001), partagées client / serveur.
-- 3 à 20 caractères : lettres (accents compris), chiffres, espaces et tirets. Le serveur filtre ensuite via Roblox.

local ClubName = {}

ClubName.MIN_LENGTH = 3
ClubName.MAX_LENGTH = 20

export type Reason = "too_short" | "too_long" | "invalid_chars"

local SPACE, HYPHEN = 32, 45

local function isLetter(code: number): boolean
	return (code >= 65 and code <= 90)
		or (code >= 97 and code <= 122)
		or (code >= 0xC0 and code <= 0x24F and code ~= 0xD7 and code ~= 0xF7)
end

local function isDigit(code: number): boolean
	return code >= 48 and code <= 57
end

local function isSeparator(code: number): boolean
	return code == SPACE or code == HYPHEN
end

-- Renvoie le nom nettoyé (espaces superflus retirés), ou nil et la raison du refus.
function ClubName.normalize(raw: string): (string?, Reason?)
	local trimmed = raw:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	local length = utf8.len(trimmed)
	if length == nil then
		return nil, "invalid_chars"
	end
	if length < ClubName.MIN_LENGTH then
		return nil, "too_short"
	end
	if length > ClubName.MAX_LENGTH then
		return nil, "too_long"
	end

	local previousWasSeparator = true -- interdit un séparateur en première position
	for _, code in utf8.codes(trimmed) do
		if isLetter(code) or isDigit(code) then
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

ClubName.REASON_TEXT = {
	too_short = ("Au moins %d caractères."):format(ClubName.MIN_LENGTH),
	too_long = ("%d caractères maximum."):format(ClubName.MAX_LENGTH),
	invalid_chars = "Lettres, chiffres, espaces et tirets uniquement.",
} :: { [Reason]: string }

-- Majuscules UTF-8 (string.upper ne touche qu'à l'ASCII : « Marées » → « MARéES »).
local UPPER_ACCENTS: { [string]: string } = {
	["à"] = "À",
	["â"] = "Â",
	["ä"] = "Ä",
	["ç"] = "Ç",
	["é"] = "É",
	["è"] = "È",
	["ê"] = "Ê",
	["ë"] = "Ë",
	["î"] = "Î",
	["ï"] = "Ï",
	["ô"] = "Ô",
	["ö"] = "Ö",
	["ù"] = "Ù",
	["û"] = "Û",
	["ü"] = "Ü",
	["ÿ"] = "Ÿ",
	["œ"] = "Œ",
}

function ClubName.upper(text: string): string
	local out = string.upper(text)
	for lower, upper in UPPER_ACCENTS do
		out = out:gsub(lower, upper)
	end
	return out
end

return ClubName
