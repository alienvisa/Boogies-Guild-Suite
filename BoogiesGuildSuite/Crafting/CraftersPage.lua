local _, board = ...
local T, craft = board.Theme, board.Crafting
local C, D, O = craft.Board, craft.ProfDirectory, craft.CraftOrders
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Crafters page
--
-- Left: the guild's crafters, one row for each profession a member has, highest skill first;
-- everyone or those online, searchable by name. Right: the chosen crafter and their recipes on
-- that profession; choosing one orders it from them. Members without the addon are listed from
-- the guild roster, without their recipes.
----------------------------------------------------------------------
local function build(left, right)
    local page = { line = 0, who = "all", query = "" }
    local list, none, card, form

    ------------------------------------------------------------------
    -- The crafters
    ------------------------------------------------------------------
    local _, count = C.Heading(left, "Crafters")
    local filters = T.Filters(left, { { "all", "Everyone" }, { "online", "Online" } }, function(key)
        page.who = key
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local search = C.Search(left, 150, function(q)
        if q == page.query then return end
        page.query = q
        page:Refresh()
    end)
    search:SetPoint("TOPLEFT", 22, -72)
    local lines = C.Menu(left, 160, C.Lines, function() return page.line end, function(v)
        page.line = v
        page:Refresh()
    end)
    lines:SetPoint("LEFT", search, "RIGHT", 14, 0)
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -98)
    rule:SetPoint("TOPRIGHT", -12, -98)

    local function skill(r)
        if r.native then return "level not shared" end
        return (r.rank or "?") .. "/" .. (r.max or "?")
    end
    local function key(r) return r.key .. ":" .. r.line end
    list = T.List(left, 40, function(r)
        r.portrait = T.Portrait(r, 30)
        r.portrait:SetPoint("LEFT", 8, 0)
        r.recipes = T.Text(r, 11, T.INK)
        r.recipes:SetPoint("RIGHT", -8, 0)
        r.recipes:SetJustifyH("RIGHT")
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("TOPLEFT", 46, -6)
        r.name:SetPoint("RIGHT", -80, 0)
        r.sub = T.Text(r, 10, T.FADED)
        r.sub:SetPoint("TOPLEFT", 46, -22)
        r.sub:SetPoint("RIGHT", -80, 0)
    end, function(r, m)
        r.portrait:Set(m.class, false, nil, m.name)
        r.name:SetText(C.Name(m.key, page.roster))
        r.sub:SetText(D.DisplayName(m.line) .. "  ·  " .. skill(m))
        r.recipes:SetText(m.native and "" or C.Count(m.count, "recipe", "recipes"))
    end, key, function(m)
        form:Hide()
        page:ShowCrafter(m)
    end)
    list.scroll:SetPoint("TOPLEFT", 6, -102)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    page.list = list

    ------------------------------------------------------------------
    -- One crafter
    ------------------------------------------------------------------
    none = C.Hint(right, "Choose a crafter to see their recipes and order from them.")
    card = CreateFrame("Frame", nil, right)
    card:SetAllPoints()
    local portrait = T.Portrait(card, 64)
    portrait:SetPoint("TOPLEFT", 16, -12)
    local kicker = T.Text(card, 13, T.RED, true)
    kicker:SetPoint("TOPLEFT", 92, -16)
    kicker:SetPoint("RIGHT", -100, 0)
    local name = T.Text(card, 22, T.INK, true)
    name:SetPoint("TOPLEFT", 92, -33)
    name:SetPoint("RIGHT", -16, 0)
    local sub = T.Text(card, 11, T.FADED)
    sub:SetPoint("TOPLEFT", 92, -60)
    sub:SetPoint("RIGHT", -16, 0)
    local whisper = T.Button(card, "Whisper", 84, function()
        if page.crafter and T.Whisper then T.Whisper(O.NameOf(page.crafter.key)) end
    end)
    whisper:SetPoint("TOPRIGHT", -14, -14)
    local stats = T.Stats(card, 3, 370)
    stats:SetPoint("TOPLEFT", 18, -86)
    local recipeHead = T.Section(card, "Their recipes")
    recipeHead:SetPoint("TOPLEFT", 18, -148)

    local recipes = T.List(card, 28, function(r)
        r.icon = C.Icon(r, 22)
        r.icon:SetPoint("LEFT", 6, 0)
        r.skill = T.Text(r, 10, T.FADED)
        r.skill:SetPoint("RIGHT", -8, 0)
        r.skill:SetJustifyH("RIGHT")
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("LEFT", 36, 0)
        r.name:SetPoint("RIGHT", r.skill, "LEFT", -8, 0)
        local choose = r:GetScript("OnClick")
        r:SetScript("OnClick", function(self, ...)
            if self.item and C.LinkRecipe(self.item.id) then return end
            choose(self, ...)
        end)
        r:SetScript("OnEnter", function(self)
            local e = self.item
            if e then C.Tip(self, C.Makes(e) and e.out or nil, e.id, "Click to order it from " .. C.First(page.crafter.key) .. ".", C.LINK_HINT) end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end, function(r, e)
        r.icon:Set(C.RecipeIcon(e), C.Makes(e) and C.Quality(e.out) or nil)
        r.name:SetText(C.RecipeName(e))
        r.skill:SetText("Skill " .. (e.reqSkill or 0))
    end, function(e) return e.id end, function(e)
        if not C.Makes(e) then return end
        card:Hide()
        form:Order(e, page.crafter.key)
    end)
    recipes.scroll:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -162)
    recipes.scroll:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -30, 10)
    page.recipes = recipes

    form = C.Form(right, {
        cancel = function() page:ShowCrafter(page.crafter) end,
        saved = function() end,
    })
    page.form = form

    -- Running orders in the crafter's hands.
    local function inHand(k)
        local n = 0
        for _, o in ipairs(O:Rows("guild")) do if o.cr == k then n = n + 1 end end
        return n
    end

    function page:ShowCrafter(m)
        self.crafter = m
        none:SetShown(m == nil)
        card:SetShown(m ~= nil and not form:IsShown())
        if not m then return end
        local w = self.roster and self.roster[m.key]
        portrait:Set(m.class, false, nil, m.name)
        kicker:SetText(D.DisplayName(m.line):upper())
        name:SetText(m.name)
        local state = m.key == O:MyKey() and "You" or (w and w.online and "Online now" or "Offline")
        sub:SetText(state .. (m.native and "  ·  without Boogie's Guild Suite" or ""))
        whisper:SetShown(m.key ~= O:MyKey())
        stats[1]:Set(m.native and "?" or (m.rank or "?"), "Skill", m.max and ("of " .. m.max) or "not shared")
        stats[2]:Set(m.native and "?" or m.count, "Recipes", m.native and "not shared" or "shared")
        stats[3]:Set(inHand(m.key), "Orders", "in hand")
        local items = {}
        if not m.native then
            for _, e in ipairs(D.RecipeRows(m.line, "guild")) do
                if craft.Professions:KnowsRecipe(m.key, e.id) then items[#items + 1] = e end
            end
        end
        recipes:SetItems(items, m.native and "Their recipes are not shared: they do not run the addon." or "No recipes shared yet.")
    end

    function page:Refresh()
        C.Badge()
        filters:Select(self.who)
        lines:Update()
        self.roster = D.Roster()
        local rows = {}
        for _, entry in ipairs(C.Lines()) do
            local line = entry[1]
            if line ~= 0 and (self.line == 0 or self.line == line) then
                for _, m in ipairs(D.MemberRows(line)) do
                    local w = self.roster[m.key]
                    local online = m.key == O:MyKey() or (w and w.online)
                    if m.name:lower():find(self.query, 1, true) and (self.who == "all" or online) then
                        m.line = line
                        rows[#rows + 1] = m
                    end
                end
            end
        end
        local people = {}
        for _, m in ipairs(rows) do people[m.key] = true end
        local n = 0
        for _ in pairs(people) do n = n + 1 end
        count:SetText(C.Count(n, "crafter", "crafters"))
        list:SetItems(rows, self.query ~= "" and "Nobody matches your search."
            or self.who == "online" and "No crafter is online." or "Nobody has shared this profession yet.")
        local chosen = self.crafter and list:Select(key(self.crafter))
        if not chosen then
            chosen = rows[1]
            form:Hide()
            list:Select(chosen and key(chosen))
        end
        self:ShowCrafter(chosen)
        form:Refresh()
    end
    function page:Repaint()
        list:Paint()
        recipes:Paint()
    end
    function page:Reset()
        self.crafter = nil
        form:Hide()
    end
    return page
end

C.Register("crafters", { label = "Crafters", build = build })
