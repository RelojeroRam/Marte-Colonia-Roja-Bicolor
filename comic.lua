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

-- boton cuadrado en el HUD, hueco libre entre energia y abono/soles
C.boton = {x=106, y=209, w=9, h=14}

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
    if my >= 188 and my <= 204 and C.fase ~= "recuadro" then
        if mx >= 55 and mx < 118 then C.guardar(); return true end
        if mx >= 120 and mx < 168 then C.lector=false; C.cerrar(); return true end
        if mx >= 178 and mx < 196 then
            if C.pagina and C.pagina > 1 then C.cargarPagina(C.pagina-1); C.fase="leer" end
            return true
        end
        if mx >= 196 and mx < 212 then
            if C.pagina and C.total and C.pagina < C.total then C.cargarPagina(C.pagina+1); C.fase="leer" end
            return true
        end
        if mx >= 212 and mx < 244 then C.fase="escribir"; return true end
        if mx >= 244 and mx < 278 then
            if C.lector and C.pagina then
                love.filesystem.remove("historia"..C.pagina..".png")
                love.filesystem.remove("historia"..C.pagina..".txt")
                -- renumerar las siguientes para que no quede hueco
                local n=C.pagina+1
                while love.filesystem.getInfo("historia"..n..".png") do
                    local img=love.filesystem.read("historia"..n..".png")
                    local txt=love.filesystem.read("historia"..n..".txt") or ""
                    love.filesystem.write("historia"..(n-1)..".png", img)
                    love.filesystem.write("historia"..(n-1)..".txt", txt)
                    love.filesystem.remove("historia"..n..".png")
                    love.filesystem.remove("historia"..n..".txt")
                    n=n+1
                end
                C.total=C.total-1
                if C.total<=0 then C.lector=false; C.cerrar()
                else C.cargarPagina(math.min(C.pagina,C.total)); C.fase="leer" end
            else
                C.texto=""; C.captura=nil; C.capturaData=nil; C.fase="recuadro"
            end
            return true
        end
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

function C.mousereleased(mx,my,boton,video)
    if not C.activo or C.fase ~= "recuadro" or not arrastre then return false end
    local x0,x1 = math.min(arrastre.x,mx), math.max(arrastre.x,mx)
    local y0,y1 = math.min(arrastre.y,my), math.max(arrastre.y,my)
    arrastre = nil
    if x1-x0 < 16 or y1-y0 < 16 then return true end
    -- captura cuadrada del recuadro, desde el canvas del mapa
    local rx0,ry0,rx1,ry1=x0,y0,x1,y1
    love.graphics.captureScreenshot(function(img)
        local esc = (video and video.scale) or img:getWidth()/320
        local ox = (video and video.offset_x) or 0
        local oy = (video and video.offset_y) or 0
        local wx0,wy0 = math.floor(ox+rx0*esc), math.floor(oy+ry0*esc)
        local wx1,wy1 = math.floor(ox+rx1*esc), math.floor(oy+ry1*esc)
        local cap = love.image.newImageData(wx1-wx0, wy1-wy0)
        cap:paste(img, 0, 0, wx0, wy0, wx1-wx0, wy1-wy0)
        C.capturaData = cap
        C.captura = love.graphics.newImage(cap)
        C.captura:setFilter("nearest","nearest")
    end)
    C.fase = "escribir"
    return true
end

function C.textinput(t)
    if C.activo and C.fase == "escribir" then
        if #C.texto < 176 then C.texto = C.texto .. t end
        return true
    end
    return false
end

function C.guardar()
    if not C.captura then return end
    local n = 1
    while love.filesystem.getInfo("historia"..n..".png") do n=n+1 end
    if C.capturaData then C.capturaData:encode("png", "historia"..n..".png") end
    love.filesystem.write("historia"..n..".txt", C.texto)
    C.cerrar()
end

