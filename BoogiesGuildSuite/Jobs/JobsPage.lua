local _, board = ...
local T, craft = board.Theme, board.Crafting
local C, J = craft.Board, board.OddJobs
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Odd Jobs page
--
-- On the Orders board, beside the craft orders. Left: the guild's odd jobs (Jobs/OddJobs.lua):
-- the open ones, the player's own, those they signed up for, or the finished ones; of one kind or
-- all. Right: the chosen job, what it asks and pays, and who signed up, with the buttons that sign
-- up or leave, or, on the player's own, invite the helpers, take one off, change it, mark it done
-- or withdraw it; or the form that posts or changes a job.
----------------------------------------------------------------------
local FILTERS = { { "open", "Open" }, { "mine", "Mine" }, { "helping", "Helping" }, { "past", "Past" } }
local EMPTY = {
    open = "No open odd jobs. Post one to ask the guild for a hand.",
    mine = "You have not posted any odd jobs.",
    helping = "You have not signed up for any odd job.",
    past = "No odd jobs finished in the last " .. J.KEEP_DAYS .. " days.",
}
local STATES = {
    open = { "Open", T.BLUE }, full = { "Full", T.AMBER }, done = { "Done", T.GREEN },
    closed = { "Withdrawn", T.FADED }, expired = { "Expired", T.FADED },
}
local PLACES = { ["in"] = "helping", waiting = "waiting", off = "taken off" }

-- "Open", "Full", "Done", "Withdrawn" or "Expired", in its color.
local function stateOf(row)
    local key = row.state
    if key == "open" and row.helpers >= row.job.n then key = "full" end
    return STATES[key][1], STATES[key][2]
