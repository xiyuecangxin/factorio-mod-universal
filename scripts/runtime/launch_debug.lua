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

function launch_debug.should_log_idle(silo_state)
    local current_tick = game.tick or 0

    if silo_state.last_launch_debug_tick == nil
        or current_tick - silo_state.last_launch_debug_tick >= 60 then
        silo_state.last_launch_debug_tick = current_tick
        return true
    end

    return false
end

return launch_debug
