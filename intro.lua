-- intro.lua -- pantalla de presentacion reutilizable
-- Pantalla ZX clasica: papel de 256x192 centrado en 320x240,
-- con el border alrededor. Titulo en negro que sale desde el
-- fondo creciendo por escalones de pixel, sobre la tormenta.
-- Para otro proyecto basta cambiar el bloque CONFIG.

local fp = require "fuente_pixel"
-- cartel de presentacion: los cinco en pina bajo el cielo negro
local okPoster, poster = pcall(require, "poster")
local okAstro, astronauta = pcall(require, "astronauta")

local intro = {}

local CONFIG = {
    lineas    = {"MARTE:", "COLONIA ROJA"},
    subtitulo = "SUPERVIVENCIA LENTA EN EL PLANETA ROJO",
    papel     = {1, 0, 0},   -- rojo ZX
    border    = {0, 0, 0},   -- negro
    tinta     = {0, 0, 0},   -- negro
    pxMax     = 4,           -- tamano final del titulo
    paso      = 0.8,         -- segundos por escalon de crecimiento
    carga     = 8.2,         -- segundos de carga y contemplacion
    piloto    = 1.0,         -- segundos de silencio antes de los datos
}

-- rectangulo de la pantalla ZX dentro de 320x240
local X, Y, W, H = 32, 24, 256, 192
local CX, CY = X + W / 2, Y + H / 2

local t = 0

local function hash2(a, b)
    local h = math.sin(a * 127.1 + b * 311.7) * 43758.5453
    return h - math.floor(h)
end

function intro.reiniciar()
    t = 0
end

function intro.actualizar(dt)
    t = t + dt
end

function intro.enCarga()
    return okAstro and t < CONFIG.carga
end

-- espacio durante la carga: salta hasta el titulo
function intro.saltar()
    t = CONFIG.carga
end

-- la musica entra con el titulo, tras el silencio de la carga
function intro.musica()
    return not okAstro or t >= CONFIG.carga
end

local function tormenta(tt)
    love.graphics.setColor(CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3], 1)
    for i = 1, 90 do
        local h = hash2(i, 7)
        local h2 = hash2(i, 13)
        local x = X + (h * (W + 40) + tt * (120 + h * 140)) % (W + 40) - 20
        local y = Y + h2 * H
        if x >= X and x < X + W then
            love.graphics.rectangle("fill", x, y, 3 + h * 8, 1)
        end
    end
end

-- pantalla de carga simulada en silencio: border a rayas y la escena
-- apareciendo linea a linea como en una cinta del ZX
local function dibujarCarga()
    -- border negro desde el principio; las rayas de carga
    -- viven solo en el border, alrededor del papel
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 0, 0, 320, 240)
    local enPiloto = t < CONFIG.piloto
    local altoBanda = enPiloto and 8 or 4
    for banda = 0, math.floor(240 / altoBanda) - 1 do
        local encendida
        if enPiloto then
            encendida = (banda + math.floor(t * 10)) % 2 == 0
        else
            encendida = hash2(banda, math.floor(t * 24)) > 0.5
        end
        if encendida then
            love.graphics.setColor(1, 0, 0, 1)
            local by = banda * altoBanda
            if by < Y or by >= Y + H then
                love.graphics.rectangle("fill", 0, by, 320, altoBanda)
            else
                love.graphics.rectangle("fill", 0, by, X, altoBanda)
                love.graphics.rectangle("fill", X + W, by, X, altoBanda)
            end
        end
    end
    local fraccion = (t - CONFIG.piloto) / (CONFIG.carga - CONFIG.piloto - 0.5)
    fraccion = math.max(0, math.min(1, fraccion))
    if okPoster then
        -- el cartel se forma dentro del papel, linea a linea
        -- en el orden entrelazado del ZX, por tercios
        love.graphics.setColor(0, 0, 0, 1)
        love.graphics.rectangle("fill", X, Y, W, H)
        love.graphics.setColor(1, 1, 1, 1)
        local limite = fraccion * 240
        for y = 0, 239 do
            local tercio = math.floor(y / 80)
            local resto = y % 80
            local orden = tercio * 80 + (resto % 8) * 10 + math.floor(resto / 8)
            if orden < limite then
                local quad = love.graphics.newQuad(0, y, 320, 1, 320, 240)
                love.graphics.draw(poster, quad, X, Y + y * 0.8, 0, 0.8, 0.8)
            end
        end
    else
        love.graphics.setColor(CONFIG.papel[1], CONFIG.papel[2], CONFIG.papel[3], 1)
        love.graphics.rectangle("fill", X, Y, W, H)
        astronauta.dibujarCargando(X, Y, fraccion)
    end
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 132, 222, 56, 11)
    fp.centrado("CARGANDO", 160, 224, 1, 1, 0, 0)
end

-- datos: { record = numero } (opcional)
function intro.dibujar(datos)
    if okAstro and t < CONFIG.carga then
        dibujarCarga()
        return
    end
    local tt = okAstro and (t - CONFIG.carga) or t
    if okPoster then
        -- pureza ZX: el cartel se queda en su papel de 256x192
        -- con el border negro alrededor, sin expandirse
        love.graphics.setColor(0, 0, 0, 1)
        love.graphics.rectangle("fill", 0, 0, 320, 240)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(poster, X, Y, 0, 0.8, 0.8)
        if datos and datos.record and datos.record > 0 then
            fp.centrado("RECORD: " .. datos.record .. " SOLES", 160, Y + 37, 1, 1, 0, 0)
        end
        if math.floor(tt * 2) % 2 == 0 then
            fp.centrado("PULSA ESPACIO O CLIC", 160, Y + 47, 1, 1, 0, 0)
        end
        fp.centrado("RELOJERORAM AND MUSE", 224, Y + H - 10, 1, 0, 0, 0)
        return
    end
    -- border
    love.graphics.setColor(CONFIG.border[1], CONFIG.border[2], CONFIG.border[3], 1)
    love.graphics.rectangle("fill", 0, 0, 320, 240)
    -- papel
    love.graphics.setColor(CONFIG.papel[1], CONFIG.papel[2], CONFIG.papel[3], 1)
    love.graphics.rectangle("fill", X, Y, W, H)

    tormenta(tt)

    -- titulo: crece desde el fondo, un escalon de pixel cada paso
    local px = 1 + math.floor(math.min(tt / CONFIG.paso, CONFIG.pxMax - 1))
    local altoLinea = 7 * px
    local y0 = CY - 24 - (#CONFIG.lineas * altoLinea) / 2
    for i, linea in ipairs(CONFIG.lineas) do
        fp.centrado(linea, CX, y0 + (i - 1) * altoLinea, px,
            CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3])
    end

    -- el resto aparece cuando el titulo ya esta en grande
    local tGrande = CONFIG.paso * (CONFIG.pxMax - 1)
    if tt > tGrande + 0.4 then
        fp.centrado(CONFIG.subtitulo, CX, CY + 22, 1,
            CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3])
    end
    if datos and datos.record and datos.record > 0 and tt > tGrande + 0.8 then
        fp.centrado("RECORD: " .. datos.record .. " SOLES", CX, CY + 38, 1,
            CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3])
    end
    if tt > tGrande + 0.8 and math.floor(tt * 2) % 2 == 0 then
        fp.centrado("PULSA ESPACIO O CLIC", CX, Y + H - 26, 1,
            CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3])
    end
end

return intro
