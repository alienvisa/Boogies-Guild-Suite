local _, board = ...
local T, craft = board.Theme, board.Crafting
local D, O = craft.ProfDirectory, craft.CraftOrders
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Orders board
--
-- The guild's recipe book, its crafters, its craft orders and its odd jobs, on a board like the
-- Bounty Board (Bounty/Window.lua): Recipes, Crafters, Orders and Odd Jobs (Jobs/JobsPage.lua),
-- each a list on the left and the chosen entry on the right, where an order or a job is also
-- placed or changed. It takes over the guild window from its
-- own tab (GuildWindow.lua hands it a page through Attach, and board.ShowCraftHost brings that page
-- up); recipe and order links clicked in chat open it too.
--
-- Here are the pieces the three pages share: items, names and order states in the board's ink,
-- and the order form.
----------------------------------------------------------------------
local C = board.NewBoard({ name = "the Orders board", order = { "recipes", "crafters", "orders", "jobs" },
    host = "ShowCraftHost", unhost = "HideCraftHost",
    cog = { tip = "Where crafting banners appear, their size and how long they stay.",
        open = function() if board.Options then board.Options.Open() end end } })
craft.Board = C

C.AMBER = T.AMBER
C.LINK_HINT = "Shift-click to link it in chat."
local STATES = {
    open = { "Open", T.BLUE },
    accepted = { "Accepted", C.AMBER },
    mats = { "Materials sent", { 0.72, 0.34, 0.06 } },
    done = { "Completed", T.GREEN },
    cancelled = { "Withdrawn", T.FADED },
    expired = { "Expired", T.FADED },
}
-- An order's state: its name and its color.
function C.State(o)
    local s = STATES[O.StateOf(o)] or { O.StateOf(o), T.INK }
    return s[1], s[2]
end
function C.StateText(o)
    local name, color = C.State(o)
    return T.Color(color, name)
end

----------------------------------------------------------------------
-- Items, recipes and guildmates
----------------------------------------------------------------------
-- An order's item, or its enchant (CraftOrders.EnchantOf): the enchant's name and spell icon.
function C.ItemName(id)
    if O.EnchantOf(id) then return O.ItemName(id) end
    return craft.Compat.GetItemInfo(id) or ("Item #" .. tostring(id))
end
function C.Quality(id)
    local _, _, quality = craft.Compat.GetItemInfo(id)
    return quality
end
function C.ItemIcon(id)
    local enchant = O.EnchantOf(id)
    if enchant then return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(enchant) or 134400 end
    return id and id > 0 and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or 134400
end
local function makes(r) return r.out and r.out > 0 end
C.Makes = makes
-- What an order for recipe `r` names as its item: the item it makes, minus the recipe for an enchant
-- (CraftOrders.EnchantOf), or nil when it can be neither.
function C.OrderItem(r)
    if makes(r) then return r.out end
    return O.EnchantOf(-r.id) and -r.id or nil
end
function C.RecipeIcon(r)
    if makes(r) then return C.ItemIcon(r.out) end
    return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(r.id) or 134400
end
-- What a recipe is called: the item it makes, else its own name.
function C.RecipeName(r)
    return makes(r) and (craft.Compat.GetItemInfo(r.out) or r.name) or r.name
end
-- "Alchemy  ·  Skill 150".
function C.RecipeLine(r)
    return D.DisplayName(r.line) .. "  ·  Skill " .. (r.reqSkill or 0)
