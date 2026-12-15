local function OpenHistoryMenu(plate)
    local res = lib.callback.await('lama_stk:lookupPlate', false, plate)
    local history = res and res.history or {}
    local opts = {}

    if #history == 0 then
        opts[1] = { title = 'Žádné záznamy', description = 'Toto vozidlo zatím neabsolvovalo žádnou STK.', disabled = true }
    else
        for i = 1, #history do
            local h = history[i]
            local resLabel = h.result == 'passed' and 'PROŠLO' or (h.result == 'conditional' and 'PODMÍNĚNÉ' or 'NEPROŠLO')
            opts[#opts + 1] = {
                title = ('%s — %s (%s)'):format(h.serial, resLabel, h.issued_str),
                description = ('Dílna: %s | Mechanik: %s\nPlatnost do: %s | Poznámka: %s'):format(
                    h.workshop_label, h.mechanic_name, h.expires_str, h.note ~= '' and h.note or '—'
                ),
                icon = h.result == 'failed' and 'fa-solid fa-xmark' or 'fa-solid fa-check'
            }
        end
    end

    lib.registerContext({
        id = 'lama_stk_history_' .. LamaSTK.CleanPlate(plate),
        title = ('Archív STK — %s'):format(plate),
        options = opts
    })
    lib.showContext('lama_stk_history_' .. LamaSTK.CleanPlate(plate))
end

local function OpenOfficeMenu(isKiosk)
    local data = lib.callback.await('lama_stk:getOfficeData', false)
    if not data then return end

    local newFee = Config.OfficeFees.newCard + (isKiosk and Config.OfficeFees.kioskExtra or 0)
    local dupFee = Config.OfficeFees.duplicate + (isKiosk and Config.OfficeFees.kioskExtra or 0)

    local options = {}

    -- 1. Vydání nového dokladu z fyzického protokolu
    local protoCount = #data.protocols
    options[#options + 1] = {
        title = ('Vydání nového dokladu STK ($%d)'):format(newFee),
        description = protoCount > 0
            and ('Máš u sebe %d protokol(ů) od mechanika připravených k výměně za kartu.'):format(protoCount)
            or 'Nemáš u sebe žádný protokol z technické prohlídky (stk_protocol).',
        icon = 'fa-solid fa-id-card',
        disabled = protoCount == 0,
        onSelect = function()
            local sub = {}
            for i = 1, #data.protocols do
                local item = data.protocols[i]
                local m = item.metadata or {}
                sub[#sub + 1] = {
                    title = ('SPZ: %s — %s'):format(m.plate or '?', m.vehicle_name or '?'),
                    description = ('Číslo: %s | Platnost do: %s | Poplatek: $%d'):format(m.serial or '?', m.expires_str or '?', newFee),
                    icon = 'fa-solid fa-file-circle-check',
                    onSelect = function()
                        local res = lib.callback.await('lama_stk:claimCard', false, item.slot, isKiosk)
                        lib.notify({ title = 'Úřad STK', description = res.message, type = res.ok and 'success' or 'error' })
                    end
                }
            end
            lib.registerContext({ id = 'lama_stk_claim_list', title = 'Vyber protokol k vydání', menu = 'lama_stk_office', options = sub })
            lib.showContext('lama_stk_claim_list')
        end
    }

    -- 2. Vystavení duplikátu
    options[#options + 1] = {
        title = ('Vystavit duplikát dokladu ($%d)'):format(dupFee),
        description = 'Ztratil jsi kartu STK? Nech si vytisknout kopii pro vozidlo s aktivní STK.',
        icon = 'fa-solid fa-copy',
        onSelect = function()
            local sub = {}
            for i = 1, #data.vehicles do
                local v = data.vehicles[i]
                if v.status == 'active' and v.expires_at and data.now <= v.expires_at then
                    sub[#sub + 1] = {
                        title = ('%s — %s'):format(v.plate, v.vehicle_name or 'Vozidlo'),
                        description = ('Platnost do: %s | Poplatek: $%d'):format(v.expires_str, dupFee),
                        icon = 'fa-solid fa-print',
                        onSelect = function()
                            local res = lib.callback.await('lama_stk:issueDuplicate', false, v.plate, isKiosk)
                            lib.notify({ title = 'Úřad STK', description = res.message, type = res.ok and 'success' or 'error' })
                        end
                    }
                end
            end
            if #sub == 0 then
                sub[1] = { title = 'Žádná aktivní STK', description = 'Nemáš žádné vozidlo s aktivní platnou STK.', disabled = true }
            end
            lib.registerContext({ id = 'lama_stk_dup_list', title = 'Duplikát STK', menu = 'lama_stk_office', options = sub })
            lib.showContext('lama_stk_dup_list')
        end
    }

    -- 3. Přehled vlastních vozidel a archív
    options[#options + 1] = {
        title = 'Přehled mých vozidel a archív STK',
        description = 'Zobrazí stav platnosti u všech tvých registrovaných vozidel.',
        icon = 'fa-solid fa-list-check',
        onSelect = function()
            local sub = {}
            for i = 1, #data.vehicles do
                local v = data.vehicles[i]
                local statusText = 'BEZ STK'
                local icon = 'fa-solid fa-circle-xmark'
                if v.status == 'revoked' then
                    statusText = 'ZABAVENO POLICIÍ'
                elseif v.expires_at and data.now > v.expires_at then
                    statusText = ('PROŠLÉ (%s)'):format(v.expires_str)
                elseif v.status == 'pending_pickup' then
                    statusText = ('ČEKÁ NA VYZVEDNUTÍ (do %s)'):format(v.expires_str)
                    icon = 'fa-solid fa-clock'
                elseif v.status == 'active' then
                    local daysLeft = math.max(0, math.ceil((v.expires_at - data.now) / 86400))
                    statusText = ('PLATNÉ — zbývá %d dní (do %s)'):format(daysLeft, v.expires_str)
                    icon = 'fa-solid fa-circle-check'
                end

                sub[#sub + 1] = {
                    title = ('SPZ: %s'):format(v.plate),
                    description = statusText .. '\nKliknutím zobrazíš archív prohlídek.',
                    icon = icon,
                    onSelect = function()
                        OpenHistoryMenu(v.plate)
                    end
                }
            end
            if #sub == 0 then
                sub[1] = { title = 'Žádná vozidla', description = 'Nevlastníš žádná registrovaná vozidla.', disabled = true }
            end
            lib.registerContext({ id = 'lama_stk_my_vehicles', title = 'Moje vozidla — STK', menu = 'lama_stk_office', options = sub })
            lib.showContext('lama_stk_my_vehicles')
        end
    }

    lib.registerContext({
        id = 'lama_stk_office',
        title = isKiosk and 'Samoobslužný e-Kiosek STK (Expres)' or 'Úřad — Evidence STK',
        options = options
    })
    lib.showContext('lama_stk_office')
