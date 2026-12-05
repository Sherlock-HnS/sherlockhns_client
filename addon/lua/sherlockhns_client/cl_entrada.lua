-- Tela de entrada: ao terminar de carregar, o wOS DynaBase para de desenhar o
-- mapa e recarrega os modelos, o que deixa a tela preta por alguns segundos.
-- Mostra um aviso por cima durante esse tempo.
--
-- NÃO usar o hook RenderScene aqui: o DynaBase depende dele para aplicar as
-- animações. Se outro hook responder antes, as animações não são aplicadas.

if IsValid(LocalPlayer()) then return end -- recarregamento de Lua no meio do jogo

local ID       = "SherlockHNS_Entrada"
local MAX_TIME = 12 -- segundos depois do primeiro frame: nunca fica mais que isso

local SysTime = SysTime
local started

-- Este arquivo é incluído antes do cl_ui.lua: os tokens são lidos na hora de
-- desenhar, com valores idênticos de reserva caso o tema ainda não exista.
local FALLBACK = {
    background = Color(18, 18, 21), surface = Color(30, 30, 35), border = Color(62, 62, 70),
    text = Color(236, 236, 240), muted = Color(160, 160, 170), accent = Color(210, 168, 40),
}
local logo = Material("sherlockhns/logo.png", "smooth mips")

local function Colors()
    local UI = SherlockHNS and SherlockHNS.UI
    return UI and UI.Colors or FALLBACK
end

local fontTitle, fontText, fontSmall
local function Fonts()
    local UI = SherlockHNS and SherlockHNS.UI
    if UI and UI.Display then
        return UI.Display(52), UI.Font(18, 600), UI.Font(14)
    end
    if not fontTitle then
        local linux = system.IsLinux()
        surface.CreateFont("SherlockHNS_EntradaTitulo",
            { font = linux and "vcr_osd_mono" or "VCR OSD Mono", size = math.max(32, math.floor(ScrH() / 20)), extended = true })
        surface.CreateFont("SherlockHNS_EntradaTexto",
            { font = "Tahoma", size = math.max(16, math.floor(ScrH() / 60)), weight = 600, extended = true })
        surface.CreateFont("SherlockHNS_EntradaPequeno",
            { font = "Tahoma", size = math.max(13, math.floor(ScrH() / 77)), weight = 500, extended = true })
        fontTitle, fontText, fontSmall = "SherlockHNS_EntradaTitulo", "SherlockHNS_EntradaTexto", "SherlockHNS_EntradaPequeno"
    end
    return fontTitle, fontText, fontSmall
end

local function Draw()
    local C = Colors()
    local title, text, small = Fonts()
    local w, h = ScrW(), ScrH()
    local u = math.min(w / 1920, h / 1080)
    local now = SysTime()

    surface.SetDrawColor(C.background.r, C.background.g, C.background.b, 255)
    surface.DrawRect(0, 0, w, h)
    -- filete dourado no topo, como na tela de carregamento do site
    surface.SetDrawColor(C.accent)
    surface.DrawRect(0, 0, w, math.max(2, math.floor(4 * u)))

    local cx, cy = w / 2, h * 0.44
    local size = math.floor(120 * u)
    if logo and not logo:IsError() then
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(logo)
        surface.DrawTexturedRect(cx - size / 2, cy - size - 24 * u, size, size)
    end

    draw.SimpleText("SHERLOCK HNS", title, cx, cy, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
    surface.SetDrawColor(C.accent)
    surface.DrawRect(cx - 24 * u, cy + 70 * u, 48 * u, math.max(2, 3 * u))

    draw.SimpleText("Preparando o mapa e os modelos...", text, cx, cy + 100 * u, C.text,
        TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

    -- barra: avança com o tempo máximo de espera (nunca passa de 95% antes de sumir)
    local bw, bh = math.floor(360 * u), math.max(4, math.floor(6 * u))
    local bx, by = cx - bw / 2, cy + 142 * u
    local frac = started and math.min(0.95, (now - started) / MAX_TIME) or 0.02
    draw.RoundedBox(bh / 2, bx, by, bw, bh, C.surface)
    draw.RoundedBox(bh / 2, bx, by, math.max(bh, bw * frac), bh, C.accent)
    -- brilho correndo sobre a barra
    local glow = (now * 0.8) % 1
    surface.SetDrawColor(255, 255, 255, 40)
    surface.DrawRect(bx + bw * frac * glow, by, math.max(2, 24 * u), bh)

    draw.SimpleText("Isso leva só alguns segundos.", small, cx, by + bh + 14 * u, C.muted,
        TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
end

-- o DynaBase ainda está aplicando as animações?
local function Busy()
    local base = wOS and wOS.DynaBase
    if not base then return false end
    return base.ReloadModelBool == true or (base.ResumeRendering or 0) >= CurTime()
end

local function Done()
    hook.Remove("Think", ID)
    hook.Remove("PostRender", ID)
end

-- nenhum destes hooks pode retornar valor
hook.Add("Think", ID, function()
    started = started or SysTime()
end)

-- PostRender roda mesmo quando outro addon impede o desenho do mapa
hook.Add("PostRender", ID, function()
    -- o primeiro desenho acontece ANTES do primeiro Think, e é justamente nele
    -- que o aviso precisa aparecer: não esperar o Think para desenhar
    local SH = SherlockHNS
    local menu = SH and SH.IsMenuOpen and SH.IsMenuOpen()
    if (menu and not Busy()) or (started and SysTime() - started > MAX_TIME) then
        Done()
        return
    end

    cam.Start2D()
    Draw()
    cam.End2D()
end)
