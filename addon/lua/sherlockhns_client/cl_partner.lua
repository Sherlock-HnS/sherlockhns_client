-- Partner (cliente): aba "Meu Personagem" do menu (usada por cl_menu.lua via P.BuildTab).
-- Servidor: gamemode/sv_partner.lua | Shared: gamemode/sh_partner.lua

local P       = SherlockHNS.Partner
local ACT     = P.ACT

local UI      = SherlockHNS.UI
local C       = UI.Colors
local COL_OK  = C.success
local COL_BAD = C.danger

local last    = { ok = true, msg = "", at = -100 }

-- ===== Envio =====
local function Send(act, fn)
    net.Start("sherlockhns_partner_action")
    net.WriteUInt(act, 3)
    if fn then fn() end
    net.SendToServer()
end

function P.Redeem(code) Send(ACT.REDEEM, function() net.WriteString(code) end) end

function P.UseRevive() Send(ACT.REVIVE) end

function P.DonateRevives(targetId, amount)
    Send(ACT.DONATE, function()
        net.WriteString(targetId)
        net.WriteUInt(amount, 7)
    end)
end

function P.QueueKiller() Send(ACT.QUEUE) end

function P.LeaveQueue() Send(ACT.UNQUEUE) end

net.Receive("sherlockhns_partner_result", function()
    local ok, msg = net.ReadBool(), net.ReadString()
    last = { ok = ok, msg = msg, at = CurTime() }
    surface.PlaySound(ok and "buttons/button14.wav" or "buttons/button10.wav")
end)

local lmsTheme   = CreateClientConVar("hns_lms_theme", "", true, true)
local mainPill   = CreateClientConVar("hns_character_main", "", true, true)
local catalogNet = "sherlockhns_character_catalog"
local catalogPanel

-- Músicas exclusivas levam uma estrela amarela na frente do nome.
local STAR       = "★ "
local STAR_COLOR = C.gold

