local constants = require("scripts.runtime.constants")
local launch_debug = require("scripts.runtime.launch_debug")
local utils = require("scripts.runtime.utils")

local lifecycle = {}

local get_storage
local refresh_silo_validation
local configure_transport_silo_runtime_properties
local destroy_destination_selector
local cleanup_orphaned_player_guis

function lifecycle.configure(dependencies)
    get_storage = dependencies.get_storage
    refresh_silo_validation = dependencies.refresh_silo_validation
    configure_transport_silo_runtime_properties = dependencies.configure_transport_silo_runtime_properties
    destroy_destination_selector = dependencies.destroy_destination_selector
    cleanup_orphaned_player_guis = dependencies.cleanup_orphaned_player_guis
end

function lifecycle.register_transport_silo(entity)
    if not utils.is_transport_silo(entity) then
        return
    end

    launch_debug.log("register " .. launch_debug.entity_summary(entity))

    configure_transport_silo_runtime_properties(entity)

    local storage = get_storage()
    local silo_state = storage.transport_silos[entity.unit_number]

    if silo_state == nil then
        silo_state = {}
        storage.transport_silos[entity.unit_number] = silo_state
    end

    if silo_state.silo_kind == nil then
        silo_state.silo_kind = "transport"
    end

    silo_state.entity = entity
    silo_state.entity_name = entity.name

    if type(silo_state.last_validation_result) ~= "table" then
        silo_state.last_validation_result = {
            status = "unvalidated"
        }
    elseif silo_state.last_validation_result.status == nil then
        silo_state.last_validation_result.status = "unvalidated"
    end

    refresh_silo_validation(entity, silo_state)
end

function lifecycle.unregister_transport_silo(entity)
    if not utils.is_transport_silo(entity) then
        return
    end

    launch_debug.log("unregister " .. launch_debug.entity_summary(entity))

    local storage = get_storage()
    storage.transport_silos[entity.unit_number] = nil
    local player_indexes = {}

    for player_index, gui_state in pairs(storage.player_guis) do
        if gui_state ~= nil and gui_state.unit_number == entity.unit_number then
            player_indexes[#player_indexes + 1] = player_index
        end
    end

    table.sort(player_indexes)

    for _, player_index in ipairs(player_indexes) do
        local gui_state = storage.player_guis[player_index]

        if gui_state ~= nil and gui_state.unit_number == entity.unit_number then
            local player = game.get_player(player_index)

            if player ~= nil then
                destroy_destination_selector(player)
            else
                storage.player_guis[player_index] = nil
            end
        end
    end
end

function lifecycle.prune_invalid_transport_silos()
    local storage = get_storage()
    local tracked_silos = storage.transport_silos
    local active_unit_numbers = {}

    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered({ name = constants.TRANSPORT_SILO_NAME })) do
            if entity.valid and entity.unit_number ~= nil then
                active_unit_numbers[entity.unit_number] = true
            end
        end
    end

    for unit_number in pairs(tracked_silos) do
        if active_unit_numbers[unit_number] ~= true then
            tracked_silos[unit_number] = nil
        end
    end

    cleanup_orphaned_player_guis(active_unit_numbers)
end

function lifecycle.register_existing_transport_silos()
    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered({ name = constants.TRANSPORT_SILO_NAME })) do
            lifecycle.register_transport_silo(entity)
        end
    end
end

function lifecycle.on_transport_silo_created(event)
    lifecycle.register_transport_silo(event.entity)
end

function lifecycle.on_transport_silo_removed(event)
    lifecycle.unregister_transport_silo(event.entity)
end

return lifecycle
