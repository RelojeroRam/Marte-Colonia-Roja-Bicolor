-- modo7_sprites.lua -- vallas (billboards) sobre el suelo Mode 7
-- Reutiliza los sprites originales del juego: se dibujan escalados
-- con nearest, asi el pixel gordo ZX se conserva a toda profundidad.
-- Rocas y vetas ganan volumen; la oquedad es un muro negro suprematista.
local S = {}

local function hash(x, y)
    local n = math.sin(x*127.1 + y*311.7)*43758.5453
    return n - math.floor(n)
end

-- quad de suelo: cuatro esquinas de mundo proyectadas, o nada
local function quad(proy, x0, y0, x1, y1)
    local ax, ay = proy(x0, y0)
    local bx, by = proy(x1, y0)
    local cx, cy = proy(x1, y1)
    local dx, dy = proy(x0, y1)
    if ax and bx and cx and dx then
        return {ax, ay, bx, by, cx, cy, dx, dy}
    end
    return nil
end

local function esquinas3D(sx, sy, k)
    local g = love.graphics
    local h = 8*k
    local t = math.max(1, k)
    local L = 4*k
    local x0, y0 = sx-h, sy-h
    local x1, y1 = sx+h, sy+h
    g.setColor(0,0,0,1)
    g.rectangle("fill", x0, y0, L, t);     g.rectangle("fill", x0, y0, t, L)
    g.rectangle("fill", x1-L, y0, L, t);   g.rectangle("fill", x1-t, y0, t, L)
    g.rectangle("fill", x0, y1-t, L, t);   g.rectangle("fill", x0, y1-L, t, L)
    g.rectangle("fill", x1-L, y1-t, L, t); g.rectangle("fill", x1-t, y1-L, t, L)
end

local function sombra(sx, sy, rx, ry)
    love.graphics.setColor(0,0,0,0.25)
    love.graphics.ellipse("fill", sx, sy, rx, ry)
end

