local constants = require("scripts.runtime.constants")
local requests = require("scripts.runtime.auto_logistics_requests")
local launch_debug = require("scripts.runtime.launch_debug")
local utils = require("scripts.runtime.utils")

local auto_logistics = {}

local get_root
local register_auto_silo
local register_auto_pad
local get_next_shipment_id
local get_shipment
local finish_shipment
local track_shipment
local get_tracked_shipment_ids
local mark_needs_rematch
local refresh_bound_auto_logistics_guis
local cancel_prelaunch_shipments_for_unit
local refresh_transit_gui

function auto_logistics.configure(dependencies)
    get_root = dependencies.get_root
    register_auto_silo = dependencies.register_auto_silo
    register_auto_pad = dependencies.register_auto_pad
    get_next_shipment_id = dependencies.get_next_shipment_id
    get_shipment = dependencies.get_shipment
    finish_shipment = dependencies.finish_shipment
    track_shipment = dependencies.track_shipment
    get_tracked_shipment_ids = dependencies.get_tracked_shipment_ids
    mark_needs_rematch = dependencies.mark_needs_rematch
    refresh_bound_auto_logistics_guis = dependencies.refresh_bound_auto_logistics_guis
    cancel_prelaunch_shipments_for_unit = dependencies.cancel_prelaunch_shipments_for_unit
    refresh_transit_gui = dependencies.refresh_transit_gui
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

local function has_active_shipment(state)
    return state ~= nil and state.active_shipment_id ~= nil and get_shipment(state.active_shipment_id) ~= nil
end

local PRELAUNCH_SHIPMENT_STATES = {
    matched = true,
    ["launch-ready"] = true,
    ["waiting-for-launch"] = true
}

local function has_prelaunch_shipment(state)
    if has_active_shipment(state) then
        local active_shipment = get_shipment(state.active_shipment_id)

        if active_shipment ~= nil and PRELAUNCH_SHIPMENT_STATES[active_shipment.state] == true then
            return true
        end
    end

    local tracked_shipment_ids = get_tracked_shipment_ids ~= nil and get_tracked_shipment_ids(state) or nil

    for shipment_id in pairs(tracked_shipment_ids or {}) do
        local shipment = get_shipment(shipment_id)

        if shipment ~= nil and PRELAUNCH_SHIPMENT_STATES[shipment.state] == true then
            return true
        end
    end

    return false
end

local function sync_active_shipment_pointer(silo_state)
    if silo_state == nil then
        return nil
    end

    local active_shipment = get_shipment(silo_state.active_shipment_id)

    if active_shipment ~= nil and PRELAUNCH_SHIPMENT_STATES[active_shipment.state] == true then
        return active_shipment
    end

    silo_state.active_shipment_id = nil

    local tracked_shipment_ids = get_tracked_shipment_ids ~= nil and get_tracked_shipment_ids(silo_state) or nil
    local next_shipment
    local next_shipment_id

    for shipment_id in pairs(tracked_shipment_ids or {}) do
        local shipment = get_shipment(shipment_id)

        if shipment ~= nil and PRELAUNCH_SHIPMENT_STATES[shipment.state] == true then
            if next_shipment_id == nil or shipment_id < next_shipment_id then
                next_shipment = shipment
                next_shipment_id = shipment_id
            end
        end
    end

    if next_shipment ~= nil then
        silo_state.active_shipment_id = next_shipment.shipment_id
    end

    return next_shipment
end

local function register_shipment(silo_entity, pad_entity, item_name, requested_count, current_count)
    local root = get_root()
    local shipment_id = get_next_shipment_id()
    local shipment = {
        shipment_id = shipment_id,
        state = "matched",
        item_name = item_name,
        target_count = requested_count,
        current_pad_count = current_count,
        silo = silo_entity,
        silo_unit_number = silo_entity.unit_number,
        silo_surface_name = silo_entity.surface ~= nil and silo_entity.surface.name or nil,
        pad = pad_entity,
        pad_unit_number = pad_entity.unit_number,
        pad_surface_name = pad_entity.surface ~= nil and pad_entity.surface.name or nil,
        created_tick = game.tick or 0
    }

    root.shipments[shipment_id] = shipment

    local silo_state = register_auto_silo(silo_entity)
    local pad_state = register_auto_pad(pad_entity)

    if track_shipment ~= nil then
        track_shipment(silo_state, shipment_id)
        track_shipment(pad_state, shipment_id)
    end

    if not has_active_shipment(silo_state) then
        silo_state.active_shipment_id = shipment_id
    end

    pad_state.active_shipment_id = shipment_id
    pad_state.last_shipment_id = shipment_id
    pad_state.last_current_count = current_count

    launch_debug.log("auto logistics shipment reserved id=" .. tostring(shipment_id)
        .. " item=" .. tostring(item_name)
        .. " silo=" .. launch_debug.entity_summary(silo_entity)
        .. " pad=" .. launch_debug.entity_summary(pad_entity)
        .. " stock=" .. tostring(current_count)
        .. "/" .. tostring(requested_count))

    refresh_bound_auto_logistics_guis(silo_entity.unit_number)
    refresh_bound_auto_logistics_guis(pad_entity.unit_number)
    return shipment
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

