--!strict
-- Placement du bureau du coach DANS le collège des Tilleuls (aile ouest, 2e étage ; baie sur l'allée des sakuras,
-- la cour et le terrain). Spec : assets/blender/PROMPT_Studio_Bureau_v2.md § 5.
-- Même recalage que la carte importée : repère de l'export FBX (Y haut, mètres ; Blender (x, y, z) → (x, z, −y)),
-- recalé sur Workspace.Tilleuls par les repères IntroStart / IntroEnd (échelle, cap, décalage).

local OfficePlacement = {}

OfficePlacement.MAP_NAME = "Tilleuls"

-- Origine du bureau (centre du sol) : Blender (−30 ; 217,8 ; 5) m → export (−30 ; 5 ; −217,8). Baie (+Z du bureau)
-- vers −Y Blender = +Z de l'export : pas de rotation propre, seulement le cap de la carte.
OfficePlacement.EXPORT_ORIGIN = Vector3.new(-30, 5, -217.8)

-- Repères de recalage (repère de l'export, mètres) : mêmes valeurs que client/Intro/IntroPath.MARKERS.
OfficePlacement.MARKERS = {
	IntroStart = Vector3.new(0, 1.6, 7),
	IntroEnd = Vector3.new(-6, 1.6, -180),
}

-- Pièces du collège à rendre invisibles (côté client) quand le joueur est au bureau : vues de l'intérieur, elles
-- boucheraient la baie.
OfficePlacement.HIDE_INSIDE = { "School_Wing_West", "School_Bridge" }

local function marker(map: Instance, name: string): BasePart?
	local found = map:FindFirstChild(name, true)
	return if found and found:IsA("BasePart") then found else nil
end

-- Origine monde du bureau, ou nil si la carte / les repères manquent (repli : bureau hors carte).
function OfficePlacement.origin(map: Instance?): CFrame?
	if not map then
		return nil
	end
	local a, b = marker(map, "IntroStart"), marker(map, "IntroEnd")
	if not a or not b then
		return nil
	end
	local q1, q2 = OfficePlacement.MARKERS.IntroStart, OfficePlacement.MARKERS.IntroEnd
	local dq, dr = q2 - q1, b.Position - a.Position
	if dq.Magnitude < 1e-3 or dr.Magnitude < 1e-3 then
		return nil
	end
	local scale = dr.Magnitude / dq.Magnitude
	local yaw = CFrame.Angles(0, math.atan2(dr.X, dr.Z) - math.atan2(dq.X, dq.Z), 0)
	local offset = a.Position - yaw:VectorToWorldSpace(q1 * scale)
	local position = offset + yaw:VectorToWorldSpace(OfficePlacement.EXPORT_ORIGIN * scale)
	return CFrame.new(position) * yaw
end

return OfficePlacement
