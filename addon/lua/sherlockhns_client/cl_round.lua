-- Timer da rodada (cliente): painel no topo com estado, tempo e barra de progresso.
-- Posição: SherlockHNS.UI.HUDY("round"). Cores/fontes: cl_ui.lua.

local SH       = SherlockHNS
local UI       = SH.UI
local C        = UI.Colors

local COL_WARN = Color(255, 80, 70)
local COL_LMS  = Color(255, 200, 60)
local COL_BG   = Color(15, 15, 20, 225)

-- Bundled Help Me font. Linux resolves custom fonts by the filename.
local TIMER_FAMILY = system.IsLinux() and "helpme" or "Help Me"
local timerFont, fractionFont, stateFont
local function RefreshTimerFont()
    local scale = math.min(ScrW() / 1920, ScrH() / 1080)
    timerFont = UI.FontPixels(math.max(1, math.Round(48 * scale)), 500, TIMER_FAMILY)
    fractionFont = UI.FontPixels(math.max(1, math.Round(22 * scale)), 500, TIMER_FAMILY)
    stateFont = UI.FontPixels(math.max(1, math.Round(19 * scale)), 500, TIMER_FAMILY)
end
RefreshTimerFont()
hook.Add("OnScreenSizeChanged", "SherlockHnS_TimerFont", RefreshTimerFont)

-- Maiúsculas escritas à mão (string.upper não trata acentos)
local labels   = {
    [ROUND_WAITING]  = "AGUARDANDO JOGADORES",
    [ROUND_PREP]     = "PREPARAÇÃO",
    [ROUND_ACTIVE]   = "EM ANDAMENTO",
    [ROUND_END]      = "FIM DA RODADA",
    [ROUND_LMS]      = "ÚLTIMO RUNNER",
    [ROUND_ROULETTE] = "SORTEIO",
}
-- gamemode antigo no servidor não define o intervalo
if ROUND_INTERMISSION then labels[ROUND_INTERMISSION] = "INTERVALO" end

-- Duração total de cada estado (para a barra). Fallback: o que restar.
local function TotalFor(state, left)
    local key = ({
        [ROUND_PREP]     = "PrepTime",
        [ROUND_ACTIVE]   = "ActiveTime",
        [ROUND_END]      = "EndTime",
        [ROUND_ROULETTE] = "RouletteTime",
    })[state]
    if ROUND_INTERMISSION and state == ROUND_INTERMISSION then key = "IntermissionTime" end

    if key then return math.max(left, GetGlobalInt("sherlockhns_cfg_" .. key, 0)) end
    if state == ROUND_LMS then return math.max(left, SH.LMSTime) end
    return math.max(left, 1)
end

local function Pill(x, y, w, h, border)
    draw.RoundedBox(UI.Unit(10), x, y, w, h, COL_BG)
    surface.SetDrawColor(border.r, border.g, border.b, 90)
    surface.DrawOutlinedRect(x, y, w, h, 1)
end

-- Pill atual do jogador (Parakeets pill base), ou nil se não estiver transformado.
local function PillOf(ply)
    local ent = pk_pills and pk_pills.getMappedEnt and pk_pills.getMappedEnt(ply)
    if not IsValid(ent) then return end
    local ft = ent.formTable
    local id = ent.GetPillForm and ent:GetPillForm() or (ft and ft.name) or ""
    local label = ft and ft.printName or id
    if label == "" then return end
    return tostring(label), id
end

local icons = {}
local function PillIcon(id)
    if not id or id == "" then return end
    local path = "pills/" .. id .. ".png" -- mesmo ícone do ContentIcon/resultados
    if icons[path] == nil then
        local mat = Material(path, "smooth")
        icons[path] = not mat:IsError() and mat or false
    end
    return icons[path] or nil
end