local function get_in_flight_item_count_for_pad(pad_unit_number, item_name)
    if pad_unit_number == nil or item_name == nil then
        return 0
    end

    local total = 0
    local item_prototype = prototypes.item[item_name]
    local shipment_capacity = ((item_prototype ~= nil and item_prototype.stack_size) or 100) * 4

    for _, shipment in pairs(get_root().shipments) do
        if shipment ~= nil
            and shipment.pad_unit_number == pad_unit_number
            and shipment.item_name == item_name
            and (shipment.state == "pending-launch"
                or shipment.state == "in-flight"
                or shipment.state == "ascending"
                or shipment.state == "delayed-landing") then
            total = total + shipment_capacity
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

    if has_prelaunch_shipment(silo_state) then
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

function auto_logistics.try_match_shipments()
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
                local in_flight_count = get_in_flight_item_count_for_pad(pad_state.unit_number, request.item_name)
                local effective_missing = math.max((request.missing or 0) - in_flight_count, 0)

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
                register_shipment(
                    silo_state.entity,
                    pad_state.entity,
                    request.item_name,
                    request.target_count,
                    request.current_count or 0
                )

                if reservation_key ~= nil then
                    local item_prototype = prototypes.item[request.item_name]
                    local shipment_capacity = ((item_prototype ~= nil and item_prototype.stack_size) or 100) * 4
                    reserved_missing_by_pad_item[reservation_key] = reserved_missing + shipment_capacity
                end

                break
            end
        end

        ::continue_candidate::
    end
end

function auto_logistics.on_entity_logistic_slot_changed(event)
    local entity = event ~= nil and event.entity or nil

    if not utils.is_auto_cargo_landing_pad(entity) then
        return
    end

    register_auto_pad(entity)
    cancel_prelaunch_shipments_for_unit(entity.unit_number, "settings-changed")
    mark_needs_rematch()
    launch_debug.log("auto logistics pad logistic slot changed unit=" .. tostring(entity.unit_number)
        .. " section=" .. tostring(event.section ~= nil and event.section.index or nil)
        .. " slot=" .. tostring(event.slot_index))
end

local function build_launch_destination(shipment)
    local pad = shipment ~= nil and shipment.pad or nil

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
    local shipment = sync_active_shipment_pointer(auto_silo_state)

    if shipment == nil then
        return nil, nil
    end

    shipment.silo = entity

    if not utils.is_auto_cargo_landing_pad(shipment.pad) then
        shipment.pad = game.get_entity_by_unit_number(shipment.pad_unit_number)
    end

    if not utils.is_auto_cargo_landing_pad(shipment.pad) then
        finish_shipment(shipment.shipment_id, "cancelled")
        return nil, nil
    end

    shipment.current_pad_count = requests.count_inventory_item(requests.get_logistic_inventory(shipment.pad), shipment.item_name)

    if shipment.current_pad_count >= (shipment.target_count or 0) then
        finish_shipment(shipment.shipment_id, "fulfilled-before-launch")
        return nil, nil
    end

    local destination = build_launch_destination(shipment)

    if destination == nil then
        finish_shipment(shipment.shipment_id, "cancelled")
        return nil, nil
    end

    silo_state.pending_logistics = {
        shipment_id = shipment.shipment_id,
        item_name = shipment.item_name,
        pad_unit_number = shipment.pad_unit_number,
        silo_unit_number = shipment.silo_unit_number,
        mode = "auto-logistics"
    }

    shipment.state = "launch-ready"
    return destination, {
        status = "valid",
        valid = true,
        item_name = shipment.item_name,
        shipment_id = shipment.shipment_id
    }
end

function auto_logistics.on_launch_registered(shipment_id, pending_launch)
    local shipment = get_shipment(shipment_id)

    if shipment == nil then
        return
    end

    shipment.state = "pending-launch"
    shipment.pending_launch_tick = pending_launch ~= nil and pending_launch.launch_tick or game.tick or 0
    shipment.selected_destination = pending_launch ~= nil and pending_launch.destination or nil
    shipment.manifest = pending_launch ~= nil and pending_launch.manifest or shipment.manifest

    if refresh_transit_gui ~= nil then
        refresh_transit_gui()
    end
end

function auto_logistics.on_launch_failed(shipment_id)
    local shipment = get_shipment(shipment_id)

    if shipment == nil then
        return
    end

    shipment.state = "waiting-for-launch"
    local root = get_root()
    local silo_state = root.silos[shipment.silo_unit_number]

    if silo_state ~= nil then
        silo_state.pending_logistics = nil
        sync_active_shipment_pointer(silo_state)
    end

    launch_debug.log("auto logistics launch retry shipment=" .. tostring(shipment.shipment_id)
        .. " silo_unit=" .. tostring(shipment.silo_unit_number)
        .. " state=" .. tostring(shipment.state))
