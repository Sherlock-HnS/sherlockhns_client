-- Shared client UI. Authored for SherlockHNS; no reference implementation is imported.
--
-- Design system do Sherlock HnS. TODA tela do jogo (menu, scoreboard, votações,
-- painel admin, HUD, resultados, Outfitter, Emotes) usa só estes tokens e
-- primitivas; o site (sherlockhns_web/src/styles.css) e a tela de carregamento
-- espelham os mesmos valores. Mudou uma cor aqui? Mude lá também.
SherlockHNS.UI = SherlockHNS.UI or {}
local UI = SherlockHNS.UI

-- ===== Cores =====
-- Superfícies vão do mais escuro (fundo da janela) ao mais claro (hover).
UI.Colors = {
    background = Color(18, 18, 21, 248), -- corpo das janelas
    surface    = Color(30, 30, 35),      -- cartões, campos, linhas
    raised     = Color(42, 42, 48),      -- hover / item ativo
    hover      = Color(52, 52, 59),      -- pressionado
    border     = Color(62, 62, 70),      -- contornos de 1 px
    header     = Color(24, 24, 28),      -- faixa de título das janelas

    text       = Color(236, 236, 240),
    muted      = Color(160, 160, 170),
    subtle     = Color(112, 112, 122),

    accent     = Color(210, 168, 40),    -- dourado Sherlock (único accent)
    accentHi   = Color(236, 194, 70),
    accentSoft = Color(210, 168, 40, 46), -- realce do próprio jogador / seleção
    onAccent   = Color(20, 20, 22),       -- texto sobre o dourado

    danger     = Color(226, 76, 68),
    success    = Color(84, 196, 120),
    info       = Color(96, 170, 240),
    warning    = Color(236, 150, 50),

    killer     = Color(226, 76, 68),     -- = danger
    runner     = Color(96, 170, 240),    -- = info
    lms        = Color(255, 204, 72),

    gold       = Color(255, 210, 70),
    silver     = Color(205, 210, 222),
    bronze     = Color(205, 136, 80),

    hud        = Color(16, 16, 20, 226), -- caixas da HUD
    overlay    = Color(8, 8, 10, 225),   -- escurecimento de tela cheia
    rowAlt     = Color(255, 255, 255, 6),
}
local C = UI.Colors

-- ===== Raios, espaçamento e tipografia (unidades lógicas, passam por UI.Unit) =====
UI.Radius = { sm = 4, md = 6, lg = 10 }
UI.Space  = { xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32 }
-- Escala de texto. Corpo em Tahoma (UI.Font); títulos em VCR OSD Mono (UI.Display).
UI.Type   = { caption = 13, small = 14, body = 16, large = 18, title = 22, heading = 28, display = 34, hero = 52 }

-- Viewport metrics are stable between resize events; HUD code can call Scale()
-- and Unit() repeatedly without querying the screen dimensions every frame.
local scale = math.min(ScrW() / 1920, ScrH() / 1080)

-- Font cache is split by weight and pixel size. Alternate families get an
-- independent two-level cache so they cannot collide with the default Tahoma.
local fontCache = {}
local alternateFontCaches = {}
local fontPrefixes = {
    Tahoma = 'HNS_UI_',
    ['Trebuchet MS'] = 'HNS_UI_Trebuchet_MS_',
}

function UI.Scale() return scale end

function UI.Unit(value) return math.max(1, math.Round(value * scale)) end

local function GetFontCache(font)
    if font == 'Tahoma' then return fontCache end

    local byFamily = alternateFontCaches[font]
    if not byFamily then
        byFamily = {}
        alternateFontCaches[font] = byFamily
    end
    return byFamily
end

-- Accepts logical UI units and applies the shared viewport scale once.
function UI.Font(size, weight, font)
    return UI.FontPixels(UI.Unit(size), weight, font)
end

-- For callers that already calculated their final pixel size (HUD.U, for example).
function UI.FontPixels(size, weight, font)
    weight = weight or 500
    font = font or 'Tahoma'

    local pixels = math.max(12, math.Round(size))
    local cache = GetFontCache(font)
    local byW = cache[weight]
    if not byW then
        byW = {}
        cache[weight] = byW
    end

    local name = byW[pixels]
    if name then return name end

    local prefix = fontPrefixes[font] or ('HNS_UI_' .. font:gsub('[^%w]', '_') .. '_')
    name = prefix .. pixels .. '_' .. weight
    UI.Fonts = UI.Fonts or {}
    if not UI.Fonts[name] then
        surface.CreateFont(name, { font = font, size = pixels, weight = weight, extended = true })
        UI.Fonts[name] = true
    end

    byW[pixels] = name
    return name
end

-- Fonte de títulos (menu, cabeçalhos de janela, números grandes). No Linux o GMod
-- resolve fontes do addon pelo nome do arquivo.
local function DisplayFamily()
    local linux = system and system.IsLinux and system.IsLinux()
    return linux and 'vcr_osd_mono' or 'VCR OSD Mono'
end
function UI.DisplayFamily() return DisplayFamily() end

function UI.Display(size, weight)
    return UI.Font(size, weight or 500, DisplayFamily())
end

-- Raio escalado: UI.R('md') ou UI.R(8)
function UI.R(radius)
    return UI.Unit(UI.Radius[radius] or radius or UI.Radius.md)
end

-- Espaçamento escalado: UI.S('lg') ou UI.S(20)
function UI.S(space)
    return UI.Unit(UI.Space[space] or space or UI.Space.md)
end

-- Cor com alfa trocado, sem depender de ColorAlpha (testes sem engine).
function UI.Alpha(color, alpha)
    return Color(color.r, color.g, color.b, alpha)
