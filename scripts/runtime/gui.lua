local constants = require("scripts.runtime.constants")
local utils = require("scripts.runtime.utils")

local gui = {}

local get_storage
local refresh_silo_validation
local build_destination_validation_result
local build_discovered_planet_options
local register_transport_silo

function gui.configure(dependencies)
    get_storage = dependencies.get_storage
    refresh_silo_validation = dependencies.refresh_silo_validation
    build_destination_validation_result = dependencies.build_destination_validation_result
    build_discovered_planet_options = dependencies.build_discovered_planet_options
    register_transport_silo = dependencies.register_transport_silo
end

local function get_player_session(player)
    if not utils.is_valid_player(player) then
        return nil
    end

    return get_storage().player_guis[player.index]
end

local function get_session_entity(session)
    if session == nil or session.unit_number == nil then
        return nil
    end

    local entity = game.get_entity_by_unit_number(session.unit_number)

    if not utils.is_transport_silo(entity) then
        return nil
    end

    return entity
end

local function resolve_selection_entity(player, session)
    local opened = player.opened

    if utils.is_transport_silo(opened) then
        return opened
    end

    return get_session_entity(session)
end

local function destroy_root(player)
    local relative_root = player.gui.relative[constants.GUI_RELATIVE_ROOT_NAME]

    if relative_root ~= nil and relative_root.valid then
        relative_root.destroy()
    end

    local fallback_root = player.gui.left[constants.GUI_ROOT_NAME]

    if fallback_root ~= nil and fallback_root.valid then
        fallback_root.destroy()
    end
end

function gui.destroy_destination_selector(player)
    if not utils.is_valid_player(player) then
        return
    end

    destroy_root(player)
    get_storage().player_guis[player.index] = nil
end

local function create_root(player)
    local relative_root
    local ok = pcall(function()
        relative_root = player.gui.relative.add({
            type = "flow",
            name = constants.GUI_RELATIVE_ROOT_NAME,
            direction = "vertical",
            anchor = {
                gui = defines.relative_gui_type.rocket_silo_gui,
                position = defines.relative_gui_position.right,
                name = constants.TRANSPORT_SILO_NAME
            }
        })
    end)

    local parent = ok and relative_root ~= nil and relative_root.valid and relative_root or player.gui.left

    return parent.add({
        type = "frame",
        name = constants.GUI_ROOT_NAME,
        direction = "vertical",
        caption = { "gui.universal-transport-rocket-silo-title" }
    })
end

local function build_selector_options(player, entity, silo_state)
    refresh_silo_validation(entity, silo_state)
    local player_validation_result = build_destination_validation_result(player.force, silo_state.selected_destination_id)

    return build_discovered_planet_options(
        player.force,
        silo_state.selected_destination_id,
        player_validation_result
    )
end

local function render_selector(player, entity, silo_state)
    local items, option_ids, selected_index = build_selector_options(player, entity, silo_state)
    local storage = get_storage()

    storage.player_guis[player.index] = {
        unit_number = entity.unit_number,
        option_ids = option_ids
    }

    local root = create_root(player)
    local row = root.add({
        type = "flow",
        direction = "horizontal"
    })

    row.add({
        type = "label",
        caption = { "gui.universal-transport-rocket-silo-select-label" }
    })

    local dropdown = row.add({
        type = "drop-down",
        name = constants.GUI_DROPDOWN_NAME,
        items = items
    })
    dropdown.selected_index = selected_index
end

function gui.open_destination_selector(player, entity)
    if not utils.is_valid_player(player) or not utils.is_transport_silo(entity) then
        return
    end

    gui.destroy_destination_selector(player)
    register_transport_silo(entity)

    local silo_state = get_storage().transport_silos[entity.unit_number]
    render_selector(player, entity, silo_state)
end

function gui.refresh_bound_destination_selectors(unit_number)
    local storage = get_storage()

    for player_index, session in pairs(storage.player_guis) do
        if session ~= nil and session.unit_number == unit_number then
            local player = game.get_player(player_index)
            local entity = get_session_entity(session)

            if player ~= nil and utils.is_valid_player(player) and entity ~= nil then
                gui.open_destination_selector(player, entity)
            elseif player ~= nil then
                gui.destroy_destination_selector(player)
            else
                storage.player_guis[player_index] = nil
            end
        end
    end
end

function gui.cleanup_orphaned_player_guis(active_unit_numbers)
    local storage = get_storage()

    for player_index, session in pairs(storage.player_guis) do
        local unit_number = session ~= nil and session.unit_number or nil

        if unit_number == nil or active_unit_numbers[unit_number] ~= true then
            local player = game.get_player(player_index)

            if player ~= nil then
                gui.destroy_destination_selector(player)
            else
                storage.player_guis[player_index] = nil
            end
        end
    end
end

function gui.on_gui_opened(event)
    local player = game.get_player(event.player_index)

    if player == nil then
        return
    end

    if event.gui_type == defines.gui_type.entity and utils.is_transport_silo(event.entity) then
        gui.open_destination_selector(player, event.entity)
    else
        gui.destroy_destination_selector(player)
    end
end

function gui.on_gui_closed(event)
end

function gui.on_gui_selection_state_changed(event)
    if event.element == nil
        or not event.element.valid
        or event.element.name ~= constants.GUI_DROPDOWN_NAME then
        return
    end

    local player = game.get_player(event.player_index)

    if player == nil then
        return
    end

    local session = get_player_session(player)
    local entity = resolve_selection_entity(player, session)

    if entity == nil or session == nil or session.option_ids == nil then
        return
    end

    local silo_state = get_storage().transport_silos[entity.unit_number]

    if silo_state == nil then
        register_transport_silo(entity)
        silo_state = get_storage().transport_silos[entity.unit_number]
    end

    if silo_state == nil then
        return
    end

    silo_state.selected_destination_id = session.option_ids[event.element.selected_index]
    silo_state.last_validation_result = build_destination_validation_result(player.force, silo_state.selected_destination_id)
    silo_state.last_feedback_tick = nil
end

return gui
