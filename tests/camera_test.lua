-- Terceira pessoa sem raio-X (cl_camera.lua). FILES é preenchido pelo runner com
-- o código-fonte: o lua_shared não tem dofile. Mundo de teste: teto em z = 100.
local V = {}
V.__index = V
function Vector(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, s) return Vector(a.x * s, a.y * s, a.z * s) end
function V:Length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function V:GetNormalized()
    local l = self:Length()
    return l > 0 and self * (1 / l) or Vector(0, 0, 0)
end

local function trace(t, ceiling)
    if t.start.z >= ceiling then return { StartSolid = true, Hit = true, HitPos = t.start } end
    if t.endpos.z < ceiling then return { Hit = false, HitPos = t.endpos } end
    local f = (ceiling - t.start.z) / (t.endpos.z - t.start.z)
    return { Hit = true, HitPos = t.start + (t.endpos - t.start) * f }
end
util = {
    TraceLine = function(t) return trace(t, 100) end,
    TraceHull = function(t) return trace(t, 90) end,
}

local hooks = { CalcView = {} }
hook = {
    GetTable = function() return hooks end,
    Add = function(ev, name, fn) hooks[ev] = hooks[ev] or {}; hooks[ev][name] = fn end,
}
local wrapNow
timer = { Create = function(_, _, _, fn) wrapNow = fn end }
function isstring(x) return type(x) == "string" end
function IsValid(x) return x ~= nil end
MASK_VISIBLE = 0
local ent = { formTable = { type = "ply" } }
pk_pills = { getMappedEnt = function() return ent end }
local ply = { GetPos = function() return Vector(0, 0, 0) end }

local camZ
local function camera() return { origin = Vector(0, 0, camZ), drawviewer = true } end
local object = {}
hooks.CalcView.wmv_939_calcview = camera
hooks.CalcView[object] = camera

FILES["addon/lua/sherlockhns_client/cl_camera.lua"]()
wrapNow()
local wrapped = hooks.CalcView.wmv_939_calcview
assert(wrapped ~= camera, "hook com nome próprio é conferido")
assert(hooks.CalcView[object] == camera, "hook preso a objeto fica como está")
wrapNow()
assert(hooks.CalcView.wmv_939_calcview == wrapped, "não embrulha duas vezes")

camZ = 70
assert(wrapped(ply, Vector(0, 0, 60)).origin.z == 70, "caminho livre não muda a câmera")
camZ = 130
assert(wrapped(ply, Vector(0, 0, 120)).origin.z < 100, "olho dentro do teto: câmera fica do lado de cá")

error("OK camera", 0)
