local _, board = ...
local T, craft = board.Theme, board.Crafting
local C, D, O = craft.Board, craft.ProfDirectory, craft.CraftOrders
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Recipes page
--
-- Left: the guild's recipe book, every recipe of every profession or of one: those the guild knows
-- (at first), all of them or those nobody knows yet, searchable by name and sorted by skill, by name
-- or by how many know it. Right: the chosen recipe, its reagents and who can craft it, and the form
-- that orders it from the guild. An enchant is ordered too: the enchanter casts it on the author's
-- item in a trade.
----------------------------------------------------------------------
local function build(left, right)
    local page = { line = 0, coverage = "guild", query = "", sort = D.SORTS[1][1] }
    local list, card, none, form

    ------------------------------------------------------------------
    -- The recipe book
    ------------------------------------------------------------------
    local _, count = C.Heading(left, "Recipes")
    -- The sort order across from the heading, the count beside it.
    local sorts = C.Menu(left, 120, function() return D.SORTS end, function() return page.sort end, function(v)
        page.sort = v
        page:Refresh()
    end)
    sorts:SetPoint("TOPRIGHT", -14, -15)
    page.sorts = sorts
    count:ClearAllPoints()
    count:SetPoint("RIGHT", sorts, "LEFT", -10, 0)
    local filters = T.Filters(left, { { "all", "All" }, { "guild", "Known by the guild" }, { "gaps", "Nobody knows" } },
        function(key)
            page.coverage, page.focused = key, nil
            page:Refresh()
        end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local search = C.Search(left, 150, function(q)
        if q == page.query then return end
        page.query, page.focused = q, nil
        page:Refresh()
    end)
    search:SetPoint("TOPLEFT", 22, -72)
    local lines = C.Menu(left, 160, C.Lines, function() return page.line end, function(v)
        page.line, page.focused = v, nil
        page:Refresh()
    end)
    lines:SetPoint("LEFT", search, "RIGHT", 14, 0)
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -98)
    rule:SetPoint("TOPRIGHT", -12, -98)

    list = T.List(left, 36, function(r)
        r.icon = C.Icon(r, 26)
        r.icon:SetPoint("LEFT", 8, 0)
        r.crafters = T.Text(r, 11, T.INK)
        r.crafters:SetPoint("RIGHT", -8, 0)
        r.crafters:SetJustifyH("RIGHT")
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("TOPLEFT", 44, -4)
        r.name:SetPoint("RIGHT", -78, 0)
        r.sub = T.Text(r, 10, T.FADED)
        r.sub:SetPoint("TOPLEFT", 44, -19)
        r.sub:SetPoint("RIGHT", -78, 0)
        -- Shift-click links the recipe in chat instead of choosing it.
        local choose = r:GetScript("OnClick")
        r:SetScript("OnClick", function(self, ...)
            if self.item and C.LinkRecipe(self.item.id) then return end
            choose(self, ...)
        end)
        r:SetScript("OnEnter", function(self)
            local e = self.item
            if e then C.Tip(self, C.Makes(e) and e.out or nil, e.id, C.LINK_HINT) end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end, function(r, e)
        r.icon:Set(C.RecipeIcon(e), C.Makes(e) and C.Quality(e.out) or nil)
        r.name:SetText(C.RecipeName(e))
        r.sub:SetText(C.RecipeLine(e))
        local n = #e.crafters
        r.crafters:SetText(n > 0 and T.Color(T.GREEN, C.Count(n, "crafter", "crafters")) or T.Color(T.FADED, "nobody"))
    end, function(e) return e.id end, function(e)
        form:Hide()
        page:ShowRecipe(e)
    end)
    list.scroll:SetPoint("TOPLEFT", 6, -102)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    page.list = list

    ------------------------------------------------------------------
    -- One recipe
    ------------------------------------------------------------------
    none = C.Hint(right, "Choose a recipe to see its reagents and who can craft it.")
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
    local stats = T.Stats(card, 3, 370)
    stats:SetPoint("TOPLEFT", 18, -86)
    local reagentHead = T.Section(card, "Reagents")
    reagentHead:SetPoint("TOPLEFT", 18, -148)
    local reagents = C.Items(card, 2, 366)
    reagents:SetPoint("TOPLEFT", 18, -164)
    local crafterHead = T.Section(card, "Who can craft it")
    local crafters = T.Para(card, 11, T.INK, 366)
    local cannot = T.Para(card, 11, T.FADED, 366)
    cannot:SetPoint("BOTTOMLEFT", 18, 18)
    cannot:SetText("This recipe makes no item, so it cannot be ordered.")
    local order = T.Button(card, "Place an order", 120, function()
        if page.recipe then form:Order(page.recipe) end
        card:Hide()
    end)
    order:SetPoint("BOTTOMLEFT", 18, 14)

    form = C.Form(right, {
        cancel = function() page:ShowRecipe(page.recipe) end,
        saved = function() end,
    })
    page.form = form

    -- The source of a recipe: "From a trainer", "From Recipe: ...", "Learned automatically".
    local function source(r)
        if r.src == 3 then return "Learned automatically" end
        if r.src == 2 then
            return (r.recipeItem or 0) > 0 and ("From " .. C.ItemName(r.recipeItem)) or "From a recipe item"
        end
        return "From a trainer"
    end
    -- Running guild orders for what `r` makes.
    local function running(r)
        local n, item = 0, C.OrderItem(r)
        if not item then return n end
        for _, o in ipairs(O:Rows("guild")) do if o.item == item then n = n + 1 end end
        return n
    end

    function page:ShowRecipe(r)
        self.recipe = r
        none:SetShown(r == nil)
        card:SetShown(r ~= nil and not form:IsShown())
        if not r then return end
        local item = C.Makes(r) and r.out or nil
        icon:Set(C.RecipeIcon(r), item and C.Quality(item))
        icon.item, icon.recipe = item, r.id
        kicker:SetText(C.RecipeLine(r):upper())
        name:SetText(C.RecipeName(r))
        sub:SetText(source(r))
        local yield = item and O:KnownYield(item, r.id) or 1
        stats[1]:Set(#r.crafters, "Crafters", "in the guild", #r.crafters > 0 and T.INK or T.FADED)
        if O.EnchantOf(C.OrderItem(r)) then
            stats[2]:Set(1, "Each cast", "enchants one item")
        else
            stats[2]:Set(yield, "Each craft", yield == 1 and "makes one" or "makes")
        end
        stats[3]:Set(running(r), "Orders", "running")
        local entries = {}
        for _, v in ipairs(D.Reagents(r.id)) do
            entries[#entries + 1] = { v.itemID, C.HaveNeed(craft.Compat.GetItemCount(v.itemID) or 0, v.count) }
        end
        local height = reagents:Set(entries)
        crafterHead:ClearAllPoints()
        crafterHead:SetPoint("TOPLEFT", 18, -164 - height - 10)
        crafters:ClearAllPoints()
        crafters:SetPoint("TOPLEFT", crafterHead, "BOTTOMLEFT", 0, -6)
        crafters:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -16, 44)
        local roster, names = D.Roster(), {}
        for _, key in ipairs(r.crafters) do names[#names + 1] = C.Name(key, roster) end
        crafters:SetText(#names > 0 and table.concat(names, ",  ")
            or T.Color(T.FADED, "Nobody in the guild knows this recipe yet."))
        local orderable = C.OrderItem(r) ~= nil
        order:SetShown(orderable)
        cannot:SetShown(not orderable)
    end

    function page:Refresh()
        C.Badge()
        filters:Select(self.coverage)
        lines:Update()
        sorts:Update()
        local rows = D.RecipeRows(self.line ~= 0 and self.line or nil, self.coverage, self.query, self.sort)
        count:SetText(C.Count(#rows, "recipe", "recipes"))
        list:SetItems(rows, self.query ~= "" and "No recipes match your search."
            or self.coverage == "guild" and "None known by the guild yet: try All."
            or "No recipes for this filter.")
        local id = self.recipe and self.recipe.id
        local chosen = id and (list:Select(id) or (self.focused == id and D.RecipeRow(id)))
        if not chosen then
            chosen = rows[1]
            if form:IsShown() and not form:Editing() then form:Hide() end
            list:Select(chosen and chosen.id)
        end
        self:ShowRecipe(chosen)
        form:Refresh()
    end
    function page:Repaint()
        list:Paint()
        if self.recipe then self:ShowRecipe(self.recipe) end
    end
    -- A recipe's ID: that recipe, whatever the filters were.
    function page:Focus(id)
        local r = D.RecipeRow(id)
        if not r then return end
        self.line, self.coverage, self.query, self.focused = 0, "all", "", id
        if search:GetText() ~= "" then search:SetText("") end
        self.recipe = r
        form:Hide()
        self:Refresh()
    end
    function page:Reset()
        self.recipe, self.focused = nil, nil
        form:Hide()
    end
    return page
end

C.Register("recipes", { label = "Recipes", build = build })
