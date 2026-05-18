local constants = require("scripts.runtime.constants")
local gui_theme = require("scripts.runtime.gui_theme")
local utils = require("scripts.runtime.utils")

local gui_auto = {}

local get_storage
local register_auto_silo
local register_auto_pad
local get_auto_silo_state
local get_auto_silo_state_by_unit_number
local mark_auto_logistics_dirty
local cancel_prelaunch_auto_shipments_for_unit
local build_auto_pad_panel

function gui_auto.configure(dependencies)
    get_storage = dependencies.get_storage
    register_auto_silo = dependencies.register_auto_silo
    register_auto_pad = dependencies.register_auto_pad
    get_auto_silo_state = dependencies.get_auto_silo_state
    get_auto_silo_state_by_unit_number = dependencies.get_auto_silo_state_by_unit_number
    mark_auto_logistics_dirty = dependencies.mark_auto_logistics_dirty
    cancel_prelaunch_auto_shipments_for_unit = dependencies.cancel_prelaunch_auto_shipments_for_unit
    build_auto_pad_panel = dependencies.build_auto_pad_panel
end

local function get_auto_session_entity(session)
    if session == nil or session.unit_number == nil or session.entity_kind == nil then
        return nil
    end

    local entity = game.get_entity_by_unit_number(session.unit_number)

    if session.entity_kind == "auto-silo" and utils.is_auto_transport_silo(entity) then
        return entity
    end

    if session.entity_kind == "auto-pad" and utils.is_auto_cargo_landing_pad(entity) then
        return entity
    end

    return nil
end

local function normalize_item_elem_value(elem_value)
    if elem_value == nil then
        return nil
    end

    if type(elem_value) == "string" then
        return elem_value
    end

    if type(elem_value) == "table" then
        return elem_value.name
    end

    return nil
end

function gui_auto.build_scoped_element_name(base_name, unit_number)
    return base_name .. "__" .. tostring(unit_number)
end

function gui_auto.parse_scoped_unit_number(name, base_name)
    if type(name) ~= "string" then
        return nil
    end

    if name == base_name then
        return nil
    end

    local prefix = base_name .. "__"

    if string.sub(name, 1, string.len(prefix)) ~= prefix then
        return nil
    end

    return tonumber(string.sub(name, string.len(prefix) + 1))
end

local function resolve_entity_from_element(element)
    if element == nil or not element.valid then
        return nil
    end

    local unit_number = gui_auto.parse_scoped_unit_number(element.name, constants.AUTO_SILO_ITEM_BUTTON_NAME)

    if unit_number == nil then
        return nil
    end

    return game.get_entity_by_unit_number(unit_number)
end

local function is_scoped_element(name, base_name)
    return gui_auto.parse_scoped_unit_number(name, base_name) ~= nil
end

local function destroy_root(player)
    local relative_root = player.gui.relative[constants.AUTO_GUI_RELATIVE_ROOT_NAME]

    if relative_root ~= nil and relative_root.valid then
        relative_root.destroy()
    end

    local fallback_root = player.gui.left[constants.AUTO_GUI_ROOT_NAME]

    if fallback_root ~= nil and fallback_root.valid then
        fallback_root.destroy()
    end
end

function gui_auto.destroy(player)
    if not utils.is_valid_player(player) then
        return
    end

    destroy_root(player)
    get_storage().auto_player_guis[player.index] = nil
end

local function create_root(player, entity)
    local relative_root
    local ok = false

    if utils.is_auto_transport_silo(entity) then
        ok = pcall(function()
            relative_root = player.gui.relative.add({
                type = "flow",
                name = constants.AUTO_GUI_RELATIVE_ROOT_NAME,
                direction = "vertical",
                anchor = {
                    gui = defines.relative_gui_type.rocket_silo_gui,
                    position = defines.relative_gui_position.right,
                    name = entity.name
                }
            })
        end)
    elseif utils.is_auto_cargo_landing_pad(entity) then
        ok = pcall(function()
            relative_root = player.gui.relative.add({
                type = "flow",
                name = constants.AUTO_GUI_RELATIVE_ROOT_NAME,
                direction = "vertical",
                anchor = {
                    gui = defines.relative_gui_type.cargo_landing_pad_gui,
                    position = defines.relative_gui_position.right,
                    name = entity.name
                }
            })
        end)
    end

    local parent = ok and relative_root ~= nil and relative_root.valid and relative_root or player.gui.left

    local root = parent.add({
        type = "frame",
        name = constants.AUTO_GUI_ROOT_NAME,
        direction = "vertical",
        caption = { "gui.universal-auto-logistics-title" }
    })

    return gui_theme.apply_root_frame(root, 380)
end

local function get_root(player)
    if not utils.is_valid_player(player) then
        return nil
    end

    local relative_root = player.gui.relative[constants.AUTO_GUI_RELATIVE_ROOT_NAME]

    if relative_root ~= nil and relative_root.valid then
        local root = relative_root[constants.AUTO_GUI_ROOT_NAME]

        if root ~= nil and root.valid then
            return root
        end
    end

    local fallback_root = player.gui.left[constants.AUTO_GUI_ROOT_NAME]

    if fallback_root ~= nil and fallback_root.valid then
        return fallback_root
    end

    return nil
end

local function is_session_entity_currently_open(player, session)
    if not utils.is_valid_player(player) or session == nil then
        return false
    end

    local opened = player.opened

    if session.entity_kind == "auto-silo" then
        return utils.is_auto_transport_silo(opened) and opened.unit_number == session.unit_number
    end

    if session.entity_kind == "auto-pad" then
        return utils.is_auto_cargo_landing_pad(opened) and opened.unit_number == session.unit_number
    end

    return false
