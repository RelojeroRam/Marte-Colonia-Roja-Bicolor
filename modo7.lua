-- modo7.lua -- suelo Mode 7 (estilo SNES) para MARTE: COLONIA ROJA
-- Cada scanline es una franja afin del mapa sobre el plano del suelo.
-- Sin Transform ni API moderna: solo translate/scale/rotate y scissor,
-- asi funciona en cualquier version de LOVE.
-- V: 2D/3D. Flechas: girar/avanzar. RePag/AvPag: altura. C: nave.
local sprites = require "modo7_sprites"
local fp = require "fuente_pixel"

local M = {
    activo    = false,
    futbol    = false,   -- perspectiva fija 45 grados, camara de futbol
    camX      = 70,          -- pixeles de mundo (mapa 320x208)
    camY      = 104,
    angulo    = math.pi/2,   -- mirando al este: hacia la oquedad
    altura    = 34,          -- altura de camara sobre el suelo
    focal     = 150,         -- distancia focal en px de pantalla
    horizonte = 64,          -- scanline del horizonte
}

local W, H = 320, 208
local VEL_GIRO, VEL_MOV = 1.7, 70
local ALT_MIN, ALT_MAX = 14, 90
local CERCA = 6              -- plano de corte delantero
local NIEBLA_Z = 520         -- profundidad donde el suelo se funde
local texturaLista = nil     -- canvas ya configurado (wrap/filter)

function M.reiniciar()
    M.camX, M.camY = 70, 104
    M.angulo = math.pi/2
    M.altura = 34
end

function M.keypressed(k)
    if k == "v" then
        M.activo = not M.activo
        if M.activo then
            M.futbol = true; M.angulo = 0
            M.camX, M.camY = 160, 280
            M.altura, M.horizonte = 55, 64
        end
        return true
    end
    if not M.activo then return false end
    if k == "c" then M.reiniciar(); return true end
    if k == "f" then
        M.futbol = not M.futbol
        if M.futbol then M.angulo = 0; M.camX, M.camY = 160, 280; M.altura = 55; M.horizonte = 64
        else M.horizonte = 64 end
        return true
    end
    return false
end

function M.update(dt)
    if not M.activo then return end
    if M.futbol then
        M.angulo = 0
        if love.keyboard.isDown("left")  then M.camX = M.camX - VEL_MOV*dt end
        if love.keyboard.isDown("right") then M.camX = M.camX + VEL_MOV*dt end
        local mx, my = love.mouse.getX(), love.mouse.getY()
        if mx <= 2 then M.camX = M.camX - VEL_MOV*dt
        elseif mx >= love.graphics.getWidth()-3 then M.camX = M.camX + VEL_MOV*dt end
        if my <= 2 then M.camY = M.camY - VEL_MOV*dt
        elseif my >= love.graphics.getHeight()-3 then M.camY = M.camY + VEL_MOV*dt end
    else
        if love.keyboard.isDown("left")  then M.angulo = M.angulo - VEL_GIRO*dt end
        if love.keyboard.isDown("right") then M.angulo = M.angulo + VEL_GIRO*dt end
    end
    M.angulo = M.angulo % (2*math.pi)
    local fx, fy = math.sin(M.angulo), -math.cos(M.angulo)
    local v = VEL_MOV*dt
    if love.keyboard.isDown("up")   then M.camX = M.camX + fx*v; M.camY = M.camY + fy*v end
    if love.keyboard.isDown("down") then M.camX = M.camX - fx*v; M.camY = M.camY - fy*v end
    if love.keyboard.isDown("pageup")   then M.altura = math.min(ALT_MAX, M.altura + 40*dt) end
    if love.keyboard.isDown("pagedown") then M.altura = math.max(ALT_MIN, M.altura - 40*dt) end
    M.camX = math.max(-160, math.min(480, M.camX))
    M.camY = math.max(-160, math.min(368, M.camY))
end

-- ejes de camara en coordenadas de mapa: adelante F, derecha R
local function ejes()
    local s, c = math.sin(M.angulo), math.cos(M.angulo)
    return s, -c, c, s
end

-- mundo -> pantalla: sx, sy, escala (px pantalla/px mundo), profundidad
function M.proyectar(wx, wy)
    local fx, fy, rx, ry = ejes()
    local dx, dy = wx - M.camX, wy - M.camY
    local rz = dx*fx + dy*fy
    if rz < CERCA then return nil end
    local k = M.focal/rz
    return 160 + (dx*rx + dy*ry)*k, M.horizonte + M.altura*k, k, rz
end

-- pantalla -> mundo: el raton sigue mandando sobre el suelo en 3D
function M.pantallaAMundo(sx, sy)
    if sy <= M.horizonte + 1 then return nil end
    local rz = M.altura*M.focal/(sy - M.horizonte)
    if rz > NIEBLA_Z then return nil end
    local fx, fy, rx, ry = ejes()
    local lat = (sx - 160)*rz/M.focal
    return M.camX + fx*rz + rx*lat, M.camY + fy*rz + ry*lat
end

local function hash(n)
    local s = math.sin(n*127.1)*43758.5453
    return s - math.floor(s)
end

