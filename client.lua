local RESOURCE = GetCurrentResourceName()
local activeDust = nil
local pendingDustVehicle = nil
local registeredTarget = false
local debugEnabled = Config.Debug == true
local debugState = {
    vehicle = nil,
    hitCoords = nil,
    leftBone = nil,
    rightBone = nil,
    chosen = nil,
    canInteract = false,
    lastReason = nil,
    updatedAt = 0,
}

local function debugPrint(...)
    if not debugEnabled then return end
    print(('^3[%s]^7'):format(RESOURCE), ...)
end

local function trim(value)
    if not value then return '' end
    return (value:gsub('^%s+', ''):gsub('%s+$', ''))
end

local function normalizePlate(plate)
    plate = trim(plate or '')
    plate = plate:gsub('%s+', ' ')
    return string.upper(plate)
end

local function getVehicleKey(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end
    local plate = normalizePlate(GetVehicleNumberPlateText(vehicle))
    if plate == '' then return nil end
    return ('plate:%s'):format(plate), plate
end

local function loadAnimDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > timeout then
            return false
        end
        Wait(10)
    end
    return true
end

local function dist(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    local dz = a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function vecToString(v)
    if not v then return 'nil' end
    return ('(%.2f, %.2f, %.2f)'):format(v.x or 0.0, v.y or 0.0, v.z or 0.0)
end

local function getBonePosition(vehicle, boneName)
    local boneIndex = GetEntityBoneIndexByName(vehicle, boneName)
    if boneIndex == -1 then return nil, nil end
    return boneIndex, GetWorldPositionOfEntityBone(vehicle, boneIndex)
end

local function getPedCoords()
    return GetEntityCoords(PlayerPedId())
end

local function swapSide(side)
    return side == 'right' and 'left' or 'right'
end

local function getTapClipSide(vehicleSide)
    if Config.MirrorVehicleSideForTap then
        return swapSide(vehicleSide)
    end
    return vehicleSide
end

local function updateDebugState(data)
    debugState.vehicle = data.vehicle or debugState.vehicle
    debugState.hitCoords = data.hitCoords or debugState.hitCoords
    debugState.leftBone = data.leftBone or debugState.leftBone
    debugState.rightBone = data.rightBone or debugState.rightBone
    debugState.chosen = data.chosen or debugState.chosen
    if data.canInteract ~= nil then debugState.canInteract = data.canInteract end
    if data.lastReason ~= nil then debugState.lastReason = data.lastReason end
    debugState.updatedAt = GetGameTimer()
end

local function getClosestTaillight(vehicle, referenceCoords)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    local leftIndex, leftCoords = getBonePosition(vehicle, 'taillight_l')
    local rightIndex, rightCoords = getBonePosition(vehicle, 'taillight_r')
    local best = nil

    local function consider(boneName, side, boneIndex, boneCoords)
        if boneIndex and boneCoords then
            local d = dist(referenceCoords, boneCoords)
            if not best or d < best.distance then
                best = {
                    side = side,
                    boneName = boneName,
                    boneIndex = boneIndex,
                    coords = boneCoords,
                    distance = d,
                }
            end
        end
    end

    consider('taillight_l', 'left', leftIndex, leftCoords)
    consider('taillight_r', 'right', rightIndex, rightCoords)

    updateDebugState({
        vehicle = vehicle,
        leftBone = leftCoords,
        rightBone = rightCoords,
    })

    return best, leftCoords, rightCoords
end

local function resolveTaillightFromTarget(entity, hitCoords)
    local referenceCoords = hitCoords or getPedCoords()
    local best, leftCoords, rightCoords = getClosestTaillight(entity, referenceCoords)
    if not best then
        updateDebugState({
            vehicle = entity,
            hitCoords = hitCoords,
            leftBone = leftCoords,
            rightBone = rightCoords,
            chosen = nil,
            canInteract = false,
            lastReason = 'No taillight bones found'
        })
        return nil
    end

    local pedCoords = getPedCoords()
    best.pedDistance = dist(pedCoords, best.coords)

    local localOffset = GetOffsetFromEntityGivenWorldCoords(entity, pedCoords.x, pedCoords.y, pedCoords.z)
    best.isRearHalf = (localOffset.y or 0.0) <= (Config.RearHalfThreshold or 0.25)
    best.pedVehicleOffset = localOffset

    updateDebugState({
        vehicle = entity,
        hitCoords = hitCoords,
        leftBone = leftCoords,
        rightBone = rightCoords,
        chosen = best,
    })

    return best
end

local function playTaillightTap(vehicle, vehicleSide)
    local ped = PlayerPedId()
    if ped == 0 or IsEntityDead(ped) then return false end

    local boneName = (vehicleSide == 'right') and 'taillight_r' or 'taillight_l'
    local clipSide = getTapClipSide(vehicleSide)
    local clip = Config.TapAnim.clips[clipSide]
    local boneIndex = GetEntityBoneIndexByName(vehicle, boneName)

    if boneIndex ~= -1 then
        local coords = GetWorldPositionOfEntityBone(vehicle, boneIndex)
        TaskTurnPedToFaceCoord(ped, coords.x, coords.y, coords.z, 350)
        Wait(200)
    end

    if not loadAnimDict(Config.TapAnim.dict) then
        return false
    end

    debugPrint(('tap vehicleSide=%s clipSide=%s bone=%s'):format(vehicleSide, clipSide, boneName))
    TaskPlayAnim(ped, Config.TapAnim.dict, clip, 8.0, 8.0, Config.TapAnimDuration, 48, 0.0, false, false, false)
    Wait(Config.TapAnimDuration + 50)
    ClearPedSecondaryTask(ped)
    return true
end

local function playDustAnim(vehicle, side)
    local ped = PlayerPedId()
    if ped == 0 or IsEntityDead(ped) then return end

    local boneName = (side == 'right') and 'taillight_r' or 'taillight_l'
    local boneIndex = GetEntityBoneIndexByName(vehicle, boneName)
    if boneIndex ~= -1 then
        local coords = GetWorldPositionOfEntityBone(vehicle, boneIndex)
        TaskTurnPedToFaceCoord(ped, coords.x, coords.y, coords.z, 400)
        Wait(250)
    end

    if loadAnimDict(Config.DustAnim.dict) then
        TaskPlayAnim(ped, Config.DustAnim.dict, Config.DustAnim.clip, 4.0, 4.0, Config.DustingAnimDuration, 49, 0.0, false, false, false)
    end
end

local function stopDustAnim()
    local ped = PlayerPedId()
    if ped ~= 0 then
        StopAnimTask(ped, Config.DustAnim.dict, Config.DustAnim.clip, 1.0)
        ClearPedSecondaryTask(ped)
    end
end

local function setUiOpen(state, payload)
    SetNuiFocus(state, state)
    SendNUIMessage(payload)
end

local function evaluateTaillightUse(entity, distance, coords)
    if not entity or entity == 0 or not DoesEntityExist(entity) then
        updateDebugState({ canInteract = false, lastReason = 'invalid entity', chosen = nil })
        return false, 'invalid entity', nil
    end
    if IsPedInAnyVehicle(PlayerPedId(), false) then
        updateDebugState({ canInteract = false, lastReason = 'player in vehicle' })
        return false, 'player in vehicle', nil
    end
    if distance and distance > ((Config.TargetDistance or 0.9) + 0.05) then
        updateDebugState({ canInteract = false, lastReason = ('too far distance=%.2f'):format(distance) })
        return false, 'too far', nil
    end

    local best = resolveTaillightFromTarget(entity, coords)
    if not best then
        updateDebugState({ canInteract = false, lastReason = 'no taillight resolved' })
        return false, 'no taillight', nil
    end
    if not best.isRearHalf then
        updateDebugState({ canInteract = false, lastReason = 'not in rear half', chosen = best })
        return false, 'not rear half', best
    end
    if best.distance > (Config.BoneInteractRadius or 0.45) then
        updateDebugState({ canInteract = false, lastReason = ('missed bone hitDistance=%.2f'):format(best.distance), chosen = best })
        return false, 'aim closer to bone', best
    end
    if best.pedDistance > ((Config.TargetDistance or 0.9) + 0.15) then
        updateDebugState({ canInteract = false, lastReason = ('ped too far pedDistance=%.2f'):format(best.pedDistance), chosen = best })
        return false, 'ped too far', best
    end

    updateDebugState({ canInteract = true, lastReason = 'ok', chosen = best })
    return true, nil, best
end

local function canUseTaillight(entity, distance, coords)
    local ok = evaluateTaillightUse(entity, distance, coords)
    return ok
end

local function getTargetedSideOrNotify(entity, coords)
    local ok, reason, best = evaluateTaillightUse(entity, nil, coords)
    if ok and best then
        debugPrint(('selected bone=%s vehicleSide=%s hit=%s left=%s right=%s'):format(
            best.boneName,
            best.side,
            vecToString(coords),
            vecToString(debugState.leftBone),
            vecToString(debugState.rightBone)
        ))
        return best.side
    end

    local message = 'Aim directly at the taillight.'
    if reason == 'no taillight' then
        message = 'No usable taillight bone found on that vehicle.'
    elseif reason == 'not rear half' then
        message = 'Move closer to the rear taillight.'
    elseif reason == 'ped too far' or reason == 'too far' then
        message = 'You are too far from the taillight.'
    end

    Config.Notify({
        title = 'Fingerprint Evidence',
        description = message,
        type = 'error'
    })
    return nil
end

local function formatEvidenceForClipboard(record)
    local lines = {
        ('Fingerprint Match'),
        ('Plate: %s'):format(record.plate or 'UNKNOWN'),
        ('Side: %s'):format(record.side or 'unknown'),
        ('Player Name: %s'):format(record.name or 'UNKNOWN'),
        ('Department: %s'):format(record.department or 'UNASSIGNED'),
        ('Badge: %s'):format(record.badge ~= '' and record.badge or 'N/A'),
        ('Discord ID: %s'):format(record.discordId ~= '' and record.discordId or 'N/A'),
        ('License: %s'):format(record.license ~= '' and record.license or 'N/A'),
        ('Collected: %s'):format(record.collectedAt or 'N/A')
    }

    return table.concat(lines, '\t\n')
end

local function finishDusting(success)
    if not activeDust then return end

    local payload = activeDust
    activeDust = nil

    setUiOpen(false, { action = 'close' })
    FreezeEntityPosition(PlayerPedId(), false)
    stopDustAnim()

    if not success then
        return
    end

    local clipboardText = formatEvidenceForClipboard(payload.record)
    CreateThread(function()
        Wait(100)
        pcall(function()
            lib.setClipboard(clipboardText)
        end)
    end)

    local description = ('Matched %s (%s) on the %s taillight. Copied to clipboard.')
        :format(payload.record.name or 'UNKNOWN', payload.record.discordId ~= '' and payload.record.discordId or 'no discord', payload.record.side or 'unknown')

    Config.Notify({
        title = 'Fingerprint Match',
        description = description,
        type = 'success'
    })
end

local function openDustUi(vehicle, side, record)
    if activeDust then
        finishDusting(false)
    end

    activeDust = {
        vehicle = vehicle,
        side = side,
        record = record
    }

    FreezeEntityPosition(PlayerPedId(), true)
    playDustAnim(vehicle, side)

    setUiOpen(true, {
        action = 'open',
        threshold = Config.DustRevealThreshold,
        seed = record.seed or record.discordId or record.license or record.name or tostring(math.random(1000, 9999)),
        side = side,
        plate = record.plate or 'UNKNOWN'
    })
end

RegisterNUICallback('close', function(_, cb)
    cb({ ok = true })
    finishDusting(false)
end)

RegisterNUICallback('dustComplete', function(_, cb)
    cb({ ok = true })
    finishDusting(true)
end)

RegisterNetEvent('az_fingerprint_evidence:client:dustResponse', function(response)
    if not response or not response.ok then
        Config.Notify({
            title = 'Fingerprint Dusting',
            description = response and response.message or 'No fingerprint found on that taillight.',
            type = 'error'
        })
        return
    end

    local vehicle = pendingDustVehicle
    pendingDustVehicle = nil

    if (not vehicle or vehicle == 0 or not DoesEntityExist(vehicle)) and response.netId and response.netId ~= 0 then
        vehicle = NetworkGetEntityFromNetworkId(response.netId)
    end

    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then
        Config.Notify({
            title = 'Fingerprint Dusting',
            description = 'Vehicle entity is no longer available.',
            type = 'error'
        })
        return
    end

    openDustUi(vehicle, response.side, response.record)
end)

local function handleMark(vehicle, side)
    local vehicleKey, plate = getVehicleKey(vehicle)
    if not vehicleKey then
        Config.Notify({
            title = 'Fingerprint Evidence',
            description = 'Unable to identify that vehicle plate.',
            type = 'error'
        })
        return
    end

    if not playTaillightTap(vehicle, side) then
        Config.Notify({
            title = 'Fingerprint Evidence',
            description = 'Failed to play taillight tap animation.',
            type = 'error'
        })
        return
    end

    TriggerServerEvent('az_fingerprint_evidence:server:markPrint', {
        vehicleKey = vehicleKey,
        plate = plate,
        side = side
    })
end

local function handleDust(vehicle, side)
    local vehicleKey, plate = getVehicleKey(vehicle)
    if not vehicleKey then
        Config.Notify({
            title = 'Fingerprint Evidence',
            description = 'Unable to identify that vehicle plate.',
            type = 'error'
        })
        return
    end

    pendingDustVehicle = vehicle

    TriggerServerEvent('az_fingerprint_evidence:server:requestDust', {
        vehicleKey = vehicleKey,
        plate = plate,
        side = side,
        netId = NetworkGetNetworkIdFromEntity(vehicle)
    })
end

local function registerTargetOptions()
    if registeredTarget then return end
    registeredTarget = true

    exports.ox_target:addGlobalVehicle({
        {
            name = 'az_fingerprint_mark',
            label = (Config.TargetLabels and Config.TargetLabels.mark) or 'Leave fingerprint',
            icon = Config.TargetIcons.mark,
            bones = { 'taillight_l', 'taillight_r' },
            distance = Config.TargetDistance,
            canInteract = function(entity, distance, coords)
                return canUseTaillight(entity, distance, coords)
            end,
            onSelect = function(data)
                local side = getTargetedSideOrNotify(data.entity, data.coords)
                if not side then return end
                handleMark(data.entity, side)
            end
        },
        {
            name = 'az_fingerprint_dust',
            label = (Config.TargetLabels and Config.TargetLabels.dust) or 'Dust for fingerprint',
            icon = Config.TargetIcons.dust,
            bones = { 'taillight_l', 'taillight_r' },
            distance = Config.TargetDistance,
            canInteract = function(entity, distance, coords)
                return canUseTaillight(entity, distance, coords)
            end,
            onSelect = function(data)
                local side = getTargetedSideOrNotify(data.entity, data.coords)
                if not side then return end
                handleDust(data.entity, side)
            end
        }
    })

    debugPrint('ox_target vehicle options registered')
end

RegisterNetEvent('az_fingerprint_evidence:client:notify', function(data)
    Config.Notify(data)
end)

RegisterCommand(Config.DebugCommand or 'fingerdebug', function()
    debugEnabled = not debugEnabled
    Config.Notify({
        title = 'Fingerprint Debug',
        description = debugEnabled and 'Debug enabled.' or 'Debug disabled.',
        type = 'inform'
    })
    debugPrint('Debug toggled on')
end, false)

CreateThread(function()
    while GetResourceState('ox_target') ~= 'started' do
        Wait(500)
    end
    registerTargetOptions()
end)

CreateThread(function()
    while true do
        if debugEnabled and Config.DebugMarkers then
            local now = GetGameTimer()
            if debugState.updatedAt ~= 0 and (now - debugState.updatedAt) < 2000 then
                if debugState.leftBone then
                    DrawMarker(28, debugState.leftBone.x, debugState.leftBone.y, debugState.leftBone.z + 0.03, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.06, 0.06, 0.06, 0, 180, 255, 180, false, false, 2, nil, nil, false)
                end
                if debugState.rightBone then
                    DrawMarker(28, debugState.rightBone.x, debugState.rightBone.y, debugState.rightBone.z + 0.03, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.06, 0.06, 0.06, 255, 120, 0, 180, false, false, 2, nil, nil, false)
                end
                if debugState.hitCoords then
                    DrawMarker(28, debugState.hitCoords.x, debugState.hitCoords.y, debugState.hitCoords.z + 0.05, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.07, 0.07, 0.07, 255, 255, 255, 220, false, false, 2, nil, nil, false)
                end
                if debugState.chosen and debugState.chosen.coords then
                    DrawMarker(1, debugState.chosen.coords.x, debugState.chosen.coords.y, debugState.chosen.coords.z + 0.07, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.08, 0.08, 0.08, 0, 255, 120, 160, false, false, 2, nil, nil, false)
                end
            end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= RESOURCE then return end
    if activeDust then
        SetNuiFocus(false, false)
        FreezeEntityPosition(PlayerPedId(), false)
        stopDustAnim()
    end
end)
