local utils = require("scripts.runtime.utils")

local auto_logistics_state = {}

local get_storage

function auto_logistics_state.configure(dependencies)
    get_storage = dependencies.get_storage
end

local function get_root()
    local storage = get_storage()
    local root = storage.auto_logistics

    if root == nil then
        root = {
            silos = {},
            pads = {},
            needs_rematch = true
        }
        storage.auto_logistics = root
    end

    if root.silos == nil then
        root.silos = {}
    end

    if root.pads == nil then
        root.pads = {}
    end

    root.shipments = nil
    root.next_shipment_id = nil
    root.in_flight_cargo_pods = nil
    return root
end

function auto_logistics_state.get_root()
    return get_root()
end

function auto_logistics_state.mark_needs_rematch()
    get_root().needs_rematch = true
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
    silo_state.active_shipment_id = nil
    silo_state.tracked_shipment_ids = nil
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
    pad_state.active_shipment_id = nil
    pad_state.tracked_shipment_ids = nil
    return pad_state
end

function auto_logistics_state.cancel_orders_for_unit(unit_number)
    if unit_number == nil then
        return
    end

    local root = get_root()
    local changed = false

    for silo_unit_number, silo_state in pairs(root.silos) do
        local order = silo_state.pending_logistics

        if silo_unit_number == unit_number
            or (order ~= nil and (order.silo_unit_number == unit_number or order.pad_unit_number == unit_number)) then
            silo_state.pending_logistics = nil
            changed = true
        end
    end

    if changed then
        root.needs_rematch = true
    end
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
    auto_logistics_state.cancel_orders_for_unit(entity.unit_number)
    root.needs_rematch = true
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

    for _, silo_state in pairs(root.silos) do
        local order = silo_state.pending_logistics

        if order ~= nil and not utils.is_auto_cargo_landing_pad(order.pad) then
            order.pad = game.get_entity_by_unit_number(order.pad_unit_number)
        end

        if order ~= nil and not utils.is_auto_cargo_landing_pad(order.pad) then
            silo_state.pending_logistics = nil
            root.needs_rematch = true
        end
    end
end

return auto_logistics_state