end

-- Iterate code points so shortened labels remain valid UTF-8.
function UI.Fit(value, font, width)
    local text = tostring(value or '')
    if not utf8.len(text) then text = text:gsub('[\128-\255]', '?') end
    surface.SetFont(font)
    if surface.GetTextSize(text) <= width then return text end
    local suffix = '…'
    if surface.GetTextSize(suffix) > width then return '' end
    local result = ''
    for _, code in utf8.codes(text) do
        local nextText = result .. utf8.char(code)
        if surface.GetTextSize(nextText .. suffix) > width then break end
        result = nextText
    end
    return result .. suffix
end

function UI.Bounds(w, h)
    local margin = math.min(16, math.floor(math.min(ScrW(), ScrH()) / 20))
    return math.max(1, math.min(w, ScrW() - margin * 2)), math.max(1, math.min(h, ScrH() - margin * 2))
end

local windows = setmetatable({}, { __mode = 'k' })
function UI.HasWindow(minimumPriority, except)
    for panel, size in pairs(windows) do
        if panel ~= except and IsValid(panel) and panel:IsVisible() and size[3] >= (minimumPriority or 70) then return true end
    end
    return false
end

function UI.GameplayVisible()
    return not UI.HasWindow(70) and not (SherlockHNS.IsMenuOpen and SherlockHNS.IsMenuOpen())
end

function UI.Window(panel, width, height, priority)
    windows[panel] = { width, height, priority or 50 }
    panel:SetSize(UI.Bounds(width, height))
    panel:Center()
    panel:SetZPos(priority or 50)
end

hook.Add('OnScreenSizeChanged', 'HNS_UI_Viewport', function()
    scale = math.min(ScrW() / 1920, ScrH() / 1080)
    fontCache = {}
    alternateFontCaches = {}

    for panel, size in pairs(windows) do
        if IsValid(panel) then
            panel:SetSize(UI.Bounds(size[1], size[2])); panel:Center(); panel:InvalidateLayout(true)
        end
    end
end)
-- Medidas padrão de botões e espaçamentos (unidades do painel admin, em px).
UI.Metrics = { button = 30, compact = 90, wide = 140, pad = 10, gap = 6, header = 32 }
-- Menu do jogador: unidades lógicas, passam por ui.U()
UI.MenuMetrics = { button = 40, row = 44, side = 116, gap = 6, scrollbar = 16, header = 40, pad = 12 }
local M, MM = UI.Metrics, UI.MenuMetrics

-- Explicit flow containers preserve creation order and grow vertically when actions wrap.
function UI.Flow(panel, height)
    panel.PerformLayout = function(self, width)
        local x, y, rowHeight = 0, 0, height or M.button
        for _, child in ipairs(self:GetChildren()) do
            if child:IsVisible() then
                child.HNSFlowWidth = child.HNSFlowWidth or child:GetWide()
                local cw = math.min(child.HNSFlowWidth, math.max(1, width))
                if x > 0 and x + cw > width then
                    x = 0; y = y + rowHeight + 6
                end
                child:Dock(NODOCK)
                child:SetPos(x, y); child:SetSize(cw, rowHeight)
                x = x + cw + 6
            end
        end
        local wanted = y + rowHeight
        if self:GetTall() ~= wanted then self:SetTall(wanted) end
    end
end

-- Sidebars become a top pane on narrow displays. The content keeps the remaining space.
function UI.Split(parent, sidebar, preferred, breakpoint)
    local previous = parent.PerformLayout
    parent.PerformLayout = function(self, w, h)
        if previous then previous(self, w, h) end
        if w < (breakpoint or 760) then
            sidebar:Dock(TOP); sidebar:SetTall(math.min(180, math.floor(h * 0.35)))
            sidebar:DockMargin(0, 0, 0, 8)
        else
            sidebar:Dock(LEFT); sidebar:SetWide(math.min(preferred, math.floor(w * 0.38)))
            sidebar:DockMargin(0, 0, 8, 0)
        end
    end
end

function UI.Form(parent)
    local scroll = UI.Create('DScrollPanel', parent)
    scroll.DockPadding = function(self, ...) self:GetCanvas():DockPadding(...) end
    scroll:DockPadding(10, 10, 10, 10)
    return scroll
end

-- ===== Primitivas de desenho =====
-- Todas as telas desenham caixas, linhas, cabeçalhos e barras por aqui, para que
-- raio, contorno e espaçamento sejam idênticos em todo lugar.

-- Caixa com contorno de 1 px (o contorno fica dentro da área).
function UI.DrawBox(x, y, w, h, fill, border, radius)
    radius = radius or UI.R('md')
    if border then
        draw.RoundedBox(radius, x, y, w, h, border)
        draw.RoundedBox(math.max(0, radius - 1), x + 1, y + 1, w - 2, h - 2, fill)
    else
        draw.RoundedBox(radius, x, y, w, h, fill)
    end
end

-- Sombra suave atrás de janelas e cartões flutuantes.
local shadow = Color(0, 0, 0, 0)
function UI.DrawShadow(x, y, w, h, radius, strength)
    radius = radius or UI.R('lg')
    strength = strength or 1
    for i = 1, 3 do
        shadow.a = math.floor(26 * strength / i)
        local o = UI.Unit(i * 3)
        draw.RoundedBox(radius + o, x - o, y - o + UI.Unit(2), w + o * 2, h + o * 2, shadow)
    end
end

