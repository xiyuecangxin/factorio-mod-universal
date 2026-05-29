local constants = require("scripts.runtime.constants")

local storage_manager = {
    transport_silo_state = nil
}

function storage_manager.get_storage()
    if storage_manager.transport_silo_state == nil then
        storage_manager.transport_silo_state = storage[constants.STATE_ROOT_NAME]
    end

    if storage_manager.transport_silo_state == nil then
        storage_manager.transport_silo_state = {
            transport_silos = {},
            auto_player_guis = {}
        }
        storage[constants.STATE_ROOT_NAME] = storage_manager.transport_silo_state
    elseif storage_manager.transport_silo_state.transport_silos == nil then
        storage_manager.transport_silo_state.transport_silos = {}
    end

    if storage_manager.transport_silo_state.auto_player_guis == nil then
        storage_manager.transport_silo_state.auto_player_guis = {}
    end

    if storage_manager.transport_silo_state.pending_auto_gui_restore == nil then
        storage_manager.transport_silo_state.pending_auto_gui_restore = {}
    end
    storage_manager.transport_silo_state.pending_launches = nil
    storage_manager.transport_silo_state.transit_player_guis = nil
    storage_manager.transport_silo_state.delayed_landings = nil
    storage_manager.transport_silo_state.replay_cargo_pods = nil
    storage_manager.transport_silo_state.next_delayed_landing_id = nil

    if storage_manager.transport_silo_state.auto_logistics == nil then
        storage_manager.transport_silo_state.auto_logistics = {
            silos = {},
            pads = {},
            needs_rematch = true,
            last_match_tick = nil
        }
    end

    local auto_logistics = storage_manager.transport_silo_state.auto_logistics

    if auto_logistics.silos == nil then
        auto_logistics.silos = {}
    end

    if auto_logistics.pads == nil then
        auto_logistics.pads = {}
    end

    auto_logistics.shipments = nil
    auto_logistics.next_shipment_id = nil
    auto_logistics.in_flight_cargo_pods = nil

    if auto_logistics.needs_rematch == nil then
        auto_logistics.needs_rematch = true
    end

    return storage_manager.transport_silo_state
end

function storage_manager.refresh_storage_reference()
    storage_manager.transport_silo_state = storage[constants.STATE_ROOT_NAME]
end

return storage_manager
