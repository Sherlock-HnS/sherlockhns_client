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
