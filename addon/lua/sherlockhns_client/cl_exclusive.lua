-- Exclusivos de partner (cliente): lista usada por "Meu Personagem" e a página do admin.
-- Servidor (quem garante a regra): gamemode/sv_exclusive.lua

local SH = SherlockHNS
local UI = SH.UI

SH.Exclusive = SH.Exclusive or {}
local E = SH.Exclusive

local NET = "sherlockhns_exclusive"
local REQUEST, PILL, TRACK = 0, 1, 2

E.Pills  = E.Pills or {}  -- [nome da pill] = true
E.Tracks = E.Tracks or {} -- [id da música] = true
E.Pool   = E.Pool or {}   -- pills da whitelist

-- servidor antigo (sem o recurso): nada muda
function E.Available() return util.NetworkStringToID(NET) ~= 0 end

function E.Request()
    if not E.Available() then return end
    net.Start(NET)
    net.WriteUInt(REQUEST, 2)
    net.SendToServer()
end

local function Set(act, id, state)
    net.Start(NET)
    net.WriteUInt(act, 2)
    net.WriteString(id)
    net.WriteBool(state)
    net.SendToServer()
end

local function IsPartner() return SH.Partner.IsPartner(LocalPlayer()) end

function E.PillLocked(name) return E.Pills[name] == true and not IsPartner() end

function E.TrackLocked(id) return E.Tracks[id] == true and not IsPartner() end

net.Receive(NET, function()
    local function List()
        local out = {}
        for i = 1, net.ReadUInt(16) do out[i] = net.ReadString() end
        return out
    end
    local pills, tracks, pool = List(), List(), List()

    E.Pills, E.Tracks, E.Pool = {}, {}, pool
    for _, v in ipairs(pills) do E.Pills[v] = true end
    for _, v in ipairs(tracks) do E.Tracks[v] = true end

    hook.Run("SherlockHNS_ExclusiveUpdated")
end)

-- ===== Página do painel de administração =====
local function PillLabel(name)
    local t = pk_pills and pk_pills.getPillTable and pk_pills.getPillTable(name)
    return t and tostring(t.printName or name) or name
end

local function PillRows()
    local rows, seen = {}, {}
    local function Add(name)
        if seen[name] then return end
        seen[name] = true
        rows[#rows + 1] = { id = name, label = PillLabel(name) }
    end
    for _, name in ipairs(E.Pool) do Add(name) end
    -- exclusiva que saiu da whitelist continua visível para poder desmarcar
    for name in pairs(E.Pills) do Add(name) end
    table.sort(rows, function(a, b) return a.label:lower() < b.label:lower() end)
    return rows
end

local function TrackRows()
    local rows = {}
    for _, t in ipairs(SH.LMS and SH.LMS.Playlist or {}) do
        if t.id then rows[#rows + 1] = { id = t.id, label = tostring(t.name or t.id) } end
    end
    table.sort(rows, function(a, b) return a.label:lower() < b.label:lower() end)
    return rows
end

local function List(sheet, title, icon, rowsFn, setFn, act)
    local page = UI.Create("DPanel", sheet)
    page.Paint = nil

    local list = UI.Create("DListView", page)
    list:Dock(FILL)
    list:SetMultiSelect(true)
    list:AddColumn("Nome")
    list:AddColumn("Quem pode usar"):SetFixedWidth(180)

    local function Fill()
        if not IsValid(list) then return end
        local keep = {}
        for _, line in ipairs(list:GetSelected()) do keep[line.id] = true end
        list:Clear()
        for _, row in ipairs(rowsFn()) do
            local line = list:AddLine(row.label, setFn()[row.id] and "Só partner" or "Todos")
            line.id = row.id
            if keep[row.id] then list:SelectItem(line) end
        end
    end

    local function Apply(state)
        for _, line in ipairs(list:GetSelected()) do
            if (setFn()[line.id] == true) ~= state then Set(act, line.id, state) end
        end
    end

    -- duplo clique alterna a linha
    list.DoDoubleClick = function(_, _, line) Set(act, line.id, setFn()[line.id] ~= true) end

    local row = UI.Row(page, BOTTOM)
    UI.Button(row, "Só partner", function() Apply(true) end, 160)
    UI.Button(row, "Liberar para todos", function() Apply(false) end, 190)

    hook.Add("SherlockHNS_ExclusiveUpdated", list, Fill)
    Fill()

    sheet:AddSheet(title, page, icon)
end

function SH.BuildExclusiveTab(parent)
    local root = UI.Create("DPanel", parent)
    root.Paint = nil

    local help = UI.Create("DLabel", root)
    help:Dock(TOP)
    help:DockMargin(4, 0, 4, 6)
    help:SetWrap(true)
    help:SetAutoStretchVertical(true)
    help:SetText(E.Available() and
        "Selecione (Ctrl para várias) e marque como \"Só partner\", ou dê duplo clique para alternar. " ..
        "Quem não é partner não escolhe nem é sorteado com elas. Se todas forem exclusivas, " ..
        "o sorteio volta a usar todas para ninguém ficar sem pill ou música."
        or "Este recurso ainda não está instalado no gamemode do servidor.")

    local sheet = UI.Create("DPropertySheet", root)
    sheet:Dock(FILL)
    List(sheet, "Pills", "icon16/pill.png", PillRows, function() return E.Pills end, PILL)
    List(sheet, "Músicas LMS", "icon16/music.png", TrackRows, function() return E.Tracks end, TRACK)
    UI.RememberSheet(sheet, "exclusive")

    -- atualiza enquanto a página está aberta (whitelist e outros admins)
    local nextRefresh = 0
    function root:Think()
        if RealTime() < nextRefresh then return end
        nextRefresh = RealTime() + 5
        E.Request()
    end

    return root
end
