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


-- insectoide en silueta negra con detalles rojos, como colonos y nave.
-- El corredor es mas estrecho que el bruto. Al impacto, parpadeo rojo.
function enemigos.dibujar(e, barra)
    local bob=math.sin(e.anim*2)*0.7
    local x,y=math.floor(e.x),math.floor(e.y+bob)
    local s=e.tam
    local cuerpo=(e.flash>0 and math.floor(e.flash*24)%2==0) and 1 or 0
    local w=e.tipo=="bruto" and s-2 or 2
    local dir=e.dir or -1
    love.graphics.setColor(0,0,0,0.25); love.graphics.rectangle("fill",x-w,y+s+1,w*2,1)
    local fase=math.floor(e.anim)%2
    if e.tipo=="bruto" then
        -- el grande ya no es araña: robot de seis patas, cuerpo
        -- de caja, patas articuladas rectas y un solo ojo rojo
        love.graphics.setColor(cuerpo,0,0,1)
        for i=0,2 do
            local paso=((fase+i)%2==0) and 0 or 1
            local yy=y-4+i*4
            love.graphics.rectangle("fill",x-10,yy-paso,4,1)
            love.graphics.rectangle("fill",x-10,yy+1-paso,1,3)
            love.graphics.rectangle("fill",x-11,yy+3-paso,3,1)
            love.graphics.rectangle("fill",x+6,yy-(1-paso),4,1)
            love.graphics.rectangle("fill",x+9,yy+1-(1-paso),1,3)
            love.graphics.rectangle("fill",x+8,yy+3-(1-paso),3,1)
        end
        -- caja ancha con hombros: nada de abdomen de araña
        love.graphics.rectangle("fill",x-6,y-7,12,13)
        love.graphics.rectangle("fill",x-8,y-5,2,4)
        love.graphics.rectangle("fill",x+6,y-5,2,4)
        if e.flash>0 then love.graphics.setColor(0,0,0,1)
        else love.graphics.setColor(1,0,0,1) end
        love.graphics.rectangle("fill",x-6,y-7,12,1)
        love.graphics.rectangle("fill",x+dir*3-1,y-4,3,3)
        love.graphics.rectangle("fill",x-1,y+1,1,4)
        love.graphics.rectangle("fill",x-4,y+5,8,1)
        love.graphics.setColor(cuerpo,0,0,1)
        love.graphics.rectangle("fill",x+dir*3,y-3,1,1)
        love.graphics.rectangle("fill",x-1,y-10,1,3)
        if e.flash>0 then love.graphics.setColor(0,0,0,1)
        else love.graphics.setColor(1,0,0,1) end
        love.graphics.rectangle("fill",x-2,y-11,3,1)
        if e.vida<e.vidaMax then barra(x-w,y-s-7,w*2,2,e.vida/e.vidaMax) end
        return
    end
    if e.tipo=="comeminerales" then
        -- radicalmente distinto: taladro alto y estrecho sobre
        -- cuatro patas largas, rombo rojo en el pecho
        love.graphics.setColor(cuerpo,0,0,1)
        for i=0,1 do
            local paso=((fase+i)%2==0) and 0 or 1
            local yy=y-2+i*3
            love.graphics.rectangle("fill",x-6,yy,4,1)
            love.graphics.rectangle("fill",x-6,yy+paso,1,3)
            love.graphics.rectangle("fill",x+3,yy,4,1)
            love.graphics.rectangle("fill",x+6,yy+1-paso,1,3)
        end
        love.graphics.rectangle("fill",x-2,y-8,5,11)
        love.graphics.rectangle("fill",x-1,y-10,3,2)
        if e.flash>0 then love.graphics.setColor(0,0,0,1)
        else love.graphics.setColor(1,0,0,1) end
        love.graphics.rectangle("fill",x,y-9,1,1)       -- ojo
        love.graphics.rectangle("fill",x,y-5,1,1)       -- rombo
        love.graphics.rectangle("fill",x-1,y-4,3,1)
        love.graphics.rectangle("fill",x,y-3,1,1)
        local bx=x+dir*3-(dir>0 and 0 or 3)
        love.graphics.rectangle("fill",bx,y-1,4,1)      -- broca
        love.graphics.rectangle("fill",bx+(dir>0 and 4 or -1),y-1,1,1)
        if e.vida<e.vidaMax then barra(x-2,y-13,5,2,e.vida/e.vidaMax) end
        return
    end
    if e.tipo=="comecultivos" or e.tipo=="comepaneles" then
        -- comecultivos: tijera roja de podar; comepaneles:
        -- lomo plano con rejilla roja, como su comida
        love.graphics.setColor(cuerpo,0,0,1)
        for i=0,2 do
            local paso=((fase+i)%2==0) and 0 or 1
            local yy=y-2+i*2   -- dentro del cuerpo: si no, flotan
            love.graphics.rectangle("fill",x-6,yy-paso,3,1)
            love.graphics.rectangle("fill",x-6,yy+1-paso,1,2)
            love.graphics.rectangle("fill",x+4,yy-(1-paso),3,1)
            love.graphics.rectangle("fill",x+6,yy+1-(1-paso),1,2)
        end
        love.graphics.rectangle("fill",x-3,y-3,7,6)
        if e.flash>0 then love.graphics.setColor(0,0,0,1)
        else love.graphics.setColor(1,0,0,1) end
        love.graphics.rectangle("fill",x+dir*2,y-2,1,1)  -- ojo
        if e.tipo=="comecultivos" then
            local bx=x+dir*4-(dir>0 and 0 or 3)
            love.graphics.rectangle("fill",bx,y-2,4,1)   -- tijera
            love.graphics.rectangle("fill",bx,y+1,4,1)
        else
            love.graphics.rectangle("fill",x-2,y-2,1,4)  -- rejilla
            love.graphics.rectangle("fill",x+1,y-2,1,4)
            love.graphics.rectangle("fill",x-3,y,7,1)
        end
        if e.vida<e.vidaMax then barra(x-3,y-7,7,2,e.vida/e.vidaMax) end
        return
    end
    if e.tipo=="comepiedras" then
        -- robotito arácnido bajo y ancho: seis patitas, caja
        -- mínima y broca roja delante, que es su boca
        love.graphics.setColor(cuerpo,0,0,1)
        for i=0,2 do
            local paso=((fase+i)%2==0) and 0 or 1
            local yy=y-2+i*2
            love.graphics.rectangle("fill",x-5,yy-paso,3,1)
            love.graphics.rectangle("fill",x-5,yy+1-paso,1,2)
            love.graphics.rectangle("fill",x+3,yy-(1-paso),3,1)
            love.graphics.rectangle("fill",x+5,yy+1-(1-paso),1,2)
        end
        love.graphics.rectangle("fill",x-2,y-3,5,6)
        if e.flash>0 then love.graphics.setColor(0,0,0,1)
        else love.graphics.setColor(1,0,0,1) end
        love.graphics.rectangle("fill",x-2,y-3,5,1)
        love.graphics.rectangle("fill",x+dir*1,y-1,1,1)  -- ojo
        local bx=x+dir*3-(dir>0 and 0 or 2)
        love.graphics.rectangle("fill",bx,y,3,1)          -- broca
        love.graphics.rectangle("fill",bx+(dir>0 and 3 or -1),y,1,1)
        if e.vida<e.vidaMax then barra(x-2,y-8,5,2,e.vida/e.vidaMax) end
        return
    end
    -- dos patas por lado, alternantes
    love.graphics.setColor(cuerpo,0,0,1)
    for i=0,1 do
        local lIz=((fase+i)%2==0) and 0 or 1
        local lDe=((fase+1-i)%2==0) and 0 or 1
        local yy=y-1+i*3
        love.graphics.rectangle("fill",x-w-2,yy-lIz,2,1)
        love.graphics.rectangle("fill",x-w-3,yy+1-lIz,1,1+lIz)
        love.graphics.rectangle("fill",x+w,yy-lDe,2,1)
        love.graphics.rectangle("fill",x+w+2,yy+1-lDe,1,1+lDe)
    end
    -- abdomen trasero con bandas
    local ax=x-dir*(w+1)
    love.graphics.setColor(cuerpo,0,0,1)
    love.graphics.rectangle("fill",ax-w+1,y-s+3,w*2-2,s*2-6)
    if e.flash>0 then love.graphics.setColor(0,0,0,1) else love.graphics.setColor(1,0,0,1) end
    love.graphics.rectangle("fill",ax-w+2,y-s+3,w*2-4,1)
    love.graphics.rectangle("fill",ax-w+2,y+1,w*2-4,1)
    -- cefalotórax
    love.graphics.setColor(cuerpo,0,0,1)
    love.graphics.rectangle("fill",x-w+1,y-s+2,w*2-2,s*2-4)
    if e.flash>0 then love.graphics.setColor(0,0,0,1) else love.graphics.setColor(1,0,0,1) end
    love.graphics.rectangle("fill",x-w+2,y-s+2,w*2-4,1)
    -- cabeza y mandíbulas
    local hx=x+dir*w
    love.graphics.setColor(cuerpo,0,0,1)
    love.graphics.rectangle("fill",hx-1,y-2,3,4)
    if e.flash>0 then love.graphics.setColor(0,0,0,1) else love.graphics.setColor(1,0,0,1) end
    love.graphics.rectangle("fill",hx+dir*2-(dir>0 and 0 or 1),y-2,1,1)
    love.graphics.rectangle("fill",hx+dir*2-(dir>0 and 0 or 1),y+1,1,1)
    -- ojos negros
    if e.flash>0 then love.graphics.setColor(0,0,0,1) else love.graphics.setColor(1,0,0,1) end
    love.graphics.rectangle("fill",hx-1,y-1,1,1); love.graphics.rectangle("fill",hx+1,y-1,1,1)
    -- antenas ondulantes
    local ond=math.sin(e.anim*0.9)>0 and 0 or 1
    love.graphics.setColor(cuerpo,0,0,1)
    love.graphics.rectangle("fill",hx-1,y-4-ond,1,2)
    love.graphics.rectangle("fill",hx+1,y-4-(1-ond),1,2)
    if e.vida<e.vidaMax then barra(x-w,y-s-7,w*2,2,e.vida/e.vidaMax) end
end

return enemigos