end

local function find_descendant_by_name(element, name)
    if element == nil or not element.valid or name == nil then
        return nil
    end

    for _, child in pairs(element.children) do
        if child ~= nil and child.valid then
            if child.name == name then
                return child
            end

            local nested = find_descendant_by_name(child, name)

            if nested ~= nil then
                return nested
            end
        end
    end

    return nil
end

local function build_auto_silo_gui(player, entity, silo_state)
    local storage = get_storage()
    storage.auto_player_guis[player.index] = {
        unit_number = entity.unit_number,
        entity_kind = "auto-silo"
    }

    local root = create_root(player, entity)
    local button_name = gui_auto.build_scoped_element_name(constants.AUTO_SILO_ITEM_BUTTON_NAME, entity.unit_number)

    local label = root.add({
        type = "label",
        caption = { "gui.universal-auto-silo-item-label" }
    })
    label.style.font = "default-bold"

    local button = root.add({
        type = "choose-elem-button",
        name = button_name,
        elem_type = "item"
    })
    gui_theme.apply_input_width(button, 56)

    if button ~= nil and button.valid then
        button.elem_value = silo_state.allowed_item_name
    end
end

function gui_auto.open(player, entity)
    if not utils.is_valid_player(player) then
        return
    end

    gui_auto.destroy(player)

    if utils.is_auto_transport_silo(entity) then
        local silo_state = register_auto_silo(entity)

        if silo_state ~= nil then
            build_auto_silo_gui(player, entity, silo_state)
        end
    elseif utils.is_auto_cargo_landing_pad(entity) then
        register_auto_pad(entity)
    end
end

function gui_auto.refresh_bound(unit_number)
    local storage = get_storage()

    for player_index, session in pairs(storage.auto_player_guis) do
        if session ~= nil and session.unit_number == unit_number then
            local player = game.get_player(player_index)
            local entity = get_auto_session_entity(session)

            if player ~= nil and utils.is_valid_player(player) and entity ~= nil then
                if get_root(player) == nil and is_session_entity_currently_open(player, session) then
                    gui_auto.open(player, entity)
                    goto continue
                end

                if utils.is_auto_transport_silo(entity) then
                    local root = get_root(player)
                    local button_name = gui_auto.build_scoped_element_name(constants.AUTO_SILO_ITEM_BUTTON_NAME, entity.unit_number)
                    local button = find_descendant_by_name(root, button_name)
                    local silo_state = get_auto_silo_state(entity)

                    if button ~= nil and button.valid and silo_state ~= nil then
                        button.elem_value = silo_state.allowed_item_name
                    else
                        gui_auto.open(player, entity)
                    end
                else
                    gui_auto.open(player, entity)
                end
            elseif player ~= nil then
                gui_auto.destroy(player)
            else
                storage.auto_player_guis[player_index] = nil
            end
        end

        ::continue::
    end
end

function gui_auto.cleanup_orphaned(active_unit_numbers)
    local storage = get_storage()

    for player_index, session in pairs(storage.auto_player_guis) do
        local unit_number = session ~= nil and session.unit_number or nil

        if unit_number == nil or active_unit_numbers[unit_number] ~= true then
            local player = game.get_player(player_index)

            if player ~= nil then
                gui_auto.destroy(player)
            else
                storage.auto_player_guis[player_index] = nil
            end
        end
    end
end

function gui_auto.ensure_open_panels()
    local storage = get_storage()

    for _, player in pairs(game.players) do
        if utils.is_valid_player(player) then
            local opened = player.opened

            if (utils.is_auto_transport_silo(opened) or utils.is_auto_cargo_landing_pad(opened)) and get_root(player) == nil then
                gui_auto.open(player, opened)
            end

             if storage.pending_auto_gui_restore ~= nil
                and storage.pending_auto_gui_restore[player.index] ~= nil
                and opened ~= nil
                and opened.unit_number == storage.pending_auto_gui_restore[player.index]
                and (utils.is_auto_transport_silo(opened) or utils.is_auto_cargo_landing_pad(opened)) then
                gui_auto.open(player, opened)
                storage.pending_auto_gui_restore[player.index] = nil
            end
        end
    end
end

function gui_auto.on_elem_changed(event)
    if event.element == nil or not event.element.valid then
        return
    end

    local player = game.get_player(event.player_index)

    if player == nil then
        return
    end

    local entity = resolve_entity_from_element(event.element)
    local unit_number = gui_auto.parse_scoped_unit_number(event.element.name, constants.AUTO_SILO_ITEM_BUTTON_NAME)

    if entity == nil and unit_number == nil then
        return
    end

    if is_scoped_element(event.element.name, constants.AUTO_SILO_ITEM_BUTTON_NAME) then
        local silo_state = (entity ~= nil and utils.is_auto_transport_silo(entity) and (get_auto_silo_state(entity) or register_auto_silo(entity)))
            or get_auto_silo_state_by_unit_number(unit_number)

        if silo_state ~= nil then
            local storage = get_storage()
            storage.pending_auto_gui_restore = storage.pending_auto_gui_restore or {}
            storage.pending_auto_gui_restore[player.index] = silo_state.unit_number

            cancel_prelaunch_auto_shipments_for_unit(silo_state.unit_number, "settings-changed")
            silo_state.allowed_item_name = normalize_item_elem_value(event.element.elem_value)
            silo_state.last_item_change_tick = game.tick or 0

            mark_auto_logistics_dirty()
        end

        return
    end
end

return gui_auto
