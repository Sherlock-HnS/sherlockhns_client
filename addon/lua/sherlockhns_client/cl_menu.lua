-- Tela inicial (cliente): menu sem janela, fundo por câmera do mapa ou imagem.
-- Servidor: gamemode/sv_menu.lua | Shared: gamemode/sh_menu.lua

local SH          = SherlockHNS

local panel, content
local activeTab
local rankData, rankBody
local closedUntil = 0

local UI          = SherlockHNS.UI
local C           = UI.Colors
local COL_ACCENT  = C.accent
local COL_DIM     = C.muted
local COL_PANEL   = C.background

-- Escurecimento (0-255)
local DIM_FULL    = 225 -- fundo = mundo (câmera do mapa) e overlay do F2
local DIM_IMAGE   = 110 -- fundo = imagem (menu_bg.png)
local SHADE_ALPHA = 200 -- sombra extra na lateral esquerda, atrás dos botões

-- ===== Helpers =====
local function U(v)
    return SherlockHNS.UI.Unit(v)
end

-- Corpo em Tahoma (igual ao painel admin); títulos e navegação em VCR OSD Mono.
local function F(size, weight)
    return UI.Font(size, weight or 500)
end
local function D(size, weight)
    return UI.Display(size, weight)
end

function SH.IsMenuOpen()
    return IsValid(panel)
end

local function SendAction(act)
    net.Start("sherlockhns_menu_action")
    net.WriteUInt(act, 2)
    net.SendToServer()
end

local function CloseMenu()
    if IsValid(panel) then panel:Remove() end
    panel, content, rankBody, activeTab = nil, nil, nil, nil
end

-- Fecha e não deixa o watcher reabrir enquanto o servidor confirma o novo modo
local function CloseAfterAction()
    closedUntil = CurTime() + 3
    CloseMenu()
end

-- Integração opcional com o addon Sherlock Outfitter.
-- O painel principal é criado dentro do container de conteúdo do menu.
local function OpenOutfitter(parent)
    local addon = rawget(_G, "outfitter")
    if not istable(addon) or not isfunction(addon.GUIOpen) then
        notification.AddLegacy("Outfitter não está carregado.", NOTIFY_ERROR, 5)
        surface.PlaySound("common/warning.wav")
        return
    end

    local gui = addon.GUIOpen(parent)
    if not IsValid(gui) then return end

    gui.hns_onclose = function()
        activeTab = nil
        if IsValid(content) then content:SetVisible(false) end
    end
end

-- ===== Ranking =====
net.Receive("sherlockhns_rank_sync", function()
    local data = { rows = {} }
    for i = 1, net.ReadUInt(8) do
        data.rows[i] = {
            name   = net.ReadString(),
            score  = net.ReadUInt(32),
            wins   = net.ReadUInt(32),
            kills  = net.ReadUInt(32),
            rounds = net.ReadUInt(32),
            me     = net.ReadBool(),
        }
    end
    data.myPos   = net.ReadUInt(16)
    data.myScore = net.ReadUInt(32)

    rankData     = data
    if IsValid(rankBody) and rankBody.Fill then rankBody:Fill() end
end)

local function RankCols(w)
    local colw = math.min(U(125), w * 0.14)
    local rounds = w - U(8)
    return { rounds = rounds, kills = rounds - colw, wins = rounds - colw * 2, pts = rounds - colw * 3 }
end

