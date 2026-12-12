-- Mostra as hitboxes customizadas (Hitbox API) para admins: hns_hitbox_debug 1
--   1 = só a caixa de tiros / 2 = também as de quem não redireciona tiros (hull-only)
-- O servidor publica as caixas em NWVars só quando elas mudam (hns_hb_*).
-- O hook de desenho só existe enquanto o debug está ligado: desligado = custo zero.
local cv = CreateClientConVar("hns_hitbox_debug", "0", false, false,
    "Desenha as hitboxes customizadas (só admin).", 0, 2)

local HOOK = "SherlockHNS_HitboxDebug"
local COL_BULLET = Color(255, 160, 40)
local COL_HULL   = Color(80, 200, 255)
local MAX_DIST_SQR = 3000 * 3000

local function Draw(depth, sky)
    if depth or sky then return end

    local lp = LocalPlayer()
    if not (IsValid(lp) and lp:IsAdmin()) then return end

    local all = cv:GetInt() >= 2
    local origin = lp:GetPos()

    for _, ply in ipairs(player.GetAll()) do
        if ply:GetNWBool("hns_hb_on", false) and ply:Alive() and not ply:IsDormant() then
            local bullets = ply:GetNWBool("hns_hb_bullets", true)
            if (bullets or all) and origin:DistToSqr(ply:GetPos()) <= MAX_DIST_SQR then
                local mins, maxs
                if ply:Crouching() then
                    mins, maxs = ply:GetNWVector("hns_hb_dmins"), ply:GetNWVector("hns_hb_dmaxs")
                else
                    mins, maxs = ply:GetNWVector("hns_hb_mins"), ply:GetNWVector("hns_hb_maxs")
                end
                render.DrawWireframeBox(ply:GetPos(), angle_zero, mins, maxs, bullets and COL_BULLET or COL_HULL, true)
            end
        end
    end
end

local function Sync()
    if cv:GetInt() > 0 then
        hook.Add("PostDrawTranslucentRenderables", HOOK, Draw)
    else
        hook.Remove("PostDrawTranslucentRenderables", HOOK)
    end
end

cvars.AddChangeCallback("hns_hitbox_debug", Sync, "SherlockHNS_HitboxDebug")
Sync()
