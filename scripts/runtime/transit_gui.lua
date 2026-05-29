local constants = require("scripts.runtime.constants")
local gui_theme = require("scripts.runtime.gui_theme")
local transit_shipments = require("scripts.runtime.transit_shipments")
local utils = require("scripts.runtime.utils")

local transit_gui = {}

local get_storage
local TRANSIT_GLOBAL_BODY_NAME = constants.TRANSIT_GLOBAL_BODY_NAME
local TRANSIT_GLOBAL_SCROLL_NAME = constants.TRANSIT_GLOBAL_SCROLL_NAME

function transit_gui.configure(dependencies)
    get_storage = dependencies.get_storage
end

local function get_transit_sessions()
    local storage = get_storage()

    if storage.transit_player_guis == nil then
        storage.transit_player_guis = {}
    end

    return storage.transit_player_guis
end

local function clamp_column_count(value)
    local numeric_value = tonumber(value) or constants.TRANSIT_DEFAULT_COLUMNS
    return math.max(constants.TRANSIT_MIN_COLUMNS, math.min(constants.TRANSIT_MAX_COLUMNS, math.floor(numeric_value)))
end

local function ensure_transit_session(player_index)
    local sessions = get_transit_sessions()
    local session = sessions[player_index]

    if session == nil then
        session = {}
        sessions[player_index] = session
    end

    if session.minimized == nil then
        session.minimized = false
    end

    session.columns = clamp_column_count(session.columns)
    return session
end

local function get_auto_sessions()
    return get_storage().auto_player_guis or {}
end

local function get_root()
    local storage = get_storage()
    return storage ~= nil and storage.auto_logistics or nil
end

local function get_delayed_landings()
    return get_storage().delayed_landings or {}
end

local function clear_children(element)
    if element == nil or not element.valid then
        return
    end

    for _, child in pairs(element.children) do
        child.destroy()
    end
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

local function get_player_global_root(player)
    if not utils.is_valid_player(player) then
        return nil
    end

    return player.gui.screen[constants.TRANSIT_GLOBAL_ROOT_NAME]
end

local function get_player_global_list(player)
    local root = get_player_global_root(player)

    if root == nil or not root.valid then
        return nil
    end

    local body = root[constants.TRANSIT_GLOBAL_BODY_NAME]

    if body == nil or not body.valid then
        return nil
    end

    return find_descendant_by_name(body, constants.TRANSIT_GLOBAL_LIST_NAME)
end

local function get_player_global_body(player)
    local root = get_player_global_root(player)

    if root == nil or not root.valid then
        return nil
    end

    return root[constants.TRANSIT_GLOBAL_BODY_NAME]
end

local function get_player_auto_root(player)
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

local function add_slot_cell(container, sprite_name, value, tooltip)
    local wrapper = container.add({
        type = "flow",
        direction = "horizontal"
    })

    local slot = wrapper.add({
        type = "sprite-button",
        sprite = sprite_name,
        number = value,
        tooltip = tooltip,
        style = "slot_button"
    })
    slot.ignored_by_interaction = true

    wrapper.style.vertical_align = "center"

    return wrapper
end

local function get_localised_name_safely(object)
    if object == nil then
        return nil
    end

    local ok, localised_name = pcall(function()
        return object.localised_name
    end)

    if ok then
        return localised_name
    end

    return nil
end

local function get_space_location_label(space_location, fallback_name)
    local localised_name = get_localised_name_safely(space_location)

    if localised_name ~= nil then
        return localised_name
    end

    local surface = fallback_name ~= nil and game.surfaces[fallback_name] or nil

    localised_name = get_localised_name_safely(surface)

    if localised_name ~= nil then
        return localised_name
    end

    return fallback_name or "?"
end

local function add_destination_option(ordered, seen, surface_name, label)
    if surface_name == nil or seen[surface_name] == true then
        return
    end

    seen[surface_name] = true
    ordered[#ordered + 1] = {
        surface_name = surface_name,
        label = label or surface_name
    }
end

