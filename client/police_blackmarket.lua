local function ShowPoliceLookup(plate)
    local res = lib.callback.await('lama_stk:lookupPlate', false, plate)
    if not res then return end

    local active = res.active
    local options = {}

    if active.status == 'missing' then
        options[#options + 1] = {
            title = 'STAV: NENALEZENO V REGISTRU',
            description = 'Vozidlo nemá žádnou evidovanou STK (pokud má řidič kartu, jde o PADĚLEK!).',
            icon = 'fa-solid fa-triangle-exclamation'
        }
    else
        local d = active.data
        local stateText = active.valid and 'PLATNÉ' or (active.status == 'revoked' and 'ZABAVENO' or 'PROŠLÉ')
        options[#options + 1] = {
            title = ('STAV: %s (%s)'):format(stateText, d.serial),
            description = ('Vozidlo: %s (%s) | Barva: %s\nPlatnost: %s — %s\nPodepsal: %s (%s)\nPoznámka: %s'):format(
                d.vehicle_name, d.vehicle_type, d.vehicle_color,
                active.issuedStr, active.expiresStr,
                d.mechanic_name, d.workshop_label,
                d.note ~= '' and d.note or 'Bez poznámky'
            ),
            icon = active.valid and 'fa-solid fa-shield-halved' or 'fa-solid fa-ban'
        }
    end

    options[#options + 1] = {
        title = ('Archív prohlídek (%d záznamů)'):format(#res.history),
        description = 'Zobrazí historii všech schválení, zamítnutí i zabavení pro tuto SPZ.',
        icon = 'fa-solid fa-clock-rotate-left',
        onSelect = function()
            local sub = {}
            for i = 1, #res.history do
                local h = res.history[i]
                sub[#sub + 1] = {
                    title = ('%s | %s (%s)'):format(h.serial, h.status:upper(), h.issued_str),
                    description = ('%s (%s) | Mechanik: %s (%s)\nPoznámka: %s'):format(
                        h.vehicle_name, h.vehicle_color, h.mechanic_name, h.workshop_label,
                        h.revoked_reason or (h.note ~= '' and h.note or '—')
                    )
                }
            end
            if #sub == 0 then
                sub[1] = { title = 'Prázdný archív', disabled = true }
            end
            lib.registerContext({ id = 'lama_stk_pd_hist', title = 'Archív — ' .. plate, menu = 'lama_stk_pd_lookup', options = sub })
            lib.showContext('lama_stk_pd_hist')
        end
    }

    lib.registerContext({
        id = 'lama_stk_pd_lookup',
        title = 'Policejní registr STK — ' .. plate,
        options = options
    })
    lib.showContext('lama_stk_pd_lookup')
end

RegisterCommand('checkstk', function(_, args)
    if not LamaSTK.HasJob(Config.PoliceJobs) then
        return lib.notify({ title = 'STK', description = 'Tento příkaz je pouze pro policii.', type = 'error' })
    end
    local plate = table.concat(args, ' ')
    if plate == '' then
        return lib.notify({ title = 'STK', description = 'Použití: /checkstk [SPZ]', type = 'inform' })
    end
    ShowPoliceLookup(plate)
end, false)

local function OpenBlackmarketDialog()
    local input = lib.inputDialog(('Padělaná karta STK ($%d)'):format(Config.Blackmarket.price), {
        { type = 'input', label = 'Falešný název auta', placeholder = 'Např. Karin Sultan RS', required = true },
        { type = 'input', label = 'SPZ na kartě', placeholder = 'Např. 46ABC123', required = true },
        { type = 'select', label = 'Typ vozidla', options = Config.VehicleTypes, required = true },
        { type = 'select', label = 'Barva vozidla', options = Config.VehicleColors, required = true },
        { type = 'select', label = 'Platnost', options = Config.ValidityOptions, default = '30', required = true },
        { type = 'input', label = 'Falešný název servisu', placeholder = 'Např. LS Customs' },
        { type = 'input', label = 'Falešné jméno mechanika', placeholder = 'Např. Jan Novák' }
    })

    if not input then return end

    local res = lib.callback.await('lama_stk:createFakeCard', false, {
        vehicleName = input[1],
        plate = input[2],
        vehicleType = input[3],
        vehicleColor = input[4],
        validityDays = input[5],
        fakeWorkshop = input[6] or '',
        fakeMechanic = input[7] or ''
    })

    lib.notify({ title = 'Blackmarket', description = res.message, type = res.ok and 'success' or 'error', duration = 6500 })
end

CreateThread(function()
    exports.ox_target:addGlobalVehicle({
        {
            name = 'lama_stk_police_lookup',
            icon = 'fa-solid fa-magnifying-glass',
            label = 'Lustrace STK v registru',
            distance = 3.5,
            canInteract = function()
                return LamaSTK.HasJob(Config.PoliceJobs)
            end,
            onSelect = function(data)
                ShowPoliceLookup(GetVehicleNumberPlateText(data.entity))
            end
        },
        {
            name = 'lama_stk_police_revoke',
            icon = 'fa-solid fa-ban',
            label = 'Zabavit technickou způsobilost (STK)',
            distance = 3.5,
            canInteract = function()
                return LamaSTK.HasJob(Config.PoliceJobs)
            end,
            onSelect = function(data)
                local plate = GetVehicleNumberPlateText(data.entity)
                local input = lib.inputDialog('Zabavení STK — ' .. plate, {
                    { type = 'input', label = 'Důvod odebrání STK', placeholder = 'Např. nelegální tuning / těžká nehoda', required = true }
                })
                if not input then return end

                local closest = lib.getClosestPlayer(GetEntityCoords(cache.ped), 5.0, false)
                local targetId = closest and GetPlayerServerId(closest) or nil
                local netId = NetworkGetEntityIsNetworked(data.entity) and NetworkGetNetworkIdFromEntity(data.entity) or 0
                local res = lib.callback.await('lama_stk:revokeSTK', false, plate, input[1], targetId, netId)
                lib.notify({ title = 'Policie — STK', description = res.message, type = res.ok and 'success' or 'error' })
            end
        }
    })

    if Config.Blackmarket.enabled then
        local bmPed = LamaSTK.SpawnPed(Config.Blackmarket.model, Config.Blackmarket.coords)
        exports.ox_target:addLocalEntity(bmPed, {
            {
                name = 'lama_stk_blackmarket',
                icon = 'fa-solid fa-user-secret',
                label = ('Vyrobit padělanou STK ($%d)'):format(Config.Blackmarket.price),
                distance = 2.0,
                canInteract = function()
                    if next(Config.Blackmarket.allowedJobs) then
                        return LamaSTK.HasJob(Config.Blackmarket.allowedJobs)
                    end
                    return true
                end,
                onSelect = OpenBlackmarketDialog
            }
        })
    end
end)