local function BuildRank(parent)
    local info = SherlockHNS.UI.Create("DLabel", parent)
    info:Dock(TOP)
    info:SetTall(U(26))
    info:DockMargin(0, 0, 0, U(14))
    info:SetFont(F(16))
    info:SetTextColor(COL_DIM)
    info:SetText("Carregando...")

    local header = SherlockHNS.UI.Create("DPanel", parent)
    header:Dock(TOP)
    header:SetTall(U(30))
    header:DockMargin(0, 0, U(16), U(4))
    function header:Paint(w, h)
        local c = RankCols(w)
        UI.DrawLabel("#", U(14), h / 2, C.subtle, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        UI.DrawLabel("JOGADOR", U(80), h / 2, C.subtle, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        UI.DrawLabel("PONTOS", c.pts, h / 2, C.subtle, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        UI.DrawLabel("VITÓRIAS", c.wins, h / 2, C.subtle, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        UI.DrawLabel("KILLS", c.kills, h / 2, C.subtle, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        UI.DrawLabel("RODADAS", c.rounds, h / 2, C.subtle, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        surface.SetDrawColor(C.border)
        surface.DrawRect(0, h - 1, w, 1)
    end

    local scroll = SherlockHNS.UI.Create("DScrollPanel", parent)
    scroll:Dock(FILL)
    rankBody = scroll

    function scroll:Fill()
        self:Clear()

        local d = rankData
        if not d then return end

        if d.myPos > 0 then
            info:SetText(("Sua posição: #%d  -  %d pontos   (vitória x10, sobrevivência x5, kill x2)")
                :format(d.myPos, d.myScore))
        else
            info:SetText("Você ainda não está no ranking. Jogue uma rodada!")
        end

        if #d.rows == 0 then
            local empty = SherlockHNS.UI.Create("DLabel", self)
            empty:Dock(TOP)
            empty:SetTall(U(40))
            empty:SetFont(F(16))
            empty:SetTextColor(COL_DIM)
            empty:SetText("Ninguém pontuou ainda.")
            return
        end

        for i, r in ipairs(d.rows) do
            local name = r.name
            local len = utf8.len(name)
            if len and len > 24 then
                name = string.sub(name, 1, utf8.offset(name, 25) - 1) .. "…"
            end

            local posCol = UI.RankColor(i)

            local row = SherlockHNS.UI.Create("DPanel", self)
            row:Dock(TOP)
            row:SetTall(U(38))
            row:DockMargin(0, 0, U(8), U(2))
            function row:Paint(w, h)
                local c = RankCols(w)
                UI.DrawRow(0, 0, w, h, r.me and "highlight" or (self:IsHovered() and "hover"), i)
                draw.SimpleText("#" .. i, D(20), U(14), h / 2, posCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                draw.SimpleText(UI.Fit(name, F(17, 600), c.pts - U(80) - math.min(U(125), w * 0.14)), F(17, 600), U(80),
                    h / 2, r.me and COL_ACCENT or C.text,
                    TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                draw.SimpleText(r.score, F(17, 700), c.pts, h / 2, C.accent, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                draw.SimpleText(r.wins, F(17), c.wins, h / 2, C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                draw.SimpleText(r.kills, F(17), c.kills, h / 2, C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                draw.SimpleText(r.rounds, F(17), c.rounds, h / 2, C.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
        end
    end

    net.Start("sherlockhns_rank_request")
    net.SendToServer()

    if rankData then scroll:Fill() end -- mostra o cache enquanto atualiza
end

-- ===== Configurações =====
local function BuildGeneral(scroll, ui)
    local body

    local function Section(key, title, open)
        body = SherlockHNS.UI.Section(scroll, "menu/settings/" .. key, title, open, ui)
    end

    local function Check(text, cvar)
        local c = SherlockHNS.UI.Create("DCheckBoxLabel", body)
        c:Dock(TOP)
        c:DockMargin(0, 0, U(16), U(10))
        c:SetTall(U(24))
        c:SetFont(F(16))
        c:SetText(text)
        c:SetConVar(cvar)
    end

    local function Slider(text, cvar, min, max, decimals)
        local s = SherlockHNS.UI.Create("DNumSlider", body)
        s:Dock(TOP)
        s:DockMargin(0, 0, U(16), U(10))
        s:SetTall(U(30))
        s:SetText(text)
        s:SetMinMax(min, max)
        s:SetDecimals(decimals)
        s:SetConVar(cvar)
    end

    local hint = SherlockHNS.UI.Create("DLabel", scroll)
    hint:Dock(TOP)
    hint:DockMargin(0, 0, U(16), U(8))
    hint:SetTall(U(24))
    hint:SetFont(F(16, 500))
    hint:SetTextColor(COL_DIM)
    hint:SetWrap(true)
    hint:SetAutoStretchVertical(true)
    hint:SetText("As opções são salvas automaticamente. " .. SH.Keys.Name("menu") .. " abre este menu durante a partida.")

    Section("hud", "HUD e jogadores", true)
    Check("Mostrar a HUD do Sherlock HnS", "hns_hud")
    Slider("Escala da HUD", "hns_hud_scale", 0.5, 2, 2)
    Check("Mostrar a quantidade de jogadores vivos", "hns_alive_counter")
    Check("Mostrar nameplates", "hns_nameplate")
    Check("Mostrar o HUD da party", "hns_party_hud")
    Check("Mostrar o nome dos amigos da party", "hns_party_names")

    Section("visual", "Aura e câmera", true)
    Check("Aura por entidade (menos lag; desmarque para usar halo)", "hns_aura_mode_entity")
    Check("Aura dos amigos da party", "hns_party_aura")
    Check("FOV dinâmico conforme a velocidade", "hns_fov_dynamic")
    Slider("Reatividade do FOV à velocidade (0 = sem efeito)", "hns_fov_reactivity", 0, 100, 0)

    Section("barriers", "Barreiras anti-loop", false)
    Check("Mostrar as barreiras anti-loop", "hns_barrier_visible")
    Slider("Distância de exibição das barreiras (0 = sempre)", "hns_barrier_distance", 0, 5000, 0)

    Section("audio", "Áudio", false)
    Slider("Volume da música do LMS", "hns_lms_volume", 0, 1, 2)
    Check("Batimento cardíaco quando um killer está perto", "hns_heartbeat")
    if ConVarExists("hns_slide_sound") then Check("Som de arrasto ao deslizar", "hns_slide_sound") end
end

local function BuildSettings(parent)
    local ui = { U = U, F = F, accent = COL_ACCENT, dim = COL_DIM }
    local MM = SherlockHNS.UI.MenuMetrics

    local bar = SherlockHNS.UI.Create("DPanel", parent)
    bar:Dock(TOP)
    bar:SetTall(U(MM.button))
    bar:DockMargin(0, 0, 0, U(12))
    bar.Paint = nil

    local general = SherlockHNS.UI.Create("DScrollPanel", parent)
    general:Dock(FILL)
    BuildGeneral(general, ui)

    local keys = SherlockHNS.UI.Create("DScrollPanel", parent)
    keys:Dock(FILL)
    SherlockHNS.Keys.BuildPanel(keys, ui)

    local tabs = { { "general", "Geral", general }, { "keys", "Teclas", keys } }
    local active
    local function Switch(id)
        active = id == "keys" and "keys" or "general"
        general:SetVisible(active == "general")
        keys:SetVisible(active == "keys")
        parent:InvalidateLayout()
    end
    -- última sub-aba usada, como as abas do painel admin
    Switch(cookie.GetString("hns_ui_tab_menu/settings", "general"))

    for _, def in ipairs(tabs) do
        local b = SherlockHNS.UI.Create("DButton", bar)
        b:Dock(LEFT)
        b:DockMargin(0, 0, U(MM.gap), 0)
        b:SetWide(U(140))
        b:SetFont(F(16, 600))
        b:SetText(def[2])
        b.DoClick = function()
            Switch(def[1])
            cookie.Set("hns_ui_tab_menu/settings", def[1])
        end
        -- mesmo botão do skin (painel admin); a aba ativa ganha o filete dourado
        function b:Think()
            local on = active == def[1]
            self.hnsActive = on
            self:SetTextColor(on and C.text or C.muted)
        end
    end
end

-- ===== Créditos =====
local function BuildCredits(parent)
    local p = SherlockHNS.UI.Create("DPanel", parent)
    p:Dock(FILL)

    function p:Paint(w, h)
        local y = 0
        for _, group in ipairs(SH.Credits or {}) do
            UI.DrawLabel(string.upper(group.title), 0, y)
            y = y + U(24)
            for _, n in ipairs(group.names) do
                draw.SimpleText(n, D(24), 0, y, C.text)
                y = y + U(34)
            end
            y = y + U(18)
        end

        local site = GAMEMODE and GAMEMODE.Website or ""
        if site ~= "" then
            draw.SimpleText(site, F(16), 0, h - U(24), COL_DIM)
        end
    end
end

-- ===== Regras =====
local function BuildRules(parent)
    local scroll = SherlockHNS.UI.Create("DScrollPanel", parent)
    scroll:Dock(FILL)

    local rules = SH.Rules or {}
    if #rules == 0 then
        local empty = SherlockHNS.UI.Create("DLabel", scroll)
        empty:Dock(TOP)
        empty:SetTall(U(40))
        empty:SetFont(F(16))
        empty:SetTextColor(COL_DIM)
        empty:SetText("Nenhuma regra cadastrada.")
        return
    end

    for i, rule in ipairs(rules) do
        local t = SherlockHNS.UI.Create("DLabel", scroll)
        t:Dock(TOP)
        t:DockMargin(0, i > 1 and U(26) or 0, 0, U(6))
        t:SetTall(U(28))
        t:SetFont(D(22))
        t:SetTextColor(COL_ACCENT)
        t:SetText(i .. ". " .. tostring(rule.title or ""))

        local d = SherlockHNS.UI.Create("DLabel", scroll)
        d:Dock(TOP)
        d:DockMargin(0, 0, U(16), 0)
        d:SetTall(U(24))
        d:SetFont(F(16))
        d:SetTextColor(C.text)
        d:SetWrap(true)
        d:SetAutoStretchVertical(true)
        d:SetText(tostring(rule.text or ""))
    end
end

local TABS = {
    rank     = { title = "Ranking", build = BuildRank },
    rules    = { title = "Regras", build = BuildRules },
    settings = { title = "Configurações", build = BuildSettings },
    credits  = { title = "Créditos", build = BuildCredits },
    party    = {
        title = "Party",
        build = function(p)
            SherlockHNS.Party.BuildTab(p, { U = U, F = F, accent = COL_ACCENT, dim = COL_DIM })
        end
    },
    outfits  = { title = "Outfits", build = OpenOutfitter },
    benefits = {
        title = "Meu Personagem",
        build = function(p)
            SherlockHNS.Partner.BuildTab(p, { U = U, F = F, accent = COL_ACCENT, dim = COL_DIM, root = panel })
        end
    },
}

local function ShowTab(id)
    if not IsValid(content) then return end

    local same = activeTab == id
    activeTab = (not same) and id or nil
    rankBody = nil
    content:Clear()

    -- Outfitter tem seu próprio título e frame. Remove o espaço reservado
    -- ao cabeçalho do menu para que o DFrame encaixe no container inteiro.
    -- Ao sair da aba, restaura o padding usado pelas demais telas.
    if id == "outfits" then
        content:DockPadding(U(6), U(6), U(6), U(6))
    else
        content:DockPadding(U(40), U(112), U(40), U(36))
    end

    if same then
        content:SetVisible(false)
        return
    end

    local tab = TABS[id]
    content.title = tab.title
    content:SetVisible(true)
    tab.build(content)

    content:SetAlpha(0)
    content:AlphaTo(255, 0.2, 0)
end

-- ===== Menu =====
local bgMat, logoMat
local SHADE_MATERIAL = Material("vgui/gradient-l")

local function DrawShade(h)
    local width = U(820)
    surface.SetDrawColor(C.overlay.r, C.overlay.g, C.overlay.b, SHADE_ALPHA)
    surface.SetMaterial(SHADE_MATERIAL)
    surface.DrawTexturedRect(0, 0, width, h)
end

local function DrawBackground(w, h)
    if GetGlobalBool("hns_menucam_set", false) then return end -- o fundo é o mundo (CalcView)

    if bgMat and not bgMat:IsError() then
        local mw, mh = bgMat:Width(), bgMat:Height()
        local scale = math.max(w / mw, h / mh)
        local dw, dh = mw * scale, mh * scale
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(bgMat)
        surface.DrawTexturedRect((w - dw) / 2, (h - dh) / 2, dw, dh)
    else
        surface.SetDrawColor(C.overlay.r, C.overlay.g, C.overlay.b, 255)
        surface.DrawRect(0, 0, w, h)
    end
end

-- ===== Atalhos do canto: Discord, Site e YouTube =====
-- Os ícones são desenhados aqui mesmo, sem depender de material ou fonte externa.
-- Cada função recebe o centro do botão, a escala (tamanho / 32) e a cor do fundo.
local function DrawDiscordIcon(cx, cy, s, bg)
    draw.RoundedBox(7 * s, cx - 10 * s, cy - 7 * s, 20 * s, 15 * s, color_white)
    draw.RoundedBox(4 * s, cx - 14 * s, cy - 2 * s, 7 * s, 9 * s, color_white)
    draw.RoundedBox(4 * s, cx + 7 * s, cy - 2 * s, 7 * s, 9 * s, color_white)
    draw.RoundedBox(3 * s, cx - 8 * s, cy - 10 * s, 5 * s, 6 * s, color_white)
    draw.RoundedBox(3 * s, cx + 3 * s, cy - 10 * s, 5 * s, 6 * s, color_white)
    draw.RoundedBox(2 * s, cx - 5 * s, cy - 2 * s, 3 * s, 4 * s, bg)
    draw.RoundedBox(2 * s, cx + 2 * s, cy - 2 * s, 3 * s, 4 * s, bg)
end

-- Contorno de elipse com espessura (vértices em sentido horário, como o DrawPoly exige).
local function DrawRing(cx, cy, rx, ry, thick)
    local segments = 32
    for i = 0, segments - 1 do
        local a1, a2 = math.rad(i * 360 / segments), math.rad((i + 1) * 360 / segments)
        local c1, s1, c2, s2 = math.cos(a1), math.sin(a1), math.cos(a2), math.sin(a2)
        surface.DrawPoly({
            { x = cx + c1 * rx, y = cy + s1 * ry },
            { x = cx + c2 * rx, y = cy + s2 * ry },
            { x = cx + c2 * (rx - thick), y = cy + s2 * (ry - thick) },
            { x = cx + c1 * (rx - thick), y = cy + s1 * (ry - thick) },
        })
    end
end

-- Globo (site)
local function DrawSiteIcon(cx, cy, s)
    local r, thick = 11 * s, math.max(1, 1.8 * s)

    draw.NoTexture()
    surface.SetDrawColor(255, 255, 255, 255)
    DrawRing(cx, cy, r, r, thick)
    DrawRing(cx, cy, r * 0.5, r, thick)
    surface.DrawRect(cx - r + 1, cy - thick / 2, r * 2 - 2, thick)
end

local function DrawYouTubeIcon(cx, cy, s, bg)
    draw.RoundedBox(5 * s, cx - 11 * s, cy - 8 * s, 22 * s, 16 * s, color_white)

    draw.NoTexture()
    surface.SetDrawColor(bg.r, bg.g, bg.b, 255)
    surface.DrawPoly({
        { x = cx - 3 * s, y = cy - 4.5 * s },
        { x = cx + 5 * s, y = cy },
        { x = cx - 3 * s, y = cy + 4.5 * s },
    })
end

-- Seta para baixo entrando numa bandeja (coleção para baixar)
local function DrawDownloadIcon(cx, cy, s)
    draw.NoTexture()
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawRect(cx - 2.5 * s, cy - 11 * s, 5 * s, 10 * s)
    surface.DrawPoly({
        { x = cx - 8 * s, y = cy - 2 * s },
        { x = cx + 8 * s, y = cy - 2 * s },
        { x = cx, y = cy + 6 * s },
    })
    surface.DrawRect(cx - 10 * s, cy + 8 * s, 20 * s, 3 * s)
    surface.DrawRect(cx - 10 * s, cy + 3 * s, 3 * s, 5 * s)
    surface.DrawRect(cx + 7 * s, cy + 3 * s, 3 * s, 5 * s)
end

local LINKS = {
    {
        name = "Discord", tip = "Entrar no Discord do Sherlock HnS",
        url = "https://discord.gg/wCdJfPbyKT",
        color = Color(88, 101, 242), icon = DrawDiscordIcon,
    },
    {
        name = "Site", tip = "Abrir o site do Sherlock HnS",
        url = "https://sherlockhns_web.heikon100-segunda.workers.dev/",
        color = C.accent, icon = DrawSiteIcon,
    },
    {
        name = "YouTube", tip = "Canal do SherlockVitinho no YouTube",
        url = "https://www.youtube.com/@SherlockVitinho",
        color = Color(220, 36, 31), icon = DrawYouTubeIcon,
    },
    {
        name = "Coleção", tip = "Coleção do servidor na Steam, para baixar os addons",
        url = "https://steamcommunity.com/sharedfiles/filedetails/?id=3812941081",
        color = Color(28, 126, 190), icon = DrawDownloadIcon,
    },
}

-- O GMod não deixa abrir o navegador do computador: o clique copia o link
-- (para colar onde a pessoa quiser) e também oferece abrir pela Steam.
local function OpenLink(link)
    SetClipboardText(link.url)
    notification.AddLegacy("Link copiado! Para abrir no seu navegador, cole com Ctrl+V.", NOTIFY_GENERIC, 8)
    gui.OpenURL(link.url)
end

-- Fica no canto superior direito. A área de conteúdo termina pelo menos U(320)
-- antes da borda da tela, então o cartão (duas colunas) não cobre as abas.
local function AddLinkCard(parent)
    local pad, column, row, perRow = U(12), U(100), U(116), 2
    local cardW = column * perRow + pad * 2
    local cardH = row * math.ceil(#LINKS / perRow) + U(18)

    local card = SherlockHNS.UI.Create("DPanel", parent)
    card:SetSize(cardW, cardH)
    card:SetPos(math.max(U(16), ScrW() - cardW - U(16)), U(36))
    function card:Paint(w, h)
        UI.DrawBox(0, 0, w, h, COL_PANEL, C.border, UI.R("lg"))
        surface.SetDrawColor(COL_ACCENT)
        surface.DrawRect(UI.R("lg"), 0, w - UI.R("lg") * 2, math.max(2, U(2)))
    end

    local size = U(72)
    for i, link in ipairs(LINKS) do
        local btn = SherlockHNS.UI.Create("DButton", card)
        btn:SetPos(pad + ((i - 1) % perRow) * column, U(10) + math.floor((i - 1) / perRow) * row)
        btn:SetSize(column, row)
        btn:SetText("")
        btn:SetTooltip(link.tip)
        btn.hover = 0
        btn.copiedUntil = 0

        function btn:Paint(w, h)
            self.hover = Lerp(FrameTime() * 12, self.hover, self:IsHovered() and 1 or 0)
            local x, y = (w - size) / 2, U(8) - U(4) * self.hover

            draw.RoundedBox(size / 2, x, y, size, size, link.color)
            if self.hover > 0.01 then
                draw.RoundedBox(size / 2, x, y, size, size, Color(255, 255, 255, 30 * self.hover))
            end
            link.icon(w / 2, y + size / 2, size / 32, link.color)

            local copied = self.copiedUntil > RealTime()
            draw.SimpleText(copied and "Copiado!" or link.name, F(15, 600), w / 2, h - U(18),
                copied and COL_ACCENT or (self.hover > 0.5 and C.text or C.muted),
                TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return true
        end

        function btn:DoClick()
            surface.PlaySound("ui/buttonclickrelease.wav")
            self.copiedUntil = RealTime() + 4
            OpenLink(link)
        end
    end
end

local function OpenMenu()
    if IsValid(panel) then panel:Remove() end

    local lp = LocalPlayer()
    if not IsValid(lp) then return end

    local mode = SH.GetMode(lp)
    local overlay = mode ~= PMODE_MENU

    bgMat = SH.MenuBackground and Material(SH.MenuBackground, "smooth") or nil
    logoMat = SH.MenuLogo and Material(SH.MenuLogo, "smooth mips") or nil
    activeTab, rankBody = nil, nil

    panel = SherlockHNS.UI.Create("EditablePanel")
    panel.hnsOverlay = overlay
    panel:SetPos(0, 0)
    panel:SetSize(ScrW(), ScrH())
    panel:MakePopup()
    panel:SetKeyboardInputEnabled(false) -- mouse livre; as teclas do jogo continuam funcionando

    function panel:Paint(w, h)
        local hasCam = GetGlobalBool("hns_menucam_set", false)
        if not overlay then DrawBackground(w, h) end

        -- o mesmo escurecimento na primeira abertura e no F2
        surface.SetDrawColor(0, 0, 0, (overlay or hasCam) and DIM_FULL or DIM_IMAGE)
        surface.DrawRect(0, 0, w, h)
        DrawShade(h)

        local x = U(90)
        if logoMat and not logoMat:IsError() then
            local lh = U(120)
            local lw = lh * logoMat:Width() / logoMat:Height()
            local maxw = U(460)
            if lw > maxw then
                lh = lh * maxw / lw
                lw = maxw
            end
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(logoMat)
            surface.DrawTexturedRect(x, U(96) + (U(120) - lh) / 2, lw, lh)
        else
            draw.SimpleText("SHERLOCK HNS", D(76), x, U(130), C.text)
        end
        surface.SetDrawColor(COL_ACCENT)
        surface.DrawRect(x, U(222), U(48), U(3))
        draw.SimpleText("HIDE AND SEEK  ·  " .. game.GetMap(), D(20), x, U(236), COL_DIM)

        local state = GetGlobalInt("sherlockhns_state", ROUND_WAITING)
        local sx = x + UI.DrawBadge(string.upper(SH.StateNames[state] or "?"), x, h - U(66), C.accent) + U(10)
        draw.SimpleText(#SH.GetParticipants() .. " na partida", F(15, 600), sx, h - U(66), COL_DIM,
            TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(SH.Keys.Name("menu") .. " abre este menu", F(14), x, h - U(40), C.subtle,
            TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if SH.Afk and SH.Afk.DrawNotice then
            local cx = U(620)
            SH.Afk.DrawNotice(cx, U(16), math.min(U(980), ScrW() - cx - U(90)), U(72))
        end
    end

    -- área de conteúdo (rank / configurações / créditos)
    local cx = U(620)
    local cw = math.min(U(980), ScrW() - cx - U(90))
    content = SherlockHNS.UI.Create("DPanel", panel)
    content:SetPos(cx, U(96))
    content:SetSize(cw, ScrH() - U(192))
    content:DockPadding(U(40), U(112), U(40), U(36))
    content:SetVisible(false)
    function content:Paint(w, h)
        UI.DrawPanel(0, 0, w, h, COL_PANEL)
        if activeTab ~= "outfits" then
            UI.DrawTitle(U(40), U(36), w - U(80), self.title or "")
        end
    end

    -- botões
    local items = {}
    local function Add(id, label, fn) items[#items + 1] = { id = id, label = label, fn = fn } end

    if overlay then Add("close", "Continuar", CloseMenu) end
    if mode ~= PMODE_PLAY then
        Add("play", "Jogar", function()
            SendAction(1)
            CloseAfterAction()
        end)
    end
    if mode ~= PMODE_SPEC then
        Add("spec", "Espectar", function()
            SendAction(2)
            CloseAfterAction()
        end)
    end
    Add("rank", "Rank", function() ShowTab("rank") end)
    Add("party", "Party", function() ShowTab("party") end)
    Add("outfits", "Outfits", function() ShowTab("outfits") end)
    Add("benefits", "Meu Personagem", function() ShowTab("benefits") end)
    Add("rules", "Regras", function() ShowTab("rules") end)
    Add("settings", "Configurações", function() ShowTab("settings") end)
    Add("credits", "Créditos", function() ShowTab("credits") end)
    Add("quit", "Sair do servidor", function() RunConsoleCommand("disconnect") end)
    items[#items].danger = true

    local bx, by = U(90), U(330)
    local bw, gap = U(460), U(4)
    local bh = math.min(U(56), math.floor((ScrH() - by - U(110)) / #items) - gap)

    for i, it in ipairs(items) do
        local btn = SherlockHNS.UI.Create("DButton", panel)
        btn:SetPos(bx, by + (i - 1) * (bh + gap))
        btn:SetSize(bw, bh)
        btn:SetText("")
        btn.hover = 0

        function btn:Paint(w, h)
            local on = self:IsHovered() or activeTab == it.id
            self.hover = Lerp(FrameTime() * 12, self.hover, on and 1 or 0)
            local a = self.hover

            local selected = activeTab == it.id
            if a > 0.01 then
                draw.RoundedBox(UI.R("sm"), 0, 0, w, h, UI.Alpha(C.raised, 200 * a))
            end
            surface.SetDrawColor(COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, 255 * a)
            surface.DrawRect(0, U(8), U(3), h - U(16))

            local col = it.danger and C.danger or (selected and COL_ACCENT or C.text)
            draw.SimpleText(it.label, D(30), U(22) + U(10) * a, h / 2,
                UI.Alpha(col, 170 + 85 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            return true
        end

        function btn:DoClick()
            surface.PlaySound("ui/buttonclickrelease.wav")
            it.fn()
        end
    end
    AddLinkCard(panel)
end

hook.Add("OnScreenSizeChanged", "HNS_MenuViewport", function()
    if not IsValid(panel) then return end
    local selected = activeTab
    OpenMenu()
    if selected then ShowTab(selected) end
end)

-- F2 (servidor manda): abre ou fecha o overlay. Quem está no menu não consegue fechar.
local function ToggleMenu()
    if IsValid(panel) then
        if not SH.IsInMenu(LocalPlayer()) then CloseMenu() end
    else
        OpenMenu()
    end
end

SherlockHNS.Keys.On("menu", ToggleMenu)

-- Atalho de Outfits (padrão: C): abre o menu direto na aba Outfits.
-- Com a aba já aberta, a mesma tecla fecha o overlay (quem está no menu inicial não consegue fechar).
SherlockHNS.Keys.On("outfits", function()
    local lp = LocalPlayer()
    if not IsValid(lp) then return end

    if IsValid(panel) then
        if activeTab ~= "outfits" then
            ShowTab("outfits")
        elseif not SH.IsInMenu(lp) then
            CloseMenu()
        end
        return
    end

    -- evita abrir o menu à toa quando o servidor bloqueia troca de outfit
    local addon = rawget(_G, "outfitter")
    if addon and isfunction(addon.IsOutfitChangeBlocked) and addon.IsOutfitChangeBlocked(lp) then
        notification.AddLegacy("Você não pode trocar de outfit durante a partida.", NOTIFY_ERROR, 4)
        surface.PlaySound("common/warning.wav")
        return
    end

    OpenMenu()
    ShowTab("outfits")
end)

net.Receive("sherlockhns_menu_open", ToggleMenu)

-- Para quem quiser outra tecla: bind <tecla> hns_menu
concommand.Add("hns_menu", ToggleMenu)

-- Abre sozinho ao entrar (e reabre se o painel sumir, ex.: refresh de Lua)
timer.Create("SherlockHNS_MenuWatch", 0.5, 0, function()
    local lp = LocalPlayer()
    if not IsValid(lp) then return end

    -- na votação de mapa o menu sai da frente
    if GetGlobalInt("sherlockhns_state", ROUND_WAITING) == ROUND_MAPVOTE then
        if IsValid(panel) then CloseMenu() end
        return
    end

    if IsValid(panel) and not panel.hnsOverlay and not SH.IsInMenu(lp) then
        CloseMenu()
        return
    end
    if IsValid(panel) or CurTime() < closedUntil then return end
    if SH.IsInMenu(lp) then OpenMenu() end
end)

-- Quem está no menu, ou espectando com o overlay aberto, vê a câmera do mapa
local function InMenuView(ply)
    if not IsValid(panel) then return false end
    return SH.IsInMenu(ply) or SH.GetMode(ply) == PMODE_SPEC
end

hook.Add("CalcView", "SherlockHNS_MenuView", function(ply, origin, angles, fov)
    if not InMenuView(ply) then return end
    if not GetGlobalBool("hns_menucam_set", false) then return end

    local t = CurTime()
    local ang = GetGlobalAngle("hns_menucam_ang") + Angle(math.sin(t * 0.3) * 0.6, math.sin(t * 0.21) * 1.2, 0)

    return {
        origin     = GetGlobalVector("hns_menucam_pos"),
        angles     = ang,
        fov        = 75,
        drawviewer = false,
    }
end)

-- Espectador com o overlay aberto não anda nem troca de alvo atrás do painel
hook.Add("StartCommand", "SherlockHNS_MenuSpecLock", function(ply, cmd)
    if ply ~= LocalPlayer() then return end
    if not IsValid(panel) or SH.GetMode(ply) ~= PMODE_SPEC then return end
    cmd:ClearMovement()
    cmd:ClearButtons()
end)

-- ===== Esconde o resto da HUD enquanto o menu está aberto =====
hook.Add("HUDShouldDraw", "SherlockHNS_MenuHideHUD", function(name)
    -- CHudGMod é quem chama o HUDPaint; o chat continua visível
    if IsValid(panel) and name ~= "CHudGMod" and name ~= "CHudChat" then return false end
end)

hook.Add("SherlockHNS_ShouldDrawHUD", "SherlockHNS_MenuHideAbilityHUD", function()
    if IsValid(panel) then return false end
end)

hook.Add("OnTextEntryGetFocus", "HNS_MenuKeyFocusOn", function(pnl)
    if IsValid(panel) and IsValid(pnl) and pnl:HasParent(panel) then
        panel:SetKeyboardInputEnabled(true)
    end
end)

hook.Add("OnTextEntryLoseFocus", "HNS_MenuKeyFocusOff", function(pnl)
    if IsValid(panel) and IsValid(pnl) and pnl:HasParent(panel) then
        panel:SetKeyboardInputEnabled(false)
    end
end)
