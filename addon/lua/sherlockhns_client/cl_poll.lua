-- Enquetes (cliente): segure G para liberar o mouse e votar.
-- Servidor: gamemode/sv_poll.lua | Shared: gamemode/sh_poll.lua

local SH = SherlockHNS
local P  = SH.Poll

local panel
-- { id, question, options, endAt, counts, mine, active, winners, resultUntil }
local cur
local lastResult
local RESULT_DURATION = 12

function P.GetCurrent() return cur or lastResult end

-- ===== Rede =====
net.Receive("sherlockhns_poll_open", function()
    local id       = net.ReadUInt(16)
    local question = net.ReadString()
    local options  = {}
    for i = 1, net.ReadUInt(4) do options[i] = net.ReadString() end
    local endAt  = net.ReadFloat()
    local mine   = net.ReadUInt(4)

    local counts = {}
    for i = 1, #options do counts[i] = 0 end

    if IsValid(panel) then panel:Remove() end
    lastResult = nil
    cur = {
        active   = true,
        id       = id,
        question = question,
        options  = options,
        endAt    = endAt,
        counts   = counts,
        mine     = mine > 0 and mine or nil,
    }

    surface.PlaySound("buttons/blip1.wav")
end)

net.Receive("sherlockhns_poll_counts", function()
    local id, n = net.ReadUInt(16), net.ReadUInt(4)
    local counts = {}
    for i = 1, n do counts[i] = net.ReadUInt(10) end

    if cur and cur.active ~= false and cur.id == id then cur.counts = counts end
end)

net.Receive("sherlockhns_poll_close", function()
    local id       = net.ReadUInt(16)
    local question = net.ReadString()
    local options  = {}
    for i = 1, net.ReadUInt(4) do options[i] = net.ReadString() end

    local counts, total = {}, 0
    for i = 1, #options do
        counts[i] = net.ReadUInt(16)
        total = total + counts[i]
    end
    total = net.ReadUInt(16)

    local winners = {}
    for i = 1, net.ReadUInt(4) do winners[i] = net.ReadUInt(4) end

    local mine = cur and cur.id == id and cur.mine or nil
    cur = {
        active      = false,
        id          = id,
        question    = question,
        options     = options,
        counts      = counts,
        total       = total,
        winners     = winners,
        mine        = mine,
        resultUntil = CurTime() + RESULT_DURATION,
    }
    lastResult = cur

    if IsValid(panel) then panel:Remove() end
    surface.PlaySound("buttons/blip1.wav")
end)

hook.Add("InitPostEntity", "SherlockHNS_PollRequest", function()
    net.Start("sherlockhns_poll_request")
    net.SendToServer()
end)

local function SendVote(i)
    if not cur or cur.active == false then return end
    cur.mine = i
    surface.PlaySound("ui/buttonclick.wav")

    net.Start("sherlockhns_poll_vote")
    net.WriteUInt(cur.id, 16)
    net.WriteUInt(i, 4)
    net.SendToServer()
end

-- ===== Painel =====
local UI = SherlockHNS.UI
local C  = UI.Colors

local function Total(counts)
    local t = 0
    for _, c in ipairs(counts or {}) do t = t + c end
    return t
end

