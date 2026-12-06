local frame
local whitelist = {}
local pillHealth, juggerWeapons = {}, {}
local spawns = { killer = nil, runners = {} }
local spawnInfo

-- Última aba aberta (sobrevive ao fechar o painel e, via convar, a reiniciar o jogo)
local cvLastTab = CreateClientConVar("sherlockhns_admin_lasttab", "Partida", true, false)
local lastTab = cvLastTab:GetString()

-- ===== Envio =====
local function SendConfig(key, value)
    net.Start("sherlockhns_admin_config")
    net.WriteString(key)
    net.WriteFloat(value)
    net.SendToServer()
end

local function SendAction(action)
    net.Start("sherlockhns_admin_action")
    net.WriteString(action)
    net.SendToServer()
end

local function SendPills(names, enabled)
    if #names == 0 then return end
    net.Start("sherlockhns_admin_pill")
    net.WriteBool(enabled)
    net.WriteUInt(#names, 16)
    for _, n in ipairs(names) do net.WriteString(n) end
    net.SendToServer()
end

net.Receive("sherlockhns_admin_sync", function()
    whitelist = {}
    for _, name in ipairs(net.ReadTable()) do whitelist[name] = true end
    pillHealth = net.ReadTable() or {}
    juggerWeapons = net.ReadTable() or {}
    SherlockHNS.AdminJuggerWeapons = juggerWeapons
    if SherlockHNS.RefreshJuggerWeaponLists then SherlockHNS.RefreshJuggerWeaponLists() end
    if IsValid(frame) and frame.Refresh then frame:Refresh() end
    if IsValid(frame) and frame.RefreshHealth then frame:RefreshHealth() end
end)

local function SendPillHealth(name, hp)
    net.Start("sherlockhns_admin_pill_health")
    net.WriteString(name)
    net.WriteUInt(math.Clamp(math.floor(tonumber(hp) or 0), 0, 65535), 16)
    net.SendToServer()
end

net.Receive("sherlockhns_admin_spawns", function()
    spawns = net.ReadTable()
    spawns.runners = spawns.runners or {}
    if IsValid(spawnInfo) then
        spawnInfo:SetText(string.format("Killer: %s   |   Runners: %d pontos",
            spawns.killer and "definido" or "não definido", #spawns.runners))
    end
end)

-- ===== Auditoria (Kill API / Abilities API) =====
local audit   = {} -- [pill] = { k, a }
local ST_TEXT = { [0] = "-", "OK", "Não", "Parcial" }
local UI      = SherlockHNS.UI
local AC      = UI.Colors
local ST_COL  = { [0] = AC.subtle, AC.success, AC.danger, AC.warning }

net.Receive("sherlockhns_pillaudit_sync", function()
    local n = net.ReadUInt(16)
    local list = util.JSONToTable(util.Decompress(net.ReadData(n)) or "") or {}
    audit = {}
    for _, e in ipairs(list) do audit[e.n] = { k = e.k, a = e.a } end
    if IsValid(frame) and frame.Refresh then frame:Refresh() end
end)

local function Pending(p)
    local a = audit[p.name]
    return a ~= nil and (a.k >= 2 or a.a >= 2)
end

-- Atualiza as colunas Kill/Abil. só quando o estado da auditoria mudou
local function SetPillAudit(line, p)
    local a = audit[p.name]
    local k, ab = a and a.k or -1, a and a.a or -1
    if line.auditK == k and line.auditA == ab then return end
    line.auditK, line.auditA = k, ab
    line:SetColumnText(3, a and ST_TEXT[a.k] or "?")
    line:SetColumnText(4, a and ST_TEXT[a.a] or "?")
    line.Columns[3]:SetTextColor(a and ST_COL[a.k] or ST_COL[0])
    line.Columns[4]:SetTextColor(a and ST_COL[a.a] or ST_COL[0])
end

local function AddPillLine(list, p)
    local line = list:AddLine(p.label, p.name, "", "")
    line:SetSortValue(1, p.lower)
    line.pillName = p.name
    SetPillAudit(line, p)
    return line
end

hook.Add("PostDrawTranslucentRenderables", "HNS_DrawSpawns", function()
    if not IsValid(frame) or not frame:IsVisible() then return end

    local function Marker(sp, col)
        local pos = Vector(sp.x, sp.y, sp.z)
        render.DrawWireframeBox(pos, angle_zero, Vector(-16, -16, 0), Vector(16, 16, 72), col, true)
        local top = pos + Vector(0, 0, 36)
        render.DrawLine(top, top + Angle(0, sp.yaw, 0):Forward() * 40, col, true)
    end

    if spawns.killer then Marker(spawns.killer, Color(200, 80, 255)) end
    for _, sp in ipairs(spawns.runners or {}) do Marker(sp, Color(80, 160, 255)) end

    if GetGlobalBool("hns_menucam_set", false) then
        local pos, ang = GetGlobalVector("hns_menucam_pos"), GetGlobalAngle("hns_menucam_ang")
        render.DrawWireframeBox(pos, ang, Vector(-8, -6, -6), Vector(8, 6, 6), Color(255, 200, 40), true)
        render.DrawLine(pos, pos + ang:Forward() * 48, Color(255, 200, 40), true)
    end
end)

hook.Add("HUDPaint", "HNS_DrawSpawnLabels", function()
    if not IsValid(frame) or not frame:IsVisible() then return end

    local function Label(sp, text, col)
        local s = Vector(sp.x, sp.y, sp.z + 80):ToScreen()
        if s.visible then
            local font = SherlockHNS.UI.Font(13, 800)
            surface.SetFont(font)
            local tw = surface.GetTextSize(text)
            SherlockHNS.UI.DrawBadge(text, s.x - tw / 2 - SherlockHNS.UI.S("sm"), s.y, col, false, font)
        end
    end

    if spawns.killer then Label(spawns.killer, "KILLER", AC.killer) end
    for i, sp in ipairs(spawns.runners or {}) do
        Label(sp, "Runner #" .. i, AC.runner)
    end
end)

-- ===== Dados =====
local function GetAllPills()
    local out = {}
    if not (pk_pills and pk_pills.Forms) then return out end

    for name, t in pairs(pk_pills.Forms) do
        if t.printName then
            local label = tostring(t.printName)
            out[#out + 1] = { name = name, label = label, lower = label:lower(), lname = name:lower() }
        end
    end
    table.sort(out, function(a, b) return a.lower < b.lower end)
    return out
end

local function SelectedNames(list)
    local names = {}
    for _, line in ipairs(list:GetSelected()) do
        names[#names + 1] = line:GetColumnText(2)
    end
    return names
end

-- ===== Aba: Partida =====
local function AddCheck(parent, text, value, onChange)
    local c = SherlockHNS.UI.Create("DCheckBoxLabel", parent)
    c:Dock(TOP)
    c:DockMargin(0, 0, 0, SherlockHNS.UI.Metrics.gap)
    c:SetText(text)
    c:SetDark(true)
    c:SetValue(value)
    -- definido depois do SetValue para não enviar na abertura
    function c:OnChange(val)
        SendConfig(onChange.key, val and 1 or 0)
        if onChange.after then onChange.after(val) end
    end
    return c
end

local function AddSlider(parent, s, value)
    local sl = SherlockHNS.UI.Create("DNumSlider", parent)
    sl:Dock(TOP)
    sl:DockMargin(0, 0, 0, SherlockHNS.UI.Metrics.gap)
    sl:SetText(s.label)
    sl:SetDark(true)
    sl:SetMin(s.min)
    sl:SetMax(s.max)
    sl:SetDecimals(0)
    sl:SetValue(value)
    -- definido depois do SetValue para não disparar envio na abertura
    sl.OnValueChanged = function(_, v)
        timer.Create("sherlockhns_slider_" .. s.key, 0.4, 1, function() SendConfig(s.key, v) end)
    end
    return sl
end

local function ConfigValue(s)
    return GetGlobalInt("sherlockhns_cfg_" .. s.key, s.default)
end

-- Página com formulário rolável (padding padrão + scroll)
local function FormPage(sheet)
    local M = UI.Metrics
    local pnl = UI.Create("DPanel", sheet)
    pnl:SetPaintBackground(false)
    pnl:DockPadding(M.pad, M.pad, M.pad, M.pad)

    local scroll = UI.Form(pnl)
    scroll:Dock(FILL)
    scroll:DockPadding(0, 0, M.gap, 0)
    return pnl, scroll
end

local function SettingByKey(list, key)
    for _, s in ipairs(list) do
        if s.key == key then return s end
    end
end

-- ===== Página: Partida › Rodada =====
local function BuildMatchTab(sheet)
    local M = UI.Metrics
    local pnl, scroll = FormPage(sheet)

    -- ações ficam sempre visíveis, acima das seções
    -- (estado da rodada e "Partida automática" ficam na barra lateral)
    local row = UI.Row(pnl, TOP)
    row:DockMargin(0, 0, 0, M.pad)
    for _, def in ipairs({
        { "Iniciar rodada", "start" }, { "Iniciar sem killer", "startnokiller" },
        { "Cancelar rodada", "cancel" }, { "Resetar último killer", "clearlast" },
    }) do
        UI.Button(row, def[1], function() SendAction(def[2]) end)
    end

    local times = UI.Section(scroll, "admin/match/round", "Tempos da rodada", true)
    local bonus = UI.Section(scroll, "admin/match/bonus", "Bônus por eliminação", true)
    local rules = UI.Section(scroll, "admin/match/rules", "Regras", true)

    -- ----- Tempos -----
    for _, s in ipairs(SherlockHNS.TimeSettings) do
        if s.key ~= "KillerAuraTime" and s.key ~= "KillTimeBonusTime" then
            AddSlider(times, s, ConfigValue(s))
        end
    end

    -- ----- Bônus: a opção e o tempo dela ficam juntos -----
    local bonusSlider
    local bonusOn = GetGlobalBool("sherlockhns_kill_time_bonus_on", false)
    AddCheck(bonus, "Adicionar tempo ao matar um runner", bonusOn, {
        key = "KillTimeBonusOn",
        after = function(val) if IsValid(bonusSlider) then bonusSlider:SetEnabled(val) end end,
    })
    local bs = SettingByKey(SherlockHNS.TimeSettings, "KillTimeBonusTime")
    if bs then
        bonusSlider = AddSlider(bonus, bs, ConfigValue(bs))
        bonusSlider:SetEnabled(bonusOn)
    end

    -- ----- Regras -----
    AddCheck(rules, "Friendly fire entre jogadores do mesmo time",
        GetGlobalBool("sherlockhns_friendly_fire", false), { key = "FriendlyFire" })
    AddCheck(rules, "Bloquear troca de skin (Outfitter) durante a partida",
        GetGlobalBool("sherlockhns_lock_skin", true), { key = "LockSkinInMatch" })

    return pnl
end

-- ===== Página: Killers › Regras =====
local function BuildKillerRulesTab(sheet)
    local pnl, scroll = FormPage(sheet)

    local amount = UI.Section(scroll, "admin/killers/amount", "Quantidade de killers", true)
    local aura   = UI.Section(scroll, "admin/killers/aura", "Aura e heartbeat", true)

    local dynamic = GetGlobalBool("sherlockhns_dynkillers", true)
    local count
    AddCheck(amount, "Killers dinâmicos (1 a cada 10 runners)", dynamic, {
        key = "DynamicKillers",
        after = function(val) if IsValid(count) then count:SetEnabled(not val) end end,
    })
    local ks = SherlockHNS.KillerCountSetting
    count = AddSlider(amount, ks, ConfigValue(ks))
    count:SetEnabled(not dynamic) -- slider só vale no modo fixo

    local as = SettingByKey(SherlockHNS.TimeSettings, "KillerAuraTime")
    if as then AddSlider(aura, as, ConfigValue(as)) end
    AddCheck(aura, "Heartbeat silencioso quando o killer está agachado",
        GetGlobalBool("sherlockhns_hb_crouch_silent", true), { key = "HeartbeatCrouchSilent" })

    -- force field e cooldown: cada um na sua seção
    for _, group in ipairs({
        { "forcefield", "Force field", SherlockHNS.ForceField },
        { "cooldown", "Cooldown do killer", SherlockHNS.Cooldown },
    }) do
        local source = group[3]
        local body = UI.Section(scroll, "admin/killers/" .. group[1], group[2], false)
        for _, t in ipairs(source.Toggles) do AddCheck(body, t.label, source.Toggle(t.key), { key = t.key }) end
        for _, s in ipairs(source.Settings) do AddSlider(body, s, source.Num(s.key)) end
    end

    return pnl
end

-- ===== Página: Comunicação › Chat e voz =====
local function BuildChatTab(sheet)
    local pnl, scroll = FormPage(sheet)

    local chat  = UI.Section(scroll, "admin/comm/chat", "Chat", true)
    local voice = UI.Section(scroll, "admin/comm/voice", "Voz", true)

    AddCheck(chat, "Separar chat (vivos / mortos / global só admin)",
        GetGlobalBool("sherlockhns_chat_sep", true), { key = "ChatSeparation" })
    AddCheck(chat, "Chat do site visível para todos (mesmo com a separação ligada)",
        GetGlobalBool("sherlockhns_sitechat_all", false), { key = "SiteChatToAll" })

    AddCheck(voice, "Voz: oclusão por paredes (trace por par)",
        GetGlobalBool("sherlockhns_voice_occ", false), { key = "VoiceOcclusion" })
    for _, s in ipairs(SherlockHNS.VoiceSettings) do AddSlider(voice, s, ConfigValue(s)) end

    return pnl
end

-- ===== Aba: Lanterna (só aparece com o gamemode que tem a bodycam) =====
local function BuildFlashlightTab(sheet)
    local flash = SherlockHNS.Flashlight
    local pnl, scroll = FormPage(sheet)

    local section = UI.Section(scroll, "admin/flashlight/bodycam", "Lanterna estilo bodycam", true)
    for _, t in ipairs(flash.Toggles) do AddCheck(section, t.label, flash.Toggle(t.key), { key = t.key }) end
    for _, s in ipairs(flash.Settings) do AddSlider(section, s, flash.Num(s.key)) end

    return pnl
end

-- ===== Aba: Pills =====
local function MakeList(parent)
    local l = SherlockHNS.UI.Create("DListView", parent)
    l:SetMultiSelect(true)
    l:AddColumn("Pill")
    l:AddColumn("ID")
    l:AddColumn("Kill"):SetFixedWidth(52)
    l:AddColumn("Abil."):SetFixedWidth(52)
    return l
end

local function BuildPillsTab(sheet, owner)
    local pnl = SherlockHNS.UI.Create("DPanel", sheet)
    pnl:SetPaintBackground(false)
    pnl:DockPadding(6, 6, 6, 6)

    local search = SherlockHNS.UI.Create("DTextEntry", pnl)
    search:Dock(TOP)
    search:DockMargin(0, 0, 0, 6)
    search:SetPlaceholderText("Buscar pill...")

    local only = SherlockHNS.UI.Create("DCheckBoxLabel", pnl)
    only:Dock(TOP)
    only:DockMargin(0, 0, 0, 6)
    only:SetText("Só pills não convertidas (Kill API / Abilities API)")
    only:SetDark(true)

    local info = SherlockHNS.UI.Create("DLabel", pnl)
    info:Dock(TOP)
    info:DockMargin(0, 0, 0, 6)
    info:SetTall(18)
    info:SetDark(true)

    local bottom = SherlockHNS.UI.Row(pnl)

    local lists = SherlockHNS.UI.Create("DPanel", pnl)
    lists:Dock(FILL)
    lists:SetPaintBackground(false)

    local left = MakeList(lists)
    left:Dock(LEFT)
    left:SetWide(440)
    SherlockHNS.UI.Split(lists, left, 620, 700)
    left:DockMargin(0, 0, 6, 0)

    local right = MakeList(lists)
    right:Dock(FILL)

    -- Atualização otimista: move as linhas na hora, sem esperar o sync do servidor
    -- (o sync que chega depois confirma ou corrige o estado).
    local function Move(names, enabled)
        if #names == 0 then return end
        SendPills(names, enabled)
        for _, n in ipairs(names) do whitelist[n] = enabled or nil end
        owner:Refresh()
    end

    left.DoDoubleClick  = function(_, _, line) Move({ line:GetColumnText(2) }, true) end
    right.DoDoubleClick = function(_, _, line) Move({ line:GetColumnText(2) }, false) end

    SherlockHNS.UI.Button(bottom, "Adicionar ▶", function() Move(SelectedNames(left), true) end)
    SherlockHNS.UI.Button(bottom, "◀ Remover", function() Move(SelectedNames(right), false) end)
    SherlockHNS.UI.Button(bottom, "Limpar tudo", function() SendAction("clearpills") end)

    local allPills = GetAllPills()
    local killOk, killPend, abOk, abPend = 0, 0, 0, 0

    function info:Think()
        local ghost = GetGlobalBool("sherlockhns_specghost_on", false)
        local txt = ("Whitelist - Kill API: %d ok / %d pendentes   Abilities: %d ok / %d pendentes   |   Espectador legado: %s")
            :format(killOk, killPend, abOk, abPend, ghost and "ATIVO" or "inativo")
        -- SetText invalida o layout; só chama quando o texto muda (não a cada frame)
        if txt ~= self.txt then
            self.txt = txt
            self:SetText(txt)
        end
    end

    -- Linhas existentes por pill: [name] = { list = left|right, line = DListView_Line }.
    -- O Refresh só move/cria/remove o que mudou, em vez de recriar as centenas de
    -- linhas a cada sync (era isso que travava ao adicionar pills na whitelist).
    local rows = {}

    function owner:Refresh()
        local filter = string.lower(search:GetValue() or "")
        local pendingOnly = only:GetChecked()
        local added = { [left] = false, [right] = false }
        killOk, killPend, abOk, abPend = 0, 0, 0, 0

        for _, p in ipairs(allPills) do
            local inWl = whitelist[p.name]
            local a = audit[p.name]
            if inWl and a then
                if a.k == 1 then killOk = killOk + 1 elseif a.k >= 2 then killPend = killPend + 1 end
                if a.a == 1 then abOk = abOk + 1 elseif a.a >= 2 then abPend = abPend + 1 end
            end

            local target
            if (not pendingOnly or Pending(p)) and (filter == ""
                or p.lower:find(filter, 1, true) or p.lname:find(filter, 1, true)) then
                target = inWl and right or left
            end

            local row = rows[p.name]
            if row and (row.list ~= target or not IsValid(row.line)) then
                if IsValid(row.line) then row.list:RemoveLine(row.line:GetID()) end
                rows[p.name], row = nil, nil
            end

            if target then
                if row then
                    SetPillAudit(row.line, p)
                else
                    rows[p.name] = { list = target, line = AddPillLine(target, p) }
                    added[target] = true
                end
            end
        end

        -- AddLine coloca no fim; reordena só a lista que recebeu linhas
        for list, dirty in pairs(added) do
            if dirty then list:SortByColumn(1) end
        end
    end

    -- busca com pequeno atraso para não reconstruir a lista a cada tecla
    search.OnChange = function()
        timer.Create("sherlockhns_admin_pillsearch", 0.15, 1, function()
            if IsValid(pnl) then owner:Refresh() end
        end)
    end
    only.OnChange = function() owner:Refresh() end

    return pnl
end

-- ===== Página: Pills › Movimento (velocidades, compatibilização e slide) =====
local function BuildMovementTab(sheet)
    local pnl = UI.Create("DPanel", sheet)
    pnl:SetPaintBackground(false)

    local inner = UI.Create("DPropertySheet", pnl)
    inner:Dock(FILL)
    inner:AddSheet("Velocidades", SherlockHNS.BuildSpeedsTab(inner), "icon16/lightning.png")
    inner:AddSheet("Compatibilização", SherlockHNS.BuildSpeedNormTab(inner), "icon16/arrow_join.png")
    if SherlockHNS.Slide and SherlockHNS.BuildSlideTab then
        inner:AddSheet("Slide", SherlockHNS.BuildSlideTab(inner), "icon16/arrow_right.png")
    end
    UI.RememberSheet(inner, "admin/movement")

    return pnl
end

-- ===== Página: Pills › Vida das pills =====
local function BuildPillHealthTab(sheet, owner)
    local hpPanel = UI.Create("DPanel", sheet)
    hpPanel:SetPaintBackground(false)
    hpPanel:DockPadding(8, 8, 8, 8)
    local hint = UI.Create("DLabel", hpPanel)
    hint:Dock(TOP)
    hint:SetTall(24)
    hint:SetDark(true)
    hint:SetText("Selecione uma pill e defina a vida máxima. Use 0 para voltar ao valor original do pack.")
    local hpList = UI.Create("DListView", hpPanel)
    hpList:Dock(FILL)
    hpList:AddColumn("Pill")
    hpList:AddColumn("Vida configurada"):SetFixedWidth(120)
    -- cria as linhas uma vez; nos syncs seguintes só atualiza o valor da vida
    local hpLines = {}
    function owner:RefreshHealth()
        if next(hpLines) == nil then
            for _, pill in ipairs(GetAllPills()) do
                local line = hpList:AddLine(pill.label, "")
                line.pillName = pill.name
                hpLines[pill.name] = line
            end
        end
        for name, line in pairs(hpLines) do
            if IsValid(line) then
                local text = tostring(pillHealth[name] or "padrão")
                if line:GetColumnText(2) ~= text then line:SetColumnText(2, text) end
            end
        end
    end
    owner:RefreshHealth()

    local hpRow = UI.Row(hpPanel)
    local hpEntry = UI.Create("DTextEntry", hpRow)
    hpEntry:Dock(LEFT)
    hpEntry:SetWide(120)
    hpEntry:SetPlaceholderText("Vida (0 = padrão)")
    hpList.OnRowSelected = function(_, _, line)
        hpEntry:SetText(tostring(pillHealth[line.pillName] or 0))
    end
    local hpSave = UI.Button(hpRow, "Aplicar vida")
    hpSave.DoClick = function()
        local line = hpList:GetSelectedLine()
        local selected = line and hpList:GetLine(line)
        if selected then SendPillHealth(selected.pillName, hpEntry:GetValue()) end
    end

    return hpPanel
end

local function BuildSpawnsTab(sheet)
    local pnl = SherlockHNS.UI.Form(sheet)
    pnl.Paint = nil
    pnl:DockPadding(10, 10, 10, 10)

    spawnInfo = SherlockHNS.UI.Create("DLabel", pnl)
    spawnInfo:Dock(TOP)
    spawnInfo:SetTall(24)
    spawnInfo:SetFont(UI.Font(16, 700))
    spawnInfo:SetDark(true)
    spawnInfo:SetText("Mapa: " .. game.GetMap())

    local hint = SherlockHNS.UI.Create("DLabel", pnl)
    hint:Dock(TOP)
    hint:SetTall(36)
    hint:SetWrap(true)
    hint:SetDark(true)
    hint:SetText("O ponto é salvo onde você está e na direção em que olha. " ..
        "Fica gravado para este mapa.")

    for _, group in ipairs({
        { "killer", "Spawn do killer", {
            { "Definir aqui", "setkiller" }, { "Ir ao spawn", "tpkiller" }, { "Limpar", "clearkillerspawn" } } },
        { "runners", "Spawns dos runners", {
            { "Adicionar aqui", "addrunner" }, { "Remover último", "delrunner" }, { "Limpar todos", "clearrunners" } } },
        { "camera", "Câmera do menu", {
            { "Definir aqui", "setmenucam" }, { "Ir à câmera", "tpmenucam" }, { "Limpar", "clearmenucam" } } },
    }) do
        local body = SherlockHNS.UI.Section(pnl, "admin/spawns/" .. group[1], group[2], true)
        local row = SherlockHNS.UI.Row(body, TOP)
        for _, def in ipairs(group[3]) do
            SherlockHNS.UI.Button(row, def[1], function() SendAction(def[2]) end)
        end
    end

    return pnl
end


local frame
local activeId
local matCache = {}

local function Icon(path)
    if not path then return nil end
    matCache[path] = matCache[path] or Material(path)
    return matCache[path]
end

-- ===== Catálogo de páginas =====
-- id        : chave salva em sherlockhns_admin_lasttab (mantém os nomes antigos)
-- keys      : palavras extras para a busca
-- visible() : opcional, esconde do menu
local function BuildNav()
    local S = SherlockHNS

    local groups = {
        {
            title = "Partida",
            items = {
                {
                    id = "Partida",
                    label = "Rodada",
                    icon = "icon16/clock.png",
                    keys = "controle partida automática iniciar cancelar tempo bônus friendly fire skin outfitter",
                    build = function(p) return BuildMatchTab(p) end
                },
                {
                    id = "Mutações",
                    label = "Mutações",
                    icon = "icon16/lightning.png",
                    keys = "breu bhop infecção juggernaut armas rotation 2x speed velocidade",
                    build = function(p) return S.BuildMutationsTab(p) end
                },
                {
                    id = "Mapas",
                    label = "Mapas",
                    icon = "icon16/map.png",
                    keys = "votação rotação trocar mapa",
                    build = function(p) return S.BuildMapsTab(p) end
                },
                {
                    id = "Spawns",
                    label = "Spawns e câmera",
                    icon = "icon16/flag_blue.png",
                    keys = "spawn killer runner câmera menu",
                    build = function(p) return BuildSpawnsTab(p) end
                },
                {
                    id = "Lanterna",
                    label = "Lanterna",
                    icon = "icon16/lightbulb.png",
                    keys = "bodycam facho brilho alcance balanço",
                    visible = function() return S.Flashlight ~= nil end,
                    build = function(p) return BuildFlashlightTab(p) end
                },
            },
        },
        {
            title = "Killers",
            items = {
                {
                    id = "KillerRules",
                    label = "Regras dos killers",
                    icon = "icon16/user_red.png",
                    keys = "quantidade dinâmicos aura heartbeat agachado force field cooldown proteção",
                    build = function(p) return BuildKillerRulesTab(p) end
                },
                {
                    id = "Killers",
                    label = "Seleção e fila",
                    icon = "icon16/group.png",
                    keys = "fixar bloquear sorteio fila partner elegibilidade",
                    build = function(p) return S.BuildKillersTab(p) end
                },
            },
        },
        {
            title = "Pills",
            items = {
                {
                    id = "Pills (whitelist)",
                    label = "Whitelist",
                    icon = "icon16/pill.png",
                    keys = "auditoria kill api abilities habilidades espectador",
                    build = function(p, f) return BuildPillsTab(p, f) end
                },
                {
                    id = "Movimento",
                    label = "Velocidade e movimento",
                    icon = "icon16/arrow_right.png",
                    keys = "velocidades compatibilização normalização slide deslizar",
                    build = function(p) return BuildMovementTab(p) end
                },
                {
                    id = "VidaPills",
                    label = "Vida das pills",
                    icon = "icon16/heart.png",
                    keys = "hp vida máxima",
                    build = function(p, f) return BuildPillHealthTab(p, f) end
                },
            },
        },
        {
            title = "Jogadores",
            items = {
                {
                    id = "Jogadores",
                    label = "Jogadores online",
                    icon = "icon16/user.png",
                    keys = "reviver matar jail ir trazer killer",
                    build = function(p) return S.BuildPlayersTab(p) end
                },
                {
                    id = "Moderação",
                    label = "Moderação",
                    icon = "icon16/shield.png",
                    keys = "ban warn kick nota histórico prova recentes",
                    build = function(p) return S.BuildModerationTab(p) end
                },
                {
                    id = "AFK",
                    label = "AFK",
                    icon = "icon16/user_delete.png",
                    keys = "ausente votação isenção",
                    build = function(p) return S.BuildAfkTab(p) end
                },
                {
                    id = "Tags",
                    label = "Tags",
                    icon = "icon16/tag_blue.png",
                    keys = "cargo cor prioridade chat",
                    build = function(p) return S.BuildTagsTab(p) end
                },
            },
        },
        {
            title = "Partners",
            items = {
                {
                    id = "Partner",
                    label = "Partners e códigos",
                    icon = "icon16/star.png",
                    keys = "revives código vip limites",
                    build = function(p) return S.BuildPartnerTab(p) end
                },
                {
                    id = "Exclusivos",
                    label = "Conteúdo exclusivo",
                    icon = "icon16/lock.png",
                    keys = "pill lms música partner vip exclusivo bloquear",
                    build = function(p) return S.BuildExclusiveTab(p) end
                },
                {
                    id = "Itens",
                    label = "Armas e itens",
                    icon = "icon16/gun.png",
                    keys = "arma swep lanterna lampião câmera visão noturna mãos catálogo item partner",
                    build = function(p)
                        if S.BuildItemsTab then return S.BuildItemsTab(p) end
                        local l = vgui.Create("DLabel", p)
                        l:SetText("Este recurso ainda não está instalado no gamemode do servidor.")
                        l:Dock(TOP)
                        return l
                    end
                },
            },
        },
        {
            title = "Comunicação",
            items = {
                {
                    id = "Chat",
                    label = "Chat e voz",
                    icon = "icon16/comments.png",
                    keys = "separar mortos vivos global site oclusão paredes alcance",
                    build = function(p) return BuildChatTab(p) end
                },
                {
                    id = "Anúncio",
                    label = "Anúncio",
                    icon = "icon16/bell.png",
                    keys = "aviso título",
                    build = function(p) return S.BuildAnnounceTab(p) end
                },
                {
                    id = "Enquete",
                    label = "Enquete",
                    icon = "icon16/chart_bar.png",
                    keys = "votação pergunta",
                    build = function(p) return S.BuildPollTab(p) end
                },
            },
        },
    }

    -- Abas nativas do spawnmenu (Props, Veículos, Armas, Pills)
    local create = { title = "Criar", items = {} }
    for _, def in ipairs(S.Creation.Tabs) do
        create.items[#create.items + 1] = {
            id    = def.name,
            label = def.pillBar and "Pills (spawn)" or def.name,
            icon  = def.icon,
            keys  = "spawn criar " .. def.name,
            noIndex = true, -- navegador de conteúdo, não tem opções
            build = function(p) return S.BuildCreationTab(p, def) end,
        }
    end
    groups[#groups + 1] = create

    groups[#groups + 1] = {
        title = "Servidor",
        items = {
            {
                id = "Conteúdo",
                label = "Regras e créditos",
                icon = "icon16/book_edit.png",
                keys = "menu texto",
                build = function(p) return S.BuildContentTab(p) end,
                visible = function() return LocalPlayer():IsSuperAdmin() end
            },
        },
    }

    for _, g in ipairs(groups) do
        for _, it in ipairs(g.items) do it.group = g.title end
    end
    return groups
end

-- ===== Busca =====
-- minúsculas e sem acentos, para "configuracao" achar "Configuração"
local ACCENTS = {
    ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a",
    ["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ã"] = "a", ["Ä"] = "a",
    ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["É"] = "e", ["È"] = "e", ["Ê"] = "e",
    ["í"] = "i", ["ì"] = "i", ["î"] = "i", ["Í"] = "i", ["Ì"] = "i", ["Î"] = "i",
    ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o",
    ["Ó"] = "o", ["Ò"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ö"] = "o",
    ["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["Ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u",
    ["ç"] = "c", ["Ç"] = "c", ["ñ"] = "n", ["Ñ"] = "n",
}

local function Normalize(s)
    return (string.lower(tostring(s or "")):gsub("\195[\128-\191]", ACCENTS))
end

-- todas as palavras da busca precisam aparecer no texto
local function Words(q)
    local out = {}
    for w in string.gmatch(Normalize(q), "%S+") do out[#out + 1] = w end
    return out
end

local function HasAll(hay, words)
    for _, w in ipairs(words) do
        if not string.find(hay, w, 1, true) then return false end
    end
    return true
end

-- Coleta as opções de uma página percorrendo os controles criados por ela.
-- Cada opção guarda o caminho até ela (sub-abas e seções) para poder ser aberta depois.
local SKIP = {
    DListView = true, DTextEntry = true, DComboBox = true, DVScrollBar = true,
    DHorizontalScroller = true, DMenu = true, DImage = true, DModelPanel = true,
}
local MAX_LABEL = 70

local function DynamicLabel(p)
    local base = vgui.GetControlTable("DLabel")
    return p.Think ~= (base and base.Think)
end

local function Collect(root, out)
    local function Add(text, panel, ctx, isLabel)
        text = string.Trim(tostring(text or ""))
        if text == "" or string.sub(text, 1, 1) == "#" then return end
        if isLabel and (#text > MAX_LABEL or string.find(text, "\n", 1, true)) then return end
        out[#out + 1] = { text = text, norm = Normalize(text), panel = panel, crumbs = ctx.crumbs, openers = ctx.openers }
    end

    local function Extend(ctx, crumb, opener)
        local crumbs, openers = table.Copy(ctx.crumbs), table.Copy(ctx.openers)
        crumbs[#crumbs + 1] = crumb
        openers[#openers + 1] = opener
        return { crumbs = crumbs, openers = openers }
    end

    local function Walk(p, ctx)
        if not IsValid(p) then return end
        local cls = p.ClassName

        if SKIP[cls] then return end

        if p.hnsSection then
            local sec = p.hnsSection
            local inner = Extend(ctx, sec.title, { section = sec })
            Add(sec.title, sec.box, inner)
            Walk(sec.body, inner)
            return
        end

        if cls == "DPropertySheet" then
            for _, item in ipairs(p:GetItems()) do
                local inner = Extend(ctx, item.Name, { sheet = p, tab = item.Tab })
                Add(item.Name, item.Panel, inner)
                Walk(item.Panel, inner)
            end
            return
        end

        if cls == "DCheckBoxLabel" or cls == "DNumSlider" then
            if IsValid(p.Label) then Add(p.Label:GetText(), p, ctx) end
            return
        end
        if cls == "DButton" then Add(p:GetText(), p, ctx); return end
        if cls == "DLabel" then
            if not DynamicLabel(p) then Add(p:GetText(), p, ctx, true) end
            return
        end

        for _, child in ipairs(p:GetChildren()) do Walk(child, ctx) end
    end

    Walk(root, { crumbs = {}, openers = {} })
end

local function ClosePanel()
    SherlockHNS.Creation.Detach()
    if IsValid(frame) then frame:Remove() end
    frame = nil
end

local function OpenPanel()
    ClosePanel()
    local C = UI.Colors

    frame = UI.Create("DFrame")
    frame:SetTitle("Sherlock HnS — Painel de administração")
    UI.Window(frame, 1500, 900, 80)
    frame:Center()
    frame:SetDraggable(false)
    frame:ShowCloseButton(false)
    frame:MakePopup()
    frame:SetKeyboardInputEnabled(false) -- só liga quando um campo de texto ganha foco
    frame.hang = false

    local groups = BuildNav()
    local byId = {}
    for _, g in ipairs(groups) do
        for _, it in ipairs(g.items) do byId[it.id] = it end
    end

    -- ===== Sidebar =====
    local side = UI.Create("DPanel", frame)
    side:Dock(LEFT)
    side:SetWide(220)
    side:DockMargin(0, 0, 6, 0)
    side.Paint = function(_, w, h) UI.DrawBox(0, 0, w, h, C.surface, C.border, UI.R("md")) end
    side:DockPadding(8, 8, 8, 8)

    -- status da rodada (sempre visível): estado em destaque, mapa e contagem abaixo
    local status = UI.Create("DPanel", side)
    status:Dock(TOP)
    status:SetTall(64)
    function status:Paint(w, h)
        draw.RoundedBox(UI.R("sm"), 0, 0, w, h, C.background)
        surface.SetDrawColor(C.accent)
        surface.DrawRect(0, 6, 3, h - 12)
        local lines = self.lines or {}
        draw.SimpleText(UI.Fit(lines[1] or "", UI.Font(15, 800), w - 20), UI.Font(15, 800), 12, 8, C.accent)
        draw.SimpleText(UI.Fit(lines[2] or "", UI.Font(13), w - 20), UI.Font(13), 12, 27, C.text)
        draw.SimpleText(UI.Fit(lines[3] or "", UI.Font(13), w - 20), UI.Font(13), 12, 44, C.muted)
    end
    function status:SetText(txt) self.lines = string.Explode("\n", txt) end
    function status:Think()
        local state = GetGlobalInt("sherlockhns_state", ROUND_WAITING)
        local endAt = GetGlobalFloat("sherlockhns_state_end", 0)
        local alive = 0
        for _, p in ipairs(team.GetPlayers(TEAM_HIDERS)) do
            if p:Alive() then alive = alive + 1 end
        end

        local t = SherlockHNS.StateNames[state] or "?"
        if endAt > 0 then t = t .. " (" .. math.max(0, math.ceil(endAt - CurTime())) .. "s)" end
        local txt = ("%s\n%s\n%d jogadores  ·  %d runners vivos"):format(string.upper(t), game.GetMap(), player.GetCount(), alive)
        if txt ~= self.txt then
            self.txt = txt
            self:SetText(txt)
        end
    end

    -- ações rápidas (fixas embaixo)
    local quick = UI.Create("DPanel", side)
    quick:Dock(BOTTOM)
    quick:SetTall(24 + (UI.Metrics.button + UI.Metrics.gap) * 2 + UI.Metrics.gap)
    quick:DockMargin(0, 6, 0, 0)
    quick.Paint = nil

    local auto = UI.Create("DCheckBoxLabel", quick)
    auto:Dock(BOTTOM)
    auto:DockMargin(2, 6, 0, 0)
    auto:SetText("Partida automática")
    auto:SetDark(true)
    auto:SetValue(GetGlobalBool("sherlockhns_auto", true))
    function auto:OnChange(val) SendConfig("AutoMatch", val and 1 or 0) end

    local function QBtn(text, action, variant)
        local b = UI.Create("DButton", quick)
        UI.SetVariant(b, variant)
        b:Dock(BOTTOM)
        b:DockMargin(0, UI.Metrics.gap, 0, 0)
        b:SetTall(UI.Metrics.button)
        b:SetText(text)
        b.DoClick = function() SendAction(action) end
    end
    QBtn("Cancelar rodada", "cancel", "danger")
    QBtn("Iniciar rodada", "start", "primary")

    -- busca
    local search = UI.Create("DTextEntry", side)
    search:Dock(TOP)
    search:DockMargin(0, 6, 0, 6)
    search:SetTall(UI.Metrics.button)
    search:SetPlaceholderText("Buscar página ou opção...")
    search:SetUpdateOnType(true)

    local nav = UI.Create("DScrollPanel", side)
    nav:Dock(FILL)

    -- ===== Conteúdo =====
    local content = UI.Create("DPanel", frame)
    content:Dock(FILL)
    content.Paint = nil

    -- a fonte escala com a resolução: a altura vem dela, com folga para o filete
    -- dourado ficar abaixo do texto (antes a altura fixa cortava o título)
    local titleFont = UI.Display(UI.Type.title)
    surface.SetFont(titleFont)
    local _, titleH = surface.GetTextSize("Ág")
    local ruleH = math.max(2, UI.Unit(3))

    local title = UI.Create("DLabel", content)
    title:Dock(TOP)
    title:SetTall(titleH + UI.S("sm") + ruleH)
    title:DockMargin(4, 0, 0, UI.S("sm"))
    title:SetFont(titleFont)
    title:SetContentAlignment(7)
    function title:PaintOver(w, h)
        surface.SetDrawColor(C.accent)
        surface.DrawRect(0, h - ruleH, UI.Unit(48), ruleH)
    end

    local pages, current = {}, nil

    -- páginas só são criadas na primeira visita (ou na primeira busca por opções)
    local function EnsurePage(item)
        local page = pages[item.id]
        if IsValid(page) then return page end

        page = item.build(content, frame)
        if not IsValid(page) then return end
        page:SetParent(content)
        page:Dock(FILL)
        page:SetVisible(false)
        pages[item.id] = page

        -- os dados do servidor podem ter chegado antes de a página existir
        if frame.Refresh then frame:Refresh() end
        if frame.RefreshHealth then frame:RefreshHealth() end
        return page
    end

    local function Show(item)
        if not item then return end
        local page = EnsurePage(item)
        if not IsValid(page) then return end
        if IsValid(current) and current ~= page then current:SetVisible(false) end

        page:SetVisible(true)
        current, activeId = page, item.id
        title:SetText(item.group .. "  /  " .. item.label) -- "›" não existe na fonte VCR

        if item.id ~= GetConVar("sherlockhns_admin_lasttab"):GetString() then
            RunConsoleCommand("sherlockhns_admin_lasttab", item.id)
        end
    end

    -- ===== Busca por opções =====
    local function Visible(it) return not it.visible or it.visible() end

    -- cria (escondidas) as páginas que ainda não foram abertas, para poder buscar dentro delas
    local indexed = false
    local function SearchOptions(words)
        if not indexed then
            indexed = true
            for _, g in ipairs(groups) do
                for _, it in ipairs(g.items) do
                    if not it.noIndex and Visible(it) then
                        local ok, err = pcall(EnsurePage, it)
                        if not ok then ErrorNoHalt("[Sherlock HnS] busca do painel: " .. tostring(err) .. "\n") end
                    end
                end
            end
            if IsValid(current) then current:SetVisible(true) end
        end

        local results, seen = {}, {}
        for _, g in ipairs(groups) do
            for _, it in ipairs(g.items) do
                local page = pages[it.id]
                if not it.noIndex and Visible(it) and IsValid(page) then
                    local found = {}
                    Collect(page, found)
                    for _, opt in ipairs(found) do
                        local key = it.id .. "\0" .. table.concat(opt.crumbs, "\0") .. "\0" .. opt.text
                        if not seen[key] and HasAll(opt.norm, words) then
                            seen[key] = true
                            opt.item = it
                            results[#results + 1] = opt
                        end
                    end
                end
            end
        end
        return results
    end

    -- destaque piscando em volta da opção escolhida
    local flash
    function frame:PaintOver()
        if not flash then return end
        local left = flash.untilT - RealTime()
        local target = flash.panel
        if left <= 0 or not IsValid(target) or not target:IsVisible() or pages[flash.item.id] ~= current then
            flash = nil
            return
        end

        local x, y = self:ScreenToLocal(target:LocalToScreen(0, 0))
        local w, h = target:GetSize()
        local cx, cy = self:ScreenToLocal(content:LocalToScreen(0, 0))
        local x0, y0 = math.max(x - 3, cx), math.max(y - 2, cy)
        local x1 = math.min(x + w + 3, cx + content:GetWide())
        local y1 = math.min(y + h + 2, cy + content:GetTall())
        if x1 <= x0 or y1 <= y0 then return end

        local a = math.Clamp(left, 0, 1) * (155 + 100 * math.abs(math.sin(RealTime() * 6)))
        surface.SetDrawColor(C.accent.r, C.accent.g, C.accent.b, a)
        surface.DrawOutlinedRect(x0, y0, x1 - x0, y1 - y0, 2)
    end

    local function Focus(opt)
        Show(opt.item)
        for _, o in ipairs(opt.openers) do
            if o.sheet and IsValid(o.sheet) and o.sheet:GetActiveTab() ~= o.tab then
                o.sheet:SetActiveTab(o.tab)
            elseif o.section and IsValid(o.section.body) and not o.section.body:IsVisible() then
                o.section.head:DoClick()
            end
        end

        -- espera as seções recém-abertas ganharem altura antes de rolar
        timer.Simple(0.15, function()
            local target = opt.panel
            if not IsValid(target) then return end
            local p = target:GetParent()
            while IsValid(p) and p ~= content do
                if p.ClassName == "DScrollPanel" then
                    p:ScrollToChild(target)
                    break
                end
                p = p:GetParent()
            end
            flash = { panel = target, item = opt.item, untilT = RealTime() + 2.5 }
        end)
    end

    -- ===== Lista de navegação (com filtro) =====
    local MAX_RESULTS = 40

    local function Matches(it, words)
        return HasAll(Normalize(it.label .. " " .. it.group .. " " .. (it.keys or "")), words)
    end

    local function OptionButton(opt)
        local crumbs = { opt.item.label }
        for _, c in ipairs(opt.crumbs) do
            if c ~= opt.text then crumbs[#crumbs + 1] = c end
        end
        local where = table.concat(crumbs, " › ")

        local b = UI.Create("DButton", nav)
        b:Dock(TOP)
        b:DockMargin(0, 1, 4, 0)
        b:SetTall(UI.Metrics.button + 14)
        b:SetText("")
        b:SetTooltip(opt.text .. "\n" .. opt.item.group .. " › " .. where)
        b.DoClick = function() Focus(opt) end
        b.Paint = function(self, w, h)
            if self:IsHovered() then draw.RoundedBox(UI.R("sm"), 0, 0, w, h, C.raised) end
            local f, small = UI.Font(16), UI.Font(13)
            draw.SimpleText(UI.Fit(opt.text, f, w - 20), f, 10, h / 2 - 1, C.text,
                TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
            draw.SimpleText(UI.Fit(where, small, w - 20), small, 10, h / 2 + 1, C.muted,
                TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            return true
        end
    end

    local function Rebuild()
        nav:Clear()
        local words = Words(string.Trim(search:GetValue() or ""))
        local first

        for _, g in ipairs(groups) do
            local shown = {}
            for _, it in ipairs(g.items) do
                if Visible(it) and Matches(it, words) then shown[#shown + 1] = it end
            end

            if #shown > 0 then
                local head = UI.Create("DLabel", nav)
                head:Dock(TOP)
                head:DockMargin(6, 10, 0, 2)
                head:SetTall(16)
                head:SetFont(UI.Font(UI.Type.caption, 700))
                head:SetTextColor(C.subtle)
                head:SetText(string.upper(g.title))

                for _, it in ipairs(shown) do
                    first = first or function() Show(it) end
                    local mat = Icon(it.icon)

                    local b = UI.Create("DButton", nav)
                    b:Dock(TOP)
                    b:DockMargin(0, 1, 4, 0)
                    b:SetTall(UI.Metrics.button)
                    b:SetText("")
                    b.DoClick = function() Show(it) end
                    b.Paint = function(self, w, h)
                        local on = activeId == it.id
                        if on then
                            draw.RoundedBox(UI.R("sm"), 0, 0, w, h, C.raised)
                            surface.SetDrawColor(C.accent)
                            surface.DrawRect(0, 4, 3, h - 8)
                        elseif self:IsHovered() then
                            draw.RoundedBox(UI.R("sm"), 0, 0, w, h, C.raised)
                        end
                        if mat then
                            surface.SetDrawColor(255, 255, 255, 255)
                            surface.SetMaterial(mat)
                            surface.DrawTexturedRect(10, (h - 16) / 2, 16, 16)
                        end
                        local f = UI.Font(16)
                        draw.SimpleText(UI.Fit(it.label, f, w - 40), f, 34, h / 2,
                            on and C.accent or C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                        return true
                    end
                end
            end
        end

        -- opções dentro das páginas
        if #words > 0 then
            local results = SearchOptions(words)

            local head = UI.Create("DLabel", nav)
            head:Dock(TOP)
            head:DockMargin(6, 10, 0, 2)
            head:SetTall(16)
            head:SetFont(UI.Font(UI.Type.caption, 700))
            head:SetTextColor(C.subtle)
            head:SetText(#results > 0 and ("OPÇÕES (" .. #results .. ")") or "OPÇÕES — nenhuma encontrada")

            for i = 1, math.min(#results, MAX_RESULTS) do
                local opt = results[i]
                first = first or function() Focus(opt) end
                OptionButton(opt)
            end

            if #results > MAX_RESULTS then
                local more = UI.Create("DLabel", nav)
                more:Dock(TOP)
                more:DockMargin(10, 4, 0, 0)
                more:SetTall(16)
                more:SetTextColor(C.muted)
                more:SetText("+" .. (#results - MAX_RESULTS) .. " — refine a busca")
            end
        end
        return first
    end

    search.OnValueChange = function() Rebuild() end
    search.OnEnter = function()
        local first = Rebuild()
        if first then first() end
    end

    Rebuild()

    -- abre a última página usada (ids antigos continuam valendo)
    local last = byId[GetConVar("sherlockhns_admin_lasttab"):GetString()]
    if last and last.visible and not last.visible() then last = nil end
    Show(last or byId["Partida"])

    net.Start("sherlockhns_admin_request")
    net.SendToServer()
end

-- Q pressionado
function GM:OnSpawnMenuOpen()
    local lp = LocalPlayer()
    if not (IsValid(lp) and lp:IsAdmin()) then return end

    -- já aberto (travado para digitar): Q de novo fecha
    if IsValid(frame) then
        ClosePanel()
        return
    end

    OpenPanel()
end

-- Q solto
function GM:OnSpawnMenuClose()
    if not IsValid(frame) then return end

    -- se está travado por causa do campo de texto, só destrava
    if frame.hang then
        frame.hang = false
        return
    end

    ClosePanel()
end

-- Campo de texto precisa de teclado: libera e mantém o painel aberto
hook.Add("OnTextEntryGetFocus", "HNS_AdminKeyFocusOn", function(pnl)
    if IsValid(frame) and IsValid(pnl) and pnl:HasParent(frame) then
        frame:SetKeyboardInputEnabled(true)
        frame.hang = true
    end
end)

hook.Add("OnTextEntryLoseFocus", "HNS_AdminKeyFocusOff", function(pnl)
    if IsValid(frame) and IsValid(pnl) and pnl:HasParent(frame) then
        frame:SetKeyboardInputEnabled(false)
    end
end)
