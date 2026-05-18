local utils = require("scripts.runtime.utils")

local auto_logistics_state = {}

local get_storage
local on_shipments_changed

function auto_logistics_state.configure(dependencies)
    get_storage = dependencies.get_storage
    on_shipments_changed = dependencies.on_shipments_changed
end

local function get_root()
    local root = get_storage().auto_logistics

    if root == nil then
        get_storage().auto_logistics = {
            silos = {},
            pads = {},
            shipments = {},
            next_shipment_id = 1,
            needs_rematch = true
        }
        root = get_storage().auto_logistics
    end

    return root
end

function auto_logistics_state.get_root()
    return get_root()
end

function auto_logistics_state.mark_needs_rematch()
    get_root().needs_rematch = true
end

function auto_logistics_state.get_next_shipment_id()
    local root = get_root()
    local shipment_id = root.next_shipment_id or 1
    root.next_shipment_id = shipment_id + 1
    return shipment_id
end

function auto_logistics_state.get_silo_state(entity)
    if not utils.is_auto_transport_silo(entity) then
        return nil
    end

    return get_root().silos[entity.unit_number]
end

function auto_logistics_state.get_silo_state_by_unit_number(unit_number)
    if unit_number == nil then
        return nil
    end

    return get_root().silos[unit_number]
end

function auto_logistics_state.get_pad_state(entity)
    if not utils.is_auto_cargo_landing_pad(entity) then
        return nil
    end

    return get_root().pads[entity.unit_number]
end

function auto_logistics_state.get_pad_state_by_unit_number(unit_number)
    if unit_number == nil then
        return nil
    end

    return get_root().pads[unit_number]
end

function auto_logistics_state.register_auto_silo(entity)
    if not utils.is_auto_transport_silo(entity) then
        return nil
    end

    local silos = get_root().silos
    local silo_state = silos[entity.unit_number]

    if silo_state == nil then
        silo_state = {
            unit_number = entity.unit_number,
            entity_name = entity.name
        }
        silos[entity.unit_number] = silo_state
    end

    silo_state.entity = entity
    silo_state.unit_number = entity.unit_number
    silo_state.entity_name = entity.name
    silo_state.surface_name = entity.surface ~= nil and entity.surface.name or silo_state.surface_name
    return silo_state
end

function auto_logistics_state.register_auto_pad(entity)
    if not utils.is_auto_cargo_landing_pad(entity) then
        return nil
    end

    local pads = get_root().pads
    local pad_state = pads[entity.unit_number]

    if pad_state == nil then
        pad_state = {
            unit_number = entity.unit_number,
            entity_name = entity.name,
            requested_count = 0
        }
        pads[entity.unit_number] = pad_state
    end

    pad_state.entity = entity
    pad_state.unit_number = entity.unit_number
    pad_state.entity_name = entity.name
    pad_state.surface_name = entity.surface ~= nil and entity.surface.name or pad_state.surface_name
    return pad_state
end

function auto_logistics_state.unregister_auto_silo(entity)
    if entity == nil or entity.unit_number == nil then
        return
    end

    local root = get_root()
    root.silos[entity.unit_number] = nil
    root.needs_rematch = true
end

function auto_logistics_state.unregister_auto_pad(entity)
    if entity == nil or entity.unit_number == nil then
        return
    end

    local root = get_root()
    root.pads[entity.unit_number] = nil
    root.needs_rematch = true
end

function auto_logistics_state.get_shipment(shipment_id)
    if shipment_id == nil then
        return nil
    end

    return get_root().shipments[shipment_id]
end

local function ensure_tracked_shipment_ids(state)
    if state == nil then
        return nil
    end

    if state.tracked_shipment_ids == nil then
        state.tracked_shipment_ids = {}
    end

    return state.tracked_shipment_ids
end

function auto_logistics_state.track_shipment(state, shipment_id)
    if state == nil or shipment_id == nil then
        return
    end

    ensure_tracked_shipment_ids(state)[shipment_id] = true
end

