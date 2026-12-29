-- retrato.lua ================================================
-- Retratos procedurales de la tripulacion de MARTE: COLONIA ROJA.
-- Cada colono nace con una cara generada de su semilla y sus
-- rasgos: pelo, ojos, gesto y marca. En rojo y negro de ZX,
-- como todo el juego ahora: tinta roja sobre papel negro.
-- API: retrato.dibujar(colono, x, y, escala)
local retrato = {}

local function hash(n)
    n = math.sin(n * 127.1) * 43758.5453
    return n - math.floor(n)
end

function retrato.dibujar(a, x, y, esc)
    esc = esc or 2
    local s = a.semilla or 1
    local function px(dx, dy, w, h, claro)
        if claro then love.graphics.setColor(1, 0.15, 0.1, 1)
        else love.graphics.setColor(0, 0, 0, 1) end
        love.graphics.rectangle("fill", x + dx * esc, y + dy * esc, w * esc, h * esc)
    end
    -- marco
    love.graphics.setColor(1, 0.15, 0.1, 1)
    love.graphics.rectangle("line", x - 2, y - 2, 16 * esc + 4, 18 * esc + 4)
    -- cara
    px(3, 2, 10, 12, true)
    -- pelo: tres estilos segun semilla
    local pelo = math.floor(hash(s) * 3)
    if a.nombre=="LUNA9" then pelo=2
    elseif a.nombre=="KIRV" or a.nombre=="KORVIN" then pelo=0
    elseif a.nombre=="KAPITAN3" then pelo=0
    elseif a.nombre=="LOKO21" then pelo=1 end
    if pelo == 0 then px(3, 1, 10, 3, false)            -- melena
    elseif pelo == 1 then px(5, 0, 6, 2, false)         -- cresta
    else px(3, 1, 3, 6, false); px(10, 1, 3, 6, false) end -- lados
    -- ojos: separados segun semilla; el valiente mira de frente,
    -- el miedoso de reojo
    local sep = 2 + math.floor(hash(s + 1) * 2)
    local mirada = (a.valentia and a.valentia < 0.33) and 1 or 0
    px(8 - sep + mirada, 6, 1, 2, false)
    px(8 + sep + mirada, 6, 1, 2, false)
    -- cejas: el torpe las lleva torcidas
    px(8 - sep, 5, 2, 1, false)
    px(8 + sep - 1, (a.torpeza and a.torpeza > 0.5) and 4 or 5, 2, 1, false)
    -- nariz y boca: gesto segun satisfaccion y caracter
    px(8, 8, 1, 2, false)
    if a.valentia and a.valentia > 0.66 then
        px(6, 11, 5, 1, false)                          -- sonrisa recta
    elseif a.valentia and a.valentia < 0.33 then
        px(7, 12, 3, 1, false); px(6, 11, 1, 1, false); px(10, 11, 1, 1, false)
    else
        px(7, 11, 3, 1, false)
    end
    -- marca personal: lunar, cicatriz o barba
    local marca = math.floor(hash(s + 2) * 3)
    if a.nombre=="LUNA9" then marca=0
    elseif a.nombre=="KIRV" or a.nombre=="KORVIN" then marca=2
    elseif a.nombre=="KAPITAN3" then marca=1
    elseif a.nombre=="LOKO21" then marca=0 end
    if marca == 0 then px(11, 9, 1, 1, false)
    elseif marca == 1 then px(4, 8, 1, 3, false)
    else px(4, 12, 8, 2, false) end
    -- traje
    px(2, 15, 12, 3, false)
    px(7, 15, 2, 2, true)
end

return retrato
