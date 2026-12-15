LamaSTK = {}
LamaSTK.NuiOpen = false
LamaSTK.CurrentCard = nil
LamaSTK.SpawnedEntities = {}
LamaSTK.NotifiedPlates = {}

function LamaSTK.HasJob(jobTable)
    local pd = ESX.GetPlayerData()
    if not pd or not pd.job then return false end
    local minGrade = jobTable[pd.job.name]
    if minGrade == nil then return false end
    return (pd.job.grade or 0) >= minGrade
end

function LamaSTK.CleanPlate(plate)
    if type(plate) ~= 'string' then return '' end
    return plate:gsub('%s+', ''):upper()
end

function LamaSTK.SpawnPed(model, coords)
    local hash = joaat(model)
    lib.requestModel(hash, 5000)
    local ped = CreatePed(4, hash, coords.x, coords.y, coords.z - 1.0, coords.w, false, true)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetModelAsNoLongerNeeded(hash)
    LamaSTK.SpawnedEntities[#LamaSTK.SpawnedEntities + 1] = ped
    return ped
end

function LamaSTK.SpawnProp(model, coords)
    local hash = joaat(model)
    lib.requestModel(hash, 5000)
    local obj = CreateObject(hash, coords.x, coords.y, coords.z - 1.0, false, false, false)
    SetEntityHeading(obj, coords.w)
    PlaceObjectOnGroundProperly(obj)
    FreezeEntityPosition(obj, true)
    SetEntityInvincible(obj, true)
    SetModelAsNoLongerNeeded(hash)
    LamaSTK.SpawnedEntities[#LamaSTK.SpawnedEntities + 1] = obj
    return obj
end

function LamaSTK.OpenCard(metadata, serverTime, canShare)
    if LamaSTK.NuiOpen then return end
    LamaSTK.NuiOpen = true
    LamaSTK.CurrentCard = metadata
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openCard',
        accentColor = Config.AccentColor,
        card = metadata,
        serverTime = serverTime,
        canShare = canShare == true
    })
end

RegisterNetEvent('lama_stk:openCardUI', function(metadata, serverTime, canShare)
    LamaSTK.OpenCard(metadata, serverTime, canShare)
end)

RegisterNUICallback('closeCard', function(_, cb)
    LamaSTK.NuiOpen = false
    LamaSTK.CurrentCard = nil
    SetNuiFocus(false, false)
    cb('ok')
end)

RegisterNUICallback('shareCard', function(_, cb)
    local card = LamaSTK.CurrentCard
    LamaSTK.NuiOpen = false
    LamaSTK.CurrentCard = nil
    SetNuiFocus(false, false)

    if not card then return cb('ok') end

    local coords = GetEntityCoords(cache.ped)
    local closestPlayer = lib.getClosestPlayer(coords, 4.0, false)
    if not closestPlayer then
        lib.notify({ title = 'STK', description = 'Nikdo není dostatečně blízko, komu bys doklad ukázal.', type = 'error' })
        return cb('ok')
    end

    lib.requestAnimDict('mp_common', 3000)
    TaskPlayAnim(cache.ped, 'mp_common', 'givetake1_a', 8.0, -8.0, 1500, 49, 0, false, false, false)
    TriggerServerEvent('lama_stk:showCardToPlayer', GetPlayerServerId(closestPlayer), card)
    lib.notify({ title = 'STK', description = 'Ukázal jsi osvědčení STK osobě poblíž.', type = 'success' })
    cb('ok')
end)

exports('useSTKCard', function(data, slot)
    if not slot or not slot.metadata or not slot.metadata.plate then
        lib.notify({ title = 'STK', description = 'Tento doklad je poškozený nebo prázdný.', type = 'error' })
        return
    end
    local serverTime = lib.callback.await('lama_stk:getServerTime', false)
    LamaSTK.OpenCard(slot.metadata, serverTime, true)
end)

lib.onCache('vehicle', function(veh)
    if not veh or veh == 0 then return end
    if GetPedInVehicleSeat(veh, -1) ~= cache.ped then return end

    local plate = GetVehicleNumberPlateText(veh)
    local clean = LamaSTK.CleanPlate(plate)
    if clean == '' or LamaSTK.NotifiedPlates[clean] then return end

    local netId = NetworkGetEntityIsNetworked(veh) and NetworkGetNetworkIdFromEntity(veh) or 0
    local info = lib.callback.await('lama_stk:checkVehicleOnEnter', false, plate, netId)
    if not info then return end

    LamaSTK.NotifiedPlates[clean] = true

    if info.status == 'missing' then
        lib.notify({
            title = 'Technická kontrola (STK)',
            description = ('Vozidlo %s nemá platnou STK! Navštiv mechanika.'):format(plate),
            type = 'warning',
            duration = 6500
        })
    elseif info.status == 'revoked' then
        lib.notify({
            title = 'Technická kontrola (STK)',
            description = ('Vozidlu %s byla policií odebrána technická způsobilost!'):format(plate),
            type = 'error',
            duration = 7000
        })
    elseif info.status == 'expired' then
        lib.notify({
            title = 'Technická kontrola (STK)',
            description = ('Platnost STK u vozidla %s vypršela (%s).'):format(plate, info.expiresStr),
            type = 'error',
            duration = 6500
        })
    elseif info.valid and info.expiresAt then
        local serverTime = lib.callback.await('lama_stk:getServerTime', false)
        local hoursLeft = (info.expiresAt - serverTime) / 3600
        if hoursLeft > 0 and hoursLeft <= Config.ExpiryWarningHours then
            lib.notify({
                title = 'Technická kontrola (STK)',
                description = ('STK u vozidla %s vyprší za %.0f hod. (%s).'):format(plate, hoursLeft, info.expiresStr),
                type = 'warning',
                duration = 6000
            })
        end
    end
end)

exports('GetVehicleSTK', function(plateOrEntity)
    if type(plateOrEntity) == 'number' and DoesEntityExist(plateOrEntity) then
        local cached = Entity(plateOrEntity).state.lama_stk
        if cached then return cached end
        plateOrEntity = GetVehicleNumberPlateText(plateOrEntity)
    end
    local res = lib.callback.await('lama_stk:lookupPlate', false, tostring(plateOrEntity or ''))
    return res and res.active or { valid = false, status = 'missing', expiresAt = 0 }
end)

AddEventHandler('onResourceStop', function(resName)
    if resName ~= GetCurrentResourceName() then return end
    if LamaSTK.NuiOpen then
        SetNuiFocus(false, false)
    end
    for i = 1, #LamaSTK.SpawnedEntities do
        if DoesEntityExist(LamaSTK.SpawnedEntities[i]) then
            DeleteEntity(LamaSTK.SpawnedEntities[i])
        end
    end
end)
