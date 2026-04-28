local constants = require("scripts.runtime.constants")

local utils = {}

function utils.try_set_boolean_property(entity, property_name, value)
    if entity == nil or not entity.valid then
        return false
    end

    local ok = pcall(function()
        entity[property_name] = value
    end)

    return ok
end

function utils.is_transport_silo(entity)
    return entity ~= nil
        and entity.valid
        and entity.name == constants.TRANSPORT_SILO_NAME
        and entity.unit_number ~= nil
end

function utils.is_valid_player(player)
    return player ~= nil and player.valid and player.gui ~= nil
end

return utils
