-- Blox Fruits: Winter 2026 Robux Gacha (PremiumChromaticWinterGacha26) Fake Gift & Spin Troll
-- Features:
--   1. Send fake Gifts (x50 / x10 Chromatic Winter 2026 Box) to Shop -> Gift Inbox.
--   2. Claiming the fake Gift in Shop -> Gift moves it to History and triggers the real Spinner UI with full Mythicals.
--   3. Quick fake Spin buttons (x1, x3, x10, x50) directly via the real Spinner UI.
-- Hotkey: F7 to toggle UI

local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local CoreGui = game:GetService("CoreGui")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Net = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Net"))
local ItemConfig = require(ReplicatedStorage:WaitForChild("ItemConfig"))
local IdMap = require(ReplicatedStorage:WaitForChild("IdMap"))
local KEYS = require(ReplicatedStorage:WaitForChild("ItemReplicationService"):WaitForChild("KEYS"))
local Notification = require(ReplicatedStorage:WaitForChild("Notification"))
local Sound = require(ReplicatedStorage:WaitForChild("Util"):WaitForChild("Sound"))
local ConfirmationDialog = require(ReplicatedStorage:WaitForChild("React"):WaitForChild("Components"):WaitForChild("ConfirmationDialog"):WaitForChild("Controller"))
local GiftClaimWindow = require(ReplicatedStorage:WaitForChild("Controllers"):WaitForChild("UI"):WaitForChild("GiftClaimWindow"))

local BOX_NAME = "PremiumChromaticWinterGacha26"
local GUI_NAME = "FakeWinterRobuxSpinUI"

-- Cleanup previous instance if re-executed
if getgenv()._FakeWinterSpinStop then
	pcall(getgenv()._FakeWinterSpinStop)
end