-- Card à direita do timer: quem é o killer e qual pill está usando.
local function DrawKillers(state, tx, ty, th)
    if state ~= ROUND_PREP and state ~= ROUND_ACTIVE and state ~= ROUND_LMS then return end
    local killers = team.GetPlayers(TEAM_KILLERS)
    if #killers == 0 then return end

    local U = UI.Unit
    local w = math.min(U(250), ScrW() - tx - 16)
    if w < U(120) then return end
    local rowH, head = U(30), U(26)
    local h = math.max(th, head + #killers * rowH + U(8))
    Pill(tx, ty, w, h, COL_WARN)
    draw.SimpleText(#killers > 1 and "KILLERS" or "KILLER", stateFont, tx + U(12), ty + U(8),
        COL_WARN, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    local nameFont, pillFont = UI.Font(15, 800), UI.Font(12, 600)
    for i, ply in ipairs(killers) do
        local ry = ty + head + (i - 1) * rowH
        local label, id = PillOf(ply)
        local icon = PillIcon(id)
        local textX = tx + U(12)
        if icon then
            surface.SetMaterial(icon)
            surface.SetDrawColor(255, 255, 255, ply:Alive() and 255 or 90)
            surface.DrawTexturedRect(textX, ry + U(2), rowH - U(4), rowH - U(4))
            textX = textX + rowH
        end
        local avail = tx + w - U(12) - textX
        local col = ply:Alive() and color_white or Color(150, 150, 150)
        draw.SimpleText(UI.Fit(ply:Nick(), nameFont, avail), nameFont, textX, ry + U(2),
            col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(UI.Fit(label or "Sem pill", pillFont, avail), pillFont, textX, ry + U(17),
            Color(200, 200, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end
end

hook.Add("HUDPaint", "SherlockHnS_RoundHUD", function()
    if not UI.GameplayVisible() then return end
    if SH.IsMenuOpen and SH.IsMenuOpen() then return end

    local U     = UI.Unit
    local now   = CurTime()
    local state = GetGlobalInt("sherlockhns_state", ROUND_WAITING)
    local endAt = GetGlobalFloat("sherlockhns_state_end", 0)
    local left  = math.max(0, endAt - now)
    local total = TotalFor(state, left)
    local label = labels[state] or "?"

    -- espera pós troca de mapa
    local grace = math.max(0, GetGlobalFloat("sherlockhns_grace_end", 0) - now)
    if state == ROUND_WAITING and grace > 0 then
        label, endAt, left = "AGUARDANDO TODOS CARREGAREM", 1, grace
        total = math.max(grace, GetGlobalInt("sherlockhns_cfg_MapChangeDelay", 60))
    end

    local hasTimer = endAt > 0
    local accent   = (state == ROUND_LMS) and COL_LMS or C.accent
    local warn     = hasTimer and left <= 10 and (state == ROUND_ACTIVE or state == ROUND_LMS or state == ROUND_PREP)
    local timeCol  = warn and ColorAlpha(COL_WARN, 190 + 65 * math.sin(now * 10)) or color_white

    local cx       = ScrW() / 2
    local y        = UI.HUDY("round")
    local w        = math.min(U(284), ScrW() - 32)
    local h        = hasTimer and U(92) or U(42)
    local x        = cx - w / 2

    Pill(x, y, w, h, warn and COL_WARN or accent)
    DrawKillers(state, x + w + U(8), y, h)

    local fLabel = stateFont
    draw.SimpleText(UI.Fit(label, fLabel, w - U(24)), fLabel, cx,
        hasTimer and (y + U(8)) or (y + h / 2), accent,
        TEXT_ALIGN_CENTER, hasTimer and TEXT_ALIGN_TOP or TEXT_ALIGN_CENTER)

    if hasTimer then
        -- One integer count avoids mismatched seconds/fractions at rollovers.
        local ticks = math.max(0, math.floor(left * 100 + 0.000001))
        local secs = math.floor(ticks / 100)
        local main = string.format("%02d:%02d", math.floor(secs / 60), secs % 60)
        local fraction = string.format(".%02d", ticks % 100)
        surface.SetFont(timerFont)
        local mainW, mainH = surface.GetTextSize(main)
        surface.SetFont(fractionFont)
        local smallW, smallH = surface.GetTextSize(fraction)
        local tx = cx - (mainW + U(4) + smallW) / 2
        local ty = y + U(28)
        draw.SimpleText(main, timerFont, tx, ty, timeCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(fraction, fractionFont, tx + mainW + U(4), ty + mainH - smallH - U(4),
            timeCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        -- barra de progresso (esvazia conforme o tempo passa)
        local bx, by, bw, bh = x + U(14), y + h - U(10), w - U(28), U(4)
        surface.SetDrawColor(255, 255, 255, 25)
        surface.DrawRect(bx, by, bw, bh)

        local frac = math.Clamp(left / total, 0, 1)
        local bc = warn and COL_WARN or accent
        surface.SetDrawColor(bc.r, bc.g, bc.b, 255)
        surface.DrawRect(bx, by, bw * frac, bh)
    end

    -- linha extra: vencedor ou último runner
    local extra, extraCol
    if state == ROUND_END then
        local win = GetGlobalInt("sherlockhns_winner", 0)
        if win ~= 0 then
            extra, extraCol = "VITÓRIA: " .. string.upper(team.GetName(win)), team.GetColor(win)
        end
    elseif state == ROUND_LMS then
        local last = GetGlobalEntity("sherlockhns_lms_runner")
        if IsValid(last) then extra, extraCol = last:Nick(), COL_LMS end
    end

    if extra then
        local ew, eh = w, U(32)
        local ey = y + h + U(6)
        Pill(cx - ew / 2, ey, ew, eh, extraCol)

        local f = UI.Font(18, 800)
        draw.SimpleText(UI.Fit(extra, f, ew - U(24)), f, cx, ey + eh / 2,
            extraCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    -- Killers' health is visible to runners as a shared status bar.
    if (state == ROUND_ACTIVE or state == ROUND_LMS) and LocalPlayer():Team() == TEAM_HIDERS then
        local jugger = GetGlobalEntity("sherlockhns_juggernaut")
        if IsValid(jugger) and jugger:Team() == TEAM_KILLERS and jugger:Alive() then
            local bw, bh = math.min(U(280), ScrW() - 32), U(26)
            local bx, by = cx - bw / 2, y + h + U(extra and 44 or 6)
            Pill(bx, by, bw, bh, COL_WARN)

            local frac = math.Clamp(jugger:Health() / math.max(1, jugger:GetMaxHealth()), 0, 1)
            surface.SetDrawColor(COL_WARN.r, COL_WARN.g, COL_WARN.b, 230)
            surface.DrawRect(bx + U(4), by + U(4), (bw - U(8)) * frac, bh - U(8))
            draw.SimpleText("JUGGERNAUT  " .. math.floor(frac * 100) .. "%", UI.Font(13, 800), cx, by + bh / 2,
                color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end)
