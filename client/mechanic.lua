local inspectedVehicles = {}

local CHECK_POINTS = {
    { key = 'engine', label = 'Zkontrolovat motor (STK)', icon = 'fa-solid fa-wrench', bones = { 'bonnet', 'engine', 'chassis' }, anim = { dict = 'mini@repair', clip = 'fixing_a_ped' }, duration = 3500 },
    { key = 'wheels', label = 'Zkontrolovat brzdy a kola (STK)', icon = 'fa-solid fa-circle-dot', bones = { 'wheel_lf', 'wheel_rf', 'wheel_lr', 'wheel_rr', 'wheel_f', 'wheel_r' }, anim = { dict = 'amb@world_human_vehicle_mechanic@male@base', clip = 'base' }, duration = 3000 },
    { key = 'exhaust', label = 'Změřit emise / výfuk (STK)', icon = 'fa-solid fa-smog', bones = { 'exhaust', 'boot', 'taillight_l' }, anim = { dict = 'amb@medic@standing@kneel@base', clip = 'base' }, duration = 3000 },
    { key = 'body', label = 'Zkontrolovat skla a karoserii (STK)', icon = 'fa-solid fa-car-burst', bones = { 'windscreen', 'door_dside_f', 'door_pside_f', 'handlebars' }, anim = { dict = 'amb@world_human_clipboard@male@idle_a', clip = 'idle_c' }, duration = 2500 }
}

local function GetVehicleDiagnostics(veh)
    local enginePct = math.max(0, math.floor((GetVehicleEngineHealth(veh) / 1000.0) * 100))
    local bodyPct = math.max(0, math.floor((GetVehicleBodyHealth(veh) / 1000.0) * 100))
    local tint = GetVehicleWindowTint(veh)
    local hasTurbo = IsToggleModOn(veh, 18)
    local hasNeon = false
    for i = 0, 3 do
        if IsVehicleNeonLightEnabled(veh, i) then
            hasNeon = true
            break
        end
    end

    local brokenWindows = 0
    for i = 0, 7 do
        if not IsVehicleWindowIntact(veh, i) then
            brokenWindows = brokenWindows + 1
        end
    end

    return {
        engine_pct = enginePct,
        body_pct = bodyPct,
        window_tint = tint,
        turbo = hasTurbo,
        neons = hasNeon,
        broken_windows = brokenWindows
    }
end

local function CountCompletedChecks(veh)
    local state = inspectedVehicles[veh]
    if not state then return 0 end
    local count = 0
    for _, pt in ipairs(CHECK_POINTS) do
        if state[pt.key] then count = count + 1 end
    end
    return count
end

local function PerformCheckPoint(veh, pt)
    if Config.UseSkillCheck then
        local passed = lib.skillCheck({ 'easy', 'easy' }, { 'w', 'a', 's', 'd' })
        if not passed then
            lib.notify({ title = 'STK', description = 'Kontrola se nezdařila, zkus to znovu.', type = 'error' })
            return
        end
    end

    local ok = lib.progressCircle({
        duration = pt.duration,
        label = pt.label,
        position = 'bottom',
        useWhileDead = false,
        canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = pt.anim
    })

    if not ok then return end

    inspectedVehicles[veh] = inspectedVehicles[veh] or {}
    inspectedVehicles[veh][pt.key] = true

    local done = CountCompletedChecks(veh)
    local total = #CHECK_POINTS
    lib.notify({
        title = 'Prohlídka STK',
        description = ('Bod dokončen (%d/%d).'):format(done, total),
        type = done == total and 'success' or 'inform'
    })
end

