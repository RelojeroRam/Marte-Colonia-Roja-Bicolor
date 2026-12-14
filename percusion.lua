-- percusion.lua =================================================
-- Generador de percusion con variaciones aleatorias y efectos
-- de ciencia ficcion para MARTE: COLONIA ROJA.
-- Sintetizador heredado de music.lua de Cave Planet Zoom,
-- reducido a percusion + FX: sin melodia, sin bajo.
-- API: load / update(dt, combate)
local percusion = {}
local SR = 44100
local MAX_ARM = 28
local function bl_wave(ph, f, tipo)
  local hmax = math.floor((SR * 0.45) / f)
  if hmax > MAX_ARM then hmax = MAX_ARM end
  if hmax < 1 then hmax = 1 end
  local w = 2 * math.pi * ph
  local v = 0
  if tipo == "cua" then
    for h = 1, hmax, 2 do v = v + math.sin(w * h) / h end
    v = v * 1.2
  elseif tipo == "sie" then
    for h = 1, hmax do
      v = v + math.sin(w * h) / h * ((h % 2 == 1) and 1 or -1)
    end
    v = v * 0.6
  else  -- tri
    local sgn = 1
    for h = 1, hmax, 2 do
      v = v + sgn * math.sin(w * h) / (h * h)
      sgn = -sgn
    end
    v = v * 0.81
  end
  return v
end

local function makeSample(o)
  -- eco: cola de sala horneada en la muestra (profundidad sin 8 bits)
  local cola = o.eco and math.floor(SR * 0.45) or 0
  local n = math.max(16, math.floor(SR * o.dur)) + cola
  local data = love.sound.newSoundData(n, SR, 16, 1)
  local f0 = o.f0 or 440
  local f1 = o.f1 or f0
  local atk = o.atk or 0.005
  local rel = o.rel or (o.dur * 0.5)
  local harm = o.harm
  local lp = o.lp                -- paso bajo (Hz); nil = casi sin filtrar
  local hp = o.hp or 0           -- paso alto (Hz)
  local det = o.detune or 0      -- 2º oscilador desafinado: grosor analógico
  local drive = o.drive or 1     -- saturación suave (>1)
  local fase, fase2 = 0, 0
  local buf = {}
  local nbase = n - cola
  for i = 0, nbase - 1 do
    local t = i / SR
    local p = t / o.dur
    local f = f0 + (f1 - f0) * p
    if o.vibr and o.vibr > 0 then
      f = f * (1 + o.vibr * math.sin(2 * math.pi * (o.vibf or 6) * t))
    end
    fase = fase + f / SR
    local v
    if o.onda == "rui" then
      v = math.random() * 2 - 1
elseif harm then
v = 0
for _, h in ipairs(harm) do
local m = h.m or h[1] or 1
local a = h.a or h[2] or 1
v = v + math.sin(2 * math.pi * fase * m) * a
end
    else
      local tipo = o.onda or "cua"
      v = bl_wave(fase % 1, f, tipo)
      if det > 0 then
        fase2 = fase2 + (f * (1 + det)) / SR
        v = (v + bl_wave(fase2 % 1, f, tipo) * 0.6) * 0.7
      end
    end
    if o.noise and o.noise > 0 then
      v = v * (1 - o.noise) + (math.random() * 2 - 1) * o.noise
    end
    -- Ataque suavizado y release exponencial: adiós a los clicks
    local env = 1
    if t < atk then local a = t / atk; env = a * a * (3 - 2 * a) end
    local trest = o.dur - t
    if trest < rel then local r = trest / rel; env = env * r * r end
    v = v * env
    if drive ~= 1 then
      v = v * drive
      v = v / (1 + math.abs(v) * 0.35)   -- clip blando, no escalonado
    end
    buf[i] = v
  end
  for i = nbase, n - 1 do buf[i] = 0 end
  -- Filtros post: paso bajo de 2 polos (redondea) y paso alto opcional
  local cut = lp or (SR * 0.42)
  if cut < SR * 0.45 then
    local a = 1 - math.exp(-2 * math.pi * cut / SR)
    for _ = 1, 2 do
      local y = 0
      for i = 0, n - 1 do y = y + a * (buf[i] - y); buf[i] = y end
    end
  end
  if hp > 0 then
    local a = 1 - math.exp(-2 * math.pi * hp / SR)
    local y = 0
    for i = 0, n - 1 do
      local x = buf[i]
      y = y + a * (x - y)
      buf[i] = x - y
    end
  end
  -- Sala: tres rebotes suaves y cada vez mas oscuros (eco de cueva
  -- marciana, no de consola). La cola ya viene en el tamano n.
  if o.eco then
    local seco = {}
    for i = 0, n - 1 do seco[i] = buf[i] end
    local rebotes = {{0.09, 0.32}, {0.17, 0.20}, {0.27, 0.12}}
    for _, r in ipairs(rebotes) do
      local d = math.floor(SR * r[1])
      local y = 0
      local a = 1 - math.exp(-2 * math.pi * 1600 / SR)  -- rebote oscuro
      for i = 0, nbase - 1 do
        y = y + a * (seco[i] - y)
        if i + d < n then buf[i + d] = buf[i + d] + y * r[2] * o.eco end
      end
    end
  end
  -- Normaliza el pico y aplica el vol de la receta (el balance entre
  -- instrumentos lo sigue llevando inst.vol en play(), como siempre)
  local peak = 0
  for i = 0, n - 1 do
    local a = math.abs(buf[i])
    if a > peak then peak = a end
  end
  local g = (peak > 0.0001) and (1 / peak) or 1
  for i = 0, n - 1 do
    local v = buf[i] * g * (o.vol or 0.5)
    if v > 1 then v = 1 elseif v < -1 then v = -1 end
    data:setSample(i, v)
  end
  return data
