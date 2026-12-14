-- intro.lua -- pantalla de presentacion reutilizable
-- Pantalla ZX clasica: papel de 256x192 centrado en 320x240,
-- con el border alrededor. Titulo en negro que sale desde el
-- fondo creciendo por escalones de pixel, sobre la tormenta.
-- Para otro proyecto basta cambiar el bloque CONFIG.

local fp = require "fuente_pixel"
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
    carga     = 6.2,         -- segundos de carga simulada
    piloto    = 1.0,         -- segundos de tono piloto
}

-- rectangulo de la pantalla ZX dentro de 320x240
local X, Y, W, H = 32, 24, 256, 192
local CX, CY = X + W / 2, Y + H / 2

local t = 0

local function hash2(a, b)
    local h = math.sin(a * 127.1 + b * 311.7) * 43758.5453
    return h - math.floor(h)
end

-- pitidos de carga, generados: tono piloto y chirridos de datos
local sonidoPiloto, sonidosDatos, proximoDato = nil, nil, 0
local function crearSonidos()
    if sonidoPiloto then return end
    local SR = 22050
    local function tono(freq, dur)
        local data = love.sound.newSoundData(math.floor(SR * dur), SR, 16, 1)
        for i = 0, data:getSampleCount() - 1 do
            local fase = (i / SR * freq) % 1
            data:setSample(i, fase < 0.5 and 0.12 or -0.12)
        end
        return love.audio.newSource(data, "static")
    end
    sonidoPiloto = tono(806, 0.25)
    sonidoPiloto:setLooping(true)
    sonidosDatos = {}
    for i = 1, 8 do
        sonidosDatos[i] = tono(1100 + hash2(i, 31) * 1600, 0.035)
    end
end

function intro.detener()
    if sonidoPiloto then sonidoPiloto:stop() end
    if sonidosDatos then
        for _, src in ipairs(sonidosDatos) do src:stop() end
    end
end

function intro.reiniciar()
    t = 0
    proximoDato = 0
    intro.detener()
end

function intro.actualizar(dt)
    t = t + dt
    if not okAstro or t >= CONFIG.carga then
        intro.detener()
        return
    end
    crearSonidos()
    if t < CONFIG.piloto then
        if not sonidoPiloto:isPlaying() then sonidoPiloto:play() end
    else
        sonidoPiloto:stop()
        if t >= proximoDato then
            local src = sonidosDatos[1 + math.floor(hash2(math.floor(t * 20), 7) * 8)]
            src:stop(); src:play()
            proximoDato = t + 0.04 + hash2(math.floor(t * 20), 13) * 0.05
        end
    end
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

-- pantalla de carga simulada: border a rayas y la escena
-- apareciendo linea a linea como en una cinta del ZX
local function dibujarCarga()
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
            love.graphics.setColor(CONFIG.papel[1], CONFIG.papel[2], CONFIG.papel[3], 1)
        else
            love.graphics.setColor(CONFIG.border[1], CONFIG.border[2], CONFIG.border[3], 1)
        end
        love.graphics.rectangle("fill", 0, banda * altoBanda, 320, altoBanda)
    end
    love.graphics.setColor(CONFIG.papel[1], CONFIG.papel[2], CONFIG.papel[3], 1)
    love.graphics.rectangle("fill", X, Y, W, H)
    local fraccion = (t - CONFIG.piloto) / (CONFIG.carga - CONFIG.piloto - 0.5)
    astronauta.dibujarCargando(X, Y, math.max(0, math.min(1, fraccion)))
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 132, 222, 56, 11)
    fp.centrado("CARGANDO", 160, 224, 1, 1, 1, 1)
end

-- datos: { record = numero } (opcional)
function intro.dibujar(datos)
    if okAstro and t < CONFIG.carga then
        dibujarCarga()
        return
    end
    local tt = okAstro and (t - CONFIG.carga) or t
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
        fp.centrado("PULSA ESPACIO", CX, Y + H - 26, 1,
            CONFIG.tinta[1], CONFIG.tinta[2], CONFIG.tinta[3])
    end
end

return intro
