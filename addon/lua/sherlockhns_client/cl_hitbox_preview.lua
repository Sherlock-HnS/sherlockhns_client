-- Prévia 3D da hitbox em relação ao modelo da pill (aba Pills > Hitbox do painel admin).
--   azul    = caixa nativa (hull da pill / do player)
--   laranja = caixa efetiva com o ajuste atual (sliders, ainda não aplicado)
-- A conta de caixa (Box) espelha SherlockHNS.Hitbox.Compute do gamemode (sv_hitbox.lua).
-- Uso: local pv = SherlockHNS.HitboxPreview.Create(parent); pv.GetTarget / pv.GetSpec.

local S  = SherlockHNS
local UI = S.UI

local P = {}
S.HitboxPreview = P

P.MIN_W, P.MIN_H, P.MAX = 24, 24, 1024
P.RUNNER = "@runner"

local COL_NATIVE = Color(80, 200, 255)
local COL_BOX    = Color(255, 160, 40)

local function Num(v, default)
    v = tonumber(v)
    if v == nil then return default end
    return v
end

local function Vec3(v)
    if type(v) ~= "table" and type(v) ~= "userdata" then return nil end
    local x, y, z = v.x or v[1], v.y or v[2], v.z or v[3]
    return { x = Num(x, 0), y = Num(y, 0), z = Num(z, 0) }
end

local function Clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- Caixa nativa: { x0, y0, z0, x1, y1, z1 } (pés em z = 0). Mesma conta do pill_ent_costume.
function P.NativeBox(ft, duck)
    local hull = ft and ft.hull and Vec3(ft.hull) or { x = 32, y = 32, z = 72 }
    local duckBy = ft and (ft.duckBy or (ft.hull and 0 or 36)) or 36
    local hx, hy = hull.x / 2, hull.y / 2
    return { -hx, -hy, 0, hx, hy, duck and (hull.z - duckBy) or hull.z }
end

-- Caixa efetiva para uma spec (tabela simples). nil = sem caixa (desligada ou pill física sem caixa explícita).
function P.Box(ft, spec, duck)
    if spec == nil or spec == false or type(spec) ~= "table" or spec.disabled then return nil end
    if ft and ft.type == "phys" and not (spec.mins and spec.maxs) then return nil end

    local sub = duck and type(spec.duck) == "table" and spec.duck or nil
    local explicit = sub and sub.mins and sub.maxs and sub or (spec.mins and spec.maxs and spec) or nil

    local b
    if explicit then
        local mn, mx = Vec3(explicit.mins), Vec3(explicit.maxs)
        b = { mn.x, mn.y, mn.z, mx.x, mx.y, mx.z }
    else
        b = P.NativeBox(ft, duck)
    end

    local m = spec
    if sub then
        m = {}
        for _, k in ipairs({ "scale", "scaleXY", "scaleZ", "pad", "offset" }) do
            if sub[k] ~= nil then m[k] = sub[k] else m[k] = spec[k] end
        end
    end

    local sxy = Num(m.scaleXY, Num(m.scale, 1))
    local sz  = Num(m.scaleZ, Num(m.scale, 1))
    local pad = Clamp(Num(m.pad, 0), -64, 512)
    sxy, sz = Clamp(sxy, 0.1, 20), Clamp(sz, 0.1, 20)

    local cx, cy = (b[1] + b[4]) / 2, (b[2] + b[5]) / 2
    local hw, hd = (b[4] - b[1]) / 2 * sxy + pad, (b[5] - b[2]) / 2 * sxy + pad
    local z0, z1 = b[3], b[6]

    local out = { cx - hw, cy - hd, z0 - pad, cx + hw, cy + hd, z0 + (z1 - z0) * sz + pad }

    local off = m.offset and Vec3(m.offset)
    if off then
        out[1], out[4] = out[1] + off.x, out[4] + off.x
        out[2], out[5] = out[2] + off.y, out[5] + off.y
        out[3], out[6] = out[3] + off.z, out[6] + off.z
    end

    for i = 1, 2 do
        if out[i + 3] - out[i] < P.MIN_W then
            local c = (out[i] + out[i + 3]) / 2
            out[i], out[i + 3] = c - P.MIN_W / 2, c + P.MIN_W / 2
        end
    end
    if out[6] - out[3] < P.MIN_H then out[6] = out[3] + P.MIN_H end

    for i = 1, 3 do
        out[i] = math.max(out[i], -P.MAX)
        out[i + 3] = math.min(out[i + 3], P.MAX)
    end
    return out
