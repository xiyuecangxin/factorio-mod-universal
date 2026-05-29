local transit_shipments = {}

local VISIBLE_ACTIVE_STATES = {
    ascending = true,
    ["delayed-landing"] = true
}

local DISABLED_STYLE_STATES = {}

function transit_shipments.surface_label(surface_name)
    if surface_name == nil then
        return "?"
    end

    local surface = game.surfaces[surface_name]

    if surface ~= nil then
        return surface.localised_name or surface.name
    end

    return surface_name
end

function transit_shipments.format_eta_ticks(remaining_ticks)
    local ticks = math.max(remaining_ticks or 0, 0)
    local total_seconds = math.ceil(ticks / 60)
    local hours = math.floor(total_seconds / 3600)
    local minutes = math.floor((total_seconds % 3600) / 60)
    local seconds = total_seconds % 60

    if hours > 0 then
        return string.format("%dh %02dm %02ds", hours, minutes, seconds)
    end

    if minutes > 0 then
        return string.format("%dm %02ds", minutes, seconds)
    end

    return string.format("%ds", seconds)
end

function transit_shipments.format_eta_seconds_value(remaining_ticks)
    local ticks = math.max(remaining_ticks or 0, 0)
    return math.ceil(ticks / 60)
end

function transit_shipments.get_manifest_primary_stack(manifest)
    if manifest == nil or #manifest == 0 then
        return nil
    end

    local totals = {}
    local best_name
    local best_count = 0

    for _, stack in ipairs(manifest) do
        local name = stack ~= nil and stack.name or nil
        local count = tonumber(stack ~= nil and stack.count or 0) or 0

        if name ~= nil and count > 0 then
            totals[name] = (totals[name] or 0) + count

            if totals[name] > best_count then
                best_name = name
                best_count = totals[name]
            end
        end
    end

    if best_name == nil then
        return nil
    end

    return {
        name = best_name,
        count = best_count
    }
end

local function get_shipment_capacity_count(shipment)
    local item_name = shipment ~= nil and shipment.item_name or nil
    local item_prototype = item_name ~= nil and prototypes.item[item_name] or nil
    return ((item_prototype ~= nil and item_prototype.stack_size) or 100) * 4
end

function transit_shipments.get_primary_stack_for_transit(transit)
    if transit == nil then
        return nil
    end

    local delayed_entry = transit.delayed_entry

    if delayed_entry ~= nil then
        return transit_shipments.get_manifest_primary_stack(delayed_entry.manifest)
    end

    local shipment = transit.shipment

    if shipment ~= nil and shipment.manifest ~= nil then
        return transit_shipments.get_manifest_primary_stack(shipment.manifest)
    end

    local item_name = shipment ~= nil and shipment.item_name or nil

    if item_name == nil then
        return nil
    end

    return {
        name = item_name,
        count = get_shipment_capacity_count(shipment)
    }
end

function transit_shipments.has_eta(transit)
    return transit ~= nil and transit.delayed_entry ~= nil
end

function transit_shipments.is_disabled_style_state(transit)
    return transit ~= nil and DISABLED_STYLE_STATES[transit.state] == true
end

function transit_shipments.collect(root, delayed_landings, filter_pad_unit_number)
    if root == nil or root.shipments == nil then
        return {}
    end

    delayed_landings = delayed_landings or {}

    local shipments = {}
    local current_tick = game.tick or 0

    for shipment_id, shipment in pairs(root.shipments) do
        local landing_id = shipment ~= nil and shipment.landing_id or nil
        local delayed_entry = landing_id ~= nil and delayed_landings[landing_id] or nil
        local shipment_state = shipment ~= nil and shipment.state or nil
        local is_visible = VISIBLE_ACTIVE_STATES[shipment_state] == true

        if shipment_state == "delayed-landing" and delayed_entry == nil then
            is_visible = false
        end

        if shipment ~= nil
            and is_visible == true
            and (filter_pad_unit_number == nil or shipment.pad_unit_number == filter_pad_unit_number) then
            local eta_ticks = 0

            if delayed_entry ~= nil then
                eta_ticks = math.max((delayed_entry.delay_until_tick or current_tick) - current_tick, 0)
            end

            shipments[#shipments + 1] = {
                shipment_id = shipment_id,
                shipment = shipment,
                state = shipment_state,
                delayed_entry = delayed_entry,
                eta_ticks = eta_ticks
            }
        end
    end

    table.sort(shipments, function(left, right)
        if left.eta_ticks == right.eta_ticks then
            return left.shipment_id < right.shipment_id
        end

        return left.eta_ticks < right.eta_ticks
    end)

    return shipments
end

return transit_shipments
