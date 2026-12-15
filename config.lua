Config = {}

-- Hlavní akcentní barva NUI karty
Config.AccentColor = '#aa14e1'

-- ==================== MECHANICI & PROHLÍDKA ====================
Config.MechanicJobs = {
    ['mechanic'] = 0,
    ['bennys'] = 0
}

Config.MechanicSocieties = {
    ['mechanic'] = 'society_mechanic',
    ['bennys'] = 'society_bennys'
}

Config.InspectionPrice = 750
Config.MechanicCommissionPercent = 25
Config.ChargeClosestPlayer = true

Config.UseSkillCheck = false
Config.StrictPlateCheck = false
Config.RequireOwnedVehicle = true

Config.VehicleTypes = {
    { value = 'Osobní', label = 'Osobní vozidlo' },
    { value = 'Motocykl', label = 'Motocykl' },
    { value = 'Dodávka', label = 'Dodávka' },
    { value = 'Nákladní', label = 'Nákladní vozidlo' },
    { value = 'Sportovní', label = 'Sportovní / Speciální' }
}

Config.VehicleColors = {
    { value = 'Černá', label = 'Černá' },
    { value = 'Bílá', label = 'Bílá' },
    { value = 'Stříbrná / Šedá', label = 'Stříbrná / Šedá' },
    { value = 'Červená', label = 'Červená' },
    { value = 'Modrá', label = 'Modrá' },
    { value = 'Zelená', label = 'Zelená' },
    { value = 'Žlutá', label = 'Žlutá' },
    { value = 'Oranžová', label = 'Oranžová' },
    { value = 'Fialová', label = 'Fialová' },
    { value = 'Hnědá / Zlatá', label = 'Hnědá / Zlatá' },
    { value = 'Jiná / Vícebarevná', label = 'Jiná / Vícebarevná' }
}

-- Délky platnosti v reálných dnech (jako text pro ox_lib select)
Config.ValidityOptions = {
    { value = '3', label = '3 dny (Dočasná / Podmíněná)' },
    { value = '14', label = '14 dní (Standardní)' },
    { value = '30', label = '30 dní (Rozšířená)' }
}

-- ==================== ÚŘAD & E-KIOSEK ====================
Config.OfficeFees = {
    newCard = 500,
    duplicate = 200,
    kioskExtra = 250
}

Config.OfficeNPCs = {
    {
        label = 'Úřad — Registr vozidel (STK)',
        model = 'a_f_y_business_02',
        coords = vec4(-545.28, -203.75, 37.22, 209.5),
        blip = {
            enabled = true,
            sprite = 498,
            color = 27,
            scale = 0.75,
            label = 'Úřad — Evidence STK'
        }
    }
}

Config.Kiosks = {
    {
        label = 'Samoobslužný e-Kiosek STK',
        model = 'prop_atm_01',
        coords = vec4(-542.45, -207.12, 37.22, 209.5)
    }
}

-- ==================== POLICIE ====================
Config.PoliceJobs = {
    ['police'] = 0,
    ['sheriff'] = 0
}

Config.RemoveCardOnRevoke = false

-- ==================== BLACKMARKET (PADĚLANÁ STK) ====================
Config.Blackmarket = {
    enabled = true,
    model = 'g_m_y_lost_01',
    coords = vec4(707.35, -966.95, 29.41, 180.0),
    price = 3500,
    account = 'black_money',
    allowedJobs = {}
}

-- ==================== OSTATNÍ ====================
Config.ExpiryWarningHours = 24

Config.Items = {
    protocol = 'stk_protocol',
    card = 'stk_card',
    fakeCard = 'fake_stk_card'
}