end
local INST = {}
local function buildInstruments()
    -- Instrumentos simulados por codigo a partir de los que le
    -- gustaron a Jose de Virtuosity Percussion (sin archivos):
    -- shaker hacia abajo, conga aguda silenciada, arbol de
    -- campanas y timbal bajo. Mas el bombo suave de siempre,
    -- ya sin papel de base: solo aparece de vez en cuando.
    INST = {
        shaker = {data = makeSample({onda="rui", dur=0.22, atk=0.06, rel=0.16, hp=4500, lp=9000, eco=0.4, vol=0.45}), vol=0.4},
        conga  = {data = makeSample({onda="tri", f0=330, f1=215, dur=0.16, atk=0.002, rel=0.12, noise=0.18, lp=2600, eco=0.8, vol=0.55}), vol=0.6},
        campana = {data = makeSample({harm={{1,1},{2.74,0.6},{5.43,0.3},{8.21,0.15}}, f0=2093, dur=0.5, atk=0.001, rel=0.45, hp=900, lp=9000, eco=0.6, vol=0.35}), vol=0.32},
        timbal = {data = makeSample({harm={{1,1},{1.48,0.7},{2.09,0.45},{2.94,0.25}}, f0=196, f1=175, dur=0.4, atk=0.002, rel=0.32, noise=0.12, lp=3200, eco=1.0, vol=0.55}), vol=0.6},
        bombo  = {data = makeSample({onda="tri", f0=110, f1=40, dur=0.38, atk=0.004, rel=0.30, lp=260, drive=1.4, noise=0.04, eco=0.7, vol=0.6}), vol=0.7},
    }
    for _,inst in pairs(INST) do
        inst.src = love.audio.newSource(inst.data, "static")
    end
end

local function tocar(nombre, vol, tono)
    local inst = INST[nombre]
    if not inst then return end
    local ok, c = pcall(function() return inst.src:clone() end)
    if not ok or not c then return end
    c:setVolume((vol or 1) * inst.vol)
    if tono then c:setPitch(tono) end
    c:play()
end

-- Piezas: cada pieza dura 4 compases con su instrumento y su
-- caracter; entre piezas puede tocar silencio. Ritmo lento y
-- mucho aire: la percusion acompana, no manda.
local paso, acc, compas = 0, 0, 0
local pieza = "silencio"
local campanas = 0  -- cascada del arbol de campanas en curso

local function nuevaPieza(combate)
    local r = math.random()
    if combate then
        if r < 0.4 then pieza = "timbal"
        elseif r < 0.7 then pieza = "conga"
        elseif r < 0.85 then pieza = "mixta"
        else pieza = "shaker" end
    else
        if r < 0.25 then pieza = "silencio"
        elseif r < 0.5 then pieza = "shaker"
        elseif r < 0.7 then pieza = "conga"
        elseif r < 0.85 then pieza = "campanas"
        else pieza = "mixta" end
    end
end

function percusion.load()
    pcall(buildInstruments)
    nuevaPieza(false)
end

function percusion.update(dt, combate)
    if not INST.bombo then return end
    local bpm = combate and 82 or 62
    acc = acc + dt
    local durPaso = 60 / bpm / 4
    while acc >= durPaso do
        acc = acc - durPaso
        paso = paso % 16 + 1
        if paso == 1 then
            compas = compas + 1
            if compas % 4 == 1 then nuevaPieza(combate) end
            if pieza == "campanas" and math.random() < 0.7 then campanas = 8 end
        end
        -- arbol de campanas: cascada descendente de campanitas
        if campanas > 0 then
            tocar("campana", 0.5 + math.random() * 0.4, 0.7 + campanas * 0.09)
            campanas = campanas - 1
        end
        local v = 0.7 + math.random() * 0.4
        if pieza == "shaker" then
            if paso % 4 == 3 and math.random() < 0.8 then tocar("shaker", v) end
            if paso == 1 and math.random() < 0.3 then tocar("conga", v * 0.7, 0.9) end
        elseif pieza == "conga" then
            if (paso == 1 or paso == 7 or paso == 11) and math.random() < 0.85 then
                tocar("conga", v, 0.92 + math.random() * 0.16)
            end
            if paso == 14 and math.random() < 0.4 then tocar("shaker", v * 0.8) end
        elseif pieza == "timbal" then
            if (paso == 1 or paso == 9) and math.random() < 0.9 then tocar("timbal", v) end
            if paso == 13 and math.random() < 0.5 then tocar("timbal", v * 0.8, 1.12) end
            if paso == 5 and math.random() < 0.4 then tocar("bombo", v * 0.8) end
        elseif pieza == "mixta" then
            if paso == 1 and math.random() < 0.6 then tocar("bombo", v * 0.8) end
            if paso == 6 and math.random() < 0.6 then tocar("conga", v) end
            if paso == 11 and math.random() < 0.5 then tocar("timbal", v * 0.8, 0.95) end
            if paso % 4 == 3 and math.random() < 0.5 then tocar("shaker", v * 0.8) end
        end
        -- "silencio" y "campanas": sin base, solo la cascada
    end
end

return percusion
