-- Tela de entrada: ao terminar de carregar, o jogo fica alguns segundos sem
-- desenhar e a tela aparece preta. Mostra um aviso antes disso, para ele ficar
-- na tela durante a parada, e some quando o menu abre.

if IsValid(LocalPlayer()) then return end -- recarregamento de Lua no meio do jogo

local ID          = "SherlockHNS_Entrada"
local SKIP_FRAMES = 2  -- primeiros frames sem o mundo, para o aviso aparecer antes
local MAX_TIME    = 12 -- segundos depois do primeiro frame: nunca fica mais que isso

local SysTime = SysTime
local frames, started = 0, nil

surface.CreateFont("SherlockHNS_EntradaTitulo",
    { font = "Roboto", size = math.max(32, math.floor(ScrH() / 16)), weight = 800, extended = true })
surface.CreateFont("SherlockHNS_EntradaTexto",
    { font = "Roboto", size = math.max(18, math.floor(ScrH() / 40)), weight = 500, extended = true })

local COL_BACK  = Color(14, 14, 16)
local COL_TITLE = Color(180, 136, 0)
local COL_TEXT  = Color(200, 200, 200)

local function Draw()
    local w, h = ScrW(), ScrH()
    surface.SetDrawColor(COL_BACK)
    surface.DrawRect(0, 0, w, h)
    draw.SimpleText("SHERLOCK HNS", "SherlockHNS_EntradaTitulo", w / 2, h * 0.47, COL_TITLE,
        TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("Carregando, aguarde alguns segundos...", "SherlockHNS_EntradaTexto", w / 2, h * 0.55,
        COL_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function Done()
    hook.Remove("RenderScene", ID)
    hook.Remove("DrawOverlay", ID)
end

hook.Add("RenderScene", ID, function()
    started = started or SysTime()
    if frames >= SKIP_FRAMES then return end
    frames = frames + 1

    cam.Start2D()
    Draw()
    cam.End2D()
    return true -- não desenha o mundo neste frame
end)

hook.Add("DrawOverlay", ID, function()
    if not started then return end

    local SH = SherlockHNS
    if (SH and SH.IsMenuOpen and SH.IsMenuOpen()) or SysTime() - started > MAX_TIME then
        Done()
        return
    end
    Draw()
end)
