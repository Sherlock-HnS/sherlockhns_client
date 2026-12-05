-- Sistema de Party (cliente): toasts de convite, HUD da party, aura e nome dos amigos
-- e a aba "Party" do menu (usada por cl_menu.lua).
-- Servidor: gamemode/sv_party.lua | Shared: gamemode/sh_party.lua

local SH          = SherlockHNS
local P           = SH.Party
local ACT         = P.ACT

local UI          = SherlockHNS.UI
local C           = UI.Colors
local COL_ACCENT  = C.accent
local COL_DIM     = C.muted
local COL_ALIVE   = C.success
local COL_DEAD    = C.danger
local COL_AURA    = Color(90, 255, 140) -- cor do efeito 3D (halo), não da interface

local cvPartyAura = CreateClientConVar("hns_party_aura", "1", true, false,
    "Mostra a aura dos amigos da party (0/1).", 0, 1)

local function U(v) return SherlockHNS.UI.Unit(v) end

local function Font(size, weight)
    return SherlockHNS.UI.Font(size, weight or 700)
end

-- ===== Envio =====
local function Send(act, fn)
    net.Start("sherlockhns_party_action")
    net.WriteUInt(act, 4)
    if fn then fn() end
    net.SendToServer()
end

function P.Create(public) Send(ACT.CREATE, function() net.WriteBool(public) end) end

function P.Leave() Send(ACT.LEAVE) end

function P.Join(id) Send(ACT.JOIN, function() net.WriteUInt(id, 16) end) end

function P.Invite(ply) Send(ACT.INVITE, function() net.WriteEntity(ply) end) end

function P.Kick(ply) Send(ACT.KICK, function() net.WriteEntity(ply) end) end

function P.SetPublic(v) Send(ACT.PUBLIC, function() net.WriteBool(v) end) end

-- ===== Consulta =====
-- Texto e cor do estado de um membro
function P.Status(p)
    if not IsValid(p) then return "?", COL_DIM end
    if SH.IsInMenu(p) then return "No menu", COL_DIM end
    if SH.GetMode(p) == PMODE_SPEC or p:Team() == TEAM_SPECTATOR then return "Espectando", COL_DIM end
    if p:Alive() then return "Vivo", COL_ALIVE end
    return "Morto", COL_DEAD
end

-- Cache compartilhado pelo HUD e pela aura; a lista é atualizada a cada 0.5s.
local cachedMembers, cachedPartyId, nextMembersUpdate = {}, -1, 0
local hudOthers = {}

local function GetCachedMembers(id)
    local now = CurTime()
    if cachedPartyId ~= id or now >= nextMembersUpdate then
        cachedPartyId = id
        nextMembersUpdate = now + 0.5
        cachedMembers = P.GetMembers(id)
    end
    return cachedMembers
end

