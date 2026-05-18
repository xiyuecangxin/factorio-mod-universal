local gui_theme = {}

local COLORS = {
    accent = { 0.62, 0.84, 1 },
    text = { 0.9, 0.95, 1 },
    muted = { 0.63, 0.72, 0.83 },
    warning = { 1, 0.72, 0.35 }
}

function gui_theme.apply_root_frame(frame, minimal_width)
    if frame == nil or not frame.valid then
        return frame
    end

    frame.style.horizontally_stretchable = true

    if minimal_width ~= nil then
        frame.style.minimal_width = minimal_width
    end

    return frame
end

function gui_theme.add_section(parent, title_caption, body_caption)
    if parent == nil or not parent.valid then
        return nil
    end

    local section = parent.add({
        type = "frame",
        direction = "vertical",
        style = "inside_shallow_frame_with_padding"
    })
    section.style.horizontally_stretchable = true

    if title_caption ~= nil then
        local title = section.add({
            type = "label",
            caption = title_caption
        })
        title.style.font = "default-bold"
        title.style.font_color = COLORS.accent
        title.style.single_line = false
    end

    if body_caption ~= nil then
        local body = section.add({
            type = "label",
            caption = body_caption
        })
        body.style.font_color = COLORS.muted
        body.style.single_line = false
    end

    return section
end

function gui_theme.add_label(parent, caption, tone)
    if parent == nil or not parent.valid then
        return nil
    end

    local label = parent.add({
        type = "label",
        caption = caption
    })

    if tone == "accent" then
        label.style.font = "default-bold"
        label.style.font_color = COLORS.accent
    elseif tone == "warning" then
        label.style.font_color = COLORS.warning
    elseif tone == "muted" then
        label.style.font_color = COLORS.muted
    else
        label.style.font_color = COLORS.text
    end

    label.style.single_line = false
    return label
end

function gui_theme.add_divider(parent)
    if parent == nil or not parent.valid then
        return nil
    end

    local line = parent.add({
        type = "line",
        direction = "horizontal"
    })
    line.style.horizontally_stretchable = true
    return line
end

function gui_theme.apply_input_width(element, minimal_width)
    if element == nil or not element.valid then
        return element
    end

    if minimal_width ~= nil then
        element.style.minimal_width = minimal_width
    end

    return element
end

function gui_theme.apply_scroller(scroll_pane, maximal_height)
    if scroll_pane == nil or not scroll_pane.valid then
        return scroll_pane
    end

    scroll_pane.style.horizontally_stretchable = true

    if maximal_height ~= nil then
        scroll_pane.style.maximal_height = maximal_height
    end

    return scroll_pane
end

function gui_theme.apply_action_button(button, minimal_width)
    if button == nil or not button.valid then
        return button
    end

    button.style.font_color = COLORS.accent

    if minimal_width ~= nil then
        button.style.minimal_width = minimal_width
    end

    return button
end

function gui_theme.apply_card(frame)
    if frame == nil or not frame.valid then
        return frame
    end

    frame.style.horizontally_stretchable = true
    return frame
end

return gui_theme