function C.keypressed(k)
    if not C.activo then
        if k == "h" then C.abrir(); return true end
        if k == "l" then C.abrirLector(); return true end
        return false
    end
    if k == "escape" then C.lector=false; C.cerrar(); return true end
    if C.fase == "leer" then
        if k == "right" and C.pagina < C.total then C.cargarPagina(C.pagina+1) end
        if k == "left" and C.pagina > 1 then C.cargarPagina(C.pagina-1) end
        return true
    end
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
    love.graphics.setColor(0,0,0,1)
    love.graphics.rectangle("fill", b.x, b.y, b.w, b.h)
    love.graphics.setColor(1,1,1,1)
    love.graphics.rectangle("line", b.x+0.5, b.y+0.5, b.w-1, b.h-1)
    fp.print("H", b.x+3, b.y+4, 1,1, 1,1)
end

function C.dibujar()
    if not C.activo or not C.captura and C.fase=="escribir" then return end
    local g = love.graphics
    if C.fase == "recuadro" then
        if arrastre then
            local x0,x1 = math.min(arrastre.x,raton.x), math.max(arrastre.x,raton.x)
            local y0,y1 = math.min(arrastre.y,raton.y), math.max(arrastre.y,raton.y)
            g.setColor(0,0,0,1)
            g.rectangle("line", x0, y0, x1-x0, y1-y0)
        end
        fp.print("HISTORIA - ARRASTRA EL RECUADRO", 70, 4, 1,1, 1,1)
        return
    end
    -- panel como el sandbox, foto apaisada arriba, letras blancas abajo
    g.setColor(0,0,0,1)
    g.rectangle("fill", 40, 8, 240, 196)
    g.setColor(1,0,0,1)
    g.rectangle("line", 40, 8, 240, 196)
    if C.captura then
        local w,h = 220, 220*C.captura:getHeight()/C.captura:getWidth()
        if h > 110 then h=110; w=110*C.captura:getWidth()/C.captura:getHeight() end
        g.setColor(1,1,1,1)
        g.draw(C.captura, 160-w/2, 16, 0, w/C.captura:getWidth(), h/C.captura:getHeight())
    end
    -- texto en lineas de 38 caracteres, maximo 4
    local txt = C.texto .. "_"
    local lineas, actual = {}, ""
    for palabra in txt:gmatch("%S+") do
        if #actual + #palabra + 1 > 46 then
            lineas[#lineas+1]=actual; actual=palabra
        else
            actual = actual=="" and palabra or actual.." "..palabra
        end
    end
    lineas[#lineas+1]=actual
    for i=1,math.min(4,#lineas) do
        fp.print(lineas[i], 55, 138+(i-1)*12, 1,1, 1,1)
    end
    fp.print("ENTER GUARDAR   ESC SALIR", 60, 192, 1,1, 1,0)
    g.setColor(1,1,0,1)
    g.polygon("fill", 192,192, 192,200, 184,196)
    g.polygon("fill", 198,192, 198,200, 206,196)
    fp.print("EDITAR", 215, 192, 1,1, 1,0)
    fp.print("BORRAR", 245, 192, 1,1, 1,0)
end


-- LECTOR del album: tecla L, flechas pasan pagina, Esc sale
C.lector = false
C.pagina = 1
C.total = 0
function C.cargarPagina(n)
    C.pagina = n
    C.captura = nil
    if love.filesystem.getInfo("historia"..n..".png") then
        C.captura = love.graphics.newImage("historia"..n..".png")
        C.captura:setFilter("nearest","nearest")
    end
    C.texto = love.filesystem.read("historia"..n..".txt") or ""
end
function C.abrirLector()
    C.total = 0
    while love.filesystem.getInfo("historia"..(C.total+1)..".png") do C.total=C.total+1 end
    if C.total == 0 then return end
    C.lector = true
    C.activo = true
    C.fase = "leer"
    C.cargarPagina(1)
end
return C
