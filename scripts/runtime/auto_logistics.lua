local constants = require("scripts.runtime.constants")
local requests = require("scripts.runtime.auto_logistics_requests")
local launch_debug = require("scripts.runtime.launch_debug")
local utils = require("scripts.runtime.utils")

local auto_logistics = {}

local get_root
local register_auto_silo
local register_auto_pad
local mark_needs_rematch
local cancel_orders_for_unit

function auto_logistics.configure(dependencies)
    get_root = dependencies.get_root
    register_auto_silo = dependencies.register_auto_silo
    register_auto_pad = dependencies.register_auto_pad
    mark_needs_rematch = dependencies.mark_needs_rematch
    cancel_orders_for_unit = dependencies.cancel_orders_for_unit
end

local function resolve_destination_for_pad(pad_entity)
    if not utils.is_auto_cargo_landing_pad(pad_entity) then
        return nil
    end

    return {
        type = defines.cargo_destination.station,
        station = pad_entity
    }
end

local function create_order(silo_entity, pad_entity, item_name, requested_count, current_count)
    local silo_state = register_auto_silo(silo_entity)
    local pad_state = register_auto_pad(pad_entity)

    if silo_state == nil or pad_state == nil then
        return nil
    end

    local order = {
        item_name = item_name,
        target_count = requested_count,
        current_pad_count = current_count,
        silo_unit_number = silo_entity.unit_number,
        pad = pad_entity,
        pad_unit_number = pad_entity.unit_number,
        created_tick = game.tick or 0
    }

    silo_state.pending_logistics = order
    pad_state.last_current_count = current_count

    launch_debug.log("auto logistics order reserved item=" .. tostring(item_name)
        .. " silo=" .. launch_debug.entity_summary(silo_entity)
        .. " pad=" .. launch_debug.entity_summary(pad_entity)
        .. " stock=" .. tostring(current_count)
        .. "/" .. tostring(requested_count))

    return order
end

local function update_match_requests()
    local root = get_root()

    for _, silo_state in pairs(root.silos) do
        if utils.is_auto_transport_silo(silo_state.entity) then
            requests.sync_silo_request(silo_state.entity, silo_state)
        end
    end

    for _, pad_state in pairs(root.pads) do
        if utils.is_auto_cargo_landing_pad(pad_state.entity) then
            register_auto_pad(pad_state.entity)
        end
    end
end

local function get_missing_pad_requests(pad_state)
    local missing_requests = requests.get_missing_pad_requests(pad_state)

    if missing_requests == nil or #missing_requests == 0 then
        return false, {}
    end

    return true, missing_requests
end

local function get_reserved_item_count_for_pad(pad_unit_number, item_name)
    if pad_unit_number == nil or item_name == nil then
        return 0
    end

    local total = 0
    local item_prototype = prototypes.item[item_name]
    local order_capacity = ((item_prototype ~= nil and item_prototype.stack_size) or 100) * 4

    for _, silo_state in pairs(get_root().silos) do
        local order = silo_state.pending_logistics

        if order ~= nil and order.pad_unit_number == pad_unit_number and order.item_name == item_name then
            total = total + order_capacity
        end
    end

    return total
end

local function build_pad_item_key(pad_unit_number, item_name)
    if pad_unit_number == nil or item_name == nil then
        return nil
    end

    return tostring(pad_unit_number) .. "::" .. item_name
end

local function can_match_pair(silo_state, pad_state, request)
    if silo_state == nil or pad_state == nil or request == nil then
        return false
    end

    if silo_state.pending_logistics ~= nil then
        return false
    end

    if silo_state.allowed_item_name == nil or request.item_name == nil then
        return false
    end

    if silo_state.allowed_item_name ~= request.item_name then
        return false
    end

    local silo_entity = silo_state.entity
    local pad_entity = pad_state.entity

    if not utils.is_auto_transport_silo(silo_entity) or not utils.is_auto_cargo_landing_pad(pad_entity) then
        return false
    end

    if silo_entity.force ~= pad_entity.force then
        return false
    end

    if silo_entity.surface == pad_entity.surface then
        return false
    end

    if not requests.silo_cargo_is_compatible(silo_entity, request.item_name) then
        return false
    end

    return true
end

function auto_logistics.try_match_orders()
    local root = get_root()
    local current_tick = game.tick or 0

    if root.needs_rematch ~= true
        and root.last_match_tick ~= nil
        and current_tick - root.last_match_tick < constants.AUTO_LOGISTICS_MATCH_INTERVAL_TICKS then
        return
    end

    root.last_match_tick = current_tick
    root.needs_rematch = false
    update_match_requests()

    local ordered_pads = {}
    local reserved_missing_by_pad_item = {}

    for _, pad_state in pairs(root.pads) do
        local needs_item, missing_requests = get_missing_pad_requests(pad_state)

        if needs_item then
            for _, request in ipairs(missing_requests) do
                local reserved_count = get_reserved_item_count_for_pad(pad_state.unit_number, request.item_name)
                local effective_missing = math.max((request.missing or 0) - reserved_count, 0)

                if effective_missing > 0 then
                    ordered_pads[#ordered_pads + 1] = {
                        state = pad_state,
                        request = request,
                        missing = effective_missing
                    }
                end
            end
        end
    end

    table.sort(ordered_pads, function(left, right)
        if left.missing == right.missing then
            return left.state.unit_number < right.state.unit_number
        end

        return left.missing > right.missing
    end)

    for _, candidate in ipairs(ordered_pads) do
        local pad_state = candidate.state
        local request = candidate.request
        local reservation_key = build_pad_item_key(pad_state.unit_number, request.item_name)
        local reserved_missing = reservation_key ~= nil and (reserved_missing_by_pad_item[reservation_key] or 0) or 0
        local remaining_missing = math.max((candidate.missing or 0) - reserved_missing, 0)

        if remaining_missing <= 0 then
            goto continue_candidate
        end

        for _, silo_state in pairs(root.silos) do
            if can_match_pair(silo_state, pad_state, request) then
                create_order(
                    silo_state.entity,
                    pad_state.entity,
                    request.item_name,
                    request.target_count,
                    request.current_count or 0
                )

                if reservation_key ~= nil then
                    local item_prototype = prototypes.item[request.item_name]
                    local order_capacity = ((item_prototype ~= nil and item_prototype.stack_size) or 100) * 4
                    reserved_missing_by_pad_item[reservation_key] = reserved_missing + order_capacity
                end

                break
            end
        end

        ::continue_candidate::
    end
