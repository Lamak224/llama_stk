local function CleanPlate(plate)
    if type(plate) ~= 'string' then return '' end
    return plate:gsub('%s+', ''):upper()
end

local function FormatDate(ts)
    if not ts or ts == 0 then return 'N/A' end
    return os.date('%d.%m.%Y %H:%M', ts)
end

local function HasJob(xPlayer, jobTable)
    if not xPlayer or not xPlayer.job then return false end
    local minGrade = jobTable[xPlayer.job.name]
    if minGrade == nil then return false end
    return (xPlayer.job.grade or 0) >= minGrade
end

local function GenerateSerial()
    local year = os.date('%Y')
    local rand = math.random(1000, 9999)
    local suffix = string.char(math.random(65, 90))
    return ('STK-%s-%04d%s'):format(year, rand, suffix)
end

local function ChargePlayer(xPlayer, amount, preferredAccount)
    if amount <= 0 then return true end
    if preferredAccount == 'black_money' then
        local acc = xPlayer.getAccount('black_money')
        if acc and acc.money >= amount then
            xPlayer.removeAccountMoney('black_money', amount)
            return true
        end
        return false
    end

    if xPlayer.getMoney() >= amount then
        xPlayer.removeMoney(amount)
        return true
    end
    local bank = xPlayer.getAccount('bank')
    if bank and bank.money >= amount then
        xPlayer.removeAccountMoney('bank', amount)
        return true
    end
    return false
end

local function BuildCardMetadata(row, isFake)
    local statusLabel = 'PLATNÉ'
    if row.status == 'revoked' then
        statusLabel = 'ZABAVENO'
    elseif row.result == 'conditional' then
        statusLabel = 'PODMÍNĚNÉ'
    end

    return {
        serial = row.serial,
        plate = row.plate,
        plate_clean = row.plate_clean,
        vehicle_type = row.vehicle_type,
        vehicle_name = row.vehicle_name,
        vehicle_color = row.vehicle_color,
        result = row.result,
        status = row.status,
        issued_at = row.issued_at,
        expires_at = row.expires_at,
        issued_str = FormatDate(row.issued_at),
        expires_str = FormatDate(row.expires_at),
        mechanic_name = row.mechanic_name,
        workshop_label = row.workshop_label,
        note = row.note or '',
        is_fake = isFake == true,
        description = ('SPZ: %s | %s\nPlatnost do: %s\nČíslo: %s | Stav: %s'):format(
            row.plate,
            row.vehicle_name,
            FormatDate(row.expires_at),
            row.serial,
            statusLabel
        )
    }
end

local function GetSTKByPlate(plate)
    local clean = CleanPlate(plate)
    if clean == '' then
        return { valid = false, status = 'missing', expiresAt = 0, data = nil }
    end

    local row = MySQL.single.await('SELECT * FROM lama_stk_active WHERE plate_clean = ?', { clean })
    if not row then
        return { valid = false, status = 'missing', expiresAt = 0, data = nil }
    end

    local now = os.time()
    local status = row.status
    local valid = false

    if status == 'revoked' then
        valid = false
    elseif now > row.expires_at then
        status = 'expired'
        valid = false
    elseif status == 'active' or status == 'pending_pickup' then
        valid = true
    end

    return {
        valid = valid,
        status = status,
        result = row.result,
        expiresAt = row.expires_at,
        expiresStr = FormatDate(row.expires_at),
        issuedStr = FormatDate(row.issued_at),
        data = row
    }
end

-- Serverový export pro MDT / ANPR / lakovny
exports('GetVehicleSTK', GetSTKByPlate)

-- Synchronizace StateBagu na entitě vozidla
local function SyncVehicleStateBag(netId, plate)
    if not netId or netId == 0 then return end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity and entity ~= 0 and DoesEntityExist(entity) then
        local info = GetSTKByPlate(plate)
        Entity(entity).state:set('lama_stk', {
            valid = info.valid,
            status = info.status,
            expiresAt = info.expiresAt,
            plate = plate
        }, true)
    end
end

-- ==================== CALLBACK: AKTUÁLNÍ ČAS SERVERU ====================
lib.callback.register('lama_stk:getServerTime', function()
    return os.time()
end)

