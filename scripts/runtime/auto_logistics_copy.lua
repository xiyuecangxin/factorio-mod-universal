local constants = require("scripts.runtime.constants")
local utils = require("scripts.runtime.utils")

local auto_logistics_copy = {}

local register_auto_silo
local get_auto_silo_state
local mark_auto_logistics_dirty
local cancel_prelaunch_auto_shipments_for_unit

function auto_logistics_copy.configure(dependencies)
    register_auto_silo = dependencies.register_auto_silo
    get_auto_silo_state = dependencies.get_auto_silo_state
    mark_auto_logistics_dirty = dependencies.mark_auto_logistics_dirty
    cancel_prelaunch_auto_shipments_for_unit = dependencies.cancel_prelaunch_auto_shipments_for_unit
end

function auto_logistics_copy.on_entity_settings_pasted(event)
    local source = event ~= nil and event.source or nil
    local destination = event ~= nil and event.destination or nil

    if not utils.is_auto_transport_silo(source) or not utils.is_auto_transport_silo(destination) then
        return
    end

    local source_state = get_auto_silo_state(source) or register_auto_silo(source)
    local destination_state = get_auto_silo_state(destination) or register_auto_silo(destination)

    if source_state == nil or destination_state == nil then
        return
    end

    cancel_prelaunch_auto_shipments_for_unit(destination.unit_number, "settings-changed")
    destination_state.allowed_item_name = source_state.allowed_item_name
    destination_state.last_item_change_tick = game.tick or 0

    mark_auto_logistics_dirty()
end

function auto_logistics_copy.on_player_setup_blueprint(event)
    local blueprint = event ~= nil and (event.stack or event.record) or nil
    local mapping = event ~= nil and event.mapping or nil

    if blueprint == nil or mapping == nil then
        return
    end

    local ok_mapping, resolved_mapping = pcall(function()
        if mapping.get ~= nil then
            return mapping.get()
        end

        return mapping
    end)

    if not ok_mapping or type(resolved_mapping) ~= "table" then
        return
    end

    local ok, entities = pcall(function()
        return blueprint.get_blueprint_entities()
    end)

    if not ok or entities == nil then
        return
    end

    for _, blueprint_entity in ipairs(entities) do
        if blueprint_entity.name == constants.AUTO_SILO_NAME then
            local source_entity = resolved_mapping[blueprint_entity.entity_number]
            local source_state = source_entity ~= nil and (get_auto_silo_state(source_entity) or register_auto_silo(source_entity)) or nil

            if source_state ~= nil and source_state.allowed_item_name ~= nil then
                pcall(function()
                    blueprint.set_blueprint_entity_tag(
                        blueprint_entity.entity_number,
                        constants.AUTO_SILO_ALLOWED_ITEM_TAG,
                        source_state.allowed_item_name
                    )
                end)
            end
        end
    end
end

return auto_logistics_copy
