-- Herobrine, habilidade de Partner (cliente): botão no canto, aura e raio.
-- Servidor: gamemode/sv_partnerfx.lua
-- Nada é desenhado através de parede (sem $ignorez, halo ou entidades). O raio é o
-- do pill Herobrine, que tem um clarão rápido capaz de iluminar além de parede fina.

local SH = SherlockHNS
local P  = SH.Partner
local K  = SH.Keys

CreateClientConVar("hns_pfx_color", "80 190 255", true, true, "Cor da aura (r g b).")

local SOUND         = "sound/sherlockhns/partner/raio.mp3"
local AURA_RANGE    = 2500 * 2500 -- além disso a aura nem é desenhada
local AURA_SPRITES  = 12

local glow = CreateMaterial("hns_pfx_glow", "UnlitGeneric", {
    ["$basetexture"] = "sprites/light_glow02",
    ["$additive"]    = "1",
    ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1",
})

-- gamemode antigo no servidor: sem as mensagens, o botão nem aparece
local function Supported() return util.NetworkStringToID("sherlockhns_pfx_toggle") ~= 0 end

local function Blocked(lp)
    local state = GetGlobalInt("sherlockhns_state", ROUND_WAITING)
    if state == ROUND_WAITING or state == ROUND_ROULETTE or (ROUND_INTERMISSION and state == ROUND_INTERMISSION) then
        return "Indisponível na espera, no intervalo e no sorteio"
    end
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
            local UI, C = SH.UI, SH.UI.Colors
            UI.DrawHUDBox(0, 0, w, h, self.accent or C.accent)
            if self:IsHovered() then draw.RoundedBox(UI.R("md"), 0, 0, w, h, C.rowAlt) end
            draw.SimpleText(UI.Fit(self.line, UI.Font(15, 700), w - UI.Unit(24)), UI.Font(15, 700), UI.Unit(12),
                h * 0.36, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(UI.Fit(self.sub, UI.Font(13), w - UI.Unit(24)), UI.Font(13), UI.Unit(12), h * 0.72,
                C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end

    local w, h = U(230), U(48)
    button:SetSize(w, h)
    button:SetPos(ScrW() - w - U(10), U(58)) -- abaixo do contador de vivos

    local r, g, b = string.match(GetConVar("hns_pfx_color"):GetString(), "(%d+) (%d+) (%d+)")
    button.accent = Color(tonumber(r) or 80, tonumber(g) or 190, tonumber(b) or 255)

    local on = lp:GetNWBool("hns_pfx", false)
    button.line = ("[%s]  Herobrine: %s"):format(K.Name("pfx"), on and "Desativar" or "Ativar")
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
local playing = {}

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
    local pos = net.ReadVector()
    net.ReadVector() -- cor: o raio tem a do efeito original
    local radius = net.ReadUInt(16)

    -- o mesmo raio do pill Herobrine (addon herobrine, lua/effects)
    local data = EffectData()
    data:SetOrigin(pos)
    util.Effect("Herobrine_thunder_red", data)
    PlayThunder(pos, radius)
end)

hook.Add("PostDrawTranslucentRenderables", "SherlockHNS_PartnerFx", function(depth, sky)
    if depth or sky then return end
    DrawAuras()
end)
