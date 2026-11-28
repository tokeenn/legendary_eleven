--!strict
-- GÉNÉRÉ par tools/gen_stadium_data.js à partir de Stade_National.blend — ne pas modifier à la main.
-- Positions Blender en mètres (x, y, z haut) ; conversion monde : StadiumMap.toWorld.

local StadiumData = {}

StadiumData.MARKERS = {
	PlayerSpawn = Vector3.new(60, -147.46, 0.15),
	TunnelExit = Vector3.new(0, -50.26, 0.15),
	CenterSpot = Vector3.new(0, 0, 0.15),
	BenchHome = Vector3.new(-14, -39.5, 0.15),
	BenchAway = Vector3.new(14, -39.5, 0.15),
} :: { [string]: Vector3 }

-- Projecteurs du toit : position et direction (Blender).
StadiumData.FLOODS = {
	{ position = Vector3.new(-42.195, 61.86, 35.38), direction = Vector3.new(0.477, -0.699, -0.533) },
	{ position = Vector3.new(-14.065, 61.86, 35.38), direction = Vector3.new(0.178, -0.782, -0.597) },
	{ position = Vector3.new(14.065, 61.86, 35.38), direction = Vector3.new(-0.178, -0.782, -0.597) },
	{ position = Vector3.new(42.195, 61.86, 35.38), direction = Vector3.new(-0.477, -0.699, -0.533) },
	{ position = Vector3.new(78.555, 50.046, 35.38), direction = Vector3.new(-0.752, -0.479, -0.452) },
	{ position = Vector3.new(101.027, 19.116, 35.38), direction = Vector3.new(-0.893, -0.169, -0.417) },
	{ position = Vector3.new(101.027, -19.116, 35.38), direction = Vector3.new(-0.893, 0.169, -0.417) },
	{ position = Vector3.new(78.555, -50.046, 35.38), direction = Vector3.new(-0.752, 0.479, -0.452) },
	{ position = Vector3.new(42.195, -61.86, 35.38), direction = Vector3.new(-0.477, 0.699, -0.533) },
	{ position = Vector3.new(14.065, -61.86, 35.38), direction = Vector3.new(-0.178, 0.783, -0.597) },
	{ position = Vector3.new(-14.065, -61.86, 35.38), direction = Vector3.new(0.178, 0.783, -0.597) },
	{ position = Vector3.new(-42.195, -61.86, 35.38), direction = Vector3.new(0.477, 0.699, -0.533) },
	{ position = Vector3.new(-78.555, -50.046, 35.38), direction = Vector3.new(0.752, 0.479, -0.452) },
	{ position = Vector3.new(-101.027, -19.116, 35.38), direction = Vector3.new(0.893, 0.169, -0.417) },
	{ position = Vector3.new(-101.027, 19.116, 35.38), direction = Vector3.new(0.893, -0.169, -0.417) },
	{ position = Vector3.new(-78.555, 50.046, 35.38), direction = Vector3.new(0.752, -0.479, -0.452) },
} :: { { position: Vector3, direction: Vector3 } }

-- Jets de flammes le long des lignes droites de la piste.
StadiumData.PYRO = {
	Vector3.new(-36, -49.76, 0.522),
	Vector3.new(-12, -49.76, 0.522),
	Vector3.new(12, -49.76, 0.522),
	Vector3.new(36, -49.76, 0.522),
	Vector3.new(-36, 49.76, 0.522),
	Vector3.new(-12, 49.76, 0.522),
	Vector3.new(12, 49.76, 0.522),
	Vector3.new(36, 49.76, 0.522),
} :: { Vector3 }

-- Faisceaux dans le ciel : base (haut de la façade) et sommet.
StadiumData.SKY_BEAMS = {
	{ base = Vector3.new(-42.195, 96.896, 33.674), top = Vector3.new(-42.195, 28.598, 242.942) },
	{ base = Vector3.new(14.065, 96.896, 33.674), top = Vector3.new(14.065, 28.598, 242.942) },
	{ base = Vector3.new(99.481, 78.283, 33.674), top = Vector3.new(99.481, 9.985, 242.942) },
	{ base = Vector3.new(134.885, -30.68, 33.674), top = Vector3.new(134.885, -98.979, 242.942) },
	{ base = Vector3.new(42.195, -98.024, 33.674), top = Vector3.new(42.195, -166.322, 242.942) },
	{ base = Vector3.new(-14.065, -98.024, 33.674), top = Vector3.new(-14.065, -166.322, 242.942) },
	{ base = Vector3.new(-99.481, -79.41, 33.674), top = Vector3.new(-99.481, -147.709, 242.942) },
	{ base = Vector3.new(-134.885, 29.553, 33.674), top = Vector3.new(-134.885, -38.745, 242.942) },
} :: { { base: Vector3, top: Vector3 } }

return StadiumData
