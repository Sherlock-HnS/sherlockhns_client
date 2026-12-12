-- Abas "Auditoria" e "Hitbox" do painel admin (Pills).
-- Usadas por cl_admin.lua: S.BuildPillAuditTab(sheet) e S.BuildHitboxTab(sheet).
--
--   Auditoria: situação de cada pill nas três APIs (Kill API, Abilities API, Hitbox API).
--   Hitbox:    ajuste da caixa de acerto de cada pill e do @runner (override do admin).
--
-- Servidor: gamemode/sv_pillaudit.lua (auditoria) e gamemode/sv_hitbox.lua (hitbox).

local UI = SherlockHNS.UI
local AC = UI.Colors

local audit        = {}                         -- [pill] = { k, a, h }
local hb           = { boxes = {}, api = true } -- sync da Hitbox API
local refreshAudit = {}                         -- [painel] = função (painéis abertos)
local refreshHb    = {}

local ACT          = { REQUEST = 0, SET = 1, CLEAR = 2 }
local RUNNER       = "@runner"

local ST_TEXT      = { [0] = "-", "OK", "Não", "Parcial" } -- Kill / Abilities
local ST_COL       = { [0] = AC.subtle, AC.success, AC.danger, AC.warning }
local HB_TEXT      = { [0] = "-", "OK", "Não" }            -- Hitbox
local HB_COL       = { [0] = AC.subtle, AC.success, AC.warning }

local function Fire(set)
    for pnl, fn in pairs(set) do
        if IsValid(pnl) then fn() else set[pnl] = nil end
    end
end

net.Receive("sherlockhns_pillaudit_sync", function()
    local n = net.ReadUInt(16)
    local list = util.JSONToTable(util.Decompress(net.ReadData(n)) or "") or {}

    local new, changed = {}, false
    for _, e in ipairs(list) do
        new[e.n] = { k = e.k or 0, a = e.a or 0, h = e.h or 0 }
        local old = audit[e.n]
        if not old or old.k ~= new[e.n].k or old.a ~= new[e.n].a or old.h ~= new[e.n].h then changed = true end
    end
    if not changed then
        for name in pairs(audit) do
            if not new[name] then changed = true break end
        end
    end

    audit = new
    if changed then
        Fire(refreshAudit)
        Fire(refreshHb)
    end
end)

net.Receive("sherlockhns_hitbox_sync", function()
    local n = net.ReadUInt(16)
    local raw = util.Decompress(net.ReadData(n)) or ""
    if raw == hb.raw then return end -- nada mudou: não reconstrói as listas

    local d = util.JSONToTable(raw) or {}
    hb = { boxes = d.boxes or {}, api = d.api ~= false, raw = raw }
    Fire(refreshHb)
end)

local function Request()
    net.Start("sherlockhns_hitbox_admin")
    net.WriteUInt(ACT.REQUEST, 2)
    net.SendToServer()
end

