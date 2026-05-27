local RESOURCE = GetCurrentResourceName()

local function debugPrint(...)
    if not Config.Debug then return end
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

local function kvpKey(vehicleKey)
    return ('az_fingerprint:%s'):format(vehicleKey)
end

local function readRecord(vehicleKey)
    local raw = GetResourceKvpString(kvpKey(vehicleKey))
    if not raw or raw == '' then
        return {
            vehicleKey = vehicleKey,
            sides = {}
        }
    end

    local decoded = json.decode(raw)
    if type(decoded) ~= 'table' then
        return {
            vehicleKey = vehicleKey,
            sides = {}
        }
    end

    decoded.sides = decoded.sides or {}
    return decoded
end

local function writeRecord(vehicleKey, record)
    SetResourceKvp(kvpKey(vehicleKey), json.encode(record))
end

local function getIdentifierByType(src, identifierType)
    local byType = GetPlayerIdentifierByType(src, identifierType)
    if byType and byType ~= '' then
        return byType
    end

    local identifiers = GetPlayerIdentifiers(src)
    for _, identifier in ipairs(identifiers) do
        if identifier:find(identifierType .. ':', 1, true) == 1 then
            return identifier
        end
    end

    return ''
end

local function getDiscordId(src)
    local raw = getIdentifierByType(src, 'discord')
    return raw:gsub('discord:', '')
end

local function getLicense(src)
    return getIdentifierByType(src, 'license')
end

local function isoNow()
    return os.date('!%Y-%m-%d %H:%M:%S UTC')
end

local function canUseResource(src)
    if Config.AllowAnyoneToUse then
        return true
    end

    return IsPlayerAceAllowed(src, Config.RequiredAce)
end


local function FrameworkGetCharacterName(src)
    return GetPlayerName(src) or ('Player %s'):format(src)
end


local function FrameworkGetDepartment(src)
    return 'UNASSIGNED'
end


local function FrameworkGetBadge(src)
    return ''
end

local function buildFingerprintRecord(src, payload)
    return {
        source = src,
        name = FrameworkGetCharacterName(src),
        department = FrameworkGetDepartment(src),
        badge = FrameworkGetBadge(src),
        discordId = getDiscordId(src),
        license = getLicense(src),
        plate = normalizePlate(payload.plate),
        side = payload.side,
        collectedAt = isoNow(),
        seed = table.concat({
            tostring(src),
            getDiscordId(src),
            getLicense(src),
            tostring(os.time())
        }, ':')
    }
end

local function sanitizePayload(payload)
    if type(payload) ~= 'table' then return nil end
    local side = payload.side == 'right' and 'right' or 'left'
    local plate = normalizePlate(payload.plate)
    local vehicleKey = tostring(payload.vehicleKey or '')
    if vehicleKey == '' and plate ~= '' then
        vehicleKey = ('plate:%s'):format(plate)
    end

    if vehicleKey == '' or plate == '' then
        return nil
    end

    return {
        side = side,
        plate = plate,
        vehicleKey = vehicleKey,
        netId = tonumber(payload.netId) or 0
    }
end

RegisterNetEvent('az_fingerprint_evidence:server:markPrint', function(payload)
    local src = source
    payload = sanitizePayload(payload)
    if not payload then return end

    if not canUseResource(src) then
        TriggerClientEvent('az_fingerprint_evidence:client:notify', src, {
            title = 'Fingerprint Evidence',
            description = 'You are not allowed to use this evidence interaction.',
            type = 'error'
        })
        return
    end

    local stored = readRecord(payload.vehicleKey)
    stored.plate = payload.plate
    stored.updatedAt = isoNow()
    stored.sides = stored.sides or {}
    stored.sides[payload.side] = buildFingerprintRecord(src, payload)

    writeRecord(payload.vehicleKey, stored)
    debugPrint(('Stored print for %s on %s'):format(payload.vehicleKey, payload.side))

    TriggerClientEvent('az_fingerprint_evidence:client:notify', src, {
        title = 'Fingerprint Evidence',
        description = ('Your fingerprint was left on the %s taillight of %s.'):format(payload.side, payload.plate),
        type = 'success'
    })
end)

RegisterNetEvent('az_fingerprint_evidence:server:requestDust', function(payload)
    local src = source
    payload = sanitizePayload(payload)
    if not payload then return end

    if not canUseResource(src) then
        TriggerClientEvent('az_fingerprint_evidence:client:dustResponse', src, {
            ok = false,
            message = 'You are not allowed to dust for fingerprints.'
        })
        return
    end

    local stored = readRecord(payload.vehicleKey)
    local record = stored.sides and stored.sides[payload.side] or nil

    if not record then
        TriggerClientEvent('az_fingerprint_evidence:client:dustResponse', src, {
            ok = false,
            message = ('No fingerprint is stored on the %s taillight.'):format(payload.side)
        })
        return
    end

    record.side = payload.side
    record.plate = payload.plate ~= '' and payload.plate or record.plate

    TriggerClientEvent('az_fingerprint_evidence:client:dustResponse', src, {
        ok = true,
        side = payload.side,
        netId = payload.netId,
        record = record
    })
end)

RegisterCommand('clearvehicleprint', function(source, args)
    if source ~= 0 and not canUseResource(source) then
        TriggerClientEvent('az_fingerprint_evidence:client:notify', source, {
            title = 'Fingerprint Evidence',
            description = 'You are not allowed to clear stored prints.',
            type = 'error'
        })
        return
    end

    local plate = normalizePlate(table.concat(args, ' '))
    if plate == '' then
        if source == 0 then
            print('Usage: clearvehicleprint <plate>')
        else
            TriggerClientEvent('az_fingerprint_evidence:client:notify', source, {
                title = 'Fingerprint Evidence',
                description = 'Usage: /clearvehicleprint <plate>',
                type = 'inform'
            })
        end
        return
    end

    DeleteResourceKvp(kvpKey(('plate:%s'):format(plate)))

    if source == 0 then
        print(('Cleared fingerprint evidence for plate %s'):format(plate))
    else
        TriggerClientEvent('az_fingerprint_evidence:client:notify', source, {
            title = 'Fingerprint Evidence',
            description = ('Cleared fingerprint evidence for %s.'):format(plate),
            type = 'success'
        })
    end
end, true)
