local _, board = ...
local T = board.Theme
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Bounties page
--
-- Left: the guild's bounties, filtered to the open ones, the player's own (posted or fulfilled) or
-- the fulfilled ones. Right: the chosen bounty as a wanted poster, crossed out once a kill
-- fulfilled it; or the form that posts one. Nothing here reaches outside the guild.
--
-- A fulfilled bounty stays listed after its poster closed it: the claim in the killer's ledger
-- still says what it was, and who has paid their part of it.
--
-- Guildmates can add gold to an open bounty (its pot). The poster shows where its target was last
-- seen, and a button puts that spot on the map.
----------------------------------------------------------------------
local FACTIONS = { Horde = "Interface\\TargetingFrame\\UI-PVP-Horde", Alliance = "Interface\\TargetingFrame\\UI-PVP-Alliance" }
local Page = {}

local function me() return board.Owner() end
-- "now", "12m", "5h", "2d".
local function compact(seconds)
    if seconds < 60 then return "now" end
    if seconds < 3600 then return math.floor(seconds / 60) .. "m" end
    if seconds < 86400 then return math.floor(seconds / 3600) .. "h" end
    return math.floor(seconds / 86400) .. "d"
end
-- Puts a waypoint at x, y (thousandths) on the map `m`, and opens the map there.
function T.ShowOnMap(m, x, y)
    if type(m) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local ok, point = pcall(UiMapPoint.CreateFromCoordinates, m, x / 1000, y / 1000)
        if ok and point and pcall(C_Map.SetUserWaypoint, point) and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
    end
    if OpenWorldMap then pcall(OpenWorldMap, m) end
end
local function first(name) return (name or ""):match("^(%S+)") or "" end
function T.Whisper(name)
    if type(name) ~= "string" or name == "" then return end
    local target = name:gsub(" ", "-", 1)
    if ChatFrame_SendTell then
        ChatFrame_SendTell(target)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat("/w " .. target .. " ")
    end
end