-- ==================== CALLBACK: MECHANIK — VYPSÁNÍ STK ====================
lib.callback.register('lama_stk:submitInspection', function(source, payload)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not HasJob(xPlayer, Config.MechanicJobs) then
        return { ok = false, message = 'Nemáš oprávnění provádět STK.' }
    end

    local plate = tostring(payload.plate or ''):match('^%s*(.-)%s*$'):upper()
    local plateClean = CleanPlate(plate)
    local realPlateClean = CleanPlate(payload.realPlate or '')
    local vehicleName = tostring(payload.vehicleName or ''):match('^%s*(.-)%s*$')

    if plateClean == '' or vehicleName == '' then
        return { ok = false, message = 'Musíš ručně vyplnit název auta i SPZ.' }
    end

    if Config.StrictPlateCheck and realPlateClean ~= '' and plateClean ~= realPlateClean then
        return { ok = false, message = ('Zadaná SPZ (%s) nesedí s vozidlem vedle tebe!'):format(plate) }
    end

    if Config.RequireOwnedVehicle then
        local owned = MySQL.scalar.await(
            "SELECT 1 FROM owned_vehicles WHERE REPLACE(UPPER(plate), ' ', '') = ? LIMIT 1",
            { plateClean }
        )
        if not owned then
            return { ok = false, message = 'Tato SPZ není registrována v evidenci vozidel (owned_vehicles).' }
        end
    end

    -- Platba za prohlídku
    if Config.InspectionPrice > 0 then
        local payer = xPlayer
        if Config.ChargeClosestPlayer and payload.customerId and payload.customerId ~= source then
            local targetPlayer = ESX.GetPlayerFromId(payload.customerId)
            if targetPlayer then
                payer = targetPlayer
            end
        end

        if not ChargePlayer(payer, Config.InspectionPrice, 'money') then
            return { ok = false, message = 'Zákazník nemá dostatek peněz na zaplacení technické prohlídky.' }
        end

        local commission = math.floor(Config.InspectionPrice * (Config.MechanicCommissionPercent / 100))
        local societyShare = Config.InspectionPrice - commission
        if commission > 0 then
            xPlayer.addMoney(commission)
        end

        local societyName = Config.MechanicSocieties[xPlayer.job.name]
        if societyName and societyShare > 0 then
            TriggerEvent('esx_addonaccount:getSharedAccount', societyName, function(account)
                if account then account.addMoney(societyShare) end
            end)
        end
    end

    local now = os.time()
    local days = tonumber(payload.validityDays) or 14
    local result = payload.result == 'failed' and 'failed' or (payload.result == 'conditional' and 'conditional' or 'passed')
    local expiresAt = result == 'failed' and 0 or (now + (days * 86400))
    local serial = GenerateSerial()
    local mechanicName = xPlayer.getName()
    local workshopLabel = xPlayer.job.label or xPlayer.job.name
    local diagJson = json.encode(payload.diagnostics or {})

    -- Zápis do archívu
    MySQL.insert.await([[
        INSERT INTO lama_stk_history
        (serial, plate, plate_clean, vehicle_type, vehicle_name, vehicle_color, result, status, issued_at, expires_at, mechanic_identifier, mechanic_name, workshop_label, note, diagnostics)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]], {
        serial, plate, plateClean, payload.vehicleType, vehicleName, payload.vehicleColor,
        result, result == 'failed' and 'failed' or 'pending_pickup',
        now, expiresAt, xPlayer.identifier, mechanicName, workshopLabel, payload.note or '', diagJson
    })

    if result == 'failed' then
        Webhooks.Send('failed', 'STK Zamítnuto (Neprošlo)', source, {
            { name = 'SPZ / Vozidlo', value = ('`%s` — %s (%s)'):format(plate, vehicleName, payload.vehicleType), inline = true },
            { name = 'Dílna', value = workshopLabel, inline = true },
            { name = 'Poznámka', value = payload.note ~= '' and payload.note or 'Bez poznámky', inline = false },
            { name = 'Diagnostika', value = ('```json\n%s\n```'):format(diagJson), inline = false }
        })
        return { ok = true, failed = true, message = 'Vozidlo neprošlo STK. Záznam byl uložen do archívu.' }
    end

    -- Zápis / aktualizace aktivní STK
    MySQL.query.await([[
        INSERT INTO lama_stk_active
        (plate, plate_clean, serial, vehicle_type, vehicle_name, vehicle_color, result, status, issued_at, expires_at, mechanic_identifier, mechanic_name, workshop_label, note, revoked_by, revoked_reason, revoked_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, 'pending_pickup', ?, ?, ?, ?, ?, ?, NULL, NULL, NULL)
        ON DUPLICATE KEY UPDATE
            plate = VALUES(plate),
            serial = VALUES(serial),
            vehicle_type = VALUES(vehicle_type),
            vehicle_name = VALUES(vehicle_name),
            vehicle_color = VALUES(vehicle_color),
            result = VALUES(result),
            status = 'pending_pickup',
            issued_at = VALUES(issued_at),
            expires_at = VALUES(expires_at),
            mechanic_identifier = VALUES(mechanic_identifier),
            mechanic_name = VALUES(mechanic_name),
            workshop_label = VALUES(workshop_label),
            note = VALUES(note),
            revoked_by = NULL,
            revoked_reason = NULL,
            revoked_at = NULL
    ]], {
        plate, plateClean, serial, payload.vehicleType, vehicleName, payload.vehicleColor,
        result, now, expiresAt, xPlayer.identifier, mechanicName, workshopLabel, payload.note or ''
    })

    -- Vydání fyzického protokolu mechanikovi (může předat zákazníkovi)
    local protoMeta = {
        serial = serial,
        plate = plate,
        plate_clean = plateClean,
        vehicle_name = vehicleName,
        result = result,
        expires_str = FormatDate(expiresAt),
        description = ('Protokol STK k vyzvednutí na úřadě\nSPZ: %s | %s\nPlatnost do: %s\nČíslo: %s'):format(
            plate, vehicleName, FormatDate(expiresAt), serial
        )
    }

    exports.ox_inventory:AddItem(source, Config.Items.protocol, 1, protoMeta)
    SyncVehicleStateBag(payload.netId, plate)

    Webhooks.Send('issued', 'Vystaven protokol STK', source, {
        { name = 'SPZ / Vozidlo', value = ('`%s` — %s (%s, %s)'):format(plate, vehicleName, payload.vehicleType, payload.vehicleColor), inline = true },
        { name = 'Výsledek / Platnost', value = ('%s (do %s)'):format(result == 'conditional' and 'Podmíněně' or 'Prošlo', FormatDate(expiresAt)), inline = true },
        { name = 'Sériové číslo', value = ('`%s`'):format(serial), inline = true },
        { name = 'Poznámka', value = payload.note ~= '' and payload.note or 'Bez poznámky', inline = false },
        { name = 'Reálná diagnostika', value = ('```json\n%s\n```'):format(diagJson), inline = false }
    })

    return { ok = true, serial = serial, message = ('Protokol %s vystaven! Předej ho řidiči k vyzvednutí karty na úřadě.'):format(serial) }
end)