end
-- Shift-click (the client's chat-link click) puts a recipe's link in chat. True when it did.
function C.LinkRecipe(id)
    if not (id and IsModifiedClick and IsModifiedClick("CHATLINK")) then return false end
    local link = craft.Compat.RecipeLink(id)
    return link ~= nil and craft.Compat.InsertLink(link)
end
-- A guildmate's name in ink: faded while offline, green for the player.
function C.Name(key, roster)
    local w = roster and roster[key]
    local name = w and w.name or key
    if key == O:MyKey() then return T.Color(T.GREEN, name .. " (you)") end
    if w and not w.online then return T.Color(T.FADED, name) end
    return name
end
function C.First(key) return (O.NameOf(key) or ""):match("^(%S+)") or "" end

-- The tooltip of an item, or of the recipe's spell when it makes none, with lines of help below.
function C.Tip(owner, item, spell, ...)
    spell = spell or O.EnchantOf(item)
    if not (item or spell) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if item and item > 0 then GameTooltip:SetItemByID(item) else GameTooltip:SetSpellByID(spell) end
    for _, line in ipairs({ ... }) do GameTooltip:AddLine(line, 0.5, 0.8, 1, true) end
    GameTooltip:Show()
end

-- An item's icon in a thin frame, tinted by its quality: icon:Set(texture, quality). With `link`,
-- it shows the tooltip of icon.item (or icon.recipe's spell) and shift-click links icon.recipe.
function C.Icon(parent, size, link)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.rim = T.Rim(f, T.INK, 0.9, "OVERLAY")
    function f:Set(texture, quality)
        self.icon:SetTexture(texture)
        local c = quality and quality >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        for _, edge in ipairs(self.rim) do
            if c and c.r then edge:SetColorTexture(c.r, c.g, c.b, 1)
            else edge:SetColorTexture(T.INK[1], T.INK[2], T.INK[3], 0.9) end
        end
    end
    if link then
        f:EnableMouse(true)
        f:SetScript("OnEnter", function(self)
            C.Tip(self, self.item, self.recipe, self.recipe and C.LINK_HINT or nil)
        end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f:SetScript("OnMouseUp", function(self) C.LinkRecipe(self.recipe) end)
    end
    return f
end

-- Items in `columns` columns across `width`, each an icon, its name and a count, with its tooltip:
-- grid:Set({ { itemID, count text } }, emptyText) returns the height it takes.
local CELL = 17
function C.Items(parent, columns, width)
    local g = CreateFrame("Frame", nil, parent)
    g:SetSize(width, CELL)
    local cells, each = {}, width / columns
    g.empty = T.Text(g, 11, T.FADED)
    g.empty:SetPoint("TOPLEFT", 0, -1)
    function g:Set(entries, emptyText)
        for i, e in ipairs(entries) do
            local c = cells[i]
            if not c then
                c = CreateFrame("Frame", nil, g)
                c:SetSize(each - 8, CELL - 1)
                c:EnableMouse(true)
                c.icon = c:CreateTexture(nil, "ARTWORK")
                c.icon:SetSize(14, 14)
                c.icon:SetPoint("LEFT")
                c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                c.count = T.Text(c, 11, T.INK)
                c.count:SetPoint("RIGHT")
                c.count:SetJustifyH("RIGHT")
                c.name = T.Text(c, 11, T.INK)
                c.name:SetPoint("LEFT", 18, 0)
                c.name:SetPoint("RIGHT", c.count, "LEFT", -4, 0)
                c:SetScript("OnEnter", function(self) C.Tip(self, self.item) end)
                c:SetScript("OnLeave", function() GameTooltip:Hide() end)
                cells[i] = c
            end
            c.item = e[1]
            c.icon:SetTexture(C.ItemIcon(e[1]))
            c.name:SetText(C.ItemName(e[1]))
            c.count:SetText(e[2] or "")
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", ((i - 1) % columns) * each, -math.floor((i - 1) / columns) * CELL)
            c:Show()
        end
        for i = #entries + 1, #cells do cells[i]:Hide() end
        self.empty:SetText(#entries == 0 and (emptyText or "None listed") or "")
        local height = math.max(1, math.ceil(#entries / columns)) * CELL
        self:SetHeight(height)
        return height
    end
    return g
end
-- "2/4" in green when there is enough, else in red.
function C.HaveNeed(have, need)
    return T.Color(have >= need and T.GREEN or T.RED, have .. "/" .. need)
end

----------------------------------------------------------------------
-- Controls
----------------------------------------------------------------------
-- The client's dropdown: choices() returns { { value, label } }, selected() the chosen value.
function C.Menu(parent, width, choices, selected, choose)
    local b = T.Make("DropdownButton", parent, "WowStyle1DropdownTemplate")
    b:SetWidth(width)
    if b.SetupMenu then
        b:SetupMenu(function(_, root)
            for _, entry in ipairs(choices()) do
                root:CreateRadio(entry[2], function() return selected() == entry[1] end, function() choose(entry[1]) end)
            end
        end)
    end
    function b:Update() if self.GenerateMenu then self:GenerateMenu() end end
    return b
end
-- The client's search box, or a plain one: onChange(text) as it is typed.
function C.Search(parent, width, onChange)
    local box, native = T.Make("EditBox", parent, "SearchBoxTemplate")
    if native then
        box:SetSize(width, 20)
        box:SetAutoFocus(false)
        box:SetMaxLetters(80)
        -- The template's insets, clear of its magnifier and its clear button (said again: not
        -- every client applies the template's own).
        box:SetTextInsets(16, 20, 0, 0)
    else
        box = T.Edit(parent, width, 80)
    end
    local hook = box.HookScript or box.SetScript
    hook(box, "OnTextChanged", function(self) onChange((self:GetText() or ""):lower()) end)
    return box
end
-- The professions for a dropdown: all of them first.
function C.Lines()
    local out = { { 0, "All professions" } }
    for _, id in ipairs(D.Lines()) do out[#out + 1] = { id, D.DisplayName(id) } end
    return out
end
-- A heading, and a count across from it: the top of each list.
function C.Heading(left, caption)
    local heading = T.Text(left, 22, T.RED, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText(caption)
    local count = T.Text(left, 10, T.FADED)
    count:SetPoint("TOPRIGHT", -16, -22)
    count:SetJustifyH("RIGHT")
    return heading, count
end
function C.Count(n, one, many) return n == 1 and ("1 " .. one) or (n .. " " .. many) end
-- What the right panel shows with nothing chosen.
function C.Hint(right, caption)
    local none = CreateFrame("Frame", nil, right)
    none:SetAllPoints()
    local ghost = none:CreateTexture(nil, "ARTWORK")
    ghost:SetTexture(132763)
    ghost:SetSize(72, 72)
    ghost:SetPoint("CENTER", 0, 30)
    ghost:SetDesaturated(true)
    ghost:SetVertexColor(0.55, 0.42, 0.28, 0.35)
    none.hint = T.Para(none, 13, T.FADED, 330)
    none.hint:SetPoint("TOP", ghost, "BOTTOM", 0, -10)
    none.hint:SetJustifyH("CENTER")
    none.hint:SetText(caption)
    return none
end

-- Buttons along the bottom of a panel, left to right, those shown; those that do not fit go on a
-- row of their own. Returns add(caption, width, click) and flow().
function C.ButtonRow(parent)
    local buttons = {}
    local ROW, MARGIN, SPACE = 26, 18, 6
    local function add(caption, width, click)
        local b = T.Button(parent, caption, width, click)
        b.flowWidth = width
        buttons[#buttons + 1] = b
        return b
    end
    local function flow()
        local room = ((parent:GetWidth() or 0) > 0 and parent:GetWidth() or 400) - MARGIN
        local rows, row, x = {}, {}, MARGIN
        for _, b in ipairs(buttons) do
            if b:IsShown() then
                if #row > 0 and x + b.flowWidth > room then rows[#rows + 1], row, x = row, {}, MARGIN end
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
        return #rows
    end
    return add, flow, buttons
end

----------------------------------------------------------------------
-- The order form
----------------------------------------------------------------------
-- In a page's right panel: form:Order(recipe, crafter) places an order for the recipe's item,
-- asking `crafter` when given; form:Edit(order) changes one of mine. After placing, the order opens
-- on the Orders page; hooks.saved(order) after a change, hooks.cancel() when put away unsaved.
local forms = 0
function C.Form(parent, hooks)
    forms = forms + 1
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()
    frame:Hide()
    local form = { frame = frame }
    local recipe, editing, editFrom, recipient, material, target
    -- The order's item: the recipe's, or the one under change. Negative for an enchant.
    local function item() return recipe and C.OrderItem(recipe) or editing and editing.item end
    local function enchanting() return O.EnchantOf(item()) ~= nil end

    local head = T.Text(frame, 22, T.RED, true)
    head:SetPoint("TOPLEFT", 18, -12)
    local icon = C.Icon(frame, 32, true)
    icon:SetPoint("TOPLEFT", 18, -44)
    local name = T.Text(frame, 13, T.INK)
    name:SetPoint("TOPLEFT", 58, -46)
    name:SetPoint("RIGHT", -16, 0)
    local sub = T.Text(frame, 10, T.FADED)
    sub:SetPoint("TOPLEFT", 58, -63)
    sub:SetPoint("RIGHT", -16, 0)
    local about = T.Para(frame, 11, T.FADED, 366)
    about:SetPoint("TOPLEFT", 18, -84)
    local function caption(text, x, y)
        local fs = T.Text(frame, 11, T.FADED)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetText(text:upper())
        return fs
    end

    local qtyCaption = caption("Qty", 18, -118)
    local qty = T.Edit(frame, 40, 3, true)
    qty:SetPoint("TOPLEFT", 24, -132)
    -- An enchant's line of its own: which of my items it goes on.
    local targetCaption = caption("Item to enchant", 18, -128)
    local targets = C.Menu(frame, 366, function()
        local options, seen = {}, {}
        for _, t in ipairs(O:EnchantTargets(item())) do
            seen[t.itemID] = true
            options[#options + 1] = { t.itemID, C.ItemName(t.itemID) .. (t.worn and "" or "  (in your bags)") }
        end
        if target and not seen[target] then options[#options + 1] = { target, C.ItemName(target) } end
        options[#options + 1] = { false, "I will put it in the trade myself" }
        return options
    end, function() return target end, function(v) target = v end)
    targets:SetPoint("TOPLEFT", 14, -140)
    local crafterCaption = caption("Crafter", 82, -118)
    local who = C.Menu(frame, 150, function()
        local options = { { false, enchanting() and "Any enchanter" or "Any guild crafter" } }
        local roster = D.Roster()
        local keys = recipe and recipe.crafters or {}
        if editing then
            -- Whoever it asks now stays a choice, recipe or not.
            local asked = editing.cr or editing.to
            keys = {}
            for _, c in ipairs(O:CraftersOf(editing.item)) do
                keys[#keys + 1] = c.playerKey
                if c.playerKey == asked then asked = nil end
            end
            if asked then keys[#keys + 1] = asked end
        end
        for _, key in ipairs(keys) do
            if key ~= O:MyKey() then
                local w = roster[key]
                options[#options + 1] = { key, (w and w.name or key) .. (w and not w.online and " (offline)" or "") }
            end
        end
        return options
    end, function() return recipient end, function(v)
        recipient = v
        form:Labels()
    end)
    who:SetPoint("TOPLEFT", 78, -130)
    local materialsCaption = caption("Materials", 246, -118)
    local materials = C.Menu(frame, 140, function()
        return { { "mats", "I send them" }, { "own", "Crafter's own" } }
    end, function() return material end, function(v) material = v end)
    materials:SetPoint("TOPLEFT", 242, -130)

    local tipCaption = caption("Tip", 18, -164)
    -- Named, because the template names its gold, silver and copper boxes after the frame.
    local ok, tipFrame = pcall(CreateFrame, "Frame", "BoogiesGuildSuiteCraftTip" .. forms, frame, "MoneyInputFrameTemplate")
    local tipBox, copperCaption
    if ok and tipFrame then
        tipFrame:SetPoint("TOPLEFT", 20, -180)
    else
        tipFrame = nil
        tipBox = T.Edit(frame, 90, 10, true)
        tipBox:SetPoint("TOPLEFT", 24, -178)
        copperCaption = caption("copper", 120, -183)
    end
    local function tipCopper()
        if tipFrame and MoneyInputFrame_GetCopper then return MoneyInputFrame_GetCopper(tipFrame) or 0 end
        return tipBox and tipBox:GetNumber() or 0
    end
    local function resetTip(copper)
        copper = copper or 0
        if tipFrame then
            if copper > 0 and MoneyInputFrame_SetCopper then MoneyInputFrame_SetCopper(tipFrame, copper)
            elseif MoneyInputFrame_ResetMoney then MoneyInputFrame_ResetMoney(tipFrame) end
        elseif tipBox then
            tipBox:SetText(copper > 0 and tostring(copper) or "")
        end
    end
    -- Sent to one crafter, the note is a message to them: it shows on the banner they get.
    local noteCaption = caption("Note", 214, -164)
    local note = T.Edit(frame, 166, O.NOTE_MAX or 80)
    note:SetPoint("TOPLEFT", 220, -178)
    function form:Labels()
        local enchant = enchanting()
        noteCaption:SetText((recipient and (enchant and "Message to enchanter" or "Message to crafter") or "Note"):upper())
        crafterCaption:SetText((enchant and "Enchanter" or "Crafter"):upper())
    end

    local reagentHead = T.Section(frame, "Reagents")
    local reagents = C.Items(frame, 2, 366)
    -- An enchant has no quantity but the item it goes on, on a line above the rest.
    local function at(region, x, y)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", x, y)
    end
    local function layout()
        local enchant = enchanting()
        local down = enchant and 56 or 0
        qtyCaption:SetShown(not enchant)
        qty:SetShown(not enchant)
        targetCaption:SetShown(enchant)
        targets:SetShown(enchant)
        local x = enchant and 18 or 82
        at(crafterCaption, x, -118 - down)
        at(who, x - 4, -130 - down)
        at(materialsCaption, x + 164, -118 - down)
        at(materials, x + 160, -130 - down)
        at(tipCaption, 18, -164 - down)
        if tipFrame then at(tipFrame, 20, -180 - down) end
        if tipBox then at(tipBox, 24, -178 - down) end
        if copperCaption then at(copperCaption, 120, -183 - down) end
        at(noteCaption, 214, -164 - down)
        at(note, 220, -178 - down)
        at(reagentHead, 18, -212 - down)
        at(reagents, 18, -228 - down)
    end
    local status = T.Para(frame, 11, T.RED, 366)
    status:SetPoint("BOTTOMLEFT", 18, 42)

    -- What the quantity takes, and how much of it I carry; for my order, what it takes as it is.
    local function showReagents()
        local n = math.max(1, qty:GetNumber())
        local entries, crafts = {}, n
        if recipe then
            local yield = O:KnownYield(recipe.out, recipe.id) or 1
            crafts = math.ceil(n / yield)
            for _, v in ipairs(D.Reagents(recipe.id)) do
                local need = v.count * crafts
                entries[#entries + 1] = { v.itemID, C.HaveNeed(craft.Compat.GetItemCount(v.itemID) or 0, need) }
            end
        elseif editing then
            for _, m in ipairs(O:Needs(editing)) do entries[#entries + 1] = { m.itemID, "x" .. m.need } end
            crafts = O:Crafts(editing)
            n = editing.n
        end
        reagentHead:SetText(enchanting() and "REAGENTS"
            or ("Reagents for " .. n .. (crafts ~= n and (" (" .. crafts .. " crafts)") or "")):upper())
        reagents:Set(entries)
    end
    qty:SetScript("OnTextChanged", function() if recipe then showReagents() end end)

    local place, cancel
    local function saved(o)
        frame:Hide()
        hooks.saved(o)
    end
    local function saveChanges(n)
        local o, tip = editing, tipCopper()
        local said = (note:GetText() or ""):match("^%s*(.-)%s*$")
        if n == o.n and tip == (o.tip or 0) and said == (o.note or "") and material == o.mode
            and (recipient or nil) == (o.cr or o.to) and (target or nil) == o.on then
            saved(o)   -- nothing changed: nobody is asked again
            return
        end
        local placed, err = O:Modify(o.id, { n = n, tip = tip, note = said, to = recipient or nil, mode = material,
            on = target or false })
        if placed then saved(placed) else status:SetText(err) end
    end
    place = T.Button(frame, "Place order", 110, function()
        if not (recipe or editing) then return end
        local n = enchanting() and 1 or qty:GetNumber()
        if n < 1 or n > O.MAX_N then status:SetText("Enter a quantity from 1 to " .. O.MAX_N .. ".") return end
        if editing then saveChanges(n) return end
        local o, err = O:Place(item(), { recipe = recipe.id, n = n, tip = tipCopper(),
            note = note:GetText(), to = recipient or nil, mode = material, on = target or nil })
        if o then
            frame:Hide()
            C.Show("orders", o.id)
        else
            status:SetText(err)
        end
    end)
    place:SetPoint("BOTTOMLEFT", 18, 14)
    cancel = T.Button(frame, "Cancel", 110, function() frame:Hide(); hooks.cancel() end)
    cancel:SetPoint("LEFT", place, "RIGHT", 6, 0)

    local function editText(o)
        local roster = D.Roster()
        return o.cr and (C.Name(o.cr, roster) .. " has accepted this order. Saving a change asks the crafter you choose to accept it again.")
            or "Crafters see the changed order as soon as you save."
    end
    local function open()
        frame:Show()
        status:SetText("")
        layout()
        who:Update()
        materials:Update()
        targets:Update()
    end

    function form:Order(r, to)
        recipe, editing = r, nil
        recipient, material = to or false, "mats"
        -- What I wear where the enchant goes, when I wear something there.
        local first = O:EnchantTargets(C.OrderItem(r))[1]
        target = first and first.worn and first.itemID or false
        if recipient == O:MyKey() then recipient = false end
        head:SetText("Place an Order")
        icon:Set(C.RecipeIcon(r), C.Quality(r.out))
        icon.item, icon.recipe = r.out, r.id
        name:SetText(C.RecipeName(r))
        local yield = O:KnownYield(r.out, r.id) or 1
        sub:SetText(C.RecipeLine(r) .. (yield > 1 and ("  ·  each craft makes " .. yield) or ""))
        about:SetText((enchanting()
            and "Enchanters see it at once. When one accepts, meet and trade: they cast it on your item. "
            or "Guildmates who know the recipe see it at once. ")
            .. "It runs out if nobody accepts it within " .. O.OPEN_DAYS .. " days.")
        place:SetText("Place order")
        cancel:SetText("Cancel")
        qty:SetText("1")
        note:SetText("")
        form:Labels()
        resetTip()
        open()
        showReagents()
    end
    function form:Edit(o)
        recipe, editing = nil, o
        recipient, material, target = o.cr or o.to or false, o.mode, o.on or false
        editFrom = recipient
        head:SetText("Change Your Order")
        icon:Set(C.ItemIcon(o.item), C.Quality(o.item))
        icon.item, icon.recipe = o.item, nil
        name:SetText(C.ItemName(o.item))
        sub:SetText(C.StateText(o))
        about:SetText(editText(o))
        place:SetText("Save changes")
        cancel:SetText("Keep as it is")
        qty:SetText(tostring(o.n))
        note:SetText(o.note or "")
        form:Labels()
        resetTip(o.tip)
        open()
        showReagents()
    end
    function form:Editing() return frame:IsShown() and editing or nil end
    function form:IsShown() return frame:IsShown() end
    function form:Hide() frame:Hide() end
    -- The data changed: the crafters to choose from and what I carry; an order under change that
    -- moved on meanwhile shows as it is once it can no longer be changed, and asks the crafter who
    -- took it unless I had chosen another. False when the form gave way.
    function form:Refresh()
        if not frame:IsShown() then return false end
        if editing then
            local o = O:Get(editing.id)
            if not o or not O:CanModify(o) then
                saved(o)
                return false
            end
            editing = o
            local asked = o.cr or o.to or false
            if recipient == editFrom and asked ~= editFrom then recipient, editFrom = asked, asked end
            sub:SetText(C.StateText(o))
            about:SetText(editText(o))
        else
            name:SetText(C.RecipeName(recipe))
        end
        who:Update()
        targets:Update()
        showReagents()
        return true
    end
    return form
end

----------------------------------------------------------------------
-- Keeping the board current
----------------------------------------------------------------------
-- Orders waiting on me, on the Orders tab: assigned to me and not finished, or open and mine to take.
function C.Badge()
    local page = C.pages.orders
    if not (page and page.tab) then return end
    local n = 0
    for _, o in ipairs(O:Rows("forme")) do if O.IsActive(o) then n = n + 1 end end
    n = n + #O:Rows("open")
    page.tab.label:SetText(n > 0 and ("Orders (" .. n .. ")") or "Orders")
end
-- Opens a recipe (its ID) on the Recipes page, or an order (its ID) on the Orders page.
function C.ShowRecipe(id) C.Open("recipes", id) end
function C.ShowOrder(id) C.Open("orders", id) end

-- Orders and professions changed: the page shown follows.
O.uiRefresh = function()
    if C:IsVisible() then
        C.Badge()
        C:Refresh()
    end
end
-- Another guild: nothing stays chosen.
craft.ResetPage = function()
    for _, page in pairs(C.pages) do
        if page.Reset then page:Reset() end
    end
    if C:IsVisible() then C:Refresh() end
end
-- Item names and qualities arrive after the first draw: repaint what is on screen, once.
local names, pending = CreateFrame("Frame"), false
names:RegisterEvent("GET_ITEM_INFO_RECEIVED")
names:SetScript("OnEvent", function()
    if pending or not C:IsVisible() then return end
    pending = true
    C_Timer.After(0.2, function()
        pending = false
        local page = C.pages[C.Current()]
        if page and page.Repaint then page:Repaint() end
    end)
end)
