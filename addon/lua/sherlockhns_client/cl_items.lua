-- Itens do runner (cliente): seção "Itens" do "Meu Personagem" e a página
-- "Armas e itens" do painel de admin.
-- Servidor (quem garante a regra): gamemode/sv_items.lua | Shared: gamemode/sh_items.lua

local SH  = SherlockHNS
-- gamemode antigo, sem sh_items.lua: a seção e a página não aparecem
if not (SH.Items and SH.Items.NET) then
    SH.Items = nil
    return
end
local UI  = SH.UI
local C   = UI.Colors
local I   = SH.Items
local ACT = I.ACT

I.Catalog   = I.Catalog or {} -- lista ordenada de classes
I.Exclusive = I.Exclusive or {} -- [classe] = true
I.State     = I.State or { on = true, max = I.HARD_MAX }

local choice = CreateClientConVar("hns_items", "", true, true, "Itens que você leva na partida (classes separadas por vírgula)")

-- servidor antigo (sem o recurso): nada aparece
function I.Available() return util.NetworkStringToID(I.NET) ~= 0 end

local function Send(act, fn)
    if not I.Available() then return end
    net.Start(I.NET)
    net.WriteUInt(act, 3)
    if fn then fn() end
    net.SendToServer()
end

function I.Request() Send(ACT.REQUEST) end

net.Receive(I.NET, function()
    I.State.on = net.ReadBool()
    I.State.max = net.ReadUInt(2)
    local function List()
        local out = {}
        for i = 1, net.ReadUInt(12) do out[i] = net.ReadString() end
        return out
    end
    I.Catalog = List()
    I.Exclusive = {}
    for _, c in ipairs(List()) do I.Exclusive[c] = true end
    hook.Run("SherlockHNS_ItemsUpdated")
end)

local function IsPartner() return SH.Partner.IsPartner(LocalPlayer()) end

function I.Locked(class) return I.Exclusive[class] == true and not IsPartner() end

function I.Chosen() return I.ParseChoice(choice:GetString()) end

function I.IsChosen(class)
    for _, c in ipairs(I.Chosen()) do
        if c == class then return true end
    end
    return false
end