local function getGuiParent()
	if type(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then
			return hui
		end
	end
	local ok = pcall(function()
		return CoreGui.Name
	end)
	if ok then
		return CoreGui
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local function buildEntry(itemName, isGrandPrize)
	local itemId = IdMap.PhysicalMoveset[itemName]
	assert(itemId, "Missing PhysicalMoveset ID for: " .. tostring(itemName))
	local cfg = ItemConfig.match(itemId):unwrap()

	return {
		StorageName = cfg.Index.StorageKey,
		DisplayName = cfg.Display.Title or cfg.Display.Name or cfg.Index.StorageKey,
		ImageName = cfg.Index.StorageKey,
		Rarity = (cfg.Quality and cfg.Quality.Rarity) or "Mythical",
		ItemType = cfg.Index.IdType or "PhysicalMoveset",
		ItemId = itemId,
		Attributes = isGrandPrize and { GrandPrize = true } or {},
	}
end

-- All 8 real items in PremiumChromaticWinterGacha26
local ALL_POOL_NAMES = {
	"Bluesteel Rocket",
	"Requiem Eagle",
	"Moonstone Ice",
	"Sundown Dark",
	"Daydream Portal",
	"Snow Leopard Tiger",
	"Ravenous Venom",
	"Frostbound Dragon (North)",
}

-- Top Mythical items for troll spins
local TOP_ITEMS = {
	"Frostbound Dragon (North)",
	"Ravenous Venom",
	"Snow Leopard Tiger",
	"Daydream Portal",
}

local function buildRaffleData()
	local raffle = {}
	for _, name in ipairs(ALL_POOL_NAMES) do
		local isGrand = (name == "Frostbound Dragon (North)")
		table.insert(raffle, buildEntry(name, isGrand))
	end
	return raffle
end

local function triggerFakeSpin(count, mode)
	local spinRemote = Net:RemoteEvent("SpinGacha")
	local raffleData = buildRaffleData()
	local winners = {}

	for i = 1, count do
		local chosenName
		if mode == "dragon" or count == 1 then
			chosenName = "Frostbound Dragon (North)"
		elseif mode == "top3" or count == 3 then
			local top3 = { "Frostbound Dragon (North)", "Ravenous Venom", "Snow Leopard Tiger" }
			chosenName = top3[((i - 1) % #top3) + 1]
		else
			chosenName = TOP_ITEMS[((i - 1) % #TOP_ITEMS) + 1]
		end

		local isGrand = (chosenName == "Frostbound Dragon (North)")
		table.insert(winners, buildEntry(chosenName, isGrand))
	end

	local payload = {
		BoxName = BOX_NAME,
		RaffleData = raffleData,
		Winners = winners,
	}

	assert(type(firesignal) == "function", "Executor does not support firesignal()")
	firesignal(spinRemote.OnClientEvent, payload)
end

-- ==========================================
-- FAKE SHOP GIFT SYSTEM
-- ==========================================
local state = getgenv()._FakeWinterGiftState or { fakeGifts = {}, claimFakeGift = nil, fakeShopEnabled = false, handleFakeShopPurchase = nil, fakeOwnedPermFruits = {}, equipFakeSlot2 = nil }
getgenv()._FakeWinterGiftState = state
state.fakeOwnedPermFruits = state.fakeOwnedPermFruits or {}
local fakeGifts = state.fakeGifts -- [uid] = { boxKey, count, senderName, senderUserId, sentAt, message }
local giftFunction = Net:RemoteFunction("GiftFunction")
local shopNetwork = Net:RemoteEvent("ShopNetwork")
local onItemChangedRemote = Net:RemoteEvent("OnItemValueChanged")
local CommF_ = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CommF_")
local fakeInvQty = {}

local function addGiftCount(delta)
	local cur = LocalPlayer:GetAttribute("GiftCount")
	if type(cur) ~= "number" then
		cur = 0
	end
	LocalPlayer:SetAttribute("GiftCount", math.max(0, cur + delta))
end

local function resolveSender(rawName)
	local clean = tostring(rawName or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("^@", "")
	if clean == "" then
		clean = "rip_indra"
	end

	-- 1. Check players currently in server (matches Username or DisplayName)
	local lowerClean = string.lower(clean)
	for _, p in ipairs(Players:GetPlayers()) do
		if string.lower(p.Name) == lowerClean or string.lower(p.DisplayName) == lowerClean then
			return p.Name, p.UserId, true
		end
	end

	-- 2. Lookup real Roblox account by username
	local ok, id = pcall(function()
		return Players:GetUserIdFromNameAsync(clean)
	end)
	if ok and type(id) == "number" and id > 0 then
		local ok2, realName = pcall(function()
			return Players:GetNameFromUserIdAsync(id)
		end)
		return (ok2 and realName) or clean, id, true
	end

	-- Fallback if account does not exist
	return clean, 1, false
end

local function sendFakeGift(count, senderName, message)
	assert(type(firesignal) == "function", "Executor does not support firesignal()")
	local boxKey = ("x%d Chromatic Winter 2026 Box"):format(count)
	local uid = "FAKE_GIFT_" .. HttpService:GenerateGUID(false)
	local sentAt = os.time()
	local resolvedName, senderUserId, found = resolveSender(senderName)

	local thumbUrl = ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(senderUserId)
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ thumbUrl })
		end)
	end)

	fakeGifts[uid] = {
		boxKey = boxKey,
		count = count,
		senderName = resolvedName,
		senderUserId = senderUserId,
		sentAt = sentAt,
		message = message or ("Gift x" .. tostring(count) .. " Winter 2026 Box!"),
	}

	firesignal(shopNetwork.OnClientEvent, {
		Context = "GiftsChanged",
		Added = {
			[uid] = {
				s = boxKey,
				u = senderUserId,
				n = resolvedName,
				t = sentAt,
				m = fakeGifts[uid].message,
			},
		},
	})

	addGiftCount(1)
	print(("[FakeWinterSpin] Sent fake gift: %s from %s (UserId=%d, Found=%s)"):format(boxKey, resolvedName, senderUserId, tostring(found)))
	return resolvedName, senderUserId, found
end

local function claimFakeGift(uid)
	local data = fakeGifts[uid]
	if not data then
		return false
	end
	fakeGifts[uid] = nil

	-- Move gift from Inbox to History in GiftClaimWindow
	firesignal(shopNetwork.OnClientEvent, {
		Context = "GiftsChanged",
		Removed = { uid },
		History = {
			Added = {
				[uid] = {
					s = data.boxKey,
					u = data.senderUserId,
					n = data.senderName,
					t = data.sentAt,
					m = data.message,
					claimed = { tc = os.time() },
				},
			},
		},
	})

	addGiftCount(-1)

	-- Close GiftClaimWindow and trigger Spinner (for Winter boxes) or Inventory add (for other items)
	task.defer(function()
		pcall(function()
			if GiftClaimWindow:IsOpen() then
				GiftClaimWindow:Close()
			end
		end)
		task.wait(0.15)
		local winterCount = tonumber(string.match(data.boxKey or "", "^x(%d+) Chromatic Winter 2026 Box$"))
		if winterCount then
			triggerFakeSpin(winterCount, winterCount == 1 and "dragon" or "mythical")
		else
			local permFruit = string.match(tostring(data.boxKey or ""), "^Permanent (.+)$")
			if permFruit then
				state.fakeOwnedPermFruits[permFruit] = true
			end
			addFakeInventoryItem(data.boxKey)
			pcall(function()
				Notification.new(("<Color=Green>Claimed <%s>!<Color=/>"):format(tostring(data.boxKey)), 5):Display()
			end)
		end
	end)

	return true
end

state.claimFakeGift = claimFakeGift

local function addFakeInventoryItem(storageName)
	local ok, cfg = pcall(function()
		return ItemConfig.tryGet(storageName, "Redeemable") or ItemConfig.tryGet(storageName)
	end)
	if not ok or not cfg or not cfg.Index or not cfg.Index.ItemId then return end
	local id = cfg.Index.ItemId
	fakeInvQty[id] = (fakeInvQty[id] or 0) + 1
	if type(firesignal) == "function" then
		pcall(firesignal, onItemChangedRemote.OnClientEvent, {
			{ Key = KEYS.IS_OWNED, ItemId = id, Value = true },
			{ Key = KEYS.QUANTITY, ItemId = id, Value = fakeInvQty[id] },
			{ Key = KEYS.IS_NEW, ItemId = id, Value = true },
		})
	end
end

-- ==========================================
-- CROSS-CLIENT SYNC (SAME PC MULTI-ACC)
-- ==========================================
local SYNC_FILE = "fake_gift_sync.json"
local seenSyncIds = {}

local function readSyncQueue()
	if type(isfile) ~= "function" or type(readfile) ~= "function" then
		return {}
	end
	if not isfile(SYNC_FILE) then
		return {}
	end
	local ok, raw = pcall(readfile, SYNC_FILE)
	if not ok or type(raw) ~= "string" or raw == "" then
		return {}
	end
	local ok2, decoded = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if ok2 and type(decoded) == "table" then
		return decoded
	end
	return {}
end

local function writeSyncQueue(tbl)
	if type(writefile) ~= "function" then return end
	local now = os.time()
	local pruned = {}
	for _, entry in ipairs(tbl) do
		if type(entry) == "table" and type(entry.sentAt) == "number" and (now - entry.sentAt) < 600 then
			table.insert(pruned, entry)
		end
	end
	pcall(writefile, SYNC_FILE, HttpService:JSONEncode(pruned))
end

local function pushCrossClientGift(data)
	local queue = readSyncQueue()
	table.insert(queue, {
		uid = "SYNC_GIFT_" .. HttpService:GenerateGUID(false),
		receiverUserId = tonumber(data.ReceiverUserId),
		receiverName = tostring(data.ReceiverName or ""),
		storageName = data.StorageName,
		senderUserId = LocalPlayer.UserId,
		senderName = LocalPlayer.Name,
		message = data.Message or ("Gift from @" .. LocalPlayer.Name),
		sentAt = os.time(),
	})
	writeSyncQueue(queue)
end

local function deliverIncomingSyncGift(entry)
	if seenSyncIds[entry.uid] then return end
	seenSyncIds[entry.uid] = true

	-- If already targeting self, it's handled here too
	local thumbUrl = ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(entry.senderUserId or 1)
	task.spawn(function()
		pcall(function() ContentProvider:PreloadAsync({ thumbUrl }) end)
	end)

	fakeGifts[entry.uid] = {
		boxKey = entry.storageName,
		count = tonumber(string.match(entry.storageName or "", "^x(%d+)")) or 1,
		senderName = entry.senderName,
		senderUserId = entry.senderUserId,
		sentAt = entry.sentAt,
		message = entry.message,
	}

	if type(firesignal) == "function" then
		firesignal(shopNetwork.OnClientEvent, {
			Context = "GiftsChanged",
			Added = {
				[entry.uid] = {
					s = entry.storageName,
					u = entry.senderUserId,
					n = entry.senderName,
					t = entry.sentAt,
					m = entry.message,
				},
			},
		})
	end

	addGiftCount(1)
	pcall(function()
		Notification.new(("<Color=Yellow>@%s sent you a gift: <%s>!<Color=/>"):format(tostring(entry.senderName), tostring(entry.storageName)), 6):Display()
	end)
end

local function handleFakeShopPurchase(data)
	local storageName = (type(data) == "table" and data.StorageName) or "Item"
	local action = type(data) == "table" and data.PurchaseAction or nil
	local receiverName = type(data) == "table" and data.ReceiverName or nil
	local receiverUserId = type(data) == "table" and data.ReceiverUserId or nil

	task.defer(function()
		local promptText
		if action == "Gift" and receiverName then
			promptText = ("Confirm gifting <%s> to @%s?"):format(storageName, receiverName)
		elseif action == "Store" then
			promptText = ("Confirm storing <%s> in your Inventory?"):format(storageName)
		else
			promptText = ("Confirm purchasing <%s>?"):format(storageName)
		end

		local confirmed = nil
		local okDialog = pcall(function()
			ConfirmationDialog.new("Confirm Purchase", promptText, function(choice)
				confirmed = (choice == true)
			end, "Buy", "Cancel")
		end)

		if okDialog then
			while confirmed == nil do
				task.wait(0.05)
			end
		else
			task.wait(0.35)
			confirmed = true
		end

		if type(firesignal) == "function" then
			pcall(firesignal, MarketplaceService.PromptProductPurchaseFinished, LocalPlayer.UserId, 0, confirmed)
			pcall(firesignal, MarketplaceService.PromptGamePassPurchaseFinished, LocalPlayer, 0, confirmed)
		end

		if not confirmed then
			return
		end

		pcall(function()
			Sound:Play("Blox_Purchase_01", nil, nil, nil, 2)
		end)

		local winterCount = tonumber(string.match(storageName, "^x(%d+) Chromatic Winter 2026 Box$"))
		if action == "Gift" and receiverName then
			if receiverUserId or receiverName ~= "" then
				pushCrossClientGift(data)
			end
			pcall(function()
				Notification.new(("<Color=Green>Successfully gifted <%s> to @%s!<Color=/>"):format(storageName, receiverName), 5):Display()
			end)
		elseif action == "Store" then
			local permFruit = string.match(tostring(storageName), "^Permanent (.+)$")
			if permFruit then
				state.fakeOwnedPermFruits[permFruit] = true
			end
			addFakeInventoryItem(storageName)
			pcall(function()
				Notification.new(("<Color=Green>Stored <%s> in your Inventory!<Color=/>"):format(storageName), 5):Display()
			end)
		elseif winterCount then
			triggerFakeSpin(winterCount, winterCount == 1 and "dragon" or "mythical")
		else
			local permFruit = string.match(tostring(storageName), "^Permanent (.+)$")
			if permFruit then
				state.fakeOwnedPermFruits[permFruit] = true
			end
			addFakeInventoryItem(storageName)
			pcall(function()
				Notification.new(("<Color=Green>Successfully purchased <%s>!<Color=/>"):format(storageName), 5):Display()
			end)
		end
	end)

	return true
end

local function equipFakeSlot2(fruitName, formId)
	local backpack = LocalPlayer:WaitForChild("Backpack")
	local char = LocalPlayer.Character

	-- Update Data.DevilFruit so Shop / UI shows it as Equipped
	pcall(function()
		local dataFolder = LocalPlayer:FindFirstChild("Data")
		local df = dataFolder and dataFolder:FindFirstChild("DevilFruit")
		if df and df:IsA("StringValue") then
			df.Value = fruitName
		end
	end)

	-- Look up real Sprite from ItemConfig
	local cfg = nil
	pcall(function()
		cfg = ItemConfig.tryGet(fruitName, "Moveset") or ItemConfig.tryGet(fruitName, "PhysicalMoveset") or ItemConfig.tryGet(fruitName)
	end)
	local sp = cfg and cfg.Display and cfg.Display.Sprite

	-- Remove any previous fake Blox Fruit tool, or replace existing Slot #2 visual
	local existingFruit = nil
	for _, container in ipairs({ backpack, char }) do
		if container then
			for _, t in ipairs(container:GetChildren()) do
				if t:IsA("Tool") and t.ToolTip == "Blox Fruit" then
					existingFruit = t
					break
				end
			end
		end
		if existingFruit then break end
	end

	if existingFruit then
		local wasEquipped = (existingFruit.Parent == char)
		existingFruit.Parent = backpack
		existingFruit.Name = fruitName
		if sp then
			existingFruit:SetAttribute("OriginalImage", sp.Image)
			existingFruit:SetAttribute("ImageRectOffset", sp.ImageRectOffset)
			existingFruit:SetAttribute("ImageRectSize", sp.ImageRectSize)
		end
		if wasEquipped and char then
			existingFruit.Parent = char
		end
	else
		local tool = Instance.new("Tool")
		tool.Name = fruitName
		tool.RequiresHandle = false
		tool.ToolTip = "Blox Fruit"
		tool:SetAttribute("FakePermEquip", true)
		if cfg and cfg.Index and cfg.Index.ItemId then
			tool:SetAttribute("ItemId", cfg.Index.ItemId)
		end
		if sp then
			tool:SetAttribute("OriginalImage", sp.Image)
			tool:SetAttribute("ImageRectOffset", sp.ImageRectOffset)
			tool:SetAttribute("ImageRectSize", sp.ImageRectSize)
		end
		tool.Parent = backpack
	end

	pcall(function()
		Notification.new(("<Color=Cyan>Equipped %s!<Color=/>"):format(fruitName), 4):Display()
	end)
end

state.equipFakeSlot2 = equipFakeSlot2
state.handleFakeShopPurchase = handleFakeShopPurchase

-- Hook GiftFunction:InvokeServer and CommF_:InvokeServer("buyRobuxShop" / "GetFruits" / "SwitchFruit")
if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
	if not getgenv()._FakeWinterGiftHookInstalled then
		getgenv()._FakeWinterGiftHookInstalled = true
		local oldNamecall
		oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
			local method = getnamecallmethod()
			if not checkcaller() and method == "InvokeServer" then
				local s = getgenv()._FakeWinterGiftState
				if self == giftFunction then
					local args = ...
					if type(args) == "table" and args.Context == "Claim" and s and s.fakeGifts[args.UID] then
						return s.claimFakeGift(args.UID)
					end
				elseif self == CommF_ and s then
					local cmd, arg1, arg2 = ...
					if cmd == "buyRobuxShop" and s.fakeShopEnabled and s.handleFakeShopPurchase then
						return s.handleFakeShopPurchase(arg1)
					elseif cmd == "SwitchFruit" and type(arg1) == "string" and s.fakeOwnedPermFruits and s.fakeOwnedPermFruits[arg1] then
						task.defer(function()
							pcall(s.equipFakeSlot2, arg1, arg2)
						end)
						return true, nil
					elseif cmd == "GetFruits" and s.fakeOwnedPermFruits and next(s.fakeOwnedPermFruits) ~= nil then
						local res = oldNamecall(self, ...)
						if type(res) == "table" then
							local cloned = {}
							for k, v in pairs(res) do
								if type(v) == "table" and s.fakeOwnedPermFruits[v.Name] then
									local copy = {}
									for fk, fv in pairs(v) do copy[fk] = fv end
									copy.HasPermanent = true
									cloned[k] = copy
								else
									cloned[k] = v
								end
							end
							return cloned
						end
						return res
					end
				end
			end
			return oldNamecall(self, ...)
		end))
	end
