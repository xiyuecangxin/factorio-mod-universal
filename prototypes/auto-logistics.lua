local AUTO_SILO_NAME = "universal-auto-transport-rocket-silo"
local AUTO_PAD_ITEM_NAME = "universal-auto-cargo-landing-pad"
local AUTO_PAD_ENTITY_NAME = "universal-auto-cargo-landing-pad"
local AUTO_LOGISTICS_TECHNOLOGY_NAME = "universal-orbital-dispatch"
local AUTO_LOGISTICS_TECHNOLOGY_ICON = "__Universal__/icon/universal-auto-logistics-technology.png"

local technology_shared = require("prototypes.technology_shared")

local AUTO_SILO_TINT = { r = 1.0, g = 0.8, b = 0.22, a = 1.0 }
local AUTO_SILO_GLOW_TINT = { r = 1.0, g = 0.88, b = 0.18, a = 1.0 }
local AUTO_SILO_BODY_TINT = { r = 1.0, g = 0.9, b = 0.56, a = 1.0 }
local AUTO_PAD_TINT = AUTO_SILO_TINT
local AUTO_PAD_GLOW_TINT = AUTO_SILO_GLOW_TINT
local AUTO_PAD_BODY_TINT = AUTO_SILO_BODY_TINT

local function tint_layers(sprite_group, tint)
    if sprite_group == nil or sprite_group.layers == nil then
        return
    end

    for _, layer in ipairs(sprite_group.layers) do
        layer.tint = tint
    end
end

local function tint_sprite(sprite, tint)
    if sprite == nil then
        return
    end

    sprite.tint = tint
end

local function tint_pad_emissions(graphics_set, tint)
    if graphics_set == nil or graphics_set.picture == nil then
        return
    end

    for _, picture in ipairs(graphics_set.picture) do
        if picture.render_layer == "object" and picture.layers ~= nil then
            for _, layer in ipairs(picture.layers) do
                if layer.draw_as_glow then
                    layer.tint = tint
                end
            end
        end
    end
end

local function tint_pad_body(graphics_set, tint)
    if graphics_set == nil or graphics_set.picture == nil then
        return
    end

    for _, picture in ipairs(graphics_set.picture) do
        if picture.layers ~= nil then
            for _, layer in ipairs(picture.layers) do
                if not layer.draw_as_glow and not layer.draw_as_shadow then
                    layer.tint = tint
                end
            end
        end
    end
end

local function build_auto_logistics_technology()
    if data.raw["technology"][AUTO_LOGISTICS_TECHNOLOGY_NAME] ~= nil then
        return
    end

    local base_logistics_technology = data.raw["technology"]["logistic-system"]
    local auto_logistics_technology = {
        type = "technology",
        name = AUTO_LOGISTICS_TECHNOLOGY_NAME,
        prerequisites = {
            "logistic-system",
            "space-science-pack",
            "agricultural-science-pack",
            "electromagnetic-science-pack",
            "metallurgic-science-pack"
        },
        unit = {
            count = 500,
            ingredients = {
                { "space-science-pack", 1 },
                { "agricultural-science-pack", 1 },
                { "electromagnetic-science-pack", 1 },
                { "metallurgic-science-pack", 1 }
            },
            time = 30
        },
        effects = {
            {
                type = "unlock-recipe",
                recipe = AUTO_SILO_NAME
            },
            {
                type = "unlock-recipe",
                recipe = AUTO_PAD_ITEM_NAME
            }
        }
    }

    auto_logistics_technology.icon = AUTO_LOGISTICS_TECHNOLOGY_ICON
    auto_logistics_technology.icon_size = 2048
    auto_logistics_technology.icons = nil
    auto_logistics_technology.icon_mipmaps = nil

    data:extend({ auto_logistics_technology })
end

local auto_silo = table.deepcopy(data.raw["rocket-silo"]["rocket-silo"])
auto_silo.name = AUTO_SILO_NAME
auto_silo.minable.result = AUTO_SILO_NAME
auto_silo.logistic_trash_inventory_size = 20
tint_sprite(auto_silo.base_day_sprite, AUTO_SILO_BODY_TINT)
tint_sprite(auto_silo.base_front_sprite, AUTO_SILO_BODY_TINT)
tint_layers(auto_silo.red_lights_back_sprites, AUTO_SILO_GLOW_TINT)
tint_layers(auto_silo.red_lights_front_sprites, AUTO_SILO_GLOW_TINT)
if auto_silo.base_engine_light ~= nil then
    auto_silo.base_engine_light.color = { r = 1.0, g = 0.86, b = 0.18 }
end
technology_shared.apply_icon_variant(auto_silo, data.raw["rocket-silo"]["rocket-silo"], {
    tint = AUTO_SILO_TINT
})
data:extend({ auto_silo })

local auto_silo_item = table.deepcopy(data.raw["item"]["rocket-silo"])
auto_silo_item.name = AUTO_SILO_NAME
auto_silo_item.place_result = AUTO_SILO_NAME
technology_shared.apply_icon_variant(auto_silo_item, data.raw["item"]["rocket-silo"], {
    tint = AUTO_SILO_TINT
})
data:extend({ auto_silo_item })

local auto_silo_recipe = table.deepcopy(data.raw["recipe"]["rocket-silo"])
auto_silo_recipe.name = AUTO_SILO_NAME
auto_silo_recipe.enabled = false
auto_silo_recipe.results = {
    {
        type = "item",
        name = AUTO_SILO_NAME,
        amount = 1
    }
}
technology_shared.apply_icon_variant(auto_silo_recipe, data.raw["recipe"]["rocket-silo"], {
    tint = AUTO_SILO_TINT
})
data:extend({ auto_silo_recipe })

local auto_pad = table.deepcopy(data.raw["cargo-landing-pad"]["cargo-landing-pad"])
auto_pad.name = AUTO_PAD_ENTITY_NAME
auto_pad.minable.result = AUTO_PAD_ITEM_NAME
auto_pad.radar_visualisation_color = { 0.78, 0.62, 0.12, 0.45 }
tint_pad_body(auto_pad.graphics_set, AUTO_PAD_BODY_TINT)
tint_pad_emissions(auto_pad.graphics_set, AUTO_PAD_GLOW_TINT)
technology_shared.apply_icon_variant(auto_pad, data.raw["cargo-landing-pad"]["cargo-landing-pad"], {
    tint = AUTO_PAD_TINT
})
data:extend({ auto_pad })

local auto_pad_item = table.deepcopy(data.raw["item"]["cargo-landing-pad"])
auto_pad_item.name = AUTO_PAD_ITEM_NAME
auto_pad_item.place_result = AUTO_PAD_ENTITY_NAME
technology_shared.apply_icon_variant(auto_pad_item, data.raw["item"]["cargo-landing-pad"], {
    tint = AUTO_PAD_TINT
})
data:extend({ auto_pad_item })

local auto_pad_recipe = table.deepcopy(data.raw["recipe"]["cargo-landing-pad"])
auto_pad_recipe.name = AUTO_PAD_ITEM_NAME
auto_pad_recipe.enabled = false
auto_pad_recipe.results = {
    {
        type = "item",
        name = AUTO_PAD_ITEM_NAME,
        amount = 1
    }
}
technology_shared.apply_icon_variant(auto_pad_recipe, data.raw["recipe"]["cargo-landing-pad"], {
    tint = AUTO_PAD_TINT
})
data:extend({ auto_pad_recipe })

build_auto_logistics_technology()
