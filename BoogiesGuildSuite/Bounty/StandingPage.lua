local _, board = ...
local T = board.Theme
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Shame and Kudos pages
--
-- The guild's lists of players of its own faction: shamed for something bad, or given kudos for
-- something good, each with the reason and who said it (Ledger.lua keeps them). A guildmate who
-- groups with someone on either list gets a chat message (Hunt.lua). Left: every note, or only
-- the player's own. Right: one note, with the others on the same player; or the form adding one.
----------------------------------------------------------------------
local KINDS = {
    shame = { label = "Shame", heading = "Shame", add = "Shame a player", verb = "Shamed by", tag = "SHAMED",
        color = T.RED, form = "Put to Shame", button = "Add to shame list",
        about = "Name a player of your faction and say what they did. Guildmates who group with them get a chat message with your reason." },
    kudos = { label = "Kudos", heading = "Kudos", add = "Give kudos", verb = "Kudos from", tag = "KUDOS",
        color = T.GREEN, form = "Give Kudos", button = "Add to kudos list",
        about = "Name a player of your faction and say what they did well. Guildmates who group with them get a chat message with your reason." },
}

local function build(kind, left, right)
    local K = KINDS[kind]
    local page = { filter = "all" }
    local heading = T.Text(left, 22, K.color, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText(K.heading)
    local add = T.Button(left, K.add, 120, function() page:Compose() end)
    add:SetPoint("TOPRIGHT", -14, -14)
    local filters = T.Filters(left, { { "all", "All" }, { "mine", "Mine" } }, function(key)
        page.filter = key
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -72)
    rule:SetPoint("TOPRIGHT", -12, -72)

    local list = T.List(left, 44, function(r)
        r.portrait = T.Portrait(r, 32)
        r.portrait:SetPoint("LEFT", 8, 0)
        r.name = T.Text(r, 13, T.INK)
        r.name:SetPoint("TOPLEFT", 50, -6)
        r.name:SetPoint("RIGHT", -8, 0)
        r.sub = T.Text(r, 10, T.FADED)
        r.sub:SetPoint("TOPLEFT", 50, -24)
        r.sub:SetPoint("RIGHT", -8, 0)
    end, function(r, item)
        r.portrait:Set(item.note.cl, false, kind == "kudos" and { 0.55, 0.85, 0.45 } or nil,
            { name = item.note.n, race = item.note.ra, sex = item.note.sx })
        r.name:SetText(item.note.n)
        r.sub:SetText("\"" .. item.note.r .. "\"  ·  " .. item.author .. ", " .. T.Ago(item.note.at))
    end, function(item) return item.author .. "~" .. item.note.at .. "~" .. board.Norm(item.note.n) end,
    function(item) page:ShowNote(item) end)
    list.scroll:SetPoint("TOPLEFT", 6, -78)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    local function keyOf(item) return item.author .. "~" .. item.note.at .. "~" .. board.Norm(item.note.n) end

    ------------------------------------------------------------------
    -- One note
    ------------------------------------------------------------------
    local none = CreateFrame("Frame", nil, right)
    none:SetAllPoints()
    local hint = T.Para(none, 13, T.FADED, 330)
    hint:SetPoint("CENTER", 0, 20)
    hint:SetJustifyH("CENTER")
    hint:SetText(K.about)

    local card = CreateFrame("Frame", nil, right)
    card:SetAllPoints()
    local portrait = T.Portrait(card, 64)
    portrait:SetPoint("TOPLEFT", 16, -12)
    local kicker = T.Text(card, 13, K.color, true)
    kicker:SetPoint("TOPLEFT", 92, -16)
    kicker:SetText(K.tag)
    local name = T.Text(card, 22, T.INK, true)
    name:SetPoint("TOPLEFT", 92, -33)
    name:SetPoint("RIGHT", -16, 0)
    local sub = T.Text(card, 11, T.FADED)
    sub:SetPoint("TOPLEFT", 92, -60)
    local why = T.Section(card, "Why")
    why:SetPoint("TOPLEFT", 18, -96)
    local quote = T.Para(card, 15, T.INK, 360)
    quote:SetFont(T.HEAD, 15, "")
    quote:SetPoint("TOPLEFT", 18, -116)
    local signed = T.Text(card, 11, T.FADED)
    signed:SetPoint("TOPLEFT", quote, "BOTTOMLEFT", 0, -8)
    local others = T.Section(card, "Also on the list by")
    local otherText = T.Para(card, 11, T.INK, 360)
    local remove = T.Button(card, "Remove", 100, function()
        if page.note and page.note.author == board.Owner() then
            board.Ledger.RemoveNote(kind, page.note.note)
            page.note = nil
            page:Refresh()
        end
    end)
    remove:SetPoint("BOTTOMLEFT", 18, 14)
    local whisper = T.Button(card, "Whisper", 150, function()
        if page.note then T.Whisper(page.note.author) end
    end)
    whisper:SetPoint("BOTTOMLEFT", 18, 14)

    function page:ShowNote(item)
        self.note = item
        self.form:Hide()
        none:SetShown(item == nil)
        card:SetShown(item ~= nil)
        if not item then return end
        local n = item.note
        portrait:Set(n.cl, false, kind == "kudos" and { 0.55, 0.85, 0.45 } or nil, { name = n.n, race = n.ra, sex = n.sx })
        name:SetText(n.n)
        sub:SetText(n.cl or "")
        quote:SetText("\"" .. n.r .. "\"")
        signed:SetText("— " .. item.author .. ", " .. T.Ago(n.at))
        local more = {}
        for _, other in ipairs(board.Ledger.Notes(kind)) do
            if board.Norm(other.note.n) == board.Norm(n.n) and other.author ~= item.author then
                more[#more + 1] = other.author .. ": \"" .. other.note.r .. "\""
            end
        end
        others:SetShown(#more > 0)
        others.rule:SetShown(#more > 0)
        otherText:SetShown(#more > 0)
        others:ClearAllPoints()
        others:SetPoint("TOPLEFT", signed, "BOTTOMLEFT", 0, -18)
        otherText:ClearAllPoints()
        otherText:SetPoint("TOPLEFT", others, "BOTTOMLEFT", 0, -6)
        otherText:SetText(table.concat(more, "\n"))
        local mine = item.author == board.Owner()
        remove:SetShown(mine)
        whisper:SetShown(not mine)
        whisper:SetText("Whisper " .. (item.author:match("^(%S+)") or item.author))
    end

    ------------------------------------------------------------------
    -- Adding one
    ------------------------------------------------------------------
    local form = CreateFrame("Frame", nil, right)
    form:SetAllPoints()
    form:Hide()
    page.form = form
    local formHead = T.Text(form, 22, K.color, true)
    formHead:SetPoint("TOPLEFT", 18, -12)
    formHead:SetText(K.form)
    local formNote = T.Para(form, 11, T.FADED, 370)
    formNote:SetPoint("TOPLEFT", 18, -40)
    formNote:SetText(K.about)
    local function caption(text, y)
        local fs = T.Text(form, 11, T.FADED)
        fs:SetPoint("TOPLEFT", 18, y)
        fs:SetText(text:upper())
    end
    caption("Player", -88)
    local target = T.Edit(form, 200, 72)
    target:SetPoint("TOPLEFT", 24, -102)
    local status = T.Para(form, 11, T.RED, 370)
    status:SetPoint("TOPLEFT", 18, -222)
    local class
    target:SetScript("OnTextChanged", function() class = nil; status:SetText("") end)
    local use = T.Button(form, "Use target", 100, function()
        if not (UnitExists("target") and UnitIsPlayer("target")) then return status:SetText("Select a player first.") end
        if UnitIsEnemy and UnitIsEnemy("player", "target") then return status:SetText("Only players of your own faction.") end
        local info = board.ReadUnit("target")
        if info then
            target:SetText(info.name)
            class = info.class
            status:SetText(class and T.Color(T.FADED, class) or "")
        end
    end)
    use:SetPoint("LEFT", target, "RIGHT", 10, 0)
    caption("Reason", -138)
    local reason = T.Edit(form, 360, 180)
    reason:SetPoint("TOPLEFT", 24, -152)
    local save = T.Button(form, K.button, 150, function()
        local err = board.Ledger.AddNote(kind, target:GetText(), reason:GetText(), class)
        if err then return status:SetText(err) end
        page.filter = "all"
        form:Hide()
        page.note = nil
        page:Refresh()
        local items = list.items
        for _, item in ipairs(items) do
            if item.author == board.Owner() and board.Norm(item.note.n) == board.Norm(target:GetText()) then
                list:Select(keyOf(item))
                page:ShowNote(item)
                break
            end
        end
    end)
    save:SetPoint("TOPLEFT", 18, -188)
    local cancel = T.Button(form, "Cancel", 80, function() page:ShowNote(page.note) end)
    cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
    page.target, page.reason, page.save = target, reason, save

    -- Opens the form, filled from `info` ({ name, class }) when given.
    function page:Compose(info)
        none:Hide()
        card:Hide()
        form:Show()
        target:SetText(info and info.name or "")
        reason:SetText("")
        class = info and info.class
        status:SetText(class and T.Color(T.FADED, class) or "")
        if info then reason:SetFocus() else target:SetFocus() end
    end

    function page:Refresh()
        filters:Select(self.filter)
        local items = {}
        for _, item in ipairs(board.Ledger.Notes(kind)) do
            if self.filter == "all" or item.author == board.Owner() then items[#items + 1] = item end
        end
        list:SetItems(items, not board.Ledger.Sheets() and "Join a guild to keep these lists."
            or self.filter == "mine" and "You have not listed anyone." or "Nobody is on the list.")
        if form:IsShown() then return end
        local chosen = self.note and list:Select(keyOf(self.note))
        self:ShowNote(chosen)
        if not chosen then list:Select(nil) end
    end
    -- arg: { compose = { name, class } }, or a player's name to show their note.
    function page:Focus(arg)
        if type(arg) == "table" and arg.compose then return self:Compose(arg.compose) end
        if type(arg) ~= "string" then return end
        for _, item in ipairs(board.Ledger.Notes(kind)) do
            if board.Norm(item.note.n) == board.Norm(arg) then
                self.filter, self.note = "all", item
                return self:Refresh()
            end
        end
    end
    return page
end

for _, kind in ipairs({ "shame", "kudos" }) do
    board.Window.Register(kind, { label = KINDS[kind].label, right = true,
        build = function(left, right) return build(kind, left, right) end })
end