end
local function kinds()
    local out = { { false, "All kinds" } }
    for _, k in ipairs(J.KINDS) do out[#out + 1] = { k.key, k.label } end
    return out
end
-- The name to invite or whisper: "First-Surname".
local function target(key) return (key:gsub(" ", "-", 1)) end

local function build(left, right)
    local page = { filter = "open", kind = false }
    local list, none, card, form, helpers, buttons

    ------------------------------------------------------------------
    -- The jobs
    ------------------------------------------------------------------
    local _, count = C.Heading(left, "Odd Jobs")
    local filters = T.Filters(left, FILTERS, function(key)
        page.filter = key
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local kindMenu = C.Menu(left, 150, kinds, function() return page.kind end, function(v)
        page.kind = v
        page:Refresh()
    end)
    kindMenu:SetPoint("TOPLEFT", 18, -70)
    local post = T.Button(left, "Post a job", 110, function() page:Compose() end)
    post:SetPoint("TOPRIGHT", -16, -72)
    page.post = post
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -98)
    rule:SetPoint("TOPRIGHT", -12, -98)

    list = T.List(left, 40, function(r)
        r.icon = C.Icon(r, 28)
        r.icon:SetPoint("LEFT", 8, 0)
        r.need = T.Text(r, 12, T.INK)
        r.need:SetPoint("TOPRIGHT", -8, -6)
        r.need:SetJustifyH("RIGHT")
        r.pay = T.Text(r, 10, T.FADED)
        r.pay:SetPoint("TOPRIGHT", -8, -22)
        r.pay:SetJustifyH("RIGHT")
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("TOPLEFT", 44, -6)
        r.name:SetPoint("RIGHT", -64, 0)
        r.sub = T.Text(r, 10, T.FADED)
        r.sub:SetPoint("TOPLEFT", 44, -22)
        r.sub:SetPoint("RIGHT", -64, 0)
    end, function(r, row)
        local job = row.job
        r.icon:Set(J.Kind(job.k).icon)
        r.name:SetText(job.t)
        local bits = { C.Name(row.author, page.roster) }
        if job.w ~= "" then bits[#bits + 1] = job.w end
        if row.state == "open" then
            bits[#bits + 1] = T.Ago(job.at)
            local full = row.helpers >= job.n
            r.need:SetText(T.Color(full and T.GREEN or T.INK, row.helpers .. "/" .. job.n))
        else
            local label, color = stateOf(row)
            r.need:SetText(T.Color(color, label))
        end
        r.sub:SetText(table.concat(bits, "  ·  "))
        r.pay:SetText(job.g > 0 and T.Short(job.g) or (job.r ~= "" and "reward" or ""))
    end, function(row) return row.key end, function(row)
        form:Hide()
        page.key, page.helper = row.key, nil
        page:ShowJob(row)
    end)
    list.scroll:SetPoint("TOPLEFT", 6, -102)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    page.list = list

    ------------------------------------------------------------------
    -- One job
    ------------------------------------------------------------------
    none = C.Hint(right, "Choose an odd job to see what it asks, or post one of your own.")
    card = CreateFrame("Frame", nil, right)
    card:SetAllPoints()
    local icon = C.Icon(card, 48)
    icon:SetPoint("TOPLEFT", 18, -16)
    local kicker = T.Text(card, 13, T.RED, true)
    kicker:SetPoint("TOPLEFT", 78, -14)
    kicker:SetPoint("RIGHT", -104, 0)
    local title = T.Text(card, 20, T.INK, true)
    title:SetPoint("TOPLEFT", 78, -31)
    title:SetPoint("RIGHT", -16, 0)
    local sub = T.Text(card, 11, T.FADED)
    sub:SetPoint("TOPLEFT", 78, -56)
    sub:SetPoint("RIGHT", -16, 0)
    local whisper = T.Button(card, "Whisper", 84, function()
        if page.row and T.Whisper then T.Whisper(page.row.author) end
    end)
    whisper:SetPoint("TOPRIGHT", -14, -14)
    local stats = T.Stats(card, 3, 370)
    stats:SetPoint("TOPLEFT", 18, -78)
    local jobHead = T.Section(card, "The job")
    jobHead:SetPoint("TOPLEFT", 18, -140)
    local where = T.Field(card, "Where", 64, 366)
    where:SetPoint("TOPLEFT", 18, -158)
    local reward = T.Field(card, "Reward", 64, 366)
    reward:SetPoint("TOPLEFT", where, "BOTTOMLEFT", 0, -2)
    local details = T.Para(card, 12, T.INK, 366)
    details:SetPoint("TOPLEFT", reward, "BOTTOMLEFT", 0, -6)
    local helperHead = T.Section(card, "Helpers")
    helperHead:SetPoint("TOPLEFT", details, "BOTTOMLEFT", 0, -12)
    local status = T.Para(card, 11, T.RED, 366)
    page.status = status

    helpers = T.List(card, 26, function(r)
        r.portrait = T.Portrait(r, 22)
        r.portrait:SetPoint("LEFT", 6, 0)
        r.place = T.Text(r, 10, T.FADED)
        r.place:SetPoint("RIGHT", -8, 0)
        r.place:SetJustifyH("RIGHT")
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("LEFT", 34, 0)
        r.name:SetPoint("RIGHT", r.place, "LEFT", -8, 0)
    end, function(r, h)
        local w = page.roster and page.roster[h.key]
        r.portrait:Set(w and w.class, false, nil, w and w.name or h.key)
        r.name:SetText(C.Name(h.key, page.roster))
        local place = PLACES[h.state]
        if h.state == "in" and page.row and page.row.state ~= "open" then place = "helped" end
        local color = h.state == "in" and T.GREEN or h.state == "off" and T.RED or T.FADED
        r.place:SetText(T.Color(color, place) .. T.Color(T.FADED, "  ·  " .. T.Ago(h.at)))
    end, function(h) return h.key end, function(h)
        page.helper = h.key
        page:Buttons()
    end)
    helpers.scroll:SetPoint("TOPLEFT", helperHead, "BOTTOMLEFT", -6, -4)
    page.helpers = helpers

    -- What the player may do here.
    local add, flow = C.ButtonRow(card)
    buttons = {}
    local function act(ok, err)
        status:SetText(ok and "" or (err or ""))
        page:Refresh()
    end
    buttons.signUp = add("Sign up", 90, function() act(J.SignUp(page.key)) end)
    buttons.leave = add("Leave job", 96, function() act(J.Leave(page.key)) end)
    buttons.invite = add("Invite helpers", 116, function()
        local invite = C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit
        local n = 0
        for _, h in ipairs((J.Helpers(page.row.author, page.row.job))) do
            local w = page.roster and page.roster[h.key]
            if h.state == "in" and w and w.online and invite then
                pcall(invite, target(h.key))
                n = n + 1
            end
        end
        status:SetText(n == 0 and "None of your helpers is online." or "")
    end)
    buttons.done = add("Mark done", 96, function() act(J.Done(page.row.job.id)) end)
    buttons.change = add("Change", 80, function()
        card:Hide()
        form:Edit(page.row)
    end)
    buttons.takeOff = add("Take off", 84, function()
        local who = page.helper
        page.helper = nil
        act(J.TakeOff(page.row.job.id, who))
    end)
    buttons.withdraw = add("Withdraw", 88, function() act(J.Withdraw(page.row.job.id)) end)
    page.buttons = buttons

    -- Shows the buttons that apply, and fits the helpers between the section and them.
    function page:Buttons()
        local row = self.row
        if not row then return end
        local mine, open = row.author == board.Owner(), row.state == "open"
        local place = J.MyPlace(row.key)
        buttons.signUp:SetShown(not mine and open and not J.Signed(row.key) and not row.job.x[board.Owner()])
        buttons.leave:SetShown(not mine and J.Signed(row.key) and open)
        local anyone = false
        for _, h in ipairs((J.Helpers(row.author, row.job))) do if h.state == "in" then anyone = true end end
        buttons.invite:SetShown(mine and open and anyone)
        buttons.done:SetShown(mine and open)
        buttons.change:SetShown(mine and open)
        local chosen = self.helper and helpers:Find(self.helper)
        buttons.takeOff:SetShown(mine and open and chosen ~= nil and chosen.state ~= "off")
        buttons.withdraw:SetShown(mine and open)
        whisper:SetShown(not mine)
        local rows = flow()
        local bottom = 14 + rows * 26
        status:ClearAllPoints()
        status:SetPoint("BOTTOMLEFT", 18, bottom + 4)
        helpers.scroll:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -30, bottom + 22)
        if place == "off" and status:GetText() == "" then
            status:SetText(J.Name(row.author) .. " took you off this job.")
        end
    end

    function page:ShowJob(row)
        self.row = row
        none:SetShown(row == nil)
        card:SetShown(row ~= nil and not form:IsShown())
        if not row then return end
        local job, kind = row.job, J.Kind(row.job.k)
        icon:Set(kind.icon)
        kicker:SetText(kind.label:upper())
        title:SetText(job.t)
        local label, color = stateOf(row)
        sub:SetText("Posted by " .. C.Name(row.author, self.roster) .. "  ·  " .. T.Ago(job.at) .. "  ·  " .. T.Color(color, label))
        stats[1]:Set(row.helpers .. "/" .. job.n, "Helpers", row.state == "open" and "signed up" or "helped",
            row.helpers >= job.n and T.GREEN or nil)
        stats[2]:Set(job.g > 0 and T.Short(job.g) or "-", "Gold", job.g > 0 and "for each helper" or "none offered")
        if row.state == "open" then
            stats[3]:Set((T.In(job.at + J.OPEN_DAYS * 86400 - GetServerTime()):gsub("^in ", "")), "Runs out", "unless done")
        else
            stats[3]:Set((T.Ago(job.e or job.at):gsub(" ago$", "")), label, "ago")
        end
        where:Set(job.w ~= "" and job.w or T.Color(T.FADED, "Anywhere"))
        reward:Set(J.Reward(job) or T.Color(T.FADED, "None named"))
        details:SetText(job.d ~= "" and job.d or T.Color(T.FADED, "No details given."))
        local list = J.Helpers(row.author, job)
        helpers:SetItems(list, row.state == "open" and "Nobody has signed up yet." or "Nobody helped.")
        if not helpers:Select(self.helper) then self.helper = nil end
        self:Buttons()
    end

    ------------------------------------------------------------------
    -- The form
    ------------------------------------------------------------------
    form = { frame = CreateFrame("Frame", nil, right) }
    local f = form.frame
    f:SetAllPoints()
    f:Hide()
    local editing, kind, need
    local head = T.Text(f, 22, T.RED, true)
    head:SetPoint("TOPLEFT", 18, -12)
    local about = T.Para(f, 11, T.FADED, 366)
    about:SetPoint("TOPLEFT", 18, -40)
    local function caption(s, x, y)
        local fs = T.Text(f, 11, T.FADED)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetText(s:upper())
        return fs
    end
    caption("Kind", 18, -92)
    local kindPick = C.Menu(f, 150, function()
        local out = {}
        for _, k in ipairs(J.KINDS) do out[#out + 1] = { k.key, k.label } end
        return out
    end, function() return kind end, function(v) kind = v end)
    kindPick:SetPoint("TOPLEFT", 14, -104)
    caption("Helpers", 182, -92)
    local needPick = C.Menu(f, 64, function()
        local out = {}
        for n = 1, J.MAX_HELPERS do out[#out + 1] = { n, tostring(n) } end
        return out
    end, function() return need end, function(v) need = v end)
    needPick:SetPoint("TOPLEFT", 178, -104)
    caption("What is the job?", 18, -136)
    local titleBox = T.Edit(f, 360, J.TITLE_MAX)
    titleBox:SetPoint("TOPLEFT", 24, -150)
    caption("Where", 18, -178)
    local whereBox = T.Edit(f, 170, J.WHERE_MAX)
    whereBox:SetPoint("TOPLEFT", 24, -192)
    caption("Gold for each helper", 210, -178)
    local goldBox = T.Edit(f, 70, 6, true)
    goldBox:SetPoint("TOPLEFT", 216, -192)
    local coin = f:CreateTexture(nil, "ARTWORK")
    coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    coin:SetSize(13, 13)
    coin:SetPoint("LEFT", goldBox, "RIGHT", 4, 0)
    caption("Details", 18, -220)
    local detailBox = T.Edit(f, 360, J.DETAILS_MAX)
    detailBox:SetPoint("TOPLEFT", 24, -234)
    caption("Reward in words", 18, -262)
    local rewardBox = T.Edit(f, 360, J.REWARD_MAX)
    rewardBox:SetPoint("TOPLEFT", 24, -276)
    local formStatus = T.Para(f, 11, T.RED, 366)
    formStatus:SetPoint("BOTTOMLEFT", 18, 42)
    form.title, form.where, form.gold, form.details, form.reward = titleBox, whereBox, goldBox, detailBox, rewardBox
    form.status = formStatus

    local function values()
        return { k = kind, n = need, t = titleBox:GetText(), w = whereBox:GetText(), d = detailBox:GetText(),
            r = rewardBox:GetText(), g = (tonumber(goldBox:GetText()) or 0) * 10000 }
    end
    local save = T.Button(f, "Post job", 110, function()
        if editing then
            local ok, err = J.Change(editing.job.id, values())
            if not ok then formStatus:SetText(err) return end
            f:Hide()
            page:Focus(editing.key)
        else
            local key, err = J.Post(values())
            if not key then formStatus:SetText(err) return end
            f:Hide()
            page:Focus(key)
        end
    end)
    save:SetPoint("BOTTOMLEFT", 18, 14)
    form.save = save
    local cancel = T.Button(f, "Cancel", 110, function()
        f:Hide()
        page:Refresh()
    end)
    cancel:SetPoint("LEFT", save, "RIGHT", 6, 0)

    local function open(job)
        kind, need = job and job.k or "grind", job and job.n or 1
        titleBox:SetText(job and job.t or "")
        whereBox:SetText(job and job.w or "")
        goldBox:SetText(job and job.g > 0 and tostring(math.floor(job.g / 10000)) or "")
        detailBox:SetText(job and job.d or "")
        rewardBox:SetText(job and job.r or "")
        formStatus:SetText("")
        kindPick:Update()
        needPick:Update()
        none:Hide()
        card:Hide()
        f:Show()
    end
    function form:Post()
        editing = nil
        head:SetText("Post an Odd Job")
        about:SetText("Ask the guild for a hand: farming mobs for materials, a dungeon run for a quest or an item, "
            .. "an escort. Guildmates see it at once and sign up. It runs out after " .. J.OPEN_DAYS .. " days.")
        save:SetText("Post job")
        cancel:SetText("Cancel")
        open(nil)
    end
    function form:Edit(row)
        editing = row
        head:SetText("Change Your Job")
        about:SetText("Those signed up stay signed up. They see the change as soon as you save.")
        save:SetText("Save changes")
        cancel:SetText("Keep as it is")
        open(row.job)
    end
    function form:IsShown() return f:IsShown() end
    function form:Hide() f:Hide() end
    page.form = form

    ------------------------------------------------------------------
    -- Keeping it current
    ------------------------------------------------------------------
    function page:Compose()
        self.key, self.row = nil, nil
        list:Select(nil)
        form:Post()
    end
    function page:Refresh()
        filters:Select(self.filter)
        kindMenu:Update()
        self.roster = craft.ProfDirectory.Roster()
        post:SetEnabled(board.GuildID and board.GuildID() ~= nil)
        local rows = J.Rows(self.filter, self.kind or nil)
        count:SetText(C.Count(#rows, "job", "jobs"))
        local empty = EMPTY[self.filter]
        if self.kind then empty = "No " .. J.Kind(self.kind).label:lower() .. " jobs here." end
        list:SetItems(rows, empty)
        if form:IsShown() then
            -- A job under change that ended meanwhile shows as it is.
            if not (editing and not J.IsOpen(editing.job)) then return end
            form:Hide()
        end
        local chosen = self.key and list:Select(self.key)
        if not chosen then
            chosen = rows[1]
            self.key, self.helper = chosen and chosen.key, nil
            list:Select(self.key)
        end
        self:ShowJob(chosen)
    end
    -- Opens on job `key` (from a chat link or a banner), on the list that holds it.
    function page:Focus(key)
        local author, job = J.Find(key)
        if not job then
            craft:Print("That odd job is no longer listed.")
            return
        end
        local state = J.StateOf(job)
        self.filter = author == board.Owner() and "mine" or state == "open" and "open"
            or J.Signed(key) and "helping" or "past"
        self.kind, self.key, self.helper = false, key, nil
        form:Hide()
        self:Refresh()
    end
    function page:Repaint()
        list:Paint()
        helpers:Paint()
    end
    function page:Reset()
        self.key, self.row, self.helper = nil, nil, nil
        form:Hide()
    end
    return page
end

C.Register("jobs", { label = "Odd Jobs", build = build })

-- Jobs changed: the page follows, when it is in sight.
J.uiRefresh = function()
    if C:IsVisible() and C.Current() == "jobs" then C:Refresh() end
end
-- Opens one job, from its banner or its chat link.
function board.ShowJob(key)
    C.Open("jobs", key)
end
