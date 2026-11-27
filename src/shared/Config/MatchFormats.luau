--!strict
-- Formats de match et taille des compositions.
-- Une composition = `starters` titulaires puis `bench` remplaçants. La place 1 est le gardien.

export type FormatId = "quick" | "full"

export type Format = {
	id: FormatId,
	displayName: string,
	starters: number,
	bench: number,
}

local MatchFormats = {}

MatchFormats.ORDER = { "quick", "full" } :: { FormatId }

MatchFormats.BY_ID = {
	quick = { id = "quick", displayName = "Match rapide", starters = 4, bench = 0 },
	full = { id = "full", displayName = "Match à 11", starters = 11, bench = 5 },
} :: { [FormatId]: Format }

MatchFormats.KEEPER_SLOT = 1

function MatchFormats.get(id: unknown): Format?
	if id == "quick" or id == "full" then
		return MatchFormats.BY_ID[id :: FormatId]
	end
	return nil
end

function MatchFormats.size(format: Format): number
	return format.starters + format.bench
end

return MatchFormats
