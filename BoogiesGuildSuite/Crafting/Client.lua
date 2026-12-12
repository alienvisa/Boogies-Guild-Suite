local _, addon = ...
local craft = {}
addon.Crafting = craft
local Compat = {}
craft.Compat = Compat
craft.L = setmetatable({}, {__index=function(_, label) return label end})
local TRADE_SLOTS = 6
Compat.After = C_Timer.After
Compat.NewTicker = C_Timer.NewTicker
function Compat.RegisterEvent(frame,event) pcall(frame.RegisterEvent,frame,event) end
function Compat.TradePartner()
    local first,last = UnitFullName("NPC")
    if first then return last and last ~= "" and first .. " " .. last or first end
end
function craft:SafeCall(fn,...) return securecallfunction(fn,...) end
function craft:Print(msg) print("|cffc2d65e[Boogie's Guild Suite]|r " .. msg) end
function craft:RealmName() return GetRealmName() end
function craft.Finite(v)
    local n=tonumber(v)
    if n and n==n and math.abs(n)<math.huge then return n end
end

function Compat.BagIDs()
    local last = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4)
    local out = {}
    for b = 0, last do out[#out + 1] = b end
    return out
end

function Compat.ClearCursor()
    if ClearCursor then ClearCursor() end
end

function Compat.ClickSendMailItemButton(i)
    if ClickSendMailItemButton then ClickSendMailItemButton(i) end
end

-- An amount of money with the game's coin icons. This client has no global GetCoinTextureString.
function Compat.Coins(copper)
    local get = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
    local ok, s
    if get then ok, s = pcall(get, copper) end
    if ok and type(s) == "string" then return s end
    local out = {}
    for _, v in ipairs({ { math.floor(copper / 10000), "g" }, { math.floor(copper / 100) % 100, "s" }, { copper % 100, "c" } }) do
        if v[1] > 0 then out[#out + 1] = v[1] .. v[2] end
    end
    return #out > 0 and table.concat(out, " ") or "0c"
end

function Compat.CursorHasItem()
    if CursorHasItem and CursorHasItem() then return true end
    return (GetCursorInfo and GetCursorInfo() ~= nil) and true or false
end

function Compat.FillSendMail(to, subject, copper)
    if SendMailNameEditBox and to then SendMailNameEditBox:SetText(to) end
    if SendMailSubjectEditBox and subject then SendMailSubjectEditBox:SetText(subject) end
    copper = math.min(tonumber(copper) or 0, Compat.PlayerMoney())
    if copper > 0 then
        -- "Send Money", never C.O.D.: the send reads the money field and charges it on delivery
        -- when the C.O.D. button is the one checked.
        if SendMailRadioButton_OnClick then pcall(SendMailRadioButton_OnClick, 1) end
        if SendMailMoney and MoneyInputFrame_SetCopper then MoneyInputFrame_SetCopper(SendMailMoney, copper) end
    end
end

function Compat.GetContainerItemInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then return C_Container.GetContainerItemInfo(bag, slot) end
    if GetContainerItemInfo then
        local icon, count, locked, quality, readable, lootable, link, filtered, noValue, itemID = GetContainerItemInfo(bag, slot)
        if not link then return nil end
        return { iconFileID = icon, stackCount = count, isLocked = locked, quality = quality, isReadable = readable,
                 hasLoot = lootable, hyperlink = link, isFiltered = filtered, hasNoValue = noValue,
                 itemID = itemID or tonumber(link:match("item:(%d+)")) }
    end
end

function Compat.GetContainerNumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
    return 0
end

function Compat.GetItemCount(item, includeBank)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(item, includeBank or false) end
    if GetItemCount then return GetItemCount(item, includeBank) end
    return 0
end

function Compat.GetItemInfo(item)
    -- An enchant order's "item" is minus its recipe (CraftOrders.EnchantOf): no item at all.
    if type(item) == "number" and item <= 0 then return nil end
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(item) end
    if GetItemInfo then return GetItemInfo(item) end
end

function Compat.GetProfessionInfo(index)
    if not GetProfessionInfo then return nil end
    return GetProfessionInfo(index)
end

function Compat.GetProfessions()
    if not GetProfessions then return end
    return GetProfessions()
end

function Compat.GetSpellInfo(spell)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spell)
        if not info then return nil end
        return info.name, nil, info.iconID, info.castTime, info.minRange, info.maxRange, info.spellID
    end
    if GetSpellInfo then return GetSpellInfo(spell) end
end

function Compat.GuildMemberProfessions()
    if not (C_Club and C_Club.GetGuildClubId and C_Club.GetClubMembers and C_Club.GetMemberInfo) then return nil end
    local clubId = C_Club.GetGuildClubId()
    if not clubId then return nil end
    local ids = C_Club.GetClubMembers(clubId)
    if Compat.IsSecret(ids) or type(ids) ~= "table" then return nil end
    local out = {}
    for _, memberId in ipairs(ids) do
        local m = C_Club.GetMemberInfo(clubId, memberId)
        if m and not Compat.IsSecret(m.name, m.profession1ID, m.profession2ID) and type(m.name) == "string" then
            local lines = {}
            if type(m.profession1ID) == "number" and m.profession1ID > 0 then lines[#lines + 1] = m.profession1ID end
            if type(m.profession2ID) == "number" and m.profession2ID > 0 then lines[#lines + 1] = m.profession2ID end
            out[#out + 1] = { name = m.name, lines = lines }
        end
    end
    return out
end

-- The money the game was last told to put in the mail being written.
local mailMoney
function Compat.HookSendMail(fn)
    if SendMail and hooksecurefunc then hooksecurefunc("SendMail", function(to, subject) fn(to, subject) end) end
    if SetSendMailMoney and hooksecurefunc then
        hooksecurefunc("SetSendMailMoney", function(copper) mailMoney = not Compat.IsSecret(copper) and tonumber(copper) or 0 end)
    end
end

function Compat.IsPlayerSpell(spellID)
    if not IsPlayerSpell then return false end
    return IsPlayerSpell(spellID) and true or false
end

-- A chat link for a recipe: the client's spell link, as the profession window would give.
function Compat.RecipeLink(recipeID)
    local get = C_Spell and C_Spell.GetSpellLink or GetSpellLink
    if get then
        local ok, link = pcall(get, recipeID)
        if ok and type(link) == "string" and link ~= "" then return link end
    end
end

-- The recipe a chat link names: a spell or tradeskill (enchant) link, by its spell ID.
function Compat.RecipeFromLink(link)
    if Compat.IsSecret(link) or type(link) ~= "string" then return nil end
    local id = link:match("^spell:(%d+)") or link:match("^enchant:(%d+)")
        or link:match("|Hspell:(%d+)") or link:match("|Henchant:(%d+)")
    return id and tonumber(id)
end

-- A chat link to a craft order, and the order a link names. The client hands an "addon" link to
-- addons and does nothing else with it.
function Compat.OrderLink(id, caption)
    return "|Haddon:BoogiesGuildSuite:order:" .. id .. "|h" .. caption .. "|h"
end
function Compat.OrderFromLink(link)
    if Compat.IsSecret(link) or type(link) ~= "string" then return nil end
    return link:match("^addon:BoogiesGuildSuite:order:(.+)$")
end

-- Puts a link into the open chat box, or opens chat with it.
function Compat.InsertLink(link)
    local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
    if insert and insert(link) then return true end
    if ChatFrame_OpenChat then
        ChatFrame_OpenChat(link)
        return true
    end
    return false
end

function Compat.IsSecret(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end

function Compat.IsTradeComplete(messageType, message)
    if Compat.IsSecret(messageType, message) then return false end
    if LE_GAME_ERR_TRADE_COMPLETE ~= nil and messageType == LE_GAME_ERR_TRADE_COMPLETE then return true end
    return ERR_TRADE_COMPLETE ~= nil and message == ERR_TRADE_COMPLETE
end

function Compat.MailAttachMax()
    return tonumber(ATTACHMENTS_MAX_SEND) or 12
end

function Compat.MailFreeSlots()
    local out = {}
    for i = 1, Compat.MailAttachMax() do
        local name = GetSendMailItem and GetSendMailItem(i)
        if not name then out[#out + 1] = i end
    end
    return out
end

function Compat.PickupContainerItem(bag, slot)
    if C_Container and C_Container.PickupContainerItem then return C_Container.PickupContainerItem(bag, slot) end
    if PickupContainerItem then return PickupContainerItem(bag, slot) end
end

function Compat.PlayerMoney()
    return GetMoney and tonumber(GetMoney()) or 0
end

function Compat.RecipeLine(recipeID)
    local T = C_TradeSkillUI
    if not (T and T.GetTradeSkillLineForRecipe) then return nil end
    local _, _, parent = T.GetTradeSkillLineForRecipe(recipeID)
    return parent
end

function Compat.ShowSendMail()
    if MailFrameTab_OnClick and MailFrameTab2 then MailFrameTab_OnClick(MailFrameTab2, 2) end
end

function Compat.SplitContainerItem(bag, slot, count)
    if C_Container and C_Container.SplitContainerItem then return C_Container.SplitContainerItem(bag, slot, count) end
    if SplitContainerItem then return SplitContainerItem(bag, slot, count) end
end

-- What a side of the trade holds: { { id, n } }. `link(i)` and `info(i)` read one slot.
local function tradeItems(link, info)
    local out = {}
    if not link then return out end
    for i = 1, TRADE_SLOTS do
        local l = link(i)
        if type(l) == "string" and not Compat.IsSecret(l) then
            local count
            if info then count = select(3, info(i)) end
            if Compat.IsSecret(count) then count = nil end
            local id = tonumber(l:match("item:(%d+)"))
            if id then out[#out + 1] = { id = id, n = math.max(1, tonumber(count) or 1) } end
        end
    end
    return out
end
function Compat.TradeItems() return tradeItems(GetTradePlayerItemLink, GetTradePlayerItemInfo) end
function Compat.TradeTargetItems() return tradeItems(GetTradeTargetItemLink, GetTradeTargetItemInfo) end

-- The item in the trade's slot that is not traded, when an enchantment waits on it: its item ID, on my
-- side or with `target` on the partner's; nil when there is none. Their info has "usable" before it.
function Compat.TradeEnchant(target)
    local slot = TRADE_ENCHANT_SLOT or 7
    local link = target and GetTradeTargetItemLink or GetTradePlayerItemLink
    local info = target and GetTradeTargetItemInfo or GetTradePlayerItemInfo
    if not (link and info) then return nil end
    local l = link(slot)
    if type(l) ~= "string" or Compat.IsSecret(l) then return nil end
    local enchantment = select(target and 6 or 5, info(slot))
    if Compat.IsSecret(enchantment) or type(enchantment) ~= "string" or enchantment == "" then return nil end
    return tonumber(l:match("item:(%d+)"))
end

-- The inventory slot I wear `itemID` in, or nil.
function Compat.WornSlot(itemID)
    if not GetInventoryItemID then return nil end
    for slot = 1, 19 do
        if GetInventoryItemID("player", slot) == itemID then return slot end
    end
end
function Compat.PickupInventoryItem(slot)
    if PickupInventoryItem then return PickupInventoryItem(slot) end
end

-- The money I put in the trade, in copper.
function Compat.TradeMoney()
    local copper = GetPlayerTradeMoney and GetPlayerTradeMoney()
    if Compat.IsSecret(copper) then return nil end
    return tonumber(copper)
end

-- What the mail being written holds: { { id, n } }, and whether it asks for money on delivery.
function Compat.SendMailItems()
    local out, read = {}, GetSendMailItem ~= nil
    for i = 1, Compat.MailAttachMax() do
        local name, id, _, count
        if GetSendMailItem then name, id, _, count = GetSendMailItem(i) end
        if Compat.IsSecret(name, id, count) then
            read = false
        elseif name then
            if type(id) ~= "number" then
                local link = GetSendMailItemLink and GetSendMailItemLink(i)
                id = type(link) == "string" and not Compat.IsSecret(link) and tonumber(link:match("item:(%d+)"))
            end
            if id then out[#out + 1] = { id = id, n = math.max(1, tonumber(count) or 1) } end
        end
    end
    local cod = GetSendMailCOD and GetSendMailCOD()
    return out, not Compat.IsSecret(cod) and (tonumber(cod) or 0) > 0, read
end

-- The copper in the mail being sent, or nil when this client cannot say.
function Compat.SendMailMoney()
    local copper = GetSendMailMoney and GetSendMailMoney()
    if Compat.IsSecret(copper) then copper = nil end
    copper = tonumber(copper)
    if not copper and not mailMoney then return nil end
    return math.max(copper or 0, mailMoney or 0)
end
function Compat.ForgetMailMoney() mailMoney = nil end

function Compat.TradeSkillLearned()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo and T.GetBaseProfessionInfo) then return nil end
    if T.IsDataSourceChanging and T.IsDataSourceChanging() then return nil end
    if (T.IsTradeSkillLinked and T.IsTradeSkillLinked())
        or (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
        or (T.IsTradeSkillGuildMember and T.IsTradeSkillGuildMember()) then
        return nil
    end
    local base = T.GetBaseProfessionInfo()
    local line = base and base.professionID
    if not line or line == 0 then return nil end
    local learned = {}
    for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
        local info = T.GetRecipeInfo(id)
        if info and info.learned then learned[#learned + 1] = id end
    end
    return line, learned
end