local function Starred(text) return string.sub(text, 1, #STAR) == STAR end

-- texto alinhado à esquerda em x, centralizado na vertical em y
local function DrawStarred(text, font, x, y, color)
    if Starred(text) then
        draw.SimpleText("★", font, x, y, STAR_COLOR, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        surface.SetFont(font)
        x = x + surface.GetTextSize(STAR)
        text = string.sub(text, #STAR + 1)
    end
    draw.SimpleText(text, font, x, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

net.Receive(catalogNet, function()
    local ids = {}
    for i = 1, net.ReadUInt(16) do ids[i] = net.ReadString() end
    if IsValid(catalogPanel) then catalogPanel:ShowCatalog(ids) end
end)

local function BuildCharacter(parent, ui)
    local U, F = ui.U, ui.F
    local cardW, gap = U(140), U(8)
    local inset, picture, caption = U(6), U(94), U(32)
    local cardH = inset + picture + caption
    local strip = vgui.Create("DPanel", parent)
    strip:Dock(TOP)
    strip:DockMargin(0, 0, U(16), 0)
    strip:SetTall(cardH + U(22))
    strip:SetPaintBackground(false)
    local grid = vgui.Create("DPanel", strip)
    grid:SetPaintBackground(false)
    grid:SetTall(cardH)
    local bar = vgui.Create("DSlider", strip)
    bar:SetTrapInside(true)
    bar:SetSlideX(0)
    bar.Paint = function(_, w, h)
        draw.RoundedBox(UI.R("sm"), 0, h / 4, w, h / 2, C.surface)
    end
    bar.Knob.Paint = function(self, w, h)
        draw.RoundedBox(UI.R("sm"), 0, h / 4, w, h / 2, (self:IsHovered() or self.Depressed) and C.accentHi or C.accent)
    end
    local function scroll(x)
        grid:SetPos(-math.Round(math.max(0, grid:GetWide() - strip:GetWide()) * x), 0)
    end
    bar.OnValueChanged = function(_, x) scroll(x) end
    strip.PerformLayout = function(_, w)
        bar:SetPos(0, cardH + U(6))
        bar:SetSize(w, U(12))
        bar:SetVisible(grid:GetWide() > w)
        bar.Knob:SetSize(math.Clamp(w * w / math.max(1, grid:GetWide()), math.min(U(24), w), w), U(12))
        scroll(bar:GetSlideX())
    end
    grid:SetWide(U(320))
    catalogPanel = grid

    local status = grid:Add("DLabel")
    status:SetFont(F(16))
    status:SetText("Carregando pills permitidas…")
    status:SizeToContents()

    function grid:ShowCatalog(ids)
        local signature = table.concat(ids, "\n")
        if self.signature == signature then return end
        self.signature = signature
        self:Clear()
        local allowed = {}
        local rows = {}
        for _, id in ipairs(ids) do
            allowed[id] = true
            local form = pk_pills and pk_pills.getPillTable(id)
            rows[#rows + 1] = { id = id, label = form and form.printName or id }
        end
        table.sort(rows, function(a, b) return a.label:lower() < b.label:lower() end)
        table.insert(rows, 1, { id = "", label = "Aleatório" })
        for i, row in ipairs(rows) do
            local id, label = row.id, row.label
            local card = self:Add("DButton")
            card:SetSize(cardW, cardH)
            card:SetPos((i - 1) * (cardW + gap), 0)
            card:SetText("")
            card:SetTooltip(label)
            if id ~= "" then
                local pic = vgui.Create("DImage", card)
                pic:SetImage("pills/" .. id .. ".png", "icon16/user.png")
                local mat = pic:GetMaterial()
                local mw, mh = math.max(1, mat:Width()), math.max(1, mat:Height())
                local scale = picture / math.max(mw, mh)
                local pw, ph = math.max(1, math.Round(mw * scale)), math.max(1, math.Round(mh * scale))
                pic:SetSize(pw, ph)
                pic:SetPos(math.floor((cardW - pw) / 2), inset + math.floor((picture - ph) / 2))
                pic:SetMouseInputEnabled(false)
            end
            local font = F(15, 600)
            local captionText = SherlockHNS.UI.Fit(label, font, cardW - 2 * inset)
            card.Paint = function(btn, w, h)
                local current = mainPill:GetString()
                local usable = allowed[current] and not SherlockHNS.Exclusive.PillLocked(current)
                local active = id == (usable and current or "")
                UI.DrawBox(0, 0, w, h, btn:IsHovered() and C.raised or C.surface,
                    active and C.accent or C.border, UI.R("md"))
                if active then
                    surface.SetDrawColor(C.accent)
                    surface.DrawOutlinedRect(0, 0, w, h, 2)
                end
                if id == "" then
                    draw.SimpleText("?", UI.Display(42), w / 2, inset + picture / 2, ui.accent, TEXT_ALIGN_CENTER,
                        TEXT_ALIGN_CENTER)
                end
                draw.SimpleText(captionText, font, w / 2, h - caption / 2,
                    active and ui.accent or C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            -- selo de exclusiva; para quem não é partner o card fica escurecido
            card.PaintOver = function(_, w, h)
                if not SherlockHNS.Exclusive.Pills[id] then return end
                if SherlockHNS.Exclusive.PillLocked(id) then
                    draw.RoundedBox(UI.R("md"), 0, 0, w, h, Color(0, 0, 0, 165))
                end
                local badge = UI.Font(UI.Type.caption, 800)
                draw.RoundedBox(UI.R("sm"), inset, inset, w - 2 * inset, U(22), C.header)
                draw.SimpleText("★ SÓ PARTNER", badge, w / 2, inset + U(11), C.gold,
                    TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            card.DoClick = function()
                if SherlockHNS.Exclusive.PillLocked(id) then
                    notification.AddLegacy("Essa pill é exclusiva para partners.", NOTIFY_ERROR, 4)
                    surface.PlaySound("buttons/button10.wav")
                    return
                end
                mainPill:SetString(id)
            end
        end
        self:SetWide(#rows * (cardW + gap) - gap)
        if #ids == 0 then
            local empty = self:Add("DLabel")
            empty:SetText("Nenhuma pill liberada.")
            empty:SizeToContents()
            empty:SetPos(cardW + gap, U(44))
            self:SetWide(cardW + gap + empty:GetWide())
        end
        strip:InvalidateLayout(true)
    end

    local nextRefresh = 0
    function grid:Think()
        if RealTime() < nextRefresh then return end
        nextRefresh = RealTime() + 5
        if util.NetworkStringToID(catalogNet) == 0 then
            if IsValid(status) then
                status:SetText("Seleção indisponível nesta versão do servidor.")
                status:SizeToContents()
            end
            return
        end
        net.Start(catalogNet)
        net.SendToServer()
        SherlockHNS.Exclusive.Request()
    end
end

-- ===== Aba =====
-- cl_menu.lua chama P.BuildTab(parent, ui); ui = { U, F, accent, dim }
function P.BuildTab(parent, ui)
    local UU, F = ui.U, ui.F
    local lp = LocalPlayer()

    local scroll = SherlockHNS.UI.Create("DScrollPanel", parent)
    scroll:Dock(FILL)

    local MM = SherlockHNS.UI.MenuMetrics
    local target = scroll -- seção que recebe os próximos controles

    local function Section(key, title, open)
        target = SherlockHNS.UI.Section(scroll, "menu/benefits/" .. key, title, open, ui)
    end

    local function Info(text)
        local l = SherlockHNS.UI.Create("DLabel", target)
        l:Dock(TOP)
        l:DockMargin(0, 0, UU(16), UU(6))
        l:SetTall(UU(26))
        l:SetFont(F(16))
        l:SetTextColor(ui.dim)
        l:SetWrap(true)
        l:SetAutoStretchVertical(true)
        l:SetText(text)
    end

    -- texto atualizado a cada frame: getter() -> texto, cor
    local function Live(font, getter)
        local l = SherlockHNS.UI.Create("DLabel", target)
        l:Dock(TOP)
        l:DockMargin(0, 0, UU(16), UU(6))
        l:SetTall(UU(26))
        l:SetFont(font)
        l:SetWrap(true)
        l:SetAutoStretchVertical(true)
        function l:Think()
            local txt, col = getter()
            if txt ~= self.txt then
                self.txt = txt
                self:SetText(txt)
            end
            self:SetTextColor(col or C.text)
        end
    end

    local function Btn(textFn, onClick, enabledFn)
        local b = SherlockHNS.UI.MenuButton(target, ui, "", onClick)
        function b:Think()
            local t = textFn()
            if t ~= self.txt then
                self.txt = t
                self:SetText(t)
            end
            local en = enabledFn == nil or enabledFn()
            if en ~= self:IsEnabled() then self:SetEnabled(en) end
        end
    end

    Section("character", "Pill principal", true)
    BuildCharacter(target, ui)

    -- armas que o runner leva além das mãos livres (cl_items.lua)
    if SherlockHNS.Items and SherlockHNS.Items.BuildSection then
        Section("items", "Armas", true)
        SherlockHNS.Items.BuildSection(target, ui)
    end

    -- Herobrine: habilidade exclusiva de partner (aura + raio). Quem não é partner nem vê o
    -- card: a caixa fica com altura 0 e volta a aparecer sozinha se o status mudar.
    local pfxBody, pfxBox = SherlockHNS.UI.Section(scroll, "menu/benefits/pfx", "Herobrine (partner)", true, ui)
    target = pfxBody
    local pfxGap = UU(MM.gap)
    local pfxThink = pfxBox.Think
    function pfxBox:Think()
        if P.IsPartner(lp) then
            if self.hnsHidden then
                self.hnsHidden = nil
                self:DockMargin(0, 0, 0, pfxGap)
            end
            return pfxThink(self)
        end
        if self.hnsHidden and self:GetTall() == 0 then return end
        self.hnsHidden = true
        self:DockMargin(0, 0, 0, 0)
        self:SetTall(0)
        local canvas = self:GetParent()
        if IsValid(canvas) then
            canvas:InvalidateLayout()
            if IsValid(canvas:GetParent()) then canvas:GetParent():InvalidateLayout() end
        end
    end
    if not P.IsPartner(lp) then
        pfxBox.hnsHidden = true
        pfxBox:DockMargin(0, 0, 0, 0)
        pfxBox:SetTall(0)
    end

    Info("No jogo, aperte a tecla do botão no canto da tela para ativar ou desativar o Herobrine. " ..
        "Na primeira vez em cada partida cai um raio. Não funciona como pill, " ..
        "na espera por jogadores nem no sorteio.")
    local cvPfx = GetConVar("hns_pfx_color")
    local pfxColor = SherlockHNS.UI.Create("DColorMixer", target)
    pfxColor:Dock(TOP)
    pfxColor:DockMargin(0, 0, UU(16), UU(6))
    pfxColor:SetTall(UU(170))
    pfxColor:SetPalette(false)
    pfxColor:SetAlphaBar(false)
    pfxColor:SetWangs(true)
    local r, g, b = string.match(cvPfx:GetString(), "(%d+) (%d+) (%d+)")
    pfxColor:SetColor(Color(tonumber(r) or 80, tonumber(g) or 190, tonumber(b) or 255))
    Btn(function() return "Salvar cor do Herobrine" end, function()
        local c = pfxColor:GetColor()
        cvPfx:SetString(("%d %d %d"):format(c.r, c.g, c.b))
        surface.PlaySound("buttons/button14.wav")
    end, function() return P.IsPartner(lp) end)

    Section("lms_theme", "Música LMS", true)
    Info("Tema que toca para todos quando você é o último sobrevivente.")
    local theme = SherlockHNS.UI.Create("DComboBox", target)
    theme:Dock(TOP)
    theme:DockMargin(0, 0, UU(16), 0)
    theme:SetTall(UU(40))
    theme:SetFont(F(17, 600))
    theme:SetSortItems(false)
    local Exclusive = SherlockHNS.Exclusive
    -- refeita quando o admin muda os exclusivos (e quando o status de partner muda)
    local lastThemeSig
    local function FillThemes(force)
        if not IsValid(theme) then return end
        local sig = { tostring(P.IsPartner(lp)), lmsTheme:GetString() }
        for _, track in ipairs(SherlockHNS.LMS.Playlist) do
            if track.id then sig[#sig + 1] = track.id .. (Exclusive.Tracks[track.id] and "*" or "") end
        end
        sig = table.concat(sig, "\n")
        if not force and sig == lastThemeSig then return end -- nada mudou: não fecha o menu aberto
        lastThemeSig = sig
        theme:Clear()
        theme:AddChoice("Aleatório", "")
        theme:SetValue("Aleatório")
        for _, track in ipairs(SherlockHNS.LMS.Playlist) do
            if track.id then
                local label = track.name
                if Exclusive.Tracks[track.id] then
                    label = STAR .. label .. (Exclusive.TrackLocked(track.id) and " (só partner)" or " (partner)")
                end
                theme:AddChoice(label, track.id)
                if track.id == lmsTheme:GetString() and not Exclusive.TrackLocked(track.id) then
                    theme:SetValue(label)
                end
            end
        end
    end
    FillThemes()
    -- hook com painel como id chama fn(painel, ...): sem o wrapper, o painel
    -- chegaria como `force` e a lista seria refeita (fechando o menu) a cada 5s
    hook.Add("SherlockHNS_ExclusiveUpdated", theme, function() FillThemes() end)
    local nextPartnerCheck, wasPartner = 0, P.IsPartner(lp)
    function theme:Think()
        if CurTime() < nextPartnerCheck then return end
        nextPartnerCheck = CurTime() + 1
        if P.IsPartner(lp) ~= wasPartner then
            wasPartner = not wasPartner
            FillThemes()
        end
    end

    function theme:OnMenuOpened(menu)
        local width, rowH = self:GetWide(), UU(35)
        local font, colors = F(16, 600), SherlockHNS.UI.Colors
        local selected = self:GetText()
        menu:SetMaxHeight(math.min(rowH * 8, math.floor(ScrH() * .42)))
        for _, option in ipairs(menu:GetCanvas():GetChildren()) do
            local title = option:GetText()
            local active = title == selected
            local display = SherlockHNS.UI.Fit(title, font, width - UU(48))
            option:SetTooltip(title)
            option:SetFont(font)
            -- DMenuOption normally forces its height back to 22 pixels on layout.
            option.PerformLayout = baseclass.Get("DButton").PerformLayout
            option:SetSize(width, rowH)
            option.Paint = function(row, w, h)
                if active or row:IsHovered() then
                    draw.RoundedBox(UU(3), 0, 0, w, h, colors.raised)
                end
                if active then
                    surface.SetDrawColor(colors.accent)
                    surface.DrawRect(0, 0, UU(3), h)
                end
                DrawStarred(display, font, UU(14), h / 2, active and colors.accent or colors.text)
                return true
            end
        end
        -- a rolagem fica presa na lista: no começo/fim dela o DVScrollBar devolve false
        -- e a roda do mouse passaria para o pai (o combo e a janela, que rolava junto)
        local wheel = menu.OnMouseWheeled
        function menu:OnMouseWheeled(delta)
            wheel(self, delta)
            return true
        end
        menu:InvalidateLayout(true)
        local x, top = self:LocalToScreen(0, 0)
        local below = top + self:GetTall()
        local y = below + menu:GetTall() <= ScrH() and below or math.max(0, top - menu:GetTall())
        menu:SetPos(x, y)
    end

    -- campo fechado: com estrela, o texto padrão fica invisível e é redesenhado
    local HIDDEN = Color(0, 0, 0, 0)
    function theme:PaintOver(w, h)
        local value = self:GetValue()
        local starred = Starred(value)
        self:SetTextColor(starred and HIDDEN or SherlockHNS.UI.Colors.text)
        if not starred then return end
        local font = F(17, 600)
        local shown = SherlockHNS.UI.Fit(value, font, w - UU(56))
        DrawStarred(shown, font, UI.S("sm"), h / 2, SherlockHNS.UI.Colors.text)
    end

    theme.OnSelect = function(_, _, _, id)
        if Exclusive.TrackLocked(id) then
            notification.AddLegacy("Essa música é exclusiva para partners.", NOTIFY_ERROR, 4)
            surface.PlaySound("buttons/button10.wav")
            FillThemes(true) -- volta para a escolha anterior
            return
        end
        lmsTheme:SetString(id)
    end
    SherlockHNS.LMS.AddPreviewButton(target, ui, function()
        local id = lmsTheme:GetString()
        return Exclusive.TrackLocked(id) and "" or id
    end)
    Exclusive.Request()

    -- resposta do servidor (código, revive, fila)
    Live(F(16, 700), function()
        if CurTime() - last.at > 8 then return "" end
        return last.msg, last.ok and COL_OK or COL_BAD
    end)

    -- ===== Revives =====
    Section("revives", "Revives", true)
    Live(UI.Display(22), function()
        return ("Revives: %d / %d"):format(P.GetRevives(lp), P.MaxRevives)
    end)
    Live(F(16), function()
        if not P.Toggle("PtReviveOn") then return "Os revives estão desativados no momento.", COL_BAD end
        local t = ("Use depois de morrer como runner (até %d por rodada)."):format(P.Num("PtReviveRound"))
        local cd, win = P.Num("PtReviveCd"), P.Num("PtReviveWindow")
        if cd > 0 then t = t .. (" Cooldown de %ds."):format(cd) end
        if win > 0 then t = t .. (" Prazo de %ds após morrer."):format(win) end
        if not P.Toggle("PtReviveLMS") then t = t .. " Não vale no último runner." end
        return t, ui.dim
    end)
    Btn(function() return "Usar revive" end, function() P.UseRevive() end,
        function() return P.GetRevives(lp) > 0 and P.Toggle("PtReviveOn") end)

    -- ===== Doar revives =====
    Section("donate", "Doar revives", false)
    Live(F(16), function()
        if not P.Toggle("PtDonateOn") then return "A doação de revives está desativada no momento.", COL_BAD end
        return "Transfira revives do seu saldo para qualquer jogador online. A doação não pode ser desfeita.", ui.dim
    end)

    local targetId, targetName -- destinatário escolhido
    local amount = 1
    local armed                -- doação aguardando o segundo clique: { key, expires }

    local who = SherlockHNS.UI.Create("DComboBox", target)
    who:Dock(TOP)
    who:DockMargin(0, 0, UU(16), UU(6))
    who:SetTall(UU(36))
    who:SetSortItems(false)
    who.OnSelect = function(_, _, name, id) targetId, targetName = id, name end

    -- refaz a lista só quando alguém entra, sai, troca de nick ou vira partner
    local nextScan = 0
    function who:Think()
        if CurTime() < nextScan then return end
        nextScan = CurTime() + 1

        local list, sig = {}, {}
        for _, p in ipairs(player.GetHumans()) do
            if p ~= lp then
                local name = p:Nick() .. (P.IsPartner(p) and " (partner)" or "")
                list[#list + 1] = { id = p:SteamID64(), name = name }
            end
        end
        table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
        for i, r in ipairs(list) do sig[i] = r.id .. r.name end
        sig = table.concat(sig, "\n")
        if sig == self.sig then return end
        self.sig = sig

        local keep = targetId
        targetId, targetName = nil, nil
        self:Clear()
        self:SetValue(#list > 0 and "Escolha o jogador" or "Nenhum outro jogador online")
        for _, r in ipairs(list) do
            local selected = r.id == keep
            self:AddChoice(r.name, r.id, selected)
        end
    end

    local qty = SherlockHNS.UI.Create("DNumSlider", target)
    qty:Dock(TOP)
    qty:DockMargin(0, 0, UU(16), UU(6))
    qty:SetTall(UU(32))
    qty:SetText("Quantidade")
    qty:SetMin(1)
    qty:SetMax(math.max(2, P.GetRevives(lp))) -- min == max quebraria o slider
    qty:SetDecimals(0)
    qty:SetValue(1)
    qty.OnValueChanged = function(_, v) amount = math.max(1, math.Round(v)) end

    -- o máximo acompanha o saldo atual
    function qty:Think()
        local have = P.GetRevives(lp)
        if have == self.have then return end
        self.have = have
        self:SetMax(math.max(2, have))
        if amount > math.max(1, have) then self:SetValue(math.max(1, have)) end
    end

    local function ArmKey() return tostring(targetId) .. ":" .. amount end
    local function IsArmed() return armed ~= nil and armed.key == ArmKey() and CurTime() < armed.expires end

    Btn(function()
        if IsArmed() then return ("Confirmar: doar %d para %s"):format(amount, targetName) end
        return "Doar revives"
    end, function()
        if not IsArmed() then
            armed = { key = ArmKey(), expires = CurTime() + 4 }
            return
        end
        armed = nil
        P.DonateRevives(targetId, amount)
    end, function()
        local have = P.GetRevives(lp)
        return P.Toggle("PtDonateOn") and targetId ~= nil and have > 0 and amount <= have
    end)

    -- ===== Código =====
    Section("code", "Resgatar código", false)
    local entry = SherlockHNS.UI.Create("DTextEntry", target)
    entry:Dock(TOP)
    entry:DockMargin(0, 0, UU(16), UU(6))
    entry:SetTall(UU(38))
    entry:SetFont(F(16))
    entry:SetPlaceholderText("Digite o código")
    entry:SetMaximumCharCount(P.CodeMaxLen)

    -- o menu desliga o teclado; liga só enquanto o campo tem foco.
    -- Sobe a hierarquia de painéis até o popup raiz para habilitar/desabilitar.
    local function RootPopup()
        return IsValid(ui.root) and ui.root or parent
    end

    function entry:OnGetFocus()
        local r = RootPopup()
        if IsValid(r) then r:SetKeyboardInputEnabled(true) end
        hook.Run("OnTextEntryGetFocus", self)
    end

    function entry:OnLoseFocus()
        local r = RootPopup()
        if IsValid(r) then r:SetKeyboardInputEnabled(false) end
        hook.Run("OnTextEntryLoseFocus", self)
    end

    local function Submit()
        local code = string.Trim(entry:GetValue())
        if code == "" then return end
        P.Redeem(code)
        entry:SetValue("")
        entry:KillFocus()
    end
    entry.OnEnter = Submit
    Btn(function() return "Resgatar código" end, Submit)

    -- ===== Partner =====
    Section("partner", "Partner e fila de killer", true)
    Live(F(17, 700), function()
        if not P.IsPartner(lp) then return "Você não é partner.", ui.dim end

        local exp = lp:GetNWInt("hns_partner_exp", 0)
        if exp > 0 then
            return "Você é partner até " .. os.date("%d/%m/%Y", exp) .. ".", COL_OK
        end
        return "Você é partner.", COL_OK
    end)
    Live(F(16), function()
        local n = P.Num("PtDaily")
        if not P.Toggle("PtDailyOn") or n <= 0 then
            return "Partners podem escolher quando serão o killer.", ui.dim
        end
        return ("Partners ganham %d revives por dia ao entrar no servidor e podem escolher quando serão o killer.")
            :format(n), ui.dim
    end)

    Btn(function()
        if not P.Toggle("PtKillerOn") then return "Fila de killer desativada" end
        if not P.IsPartner(lp) then return "Quero ser killer (só partners)" end
        return P.GetKillerWait(lp) > 0 and "Sair da fila de killer" or "Quero ser killer"
    end, function()
        if P.GetKillerWait(lp) > 0 then P.LeaveQueue() else P.QueueKiller() end
    end, function() return P.IsPartner(lp) and P.Toggle("PtKillerOn") end)

    Live(F(16), function()
        local w = P.GetKillerWait(lp)
        if w <= 0 then return "" end
        if w == 1 then return "Você será o killer na próxima partida.", ui.accent end
        return ("Você será o killer em %d partidas."):format(w), ui.accent
    end)

    Section("tag", "Tag de partner", false)
    Info("Escolha o texto da sua tag e qual tag aparece quando a exibição de várias tags está desativada.")
    local tagEntry = SherlockHNS.UI.Create("DTextEntry", target)
    tagEntry:Dock(TOP)
    tagEntry:DockMargin(0, 0, UU(16), UU(6))
    tagEntry:SetTall(UU(36))
    tagEntry:SetPlaceholderText("Texto da sua tag (vazio para remover)")
    tagEntry:SetMaximumCharCount(SherlockHNS.Tags.MaxText)
    tagEntry:SetValue(lp:GetNWString("hns_partner_tag", ""))
    local tagColor = SherlockHNS.UI.Create("DColorMixer", target)
    tagColor:Dock(TOP)
    tagColor:DockMargin(0, 0, UU(16), UU(6))
    tagColor:SetTall(UU(170))
    tagColor:SetPalette(false)
    tagColor:SetAlphaBar(false)
    tagColor:SetWangs(true)
    local initialColor = lp:GetNWVector("hns_partner_tag_color", Vector(1, 200 / 255, 60 / 255))
    tagColor:SetColor(Color(math.floor(initialColor.x * 255), math.floor(initialColor.y * 255),
        math.floor(initialColor.z * 255)))
    function tagEntry:OnGetFocus()
        local r = RootPopup()
        if IsValid(r) then r:SetKeyboardInputEnabled(true) end
        hook.Run("OnTextEntryGetFocus", self)
    end

    function tagEntry:OnLoseFocus()
        local r = RootPopup()
        if IsValid(r) then r:SetKeyboardInputEnabled(false) end
        hook.Run("OnTextEntryLoseFocus", self)
    end

    local tagChoice = SherlockHNS.UI.Create("DComboBox", target)
    tagChoice:Dock(TOP)
    tagChoice:DockMargin(0, 0, UU(16), UU(6))
    tagChoice:SetTall(UU(36))
    local function FillTagChoice()
        if not IsValid(tagChoice) then return end
        tagChoice:Clear()
        local selected = lp:GetNWInt("hns_tag_selected", 0)
        tagChoice:AddChoice("Automática (maior prioridade)", 0, selected == 0)
        for _, tag in ipairs(SherlockHNS.Tags.GetSelectableTags(lp)) do
            tagChoice:AddChoice(tag.text, tag.id, selected == tag.id)
        end
    end
    FillTagChoice()
    hook.Add("SherlockHNS_TagsUpdated", tagChoice, FillTagChoice)
    local chosenTag = lp:GetNWInt("hns_tag_selected", 0)
    tagChoice.OnSelect = function(_, _, _, data) chosenTag = data end
    local displayList = SherlockHNS.UI.Create("DListView", target)
    displayList:Dock(TOP)
    displayList:DockMargin(0, 0, UU(16), UU(6))
    displayList:SetTall(UU(120))
    displayList:SetMultiSelect(true)
    displayList:AddColumn("Tags que serão exibidas juntas (Ctrl/⌘ para selecionar várias)")
    local function FillDisplayList()
        if not IsValid(displayList) then return end
        local selected = {}
        for s in string.gmatch(lp:GetNWString("hns_tags_display", ""), "%-?%d+") do selected[tonumber(s)] = true end
        displayList:Clear()
        for _, tag in ipairs(SherlockHNS.Tags.GetSelectableTags(lp)) do
            local line = displayList:AddLine("[" .. tag.text .. "]")
            line.tagId = tag.id
            if selected[tag.id] then displayList:SelectItem(line) end
        end
    end
    FillDisplayList()
    hook.Add("SherlockHNS_TagsUpdated", displayList, FillDisplayList)
    Btn(function() return "Salvar tag" end, function()
        if not P.IsPartner(lp) then return end
        net.Start("sherlockhns_tag_self")
        net.WriteString(tagEntry:GetValue())
        local color = tagColor:GetColor()
        net.WriteUInt(color.r, 8)
        net.WriteUInt(color.g, 8)
        net.WriteUInt(color.b, 8)
        net.WriteInt(chosenTag, 16)
        local ids = {}
        for _, line in ipairs(displayList:GetSelected()) do
            if line.tagId then ids[#ids + 1] = line.tagId end
        end
        net.WriteUInt(math.min(#ids, SherlockHNS.Tags.MaxPerPlayer + 1), 7)
        for i = 1, math.min(#ids, SherlockHNS.Tags.MaxPerPlayer + 1) do net.WriteInt(ids[i], 16) end
        net.SendToServer()
    end, function() return P.IsPartner(lp) end)
end