-- Linha de opção: mesmo desenho no painel de voto e no resultado da HUD.
local function DrawOption(x, y, w, h, text, votes, total, mine, won, hover)
    local frac = total > 0 and votes / total or 0
    local tint = won and C.success or (mine and C.accent or C.muted)
    UI.DrawBox(x, y, w, h, hover and C.raised or C.surface, (mine or won) and tint or C.border, UI.R("sm"))
    if frac > 0 then
        draw.RoundedBox(UI.R("sm"), x + 1, y + 1, math.max(UI.R("sm") * 2, (w - 2) * frac), h - 2,
            UI.Alpha(tint, 38))
    end
    local font, small = UI.Font(UI.Type.body, 600), UI.Font(UI.Type.caption, 700)
    local label = ("%d%%  ·  %d"):format(math.floor(frac * 100 + 0.5), votes)
    draw.SimpleText(UI.Fit((won and "✓ " or "") .. text, font, w - UI.Unit(130)), font, x + UI.S("md"), y + h / 2,
        C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(label, small, x + w - UI.S("md"), y + h / 2, (mine or won) and tint or C.muted,
        TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

local function OpenPanel()
    local n = #cur.options
    local U = UI.Unit
    local w, rowH, gap, header, pad = U(560), U(42), U(6), U(104), U(20)
    local h = header + n * (rowH + gap) + pad

    panel = UI.Create("DPanel")
    UI.Window(panel, w, h, 90)
    local body = UI.Create("DScrollPanel", panel)
    body:Dock(FILL); body:DockMargin(pad, header, pad, pad)
    panel:MakePopup()
    panel:SetKeyboardInputEnabled(false) -- mouse livre, mas ainda dá para andar

    function panel:Paint(pw, ph)
        UI.DrawPanel(0, 0, pw, ph)
        if not cur then return end

        local right
        if cur.endAt > 0 then
            right = math.max(0, math.ceil(cur.endAt - CurTime())) .. "s"
        end
        UI.DrawLabel(cur.active == false and "RESULTADO DA ENQUETE" or "ENQUETE", pad, pad)
        UI.DrawTitle(pad, pad + U(20), pw - pad * 2, cur.question,
            cur.mine and "Voto registrado. Clique em outra opção para trocar." or "Clique em uma opção para votar.",
            right)
    end

    for i, text in ipairs(cur.options) do
        local btn = UI.Create("DButton", body)
        btn:Dock(TOP); btn:DockMargin(0, 0, U(8), gap)
        btn:SetTall(rowH)
        btn:SetTooltip(text)
        btn:SetText("")
        btn:SetEnabled(cur.active ~= false)

        function btn:Paint(bw, bh)
            if not cur then return true end
            DrawOption(0, 0, bw, bh, text, cur.counts[i] or 0, Total(cur.counts), cur.mine == i, false,
                self:IsHovered())
            return true
        end

        function btn:DoClick()
            if cur and cur.active ~= false then SendVote(i) end
        end
    end
end

-- Não abre se o player está digitando (chat, campo de texto) ou com menu/pause aberto
local function CanOpen()
    if SherlockHNS.UI.HasWindow(70, panel) then return false end
    local lp = LocalPlayer()
    if not IsValid(lp) then return false end
    if lp:IsTyping() or gui.IsGameUIVisible() or gui.IsConsoleVisible() then return false end
    if SH.IsMenuOpen and SH.IsMenuOpen() then return false end

    local focus = vgui.GetKeyboardFocus()
    if IsValid(focus) and focus.GetClassName and focus:GetClassName() == "TextEntry" then return false end

    return true
end

hook.Add("Think", "SherlockHNS_PollKey", function()
    if cur and cur.active == false and (cur.resultUntil or 0) <= CurTime() then
        cur = nil
    end

    local want = cur ~= nil and cur.active ~= false and CanOpen() and SherlockHNS.Keys.IsDown("poll")

    if want and not IsValid(panel) then
        OpenPanel()
    elseif not want and IsValid(panel) then
        panel:Remove()
    end
end)

-- ===== Aviso na tela =====
hook.Add("HUDPaint", "SherlockHNS_PollHint", function()
    if not UI.GameplayVisible() then return end
    if not cur or IsValid(panel) then return end
    if SH.IsMenuOpen and SH.IsMenuOpen() then return end

    local U = UI.Unit
    local y = UI.HUDY("poll")
    local w = math.min(U(520), ScrW() - 32)
    local x = ScrW() / 2 - w / 2
    local pad = UI.S("md")
    local qFont = UI.Font(UI.Type.body, 700)

    if cur.active == false then
        local total = cur.total or Total(cur.counts)
        local rowH, gap = U(26), U(4)
        local h = pad * 2 + U(40) + #cur.options * (rowH + gap)
        UI.DrawHUDBox(x, y, w, h, C.success)
        UI.DrawLabel("RESULTADO DA ENQUETE", x + pad, y + pad, C.success)
        draw.SimpleText(UI.Fit(cur.question, qFont, w - pad * 2), qFont, x + pad, y + pad + U(16), C.text)
        for i, option in ipairs(cur.options) do
            local won = table.HasValue(cur.winners or {}, i)
            DrawOption(x + pad, y + pad + U(40) + (i - 1) * (rowH + gap), w - pad * 2, rowH, option,
                cur.counts[i] or 0, total, cur.mine == i, won, false)
        end
        return
    end

    local h = U(62)
    UI.DrawHUDBox(x, y, w, h)
    local right = cur.endAt > 0 and (math.max(0, math.ceil(cur.endAt - CurTime())) .. "s") or nil
    UI.DrawLabel("ENQUETE", x + pad, y + pad)
    if right then UI.DrawLabel(right, x + w - pad, y + pad, C.muted, TEXT_ALIGN_RIGHT) end
    draw.SimpleText(UI.Fit(cur.question, qFont, w - pad * 2), qFont, x + pad, y + pad + U(16), C.text)
    local hint = cur.mine and ("Seu voto: " .. cur.options[cur.mine] .. "  ·  segure " .. SherlockHNS.Keys.Name("poll") .. " para trocar")
        or ("Segure " .. SherlockHNS.Keys.Name("poll") .. " para votar")
    local hf = UI.Font(UI.Type.caption)
    draw.SimpleText(UI.Fit(hint, hf, w - pad * 2), hf, x + pad, y + h - pad, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
end)
