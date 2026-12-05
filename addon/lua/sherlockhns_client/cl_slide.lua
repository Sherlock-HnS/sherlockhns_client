-- Slide do player (cliente): som de arrasto de quem está deslizando.
-- O movimento é predito pelo gamemode (gamemode/sh_slide.lua); aqui é só efeito.
-- A sensação de velocidade vem do FOV dinâmico (cl_effects.lua), que já lê a velocidade real.
-- Ajustes (admin): painel de administração > Pills > Slide

local SL = SherlockHNS.Slide
if not SL then return end -- gamemode antigo: sem slide

local cvSound = CreateClientConVar("hns_slide_sound", "1", true, false,
    "Som de arrasto ao deslizar (0/1).", 0, 1)

local SOUND      = "physics/body/body_medium_scrape_smooth_loop1.wav"
local MAX_DIST   = 1500 -- u: outros jogadores mais longe não tocam o som
local FADE       = 0.25

-- recarregamento de Lua: para os sons da versão anterior
for _, snd in pairs(SL.Sounds or {}) do snd:Stop() end
SL.Sounds = {} -- [ply] = CSoundPatch
local sounds = SL.Sounds

local function Sliding(ply, lp)
    if not (IsValid(ply) and ply:Alive()) then return false end
    -- o próprio jogador usa o estado predito (sem atraso de rede)
    if ply == lp then return SL.IsSliding(ply) end
    return ply:GetNW2Bool("hns_sliding", false)
end

local function StopSound(ply)
    local snd = sounds[ply]
    if not snd then return end
    snd:FadeOut(FADE)
    sounds[ply] = nil
end

timer.Create("SherlockHNS_SlideSound", 0.05, 0, function()
    local lp = LocalPlayer()
    if not IsValid(lp) then return end

    local on   = cvSound:GetBool() and SL.Toggle("SlOn")
    local from = lp:GetPos()

    for ply in pairs(sounds) do
        if not (on and Sliding(ply, lp) and ply:GetPos():DistToSqr(from) < MAX_DIST * MAX_DIST) then
            StopSound(ply)
        end
    end
    if not on then return end

    for _, ply in ipairs(player.GetAll()) do
        if not sounds[ply] and Sliding(ply, lp) and ply:GetPos():DistToSqr(from) < MAX_DIST * MAX_DIST then
            local snd = CreateSound(ply, SOUND)
            snd:SetSoundLevel(70)
            snd:PlayEx(0.55, 110)
            sounds[ply] = snd
        end
    end
end)

-- ===== Tecla de slide (Configurações > Teclas > Movimento) =====
-- Segurar a tecla = correr + agachar no comando do jogador. Vai no usercmd,
-- então o servidor e a predição veem o mesmo que o combo SHIFT + CTRL:
-- o slide só começa se a velocidade passar do mínimo, e soltar a tecla encerra.
local K = SherlockHNS.Keys
hook.Add("CreateMove", "SherlockHNS_SlideKey", function(cmd)
    if not (K and K.ById and K.ById.slide and K.IsDown("slide")) then return end

    local lp = LocalPlayer()
    if not (IsValid(lp) and SL.CanSlide(lp)) then return end
    if K.CanListen and not K.CanListen() then return end

    cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK, IN_SPEED))
end)

hook.Add("EntityRemoved", "SherlockHNS_SlideSound", function(ent)
    if sounds[ent] then StopSound(ent) end
end)
