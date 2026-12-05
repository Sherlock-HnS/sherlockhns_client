-- Efeitos de Partner (cliente): botão no canto, aura e raio.
-- Servidor: gamemode/sv_partnerfx.lua
-- Nada aqui atravessa parede: os materiais respeitam a profundidade (sem $ignorez),
-- sem halo, sem luz dinâmica e sem entidades.

local SH = SherlockHNS
local P  = SH.Partner
local K  = SH.Keys

CreateClientConVar("hns_pfx_color", "80 190 255", true, true, "Cor da aura e do raio (r g b).")

local SOUND         = "sound/sherlockhns/partner/raio.mp3"
local AURA_RANGE    = 2500 * 2500 -- além disso a aura nem é desenhada
local AURA_SPRITES  = 12
local BOLT_TIME     = 0.6

local glow = CreateMaterial("hns_pfx_glow", "UnlitGeneric", {
    ["$basetexture"] = "sprites/light_glow02",
    ["$additive"]    = "1",
    ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1",
})

local beam = CreateMaterial("hns_pfx_beam", "UnlitGeneric", {
    ["$basetexture"] = "vgui/white",
    ["$additive"]    = "1",
    ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1",
})

-- gamemode antigo no servidor: sem as mensagens, o botão nem aparece
local function Supported() return util.NetworkStringToID("sherlockhns_pfx_toggle") ~= 0 end

local function Blocked(lp)
    if not lp:Alive() or lp:GetObserverMode() ~= OBS_MODE_NONE or lp:Team() == TEAM_SPECTATOR then
        return "Só para quem está vivo"
    end
    if pk_pills and IsValid(pk_pills.getMappedEnt(lp)) then return "Indisponível como pill" end
end

-- ===== Botão (tecla ou clique) =====
local function Toggle()
    local lp = LocalPlayer()
    if not (IsValid(lp) and P.IsPartner(lp) and Supported()) then return end
    if SH.IsMenuOpen and SH.IsMenuOpen() then return end
    if not lp:GetNWBool("hns_pfx", false) and Blocked(lp) then return end

    net.Start("sherlockhns_pfx_toggle")
    net.SendToServer()
end

K.On("pfx", function()
    local lp = LocalPlayer()
    -- admin mirando em alguém com a mesma tecla: abre só a ficha
    if lp:IsAdmin() and K.Get("pfx") == K.Get("modfile") then
        local aim = lp:GetEyeTrace().Entity
        if IsValid(aim) and aim:IsPlayer() then return end
    end
    Toggle()
end)

local button

