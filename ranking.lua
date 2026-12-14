-- ranking.lua ================================================
-- Record de supervivencia de MARTE: COLONIA ROJA, al estilo del
-- de Cave Planet: reto infinito, se guarda el mejor numero de
-- soles resistidos en un archivo local.
-- API: ranking.cargar() / ranking.guardar(soles) / ranking.record
local ranking = { record = 0 }
local ARCHIVO = "marte_record.txt"

function ranking.cargar()
    local ok, contenido = pcall(love.filesystem.read, ARCHIVO)
    if ok and contenido then
        ranking.record = tonumber(contenido) or 0
    end
    return ranking.record
end

-- Devuelve true si es record nuevo.
function ranking.guardar(soles)
    soles = math.floor(soles)
    if soles > ranking.record then
        ranking.record = soles
        pcall(love.filesystem.write, ARCHIVO, tostring(soles))
        return true
    end
    return false
end

return ranking
