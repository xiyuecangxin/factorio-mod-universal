local validation = {}

local DESTINATION_TYPE_PLANET = "planet"
local DESTINATION_TYPE_PLATFORM = "platform"
local PLANET_DESTINATION_PREFIX = DESTINATION_TYPE_PLANET .. ":"
local PLATFORM_DESTINATION_PREFIX = DESTINATION_TYPE_PLATFORM .. ":"

local PLANET_DISCOVERY_TECHNOLOGIES = {
    aquilo = "planet-discovery-aquilo",
    fulgora = "planet-discovery-fulgora",
    gleba = "planet-discovery-gleba",
    vulcanus = "planet-discovery-vulcanus"
}

local function starts_with(value, prefix)
    return type(value) == "string" and string.sub(value, 1, #prefix) == prefix
end

local function encode_planet_destination_id(planet_name)
    return PLANET_DESTINATION_PREFIX .. planet_name
end

local function encode_platform_destination_id(platform_index)
    return PLATFORM_DESTINATION_PREFIX .. tostring(platform_index)
end

local function parse_destination_id(destination_id)
    if destination_id == nil then
        return nil
    end

    if starts_with(destination_id, PLANET_DESTINATION_PREFIX) then
        local planet_name = string.sub(destination_id, #PLANET_DESTINATION_PREFIX + 1)

        if planet_name ~= "" then
            return {
                type = DESTINATION_TYPE_PLANET,
                id = planet_name,
                encoded_id = encode_planet_destination_id(planet_name)
            }
        end
    end

    if starts_with(destination_id, PLATFORM_DESTINATION_PREFIX) then
        local platform_index = tonumber(string.sub(destination_id, #PLATFORM_DESTINATION_PREFIX + 1))

        if platform_index ~= nil then
            return {
                type = DESTINATION_TYPE_PLATFORM,
                id = platform_index,
                encoded_id = encode_platform_destination_id(platform_index)
            }
        end
    end

    return {
        type = nil,
        id = destination_id,
        encoded_id = destination_id
    }
end

local function is_space_location_unlocked_for_force(force, planet)
    if force == nil or not force.valid or planet == nil or not planet.valid then
        return false
    end

    local ok, unlocked = pcall(function()
        return force:is_space_location_unlocked(planet.name)
    end)

    if ok then
        return unlocked
    end

    if planet.prototype ~= nil and planet.prototype.valid then
        ok, unlocked = pcall(function()
            return force:is_space_location_unlocked(planet.prototype)
        end)

        if ok then
            return unlocked
        end
    end

    if planet.name == "nauvis" then
        return true
    end

    if force.technologies ~= nil then
        local unlock_tech = force.technologies[PLANET_DISCOVERY_TECHNOLOGIES[planet.name] or ""]

        if unlock_tech ~= nil then
            return unlock_tech.researched == true or unlock_tech.enabled == true
        end
    end

    return false
end

local function are_space_platforms_unlocked_for_force(force)
    if force == nil or not force.valid then
        return false
    end

    local ok, unlocked = pcall(function()
        return force:is_space_platforms_unlocked()
    end)

    if ok then
        return unlocked
    end

    return true
end

local function get_space_platform_for_force(force, platform_index)
    if force == nil or not force.valid or force.platforms == nil or platform_index == nil then
        return nil
    end

    local platform = force.platforms[platform_index]

    if platform == nil or not platform.valid then
        return nil
    end

    return platform
end

local function find_space_platform(platform_index)
    if game.forces == nil then
        return nil
    end

    for _, force in pairs(game.forces) do
        local platform = get_space_platform_for_force(force, platform_index)

        if platform ~= nil then
            return platform
        end
    end

    return nil
end

local function is_platform_available_for_cargo(force, platform)
    if force == nil or not force.valid or platform == nil or not platform.valid then
        return false
    end

    if platform.force ~= force then
        return false
    end

    if platform.hidden == true
        or (platform.scheduled_for_deletion ~= nil and platform.scheduled_for_deletion ~= 0) then
        return false
    end

    local hub = platform.hub

    return hub ~= nil and hub.valid
end

local function get_planet_display_name(planet)
    if planet == nil then
        return nil
    end

    if planet.prototype ~= nil and planet.prototype.valid then
        return planet.prototype.localised_name
    end

    return planet.name
end

local function get_platform_display_name(platform)
    if platform == nil then
        return nil
    end

    return { "gui.universal-transport-rocket-silo-platform-option", platform.name }
end

function validation.get_destination_display_name(destination_id)
    if destination_id == nil then
        return { "gui.universal-transport-rocket-silo-select-none" }
    end

    local parsed_destination = parse_destination_id(destination_id)

    if parsed_destination == nil then
        return destination_id
    end

    if parsed_destination.type == DESTINATION_TYPE_PLANET then
        return get_planet_display_name(game.planets[parsed_destination.id]) or parsed_destination.id
    end

    if parsed_destination.type == DESTINATION_TYPE_PLATFORM then
        return get_platform_display_name(find_space_platform(parsed_destination.id)) or tostring(parsed_destination.id)
    end

    return tostring(parsed_destination.id)
end

function validation.build_destination_validation_result(force, destination_id)
    local parsed_destination = parse_destination_id(destination_id)

    if parsed_destination == nil then
        return {
            status = "no-target",
            valid = false,
            stale = false,
            destination_id = nil,
            destination_type = nil
        }
    end

    if parsed_destination.type == DESTINATION_TYPE_PLANET then
        local planet = game.planets[parsed_destination.id]

        if planet == nil then
            return {
                status = "invalid-missing",
                valid = false,
                stale = true,
                destination_id = parsed_destination.encoded_id,
                destination_type = DESTINATION_TYPE_PLANET
            }
        end

        if force == nil or not force.valid or not is_space_location_unlocked_for_force(force, planet) then
            return {
                status = "invalid-hidden",
                valid = false,
                stale = true,
                destination_id = parsed_destination.encoded_id,
                destination_type = DESTINATION_TYPE_PLANET
            }
        end

        if planet.surface == nil or not planet.surface.valid then
            return {
                status = "invalid-no-surface",
                valid = false,
                stale = true,
                destination_id = parsed_destination.encoded_id,
                destination_type = DESTINATION_TYPE_PLANET
            }
        end

        return {
            status = "valid",
            valid = true,
            stale = false,
            destination_id = parsed_destination.encoded_id,
            destination_type = DESTINATION_TYPE_PLANET
        }
    end

    if parsed_destination.type == DESTINATION_TYPE_PLATFORM then
        local platform = get_space_platform_for_force(force, parsed_destination.id)

        if platform == nil then
            return {
                status = "invalid-missing",
                valid = false,
                stale = true,
                destination_id = parsed_destination.encoded_id,
                destination_type = DESTINATION_TYPE_PLATFORM
            }
        end

        if not are_space_platforms_unlocked_for_force(force) or not is_platform_available_for_cargo(force, platform) then
            return {
                status = "invalid-hidden",
                valid = false,
                stale = true,
                destination_id = parsed_destination.encoded_id,
                destination_type = DESTINATION_TYPE_PLATFORM
            }
        end

        return {
            status = "valid",
            valid = true,
            stale = false,
            destination_id = parsed_destination.encoded_id,
            destination_type = DESTINATION_TYPE_PLATFORM
        }
    end

    return {
        status = "invalid-missing",
        valid = false,
        stale = true,
        destination_id = parsed_destination.encoded_id,
        destination_type = nil
    }
end

function validation.refresh_silo_validation(entity, silo_state)
    if silo_state == nil then
        return nil
    end

    silo_state.last_validation_result = validation.build_destination_validation_result(
        entity ~= nil and entity.valid and entity.force or nil,
        silo_state.selected_destination_id
    )

    return silo_state.last_validation_result
end

function validation.resolve_launch_destination(entity, silo_state)
    local force = entity ~= nil and entity.valid and entity.force or nil
    local validation_result = validation.build_destination_validation_result(
        force,
        silo_state ~= nil and silo_state.selected_destination_id or nil
    )

    if silo_state ~= nil then
        silo_state.last_validation_result = validation_result
    end

    if not validation_result.valid then
        return nil, validation_result
    end

    local parsed_destination = parse_destination_id(validation_result.destination_id)

    if parsed_destination.type == DESTINATION_TYPE_PLANET then
        local planet = game.planets[parsed_destination.id]
        local surface = planet ~= nil and planet.surface or nil

        if surface == nil or not surface.valid then
            validation_result.status = "invalid-no-surface"
            validation_result.valid = false
            validation_result.stale = true
            return nil, validation_result
        end

        return {
            type = defines.cargo_destination.surface,
            surface = surface
        }, validation_result
    end

    if parsed_destination.type == DESTINATION_TYPE_PLATFORM then
        local platform = get_space_platform_for_force(force, parsed_destination.id)
        local hub = platform ~= nil and platform.hub or nil

        if hub == nil or not hub.valid then
            validation_result.status = "invalid-hidden"
            validation_result.valid = false
            validation_result.stale = true
            return nil, validation_result
        end

        return {
            type = defines.cargo_destination.station,
            station = hub
        }, validation_result
    end

    return nil, validation_result
end

function validation.build_stale_destination_option_caption(validation_result, destination_id)
    local destination_display_name = validation.get_destination_display_name(destination_id)
    local validation_status = validation_result ~= nil and validation_result.status or nil

    if validation_status == "invalid-missing" then
        return { "gui.universal-transport-rocket-silo-select-stale-missing", destination_display_name }
    end

    if validation_status == "invalid-hidden" then
        return { "gui.universal-transport-rocket-silo-select-stale-hidden", destination_display_name }
    end

    if validation_status == "invalid-no-surface" then
        return { "gui.universal-transport-rocket-silo-select-stale-no-surface", destination_display_name }
    end

    return { "gui.universal-transport-rocket-silo-select-stale-generic", destination_display_name }
end

function validation.build_destination_options(force, selected_destination_id, validation_result)
    local items = {
        { "gui.universal-transport-rocket-silo-select-none" }
    }
    local option_ids = {
        [1] = nil
    }
    local selected_index = 1
    local visible_destinations = {}
    local parsed_selected_destination = parse_destination_id(selected_destination_id)
    local selected_encoded_id = parsed_selected_destination ~= nil and parsed_selected_destination.encoded_id or nil

    if force == nil or not force.valid then
        return items, option_ids, selected_index
    end

    if game.planets ~= nil then
        for planet_name, planet in pairs(game.planets) do
            local surface = planet.surface

            if is_space_location_unlocked_for_force(force, planet)
                and surface ~= nil
                and surface.valid then
                table.insert(visible_destinations, {
                    id = encode_planet_destination_id(planet_name),
                    caption = get_planet_display_name(planet),
                    sort_key = "1:" .. planet_name
                })
            end
        end
    end

    if are_space_platforms_unlocked_for_force(force) and force.platforms ~= nil then
        for _, platform in pairs(force.platforms) do
            if is_platform_available_for_cargo(force, platform) then
                table.insert(visible_destinations, {
                    id = encode_platform_destination_id(platform.index),
                    caption = get_platform_display_name(platform),
                    sort_key = "2:" .. string.lower(platform.name)
                })
            end
        end
    end

    table.sort(visible_destinations, function(left, right)
        return left.sort_key < right.sort_key
    end)

    for _, option in ipairs(visible_destinations) do
        table.insert(items, option.caption)
        option_ids[#items] = option.id

        if option.id == selected_encoded_id then
            selected_index = #items
        end
    end

    if selected_encoded_id ~= nil and selected_index == 1 then
        table.insert(items, validation.build_stale_destination_option_caption(validation_result, selected_encoded_id))
        option_ids[#items] = selected_encoded_id
        selected_index = #items
    end

    return items, option_ids, selected_index
end

validation.build_discovered_planet_options = validation.build_destination_options

return validation
