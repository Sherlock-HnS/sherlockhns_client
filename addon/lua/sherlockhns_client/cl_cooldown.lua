-- Cooldown do killer (cliente): barra na HUD enquanto o killer está lento.
-- Shared: sh_cooldown.lua | Servidor: sv_cooldown.lua

local SH  = SherlockHNS
local CD  = SH.Cooldown
local COL = SH.UI.Colors.warning

local function U(v) return SH.UI.Unit(v) end

hook.Add("HUDPaint", "SherlockHNS_CooldownHUD", function()
    if not SH.UI.GameplayVisible() then return end
    if SH.IsMenuOpen and SH.IsMenuOpen() then return end

    local lp = LocalPlayer()
    if not (IsValid(lp) and lp:Alive() and CD.IsActive(lp)) then return end

    local left = CD.TimeLeft(lp)
    local total = math.max(0.1, lp:GetNWFloat("hns_cd_total", CD.Num("CdTime")))
    local frac = math.Clamp(left / total, 0, 1)

    SH.UI.DrawStatus(ScrW() / 2, ScrH() - U(260), "COOLDOWN", ("%.1fs"):format(left), frac, COL)
end)
