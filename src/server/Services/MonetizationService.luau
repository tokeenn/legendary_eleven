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

function MonetizationService.start()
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
		local granted = RecruitService.grantPurchase(player, product.key)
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
