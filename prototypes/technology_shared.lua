local technology_shared = {}

local function normalize_icons(source)
    if source == nil then
        return nil, nil, nil
    end

    if source.icons ~= nil then
        return table.deepcopy(source.icons), source.icon_size, source.icon_mipmaps
    end

    if source.icon ~= nil then
        return {
            {
                icon = source.icon,
                icon_size = source.icon_size,
                icon_mipmaps = source.icon_mipmaps
            }
        }, source.icon_size, source.icon_mipmaps
    end

    return nil, nil, nil
end

function technology_shared.apply_icon_variant(target, source, options)
    if target == nil then
        return
    end

    local icons, icon_size, icon_mipmaps = normalize_icons(source)
    if icons == nil then
        return
    end

    options = options or {}

    if options.tint ~= nil then
        for _, icon in ipairs(icons) do
            icon.tint = options.tint
            if icon.icon_size == nil then
                icon.icon_size = icon_size
            end
            if icon.icon_mipmaps == nil and icon_mipmaps ~= nil then
                icon.icon_mipmaps = icon_mipmaps
            end
        end
    end

    if options.badge ~= nil then
        local badge = table.deepcopy(options.badge)
        if badge.icon_size == nil then
            badge.icon_size = 64
        end
        table.insert(icons, badge)
    end

    target.icon = nil
    target.icons = icons
    target.icon_size = icon_size
    target.icon_mipmaps = icon_mipmaps
end

function technology_shared.copy_icon_fields(source_technology, target_technology)
    if source_technology == nil or target_technology == nil then
        return
    end

    if source_technology.icon ~= nil then
        target_technology.icon = source_technology.icon
    end

    if source_technology.icon_size ~= nil then
        target_technology.icon_size = source_technology.icon_size
    end

    if source_technology.icons ~= nil then
        target_technology.icons = table.deepcopy(source_technology.icons)
    end

    if source_technology.icon_mipmaps ~= nil then
        target_technology.icon_mipmaps = source_technology.icon_mipmaps
    end
end

return technology_shared
