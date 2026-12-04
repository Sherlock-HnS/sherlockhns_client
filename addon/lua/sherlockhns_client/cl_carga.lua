-- Diagnóstico temporário da tela preta na entrada.
-- Só roda em quem criou o arquivo garrysmod/data/sherlockhns_diag.txt;
-- para os outros jogadores não faz nada.
-- Resultado: garrysmod/data/sherlockhns_carga.txt

if not file.Exists("sherlockhns_diag.txt", "DATA") then return end

local OUT      = "sherlockhns_carga.txt"
local DURATION = 45   -- segundos medidos depois do primeiro frame
local GAP      = 0.25 -- intervalo entre frames considerado parada

local SysTime, getinfo = SysTime, debug.getinfo
local start = SysTime()
local lines = {}
local cost = {} -- [arquivo] = segundos de Lua desde o último frame
local lastSample, lastSrc = start, nil
local lastFrame, stopAt, nextStatus = start, nil, 0
local frames, scenes, huds = 0, 0, 0

local function Log(text, ...)
    lines[#lines + 1] = string.format("%7.2f  " .. text, SysTime() - start, ...)
end

local function Save()
    file.Write(OUT, table.concat(lines, "\n") .. "\n")
end

-- Amostragem: a cada 500 instruções vê qual arquivo está rodando. Só conta o
-- tempo entre duas amostras seguidas do mesmo arquivo, para o tempo gasto pelo
-- motor fora do Lua não cair na conta de um addon.
local function Sample()
    local now = SysTime()
    local info = getinfo(2, "S")
    local src = info and info.short_src
    if src and src == lastSrc then
        cost[src] = (cost[src] or 0) + (now - lastSample)
    end
    lastSample, lastSrc = now, src
end

local function ReportGap(gap)
    local top, lua = {}, 0
    for src, secs in pairs(cost) do
        top[#top + 1] = { src = src, secs = secs }
        lua = lua + secs
    end
    table.sort(top, function(a, b) return a.secs > b.secs end)

    Log("PARADA de %.2f s (Lua medido: %.2f s)", gap, lua)
    for i = 1, math.min(#top, 8) do
        if top[i].secs >= 0.01 then Log("    %.2f s  %s", top[i].secs, top[i].src) end
    end
end

local function Status()
    local lp = LocalPlayer()
    local SH = SherlockHNS
    Log("frames=%d mundo=%d hud=%d menu=%s obs=%s pos=%s",
        frames, scenes, huds,
        tostring(SH and SH.IsMenuOpen and SH.IsMenuOpen() or false),
        IsValid(lp) and tostring(lp:GetObserverMode()) or "-",
        IsValid(lp) and tostring(lp:GetPos()) or "-")
    frames, scenes, huds = 0, 0, 0
end

local function Stop()
    if debug.sethook then debug.sethook() end
    hook.Remove("Think", "SherlockHNS_Carga")
    hook.Remove("RenderScene", "SherlockHNS_Carga")
    hook.Remove("HUDPaint", "SherlockHNS_Carga")
    hook.Remove("InitPostEntity", "SherlockHNS_Carga")
    Log("fim")
    Save()
    print("[HnS] diagnóstico salvo em garrysmod/data/" .. OUT)
end

hook.Add("InitPostEntity", "SherlockHNS_Carga", function()
    Log("InitPostEntity")
    Save()
end)

-- nenhum destes hooks pode retornar valor
hook.Add("RenderScene", "SherlockHNS_Carga", function() scenes = scenes + 1 end)
hook.Add("HUDPaint", "SherlockHNS_Carga", function() huds = huds + 1 end)

hook.Add("Think", "SherlockHNS_Carga", function()
    local now = SysTime()
    local gap = now - lastFrame
    if not stopAt then
        stopAt = now + DURATION
        Log("primeiro frame")
    end
    frames = frames + 1

    if gap > GAP then ReportGap(gap) end
    cost, lastSrc, lastFrame = {}, nil, now

    if now >= nextStatus or gap > GAP then
        nextStatus = now + 0.5
        Status()
        Save()
    end
    if now >= stopAt then Stop() end
end)

Log("início (gamemode carregando); amostragem %s", debug.sethook and "ligada" or "indisponível")
Save()
if debug.sethook then debug.sethook(Sample, "", 500) end