else
	warn("[FakeWinterSpin] hookmetamethod unavailable; fake gift/shop hook skipped.")
end

-- ==========================================
-- MINI CONTROL UI
-- ==========================================
local guiParent = getGuiParent()
local existing = guiParent:FindFirstChild(GUI_NAME)
if existing then
	existing:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = GUI_NAME
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = guiParent

local frame = Instance.new("Frame")
frame.Name = "MainFrame"
frame.Size = UDim2.fromOffset(240, 358)
frame.Position = UDim2.new(0, 22, 0, 110)
frame.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
frame.BackgroundTransparency = 0.08
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = frame

local stroke = Instance.new("UIStroke")
stroke.Thickness = 1.8
stroke.Color = Color3.fromRGB(0, 185, 255)
stroke.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -34, 0, 26)
title.Position = UDim2.fromOffset(10, 4)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(130, 225, 255)
title.Text = "Fake Winter Gift & Spin [F7]"
title.Parent = frame

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(22, 22)
closeBtn.Position = UDim2.new(1, -26, 0, 5)
closeBtn.BackgroundColor3 = Color3.fromRGB(180, 50, 60)
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.Text = "X"
closeBtn.Parent = frame

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 6)
closeCorner.Parent = closeBtn

local avatarPreview = Instance.new("ImageLabel")
avatarPreview.Size = UDim2.fromOffset(26, 26)
avatarPreview.Position = UDim2.fromOffset(10, 34)
avatarPreview.BackgroundColor3 = Color3.fromRGB(28, 34, 52)
avatarPreview.BorderSizePixel = 0
avatarPreview.Image = "rbxthumb://type=AvatarHeadShot&id=3095250&w=150&h=150"
avatarPreview.Parent = frame