-- Every bounty the board shows: { author, key, post, claim, gone = the post is closed }.
function Page.Collect(filter)
    local items, seen = {}, {}
    for _, b in ipairs(board.Hunt.Bounties()) do
        if not seen[b.key] then
            seen[b.key] = true
            items[#items + 1] = b
        end
    end
    for key, item in pairs(board.Ledger.Claimed()) do
        -- A claim kept from when other guilds' bounties were on the board stays off it.
        if not seen[key] and not item.claim.g then
            local c = item.claim
            items[#items + 1] = { author = c.p, key = key, claim = item, gone = true,
                post = { target = c.t, time = c.pt, copper = c.c, class = c.cl or "", reason = c.r or "", mode = c.m,
                    race = c.ra, sex = c.sx } }
        end
    end
    local out, self = {}, me()
    for _, b in ipairs(items) do
        local mine = b.author == self or (b.claim and b.claim.author == self)
        local wanted = (filter == "open" and not b.claim) or (filter == "mine" and mine) or (filter == "done" and b.claim)
        if wanted then out[#out + 1] = b end
    end
    local function when(b) return b.claim and b.claim.claim.at or b.post.time end
    table.sort(out, function(a, b)
        if when(a) ~= when(b) then return when(a) > when(b) end
        return a.author < b.author
    end)
    return out
end

local function build(left, right)
    local page = { filter = "open" }
    local list, filters
    ------------------------------------------------------------------
    -- The list
    ------------------------------------------------------------------
    local heading = T.Text(left, 22, T.RED, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText("Bounties")
    local post = T.Button(left, "Post a bounty", 120, function() page:Compose() end)
    post:SetPoint("TOPRIGHT", -14, -14)
    filters = T.Filters(left, { { "open", "Open" }, { "mine", "Mine" }, { "done", "Fulfilled" } }, function(key)
        page.filter = key
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -72)
    rule:SetPoint("TOPRIGHT", -12, -72)

    list = T.List(left, 44, function(r)
        r.portrait = T.Portrait(r, 34)
        r.portrait:SetPoint("LEFT", 8, 0)
        r.name = T.Text(r, 13, T.INK)
        r.name:SetPoint("TOPLEFT", 50, -7)
        r.name:SetPoint("RIGHT", -70, 0)
        r.sub = T.Text(r, 10, T.FADED)
        r.sub:SetPoint("TOPLEFT", 50, -25)
        r.sub:SetPoint("RIGHT", -8, 0)
        r.reward = T.Text(r, 12, T.INK)
        r.reward:SetPoint("TOPRIGHT", -8, -8)
        r.reward:SetJustifyH("RIGHT")
    end, function(r, b)
        local p, claim = b.post, b.claim
        r.portrait:Set(p.class, claim ~= nil, nil, { name = p.target, race = p.race, sex = p.sex })
        r.name:SetText(p.target .. (p.class ~= "" and T.Color(T.FADED, "  " .. p.class) or ""))
        r.reward:SetText(T.Short(claim and board.Ledger.ClaimTotal(claim.claim) or board.Hunt.Total(b)))
        if claim then
            r.sub:SetText("Fulfilled by " .. claim.author .. "  ·  " .. T.Ago(claim.claim.at))
        else
            r.sub:SetText((board.modes[p.mode] or "") .. "  ·  by " .. b.author .. "  ·  " .. T.Ago(p.time))
        end
    end, function(b) return b.key end, function(b) page:ShowBounty(b) end)
    list.scroll:SetPoint("TOPLEFT", 6, -78)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    page.list = list

    ------------------------------------------------------------------
    -- The poster
    ------------------------------------------------------------------
    local none = CreateFrame("Frame", nil, right)
    none:SetAllPoints()
    local ghost = none:CreateTexture(nil, "ARTWORK")
    ghost:SetTexture(T.SKULL)
    ghost:SetSize(96, 96)
    ghost:SetPoint("CENTER", 0, 30)
    ghost:SetVertexColor(0.45, 0.32, 0.2, 0.35)
    local hint = T.Text(none, 13, T.FADED)
    hint:SetPoint("TOP", ghost, "BOTTOM", 0, -10)
    hint:SetText("Choose a bounty to see its poster.")

    local detail = CreateFrame("Frame", nil, right)
    detail:SetAllPoints()
    local splat = detail:CreateTexture(nil, "BORDER")
    splat:SetTexture(T.SPLAT)
    splat:SetSize(160, 160)
    splat:SetPoint("BOTTOMRIGHT", -4, 30)
    splat:SetAlpha(0.30)
    local portrait = T.Portrait(detail, 64)
    portrait:SetPoint("TOPLEFT", 16, -12)
    local kicker = T.Text(detail, 13, T.RED, true)
    kicker:SetPoint("TOPLEFT", 92, -16)
    kicker:SetPoint("RIGHT", -64, 0)
    local name = T.Text(detail, 22, T.INK, true)
    name:SetPoint("TOPLEFT", 92, -33)
    name:SetPoint("RIGHT", -64, 0)
    local sub = T.Text(detail, 11, T.FADED)
    sub:SetPoint("TOPLEFT", 92, -60)
    sub:SetPoint("RIGHT", -16, 0)
    local emblem = detail:CreateTexture(nil, "ARTWORK")
    emblem:SetSize(40, 40)
    emblem:SetPoint("TOPRIGHT", -12, -12)
    emblem:SetTexCoord(0, 0.62, 0, 0.62)
    local stats = T.Stats(detail, 4, 370)
    stats:SetPoint("TOPLEFT", 18, -88)
    local orderHead = T.Section(detail, "The order")
    local postedBy = T.Field(detail, "Posted by", 84, 360)
    local why = T.Field(detail, "Why", 84, 360)
    local pot = T.Field(detail, "Added by", 84, 360)
    local seen = T.Field(detail, "Last seen", 84, 360)
    local doneHead = T.Section(detail, "Fulfilled")
    local by = T.Field(detail, "By", 84, 360)
    local settle = T.Field(detail, "Payments", 84, 360)

    -- The buttons along the bottom, left to right, those shown.
    local buttons = {}
    local function button(caption, width, click)
        local b = T.Button(detail, caption, width, click)
        b.flowWidth = width
        buttons[#buttons + 1] = b
        return b
    end
    local withdraw = button("Withdraw", 84, function()
        if page.bounty then board:Withdraw(page.bounty.post) end
    end)
    local adding
    local addGold = button("Add gold", 84, function()
        adding:Show()
        adding.gold:SetText("")
        adding.gold:SetFocus()
        for _, b in ipairs(buttons) do b:Hide() end
    end)
    local takeBack = button("Take back", 84, function()
        if page.bounty then board.Ledger.Unback(page.bounty.key) end
    end)
    local map = button("Map", 56, function()
        local s = page.seen
        if s then T.ShowOnMap(s.m, s.x, s.y) end
    end)
    local markPaid = button("Mark paid", 90, function()
        local pay = page.toPay
        if pay then board.Ledger.MarkPaid(pay.key, pay.killer) end
    end)
    local gotIt = button("Got it", 110, function()
        local pay = page.toConfirm
        if pay then board.Ledger.MarkGot(pay.key, pay.payer) end
    end)
    local whisper = button("Whisper", 110, function()
        if page.whisperTo then T.Whisper(page.whisperTo) end
    end)
    -- A button as wide as its caption needs, `least` at the narrowest.
    local function fit(b, least)
        local fs = b.GetFontString and b:GetFontString()
        local w = fs and fs.GetStringWidth and fs:GetStringWidth()
        local width = type(w) == "number" and math.max(least, math.ceil(w) + 24) or least
        b:SetWidth(width)
        b.flowWidth = width
    end
    -- Lays the shown buttons out left to right; those that do not fit go on a row of their own,
    -- the last row along the bottom.
    local ROW, MARGIN, SPACE = 26, 18, 6
    local function flow()
        local room = (detail:GetWidth() or 0) > 0 and detail:GetWidth() - MARGIN or 390 - MARGIN
        local rows, row, x = {}, {}, MARGIN
        for _, b in ipairs(buttons) do
            if b:IsShown() then
                if #row > 0 and x + b.flowWidth > room then
                    rows[#rows + 1], row, x = row, {}, MARGIN
                end
                row[#row + 1] = { b, x }
                x = x + b.flowWidth + SPACE
            end
        end
        if #row > 0 then rows[#rows + 1] = row end
        for i, r in ipairs(rows) do
            for _, placed in ipairs(r) do
                placed[1]:ClearAllPoints()
                placed[1]:SetPoint("BOTTOMLEFT", placed[2], 14 + (#rows - i) * ROW)
            end
        end
        page.buttonRows = #rows
    end

    -- Adding gold: a gold box in place of the buttons.
    adding = CreateFrame("Frame", nil, detail)
    adding:SetSize(370, 24)
    adding:SetPoint("BOTTOMLEFT", 18, 14)
    adding:Hide()
    local addLabel = T.Text(adding, 11, T.FADED)
    addLabel:SetPoint("LEFT", 0, 0)
    addLabel:SetText("ADD")
    adding.gold = T.Edit(adding, 50, 4, true)
    adding.gold:SetPoint("LEFT", addLabel, "RIGHT", 10, 0)
    local goldIcon = adding:CreateTexture(nil, "ARTWORK")
    goldIcon:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    goldIcon:SetSize(13, 13)
    goldIcon:SetPoint("LEFT", adding.gold, "RIGHT", 3, 0)
    local addStatus = T.Text(adding, 11, T.RED)
    local function closeAdding()
        adding:Hide()
        addStatus:SetText("")
        if page.bounty then page:ShowBounty(page.bounty) end
    end
    local addIt = T.Button(adding, "Add", 56, function()
        local err = page.bounty and board.Ledger.Back(page.bounty.key, adding.gold:GetNumber() * 10000)
        if err then addStatus:SetText(err) else closeAdding() end
    end)
    addIt:SetPoint("LEFT", goldIcon, "RIGHT", 10, 0)
    local addCancel = T.Button(adding, "Cancel", 70, closeAdding)
    addCancel:SetPoint("LEFT", addIt, "RIGHT", 6, 0)
    addStatus:SetPoint("BOTTOMLEFT", adding, "TOPLEFT", 0, 6)
    adding.gold:SetScript("OnEnterPressed", function() addIt:Click() end)
    adding.gold:SetScript("OnEscapePressed", closeAdding)

    -- Stacks the visible lines from `y` down.
    local function stack(y, parts)
        for _, part in ipairs(parts) do
            if part:IsShown() then
                part:ClearAllPoints()
                part:SetPoint("TOPLEFT", 18, y)
                if part.rule then part.rule:SetPoint("LEFT", part, "RIGHT", 6, 0) end
                y = y - ((part.GetHeight and part:GetHeight() or 14) + (part.rule and 8 or 4))
            end
        end
    end

    -- "Name (5g), Name (2g)".
    local function parts(list)
        local out = {}
        for _, part in ipairs(list) do out[#out + 1] = part.n .. " (" .. T.Short(part.c) .. ")" end
        return table.concat(out, ", ")
    end

    function page:ShowBounty(b)
        if not (b and self.bounty and self.bounty.key == b.key) then adding:Hide() end
        self.bounty = b
        self.form:Hide()
        none:SetShown(b == nil)
        detail:SetShown(b ~= nil)
        if not b then return end
        local p, item = b.post, b.claim
        local c = item and item.claim
        local self_ = me()
        portrait:Set(p.class, c ~= nil, nil, { name = p.target, race = p.race, sex = p.sex })
        kicker:SetText(c and "FULFILLED" or "WANTED")
        name:SetText(p.target)
        local bits = {}
        for _, s in ipairs({ board.modes[p.mode] or false, p.faction or false, p.class ~= "" and p.class or false }) do
            if s then bits[#bits + 1] = s end
        end
        sub:SetText(table.concat(bits, "  ·  "))
        emblem:SetTexture(FACTIONS[p.faction])
        emblem:SetShown(FACTIONS[p.faction] ~= nil)
        local now = GetServerTime()
        local backers = c and (c.bk or {}) or board.Ledger.Pot(b.key)
        stats[1]:Set(T.Short(c and board.Ledger.ClaimTotal(c) or board.Hunt.Total(b)), "Reward")
        stats[2]:Set(compact(now - p.time), "Posted", "ago")
        if c then
            stats[3]:Set(compact(now - c.at), "Fulfilled", "ago", T.RED)
        else
            stats[3]:Set(compact(math.max(0, p.time + 7 * 86400 - now)), "Runs out", "from now")
        end
        local foe = board.PvP and board.PvP.Memory().foes[board.Norm(p.target)]
        stats[4]:Set(foe and (foe.k .. " – " .. foe.d) or "0 – 0", "You vs them", "kills – deaths")

        postedBy:Set(b.author .. (p.copper and p.copper > 0 and T.Color(T.FADED, "  (" .. T.Short(p.copper) .. ")") or ""))
        why:Set(p.reason ~= "" and p.reason or T.Color(T.FADED, "No reason given."))
        pot:SetShown(#backers > 0)
        if #backers > 0 then pot:Set(parts(backers)) end
        local open = not c and not b.gone
        local last = open and board.Ledger.LastSeen(b.key) or nil
        self.seen = last
        seen:SetShown(last ~= nil)
        if last then
            seen:Set((last.z or "Somewhere in the world") .. ", " .. T.Ago(last.at)
                .. T.Color(T.FADED, "  by " .. (last.by == self_ and "you" or last.by)))
        end
        doneHead:SetShown(c ~= nil)
        doneHead.rule:SetShown(c ~= nil)
        by:SetShown(c ~= nil)
        self.toPay, self.toConfirm = nil, nil
        local pays = c and board.Ledger.Payments(item) or {}
        settle:SetShown(#pays > 0)
        if c then
            by:Set(item.author .. ", " .. T.Ago(c.at) .. " in " .. (c.z or "the world"))
            local lines = {}
            for _, pay in ipairs(pays) do
                local state
                if pay.got then
                    state = T.Color(T.GREEN, "received")
                elseif pay.paid then
                    state = T.Color(T.BLUE, "sent, not yet confirmed")
                elseif pay.old then
                    -- From before payments were kept, or long settled: not asked after any more.
                    state = T.Color(T.FADED, "not marked")
                else
                    state = T.Color(T.RED, "not paid")
                end
                local payer = pay.payer == self_ and "You" or pay.payer
                lines[#lines + 1] = payer .. " " .. T.Short(pay.copper) .. "  ·  " .. state
                if pay.payer == self_ and not pay.paid and not pay.got then self.toPay = pay end
                if pay.killer == self_ and not pay.got then
                    -- Those who said they sent it come first.
                    if not self.toConfirm or (pay.paid and not self.toConfirm.paid) then self.toConfirm = pay end
                end
            end
            if #pays > 0 then settle:Set(table.concat(lines, "\n")) end
        end
        stack(-150, { orderHead, postedBy, why, pot, seen, doneHead, by, settle })

        local mine = b.author == self_
        local myBack = open and board.Ledger.MyBack(b.key)
        local editing = adding:IsShown()
        withdraw:SetShown(mine and open)
        addGold:SetShown(open and not mine)
        takeBack:SetShown(myBack ~= nil)
        map:SetShown(last ~= nil and last.m ~= nil and last.x ~= nil)
        markPaid:SetShown(self.toPay ~= nil)
        gotIt:SetShown(self.toConfirm ~= nil)
        if self.toConfirm then
            gotIt:SetText("Got " .. first(self.toConfirm.payer) .. "'s gold")
            fit(gotIt, 90)
        end
        -- Whom to talk to: the killer, if the player owes them; the next to pay, if the player is the
        -- killer; else the poster.
        if c then
            self.whisperTo = item.author == self_ and (self.toConfirm and self.toConfirm.payer or b.author) or item.author
        else
            self.whisperTo = b.author
        end
        whisper:SetShown(self.whisperTo ~= nil and self.whisperTo ~= self_)
        whisper:SetText("Whisper " .. first(self.whisperTo))
        fit(whisper, 90)
        if editing then
            for _, button in ipairs(buttons) do button:Hide() end
        end
        flow()
    end

    ------------------------------------------------------------------
    -- Posting
    ------------------------------------------------------------------
    local form = CreateFrame("Frame", nil, right)
    form:SetAllPoints()
    form:Hide()
    page.form = form
    local formHead = T.Text(form, 22, T.RED, true)
    formHead:SetPoint("TOPLEFT", 18, -12)
    formHead:SetText("Post a Bounty")
    local formNote = T.Para(form, 11, T.FADED, 370)
    formNote:SetPoint("TOPLEFT", 18, -40)
    formNote:SetText("Guildmates see it at once. A guildmate's kill in world PvP fulfills it, and you pay them the reward. Bounties run out after seven days.")
    local function caption(text, x, y)
        local fs = T.Text(form, 11, T.FADED)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetText(text:upper())
        return fs
    end
    caption("Target", 18, -78)
    local target = T.Edit(form, 200, 72)
    target:SetPoint("TOPLEFT", 24, -92)
    local status = T.Para(form, 11, T.RED, 370)
    status:SetPoint("TOPLEFT", 18, -296)
    local class, resolved, faction, factionButton
    local function setFaction(value)
        faction = value
        factionButton:SetText(value)
    end
    local function fill(info)
        target:SetText(info.name)
        resolved, class = info.name, info.class
        if info.faction == "Horde" or info.faction == "Alliance" then setFaction(info.faction) end
        status:SetText(class and T.Color(T.FADED, class) or "")
    end
    local function resolve()
        if target:GetText() ~= resolved then
            local info = board.MatchName(target:GetText())
            if info then fill(info) end
        end
    end
    target:SetScript("OnEditFocusLost", resolve)
    target:SetScript("OnTextChanged", function() resolved, class = nil, nil; status:SetText("") end)
    local use = T.Button(form, "Use target", 100, function()
        local info = board.ReadUnit("target")
        if info then fill(info) else status:SetText("Select a player first.") end
    end)
    use:SetPoint("LEFT", target, "RIGHT", 10, 0)
    caption("Faction", 18, -122)
    factionButton = T.Button(form, "", 100, function() setFaction(faction == "Horde" and "Alliance" or "Horde") end)
    factionButton:SetPoint("TOPLEFT", 18, -136)
    caption("Reward", 140, -122)
    local gold = T.Edit(form, 70, 8, true)
    gold:SetPoint("TOPLEFT", 146, -136)
    local silver = T.Edit(form, 30, 2, true)
    silver:SetPoint("LEFT", gold, "RIGHT", 22, 0)
    local copper = T.Edit(form, 30, 2, true)
    copper:SetPoint("LEFT", silver, "RIGHT", 22, 0)
    for _, pair in ipairs({ { gold, "Gold" }, { silver, "Silver" }, { copper, "Copper" } }) do
        local icon = form:CreateTexture(nil, "ARTWORK")
        icon:SetTexture("Interface\\MoneyFrame\\UI-" .. pair[2] .. "Icon")
        icon:SetSize(13, 13)
        icon:SetPoint("LEFT", pair[1], "RIGHT", 3, 0)
    end
    caption("Action", 18, -166)
    local kos, camp = T.Check(form, "Kill on sight"), T.Check(form, "Camp")
    kos:SetPoint("TOPLEFT", 14, -180)
    camp:SetPoint("TOPLEFT", 140, -180)
    caption("Reason (optional)", 18, -210)
    local reason = T.Edit(form, 360, 180)
    reason:SetPoint("TOPLEFT", 24, -224)
    local postButton = T.Button(form, "Post bounty", 110, function()
        resolve()
        local mode = kos:GetChecked() and (camp:GetChecked() and "both" or "kos") or (camp:GetChecked() and "camp")
        local amount = gold:GetNumber() * 10000 + silver:GetNumber() * 100 + copper:GetNumber()
        local err = board:Post(target:GetText(), amount, reason:GetText(), mode, faction, class)
        if err then
            status:SetText(err)
        else
            local own = (board.Records() or {})[me()]
            local newest = own and own.posts[1]
            page.filter = "open"
            page.bounty = newest and { key = board.Ledger.BountyKey(me(), newest.time, newest.target) } or nil
            list.selected = page.bounty and page.bounty.key
            form:Hide()
            page:Refresh()
        end
    end)
    postButton:SetPoint("TOPLEFT", 18, -264)
    local cancel = T.Button(form, "Cancel", 80, function() page:ShowBounty(page.bounty) end)
    cancel:SetPoint("LEFT", postButton, "RIGHT", 8, 0)
    page.post, page.postButton, page.target = post, postButton, target

    -- Opens the form, filled from `info` ({ name, class, faction }) when given.
    function page:Compose(info)
        none:Hide()
        detail:Hide()
        form:Show()
        for _, box in ipairs({ target, reason, gold, silver, copper }) do box:SetText("") end
        kos:SetChecked(true)
        camp:SetChecked(false)
        resolved, class = nil, nil
        setFaction(UnitFactionGroup("player") == "Alliance" and "Horde" or "Alliance")
        status:SetText("")
        if info then fill(info) end
        target:SetFocus()
    end

    function page:Refresh()
        filters:Select(self.filter)
        local items = Page.Collect(self.filter)
        local empty = self.filter == "open" and "No open bounties." or self.filter == "mine"
            and "You have no bounties, posted or fulfilled." or "No bounty was fulfilled yet."
        list:SetItems(items, empty)
        if form:IsShown() then return end
        local chosen = self.bounty and list:Find(self.bounty.key)
        self:ShowBounty(chosen)
        if not chosen then list:Select(nil) end
    end
    -- arg: a bounty's key, or { compose = { name, class, faction } }.
    function page:Focus(arg)
        if type(arg) == "table" and arg.compose then return self:Compose(arg.compose) end
        if type(arg) ~= "string" then return end
        for _, f in ipairs({ self.filter, "open", "done", "mine" }) do
            for _, b in ipairs(Page.Collect(f)) do
                if b.key == arg then
                    self.filter = f
                    self.bounty = b
                    list.selected = b.key
                    self:Refresh()
                    return
                end
            end
        end
    end
    return page
end

board.BountiesPage = Page
board.Window.Register("bounties", { label = "Bounties", build = build })