timer.Create("SherlockHNS_PartnerFxButton", 0.25, 0, function()
    local lp = LocalPlayer()
    local show = IsValid(lp) and P.IsPartner(lp) and Supported() and not (SH.IsMenuOpen and SH.IsMenuOpen())

    if not show then
        if IsValid(button) then button:Remove() end
        return
    end

    local U, F = SH.UI.Unit, SH.UI.Font

    if not IsValid(button) then
        button = vgui.Create("DButton", GetHUDPanel())
        button:SetText("")
        button.DoClick = Toggle
        button.line, button.sub = "", ""

        function button:Paint(w, h)
            draw.RoundedBox(8, 0, 0, w, h, Color(0, 0, 0, self:IsHovered() and 220 or 160))
            draw.RoundedBox(2, 0, 0, SH.UI.Unit(4), h, self.accent or color_white)
            draw.SimpleText(self.line, SH.UI.Font(17, 700), SH.UI.Unit(14), h * 0.3, color_white,
                TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(self.sub, SH.UI.Font(14, 500), SH.UI.Unit(14), h * 0.72, Color(200, 200, 200),
                TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end

    local w, h = U(230), U(48)
    button:SetSize(w, h)
    button:SetPos(ScrW() - w - U(10), U(58)) -- abaixo do contador de vivos

    local r, g, b = string.match(GetConVar("hns_pfx_color"):GetString(), "(%d+) (%d+) (%d+)")
    button.accent = Color(tonumber(r) or 80, tonumber(g) or 190, tonumber(b) or 255)

    local on = lp:GetNWBool("hns_pfx", false)
    button.line = ("[%s]  Aura: %s"):format(K.Name("pfx"), on and "Desativar" or "Ativar")
    button.sub = (not on and Blocked(lp))
        or (lp:GetNWBool("hns_pfx_used", false) and "Raio já usado nesta partida")
        or "Raio disponível (1 por partida)"
end)

-- ===== Aura =====
local color = Color(255, 255, 255)

local function SetColor(v, alpha)
    color.r, color.g, color.b, color.a = v.x * 255, v.y * 255, v.z * 255, alpha
    return color
end

local function DrawAuras()
    local lp, eye, time = LocalPlayer(), EyePos(), CurTime()
    local material = false

    for _, ply in player.Iterator() do
        if ply:GetNWBool("hns_pfx", false) and ply:Alive() and not ply:IsDormant() and not ply:GetNoDraw() then
            local pos = ply:GetPos()

            if pos:DistToSqr(eye) < AURA_RANGE then
                if not material then
                    render.SetMaterial(glow)
                    material = true
                end

                local tint = ply:GetNWVector("hns_pfx_color", Vector(1, 1, 1))
                -- em primeira pessoa a própria aura fica só nos pés, sem tapar a visão
                local height = (ply == lp and not ply:ShouldDrawLocalPlayer()) and 20 or 72

                for i = 1, AURA_SPRITES do
                    local rise = (time * 0.6 + i / AURA_SPRITES) % 1
                    local angle = time * 2 + i * 2.4
                    render.DrawSprite(Vector(pos.x + math.cos(angle) * 14, pos.y + math.sin(angle) * 14,
                        pos.z + rise * height), 11, 11, SetColor(tint, 255 * (1 - rise)))
                end
            end
        end
    end
end

-- ===== Raio =====
local bolts, playing = {}, {}

-- três feixes tortos que saem do alto e se juntam no ponto atingido, como no Minecraft
local function MakeBolt(pos)
    local top = util.TraceLine({
        start = pos + Vector(0, 0, 40),
        endpos = pos + Vector(0, 0, 900),
        mask = MASK_SOLID_BRUSHONLY,
    }).HitPos

    local branches = {}
    for b = 1, 3 do
        local from = top + Vector(math.Rand(-90, 90), math.Rand(-90, 90), 0)
        local points = { from }
        for i = 1, 5 do
            local p = LerpVector(i / 6, from, pos)
            points[#points + 1] = p + Vector(math.Rand(-20, 20), math.Rand(-20, 20), 0)
        end
        points[#points + 1] = pos
        branches[b] = points
    end
    return branches
end

-- só quem está dentro do alcance ouve; o volume cai com a distância
local function PlayThunder(pos, radius)
    local distance = EyePos():Distance(pos)
    if distance >= radius then return end

    sound.PlayFile(SOUND, "noplay", function(channel)
        if not IsValid(channel) then return end
        playing[channel] = true -- sem a referência o som é coletado e para
        channel:SetVolume(1 - distance / radius)
        channel:Play()
        timer.Simple(channel:GetLength() + 0.5, function() playing[channel] = nil end)
    end)
end

net.Receive("sherlockhns_pfx_strike", function()
    local pos, tint, radius = net.ReadVector(), net.ReadVector(), net.ReadUInt(16)

    bolts[#bolts + 1] = { branches = MakeBolt(pos), tint = tint, ends = CurTime() + BOLT_TIME }
    PlayThunder(pos, radius)
end)

local white = Vector(1, 1, 1)

local function DrawBolts()
    local time = CurTime()

    for n = #bolts, 1, -1 do
        local bolt = bolts[n]
        local left = (bolt.ends - time) / BOLT_TIME

        if left <= 0 then
            table.remove(bolts, n)
        else
            render.SetMaterial(beam)
            for _, points in ipairs(bolt.branches) do
                for i = 1, #points - 1 do
                    render.DrawBeam(points[i], points[i + 1], 14, 0, 1, SetColor(bolt.tint, 130 * left))
                    render.DrawBeam(points[i], points[i + 1], 4, 0, 1, SetColor(white, 220 * left))
                end
            end
        end
    end
end

hook.Add("PostDrawTranslucentRenderables", "SherlockHNS_PartnerFx", function(depth, sky)
    if depth or sky then return end
    DrawAuras()
    if bolts[1] then DrawBolts() end
end)