local avCorner = Instance.new("UICorner")
avCorner.CornerRadius = UDim.new(1, 0)
avCorner.Parent = avatarPreview

local senderBox = Instance.new("TextBox")
senderBox.Size = UDim2.new(1, -52, 0, 26)
senderBox.Position = UDim2.fromOffset(42, 34)
senderBox.BackgroundColor3 = Color3.fromRGB(28, 34, 52)
senderBox.BorderSizePixel = 0
senderBox.Font = Enum.Font.Gotham
senderBox.TextSize = 12
senderBox.TextColor3 = Color3.new(1, 1, 1)
senderBox.PlaceholderText = "Ten nguoi gui (vd: rip_indra)"
senderBox.Text = "rip_indra"
senderBox.ClearTextOnFocus = false
senderBox.Parent = frame

local sbCorner = Instance.new("UICorner")
sbCorner.CornerRadius = UDim.new(0, 6)
sbCorner.Parent = senderBox

local function refreshAvatarPreview()
	task.spawn(function()
		local _, uid, found = resolveSender(senderBox.Text)
		avatarPreview.Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(uid)
		avatarPreview.BackgroundColor3 = found and Color3.fromRGB(35, 110, 65) or Color3.fromRGB(130, 45, 45)
	end)
end

senderBox.FocusLost:Connect(refreshAvatarPreview)
refreshAvatarPreview()

