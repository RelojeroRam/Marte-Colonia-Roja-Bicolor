-- main.lua -- MARTE: COLONIA ROJA v2
-- Sin investigación, sin caminos, sin contador de oleadas, sin monedas.
-- Los bichos salen al azar de una oquedad a la derecha.
-- Recursos: piedra, metal, semillas, raciones y oxígeno.
-- Los astronautas duermen y comen DENTRO del módulo (tras la puerta).

local video = require "video"
local fp    = require "fuente_pixel"
local pausa = require "pausa"
local percusion = require "percusion"
local fx = require "fx"
local enemigos = require "enemigos"
local ranking = require "ranking"

-- ================= CONSTANTES =================
local T = 16
local COLS, FILAS = 20, 13
local MAPA_OY = 16
local HUD_ALTO = 16
local BARRA_ALTO = 16

local MODO_MENU, MODO_JUGAR, MODO_FIN = 1, 2, 4
local T_SUELO, T_ROCA, T_VETA, T_CRATER, T_CUEVA = 1, 2, 3, 4, 5

local PLAZA = { x0=0, y0=8, x1=5, y1=9 }
local PUERTA = { x = 26, y = MAPA_OY + 8*T + 6 }
local CUEVA_Y0, CUEVA_Y1 = 4, 8
local TITULO = "MARTE: COLONIA ROJA"
local DIRS = { {1,0}, {-1,0}, {0,1}, {0,-1} }

-- ritmo lento global
local RITMO = 0.6
local MARCAS_MAX = 5
-- ================= ESTADO =================
local estado = MODO_MENU
local motivoFin = "base"

local almacen = { piedra=20, metal=5, semillas=6, raciones=50, oxigeno=150 }
local CAP_O2, CAP_PIE, CAP_MET, CAP_RAC, CAP_SEM = 200, 200, 60, 99, 20

local base = { vida=150, vidaMax=150, nivel=1, radioOxigeno=42 }
local marcas = {}
local objetivo = nil   -- enemigo seleccionado con click
local avisoMarcas = false
local avisoEnergia = false
local astronautas, invernaderos, paneles, alienigenas = {}, {}, {}, {}
local proyectiles, particulas, flotantes = {}, {}, {}
local edificiosEnTile = {}

local tiempo, tiempoUI, shake, doorT, zzT = 0, 0, 0, 0, 0
local tormenta = {activa=false, t=0, dur=12, proxima=60+math.random()*90}
local timerSpawn = 35
local energiaF = 0
local grid, canvasMapa = {}, nil
local versionGrid = 0
local raton = { x=0, y=0 }
local modoConstruccion = nil
local selAstro = nil
local velocidadJuego = 1

local edificiosEnTile = {}
local nodosReclamados = {}   -- clave ty*COLS+tx -> astronauta dueño
-- ================= DEFINICIONES =================
local DEF_EDIFICIOS = {
    invernadero = { nombre="INVERNADERO", tecla="1", piedra=25, metal=10 },
    solar       = { nombre="PANEL SOLAR", tecla="2", piedra=15, metal=5 },
}
local ORDEN_EDIF = { "invernadero", "solar" }
local COSTE_AMPLIAR = { piedra=40, metal=20 }

local DEF_ALIENS = {
    corredor = { vida=14, vel=26, tam=4, danno=3, cad=1.0, color={0.30,0.34,0.22} },
    bruto    = { vida=55, vel=11, tam=7, danno=8, cad=1.6, color={0.34,0.20,0.26} },
}

local NOMBRES = { "ARTE", "NOVA", "KIRA", "JUNO", "RHEA", "SOL", "VESTA", "ORION", "LIBRA", "IRIS" }

-- ================= UTILIDADES =================
local function clamp(v,a,b) if v<a then return a elseif v>b then return b else return v end end
local function dist(x1,y1,x2,y2) local dx,dy=x2-x1,y2-y1 return math.sqrt(dx*dx+dy*dy) end
local function hash2(x,y) local n=math.sin(x*127.1+y*311.7)*43758.5453 return n-math.floor(n) end

-- barra bicolor: marco negro, interior rojo, el negro se retira
local function barra(x,y,w,h,frac)
    frac=clamp(frac,0,1)
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x-1,y-1,w+2,h+2)
    love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",x,y,w,h)
    local fw=math.floor(w*frac)
    if frac>0 and fw<1 then fw=1 end
    if fw>0 then
        love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x,y,fw,h)
    end
end

