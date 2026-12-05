-- Terceira pessoa sem "raio-X".
--
-- As pills desenham a câmera por hooks CalcView: "momo_calcview", que vários
-- addons substituem, e outros com nome próprio. As versões usam uma folga de 5
-- unidades, menor que o plano de corte da câmera: encostado na parede dava para
-- ver o outro lado. Aqui não trocamos a câmera de ninguém; só conferimos a
-- posição que ela devolveu.

local MINS, MAXS = Vector(-10, -10, -10), Vector(10, 10, 10)
local ZNEAR      = 4
local PULLBACK   = 8

-- anchor: ponto que com certeza está do lado de cá da parede (olho ou corpo)
local function Fix(view, ply, eye)
    local ent = pk_pills and pk_pills.getMappedEnt and pk_pills.getMappedEnt(ply)
    if not IsValid(ent) then return view end

    local ft = ent.formTable
    if not ft or ft.noclip then return view end

    local puppet = ent.GetPuppet and ent:GetPuppet() or nil
    local function filter(hit)
        return hit ~= ply and hit ~= ent and hit ~= puppet and not hit:IsPlayer()
            and hit:GetParent() ~= ent
    end

    local anchor
    if ft.type == "phys" then
        anchor = ent:WorldSpaceCenter()
    else
        -- pill alta: o olho pode estar dentro do teto, então sobe dos pés até onde der
        local feet = ply:GetPos() + Vector(0, 0, 10)
        local up = util.TraceLine({ start = feet, endpos = eye, mask = MASK_VISIBLE, filter = filter })
        anchor = (up.Hit and not up.StartSolid)
            and up.HitPos - (up.HitPos - feet):GetNormalized() * PULLBACK or eye
    end

    local trace = {
        start  = anchor,
        endpos = view.origin,
        mins   = MINS,
        maxs   = MAXS,
        mask   = MASK_VISIBLE,
        filter = filter,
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

local function WrapHook(name, original)
    local function wrapper(ply, pos, ang, fov, znear, zfar)
        local view = original(ply, pos, ang, fov, znear, zfar)
        if not view or not view.drawviewer or not view.origin then return view end
        return Fix(view, ply, pos)
    end

    wrappers[wrapper] = true
    hook.Add("CalcView", name, wrapper)
end

-- Os addons criam e recolocam esses hooks ao virar pill ou depois de um
-- jumpscare; por isso é reconferido. Hooks presos a um objeto ficam de fora.
local function Wrap()
    local pending = {}
    for name, fn in pairs(hook.GetTable().CalcView or {}) do
        if isstring(name) and not wrappers[fn] then pending[name] = fn end
    end
    for name, fn in pairs(pending) do WrapHook(name, fn) end
end

hook.Add("InitPostEntity", "SherlockHNS_CameraWrap", Wrap)
timer.Create("SherlockHNS_CameraWrap", 1, 0, Wrap)
