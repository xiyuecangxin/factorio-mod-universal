local launch_debug = {}

function launch_debug.log(message)
    log("[Universal Launch] " .. message)
end

function launch_debug.entity_summary(entity)
    if entity == nil then
        return "nil"
    end

    if not entity.valid then
        return "invalid"
    end

    return entity.name
        .. "#" .. tostring(entity.unit_number)
        .. " status=" .. tostring(entity.status)
        .. " surface=" .. tostring(entity.surface and entity.surface.name or nil)
end

function launch_debug.validation_summary(validation_result)
    if validation_result == nil then
        return "nil"
    end

    return "status=" .. tostring(validation_result.status)
        .. " valid=" .. tostring(validation_result.valid)
        .. " destination=" .. tostring(validation_result.destination_id)
        .. " type=" .. tostring(validation_result.destination_type)
end

function launch_debug.inventory_summary(inventory)
    if inventory == nil then
        return "nil"
    end

    if not inventory.valid then
        return "invalid"
    end

    return "slots=" .. tostring(#inventory)
        .. " name=" .. tostring(inventory.name)
        .. " empty=" .. tostring(inventory.is_empty())
        .. " full=" .. tostring(inventory.is_full())
        .. " weight=" .. tostring(inventory.weight)
        .. " max_weight=" .. tostring(inventory.max_weight)
end

function launch_debug.cargo_state_summary(cargo_state)
    if cargo_state == nil then
        return "nil"
    end

    return "source=" .. tostring(cargo_state.source)
        .. " full=" .. tostring(cargo_state.full)
        .. " effective_max_weight=" .. tostring(cargo_state.effective_max_weight)
        .. " rocket=" .. launch_debug.entity_summary(cargo_state.rocket)
        .. " cargo_pod=" .. launch_debug.entity_summary(cargo_state.cargo_pod)
        .. " inventory=" .. launch_debug.inventory_summary(cargo_state.inventory)
end

function launch_debug.should_log_idle(silo_state)
    local current_tick = game.tick or 0

    if silo_state.last_launch_debug_tick == nil
        or current_tick - silo_state.last_launch_debug_tick >= 60 then
        silo_state.last_launch_debug_tick = current_tick
        return true
    end

    return false
end

function launch_debug.log_cargo_pod_event(event_name, cargo_pod)
    launch_debug.log(event_name
        .. " cargo_pod=" .. launch_debug.entity_summary(cargo_pod)
        .. " state=" .. tostring(cargo_pod ~= nil and cargo_pod.valid and cargo_pod.cargo_pod_state or nil)
        .. " origin=" .. launch_debug.entity_summary(cargo_pod ~= nil and cargo_pod.valid and cargo_pod.cargo_pod_origin or nil)
        .. " destination=" .. tostring(cargo_pod ~= nil and cargo_pod.valid and cargo_pod.cargo_pod_destination and cargo_pod.cargo_pod_destination.type or nil))
end

return launch_debug
