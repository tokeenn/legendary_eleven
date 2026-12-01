--!strict
-- Achats Robux (produits de Config/Monetization) : demande d'achat validée par le serveur, puis ProcessReceipt.
-- • Tirages payants : refusés si PolicyService indique ArePaidRandomItemsRestricted pour ce joueur.
-- • Un reçu n'est accordé qu'une fois (data.receipts), et seulement quand le profil est chargé.
-- • Produit à l'id 0 = pas encore créé sur le Creator Hub : l'achat est indisponible.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Monetization = require(Config:WaitForChild("Monetization"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local RecruitService = require(script.Parent.RecruitService)
local CoachService = require(script.Parent.CoachService)

local MonetizationService = {}

local productById: { [number]: Monetization.Product } = {}
for _, product in Monetization.PRODUCTS do
	if product.id ~= 0 then
		productById[product.id] = product
	end
end

local PROMPT_COOLDOWN = 2 -- s : évite d'épuiser PolicyService en martelant le bouton Robux
local lastPrompt: { [Player]: number } = {}

-- Tirages payants interdits pour ce joueur (pays, âge…) ? En cas d'erreur : prudence, interdit.
function MonetizationService.paidRandomRestricted(player: Player): boolean
	local ok, info = pcall(function()
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	if not ok or type(info) ~= "table" then
		return true
	end
	return info.ArePaidRandomItemsRestricted == true
end

-- Accorde un produit acheté (ProcessReceipt) : recrue, Prestige, objets, pack de démarrage.
-- Renvoie false si le produit n'est pas servi par le serveur (le reçu restera non traité).
function MonetizationService.grantProduct(player: Player, key: string): boolean
	local data = PlayerData.get(player)
	if not data then
		return false
	end
	if RecruitService.grantPurchase(player, key) then
		return true
	end
	local prestige = Monetization.PRESTIGE_PACKS[key]
	if prestige then
		data.prestige += prestige
		CoachService.push(player)
		return true
	end
	local items = Monetization.ITEM_PACKS[key]
	if items then
		for itemId, count in items do
			data.inventory[itemId] = (data.inventory[itemId] or 0) + count
		end
		CoachService.push(player)
		return true
	end
	if key == "starter_pack" then
		return RecruitService.grantStarterPack(player)
	end
	return false
end

function MonetizationService.start()
	-- Boutique : demande d'achat d'un gamepass ou d'un produit (le serveur vérifie id, disponibilité et règles).
	Remotes.PromptPurchase.OnServerInvoke = function(player: Player, kind: unknown, key: unknown)
		if type(kind) ~= "string" or type(key) ~= "string" then
			return { ok = false, error = "invalid" }
		end
		local now = os.clock()
		if now - (lastPrompt[player] or 0) < PROMPT_COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastPrompt[player] = now
		if kind == "pass" then
			local pass = Monetization.PASS_BY_KEY[key :: string]
			if not pass or pass.id == 0 or not Monetization.IMPLEMENTED_GAMEPASSES[key :: string] then
				return { ok = false, error = "product_unavailable" }
			end
			MarketplaceService:PromptGamePassPurchase(player, pass.id)
			return { ok = true }
		end
		if kind == "product" then
			local product = Monetization.PRODUCT_BY_KEY[key :: string]
			if not product or product.id == 0 or not Monetization.IMPLEMENTED_PRODUCTS[key :: string] then
				return { ok = false, error = "product_unavailable" }
			end
			if product.paidRandom and MonetizationService.paidRandomRestricted(player) then
				return { ok = false, error = "paid_random_restricted" }
			end
			MarketplaceService:PromptProductPurchase(player, product.id)
			return { ok = true }
		end
		return { ok = false, error = "invalid" }
	end

	-- Pack de démarrage proposé une fois : le serveur retient qu'il a été montré.
	Remotes.MarkStarterSeen.OnServerEvent:Connect(function(player: Player)
		local data = PlayerData.get(player)
		if data and not data.starterSeen then
			data.starterSeen = true
			CoachService.push(player)
		end
	end)

	-- Demande d'achat Robux d'un pack de recrutement.
	Remotes.RecruitRobux.OnServerInvoke = function(player: Player, packId: unknown, count: unknown)
		local now = os.clock()
		if now - (lastPrompt[player] or 0) < PROMPT_COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastPrompt[player] = now
		local pack = RecruitPacks.get(packId)
		if not pack or (count ~= 1 and count ~= RecruitPacks.MULTI_COUNT) then
			return { ok = false, error = "invalid" }
		end
		if not RecruitPacks.isOpen(pack, os.time()) then
			return { ok = false, error = "pack_closed" }
		end
		local key = if count == 1 then pack.robux.single else pack.robux.multi
		local product = if key then Monetization.PRODUCT_BY_KEY[key] else nil
		if not product or product.id == 0 then
			return { ok = false, error = "product_unavailable" }
		end
		if product.paidRandom and MonetizationService.paidRandomRestricted(player) then
			return { ok = false, error = "paid_random_restricted" }
		end
		MarketplaceService:PromptProductPurchase(player, product.id)
		return { ok = true }
	end

	MarketplaceService.ProcessReceipt = function(receipt)
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		local data = if player then PlayerData.get(player) else nil
		if not player or not data then
			return Enum.ProductPurchaseDecision.NotProcessedYet -- réessayé à la prochaine connexion
		end
		local purchaseId = tostring(receipt.PurchaseId)
		if data.receipts[purchaseId] then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		local product = productById[receipt.ProductId]
		if not product then
			warn("[Monétisation] produit inconnu : " .. tostring(receipt.ProductId))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		-- Défense en profondeur : même un achat direct (hors bouton du jeu) ne doit pas servir un tirage aléatoire
		-- à un joueur soumis à ArePaidRandomItemsRestricted.
		if product.paidRandom and MonetizationService.paidRandomRestricted(player) then
			warn("[Monétisation] achat aléatoire refusé (restriction) : " .. product.key)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local granted = MonetizationService.grantProduct(player, product.key)
		if not granted then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		data.receipts[purchaseId] = true
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	Players.PlayerRemoving:Connect(function(player)
		lastPrompt[player] = nil
	end)
end

return MonetizationService
