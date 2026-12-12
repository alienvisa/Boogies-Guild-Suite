local _, addon = ...
local craft = addon.Crafting
local orders = craft.CraftOrders

-- Keep delivery available while the guild window is closed. Filling the trade
-- or mail is a player click; the native confirmation still completes it.
-- `caption(row)` is what the button does for the picked order; `below` a row of tabs under the window.
-- For an enchant the author's button also puts the item in the slot that is not traded.
local function deliveryBar(parent, rows, submit, caption, below)
    local bar=CreateFrame("Frame",nil,parent)
    if below then bar:SetPoint("TOPLEFT",below,"BOTTOMLEFT",0,-6)
    else bar:SetPoint("TOPLEFT",parent,"BOTTOMLEFT",4,0) end
    bar:SetSize(324,28)
    local picker=CreateFrame("DropdownButton",nil,bar,"WowStyle1DropdownTemplate")
    picker:SetPoint("LEFT")
    picker:SetWidth(184)
    local send=CreateFrame("Button",nil,bar,"UIPanelButtonTemplate")
    send:SetSize(136,22)
    send:SetPoint("LEFT",picker,"RIGHT",4,0)
    local selected
    local function current()
        local list=rows()
        for _,row in ipairs(list) do if row.o.id==selected then return row end end
        return list[1]
    end
    local function label()
        local row=current()
        if row then send:SetText(caption(row)) end
    end
    picker:SetupMenu(function(_,root)
        for _,row in ipairs(rows()) do
            local name=orders.ItemName(row.o.item)..(orders.EnchantOf(row.o.item) and "" or " x"..row.o.n)
            root:CreateRadio(name,function()
                local picked=current()
                return picked and picked.o.id==row.o.id
            end,function() selected=row.o.id;label() end)
        end
    end)
    send:SetScript("OnClick",function()
        local row=current()
        if row then submit(row) end
    end)
    return function(open)
        bar:SetShown(open and current()~=nil)
        if bar:IsShown() then label();picker:GenerateMenu() end
    end
end
local trade,mail
orders.uiTrade=function(open)
    if not trade and open and TradeFrame then
        trade=deliveryBar(TradeFrame,function() return orders:OrdersWith(orders.trade and orders.trade.partner) end,function(row)
            local enchant=orders.EnchantOf(row.o.item)
            orders.trade.pick=row.o.id
            -- An enchant is cast, not handed over: the enchanter is told what to cast on what.
            if enchant and row.role=="crafter" then
                orders:Say("info",row.o,craft.L["Cast %s, then click %s's item in the Will not be traded slot."],
                    orders.ItemText(row.o.item),orders.NameText(row.o.who))
                return
            end
            if enchant then
                orders:PutEnchantItem(row.o,function() ClickTradeButton(TRADE_ENCHANT_SLOT or 7) end)
            end
            local wants,tip=orders:ToHand(row.o,row.role)
            local slots={}
            for i=1,6 do if not GetTradePlayerItemLink(i) then slots[#slots+1]=i end end
            orders:SayMissing(row.o,orders:PutItems(wants,slots,ClickTradeButton))
            if tip>0 and GetMoney()>=tip then
                SetTradeMoney(tip)
                orders.trade.tipPut=true
            elseif tip>0 then
                orders:Say("warn",row.o,craft.L["You do not carry enough for the tip of %s."],craft.Compat.Coins(tip))
            end
        end,function(row)
            return (orders.EnchantOf(row.o.item) and row.role=="crafter") and "What to cast" or "Fill trade"
        end)
    end
    if trade then trade(open) end
end
local MAIL={tip="Pay Crafting Tip",mats="Mail Materials",done="Mail Crafted Items"}
orders.uiMail=function(open)
    if not mail and open and MailFrame then
        mail=deliveryBar(MailFrame,function() return orders:MailRows() end,function(row) orders:FillMail(row) end,
            function(row) return MAIL[row.act] end,MailFrameTab1)
    end
    if mail then mail(open) end
end
