local constants = require("scripts.runtime.constants")

local utils = {}

local function is_lua_entity(value)
    return value ~= nil
        and value.valid
        and value.object_name == "LuaEntity"
end

function utils.try_set_boolean_property(entity, property_name, value)
    if entity == nil or not entity.valid then
        return false
    end

    local ok = pcall(function()
        entity[property_name] = value
    end)

    return ok
end

function utils.is_auto_transport_silo(entity)
    return is_lua_entity(entity)
        and entity.name == constants.AUTO_SILO_NAME
        and entity.unit_number ~= nil
end

function utils.is_auto_cargo_landing_pad(entity)
    return is_lua_entity(entity)
        and entity.name == constants.AUTO_PAD_NAME
        and entity.unit_number ~= nil
end

function utils.is_legacy_auto_cargo_landing_pad(entity)
    return is_lua_entity(entity)
        and entity.name == constants.AUTO_PAD_NAME
        and entity.unit_number ~= nil
end

function utils.is_any_managed_silo(entity)
    return utils.is_auto_transport_silo(entity)
end

function utils.parse_non_negative_integer(value)
    if type(value) == "number" then
        if value < 0 then
            return 0
        end

        return math.floor(value)
    end

    if type(value) ~= "string" then
        return 0
    end

    local parsed = tonumber(value)

    if parsed == nil or parsed < 0 then
        return 0
    end

    return math.floor(parsed)
end

function utils.is_valid_player(player)
    return player ~= nil and player.valid and player.gui ~= nil
end

return utils
