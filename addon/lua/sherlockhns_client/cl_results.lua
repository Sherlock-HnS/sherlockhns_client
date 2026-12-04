-- Server snapshots keep the result independent of respawns and spectator changes.
local SH, UI = SherlockHNS, SherlockHNS.UI
local WHITE, MUTED = Color(236, 242, 241), Color(146, 161, 159)
local GREEN, RED = Color(80, 231, 197), Color(255, 83, 76)
local BLACK = Color(5, 9, 10, 250)
local gradient = Material("vgui/gradient-d")
local materials = {}
local data, frame, shown

local function Icon(name)
    if name == "" then return end
    local path = "pills/" .. name .. ".png" -- identical to the Pills ContentIcon
    if materials[path] == nil then
        local mat = Material(path, "smooth")
        materials[path] = not mat:IsError() and mat or false
    end
    return materials[path] or nil
end

local function Time(value)
    local seconds = math.max(0, math.floor(value))
    return string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function Text(text, font, x, y, color, width, align)
    draw.SimpleText(width and UI.Fit(text, font, width) or text, font, x, y,
        color, align or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function Avatar(parent, id)
    if not id or id == "" then return end
    local avatar = vgui.Create("AvatarImage", parent)
    avatar:SetSteamID(id, 64)
    avatar:SetMouseInputEnabled(false)
    return avatar
end

local function Close()
    if IsValid(frame) then frame:Remove() end
    frame = nil
end

local function Open(result)
    Close()
    shown = result.id
    local survivorWin = result.winner == TEAM_HIDERS
    local accent = survivorWin and GREEN or RED
    local rows = survivorWin and result.survivors or result.killers
    local solo = #rows == 1 and rows[1].name
    local side = survivorWin and (solo and "SOBREVIVENTE" or "SOBREVIVENTES") or (solo and "KILLER" or "KILLERS")
    local outcome = solo and "VENCEU" or "VENCERAM"
    local totalKills = 0
    for _, killer in ipairs(result.killers) do totalKills = totalKills + killer.kills end
    local stats = ("ELIMINAÇÕES DOS KILLERS  %d   •   CAÇADA  %s"):format(totalKills, Time(result.duration))
    local born = RealTime()
    local fonts, scale
    local function U(n) return math.max(1, math.Round(n * scale)) end

    frame = vgui.Create("DFrame")
    local root = frame
    root:SetTitle("")
    root:ShowCloseButton(false)
    root:SetDraggable(false)
    root:SetSizable(false)
    UI.Window(root, ScrW(), ScrH(), 100)
    root:SetPos(0, 0)
    root:SetSize(ScrW(), ScrH())
    root:MakePopup()
    root:SetKeyboardInputEnabled(false)

    local hero = vgui.Create("DPanel", root)
    local board = vgui.Create("DPanel", root)
    local list = vgui.Create("DScrollPanel", board)
    list:GetVBar():SetHideButtons(true)
    local close = vgui.Create("DButton", root)
    close:SetText("FECHAR")
    close.DoClick = Close
    close.Paint = function(self, w, h)
        draw.RoundedBox(4, 0, 0, w, h, self:IsHovered() and Color(55, 65, 65) or Color(24, 31, 32))
    end
    close:SetTextColor(WHITE)

    root.Paint = function(self, w, h)
        surface.SetDrawColor(BLACK)
        surface.DrawRect(0, 0, w, h)
        -- Restrained diagonal accents echo the supplied victory references.
        draw.NoTexture()
        surface.SetDrawColor(accent.r, accent.g, accent.b, 8)
        surface.DrawPoly({{x=w*.68,y=0},{x=w,y=0},{x=w*.61,y=h},{x=w*.39,y=h}})
        surface.SetDrawColor(accent.r, accent.g, accent.b, 30)
        surface.DrawLine(w*.68, 0, w*.39, h)
        Text("RESULTADO DA PARTIDA", fonts.small, U(64), U(49), MUTED)
        surface.SetDrawColor(accent)
        surface.DrawRect(U(280), U(48), U(92), U(2))
        local left = math.max(0, result.expires - CurTime())
        Text("Próxima rodada em " .. math.ceil(left) .. "s", fonts.small,
            w / 2, h - U(35), MUTED, nil, TEXT_ALIGN_CENTER)
        self:SetAlpha(math.min(255, (RealTime() - born) * 850))
    end

    local function PaintHero(_, w, h)
        local cy = h * .42
        Text(solo and "VITÓRIA SOLO" or survivorWin and "A RESISTÊNCIA PREVALECEU" or "A CAÇADA TERMINOU", fonts.kicker, 0, cy - U(95), accent, w)
        Text(side, fonts.title, 0, cy, WHITE, w)
        Text(outcome, fonts.win, U(24), cy + U(90), accent, w - U(24))
        local line = survivorWin and (#rows .. (#rows == 1 and " jogador sobreviveu à rodada." or " jogadores sobreviveram à rodada."))
            or "Nenhum runner permaneceu na caçada."
        Text(solo or line, solo and fonts.heading or fonts.body, U(8), cy + U(170), solo and accent or MUTED, w - U(16))
        Text(stats, fonts.small, U(8), cy + U(208), MUTED, w - U(16))
    end

    hero.Paint = PaintHero
    board.Paint = function(_, w, h)
        draw.RoundedBox(U(8), 0, 0, w, h, Color(20, 28, 29, 230))
        surface.SetDrawColor(accent.r, accent.g, accent.b, 60)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        surface.SetDrawColor(accent)
        surface.DrawRect(0, 0, U(28), U(2))
        surface.DrawRect(0, 0, U(2), U(28))
        Text(survivorWin and "QUEM FICOU VIVO" or "KILLERS DA RODADA", fonts.small, U(28), U(32), accent)
        Text(survivorWin and "RELATÓRIO DE SOBREVIVÊNCIA" or "RELATÓRIO DA CAÇADA", fonts.heading, U(28), U(68), WHITE, w - U(56))
        surface.SetDrawColor(255, 255, 255, 12)
        surface.DrawRect(0, U(102), w, 1)
    end

    local cards = {}
    for index, row in ipairs(rows) do
        local card = vgui.Create("DPanel", list)
        card:Dock(TOP)
        local avatar = Avatar(card, row.steamid)
        local mat = not survivorWin and Icon(row.pill) or nil
        if avatar and mat then avatar:SetVisible(false) end
        card.Paint = function(_, w, h)
            draw.RoundedBox(U(6), 0, 0, w, h, Color(255, 255, 255, 3))
            if survivorWin then
                Text(string.format("%02d", index), fonts.small, U(14), h/2, MUTED)
                local badgeW = U(120)
                Text(row.name, fonts.name, U(100), h/2, WHITE, math.max(1, w-U(122)-badgeW))
                Text("SOBREVIVEU", fonts.small, w-U(16), h/2, accent, badgeW, TEXT_ALIGN_RIGHT)
            else
                local imageSize = h - U(24)
                if mat then
                    surface.SetDrawColor(255,255,255)
                    surface.SetMaterial(mat)
                    surface.DrawTexturedRect(U(12), U(12), imageSize, imageSize)
                else
                    draw.RoundedBox(U(6), U(12), U(12), imageSize, imageSize, Color(32,38,40))
                end
                surface.SetMaterial(gradient)
                surface.SetDrawColor(0,0,0,245)
                surface.DrawTexturedRect(U(12), U(12), imageSize, imageSize)
                Text(row.pillName ~= "" and row.pillName or "Pill não registrada", fonts.small,
                    U(22), h-U(26), WHITE, imageSize-U(20))
                local x, available = imageSize + U(32), w - imageSize - U(48)
                Text(row.name, fonts.name, x, U(35), WHITE, available)
                Text(string.format("%02d", row.kills), fonts.stat, x, U(93), accent)
                Text("ELIMINAÇÕES", fonts.small, x, U(126), MUTED, available)
                Text(Time(result.duration), fonts.stat, x, U(170), accent)
                Text("DURAÇÃO DA CAÇADA", fonts.small, x, U(203), MUTED, available)
            end
        end
        cards[#cards+1] = {panel=card, avatar=avatar, image=mat}
    end
    if #rows == 0 then
        local empty = vgui.Create("DLabel", list)
        empty:Dock(TOP)
        empty:SetText("Nenhum participante registrado neste resultado.")
        empty:SetTextColor(MUTED)
        empty:SetWrap(true)
        empty:SetTall(60)
    end

    local function Layout(w, h)
        scale = math.Clamp(math.min(w/1920, h/1080), .55, 1.5)
        local function F(size, weight) return UI.FontPixels(U(size), weight or 500, "Trebuchet MS") end
        fonts = {small=F(14), kicker=F(19,700), title=F(96,700), win=F(104,900),
            body=F(20), heading=F(26,700), name=F(23,700), stat=F(40,700)}
        local margin, top = U(64), U(120)
        local compact = w < 1100 or w/h < 1.4
        if compact then
            hero:SetPos(margin, top)
            hero:SetSize(w-margin*2, U(235))
            fonts.title, fonts.win = F(55,700), F(60,900)
            -- Use the same art with a short hero region on narrow displays.
            hero.Paint = function(_, hw, hh)
                Text(side, fonts.title, 0, U(35), WHITE, hw)
                Text(outcome, fonts.win, 0, U(99), accent, hw)
                Text(solo and ("VITÓRIA SOLO  •  " .. solo) or survivorWin and (#rows .. " sobrevivente(s) na rodada") or "Nenhum runner permaneceu na caçada.",
                    fonts.body, 0, U(155), solo and accent or MUTED, hw)
                Text(stats, fonts.small, 0, U(190), MUTED, hw)
            end
            board:SetPos(margin, top+U(210))
            board:SetSize(w-margin*2, math.max(U(210), h-top-U(285)))
        else
            hero.Paint = PaintHero
            hero:SetPos(margin, top)
            hero:SetSize(w*.43-margin, h-top-U(85))
            board:SetPos(w*.49, h*.22)
            board:SetSize(w*.51-margin, h*.60)
        end
        -- Fit the entire victory word instead of truncating it with an ellipsis.
        surface.SetFont(fonts.title)
        local titleW = surface.GetTextSize(side)
        if titleW > hero:GetWide() then fonts.title = UI.FontPixels(math.max(12, math.floor(U(compact and 55 or 96)*hero:GetWide()/titleW)),700,"Trebuchet MS") end
        list:SetPos(U(18), U(118))
        list:SetSize(board:GetWide()-U(36), board:GetTall()-U(136))
        close:SetFont(fonts.small)
        close:SetSize(U(100),U(34))
        close:SetPos(w-margin-U(100),U(32))
        for _, item in ipairs(cards) do
            item.panel:SetTall(U(survivorWin and 88 or 234))
            item.panel:DockMargin(0,0,U(6),U(10))
            if item.avatar then
                item.avatar:SetSize(U(survivorWin and 48 or 90),U(survivorWin and 48 or 90))
                item.avatar:SetPos(U(survivorWin and 44 or 65),U(survivorWin and 20 or 40))
            end
        end
    end
    Layout(ScrW(),ScrH())
    local lastW,lastH = ScrW(),ScrH()
    root.Think = function(self)
        if GetGlobalInt("sherlockhns_state",ROUND_WAITING) ~= ROUND_END or CurTime() >= result.expires then Close(); return end
        if lastW ~= ScrW() or lastH ~= ScrH() then
            lastW,lastH=ScrW(),ScrH()
            self:SetPos(0,0); self:SetSize(lastW,lastH); Layout(lastW,lastH)
        end
    end
end

net.Receive("sherlockhns_results", function()
    local result = {id=net.ReadUInt(32),winner=net.ReadUInt(8),duration=net.ReadFloat(),expires=net.ReadFloat(),survivors={},killers={}}
    for i=1,net.ReadUInt(8) do result.survivors[i]={name=net.ReadString(),steamid=net.ReadString()} end
    for i=1,net.ReadUInt(8) do
        result.killers[i]={name=net.ReadString(),steamid=net.ReadString(),kills=net.ReadUInt(16),pill=net.ReadString(),pillName=net.ReadString()}
    end
    data=result
end)

hook.Add("Think","SherlockHNS_ResultWindow",function()
    if data and data.id ~= shown and CurTime() < data.expires
        and GetGlobalInt("sherlockhns_state",ROUND_WAITING) == ROUND_END then Open(data) end
end)
hook.Add("InitPostEntity","SherlockHNS_RequestResults",function()
    timer.Simple(1,function()
        if util.NetworkStringToID("sherlockhns_results_request") == 0 then return end
        net.Start("sherlockhns_results_request"); net.SendToServer()
    end)
end)
