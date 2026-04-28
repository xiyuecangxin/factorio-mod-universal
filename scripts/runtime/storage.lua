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
            player_guis = {}
        }
        storage[constants.STATE_ROOT_NAME] = storage_manager.transport_silo_state
    elseif storage_manager.transport_silo_state.transport_silos == nil then
        storage_manager.transport_silo_state.transport_silos = {}
    end

    if storage_manager.transport_silo_state.player_guis == nil then
        storage_manager.transport_silo_state.player_guis = {}
    end

    return storage_manager.transport_silo_state
end

function storage_manager.refresh_storage_reference()
    storage_manager.transport_silo_state = storage[constants.STATE_ROOT_NAME]
end

return storage_manager
