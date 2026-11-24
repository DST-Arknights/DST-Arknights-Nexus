local assets = {Asset("ANIM", "anim/ark_training_room.zip"),
  Asset("ATLAS", "images/ark_training_room.xml"),
  Asset("ATLAS", "images/map_icons/ark_training_room.xml"),
  }

local function fn()
  local inst = CreateEntity()

  inst.entity:AddTransform()
  inst.entity:AddAnimState()
  inst.entity:AddNetwork()
  inst.entity:AddMiniMapEntity()

  MakeObstaclePhysics(inst, .4)

  inst.AnimState:SetBank("ark_training_room")
  inst.AnimState:SetBuild("ark_training_room")
  inst.AnimState:PlayAnimation("idle", true)

  inst.MiniMapEntity:SetIcon("ark_training_room.tex")

  inst:AddTag("structure")
  inst:AddTag("ark_training_room")

  inst.entity:SetPristine()

  if not TheWorld.ismastersim then
    return inst
  end

  inst:AddComponent("inspectable")
  inst:AddComponent("lootdropper")
  inst:AddComponent("workable")
  inst:AddComponent("prototyper")

  inst.components.prototyper.trees = TUNING.PROTOTYPER_TREES.ARK_TRAINING_ROOM_ONE
  inst.components.prototyper.onactivate = function(inst, doer, recipe)
    if recipe ~= nil and recipe.manufacturedfn then
      recipe.manufacturedfn(inst, doer)
      return
    end
  end
  inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
  inst.components.workable:SetWorkLeft(4)
  inst.components.workable:SetOnFinishCallback(function(inst, worker)
    inst.components.lootdropper:DropLoot()
    local fx = SpawnPrefab("collapse_small")
    if fx ~= nil then
      fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
      fx:SetMaterial("wood")
    end
    inst:Remove()
  end)

  MakeSnowCovered(inst)
  MakeHauntableWork(inst)

  return inst
end

return Prefab("ark_training_room", fn, assets),
  MakePlacer('ark_training_room_placer', 'ark_training_room', 'ark_training_room', 'idle')
