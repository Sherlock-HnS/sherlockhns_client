-- Anúncios (cliente): mostra título + subtítulo no topo da tela.

local cur -- { title, subtitle, born, endAt }

net.Receive("sherlockhns_announce_show", function()
    local title, subtitle, secs = net.ReadString(), net.ReadString(), net.ReadUInt(8)
    local now = CurTime()
    cur = { title = title, subtitle = subtitle, born = now, endAt = now + secs }
    surface.PlaySound("buttons/blip1.wav")
end)

hook.Add("HUDPaint", "SherlockHNS_Announce", function()
    if not SherlockHNS.UI.GameplayVisible() then return end
    if not cur then return end

    local now = CurTime()
    if now >= cur.endAt then
        cur = nil
        return
    end

    local a = math.min(1, (now - cur.born) / 0.4) * math.min(1, (cur.endAt - now) / 0.6)
    local UI, C = SherlockHNS.UI, SherlockHNS.UI.Colors
    local U = UI.Unit
    local x, y = ScrW() / 2, UI.HUDY("announce")

    -- Caixa no mesmo estilo das demais HUDs: rótulo, título em fonte de títulos e subtítulo.
    local title, sub = UI.Display(UI.Type.heading), UI.Font(UI.Type.body)
    local maxW = math.min(U(760), ScrW() - 32)
    local pad = UI.S("lg")
    local titleText = UI.Fit(cur.title, title, maxW - pad * 2)
    local subText = cur.subtitle ~= "" and UI.Fit(cur.subtitle, sub, maxW - pad * 2) or nil
    surface.SetFont(title)
    local tw = surface.GetTextSize(titleText)
    surface.SetFont(sub)
    local sw = subText and surface.GetTextSize(subText) or 0
    local w = math.min(maxW, math.max(tw, sw, U(220)) + pad * 2)
    local h = U(subText and 82 or 60)
    local bx = x - w / 2

    surface.SetAlphaMultiplier(a)
    UI.DrawHUDBox(bx, y, w, h)
    UI.DrawLabel("AVISO", x, y + U(8), C.accent, TEXT_ALIGN_CENTER)
    draw.SimpleText(titleText, title, x, y + U(24), C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
    if subText then
        draw.SimpleText(subText, sub, x, y + h - U(10), C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
    end
    surface.SetAlphaMultiplier(1)
end)