-- Janela/painel principal: sombra, corpo, contorno.
function UI.DrawPanel(x, y, w, h, fill)
    UI.DrawShadow(x, y, w, h)
    UI.DrawBox(x, y, w, h, fill or C.background, C.border, UI.R('lg'))
end

-- Caixa da HUD: fundo translúcido, contorno tingido, filete de cor no topo.
function UI.DrawHUDBox(x, y, w, h, tint)
    tint = tint or C.accent
    draw.RoundedBox(UI.R('md'), x, y, w, h, C.hud)
    surface.SetDrawColor(tint.r, tint.g, tint.b, 70)
    surface.DrawOutlinedRect(x, y, w, h, 1)
    surface.SetDrawColor(tint.r, tint.g, tint.b, 255)
    surface.DrawRect(x + UI.R('md'), y, w - UI.R('md') * 2, math.max(2, UI.Unit(2)))
end

-- Título de janela/aba: texto em fonte de títulos + filete dourado abaixo.
-- Retorna a altura ocupada. subtitle e right (texto à direita) são opcionais.
function UI.DrawTitle(x, y, w, title, subtitle, right)
    local font = UI.Display(UI.Type.heading)
    surface.SetFont(font)
    local _, th = surface.GetTextSize('Ag')
    local rightW = 0
    if right and right ~= '' then
        local rf = UI.Font(UI.Type.small, 600)
        surface.SetFont(rf)
        rightW = surface.GetTextSize(right) + UI.S('md')
        draw.SimpleText(right, rf, x + w, y + th / 2, C.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
    draw.SimpleText(UI.Fit(title or '', font, w - rightW), font, x, y, C.text)
    local ly = y + th + UI.S('xs')
    surface.SetDrawColor(C.accent)
    surface.DrawRect(x, ly, UI.Unit(48), math.max(2, UI.Unit(3)))
    local bottom = ly + UI.Unit(3)
    if subtitle and subtitle ~= '' then
        local sf = UI.Font(UI.Type.small)
        draw.SimpleText(UI.Fit(subtitle, sf, w), sf, x, bottom + UI.S('sm'), C.muted)
        surface.SetFont(sf)
        local _, sh = surface.GetTextSize('Ag')
        bottom = bottom + UI.S('sm') + sh
    end
    return bottom - y
end

-- Rótulo de seção (MAIÚSCULAS pequenas em dourado) com contador opcional.
function UI.DrawLabel(text, x, y, color, alignX, alignY)
    draw.SimpleText(text, UI.Font(UI.Type.caption, 700), x, y, color or C.accent,
        alignX or TEXT_ALIGN_LEFT, alignY or TEXT_ALIGN_TOP)
end

-- Barra de progresso (trilho + preenchimento), frac entre 0 e 1.
function UI.DrawProgress(x, y, w, h, frac, color, track)
    frac = math.max(0, math.min(1, frac or 0))
    local r = math.floor(h / 2)
    draw.RoundedBox(r, x, y, w, h, track or Color(255, 255, 255, 22))
    if frac > 0 then draw.RoundedBox(r, x, y, math.max(h, w * frac), h, color or C.accent) end
end

-- Etiqueta arredondada; retorna a largura desenhada.
function UI.DrawBadge(text, x, y, color, alignRight, font)
    font = font or UI.Font(UI.Type.caption, 700)
    color = color or C.accent
    surface.SetFont(font)
    local tw, th = surface.GetTextSize(text)
    local px, h = UI.S('sm'), th + UI.Unit(4)
    local w = tw + px * 2
    if alignRight then x = x - w end
    draw.RoundedBox(UI.R('sm'), x, y - h / 2, w, h, Color(color.r, color.g, color.b, 40))
    draw.SimpleText(text, font, x + px, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    return w
end

-- Linha de lista: zebra, realce (jogador local / vencedor) e hover iguais em todas as listas.
-- state: nil | 'alt' | 'hover' | 'highlight' | 'selected'
function UI.DrawRow(x, y, w, h, state, index)
    local fill = (index and index % 2 == 0) and C.rowAlt or nil
    if state == 'hover' then fill = C.raised
    elseif state == 'selected' then fill = C.hover
    elseif state == 'highlight' then fill = C.accentSoft end
    if fill then draw.RoundedBox(UI.R('sm'), x, y, w, h, fill) end
    if state == 'highlight' or state == 'selected' then
        surface.SetDrawColor(C.accent)
        surface.DrawRect(x, y + UI.Unit(4), math.max(2, UI.Unit(3)), h - UI.Unit(8))
    end
end

-- Status com tempo na HUD (cooldown, force field, troca de killer...): caixa
-- centralizada em cx com rótulo à esquerda, valor à direita e barra embaixo.
-- Retorna a altura usada.
function UI.DrawStatus(cx, y, label, value, frac, color, alpha)
    color = color or C.accent
    local w, h = math.min(UI.Unit(300), ScrW() - 32), UI.Unit(50)
    local x = cx - w / 2
    local pad = UI.S('md')
    UI.DrawHUDBox(x, y, w, h, color)
    local font = UI.Font(UI.Type.small, 800)
    draw.SimpleText(label, font, x + pad, y + UI.Unit(18), color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    if value then
        draw.SimpleText(value, UI.Display(UI.Type.large), x + w - pad, y + UI.Unit(18), C.text,
            TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
    if frac then
        UI.DrawProgress(x + pad, y + h - UI.Unit(14), w - pad * 2, math.max(3, UI.Unit(5)), frac, color)
    end
    return h
end

-- Texto solto na HUD (sem caixa), com sombra discreta em vez de contorno preto.
local textShadow = Color(0, 0, 0, 200)
function UI.ShadowText(text, font, x, y, color, alignX, alignY)
    textShadow.a = math.floor(200 * (color.a or 255) / 255)
    draw.SimpleText(text, font, x + 1, y + 2, textShadow, alignX, alignY)
    draw.SimpleText(text, font, x, y, color, alignX, alignY)
end

-- Faixa de ferramenta (Morph Gun, Barreira...): título colorido + linha de atalhos,
-- centralizada acima das habilidades.
function UI.DrawToolHUD(title, hint, color)
    color = color or C.accent
    local tf, hf = UI.Font(UI.Type.body, 800), UI.Font(UI.Type.caption)
    surface.SetFont(tf)
    local tw = surface.GetTextSize(title)
    surface.SetFont(hf)
    local hw = surface.GetTextSize(hint or '')
    local pad = UI.S('lg')
    local w = math.min(ScrW() - 32, math.max(tw, hw) + pad * 2)
    local h = UI.Unit(hint and 54 or 34)
    local x, y = ScrW() / 2 - w / 2, ScrH() - UI.Unit(170) - h
    UI.DrawHUDBox(x, y, w, h, color)
    draw.SimpleText(UI.Fit(title, tf, w - pad * 2), tf, ScrW() / 2, y + UI.Unit(10), color, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
    if hint then
        draw.SimpleText(UI.Fit(hint, hf, w - pad * 2), hf, ScrW() / 2, y + h - UI.Unit(10), C.muted,
            TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
    end
end

-- Texto de estado vazio, centralizado.
function UI.DrawEmpty(text, w, h)
    draw.SimpleText(text, UI.Font(UI.Type.body), w / 2, h / 2, C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

-- Cor de posição no ranking (1º ouro, 2º prata, 3º bronze).
function UI.RankColor(position)
    return (position == 1 and C.gold) or (position == 2 and C.silver) or (position == 3 and C.bronze) or C.text
end

-- Cor de ping (bom / médio / ruim).
function UI.PingColor(ping)
    if ping < 60 then return C.success end
    if ping < 120 then return C.warning end
    return C.danger
end

-- ===== Skin Derma =====
local skin = { PrintName = 'Sherlock HnS', Author = 'SherlockHNS' }
skin.Colours = table.Copy(derma.GetSkinTable().Default.Colours)
skin.Colours.Label.Default = C.text
skin.Colours.Label.Dark = C.text
skin.Colours.Label.Bright = color_white
for _, state in pairs(skin.Colours.Tab) do
    state.Normal = C.muted; state.Hover = C.text; state.Down = C.accent; state.Disabled = C.subtle
end
skin.Colours.Button.Normal = C.text
skin.Colours.Button.Hover = color_white
skin.Colours.Button.Down = C.accent
skin.Colours.Button.Disabled = C.subtle
-- DComboBox choices are DMenuOption buttons, so theme both the closed field
-- and the menu options through the skin used by the whole gamemode.
skin.Colours.ComboBox = skin.Colours.ComboBox or {}
skin.Colours.ComboBox.Default = C.text
skin.Colours.ComboBox.Disabled = C.subtle
skin.Colours.Menu = skin.Colours.Menu or {}
skin.Colours.Menu.Normal = C.text
skin.Colours.Menu.Hover = color_white
skin.Colours.Menu.Down = C.accent
skin.Colours.Menu.Disabled = C.subtle
skin.Colours.Tree = skin.Colours.Tree or {}
skin.Colours.Tree.Normal = C.text; skin.Colours.Tree.Hover = color_white; skin.Colours.Tree.Selected = C.accent
skin.Colours.Category = skin.Colours.Category or {}
skin.Colours.Category.Header = C.text; skin.Colours.Category.Header_Closed = C.muted
skin.Colours.Category.Line = skin.Colours.Category.Line or {}
skin.Colours.Category.Line.Text = C.text; skin.Colours.Category.Line.Text_Hover = color_white
skin.Colours.Category.Line.Text_Selected = C.accent
skin.Colours.Category.LineAlt = skin.Colours.Category.LineAlt or {}
skin.Colours.Category.LineAlt.Text = C.text; skin.Colours.Category.LineAlt.Text_Hover = color_white
skin.Colours.Category.LineAlt.Text_Selected = C.accent
skin.Colours.Properties = skin.Colours.Properties or {}
skin.Colours.Properties.Label_Normal = C.text; skin.Colours.Properties.Label_Selected = C.accent
skin.Colours.Properties.Label_Hover = color_white
skin.Colours.Properties.Title = C.text; skin.Colours.Properties.Column_Normal = C.surface
skin.Colours.Properties.Column_Selected = C.raised; skin.Colours.Properties.Column_Hover = C.raised
skin.Colours.Properties.Border = C.border
skin.Colours.TooltipText = C.text

local function HeaderHeight() return math.max(32, UI.Unit(44)) end
UI.FrameHeader = HeaderHeight

function skin:PaintFrame(panel, w, h)
    local r = UI.R('lg')
    UI.DrawBox(0, 0, w, h, C.background, C.border, r)
    local hh = HeaderHeight()
    draw.RoundedBoxEx(r - 1, 1, 1, w - 2, hh - 1, C.header, true, true, false, false)
    surface.SetDrawColor(C.border); surface.DrawRect(1, hh, w - 2, 1)
    surface.SetDrawColor(C.accent); surface.DrawRect(UI.S('lg'), hh - 1, UI.Unit(48), 2)
end

-- Variantes de botão: panel.hnsVariant = 'primary' | 'danger' | 'ghost' (padrão: neutro)
function skin:PaintButton(panel, w, h)
    if not panel:GetPaintBackground() then return end
    local variant = panel.hnsVariant
    local disabled = panel.GetDisabled and panel:GetDisabled()
    local down, hover = panel:IsDown(), panel:IsHovered() and not disabled
    local r = UI.R('sm')
    if variant == 'primary' or variant == 'danger' then
        local base = variant == 'danger' and C.danger or C.accent
        local fill = Color(base.r, base.g, base.b, disabled and 90 or (down and 200 or (hover and 255 or 230)))
        draw.RoundedBox(r, 0, 0, w, h, fill)
    elseif variant == 'ghost' then
        if hover or down then draw.RoundedBox(r, 0, 0, w, h, down and C.hover or C.raised) end
    else
        UI.DrawBox(0, 0, w, h, down and C.hover or (hover and C.raised or C.surface),
            hover and C.subtle or C.border, r)
    end
    if panel.hnsActive then
        surface.SetDrawColor(C.accent); surface.DrawRect(r, h - 2, w - r * 2, 2)
    end
    if panel:HasFocus() and not variant then
        surface.SetDrawColor(C.accent); surface.DrawOutlinedRect(0, 0, w, h)
    end
end

function skin:PaintComboBox(panel, w, h)
    UI.DrawBox(0, 0, w, h, panel:IsHovered() and C.raised or C.surface,
        (panel:HasFocus() or panel:IsMenuOpen()) and C.accent or C.border, UI.R('sm'))
end

function skin:PaintComboDownArrow(panel, w, h)
    local cx, cy, s = w / 2, h / 2, math.max(3, math.floor(h / 6))
    draw.NoTexture()
    surface.SetDrawColor(C.muted)
    surface.DrawPoly({ { x = cx - s, y = cy - s / 2 }, { x = cx + s, y = cy - s / 2 }, { x = cx, y = cy + s / 2 } })
end

function skin:PaintTextEntry(panel, w, h)
    UI.DrawBox(0, 0, w, h, C.surface, panel:HasFocus() and C.accent or C.border, UI.R('sm'))
    panel:DrawTextEntryText(C.text, C.accent, C.text)
end

function skin:PaintMenu(panel, w, h)
    UI.DrawBox(0, 0, w, h, C.surface, C.border, UI.R('sm'))
end

function skin:PaintMenuSpacer(panel, w, h)
    surface.SetDrawColor(C.border); surface.DrawRect(UI.S('sm'), math.floor(h / 2), w - UI.S('sm') * 2, 1)
end

function skin:PaintMenuOption(panel, w, h)
    if panel:IsHovered() or panel:IsDown() then
        draw.RoundedBox(UI.R('sm'), 2, 1, w - 4, h - 2, panel:IsDown() and C.hover or C.raised)
    end
end

function skin:PaintPropertySheet(panel, w, h)
    local active = panel.GetActiveTab and panel:GetActiveTab()
    local offset = IsValid(active) and active:GetTall() or 0
    UI.DrawBox(0, offset, w, h - offset, C.background, C.border, UI.R('md'))
end

function skin:PaintTab(panel, w, h)
    local active = panel:IsActive()
    if active then
        draw.RoundedBoxEx(UI.R('md'), 0, 0, w, h, C.raised, true, true, false, false)
        surface.SetDrawColor(C.accent); surface.DrawRect(0, 0, w, 2)
    elseif panel:IsHovered() then
        draw.RoundedBoxEx(UI.R('md'), 0, 0, w, h, C.surface, true, true, false, false)
    end
end

function skin:PaintListView(panel, w, h) UI.DrawBox(0, 0, w, h, C.surface, C.border, UI.R('sm')) end

function skin:PaintListViewLine(panel, w, h)
    if panel:IsLineSelected() then
        surface.SetDrawColor(C.accentSoft); surface.DrawRect(0, 0, w, h)
        surface.SetDrawColor(C.accent); surface.DrawRect(0, 0, 2, h)
    elseif panel:IsHovered() then
        surface.SetDrawColor(C.raised); surface.DrawRect(0, 0, w, h)
    elseif panel.m_bAlt then
        surface.SetDrawColor(C.rowAlt); surface.DrawRect(0, 0, w, h)
    end
end

function skin:PaintVScrollBar(panel, w, h)
    draw.RoundedBox(UI.R('sm'), math.floor(w / 2) - 3, 0, 6, h, C.surface)
end

function skin:PaintScrollBarGrip(panel, w, h)
    local active = panel:IsHovered() or panel.Depressed
    draw.RoundedBox(UI.R('sm'), math.floor(w / 2) - 3, 0, 6, h, active and C.accentHi or C.accent)
end

function skin:PaintCheckBox(panel, w, h)
    local checked = panel:GetChecked()
    local hover = panel:IsHovered()
    if checked then
        draw.RoundedBox(UI.R('sm'), 0, 0, w, h, hover and C.accentHi or C.accent)
        draw.NoTexture()
        surface.SetDrawColor(C.onAccent)
        -- visto desenhado com dois traços
        local t = math.max(2, math.floor(w / 7))
        for i = 0, t - 1 do
            surface.DrawLine(w * 0.22, h * 0.52 + i, w * 0.42, h * 0.72 + i)
            surface.DrawLine(w * 0.42, h * 0.72 + i, w * 0.78, h * 0.30 + i)
        end
    else
        UI.DrawBox(0, 0, w, h, C.surface, hover and C.accent or C.border, UI.R('sm'))
    end
end

-- Trilha do slider: linha de referência, marcas em 0/25/50/75/100% e trecho
-- preenchido em dourado até o centro da bolinha. Recebe o DSlider (o DNumSlider
-- pinta o DSlider interno pelo hook "NumSlider").
local function PaintSliderTrack(panel, w, h)
    local th = math.max(2, UI.Unit(4))
    local y = math.floor((h - th) / 2)
    local knob = panel.Knob
    local kw = IsValid(knob) and knob:GetWide() or 0
    -- com SetTrapInside a bolinha anda de kw/2 até w - kw/2
    local x0, span = math.floor(kw / 2), math.max(1, w - kw)

    local tick = math.max(1, UI.Unit(1))
    local th2 = math.max(th + 4, UI.Unit(12))
    surface.SetDrawColor(C.border)
    for i = 0, 4 do
        surface.DrawRect(math.floor(x0 + span * i / 4 - tick / 2), math.floor((h - th2) / 2), tick, th2)
    end

    draw.RoundedBox(math.floor(th / 2), x0, y, span, th, C.border)
    if IsValid(knob) then
        local kx = knob:GetX() + kw / 2
        if kx > x0 then draw.RoundedBox(math.floor(th / 2), x0, y, kx - x0, th, C.accent) end
    end
end

function skin:PaintSlider(panel, w, h) PaintSliderTrack(panel, w, h) end
function skin:PaintNumSlider(panel, w, h) PaintSliderTrack(panel, w, h) end

function skin:PaintSliderKnob(panel, w, h)
    local s = math.min(w, h)
    local hover = panel:IsHovered() or panel.Depressed
    local x, y, r = (w - s) / 2, (h - s) / 2, math.floor(s / 2)
    -- contorno escuro para a bolinha não sumir em cima do trecho dourado
    draw.RoundedBox(r, x, y, s, s, C.background)
    draw.RoundedBox(math.max(0, r - 2), x + 2, y + 2, s - 4, s - 4, hover and C.accentHi or C.text)
end

function skin:PaintTooltip(panel, w, h)
    UI.DrawBox(0, 0, w, h, C.header, C.border, UI.R('sm'))
end

function skin:PaintCollapsibleCategory(panel, w, h)
    UI.DrawBox(0, 0, w, h, C.surface, C.border, UI.R('sm'))
    surface.SetDrawColor(C.accent); surface.DrawRect(0, 0, 3, panel:GetHeaderHeight())
end

function skin:PaintCategoryList(panel, w, h) draw.RoundedBox(UI.R('md'), 0, 0, w, h, C.background) end

function skin:PaintCategoryButton(panel, w, h)
    if panel:IsHovered() or panel:GetToggle() then
        surface.SetDrawColor(panel:GetToggle() and C.accentSoft or C.raised); surface.DrawRect(0, 0, w, h)
    end
end

function skin:PaintTree(panel, w, h) UI.DrawBox(0, 0, w, h, C.surface, C.border, UI.R('sm')) end

function skin:PaintTreeNodeButton(panel, w, h)
    if not panel.m_bSelected and not panel:IsHovered() then return end
    local tw = panel:GetTextSize() + 32
    draw.RoundedBox(UI.R('sm'), 38, 0, math.min(w - 38, tw), h, panel.m_bSelected and C.accentSoft or C.raised)
end

function skin:PaintSelection(panel, w, h)
    surface.SetDrawColor(C.accentSoft); surface.DrawRect(0, 0, w, h)
    surface.SetDrawColor(C.accent); surface.DrawOutlinedRect(0, 0, w, h)
end

function skin:PaintPanel(panel, w, h)
    if not panel.m_bBackground then return end
    draw.RoundedBox(UI.R('sm'), 0, 0, w, h, panel.m_bgColor or C.surface)
end

function skin:PaintWindowCloseButton(panel, w, h)
    if not panel.m_bBackground then return end
    local hover = panel:IsHovered()
    if hover or panel:IsDown() then draw.RoundedBox(UI.R('sm'), 0, 0, w, h, C.danger) end
    local s, cx, cy = math.floor(math.min(w, h) * 0.18), w / 2, h / 2
    surface.SetDrawColor(hover and color_white or C.muted)
    for i = -1, 1 do
        surface.DrawLine(cx - s + i, cy - s, cx + s + i, cy + s)
        surface.DrawLine(cx + s + i, cy - s, cx - s + i, cy + s)
    end
end
function skin:PaintWindowMinimizeButton() end
function skin:PaintWindowMaximizeButton() end

derma.DefineSkin('SherlockHNS', 'Shared gamemode theme', skin, 'Default')

-- Cabeçalho padrão de DFrame: título em fonte de títulos, fechar em quadrado,
-- sem minimizar/maximizar. Aplicado a todo DFrame criado por UI.Create.
function UI.StyleFrame(frame)
    local hh = HeaderHeight()
    if IsValid(frame.btnMaxim) then frame.btnMaxim:SetVisible(false) end
    if IsValid(frame.btnMinim) then frame.btnMinim:SetVisible(false) end
    if IsValid(frame.lblTitle) then
        frame.lblTitle:SetFont(UI.Display(UI.Type.title))
        frame.lblTitle:SetTextColor(C.text)
    end
    local pad = UI.S('lg')
    frame:DockPadding(pad, hh + pad, pad, pad)
    local previous = frame.PerformLayout
    frame.PerformLayout = function(self, w, h)
        if previous then previous(self, w, h) end
        local size = hh - UI.S('sm') * 2
        if IsValid(self.btnClose) then
            self.btnClose:SetPos(w - size - UI.S('sm'), UI.S('sm'))
            self.btnClose:SetSize(size, size)
        end
        if IsValid(self.lblTitle) then
            self.lblTitle:SetPos(pad, 0)
            self.lblTitle:SetSize(w - pad * 2 - size, hh)
        end
    end
    frame:InvalidateLayout()
end

function UI.Create(class, parent, name)
    local panel = vgui.Create(class, parent, name)
    panel:SetSkin('SherlockHNS')
    if class == 'DButton' or class == 'DLabel' or class == 'DTextEntry' then panel:SetFont(UI.Font(16)) end
    if class == 'DLabel' then panel:SetTextColor(C.text) end
    if class == 'DComboBox' then
        panel:SetFont(UI.Font(16))
        panel:SetTextColor(C.text)
        panel:SetContentAlignment(4)
        panel:SetTextInset(UI.S('sm'), 0)
    end
    if class == 'DCheckBoxLabel' then
        panel.Label:SetFont(UI.Font(16))
        panel.Label:SetTextColor(C.text)
        panel.Label:SetWrap(true); panel.Label:SetAutoStretchVertical(true)
        panel.PerformLayout = function(self, w)
            local box = math.max(16, UI.Unit(18))
            self.Label:SetPos(box + UI.S('sm'), 2); self.Label:SetWide(math.max(1, w - box - UI.S('sm')))
            self.Button:SetPos(0, 3); self.Button:SetSize(box, box)
            local height = math.max(box + 6, self.Label:GetTall() + 4)
            if self:GetTall() ~= height then self:SetTall(height) end
        end
    end
    if class == 'DNumSlider' then
        panel.Label:SetFont(UI.Font(16)); panel.Label:SetWrap(true)
        panel.Label:SetTextColor(C.text)
        if IsValid(panel.TextArea) then
            panel.TextArea:SetFont(UI.Font(UI.Type.small, 700))
            panel.TextArea:SetTextColor(C.accent)
            panel.TextArea:SetPaintBackground(false)
        end
        panel:SetTall(40)
    end
    if class == 'DScrollPanel' then panel:GetVBar():SetHideButtons(true) end
    if class == 'DListView' then
        panel:SetDataHeight(math.max(20, UI.Unit(26)))
        panel:SetHeaderHeight(math.max(22, UI.Unit(28)))
    end
    if class == 'DTextEntry' then
        panel:SetTextColor(C.text); panel:SetHighlightColor(C.accent); panel:SetCursorColor(C.text)
        panel.Paint = function(self, w, h)
            UI.DrawBox(0, 0, w, h, C.surface, self:HasFocus() and C.accent or C.border, UI.R('sm'))
            if self:GetText() == '' and not self:HasFocus() and self.GetPlaceholderText then
                draw.SimpleText(UI.Fit(self:GetPlaceholderText() or '', self:GetFont(), w - 10), self:GetFont(), 5, h / 2,
                    C.subtle, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            self:DrawTextEntryText(C.text, C.accent, C.text)
        end
    end
    if class == 'DFrame' then
        UI.StyleFrame(panel)
        timer.Simple(0, function()
            if IsValid(panel) and not windows[panel] then UI.Window(panel, panel:GetWide(), panel:GetTall(), 80) end
        end)
    end
    return panel
end

-- Aplica o tema a uma árvore de painéis criada por vgui.Create (por exemplo,
-- addons de terceiros dentro das nossas janelas).
function UI.Adopt(panel)
    if not IsValid(panel) then return end
    panel:SetSkin('SherlockHNS')
    for _, child in ipairs(panel:GetChildren()) do UI.Adopt(child) end
end

-- Botão com variante ('primary' | 'danger' | 'ghost').
function UI.SetVariant(button, variant)
    button.hnsVariant = variant
    if variant == 'primary' then button:SetTextColor(C.onAccent)
    elseif variant == 'danger' then button:SetTextColor(color_white) end
    return button
end

-- ===== Componentes do painel admin e do menu =====

-- Largura padrão: compacta ou normal, crescendo em passos de 10 se o texto não couber
function UI.ButtonWidth(text, font, minimum)
    surface.SetFont(font)
    return math.max(minimum or M.wide, math.ceil((surface.GetTextSize(text) + M.pad * 2) / 10) * 10)
end

-- Botão de uma linha de ações (UI.Row). width = largura mínima (padrão: M.wide)
function UI.Button(parent, text, onClick, width)
    local b = UI.Create('DButton', parent)
    b:Dock(LEFT)
    b:DockMargin(0, 0, M.gap, 0)
    b:SetSize(UI.ButtonWidth(text, UI.Font(16), width), M.button)
    b:SetText(text)
    if onClick then b.DoClick = onClick end
    return b
end

-- Botão que ocupa a largura toda (dock TOP por padrão)
function UI.BlockButton(parent, text, onClick, dock)
    local b = UI.Create('DButton', parent)
    dock = dock or TOP
    b:Dock(dock)
    b:DockMargin(0, dock == BOTTOM and M.gap or 0, 0, dock == TOP and M.gap or 0)
    b:SetTall(M.button)
    b:SetText(text)
    if onClick then b.DoClick = onClick end
    return b
end

-- Linha de ações com quebra automática
function UI.Row(parent, dock)
    local r = UI.Create('DPanel', parent)
    UI.Flow(r)
    dock = dock or BOTTOM
    r:Dock(dock)
    r:DockMargin(0, dock == BOTTOM and M.gap or 0, 0, dock == TOP and M.gap or 0)
    r:SetTall(M.button)
    r:SetPaintBackground(false)
    return r
end

-- Título fixo (não recolhível)
function UI.Heading(parent, text)
    local l = UI.Create('DLabel', parent)
    l:Dock(TOP)
    l:DockMargin(0, M.gap, 0, M.gap)
    l:SetTall(20)
    l:SetFont(UI.Font(16, 700))
    l:SetTextColor(C.accent)
    l:SetText(text)
    return l
end

-- Altura ocupada pelos filhos visíveis de um painel
function UI.ContentHeight(panel)
    local height = 0
    for _, child in ipairs(panel:GetChildren()) do
        if child:IsVisible() then
            local _, y = child:GetPos()
            local _, _, _, bottom = child:GetDockMargin()
            height = math.max(height, y + child:GetTall() + bottom)
        end
    end
    return height
end

-- Seção recolhível; o estado aberto/fechado fica salvo em cookie.
-- ui = nil no painel admin; no menu do jogador, a tabela { U, F, accent, dim }.
-- Retorna o corpo (crie os controles dentro dele) e o painel da seção.
function UI.Section(parent, key, title, defaultOpen, ui)
    local headerHeight = ui and ui.U(MM.header) or M.header
    local gap = ui and ui.U(MM.gap) or M.gap
    local pad = ui and ui.U(MM.pad) or M.pad
    local cookieName = 'hns_ui_section_' .. key
    local open = cookie.GetNumber(cookieName, defaultOpen == false and 0 or 1) == 1

    local box = UI.Create('DPanel', parent)
    box:Dock(TOP)
    box:DockMargin(0, 0, 0, gap)
    box:SetTall(headerHeight)
    box:SetPaintBackground(false)

    local head = UI.Create('DButton', box)
    head:Dock(TOP)
    head:DockMargin(0, 0, ui and ui.U(MM.scrollbar) or 0, 0)
    head:SetTall(headerHeight)
    head:SetText('')
    head.Paint = function(self, w, h)
        UI.DrawBox(0, 0, w, h, self:IsHovered() and C.raised or C.surface, C.border, UI.R('sm'))
        surface.SetDrawColor(C.accent); surface.DrawRect(0, UI.Unit(6), 3, h - UI.Unit(12))
        local font = UI.Font(ui and 17 or 16, 700)
        draw.SimpleText(UI.Fit(title, font, w - pad * 2 - 24), font, pad + 3, h / 2, open and C.text or C.muted,
            TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        -- chevron: aponta para baixo aberto, para a direita fechado
        local cx, cy, s = w - pad - UI.Unit(4), h / 2, math.max(3, UI.Unit(5))
        draw.NoTexture()
        surface.SetDrawColor(C.accent)
        if open then
            surface.DrawPoly({ { x = cx - s, y = cy - s / 2 }, { x = cx + s, y = cy - s / 2 }, { x = cx, y = cy + s / 2 } })
        else
            surface.DrawPoly({ { x = cx - s / 2, y = cy - s }, { x = cx + s / 2, y = cy }, { x = cx - s / 2, y = cy + s } })
        end
        return true
    end

    local body = UI.Create('DPanel', box)
    body:Dock(TOP)
    body:DockPadding(pad, gap, ui and 0 or pad, 0)
    body:SetPaintBackground(false)
    body:SetTall(0)
    body:SetVisible(open)

    -- usado pela busca do painel admin para achar e abrir a seção
    box.hnsSection = { title = title, head = head, body = body, box = box }

    head.DoClick = function()
        open = not open
        cookie.Set(cookieName, open and '1' or '0')
        body:SetVisible(open)
        box:InvalidateLayout()
    end

    -- a altura acompanha o conteúdo (textos com quebra, listas, linhas de botões)
    function box:Think()
        local wanted = headerHeight
        if open then
            local bodyHeight = UI.ContentHeight(body) + gap
            if body:GetTall() ~= bodyHeight then body:SetTall(bodyHeight) end
            wanted = wanted + bodyHeight
        end
        if self:GetTall() == wanted then return end
        self:SetTall(wanted)
        local canvas = self:GetParent()
        if IsValid(canvas) then
            canvas:InvalidateLayout()
            if IsValid(canvas:GetParent()) then canvas:GetParent():InvalidateLayout() end
        end
    end

    return body, box
end

-- Sub-abas lembradas entre aberturas do painel e reinícios do jogo.
-- Chame depois de todos os AddSheet.
function UI.RememberSheet(sheet, key)
    local cookieName = 'hns_ui_tab_' .. key
    local saved = cookie.GetString(cookieName, '')
    for _, item in ipairs(sheet:GetItems()) do
        if item.Name == saved then sheet:SetActiveTab(item.Tab); break end
    end

    local previous = sheet.OnActiveTabChanged
    sheet.OnActiveTabChanged = function(self, old, new)
        if previous then previous(self, old, new) end
        for _, item in ipairs(self:GetItems()) do
            if item.Tab == new then cookie.Set(cookieName, item.Name) end
        end
    end
end

-- Botão de largura total do menu do jogador
function UI.MenuButton(parent, ui, text, onClick)
    local b = UI.Create('DButton', parent)
    b:Dock(TOP)
    b:DockMargin(0, 0, ui.U(MM.scrollbar), ui.U(MM.gap))
    b:SetTall(ui.U(MM.button))
    b:SetFont(UI.Font(17, 600))
    b:SetText(text)
    if onClick then b.DoClick = onClick end
    return b
end

-- HUD lanes: round 0-100; announcements 110-180; poll 190-230;
-- mutation banners 250+, abilities bottom centre, party left, music bottom left.
function UI.HUDY(lane)
    local position = { round = 20, announce = 192, poll = 277, mutation = 342, status = 132 }
    local minimum = { round = 8, announce = 141, poll = 221, mutation = 271, status = 76 }
    return math.max(minimum[lane] or 8, UI.Unit(position[lane] or 20))
end