local function makeBtn(text, yOffset, bgColor, callback)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -20, 0, 28)
	btn.Position = UDim2.fromOffset(10, yOffset)
	btn.BackgroundColor3 = bgColor
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Text = text
	btn.Parent = frame

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 7)
	c.Parent = btn

	btn.Activated:Connect(function()
		local ok, err = pcall(callback)
		if not ok then
			warn("[FakeWinterSpin]", err)
		end
	end)
end

makeBtn("Gui Thu Gift x50 Box (Shop)", 68, Color3.fromRGB(0, 145, 225), function()
	sendFakeGift(50, senderBox.Text, "Chuc mung ban trung x50 Box!")
end)

makeBtn("Gui Thu Gift x10 Box (Shop)", 100, Color3.fromRGB(0, 120, 195), function()
	sendFakeGift(10, senderBox.Text, "Tang ban x10 Winter Box ne!")
end)

makeBtn("Mo Hop Thu Gift Ngay", 132, Color3.fromRGB(70, 95, 140), function()
	GiftClaimWindow:Open()
end)

makeBtn("Quay Nhanh x1 - Frostbound Dragon", 168, Color3.fromRGB(36, 125, 210), function()
	triggerFakeSpin(1, "dragon")
end)

makeBtn("Quay Nhanh x3 - Top 3 Mythical", 200, Color3.fromRGB(45, 145, 95), function()
	triggerFakeSpin(3, "top3")
end)

