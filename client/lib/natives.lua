local Invoke <const> = Citizen.InvokeNative
local N = {}

function N.NetworkRequestControlOfEntity(entity)
    return Invoke(0xB69317BF5E782347, entity, Citizen.ResultAsInteger()) ~= 0
end

function N.NetworkHasControlOfEntity(entity)
    return Invoke(0x01BF60A500E28887, entity, Citizen.ResultAsInteger()) ~= 0
end

function N.IsModelInCdimage(model)
    return Invoke(0xD6F3B6D7716CFF8E, model, Citizen.ResultAsInteger()) ~= 0
end

function N.RequestModel(model, p1)
    Invoke(0xFA28FE3A6246FC30, model, p1)
end

function N.HasModelLoaded(model)
    return Invoke(0x1283B8B89DD5D1B6, model, Citizen.ResultAsInteger()) ~= 0
end

function N.SetModelAsNoLongerNeeded(model)
    Invoke(0x4AD96EF928BD4F9A, model)
end

function N.GetModelDimensions(modelHash)
    return Invoke(0xDCB8DDD5D054A7E7, modelHash, Citizen.PointerValueVector(), Citizen.PointerValueVector())
end

function N.CreateObjectNoOffset(modelHash, x, y, z, isNetwork, bScriptHostObj, dynamic, p7)
    return Invoke(0x9A294B2138ABB884, modelHash, (x + 0.0), (y + 0.0), (z + 0.0), isNetwork, bScriptHostObj, dynamic, p7, Citizen.ResultAsInteger())
end

function N.IsEntityAMissionEntity(entity)
    return Invoke(0x138190F64DB4BBD1, entity, Citizen.ResultAsInteger()) ~= 0
end

function N.GetEntityRotation(entity, rotationOrder)
    return Invoke(0xE09CAF86C32CB48F, entity, rotationOrder, Citizen.ResultAsVector())
end

function N.SetEntityRotation(entity, pitch, roll, yaw, rotationOrder, p5)
    Invoke(0x9CC8314DFEDE441E, entity, (pitch + 0.0), (roll + 0.0), (yaw + 0.0), rotationOrder, p5)
end

function N.SetEntityCoordsNoOffset(entity, xPos, yPos, zPos, xAxis, yAxis, zAxis)
    Invoke(0x239A3351AC1DA385, entity, (xPos + 0.0), (yPos + 0.0), (zPos + 0.0), xAxis, yAxis, zAxis)
end

function N.PlaceEntityOnGroundProperly(entity, p1)
    return Invoke(0x9587913B9E772D29, entity, p1, Citizen.ResultAsInteger()) ~= 0
end

function N.GetGroundZFor3dCoord(x, y, z, p4)
    local ok, groundZ = Invoke(0x24FA4267BB8D2431, (x + 0.0), (y + 0.0), (z + 0.0), Citizen.PointerValueFloat(), p4, Citizen.ResultAsInteger())
    return ok ~= 0, groundZ
end

function N.GetGroundZAndNormalFor3dCoord(x, y, z)
    local ok, groundZ, normal = Invoke(0x2A29CA9A6319E6AB, (x + 0.0), (y + 0.0), (z + 0.0), Citizen.PointerValueFloat(), Citizen.PointerValueVector(), Citizen.ResultAsInteger())
    return ok ~= 0, groundZ, normal
end

function N.FreezeEntityPosition(entity, toggle)
    Invoke(0x7D9EFB7AD6B19754, entity, toggle)
end

function N.IsEntityFrozen(entity)
    return Invoke(0x083D497D57B7400F, entity, Citizen.ResultAsInteger()) ~= 0
end

function N.SetDisableBreaking(object, toggle)
    Invoke(0x5CEC1A84620E7D5B, object, toggle)
end

function N.SetDisableFragDamage(object, toggle)
    Invoke(0x01BA3AED21C16CFB, object, toggle)
end

function N.DoesEntityHavePhysics(entity)
    return Invoke(0xA512B3F1B2A0B51C, entity, Citizen.ResultAsInteger()) ~= 0
end

function N.IsEntityStatic(entity)
    return Invoke(0x86468ADFA0F6B861, entity, Citizen.ResultAsInteger()) ~= 0
end

function N.SetEntityHasGravity(entity, toggle)
    Invoke(0x0CEDB728A1083FA7, entity, toggle)
end

function N.SetEntityDynamic(entity, toggle)
    Invoke(0xFBFC4473F66CE344, entity, toggle)
end

function N.ActivatePhysics(entity)
    Invoke(0x710311ADF0E20730, entity)
end

function N.SetActivateObjectPhysicsAsSoonAsItIsUnfrozen(object, toggle)
    Invoke(0x406137F8EF90EAF5, object, toggle)
end

function N.SetEntityAlpha(entity, alphaLevel, skin)
    Invoke(0x0DF7692B1D9E7BA7, entity, math.floor(alphaLevel), skin)
end

function N.SetEntityCollision(entity, toggle, keepPhysics)
    Invoke(0xF66F820909453B8C, entity, toggle, keepPhysics)
end

function N.GetEntityCollisionDisabled(entity)
    return Invoke(0xAA2FADD30F45A9DA, entity, Citizen.ResultAsInteger()) ~= 0
end