end

function P.Size(b)
    return math.max(b[4] - b[1], b[5] - b[2]), b[6] - b[3]
end

-- Modelo da pill (string); nil se não houver um válido.
function P.ModelOf(name)
    if name == P.RUNNER then
        local lp = LocalPlayer()
        local m = IsValid(lp) and lp:GetModel() or nil
        return (m and m ~= "") and m or "models/player/kleiner.mdl"
    end

    local ft = pk_pills and pk_pills.getPillTable and pk_pills.getPillTable(name)
    local m = ft and ft.model
    if istable(m) then
        for _, v in pairs(m) do
            if isstring(v) then m = v break end
        end
    end
    if isstring(m) and m ~= "" then return m end
end

local function V(x, y, z) return Vector(x, y, z) end

function P.Create(parent)
    local pnl = UI.Create("DModelPanel", parent)
    -- DModelPanel só cria a entidade em SetModel e só chama LayoutEntity com ela válida:
    -- sem um modelo inicial o painel nunca desenhava nada.
    pnl:SetModel("models/error.mdl")
    pnl:SetFOV(38)
    pnl:SetAmbientLight(Color(90, 90, 100))
    pnl.yaw, pnl.pitch = 35, 12
    pnl.GetTarget = function() return nil end -- () -> nome da pill ou "@runner"
    pnl.GetSpec   = function() return nil end -- () -> spec (tabela simples) atual do editor

    local shownName, shownModel

    function pnl:Refresh()
        local name = self.GetTarget()
        if name == shownName and self.Entity then return end
        shownName = name

        local mdl = name and P.ModelOf(name)
        self.noModel = mdl == nil
        if mdl ~= shownModel then
            self:SetModel(mdl or "models/error.mdl")
            shownModel = mdl
        end

        local ent = self.Entity
        if IsValid(ent) then
            local ft = name and name ~= P.RUNNER and pk_pills and pk_pills.getPillTable and pk_pills.getPillTable(name)
            ent:SetModelScale(ft and tonumber(ft.modelScale) or 1, 0)
            local seq = ent:LookupSequence("idle_all_01")
            if not seq or seq < 0 then seq = ent:LookupSequence("idle") end
            if seq and seq >= 0 then ent:ResetSequence(seq) end
        end
    end

    -- Caixas atuais: nativa e efetiva.
    function pnl:Boxes()
        local name = self.GetTarget()
        local ft = name and name ~= P.RUNNER and pk_pills and pk_pills.getPillTable and pk_pills.getPillTable(name) or nil
        local native = P.NativeBox(ft, false)
        if ft and ft.type == "phys" then native = nil end
        return native, P.Box(ft, self.GetSpec(), false)
    end

    function pnl:Think()
        self:Refresh()
    end

    function pnl:LayoutEntity(ent)
        self:Refresh()
        if not IsValid(ent) then return end
        ent:SetAngles(angle_zero)
        ent:FrameAdvance(RealFrameTime())

        -- Enquadra pelas caixas (o que importa aqui); o modelo entra limitado a 1x o tamanho delas,
        -- porque o bounds de alguns modelos é enorme e deixava tudo minúsculo.
        local native, box = self:Boxes()
        local lo, hi
        local function Grow(b)
            if not b then return end
            if not lo then
                lo, hi = V(b[1], b[2], b[3]), V(b[4], b[5], b[6])
                return
            end
            lo = V(math.min(lo.x, b[1]), math.min(lo.y, b[2]), math.min(lo.z, b[3]))
            hi = V(math.max(hi.x, b[4]), math.max(hi.y, b[5]), math.max(hi.z, b[6]))
        end
        Grow(native)
        Grow(box)
        if not self.noModel then
            local mn, mx = ent:GetModelBounds()
            local sc = ent:GetModelScale() or 1
            mn, mx = mn * sc, mx * sc
            if lo then
                local size = hi - lo
                mn = V(math.max(mn.x, lo.x - size.x), math.max(mn.y, lo.y - size.y), math.max(mn.z, lo.z - size.z))
                mx = V(math.min(mx.x, hi.x + size.x), math.min(mx.y, hi.y + size.y), math.min(mx.z, hi.z + size.z))
            end
            Grow({ mn.x, mn.y, mn.z, mx.x, mx.y, mx.z })
        end
        if not lo then lo, hi = V(-16, -16, 0), V(16, 16, 72) end

        if self.dragging then
            local cx, cy = input.GetCursorPos()
            self.yaw = self.yaw - (cx - self.lastX) * 0.6
            self.pitch = Clamp(self.pitch + (cy - self.lastY) * 0.4, -30, 60)
            self.lastX, self.lastY = cx, cy
        end

        local center = (lo + hi) / 2
        local radius = math.max(hi:Distance(lo) / 2, 16)
        local w, h = math.max(self:GetWide(), 1), math.max(self:GetTall(), 1)
        local hfov = math.rad(self:GetFOV())
        local vfov = 2 * math.atan(math.tan(hfov / 2) * h / w) -- FOV do GMod é horizontal
        local dist = radius / math.sin(math.min(hfov, vfov) / 2) * 1.15
        local dir = Angle(self.pitch, self.yaw, 0):Forward()
        self:SetCamPos(center - dir * dist)
        self:SetLookAt(center)
    end

    -- Retornar false aqui faria o DModelPanel pular também o PostDrawModel (as caixas sumiriam):
    -- sem modelo, só deixa o modelo transparente.
    function pnl:PreDrawModel(ent)
        if self.noModel then render.SetBlend(0) end
        return true
    end

    function pnl:PostDrawModel(ent)
        render.SetBlend(1)
        local native, box = self:Boxes()
        local origin = ent:GetPos()
        render.SetColorMaterial()
        if native then
            render.DrawWireframeBox(origin, angle_zero, V(native[1], native[2], native[3]),
                V(native[4], native[5], native[6]), COL_NATIVE, false)
        end
        if box then
            render.DrawWireframeBox(origin, angle_zero, V(box[1], box[2], box[3]),
                V(box[4], box[5], box[6]), COL_BOX, false)
            render.DrawBox(origin, angle_zero, V(box[1], box[2], box[3]), V(box[4], box[5], box[6]),
                Color(COL_BOX.r, COL_BOX.g, COL_BOX.b, 28))
        end
    end

    function pnl:OnMousePressed(code)
        if code ~= MOUSE_LEFT then return end
        self.dragging = true
        self.lastX, self.lastY = input.GetCursorPos()
        self:MouseCapture(true)
    end

    function pnl:OnMouseReleased()
        self.dragging = false
        self:MouseCapture(false)
    end

    function pnl:Paint(w, h)
        draw.RoundedBox(6, 0, 0, w, h, Color(24, 24, 30))
        local base = vgui.GetControlTable("DModelPanel")
        if base and base.Paint then base.Paint(self, w, h) end
    end

    function pnl:PaintOver(w, h)
        local native, box = self:Boxes()
        local f = UI.Font(13, 600)
        local y = 6
        local function Line(col, text)
            draw.SimpleText(text, f, 8, y, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            y = y + UI.Unit(16)
        end

        if self.noModel then Line(UI.Colors.subtle, "Sem modelo para exibir (só as caixas).") end
        if native then
            local nw, nh = P.Size(native)
            Line(COL_NATIVE, ("Nativa: %g x %g"):format(math.Round(nw, 1), math.Round(nh, 1)))
        end
        if box then
            local bw, bh = P.Size(box)
            Line(COL_BOX, ("Com ajuste: %g x %g"):format(math.Round(bw, 1), math.Round(bh, 1)))
        else
            Line(UI.Colors.subtle, "Sem hitbox custom (só a colisão nativa).")
        end
        draw.SimpleText("Arraste para girar", f, w - 8, h - 6, UI.Colors.subtle, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
    end

    return pnl
end