makeBtn("Quay Nhanh x10 - Full Mythical", 232, Color3.fromRGB(190, 130, 25), function()
	triggerFakeSpin(10, "mythical")
end)

makeBtn("Quay Nhanh x50 - Full Mythical", 264, Color3.fromRGB(165, 55, 195), function()
	triggerFakeSpin(50, "mythical")
end)

local shopBtn
shopBtn = Instance.new("TextButton")
shopBtn.Size = UDim2.new(1, -20, 0, 28)
shopBtn.Position = UDim2.fromOffset(10, 298)
shopBtn.BackgroundColor3 = state.fakeShopEnabled and Color3.fromRGB(34, 150, 80) or Color3.fromRGB(135, 50, 55)
shopBtn.BorderSizePixel = 0
shopBtn.Font = Enum.Font.GothamBold
shopBtn.TextSize = 11
shopBtn.TextColor3 = Color3.new(1, 1, 1)
shopBtn.Text = state.fakeShopEnabled and "Fake Shop Buy/Gift: ON" or "Fake Shop Buy/Gift: OFF"
shopBtn.Parent = frame

local shopCorner = Instance.new("UICorner")
shopCorner.CornerRadius = UDim.new(0, 7)
shopCorner.Parent = shopBtn

shopBtn.Activated:Connect(function()
	state.fakeShopEnabled = not state.fakeShopEnabled
	shopBtn.Text = state.fakeShopEnabled and "Fake Shop Buy/Gift: ON" or "Fake Shop Buy/Gift: OFF"
	shopBtn.BackgroundColor3 = state.fakeShopEnabled and Color3.fromRGB(34, 150, 80) or Color3.fromRGB(135, 50, 55)
end)

