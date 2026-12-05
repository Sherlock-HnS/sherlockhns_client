-- Aba "Slide" do painel admin (cliente): Pills > Velocidade e movimento > Slide.
-- Usada por cl_admin.lua (Pills › Velocidade e movimento): inner:AddSheet("Slide", SherlockHNS.BuildSlideTab(inner), ...)
-- Shared: gamemode/sh_slide.lua | Servidor: gamemode/sv_slide.lua

local SL = SherlockHNS.Slide
if not SL then return end -- gamemode antigo: a aba não aparece

local function SendConfig(key, value)
    net.Start("sherlockhns_admin_config")
    net.WriteString(key)
    net.WriteFloat(value)
    net.SendToServer()
end

function SherlockHNS.BuildSlideTab(parent)
    local UI  = SherlockHNS.UI
    local pnl = UI.Form(parent)
    pnl.Paint = nil
    pnl:DockPadding(10, 10, 10, 10)

    local SECTIONS = {
        { "Slide",                          { "SlOn", "SlPills" }, {} },
        { "Velocidades (% do sprint atual)", nil,                  { "SlMinSpeed", "SlBoost", "SlMax", "SlEnd" } },
        { "Tempo e controle",               nil,                   { "SlDuration", "SlCooldown", "SlSteer" } },
    }

    for index, sec in ipairs(SECTIONS) do
        local body = UI.Section(pnl, "admin/slide/" .. index, sec[1], true)

        for _, key in ipairs(sec[2] or {}) do
            local t = SL.ToggleByKey[key]
            local c = UI.Create("DCheckBoxLabel", body)
            c:Dock(TOP); c:DockMargin(0, 0, 0, 6)
            c:SetText(t.label); c:SetDark(true); c:SetValue(SL.Toggle(key))
            function c:OnChange(val) SendConfig(key, val and 1 or 0) end
        end

        for _, key in ipairs(sec[3]) do
            local s = SL.SettingByKey[key]
            local sl = UI.Create("DNumSlider", body)
            sl:Dock(TOP); sl:DockMargin(0, 0, 0, 6)
            sl:SetText(s.label); sl:SetDark(true)
            sl:SetMin(s.min); sl:SetMax(s.max); sl:SetDecimals(0); sl:SetValue(SL.Num(key))
            sl.OnValueChanged = function(_, v)
                timer.Create("sherlockhns_slider_" .. key, 0.4, 1, function() SendConfig(key, v) end)
            end
        end
    end

    local note = UI.Create("DLabel", pnl)
    note:Dock(TOP)
    note:DockMargin(0, 6, 0, 0)
    note:SetWrap(true)
    note:SetAutoStretchVertical(true)
    note:SetDark(true)
    note:SetText("Correndo (SHIFT), aperte agachar (CTRL) no chão, ou segure a tecla de slide " ..
        "(Configurações > Teclas > Movimento). As porcentagens usam o sprint atual de cada " ..
        "jogador, então seguem a Compatibilização, os overrides de velocidade, o cooldown do killer e o 2x Speed. " ..
        "Pular ou soltar o agachar encerra o slide. Para tirar uma pill, defina hnsSlide = false na formTable.")

    -- resumo com a velocidade base de um runner sem pill (Compatibilização)
    local sum = UI.Create("DLabel", pnl)
    sum:Dock(TOP); sum:DockMargin(0, 8, 0, 0); sum:SetTall(20); sum:SetDark(true)
    function sum:Think()
        if not SL.Toggle("SlOn") then
            self:SetText("Slide desligado")
            return
        end
        local run = GetGlobalInt("sherlockhns_cfg_SnBaseRun", 400)
        local v0, v1 = SL.StartSpeeds(run, run)
        self:SetText(("Runner sem pill (sprint %d): começa a %d u/s, termina a %d u/s em %.1f s; mínimo %d u/s")
            :format(run, math.Round(v0), math.Round(v1), SL.Num("SlDuration") / 1000,
                math.Round(run * SL.Num("SlMinSpeed") / 100)))
    end

    return pnl
end
