-- fx.lua =====================================================
-- Efectos de ciencia ficcion para MARTE: COLONIA ROJA.
-- Separados de la percusion: aqui viven el theremin, el barrido,
-- el laser, el viento y la radio de siempre, mas tres nuevos
-- (pulso, radar, cristal). Sin bases ritmicas: solo eventos
-- escasos al azar, con silencios largos entre ellos.
-- API: load / update(dt, combate)
local fx = {}
local SR = 44100

local function makeSample(o)
  local n = math.max(16, math.floor(SR * o.dur))
  local data = love.sound.newSoundData(n, SR, 16, 1)
  local f0, f1 = o.f0 or 440, o.f1 or o.f0 or 440
  local atk, rel = o.atk or 0.005, o.rel or o.dur * 0.5
  local fase, buf = 0, {}
  for i = 0, n - 1 do
    local t, p = i / SR, (i / SR) / o.dur
    local f = f0 + (f1 - f0) * p
    if o.vibr then f = f * (1 + o.vibr * math.sin(2 * math.pi * (o.vibf or 6) * t)) end
    fase = fase + f / SR
    local v
    if o.onda == "rui" then
      v = math.random() * 2 - 1
    elseif o.harm then
      v = 0
      for _, h in ipairs(o.harm) do v = v + math.sin(2 * math.pi * fase * h[1]) * h[2] end
    elseif o.onda == "sie" then
      local ph = fase % 1
      v = 0
      for h = 1, 12 do v = v + math.sin(2 * math.pi * ph * h) / h * ((h % 2 == 1) and 1 or -1) end
      v = v * 0.6
    elseif o.onda == "cua" then
      local ph = fase % 1
      v = 0
      for h = 1, 11, 2 do v = v + math.sin(2 * math.pi * ph * h) / h end
      v = v * 1.2
    else
      v = math.sin(2 * math.pi * fase)
    end
    local env = 1
    if t < atk then local a = t / atk; env = a * a * (3 - 2 * a) end
    local trest = o.dur - t
    if trest < rel then local r = trest / rel; env = env * r * r end
    buf[i] = v * env
  end
  local cut = o.lp or (SR * 0.42)
  if cut < SR * 0.45 then
    local a = 1 - math.exp(-2 * math.pi * cut / SR)
    for _ = 1, 2 do
      local y = 0
      for i = 0, n - 1 do y = y + a * (buf[i] - y); buf[i] = y end
    end
  end
  local peak = 0
  for i = 0, n - 1 do peak = math.max(peak, math.abs(buf[i])) end
  local g = (peak > 0.0001) and (1 / peak) or 1
  for i = 0, n - 1 do
    local v = buf[i] * g * (o.vol or 0.4)
    if v > 1 then v = 1 elseif v < -1 then v = -1 end
    data:setSample(i, v)
  end
  return data
end

local INST = {}
local function build()
  INST = {
    -- los de siempre, tal cual sonaban
    laser    = {data = makeSample({onda="sie", f0=900, f1=240, dur=0.16, atk=0.002, rel=0.1, lp=4500, vol=0.4}), vol=0.35},
    barrido  = {data = makeSample({onda="sie", f0=200, f1=900, dur=0.5, atk=0.01, rel=0.3, lp=3800, vol=0.4}), vol=0.3},
    theremin = {data = makeSample({harm={{1,1},{2,0.25}}, f0=660, f1=990, dur=0.9, atk=0.15, rel=0.5, vibr=0.03, vibf=5.5, lp=4200, vol=0.35}), vol=0.35},
    radio    = {data = makeSample({onda="cua", f0=1250, dur=0.07, atk=0.001, rel=0.04, lp=6000, vol=0.35}), vol=0.3},
    viento   = {data = makeSample({onda="rui", dur=2.5, atk=0.8, rel=1.2, lp=750, vol=0.5}), vol=0.35},
    -- nuevos: pulso grave, eco de radar y cristal de cuarzo
    pulso    = {data = makeSample({onda="sen", f0=90, f1=55, dur=0.7, atk=0.08, rel=0.5, lp=400, vol=0.5}), vol=0.5},
    radar    = {data = makeSample({onda="sen", f0=1560, dur=0.35, atk=0.002, rel=0.3, lp=5000, vol=0.3}), vol=0.28},
    cristal  = {data = makeSample({harm={{1,1},{2.76,0.5},{5.4,0.25}}, f0=1180, dur=0.8, atk=0.002, rel=0.7, lp=6500, vol=0.35}), vol=0.3},
  }
  for _, inst in pairs(INST) do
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

-- Eventos escasos: un sorteo cada pocos segundos, casi siempre silencio.
local espera = 4
function fx.load()
  pcall(build)
end

function fx.update(dt, combate)
  if not INST.laser then return end
  espera = espera - dt
  if espera > 0 then return end
  espera = combate and (2 + math.random() * 4) or (5 + math.random() * 9)
  local r = math.random()
  if combate then
    if r < 0.35 then tocar("laser", 0.6, 0.7 + math.random() * 0.6)
    elseif r < 0.55 then tocar("pulso", 0.9)
    elseif r < 0.75 then tocar("radar", 0.8, 0.9 + math.random() * 0.3)
    elseif r < 0.9 then tocar("barrido", 0.7) end
  else
    if r < 0.25 then tocar("theremin", 0.8, 0.8 + math.random() * 0.5)
    elseif r < 0.45 then tocar("viento", 0.7)
    elseif r < 0.62 then tocar("cristal", 0.8, 0.85 + math.random() * 0.4)
    elseif r < 0.78 then tocar("radio", 0.8, 0.9 + math.random() * 0.3)
    elseif r < 0.9 then tocar("radar", 0.6, 0.9 + math.random() * 0.3) end
  end
end

return fx