end

CreateThread(function()
    -- Spawn NPC úředníků + blipy
    for i, npc in ipairs(Config.OfficeNPCs) do
        local ped = LamaSTK.SpawnPed(npc.model, npc.coords)
        exports.ox_target:addLocalEntity(ped, {
            {
                name = 'lama_stk_office_npc_' .. i,
                icon = 'fa-solid fa-building-columns',
                label = npc.label,
                distance = 2.5,
                onSelect = function()
                    OpenOfficeMenu(false)
                end
            }
        })

        if npc.blip and npc.blip.enabled then
            local blip = AddBlipForCoord(npc.coords.x, npc.coords.y, npc.coords.z)
            SetBlipSprite(blip, npc.blip.sprite)
            SetBlipColour(blip, npc.blip.color)
            SetBlipScale(blip, npc.blip.scale)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentString(npc.blip.label)
            EndTextCommandSetBlipName(blip)
        end
    end

    -- Spawn samoobslužných e-Kiosků
    for i, kiosk in ipairs(Config.Kiosks) do
        local obj = LamaSTK.SpawnProp(kiosk.model, kiosk.coords)
        exports.ox_target:addLocalEntity(obj, {
            {
                name = 'lama_stk_kiosk_' .. i,
                icon = 'fa-solid fa-desktop',
                label = kiosk.label,
                distance = 2.0,
                onSelect = function()
                    OpenOfficeMenu(true)
                end
            }
        })
    end
end)