local function OpenInspectionForm(veh)
    local diag = GetVehicleDiagnostics(veh)
    local tintText = diag.window_tint >= 1 and ('Zatmavená (stupeň %d)'):format(diag.window_tint) or 'Čirá'

    lib.alertDialog({
        header = 'Výsledek diagnostiky vozidla',
        content = ('**Motor:** %d%%  \n**Karoserie:** %d%%  \n**Rozbitá okna:** %d  \n**Fólie na sklech:** %s  \n**Turbo:** %s  \n**Neony:** %s  \n\n*Rozhodnutí o schválení je na tobě. Reálný stav vozidla se ukládá do záznamu.*'):format(
            diag.engine_pct,
            diag.body_pct,
            diag.broken_windows,
            tintText,
            diag.turbo and 'Ano' or 'Ne',
            diag.neons and 'Ano' or 'Ne'
        ),
        centered = true
    })

    local input = lib.inputDialog('Vypsání protokolu STK', {
        { type = 'input', label = 'Název auta (vyplň ručně)', placeholder = 'Např. Karin Sultan RS', required = true },
        { type = 'input', label = 'SPZ vozidla (vyplň ručně)', placeholder = 'Např. 46ABC123', required = true },
        { type = 'select', label = 'Typ vozidla', options = Config.VehicleTypes, required = true },
        { type = 'select', label = 'Barva vozidla', options = Config.VehicleColors, required = true },
        {
            type = 'select',
            label = 'Výsledek prohlídky',
            options = {
                { value = 'passed', label = 'Prošlo (Plná způsobilost)' },
                { value = 'conditional', label = 'Podmíněně (Dočasná — nutné opravy)' },
                { value = 'failed', label = 'Neprošlo (Nezpůsobilé)' }
            },
            required = true
        },
        { type = 'select', label = 'Časová platnost dokladu', options = Config.ValidityOptions, default = '14', required = true },
        { type = 'input', label = 'Poznámka mechanika (volitelné)', placeholder = 'Např. vyměnit brzdy, sundat fólie...' }
    })

    if not input then return end

    local closestPlayer = lib.getClosestPlayer(GetEntityCoords(cache.ped), 5.0, false)
    local customerId = closestPlayer and GetPlayerServerId(closestPlayer) or nil

    local res = lib.callback.await('lama_stk:submitInspection', false, {
        vehicleName = input[1],
        plate = input[2],
        vehicleType = input[3],
        vehicleColor = input[4],
        result = input[5],
        validityDays = input[6],
        note = input[7] or '',
        realPlate = GetVehicleNumberPlateText(veh),
        netId = NetworkGetEntityIsNetworked(veh) and NetworkGetNetworkIdFromEntity(veh) or 0,
        customerId = customerId,
        diagnostics = diag
    })

    if res and res.ok then
        inspectedVehicles[veh] = nil
        lib.notify({ title = 'STK', description = res.message, type = res.failed and 'warning' or 'success', duration = 6000 })
    else
        lib.notify({ title = 'STK', description = res and res.message or 'Chyba při ukládání STK.', type = 'error' })
    end
end

local function IsInspectionStarted(veh)
    return inspectedVehicles[veh] ~= nil and inspectedVehicles[veh].started == true
end

CreateThread(function()
    -- 1. Zahájení prohlídky: teprve po tomto kroku se ukážou kontrolní body
    exports.ox_target:addGlobalVehicle({
        {
            name = 'lama_stk_start_inspection',
            icon = 'fa-solid fa-clipboard-check',
            label = 'Zahájit STK prohlídku',
            distance = 3.0,
            canInteract = function(entity)
                if not LamaSTK.HasJob(Config.MechanicJobs) then return false end
                if IsPedInAnyVehicle(cache.ped, false) then return false end
                return not IsInspectionStarted(entity)
            end,
            onSelect = function(data)
                inspectedVehicles[data.entity] = { started = true }
                lib.notify({
                    title = 'Prohlídka STK',
                    description = ('Prohlídka zahájena. Projdi všechny kontrolní body (%d).'):format(#CHECK_POINTS),
                    type = 'inform'
                })
            end
        }
    })

    -- 2. Kontrolní body: viditelné jen po zahájení prohlídky
    for _, pt in ipairs(CHECK_POINTS) do
        exports.ox_target:addGlobalVehicle({
            {
                name = 'lama_stk_check_' .. pt.key,
                icon = pt.icon,
                label = pt.label,
                bones = pt.bones,
                distance = 2.5,
                canInteract = function(entity)
                    if not LamaSTK.HasJob(Config.MechanicJobs) then return false end
                    if IsPedInAnyVehicle(cache.ped, false) then return false end
                    if not IsInspectionStarted(entity) then return false end
                    return not (inspectedVehicles[entity] and inspectedVehicles[entity][pt.key])
                end,
                onSelect = function(data)
                    PerformCheckPoint(data.entity, pt)
                end
            }
        })
    end

    -- 3. Vypsání protokolu: až po dokončení všech kontrol
    exports.ox_target:addGlobalVehicle({
        {
            name = 'lama_stk_issue_protocol',
            icon = 'fa-solid fa-file-signature',
            label = 'Vypsat protokol STK',
            distance = 3.0,
            canInteract = function(entity)
                if not LamaSTK.HasJob(Config.MechanicJobs) then return false end
                if IsPedInAnyVehicle(cache.ped, false) then return false end
                if not IsInspectionStarted(entity) then return false end
                return CountCompletedChecks(entity) >= #CHECK_POINTS
            end,
            onSelect = function(data)
                OpenInspectionForm(data.entity)
            end
        }
    })
end)