-- liga/desliga um item da escolha; devolve false, motivo
function I.Toggle(class)
    local list = I.Chosen()
    for i, c in ipairs(list) do
        if c == class then
            table.remove(list, i)
            choice:SetString(table.concat(list, ","))
            Send(ACT.APPLY)
            return true
        end
    end
    if I.Locked(class) then return false, "Esse item é exclusivo para partners." end
    -- itens que saíram do catálogo não contam no limite
    local valid = {}
    for _, c in ipairs(list) do
        if table.HasValue(I.Catalog, c) then valid[#valid + 1] = c end
    end
    if #valid >= I.State.max then
        return false, ("Você já escolheu %d de %d itens. Tire um para escolher outro."):format(#valid, I.State.max)
    end
    valid[#valid + 1] = class
    choice:SetString(table.concat(valid, ","))
    Send(ACT.APPLY)
    return true
end

-- ===== Ícone do item =====
-- Ícone da Workshop (materials/entities/<classe>.png) ou, sem ele, o modelo.
local function ItemIcon(parent, class, size)
    local mat = Material("entities/" .. class .. ".png", "smooth")
    if mat and not mat:IsError() then
        local img = vgui.Create("DImage", parent)
        img:SetMaterial(mat)
        img:SetSize(size, size)
        img:SetMouseInputEnabled(false)
        return img
    end
    local t = weapons.GetStored(class)
    local mdl = t and t.WorldModel
    if isstring(mdl) and mdl ~= "" and util.IsValidModel(mdl) then
        local icon = vgui.Create("ModelImage", parent)
        icon:SetSize(size, size)
        icon:SetModel(mdl)
        icon:SetMouseInputEnabled(false)
        return icon
    end
    local img = vgui.Create("DImage", parent)
    img:SetImage("icon16/gun.png")
    img:SetSize(size / 2, size / 2)
    img:SetMouseInputEnabled(false)
    return img
end

-- ===== Seção do "Meu Personagem" =====
-- cl_partner.lua chama I.BuildSection(target, ui) dentro da seção "Itens".
function I.BuildSection(parent, ui)
    local U, F = ui.U, ui.F
    local cardW, inset, picture, caption = U(130), U(6), U(78), U(32)
    local cardH = inset + picture + caption

    local info = vgui.Create("DLabel", parent)
    info:Dock(TOP)
    info:DockMargin(0, 0, U(16), U(6))
    info:SetFont(F(16))
    info:SetWrap(true)
    info:SetAutoStretchVertical(true)
    info:SetTextColor(ui.dim)
    function info:Think()
        local txt
        if not I.Available() then
            txt = "Itens indisponíveis nesta versão do servidor."
        elseif not I.State.on or I.State.max == 0 then
            txt = "Os itens estão desligados no momento. Você entra só com as mãos livres."
        else
            local n = 0
            for _, c in ipairs(I.Chosen()) do
                if table.HasValue(I.Catalog, c) then n = n + 1 end
            end
            txt = ("Você sempre começa com as mãos livres. Escolha até %d itens para levar (%d/%d). " ..
                "Troque de item na partida com a roda do mouse ou as teclas numéricas. " ..
                "A troca vale na próxima vez que você nascer."):format(I.State.max, n, I.State.max)
        end
        if txt ~= self.txt then
            self.txt = txt
            self:SetText(txt)
        end
    end

    local grid = vgui.Create("DIconLayout", parent)
    grid:Dock(TOP)
    grid:DockMargin(0, 0, U(16), U(8))
    grid:SetSpaceX(U(8))
    grid:SetSpaceY(U(8))
    grid:SetStretchHeight(true)

    local function Fill()
        if not IsValid(grid) then return end
        local excl = table.GetKeys(I.Exclusive)
        table.sort(excl)
        local signature = table.concat(I.Catalog, ",") .. "|" .. table.concat(excl, ",")
        if grid.signature == signature then return end
        grid.signature = signature
        grid:Clear()

        local rows = {}
        for _, class in ipairs(I.Catalog) do
            if weapons.GetStored(class) then rows[#rows + 1] = { class = class, label = I.WeaponName(class) } end
        end
        table.sort(rows, function(a, b) return a.label:lower() < b.label:lower() end)

        if #rows == 0 then
            local empty = grid:Add("DLabel")
            empty:SetFont(F(16))
            empty:SetText("Nenhum item no catálogo.")
            empty:SizeToContents()
            return
        end

        for _, row in ipairs(rows) do
            local class, label = row.class, row.label
            local card = grid:Add("DButton")
            card:SetSize(cardW, cardH)
            card:SetText("")
            card:SetTooltip(label .. "\n" .. class)

            local icon = ItemIcon(card, class, picture)
            local iw, ih = icon:GetSize()
            icon:SetPos(math.floor((cardW - iw) / 2), inset + math.floor((picture - ih) / 2))

            local font = F(15, 600)
            local text = UI.Fit(label, font, cardW - 2 * inset)
            card.Paint = function(btn, w, h)
                local active = I.IsChosen(class) and not I.Locked(class)
                UI.DrawBox(0, 0, w, h, btn:IsHovered() and C.raised or C.surface,
                    active and C.accent or C.border, UI.R("md"))
                if active then
                    surface.SetDrawColor(C.accent)
                    surface.DrawOutlinedRect(0, 0, w, h, 2)
                end
                draw.SimpleText(text, font, w / 2, h - caption / 2, active and ui.accent or C.text,
                    TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            card.PaintOver = function(_, w, h)
                if I.IsChosen(class) and not I.Locked(class) then
                    draw.SimpleText("✔", F(18, 800), w - inset - U(4), inset + U(10), C.accent,
                        TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                end
                if not I.Exclusive[class] then return end
                if I.Locked(class) then
                    draw.RoundedBox(UI.R("md"), 0, 0, w, h, Color(0, 0, 0, 165))
                end
                local badge = UI.Font(UI.Type.caption, 800)
                draw.RoundedBox(UI.R("sm"), inset, h - caption - U(24), w - 2 * inset, U(20), C.header)
                draw.SimpleText("★ SÓ PARTNER", badge, w / 2, h - caption - U(14), C.gold,
                    TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            card.DoClick = function()
                local ok, why = I.Toggle(class)
                if not ok then
                    notification.AddLegacy(why, NOTIFY_ERROR, 4)
                    surface.PlaySound("buttons/button10.wav")
                    return
                end
                surface.PlaySound("buttons/button14.wav")
            end
        end
        grid:InvalidateLayout(true)
    end

    hook.Add("SherlockHNS_ItemsUpdated", grid, Fill)
    Fill()

    local nextRefresh = 0
    function grid:Think()
        if RealTime() < nextRefresh then return end
        nextRefresh = RealTime() + 5
        I.Request()
    end
end

-- ===== Página do painel de administração =====
function SH.BuildItemsTab(parent)
    local root = UI.Create("DPanel", parent)
    root.Paint = nil

    local help = UI.Create("DLabel", root)
    help:Dock(TOP)
    help:DockMargin(4, 0, 4, 6)
    help:SetWrap(true)
    help:SetAutoStretchVertical(true)
    help:SetText(I.Available() and
        "Todo runner recebe as mãos livres. Marque quais armas aparecem no catálogo do \"Meu Personagem\" " ..
        "(qualquer SWEP instalado, inclusive de addons) e quais são só para partner. Cada jogador escolhe " ..
        "até o limite abaixo. Selecione (Ctrl para várias) e use os botões, ou dê duplo clique para " ..
        "colocar/tirar do catálogo."
        or "Este recurso ainda não está instalado no gamemode do servidor.")

    local top = UI.Row(root, TOP)
    -- UI.Row organiza os filhos pela largura de cada um (UI.Flow)
    local enabled = UI.Create("DCheckBoxLabel", top)
    enabled:SetText("Itens habilitados")
    enabled:SizeToContents()
    enabled:SetWide(enabled:GetWide() + 16)
    enabled.OnChange = function(_, v)
        if enabled.syncing then return end
        Send(ACT.ENABLED, function() net.WriteBool(v) end)
    end

    local maxLabel = UI.Create("DLabel", top)
    maxLabel:SetText("Itens por jogador:")
    maxLabel:SizeToContents()
    local maxBox = UI.Create("DComboBox", top)
    maxBox:SetWide(70)
    for n = 0, I.HARD_MAX do maxBox:AddChoice(tostring(n), n) end
    maxBox.OnSelect = function(_, _, _, n)
        if maxBox.syncing then return end
        Send(ACT.MAX, function() net.WriteUInt(n, 2) end)
    end

    local search = UI.Create("DTextEntry", top)
    search:SetWide(260)
    search:SetPlaceholderText("Buscar arma ou classe…")

    local list = UI.Create("DListView", root)
    list:Dock(FILL)
    list:SetMultiSelect(true)
    list:AddColumn("Nome")
    list:AddColumn("Classe")
    list:AddColumn("Catálogo"):SetFixedWidth(90)
    list:AddColumn("Quem pode usar"):SetFixedWidth(130)

    local inCatalog = {}
    local function Fill()
        if not IsValid(list) then return end
        enabled.syncing = true
        enabled:SetChecked(I.State.on)
        enabled.syncing = nil
        maxBox.syncing = true
        maxBox:ChooseOptionID(I.State.max + 1)
        maxBox.syncing = nil

        inCatalog = {}
        for _, c in ipairs(I.Catalog) do inCatalog[c] = true end

        local keep = {}
        for _, line in ipairs(list:GetSelected()) do keep[line.class] = true end
        list:Clear()

        local q = string.lower(search:GetValue() or "")
        local rows = {}
        for _, w in ipairs(weapons.GetList()) do
            local class = w.ClassName
            if class and not I.IsHands(class) and not string.find(class, "_base", 1, true) then
                local name = I.WeaponName(class)
                if q == "" or string.find(string.lower(name .. " " .. class), q, 1, true) then
                    rows[#rows + 1] = { class = class, name = name }
                end
            end
        end
        -- no catálogo primeiro, depois por nome
        table.sort(rows, function(a, b)
            if (inCatalog[a.class] or false) ~= (inCatalog[b.class] or false) then return inCatalog[a.class] == true end
            return a.name:lower() < b.name:lower()
        end)
        for _, row in ipairs(rows) do
            local line = list:AddLine(row.name, row.class, inCatalog[row.class] and "Sim" or "—",
                I.Exclusive[row.class] and "Só partner" or "Todos")
            line.class = row.class
            if keep[row.class] then list:SelectItem(line) end
        end
    end
    search.OnChange = Fill

    local function Apply(act, state)
        for _, line in ipairs(list:GetSelected()) do
            local cur = act == ACT.CATALOG and inCatalog[line.class] or I.Exclusive[line.class]
            if (cur == true) ~= state then
                Send(act, function()
                    net.WriteString(line.class)
                    net.WriteBool(state)
                end)
            end
        end
    end

    list.DoDoubleClick = function(_, _, line)
        Send(ACT.CATALOG, function()
            net.WriteString(line.class)
            net.WriteBool(not inCatalog[line.class])
        end)
    end

    local row = UI.Row(root, BOTTOM)
    UI.Button(row, "Pôr no catálogo", function() Apply(ACT.CATALOG, true) end, 150)
    UI.Button(row, "Tirar do catálogo", function() Apply(ACT.CATALOG, false) end, 150)
    UI.Button(row, "Só partner", function() Apply(ACT.EXCLUSIVE, true) end, 120)
    UI.Button(row, "Liberar para todos", function() Apply(ACT.EXCLUSIVE, false) end, 170)

    hook.Add("SherlockHNS_ItemsUpdated", list, Fill)
    Fill()

    local nextRefresh = 0
    function root:Think()
        if RealTime() < nextRefresh then return end
        nextRefresh = RealTime() + 5
        I.Request()
    end

    return root
end
