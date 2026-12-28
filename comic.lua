-- comic.lua - MARTERED HISTORIAS
-- Album de historias. Boton rojo en HUD, recuadro de captura como al
-- seleccionar colonos, fondo negro, captura cuadrada en el centro y
-- bandeja de texto abajo con la fuente pixel pequena.
local C = {}
local fp = require "fuente_pixel"
C.activo = false
C.fase = "recuadro"   -- recuadro | escribir
C.texto = ""
C.captura = nil
local arrastre = nil
local raton = {x=0,y=0}

-- boton rojo cuadrado en el HUD, entre electricidad y abono
C.boton = {x=104, y=217, w=10, h=10}

function C.enBoton(mx,my)
    local b=C.boton
    return mx>=b.x and mx<b.x+b.w and my>=b.y and my<b.y+b.h
end

function C.abrir()
    C.activo = true
    C.fase = "recuadro"
    C.texto = ""
    C.captura = nil
    arrastre = nil
end

function C.cerrar()
    C.activo = false
    C.captura = nil
    arrastre = nil
end

function C.mousepressed(mx,my,boton,canvas)
    if boton ~= 1 then return false end
    if not C.activo then
        if C.enBoton(mx,my) then C.abrir(); return true end
        return false
    end
    if C.fase == "recuadro" then
        arrastre = {x=mx,y=my}
        raton = {x=mx,y=my}
        return true
    end
    return true
end

function C.mousemoved(mx,my)
    raton = {x=mx,y=my}
end

function C.mousereleased(mx,my,boton,canvas)
    if not C.activo or C.fase ~= "recuadro" or not arrastre then return false end
    local x0,x1 = math.min(arrastre.x,mx), math.max(arrastre.x,mx)
    local y0,y1 = math.min(arrastre.y,my), math.max(arrastre.y,my)
    arrastre = nil
    if x1-x0 < 16 or y1-y0 < 16 then return true end
    -- captura cuadrada del recuadro, desde el canvas del mapa
    if canvas then
        local img = canvas:newImageData()
        local cap = love.image.newImageData(x1-x0, y1-y0)
        cap:paste(img, 0, 0, x0, y0, x1-x0, y1-y0)
        C.captura = love.graphics.newImage(cap)
        C.captura:setFilter("nearest","nearest")
    end
    C.fase = "escribir"
    return true
end

function C.textinput(t)
    if C.activo and C.fase == "escribir" then
        C.texto = C.texto .. t
        return true
    end
    return false
end

function C.guardar()
    if not C.captura then return end
    local n = 1
    while love.filesystem.getInfo("historia"..n..".png") do n=n+1 end
    local img = C.captura:getData()
    img:encode("png", "historia"..n..".png")
    love.filesystem.write("historia"..n..".txt", C.texto)
    C.cerrar()
end

function C.keypressed(k)
    if not C.activo then
        if k == "h" then C.abrir(); return true end
        return false
    end
    if k == "escape" then C.cerrar(); return true end
    if C.fase == "escribir" then
        if k == "backspace" then
            C.texto = C.texto:sub(1,-2)
        elseif k == "return" then
            C.guardar()
        end
        return true
    end
    return true
end

function C.dibujarBoton()
    local b=C.boton
    love.graphics.setColor(1,0,0,1)
    love.graphics.rectangle("fill", b.x, b.y, b.w, b.h)
    love.graphics.setColor(0,0,0,1)
    love.graphics.rectangle("line", b.x, b.y, b.w, b.h)
    fp.print("H", b.x+3, b.y+3, 1,1, 0,0)
end

function C.dibujar()
    if not C.activo then return end
    local g = love.graphics
    if C.fase == "recuadro" then
        if arrastre then
            local x0,x1 = math.min(arrastre.x,raton.x), math.max(arrastre.x,raton.x)
            local y0,y1 = math.min(arrastre.y,raton.y), math.max(arrastre.y,raton.y)
            g.setColor(1,1,1,1)
            g.rectangle("line", x0, y0, x1-x0, y1-y0)
        end
        fp.print("HISTORIA - ARRASTRA EL RECUADRO", 70, 4, 1,1, 1,1)
        return
    end
    -- panel como el sandbox, foto apaisada arriba, letras blancas abajo
    g.setColor(0,0,0,1)
    g.rectangle("fill", 40, 20, 240, 200)
    g.setColor(1,0,0,1)
    g.rectangle("line", 40, 20, 240, 200)
    if C.captura then
        local w,h = 220, 220*C.captura:getHeight()/C.captura:getWidth()
        if h > 120 then h=120; w=120*C.captura:getWidth()/C.captura:getHeight() end
        g.setColor(1,1,1,1)
        g.draw(C.captura, 160-w/2, 30, 0, w/C.captura:getWidth(), h/C.captura:getHeight())
    end
    g.setColor(1,1,1,1)
    fp.print("MARTERED HISTORIAS", 105, 160, 1,1, 1,1)
    fp.print(C.texto .. "_", 55, 178, 1,1, 1,1)
    fp.print("ENTER GUARDAR   ESC SALIR", 85, 202, 1,1, 1,1)
end

return C
