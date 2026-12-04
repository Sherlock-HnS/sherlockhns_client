-- Lanterna estilo bodycam (cliente): o facho segue a mira com um pequeno atraso
-- e balança ao andar.
-- Regras (quem pode ligar): gamemode/sv_flashlight.lua
-- Ajustes: painel de administração > Partida > Lanterna

local SH = SherlockHNS
local FL = SH.Flashlight
if not FL then return end -- gamemode antigo: fica a lanterna padrão

local TEXTURE    = "effects/flashlight001"
local COLOR      = Color(255, 250, 240)
local MAX_OTHERS = 3  -- lanternas de outros jogadores desenhadas ao mesmo tempo
local MAX_LAG    = 35 -- graus: o facho nunca sai da tela

-- recarregamento de Lua: apaga os fachos da versão anterior
for _, beam in pairs(FL.Beams or {}) do
    if IsValid(beam.light) then beam.light:Remove() end
end
FL.Beams = {} -- [ply] = { light, ang, walk }
local beams = FL.Beams

local function Remove(ply)
    local beam = beams[ply]
    if not beam then return end
    if IsValid(beam.light) then beam.light:Remove() end
    beams[ply] = nil
end

-- Aproxima o facho da mira. delay 0 = grudado; 100 = bem atrasado.
function FL.Follow(current, target, dt, delay)
    if delay <= 0 then return Angle(target.p, target.y, 0) end

    local frac = 1 - math.exp(-Lerp(delay / 100, 30, 3.5) * dt)
    local p = current.p + math.AngleDifference(target.p, current.p) * frac
    local y = current.y + math.AngleDifference(target.y, current.y) * frac

    return Angle(
        target.p + math.Clamp(math.AngleDifference(p, target.p), -MAX_LAG, MAX_LAG),
        target.y + math.Clamp(math.AngleDifference(y, target.y), -MAX_LAG, MAX_LAG),
        0)
end

-- Desvio em graus: passos ao andar e respiração parado
function FL.Sway(walk, strength, t)
    local s = strength / 100
    local pitch = math.sin(t * 9) * 4 * walk + math.sin(t * 1.7) * 0.8
    local yaw = math.cos(t * 4.5) * 5 * walk + math.cos(t * 1.1) * 1
    return pitch * s, yaw * s
end

local function Update(ply, isLocal, dt)
    local beam = beams[ply]
    local target = ply:EyeAngles()
    if not beam then
        beam = { light = ProjectedTexture(), ang = Angle(target.p, target.y, 0), walk = 0 }
        beam.light:SetTexture(TEXTURE)
        beam.light:SetEnableShadows(true) -- sem sombra a luz atravessaria paredes
        beam.light:SetNearZ(12)
        beams[ply] = beam
    end

    beam.ang = FL.Follow(beam.ang, target, dt, FL.Num("FlDelay"))

    local walk = ply:OnGround() and math.min(ply:GetVelocity():Length2D() / 250, 1.2) or 0
    beam.walk = Lerp(math.min(dt * 6, 1), beam.walk, walk)
    local pitch, yaw = FL.Sway(beam.walk, FL.Num("FlSway"), CurTime() + ply:EntIndex())
    local ang = Angle(beam.ang.p + pitch, beam.ang.y + yaw, 0)

    -- sai um pouco abaixo e ao lado dos olhos, como uma câmera presa ao corpo
    local eye = ply:EyePos()
    local origin = eye + target:Right() * 5 - Vector(0, 0, 8)
    if not isLocal then origin = origin + target:Forward() * 14 end -- à frente do modelo
    local tr = util.TraceLine({
        start = eye,
        endpos = origin + ang:Forward() * 12,
        filter = ply,
        mask = MASK_SOLID_BRUSHONLY,
    })
    if tr.Hit then origin = eye end -- encostado na parede

    local light = beam.light
    light:SetColor(COLOR)
    light:SetBrightness(FL.Num("FlBright") / 50)
    light:SetFOV(FL.Num("FlSize"))
    light:SetFarZ(FL.Num("FlRange"))
    light:SetPos(origin)
    light:SetAngles(ang)
    light:Update()
end

local function Wanted(ply)
    return IsValid(ply) and ply:Alive() and not ply:IsDormant() and FL.IsOn(ply)
end

hook.Add("Think", "SherlockHNS_Flashlight", function()
    local me = LocalPlayer()
    if not IsValid(me) then return end

    local draw = {}
    if FL.Toggle("FlOn") then
        if Wanted(me) then draw[me] = true end

        -- dos outros, só as mais próximas de quem está olhando
        local view, limit = EyePos(), (FL.Num("FlRange") + 1500) ^ 2
        local near = {}
        for _, ply in ipairs(player.GetAll()) do
            if ply ~= me and Wanted(ply) then
                local dist = ply:EyePos():DistToSqr(view)
                if dist < limit then near[#near + 1] = { ply = ply, dist = dist } end
            end
        end
        table.sort(near, function(a, b) return a.dist < b.dist end)
        for i = 1, math.min(#near, MAX_OTHERS) do draw[near[i].ply] = true end
    end

    for ply in pairs(beams) do
        if not draw[ply] then Remove(ply) end
    end

    local dt = FrameTime()
    for ply in pairs(draw) do Update(ply, ply == me, dt) end
end)