end

function auto_logistics.on_entity_logistic_slot_changed(event)
    local entity = event ~= nil and event.entity or nil

    if utils.is_auto_transport_silo(entity) then
        return
    end

    if not utils.is_auto_cargo_landing_pad(entity) then
        return
    end

    register_auto_pad(entity)
    cancel_orders_for_unit(entity.unit_number)
    mark_needs_rematch()
    launch_debug.log("auto logistics pad logistic slot changed unit=" .. tostring(entity.unit_number)
        .. " section=" .. tostring(event.section ~= nil and event.section.index or nil)
        .. " slot=" .. tostring(event.slot_index))
end

local function build_launch_destination(order)
    local pad = order ~= nil and order.pad or nil

    if not utils.is_auto_cargo_landing_pad(pad) then
        return nil
    end

    return resolve_destination_for_pad(pad)
end

function auto_logistics.prepare_auto_launch(entity, silo_state)
    if not utils.is_auto_transport_silo(entity) or silo_state == nil then
        return nil, nil
    end

    local auto_silo_state = register_auto_silo(entity)
    local order = auto_silo_state ~= nil and auto_silo_state.pending_logistics or nil

    if order == nil then
        return nil, nil
    end

    if not utils.is_auto_cargo_landing_pad(order.pad) then
        order.pad = game.get_entity_by_unit_number(order.pad_unit_number)
    end

    if not utils.is_auto_cargo_landing_pad(order.pad) then
        auto_silo_state.pending_logistics = nil
        mark_needs_rematch()
        return nil, nil
    end

    order.current_pad_count = requests.count_inventory_item(requests.get_logistic_inventory(order.pad), order.item_name)

    if order.current_pad_count >= (order.target_count or 0) then
        auto_silo_state.pending_logistics = nil
        mark_needs_rematch()
        return nil, nil
    end

    local destination = build_launch_destination(order)

    if destination == nil then
        auto_silo_state.pending_logistics = nil
        mark_needs_rematch()
        return nil, nil
    end

    order.mode = "auto-logistics"
    return destination, {
        status = "valid",
        valid = true,
        item_name = order.item_name
    }
end

function auto_logistics.on_launch_failed(order)
    if order == nil then
        return
    end

    local root = get_root()
    local silo_state = root.silos[order.silo_unit_number]

    if silo_state ~= nil then
        silo_state.pending_logistics = nil
    end

    mark_needs_rematch()

    launch_debug.log("auto logistics launch failed silo_unit=" .. tostring(order.silo_unit_number)
        .. " item=" .. tostring(order.item_name))
end

function auto_logistics.on_launch_completed(order)
    if order == nil then
        return
    end

    local silo_state = order.silo_unit_number ~= nil and get_root().silos[order.silo_unit_number] or nil
    local pad_state = order.pad_unit_number ~= nil and get_root().pads[order.pad_unit_number] or nil

    if silo_state ~= nil then
        silo_state.pending_logistics = nil
        silo_state.last_delivery_tick = game.tick or 0
        silo_state.last_delivered_item_name = order.item_name
    end

    if pad_state ~= nil then
        pad_state.last_delivery_tick = game.tick or 0
        pad_state.last_delivered_item_name = order.item_name
    end

    launch_debug.log("auto logistics launch completed item=" .. tostring(order.item_name)
        .. " silo_unit=" .. tostring(order.silo_unit_number)
        .. " pad_unit=" .. tostring(order.pad_unit_number))

end

function auto_logistics.rebind_entities()
    local root = get_root()

    for _, silo_state in pairs(root.silos) do
        if not utils.is_auto_transport_silo(silo_state.entity) then
            silo_state.entity = game.get_entity_by_unit_number(silo_state.unit_number)
        end
    end

    for _, pad_state in pairs(root.pads) do
        if not utils.is_auto_cargo_landing_pad(pad_state.entity) then
            pad_state.entity = game.get_entity_by_unit_number(pad_state.unit_number)
        end
    end

    for _, silo_state in pairs(root.silos) do
        local order = silo_state.pending_logistics

        if order ~= nil and not utils.is_auto_cargo_landing_pad(order.pad) then
            order.pad = game.get_entity_by_unit_number(order.pad_unit_number)
        end

        if order ~= nil and not utils.is_auto_cargo_landing_pad(order.pad) then
            silo_state.pending_logistics = nil
            mark_needs_rematch()
        end
    end
end

function auto_logistics.on_tick()
    auto_logistics.try_match_orders()
end

return auto_logistics
