-- main.lua -- MARTE: COLONIA ROJA v2
-- Sin investigación, sin caminos, sin contador de oleadas, sin monedas.
-- Los bichos salen al azar de una oquedad a la derecha.
-- Recursos: piedra, metal, raciones y oxígeno.
-- Los astronautas duermen y comen DENTRO del módulo (tras la puerta).

local video = require "video"
local fp    = require "fuente_pixel"
local pausa = require "pausa"
local comic = require "comic"
local modo7 = require "modo7"
local percusion = require "percusion"
local fx = require "fx"
local enemigos = require "enemigos"
local ranking = require "ranking"
local intro = require "intro"
local retrato = require "retrato"

-- ================= CONSTANTES =================
local T = 16
local COLS, FILAS = 20, 13
local MAPA_OY = 0
local BARRA_ALTO = 32

local MODO_MENU, MODO_JUGAR, MODO_FIN = 1, 2, 4
local T_SUELO, T_ROCA, T_VETA, T_CRATER, T_CUEVA = 1, 2, 3, 4, 5

local PLAZA = { x0=0, y0=8, x1=5, y1=9 }
local PUERTA = { x = 26, y = MAPA_OY + 8*T + 6 }
local CUEVA_Y0, CUEVA_Y1 = 4, 8
local TITULO = "MARTE: COLONIA ROJA"
local DIRS = { {1,0}, {-1,0}, {0,1}, {0,-1} }

-- ritmo lento global
local RITMO = 0.6
local MARCAS_MAX = 5   -- cinco ordenes vivas como tope del juego
-- ================= ESTADO =================
local estado = MODO_MENU
local motivoFin = "base"

local almacen = { piedra=0, metal=0, raciones=50, oxigeno=150 }
local CAP_O2, CAP_PIE, CAP_MET, CAP_RAC = 200, 200, 60, 99

local base = { vida=150, vidaMax=150, nivel=1, radioOxigeno=42 }
local marcas = {}
local capsulas = {}   -- sustitutos en camino
local sustitutos = 0  -- bajas esperando plataforma
local plataforma = nil -- plataforma de aterrizaje construida
local semillaMapa = 0  -- cambia en cada partida: un Marte distinto
local avisoMarcas = false
local avisoEnergia = false
local astronautas, invernaderos, paneles, alienigenas, torres, abonos = {}, {}, {}, {}, {}, {}
local proyectiles, particulas = {}, {}
local edificiosEnTile = {}

local tiempo, tiempoUI, shake, doorT, zzT = 0, 0, 0, 0, 0
local tormenta = {activa=false, t=0, dur=12, proxima=60+math.random()*90,
    meta=0, puestos=0, tSiembra=0}
local timerSpawn = 35
local energiaF = 0
local grid, canvasMapa = {}, nil
local versionGrid = 0
local raton = { x=0, y=0 }
local modoConstruccion = nil
local selAstro, selNave = nil, false
local selGrupo = {}
local arrastre = nil
local ayuda = false  -- F1..F4: paginas de ayuda y filosofia
local config = false -- menu de configuracion, congela como la pausa
local difTormenta = 1 -- barra de tormentas 0.5 a 2
local difCultivos, difTiempo, difCasco = 1, 1, 1 -- cultivos x0.1 a x10, tiempo entre enemigos x0.1 a x10, casco x0.1 a x10

local edificiosEnTile = {}
-- ================= DEFINICIONES =================
local DEF_EDIFICIOS = {
    invernadero = { nombre="INVERNADERO", tecla="1", piedra=25, metal=10 },
    solar       = { nombre="PANEL SOLAR", tecla="2", piedra=15, metal=5 },
    plataforma  = { nombre="PLATAFORMA", tecla="2", piedra=30, metal=15 },
    torre       = { nombre="TORRE", tecla="3", piedra=20, metal=10 },
}
local ORDEN_EDIF = { "invernadero", "plataforma", "torre" }
local COSTE_PLATAFORMA = DEF_EDIFICIOS.plataforma


local NOMBRES = { "KOVAL", "KARV", "KIVAN", "KAVEL", "KOVAN", "KARVA", "KIVAR", "KORVA", "ARTE", "NOVA", "KIRA", "JUNO", "RHEA", "SOL", "VESTA", "ORION", "LIBRA", "IRIS" }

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

local aviso = nil   -- ultimo aviso, se lee en la franja inferior
local function flotanteEn(x,y,txt,color)
    aviso={txt=txt,t=2.5}
end
local function flotanteCentro(txt,color) flotanteEn(160,MAPA_OY+30,txt,color) end

local function updateFX(dt)
    for i=#particulas,1,-1 do
        local p=particulas[i]; p.vida=p.vida-dt
        if p.vida<=0 then table.remove(particulas,i)
        else p.x=p.x+p.vx*dt; p.y=p.y+p.vy*dt end
    end
    if aviso then aviso.t=aviso.t-dt; if aviso.t<=0 then aviso=nil end end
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
local function gridGet(tx,ty) if not tileValido(tx,ty) then return T_CUEVA end return grid[ty+1][tx+1] end
local function gridSet(tx,ty,v) grid[ty+1][tx+1]=v end
local function enPlaza(tx,ty) return tx>=PLAZA.x0 and tx<=PLAZA.x1 and ty>=PLAZA.y0 and ty<=PLAZA.y1 end
-- inmediaciones de las dos casas: ni piedras ni metales
-- junto a la nave (izquierda) ni junto a la cueva (derecha)
local function cercaCasa(tx,ty) return tx<=4 or tx>=16 end
local function edificioEn(tx,ty) return edificiosEnTile[ty+1] and edificiosEnTile[ty+1][tx+1] end

local function esSolido(tx,ty)
    if not tileValido(tx,ty) then return true end
    if tx<=2 and ty>=5 and ty<=7 then return true end   -- la nave
    local g=gridGet(tx,ty)
    if g==T_ROCA or g==T_VETA or g==T_CUEVA then return true end
    if edificioEn(tx,ty) then return true end
    if not enPlaza(tx,ty) then
        for _,ab in ipairs(abonos) do
            if math.floor(ab.x/16)==tx
               and math.floor((ab.y-MAPA_OY)/16)==ty then return true end
        end
    end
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
    -- suelo marciano: rojo ZX liso, sin textura
    love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",px,py,T,T)
    if tipo==T_ROCA then
        -- piedra: pixeles negros, cada losa distinta segun su semilla
        love.graphics.setColor(0,0,0,1)
        for i=1,16 do
            local hx=hash2(tx*17+i*3+semillaMapa,ty*23+i)
            local hy=hash2(tx*29+i+semillaMapa,ty*13+i*7)
            local w=2+math.floor(hash2(tx+i*11,ty+i*5)*3)
            local h=1+math.floor(hash2(tx+i*7,ty+i*19)*3)
            love.graphics.rectangle("fill",px+math.floor(hx*14),
                py+math.floor(hy*15),w,h)
        end
    elseif tipo==T_VETA then
        -- metal: rombos negros, cantidad y sitios segun la semilla
        love.graphics.setColor(0,0,0,1)
        local n=8+math.floor(hash2(tx*31+semillaMapa,ty*37)*4)
        for i=1,n do
            local cx=3+math.floor(hash2(tx*41+i*3+semillaMapa,ty*43+i)*10)
            local cy=3+math.floor(hash2(tx*47+i+semillaMapa,ty*53+i*7)*10)
            local r=2+math.floor(hash2(tx+i*13,ty+i*17)*3)
            for dy=-r,r do
                local w=(r-math.abs(dy))*2+1
                love.graphics.rectangle("fill",px+cx-math.floor(w/2),py+cy+dy,w,1)
            end
        end
    end
end