-- Parties públicas: { { id, name, count } }
function P.PublicParties()
    local counts, out = {}, {}
    for _, p in ipairs(player.GetAll()) do
        local id = P.GetId(p)
        if id > 0 then counts[id] = (counts[id] or 0) + 1 end
    end
    for _, p in ipairs(player.GetAll()) do
        local id = P.GetId(p)
        if id > 0 and p:GetNWBool("hns_party_leader", false) and p:GetNWBool("hns_party_public", false) then
            out[#out + 1] = { id = id, name = p:Nick(), count = counts[id] or 1 }
        end
    end
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
end

-- ============================================================
-- NOTIFICAÇÃO DE CONVITE
-- Desenhada em DrawOverlay (depois de todos os painéis), então aparece
-- por cima do menu (F2) e do jogo. Aceita com F3, recusa com F4.
-- ============================================================
local toasts = {} -- { from, name, id, public, born, expires, total }
P.Invites = toasts

function P.AcceptInvite(t)
    table.RemoveByValue(toasts, t)
    Send(ACT.ACCEPT, function() net.WriteUInt(t.id, 16) end)
end

function P.DeclineInvite(t)
    table.RemoveByValue(toasts, t)
    Send(ACT.DECLINE, function() net.WriteUInt(t.id, 16) end)
end

net.Receive("sherlockhns_party_invite", function()
    local from   = net.ReadEntity()
    local id     = net.ReadUInt(16)
    local public = net.ReadBool()
    local secs   = net.ReadUInt(8)

    -- convite repetido da mesma party só renova o tempo
    for i = #toasts, 1, -1 do
        if toasts[i].id == id then table.remove(toasts, i) end
    end

    local now = CurTime()
    toasts[#toasts + 1] = {
        from    = from,
        name    = IsValid(from) and from:Nick() or "Alguém",
        id      = id,
        public  = public,
        born    = now,
        expires = now + secs,
        total   = secs,
    }
    surface.PlaySound("friends/message.wav")
end)

local K = SherlockHNS.Keys
K.On("party_accept", function() if toasts[1] then P.AcceptInvite(toasts[1]) end end)
K.On("party_decline", function() if toasts[1] then P.DeclineInvite(toasts[1]) end end)

hook.Add("DrawOverlay", "SherlockHNS_PartyToasts", function()
    if #toasts == 0 then return end

    local now = CurTime()
    for i = #toasts, 1, -1 do
        if toasts[i].expires <= now then table.remove(toasts, i) end
    end

    local w, h, gap = U(350), U(100), U(10)
    local kAccept, kDecline = K.Name("party_accept"), K.Name("party_decline")

    for i, t in ipairs(toasts) do
        -- entra deslizando da direita (ease-out)
        local p = math.min(1, (now - t.born) / 0.3)
        local e = 1 - (1 - p) ^ 3
        local x = ScrW() - w - U(24) + (1 - e) * (w + U(40))
        local y = U(120) + (i - 1) * (h + gap)

        UI.DrawHUDBox(x, y, w, h)
        local pad = UI.S("lg")

        UI.DrawLabel("CONVITE DE PARTY", x + pad, y + U(12))
        draw.SimpleText(UI.Fit(t.name, UI.Display(UI.Type.title), w - pad * 2), UI.Display(UI.Type.title),
            x + pad, y + U(30), C.text)
        draw.SimpleText(t.public and "Party pública" or "Party privada", Font(14, 500),
            x + pad, y + U(60), COL_DIM)
        draw.SimpleText("[" .. kAccept .. "] Aceitar   [" .. kDecline .. "] Recusar", Font(14),
            x + w - pad, y + U(60), C.text, TEXT_ALIGN_RIGHT)

        -- barra do tempo restante
        local frac = math.Clamp((t.expires - now) / t.total, 0, 1)
        UI.DrawProgress(x + pad, y + h - U(14), w - pad * 2, math.max(3, U(4)), frac)
    end
end)



-- Para quem quiser outras teclas: bind <tecla> hns_party_accept
concommand.Add("hns_party_accept", function() if toasts[1] then P.AcceptInvite(toasts[1]) end end)
concommand.Add("hns_party_decline", function() if toasts[1] then P.DeclineInvite(toasts[1]) end end)

-- ============================================================
-- Cor de cada integrante
-- O índice vem de P.GetMembers (líder primeiro, depois ordem de entidade), que é
-- igual em todos os clientes: cada amigo tem a mesma cor para a party inteira.
-- Vermelho e azul ficam de fora para não confundir com a aura de killer/runner.
-- ============================================================
local SLOT_COLORS = {
    Color(255, 200, 40),  -- amarelo
    Color(90, 225, 120),  -- verde
    Color(235, 110, 220), -- rosa
    Color(255, 145, 50),  -- laranja
    Color(160, 120, 255), -- roxo
    Color(70, 225, 215),  -- ciano
    Color(200, 230, 90),  -- lima
    Color(240, 240, 240), -- branco
}

local function SlotColor(index)
    return SLOT_COLORS[(index - 1) % #SLOT_COLORS + 1]
end

function P.SlotColor(ply)
    local id = P.GetId(ply)
    if id == 0 then return COL_DIM end
    for i, m in ipairs(GetCachedMembers(id)) do
        if m == ply then return SlotColor(i) end
    end
    return COL_DIM
end

-- Corpo visível do jogador (pill física, puppet de costume ou o próprio player)
local function BodyOf(ply)
    local ent = pk_pills and pk_pills.getMappedEnt and pk_pills.getMappedEnt(ply)
    if IsValid(ent) then
        if ent:GetClass() == "pill_ent_phys" then return ent end
        if ent.GetPuppet and IsValid(ent:GetPuppet()) then return ent:GetPuppet() end
    end
    return ply
end

local function IsBystander(p)
    if SH.IsBystander then return SH.IsBystander(p) end
    return SH.IsInMenu(p) or p:Team() == TEAM_SPECTATOR or p:GetObserverMode() ~= OBS_MODE_NONE
end

local function HUDHidden()
    if not SherlockHNS.UI.GameplayVisible() then return true end
    if SH.IsMenuOpen and SH.IsMenuOpen() then return true end
    if SH.HUD and SH.HUD.Hidden then return true end
    return hook.Run("SherlockHNS_ShouldDrawHUD") == false
end

-- Os amigos podem se "ver" (aura e nome)? Só runner vivo vendo runner vivo, na
-- preparação ou na rodada. Killers não ganham isso entre si, para não desbalancear.
local function AllyVisionActive(lp)
    if not IsValid(lp) or not lp:Alive() or lp:Team() ~= TEAM_HIDERS then return false end
    if P.GetId(lp) == 0 then return false end
    local state = GetGlobalInt("sherlockhns_state", ROUND_WAITING)
    return state == ROUND_PREP or SH.IsLive(state)
end

local function AllyVisible(m, lp)
    return IsValid(m) and m ~= lp and m:Alive() and m:Team() == TEAM_HIDERS
        and not m:IsDormant() and not IsBystander(m)
end

local function Shorten(name, maxChars)
    local len = utf8.len(name)
    if len and len > maxChars then
        return string.sub(name, 1, utf8.offset(name, maxChars + 1) - 1) .. "…"
    end
    return name
end

-- ============================================================
-- HUD da party (estilo battle royale): um card por amigo, com avatar, cor do
-- integrante e estado. Parties grandes trocam para linhas compactas e, se nem
-- assim couberem, o resto vira "+N".
-- ============================================================
local cvPartyHUD = CreateClientConVar("hns_party_hud", "1", true, false,
    "Mostra o HUD com os amigos da party (0/1).", 0, 1)

local FULL_MAX    = 6 -- acima disso vai direto para o modo compacto
local DEATH_FLASH = 1.5

local avatars     = {} -- [ply] = AvatarImage (desenhado manualmente no HUDPaint)
local lastAlive   = {} -- [ply] = bool, para piscar quando um amigo morre
local diedAt      = {} -- [ply] = CurTime() da morte

local function AvatarFor(ply)
    local av = avatars[ply]
    if IsValid(av) then return av end
    av = vgui.Create("AvatarImage")
    av:SetPaintedManually(true)
    av:SetMouseInputEnabled(false)
    av:SetPlayer(ply, 64)
    avatars[ply] = av
    return av
end

local function CleanupAvatars(keep)
    for ply, av in pairs(avatars) do
        if not keep[ply] then
            if IsValid(av) then av:Remove() end
            avatars[ply], lastAlive[ply], diedAt[ply] = nil, nil, nil
        end
    end
end

-- Distância só entre quem já se enxerga pela aura (runner vendo runner)
local function DistanceLabel(m, lp)
    if not AllyVisionActive(lp) or not AllyVisible(m, lp) then return nil end
    local meters = BodyOf(m):GetPos():Distance(lp:GetPos()) * 0.01905
    return ("%dm"):format(math.Round(meters))
end

-- Estado em texto curto (inclui o time quando vivo; o placar já mostra o time)
local function StatusLine(m)
    local txt, col = P.Status(m)
    if txt == "Vivo" then
        if m:Team() == TEAM_KILLERS then return "Vivo · Killer", col end
        if m:Team() == TEAM_HIDERS then return "Vivo · Runner", col end
    end
    return txt, col
end

local function DrawCard(m, slot, x, y, w, h, lp, now, leader)
    local alive   = m:Alive() and not IsBystander(m)
    local slotCol = SlotColor(slot)
    local txt, col = StatusLine(m)
    local dim     = alive and 1 or 0.55

    -- fundo; pisca vermelho logo depois da morte
    local flash = diedAt[m] and math.max(0, 1 - (now - diedAt[m]) / DEATH_FLASH) or 0
    draw.RoundedBox(UI.R("md"), x, y, w, h, C.hud)
    if flash > 0 then draw.RoundedBox(UI.R("md"), x, y, w, h, UI.Alpha(C.danger, 140 * flash)) end
    draw.RoundedBoxEx(U(4), x, y, U(4), h, ColorAlpha(slotCol, 255 * dim), true, false, true, false)

    local pad  = U(6)
    local size = h - pad * 2
    local ax   = x + U(4) + pad

    local av = AvatarFor(m)
    av:SetPos(ax, y + pad)
    av:SetSize(size, size)
    av:SetAlpha(alive and 255 or 110)
    av:PaintManual()

    -- moldura na cor do integrante; morto ganha um X por cima do avatar
    surface.SetDrawColor(slotCol.r, slotCol.g, slotCol.b, 220 * dim)
    surface.DrawOutlinedRect(ax - 1, y + pad - 1, size + 2, size + 2, 1)
    if not alive and txt == "Morto" then
        surface.SetDrawColor(COL_DEAD.r, COL_DEAD.g, COL_DEAD.b, 230)
        local i = U(6)
        surface.DrawLine(ax + i, y + pad + i, ax + size - i, y + pad + size - i)
        surface.DrawLine(ax + size - i, y + pad + i, ax + i, y + pad + size - i)
    end

    local tx   = ax + size + U(10)
    local dist = DistanceLabel(m, lp)
    local right = x + w - U(10)
    local distW = 0
    if dist then
        surface.SetFont(Font(13))
        distW = surface.GetTextSize(dist) + U(8)
        draw.SimpleText(dist, Font(13), right, y + h * 0.3, COL_DIM, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    local name = (m == leader and "★ " or "") .. Shorten(m:Nick(), 20)
    name = SherlockHNS.UI.Fit(name, Font(16), right - tx - distW)
    draw.SimpleText(name, Font(16), tx, y + h * 0.3, alive and C.text or C.subtle,
        TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(SherlockHNS.UI.Fit(txt, Font(13), right - tx), Font(13), tx, y + h * 0.72, col,
        TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function DrawCompact(m, slot, x, y, w, h, leader)
    local alive   = m:Alive() and not IsBystander(m)
    local slotCol = SlotColor(slot)
    local txt, col = P.Status(m)

    draw.RoundedBox(UI.R("sm"), x, y, w, h, C.hud)
    draw.RoundedBoxEx(U(4), x, y, U(3), h, ColorAlpha(slotCol, alive and 255 or 140), true, false, true, false)
    draw.RoundedBox(U(3), x + U(10), y + h / 2 - U(3), U(6), U(6), col)

    surface.SetFont(Font(13))
    local statusW = surface.GetTextSize(txt)
    local name = SherlockHNS.UI.Fit((m == leader and "★ " or "") .. Shorten(m:Nick(), 18), Font(14),
        w - U(34) - statusW)
    draw.SimpleText(name, Font(14), x + U(22), y + h / 2, alive and C.text or C.subtle,
        TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(txt, Font(13), x + w - U(8), y + h / 2, col, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

hook.Add("HUDPaint", "SherlockHNS_PartyHUD", function()
    if not cvPartyHUD:GetBool() or HUDHidden() then return end

    local lp = LocalPlayer()
    local id = P.GetId(lp)
    if id == 0 then
        if next(avatars) then CleanupAvatars({}) end
        return
    end

    local members = GetCachedMembers(id)
    local leader  = members[1]
    local now     = CurTime()

    local others, slots, keep = hudOthers, {}, {}
    for i = #others, 1, -1 do others[i] = nil end
    for i, m in ipairs(members) do
        if IsValid(m) then
            keep[m] = true
            if m ~= lp then
                others[#others + 1] = m
                slots[m] = i

                local alive = m:Alive()
                if lastAlive[m] and not alive then diedAt[m] = now end
                if alive then diedAt[m] = nil end
                lastAlive[m] = alive
            end
        end
    end
    CleanupAvatars(keep)
    if #others == 0 then return end

    local x, y = U(24), math.floor(ScrH() * 0.32)
    local available = ScrH() - y - U(240) - U(20)

    local fullH, compactH, gap = U(46), U(26), U(4)
    local compact = #others > FULL_MAX or #others * (fullH + gap) > available
    local rowH    = compact and compactH or fullH
    local w       = compact and U(220) or U(250)

    local alive = 0
    for _, m in ipairs(others) do
        if m:Alive() and not IsBystander(m) then alive = alive + 1 end
    end

    UI.DrawLabel("PARTY", x, y)
    surface.SetFont(UI.Font(UI.Type.caption, 700))
    local hw = surface.GetTextSize("PARTY ")
    draw.SimpleText(("%d/%d vivos"):format(alive, #others), UI.Font(UI.Type.caption), x + hw + U(4), y, COL_DIM)
    y = y + U(20)

    local limit = math.max(1, math.floor(available / (rowH + gap)))
    local shown = #others > limit and limit - 1 or #others
    shown = math.max(1, shown)

    for index = 1, shown do
        local m = others[index]
        if compact then
            DrawCompact(m, slots[m], x, y, w, rowH, leader)
        else
            DrawCard(m, slots[m], x, y, w, rowH, lp, now, leader)
        end
        y = y + rowH + gap
    end

    if shown < #others then
        local rest, restAlive = #others - shown, 0
        for index = shown + 1, #others do
            if others[index]:Alive() and not IsBystander(others[index]) then restAlive = restAlive + 1 end
        end
        draw.SimpleText(("+%d  (%d vivos)"):format(rest, restAlive), Font(13), x + U(6), y + U(2), COL_DIM)
    end
end)

-- ============================================================
-- Aura dos amigos: halo verde, só entre runners vivos durante a rodada.
-- Se a aura geral estiver ligada, ela já mostra todo mundo.
-- ============================================================
hook.Add("PreDrawHalos", "SherlockHNS_PartyAura", function()
    if not cvPartyAura:GetBool() then return end
    local lp = LocalPlayer()
    if not AllyVisionActive(lp) then return end
    if SH.IsMenuOpen and SH.IsMenuOpen() then return end
    if SH.AuraActive and SH.AuraActive() then return end
    if not SH.BodyEnts then return end

    local list = {}
    for _, m in ipairs(GetCachedMembers(P.GetId(lp))) do
        if AllyVisible(m, lp) then SH.BodyEnts(m, list) end
    end

    if #list > 0 then halo.Add(list, COL_AURA, 2, 2, 2, true, true) end
end)

-- ============================================================
-- Nome dos amigos: marcador acima da cabeça, visível através de paredes, com a
-- cor do integrante e a distância. Fora da tela vira uma seta presa na borda.
-- Segue a mesma regra da aura (runner vendo runner), mas continua aparecendo
-- quando a aura geral liga.
-- ============================================================
local cvPartyNames = CreateClientConVar("hns_party_names", "1", true, false,
    "Mostra o nome dos amigos da party acima da cabeça (0/1).", 0, 1)

local NEAR_FADE = 200 -- abaixo disso (unidades) o marcador fica translúcido

local function AnchorPos(m)
    local mins, maxs = BodyOf(m):WorldSpaceAABB()
    return Vector((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, maxs.z + 10)
end

local function Initial(m)
    return (m:Nick():match("%w") or "?"):upper()
end

local function Triangle(a, b, c)
    -- DrawPoly precisa de ordem horária na tela; troca se necessário
    local cross = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    if cross < 0 then b, c = c, b end
    surface.DrawPoly({ a, b, c })
end

-- Fora da tela: seta numa elipse ao redor da mira apontando para o amigo.
-- A elipse fica longe das bordas, então não cobre o HUD da party nem o da rodada.
local function DrawEdgeArrow(dx, dy, m, col)
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then dx, dy, len = 0, 1, 1 end
    dx, dy = dx / len, dy / len

    local px, py = ScrW() / 2 + dx * ScrW() * 0.3, ScrH() / 2 + dy * ScrH() * 0.36
    local r = U(9)

    draw.NoTexture()
    surface.SetDrawColor(col.r, col.g, col.b, 230)
    Triangle({ x = px + dx * r * 1.6, y = py + dy * r * 1.6 },
        { x = px - dy * r * 0.9, y = py + dx * r * 0.9 },
        { x = px + dy * r * 0.9, y = py - dx * r * 0.9 })

    draw.SimpleTextOutlined(Initial(m), Font(14), px - dx * r * 0.6, py - dy * r * 0.6, color_white,
        TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, Color(0, 0, 0, 200))
end

local function Overlaps(a, list)
    for _, b in ipairs(list) do
        if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then return true end
    end
    return false
end

local markers, placed = {}, {}

hook.Add("HUDPaint", "SherlockHNS_PartyNames", function()
    if not cvPartyNames:GetBool() or HUDHidden() then return end

    local lp = LocalPlayer()
    if not AllyVisionActive(lp) then return end

    local eye, fwd = EyePos(), EyeAngles():Forward()
    local aimed = SH.Nameplate and SH.Nameplate.Current
    for i = #markers, 1, -1 do markers[i] = nil end
    for i = #placed, 1, -1 do placed[i] = nil end

    for slot, m in ipairs(GetCachedMembers(P.GetId(lp))) do
        if AllyVisible(m, lp) and m ~= aimed then
            local col  = SlotColor(slot)
            local pos  = AnchorPos(m)
            local diff = pos - eye
            local scr  = pos:ToScreen()
            local behind = diff:Dot(fwd) <= 0

            if behind or scr.x < 0 or scr.x > ScrW() or scr.y < 0 or scr.y > ScrH() then
                local dx, dy = scr.x - ScrW() / 2, scr.y - ScrH() / 2
                if behind then dx, dy = -dx, -dy end
                DrawEdgeArrow(dx, dy, m, col)
            else
                markers[#markers + 1] = { m = m, col = col, x = scr.x, y = scr.y, dist = diff:Length() }
            end
        end
    end

    -- O mais perto ganha o espaço; quem ficaria por cima de outro vira só um pip.
    table.sort(markers, function(a, b) return a.dist < b.dist end)

    local padX, padY = U(8), U(3)
    for _, k in ipairs(markers) do
        k.nick   = Shorten(k.m:Nick(), 18)
        k.meters = ("%dm"):format(math.Round(k.dist * 0.01905))
        surface.SetFont(Font(15))
        local nw, nh = surface.GetTextSize(k.nick)
        surface.SetFont(Font(12, 500))
        local mw = surface.GetTextSize(k.meters)

        k.bw, k.bh = nw + mw + padX * 2 + U(6), nh + padY * 2
        k.bx = math.floor(math.Clamp(k.x - k.bw / 2, U(4), math.max(U(4), ScrW() - k.bw - U(4))))
        k.by = math.floor(k.y - k.bh - U(8))
        local box = { x = k.bx, y = k.by, w = k.bw, h = k.bh + U(6) }
        k.pip = Overlaps(box, placed)
        if not k.pip then placed[#placed + 1] = box end
    end

    -- desenha do mais longe para o mais perto (o mais perto fica por cima)
    draw.NoTexture()
    for i = #markers, 1, -1 do
        local k, col = markers[i], markers[i].col
        local a = k.dist < NEAR_FADE and math.Remap(k.dist, 0, NEAR_FADE, 0.35, 1) or 1

        if k.pip then
            local r = U(7)
            surface.SetDrawColor(col.r, col.g, col.b, 230 * a)
            Triangle({ x = k.x - r, y = k.y - r * 2 }, { x = k.x + r, y = k.y - r * 2 }, { x = k.x, y = k.y })
            draw.SimpleTextOutlined(Initial(k.m), Font(12), k.x, k.y - r * 2 - U(2), ColorAlpha(color_white, 255 * a),
                TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM, 1, Color(0, 0, 0, 180 * a))
        else
            draw.RoundedBox(UI.R("sm"), k.bx, k.by, k.bw, k.bh, UI.Alpha(C.hud, C.hud.a * a))
            surface.SetDrawColor(col.r, col.g, col.b, 255 * a)
            surface.DrawRect(k.bx, k.by + k.bh - U(2), k.bw, U(2))
            -- pontinha apontando para a cabeça
            draw.NoTexture()
            Triangle({ x = k.x - U(5), y = k.by + k.bh }, { x = k.x + U(5), y = k.by + k.bh },
                { x = k.x, y = k.by + k.bh + U(6) })

            draw.SimpleText(k.nick, Font(15), k.bx + padX, k.by + k.bh / 2, ColorAlpha(col, 255 * a),
                TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(k.meters, Font(12, 500), k.bx + k.bw - padX, k.by + k.bh / 2,
                ColorAlpha(COL_DIM, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end
    end
end)

-- ============================================================
-- Aba "Party" do menu: cl_menu.lua chama P.BuildTab(parent, ui)
-- ui = { U = fn, F = fn(size, weight), accent = Color, dim = Color }
-- ============================================================
function P.BuildTab(parent, ui)
    local UU, F = ui.U, ui.F
    local lp = LocalPlayer()

    local scroll = SherlockHNS.UI.Create("DScrollPanel", parent)
    scroll:Dock(FILL)

    local MM = SherlockHNS.UI.MenuMetrics
    local target = scroll -- seção que recebe os próximos controles

    local function Section(key, title, open)
        target = SherlockHNS.UI.Section(scroll, "menu/party/" .. key, title, open, ui)
    end

    local function Info(text)
        local l = SherlockHNS.UI.Create("DLabel", target)
        l:Dock(TOP)
        l:DockMargin(0, 0, 0, UU(6))
        l:SetTall(UU(26))
        l:SetFont(F(16))
        l:SetTextColor(ui.dim)
        l:SetText(text)
    end

    local function Btn(text, fn)
        SherlockHNS.UI.MenuButton(target, ui, text, fn)
    end

    -- leftFn() -> texto, estado (opcional), cor do estado
    -- buttons = { { label, fn, enabled } }  (o primeiro fica mais à direita)
    local function Row(leftFn, buttons)
        local row = SherlockHNS.UI.Create("DPanel", target)
        row:Dock(TOP)
        row:SetTall(UU(MM.row))
        row:DockMargin(0, 0, UU(MM.scrollbar), UU(MM.gap))

        local bw = UU(MM.side)
        for _, def in ipairs(buttons or {}) do
            local b = SherlockHNS.UI.Create("DButton", row)
            b:Dock(RIGHT)
            b:DockMargin(UU(6), UU(6), UU(6), UU(6))
            b:SetWide(bw)
            b:SetFont(F(15, 600))
            b:SetText(def[1])
            b:SetEnabled(def[3] ~= false)
            b.DoClick = def[2]
        end
        local used = #(buttons or {}) * (bw + UU(12))

        function row:Paint(w, h)
            UI.DrawBox(0, 0, w, h, C.surface, C.border, UI.R("sm"))
            local left, right, col = leftFn()
            draw.SimpleText(UI.Fit(left, F(16, 600), w - used - UU(120)), F(16, 600), UU(14), h / 2, C.text,
                TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if right then
                draw.SimpleText(right, F(14, 700), w - used - UU(14), h / 2, col or ui.dim,
                    TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
        end
    end

    local function Rebuild()
        scroll:Clear()
        target = scroll
        local id = P.GetId(lp)

        if id == 0 then
            Section("own", "Sua party", true)
            Info("Você não está em uma party.")
            Btn("Criar party pública", function() P.Create(true) end)
            Btn("Criar party privada", function() P.Create(false) end)

            if #toasts > 0 then
                Section("invites", "Convites recebidos", true)
                for _, t in ipairs(toasts) do
                    Row(function() return t.name, t.public and "pública" or "privada" end, {
                        { "Aceitar", function() P.AcceptInvite(t) end },
                        { "Recusar", function() P.DeclineInvite(t) end },
                    })
                end
            end

            Section("public", "Parties públicas", true)
            local list = P.PublicParties()
            if #list == 0 then Info("Nenhuma party pública no momento.") end
            for _, e in ipairs(list) do
                Row(function() return "Party de " .. e.name, e.count .. "/" .. P.MaxMembers end, {
                    { "Entrar", function() P.Join(e.id) end, e.count < P.MaxMembers },
                })
            end
            return
        end

        local members   = P.GetMembers(id)
        local leader    = members[1]
        local iAmLeader = lp:GetNWBool("hns_party_leader", false)
        local public    = lp:GetNWBool("hns_party_public", false)
        local full      = #members >= P.MaxMembers

        Section("members", ("Party de %s  -  %d/%d  -  %s"):format(
            IsValid(leader) and leader:Nick() or "?", #members, P.MaxMembers,
            public and "pública" or "privada"), true)

        for _, m in ipairs(members) do
            Row(function()
                if not IsValid(m) then return "?" end
                local txt, col = P.Status(m)
                return (m == leader and "★ " or "") .. m:Nick() .. (m == lp and "  (você)" or ""), txt, col
            end, (iAmLeader and m ~= lp) and { { "Expulsar", function() P.Kick(m) end } } or nil)
        end

        if iAmLeader then
            Btn(public and "Tornar a party privada" or "Tornar a party pública", function()
                P.SetPublic(not public)
            end)
        end

        Section("invite", "Convidar jogadores", true)
        if iAmLeader or public then
            local any = false
            local players = player.GetAll()
            table.sort(players, function(a, b) return a:Nick():lower() < b:Nick():lower() end)
            for _, p in ipairs(players) do
                if p ~= lp and P.GetId(p) == 0 then
                    any = true
                    Row(function() return IsValid(p) and p:Nick() or "?" end, {
                        { "Convidar", function() P.Invite(p) end, not full },
                    })
                end
            end
            if not any then Info("Ninguém disponível para convidar.") end
        else
            Info("Em party privada só o líder convida.")
        end

        target = scroll -- sair fica sempre visível, fora das seções
        Btn("Sair da party", function() P.Leave() end)
    end

    -- Reconstrói só quando algo muda (party de alguém, convites, jogadores)
    local function Signature()
        local parts = { #toasts }
        for _, t in ipairs(toasts) do parts[#parts + 1] = t.id end
        for _, p in ipairs(player.GetAll()) do
            parts[#parts + 1] = p:UserID() .. ":" .. P.GetId(p)
                .. (p:GetNWBool("hns_party_leader", false) and "L" or "")
                .. (p:GetNWBool("hns_party_public", false) and "P" or "")
        end
        return table.concat(parts, "|")
    end

    local lastSig, nextCheck = nil, 0
    function scroll:Think()
        if CurTime() < nextCheck then return end
        nextCheck = CurTime() + 0.4

        local sig = Signature()
        if sig ~= lastSig then
            lastSig = sig
            Rebuild()
        end
    end
end
