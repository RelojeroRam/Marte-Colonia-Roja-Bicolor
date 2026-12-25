-- enemigos.lua ===============================================
-- Generador de enemigos de MARTE: COLONIA ROJA, fuera del main.
-- Dos clases: corredor (rapido y fragil) y bruto (lento y duro,
-- aparece pasados unos minutos). Salen de la oquedad a intervalos
-- aleatorios cada vez mas seguidos, sin contador de oleadas.
-- API: enemigos.update(dt, tiempo, x, y) -> alien nuevo o nil
local enemigos = {}

local DEF = {
    corredor = { vida=28, vel=26, tam=4, danno=12, cad=1.0, color={0,0,0} },
    bruto    = { vida=110, vel=11, tam=7, danno=32, cad=1.6, color={0,0,0} },
    comepiedras    = { vida=16, vel=20, tam=3, danno=4, cad=1.0, color={0,0,0} },
    comeminerales  = { vida=16, vel=24, tam=3, danno=4, cad=1.0, color={0,0,0} },
    comecultivos   = { vida=20, vel=18, tam=3, danno=4, cad=1.0, color={0,0,0} },
    comepaneles    = { vida=45, vel=16, tam=5, danno=6, cad=1.0, color={0,0,0} }, -- ariete de torres
}
enemigos.DEF = DEF

local timer = 20

function enemigos.reset()
    timer = 20
end

-- x,y: boca de la oquedad. Devuelve la tabla del alien o nil.
function enemigos.update(dt, tiempo, x, y)
    timer = timer - dt
    if timer > 0 then return nil end
    local baseInt = math.max(8, 26 - tiempo / 30)
    timer = baseInt * (0.6 + math.random() * 0.8)
    -- pesos de la fauna: luego se ajustan, son la dificultad
    local tipo = "corredor"
    local r = math.random()
    if tiempo > 600 and r < 0.10 then tipo = "comepaneles"
    elseif tiempo > 360 and r < 0.20 then tipo = "comecultivos"
    elseif tiempo > 480 and r < 0.30 then tipo = "comeminerales"
    elseif tiempo > 240 and r < 0.50 then tipo = "comepiedras"
    elseif tiempo > 180 and r >= 0.50 and r < 0.70 then tipo = "bruto" end
    local def = DEF[tipo]
    local mult = 1 + math.min(2, tiempo / 240) * 0.5
    return {
        tipo = tipo,
        x = x, y = y + math.random(-28, 28),
        vida = def.vida * mult, vidaMax = def.vida * mult,
        vel = def.vel, danno = def.danno, cad = def.cad, tam = def.tam,
        color = {def.color[1], def.color[2], def.color[3]},
        anim = math.random() * 10, flash = 0, cd = math.random(), dir = -1,
    }
end

return enemigos
