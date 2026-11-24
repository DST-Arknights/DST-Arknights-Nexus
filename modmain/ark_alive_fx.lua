local aliveFxSymbol = Symbol("alive_fx")

local function OnDeath(inst)
  local fxs = inst[aliveFxSymbol]
  if fxs then
    local symbols = {}
    for symbol in pairs(fxs) do
      table.insert(symbols, symbol)
    end
    for _, symbol in ipairs(symbols) do
      RemoveAliveFx(inst, symbol)
    end
  end
end


function GLOBAL.AddAliveFx(inst, fx)
  if not inst or not inst:IsValid() or not fx or not fx:IsValid() then
    return nil
  end
  if inst.components.health and inst.components.health:IsDead() then
    return nil
  end
  local fxs = GetAliveFx(inst)
  if fxs == nil then
    return nil
  end
  local symbol = Symbol("alive_fx")
  fxs[symbol] = fx
  fx.entity:SetParent(inst.entity)
  fx:ListenForEvent("onremove", function()
    RemoveAliveFx(inst, symbol)
  end)
  return symbol
end

function GLOBAL.GetAliveFx(inst)
  if not inst or not inst:IsValid() then
    return nil
  end
  local fxs = inst[aliveFxSymbol]
  if fxs == nil then
    fxs = {}
    inst[aliveFxSymbol] = fxs
    inst:ListenForEvent("death", OnDeath)
  end
  return fxs
end

function GLOBAL.RemoveAliveFx(inst, fxSymbol)
  if not inst or fxSymbol == nil then
    return
  end
  local fxs = inst[aliveFxSymbol]
  local fx = fxs ~= nil and fxs[fxSymbol] or nil
  if fx then
    fxs[fxSymbol] = nil
    if fx:IsValid() then
      fx:Remove()
    end
  end
end
