Webhooks = {}

Webhooks.Enabled = true
Webhooks.BotName = 'Lama STK Logs'
Webhooks.Default = '' -- Hlavní Discord Webhook URL

-- Volitelné oddělené kanály (pokud jsou prázdné, použije se Webhooks.Default)
Webhooks.Channels = {
    issued = '',
    failed = '',
    office = '',
    revoked = '',
    blackmarket = ''
}

local COLORS = {
    issued = 3066993,       -- Zelená
    failed = 15158332,      -- Červená
    office = 11146465,      -- #aa14e1
    revoked = 15105570,     -- Oranžová
    blackmarket = 2303786   -- Tmavá
}

local function GetIdentifiers(src)
    local discord = 'Nepropojeno'
    local license = 'N/A'
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        if id:sub(1, 8) == 'discord:' then
            discord = ('<@%s>'):format(id:sub(9))
        elseif id:sub(1, 8) == 'license:' then
            license = id
        end
    end
    return discord, license
end

function Webhooks.Send(category, title, src, fields)
    if not Webhooks.Enabled then return end
    local url = Webhooks.Channels[category]
    if not url or url == '' then url = Webhooks.Default end
    if not url or url == '' then return end

    local finalFields = {}
    if src and src > 0 then
        local xPlayer = ESX.GetPlayerFromId(src)
        local rpName = xPlayer and xPlayer.getName() or GetPlayerName(src) or 'Neznámý'
        local discord, license = GetIdentifiers(src)
        finalFields[#finalFields + 1] = { name = 'Hráč (RP)', value = ('%s `[ID: %d]`'):format(rpName, src), inline = true }
        finalFields[#finalFields + 1] = { name = 'Discord', value = discord, inline = true }
        finalFields[#finalFields + 1] = { name = 'License', value = ('`%s`'):format(license), inline = false }
    end

    if type(fields) == 'table' then
        for i = 1, #fields do
            finalFields[#finalFields + 1] = fields[i]
        end
    end

    PerformHttpRequest(url, function() end, 'POST', json.encode({
        username = Webhooks.BotName,
        embeds = {
            {
                title = title,
                color = COLORS[category] or 11146465,
                fields = finalFields,
                timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ')
            }
        }
    }), { ['Content-Type'] = 'application/json' })
end