function S.dibujar(mundo, proy)
    local g = love.graphics
    local tiempo = mundo.tiempo or 0
    g.setScissor(0, 0, 320, 208)
    g.setLineWidth(1)

    -- ===== cosas pintadas EN el suelo =====
    for _, m in ipairs(mundo.marcas or {}) do
        local q = quad(proy, m.tx*16, m.ty*16, m.tx*16+16, m.ty*16+16)
        if q then
            if m.dueno then
                g.setColor(0,0,0,0.15)
                g.polygon("fill", q)
            end
            g.setColor(0,0,0,1)
            g.polygon("line", q)
        end
    end

    local pl = mundo.plataforma
    if pl then
        local q = quad(proy, pl.x-7, pl.y+2, pl.x+7, pl.y+7)
        if q then g.setColor(0,0,0,1); g.polygon("fill", q) end
        if math.floor(tiempo*2)%2 == 0 then
            for _, lx in ipairs({pl.x-6, pl.x+6}) do
                local sx, sy, k = proy(lx, pl.y)
                if sx then
                    g.setColor(1,0,0,1)
                    g.rectangle("fill", sx-k, sy-k, 2*k, 2*k)
                end
            end
        end
    end

    for _, c in ipairs(mundo.capsulas or {}) do
        if c.fase == "cae" then
            local q = quad(proy, c.x-7, c.y-4, c.x+7, c.y+4)
            if q then g.setColor(0,0,0,1); g.polygon("line", q) end
        end
    end

    -- ===== lista de vallas, de lejos a cerca =====
    local lista = {}
    local function mete(wx, wy, clase, obj, ax, ay)
        local sx, sy, k, rz = proy(wx, wy)
        if sx and sx > -140 and sx < 460 and sy < 300 then
            lista[#lista+1] = {sx=sx, sy=sy, k=k, rz=rz, clase=clase,
                               obj=obj, ax=ax or wx, ay=ay or wy}
        end
    end

    for ty = 0, 12 do for tx = 0, 19 do
        local tipo = mundo.gridGet(tx, ty)
        if tipo == 2 or tipo == 3 or tipo == 5 then
            local cx = tx*16+8
            local _, _, _, rz = proy(cx, ty*16+8)
            if rz and rz < 340 then
                if tipo == 2 then mete(cx, ty*16+12, "roca", {tx=tx, ty=ty})
                elseif tipo == 3 then mete(cx, ty*16+12, "veta", {tx=tx, ty=ty})
                else mete(cx, ty*16+16, "muro", {tx=tx, ty=ty}) end
            end
        end
    end end

    for _,m in ipairs({{40,6},{95,0},{140,8},{185,0},{230,6},{280,0},{-6,4},{326,4},{-40,70},{360,70},{-48,130},{368,130},{-54,190},{374,190}}) do
        mete(m[1], m[2], "montana", nil)
    end
    if mundo.dibujarModulo then mete(26, 124, "nave", nil) end
    for _, iv in ipairs(mundo.invernaderos or {}) do
        mete(iv.tx*16+8, iv.ty*16+15, "iv", iv)
    end
    for _, t in ipairs(mundo.torres or {}) do
        mete(t.tx*16+8, t.ty*16+16, "torre", t)
    end
    for _, ab in ipairs(mundo.abonos or {}) do
        mete(ab.x, ab.y+4, "abono", ab)
    end
    for _, e in ipairs(mundo.alienigenas or {}) do
        if not e.muerto then mete(e.x, e.y+e.tam+1, "bicho", e) end
    end
    for _, a in ipairs(mundo.astronautas or {}) do
        if not a.dentro then mete(a.x, a.y+4, "colono", a) end
    end
    for _, p in ipairs(mundo.proyectiles or {}) do
        mete(p.x, p.y, "proy", p)
    end
    local parts = mundo.particulas or {}
    for i = 1, math.min(#parts, 140) do
        local p = parts[i]
        mete(p.x, p.y, "part", p)
    end
    for _, c in ipairs(mundo.capsulas or {}) do
        if c.fase == "cae" then mete(c.x, c.y, "capsula", c) end
    end

    table.sort(lista, function(a, b) return a.rz > b.rz end)

    -- ===== pintado de cada valla =====
    for _, o in ipairs(lista) do
        local k, c = o.k, o.clase

        -- sombra de contacto ANTES del sprite, para lo que no la trae
        if c == "iv" then sombra(o.sx, o.sy, 8*k, 2.5*k)
        elseif c == "torre" then sombra(o.sx, o.sy, 6*k, 2*k)
        elseif c == "nave" then sombra(o.sx, o.sy, 24*k, 5*k) end

        g.push()
        g.translate(o.sx, o.sy)
        g.scale(k, k)
        g.translate(-o.ax, -o.ay)

        if c == "montana" then
            local a = 46 * (0.7 + hash(o.ax*3+ (mundo.semillaMontanas or 1), o.ay)*0.7)
            local sem = mundo.semillaMontanas or 1
            local espejo = hash(o.ax+sem, o.ay) > 0.5 and -1 or 1
            local r1 = hash(o.ax+sem, o.ay)*0.5+0.75
            local r2 = hash(o.ay, o.ax+sem)*0.5+0.75
            local pts = {o.ax-a*espejo,o.ay, o.ax-a*0.8*espejo,o.ay-a*0.9*r1, o.ax-a*0.35*espejo,o.ay-a*0.55,
                         o.ax,o.ay-a*1.25*r2, o.ax+a*0.4*espejo,o.ay-a*0.6, o.ax+a*0.85*espejo,o.ay-a*0.95*r1, o.ax+a*espejo,o.ay}
            g.setColor(0.55,0,0,1); g.polygon("fill", pts)
            g.setColor(0,0,0,1); g.polygon("line", pts)
            g.line(o.ax,o.ay-a*1.25*r2, o.ax-a*0.1*espejo,o.ay-a*0.4)
            g.line(o.ax-a*0.8*espejo,o.ay-a*0.9*r1, o.ax-a*0.3*espejo,o.ay-a*0.25)
        elseif c == "colono" then
            mundo.dibujarAstronauta(o.obj)
        elseif c == "bicho" then
            mundo.dibujarAlien(o.obj)
        elseif c == "iv" then
            mundo.dibujarInvernadero(o.obj)
        elseif c == "nave" then
            mundo.dibujarModulo()
        elseif c == "torre" then
            local px, py = o.obj.tx*16, o.obj.ty*16
            g.setColor(0,0,0,1)
            g.rectangle("fill", px+5, py+6, 6, 10)
            g.rectangle("fill", px+3, py+3, 10, 4)
            g.rectangle("fill", px+7, py, 2, 3)
            g.setColor(1,0,0,1)
            g.rectangle("fill", px+7, py+8, 2, 2)
            if o.obj.vida < 60 then
                g.setColor(0,0,0,1); g.rectangle("fill", px+2, py-3, 12, 2)
                g.setColor(1,0,0,1)
                g.rectangle("fill", px+2, py-3, 12*o.obj.vida/60, 2)
            end
        elseif c == "abono" then
            local ab = o.obj
            if not (ab.t and ab.t < 10 and math.floor(ab.t*4)%2 == 0) then
                g.setColor(0,0,0,1)
                g.rectangle("fill", ab.x-4, ab.y-4, 8, 8)
            end
        elseif c == "roca" or c == "veta" then
            local tx, ty = o.obj.tx, o.obj.ty
            local px, py = tx*16, ty*16
            local w = 8 + math.floor(hash(tx*7, ty*13)*5)
            local ht = 5 + math.floor(hash(tx, ty*3)*4)
            local x0, base = px + 8 - w/2, py + 12
            g.setColor(0,0,0,1)
            g.rectangle("fill", x0, base-ht, w, ht)
            g.rectangle("fill", x0+2, base-ht-2, w-4, 2)
            if c == "veta" then
                g.setColor(1,0,0,1)
                g.rectangle("fill", px+6, base-ht+1, 2, 1)
                g.rectangle("fill", px+5, base-ht+2, 4, 1)
                g.rectangle("fill", px+6, base-ht+3, 2, 1)
            end
        elseif c == "muro" then
            local px, py = o.obj.tx*16, o.obj.ty*16
            g.setColor(0,0,0,1)
            g.rectangle("fill", px+2, py-10, 12, 26)
            g.setColor(1,0,0,1)
            g.rectangle("fill", px+4, py-6, 8, 1)
            g.rectangle("fill", px+4, py, 8, 1)
            g.rectangle("fill", px+4, py+6, 8, 1)
        elseif c == "proy" then
            g.translate(o.obj.x, o.obj.y)
            g.rotate(o.obj.angulo or 0)
            g.setColor(0,0,0,1)
            g.rectangle("fill", -2, 0, 5, 1)
        elseif c == "part" then
            local p = o.obj
            g.setColor(p.color[1], p.color[2], p.color[3],
                       math.max(0, p.vida/p.vidaMax))
            g.rectangle("fill", p.x, p.y, p.tam, p.tam)
        elseif c == "capsula" then
            local cc = o.obj
            local cx, cy = cc.x, cc.y - (cc.alt or 0)
            g.setColor(0,0,0,1)
            g.rectangle("fill", cx-3, cy-6, 7, 8)
            g.rectangle("fill", cx-1, cy+2, 3, 3)
            g.rectangle("fill", cx-5, cy-9, 2, 3)
            g.rectangle("fill", cx+4, cy-9, 2, 3)
            g.setColor(1,0,0,1)
            g.rectangle("fill", cx-1, cy-4, 3, 2)
        end
        g.pop()
    end

    -- ===== seleccion: el colono manda, tambien en 3D =====
    local function marcaSel(a)
        if a and not a.dentro then
            local sx, sy, k = proy(a.x, a.y+4)
            if sx then esquinas3D(sx, sy-5*k, k) end
        end
    end
    if mundo.selGrupo and #mundo.selGrupo > 0 then
        for _, a in ipairs(mundo.selGrupo) do marcaSel(a) end
    else
        marcaSel(mundo.selAstro)
    end
    if mundo.selNave then
        local sx, sy, k = proy(26, 124)
        if sx then esquinas3D(sx, sy-22*k, k*2.6) end
    end

    g.setScissor()
end

return S