local function collect_destination_options(force)
    local ordered = {}
    local seen = {}

    if force ~= nil and force.valid then
        if game.planets ~= nil then
            for _, planet in pairs(game.planets) do
                if planet ~= nil and planet.valid and planet.surface ~= nil and planet.surface.valid then
                    add_destination_option(
                        ordered,
                        seen,
                        planet.surface.name,
                        get_space_location_label(planet, planet.surface.name)
                    )
                end
            end
        end

        for _, platform in pairs(force.platforms or {}) do
            if platform ~= nil and platform.valid then
                local hub = platform.hub
                local space_location = platform.space_location

                if hub ~= nil and hub.valid and space_location ~= nil and space_location.valid then
                    add_destination_option(
                        ordered,
                        seen,
                        space_location.name,
                        get_space_location_label(space_location, space_location.name)
                    )
                end
            end
        end
    end

    table.sort(ordered, function(left, right)
        return tostring(left.surface_name) < tostring(right.surface_name)
    end)

    return ordered
end

local function get_selected_destination_surface_name(session, options)
    if session ~= nil and session.selected_destination_surface_name ~= nil then
        for _, option in ipairs(options) do
            if option.surface_name == session.selected_destination_surface_name then
                return option.surface_name
            end
        end
    end

    return options[1] ~= nil and options[1].surface_name or nil
end

