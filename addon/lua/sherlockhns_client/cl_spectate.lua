hook.Add("HUDPaint", "SherlockHNS_SpecHUD", function()
    if not SherlockHNS.UI.GameplayVisible() then return end
    if SherlockHNS.IsMenuOpen and SherlockHNS.IsMenuOpen() then return end
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    if lp:GetObserverMode() == OBS_MODE_NONE then return end

    local target = lp:GetObserverTarget()
    local name = (IsValid(target) and target:IsPlayer()) and target:Nick() or "Câmera livre"

    local UI, C = SherlockHNS.UI, SherlockHNS.UI.Colors
    local U = UI.Unit
    local K = SherlockHNS.Keys
    local modfile = lp:IsAdmin() and IsValid(target) and target:IsPlayer() and K and K.Get("modfile") > 0

    local w = math.min(U(460), ScrW() - 32)
    local h = U(modfile and 84 or 64)
    local x, y = ScrW() / 2 - w / 2, ScrH() - h - U(28)
    local pad = UI.S("md")
    UI.DrawHUDBox(x, y, w, h)
    UI.DrawLabel("ESPECTANDO", x + pad, y + pad)
    local nf = UI.Display(UI.Type.title)
    draw.SimpleText(UI.Fit(name, nf, w - pad * 2), nf, x + pad, y + pad + U(14), C.text)
    local hf = UI.Font(UI.Type.caption)
    draw.SimpleText("Clique: trocar alvo  ·  Espaço: modo de câmera", hf, x + w - pad, y + pad,
        C.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

    -- atalho da ficha (só administradores, e só com um jogador sendo espectado)
    if modfile then
        draw.SimpleText(("[%s] Ficha / moderar"):format(K.Name("modfile")), UI.Font(UI.Type.caption, 700),
            x + pad, y + h - pad, C.accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    end
end)
