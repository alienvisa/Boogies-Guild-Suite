local _, board = ...
local T, craft = board.Theme, board.Crafting
local C, D, O = craft.Board, craft.ProfDirectory, craft.CraftOrders
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Orders page
--
-- Left: craft orders, mine, those for me to craft, those open to me or every running one in the
-- guild. Right: the chosen order, the steps it goes through, what happens next and whose turn it
-- is, its terms and materials, and the buttons that move it on; or the form that changes it.
----------------------------------------------------------------------
local QUEUES = { { "mine", "Mine" }, { "forme", "For me" }, { "open", "Open to me" }, { "guild", "Guild" } }
local EMPTY = {
    mine = "You have no orders. Choose a recipe to place one.",
    forme = "Nothing is waiting for you to craft.",
    open = "No open orders for recipes you know.",
    guild = "The guild has no running orders.",
}
local STEPS = { { "open", "Placed" }, { "accepted", "Accepted" }, { "mats", "Materials sent" }, { "done", "Completed" } }
local RANK = { open = 1, accepted = 2, mats = 3, done = 4 }

-- The steps of `o`: { name, state = "past", "now" or "ahead" }; without materials to send, three.
local function orderSteps(o)
    local at, out = RANK[O.StateOf(o)], {}
    for k, st in ipairs(STEPS) do
        if not (st[1] == "mats" and o.mode == "own") then
            out[#out + 1] = { name = st[2], state = at and (k < at and "past" or k == at and "now") or "ahead" }
        end
    end
    -- The last step is an end, not something under way.
    if at == 4 then out[#out].state = "past" end
    return out
end
local function span(seconds)
    if seconds < 3600 then return math.max(1, math.floor(seconds / 60)) .. " min" end
    if seconds < 86400 then return math.floor(seconds / 3600) .. " h" end
    return math.floor(seconds / 86400) .. " d"
end
-- What happens next, and whether it is up to me.
local function nextStep(o, roster)
    local me, state = O:MyKey(), O.StateOf(o)
    local author = C.Name(o.who, roster)
    local crafter = o.cr and C.Name(o.cr, roster)
    local rest = o.n - (o.got or 0)
    if state == "open" then
        if O:CanAccept(o) then
            return O:CanCraft(o.item) and "You can craft this. Accept it to assign yourself."
                or "You do not know this recipe. Accept only if you can get it made.", true
        end
        if o.to then return "Waiting for " .. C.Name(o.to, roster) .. " to accept." end
        return "Waiting for a guildmate to accept."
    elseif state == "accepted" and o.mode == "mats" then
        if o.who == me then return "Trade or mail the materials to " .. crafter .. ".", true end
        if o.cr == me then return "Waiting for the materials from " .. author .. "." end
        return crafter .. " is waiting for the materials."
    elseif state == "accepted" or state == "mats" then
        if o.cr == me then
            return "Craft it, then trade or mail " .. rest .. (o.got and " more" or "") .. " to " .. author
                .. ". The order completes by itself.", true
        end
        return crafter .. " is crafting it. The order completes when it is delivered."
    elseif state == "done" then
        if o.who == me and (o.tip or 0) > 0 and not o.paid then
            return "Completed. If you have not paid the tip yet, Pay Crafting Tip on the mail window fills it in.", true
        end
        return "Completed."
    elseif state == "expired" then
        return "Nobody accepted it within " .. O.OPEN_DAYS .. " days."
    end
    return author .. " withdrew this order."
end
local function withdrawWarning(o, roster)
    local crafter = o.cr and C.Name(o.cr, roster)
    if O.StateOf(o) == "mats" then
        return "Withdraw this order? " .. crafter .. " has your materials: ask for them back."
    elseif crafter then
        return "Withdraw this order? " .. crafter .. " has accepted it."
    end
    return "Withdraw this order? Nobody will be able to accept it any more."
end

local function build(left, right)
    local page = { queue = "mine", query = "" }
    local list, none, card, form

    ------------------------------------------------------------------
    -- The orders
    ------------------------------------------------------------------
    local _, count = C.Heading(left, "Orders")
    count:ClearAllPoints()
    count:SetPoint("TOPRIGHT", -16, -76)
    local new = T.Button(left, "Place an order", 120, function() C.Show("recipes") end)
    new:SetPoint("TOPRIGHT", -14, -14)
    local filters = T.Filters(left, QUEUES, function(key)
        page.queue, page.order, page.confirming = key, nil, nil
        form:Hide()
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local search = C.Search(left, 200, function(q)
        if q == page.query then return end
        page.query = q
        page:Refresh()
    end)
    search:SetPoint("TOPLEFT", 22, -72)
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -98)
    rule:SetPoint("TOPRIGHT", -12, -98)

    list = T.List(left, 40, function(r)
        r.icon = C.Icon(r, 28)
        r.icon:SetPoint("LEFT", 8, 0)
        r.right = T.Text(r, 11, T.INK)
        r.right:SetPoint("RIGHT", -8, 0)
        r.right:SetJustifyH("RIGHT")
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("TOPLEFT", 46, -6)
        r.name:SetPoint("RIGHT", -64, 0)
        r.sub = T.Text(r, 10, T.FADED)
        r.sub:SetPoint("TOPLEFT", 46, -22)
        r.sub:SetPoint("RIGHT", -8, 0)
        r:SetScript("OnEnter", function(self)
            if self.item then C.Tip(self, self.item.item, nil, "Click to see the order.") end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end, function(r, o)
        local roster = page.roster
        r.icon:Set(C.ItemIcon(o.item), C.Quality(o.item))
        r.name:SetText(C.ItemName(o.item) .. T.Color(T.FADED, "  x" .. o.n))
        local other
        if page.queue == "mine" then
            other = o.cr and C.Name(o.cr, roster) or o.to and (C.Name(o.to, roster) .. " (asked)") or "any crafter"
        else
            other = "from " .. C.Name(o.who, roster)
            if page.queue == "guild" and o.cr then other = other .. " to " .. C.Name(o.cr, roster) end
        end
        r.sub:SetText(C.StateText(o) .. "  ·  " .. other)
        if o.got and O.IsActive(o) then
            r.right:SetText(T.Color(C.AMBER, o.got .. "/" .. o.n))
        else
            r.right:SetText((o.tip or 0) > 0 and T.Short(o.tip) or "")
        end
    end, function(o) return o.id end, function(o)
        page.confirming = nil
        form:Hide()
        page:ShowOrder(o)
    end)
    list.scroll:SetPoint("TOPLEFT", 6, -102)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    page.list = list

    ------------------------------------------------------------------
    -- One order
    ------------------------------------------------------------------
    none = C.Hint(right, "Choose an order to see where it stands.")
    card = CreateFrame("Frame", nil, right)
    card:SetAllPoints()
    local icon = C.Icon(card, 56, true)
    icon:SetPoint("TOPLEFT", 16, -14)
    local kicker = T.Text(card, 13, T.RED, true)
    kicker:SetPoint("TOPLEFT", 86, -16)
    kicker:SetPoint("RIGHT", -16, 0)
    local name = T.Text(card, 22, T.INK, true)
    name:SetPoint("TOPLEFT", 86, -33)
    name:SetPoint("RIGHT", -16, 0)
    local sub = T.Text(card, 11, T.FADED)
    sub:SetPoint("TOPLEFT", 86, -60)
    sub:SetPoint("RIGHT", -16, 0)

    -- The steps, a bar each, and what happens next beneath them.
    local steps = {}
    for k = 1, #STEPS do
        local bar = T.Fill(card, "ARTWORK", 0, T.FADED)
        bar:SetHeight(4)
        steps[k] = { bar = bar, label = T.Text(card, 10, T.FADED) }
    end
    local banner = T.Fill(card, "BACKGROUND", 2, T.INK, 0.05)
    banner:SetPoint("TOPLEFT", 16, -110)
    banner:SetPoint("TOPRIGHT", -16, -110)
    banner:SetHeight(32)
    local nextText = T.Para(card, 11, T.INK, 360)
    nextText:SetPoint("TOPLEFT", banner, "TOPLEFT", 8, -3)
    nextText:SetPoint("BOTTOMRIGHT", banner, "BOTTOMRIGHT", -8, 3)
    nextText:SetJustifyV("MIDDLE")
    local STEP_COLORS = { past = T.GREEN, now = C.AMBER, ahead = T.FADED }
    local WIDTH = 370
    local function layoutSteps(list_)
        local each = WIDTH / #list_
        for k, st in ipairs(steps) do
            local entry = list_[k]
            st.bar:SetShown(entry ~= nil)
            st.label:SetShown(entry ~= nil)
            if entry then
                local c = STEP_COLORS[entry.state]
                st.bar:ClearAllPoints()
                st.bar:SetPoint("TOPLEFT", 18 + (k - 1) * each, -86)
                st.bar:SetWidth(math.max(1, each - 4))
                st.bar:SetColorTexture(c[1], c[2], c[3], entry.state == "ahead" and 0.45 or 1)
                st.label:ClearAllPoints()
                st.label:SetPoint("TOPLEFT", 18 + (k - 1) * each, -94)
                st.label:SetText(entry.name)
                st.label:SetTextColor(c[1], c[2], c[3])
            end
        end
    end

    -- Its terms on the left, the materials it takes on the right.
    local LABEL, COLUMN = 76, 196
    local fields = {}
    for i, label in ipairs({ "Crafter", "Materials", "Tip", "Delivered", "Expires in", "Note" }) do
        fields[i] = T.Field(card, label, LABEL, COLUMN)
    end
    local crafterField, matsField, tipField, deliveredField, expiresField, noteField = unpack(fields)
    local matHead = T.Text(card, 11, T.RED)
    matHead:SetPoint("TOPLEFT", 222, -152)
    local mats = C.Items(card, 1, 166)
    mats:SetPoint("TOPLEFT", 222, -168)

    local add, flow, buttons = C.ButtonRow(card)
    local function act(verb)
        return function()
            if page.order then O:Act(page.order.id, verb) end
            page:ShowOrder(page.order)
        end
    end
    local accept = add("Accept", 84, act("accept"))
    local decline = add("Decline", 84, act("decline"))
    local sent = add("Materials sent", 120, act("mats"))
    local complete = add("Complete", 90, act("done"))
    local release = add("Release", 84, act("release"))
    local modify = add("Modify", 84, function()
        if not page.order then return end
        card:Hide()
        form:Edit(page.order)
    end)
    local withdraw = add("Withdraw", 90, function()
        page.confirming = page.order and page.order.id
        page:ShowOrder(page.order)
    end)
    local whisper = add("Whisper", 110, function() if page.whisperTo and T.Whisper then T.Whisper(O.NameOf(page.whisperTo)) end end)
    local yes = add("Yes, withdraw", 110, function()
        page.confirming = nil
        if page.order then O:Act(page.order.id, "cancel") end
        page:ShowOrder(page.order)
    end)
    local keep = add("Keep order", 100, function()
        page.confirming = nil
        page:ShowOrder(page.order)
    end)
    -- A button as wide as its caption needs.
    local function fit(b, least)
        local fs = b.GetFontString and b:GetFontString()
        local w = fs and fs.GetStringWidth and fs:GetStringWidth()
        local width = type(w) == "number" and math.max(least, math.ceil(w) + 24) or least
        b:SetWidth(width)
        b.flowWidth = width
    end

    form = C.Form(right, {
        cancel = function() page:ShowOrder(page.order) end,
        saved = function(o)
            if o then
                page.order = O:Current(o)
                list:Select(page.order.id)
            end
            page:ShowOrder(page.order)
        end,
    })
    page.form = form

    function page:ShowOrder(o)
        o = o and O:Get(o.id) and O:Current(O:Get(o.id)) or nil
        self.order = o
        if not (o and self.confirming == o.id) then self.confirming = nil end
        none:SetShown(o == nil)
        card:SetShown(o ~= nil and not form:IsShown())
        if not o then return end
        local me, t = O:MyKey(), GetServerTime()
        local roster = self.roster or D.Roster()
        local state = O.StateOf(o)
        local stateName, stateColor = C.State(o)
        icon:Set(C.ItemIcon(o.item), C.Quality(o.item))
        icon.item = o.item
        kicker:SetText(stateName:upper())
        kicker:SetTextColor(stateColor[1], stateColor[2], stateColor[3])
        name:SetText(C.ItemName(o.item) .. T.Color(T.FADED, "  x" .. o.n))
        sub:SetText("Requested by " .. C.Name(o.who, roster) .. "  ·  " .. span(t - (o.ts or t)) .. " ago")
        layoutSteps(orderSteps(o))

        local line, myTurn
        if self.confirming then
            line, myTurn = T.Color(T.RED, withdrawWarning(o, roster)), true
        else
            line, myTurn = nextStep(o, roster)
        end
        nextText:SetText(line)
        if myTurn then
            banner:SetColorTexture(C.AMBER[1], C.AMBER[2], C.AMBER[3], 0.16)
        else
            banner:SetColorTexture(T.INK[1], T.INK[2], T.INK[3], 0.05)
        end

        crafterField:Set(o.cr and C.Name(o.cr, roster)
            or (o.to and (C.Name(o.to, roster) .. T.Color(T.FADED, " (asked)")) or T.Color(T.FADED, "Any guildmate")))
        matsField:Set(o.mode == "own" and "From the crafter" or "From the requester")
        tipField:Set((o.tip or 0) > 0 and (T.Coins(o.tip) .. (o.who == me and o.paid and T.Color(T.GREEN, "  paid") or ""))
            or T.Color(T.FADED, "None"))
        local got = state == "done" and o.n or o.got or 0
        deliveredField:SetShown(o.cr ~= nil and o.n > 1)
        deliveredField:Set(T.Color(got >= o.n and T.GREEN or got > 0 and C.AMBER or T.FADED, got .. " of " .. o.n))
        expiresField:SetShown(state == "open")
        expiresField:Set(span((o.ts or t) + O.OPEN_DAYS * 86400 - t))
        noteField:SetShown((o.note or "") ~= "")
        noteField:Set(o.note or "")
        local y = -150
        for _, f in ipairs(fields) do
            if f:IsShown() then
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", 18, y)
                y = y - f:GetHeight() - 2
            end
        end

        -- What I carry matters to whoever provides the materials, and to the crafter once they have them.
        local mine = (o.mode == "mats" and (o.who == me or (o.cr == me and state == "mats")))
            or (o.mode == "own" and (o.cr == me or O:CanAccept(o)))
        local active = O.IsActive(o)
        local entries = {}
        for _, m in ipairs(O:Needs(o)) do
            entries[#entries + 1] = { m.itemID, (mine and active) and C.HaveNeed(m.have or 0, m.need) or ("x" .. m.need) }
        end
        local crafts = O:Crafts(o)
        matHead:SetText("MATERIALS" .. (crafts ~= o.n and T.Color(T.FADED, "  " .. crafts .. " crafts") or ""))
        mats:Set(entries)

        for _, b in ipairs(buttons) do b:Hide() end
        if self.confirming then
            yes:Show()
            keep:Show()
        else
            if O:CanAccept(o) then
                accept:Show()
                decline:SetShown(o.to == me)
            end
            if (state == "accepted" or state == "mats") and (o.who == me or o.cr == me) then
                sent:SetShown(state == "accepted" and o.mode == "mats")
                complete:Show()
                release:SetShown(o.cr == me)
            end
            if o.who == me and active then
                modify:SetShown(O:CanModify(o))
                withdraw:Show()
            end
            -- Whom to talk to: the crafter for my order, the requester for theirs.
            self.whisperTo = o.who == me and (o.cr or o.to) or o.who
            if self.whisperTo and self.whisperTo ~= me then
                whisper:SetText("Whisper " .. C.First(self.whisperTo))
                fit(whisper, 90)
                whisper:Show()
            end
        end
        flow()
    end

    local function rows()
        local out = {}
        for _, o in ipairs(O:Rows(page.queue)) do
            local hay = (C.ItemName(o.item) .. " " .. o.who .. " " .. (o.cr or "")):lower()
            if hay:find(page.query, 1, true) then out[#out + 1] = o end
        end
        return out
    end
    function page:Refresh()
        C.Badge()
        filters:Select(self.queue)
        self.roster = D.Roster()
        local items = rows()
        count:SetText(C.Count(#items, "order", "orders"))
        list:SetItems(items, self.query ~= "" and "No orders match your search." or EMPTY[self.queue])
        if form:IsShown() then
            if self.order then list:Select(self.order.id) end
            if form:Refresh() then return end
        end
        local o = self.order and O:Get(self.order.id)
        if o then
            o = O:Current(o)
            list:Select(o.id)
        else
            o = items[1]
            list:Select(o and o.id)
        end
        self:ShowOrder(o)
    end
    function page:Repaint()
        list:Paint()
        if self.order and not form:IsShown() then self:ShowOrder(self.order) end
    end
    -- An order's ID: that order, in the list it belongs in.
    function page:Focus(id)
        local o = O:Get(id)
        if not o then
            craft:Print("That order is no longer listed.")
            return
        end
        o = O:Current(o)
        local me = O:MyKey()
        self.queue = o.who == me and "mine" or (o.cr == me or o.to == me) and "forme" or "guild"
        self.order, self.confirming, self.query = o, nil, ""
        if search:GetText() ~= "" then search:SetText("") end
        form:Hide()
        self:Refresh()
    end
    function page:Reset()
        self.order, self.confirming = nil, nil
        form:Hide()
    end
    return page
end

C.Register("orders", { label = "Orders", build = build })