local function construirMapa()
    grid={}
    for ty=1,FILAS do grid[ty]={}; for tx=1,COLS do grid[ty][tx]=T_SUELO end end
    -- oquedad a la derecha
    for ty=CUEVA_Y0,CUEVA_Y1 do gridSet(COLS-1,ty,T_CUEVA) end
    -- rocas (piedra) y vetas (metal)
    for ty=0,FILAS-1 do for tx=0,COLS-1 do
        if gridGet(tx,ty)==T_SUELO and not enPlaza(tx,ty)
           and not cercaCasa(tx,ty) then
            local h=hash2(tx*13+semillaMapa,ty*17+semillaMapa)
            if h>0.925 then gridSet(tx,ty,T_ROCA)
            elseif hash2(tx*29+semillaMapa,ty*31+semillaMapa)>0.965 then gridSet(tx,ty,T_VETA) end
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
    -- tres rasgos por colono: los tres extremos mas marcados
    local t={}
    local function pon(nombre,fuerza) t[#t+1]={nombre,fuerza} end
    if a.velM>1.02 then pon("VELOZ",a.velM-1)
    elseif a.velM<0.98 then pon("LENTO",1-a.velM) end
    if a.suenoNeed>1.02 then pon("DORMILON",a.suenoNeed-1)
    elseif a.suenoNeed<0.98 then pon("VIGIA",1-a.suenoNeed) end
    if a.glotoneria>1.02 then pon("GLOTON",a.glotoneria-1)
    elseif a.glotoneria<0.98 then pon("SOBRIO",1-a.glotoneria) end
    if a.torpeza>0.5 then pon("TORPE",a.torpeza-0.5)
    else pon("FINO",0.5-a.torpeza) end
    if a.valentia>0.5 then pon("VALIENTE",a.valentia-0.5)
    else pon("MIEDOSO",0.5-a.valentia) end
    if a.reposicion>1.05 then pon("DURO",a.reposicion-1)
    elseif a.reposicion<0.95 then pon("FRAGIL",1-a.reposicion) end
    if a.prefMetal>0.6 then pon("MINERO",a.prefMetal-0.5)
    elseif a.explorador>0.6 then pon("EXPLORADOR",a.explorador-0.5) end
    if a.rasgoFijo then pon(a.rasgoFijo,9) end
    table.sort(t,function(x,y) return x[2]>y[2] end)
    local r={}
    for i=1,math.min(3,#t) do r[i]=t[i][1] end
    return table.concat(r,", ")
end

local function estadoTexto(a)
    if a.dentro then
        if a.motivo=="dormir" then return "DURMIENDO"
        elseif a.motivo=="comer" then return "COMIENDO"
        elseif a.motivo=="curarse" then return "CURANDOSE"
        else return "REFUGIADO" end
    end
    if a.estado=="volverHerido" then return "HERIDO" end
    if a.estado=="volver" then return "A LA NAVE" end
    if a.estado=="refugioTormenta" then return "REFUGIO" end
    if a.estado=="combatir" then return "LUCHANDO" end
    if a.estado=="huir" then return "HUYENDO" end
    if a.tarea=="picarPiedra" then return "PIEDRA" end
    if a.tarea=="picarMetal" then return "METAL" end
    if a.tarea=="cultivar" then return "CULTIVO" end
    if a.tarea=="plataforma" then return "PLATAFORMA" end
    if a.tarea=="construir" then return "TORRE" end
    if a.tarea=="depositar" then return "CARGA" end
    if a.tarea=="orden" then return "ORDEN" end
    return "CAMINANDO"
end

local function crearAstronauta(nombreFijo, rasgoFijo)
    local a={
        nombre=nombreFijo or NOMBRES[math.random(#NOMBRES)]..math.random(1,9),
        rasgoFijo=rasgoFijo,
        x=PUERTA.x+math.random(-8,8), y=PUERTA.y+math.random(1,7),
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
    if rasgoFijo=="TRISTE" then a.velM=a.velM*0.85; a.valentia=a.valentia*0.5 end
    a.vel=30*a.velM
    astronautas[#astronautas+1]=a
    return a
end

-- moverRecto: línea recta con deslizamiento contra sólidos.
-- El cuerpo ocupa unos pixeles, no solo el punto central.
local function libre(x,y)
    for _,ox in ipairs({-3,3}) do
        for _,oy in ipairs({-2,5}) do
            if esSolido(math.floor((x+ox)/T),math.floor((y+oy-MAPA_OY)/T)) then
                return false
            end
        end
    end
    return true
end

-- Ruta por casillas (busqueda en anchura sobre 20x13): el colono
-- rodea nave, rocas, vetas y edificios sin atorarse. Se recalcula
-- solo si cambia el destino o el mapa.
local function buscarRuta(sx,sy,tx,ty)
    if sx==tx and sy==ty then return {} end
    local visto={}; local cola={{sx,sy}}; local padre={}
    visto[sy*COLS+sx]=true
    local head=1
    while head<=#cola do
        local c=cola[head]; head=head+1
        for _,d in ipairs(DIRS) do
            local nx,ny=c[1]+d[1],c[2]+d[2]
            local k=ny*COLS+nx
            if tileValido(nx,ny) and not visto[k]
               and (not esSolido(nx,ny) or (nx==tx and ny==ty)) then
                visto[k]=true; padre[k]=c
                if nx==tx and ny==ty then
                    local ruta={}; local cur={nx,ny}
                    while not (cur[1]==sx and cur[2]==sy) do
                        table.insert(ruta,1,cur)
                        cur=padre[cur[2]*COLS+cur[1]]
                    end
                    return ruta
                end
                cola[#cola+1]={nx,ny}
            end
        end
    end
    return nil
end

local function moverRecto(c,x,y,dt)
    -- nadie fuera del mapa: pegado al borde, las esquinas del
    -- cuerpo caian fuera y libre() lo dejaba atrapado para siempre
    c.x=clamp(c.x,3,COLS*T-4)
    c.y=clamp(c.y,MAPA_OY+2,MAPA_OY+FILAS*T-6)
    x=clamp(x,3,COLS*T-4); y=clamp(y,MAPA_OY+2,MAPA_OY+FILAS*T-6)
    if dist(c.x,c.y,x,y)<2 then c.ruta=nil; return true end
    local tx,ty=math.floor(x/T),math.floor((y-MAPA_OY)/T)
    local clave=versionGrid*100+#invernaderos+#paneles+#torres+#abonos
    if not c.ruta or c.rutaTx~=tx or c.rutaTy~=ty or c.rutaClave~=clave then
        local sx,sy=math.floor(c.x/T),math.floor((c.y-MAPA_OY)/T)
        c.ruta=buscarRuta(sx,sy,tx,ty)
        c.rutaTx,c.rutaTy,c.rutaClave=tx,ty,clave
    end
    -- siguiente punto: centro de la casilla de la ruta, o el destino
    local px,py=x,y
    if c.ruta and #c.ruta>0 then
        px,py=c.ruta[1][1]*T+8,MAPA_OY+c.ruta[1][2]*T+8
        if dist(c.x,c.y,px,py)<3 then
            table.remove(c.ruta,1)
            return dist(c.x,c.y,x,y)<2
        end
    end
    local dx,dy=px-c.x,py-c.y
    local d=math.sqrt(dx*dx+dy*dy)
    if d<0.5 then return dist(c.x,c.y,x,y)<2 end
    local v=c.vel*dt
    local nx=c.x+dx/d*v; local ny=c.y+dy/d*v
    local mx,my=c.x,c.y
    if not libre(c.x,c.y) then
        -- atrapado en una losa solida (roca de tormenta o edificio
        -- puesto encima): salir sin comprobar, o no se mueve nunca
        mx,my=nx,ny
    else
        if libre(nx,c.y) then mx=nx end
        if libre(mx,ny) then my=ny end
    end
    if mx==c.x and my==c.y then
        c.ruta=nil   -- algo cambio: recalcular en el siguiente paso
        c.atasco=(c.atasco or 0)+dt
        if c.atasco>0.5 then c.atasco=0; return true end
        return false
    end
    c.atasco=0
    if not c.esAlien then c.anim=c.anim+dt*6 end
    c.x,c.y=mx,my
    return dist(c.x,c.y,x,y)<2
end

local function adyacenteLibre(tx,ty,c)
    local mejor,mejorD=nil,math.huge
    for _,d in ipairs(DIRS) do
        local nx,ny=tx+d[1],ty+d[2]
        -- cada colono reclama su puesto: nadie trabaja pegado
        -- en la misma losa que otro
        local ocupado=false
        for _,o in ipairs(astronautas) do
            if o~=c and o.txPuesto==nx and o.tyPuesto==ny
               and (o.tarea=="picarPiedra" or o.tarea=="picarMetal"
                    or o.tarea=="cultivar") then
                ocupado=true; break
            end
        end
        if not ocupado and not esSolido(nx,ny) then
            local dd=dist(c.x,c.y,nx*T+8,MAPA_OY+ny*T+8)
            if dd<mejorD then mejorD=dd; mejor={tx=nx,ty=ny} end
        end
    end
    return mejor
end

local function entrarModulo(a,motivo)
    -- entrar en la nave es entregar: la carga pasa al almacen
    -- sea cual sea el motivo de la entrada
    if a.carga.piedra+a.carga.metal>0 then
        if a.carga.piedra>0 then
            flotanteEn(PUERTA.x+10,PUERTA.y-12,"+"..a.carga.piedra.." PIEDRA",{0,0,0})
        end
        if a.carga.metal>0 then
            flotanteEn(PUERTA.x+10,PUERTA.y-12,"+"..a.carga.metal.." METAL",{0,0,0})
        end
        almacen.piedra=math.min(CAP_PIE,almacen.piedra+a.carga.piedra)
        almacen.metal=math.min(CAP_MET,almacen.metal+a.carga.metal)
        a.carga.piedra=0; a.carga.metal=0
        play("construir",0.2)
    end
    a.dentro=true; a.motivo=motivo; a.x=PUERTA.x; a.y=PUERTA.y
    doorT=0.8
    -- al entrar queda libre de seleccion; para llamarle hay que
    -- volver a seleccionarle con el rectangulo tocando la nave
    for j=#selGrupo,1,-1 do
        if selGrupo[j]==a then table.remove(selGrupo,j) end
    end
    if selAstro==a then selAstro=selGrupo[1] end
end

local function salirModulo(a)
    a.dentro=false; a.motivo=nil
    a.x=PUERTA.x+math.random(-2,2); a.y=PUERTA.y+math.random(0,3)
    a.estado="tarea"; a.tarea="idle"
    doorT=0.8
end

-- ================= MARCAS DE TRABAJO =================
local function marcaEn(tx,ty)
    for i,m in ipairs(marcas) do
        if m.tx==tx and m.ty==ty then return i end
    end
    return nil
end

local function abonoEn(tx,ty)
    for i,ab in ipairs(abonos) do
        if math.floor(ab.x/16)==tx
           and math.floor((ab.y-MAPA_OY)/16)==ty then return i end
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

local function ordenesVivas()
    local n=#marcas
    if modoConstruccion then n=n+1 end
    for _,a in ipairs(astronautas) do
        if a.tarea=="orden" and not a.llamada then n=n+1 end
    end
    return n
end
local function cupoLleno()
    local n=ordenesVivas()-(modoConstruccion and 1 or 0)
    if n>=MARCAS_MAX then
        flotanteCentro("MAXIMO 5 ORDENES",{0,0,0}); play("error",0.4)
        return true
    end
    return false
end

local function alternarMarca(tx,ty)
    local g=gridGet(tx,ty)
    if g~=T_ROCA and g~=T_VETA and not esCultivo(tx,ty) and not abonoEn(tx,ty) then return end
    local i=marcaEn(tx,ty)
    if i then
        quitarMarca(i); play("construir",0.25)
    else
        if cupoLleno() then return end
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
        if m.plataforma then
            if sustitutos<=0 then quitarMarca(i) end
        elseif m.edificio then
            if not esConstruible(m.tx,m.ty) then quitarMarca(i) end
        elseif g~=T_ROCA and g~=T_VETA and not esCultivo(m.tx,m.ty)
               and not abonoEn(m.tx,m.ty) then quitarMarca(i) end
    end
end

local function liberarMarcasDe(a)
    for _,m in ipairs(marcas) do
        if m.dueno==a then m.dueno=nil end
    end
end

local function decidirTrabajo(a)
    -- con carga encima, primero se entrega en la puerta:
    -- sin esto, una interrupcion dejaba al colono paseando
    -- frente a la nave con la carga sin descargar
    if a.carga.piedra+a.carga.metal>0 then
        a.tarea="depositar"; return
    end
    -- la nave danada se repara sola: un colono libre va a ello
    if base.vida<base.vidaMax and almacen.metal>=2 and almacen.piedra>=2 then
        local ya=false
        for _,o in ipairs(astronautas) do
            if o~=a and o.tarea=="reparar" then ya=true break end
        end
        if not ya then a.tarea="reparar"; a.tAccion=0; return end
    end
    for _,iv in ipairs(invernaderos) do
        if iv.vida<60 and almacen.piedra>=1 then
            local ya=false
            for _,o in ipairs(astronautas) do
                if o~=a and o.tarea=="repararInv" then ya=true break end
            end
            if not ya then
                a.tarea="repararInv"; a.txObj,a.tyObj=iv.tx,iv.ty
                a.tAccion=0; return
            end
        end
    end
    liberarMarcasDe(a)
    local mejor,mejorD=nil,math.huge
    for _,m in ipairs(marcas) do
        if m.dueno==nil and not (esCultivo(m.tx,m.ty) and almacen.abono<=0) then
            local d=dist(a.x,a.y,m.tx*T+8,MAPA_OY+m.ty*T+8)
            if d<mejorD then mejorD=d; mejor=m end
        end
    end
    if mejor then
        local g=gridGet(mejor.tx,mejor.ty)
        if mejor.plataforma then a.tarea="plataforma"
        elseif mejor.edificio then a.tarea="construir"
        elseif abonoEn(mejor.tx,mejor.ty) then a.tarea="recoger"
        elseif esCultivo(mejor.tx,mejor.ty) then a.tarea="cultivar"
        else a.tarea = (g==T_ROCA) and "picarPiedra" or "picarMetal" end
        a.txObj,a.tyObj=mejor.tx,mejor.ty
        a.tAccion=0
        mejor.dueno=a          -- una marca = un astronauta asignado
    else
        a.tarea="idle"
    end
end
local function actualizarDentro(a,dt)
    if a.llamada and not tormenta.activa then
        salirModulo(a); a.tarea="orden"; a.estado="tarea"; return
    end
    -- la nave cura poco a poco y repone oxigeno de la reserva
    a.vida=math.min(a.vidaMax,a.vida+0.9*a.reposicion*dt)
    if almacen.oxigeno>0.5 and a.o2<a.o2Max then
        local q=math.min(10*a.reposicion*dt,almacen.oxigeno,a.o2Max-a.o2)
        almacen.oxigeno=almacen.oxigeno-q; a.o2=a.o2+q
    end
    if a.motivo=="depositar" then
        -- dentro un instante, descarga y vuelve a salir
        a.tDeposito=(a.tDeposito or 0.8)-dt
        if a.tDeposito<=0 then a.tDeposito=nil; salirModulo(a) end
    elseif a.motivo=="dormir" then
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
        if a.o2>=a.o2Max-1 and a.vida>=a.vidaMax-0.5 then salirModulo(a) end
    elseif a.motivo=="curarse" then
        -- curarse cuesta comida: el triple que una comida normal;
        -- sin raciones solo queda la cura lenta de la nave
        if almacen.raciones>0.1 then
            a.vida=math.min(a.vidaMax,a.vida+3*a.reposicion*dt)
            almacen.raciones=math.max(0,almacen.raciones-0.75*dt*a.glotoneria)
        end
        if a.vida>=a.vidaMax-0.5 then salirModulo(a) end
    elseif a.motivo=="orden" then
        a.tOrden=(a.tOrden or 7)-dt
        if a.tOrden<=0 then a.tOrden=nil; salirModulo(a) end
    elseif a.motivo=="refugio" then
        local peligro=false
        for _,e in ipairs(alienigenas) do
            if not e.muerto and dist(e.x,e.y,PUERTA.x,PUERTA.y)<70 then peligro=true break end
        end
        if not peligro and not tormenta.activa then salirModulo(a) end
    end
    -- dentro no gasta tanque; el soporte vital corre por cuenta de la base
end

local function visionLibre(x1,y1,x2,y2)
    local pasos=math.max(1,math.floor(dist(x1,y1,x2,y2)/4))
    for i=1,pasos-1 do
        local t=i/pasos
        local px,py=x1+(x2-x1)*t,y1+(y2-y1)*t
        local gx=math.floor(px/16)
        local gy=math.floor((py-MAPA_OY)/16)
        local g=gridGet(gx,gy)
        if g==T_ROCA or g==T_VETA then return false end
        -- esquina diagonal: si el punto cae junto a un vertice, las dos
        -- casillas que tocan ese vertice tambien cuentan como muro
        local fx,fy=px%16,(py-MAPA_OY)%16
        if (fx<2 or fx>14) and (fy<2 or fy>14) then
            local dx=fx<2 and -1 or 1
            local dy=fy<2 and -1 or 1
            local g1=gridGet(gx+dx,gy)
            local g2=gridGet(gx,gy+dy)
            if (g1==T_ROCA or g1==T_VETA) and (g2==T_ROCA or g2==T_VETA) then
                return false
            end
        end
    end
    return true
end
local function dispararA(a,enemigo)
    if a.cd>0 then return end
    if not visionLibre(a.x,a.y,enemigo.x,enemigo.y) then return end
    a.cd=a.cadencia
    local ux,uy=enemigo.x,enemigo.y
    if math.random()<a.torpeza*0.4 then   -- torpeza: fallo de punteria
        ux,uy=ux+math.random(-12,12),uy+math.random(-12,12)
    end
    proyectiles[#proyectiles+1]={x=a.x,y=a.y-4,obj=enemigo,ux=ux,uy=uy,
        vel=200,danno=2,angulo=0,vida=2}
    play("disparo",0.2)
end

local function necesidadImportante(a)
    return a.sueno>=85 or a.satisfaccion<=35 or a.o2<a.o2Max/2
        or a.vida<a.vidaMax*0.5
end
local function soltarSeleccion(a)
    for j=#selGrupo,1,-1 do
        if selGrupo[j]==a then table.remove(selGrupo,j) end
    end
    if selAstro==a then selAstro=selGrupo[1] end
end

local function actualizarAstronauta(a,dt)
    a.cd=math.max(0,a.cd-dt)
    a.flash=math.max(0,a.flash-dt)

    if a.dentro then actualizarDentro(a,dt); return end
    if not a.llamada and necesidadImportante(a) and a.valentia<0.6 then
        soltarSeleccion(a)
    end

    if tormenta.activa then
        a.estado="refugioTormenta"; a.tarea="idle"
        a.vida=a.vida-1.2*dt   -- la arena resta vida fuera
        if dist(a.x,a.y,PUERTA.x,PUERTA.y)<5 then entrarModulo(a,"refugio"); return end
        moverRecto(a,PUERTA.x,PUERTA.y,dt)
        return
    end

    if a.estado=="volverHerido" then
        if dist(a.x,a.y,PUERTA.x,PUERTA.y)<5 then entrarModulo(a,"curarse"); return end
        moverRecto(a,PUERTA.x,PUERTA.y,dt)
        return
    end
    if a.estado=="volverOrden" then
        if dist(a.x,a.y,PUERTA.x,PUERTA.y)<8 then
            a.llamada=false; a.tOrden=7; entrarModulo(a,"orden"); return
        end
        moverRecto(a,PUERTA.x,PUERTA.y,dt)
        return
    end

    -- necesidades crecientes
    a.sueno=math.min(100,a.sueno+dt*(100/260)*a.suenoNeed)
    a.satisfaccion=math.max(0,a.satisfaccion-dt*(100/300)*a.glotoneria)
    if a.satisfaccion<=0 then a.vida=a.vida-0.4*dt end
    -- oxígeno personal: fuera de la nave siempre baja;
    -- solo se repone dentro, cada uno a su tasa
    a.o2=math.max(0,a.o2-0.1125*dt)
    if a.o2<=0 then a.vida=a.vida-2*dt end
    if a.llamada then
        moverRecto(a,a.ordenX,a.ordenY,dt)
        for _,e in ipairs(alienigenas) do
            if not e.muerto and dist(a.x,a.y,e.x,e.y)<=a.rangoDisparo then
                dispararA(a,e); break
            end
        end
        if dist(a.x,a.y,a.ordenX,a.ordenY)<4 then
            a.tarea="idle"; a.llamada=nil
            -- se queda seleccionado si no tiene necesidad importante
            -- o si es valiente; si no, vuelve a su personalidad libre
            if necesidadImportante(a) and a.valentia<0.6 then
                soltarSeleccion(a)
            end
        end
        return
    end
    -- volviendo a la nave por una necesidad: camina hasta la
    -- puerta y solo entra al llegar, nada de teletransporte
    if a.estado=="volver" then
        if dist(a.x,a.y,PUERTA.x,PUERTA.y)<5 then
            entrarModulo(a,a.motivoVolver); return
        end
        moverRecto(a,PUERTA.x,PUERTA.y,dt)
        return
    end
 if a.sueno >= 95-a.suenoNeed*15 then
     a.estado="volver"; a.motivoVolver="dormir"; a.tarea="idle"
     liberarMarcasDe(a); return end
 if a.satisfaccion <= 50-a.glotoneria*15 and almacen.raciones>0.5 then
     a.estado="volver"; a.motivoVolver="comer"; a.tarea="idle"
     liberarMarcasDe(a); return end
    if a.o2<a.o2Max/2 then
        a.estado="volver"; a.motivoVolver="reponer"; a.tarea="idle"
        liberarMarcasDe(a); return end

    -- ¿entrar a dormir o comer?
    if a.sueno>=85 then
        a.estado="volver"; a.motivoVolver="dormir"; a.tarea="idle"
        liberarMarcasDe(a); return end
    if a.satisfaccion<=35 and almacen.raciones>0.5 then
        a.estado="volver"; a.motivoVolver="comer"; a.tarea="idle"
        liberarMarcasDe(a); return end

    -- alienígena cerca: combatir o huir según valentía
    local enemigo,nilD=nil,70
    for _,e in ipairs(alienigenas) do
        if not e.muerto then
            local d=dist(a.x,a.y,e.x,e.y)
            -- tras el muro de rocas no hay miedo ni combate
            if d<nilD and visionLibre(a.x,a.y,e.x,e.y) then nilD=d; enemigo=e end
        end
    end
    if enemigo then
        a.enCombate=true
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
            if a.accion=="atacar" and d>a.rangoDisparo then
                moverRecto(a,enemigo.x,enemigo.y,dt)
            elseif a.accion=="atacar" and d<34-20*a.valentia and d>0.5 then
                -- esquiva: retrocede manteniendo la distancia de respeto,
                -- poca si es valiente, mucha si es miedoso
                moverRecto(a,a.x-dx/d*24,a.y-dy/d*24,dt)
            end
            -- dudar: se queda quieto, temblando en el dibujo
            if d<=a.rangoDisparo then dispararA(a,enemigo) end
            return
        else
            a.estado="huir"
            if dist(a.x,a.y,PUERTA.x,PUERTA.y)<5 then entrarModulo(a,"refugio"); return end
            moverRecto(a,PUERTA.x,PUERTA.y,dt)
            return
        end
    elseif a.enCombate then
        -- enemigo muerto y ninguno a tiro: se deselecciona solo
        a.enCombate=nil; soltarSeleccion(a)
        a.estado="tarea"; a.tarea="idle"
    elseif a.herido and a.vida<a.vidaMax*0.8 then
        a.herido=nil; a.estado="volverHerido"; a.tarea="idle"
        liberarMarcasDe(a)
        return
    elseif a.estado~="tarea" then
        a.estado="tarea"; a.tarea="idle"
    end

    -- fatiga: trabaja peor si está cansado o miserable
    local labor=1
    if a.sueno>75 or a.satisfaccion<25 then labor=0.6 end

    -- tareas
    if a.tarea=="orden" then
        if a.entrarAlLlegar and dist(a.x,a.y,PUERTA.x,PUERTA.y)<14 then
            a.entrarAlLlegar=nil; a.llamada=false; a.tarea="idle"
            entrarModulo(a,"orden"); return
        end
        if moverRecto(a,a.ordenX,a.ordenY,dt) then a.tarea="idle" end
        return
    end
    if a.tarea=="reparar" then
        if base.vida>=base.vidaMax then
            a.tarea="idle"; return
        end
        if moverRecto(a,PUERTA.x+10,PUERTA.y+6,dt)
           or dist(a.x,a.y,PUERTA.x+10,PUERTA.y+6)<6 then
            a.tAccion=a.tAccion+dt*labor
            if a.tAccion>=2 then
                a.tAccion=0
                if almacen.metal>=2 and almacen.piedra>=2 then
                    almacen.metal=almacen.metal-2
                    almacen.piedra=almacen.piedra-2
                    base.vida=math.min(base.vidaMax,base.vida+10)
                    explosionParticulas(PUERTA.x,PUERTA.y-20,{0,0,0},2,16)
                    play("construir",0.15)
                else
                    flotanteCentro("FALTAN RECURSOS",{0,0,0}); a.tarea="idle"
                end
            end
        end
        return
    end
    if a.tarea=="repararInv" then
        local ed=edificioEn(a.txObj,a.tyObj)
        if not ed or ed.vida>=60 then a.tarea="idle"; return end
        local adj=adyacenteLibre(a.txObj,a.tyObj,a)
        if adj and moverRecto(a,adj.tx*T+8,MAPA_OY+adj.ty*T+8,dt) then
            a.tAccion=a.tAccion+dt*labor
            if a.tAccion>=2 then
                a.tAccion=0
                if almacen.piedra>=1 then
                    almacen.piedra=almacen.piedra-1
                    ed.vida=math.min(60,ed.vida+10)
                    play("construir",0.15)
                else a.tarea="idle" end
            end
        end
        return
    end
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
            -- losa agotada: a entregar lo minado, no a otra marca
            a.tarea=(a.carga.piedra+a.carga.metal>0) and "depositar" or "idle"
            return
        end
        local lleno=(esPiedra and a.carga.piedra>=12) or (not esPiedra and a.carga.metal>=6)
        if lleno then a.tarea="depositar"; return end
        local adj=adyacenteLibre(a.txObj,a.tyObj,a)
        if not adj then a.tarea="idle"; return end
        a.txPuesto,a.tyPuesto=adj.tx,adj.ty
        if moverRecto(a,adj.tx*T+8,MAPA_OY+adj.ty*T+8,dt) then
            a.tAccion=a.tAccion+dt*labor
            local ciclo=esPiedra and 2.2 or 2.6
            if a.tAccion>=ciclo then
                a.tAccion=0
                if math.random()<a.torpeza*0.3 then
                    explosionParticulas(a.txObj*T+8,MAPA_OY+a.tyObj*T+8,{0,0,0},6,20)
                else
                    if esPiedra then
                        a.carga.piedra=a.carga.piedra+3
                        explosionParticulas(a.txObj*T+8,MAPA_OY+a.tyObj*T+8,{0,0,0},6,20)
                        a.nodosHP=(a.nodosHP or 0)+1
                        if a.nodosHP>=3 then
                            a.nodosHP=0; gridSet(a.txObj,a.tyObj,T_SUELO)
                            versionGrid=versionGrid+1; renderMapa()
                        end
                    else
                        a.carga.metal=a.carga.metal+2
                        explosionParticulas(a.txObj*T+8,MAPA_OY+a.tyObj*T+8,{0,0,0},6,20)
                        a.nodosHP=(a.nodosHP or 0)+1
                        if a.nodosHP>=4 then
                            a.nodosHP=0; gridSet(a.txObj,a.tyObj,T_SUELO)
                            versionGrid=versionGrid+1; renderMapa()
                        end
                    end
                end
            end
        end
        return
    end

    if a.tarea=="recoger" then
        local i=abonoEn(a.txObj,a.tyObj)
        if not i then a.tarea="idle"; return end
        local ab=abonos[i]
        local adj=adyacenteLibre(a.txObj,a.tyObj,a)
        if not adj then a.tarea="idle"; return end
        a.txPuesto,a.tyPuesto=adj.tx,adj.ty
        if moverRecto(a,adj.tx*T+8,MAPA_OY+adj.ty*T+8,dt)
           or dist(a.x,a.y,ab.x,ab.y)<20 then
            almacen.abono=almacen.abono+10
            flotanteEn(ab.x,ab.y-8,"+ABONO",{0,0,0})
            table.remove(abonos,i)
            local mi=marcaEn(a.txObj,a.tyObj); if mi then quitarMarca(mi) end
            a.tarea="idle"
        end
        return
    end
    if a.tarea=="cultivar" then
        local iv=edificioEn(a.txObj,a.tyObj)
        if not iv or iv.tipo~="invernadero" then a.tarea="idle"; return end
        if almacen.abono<=0 then a.tarea="idle"; return end
        local adj=adyacenteLibre(a.txObj,a.tyObj,a)
        if not adj then a.tarea="idle"; return end
        a.txPuesto,a.tyPuesto=adj.tx,adj.ty
        if moverRecto(a,adj.tx*T+8,MAPA_OY+adj.ty*T+8,dt) then
            a.tAccion=a.tAccion+dt*labor
            if a.tAccion>=3 then
                a.tAccion=0
                for i=1,4 do
                    local sl=iv.slots[i]
                    if sl and sl.etapa<2 then
                        sl.t=sl.t+10
                        explosionParticulas(iv.x,iv.y,{0,0,0},3,16)
                        break
                    elseif sl and sl.etapa==2 then
                        sl.etapa=1; sl.t=40
                        almacen.raciones=math.min(CAP_RAC,almacen.raciones+2)
                        flotanteEn(iv.x,iv.y-8,"COSECHA +2",{0,0,0})
                        explosionParticulas(iv.x,iv.y,{0,0,0},5,22)
                        break
                    end
                end
            end
        end
        return
    end


    if a.tarea=="plataforma" then
        -- construir la plataforma en su losa, 20 segundos;
        -- el coste se paga al empezar, no al marcar
        local px,py=a.txObj*T+8,MAPA_OY+a.tyObj*T+8
        if moverRecto(a,px,py+10,dt) or dist(a.x,a.y,px,py+10)<6 then
            local marca=marcas[marcaEn(a.txObj,a.tyObj) or 0]
            if not (marca and marca.pagada) then
                if almacen.piedra<COSTE_PLATAFORMA.piedra or almacen.metal<COSTE_PLATAFORMA.metal then
                    play("error",0.4); flotanteCentro("FALTAN RECURSOS",{0,0,0})
                    local i=marcaEn(a.txObj,a.tyObj); if i then quitarMarca(i) end
                    a.tarea="idle"; return
                end
                almacen.piedra=almacen.piedra-COSTE_PLATAFORMA.piedra
                almacen.metal=almacen.metal-COSTE_PLATAFORMA.metal
                if marca then marca.pagada=true end
            end
            a.tAccion=a.tAccion+dt*labor
            if math.random()<dt*4 then
                explosionParticulas(px,py,{0,0,0},2,16)
                play("construir",0.15)
            end
            if a.tAccion>=20 then
                a.tarea="idle"; a.tAccion=0
                plataforma={x=px,y=py}
                sustitutos=math.max(0,sustitutos-1)
                capsulas[#capsulas+1]={t=3,fase="espera",x=px,y=py}
                local i=marcaEn(a.txObj,a.tyObj); if i then quitarMarca(i) end
                flotanteCentro("PLATAFORMA LISTA",{0,0,0}); play("mejora",0.6)
            end
        end
        return
    end

    if a.tarea=="construir" then
        -- levantar la torre en su losa, 10 segundos;
        -- el coste se paga al empezar, no al marcar
        local px,py=a.txObj*T+8,MAPA_OY+a.tyObj*T+8
        local cerca=dist(a.x,a.y,px,py)<22
        if cerca or moverRecto(a,px,py,dt) then
            local marca=marcas[marcaEn(a.txObj,a.tyObj) or 0]
            local def=DEF_EDIFICIOS.torre
            if not (marca and marca.pagada) then
                if almacen.piedra<def.piedra or almacen.metal<def.metal then
                    play("error",0.4); flotanteCentro("FALTAN RECURSOS",{0,0,0})
                    local i=marcaEn(a.txObj,a.tyObj); if i then quitarMarca(i) end
                    a.tarea="idle"; return
                end
                almacen.piedra=almacen.piedra-def.piedra
                almacen.metal=almacen.metal-def.metal
                if marca then marca.pagada=true end
            end
            a.tAccion=a.tAccion+dt*labor
            if math.random()<dt*4 then
                explosionParticulas(px,py,{0,0,0},2,16)
                play("construir",0.15)
            end
            if a.tAccion>=10 then
                a.tarea="idle"; a.tAccion=0
                local e={tipo="torre",tx=a.txObj,ty=a.tyObj,
                    x=px,y=py,slots={},cd=0,vida=60}
                torres[#torres+1]=e
                edificiosEnTile[a.tyObj+1][a.txObj+1]=e
                versionGrid=versionGrid+1
                local i=marcaEn(a.txObj,a.tyObj); if i then quitarMarca(i) end
                flotanteCentro("TORRE LISTA",{0,0,0}); play("mejora",0.6)
            end
        end
        return
    end

    if a.tarea=="depositar" then
        -- a la puerta, abre, desaparece dentro y vuelve a salir:
        -- la entrega ocurre al entrar, en entrarModulo
        if dist(a.x,a.y,PUERTA.x,PUERTA.y)<5 then
            a.tarea="idle"; a.tDeposito=0.8
            entrarModulo(a,"depositar")
        else
            moverRecto(a,PUERTA.x,PUERTA.y,dt)
        end
        return
    end
end

-- ================= ENERGÍA Y PLANTAS =================
-- La nave simula panel solar y cultivo hidroponico internos:
-- energia para sus sistemas y oxigeno/comida justitos para dos.
-- Con cinco colonos la reserva baja sola: hay que cultivar fuera.
local NAVE_ENERGIA = 16  -- el panel de la nave da de sobra
local NAVE_O2 = 0.44        -- dos colonos de soporte vital
local NAVE_RACIONES = 0.04  -- dos colonos de comida

local function actualizarEnergia()
    local prod=NAVE_ENERGIA+#paneles*3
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
        local obreros=0
        for _,a in ipairs(astronautas) do
            if not a.dentro and a.tarea=="cultivar"
               and a.txObj==iv.tx and a.tyObj==iv.ty
               and dist(a.x,a.y,iv.x,iv.y)<24 then
                obreros=obreros+1
            end
        end
        if obreros==0 or almacen.abono<=0 then
            -- sin colono trabajando, o sin abono: paralizado
        else
        almacen.abono=math.max(0,almacen.abono-obreros*dt*0.5)
        for i=1,4 do
            local s=iv.slots[i]
            if not s then
                iv.slots[i]={etapa=0,t=0}
                explosionParticulas(iv.x,iv.y,{0,0,0},4,20)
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
                    almacen.oxigeno=math.min(CAP_O2,almacen.oxigeno+0.12*dt*f*difCultivos)
                    almacen.raciones=math.min(CAP_RAC,almacen.raciones+0.015*dt*f*difCultivos)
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
    -- construir tambien puede sellar: se sale minando
    if not esConstruible(tx,ty) then play("error",0.4); return end
    if tipo=="plataforma" then
        -- dos requisitos: que falte un colono y los materiales;
        -- se marca como el invernadero y un colono la construye
        if sustitutos<=0 then
            play("error",0.4)
            flotanteCentro("SIN BAJAS: NO HACE FALTA PLATAFORMA",{0,0,0}); return
        end
        if plataforma or marcaEn(tx,ty) then play("error",0.4); return end
        for _,m in ipairs(marcas) do
            if m.plataforma then play("error",0.4); return end
        end
        if almacen.piedra<def.piedra or almacen.metal<def.metal then
            play("error",0.4); flotanteCentro("PLATAFORMA: 40 PIEDRA 25 METAL",{0,0,0}); return
        end
        if cupoLleno() then return end
        marcas[#marcas+1]={tx=tx,ty=ty,dueno=nil,plataforma=true}
        modoConstruccion=nil
        play("construir",0.35); return
    end
    if tipo=="torre" then
        local nTorres=#torres
        for _,m in ipairs(marcas) do if m.edificio=="torre" then nTorres=nTorres+1 end end
        if nTorres>=5 then
            play("error",0.4); flotanteCentro("MAXIMO 5 TORRES",{0,0,0}); return
        end
        if tx>10 then
            play("error",0.4); flotanteCentro("TORRE: DEMASIADO LEJOS DE LA NAVE",{0,0,0}); return
        end
        -- la torre no aparece sola: se marca y un colono
        -- sale a construirla, ocupando una de las 5 ordenes
        if marcaEn(tx,ty) then play("error",0.4); return end
        if almacen.piedra<def.piedra or almacen.metal<def.metal then
            play("error",0.4); flotanteEn(tx*T+8,MAPA_OY+ty*T-4,"FALTAN RECURSOS",{0,0,0}); return
        end
        if cupoLleno() then return end
        marcas[#marcas+1]={tx=tx,ty=ty,dueno=nil,edificio="torre"}
        modoConstruccion=nil
        play("construir",0.35); return
    end
    if not gastar(def) then play("error",0.4); flotanteEn(tx*T+8,MAPA_OY+ty*T-4,"FALTAN RECURSOS",{0,0,0}); return end
    local e={tipo=tipo,tx=tx,ty=ty,x=tx*T+T/2,y=MAPA_OY+ty*T+T/2,slots={}}
    if tipo=="invernadero" then e.vida=60; invernaderos[#invernaderos+1]=e
    else paneles[#paneles+1]=e end
    edificiosEnTile[ty+1][tx+1]=e
    versionGrid=versionGrid+1
    play("construir",0.5)
    explosionParticulas(e.x,e.y,{0,0,0},8,40)
end

-- ================= ALIENÍGENAS (insectoides) =================
local function actualizarAliens(dt)
    -- aparición aleatoria por la oquedad (generador en enemigos.lua)
    -- tope de 5 enemigos vivos en total, como los 5 colonos
    local yc=MAPA_OY+((CUEVA_Y0+CUEVA_Y1)/2)*T+8
    local nuevo=#alienigenas<5
        and enemigos.update(dt/difTiempo,tiempo,(COLS-2)*T+8,yc) or nil
    if nuevo then alienigenas[#alienigenas+1]=nuevo; play("alien",0.35) end
    -- rampa de dificultad: calma hasta el sol 5, y entre el 5
    -- y el 6 los bichos se aceleran y paran menos
    local rampa=clamp(tiempo/120-5,0,1)

    for i=#alienigenas,1,-1 do
        local e=alienigenas[i]
        if e.muerto then table.remove(alienigenas,i)
        else
            e.flash=math.max(0,e.flash-dt)
            -- encerrado en burbuja: si en 25 s no se acerca a la
            -- colonia, se abre paso comiendo la roca de al lado
            local dPuerta=dist(e.x,e.y,PUERTA.x,PUERTA.y)
            if not e.mejorD or dPuerta<e.mejorD-8 then
                e.mejorD=dPuerta; e.tEncierro=0
            else
                e.tEncierro=(e.tEncierro or 0)+dt
            end
            if e.tEncierro>25 and dPuerta>60 then
                local etx,ety=math.floor(e.x/16),math.floor((e.y-MAPA_OY)/16)
                local bx,by,bd=nil,nil,math.huge
                for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
                    local gx,gy=etx+d[1],ety+d[2]
                    local g=gridGet(gx,gy)
                    if g==T_ROCA or g==T_VETA then
                        local dd=dist(gx*16+8,MAPA_OY+gy*16+8,PUERTA.x,PUERTA.y)
                        if dd<bd then bd=dd; bx,by=gx,gy end
                    end
                end
                if bx then
                    e.tComerEncierro=(e.tComerEncierro or 0)+dt
                    if e.tComerEncierro>8 then
                        gridSet(bx,by,T_SUELO); versionGrid=versionGrid+1
                        renderMapa(); e.tEncierro=0; e.tComerEncierro=0
                        e.mejorD=nil
                        explosionParticulas(bx*16+8,MAPA_OY+by*16+8,{0,0,0},6,30)
                    end
                else e.tEncierro=0 end
            end
            -- personalidad: cada bicho nace con su paciencia, y
            -- de principio todos tienden mucho a quedarse quietos
            if not e.paciencia then
                e.paciencia=0.35+math.random()*0.40
                e.velBase=e.vel
            end
            e.vel=e.velBase*(1+0.35*rampa)
            e.quieto=math.max(0,(e.quieto or 0)-dt)
            -- en la parada se espeja de vez en cuando, como si
            -- mirara a un lado y a otro decidiendo su ruta
            if e.quieto>0 and not e.presa then
                e.tMira=(e.tMira or 0)-dt
                if e.tMira<=0 then
                    e.dir=-(e.dir or -1)
                    e.tMira=0.8+math.random()*1.4
                end
            end
            if e.quieto<=0 or e.presa then
                e.anim=e.anim+dt*(e.vel/8)*6
            end
            e.cd=math.max(0,e.cd-dt)
            if e.tipo=="bruto" and e.presa and not e.presa.dentro then
                e.cdDisparo=math.max(0,(e.cdDisparo or 0)-dt)
                local d=dist(e.x,e.y,e.presa.x,e.presa.y)
                if e.cdDisparo<=0 and d>20 and d<70 then
                    local libre=true
                    for t=0.15,0.85,0.15 do
                        local gx=math.floor((e.x+(e.presa.x-e.x)*t)/16)
                        local gy=math.floor((e.y+(e.presa.y-e.y)*t)/16)
                        local g=gridGet(gx,gy)
                        if g==T_ROCA or g==T_VETA then libre=false break end
                    end
                    if libre then
                        e.cdDisparo=2.5
                        proyectiles[#proyectiles+1]={x=e.x,y=e.y-4,
                            obj=e.presa,ux=e.presa.x,uy=e.presa.y,
                            vel=120,danno=8,angulo=0,vida=2,enemigo=true}
                        play("disparo",0.15)
                    end
                end
            end
            -- merodeo paciente: pasea por casillas libres, a veces
            -- vuelve sobre sus pasos, y solo caza si un colono
            -- exterior entra en su radio de cercania (56); lo
            -- pierde a los 72. Hacia la nave solo va si la ve
            -- (puerta a menos de 80) o en un 3% de sus paseos
            if e.presa and (e.presa.dentro or e.presa.vida<=0
                or dist(e.x,e.y,e.presa.x,e.presa.y)>72) then
                e.presa=nil
            end
            local come=e.tipo=="comepiedras"
                or e.tipo=="comeminerales"
                or e.tipo=="comecultivos"
                or e.tipo=="comepaneles"
            if not e.presa and not come then
                local nilD=56
                for _,a in ipairs(astronautas) do
                    if not a.dentro then
                        local d=dist(e.x,e.y,a.x,a.y)
                        if d<nilD then nilD=d; e.presa=a end
                    end
                end
                if e.presa then
                    e.px,e.py,e.antesX,e.antesY,e.quieto=nil,nil,nil,nil,0
                    e.decidiendo=false
                end
            end
            local tgt=e.presa
            local tx,ty
            if come then
                -- no caza gente: busca su comida y se la come;
                -- losa de piedra/metal o edificio de su dieta
                local dieta=nil
                if e.tipo=="comepiedras" then dieta=T_ROCA
                elseif e.tipo=="comeminerales" then dieta=T_VETA end
                local edDieta=e.tipo=="comecultivos"
                    and "invernadero" or "torre"
                local comidaValida=e.txComida and ((dieta
                    and gridGet(e.txComida,e.tyComida)==dieta)
                    or (not dieta and edificioEn(e.txComida,e.tyComida)
                        and edificioEn(e.txComida,e.tyComida).tipo==edDieta))
                if not comidaValida then
                    e.txComida,e.tComer=nil,0
                    local mejorD=1e9
                    -- cada comedor reclama su comida: si otro ya va
                    -- a por esa losa, este busca la siguiente
                    local function reclamada(gx,gy)
                        for _,o in ipairs(alienigenas) do
                            if o~=e and not o.muerto
                               and o.txComida==gx and o.tyComida==gy then
                                return true
                            end
                        end
                        return false
                    end
                    if dieta then
                        for gy=0,FILAS-1 do for gx=0,COLS-1 do
                            if gridGet(gx,gy)==dieta and not reclamada(gx,gy) then
                                local d=dist(e.x,e.y,gx*T+8,MAPA_OY+gy*T+8)
                                if d<mejorD then
                                    mejorD=d; e.txComida,e.tyComida=gx,gy
                                end
                            end
                        end end
                    else
                        local lista=edDieta=="invernadero"
                            and invernaderos or torres
                        for _,ed in ipairs(lista) do
                            local d=reclamada(ed.tx,ed.ty) and 1e9
                                or dist(e.x,e.y,ed.x,ed.y)
                            if d<mejorD then
                                mejorD=d; e.txComida,e.tyComida=ed.tx,ed.ty
                            end
                        end
                    end
                end
                if e.txComida then
                    local cx,cy=e.txComida*T+8,MAPA_OY+e.tyComida*T+8
                    if dist(e.x,e.y,cx,cy)<20 then
                        tx,ty=e.x,e.y  -- pegado a la losa: a comer
                        e.dir=cx>=e.x and 1 or -1
                        e.tComer=(e.tComer or 0)+dt
                        e.tChispa=(e.tChispa or 0)-dt
                        if e.tChispa<=0 then
                            e.tChispa=0.4
                            explosionParticulas(cx,cy,{0,0,0},4,18)
                        end
                        local tiempoComer=16
                        if dieta==T_ROCA then tiempoComer=12
                        elseif not dieta then
                            tiempoComer=edDieta=="invernadero" and 18 or 10
                        end
                        if e.tComer>=tiempoComer then
                            if dieta then
                                gridSet(e.txComida,e.tyComida,T_SUELO)
                            else
                                local lista=edDieta=="invernadero"
                                    and invernaderos or torres
                                for li=#lista,1,-1 do
                                    if lista[li].tx==e.txComida
                                        and lista[li].ty==e.tyComida then
                                        table.remove(lista,li)
                                    end
                                end
                                edificiosEnTile[e.tyComida+1][e.txComida+1]=nil
                                explosionParticulas(cx,cy,{0,0,0},12,40)
                                play("base",0.5)
                            end
                            for mi=#marcas,1,-1 do
                                if marcas[mi].tx==e.txComida
                                    and marcas[mi].ty==e.tyComida then
                                    quitarMarca(mi)
                                end
                            end
                            e.txComida,e.tComer=nil,0
                            versionGrid=versionGrid+1; renderMapa()
                        end
                    else
                        tx,ty=cx,cy
                    end
                elseif e.tipo=="comepiedras" then
                    -- sin piedras que comer, caza colonos: el hambre
                    -- le cambia la dieta hasta que haya piedra
                    local presa,mejorD=nil,1e9
                    for _,a in ipairs(astronautas) do
                        if not a.dentro then
                            local d=dist(e.x,e.y,a.x,a.y)
                            if d<mejorD then mejorD=d; presa=a end
                        end
                    end
                    if presa then tx,ty=presa.x,presa.y
                    else tx,ty=e.x,e.y end
                else
                    -- sin comida: no esperar en la cueva, merodear
                    -- hacia la colonia como los demas
                    if not e.px then
                        e.px=math.random(40,200)
                        e.py=MAPA_OY+math.random(10,FILAS*T-10)
                    end
                    tx,ty=e.px,e.py
                    if dist(e.x,e.y,tx,ty)<8 then e.px,e.py=nil,nil end
                end
                -- no caza, pero defiende su comida a mordiscos
                -- si un colono se le pega demasiado
                if e.cd<=0 then
                    for _,a in ipairs(astronautas) do
                        if not a.dentro
                            and dist(e.x,e.y,a.x,a.y)<14 then
                            e.cd=e.cad
                            a.vida=a.vida-8; a.flash=0.15
                            a.herido=true
                            explosionParticulas(a.x,a.y,{0,0,0},3,25)
                            break
                        end
                    end
                end
            elseif tgt then
                tx,ty=tgt.x,tgt.y
            elseif dist(e.x,e.y,PUERTA.x,PUERTA.y)<80 then
                e.quieto=0; e.decidiendo=false
                tx,ty=PUERTA.x,PUERTA.y   -- ve la nave: va a por ella
            else
                if not e.px and e.quieto<=0 then
                    e.desdeX,e.desdeY=e.x,e.y
                    -- si viene de una parada, echa a andar hacia
                    -- donde miraba al final, o arriba/abajo
                    local rumbo=e.decidiendo and (e.dir or -1) or nil
                    local vueltaOk=e.antesX and (not rumbo
                        or (e.antesX-e.x)*rumbo>8
                        or math.abs(e.antesX-e.x)<=16)
                    if math.random()<e.paciencia*(1-0.5*rampa) then
                        e.quieto=(2+math.random()*(3+e.paciencia*8))
                            *(1-0.5*rampa)
                        e.decidiendo=true; e.tMira=0.8+math.random()*1.4
                    elseif vueltaOk and math.random()<0.25 then
                        e.decidiendo=false
                        e.px,e.py=e.antesX,e.antesY  -- vuelta atras
                        e.antesX,e.antesY=nil,nil
                    else
                        e.decidiendo=false
                        -- nueva casilla de paseo; en un 30% tira
                        -- hacia la colonia: nave o cultivos
                        local haciaColonia=math.random()<0.30
                        local dPuerta=dist(e.x,e.y,PUERTA.x,PUERTA.y)
                        for _=1,24 do
                            local gx,gy=math.random(0,COLS-1),math.random(0,FILAS-1)
                            local x,y=gx*T+8,MAPA_OY+gy*T+8
                            local d=dist(e.x,e.y,x,y)
                            local cercaCultivo=false
                            for _,iv in ipairs(invernaderos) do
                                if dist(x,y,iv.x,iv.y)<48 then
                                    cercaCultivo=true; break
                                end
                            end
                            if not esSolido(gx,gy)
                                and d>=24+8*rampa and d<=80+32*rampa
                                and (haciaColonia or not rumbo
                                    or (x-e.x)*rumbo>8
                                    or math.abs(x-e.x)<=16)
                                and (not haciaColonia or cercaCultivo
                                    or dist(x,y,PUERTA.x,PUERTA.y)<dPuerta-16) then
                                e.px,e.py=x,y; break
                            end
                        end
                        if not e.px then e.px,e.py=e.x,e.y end
                    end
                end
                tx,ty=e.px or e.x,e.py or e.y
            end
            local dx,dy=tx-e.x,ty-e.y
            local d=math.sqrt(dx*dx+dy*dy)
            if d>0.5 then e.dir=dx>0 and 1 or -1 end

            if tgt and d<e.tam+5 then
                if e.cd<=0 then
                    e.cd=e.cad
                    tgt.vida=tgt.vida-e.danno; tgt.flash=0.15; tgt.herido=true
                    explosionParticulas(tgt.x,tgt.y,{0,0,0},3,25)
                end
            elseif not tgt and not come
                and dist(e.x,e.y,PUERTA.x,PUERTA.y)<18 then
                if e.cd<=0 then
                    e.cd=e.cad
                    base.vida=base.vida-e.danno
                    flotanteEn(PUERTA.x,PUERTA.y-14,"-"..e.danno,{1,0.3,0.3})
                    play("base",0.6); shake=math.max(shake,0.3)
                    if base.vida<=0 then
                        base.vida=0; estado=MODO_FIN; motivoFin="base"
                        play("derrota",0.8); return
                    end
                end
            else
                -- los bichos detectan las cajas: misma colision y
                -- mismas rutas por casillas que los colonos
                e.esAlien=true
                if moverRecto(e,tx,ty,dt) and not tgt and e.px then
                    -- llego: recuerda de donde venia, por si vuelve
                    e.antesX,e.antesY=e.desdeX,e.desdeY
                    e.px,e.py=nil,nil
                end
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
                    if p.obj.vida<=0 and not p.enemigo then
                        p.obj.muerto=true
                        abonos[#abonos+1]={x=math.floor(p.obj.x/16)*16+8,
                            y=MAPA_OY+math.floor((p.obj.y-MAPA_OY)/16)*16+8,t=120}
                        explosionParticulas(p.obj.x,p.obj.y,p.obj.color,10,50)
                        play("muerte",0.4)
                    end
                end
                explosionParticulas(tx,ty,{0,0,0},3,30)
                table.remove(proyectiles,i)
            else
                local nx,ny=p.x+dx/d*paso,p.y+dy/d*paso
                local g=gridGet(math.floor(nx/16),math.floor(ny/16))
                local ed=p.enemigo and edificioEn(math.floor(nx/16),math.floor((ny-MAPA_OY)/16))
                if ed and (ed.tipo=="torre" or ed.tipo=="invernadero") then
                    ed.vida=ed.vida-p.danno
                    explosionParticulas(nx,ny,{0,0,0},3,30)
                    if ed.vida<=0 then
                        edificiosEnTile[ed.ty+1][ed.tx+1]=nil
                        local lista=ed.tipo=="torre" and torres or invernaderos
                        for j=#lista,1,-1 do if lista[j]==ed then table.remove(lista,j) end end
                        flotanteEn(ed.x,ed.y-8,ed.tipo=="torre" and "TORRE CAIDA" or "INVERNADERO CAIDO",{0,0,0})
                        play("muerte",0.4)
                    end
                    table.remove(proyectiles,i)
                elseif g==T_ROCA or g==T_VETA then
                    explosionParticulas(nx,ny,{0,0,0},3,30)
                    table.remove(proyectiles,i)
                else p.x,p.y=nx,ny end
            end
        end
    end
end

-- ================= UPDATE MUNDO =================
local function actualizarTormenta(dt)
    if tormenta.activa then
        tormenta.t=tormenta.t-dt
        -- siembra poco a poco mientras dura: nada de popup al final,
        -- las rocas van apareciendo tapadas por la propia tormenta
        tormenta.tSiembra=tormenta.tSiembra-dt
        if tormenta.tSiembra<=0 and tormenta.puestos<tormenta.meta then
            tormenta.tSiembra=tormenta.dur/tormenta.meta
            for intento=1,60 do
                local tx=math.random(0,COLS-3)
                local ty=math.random(0,FILAS-1)
                if gridGet(tx,ty)==T_SUELO and not enPlaza(tx,ty)
                   and not cercaCasa(tx,ty) then
                    gridSet(tx,ty,math.random()<0.65 and T_ROCA or T_VETA)
                    -- si cae encima de un bicho, lo aplasta:
                    -- la ruleta de la tormenta tambien mata
                    for _,e in ipairs(alienigenas) do
                        if not e.muerto
                           and math.floor(e.x/16)==tx
                           and math.floor((e.y-MAPA_OY)/16)==ty then
                            e.muerto=true
                            explosionParticulas(e.x,e.y,{0,0,0},10,50)
                            play("muerte",0.4)
                        end
                    end
                    -- y si cae en un edificio, lo machaca
                    local ed=edificioEn(tx,ty)
                    if ed then
                        edificiosEnTile[ty+1][tx+1]=nil
                        local lista=ed.tipo=="torre" and torres or invernaderos
                        for j=#lista,1,-1 do if lista[j]==ed then table.remove(lista,j) end end
                        explosionParticulas(ed.x,ed.y,{0,0,0},12,50)
                        flotanteEn(ed.x,ed.y-8,ed.tipo=="torre" and "TORRE APLASTADA" or "INVERNADERO APLASTADO",{0,0,0})
                        play("muerte",0.4)
                    end
                    tormenta.puestos=tormenta.puestos+1
                    versionGrid=versionGrid+1; renderMapa()
                    break
                end
            end
        end
        if tormenta.t<=0 then
            tormenta.activa=false
            tormenta.proxima=(45+math.random()*150)/difTormenta
            flotanteCentro("LA TORMENTA DEJA ROCAS Y MINERALES",{1,0.85,0.5})
        end
    else
        tormenta.proxima=tormenta.proxima-dt
        if tormenta.proxima<=0 then
            tormenta.activa=true
            tormenta.dur=6+math.random()*16
            tormenta.t=tormenta.dur
            -- mas larga, mas deja: el total se reparte en la duracion
            -- dos clases de tormenta: de pocas piedras y de
            -- muchas; las de muchas pueden dejar zonas
            -- incomunicadas, que colonos y bichos minan
            if math.random()<0.5 then
                tormenta.meta=math.floor(2+tormenta.dur*0.45)
            else
                tormenta.meta=math.floor(8+tormenta.dur*1.1)
            end
            tormenta.puestos=0
            tormenta.tSiembra=tormenta.dur/tormenta.meta
            flotanteCentro("TORMENTA: TODOS A LA NAVE",{1,0.7,0.4})
        end
    end
end

local function updateMundo(dt)
    tiempo=tiempo+dt
    actualizarEnergia()
    actualizarPlantas(dt)
    for i=#abonos,1,-1 do
        abonos[i].t=(abonos[i].t or 120)-dt
        if abonos[i].t<=0 then table.remove(abonos,i) end
    end
    actualizarTormenta(dt)
    limpiarMarcas()
    if #marcas==0 and not avisoMarcas and tiempo>8 then
        avisoMarcas=true
        flotanteCentro("MARCA ROCAS O VETAS CON CLICK",{0,0,0})
    elseif #marcas>0 then avisoMarcas=false end

    -- soporte vital de la base
    almacen.oxigeno=math.min(CAP_O2,almacen.oxigeno+NAVE_O2*dt)
    almacen.raciones=math.min(CAP_RAC,almacen.raciones+NAVE_RACIONES*dt)
    almacen.oxigeno=math.max(0,almacen.oxigeno-#astronautas*0.055*dt)
    if almacen.oxigeno<=0 then
        for _,a in ipairs(astronautas) do
            if a.dentro or a.o2<=0 then a.vida=a.vida-1*dt end
        end
    end

    for _,a in ipairs(astronautas) do actualizarAstronauta(a,dt) end
    -- bajas y limpieza de selección
    for i=#astronautas,1,-1 do
        local a=astronautas[i]
        if a.vida<=0 then
            if not a.dentro then
                explosionParticulas(a.x,a.y,{0,0,0},10,50)
                flotanteEn(a.x,a.y-8,"PERDIDO "..a.nombre,{0,0,0})
            else
                flotanteEn(PUERTA.x,PUERTA.y-14,"PERDIDO "..a.nombre,{0,0,0})
            end
            if selAstro==a then selAstro=nil end
            for j=#selGrupo,1,-1 do
                if selGrupo[j]==a then table.remove(selGrupo,j) end
            end
            sustitutos=sustitutos+1
            flotanteCentro("BOTON 3: PLATAFORMA DE ATERRIZAJE",{0,0,0})
         liberarMarcasDe(a)
            table.remove(astronautas,i)
        end
    end

    -- capsulas de sustituto: caen, se estrellan y sale el nuevo
    for i=#capsulas,1,-1 do
        local c=capsulas[i]
        if c.fase=="espera" then
            c.t=c.t-dt
            if c.t<=0 then
                c.x=c.x or 160; c.y=c.y or 100
                c.fase="cae"; c.alt=90
                flotanteCentro("CAPSULA EN CAMINO",{0,0,0})
            end
        elseif c.fase=="cae" then
            c.alt=c.alt-55*dt
            if c.alt<=0 then
                explosionParticulas(c.x,c.y,{0,0,0},16,60)
                shake=math.max(shake,0.35); play("base",0.6)
                plataforma=nil   -- la plataforma se destruye al aterrizar
                local a=crearAstronauta()
                a.x,a.y=c.x,c.y
                flotanteCentro("LLEGA "..a.nombre,{0,0,0})
                table.remove(capsulas,i)
            end
        end
    end

    actualizarAliens(dt)
    if estado~=MODO_JUGAR then return end
    for _,t in ipairs(torres) do
        t.cd=math.max(0,t.cd-dt)
        if t.cd<=0 then
            local mejor,bd=nil,70
            for _,e in ipairs(alienigenas) do
                if not e.muerto then
                    local d=dist(t.x,t.y,e.x,e.y)
                    if d<bd and visionLibre(t.x,t.y,e.x,e.y) then
                        bd=d; mejor=e
                    end
                end
            end
            if mejor then
                t.cd=1.2
                proyectiles[#proyectiles+1]={x=t.x,y=t.y-6,obj=mejor,
                    ux=mejor.x,uy=mejor.y,vel=200,danno=3,angulo=0,vida=2}
                play("disparo",0.15)
            end
        end
    end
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

    if #astronautas==0 and #capsulas==0 then
        estado=MODO_FIN; motivoFin="tripulacion"; play("derrota",0.8)
    end
end

-- ================= NUEVO JUEGO =================
local function nuevoJuego()
    math.randomseed(os.time())
    semillaMapa=math.random(1,99999)
    construirMapa(); renderMapa()
    almacen={piedra=0,metal=0,raciones=50,oxigeno=150,abono=20}
    abonos={}
    CAP_O2=200
    base={vida=math.floor(150*difCasco),vidaMax=math.floor(150*difCasco),nivel=1,radioOxigeno=42}
    astronautas,invernaderos,paneles,alienigenas,torres={},{},{},{},{}
    capsulas={}; sustitutos=0; plataforma=nil
    proyectiles,particulas={},{}
    edificiosEnTile={}
    for ty=1,FILAS do edificiosEnTile[ty]={} end
    crearAstronauta("LUNA9","TRISTE")
    crearAstronauta("KIRV","ALEGRE")
    crearAstronauta("KORVIN","ALEGRE")
    crearAstronauta("KAPITAN3")
    crearAstronauta("LOCO21")
    tiempo,shake,doorT,zzT=0,0,0,0
    enemigos.reset()
    modoConstruccion=nil; selAstro=nil; selGrupo={}; arrastre=nil; selNave=false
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
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",x+24,y+2,1,8)
    local ond=math.floor(tiempoUI*4)%2
    love.graphics.setColor(1,0,0,1); love.graphics.rectangle("fill",x+25,y+2+ond,3,2)
    -- placa solar de la nave, parte de su grafico, junto a la cupula
    local px,py=x+30,y
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",px+6,py+9,4,5)
    love.graphics.rectangle("fill",px+2,py+3,12,6)
    love.graphics.setColor(1,0,0,1)
    for i=0,2 do love.graphics.rectangle("fill",px+5+i*3,py+3,1,6) end
    love.graphics.rectangle("fill",px+2,py+6,12,1)
    local b=math.floor(tiempoUI*2)%4
    love.graphics.rectangle("fill",px+3+b*3,py+4,1,4)
    if base.vida<base.vidaMax then barra(x+4,y-6,40,3,base.vida/base.vidaMax) end
end

local function dibujarInvernadero(iv)
    local px,py=iv.tx*T,MAPA_OY+iv.ty*T
    -- cupula simple: silueta negra, interior rojo y las plantas
    love.graphics.setColor(0,0,0,1)
    love.graphics.rectangle("fill",px+2,py+4,12,11)
    love.graphics.rectangle("fill",px+5,py+2,6,2)
    love.graphics.setColor(1,0,0,1)
    love.graphics.rectangle("fill",px+3,py+5,10,9)
    if iv.vida and iv.vida<60 then
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",px+2,py,12,2)
        love.graphics.setColor(1,0,0,1)
        love.graphics.rectangle("fill",px+2,py,12*iv.vida/60,2)
    end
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
    if a.accion=="dudar" and a.estado=="combatir" then
        x=x+(math.floor(tiempoUI*18)%2)   -- temblor de un pixel, sin saltos
    end
    local trabajando=(a.tarea=="picarPiedra" or a.tarea=="picarMetal"
        or a.tarea=="cultivar" or a.tarea=="plataforma") and a.tAccion>0
    local paso=trabajando and 2 or math.floor(a.anim*4)%2
    love.graphics.setColor(0,0,0,0.25); love.graphics.rectangle("fill",x-2,y+4,5,1)
    love.graphics.setColor(0,0,0,1)
    if paso==0 then
        love.graphics.rectangle("fill",x-2,y+2,1,2); love.graphics.rectangle("fill",x+1,y+1,1,2)
    elseif paso==1 then
        love.graphics.rectangle("fill",x-2,y+1,1,2); love.graphics.rectangle("fill",x+1,y+2,1,2)
    else
        love.graphics.rectangle("fill",x-2,y+2,1,2); love.graphics.rectangle("fill",x+1,y+2,1,2)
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
end

-- insectoide en silueta negra con detalles rojos, como colonos y nave.
-- El corredor es mas estrecho que el bruto. Al impacto, parpadeo rojo.
local function dibujarAlien(e)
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

local function dibujarProyectil(p)
    love.graphics.push()
    love.graphics.translate(p.x,p.y); love.graphics.rotate(p.angulo)
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",-2,0,5,1)
    love.graphics.pop()
end

-- ================= ESCENAS =================
local function dibujarMundo()
    love.graphics.setColor(1,1,1,1); love.graphics.draw(canvasMapa,0,MAPA_OY)
    -- marcas de trabajo: un cuadrado negro por marca
    for _,m in ipairs(marcas) do
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("line",m.tx*T+0.5,MAPA_OY+m.ty*T+0.5,T-1,T-1)
    end
    -- radio de oxígeno del módulo
    love.graphics.push()
    if shake>0 then love.graphics.translate(math.random(-1,1),math.random(-1,1)) end
    dibujarModulo()
    love.graphics.pop()
    if modoConstruccion and raton.y>=MAPA_OY and raton.y<MAPA_OY+FILAS*T then
        local tx,ty=math.floor(raton.x/T),math.floor((raton.y-MAPA_OY)/T)
        local def=DEF_EDIFICIOS[modoConstruccion]
        local vale=esConstruible(tx,ty)
            and almacen.piedra>=def.piedra and almacen.metal>=def.metal
            and (modoConstruccion~="plataforma" or sustitutos>0)
            and (modoConstruccion~="torre" or (tx<=10 and #torres<5))
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("line",tx*T+0.5,MAPA_OY+ty*T+0.5,T-1,T-1)
        if modoConstruccion=="invernadero" then
            love.graphics.rectangle("line",tx*T+2.5,MAPA_OY+ty*T+4.5,11,9)
        elseif modoConstruccion=="plataforma" then
            love.graphics.rectangle("fill",tx*T+1,MAPA_OY+ty*T+11,14,2)
            love.graphics.rectangle("fill",tx*T+7,MAPA_OY+ty*T+3,2,6)
        else
            love.graphics.rectangle("fill",tx*T+7,MAPA_OY+ty*T+8,2,6)
            love.graphics.rectangle("line",tx*T+2.5,MAPA_OY+ty*T+2.5,11,6)
        end
        if not vale then
            love.graphics.line(tx*T+2,MAPA_OY+ty*T+2,tx*T+T-2,MAPA_OY+ty*T+T-2)
            love.graphics.line(tx*T+T-2,MAPA_OY+ty*T+2,tx*T+2,MAPA_OY+ty*T+T-2)
        end
    end
    for _,iv in ipairs(invernaderos) do dibujarInvernadero(iv) end
    for _,ab in ipairs(abonos) do
        -- el cuadrado negro de Malevich, en miniatura;
        -- parpadea los ultimos 10 segundos antes de caducar
        if not (ab.t and ab.t<10 and math.floor(ab.t*4)%2==0) then
            love.graphics.setColor(0,0,0,1)
            love.graphics.rectangle("fill",ab.x-4,ab.y-4,8,8)
        end
    end
    for _,t in ipairs(torres) do
        local px,py=t.tx*T,MAPA_OY+t.ty*T
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",px+5,py+6,6,10)
        love.graphics.rectangle("fill",px+3,py+3,10,4)
        love.graphics.rectangle("fill",px+7,py,2,3)
        love.graphics.setColor(1,0,0,1)
        love.graphics.rectangle("fill",px+7,py+8,2,2)
        if t.vida<60 then
            love.graphics.setColor(0,0,0,1)
            love.graphics.rectangle("fill",px+2,py-3,12,2)
            love.graphics.setColor(1,0,0,1)
            love.graphics.rectangle("fill",px+2,py-3,12*t.vida/60,2)
        end
    end
    for _,e in ipairs(alienigenas) do dibujarAlien(e) end
    for _,a in ipairs(astronautas) do if not a.dentro then dibujarAstronauta(a) end end
    -- seleccion por esquinas: el colono manda, no el cuadrado
    local function esquinas(a)
        local x0,y0=math.floor(a.x)-8,math.floor(a.y)-8
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",x0,y0,4,1)
        love.graphics.rectangle("fill",x0,y0,1,4)
        love.graphics.rectangle("fill",x0+12,y0,4,1)
        love.graphics.rectangle("fill",x0+15,y0,1,4)
        love.graphics.rectangle("fill",x0,y0+15,4,1)
        love.graphics.rectangle("fill",x0,y0+12,1,4)
        love.graphics.rectangle("fill",x0+12,y0+15,4,1)
        love.graphics.rectangle("fill",x0+15,y0+12,1,4)
    end
    if #selGrupo>0 then
        for _,a in ipairs(selGrupo) do
            if not a.dentro then esquinas(a) end
        end
    elseif selAstro and not selAstro.dentro then
        esquinas(selAstro)
    end
    if selNave then
        local x0,y0=2,MAPA_OY+5*T-2
        local x1,y1=3*T+2,MAPA_OY+8*T+2
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",x0,y0,6,1)
        love.graphics.rectangle("fill",x0,y0,1,6)
        love.graphics.rectangle("fill",x1-6,y0,6,1)
        love.graphics.rectangle("fill",x1-1,y0,1,6)
        love.graphics.rectangle("fill",x0,y1-1,6,1)
        love.graphics.rectangle("fill",x0,y1-6,1,6)
        love.graphics.rectangle("fill",x1-6,y1-1,6,1)
        love.graphics.rectangle("fill",x1-1,y1-6,1,6)
    end
    if arrastre then
        local x0=math.min(arrastre.x,raton.x)
        local y0=math.min(arrastre.y,raton.y)
        love.graphics.rectangle("line",x0+0.5,y0+0.5,
            math.abs(raton.x-arrastre.x),math.abs(raton.y-arrastre.y))
    end
    for _,p in ipairs(proyectiles) do dibujarProyectil(p) end
    if plataforma then
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",plataforma.x-7,plataforma.y+2,14,3)
        love.graphics.rectangle("fill",plataforma.x-5,plataforma.y+5,2,3)
        love.graphics.rectangle("fill",plataforma.x+3,plataforma.y+5,2,3)
        if math.floor(tiempo*2)%2==0 then
            love.graphics.setColor(1,0,0,1)
            love.graphics.rectangle("fill",plataforma.x-7,plataforma.y,2,2)
            love.graphics.rectangle("fill",plataforma.x+5,plataforma.y,2,2)
        end
    end
    for _,c in ipairs(capsulas) do
        if c.fase=="cae" then
            local cx,cy=c.x-c.alt*0.4,c.y-c.alt
            love.graphics.setColor(0,0,0,1)
            love.graphics.rectangle("fill",cx-3,cy-6,7,8)
            love.graphics.rectangle("fill",cx-1,cy+2,3,3)
            love.graphics.rectangle("fill",cx-5,cy-9,2,3)
            love.graphics.rectangle("fill",cx+4,cy-9,2,3)
            love.graphics.rectangle("line",c.x-6.5,c.y-3.5,13,7)
        end
    end
    local curando,durmiendo=false,false
    for _,a in ipairs(astronautas) do
        if a.dentro and a.vida<a.vidaMax-0.5 then curando=true end
        if a.dentro and a.motivo=="dormir" then durmiendo=true end
    end
    if curando then
        love.graphics.setColor(1,0,0,1)
        for i=0,2 do
            local sube=(tiempo*6+i*4)%12
            local cx=PUERTA.x-14+i*7
            love.graphics.rectangle("fill",cx,PUERTA.y-20-sube,1,5)
            love.graphics.rectangle("fill",cx-2,PUERTA.y-18-sube,5,1)
        end
    end
    if durmiendo then
        local sube=(tiempo*5)%12
        fp.print("Z",PUERTA.x+5,PUERTA.y-22-sube,1,1,0,0)
        fp.print("Z",PUERTA.x+10,PUERTA.y-28-sube,1,1,0,0)
    end
    for _,p in ipairs(particulas) do
        love.graphics.setColor(p.color[1],p.color[2],p.color[3],math.max(0,p.vida/p.vidaMax))
        love.graphics.rectangle("fill",math.floor(p.x),math.floor(p.y),p.tam,p.tam)
    end
end

-- ===== FICHA INFERIOR: toda la informacion vive aqui abajo =====
-- Lo seleccionado manda; si no, lo que haya bajo el raton; si no,
-- la colonia. Iconos y marcas antes que numeros.
local function barraInfo(x,y,w,frac)
    love.graphics.setColor(1,1,1,1); love.graphics.rectangle("line",x+0.5,y+0.5,w-1,3)
    local f=clamp(frac,0,1)
    if f>0 then
        love.graphics.setColor(1,0,0,1)
        love.graphics.rectangle("fill",x+1,y+1,math.max(1,(w-2)*f),2)
    end
end

local function miniColono(x,y,color)
    love.graphics.setColor(color[1],color[2],color[3],1)
    love.graphics.rectangle("fill",x+1,y,3,3)
    love.graphics.rectangle("fill",x,y+3,5,4)
    love.graphics.rectangle("fill",x,y+7,1,2)
    love.graphics.rectangle("fill",x+4,y+7,1,2)
end

local function filaColonos(x,y)
    for i=1,5 do
        local a=astronautas[i]
        local bx=x+(i-1)*9
        local enGrupo=false
        for _,g in ipairs(selGrupo) do if g==a then enGrupo=true end end
        if a and (selAstro==a or enGrupo) then
            love.graphics.setColor(1,1,1,1)
        else love.graphics.setColor(1,0,0,1) end
        love.graphics.rectangle("line",bx+0.5,y+0.5,8,10)
        -- vivos en blanco, muertos en rojo: sin palabras
        if a then miniColono(bx+1,y+1,{1,1,1})
        else miniColono(bx+1,y+1,{1,0,0}) end
    end
end

local function fichaColono(a,y)
    -- el retrato vive en la esquina derecha del panel, sin pisar
    -- ni los cinco recuadros ni las tres lineas de la ficha
    retrato.dibujar(a,298,y-8,1)
    fp.print(a.nombre.." "..estadoTexto(a),168,y+1,1,1,1,1)
    -- rasgos en dos lineas: la personalidad manda y se lee entera
    local linea1,linea2="",""
    for r in rasgosDe(a):gmatch("[^,]+") do
        r=r:gsub("^ ","")
        if fp.ancho(linea1.." "..r,1)<=86 then
            linea1=(linea1=="" and r or linea1..", "..r)
        else
            linea2=(linea2=="" and r or linea2..", "..r)
        end
    end
    fp.print(linea1,168,y+7,1,1,0,0)
    if linea2~="" then fp.print(linea2,168,y+13,1,1,0,0) end
end

local function fichaEnemigo(e,y)
    -- silueta del bicho, estrecha o ancha segun clase
    local w=e.tipo=="bruto" and 7 or 4
    love.graphics.setColor(1,0,0,1)
    love.graphics.rectangle("fill",176-w,y+3,w*2,9)
    love.graphics.rectangle("fill",176-w-3,y+5,3,1)
    love.graphics.rectangle("fill",176+w,y+5,3,1)
    love.graphics.rectangle("fill",176-w-3,y+9,3,1)
    love.graphics.rectangle("fill",176+w,y+9,3,1)
    love.graphics.setColor(0,0,0,1)
    love.graphics.rectangle("fill",174,y+6,1,1)
    love.graphics.rectangle("fill",178,y+6,1,1)
    fp.print(e.tipo:upper(),192,y+1,1,1,1,1)
    fp.print("LLEVA COLONOS CERCA",192,y+7,1,1,0,0)
    fp.print("VIDA",192,y+13,1,1,1,1)
    barraInfo(214,y+13,70,e.vida/e.vidaMax)
end

local function fichaItem(titulo,linea,y)
    fp.print(titulo,168,y+1,1,1,1,1)
    fp.print(linea,168,y+9,1,1,0,0)
end

local function dibujarFicha(y)
    love.graphics.setColor(1,0,0,1)
    love.graphics.rectangle("fill",162,y+2,1,28)
    -- los cinco recuadros, siempre en el mismo panel negro
    filaColonos(168,y+1)
    -- necesidades del colono seleccionado, a la derecha de los
    -- recuadros: Z sueno, carita hambre, O2 y cruz vida
    if selAstro then
        local a=selAstro
        local vals={1-a.sueno/100,a.satisfaccion/100,
            a.o2/a.o2Max,a.vida/a.vidaMax}
        for j,v in ipairs(vals) do
            local x=258
            local by=y+1+(j-1)*7
            if j==1 then fp.print("Z",x,by,1,1,0,0)
            elseif j==2 then
                love.graphics.setColor(1,0,0,1)
                love.graphics.rectangle("fill",x,by+1,1,1)
                love.graphics.rectangle("fill",x+3,by+1,1,1)
                love.graphics.rectangle("fill",x,by+4,4,1)
            elseif j==3 then fp.print("O2",x-2,by,1,1,0,0)
            else
                love.graphics.setColor(1,0,0,1)
                love.graphics.rectangle("fill",x+1,by,1,5)
                love.graphics.rectangle("fill",x,by+2,3,1)
            end
            love.graphics.setColor(1,1,1,1)
            love.graphics.rectangle("line",x+6.5,by+0.5,28,4)
            if v>0.02 then
                love.graphics.setColor(1,0,0,1)
                love.graphics.rectangle("fill",x+7,by+1,26*clamp(v,0,1),3)
            end
        end
    end
    local cy=y+13
    if modoConstruccion then
        local def=DEF_EDIFICIOS[modoConstruccion]
        fichaItem("CONSTRUIR: "..def.nombre,
            "COSTE "..def.piedra.."P "..def.metal.."M  CLICK EN EL SUELO",cy)
        return
    end
    if selAstro then fichaColono(selAstro,cy); return end
    for _,c in ipairs(astronautas) do
        if not c.dentro and dist(raton.x,raton.y,c.x,c.y)<8 then
            fichaColono(c,cy); return
        end
    end
    for _,e in ipairs(alienigenas) do
        if not e.muerto and dist(raton.x,raton.y,e.x,e.y)<10 then
            fichaEnemigo(e,cy); return
        end
    end
    if raton.x>=6 and raton.x<=46 and raton.y>=MAPA_OY+80 and raton.y<=MAPA_OY+132 then
        fp.print("NAVE NIVEL "..base.nivel,168,cy+1,1,1,1,1)
        fp.print("VIDA",168,cy+7,1,1,1,1)
        barraInfo(190,cy+7,70,base.vida/base.vidaMax)
        if sustitutos>0 then
            fp.print("BOTON 3: PLATAFORMA 40P 25M",168,cy+13,1,1,0,0)
        else
            fp.print("PANEL+CULTIVO: PARA 2",168,cy+13,1,1,0,0)
        end
        return
    end
    if raton.y>=MAPA_OY and raton.y<MAPA_OY+FILAS*T then
        local tx,ty=math.floor(raton.x/T),math.floor((raton.y-MAPA_OY)/T)
        if tx>=0 and tx<COLS and ty>=0 and ty<FILAS then
            local ed=edificiosEnTile[ty+1] and edificiosEnTile[ty+1][tx+1]
            if ed and ed.tipo=="invernadero" then
                local total,crecidas=0,0
                for i=1,4 do local sl=ed.slots[i]
                    if sl then total=total+1; if sl.etapa==2 then crecidas=crecidas+1 end end
                end
                fichaItem("INVERNADERO","PLANTAS "..total.."/4  ABONO "..math.floor(almacen.abono),cy)
                for i=1,4 do
                    local sl=ed.slots[i]
                    if sl then
                        love.graphics.setColor(1,0,0,1)
                        love.graphics.rectangle("fill",260+(i-1)*10,cy+10,6,3+sl.etapa*2)
                    end
                end
                return
            elseif ed and ed.tipo=="torre" then
                fichaItem("TORRE","VIDA "..math.floor(ed.vida).."/60  DANO 3  ALCANCE 70",cy)
                return
            end
            local abi=abonoEn(tx,ty)
            if abi then
                fichaItem("ABONO","CLICK: MARCAR  CADUCA EN "..math.ceil(abonos[abi].t or 120).."S",cy)
                return
            end
            local g=gridGet(tx,ty)
            if g==T_ROCA or g==T_VETA then
                local est="CLICK: MARCAR"
                for _,m in ipairs(marcas) do
                    if m.tx==tx and m.ty==ty then
                        est=m.dueno and "EN CAMINO" or "MARCA PUESTA"
                    end
                end
                dibujarTileBase(168,cy,g,tx,ty)
                fp.print(g==T_ROCA and "PIEDRA" or "VETA DE METAL",190,cy+2,1,1,1,1)
                fp.print(est,190,cy+10,1,1,0,0)
                return
            elseif g==T_CUEVA then
                fichaItem("OQUEDAD","DE AQUI SALEN LOS BICHOS",cy)
                return
            end
        end
    end
    -- colonia por defecto
    fp.print("O2",168,cy+2,1,1,1,1); barraInfo(182,cy+2,58,almacen.oxigeno/CAP_O2)
    fp.print("RAC",248,cy+2,1,1,1,1); barraInfo(264,cy+2,52,almacen.raciones/CAP_RAC)
    if aviso then fp.print(aviso.txt,168,cy+11,1,1,0,0)
    else fp.print("CLICK: MARCAR  DCHO: SOLTAR",168,cy+11,1,1,1,1) end
end

local function dibujarTormenta()
    if not tormenta.activa then return end
    local fuerza=math.min(1,tormenta.t/3,(tormenta.dur-tormenta.t)/2)
    -- como la presentacion, pero tupida: rayas y puntos negros
    love.graphics.setColor(0,0,0,fuerza)
    for i=1,320 do
        local h=hash2(i,7); local h2=hash2(i,13)
        local x=(h*360+tiempoUI*(120+h*140))%360-20
        local y=MAPA_OY+h2*(FILAS*T)
        love.graphics.rectangle("fill",x,y,4+h*10,1)
    end
end

-- iconos del HUD: dibujos en vez de palabras, blanco y rojo
local function icono(tipo,x,y,tinta)
    tinta=tinta or 1
    love.graphics.setColor(tinta,tinta,tinta,1)
    if tipo=="piedra" then
        love.graphics.rectangle("fill",x,y+3,3,2)
        love.graphics.rectangle("fill",x+3,y+1,3,3)
        love.graphics.rectangle("fill",x+1,y,2,2)
    elseif tipo=="metal" then
        love.graphics.rectangle("fill",x+2,y,2,1)
        love.graphics.rectangle("fill",x+1,y+1,4,1)
        love.graphics.rectangle("fill",x,y+2,6,1)
        love.graphics.rectangle("fill",x+1,y+3,4,1)
        love.graphics.rectangle("fill",x+2,y+4,2,1)
    elseif tipo=="racion" then
        love.graphics.rectangle("line",x+0.5,y+0.5,5,5)
        love.graphics.setColor(tinta,0,0,1)
        love.graphics.rectangle("fill",x+1,y+1,4,1)
    elseif tipo=="energia" then
        love.graphics.setColor(tinta,0,0,1)
        love.graphics.rectangle("fill",x+3,y,2,1)
        love.graphics.rectangle("fill",x+2,y+1,2,2)
        love.graphics.rectangle("fill",x+1,y+3,3,1)
        love.graphics.rectangle("fill",x+1,y+4,2,2)
    elseif tipo=="abono" then
        love.graphics.rectangle("fill",x,y+3,6,2)
        love.graphics.setColor(tinta,0,0,1)
        love.graphics.rectangle("fill",x+2,y,2,3)
    elseif tipo=="sol" then
        love.graphics.rectangle("fill",x+2,y+2,3,3)
        love.graphics.rectangle("fill",x+3,y,1,1)
        love.graphics.rectangle("fill",x+3,y+6,1,1)
        love.graphics.rectangle("fill",x,y+3,1,1)
        love.graphics.rectangle("fill",x+6,y+3,1,1)
        love.graphics.rectangle("fill",x+1,y+1,1,1)
        love.graphics.rectangle("fill",x+5,y+1,1,1)
        love.graphics.rectangle("fill",x+1,y+5,1,1)
        love.graphics.rectangle("fill",x+5,y+5,1,1)
    end
end

-- siluetas de los botones: el edificio se reconoce sin nombre
local function miniEdificio(tipo,x,y,sel)
    love.graphics.setColor(1,1,1,1)
    if tipo=="invernadero" then
        love.graphics.rectangle("line",x+0.5,y+2.5,11,9)
        love.graphics.rectangle("fill",x+4,y,4,2)
        if sel then love.graphics.setColor(1,1,1,1)
        else love.graphics.setColor(1,0,0,1) end
        love.graphics.rectangle("fill",x+5,y+6,1,4)
        love.graphics.rectangle("fill",x+3,y+5,2,1)
        love.graphics.rectangle("fill",x+6,y+5,2,1)
    elseif tipo=="solar" then
        love.graphics.rectangle("line",x+0.5,y+0.5,11,7)
        love.graphics.rectangle("fill",x+4,y+1,1,6)
        love.graphics.rectangle("fill",x+8,y+1,1,6)
        love.graphics.rectangle("fill",x+1,y+4,10,1)
        love.graphics.rectangle("fill",x+5,y+8,1,3)
        love.graphics.rectangle("fill",x+3,y+11,5,1)
    elseif tipo=="torre" then
        love.graphics.rectangle("fill",x+4,y+5,4,7)
        love.graphics.rectangle("fill",x+2,y+2,8,3)
        love.graphics.rectangle("fill",x+5,y,2,2)
        if sel then love.graphics.setColor(1,0,0,1)
        else love.graphics.setColor(0,0,0,1) end
        love.graphics.rectangle("fill",x+5,y+7,2,2)
    else  -- plataforma: base con capsula cayendo
        love.graphics.rectangle("fill",x,y+8,12,2)
        love.graphics.rectangle("fill",x+2,y+10,2,1)
        love.graphics.rectangle("fill",x+8,y+10,2,1)
        love.graphics.rectangle("fill",x+4,y,4,3)
        if sel then love.graphics.setColor(1,0,0,1)
        else love.graphics.setColor(0,0,0,1) end
        love.graphics.rectangle("fill",x+5,y+1,2,2)
        love.graphics.setColor(1,0,0,1)
        love.graphics.rectangle("fill",x+5,y+4,2,3)
    end
end

local function costeIconos(x,y,piedra,metal)
    icono("piedra",x,y+1); fp.print(piedra,x+8,y+1,1,1,1,1)
    icono("metal",x,y+8);  fp.print(metal,x+8,y+8,1,1,1,1)
end

local function dibujarBarra()
    local y=240-BARRA_ALTO
    love.graphics.setColor(0,0,0,1); love.graphics.rectangle("fill",0,y,320,BARRA_ALTO)
    -- datos imprescindibles
    local prod=NAVE_ENERGIA+#paneles*3; local cons=2+2*#invernaderos
    local dentro=0
    for _,a in ipairs(astronautas) do if a.dentro then dentro=dentro+1 end end
    -- HUD blanco con toques rojos: el oxigeno almacenado en la
    -- nave manda, en numeros grandes; rojo si baja de la mitad
    local o2bajo=almacen.oxigeno<CAP_O2/2
    fp.print("O2",4,y+1,2,1,0,0)
    if o2bajo then fp.print(math.floor(almacen.oxigeno),24,y+1,2,1,0,0)
    else fp.print(math.floor(almacen.oxigeno),24,y+1,2,1,1,1) end
    love.graphics.setColor(1,0,0,1)
    love.graphics.rectangle("line",4.5,y+15.5,47,1)
    love.graphics.rectangle("fill",5,y+16,46*almacen.oxigeno/CAP_O2,1)
    icono("piedra",58,y+2)
    fp.print(math.floor(almacen.piedra),66,y+2,1,1,1,1)
    icono("metal",86,y+2)
    fp.print(math.floor(almacen.metal),94,y+2,1,1,1,1)
    icono("racion",58,y+9)
    fp.print(math.floor(almacen.raciones),66,y+9,1,1,1,1)
    icono("energia",84,y+9)
    fp.print(prod-cons,90,y+9,1,1,1,1)
    icono("abono",118,y+9)
    fp.print(math.floor(almacen.abono),126,y+9,1,1,1,1)
    icono("sol",119,y+1)
    fp.print(math.floor(tiempo/120),128,y+2,1,1,1,1)
    -- pausa fina y configuracion: dos cuadrados, rojo el activo
    if pausa.estaEnPausa() then love.graphics.setColor(1,0,0,1)
    else love.graphics.setColor(0,0,0,1) end
    love.graphics.rectangle("fill",140,y+1,8,14)
    love.graphics.setColor(1,1,1,1)
    love.graphics.rectangle("line",140.5,y+1.5,7,13)
    love.graphics.rectangle("fill",142,y+4,1,8)
    love.graphics.rectangle("fill",145,y+4,1,8)
    if config then love.graphics.setColor(1,0,0,1)
    else love.graphics.setColor(0,0,0,1) end
    love.graphics.rectangle("fill",149,y+1,8,14)
    love.graphics.setColor(1,1,1,1)
    love.graphics.rectangle("line",149.5,y+1.5,7,13)
    for i=0,2 do love.graphics.rectangle("fill",152,y+4+i*4,2,2) end
    -- botones de construir
    for i,key in ipairs(ORDEN_EDIF) do
        local def=DEF_EDIFICIOS[key]; local x=3+(i-1)*52
        local sel=modoConstruccion==key
        if sel then love.graphics.setColor(1,0,0,1) else love.graphics.setColor(0,0,0,1) end
        love.graphics.rectangle("fill",x,y+17,50,14)
        love.graphics.setColor(1,1,1,1); love.graphics.rectangle("line",x+0.5,y+17.5,49,13)
        fp.print(def.tecla,x+2,y+18,1,1,1,1)
        miniEdificio(key,x+9,y+18,sel)
        costeIconos(x+26,y+17,def.piedra,def.metal)
    end
    dibujarFicha(y)
end

-- F1/F2: instrucciones EN/ES. F3/F4: filosofia EN/ES.
local AYUDA_EN={
    "CLICK: MARK STONE / METAL / COMPOST",
    "CLICK GREENHOUSE: TEND THE PLANTS",
    "CLICK GROUND: MOVE PICKED CREW",
    "CLICK SHIP WITH CREW PICKED: ALL IN",
    "DRAG: PICK A GROUP",
    "RIGHT CLICK OR ESC: RELEASE",
    "1 GREENHOUSE   2 LANDING PAD",
    "3 TOWER   4 CLEAR MARKS",
    "SPACE OR BUTTON: PAUSE",
    "MAX 5 ORDERS AT ONCE",
    "SHIP GIVES O2 AND FOOD FOR 2",
    "GROW FOOD FOR THE 5",
    "PLANTS NEED A WORKER AND COMPOST",
    "DEAD EATERS DROP COMPOST",
    "STORM: SHELTER, AND ROCKS FALL",
    "EATERS EAT YOUR RESOURCES",
    "SURVIVE THE SUNS",
}
local AYUDA_ES={
    "CLIC: MARCAR PIEDRA / METAL / ABONO",
    "CLIC INVERNADERO: CULTIVAR",
    "CLIC SUELO: MOVER ELEGIDOS",
    "CLIC NAVE CON ELEGIDOS: TODOS DENTRO",
    "ARRASTRAR: ELEGIR GRUPO",
    "CLIC DCHO O ESC: SOLTAR",
    "1 INVERNADERO   2 PLATAFORMA",
    "3 TORRE   4 SIN MARCAS",
    "ESPACIO O BOTON: PAUSA",
    "MAXIMO 5 ORDENES VIVAS",
    "LA NAVE DA O2 Y COMIDA PARA 2",
    "CULTIVA PARA LOS 5",
    "LAS PLANTAS PIDEN COLONO Y ABONO",
    "LOS COMEDORES MUERTOS DAN ABONO",
    "TORMENTA: REFUGIO Y ROCAS",
    "LOS COMEDORES COMEN RECURSOS",
    "SOBREVIVE SOLES",
}
local FILO_EN={
    "NOTHING HERE IS STABLE.",
    "A SANDBOX WITH RAILS: FIVE COLONISTS,",
    "FIVE ORDERS, FIVE BEASTS, ONE SCREEN.",
    "EVERY SYSTEM HAS ITS PREDATOR:",
    "WALLS ARE EATEN, TOWERS ARE RAMMED,",
    "THE PANTRY EMPTIES BY HEALING.",
    "AS MUCH DWARF FORTRESS AS 8 BITS ALLOW,",
    "IN SUPREMATIST RED AND BLACK,",
    "MALEVICH WITH COLONISTS.",
    "",
    "A GAME BY RELOJERORAM AND POEMO",
    "FRAMEWORK BY QWEN 3.8",
}
local FILO_ES={
    "NADA AQUI ES ESTABLE.",
    "CAJA DE ARENA CON RIELES: CINCO COLONOS,",
    "CINCO ORDENES, CINCO BICHOS, UNA PANTALLA.",
    "CADA SISTEMA TIENE SU DEPREDADOR:",
    "LAS MURALLAS SE COMEN, LAS TORRES SE",
    "ARIETEAN, LA DESPENSA SE VACIA CURANDO.",
    "TODO LO DWARF FORTRESS QUE CABE EN 8 BITS,",
    "EN ROJO Y NEGRO SUPREMATISTA,",
    "MALEVICH CON COLONOS.",
    "",
    "UN JUEGO DE RELOJERORAM Y POEMO",
    "ARMAZON DE QWEN 3.8",
}
local function dibujarAyuda()
    love.graphics.setColor(1,0,0,1)
    love.graphics.rectangle("fill",0,0,320,240)
    fp.centrado("MARTERED",160,8,2,0,0,0)
    local paginas={AYUDA_EN,AYUDA_ES,FILO_EN,FILO_ES}
    local lineas=paginas[ayuda]
    for i,linea in ipairs(lineas) do
        fp.centrado(linea,160,34+(i-1)*11,1,0,0,0)
    end
    local tipos={"piedra","metal","racion","energia","sol"}
    for i,t in ipairs(tipos) do icono(t,92+(i-1)*24,214,0) end
    fp.centrado("F1 EN  F2 ES  F3 PHILOSOPHY  F4 FILOSOFIA",160,228,1,0,0,0)
end

local function dibujarFin()
    -- recuadro negro centrado, letras rojas: fin bicolor
    love.graphics.setColor(0,0,0,1)
    love.graphics.rectangle("fill",40,50,240,140)
    love.graphics.setColor(1,0,0,1)
    love.graphics.rectangle("line",40.5,50.5,239,139)
    local txt = motivoFin=="tripulacion" and "SIN TRIPULACION" or "EL MODULO HA CAIDO"
    fp.centrado(txt,160,74,2,1,0,0)
    local soles=math.floor(tiempo/120)
    local esRecord=ranking.guardar(soles)
    fp.centrado("HAS RESISTIDO "..soles.." SOLES",160,108,1,1,0,0)
    fp.centrado(esRecord and "NUEVO RECORD" or ("RECORD: "..ranking.record.." SOLES"),160,122,1,1,0,0)
    if math.floor(tiempoUI*2)%2==0 then
        fp.centrado("ENTER: REINTENTAR  ESC: MENU",160,160,1,1,1,1)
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
    pausa.alMenu=function() estado=MODO_MENU; intro.reiniciar() end
    nuevoJuego()
    estado=MODO_MENU
    intro.reiniciar()
end

function love.update(dt)
    modo7.update(dt)
    video.update()
    dt=math.min(dt,0.05)
    local mx,my=love.mouse.getPosition()
    raton.x=(mx-video.offset_x)/video.scale
    raton.y=(my-video.offset_y)/video.scale
    if pausa.estaEnPausa() or ayuda or config or comic.activo then return end
    tiempoUI=tiempoUI+dt
    if estado~=MODO_MENU or intro.musica() then
        percusion.update(dt, #alienigenas>0)
        fx.update(dt, #alienigenas>0)
    end
    if estado==MODO_MENU then intro.actualizar(dt)
    elseif estado==MODO_JUGAR then updateMundo(dt*RITMO)
    elseif estado==MODO_FIN then updateFX(dt) end
end

function love.draw()
    video.beginFrame()
    if estado==MODO_MENU then
        intro.dibujar({record=ranking.record})
    else
        if modo7.activo then modo7.dibujar({gridGet=gridGet, astronautas=astronautas, alienigenas=alienigenas, invernaderos=invernaderos, torres=torres, abonos=abonos, proyectiles=proyectiles, particulas=particulas, capsulas=capsulas, plataforma=plataforma, marcas=marcas, selAstro=selAstro, selGrupo=selGrupo, selNave=selNave, arrastre=arrastre, raton=raton, semillaMontanas=semillaMontanas, dibujarAstronauta=dibujarAstronauta, dibujarAlien=dibujarAlien, dibujarInvernadero=dibujarInvernadero, dibujarModulo=dibujarModulo, canvasMapa=canvasMapa, tiempo=tiempo, tiempoUI=tiempoUI}) else dibujarMundo() end
        dibujarTormenta()
        dibujarBarra()
        if estado==MODO_FIN then dibujarFin() end
    end
    if config then
        love.graphics.setColor(0,0,0,1)
        love.graphics.rectangle("fill",80,24,160,168)
        fp.centrado("CONTROLES SANDBOX",160,36,1,1,1,1)
        fp.centrado("TORMENTAS",160,52,1,1,1,1)
        love.graphics.setColor(1,0,0,1)
        love.graphics.rectangle("line",110,60,100,6)
        love.graphics.rectangle("fill",110,60,(difTormenta-0.5)/1.5*100,6)
        fp.centrado("CULTIVOS",160,74,1,1,1,1)
        love.graphics.rectangle("line",110,82,100,6)
        love.graphics.rectangle("fill",110,82,(math.log(difCultivos)/math.log(10)+1)/2*100,6)
        fp.centrado("DURABILIDAD CASCO",160,96,1,1,1,1)
        love.graphics.rectangle("line",110,104,100,6)
        love.graphics.rectangle("fill",110,104,(math.log(difCasco)/math.log(10)+1)/2*100,6)
        fp.centrado("TIEMPO ENTRE ENEMIGOS",160,118,1,1,1,1)
        love.graphics.rectangle("line",110,126,100,6)
        love.graphics.rectangle("fill",110,126,(math.log(difTiempo)/math.log(10)+1)/2*100,6)
        fp.centrado("R: REINICIAR PARTIDA",160,142,1,1,0,0)
        fp.centrado("M: PANTALLA DE CARGA",160,154,1,1,0,0)
        fp.centrado("VOLVER",160,166,1,1,1,1)
    end
    if ayuda then dibujarAyuda() end
    if estado~=MODO_MENU then comic.dibujarBoton() end
    comic.dibujar()
    video.endFrame()
end

function love.resize(w,h) video.resize(w,h) end
function love.focus(f) pausa.focus(f) end

function love.textinput(t) comic.textinput(t) end
function love.keypressed(k)
    if comic.keypressed(k) then return end
    if modo7.keypressed(k) then return end
    if k=="f1" or k=="f2" or k=="f3" or k=="f4" then
        local n=tonumber(k:sub(2))
        ayuda=(ayuda==n) and false or n
        return
    end
    if ayuda and k=="escape" then ayuda=false return end
    if k=="f11" or k=="f" then video.toggleFullscreen() return end
    if config then
        if k=="escape" then config=false
        elseif k=="r" then config=false; estado=MODO_JUGAR; nuevoJuego()
        elseif k=="m" then config=false; estado=MODO_MENU; intro.reiniciar() end
        return
    end
    if k=="space" and estado==MODO_JUGAR then
        if pausa.estaEnPausa() then pausa.desactivar() else pausa.activar() end
        return
    end
    if pausa.keypressed(k) then return end
    if estado==MODO_MENU then
        if k=="space" then if intro.enCarga() then intro.saltar() else nuevoJuego() end end
    elseif estado==MODO_JUGAR then
        if k=="1" or k=="2" or k=="3" then
            local key=ORDEN_EDIF[tonumber(k)]
            modoConstruccion=(modoConstruccion==key) and nil or key
    elseif k=="4" then cancelarMarcas()
        elseif k=="escape" then
            if modoConstruccion then modoConstruccion=nil
            elseif selAstro then selAstro=nil; selGrupo={}
            else estado=MODO_MENU; intro.reiniciar() end
        end
    elseif estado==MODO_FIN then
        if k=="return" or k=="kpenter" then nuevoJuego()
        elseif k=="escape" then estado=MODO_MENU; intro.reiniciar() end
    end
end

local function destinoLibre(x,y)
    local tx,ty=math.floor(x/T),math.floor((y-MAPA_OY)/T)
    if not esSolido(tx,ty) then return x,y end
    for r=1,4 do for dy=-r,r do for dx=-r,r do
        if not esSolido(tx+dx,ty+dy) then
            return (tx+dx)*T+8,MAPA_OY+(ty+dy)*T+8
        end
    end end end
    return x,y
end

-- clic suelto en el mapa: marca, elegir colono u ordenar
local function clickMapa(mx,my)
    mx=clamp(mx,4,COLS*T-4)
    my=clamp(my,MAPA_OY+3,MAPA_OY+FILAS*T-6)
    if #selGrupo>0 and my<240-BARRA_ALTO then
        local stx,sty=math.floor(mx/T),math.floor((my-MAPA_OY)/T)
        if stx<=2 and sty>=5 and sty<=7 then
            for _,a in ipairs(selGrupo) do
                a.tarea="idle"; a.estado="volverOrden"; a.llamada=true
                liberarMarcasDe(a)
            end
            flotanteCentro("TODOS A LA NAVE",{0,0,0})
            play("construir",0.3); return
        end
        -- con el grupo en marcha se siguen marcando piedra, metal
        -- e invernadero; el clic en suelo vacio es la llamada
        if my>=MAPA_OY and my<MAPA_OY+FILAS*T then
            local tx,ty=math.floor(mx/T),math.floor((my-MAPA_OY)/T)
            local g=gridGet(tx,ty)
            if g==T_ROCA or g==T_VETA or esCultivo(tx,ty) or abonoEn(tx,ty) then
                alternarMarca(tx,ty); return
            end
        end
        for i,a in ipairs(selGrupo) do
            a.ordenX=clamp(mx+((i-1)%3-1)*10,4,COLS*T-4)
            a.ordenY=clamp(my+(math.floor((i-1)/3)-0.5)*10,
                MAPA_OY+3,MAPA_OY+FILAS*T-6)
            a.ordenX,a.ordenY=destinoLibre(a.ordenX,a.ordenY)
            a.tarea="orden"; a.estado="tarea"; a.llamada=true
            liberarMarcasDe(a)
        end
        play("construir",0.3); return
    end
    if my>=MAPA_OY and my<MAPA_OY+FILAS*T then
        local tx,ty=math.floor(mx/T),math.floor((my-MAPA_OY)/T)
        local g=gridGet(tx,ty)
        if tx<=2 and ty>=5 and ty<=7 then
            if selAstro and not selNave then
                selAstro.tarea="idle"; selAstro.estado="volverOrden"
                selAstro.llamada=true
                liberarMarcasDe(selAstro); play("construir",0.3); return
            end
            if selNave and base.vida>=base.vidaMax then
                selNave=false; return
            end
            if selNave and base.vida<base.vidaMax then
                local mejor,bd=nil,1e9
                for _,a in ipairs(astronautas) do
                    if not a.dentro then
                        local d=dist(a.x,a.y,PUERTA.x,PUERTA.y)
                        if d<bd then bd=d; mejor=a end
                    end
                end
                if mejor then
                    mejor.tarea="reparar"; mejor.estado="tarea"
                    mejor.tAccion=0; liberarMarcasDe(mejor)
                    flotanteCentro("REPARANDO CASCO",{0,0,0})
                end
            end
            selNave=true; selAstro=nil; selGrupo={}; return
        end
        if g==T_ROCA or g==T_VETA or esCultivo(tx,ty) or abonoEn(tx,ty) then
            alternarMarca(tx,ty); return
        end
    end
    -- los bichos no se seleccionan: se lleva a los colonos
    -- cerca de ellos y cada uno decide segun su valentia
    local elegido=nil
    for _,a in ipairs(astronautas) do
        if not a.dentro and dist(mx,my,a.x,a.y)<8 then elegido=a break end
    end
    if elegido and elegido==selAstro then
        selAstro=nil; selGrupo={}
    elseif elegido then
        selAstro=elegido; selGrupo={}; selNave=false
    elseif selAstro and my<240-BARRA_ALTO then
        if selAstro.tarea~="orden" and cupoLleno() then return end
        -- dirigir al seleccionado a cualquier parte del campamento
        selAstro.ordenX,selAstro.ordenY=destinoLibre(mx,my)
        selAstro.tarea="orden"; selAstro.estado="tarea"; selAstro.llamada=true
        liberarMarcasDe(selAstro)
        play("construir",0.3)
    end
end

function love.mousemoved(x,y) comic.mousemoved(raton.x,raton.y) end
function love.mousepressed(x,y,b)
    local mx,my=raton.x,raton.y
    if comic.mousepressed(mx,my,b,video) then return end
    if ayuda then ayuda=false return end
    if b==1 and estado==MODO_JUGAR and my>=209 and my<=223 then
        if mx>=140 and mx<=148 then
            if pausa.estaEnPausa() then pausa.desactivar()
            else pausa.activar() end
            return
        elseif mx>=149 and mx<=157 then
            config=not config
            return
        end
    end
    if config then
        if b==1 and mx>=110 and mx<=210 then
            if my>=58 and my<=68 then
                difTormenta=0.5+(mx-110)/100*1.5; return
            elseif my>=80 and my<=90 then
                difCultivos=10^(((mx-110)/100)*2-1); return
            elseif my>=102 and my<=112 then
                difCasco=10^(((mx-110)/100)*2-1)
                local frac=base.vida/base.vidaMax
                base.vidaMax=math.floor(150*difCasco)
                base.vida=math.max(1,math.floor(base.vidaMax*frac)); return
            elseif my>=124 and my<=134 then
                difTiempo=10^(((mx-110)/100)*2-1); return
            end
        end
        if b==1 and mx>=80 and mx<=240 then
            if my>=138 and my<=148 then config=false; estado=MODO_JUGAR; nuevoJuego()
            elseif my>=150 and my<=160 then
                config=false; estado=MODO_MENU; intro.reiniciar()
            elseif my>=162 and my<=172 then config=false
            end
        end
        return
    end
    if pausa.estaEnPausa() then return end
    if b==1 then
        if estado==MODO_MENU then if intro.enCarga() then intro.saltar() else nuevoJuego() end return end
        if estado==MODO_FIN then nuevoJuego() return end
        if estado~=MODO_JUGAR then return end
        local yBarra=240-BARRA_ALTO
        if my>=yBarra then
            for i,key in ipairs(ORDEN_EDIF) do
                local bx=3+(i-1)*52
                if mx>=bx and mx<=bx+50 and my>=yBarra+17 and my<=yBarra+31 then
                    modoConstruccion=(modoConstruccion==key) and nil or key
                    play("construir",0.3); return
                end
            end
            for i=1,5 do
                local bx=168+(i-1)*10
                if astronautas[i] and mx>=bx and mx<=bx+9
                   and my>=yBarra+1 and my<=yBarra+12 then
                    selAstro=astronautas[i]; selGrupo={}
                    play("construir",0.3); return
                end
            end
            return
        end
        if modoConstruccion and my>=MAPA_OY and my<MAPA_OY+FILAS*T then
            colocarEdificio(math.floor(mx/T),math.floor((my-MAPA_OY)/T),modoConstruccion)
            return
        end
        -- en el mapa se espera a soltar: clic suelto o arrastre
        -- con rectangulo negro para seleccionar varios colonos
        arrastre={x=mx,y=my}
    elseif b==2 then
        modoConstruccion=nil; selAstro=nil; selGrupo={}; arrastre=nil; selNave=false
    end
end

function love.mousereleased(x,y,b)
    if comic.mousereleased(raton.x,raton.y,b,video) then return end
    if b~=1 or not arrastre then return end
    local x0,x1=math.min(arrastre.x,raton.x),math.max(arrastre.x,raton.x)
    local y0,y1=math.min(arrastre.y,raton.y),math.max(arrastre.y,raton.y)
    local eraClic=(x1-x0<4 and y1-y0<4)
    arrastre=nil
    if estado~=MODO_JUGAR or pausa.estaEnPausa() then return end
    if eraClic then clickMapa(raton.x,raton.y); return end
    selGrupo={}
    local tocaNave=x0<3*T and x1>0 and y0<MAPA_OY+8*T and y1>MAPA_OY+5*T
    for _,a in ipairs(astronautas) do
        if (not a.dentro and a.x>=x0 and a.x<=x1
           and a.y>=y0 and a.y<=y1) or (a.dentro and tocaNave) then
            selGrupo[#selGrupo+1]=a
        end
    end
    selAstro=selGrupo[1]
    if #selGrupo>0 then play("construir",0.3) end
end