local connections = {}

table.insert(connections, UserInputService.InputBegan:Connect(function(input, gp)
	if not gp and input.KeyCode == Enum.KeyCode.F7 then
		screenGui.Enabled = not screenGui.Enabled
	end
end))

local syncRunning = true
task.spawn(function()
	while syncRunning do
		local queue = readSyncQueue()
		local myId = LocalPlayer.UserId
		local myName = string.lower(LocalPlayer.Name)
		for _, entry in ipairs(queue) do
			if type(entry) == "table" and not seenSyncIds[entry.uid] then
				local matchId = (tonumber(entry.receiverUserId) == myId)
				local matchName = (type(entry.receiverName) == "string" and entry.receiverName ~= "" and string.lower(entry.receiverName) == myName)
				if matchId or matchName then
					pcall(deliverIncomingSyncGift, entry)
				end
			end
		end
		task.wait(0.8)
	end
end)

local function cleanup()
	syncRunning = false
	for _, conn in ipairs(connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(connections)
	if screenGui then
		screenGui:Destroy()
	end
end

-- Clicking X hides the menu (press F7 to show again) so Fake Shop & Gift Sync keep running!
closeBtn.Activated:Connect(function()
	screenGui.Enabled = false
end)
getgenv()._FakeWinterSpinStop = cleanup
print("[FakeWinterSpin] Ready! Press F7 to toggle.")
