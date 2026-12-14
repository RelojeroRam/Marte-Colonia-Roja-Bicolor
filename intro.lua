-- intro.lua -- pantalla de presentacion reutilizable
-- Pantalla ZX clasica: papel de 256x192 centrado en 320x240,
-- con el border alrededor. Titulo en negro que sale desde el
-- fondo creciendo por escalones de pixel, sobre la tormenta.
-- Para otro proyecto basta cambiar el bloque CONFIG.

local fp = require "fuente_pixel"

local intro = {}

local CONFIG = {
    lineas    = {"MARTE:", "COLONIA ROJA"},
    subtitulo = "SUPERVIVENCIA LENTA EN EL PLANETA ROJO",
    papel     = {1, 0, 0},   -- rojo ZX
    border    = {0, 0, 0},   -- negro
    tinta     = {0, 0, 0},   -- negro
    pxMax     = 4,           -- tamano final del titulo
    paso      = 0.8,         -- segundos por escalon de crecimiento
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

local function tormenta()
    love.graphics.setColor(CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3], 1)
    for i = 1, 90 do
        local h = hash2(i, 7)
        local h2 = hash2(i, 13)
        local x = X + (h * (W + 40) + t * (120 + h * 140)) % (W + 40) - 20
        local y = Y + h2 * H
        if x >= X and x < X + W then
            love.graphics.rectangle("fill", x, y, 3 + h * 8, 1)
        end
    end
end

-- datos: { record = numero } (opcional)
function intro.dibujar(datos)
    -- border
    love.graphics.setColor(CONFIG.border[1], CONFIG.border[2], CONFIG.border[3], 1)
    love.graphics.rectangle("fill", 0, 0, 320, 240)
    -- papel
    love.graphics.setColor(CONFIG.papel[1], CONFIG.papel[2], CONFIG.papel[3], 1)
    love.graphics.rectangle("fill", X, Y, W, H)

    tormenta()

    -- titulo: crece desde el fondo, un escalon de pixel cada paso
    local px = 1 + math.floor(math.min(t / CONFIG.paso, CONFIG.pxMax - 1))
    local altoLinea = 7 * px
    local y0 = CY - 24 - (#CONFIG.lineas * altoLinea) / 2
    for i, linea in ipairs(CONFIG.lineas) do
        fp.centrado(linea, CX, y0 + (i - 1) * altoLinea, px,
            CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3])
    end

    -- el resto aparece cuando el titulo ya esta en grande
    local tGrande = CONFIG.paso * (CONFIG.pxMax - 1)
    if t > tGrande + 0.4 then
        fp.centrado(CONFIG.subtitulo, CX, CY + 22, 1,
            CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3])
    end
    if datos and datos.record and datos.record > 0 and t > tGrande + 0.8 then
        fp.centrado("RECORD: " .. datos.record .. " SOLES", CX, CY + 38, 1,
            CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3])
    end
    if t > tGrande + 0.8 and math.floor(t * 2) % 2 == 0 then
        fp.centrado("PULSA ESPACIO", CX, Y + H - 26, 1,
            CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3])
    end
end

return intro
