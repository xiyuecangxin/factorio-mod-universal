local constants = require("scripts.runtime.constants")

local travel_time = {}

local function clamp(value, minimum, maximum)
    if value < minimum then
        return minimum
    end

    if value > maximum then
        return maximum
    end

    return value
end

local function get_location_prototype_for_surface(surface)
    if surface == nil or not surface.valid then
        return nil
    end

    if surface.planet ~= nil and surface.planet.valid then
        return surface.planet.prototype
    end

    if surface.platform ~= nil and surface.platform.valid then
        return surface.platform.space_location or surface.platform.last_visited_space_location
    end

    return nil
end

local function get_location_prototype_for_destination(destination)
    if destination == nil then
        return nil
    end

    if destination.type == defines.cargo_destination.surface then
        return get_location_prototype_for_surface(destination.surface)
    end

    if destination.type == defines.cargo_destination.station then
        local station = destination.station
        local station_surface = station ~= nil and station.valid and station.surface or nil

        return get_location_prototype_for_surface(station_surface)
    end

    return nil
end

local function calculate_distance(source_location, destination_location)
    if source_location == nil or destination_location == nil then
        return nil
    end

    local source_position = source_location.position
    local destination_position = destination_location.position

    if source_position == nil or destination_position == nil then
        return nil
    end

    local delta_x = destination_position.x - source_position.x
    local delta_y = destination_position.y - source_position.y

    return math.sqrt(delta_x * delta_x + delta_y * delta_y)
end

function travel_time.calculate_delay_ticks(origin_entity, destination)
    local source_surface = origin_entity ~= nil and origin_entity.valid and origin_entity.surface or nil
    local source_location = get_location_prototype_for_surface(source_surface)
    local destination_location = get_location_prototype_for_destination(destination)
    local distance = calculate_distance(source_location, destination_location)

    if distance == nil then
        return constants.MIN_DELAYED_LANDING_TICKS, nil
    end

    local ticks = math.floor(distance * constants.DELAY_PER_DISTANCE_TICK_FACTOR)

    return clamp(
        ticks,
        constants.MIN_DELAYED_LANDING_TICKS,
        constants.MAX_DELAYED_LANDING_TICKS
    ), distance
end

return travel_time
