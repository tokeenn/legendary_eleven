--!strict
-- Suggestions de noms de club (ONBOARD-001), originales. Le bouton « Suggérer » en tire une au hasard côté serveur.

local ClubNames = {}

ClubNames.LIST = {
	"Les Faucons de l'Aube",
	"Étoile des Tilleuls",
	"FC Braise",
	"AC Sakura",
	"Les Loups du Nord",
	"Olympique Brume",
	"Éclair United",
	"Les Aigles Pourpres",
	"FC Vague d'Argent",
	"Les Lions de Cuivre",
	"Étoile Filante FC",
	"Les Corbeaux Bleus",
	"AC Montagne",
	"Les Tigres de Jade",
	"FC Soleil Levant",
	"Les Requins d'Azur",
	"United Cendres",
	"Les Panthères Roses",
	"Étoile Polaire FC",
	"Les Sangliers de Fer",
	"AC Flamme Vive",
	"Les Cygnes Noirs",
	"FC Tonnerre",
	"Les Renards d'Or",
	"Équipe des Cerisiers",
	"Les Dragons de Verre",
	"AC Horizon",
	"Les Baleines Bleues",
	"FC Aurore",
	"Les Hiboux de Nuit",
	"Étoile du Matin",
	"Les Colibris FC",
	"AC Cyclone",
	"Les Taureaux de Bronze",
	"FC Marée Haute",
	"Les Grues Cendrées",
	"Étoile de Cristal",
	"Les Scorpions Verts",
	"AC Météore",
	"Les Chevaux de Vent",
	"FC Éclipse",
	"Les Orques du Sud",
	"Étoile Carmin",
	"Les Serpents d'Émeraude",
	"AC Tempête",
	"Les Phénix de Papier",
	"FC Comète",
	"Les Araignées d'Argent",
	"Étoile des Sables",
	"Les Ours Polaires FC",
	"AC Volcan",
	"Les Dauphins d'Ivoire",
	"FC Zéphyr",
	"Les Pumas de Cuir",
	"Étoile Nocturne",
	"Les Pies Voleuses",
	"AC Sirocco",
	"Les Cerfs de Brume",
	"FC Orage",
	"Les Lucioles FC",
	"Étoile Dorée FC",
	"Les Huskies d'Anis",
	"AC Solstice",
	"Les Paons Royaux",
	"FC Nuage",
	"Les Loutres de Rivière",
	"Étoile de Bronze",
	"Les Chats de Gouttière",
	"AC Alizé",
	"Les Bisons de Prairie",
	"FC Sablier",
	"Les Cigognes FC",
	"Étoile Marine",
	"Les Grizzlis de Pierre",
	"AC Équinoxe",
	"Les Mantes de Cristal",
	"FC Crépuscule",
	"Les Béliers de Neige",
} :: { string }

ClubNames.getRandom = function(current: string?): string
	local pick = ClubNames.LIST[math.random(1, #ClubNames.LIST)]
	for _ = 1, 4 do
		if pick ~= current then
			break
		end
		pick = ClubNames.LIST[math.random(1, #ClubNames.LIST)]
	end
	return pick
end

return ClubNames