function N.SetEntityVelocity(entity, x, y, z)
    Invoke(0x1C99BB7B6E96D16F, entity, (x + 0.0), (y + 0.0), (z + 0.0))
end

function N.StartSyncLosProbe(x1, y1, z1, x2, y2, z2, flags, entityToIgnore, p8)
    return Invoke(0x377906D8A31E5586, (x1 + 0.0), (y1 + 0.0), (z1 + 0.0), (x2 + 0.0), (y2 + 0.0), (z2 + 0.0), flags, entityToIgnore, p8, Citizen.ResultAsInteger())
end

function N.GetShapeTestResult(shapeTestHandle)
    return Invoke(0xEDE8AC7C5108FB1D, shapeTestHandle, Citizen.PointerValueInt(), Citizen.PointerValueVector(), Citizen.PointerValueVector(), Citizen.PointerValueInt(), Citizen.ResultAsInteger())
end

function N.RenderScriptCams(render, ease, easeTime, p3, p4, renderingFlags)
    Invoke(0x33281167E4942E4F, render, ease, easeTime, p3, p4, renderingFlags)
end

function N.GetFinalRenderedCamCoord()
    return Invoke(0x5352E025EC2B416F, Citizen.ResultAsVector())
end

function N.GetFinalRenderedCamRot(rotationOrder)
    return Invoke(0x602685BD85DD26CA, rotationOrder, Citizen.ResultAsVector())
end

function N.SetFocusPosAndVel(x, y, z, offsetX, offsetY, offsetZ)
    Invoke(0x25F6EF88664540E2, (x + 0.0), (y + 0.0), (z + 0.0), (offsetX + 0.0), (offsetY + 0.0), (offsetZ + 0.0))
end

function N.ClearFocus()
    Invoke(0x86CCAF7CE493EFBE)
end

function N.RequestCollisionAtCoord(x, y, z)
    Invoke(0x0A3720F162A033C9, (x + 0.0), (y + 0.0), (z + 0.0))
end

function N.GetFinalRenderedCamFov()
    return Invoke(0x04AF77971E508F6A, Citizen.ResultAsFloat())
end

function N.GetScreenCoordFromWorldCoord(worldX, worldY, worldZ)
    local ok, screenX, screenY = Invoke(0xCB50D7AFCC8B0EC6, (worldX + 0.0), (worldY + 0.0), (worldZ + 0.0), Citizen.PointerValueFloat(), Citizen.PointerValueFloat(), Citizen.ResultAsInteger())
    return ok ~= 0, screenX, screenY
end

function N.IsUsingKeyboardAndMouse(control)
    return Invoke(0xA571D46727E2B718, control, Citizen.ResultAsInteger()) ~= 0
end

function N.SetMouseCursorThisFrame()
    Invoke(0xF12E4CCAF249DC10)
end

function N.RequestPropSet(hash)
    return Invoke(0xF3DE57A46D5585E9, hash, Citizen.ResultAsInteger()) ~= 0
end

function N.ReleasePropSet(hash)
    return Invoke(0xB1964A83B345B4AB, hash, Citizen.ResultAsInteger()) ~= 0
end

function N.HasPropSetLoaded(hash)
    return Invoke(0x48A88FC684C55FDC, hash, Citizen.ResultAsInteger()) ~= 0
end

function N.CreatePropSet(propsetType, x, y, z, placementType, heading, zProbe, p7, useVegMod)
    return Invoke(0xE65C5CBA95F0E510, propsetType, (x + 0.0), (y + 0.0), (z + 0.0), placementType, (heading + 0.0), (zProbe + 0.0), p7, useVegMod, Citizen.ResultAsInteger())
end

function N.DeletePropSet(propSet, p1, p2)
    Invoke(0x58AC173A55D9D7B4, propSet, p1, p2)
end

function N.IsPropSetFullyLoaded(propSet)
    return Invoke(0xF42DB680A8B2A4D9, propSet, Citizen.ResultAsInteger()) ~= 0
end

function N.GetEntitiesFromPropSet(propSet, itemSet, model, p3, p4)
    return Invoke(0x738271B660FE0695, propSet, itemSet, model, p3, p4, Citizen.ResultAsInteger())
end

function N.CreateItemset(p0)
    return Invoke(0xA1AF16083320065A, p0, Citizen.ResultAsInteger())
end

function N.GetIndexedItemInItemset(index, itemset)
    return Invoke(0x275A2E2C0FAB7612, index, itemset, Citizen.ResultAsInteger())
end

function N.IsItemsetValid(itemset)
    return Invoke(0xD30765D153EF5C76, itemset, Citizen.ResultAsInteger()) ~= 0
end

function N.DestroyItemset(itemset)
    Invoke(0x712BC69F10549B92, itemset)
end

function N.BgSetTextColor(red, green, blue, alpha)
    Invoke(0x16FA5CE47F184F1E, red, green, blue, alpha)
end

function N.BgSetTextScale(scaleX, scaleY)
    Invoke(0xA1253A3C870B6843, (scaleX + 0.0), (scaleY + 0.0))
end

function N.VarString(text)
    return Invoke(0xFA925AC00EB830B9, 10, "LITERAL_STRING", tostring(text), Citizen.ResultAsLong())
end

function N.BgDisplayText(text, x, y)
    Invoke(0x16794E044C9EFB58, N.VarString(text), (x + 0.0), (y + 0.0))
end

VX.Natives = N