local function build_destination_dropdown_items(options)
    local items = {}

    for _, option in ipairs(options) do
        items[#items + 1] = option.label
    end

    return items
end

local function ensure_destination_selector_row(root)
    local body = root[constants.TRANSIT_GLOBAL_BODY_NAME]

    if body == nil or not body.valid then
        return nil
    end

    local existing = body[constants.TRANSIT_GLOBAL_DESTINATION_DROPDOWN_NAME .. "_row"]

    if existing ~= nil and existing.valid then
        return existing
    end

    local row = body.add({
        type = "flow",
        name = constants.TRANSIT_GLOBAL_DESTINATION_DROPDOWN_NAME .. "_row",
        direction = "horizontal"
    })
    row.style.horizontally_stretchable = true
    row.style.vertical_align = "center"
    row.style.horizontal_spacing = 8
    row.style.bottom_padding = 4

    row.add({
        type = "label",
        caption = { "gui.universal-transit-destination-label" }
    }).style.font = "default-bold"

    local dropdown = row.add({
        type = "drop-down",
        name = constants.TRANSIT_GLOBAL_DESTINATION_DROPDOWN_NAME,
        items = {}
    })
    dropdown.style.horizontally_stretchable = true

    return row
end

local function create_global_body(root)
    local body = root.add({
        type = "frame",
        name = constants.TRANSIT_GLOBAL_BODY_NAME,
        direction = "vertical",
        style = "inside_shallow_frame_with_padding"
    })
    gui_theme.apply_card(body)
    body.style.top_padding = 8
    body.style.bottom_padding = 8
    body.style.left_padding = 8
    body.style.right_padding = 8

    local selector_row = ensure_destination_selector_row(root)

    if selector_row ~= nil and selector_row.valid then
        selector_row.style.top_padding = 0
    end

    local scroll = body.add({
        type = "scroll-pane",
        name = constants.TRANSIT_GLOBAL_SCROLL_NAME,
        direction = "vertical"
    })
    gui_theme.apply_scroller(scroll, 700)

    local list = scroll.add({
        type = "flow",
        name = constants.TRANSIT_GLOBAL_LIST_NAME,
        direction = "vertical"
    })
    list.style.horizontally_stretchable = true
    list.style.vertical_spacing = 0

    return list
end

local function update_destination_selector(player)
    local root = get_player_global_root(player)
    local session = get_transit_sessions()[player.index]

    if root == nil or not root.valid or session == nil then
        return nil
    end

    local row = ensure_destination_selector_row(root)

    if row == nil or not row.valid then
        return session.selected_destination_surface_name
    end

    local dropdown = row[constants.TRANSIT_GLOBAL_DESTINATION_DROPDOWN_NAME]
    local options = collect_destination_options(player.force)

    if dropdown == nil or not dropdown.valid then
        return nil
    end

    if #options == 0 then
        dropdown.items = { { "gui.universal-transit-destination-none" } }
        dropdown.selected_index = 1
        dropdown.enabled = false
        return session.selected_destination_surface_name
    end

    dropdown.items = build_destination_dropdown_items(options)
    dropdown.enabled = true

    local selected_surface_name = get_selected_destination_surface_name(session, options)
    session.selected_destination_surface_name = selected_surface_name

    for index, option in ipairs(options) do
        if option.surface_name == selected_surface_name then
            dropdown.selected_index = index
            break
        end
    end

    return selected_surface_name
end

local function filter_shipments_by_destination(shipments, destination_surface_name)
    if destination_surface_name == nil then
        return {}
    end

    local filtered = {}

    for _, transit in ipairs(shipments) do
        local shipment = transit.shipment

        if shipment ~= nil and shipment.pad_surface_name == destination_surface_name then
            filtered[#filtered + 1] = transit
        end
    end

    return filtered
end

local function collect_transit_shipments(filter_pad_unit_number)
    return transit_shipments.collect(get_root(), get_delayed_landings(), filter_pad_unit_number)
end

local function add_card(container)
    local card = container.add({
        type = "frame",
        direction = "horizontal",
        style = "inside_shallow_frame_with_padding"
    })

    return gui_theme.apply_card(card)
end

local function add_title_bar(root, title_caption)
    local title_bar = root.add({
        type = "flow",
        direction = "horizontal"
    })
    title_bar.style.horizontally_stretchable = true
    title_bar.style.vertical_align = "center"
    title_bar.style.top_padding = 0
    title_bar.style.bottom_padding = 0
    title_bar.drag_target = root

    local title = title_bar.add({
        type = "label",
        caption = title_caption,
        style = "frame_title"
    })
    title.style.single_line = true
    title.ignored_by_interaction = true

    local drag_handle = title_bar.add({
        type = "empty-widget",
        style = "draggable_space_header"
    })
    drag_handle.style.horizontally_stretchable = true
    drag_handle.style.height = 24
    drag_handle.ignored_by_interaction = true

    local controls_flow = title_bar.add({
        type = "flow",
        direction = "horizontal"
    })
    controls_flow.style.vertical_align = "center"
    controls_flow.style.horizontal_spacing = 0

    controls_flow.add({
        type = "sprite-button",
        name = constants.TRANSIT_GLOBAL_COLUMNS_DECREASE_NAME,
        style = "frame_action_button",
        sprite = "utility/left_arrow",
        tooltip = { "gui.universal-transit-columns-decrease" }
    })

    local columns_label = controls_flow.add({
        type = "label",
        name = constants.TRANSIT_GLOBAL_COLUMNS_LABEL_NAME,
        caption = ""
    })
    columns_label.style.font = "default-bold"
    columns_label.style.minimal_width = 32
    columns_label.style.horizontal_align = "center"
    columns_label.ignored_by_interaction = true

    controls_flow.add({
        type = "sprite-button",
        name = constants.TRANSIT_GLOBAL_COLUMNS_INCREASE_NAME,
        style = "frame_action_button",
        sprite = "utility/right_arrow",
        tooltip = { "gui.universal-transit-columns-increase" }
    })

    controls_flow.add({
        type = "sprite-button",
        name = constants.TRANSIT_GLOBAL_MINIMIZE_NAME,
        style = "frame_action_button",
        sprite = "utility/collapse"
    })

    return title_bar
end

local function update_column_controls(root, session)
    if root == nil or not root.valid or session == nil then
        return
    end

    local decrease_button = find_descendant_by_name(root, constants.TRANSIT_GLOBAL_COLUMNS_DECREASE_NAME)
    local increase_button = find_descendant_by_name(root, constants.TRANSIT_GLOBAL_COLUMNS_INCREASE_NAME)
    local columns_label = find_descendant_by_name(root, constants.TRANSIT_GLOBAL_COLUMNS_LABEL_NAME)
    local column_count = clamp_column_count(session.columns)

    session.columns = column_count

    if decrease_button ~= nil and decrease_button.valid then
        decrease_button.enabled = column_count > constants.TRANSIT_MIN_COLUMNS
    end

    if increase_button ~= nil and increase_button.valid then
        increase_button.enabled = column_count < constants.TRANSIT_MAX_COLUMNS
    end

    if columns_label ~= nil and columns_label.valid then
        columns_label.caption = tostring(column_count)
        columns_label.tooltip = { "gui.universal-transit-columns-value", tostring(column_count) }
    end
end

local function get_compact_card_width()
    return 84
end

local function get_global_panel_width(columns)
    local column_count = clamp_column_count(columns)
    local card_width = get_compact_card_width()
    local grid_spacing = 16
    local body_padding = 20
    local frame_padding = 16
    local panel_min_width = 200
    local grid_width = (card_width * column_count) + (grid_spacing * math.max(column_count - 1, 0)) + body_padding + frame_padding

    return math.max(grid_width, panel_min_width)
end

local function add_compact_transit_row(container, transit)
    local stack = transit_shipments.get_primary_stack_for_transit(transit)
    local card = add_card(container)
    local card_width = get_compact_card_width()
    card.style.top_padding = 2
    card.style.bottom_padding = 2
    card.style.left_padding = 2
    card.style.right_padding = 2
    card.style.minimal_width = card_width
    card.style.maximal_width = card_width
    card.style.horizontally_stretchable = false

    local row = card.add({
        type = "flow",
        direction = "horizontal"
    })
    row.style.vertical_align = "center"
    row.style.horizontal_spacing = 2

    local use_disabled_style = transit_shipments.is_disabled_style_state(transit)

    if stack ~= nil then
        local cargo_wrapper = add_slot_cell(
            row,
            "item/" .. stack.name,
            stack.count,
            { "", stack.name, ": ", tostring(stack.count) }
        )

        if use_disabled_style then
            local cargo_slot = cargo_wrapper.children[1]

            if cargo_slot ~= nil and cargo_slot.valid then
                cargo_slot.enabled = false
            end
        end
    else
        add_slot_cell(row, "utility/questionmark", nil, { "gui.universal-transit-cargo-empty" })
    end

    if transit_shipments.has_eta(transit) then
        add_slot_cell(
            row,
            "utility/clock",
            transit_shipments.format_eta_seconds_value(transit.eta_ticks),
            string.format("%s", transit_shipments.format_eta_ticks(transit.eta_ticks))
        )
    else
        add_slot_cell(
            row,
            "utility/clock",
            nil,
            { "gui.universal-transit-state-in-transit" }
        )

        if use_disabled_style then
            local state_slot = row.children[#row.children]

            if state_slot ~= nil and state_slot.valid and state_slot.children[1] ~= nil and state_slot.children[1].valid then
                state_slot.children[1].enabled = false
            end
        end
    end
end

local function populate_pad_section(container, pad_unit_number)
    clear_children(container)

    local transit_shipments = collect_transit_shipments(pad_unit_number)

    if #transit_shipments == 0 then
        return
    end

    for _, transit in ipairs(transit_shipments) do
        add_compact_transit_row(container, transit)
    end
end

local function populate_global_list(container, destination_surface_name)
    clear_children(container)

    local transit_shipments = filter_shipments_by_destination(collect_transit_shipments(nil), destination_surface_name)

    if #transit_shipments == 0 then
        container.add({
            type = "label",
            caption = { "gui.universal-transit-global-empty-filtered" }
        }).style.font_color = { 0.7, 0.7, 0.7 }
        return
    end

    local session = container.player_index ~= nil and get_transit_sessions()[container.player_index] or nil
    local column_count = clamp_column_count(session ~= nil and session.columns or nil)
    local grid = container.add({
        type = "table",
        column_count = column_count
    })
    grid.style.horizontal_spacing = 4
    grid.style.vertical_spacing = 4

    for _, transit in ipairs(transit_shipments) do
        add_compact_transit_row(grid, transit)
    end
end

local function apply_global_panel_width(root, columns)
    if root == nil or not root.valid then
        return
    end

    local width = get_global_panel_width(columns)

    gui_theme.apply_root_frame(root, width)
    root.style.horizontally_stretchable = false
    root.style.minimal_width = width
    root.style.maximal_width = width
end

function transit_gui.build_auto_pad_panel(root, entity)
    if root == nil or not root.valid or not utils.is_auto_cargo_landing_pad(entity) then
        return
    end

    local existing = root[constants.TRANSIT_PAD_SECTION_NAME]

    if existing ~= nil and existing.valid then
        existing.destroy()
    end

    local section = root.add({
        type = "frame",
        name = constants.TRANSIT_PAD_SECTION_NAME,
        direction = "vertical",
        style = "inside_shallow_frame_with_padding"
    })
    gui_theme.apply_card(section)

    populate_pad_section(section, entity.unit_number)
end

function transit_gui.destroy_global_panel(player)
    if not utils.is_valid_player(player) then
        return
    end

    local session = get_transit_sessions()[player.index]

    if session ~= nil then
        session.global_open = false
        session.columns = clamp_column_count(session.columns)
    end

    local root = get_player_global_root(player)

    if root ~= nil and root.valid then
        root.destroy()
    end
end

function transit_gui.ensure_player_button(player)
    if not utils.is_valid_player(player) then
        return
    end

    local session = ensure_transit_session(player.index)
    local root = get_player_global_root(player)

    if session.global_open == true and (root == nil or not root.valid) then
        transit_gui.open_global_panel(player)
    end
end

function transit_gui.ensure_all_player_buttons()
    for _, player in pairs(game.players) do
        transit_gui.ensure_player_button(player)
    end
end

local function get_minimize_button(root)
    return find_descendant_by_name(root, constants.TRANSIT_GLOBAL_MINIMIZE_NAME)
end

local function global_root_uses_current_layout(root)
    if root == nil or not root.valid then
        return false
    end

    if #root.children ~= 2 then
        return false
    end

    local first_child = root.children[1]
    local second_child = root.children[2]

    if first_child == nil
        or not first_child.valid
        or first_child.type ~= "flow"
        or second_child == nil
        or not second_child.valid
        or second_child.type ~= "frame"
        or second_child.name ~= TRANSIT_GLOBAL_BODY_NAME then
        return false
    end

    local minimize_button = get_minimize_button(root)
    local selector_row = find_descendant_by_name(root, constants.TRANSIT_GLOBAL_DESTINATION_DROPDOWN_NAME .. "_row")
    local decrease_button = find_descendant_by_name(root, constants.TRANSIT_GLOBAL_COLUMNS_DECREASE_NAME)
    local increase_button = find_descendant_by_name(root, constants.TRANSIT_GLOBAL_COLUMNS_INCREASE_NAME)
    local columns_label = find_descendant_by_name(root, constants.TRANSIT_GLOBAL_COLUMNS_LABEL_NAME)
    local scroll = find_descendant_by_name(root, TRANSIT_GLOBAL_SCROLL_NAME)
    local list = find_descendant_by_name(root, constants.TRANSIT_GLOBAL_LIST_NAME)

    return minimize_button ~= nil
        and minimize_button.valid
        and decrease_button ~= nil
        and decrease_button.valid
        and increase_button ~= nil
        and increase_button.valid
        and columns_label ~= nil
        and columns_label.valid
        and selector_row ~= nil
        and selector_row.valid
        and scroll ~= nil
        and scroll.valid
        and selector_row[constants.TRANSIT_GLOBAL_DESTINATION_DROPDOWN_NAME] ~= nil
        and selector_row[constants.TRANSIT_GLOBAL_DESTINATION_DROPDOWN_NAME].valid
        and list ~= nil
        and list.valid
end

local function set_minimize_button_state(button, minimized)
    if button == nil or not button.valid then
        return
    end

    button.tooltip = minimized and { "gui.universal-transit-restore" } or { "gui.universal-transit-minimize" }
end

local function set_global_minimized(player, minimized)
    local root = get_player_global_root(player)
    local session = get_transit_sessions()[player.index]

    if root == nil or not root.valid or session == nil then
        return
    end

    session.minimized = minimized == true

    local body = get_player_global_body(player)

    if body ~= nil and body.valid then
        body.visible = not session.minimized
    end

    local button = get_minimize_button(root)

    if button ~= nil and button.valid then
        set_minimize_button_state(button, session.minimized)
    end

    update_column_controls(root, session)
end

function transit_gui.open_global_panel(player)
    if not utils.is_valid_player(player) then
        return
    end

    local root = get_player_global_root(player)
    local session = ensure_transit_session(player.index)

    if root ~= nil and root.valid then
        if not global_root_uses_current_layout(root) then
            root.destroy()
            root = nil
        end
    end

    if root ~= nil and root.valid then
        session.global_open = true
        apply_global_panel_width(root, session.columns)
        local body = get_player_global_body(player)
        local selected_destination_surface_name = update_destination_selector(player)
        local list = get_player_global_list(player)

        if body ~= nil and body.valid and list ~= nil and list.valid then
            populate_global_list(list, selected_destination_surface_name)
        else
            root.destroy()
            root = nil
        end

        if root ~= nil and root.valid then
            set_global_minimized(player, session.minimized)
            return
        end
    end

    session.global_open = true

    root = player.gui.screen.add({
        type = "frame",
        name = constants.TRANSIT_GLOBAL_ROOT_NAME,
        direction = "vertical"
    })
    apply_global_panel_width(root, session.columns)
    root.location = { x = 20, y = 80 }

    local title_bar = add_title_bar(root, { "gui.universal-transit-global-title" })
    local minimize_button = title_bar[constants.TRANSIT_GLOBAL_MINIMIZE_NAME]
    set_minimize_button_state(minimize_button, session.minimized)

    local list = create_global_body(root)
    local selected_destination_surface_name = update_destination_selector(player)

    populate_global_list(list, selected_destination_surface_name)
    set_global_minimized(player, session.minimized)
end

function transit_gui.toggle_global_panel(player)
    transit_gui.open_global_panel(player)
end

function transit_gui.refresh_open_auto_pad_panels()
    local sessions = get_auto_sessions()

    for player_index, session in pairs(sessions) do
        if session ~= nil and session.entity_kind == "auto-pad" and session.unit_number ~= nil then
            local player = game.get_player(player_index)
            local root = player ~= nil and get_player_auto_root(player) or nil
            local section = root ~= nil and root[constants.TRANSIT_PAD_SECTION_NAME] or nil

            if player ~= nil and utils.is_valid_player(player) and section ~= nil and section.valid then
                populate_pad_section(section, session.unit_number)
            else
                sessions[player_index] = nil
            end
        end
    end
end

function transit_gui.refresh_open_global_panels()
    local sessions = get_transit_sessions()

    for player_index, session in pairs(sessions) do
        local player = game.get_player(player_index)
        local root = player ~= nil and get_player_global_root(player) or nil
        local list = player ~= nil and get_player_global_list(player) or nil

        if player ~= nil and utils.is_valid_player(player) and session ~= nil and session.global_open == true and list ~= nil and list.valid then
            local selected_destination_surface_name = update_destination_selector(player)
            populate_global_list(list, selected_destination_surface_name)
        else
            if player ~= nil and utils.is_valid_player(player) and session ~= nil and session.global_open == true then
                if root ~= nil and root.valid then
                    root.destroy()
                end

                transit_gui.open_global_panel(player)
            else
                if root ~= nil and root.valid then
                    root.destroy()
                end

                if player == nil or not utils.is_valid_player(player) then
                    sessions[player_index] = nil
                elseif session ~= nil then
                    session.global_open = false
                end
            end
        end
    end
end

function transit_gui.refresh_all()
    transit_gui.refresh_open_auto_pad_panels()
    transit_gui.refresh_open_global_panels()
end

function transit_gui.on_tick()
    if (game.tick or 0) % constants.TRANSIT_GUI_REFRESH_INTERVAL_TICKS ~= 0 then
        return
    end

    transit_gui.ensure_all_player_buttons()
    transit_gui.refresh_all()
end

function transit_gui.on_gui_click(event)
    local element = event ~= nil and event.element or nil

    if element == nil or not element.valid then
        return
    end

    local player = game.get_player(event.player_index)

    if player == nil then
        return
    end

    if element.name == constants.TRANSIT_GLOBAL_MINIMIZE_NAME then
        local session = get_transit_sessions()[player.index]

        if session ~= nil then
            set_global_minimized(player, not session.minimized)
        end

        return
    end

    if element.name == constants.TRANSIT_GLOBAL_COLUMNS_DECREASE_NAME
        or element.name == constants.TRANSIT_GLOBAL_COLUMNS_INCREASE_NAME then
        local session = ensure_transit_session(player.index)
        local list = get_player_global_list(player)
        local delta = element.name == constants.TRANSIT_GLOBAL_COLUMNS_DECREASE_NAME and -1 or 1

        session.columns = clamp_column_count(session.columns + delta)

        local root = get_player_global_root(player)
        apply_global_panel_width(root, session.columns)

        if list ~= nil and list.valid then
            populate_global_list(list, session.selected_destination_surface_name)
        end

        update_column_controls(root, session)
    end
end

function transit_gui.on_gui_selection_state_changed(event)
    local element = event ~= nil and event.element or nil

    if element == nil or not element.valid or element.name ~= constants.TRANSIT_GLOBAL_DESTINATION_DROPDOWN_NAME then
        return
    end

    local player = game.get_player(event.player_index)

    if player == nil then
        return
    end

    local session = get_transit_sessions()[player.index]
    local list = get_player_global_list(player)
    local options = collect_destination_options(player.force)
    local selected_option = options[element.selected_index]
    local selected_surface_name = selected_option ~= nil and selected_option.surface_name or nil

    if session ~= nil then
        session.selected_destination_surface_name = selected_surface_name
    end

    if list ~= nil and list.valid then
        populate_global_list(list, selected_surface_name)
    end
end

function transit_gui.on_gui_closed(event)
    if event == nil or event.gui_type ~= defines.gui_type.custom or event.element == nil or not event.element.valid then
        return
    end

    if event.element.name ~= constants.TRANSIT_GLOBAL_ROOT_NAME then
        return
    end

    local player = game.get_player(event.player_index)

    if player ~= nil then
        transit_gui.destroy_global_panel(player)
    end
end

return transit_gui