-- ===== Dados =====
local function AllPills()
    local out = {}
    if not (pk_pills and pk_pills.Forms) then return out end

    for name, t in pairs(pk_pills.Forms) do
        if istable(t) and t.printName then
            local label = tostring(t.printName)
            out[#out + 1] = { name = name, label = label, lower = label:lower(), lname = name:lower() }
        end
    end
    table.sort(out, function(a, b) return a.lower < b.lower end)
    return out
end

local function Matches(p, filter)
    return filter == "" or p.lower:find(filter, 1, true) or p.lname:find(filter, 1, true)
end

local function Pending(a) return a ~= nil and (a.k >= 2 or a.a >= 2 or a.h >= 2) end

-- ============================================================
-- Aba: Auditoria
-- ============================================================
local FILTERS = {
    { "Todas as pills", function() return true end },
    { "Qualquer API pendente", function(a) return Pending(a) end },
    { "Kill API pendente", function(a) return a and a.k >= 2 end },
    { "Abilities API pendente", function(a) return a and a.a >= 2 end },
    { "Hitbox API pendente", function(a) return a and a.h >= 2 end },
    { "Tudo convertido", function(a) return a ~= nil and not Pending(a) end },
}

function SherlockHNS.BuildPillAuditTab(sheet)
    local pnl = UI.Create("DPanel", sheet)
    pnl:SetPaintBackground(false)
    pnl:DockPadding(6, 6, 6, 6)

    local bar = UI.Create("DPanel", pnl)
    bar:Dock(TOP)
    bar:DockMargin(0, 0, 0, 6)
    bar:SetTall(UI.Metrics.button)
    bar:SetPaintBackground(false)

    local filterBox = UI.Create("DComboBox", bar)
    filterBox:Dock(RIGHT)
    filterBox:SetWide(210)
    filterBox:DockMargin(6, 0, 0, 0)
    for i, f in ipairs(FILTERS) do filterBox:AddChoice(f[1], i, i == 2) end
    local filterFn = FILTERS[2][2]

    local search = UI.Create("DTextEntry", bar)
    search:Dock(FILL)
    search:SetPlaceholderText("Buscar pill...")

    local info = UI.Create("DLabel", pnl)
    info:Dock(TOP)
    info:DockMargin(0, 0, 0, 2)
    info:SetTall(18)
    info:SetDark(true)

    local info2 = UI.Create("DLabel", pnl)
    info2:Dock(TOP)
    info2:DockMargin(0, 0, 0, 6)
    info2:SetTall(18)
    info2:SetDark(true)

    local bottom = UI.Row(pnl)
    UI.Button(bottom, "Atualizar", Request)

    local list = UI.Create("DListView", pnl)
    list:Dock(FILL)
    list:SetMultiSelect(false)
    list:AddColumn("Pill")
    list:AddColumn("ID")
    list:AddColumn("Kill API"):SetFixedWidth(80)
    list:AddColumn("Abilities"):SetFixedWidth(80)
    list:AddColumn("Hitbox API"):SetFixedWidth(90)

    local allPills = AllPills()

    local function SetText(label, txt)
        if label.txt ~= txt then
            label.txt = txt
            label:SetText(txt)
        end
    end

    function info:Think()
        local ghost = GetGlobalBool("sherlockhns_specghost_on", false)
        SetText(self, "Espectador legado: " .. (ghost and "ATIVO (há pill com Kill API pendente)" or "inativo")
            .. "   |   Hitbox API global: " .. (hb.api and "ligada" or "DESLIGADA (hns_hitbox_api 0)"))
    end

    local function Fill()
        local filter = string.lower(search:GetValue() or "")
        local kOk, kBad, aOk, aBad, hOk, hBad, shown = 0, 0, 0, 0, 0, 0, 0

        local keep = list:GetSelectedLine() and list:GetLine(list:GetSelectedLine())
        keep = keep and keep.pillName

        list:Clear()
        for _, p in ipairs(allPills) do
            local a = audit[p.name]
            if a then
                if a.k == 1 then kOk = kOk + 1 elseif a.k >= 2 then kBad = kBad + 1 end
                if a.a == 1 then aOk = aOk + 1 elseif a.a >= 2 then aBad = aBad + 1 end
                if a.h == 1 then hOk = hOk + 1 elseif a.h >= 2 then hBad = hBad + 1 end
            end

            if Matches(p, filter) and filterFn(a) then
                local line = list:AddLine(p.label, p.name,
                    a and ST_TEXT[a.k] or "?", a and ST_TEXT[a.a] or "?", a and HB_TEXT[a.h] or "?")
                line.pillName = p.name
                line:SetSortValue(1, p.lower)
                line:SetSortValue(3, a and a.k or -1)
                line:SetSortValue(4, a and a.a or -1)
                line:SetSortValue(5, a and a.h or -1)
                line.Columns[3]:SetTextColor(a and ST_COL[a.k] or ST_COL[0])
                line.Columns[4]:SetTextColor(a and ST_COL[a.a] or ST_COL[0])
                line.Columns[5]:SetTextColor(a and HB_COL[a.h] or HB_COL[0])
                if p.name == keep then list:SelectItem(line) end
                shown = shown + 1
            end
        end
        list:SortByColumn(1)

        SetText(info2, ("Kill API: %d ok / %d pendentes   |   Abilities: %d ok / %d pendentes   |   Hitbox: %d ok / %d sem API   |   Exibindo %d")
            :format(kOk, kBad, aOk, aBad, hOk, hBad, shown))
    end

    filterBox.OnSelect = function(_, _, _, idx)
        filterFn = FILTERS[idx or 1][2]
        Fill()
    end
    search.OnChange = function()
        timer.Create("sherlockhns_audit_search", 0.15, 1, function()
            if IsValid(pnl) then Fill() end
        end)
    end

    refreshAudit[pnl] = Fill
    Fill()
    Request()

    local nextReq = 0
    function pnl:Think()
        if CurTime() < nextReq then return end
        nextReq = CurTime() + 5
        Request()
    end

    return pnl
end

-- ============================================================
-- Aba: Hitbox
-- ============================================================
local function Spec(box)
    if not box then return nil end
    if box.o ~= nil then return box.o, "admin" end
    if box.b ~= nil then return box.b, "codigo" end
end

local function StateText(box)
    local spec, src = Spec(box)
    if spec == nil then return "Nativa" end
    if spec == false or spec.disabled then return src == "admin" and "Desligada (admin)" or "Desligada (pill)" end
    return src == "admin" and "Ajustada (admin)" or "Definida na pill"
end

local function SizeText(box)
    return box and box.w and ("%g x %g"):format(box.w, box.h) or ""
end

function SherlockHNS.BuildHitboxTab(sheet)
    local pnl = UI.Create("DPanel", sheet)
    pnl:SetPaintBackground(false)
    pnl:DockPadding(6, 6, 6, 6)

    -- ----- Esquerda: alvos (runner + pills) -----
    local left = UI.Create("DPanel", pnl)
    left:Dock(LEFT)
    left:SetWide(430)
    left:SetPaintBackground(false)
    UI.Split(pnl, left, 430, 900)
    left:DockMargin(0, 0, 6, 0)

    local search = UI.Create("DTextEntry", left)
    search:Dock(TOP)
    search:DockMargin(0, 0, 0, 6)
    search:SetPlaceholderText("Buscar pill...")

    local list = UI.Create("DListView", left)
    list:Dock(FILL)
    list:SetMultiSelect(false)
    list:AddColumn("Alvo")
    list:AddColumn("Estado"):SetFixedWidth(130)
    list:AddColumn("Caixa"):SetFixedWidth(70)

    -- ----- Direita: editor -----
    local right = UI.Create("DPanel", pnl)
    right:Dock(FILL)
    right:SetPaintBackground(false)

    local rowBtns = UI.Row(right)

    -- Prévia 3D: modelo da pill + caixa nativa (azul) e caixa com o ajuste atual (laranja)
    local preview = SherlockHNS.HitboxPreview.Create(right)
    preview:Dock(TOP)
    preview:DockMargin(0, 0, 0, 6)
    preview:SetTall(250)

    local form = UI.Form(right)
    form:Dock(FILL)

    local title = UI.Create("DLabel", form)
    title:Dock(TOP)
    title:SetTall(22)
    title:SetFont(UI.Font(18, 700))
    title:SetTextColor(AC.accent)

    local function Note(text)
        local l = UI.Create("DLabel", form)
        l:Dock(TOP)
        l:DockMargin(0, 0, 0, 6)
        l:SetWrap(true)
        l:SetAutoStretchVertical(true)
        l:SetDark(true)
        l:SetText(text)
        return l
    end

    local status = Note("")
    local warn   = Note("")
    warn:SetTextColor(AC.warning)

    local function Slider(text, min, max, decimals)
        local sl = UI.Create("DNumSlider", form)
        sl:Dock(TOP)
        sl:DockMargin(0, 0, 0, UI.Metrics.gap)
        sl:SetText(text)
        sl:SetDark(true)
        sl:SetMin(min)
        sl:SetMax(max)
        sl:SetDecimals(decimals)
        sl:SetValue(min)
        return sl
    end

    local function Check(text)
        local c = UI.Create("DCheckBoxLabel", form)
        c:Dock(TOP)
        c:DockMargin(0, 0, 0, UI.Metrics.gap)
        c:SetText(text)
        c:SetDark(true)
        return c
    end

    local sxy     = Slider("Largura (escala X/Y)", 0.25, 4, 2)
    local sz      = Slider("Altura (escala Z)", 0.25, 4, 2)
    local pad     = Slider("Margem extra (unidades)", -32, 128, 0)
    local bullets = Check("Redirecionar tiros para esta caixa (acerta quem está na frente)")
    local hull    = Check("Usar também como colisão/movimento (hull)")
    local off     = Check("Desligar a Hitbox API nesta pill/runner (usa só a colisão nativa)")

    local help = Note("A largura/altura escalam a caixa nativa da pill (base nos pés). Ao aplicar, o ajuste do admin "
        .. "substitui qualquer hitbox definida pela própria pill. \"Restaurar\" remove o ajuste.")

    local selected -- id do alvo ({name} ou "@runner")
    local loading, dirty = false, false
    local loadedSig

    -- Spec que os controles representam agora (ainda não aplicada); nil = sem hitbox custom.
    preview.GetTarget = function() return selected end
    preview.GetSpec = function()
        if off:GetChecked() then return nil end
        local base = Spec(hb.boxes[selected])
        if base == nil and not dirty then return nil end

        local spec = istable(base) and table.Copy(base) or {}
        spec.scale = nil
        spec.scaleXY, spec.scaleZ, spec.pad = sxy:GetValue(), sz:GetValue(), pad:GetValue()
        return spec
    end

    local function Dirty() if not loading then dirty = true end end
    for _, sl in ipairs({ sxy, sz, pad }) do sl.OnValueChanged = Dirty end
    for _, c in ipairs({ bullets, hull, off }) do c.OnChange = Dirty end

    local labels = { [RUNNER] = "Runner (todos os runners)" }
    local function LabelOf(name)
        if labels[name] then return labels[name] end
        local t = pk_pills and pk_pills.getPillTable and pk_pills.getPillTable(name)
        return t and tostring(t.printName or name) or name
    end

    local function Load()
        if not selected then return end
        local box = hb.boxes[selected]
        local spec = Spec(box)
        local disabled = spec == false or (istable(spec) and spec.disabled) or false
        if not istable(spec) then spec = {} end

        loading = true
        sxy:SetValue(spec.scaleXY or spec.scale or 1)
        sz:SetValue(spec.scaleZ or spec.scale or 1)
        pad:SetValue(spec.pad or 0)
        bullets:SetChecked(spec.bullets ~= false)
        hull:SetChecked(spec.hull == true)
        off:SetChecked(disabled)
        loading, dirty = false, false

        title:SetText(LabelOf(selected))
        loadedSig = util.TableToJSON({ box and box.o, box and box.b })

        local txt = "Estado: " .. StateText(box)
        if box and box.w then txt = txt .. ("   |   caixa atual: %g x %g (largura x altura)"):format(box.w, box.h) end
        status:SetText(txt)

        local msgs = {}
        if selected == RUNNER then
            msgs[#msgs + 1] = "Vale para todo runner cuja pill não tem hitbox própria; o ajuste de uma pill tem prioridade."
        else
            local a = audit[selected]
            if a and a.h == 0 then
                msgs[#msgs + 1] = "Pill física: só tem hitbox com caixa explícita (mins/maxs); a escala não tem efeito."
            end
        end
        if istable(spec) and spec.mins and spec.maxs then
            msgs[#msgs + 1] = "Esta pill tem caixa explícita; a escala é aplicada sobre ela."
        end
        if not hb.api then
            msgs[#msgs + 1] = "A Hitbox API está desligada no servidor (hns_hitbox_api 0): nada disso tem efeito agora."
        end
        warn:SetText(table.concat(msgs, " "))
        warn:SetVisible(#msgs > 0)
        form:InvalidateLayout(true)
    end

    local function Send(act)
        if not selected then
            notification.AddLegacy("Selecione uma pill ou o runner.", NOTIFY_ERROR, 3)
            return
        end

        net.Start("sherlockhns_hitbox_admin")
        net.WriteUInt(act, 2)
        net.WriteString(selected)
        if act == ACT.SET then
            net.WriteFloat(sxy:GetValue())
            net.WriteFloat(sz:GetValue())
            net.WriteFloat(pad:GetValue())
            net.WriteBool(bullets:GetChecked())
            net.WriteBool(hull:GetChecked())
            net.WriteBool(off:GetChecked())
        end
        net.SendToServer()
        dirty = false
    end

    UI.Button(rowBtns, "Aplicar", function() Send(ACT.SET) end)
    UI.Button(rowBtns, "Restaurar padrão", function() Send(ACT.CLEAR) end)

    -- ----- Lista -----
    local pills = AllPills()

    local function Fill()
        local filter = string.lower(search:GetValue() or "")
        local keep = selected

        list:Clear()

        local function Add(name, label, sortKey)
            local box = hb.boxes[name]
            local line = list:AddLine(label, StateText(box), SizeText(box))
            line.pillName = name
            line:SetSortValue(1, sortKey)
            if name == keep then list:SelectItem(line) end
        end

        Add(RUNNER, "★ " .. labels[RUNNER], "")
        for _, p in ipairs(pills) do
            if Matches(p, filter) then Add(p.name, p.label, p.lower) end
        end
        list:SortByColumn(1)
    end

    list.OnRowSelected = function(_, _, line)
        if selected == line.pillName then return end
        selected = line.pillName
        Load()
    end

    search.OnChange = function()
        timer.Create("sherlockhns_hitbox_search", 0.15, 1, function()
            if IsValid(pnl) then Fill() end
        end)
    end

    -- Sync novo: atualiza a lista e recarrega o editor, a menos que haja edição em andamento.
    refreshHb[pnl] = function()
        Fill()
        if not selected then return end
        local box = hb.boxes[selected]
        if not dirty and util.TableToJSON({ box and box.o, box and box.b }) ~= loadedSig then Load() end
    end

    selected = RUNNER
    Fill()
    Load()
    Request()

    local nextReq = 0
    function pnl:Think()
        if CurTime() < nextReq then return end
        nextReq = CurTime() + 5
        Request()
    end

    return pnl
end