-- cielo negro ZX: estrellas de un pixel con paralaje y sol rojo
local function cielo(t)
    local g = love.graphics
    g.setColor(0,0,0,1)
    g.rectangle("fill", 0, 0, W, M.horizonte)
    for i = 1, 42 do
        local x = (hash(i)*640 - M.angulo*M.focal) % W
        local y = 2 + hash(i+50)*(M.horizonte-10)
        local p = 0.35 + 0.55*math.abs(math.sin(t*1.5 + i))
        if hash(i+90) > 0.8 then g.setColor(1,0,0,p) else g.setColor(1,1,1,p) end
        g.rectangle("fill", math.floor(x), math.floor(y), 1, 1)
    end
    -- el sol vive en el este del mundo: gira con la camara
    local dif = (math.pi/2 - M.angulo + math.pi) % (2*math.pi) - math.pi
    if M.futbol or math.abs(dif) < 1.15 then
        local sx = M.futbol and 160 or 160 + math.tan(dif)*M.focal*0.8
        g.setColor(1,0,0,1)
        g.circle("fill", sx, M.horizonte-30, 9)
    end
end

-- fuera del mapa no hay textura: papel rojo continuo bajo las franjas
local function prepararTextura(img)
    if texturaLista == img then return end
    img:setFilter("nearest", "nearest")
    if not pcall(function() img:setWrap("clampzero", "clampzero") end) then
        pcall(function() img:setWrap("clamp", "clamp") end)
    end
    texturaLista = img
end

-- EL MODE 7. Para la scanline y: z = altura*focal/(y-horizonte).
-- La fila del mapa a esa profundidad se coloca con
--   translate(t) · scale(k,m) · rotate(angulo) · scale(1,-1)
-- que es exactamente la matriz afin de esa linea. Nada de Transform.
local function suelo(mundo)
    local g = love.graphics
    g.setColor(1,0,0,1)
    g.rectangle("fill", 0, M.horizonte, W, H-M.horizonte)
    local img = mundo.canvasMapa
    if not img then return end
    prepararTextura(img)

    local a = M.angulo
    local s, c = math.sin(a), math.cos(a)
    local cr = M.camX*c + M.camY*s          -- camara sobre el eje derecha
    local cf = M.camX*s - M.camY*c          -- camara sobre el eje adelante

    for y = M.horizonte+1, H-1 do
        local rz = M.altura*M.focal/(y - M.horizonte)
        if rz <= NIEBLA_Z then
            local k = M.focal/rz
            local m = M.altura*k/rz         -- paso vertical exacto en la linea
            g.setScissor(0, y, W, 1)
            g.push()
            g.translate(160 - k*cr, y - m*(cf + rz))
            g.scale(k, m)
            g.rotate(a)
            g.scale(1, -1)
            g.setColor(1,1,1,1)
            g.draw(img, 0, 0)
            g.pop()
        end
    end
    g.setScissor()

    -- niebla negra: el rojo se apaga hacia el horizonte
    for i = 0, 33 do
        g.setColor(0,0,0, 0.9*(1 - i/34)^1.5)
        g.rectangle("fill", 0, M.horizonte+i, W, 1)
    end
    -- filo ZX entre cielo y suelo
end

local function montanas()
    local g = love.graphics
    -- cordillera lejana en rojo oscuro sobre el horizonte
    g.setColor(0.45,0,0,1)
    local picos = {0,26, 34,8, 62,24, 96,4, 128,22, 160,10, 192,24, 226,6, 258,22, 290,10, 320,26}
    local poly = {0,M.horizonte+2}
    for i=1,#picos,2 do poly[#poly+1]=picos[i]; poly[#poly+1]=M.horizonte-picos[i+1] end
    poly[#poly+1]=320; poly[#poly+1]=M.horizonte+2
    g.polygon("fill", poly)
end

local function laderas()
    -- montanas dentro del mundo, a los lados del campo, como construcciones
    local g = love.graphics
    for _,lado in ipairs({-14, 334}) do
        local base, cima = {}, {}
        for wy=208,0,-26 do
            local sx,sy,k = M.proyectar(lado, wy)
            if sx then
                base[#base+1]=sx; base[#base+1]=sy
                cima[#cima+1]=sx; cima[#cima+1]=sy - 64*k
            end
        end
        if #base>=4 then
            local poly={}
            for i=1,#base do poly[#poly+1]=base[i] end
            for i=#cima-1,1,-2 do poly[#poly+1]=cima[i]; poly[#poly+1]=cima[i+1] end
            g.setColor(0.6,0,0,1); g.polygon("fill", poly)
            g.setColor(0,0,0,1)
            for i=1,#cima-3,2 do g.line(cima[i],cima[i+1],cima[i+2],cima[i+3]) end
        end
    end
end

function M.dibujar(mundo)
    local t = mundo.tiempoUI or 0
    cielo(t)
    montanas()
    suelo(mundo)
    sprites.dibujar(mundo, M.proyectar)
    laderas()
    if mundo.arrastre and mundo.raton then
        local x0,x1 = math.min(mundo.arrastre.x,mundo.raton.x), math.max(mundo.arrastre.x,mundo.raton.x)
        local y0,y1 = math.min(mundo.arrastre.y,mundo.raton.y), math.max(mundo.arrastre.y,mundo.raton.y)
        local a1,b1 = M.proyectar(x0,y0); local a2,b2 = M.proyectar(x1,y0)
        local a3,b3 = M.proyectar(x1,y1); local a4,b4 = M.proyectar(x0,y1)
        if a1 and a2 and a3 and a4 then
            love.graphics.setColor(0,0,0,1)
            love.graphics.polygon("line",a1,b1,a2,b2,a3,b3,a4,b4)
        end
    end
    fp.print("MODO 7", 4, 4, 1, 1, 0, 0)
    fp.print(M.futbol and "FUTBOL 45  FLECHAS:DESPLAZAR  F:VOLVER" or "V:2D  FLECHAS:CAMARA  F:FUTBOL  C:NAVE", 4, 12, 1, 1, 1, 1)
end

return M