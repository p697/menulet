package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable

@Serializable
enum class IngredientKind { spirit, liqueur, wine, bitters, soda, juice, syrup, dairy, fruit, herb, pantry, tea }

@Serializable
enum class VesselShape { tallBottle, squareBottle, roundBottle, squatBottle, slimBottle, wineBottle, dasher, can, smallBottle, carton, syrupBottle, fruit, leaf, jar, egg }

@Serializable
enum class Glassware { coupe, martini, nickAndNora, rocks, highball, collins, copperMug, wine, flute, hurricane, tiki, shot, margarita, snifter, irishCoffee, julep, teacup }

@Serializable
enum class Method { shake, stir, build, blend, layer, muddle, whipShake }

@Serializable
enum class Ice { none, cubes, bigCube, sphere, crushed, hot }

@Serializable
enum class Garnish { lemonWheel, lemonWedge, lemonTwist, limeWheel, limeWedge, limeTwist, orangeWheel, orangeTwist, orangeSlice, candiedGinger, grapefruitSlice, cherry, olive, mint, cucumber, pineapple, strawberry, berries, coffeeBeans, nutmeg, saltRim, sugarRim, umbrella, rosemary, cinnamon, appleSlice, celery, flower, lychee, jasmine, basil, coriander, grapefruitTwist, chili, onion, passionFruit, grapes }

@Serializable
enum class Flavor { refreshing, sour, sweet, bitter, citrus, fruity, tropical, herbal, floral, creamy, coffee, chocolate, nutty, smoky, spicy, fizzy, tea, strong, light }

@Serializable
enum class Occasion { solo, date, party, afterDinner, aperitif, summer, winter, brunch }

@Serializable
enum class RecipeSource { iba, classic, original }

@Serializable
enum class AmountUnit { ml, drop, scoop, cm, dash, barspoon, tsp, piece, slice, wedge, leaf, sprig, pinch, cube, topUp }