local function addParticula(x,y,vx,vy,vida,color,tam)
    particulas[#particulas+1]={x=x,y=y,vx=vx,vy=vy,vida=vida,vidaMax=vida,color=color,tam=tam or 1}
end

local function explosionParticulas(x,y,color,n,vel)
    for i=1,n do
        local a=math.random()*math.pi*2; local v=math.random()*vel
        addParticula(x,y,math.cos(a)*v,math.sin(a)*v,0.35+math.random()*0.35,color,math.random(1,2))
    end
end

local function flotanteEn(x,y,txt,color)
    flotantes[#flotantes+1]={x=x,y=y,txt=txt,color=color or {1,1,1},vida=1.4}
end
local function flotanteCentro(txt,color) flotanteEn(160,MAPA_OY+30,txt,color) end

local function updateFX(dt)
    for i=#particulas,1,-1 do
        local p=particulas[i]; p.vida=p.vida-dt
        if p.vida<=0 then table.remove(particulas,i)
        else p.x=p.x+p.vx*dt; p.y=p.y+p.vy*dt end
    end
    for i=#flotantes,1,-1 do
        local f=flotantes[i]; f.vida=f.vida-dt; f.y=f.y-10*dt
        if f.vida<=0 then table.remove(flotantes,i) end
    end
    shake=math.max(0,shake-dt*1.5)
    doorT=math.max(0,doorT-dt)
end

-- ================= AUDIO =================
local audio = { ok=false, sfx={} }
local function initAudio()
    pcall(function()
        local RATE=22050
        local function mk(dur,fn)
            local n=math.floor(RATE*dur)
            local data=love.sound.newSoundData(n,RATE,16,1)
            for i=0,n-1 do local t=i/RATE; data:setSample(i, fn(t)*(1-t/dur)*0.5) end
            return love.audio.newSource(data, "static")
        end
        local function seno(f0,f1) return function(t) return math.sin(2*math.pi*(f0+(f1-f0)*t)*t) end end
        local function sq(f0,f1) return function(t) return ((t*(f0+(f1-f0)*t))%1)<0.5 and 0.35 or -0.35 end end
        audio.sfx.construir=mk(0.18,seno(220,90))
        audio.sfx.disparo=mk(0.06,sq(900,600))
        audio.sfx.muerte=mk(0.22,sq(280,60))
        audio.sfx.base=mk(0.35,seno(160,110))
        audio.sfx.error=mk(0.15,sq(120,90))
        audio.sfx.mejora=mk(0.25,seno(400,900))
        audio.sfx.derrota=mk(0.9,seno(300,80))
        audio.sfx.alien=mk(0.3,function(t) return math.sin(2*math.pi*(400+300*math.sin(t*18))*t)*0.6 end)
        audio.ok=true
    end)
end
local function play(n,v)
    if not audio.ok then return end
    local s=audio.sfx[n] if not s then return end
    local ok,c=pcall(function() return s:clone() end)
    if ok and c then c:setVolume(v or 0.5); c:play() end
end

-- ================= MAPA =================
local function tileValido(tx,ty) return tx>=0 and tx<COLS and ty>=0 and ty<FILAS end
local function gridGet(tx,ty) return grid[ty+1][tx+1] end
local function gridSet(tx,ty,v) grid[ty+1][tx+1]=v end
local function enPlaza(tx,ty) return tx>=PLAZA.x0 and tx<=PLAZA.x1 and ty>=PLAZA.y0 and ty<=PLAZA.y1 end
local function edificioEn(tx,ty) return edificiosEnTile[ty+1] and edificiosEnTile[ty+1][tx+1] end

local function esSolido(tx,ty)
    if not tileValido(tx,ty) then return true end
    local g=gridGet(tx,ty)
    if g==T_ROCA or g==T_VETA or g==T_CUEVA then return true end
    if edificioEn(tx,ty) then return true end
    return false
end

local function esConstruible(tx,ty)
    if not tileValido(tx,ty) then return false end
    if tx>=COLS-2 then return false end          -- zona de la oquedad
    if gridGet(tx,ty)~=T_SUELO then return false end
    if enPlaza(tx,ty) then return false end
    if edificioEn(tx,ty) then return false end
    return true
end

-- conectividad: nunca sellar el mapa con un edificio
local function conectadoSin(bx,by)
    local total, reach = 0, 0
    for ty=0,FILAS-1 do for tx=0,COLS-1 do
        if not (tx==bx and ty==by) and not esSolido(tx,ty) then total=total+1 end
    end end
    local visto={}; local cola={{2,8}}
    visto[8*COLS+2]=true
    local head=1
    while head<=#cola do
        local c=cola[head]; head=head+1; reach=reach+1
        for _,d in ipairs(DIRS) do
            local nx,ny=c[1]+d[1],c[2]+d[2]; local k=ny*COLS+nx
            if tileValido(nx,ny) and not (nx==bx and ny==by) and not visto[k] and not esSolido(nx,ny) then
                visto[k]=true; cola[#cola+1]={nx,ny}
            end
        end
    end
    return reach>=total
end

-- BICOLOR paso 1: solo el suelo. Rojo ZX brillante, motas rojo normal,
-- cueva y puntos de mineral en negro. El resto del juego aun va en color.
local function dibujarTileBase(px,py,tipo,tx,ty)
    if tipo==T_CUEVA then
        love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",px,py,T,T)
        love.graphics.setColor(0.84,0,0,1)
        for i=0,3 do
            local h=hash2(tx*3+i,ty*5+i)
            love.graphics.rectangle("fill",px+math.floor(h*10),py+i*4,3,2)
        end
        return
    end
    -- suelo marciano: rojo ZX
    love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",px,py,T,T)
    for i=1,3 do
        local h=hash2(tx*13+i,ty*7+i*3); local h2=hash2(tx*5+i*11,ty*17+i)
        if h>0.5 then love.graphics.setColor(0.84,0,0,1)
        else love.graphics.setColor(0,0,0,1) end
        love.graphics.rectangle("fill",px+math.floor(h*13),py+math.floor(h2*13),2,1)
    end
    if tipo==T_ROCA then
        -- piedra: bloque macizo negro con motas rojas
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",px+5,py+9,6,3)
        love.graphics.rectangle("fill",px+6,py+8,4,1)
        love.graphics.rectangle("fill",px+6,py+12,4,1)
        love.graphics.rectangle("fill",px+4,py+10,1,1)
        love.graphics.rectangle("fill",px+11,py+10,1,1)
        love.graphics.setColor(1,0,0,1)
        love.graphics.rectangle("fill",px+7,py+10,1,1)
        love.graphics.rectangle("fill",px+9,py+11,1,1)
    elseif tipo==T_VETA then
        -- metal: tres cristales negros sobre una base
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",px+4,py+9,2,4)
        love.graphics.rectangle("fill",px+7,py+7,2,6)
        love.graphics.rectangle("fill",px+10,py+9,2,4)
        love.graphics.rectangle("fill",px+4,py+12,8,1)
        love.graphics.setColor(1,0,0,1)
        love.graphics.rectangle("fill",px+7,py+9,1,1)
        love.graphics.rectangle("fill",px+10,py+10,1,1)
    elseif enPlaza(tx,ty) then
        love.graphics.setColor(0,0,0,0.22); love.graphics.rectangle("fill",px,py,T,T)
    end
end

local function construirMapa()
    grid={}
    for ty=1,FILAS do grid[ty]={}; for tx=1,COLS do grid[ty][tx]=T_SUELO end end
    -- oquedad a la derecha
    for ty=CUEVA_Y0,CUEVA_Y1 do gridSet(COLS-1,ty,T_CUEVA) end
    -- rocas (piedra) y vetas (metal)
    for ty=0,FILAS-1 do for tx=0,COLS-1 do
        if gridGet(tx,ty)==T_SUELO and not enPlaza(tx,ty) and tx<COLS-2
           and dist(tx,ty,2,8)>3 then
            local h=hash2(tx*13,ty*17)
            if h>0.925 then gridSet(tx,ty,T_ROCA)
            elseif hash2(tx*29,ty*31)>0.965 then gridSet(tx,ty,T_VETA) end
        end
    end end
end

local function renderMapa()
    if not canvasMapa then canvasMapa=love.graphics.newCanvas(COLS*T,FILAS*T) end
    canvasMapa:setFilter("nearest","nearest")
    love.graphics.setCanvas(canvasMapa); love.graphics.origin(); love.graphics.clear(0,0,0,1)
    for ty=0,FILAS-1 do for tx=0,COLS-1 do
        dibujarTileBase(tx*T,ty*T,gridGet(tx,ty),tx,ty)
    end end
    love.graphics.setCanvas()
end

-- ================= ASTRONAUTAS =================
local function rasgosDe(a)
    local t={}
    if a.velM>1.1 then t[#t+1]="VELOZ" elseif a.velM<0.92 then t[#t+1]="LENTO" end
    if a.suenoNeed>1.15 then t[#t+1]="DORMILON" end
    if a.glotoneria>1.15 then t[#t+1]="GLOTON" end
    if a.torpeza>0.5 then t[#t+1]="TORPE" end
    if a.valentia>0.66 then t[#t+1]="VALIENTE" elseif a.valentia<0.33 then t[#t+1]="MIEDOSO" end
    if #t==0 then t[1]="CORRIENTE" end
    return table.concat(t,", ")
end

local function estadoTexto(a)
    if a.dentro then
        if a.motivo=="dormir" then return "DENTRO: DURMIENDO"
        elseif a.motivo=="comer" then return "DENTRO: COMIENDO"
        else return "DENTRO: REFUGIADO" end
    end
    if a.estado=="combatir" then return "COMBATIENDO" end
    if a.estado=="huir" then return "HUYENDO" end
    if a.tarea=="picarPiedra" then return "MINANDO PIEDRA" end
    if a.tarea=="picarMetal" then return "MINANDO METAL" end
    if a.tarea=="cultivar" then return "CULTIVANDO" end
    if a.tarea=="depositar" then return "LLEVANDO CARGA" end
    return "CAMINANDO"
end

local function crearAstronauta()
    local a={
        nombre=NOMBRES[math.random(#NOMBRES)]..math.random(1,9),
        x=PUERTA.x+math.random(-10,10), y=PUERTA.y+math.random(-6,6),
        vida=30, vidaMax=30,
        o2=100, o2Max=100,
        sueno=math.random(10,40), satisfaccion=70+math.random()*20,
        velM=0.85+math.random()*0.35,
        suenoNeed=0.8+math.random()*0.5,
        glotoneria=0.8+math.random()*0.5,
        torpeza=math.random(),
        valentia=math.random(),
        dentro=false, motivo=nil,
        estado="tarea", tarea="idle",
        carga={piedra=0,metal=0},
        txObj=nil, tyObj=nil, tAccion=0,
        cd=0, anim=math.random()*10, flash=0, stuckT=0,
        rangoDisparo=55, cadencia=0.9,
semilla=math.random(1,99999),
prefMetal=math.random(),
explorador=math.random(),
reposicion=0.7+math.random()*0.7,
    }
    a.vel=30*a.velM
    astronautas[#astronautas+1]=a
    return a
end

local function tileDe(x,y) return math.floor(x/T), math.floor((y-MAPA_OY)/T) end

local function enBase(a) return dist(a.x,a.y,PUERTA.x,PUERTA.y)<base.radioOxigeno end

-- moverRecto: línea recta con deslizamiento contra sólidos
local function moverRecto(c,x,y,dt)
    local dx,dy=x-c.x,y-c.y
    local d=math.sqrt(dx*dx+dy*dy)
    if d<0.5 then return true end
    local v=c.vel*dt
    local nx=c.x+dx/d*v; local ny=c.y+dy/d*v
    local mx,my=c.x,c.y
    if not esSolido(math.floor(nx/T),math.floor((c.y-MAPA_OY)/T)) then mx=nx end
    if not esSolido(math.floor(mx/T),math.floor((ny-MAPA_OY)/T)) then my=ny end
    if mx==c.x and my==c.y then
        local s=math.max(1,v)
        local opts={{nx,c.y-s},{nx,c.y+s},{c.x-s,ny},{c.x+s,ny}}
        for _,o in ipairs(opts) do
            if not esSolido(math.floor(o[1]/T),math.floor((o[2]-MAPA_OY)/T)) then mx,my=o[1],o[2] break end
        end
    end
    c.x,c.y=mx,my
    c.anim=c.anim+dt*6
    return dist(c.x,c.y,x,y)<2
end

local function adyacenteLibre(tx,ty,c)
    local mejor,mejorD=nil,math.huge
    for _,d in ipairs(DIRS) do
        local nx,ny=tx+d[1],ty+d[2]
        if not esSolido(nx,ny) then
            local dd=dist(c.x,c.y,nx*T+8,MAPA_OY+ny*T+8)
            if dd<mejorD then mejorD=dd; mejor={tx=nx,ty=ny} end
        end
    end
    return mejor
end

local function entrarModulo(a,motivo)
    a.dentro=true; a.motivo=motivo; a.x=PUERTA.x; a.y=PUERTA.y
    doorT=0.5
end

local function salirModulo(a)
    a.dentro=false; a.motivo=nil
    a.x=PUERTA.x+math.random(-6,6); a.y=PUERTA.y+math.random(-4,4)
    a.estado="tarea"; a.tarea="idle"
    doorT=0.5
end

local function buscarNodo(a, quierePiedra)
    local mejor, mejorCoste = nil, math.huge
    for ty=0,FILAS-1 do for tx=0,COLS-1 do
        local g=gridGet(tx,ty)
        if (quierePiedra and g==T_ROCA) or (not quierePiedra and g==T_VETA) then
            local k=ty*COLS+tx
            local dueno=nodosReclamados[k]
            if dueno==nil or dueno==a then
                local d=dist(a.x,a.y,tx*T+8,MAPA_OY+ty*T+8)
                -- personalidad: cada uno "valora" los nodos de forma distinta
                local gusto=hash2(tx*31+a.semilla, ty*57+a.semilla)
                local coste=d*(0.6+0.8*(1-a.explorador)) - gusto*30
                if coste<mejorCoste then mejorCoste=coste; mejor={tx=tx,ty=ty,tipo=g} end
            end
        end
    end end
    return mejor
end

local function liberarNodo(a)
    if a.txObj then
        nodosReclamados[a.tyObj*COLS+a.txObj]=nil
        a.txObj,a.tyObj=nil,nil
    end
end

-- ================= MARCAS DE TRABAJO =================
local function marcaEn(tx,ty)
    for i,m in ipairs(marcas) do
        if m.tx==tx and m.ty==ty then return i end
    end
    return nil
end

local function quitarMarca(i)
    local m=marcas[i]
    for _,a in ipairs(astronautas) do
        if a.txObj==m.tx and a.tyObj==m.ty then
            a.tarea="idle"; a.txObj,a.tyObj=nil,nil; a.tAccion=0
        end
    end
    table.remove(marcas,i)
end

local function esCultivo(tx,ty)
    local e=edificioEn(tx,ty)
    return e and e.tipo=="invernadero"
end

local function alternarMarca(tx,ty)
    local g=gridGet(tx,ty)
    if g~=T_ROCA and g~=T_VETA and not esCultivo(tx,ty) then return end
    local i=marcaEn(tx,ty)
    if i then
        quitarMarca(i); play("construir",0.25)
    else
        if #marcas>=MARCAS_MAX then
            flotanteCentro("MAXIMO "..MARCAS_MAX.." MARCAS",{1,0.5,0.3})
            play("error",0.4); return
        end
        marcas[#marcas+1]={tx=tx,ty=ty,dueno=nil}
        play("construir",0.35)
    end
end

local function cancelarMarcas()
    for i=#marcas,1,-1 do quitarMarca(i) end
    flotanteCentro("MARCAS CANCELADAS",{1,0.9,0.4})
end

-- quita marcas cuyo nodo ya desapareció (agotado)
local function limpiarMarcas()
    for i=#marcas,1,-1 do
        local m=marcas[i]
        local g=gridGet(m.tx,m.ty)
        if g~=T_ROCA and g~=T_VETA and not esCultivo(m.tx,m.ty) then quitarMarca(i) end
    end
end

local function liberarMarcasDe(a)
    for _,m in ipairs(marcas) do
        if m.dueno==a then m.dueno=nil end
    end
end

local function decidirTrabajo(a)
    liberarMarcasDe(a)
    local mejor,mejorD=nil,math.huge
    for _,m in ipairs(marcas) do
        if m.dueno==nil then
            local d=dist(a.x,a.y,m.tx*T+8,MAPA_OY+m.ty*T+8)
            if d<mejorD then mejorD=d; mejor=m end
        end
    end
    if mejor then
        local g=gridGet(mejor.tx,mejor.ty)
        if esCultivo(mejor.tx,mejor.ty) then a.tarea="cultivar"
        else a.tarea = (g==T_ROCA) and "picarPiedra" or "picarMetal" end
        a.txObj,a.tyObj=mejor.tx,mejor.ty
        a.tAccion=0
        mejor.dueno=a          -- una marca = un astronauta asignado
    else
        a.tarea="idle"
    end
end
local function actualizarDentro(a,dt)
    if a.motivo=="dormir" then
        a.sueno=a.sueno-4*dt
        a.satisfaccion=math.min(100,a.satisfaccion+0.5*dt)
        if a.sueno<=15 then salirModulo(a) end
    elseif a.motivo=="comer" then
        if almacen.raciones>0.1 then
            a.satisfaccion=math.min(100,a.satisfaccion+4*dt)
            almacen.raciones=math.max(0,almacen.raciones-0.25*dt*a.glotoneria)
        end
        if a.satisfaccion>=90 or almacen.raciones<=0.05 then salirModulo(a) end
    elseif a.motivo=="reponer" then
        if almacen.oxigeno>0.5 and a.o2<a.o2Max then
            local q=math.min(10*a.reposicion*dt,almacen.oxigeno,a.o2Max-a.o2)
            almacen.oxigeno=almacen.oxigeno-q; a.o2=a.o2+q
        end
        a.vida=math.min(a.vidaMax,a.vida+0.9*a.reposicion*dt)
        if a.o2>=a.o2Max-1 and a.vida>=a.vidaMax-0.5 then salirModulo(a) end
    elseif a.motivo=="refugio" then
        local peligro=false
        for _,e in ipairs(alienigenas) do
            if not e.muerto and dist(e.x,e.y,PUERTA.x,PUERTA.y)<70 then peligro=true break end
        end
        if not peligro then salirModulo(a) end
    end
    -- dentro no gasta tanque; el soporte vital corre por cuenta de la base
end

local function actualizarAstronauta(a,dt)
    a.cd=math.max(0,a.cd-dt)
    a.flash=math.max(0,a.flash-dt)

    if a.dentro then actualizarDentro(a,dt); return end

    -- necesidades crecientes
    a.sueno=math.min(100,a.sueno+dt*(100/260)*a.suenoNeed)
    a.satisfaccion=math.max(0,a.satisfaccion-dt*(100/300)*a.glotoneria)
    if a.satisfaccion<=0 then a.vida=a.vida-0.4*dt end
 if a.sueno >= 95-a.suenoNeed*15 then entrarModulo(a,"dormir"); return end
 if a.satisfaccion <= 50-a.glotoneria*15 and almacen.raciones>0.5 then entrarModulo(a,"comer"); return end
    -- oxígeno personal: fuera de la nave siempre baja;
    -- solo se repone dentro, cada uno a su tasa
    a.o2=math.max(0,a.o2-0.45*dt)
    if a.o2<=0 then a.vida=a.vida-2*dt end
    if a.o2<28 or a.vida<a.vidaMax*0.4 then entrarModulo(a,"reponer"); return end

    -- ¿entrar a dormir o comer?
    if a.sueno>=85 then entrarModulo(a,"dormir"); return end
    if a.satisfaccion<=35 and almacen.raciones>0.5 then entrarModulo(a,"comer"); return end

    -- alienígena cerca: combatir o huir según valentía
    local enemigo,nilD=nil,70
    for _,e in ipairs(alienigenas) do
        if not e.muerto then
            local d=dist(a.x,a.y,e.x,e.y)
            if d<nilD then nilD=d; enemigo=e end
        end
    end
    if objetivo and not objetivo.muerto then enemigo=objetivo end
    if enemigo then
        -- decision organica: cada 0,8 s se tira contra su porcentaje de valentia
        a.tDecide=(a.tDecide or 0)-dt
        if a.tDecide<=0 or not a.accion then
            a.tDecide=0.8
            local r=math.random()
            if r<a.valentia then a.accion="atacar"
            elseif r<a.valentia+(1-a.valentia)*0.6 then a.accion="dudar"
            else a.accion="huir" end
        end
        if a.accion=="atacar" or a.accion=="dudar" then
            a.estado="combatir"
            local dx,dy=enemigo.x-a.x,enemigo.y-a.y
            local d=math.sqrt(dx*dx+dy*dy)
            if a.accion=="atacar" and d>a.rangoDisparo then moverRecto(a,enemigo.x,enemigo.y,dt)
            elseif d<22 then moverRecto(a,a.x-dx,a.y-dy,dt) end
            if d<=a.rangoDisparo and a.cd<=0 then
                a.cd=a.cadencia
                local ux,uy=enemigo.x,enemigo.y
                if math.random()<a.torpeza*0.4 then   -- torpeza: fallo de puntería
                    ux,uy=ux+math.random(-12,12),uy+math.random(-12,12)
                end
                proyectiles[#proyectiles+1]={x=a.x,y=a.y-4,obj=enemigo,ux=ux,uy=uy,
                    vel=200,danno=4,angulo=0,vida=2}
                play("disparo",0.2)
            end
            return
        else
            a.estado="huir"
            if dist(a.x,a.y,PUERTA.x,PUERTA.y)<6 then entrarModulo(a,"refugio"); return end
            moverRecto(a,PUERTA.x,PUERTA.y,dt)
            return
        end
    elseif a.estado~="tarea" then
        a.estado="tarea"; a.tarea="idle"
    end

    -- fatiga: trabaja peor si está cansado o miserable
    local labor=1
    if a.sueno>75 or a.satisfaccion<25 then labor=0.6 end

    -- tareas
    if a.tarea=="idle" then
        decidirTrabajo(a)
        if a.tarea~="idle" then return end
        -- paseo: sin marcas libres, deambula cerca del modulo
        a.tEspera=(a.tEspera or 0)-dt
        if a.px and moverRecto(a,a.px,a.py,dt*0.5) then a.px=nil; a.tEspera=1+math.random()*2.5 end
        if not a.px and a.tEspera<=0 then
            for _=1,12 do
                local tx,ty=math.random(0,COLS-1),math.random(0,FILAS-1)
                local x,y=tx*T+8,MAPA_OY+ty*T+8
                if not esSolido(tx,ty) and dist(x,y,PUERTA.x,PUERTA.y)<base.radioOxigeno*0.9 then
                    a.px,a.py=x,y; break
                end
            end
        end
        return
    end

    if a.tarea=="picarPiedra" or a.tarea=="picarMetal" then
        local g=gridGet(a.txObj,a.tyObj)
        local esPiedra=(a.tarea=="picarPiedra")
        if (esPiedra and g~=T_ROCA) or (not esPiedra and g~=T_VETA) then
            a.tarea="idle"; return
        end
        local lleno=(esPiedra and a.carga.piedra>=12) or (not esPiedra and a.carga.metal>=6)
        if lleno then a.tarea="depositar"; return end
        local adj=adyacenteLibre(a.txObj,a.tyObj,a)
        if not adj then a.tarea="idle"; return end
        if moverRecto(a,adj.tx*T+8,MAPA_OY+adj.ty*T+8,dt) then
            a.tAccion=a.tAccion+dt*labor
            local ciclo=esPiedra and 2.2 or 2.6
            if a.tAccion>=ciclo then
                a.tAccion=0
                if math.random()<a.torpeza*0.3 then
                    explosionParticulas(a.txObj*T+8,MAPA_OY+a.tyObj*T+8,{0.6,0.5,0.4},3,20)
                else
                    if esPiedra then
                        a.carga.piedra=a.carga.piedra+3
                        explosionParticulas(a.txObj*T+8,MAPA_OY+a.tyObj*T+8,{0.62,0.58,0.55},3,20)
                        a.nodosHP=(a.nodosHP or 0)+1
                        if a.nodosHP>=3 then
                            a.nodosHP=0; gridSet(a.txObj,a.tyObj,T_SUELO)
nodosReclamados[a.tyObj*COLS+a.txObj]=nil
                            versionGrid=versionGrid+1; renderMapa()
                        end
                    else
                        a.carga.metal=a.carga.metal+1
                        explosionParticulas(a.txObj*T+8,MAPA_OY+a.tyObj*T+8,{0.95,0.85,0.5},3,20)
                        a.nodosHP=(a.nodosHP or 0)+1
                        if a.nodosHP>=4 then
                            a.nodosHP=0; gridSet(a.txObj,a.tyObj,T_SUELO)
nodosReclamados[a.tyObj*COLS+a.txObj]=nil
                            versionGrid=versionGrid+1; renderMapa()
                        end
                    end
                end
            end
        end
        return
    end

    if a.tarea=="cultivar" then
        local iv=edificioEn(a.txObj,a.tyObj)
        if not iv or iv.tipo~="invernadero" then a.tarea="idle"; return end
        local adj=adyacenteLibre(a.txObj,a.tyObj,a)
        if not adj then a.tarea="idle"; return end
        if moverRecto(a,adj.tx*T+8,MAPA_OY+adj.ty*T+8,dt) then
            a.tAccion=a.tAccion+dt*labor
            if a.tAccion>=3 then
                a.tAccion=0
                for i=1,4 do
                    local sl=iv.slots[i]
                    if sl and sl.etapa<2 then
                        sl.t=sl.t+10
                        explosionParticulas(iv.x,iv.y,{0.45,0.85,0.45},3,16)
                        break
                    elseif sl and sl.etapa==2 then
                        sl.etapa=1; sl.t=40
                        almacen.raciones=math.min(CAP_RAC,almacen.raciones+2)
                        if math.random()<0.4 and almacen.semillas<CAP_SEM then
                            almacen.semillas=almacen.semillas+1
                        end
                        flotanteEn(iv.x,iv.y-8,"COSECHA +2",{0.55,0.95,0.55})
                        explosionParticulas(iv.x,iv.y,{0.6,0.95,0.5},5,22)
                        break
                    end
                end
            end
        end
        return
    end


    if a.tarea=="depositar" then
        if moverRecto(a,PUERTA.x,PUERTA.y,dt) or dist(a.x,a.y,PUERTA.x,PUERTA.y)<20 then
            almacen.piedra=math.min(CAP_PIE,almacen.piedra+a.carga.piedra)
            almacen.metal=math.min(CAP_MET,almacen.metal+a.carga.metal)
            a.carga.piedra=0; a.carga.metal=0
            a.tarea="idle"
        end
        return
    end
end

-- ================= ENERGÍA Y PLANTAS =================
local function actualizarEnergia()
    local prod=#paneles*3
    local cons=2+2*#invernaderos
    energiaF = cons>0 and math.min(1,prod/cons) or 1
    if energiaF<=0 and not avisoEnergia then
        avisoEnergia=true
        flotanteCentro("SIN ENERGIA: DESPLIEGA PANELES",{1,0.5,0.3})
    elseif energiaF>0 then avisoEnergia=false end
end

local function actualizarPlantas(dt)
    local f=energiaF
    for _,iv in ipairs(invernaderos) do
        for i=1,4 do
            local s=iv.slots[i]
            if not s and almacen.semillas>0 then
                almacen.semillas=almacen.semillas-1
                iv.slots[i]={etapa=0,t=0,tSem=0}
                explosionParticulas(iv.x,iv.y,{0.4,0.8,0.4},4,20)
            end
            s=iv.slots[i]
            if s then
                if s.etapa<2 then
                    s.t=s.t+dt*f
                    if s.etapa==0 and s.t>=40 then s.etapa=1
                    elseif s.etapa==1 and s.t>=100 then
                        s.etapa=2
                        flotanteEn(iv.x,iv.y-8,"PLANTA CRECIDA",{0.5,0.9,0.5})
                    end
                else
                    almacen.oxigeno=math.min(CAP_O2,almacen.oxigeno+0.3*dt*f)
                    almacen.raciones=math.min(CAP_RAC,almacen.raciones+0.04*dt*f)
                    s.tSem=s.tSem+dt*f
                    if s.tSem>=150 then
                        s.tSem=0
                        if almacen.semillas<CAP_SEM then
                            almacen.semillas=almacen.semillas+1
                            flotanteEn(iv.x,iv.y-8,"+1 SEMILLA",{0.6,0.9,0.6})
                        end
                    end
                end
            end
        end
    end
end
-- ================= EDIFICIOS =================
local function gastar(def)
    if almacen.piedra<def.piedra or almacen.metal<def.metal then return false end
    almacen.piedra=almacen.piedra-def.piedra
    almacen.metal=almacen.metal-def.metal
    return true
end

local function colocarEdificio(tx,ty,tipo)
    local def=DEF_EDIFICIOS[tipo]
    if not def then return end
    if not esConstruible(tx,ty) or not conectadoSin(tx,ty) then play("error",0.4); return end
    if not gastar(def) then play("error",0.4); flotanteEn(tx*T+8,MAPA_OY+ty*T-4,"FALTAN RECURSOS",{1,0.4,0.3}); return end
    local e={tipo=tipo,tx=tx,ty=ty,x=tx*T+T/2,y=MAPA_OY+ty*T+T/2,slots={}}
    if tipo=="invernadero" then invernaderos[#invernaderos+1]=e
    else paneles[#paneles+1]=e end
    edificiosEnTile[ty+1][tx+1]=e
    versionGrid=versionGrid+1
    play("construir",0.5)
    explosionParticulas(e.x,e.y,{0.8,0.7,0.5},8,40)
end

local function intentarAmpliar()
    if base.nivel>=3 then play("error",0.4); flotanteCentro("MODULO AL MAXIMO",{1,0.4,0.3}); return end
    if not gastar(COSTE_AMPLIAR) then play("error",0.4); flotanteCentro("FALTAN RECURSOS",{1,0.4,0.3}); return end
    base.nivel=base.nivel+1
    base.vidaMax=base.vidaMax+40; base.vida=base.vidaMax
    base.radioOxigeno=base.radioOxigeno+14
    CAP_O2=CAP_O2+60
    play("mejora",0.7)
    flotanteCentro("MODULO AMPLIADO NIVEL "..base.nivel,{0.8,0.9,1})
end

-- ================= ALIENÍGENAS (insectoides) =================
local function actualizarAliens(dt)
    -- aparición aleatoria por la oquedad (generador en enemigos.lua)
    local yc=MAPA_OY+((CUEVA_Y0+CUEVA_Y1)/2)*T+8
    local nuevo=enemigos.update(dt,tiempo,COLS*T-8,yc)
    if nuevo then alienigenas[#alienigenas+1]=nuevo; play("alien",0.35) end

    for i=#alienigenas,1,-1 do
        local e=alienigenas[i]
        if e.muerto then table.remove(alienigenas,i)
        else
            e.flash=math.max(0,e.flash-dt)
            e.anim=e.anim+dt*(e.vel/8)
            e.cd=math.max(0,e.cd-dt)
            -- objetivo: astronauta exterior cercano o la puerta del módulo
            local tgt,nilD=nil,90
            for _,a in ipairs(astronautas) do
                if not a.dentro then
                    local d=dist(e.x,e.y,a.x,a.y)
                    if d<nilD then nilD=d; tgt=a end
                end
            end
            local tx,ty
            if tgt then tx,ty=tgt.x,tgt.y else tx,ty=PUERTA.x,PUERTA.y end
            local dx,dy=tx-e.x,ty-e.y
            local d=math.sqrt(dx*dx+dy*dy)
            if d>0.5 then e.dir=dx>0 and 1 or -1 end

            if tgt and d<e.tam+5 then
                if e.cd<=0 then
                    e.cd=e.cad
                    tgt.vida=tgt.vida-e.danno; tgt.flash=0.15
                    explosionParticulas(tgt.x,tgt.y,{1,0.4,0.3},3,25)
                end
            elseif not tgt and d<18 then
                if e.cd<=0 then
                    e.cd=e.cad
                    base.vida=base.vida-e.danno
                    play("base",0.6); shake=math.max(shake,0.3)
                    flotanteEn(PUERTA.x,PUERTA.y-14,"-"..e.danno,{1,0.3,0.3})
                    if base.vida<=0 then
                        base.vida=0; estado=MODO_FIN; motivoFin="base"
                        play("derrota",0.8); return
                    end
                end
            else
                -- los bichos trepan por todo: ignoran sólidos
                e.x=e.x+dx/d*e.vel*dt
                e.y=e.y+dy/d*e.vel*dt
            end
        end
    end
end

-- ================= PROYECTILES =================
local function actualizarProyectiles(dt)
    for i=#proyectiles,1,-1 do
        local p=proyectiles[i]; p.vida=p.vida-dt
        if p.vida<=0 then table.remove(proyectiles,i)
        else
            local tx,ty
            if p.obj and not p.obj.muerto then tx,ty=p.obj.x,p.obj.y; p.ux,p.uy=tx,ty
            else tx,ty=p.ux,p.uy end
            local dx,dy=tx-p.x,ty-p.y
            local d=math.sqrt(dx*dx+dy*dy)
            local paso=p.vel*dt
            p.angulo=math.atan2(dy,dx)
            if d<=paso+2 then
                if p.obj and not p.obj.muerto then
                    p.obj.vida=p.obj.vida-p.danno; p.obj.flash=0.12
                    if p.obj.vida<=0 then
                        p.obj.muerto=true
                        explosionParticulas(p.obj.x,p.obj.y,p.obj.color,10,50)
                        play("muerte",0.4)
                    end
                end
                explosionParticulas(tx,ty,{1,0.9,0.6},3,30)
                table.remove(proyectiles,i)
            else
                p.x=p.x+dx/d*paso; p.y=p.y+dy/d*paso
            end
        end
    end
end

-- ================= UPDATE MUNDO =================
local function actualizarTormenta(dt)
    if tormenta.activa then
        tormenta.t=tormenta.t-dt
        if tormenta.t<=0 then
            tormenta.activa=false
            tormenta.proxima=45+math.random()*150
            -- la tormenta deja rocas y minerales: mas larga, mas deja
            local meta=math.floor(2+tormenta.dur*0.45)
            local puestos=0
            for intento=1,90 do
                if puestos>=meta then break end
                local tx=math.random(0,COLS-3)
                local ty=math.random(0,FILAS-1)
                if gridGet(tx,ty)==T_SUELO and not enPlaza(tx,ty) and not edificioEn(tx,ty) then
                    gridSet(tx,ty,math.random()<0.65 and T_ROCA or T_VETA)
                    puestos=puestos+1
                end
            end
            versionGrid=versionGrid+1; renderMapa()
            flotanteCentro("LA TORMENTA DEJA ROCAS Y MINERALES",{1,0.85,0.5})
        end
    else
        tormenta.proxima=tormenta.proxima-dt
        if tormenta.proxima<=0 then
            tormenta.activa=true
            tormenta.dur=6+math.random()*16
            tormenta.t=tormenta.dur
            flotanteCentro("TORMENTA DE ARENA",{1,0.7,0.4})
        end
    end
end

local function updateMundo(dt)
    tiempo=tiempo+dt
    actualizarEnergia()
    actualizarPlantas(dt)
    actualizarTormenta(dt)
    limpiarMarcas()
    if #marcas==0 and not avisoMarcas and tiempo>8 then
        avisoMarcas=true
        flotanteCentro("MARCA ROCAS O VETAS CON CLICK",{1,0.9,0.4})
    elseif #marcas>0 then avisoMarcas=false end

    -- soporte vital de la base
    almacen.oxigeno=math.max(0,almacen.oxigeno-#astronautas*0.22*dt)
    if almacen.oxigeno<=0 then
        for _,a in ipairs(astronautas) do
            if a.dentro or a.o2<=0 then a.vida=a.vida-1*dt end
        end
    end

    for _,a in ipairs(astronautas) do actualizarAstronauta(a,dt) end
 -- separación: evita que se apilen en el mismo tile
 for i=1,#astronautas do
     local a=astronautas[i]
     if not a.dentro then
         for j=i+1,#astronautas do
             local b=astronautas[j]
             if not b.dentro then
                 local dx,dy=b.x-a.x,b.y-a.y
                 local d2=dx*dx+dy*dy
                 if d2<64 then
                     local d=math.sqrt(d2)
                     if d<0.001 then dx,dy=1,0; d=1 end
                     local ux,uy=dx/d,dy/d
                     local e=(8-d)*0.35
                     local nax,nay=a.x-ux*e,a.y-uy*e
                     local nbx,nby=b.x+ux*e,b.y+uy*e
                     if not esSolido(math.floor(nax/T),math.floor((nay-MAPA_OY)/T)) then a.x,a.y=nax,nay end
                     if not esSolido(math.floor(nbx/T),math.floor((nby-MAPA_OY)/T)) then b.x,b.y=nbx,nby end
                 end
             end
         end
     end
 end
    -- bajas y limpieza de selección
    for i=#astronautas,1,-1 do
        local a=astronautas[i]
        if a.vida<=0 then
            if not a.dentro then
                explosionParticulas(a.x,a.y,{0.9,0.9,0.95},10,50)
                flotanteEn(a.x,a.y-8,"PERDIDO "..a.nombre,{1,0.4,0.3})
            else
                flotanteEn(PUERTA.x,PUERTA.y-14,"PERDIDO "..a.nombre,{1,0.4,0.3})
            end
            if selAstro==a then selAstro=nil end
liberarNodo(a)
         liberarMarcasDe(a)
            table.remove(astronautas,i)
        end
    end

    actualizarAliens(dt)
    if estado~=MODO_JUGAR then return end
    actualizarProyectiles(dt)

    -- Zz de los que duermen dentro
    zzT=zzT-dt
    if zzT<=0 then
        for _,a in ipairs(astronautas) do
            if a.dentro and a.motivo=="dormir" then
                zzT=2.5
                flotanteEn(PUERTA.x+6,PUERTA.y-16,"Zz",{0.6,0.6,0.9})
                break
            end
        end
        if zzT>0 then zzT=2.5 end
    end

    updateFX(dt)

    if #astronautas==0 then
        estado=MODO_FIN; motivoFin="tripulacion"; play("derrota",0.8)
    end
end

-- ================= NUEVO JUEGO =================
local function nuevoJuego()
    math.randomseed(os.time())
    construirMapa(); renderMapa()
    almacen={piedra=20,metal=5,semillas=6,raciones=50,oxigeno=150}
    CAP_O2=200
    base={vida=150,vidaMax=150,nivel=1,radioOxigeno=42}
    astronautas,invernaderos,paneles,alienigenas={},{},{},{}
    proyectiles,particulas,flotantes={},{},{}
    edificiosEnTile={}
nodosReclamados={}
    for ty=1,FILAS do edificiosEnTile[ty]={} end
    for i=1,5 do crearAstronauta() end
    -- invernadero inicial con 2 plantas criadas
    local iv={tipo="invernadero",tx=4,ty=7,x=4*T+8,y=MAPA_OY+7*T+8,
              slots={{etapa=2,t=0,tSem=60},{etapa=2,t=0,tSem=100},nil,nil}}
    invernaderos[#invernaderos+1]=iv
    edificiosEnTile[8][5]=iv
    tiempo,shake,doorT,zzT=0,0,0,0
    enemigos.reset()
    modoConstruccion=nil; selAstro=nil; velocidadJuego=1
    avisoEnergia=false
    versionGrid=versionGrid+1
    motivoFin="base"
    estado=MODO_JUGAR
marcas = {}
avisoMarcas = false
end

-- ================= SPRITES =================
-- BICOLOR paso 4: nave y edificios en silueta negra con detalles rojos
local function dibujarModulo()
    local x,y=PUERTA.x-24, MAPA_OY+5*T
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x+8,y+16,32,28)
    love.graphics.rectangle("fill",x+4,y+40,6,6); love.graphics.rectangle("fill",x+38,y+40,6,6)
    love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",x+10,y+18,28,1)
    love.graphics.rectangle("fill",x+8,y+36,32,1)
    love.graphics.setColor(0,0,0,1); love.graphics.circle("fill",x+24,y+16,10)
    love.graphics.setColor(1,0,0,1); love.graphics.circle("fill",x+21,y+13,2)
    love.graphics.rectangle("fill",x+15,y+16,18,1)
    -- puerta: roja si hay movimiento dentro/fuera, marco rojo si cerrada
    if doorT>0 then
        love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",x+20,y+30,8,14)
    else
        love.graphics.setColor(1,0,0,1); love.graphics.rectangle("line",x+20.5,y+30.5,7,13)
        love.graphics.rectangle("fill",x+23,y+30,1,14)
    end
    for i=1,base.nivel-1 do
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",x+8-i*6,y+20,5,20)
        love.graphics.setColor(1,0,0,1)
        love.graphics.rectangle("fill",x+8-i*6,y+22,5,1)
    end
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x+24,y+2,1,8)
    local ond=math.floor(tiempoUI*4)%2
    love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",x+25,y+2+ond,3,2)
    if base.vida<base.vidaMax then barra(x+4,y-6,40,3,base.vida/base.vidaMax) end
end

local function dibujarInvernadero(iv)
    local px,py=iv.tx*T,MAPA_OY+iv.ty*T
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",px+1,py+2,14,13)
    love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",px+2,py+6,12,8)
    love.graphics.rectangle("fill",px+2,py+3,12,2)
    local pos={{4,8},{9,8},{4,12},{9,12}}
    for i=1,4 do
        local s=iv.slots[i]
        if s then
            local sx,sy=px+pos[i][1],py+pos[i][2]-3
            if s.etapa==0 then
                love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",sx+1,sy+2,1,1)
            elseif s.etapa==1 then
                love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",sx+1,sy,1,3)
                love.graphics.rectangle("fill",sx,sy+1,1,1); love.graphics.rectangle("fill",sx+2,sy+1,1,1)
            else
                love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",sx,sy-1,3,4)
                love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",sx+1,sy-2,1,2)
            end
        end
    end
end

local function dibujarPanel(p)
    local px,py=p.tx*T,MAPA_OY+p.ty*T
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",px+6,py+9,4,5)
    love.graphics.rectangle("fill",px+2,py+3,12,6)
    love.graphics.setColor(1,0,0,1)
    for i=0,2 do love.graphics.rectangle("fill",px+5+i*3,py+3,1,6) end
    love.graphics.rectangle("fill",px+2,py+6,12,1)
    local b=math.floor(tiempoUI*2)%4
    love.graphics.rectangle("fill",px+3+b*3,py+4,1,4)
end

-- BICOLOR paso 2: colono en silueta negra con visor rojo,
-- cuadrados de seleccion en negro.
-- medidor bicolor: marco negro, interior rojo del suelo,
-- y el relleno negro se retira conforme baja el valor
local function medidor(x,y,frac)
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x-4,y,9,3)
    love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",x-3,y+1,7,1)
    local w=math.floor(7*clamp(frac,0,1))
    if frac>0 and w<1 then w=1 end
    if w>0 then
        love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x-3,y+1,w,1)
    end
end

local function dibujarAstronauta(a)
    local x,y=math.floor(a.x),math.floor(a.y)
    local paso=math.floor(a.anim*4)%2
    love.graphics.setColor(0,0,0,0.25); love.graphics.rectangle("fill",x-2,y+4,5,1)
    love.graphics.setColor(0,0,0,1)
    if paso==0 then
        love.graphics.rectangle("fill",x-2,y+2,1,2); love.graphics.rectangle("fill",x+1,y+1,1,2)
    else
        love.graphics.rectangle("fill",x-2,y+1,1,2); love.graphics.rectangle("fill",x+1,y+2,1,2)
    end
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x-2,y-1,5,4)
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x-1,y-4,3,3)
    love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",x-1,y-3,3,1)
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x-3,y-2,1,3)
    if a.flash>0 then
        love.graphics.setColor(1,0,0,0.6); love.graphics.rectangle("fill",x-2,y-4,5,8)
    end
    if a.o2<a.o2Max then medidor(x,y-9,a.o2/a.o2Max) end
    if a.vida<a.vidaMax then medidor(x,y-13,a.vida/a.vidaMax) end
    if a.carga.piedra>0 then
        love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x-2,y-6,2,1)
    elseif a.carga.metal>0 then
        love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x-2,y-6,2,1)
    end
    if selAstro==a then
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",x-4,y+5,2,1); love.graphics.rectangle("fill",x+3,y+5,2,1)
        love.graphics.rectangle("fill",x-4,y-15,2,1); love.graphics.rectangle("fill",x+3,y-15,2,1)
    end
end

-- insectoide: gateo trípode, antenas y balanceo
local function dibujarAlien(e)
    local bob=math.sin(e.anim*2)*0.7
    local x,y=math.floor(e.x),math.floor(e.y+bob)
    local s=e.tam
    local c={e.color[1],e.color[2],e.color[3]}
    if e.flash>0 then c={1,1,1} end
    local dir=e.dir or -1
    love.graphics.setColor(0,0,0,0.25); love.graphics.rectangle("fill",x-s,y+s+1,s*2,1)
    -- patas: trípode alternante (grupos A y B)
    local fase=math.floor(e.anim)%2
    love.graphics.setColor(c[1]*0.55,c[2]*0.55,c[3]*0.55,1)
    for i=0,2 do
        local gIz=(i~=1) and 0 or 1
        local gDe=(i==1) and 0 or 1
        local lIz=((fase+gIz)%2==0) and 0 or 1
        local lDe=((fase+gDe)%2==0) and 0 or 1
        local yy=y-2+i*2
        love.graphics.rectangle("fill",x-s-2,yy-lIz,2,1)
        love.graphics.rectangle("fill",x-s-3,yy+1-lIz,1,1+lIz)
        love.graphics.rectangle("fill",x+s,yy-lDe,2,1)
        love.graphics.rectangle("fill",x+s+2,yy+1-lDe,1,1+lDe)
    end
    -- abdomen trasero con bandas
    local ax=x-dir*(s+1)
    love.graphics.setColor(c[1]*0.75,c[2]*0.75,c[3]*0.75,1)
    love.graphics.rectangle("fill",ax-s+1,y-s+2,s*2-2,s*2-4)
    love.graphics.setColor(c[1]*0.5,c[2]*0.5,c[3]*0.5,1)
    love.graphics.rectangle("fill",ax-s+2,y-s+3,s*2-4,1)
    love.graphics.rectangle("fill",ax-s+2,y+1,s*2-4,1)
    -- cefalotórax
    love.graphics.setColor(c[1],c[2],c[3],1)
    love.graphics.rectangle("fill",x-s+1,y-s+1,s*2-2,s*2-2)
    love.graphics.setColor(math.min(1,c[1]*1.2),math.min(1,c[2]*1.2),math.min(1,c[3]*1.2),1)
    love.graphics.rectangle("fill",x-s+2,y-s+2,s*2-4,2)
    -- cabeza y mandíbulas
    local hx=x+dir*s
    love.graphics.setColor(c[1]*0.9,c[2]*0.9,c[3]*0.9,1)
    love.graphics.rectangle("fill",hx-1,y-2,3,4)
    love.graphics.setColor(0.9,0.85,0.6,1)
    love.graphics.rectangle("fill",hx+dir*2-(dir>0 and 0 or 1),y-2,1,1)
    love.graphics.rectangle("fill",hx+dir*2-(dir>0 and 0 or 1),y+1,1,1)
    -- ojos brillantes
    love.graphics.setColor(1,0.25,0.4,1)
    love.graphics.rectangle("fill",hx-1,y-1,1,1); love.graphics.rectangle("fill",hx+1,y-1,1,1)
    -- antenas ondulantes
    local ond=math.sin(e.anim*0.9)>0 and 0 or 1
    love.graphics.setColor(c[1]*0.8,c[2]*0.8,c[3]*0.8,1)
    love.graphics.rectangle("fill",hx-1,y-4-ond,1,2)
    love.graphics.rectangle("fill",hx+1,y-4-(1-ond),1,2)
    if e.tipo=="bruto" then
        love.graphics.setColor(0.85,0.75,0.5,1)
        love.graphics.rectangle("fill",x-s,y-s-1,1,3); love.graphics.rectangle("fill",x+s-1,y-s-1,1,3)
    end
    if e.vida<e.vidaMax then barra(x-s,y-s-7,s*2,2,e.vida/e.vidaMax) end
end

local function dibujarProyectil(p)
    love.graphics.push()
    love.graphics.translate(p.x,p.y); love.graphics.rotate(p.angulo)
    love.graphics.setColor(1,0.8,0.4,1); love.graphics.rectangle("fill",-2,0,4,1)
    love.graphics.setColor(1,1,1,1); love.graphics.rectangle("fill",1,0,1,1)
    love.graphics.pop()
end

-- ================= ESCENAS =================
local function dibujarMundo()
    love.graphics.setColor(1,1,1,1); love.graphics.draw(canvasMapa,0,MAPA_OY)
    -- marcas de trabajo: cuadrado sobre el item seleccionado
    for _,m in ipairs(marcas) do
        love.graphics.setColor(0,0,0,1)
        local mx,my=m.tx*T,MAPA_OY+m.ty*T
        if m.dueno then
            -- en camino: solo las esquinas
            love.graphics.rectangle("fill",mx,my,4,1); love.graphics.rectangle("fill",mx,my,1,4)
            love.graphics.rectangle("fill",mx+T-4,my,4,1); love.graphics.rectangle("fill",mx+T-1,my,1,4)
            love.graphics.rectangle("fill",mx,my+T-1,4,1); love.graphics.rectangle("fill",mx,my+T-4,1,4)
            love.graphics.rectangle("fill",mx+T-4,my+T-1,4,1); love.graphics.rectangle("fill",mx+T-1,my+T-4,1,4)
        else
            love.graphics.rectangle("line",mx+0.5,my+0.5,T-1,T-1)
        end
    end
    love.graphics.push()
    if shake>0 then love.graphics.translate(math.random(-1,1),math.random(-1,1)) end

    -- radio de oxígeno del módulo

    if objetivo and objetivo.muerto then objetivo=nil end
    if objetivo then
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("line",objetivo.x-8.5,objetivo.y-8.5,17,17)
        love.graphics.rectangle("line",objetivo.x-10.5,objetivo.y-10.5,21,21)
    end
    dibujarModulo()
    for _,iv in ipairs(invernaderos) do dibujarInvernadero(iv) end
    for _,p in ipairs(paneles) do dibujarPanel(p) end
    for _,e in ipairs(alienigenas) do dibujarAlien(e) end
    for _,a in ipairs(astronautas) do if not a.dentro then dibujarAstronauta(a) end end
    for _,p in ipairs(proyectiles) do dibujarProyectil(p) end
    for _,p in ipairs(particulas) do
        love.graphics.setColor(p.color[1],p.color[2],p.color[3],math.max(0,p.vida/p.vidaMax))
        love.graphics.rectangle("fill",math.floor(p.x),math.floor(p.y),p.tam,p.tam)
    end
    love.graphics.pop()
    for _,f in ipairs(flotantes) do
        fp.centrado(f.txt,math.floor(f.x),math.floor(f.y),1,f.color[1],f.color[2],f.color[3])
    end
end

-- letrero en blanco y negro: fondo negro, borde y letra blancos
local function letrero(lineas)
    local w=0
    for _,t in ipairs(lineas) do w=math.max(w,fp.ancho(t,1)) end
    w=w+8
    local h=#lineas*7+5
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",4,20,w,h)
    love.graphics.setColor(1,1,1,1); love.graphics.rectangle("line",4.5,20.5,w-1,h-1)
    for i,t in ipairs(lineas) do fp.print(t,8,20+i*7-4,1,1,1,1) end
end

local function dibujarTooltip()
    -- colono seleccionado o bajo el raton
    local a=selAstro
    if not a then
        for _,c in ipairs(astronautas) do
            if not c.dentro and dist(raton.x,raton.y,c.x,c.y)<8 then a=c break end
        end
    end
    if a then
        letrero({a.nombre, rasgosDe(a),
            "O2 "..math.floor(a.o2).."  SUENO "..math.floor(a.sueno),
            "SATISF "..math.floor(a.satisfaccion).."  VALOR "..math.floor(a.valentia*100).."%",
            "AHORA: "..estadoTexto(a)})
        return
    end
    -- enemigo bajo el raton
    for _,e in ipairs(alienigenas) do
        if not e.muerto and dist(raton.x,raton.y,e.x,e.y)<10 then
            letrero({e.tipo:upper(),
                "VIDA "..math.ceil(e.vida).."/"..DEF_ALIENS[e.tipo].vida.."  DANO "..DEF_ALIENS[e.tipo].danno,
                objetivo==e and "OBJETIVO MARCADO" or "CLICK: MARCAR OBJETIVO"})
            return
        end
    end
    -- nave
    if raton.x>=6 and raton.x<=46 and raton.y>=MAPA_OY+82 and raton.y<=MAPA_OY+130 then
        local dentro=0
        for _,c in ipairs(astronautas) do if c.dentro then dentro=dentro+1 end end
        letrero({"NAVE NIVEL "..base.nivel,
            "VIDA "..math.ceil(base.vida).."/"..base.vidaMax.."  O2 "..math.floor(almacen.oxigeno),
            "PIEDRA "..math.floor(almacen.piedra).."  METAL "..math.floor(almacen.metal),
            "SEMILLAS "..math.floor(almacen.semillas).."  RACIONES "..math.floor(almacen.raciones),
            "COLONOS DENTRO "..dentro.."/"..#astronautas})
        return
    end
    -- elemento del mapa bajo el raton
    if raton.y<MAPA_OY or raton.y>=MAPA_OY+FILAS*T then return end
    local tx,ty=math.floor(raton.x/T),math.floor((raton.y-MAPA_OY)/T)
    if tx<0 or tx>=COLS or ty<0 or ty>=FILAS then return end
    local ed=edificiosEnTile[ty+1] and edificiosEnTile[ty+1][tx+1]
    if ed and ed.tipo=="invernadero" then
        local total,crecidas=0,0
        for i=1,4 do local sl=ed.slots[i] if sl then total=total+1 if sl.etapa==2 then crecidas=crecidas+1 end end end
        letrero({"INVERNADERO",
            "PLANTAS "..total.."/4  CRECIDAS "..crecidas,
            crecidas>0 and "CLICK: COSECHAR" or "CRECIENDO"})
        return
    elseif ed then
        letrero({"PANEL SOLAR","ENERGIA +3",
            "TOTAL +"..(#paneles*3).."/-"..(2+2*#invernaderos)})
        return
    end
    local g=gridGet(tx,ty)
    if g==T_ROCA or g==T_VETA then
        local estado="CLICK: MARCAR"
        for _,m in ipairs(marcas) do
            if m.tx==tx and m.ty==ty then estado=m.dueno and "EN CAMINO" or "MARCA PUESTA" end
        end
        letrero({g==T_ROCA and "PIEDRA" or "VETA DE METAL", estado})
    elseif g==T_CUEVA then
        letrero({"OQUEDAD","DE AQUI SALEN LOS BICHOS"})
    end
end

local function dibujarTormenta()
    if not tormenta.activa then return end
    local fuerza=math.min(1,tormenta.t/3,(tormenta.dur-tormenta.t)/2)
    love.graphics.setColor(0.85,0.55,0.30,0.28*fuerza)
    love.graphics.rectangle("fill",0,MAPA_OY,320,FILAS*T)
    for i=1,70 do
        local h=hash2(i,7); local h2=hash2(i,13)
        local x=(h*360+tiempoUI*(140+h*120))%360-20
        local y=MAPA_OY+h2*(FILAS*T)
        love.graphics.setColor(0.95,0.72,0.45,(0.25+h*0.4)*fuerza)
        love.graphics.rectangle("fill",x,y,3+h*7,1)
    end
end

local function dibujarHUD()
    love.graphics.setColor(0.1,0.06,0.06,1); love.graphics.rectangle("fill",0,0,320,HUD_ALTO)
    love.graphics.setColor(0.4,0.25,0.2,1); love.graphics.rectangle("fill",0,HUD_ALTO-1,320,1)
    -- O2
    love.graphics.setColor(0.3,0.7,1,1); love.graphics.circle("fill",7,6,3)
    fp.print("O2 "..math.floor(almacen.oxigeno),13,3,1,0.5,0.85,1)
    -- piedra
    love.graphics.setColor(0.62,0.58,0.55,1); love.graphics.rectangle("fill",62,4,5,4)
    fp.print(math.floor(almacen.piedra),70,3,1,0.8,0.78,0.75)
    -- metal
    love.graphics.setColor(0.95,0.85,0.5,1); love.graphics.rectangle("fill",102,4,4,4)
    fp.print(math.floor(almacen.metal),109,3,1,0.95,0.85,0.5)
    -- semillas
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",138,5,2,2)
    fp.print(math.floor(almacen.semillas),143,3,1,0.5,0.85,0.5)
    -- raciones
    love.graphics.setColor(0.9,0.6,0.3,1); love.graphics.rectangle("fill",166,4,4,4)
    fp.print(math.floor(almacen.raciones),173,3,1,0.9,0.65,0.4)
    -- población y dentro
    local dentro=0
    for _,a in ipairs(astronautas) do if a.dentro then dentro=dentro+1 end end
    love.graphics.setColor(0.9,0.9,0.95,1); love.graphics.rectangle("fill",206,3,3,3)
    fp.print(#astronautas.."/5 D:"..dentro,212,3,1,0.8,0.85,1)
    fp.print("SOL "..math.floor(tiempo/120),268,3,1,0.95,0.9,0.55)
    -- energía y plantas
    local prod=#paneles*3; local cons=2+2*#invernaderos
    local cr,cg,cb=0.4,0.9,0.4
    if energiaF<1 then cr,cg,cb=1,0.4,0.3 end
    fp.print("ENERGIA +"..prod.."/-"..cons,4,10,1,cr,cg,cb)
    love.graphics.setColor(0.35,0.35,0.4,1); love.graphics.rectangle("fill",120,11,40,3)
    love.graphics.setColor(0.5,0.9,0.5,1); love.graphics.rectangle("fill",120,11,math.floor(40*base.vida/base.vidaMax),3)
    love.graphics.setColor(0.35,0.35,0.4,1); love.graphics.rectangle("fill",168,11,40,3)
    love.graphics.setColor(0.4,0.8,1,1); love.graphics.rectangle("fill",168,11,math.floor(40*math.min(1,almacen.oxigeno/CAP_O2)),3)
    fp.print("NAVE",96,10,1,0.8,0.85,0.9)
    local crecidas, total=0,0
    for _,iv in ipairs(invernaderos) do
        for i=1,4 do local s=iv.slots[i] if s then total=total+1 if s.etapa==2 then crecidas=crecidas+1 end end end
    end
    fp.print("PLANTAS "..crecidas.."/"..total,110,10,1,0.5,0.85,0.5)
    if velocidadJuego>1 then fp.print("X2",200,10,1,0.5,1,0.5) end
    fp.print("P:PAUSA",270,10,1,0.55,0.55,0.6)
end

local function dibujarBarra()
    local y=240-BARRA_ALTO
    love.graphics.setColor(0.1,0.06,0.06,1); love.graphics.rectangle("fill",0,y,320,BARRA_ALTO)
    love.graphics.setColor(0.4,0.25,0.2,1); love.graphics.rectangle("fill",0,y,320,1)
    for i,key in ipairs(ORDEN_EDIF) do
        local def=DEF_EDIFICIOS[key]; local x=3+(i-1)*52
        local sel=modoConstruccion==key
        love.graphics.setColor(sel and 0.35 or 0.15,sel and 0.25 or 0.12,sel and 0.2 or 0.15,1)
        love.graphics.rectangle("fill",x,y+2,50,12)
        love.graphics.setColor(sel and 1 or 0.45,sel and 0.85 or 0.45,sel and 0.35 or 0.55,1)
        love.graphics.rectangle("line",x,y+2,50,12)
        fp.print(def.tecla,x+2,y+3,1,1,1,1)
        fp.print(def.piedra,x+8,y+3,1,0.8,0.78,0.75)
        fp.print(def.metal,x+20,y+3,1,0.95,0.85,0.5)
        fp.print(def.nombre:sub(1,8),x+2,y+9,1,0.6,0.65,0.7)
    end
    -- botón de ampliar (acción directa)
    local x=107
    love.graphics.setColor(0.15,0.12,0.18,1); love.graphics.rectangle("fill",x,y+2,50,12)
    love.graphics.setColor(0.55,0.45,0.8,1); love.graphics.rectangle("line",x,y+2,50,12)
    fp.print("3",x+2,y+3,1,1,1,1)
    fp.print(COSTE_AMPLIAR.piedra,x+8,y+3,1,0.8,0.78,0.75)
    fp.print(COSTE_AMPLIAR.metal,x+20,y+3,1,0.95,0.85,0.5)
    fp.print("AMPLIA N"..base.nivel,x+2,y+9,1,0.7,0.65,0.85)

    local ayuda
    if modoConstruccion then ayuda="CLICK:CONSTRUIR ESC:CANCELAR"
    elseif selAstro then ayuda="SELECCION: "..selAstro.nombre
    else ayuda="CLICK ASTRO: VER  DCHO:SOLTAR" end
    fp.print(ayuda,180,y+6,1,0.72,0.75,0.82)
end

local function dibujarMenu()
    -- presentacion minimalista: la tormenta y los titulos en blanco
    love.graphics.setColor(0.45,0.24,0.13,1); love.graphics.rectangle("fill",0,0,320,240)
    for i=1,90 do
        local h=hash2(i,7); local h2=hash2(i,13)
        local x=(h*360+tiempoUI*(120+h*140))%360-20
        local y=h2*240
        love.graphics.setColor(0.95,0.72,0.45,0.18+h*0.35)
        love.graphics.rectangle("fill",x,y,3+h*8,1)
    end
    love.graphics.setColor(0.85,0.55,0.30,0.16); love.graphics.rectangle("fill",0,0,320,240)
    fp.centrado(TITULO,160,70,2,1,1,1)
    fp.centrado("SUPERVIVENCIA LENTA EN EL PLANETA ROJO",160,96,1,1,1,1)
    if ranking.record>0 then
        fp.centrado("RECORD: "..ranking.record.." SOLES",160,120,1,1,0.9,0.6)
    end
    if math.floor(tiempoUI*2)%2==0 then
        fp.centrado("PULSA UNA TECLA",160,170,1,1,1,1)
    end
end

local function dibujarFin()
    love.graphics.setColor(0,0,0,0.65); love.graphics.rectangle("fill",0,0,320,240)
    local txt = motivoFin=="tripulacion" and "SIN TRIPULACION" or "EL MODULO HA CAIDO"
    fp.centrado(txt,160,70,2,1,0.3,0.25)
    local soles=math.floor(tiempo/120)
    local esRecord=ranking.guardar(soles)
    fp.centrado("HAS RESISTIDO "..soles.." SOLES",160,104,1,0.9,0.7,0.7)
    fp.centrado(esRecord and "NUEVO RECORD" or ("RECORD: "..ranking.record.." SOLES"),160,118,1,1,0.9,0.5)
    if math.floor(tiempoUI*2)%2==0 then
        fp.centrado("ENTER: REINTENTAR  ESC: MENU",160,180,1,0.7,0.8,1)
    end
end

-- ================= CALLBACKS =================
function love.load()
    video.load()
    initAudio()
    percusion.load()
    fx.load()
    ranking.cargar()
    love.window.setTitle(TITULO)
    pausa.alReiniciar=function() nuevoJuego() end
    pausa.alMenu=function() estado=MODO_MENU end
    nuevoJuego()
    estado=MODO_MENU
end

function love.update(dt)
    video.update()
    dt=math.min(dt,0.05)
    tiempoUI=tiempoUI+dt
    local mx,my=love.mouse.getPosition()
    raton.x=(mx-video.offset_x)/video.scale
    raton.y=(my-video.offset_y)/video.scale
    if pausa.estaEnPausa() then return end
    percusion.update(dt, #alienigenas>0)
    fx.update(dt, #alienigenas>0)
    if estado==MODO_JUGAR then updateMundo(dt*velocidadJuego*RITMO)
    elseif estado==MODO_FIN then updateFX(dt) end
end

function love.draw()
    video.beginFrame()
    if estado==MODO_MENU then
        dibujarMenu()
    else
        dibujarMundo()
        dibujarTormenta()
        dibujarTooltip()
        dibujarHUD()
        dibujarBarra()
        if estado==MODO_FIN then dibujarFin() end
    end
    pausa.drawOverlay(320,240)
    if pausa.estaEnPausa() then
        fp.centrado(pausa.texto,160,70,3,1,1,0.5)
        fp.centrado("P O ESC: CONTINUAR",160,110,1,0.7,0.9,0.7)
        fp.centrado("R: REINICIAR PARTIDA",160,124,1,0.95,0.8,0.4)
        fp.centrado("M: VOLVER AL MENU",160,138,1,0.95,0.55,0.4)
    end
    video.endFrame()
end

function love.resize(w,h) video.resize(w,h) end
function love.focus(f) pausa.focus(f) end

function love.keypressed(k)
    if k=="f11" or k=="f" then video.toggleFullscreen() return end
    if pausa.keypressed(k) then return end
    if estado==MODO_MENU then
        if k=="return" or k=="kpenter" then nuevoJuego() end
    elseif estado==MODO_JUGAR then
        if k=="space" then velocidadJuego=(velocidadJuego==1) and 2 or 1
        elseif k=="1" or k=="2" then
            local key=ORDEN_EDIF[tonumber(k)]
            modoConstruccion=(modoConstruccion==key) and nil or key
        elseif k=="3" then intentarAmpliar()
    elseif k=="4" then cancelarMarcas()
        elseif k=="escape" then
            if modoConstruccion then modoConstruccion=nil
            elseif selAstro then selAstro=nil
            else estado=MODO_MENU end
        end
    elseif estado==MODO_FIN then
        if k=="return" or k=="kpenter" then nuevoJuego()
        elseif k=="escape" then estado=MODO_MENU end
    end
end

function love.mousepressed(x,y,b)
    if pausa.estaEnPausa() then return end
    local mx,my=raton.x,raton.y
    if b==1 then
        if estado==MODO_MENU then nuevoJuego() return end
        if estado==MODO_FIN then nuevoJuego() return end
        if estado~=MODO_JUGAR then return end
        local yBarra=240-BARRA_ALTO
        if my>=yBarra then
            for i,key in ipairs(ORDEN_EDIF) do
                local bx=3+(i-1)*52
                if mx>=bx and mx<=bx+50 and my>=yBarra+2 and my<=yBarra+14 then
                    modoConstruccion=(modoConstruccion==key) and nil or key
                    play("construir",0.3); return
                end
            end
            if mx>=107 and mx<=157 and my>=yBarra+2 and my<=yBarra+14 then
                intentarAmpliar(); return
            end
            return
        end
        if modoConstruccion and my>=MAPA_OY and my<MAPA_OY+FILAS*T then
            colocarEdificio(math.floor(mx/T),math.floor((my-MAPA_OY)/T),modoConstruccion)
            return
        end
        if my>=MAPA_OY and my<MAPA_OY+FILAS*T then
            local tx,ty=math.floor(mx/T),math.floor((my-MAPA_OY)/T)
            local g=gridGet(tx,ty)
            if g==T_ROCA or g==T_VETA or esCultivo(tx,ty) then alternarMarca(tx,ty); return end
        end
        for _,e in ipairs(alienigenas) do
            if not e.muerto and dist(mx,my,e.x,e.y)<10 then
                objetivo=(objetivo==e) and nil or e
                play("construir",0.3); return
            end
        end
        local elegido=nil
        for _,a in ipairs(astronautas) do
            if not a.dentro and dist(mx,my,a.x,a.y)<8 then elegido=a break end
        end
        selAstro=elegido
    elseif b==2 then
        modoConstruccion=nil; selAstro=nil
    end
end