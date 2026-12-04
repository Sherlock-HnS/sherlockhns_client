-- Terceira pessoa sem "raio-X".
--
-- As pills desenham a câmera pelo hook CalcView "momo_calcview", que vários
-- addons substituem. As versões usam uma folga de 5 unidades, menor que o plano
-- de corte da câmera: encostado na parede dava para ver o outro lado. Aqui não
-- trocamos a câmera de ninguém; só conferimos a posição que ela devolveu.

local MINS, MAXS = Vector(-10, -10, -10), Vector(10, 10, 10)
local ZNEAR      = 4
local PULLBACK   = 8

-- anchor: ponto que com certeza está do lado de cá da parede (olho ou corpo)
local function Fix(view, ply, eye)
    local ent = pk_pills and pk_pills.getMappedEnt and pk_pills.getMappedEnt(ply)
    if not IsValid(ent) then return view end

    local ft = ent.formTable
    if not ft or ft.noclip then return view end

    local anchor = ft.type == "phys" and ent:WorldSpaceCenter() or eye
    local puppet = ent.GetPuppet and ent:GetPuppet() or nil

    local trace = {
        start  = anchor,
        endpos = view.origin,
        mins   = MINS,
        maxs   = MAXS,
        mask   = MASK_VISIBLE,
        filter = function(hit)
            return hit ~= ply and hit ~= ent and hit ~= puppet and not hit:IsPlayer()
                and hit:GetParent() ~= ent
        end,
    }

    local tr = util.TraceHull(trace)

    if tr.StartSolid then
        -- corpo encostado em parede ou teto: linha fina e recua um pouco
        tr = util.TraceLine(trace)
        if tr.Hit then
            local back = anchor - tr.HitPos
            local len = back:Length()
            view.origin = len > PULLBACK and tr.HitPos + back * (PULLBACK / len) or anchor
        end
    else
        view.origin = tr.HitPos
    end

    view.znear = ZNEAR
    return view
end

local wrappers = setmetatable({}, { __mode = "k" })

-- Alguns addons recolocam o hook depois de um jumpscare; por isso é reconferido.
local function Wrap()
    local hooks = hook.GetTable().CalcView
    local original = hooks and hooks.momo_calcview
    if not original or wrappers[original] then return end

    local function wrapper(ply, pos, ang, fov, znear, zfar)
        local view = original(ply, pos, ang, fov, znear, zfar)
        if not view or not view.drawviewer or not view.origin then return view end
        return Fix(view, ply, pos)
    end

    wrappers[wrapper] = true
    hook.Add("CalcView", "momo_calcview", wrapper)
end

hook.Add("InitPostEntity", "SherlockHNS_CameraWrap", Wrap)
timer.Create("SherlockHNS_CameraWrap", 1, 0, Wrap)