end

function auto_logistics.on_launch_completed(shipment_id)
    local shipment = get_shipment(shipment_id)

    if shipment == nil then
        return
    end

    shipment.state = "in-flight"
    shipment.launch_tick = game.tick or 0

    local silo_state = shipment.silo_unit_number ~= nil and get_root().silos[shipment.silo_unit_number] or nil

    if silo_state ~= nil and silo_state.active_shipment_id == shipment.shipment_id then
        silo_state.active_shipment_id = nil
        sync_active_shipment_pointer(silo_state)
    end

    if refresh_transit_gui ~= nil then
        refresh_transit_gui()
    end
end

function auto_logistics.on_cargo_pod_started_flight(logistics_metadata)
    local shipment = logistics_metadata ~= nil and get_shipment(logistics_metadata.shipment_id) or nil

    if shipment == nil then
        return
    end

    shipment.state = "ascending"

    if refresh_transit_gui ~= nil then
        refresh_transit_gui()
    end
end

function auto_logistics.on_delivery_scheduled(logistics_metadata, landing_id)
    local shipment = logistics_metadata ~= nil and get_shipment(logistics_metadata.shipment_id) or nil

    if shipment == nil then
        return
    end

    shipment.state = "delayed-landing"
    shipment.landing_id = landing_id

    launch_debug.log("auto logistics delivery scheduled shipment=" .. tostring(shipment.shipment_id)
        .. " landing_id=" .. tostring(landing_id)
        .. " pad_unit=" .. tostring(shipment.pad_unit_number))

    local root = get_root()
    local silo_state = root.silos[shipment.silo_unit_number]

    if silo_state ~= nil then
        silo_state.pending_logistics = nil

        if silo_state.active_shipment_id == shipment.shipment_id then
            silo_state.active_shipment_id = nil
        end

        sync_active_shipment_pointer(silo_state)
    end

    mark_needs_rematch()

    if refresh_transit_gui ~= nil then
        refresh_transit_gui()
    end
end

function auto_logistics.on_delivery_failed(logistics_metadata, failure_state)
    local shipment = logistics_metadata ~= nil and get_shipment(logistics_metadata.shipment_id) or nil

    if shipment == nil then
        return
    end

    launch_debug.log("auto logistics delivery failed shipment=" .. tostring(shipment.shipment_id)
        .. " state=" .. tostring(failure_state))

    finish_shipment(shipment.shipment_id, failure_state or "failed")
    refresh_bound_auto_logistics_guis(shipment.silo_unit_number)
    refresh_bound_auto_logistics_guis(shipment.pad_unit_number)

    if refresh_transit_gui ~= nil then
        refresh_transit_gui()
    end
end

function auto_logistics.on_delivery_acknowledged(logistics_metadata)
    local shipment = logistics_metadata ~= nil and get_shipment(logistics_metadata.shipment_id) or nil

    if shipment == nil then
        return
    end

    local pad_state = shipment.pad_unit_number ~= nil and get_root().pads[shipment.pad_unit_number] or nil
    local silo_state = shipment.silo_unit_number ~= nil and get_root().silos[shipment.silo_unit_number] or nil

    if pad_state ~= nil then
        pad_state.last_delivery_tick = game.tick or 0
        pad_state.last_delivered_item_name = shipment.item_name
    end

    if silo_state ~= nil then
        silo_state.last_delivery_tick = game.tick or 0
        silo_state.last_delivered_item_name = shipment.item_name
    end

    launch_debug.log("auto logistics delivery acknowledged shipment=" .. tostring(shipment.shipment_id)
        .. " item=" .. tostring(shipment.item_name)
        .. " silo_unit=" .. tostring(shipment.silo_unit_number)
        .. " pad_unit=" .. tostring(shipment.pad_unit_number))

    finish_shipment(shipment.shipment_id, "delivered")
    refresh_bound_auto_logistics_guis(shipment.silo_unit_number)
    refresh_bound_auto_logistics_guis(shipment.pad_unit_number)

    if refresh_transit_gui ~= nil then
        refresh_transit_gui()
    end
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

    for shipment_id, shipment in pairs(root.shipments) do
        if not utils.is_auto_transport_silo(shipment.silo) then
            shipment.silo = game.get_entity_by_unit_number(shipment.silo_unit_number)
        end

        if not utils.is_auto_cargo_landing_pad(shipment.pad) then
            shipment.pad = game.get_entity_by_unit_number(shipment.pad_unit_number)
        end

        if shipment.silo == nil or shipment.pad == nil then
            finish_shipment(shipment_id, "cancelled")
        end
    end
end

function auto_logistics.on_tick()
    auto_logistics.try_match_shipments()
end

return auto_logistics
