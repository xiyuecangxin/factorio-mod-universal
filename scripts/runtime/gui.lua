local constants = require("scripts.runtime.constants")
local utils = require("scripts.runtime.utils")

local gui = {}

local get_storage
local register_auto_silo
local get_auto_silo_state
local get_auto_silo_state_by_unit_number
local mark_auto_logistics_dirty
local cancel_pending_auto_order_for_unit

function gui.configure(dependencies)
    get_storage = dependencies.get_storage
    register_auto_silo = dependencies.register_auto_silo
    get_auto_silo_state = dependencies.get_auto_silo_state
    get_auto_silo_state_by_unit_number = dependencies.get_auto_silo_state_by_unit_number
    mark_auto_logistics_dirty = dependencies.mark_auto_logistics_dirty
    cancel_pending_auto_order_for_unit = dependencies.cancel_pending_auto_order_for_unit
end

local function button_name(unit_number)
    return constants.AUTO_SILO_ITEM_BUTTON_NAME .. "__" .. tostring(unit_number)
end

local function parse_button_unit_number(name)
    local prefix = constants.AUTO_SILO_ITEM_BUTTON_NAME .. "__"

    if type(name) ~= "string" or string.sub(name, 1, #prefix) ~= prefix then
        return nil
    end

    return tonumber(string.sub(name, #prefix + 1))
end

local function normalize_item(value)
    if type(value) == "string" then
        return value
    end

    if type(value) == "table" then
        return value.name
    end

    return nil
end

local function find_child_by_name(parent, name)
    if parent == nil or not parent.valid then
        return nil
    end

    for _, child in pairs(parent.children) do
        if child.valid then
            if child.name == name then
                return child
            end

            local found = find_child_by_name(child, name)

            if found ~= nil then
                return found
            end
        end
    end

    return nil
end

local function get_root(player)
    if not utils.is_valid_player(player) then
        return nil
    end

    local relative_root = player.gui.relative[constants.AUTO_GUI_RELATIVE_ROOT_NAME]

    if relative_root ~= nil and relative_root.valid then
        return relative_root[constants.AUTO_GUI_ROOT_NAME]
    end

    return player.gui.left[constants.AUTO_GUI_ROOT_NAME]
end

function gui.destroy_auto_logistics_gui(player)
    if not utils.is_valid_player(player) then
        return
    end

    local relative_root = player.gui.relative[constants.AUTO_GUI_RELATIVE_ROOT_NAME]

    if relative_root ~= nil and relative_root.valid then
        relative_root.destroy()
    end

    local fallback_root = player.gui.left[constants.AUTO_GUI_ROOT_NAME]

    if fallback_root ~= nil and fallback_root.valid then
        fallback_root.destroy()
    end

    get_storage().auto_player_guis[player.index] = nil
end

function gui.open_auto_logistics_gui(player, entity)
    if not utils.is_valid_player(player) or not utils.is_auto_transport_silo(entity) then
        return
    end

    gui.destroy_auto_logistics_gui(player)

    local silo_state = register_auto_silo(entity)

    if silo_state == nil then
        return
    end

    local relative_root
    local ok = pcall(function()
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

    local parent = ok and relative_root ~= nil and relative_root.valid and relative_root or player.gui.left
    local root = parent.add({
        type = "frame",
        name = constants.AUTO_GUI_ROOT_NAME,
        direction = "vertical",
        caption = { "gui.universal-auto-logistics-title" }
    })
    root.style.minimal_width = 260

    local label = root.add({
        type = "label",
        caption = { "gui.universal-auto-silo-item-label" }
    })
    label.style.font = "default-bold"

    local button = root.add({
        type = "choose-elem-button",
        name = button_name(entity.unit_number),
        elem_type = "item"
    })
    button.style.minimal_width = 56
    button.elem_value = silo_state.allowed_item_name

    get_storage().auto_player_guis[player.index] = {
        unit_number = entity.unit_number
    }
end

function gui.refresh_bound_auto_logistics_guis(unit_number)
    for player_index, session in pairs(get_storage().auto_player_guis) do
        if session ~= nil and session.unit_number == unit_number then
            local player = game.get_player(player_index)
            local entity = game.get_entity_by_unit_number(unit_number)

            if player ~= nil and utils.is_valid_player(player) and utils.is_auto_transport_silo(entity) then
                local root = get_root(player)
                local button = find_child_by_name(root, button_name(unit_number))
                local silo_state = get_auto_silo_state(entity)

                if button ~= nil and button.valid and silo_state ~= nil then
                    button.elem_value = silo_state.allowed_item_name
                else
                    gui.open_auto_logistics_gui(player, entity)
                end
            elseif player ~= nil then
                gui.destroy_auto_logistics_gui(player)
            else
                get_storage().auto_player_guis[player_index] = nil
            end
        end
    end
end

function gui.cleanup_orphaned_auto_player_guis(active_unit_numbers)
    for player_index, session in pairs(get_storage().auto_player_guis) do
        local unit_number = session ~= nil and session.unit_number or nil

        if unit_number == nil or active_unit_numbers[unit_number] ~= true then
            local player = game.get_player(player_index)

            if player ~= nil then
                gui.destroy_auto_logistics_gui(player)
            else
                get_storage().auto_player_guis[player_index] = nil
            end
        end
    end
end

function gui.ensure_open_auto_logistics_guis()
    local storage = get_storage()

    for _, player in pairs(game.players) do
        if utils.is_valid_player(player) and utils.is_auto_transport_silo(player.opened) then
            if get_root(player) == nil then
                gui.open_auto_logistics_gui(player, player.opened)
            end

            if storage.pending_auto_gui_restore[player.index] == player.opened.unit_number then
                gui.open_auto_logistics_gui(player, player.opened)
                storage.pending_auto_gui_restore[player.index] = nil
            end
        end
    end
end

function gui.cleanup_removed_cargo_panels()
    for _, player in pairs(game.players) do
        if utils.is_valid_player(player) then
            local global_root = player.gui.screen["universal_transit_global_root"]

            if global_root ~= nil and global_root.valid then
                global_root.destroy()
            end
        end
    end
end

function gui.on_gui_opened(event)
    local player = game.get_player(event.player_index)

    if player ~= nil and event.gui_type == defines.gui_type.entity and utils.is_auto_transport_silo(event.entity) then
        gui.open_auto_logistics_gui(player, event.entity)
    end
end

function gui.on_gui_closed(event)
    local player = game.get_player(event.player_index)

    if player == nil then
        return
    end

    if event.gui_type == defines.gui_type.entity and utils.is_auto_transport_silo(event.entity) then
        gui.destroy_auto_logistics_gui(player)
        return
    end

    if event.gui_type == defines.gui_type.custom
        and event.element ~= nil
        and event.element.valid
        and (event.element.name == constants.AUTO_GUI_ROOT_NAME or event.element.name == constants.AUTO_GUI_RELATIVE_ROOT_NAME) then
        gui.destroy_auto_logistics_gui(player)
    end
end

function gui.on_gui_elem_changed(event)
    local element = event.element

    if element == nil or not element.valid then
        return
    end

    local unit_number = parse_button_unit_number(element.name)

    if unit_number == nil then
        return
    end

    local silo_state = get_auto_silo_state_by_unit_number(unit_number)

    if silo_state == nil then
        return
    end

    cancel_pending_auto_order_for_unit(unit_number)
    silo_state.allowed_item_name = normalize_item(element.elem_value)
    silo_state.last_item_change_tick = game.tick or 0
    get_storage().pending_auto_gui_restore[event.player_index] = unit_number
    mark_auto_logistics_dirty()
end

return gui
