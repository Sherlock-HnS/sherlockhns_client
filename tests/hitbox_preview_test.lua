-- Conta da prévia da hitbox (cl_hitbox_preview.lua) com o mesmo resultado de sv_hitbox.lua.
-- Rodado por tests/hitbox_preview_test.py.
SherlockHNS = { UI = { Create = function() end } }
Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
-- PRODUCTION_SOURCE

local P = SherlockHNS.HitboxPreview
local function near(a, b) return math.abs(a - b) < 0.01 end
local function eq(box, t, msg)
    for i = 1, 6 do assert(near(box[i], t[i]), msg .. ' [' .. i .. '] ' .. box[i] .. ' ~= ' .. t[i]) end
end

-- spec vazia = caixa nativa (padrão 32x32x72 sem hull)
eq(P.Box(nil, {}), { -16, -16, 0, 16, 16, 72 }, 'vazia')
-- hull da pill e agachado (hull.z - duckBy)
local ft = { hull = { x = 40, y = 40, z = 60 }, duckBy = 20 }
eq(P.Box(ft, {}), { -20, -20, 0, 20, 20, 60 }, 'hull da pill')
eq(P.Box(ft, {}, true), { -20, -20, 0, 20, 20, 40 }, 'hull agachado')
-- sem hull: duckBy padrão 36
eq(P.Box({}, {}, true), { -16, -16, 0, 16, 16, 36 }, 'duck padrão')
-- escala mantém a base nos pés; scaleXY/scaleZ ganham de scale
eq(P.Box(nil, { scale = 2 }), { -32, -32, 0, 32, 32, 144 }, 'scale')
eq(P.Box(nil, { scale = 2, scaleXY = 1.5, scaleZ = 0.5 }), { -24, -24, 0, 24, 24, 36 }, 'scaleXY/Z')
-- pad cresce em volta; offset desloca
eq(P.Box(nil, { pad = 8 }), { -24, -24, -8, 24, 24, 80 }, 'pad')
eq(P.Box(nil, { offset = { x = 0, y = 0, z = 10 } }), { -16, -16, 10, 16, 16, 82 }, 'offset')
-- caixa explícita e limite mínimo (24)
eq(P.Box(nil, { mins = { x = -12, y = -12, z = 0 }, maxs = { x = 12, y = 12, z = 60 } }), { -12, -12, 0, 12, 12, 60 }, 'explícita')
eq(P.Box(nil, { mins = { x = -2, y = -2, z = 0 }, maxs = { x = 2, y = 2, z = 5 } }), { -12, -12, 0, 12, 12, 24 }, 'mínimo')
-- desligada / física sem caixa explícita / false = sem caixa
assert(P.Box(nil, false) == nil and P.Box(nil, nil) == nil and P.Box(nil, { disabled = true }) == nil)
assert(P.Box({ type = 'phys' }, { scale = 2 }) == nil, 'phys sem mins/maxs')
assert(P.Box({ type = 'phys' }, { mins = { x = -5, y = -5, z = 0 }, maxs = { x = 5, y = 5, z = 5 } }) ~= nil)
-- duck da spec: campos de forma do duck ganham
eq(P.Box(nil, { scaleZ = 2, duck = { scaleZ = 1 } }, true), { -16, -16, 0, 16, 16, 36 }, 'duck.scaleZ')
-- máximo 1024
local big = P.Box(nil, { scale = 20, pad = 512 })
assert(big[4] <= 1024 and big[6] <= 1024)
local w, h = P.Size({ -16, -10, 0, 16, 10, 72 })
assert(w == 32 and h == 72)
print('PASS: hitbox preview box math')
