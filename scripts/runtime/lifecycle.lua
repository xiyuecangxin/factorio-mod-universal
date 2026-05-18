local constants = require("scripts.runtime.constants")
local launch_debug = require("scripts.runtime.launch_debug")
local utils = require("scripts.runtime.utils")

local lifecycle = {}

local get_storage
local configure_transport_silo_runtime_properties
local register_auto_silo
local register_auto_pad
local unregister_auto_silo
local unregister_auto_pad
local cleanup_orphaned_auto_player_guis
local cancel_auto_shipments_for_unit
local destroy_auto_logistics_gui

function lifecycle.configure(dependencies)
    get_storage = dependencies.get_storage
    configure_transport_silo_runtime_properties = dependencies.configure_transport_silo_runtime_properties
    register_auto_silo = dependencies.register_auto_silo
    register_auto_pad = dependencies.register_auto_pad
    unregister_auto_silo = dependencies.unregister_auto_silo
    unregister_auto_pad = dependencies.unregister_auto_pad
    cleanup_orphaned_auto_player_guis = dependencies.cleanup_orphaned_auto_player_guis
    cancel_auto_shipments_for_unit = dependencies.cancel_auto_shipments_for_unit
    destroy_auto_logistics_gui = dependencies.destroy_auto_logistics_gui
end

local function destroy_bound_auto_guis(unit_number)
    if unit_number == nil then
        return
    end

    local storage = get_storage()
    local player_indexes = {}

    for player_index, gui_state in pairs(storage.auto_player_guis) do
        if gui_state ~= nil and gui_state.unit_number == unit_number then
            player_indexes[#player_indexes + 1] = player_index
        end
    end

    table.sort(player_indexes)

    for _, player_index in ipairs(player_indexes) do
        local gui_state = storage.auto_player_guis[player_index]

        if gui_state ~= nil and gui_state.unit_number == unit_number then
            local player = game.get_player(player_index)

            if player ~= nil then
                destroy_auto_logistics_gui(player)
            else
                storage.auto_player_guis[player_index] = nil
            end
        end
    end
end

local function get_event_entity(event)
    if event == nil then
        return nil
    end

    return event.entity or event.created_entity or event.destination
end

function lifecycle.register_auto_logistics_entity(entity)
    if utils.is_auto_transport_silo(entity) then
        launch_debug.log("register auto silo " .. launch_debug.entity_summary(entity))
        configure_transport_silo_runtime_properties(entity)
        local auto_silo_state = register_auto_silo(entity)

        if auto_silo_state ~= nil and entity.tags ~= nil and entity.tags[constants.AUTO_SILO_ALLOWED_ITEM_TAG] ~= nil then
            auto_silo_state.allowed_item_name = entity.tags[constants.AUTO_SILO_ALLOWED_ITEM_TAG]
        end

        local storage = get_storage()
        local silo_state = storage.transport_silos[entity.unit_number]

        if silo_state == nil then
            silo_state = {}
            storage.transport_silos[entity.unit_number] = silo_state
        end

        silo_state.silo_kind = "auto"
        silo_state.entity = entity
        silo_state.entity_name = entity.name
        return
    end

    if utils.is_auto_cargo_landing_pad(entity) then
        launch_debug.log("register auto pad " .. launch_debug.entity_summary(entity))
        register_auto_pad(entity)
    end
end

function lifecycle.unregister_auto_logistics_entity(entity)
    if utils.is_auto_transport_silo(entity) then
        launch_debug.log("unregister auto silo " .. launch_debug.entity_summary(entity))
        cancel_auto_shipments_for_unit(entity.unit_number, "endpoint-removed")
        destroy_bound_auto_guis(entity.unit_number)
        unregister_auto_silo(entity)
        get_storage().transport_silos[entity.unit_number] = nil
        return
    end

    if utils.is_auto_cargo_landing_pad(entity) then
        launch_debug.log("unregister auto pad " .. launch_debug.entity_summary(entity))
        cancel_auto_shipments_for_unit(entity.unit_number, "endpoint-removed")
        destroy_bound_auto_guis(entity.unit_number)
        unregister_auto_pad(entity)
    end
end

function lifecycle.prune_invalid_auto_logistics_entities()
    local storage = get_storage()
    local auto_logistics = storage.auto_logistics
    local active_unit_numbers = {}

    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered({ name = constants.AUTO_SILO_NAME })) do
            if entity.valid and entity.unit_number ~= nil then
                active_unit_numbers[entity.unit_number] = true
            end
        end

        for _, entity in pairs(surface.find_entities_filtered({ name = constants.AUTO_PAD_NAME })) do
            if entity.valid and entity.unit_number ~= nil then
                active_unit_numbers[entity.unit_number] = true
            end
        end
    end

    for unit_number in pairs(auto_logistics.silos) do
        if active_unit_numbers[unit_number] ~= true then
            cancel_auto_shipments_for_unit(unit_number, "endpoint-pruned")
            auto_logistics.silos[unit_number] = nil
        end
    end

    for unit_number in pairs(storage.transport_silos) do
        if active_unit_numbers[unit_number] ~= true then
            storage.transport_silos[unit_number] = nil
        end
    end

    for unit_number in pairs(auto_logistics.pads) do
        if active_unit_numbers[unit_number] ~= true then
            cancel_auto_shipments_for_unit(unit_number, "endpoint-pruned")
            auto_logistics.pads[unit_number] = nil
        end
    end

    cleanup_orphaned_auto_player_guis(active_unit_numbers)
end

function lifecycle.register_existing_auto_logistics_entities()
    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered({ name = constants.AUTO_SILO_NAME })) do
            lifecycle.register_auto_logistics_entity(entity)
        end

        for _, entity in pairs(surface.find_entities_filtered({ name = constants.AUTO_PAD_NAME })) do
            lifecycle.register_auto_logistics_entity(entity)
        end
    end
end

function lifecycle.on_entity_created(event)
    local entity = get_event_entity(event)

    lifecycle.register_auto_logistics_entity(entity)

    if utils.is_auto_transport_silo(entity) and event.tags ~= nil and event.tags[constants.AUTO_SILO_ALLOWED_ITEM_TAG] ~= nil then
        local auto_silo_state = register_auto_silo(entity)

        if auto_silo_state ~= nil then
            auto_silo_state.allowed_item_name = event.tags[constants.AUTO_SILO_ALLOWED_ITEM_TAG]
        end
    end
end

function lifecycle.on_entity_removed(event)
    lifecycle.unregister_auto_logistics_entity(get_event_entity(event))
end

return lifecycle
