-- Universal Transport Rocket Silo
-- prototypes/transport-rocket-silo.lua
-- Clone vanilla rocket-silo entity with a unique universal-* name prefix.
-- No custom landing logic or cargo pods defined here; Task 8 handles routing.

-- Clone vanilla rocket-silo entity as a new transport silo
local rocket_silo = table.deepcopy(data.raw["rocket-silo"]["rocket-silo"])
rocket_silo.name = "universal-transport-rocket-silo"
rocket_silo.minable.result = "universal-transport-rocket-silo"
data:extend({rocket_silo})

-- Clone vanilla rocket-silo item
local rocket_silo_item = table.deepcopy(data.raw["item"]["rocket-silo"])
rocket_silo_item.name = "universal-transport-rocket-silo"
rocket_silo_item.place_result = "universal-transport-rocket-silo"
data:extend({rocket_silo_item})

-- Clone vanilla rocket-silo recipe
local rocket_silo_recipe = table.deepcopy(data.raw["recipe"]["rocket-silo"])
rocket_silo_recipe.name = "universal-transport-rocket-silo"
rocket_silo_recipe.results = {{type = "item", name = "universal-transport-rocket-silo", amount = 1}}
data:extend({rocket_silo_recipe})

-- Add recipe unlock to the same technology that unlocks vanilla rocket-silo
-- Approach: find the technology, then additive extend its effects to include our recipe
-- This preserves vanilla behavior while making our recipe discoverable
if data.raw["technology"]["rocket-silo"] then
    -- In Factorio 2.0 + Space Age, rocket-silo is typically unlocked by the rocket-silo technology
    local tech = data.raw["technology"]["rocket-silo"]
    if tech.effects then
        table.insert(tech.effects, {
            type = "unlock-recipe",
            recipe = "universal-transport-rocket-silo"
        })
    end
end