-- ==================== CALLBACK: ÚŘAD — DATA & VYDÁNÍ KARTY (BEZ JOIN KOLIZÍ) ====================
lib.callback.register('lama_stk:getOfficeData', function(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return {} end

    local protocols = exports.ox_inventory:Search(source, 'slots', Config.Items.protocol) or {}
    local ownedRows = MySQL.query.await('SELECT plate FROM owned_vehicles WHERE owner = ?', { xPlayer.identifier }) or {}
    local now = os.time()
    local vehicles = {}

    for i = 1, #ownedRows do
        local plate = ownedRows[i].plate
        local clean = CleanPlate(plate)
        local stk = MySQL.single.await('SELECT * FROM lama_stk_active WHERE plate_clean = ?', { clean })
        vehicles[#vehicles + 1] = {
            plate = plate,
            serial = stk and stk.serial or nil,
            vehicle_name = stk and stk.vehicle_name or nil,
            vehicle_type = stk and stk.vehicle_type or nil,
            vehicle_color = stk and stk.vehicle_color or nil,
            result = stk and stk.result or nil,
            status = stk and stk.status or nil,
            issued_at = stk and stk.issued_at or nil,
            expires_at = stk and stk.expires_at or nil,
            issued_str = stk and FormatDate(stk.issued_at) or 'N/A',
            expires_str = stk and FormatDate(stk.expires_at) or 'N/A',
            now = now
        }
    end

    return {
        protocols = protocols,
        vehicles = vehicles,
        now = now
    }
end)

lib.callback.register('lama_stk:claimCard', function(source, slot, isKiosk)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return { ok = false, message = 'Chyba hráče.' } end

    local item = exports.ox_inventory:GetSlot(source, slot)
    if not item or item.name ~= Config.Items.protocol or not item.metadata or not item.metadata.serial then
        return { ok = false, message = 'Neplatný protokol STK.' }
    end

    local row = MySQL.single.await('SELECT * FROM lama_stk_active WHERE serial = ?', { item.metadata.serial })
    if not row or row.status == 'revoked' then
        return { ok = false, message = 'Tento protokol už není v registru platný.' }
    end

    local fee = Config.OfficeFees.newCard + (isKiosk and Config.OfficeFees.kioskExtra or 0)
    if not ChargePlayer(xPlayer, fee, 'money') then
        return { ok = false, message = ('Nemáš dostatek peněz ($%d).'):format(fee) }
    end

    local removed = exports.ox_inventory:RemoveItem(source, Config.Items.protocol, 1, nil, slot)
    if not removed then
        return { ok = false, message = 'Nepodařilo se odebrat protokol z inventáře.' }
    end

    MySQL.update.await("UPDATE lama_stk_active SET status = 'active' WHERE serial = ?", { row.serial })
    MySQL.update.await("UPDATE lama_stk_history SET status = 'active' WHERE serial = ?", { row.serial })
    row.status = 'active'

    exports.ox_inventory:AddItem(source, Config.Items.card, 1, BuildCardMetadata(row, false))

    Webhooks.Send('office', isKiosk and 'Vydání STK karty (e-Kiosek)' or 'Vydání STK karty (Úřad)', source, {
        { name = 'SPZ / Číslo', value = ('`%s` / `%s`'):format(row.plate, row.serial), inline = true },
        { name = 'Poplatek', value = ('$%d'):format(fee), inline = true }
    })

    return { ok = true, message = ('Osvědčení STK (%s) bylo vydáno za $%d.'):format(row.plate, fee) }
end)

lib.callback.register('lama_stk:issueDuplicate', function(source, plate, isKiosk)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return { ok = false, message = 'Chyba hráče.' } end

    local clean = CleanPlate(plate)
    local row = MySQL.single.await('SELECT * FROM lama_stk_active WHERE plate_clean = ?', { clean })
    if not row or row.status ~= 'active' or os.time() > row.expires_at then
        return { ok = false, message = 'Toto vozidlo nemá aktivní platnou STK.' }
    end

    local fee = Config.OfficeFees.duplicate + (isKiosk and Config.OfficeFees.kioskExtra or 0)
    if not ChargePlayer(xPlayer, fee, 'money') then
        return { ok = false, message = ('Nemáš dostatek peněz ($%d).'):format(fee) }
    end

    exports.ox_inventory:AddItem(source, Config.Items.card, 1, BuildCardMetadata(row, false))

    Webhooks.Send('office', 'Vystavení duplikátu STK', source, {
        { name = 'SPZ / Číslo', value = ('`%s` / `%s`'):format(row.plate, row.serial), inline = true },
        { name = 'Poplatek', value = ('$%d'):format(fee), inline = true }
    })

    return { ok = true, message = ('Duplikát STK pro %s byl vydán za $%d.'):format(row.plate, fee) }
end)

-- ==================== CALLBACK: POLICIE — LUSTRACE, ARCHÍV & ZABAVENÍ ====================
lib.callback.register('lama_stk:lookupPlate', function(source, plate)
    local clean = CleanPlate(plate)
    local active = GetSTKByPlate(clean)
    local history = MySQL.query.await(
        'SELECT serial, plate, vehicle_name, vehicle_color, result, status, issued_at, expires_at, mechanic_name, workshop_label, note, revoked_by, revoked_reason FROM lama_stk_history WHERE plate_clean = ? ORDER BY id DESC LIMIT 15',
        { clean }
    ) or {}

    for i = 1, #history do
        history[i].issued_str = FormatDate(history[i].issued_at)
        history[i].expires_str = FormatDate(history[i].expires_at)
    end

    return { active = active, history = history }
end)

lib.callback.register('lama_stk:revokeSTK', function(source, plate, reason, targetPlayerId, netId)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not HasJob(xPlayer, Config.PoliceJobs) then
        return { ok = false, message = 'Nemáš oprávnění zabavit STK.' }
    end

    local clean = CleanPlate(plate)
    local row = MySQL.single.await('SELECT * FROM lama_stk_active WHERE plate_clean = ?', { clean })
    if not row or row.status == 'revoked' then
        return { ok = false, message = 'Vozidlo nemá aktivní STK k zabavení.' }
    end

    local now = os.time()
    local officerName = xPlayer.getName()
    local cleanReason = tostring(reason or 'Technická nezpůsobilost'):sub(1, 200)

    MySQL.update.await(
        "UPDATE lama_stk_active SET status = 'revoked', revoked_by = ?, revoked_reason = ?, revoked_at = ? WHERE plate_clean = ?",
        { officerName, cleanReason, now, clean }
    )
    MySQL.update.await(
        "UPDATE lama_stk_history SET status = 'revoked', revoked_by = ?, revoked_reason = ? WHERE serial = ?",
        { officerName, cleanReason, row.serial }
    )

    if targetPlayerId and targetPlayerId > 0 then
        local slots = exports.ox_inventory:Search(targetPlayerId, 'slots', Config.Items.card) or {}
        for _, item in ipairs(slots) do
            if item.metadata and CleanPlate(item.metadata.plate or '') == clean then
                if Config.RemoveCardOnRevoke then
                    exports.ox_inventory:RemoveItem(targetPlayerId, Config.Items.card, 1, nil, item.slot)
                else
                    row.status = 'revoked'
                    exports.ox_inventory:SetMetadata(targetPlayerId, item.slot, BuildCardMetadata(row, false))
                end
            end
        end
    end

    SyncVehicleStateBag(netId, plate)

    Webhooks.Send('revoked', 'Policejní zabavení STK', source, {
        { name = 'SPZ / Číslo', value = ('`%s` / `%s`'):format(row.plate, row.serial), inline = true },
        { name = 'Důvod', value = cleanReason, inline = false }
    })

    return { ok = true, message = ('STK pro SPZ %s byla zneplatněna.'):format(row.plate) }
end)

-- ==================== CALLBACK: BLACKMARKET (PADĚLANÁ STK) ====================
lib.callback.register('lama_stk:createFakeCard', function(source, payload)
    if not Config.Blackmarket.enabled then
        return { ok = false, message = 'Tato služba není dostupná.' }
    end

    local xPlayer = ESX.GetPlayerFromId(source)
    if next(Config.Blackmarket.allowedJobs) and not HasJob(xPlayer, Config.Blackmarket.allowedJobs) then
        return { ok = false, message = 'Neznám tě, zmiz odsud.' }
    end

    local plate = tostring(payload.plate or ''):match('^%s*(.-)%s*$'):upper()
    local vehicleName = tostring(payload.vehicleName or ''):match('^%s*(.-)%s*$')
    if plate == '' or vehicleName == '' then
        return { ok = false, message = 'Vyplň všechny potřebné údaje.' }
    end

    if not ChargePlayer(xPlayer, Config.Blackmarket.price, Config.Blackmarket.account) then
        return { ok = false, message = ('Nemáš dostatek peněz ($%d).'):format(Config.Blackmarket.price) }
    end

    local now = os.time()
    local days = tonumber(payload.validityDays) or 30
    local fakeRow = {
        serial = GenerateSerial(),
        plate = plate,
        plate_clean = CleanPlate(plate),
        vehicle_type = payload.vehicleType or 'Osobní',
        vehicle_name = vehicleName,
        vehicle_color = payload.vehicleColor or 'Černá',
        result = 'passed',
        status = 'active',
        issued_at = now,
        expires_at = now + (days * 86400),
        mechanic_name = payload.fakeMechanic ~= '' and payload.fakeMechanic or 'Jan Novák',
        workshop_label = payload.fakeWorkshop ~= '' and payload.fakeWorkshop or 'LS Customs',
        note = payload.note or ''
    }

    exports.ox_inventory:AddItem(source, Config.Items.fakeCard, 1, BuildCardMetadata(fakeRow, true))

    Webhooks.Send('blackmarket', 'Vyrobena padělaná STK karta', source, {
        { name = 'Falešná SPZ / Vozidlo', value = ('`%s` — %s'):format(plate, vehicleName), inline = true },
        { name = 'Cena', value = ('$%d (%s)'):format(Config.Blackmarket.price, Config.Blackmarket.account), inline = true }
    })

    return { ok = true, message = 'Padělaná karta STK je hotová. V registru ale neexistuje — pozor na lustraci!' }
end)

-- ==================== UKÁZÁNÍ KARTY HRÁČI POBLÍŽ & KONTROLA PŘI NASTOUPENÍ ====================
RegisterNetEvent('lama_stk:showCardToPlayer', function(targetId, metadata)
    local src = source
    if not targetId or targetId <= 0 or type(metadata) ~= 'table' then return end
    local srcPed = GetPlayerPed(src)
    local tgtPed = GetPlayerPed(targetId)
    if srcPed == 0 or tgtPed == 0 then return end
    if #(GetEntityCoords(srcPed) - GetEntityCoords(tgtPed)) > 6.0 then return end

    TriggerClientEvent('lama_stk:openCardUI', targetId, metadata, os.time(), false)
end)

lib.callback.register('lama_stk:checkVehicleOnEnter', function(source, plate, netId)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return nil end

    local clean = CleanPlate(plate)
    local isOwner = MySQL.scalar.await(
        "SELECT 1 FROM owned_vehicles WHERE owner = ? AND REPLACE(UPPER(plate), ' ', '') = ? LIMIT 1",
        { xPlayer.identifier, clean }
    )
    local info = GetSTKByPlate(clean)
    SyncVehicleStateBag(netId, plate)

    if not isOwner then return nil end
    return info
end)
