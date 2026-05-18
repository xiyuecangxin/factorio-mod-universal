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
            auto_player_guis = {},
            transit_player_guis = {}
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

    if storage_manager.transport_silo_state.transit_player_guis == nil then
        storage_manager.transport_silo_state.transit_player_guis = {}
    end

    if storage_manager.transport_silo_state.pending_launches == nil then
        storage_manager.transport_silo_state.pending_launches = {}
    end

    if storage_manager.transport_silo_state.delayed_landings == nil then
        storage_manager.transport_silo_state.delayed_landings = {}
    end

    if storage_manager.transport_silo_state.replay_cargo_pods == nil then
        storage_manager.transport_silo_state.replay_cargo_pods = {}
    end

    if storage_manager.transport_silo_state.auto_logistics == nil then
        storage_manager.transport_silo_state.auto_logistics = {
            silos = {},
            pads = {},
            shipments = {},
            next_shipment_id = 1,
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

    if auto_logistics.shipments == nil then
        auto_logistics.shipments = {}
    end

    if auto_logistics.next_shipment_id == nil then
        auto_logistics.next_shipment_id = 1
    end

    if auto_logistics.needs_rematch == nil then
        auto_logistics.needs_rematch = true
    end

    return storage_manager.transport_silo_state
end

function storage_manager.refresh_storage_reference()
    storage_manager.transport_silo_state = storage[constants.STATE_ROOT_NAME]
end

return storage_manager