function auto_logistics_state.untrack_shipment(state, shipment_id)
    if state == nil or shipment_id == nil or state.tracked_shipment_ids == nil then
        return
    end

    state.tracked_shipment_ids[shipment_id] = nil

    if next(state.tracked_shipment_ids) == nil then
        state.tracked_shipment_ids = nil
    end
end

function auto_logistics_state.get_tracked_shipment_ids(state)
    return ensure_tracked_shipment_ids(state)
end

function auto_logistics_state.clear_shipment_links(shipment)
    if shipment == nil then
        return
    end

    local root = get_root()
    local silo_state = root.silos[shipment.silo_unit_number]
    local pad_state = root.pads[shipment.pad_unit_number]

    auto_logistics_state.untrack_shipment(silo_state, shipment.shipment_id)
    auto_logistics_state.untrack_shipment(pad_state, shipment.shipment_id)

    if silo_state ~= nil and silo_state.active_shipment_id == shipment.shipment_id then
        silo_state.active_shipment_id = nil
    end

    if pad_state ~= nil and pad_state.active_shipment_id == shipment.shipment_id then
        pad_state.active_shipment_id = nil
    end
end

function auto_logistics_state.finish_shipment(shipment_id, final_state)
    local shipment = auto_logistics_state.get_shipment(shipment_id)

    if shipment == nil then
        return nil
    end

    shipment.state = final_state or shipment.state
    shipment.completed_tick = game.tick or 0
    auto_logistics_state.clear_shipment_links(shipment)

    local storage = get_storage()

    if shipment.landing_id ~= nil and storage.delayed_landings ~= nil then
        storage.delayed_landings[shipment.landing_id] = nil
    end

    get_root().shipments[shipment_id] = nil
    get_root().needs_rematch = true

    if on_shipments_changed ~= nil then
        on_shipments_changed()
    end

    return shipment
end

function auto_logistics_state.cancel_shipments_for_unit(unit_number, final_state)
    if unit_number == nil then
        return
    end

    local root = get_root()
    local shipment_ids = {}

    for shipment_id, shipment in pairs(root.shipments) do
        if shipment.silo_unit_number == unit_number or shipment.pad_unit_number == unit_number then
            shipment_ids[#shipment_ids + 1] = shipment_id
        end
    end

    for _, shipment_id in ipairs(shipment_ids) do
        auto_logistics_state.finish_shipment(shipment_id, final_state or "cancelled")
    end
end

function auto_logistics_state.cancel_prelaunch_shipments_for_unit(unit_number, final_state)
    if unit_number == nil then
        return
    end

    local root = get_root()
    local shipment_ids = {}

    for shipment_id, shipment in pairs(root.shipments) do
        if (shipment.silo_unit_number == unit_number or shipment.pad_unit_number == unit_number)
            and (shipment.state == "matched" or shipment.state == "launch-ready" or shipment.state == "waiting-for-launch") then
            shipment_ids[#shipment_ids + 1] = shipment_id
        end
    end

    for _, shipment_id in ipairs(shipment_ids) do
        auto_logistics_state.finish_shipment(shipment_id, final_state or "settings-changed")
    end
end

function auto_logistics_state.rebind_entities()
    local root = get_root()

    for unit_number, silo_state in pairs(root.silos) do
        if not utils.is_auto_transport_silo(silo_state.entity) then
            silo_state.entity = game.get_entity_by_unit_number(unit_number)
        end
    end

    for unit_number, pad_state in pairs(root.pads) do
        if not utils.is_auto_cargo_landing_pad(pad_state.entity) then
            pad_state.entity = game.get_entity_by_unit_number(unit_number)
        end
    end

    for shipment_id, shipment in pairs(root.shipments) do
        if not utils.is_auto_transport_silo(shipment.silo) then
            shipment.silo = game.get_entity_by_unit_number(shipment.silo_unit_number)
        end

        if not utils.is_auto_cargo_landing_pad(shipment.pad) then
            shipment.pad = game.get_entity_by_unit_number(shipment.pad_unit_number)
        end

        if shipment.silo == nil or shipment.pad == nil then
            auto_logistics_state.finish_shipment(shipment_id, "cancelled")
        end
    end
end

return auto_logistics_state
